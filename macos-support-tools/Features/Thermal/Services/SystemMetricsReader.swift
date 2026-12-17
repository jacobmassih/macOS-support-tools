import Darwin
import Foundation
import IOKit

/// Pure calculation and parsing helpers for CPU, memory, and GPU utilization,
/// kept separate from Mach and IOKit calls so every branch is unit-testable.
nonisolated enum SystemMetricsDecoder {
    private static let gpuUtilizationKeys = [
        "Device Utilization %",
        "Renderer Utilization %",
        "Tiler Utilization %"
    ]

    nonisolated static func cpuUsagePercent(
        previous: CPUTickSample,
        current: CPUTickSample
    ) -> Double? {
        let userDelta = current.user &- previous.user
        let systemDelta = current.system &- previous.system
        let idleDelta = current.idle &- previous.idle
        let niceDelta = current.nice &- previous.nice

        let activeTicks = UInt64(userDelta) + UInt64(systemDelta) + UInt64(niceDelta)
        let totalTicks = activeTicks + UInt64(idleDelta)

        guard totalTicks > 0 else {
            return nil
        }

        return min(max((Double(activeTicks) / Double(totalTicks)) * 100.0, 0), 100)
    }

    nonisolated static func memoryUsage(
        counts: VMPageCounts,
        pageSize: UInt64,
        totalPhysicalMemory: UInt64
    ) -> MemoryUsageSnapshot? {
        guard pageSize > 0, totalPhysicalMemory > 0 else {
            return nil
        }

        // Matches Activity Monitor's "Memory Used": app memory (internal - purgeable) + wired + compressed.
        let appPages = counts.internalPages >= counts.purgeablePages
            ? counts.internalPages - counts.purgeablePages
            : 0
        let usedPages = appPages + counts.wiredPages + counts.compressedPages
        let (usedBytes, overflow) = usedPages.multipliedReportingOverflow(by: pageSize)
        let clampedUsedBytes = overflow ? totalPhysicalMemory : min(usedBytes, totalPhysicalMemory)

        return MemoryUsageSnapshot(usedBytes: clampedUsedBytes, totalBytes: totalPhysicalMemory)
    }

    nonisolated static func gpuUsagePercent(from performanceStatistics: [String: Any]) -> Double? {
        for key in gpuUtilizationKeys {
            guard let rawValue = performanceStatistics[key] else {
                continue
            }

            if let numericValue = numericValue(rawValue), numericValue.isFinite {
                return min(max(numericValue, 0), 100)
            }
        }

        return nil
    }

    nonisolated static func maximumGPUUsagePercent(from statisticsList: [[String: Any]]) -> Double? {
        statisticsList.compactMap { gpuUsagePercent(from: $0) }.max()
    }

    private nonisolated static func numericValue(_ value: Any) -> Double? {
        switch value {
        case let number as NSNumber:
            // NSNumber bridges CFBoolean too; booleans should never count as percentages.
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return nil
            }
            return number.doubleValue
        case let double as Double:
            return double
        case let int as Int:
            return Double(int)
        case let uint as UInt:
            return Double(uint)
        default:
            return nil
        }
    }
}

nonisolated struct SystemUsageMetrics: Equatable, Sendable {
    var cpuUsagePercent: Double?
    var gpuUsagePercent: Double?
    var memoryUsage: MemoryUsageSnapshot?
}

nonisolated final class SystemMetricsReader: @unchecked Sendable {
    nonisolated static let shared = SystemMetricsReader()

    private let lock = NSLock()
    private var previousCPUSample: CPUTickSample?

    nonisolated init() {}

    nonisolated func readUsage() -> SystemUsageMetrics {
        let cpuUsage = readCPUUsagePercent()
        let gpuUsage = readGPUUsagePercent()
        let memoryUsage = readMemoryUsage()

        return SystemUsageMetrics(
            cpuUsagePercent: cpuUsage,
            gpuUsagePercent: gpuUsage,
            memoryUsage: memoryUsage
        )
    }

    nonisolated func readCPUUsagePercent() -> Double? {
        guard let currentSample = Self.sampleCPUTicks() else {
            return nil
        }

        let baseline: CPUTickSample? = lock.withLock {
            if let existing = previousCPUSample {
                return existing
            }
            return nil
        }

        if let baseline {
            lock.withLock {
                previousCPUSample = currentSample
            }
            return SystemMetricsDecoder.cpuUsagePercent(previous: baseline, current: currentSample)
        }

        // Take a brief baseline delta on the first poll so the UI shows a real reading
        // immediately rather than waiting a full polling interval.
        Thread.sleep(forTimeInterval: 0.15)
        guard let followUpSample = Self.sampleCPUTicks() else {
            lock.withLock {
                previousCPUSample = currentSample
            }
            return nil
        }

        lock.withLock {
            previousCPUSample = followUpSample
        }

        return SystemMetricsDecoder.cpuUsagePercent(previous: currentSample, current: followUpSample)
    }

    nonisolated func readMemoryUsage() -> MemoryUsageSnapshot? {
        let host = mach_host_self()
        var pageSize: vm_size_t = 0
        guard host_page_size(host, &pageSize) == KERN_SUCCESS, pageSize > 0 else {
            return nil
        }

        var vmStats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)

        let result = withUnsafeMutablePointer(to: &vmStats) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPointer in
                host_statistics64(host, HOST_VM_INFO64, intPointer, &count)
            }
        }

        guard result == KERN_SUCCESS else {
            return nil
        }

        let counts = VMPageCounts(
            internalPages: UInt64(vmStats.internal_page_count),
            purgeablePages: UInt64(vmStats.purgeable_count),
            wiredPages: UInt64(vmStats.wire_count),
            compressedPages: UInt64(vmStats.compressor_page_count)
        )

        return SystemMetricsDecoder.memoryUsage(
            counts: counts,
            pageSize: UInt64(pageSize),
            totalPhysicalMemory: ProcessInfo.processInfo.physicalMemory
        )
    }

    nonisolated func readGPUUsagePercent() -> Double? {
        guard let matching = IOServiceMatching("IOAccelerator") else {
            return nil
        }

        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }

        defer {
            IOObjectRelease(iterator)
        }

        var statsList: [[String: Any]] = []

        while case let service = IOIteratorNext(iterator), service != 0 {
            defer {
                IOObjectRelease(service)
            }

            var propertiesRef: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &propertiesRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let properties = propertiesRef?.takeRetainedValue() as? [String: Any],
                  let performanceStats = properties["PerformanceStatistics"] as? [String: Any] else {
                continue
            }

            statsList.append(performanceStats)
        }

        return SystemMetricsDecoder.maximumGPUUsagePercent(from: statsList)
    }

    private nonisolated static func sampleCPUTicks() -> CPUTickSample? {
        let host = mach_host_self()
        var cpuInfo = host_cpu_load_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info_data_t>.stride / MemoryLayout<integer_t>.stride)

        let result = withUnsafeMutablePointer(to: &cpuInfo) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPointer in
                host_statistics64(host, HOST_CPU_LOAD_INFO, intPointer, &count)
            }
        }

        guard result == KERN_SUCCESS else {
            return nil
        }

        return CPUTickSample(
            user: cpuInfo.cpu_ticks.0,
            system: cpuInfo.cpu_ticks.1,
            idle: cpuInfo.cpu_ticks.2,
            nice: cpuInfo.cpu_ticks.3
        )
    }
}
