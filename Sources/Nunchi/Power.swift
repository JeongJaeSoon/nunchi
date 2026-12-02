import Foundation
import IOKit.ps

/// Whether the Mac is running on battery, and a callback when the power source changes.
final class Power {
    var onChange: () -> Void = {}
    private var source: CFRunLoopSource?

    var onBattery: Bool {
        IOPSGetProvidingPowerSourceType(IOPSCopyPowerSourcesInfo()?.takeRetainedValue())?.takeUnretainedValue() as String?
            == kIOPSBatteryPowerValue
    }

    func start() {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        guard let s = IOPSNotificationCreateRunLoopSource({ ctx in
            Unmanaged<Power>.fromOpaque(ctx!).takeUnretainedValue().onChange()
        }, ctx)?.takeRetainedValue() else { return }
        source = s
        CFRunLoopAddSource(CFRunLoopGetMain(), s, .defaultMode)
    }
}
