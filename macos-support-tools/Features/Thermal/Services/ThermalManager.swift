import Foundation
import Observation

@Observable
final class ThermalManager {
    enum DefaultsKey {
        static let showSystemStatsInMenuBar = "ShowSystemStatsInMenuBar"
        static let showUsagePercentages = "ShowSystemUsagePercentages"
        static let showTemperatures = "ShowSystemTemperatures"
    }

    static let pollingInterval: Duration = .seconds(2)
    static let staleInterval: TimeInterval = 30

    var showSystemStatsInMenuBar: Bool {
        didSet {
            userDefaults.set(showSystemStatsInMenuBar, forKey: DefaultsKey.showSystemStatsInMenuBar)
            updatePollingState()
        }
    }

    var showUsagePercentages: Bool {
        didSet {
            userDefaults.set(showUsagePercentages, forKey: DefaultsKey.showUsagePercentages)
            if showSystemStatsInMenuBar {
                updatePollingState()
            }
        }
    }

    var showTemperatures: Bool {
        didSet {
            userDefaults.set(showTemperatures, forKey: DefaultsKey.showTemperatures)
            if showSystemStatsInMenuBar {
                updatePollingState()
            }
        }
    }

    private(set) var reading: ThermalReading = .idle
    private(set) var isRefreshing = false

    var menuBarTitle: String {
        guard showSystemStatsInMenuBar else {
            return "Support Tools"
        }

        return Self.menuBarTitle(
            for: reading,
            includeUsage: showUsagePercentages,
            includeTemperatures: showTemperatures
        )
    }

    var statusDescription: String {
        statusDescription(now: Date())
    }

    func statusDescription(now: Date) -> String {
        guard showSystemStatsInMenuBar else {
            return "System monitor display disabled"
        }

        switch reading.status {
        case .idle:
            return "Waiting for system metrics"
        case .available:
            if reading.isStale(relativeTo: now, staleAfter: Self.staleInterval) {
                return "System metrics stale"
            }

            return "System metrics available"
        case .unavailable:
            return "System metrics unavailable"
        case .failed:
            if reading.isStale(relativeTo: now, staleAfter: Self.staleInterval) {
                return "System metrics stale"
            }

            return "System metrics refresh failed"
        }
    }

    var lastUpdatedDescription: String {
        guard let lastUpdated = reading.lastUpdated else {
            return "Never"
        }

        return lastUpdated.formatted(date: .omitted, time: .shortened)
    }

    var cpuDetailDescription: String {
        Self.computeUnitDetail(
            label: "CPU",
            usagePercent: showUsagePercentages ? reading.cpuUsagePercent : nil,
            celsius: showTemperatures ? reading.cpuCelsius : nil,
            status: reading.status
        )
    }

    var gpuDetailDescription: String {
        Self.computeUnitDetail(
            label: "GPU",
            usagePercent: showUsagePercentages ? reading.gpuUsagePercent : nil,
            celsius: showTemperatures ? reading.gpuCelsius : nil,
            status: reading.status
        )
    }

    var memoryDetailDescription: String {
        Self.memoryDetail(
            usagePercent: showUsagePercentages ? reading.memoryUsagePercent : nil,
            usedBytes: showUsagePercentages ? reading.memoryUsedBytes : nil,
            totalBytes: showUsagePercentages ? reading.memoryTotalBytes : nil,
            status: reading.status
        )
    }

    private let sensorClient: ThermalSensorClient
    private let userDefaults: UserDefaults
    private let pollingInterval: Duration
    private let startsPolling: Bool
    @ObservationIgnored private var pollingTask: Task<Void, Never>?
    @ObservationIgnored private var activeRefreshID: UInt64 = 0

    init(
        sensorClient: ThermalSensorClient = .live,
        userDefaults: UserDefaults = .standard,
        startsPolling: Bool = true,
        pollingInterval: Duration = ThermalManager.pollingInterval
    ) {
        self.sensorClient = sensorClient
        self.userDefaults = userDefaults
        self.startsPolling = startsPolling
        self.pollingInterval = pollingInterval

        userDefaults.register(defaults: [
            DefaultsKey.showSystemStatsInMenuBar: false,
            DefaultsKey.showUsagePercentages: true,
            DefaultsKey.showTemperatures: true
        ])

        // Assign initial values before `didSet` can observe post-init writes so previews
        // and `startsPolling: false` tests never write back defaults or start polling.
        self.showSystemStatsInMenuBar = userDefaults.bool(forKey: DefaultsKey.showSystemStatsInMenuBar)
        self.showUsagePercentages = userDefaults.bool(forKey: DefaultsKey.showUsagePercentages)
        self.showTemperatures = userDefaults.bool(forKey: DefaultsKey.showTemperatures)

        if startsPolling {
            updatePollingState()
        }
    }

    deinit {
        pollingTask?.cancel()
    }

