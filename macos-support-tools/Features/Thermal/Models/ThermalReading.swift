import Foundation

nonisolated enum ThermalStatus: Equatable, Sendable {
    case idle
    case available
    case unavailable
    case failed(String)
}

nonisolated struct CPUTickSample: Equatable, Sendable {
    var user: UInt32
    var system: UInt32
    var idle: UInt32
    var nice: UInt32
}

nonisolated struct VMPageCounts: Equatable, Sendable {
    var internalPages: UInt64
    var purgeablePages: UInt64
    var wiredPages: UInt64
    var compressedPages: UInt64
}

nonisolated struct MemoryUsageSnapshot: Equatable, Sendable {
    var usedBytes: UInt64
    var totalBytes: UInt64

    var percent: Double? {
        guard totalBytes > 0 else {
            return nil
        }

        return min(max((Double(usedBytes) / Double(totalBytes)) * 100.0, 0), 100)
    }
}

nonisolated struct ThermalReading: Equatable, Sendable {
    var cpuUsagePercent: Double?
    var gpuUsagePercent: Double?
    var memoryUsagePercent: Double?
    var memoryUsedBytes: UInt64?
    var memoryTotalBytes: UInt64?
    var cpuCelsius: Double?
    var gpuCelsius: Double?
    var lastUpdated: Date?
    var status: ThermalStatus
    var lastError: String?

    init(
        cpuUsagePercent: Double? = nil,
        gpuUsagePercent: Double? = nil,
        memoryUsagePercent: Double? = nil,
        memoryUsedBytes: UInt64? = nil,
        memoryTotalBytes: UInt64? = nil,
        cpuCelsius: Double? = nil,
        gpuCelsius: Double? = nil,
        lastUpdated: Date?,
        status: ThermalStatus,
        lastError: String?
    ) {
        self.cpuUsagePercent = cpuUsagePercent
        self.gpuUsagePercent = gpuUsagePercent
        self.memoryUsagePercent = memoryUsagePercent
        self.memoryUsedBytes = memoryUsedBytes
        self.memoryTotalBytes = memoryTotalBytes
        self.cpuCelsius = cpuCelsius
        self.gpuCelsius = gpuCelsius
        self.lastUpdated = lastUpdated
        self.status = status
        self.lastError = lastError
    }

    static let idle = ThermalReading(
        lastUpdated: nil,
        status: .idle,
        lastError: nil
    )

    var hasAnyUsage: Bool {
        cpuUsagePercent != nil || gpuUsagePercent != nil || memoryUsagePercent != nil
    }

    var hasAnyTemperature: Bool {
        cpuCelsius != nil || gpuCelsius != nil
    }

    var hasAnyMetric: Bool {
        hasAnyUsage || hasAnyTemperature
    }

    func isStale(relativeTo date: Date = Date(), staleAfter interval: TimeInterval) -> Bool {
        guard hasAnyMetric, let lastUpdated else {
            return false
        }

        return date.timeIntervalSince(lastUpdated) > interval
    }
}
