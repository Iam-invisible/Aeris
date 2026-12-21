import BrowserCore
import Dispatch
import Foundation
import IOKit.ps
import Network
import Observation

/// Watches the things that should make Wisp hold back: memory pressure, Low Power Mode, running on battery,
/// and expensive or Low Data Mode networks. Tab sleep, battery saver and prefetching read `conditions`.
///
/// Cheap by design: the memory and power signals are pushed by macOS; the network path monitor only runs
/// while prefetching is on (`setNetworkMonitoring`).
@MainActor
@Observable
final class SystemMonitor {
    private(set) var conditions = SystemConditions()
    private(set) var charge: Int?

    func setConserving(_ value: Bool) {
        if conditions.conservingPower != value { conditions.conservingPower = value }
    }

    /// Called when memory pressure rises (warning or critical), so tab sleep can react at once.
    @ObservationIgnored var onPressureRise: ((MemoryPressure) -> Void)?
    /// Called when the Mac is plugged in or unplugged.
    @ObservationIgnored var onPowerSourceChange: ((Bool) -> Void)?

    @ObservationIgnored private var pressureSource: DispatchSourceMemoryPressure?
    @ObservationIgnored private var pathMonitor: NWPathMonitor?
    @ObservationIgnored private var powerObserver: NSObjectProtocol?
    @ObservationIgnored private var powerSourceLoop: CFRunLoopSource?

    func start() {
        guard pressureSource == nil else { return }
        let source = DispatchSource.makeMemoryPressureSource(eventMask: [.normal, .warning, .critical], queue: .main)
        source.setEventHandler { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let event = self.pressureSource?.data else { return }
                let level: MemoryPressure = event.contains(.critical) ? .critical
                    : event.contains(.warning) ? .warning : .normal
                self.conditions.memoryPressure = level
                if level != .normal { self.onPressureRise?(level) }
            }
        }
        source.activate()
        pressureSource = source

        conditions.lowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        powerObserver = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            let enabled = ProcessInfo.processInfo.isLowPowerModeEnabled
            MainActor.assumeIsolated { self?.conditions.lowPowerMode = enabled }
        }

        conditions.onBattery = Self.isOnBattery()
        charge = Self.batteryCharge()
        // macOS calls this on the main run loop when the power source changes. The monitor lives as long as the
        // app, so the unretained pointer stays valid.
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            MainActor.assumeIsolated {
                Unmanaged<SystemMonitor>.fromOpaque(context).takeUnretainedValue().powerSourceChanged()
            }
        }, context)?.takeRetainedValue() {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
            powerSourceLoop = source
        }
    }

    private func powerSourceChanged() {
        let level = Self.batteryCharge()
        if level != charge { charge = level }
        let onBattery = Self.isOnBattery()
        guard onBattery != conditions.onBattery else { return }
        conditions.onBattery = onBattery
        onPowerSourceChange?(onBattery)
    }

    /// Only the Mac’s internal battery counts. A connected UPS must not change the window appearance.
    private static func batteryCharge() -> Int? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in sources {
            guard let data = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  data[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = data[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = data[kIOPSMaxCapacityKey] as? Int, maximum > 0, current >= 0 else { continue }
            return min(100, current * 100 / maximum)
        }
        return nil
    }

    /// Whether the Mac is drawing from its battery right now (false on a Mac without one).
    private static func isOnBattery() -> Bool {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let type = IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue() else { return false }
        return (type as String) == kIOPSBatteryPowerValue
    }

    /// The network monitor costs a little (a callback per network change), so it only runs when needed.
    func setNetworkMonitoring(_ enabled: Bool) {
        if !enabled {
            pathMonitor?.cancel()
            pathMonitor = nil
            conditions.expensiveNetwork = false
            conditions.constrainedNetwork = false
            return
        }
        guard pathMonitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let expensive = path.isExpensive, constrained = path.isConstrained
            Task { @MainActor in
                self?.conditions.expensiveNetwork = expensive
                self?.conditions.constrainedNetwork = constrained
            }
        }
        monitor.start(queue: .main)
        pathMonitor = monitor
    }
}