    @MainActor
    func refresh() async {
        guard !Task.isCancelled else { return }

        activeRefreshID &+= 1
        let refreshID = activeRefreshID
        isRefreshing = true
        defer {
            if activeRefreshID == refreshID {
                isRefreshing = false
            }
        }

        let includeUsage = showUsagePercentages
        let includeTemperatures = showTemperatures

        guard includeUsage || includeTemperatures else {
            reading = .idle
            return
        }

        do {
            let result = try await sensorClient.read(includeUsage, includeTemperatures)
            guard !Task.isCancelled, activeRefreshID == refreshID else { return }
            reading = result
        } catch {
            guard !Task.isCancelled, activeRefreshID == refreshID else { return }
            let message = error.localizedDescription

            if reading.hasAnyMetric {
                // Keep the last known reading across transient failures so callers can show it
                // until `staleInterval` expires.
                reading.status = .failed(message)
                reading.lastError = message
            } else {
                reading = ThermalReading(
                    lastUpdated: Date(),
                    status: .failed(message),
                    lastError: message
                )
            }
        }
    }

    static func menuBarTitle(
        for reading: ThermalReading,
        includeUsage: Bool = true,
        includeTemperatures: Bool = true,
        now: Date = Date()
    ) -> String {
        let fallback = (!includeUsage && includeTemperatures) ? "Temp --" : "Stats --"

        guard !reading.isStale(relativeTo: now, staleAfter: Self.staleInterval) else {
            return fallback
        }

        let cpuPart = formattedUnitSummary(
            label: "CPU",
            usagePercent: includeUsage ? reading.cpuUsagePercent : nil,
            celsius: includeTemperatures ? reading.cpuCelsius : nil
        )
        let gpuPart = formattedUnitSummary(
            label: "GPU",
            usagePercent: includeUsage ? reading.gpuUsagePercent : nil,
            celsius: includeTemperatures ? reading.gpuCelsius : nil
        )
        let memoryPart = includeUsage ? formattedPercent(label: "MEM", value: reading.memoryUsagePercent) : nil

        let parts = [cpuPart, gpuPart, memoryPart].compactMap { $0 }

        guard !parts.isEmpty else {
            return fallback
        }

        return parts.joined(separator: "  ")
    }

    static func detailValue(label: String, value: Double?) -> String {
        guard let value else {
            return "\(label) unavailable"
        }

        return "\(label) \(Int(value.rounded()))°C"
    }

    static func computeUnitDetail(
        label: String,
        usagePercent: Double?,
        celsius: Double?,
        status: ThermalStatus
    ) -> String {
        let components = [
            usagePercent.map { "\(Int($0.rounded()))%" },
            celsius.map { "\(Int($0.rounded()))°C" }
        ].compactMap { $0 }

        if !components.isEmpty {
            return "\(label) \(components.joined(separator: " · "))"
        }

        return status == .idle ? "\(label) --" : "\(label) unavailable"
    }

    static func memoryDetail(
        usagePercent: Double?,
        usedBytes: UInt64?,
        totalBytes: UInt64?,
        status: ThermalStatus
    ) -> String {
        guard let usagePercent else {
            return status == .idle ? "Memory --" : "Memory unavailable"
        }

        let percentText = "\(Int(usagePercent.rounded()))%"
        guard let usedBytes, let totalBytes, totalBytes > 0 else {
            return "Memory \(percentText)"
        }

        return "Memory \(percentText) (\(formatGigabytes(usedBytes)) / \(formatGigabytes(totalBytes)))"
    }

    private static func formattedUnitSummary(
        label: String,
        usagePercent: Double?,
        celsius: Double?
    ) -> String? {
        let values = [
            usagePercent.map { "\(Int($0.rounded()))%" },
            celsius.map { "\(Int($0.rounded()))°C" }
        ].compactMap { $0 }

        guard !values.isEmpty else {
            return nil
        }

        return "\(label) \(values.joined(separator: " "))"
    }

    private static func formattedPercent(label: String, value: Double?) -> String? {
        guard let value else {
            return nil
        }

        return "\(label) \(Int(value.rounded()))%"
    }

    private static func formatGigabytes(_ bytes: UInt64) -> String {
        let gigabytes = Double(bytes) / 1_073_741_824.0
        return String(format: "%.1f GB", gigabytes)
    }

    private func updatePollingState() {
        pollingTask?.cancel()
        pollingTask = nil
        activeRefreshID &+= 1
        isRefreshing = false

        guard showSystemStatsInMenuBar else {
            reading = .idle
            return
        }

        guard startsPolling else {
            return
        }

        pollingTask = Task { [weak self] in
            await self?.refresh()

            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: self?.pollingInterval ?? Self.pollingInterval)
                } catch {
                    return
                }

                await self?.refresh()
            }
        }
    }
}
