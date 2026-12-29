import Foundation
#if os(iOS)
import UIKit
#endif

/// Only invoked by the explicit full ZIP action. No recurring sampler or new permissions.
enum DeveloperRuntime {
    static let filename = "device.json"

    struct Point: Sendable {
        let instant: ContinuousClock.Instant
        let unix: Double
        let cpu: Double?
        let memoryMiB: Double?
        let thermal: String
        let lowPower: Bool
        let battery: Double?
        let power: String?
        let protectedData: Bool?
        let refresh: String?
        let activeCores: Int

        var values: [String: Any] {
            var result: [String: Any] = ["unix": unix, "thermal": thermal, "lowPower": lowPower,
                                         "activeCores": activeCores]
            result["processCpuSeconds"] = cpu
            result["footprintMiB"] = memoryMiB
            result["batteryPercent"] = battery
            result["power"] = power
            result["protectedDataAvailable"] = protectedData
            result["backgroundRefresh"] = refresh
            return result
        }
    }

    static func percent(_ level: Float) -> Double? {
        guard level.isFinite, (0...1).contains(level) else { return nil }
        return (Double(level) * 1000).rounded() / 10
    }

    static func elapsed(_ interval: Duration) -> Double {
        let v = interval.components
        return Double(v.seconds) * 1000 + Double(v.attoseconds) / 1e15
    }

    @MainActor
    static func point() -> Point {
        let process = ProcessInfo.processInfo
        let thermal: String
        switch process.thermalState {
        case .nominal: thermal = "nominal"
        case .fair: thermal = "fair"
        case .serious: thermal = "serious"
        case .critical: thermal = "critical"
        @unknown default: thermal = "unknown"
        }
        var battery: Double?
        var power: String?
        var protectedData: Bool?
        var refresh: String?
        #if os(iOS)
        let device = UIDevice.current
        let observing = device.isBatteryMonitoringEnabled
        if !observing { device.isBatteryMonitoringEnabled = true }
        defer { if !observing { device.isBatteryMonitoringEnabled = false } }
        battery = percent(device.batteryLevel)
        switch device.batteryState {
        case .charging: power = "charging"
        case .unplugged: power = "unplugged"
        case .full: power = "full"
        case .unknown: break
        @unknown default: break
        }
        protectedData = UIApplication.shared.isProtectedDataAvailable
        switch UIApplication.shared.backgroundRefreshStatus {
        case .available: refresh = "available"
        case .denied: refresh = "denied"
        case .restricted: refresh = "restricted"
        @unknown default: break
        }
        #endif
        return Point(instant: .now, unix: Date().timeIntervalSince1970,
                     cpu: RescoreBackgroundScheduler.processCPUSeconds(),
                     memoryMiB: DisplayPerformanceMonitor.residentFootprintMB(),
                     thermal: thermal, lowPower: process.isLowPowerModeEnabled,
                     battery: battery, power: power, protectedData: protectedData,
                     refresh: refresh, activeCores: process.activeProcessorCount)
    }

    /// Intervals are monotonic. CPU is for the entire process, including simultaneous sync work.
    static func preparation(start: Point, backupFinished: ContinuousClock.Instant,
                            logsFinished: ContinuousClock.Instant, end: Point) -> [String: Double] {
        var times = [
            "backupMs": elapsed(start.instant.duration(to: backupFinished)),
            "diagnosticsMs": elapsed(backupFinished.duration(to: logsFinished)),
            "readingsMs": elapsed(logsFinished.duration(to: end.instant)),
            "totalMs": elapsed(start.instant.duration(to: end.instant))
        ]
        if let first = start.cpu, let last = end.cpu, last >= first {
            times["processCpuSeconds"] = last - first
        }
        return times
    }

    @MainActor
    static func encode(start: Point, backupFinished: ContinuousClock.Instant,
                       logsFinished: ContinuousClock.Instant) async throws -> Data {
        let end = point()
        let environment = IOSDiagnostics.capture()
        let timings = preparation(start: start, backupFinished: backupFinished,
                                  logsFinished: logsFinished, end: end)
        let liveMonitor = DisplayPerformanceMonitor.shared.isRunning
        return try await Task.detached(priority: .utility) {
            let info = ProcessInfo.processInfo
            var row: [String: Any] = [
                "schema": 1, "format": "noopU.device", "start": start.values, "end": end.values,
                "preparation": timings, "os": info.operatingSystemVersionString,
                "physicalMemoryBytes": info.physicalMemory, "processorCount": info.processorCount,
                "displayMonitorActive": liveMonitor
            ]
            row["build"] = Bundle.main.infoDictionary?["CFBundleVersion"] as? String
            #if targetEnvironment(simulator)
            row["simulator"] = true
            #else
            row["simulator"] = false
            #endif
            #if os(iOS)
            row["platform"] = "iOS"
            row["model"] = environment.deviceModel
            row["metricKit"] = MetricKitLog.historyForExport()
            #elseif os(macOS)
            row["platform"] = "macOS"
            row["externalPower"] = environment.macOnAC
            #endif
            return try DeveloperEvidence.encoded(row)
        }.value
    }
}
