import Foundation
import IOKit.ps

/// What the power adapter and the battery are doing.
struct PowerState: Equatable {
    var onAC: Bool
    var percent: Int
    var isCharging: Bool
    var isCharged: Bool
    /// Minutes until full, when the system knows.
    var minutesToFull: Int?
}

/// Hears the Mac being plugged in or unplugged (spec 019). IOKit calls back on every
/// change of the battery, a percent at a time, so what it reports is only the moments
/// that matter: the adapter going in or out, and the battery reaching full.
@MainActor
final class PowerWatcher {

    /// Called with the event to show.
    var onEvent: ((NotchNotification) -> Void)?

    private var source: CFRunLoopSource?
    private var last: PowerState?

    var isRunning: Bool { source != nil }

    func start() {
        guard source == nil else { return }
        last = Self.read()
        let context = Unmanaged.passUnretained(self).toOpaque()
        guard let created = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let watcher = Unmanaged<PowerWatcher>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.changed() }
        }, context)?.takeRetainedValue() else { return }
        CFRunLoopAddSource(CFRunLoopGetMain(), created, .commonModes)
        source = created
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
        last = nil
    }

    private func changed() {
        guard let now = Self.read() else { return }
        defer { last = now }
        if AppSettings.shared.notchEventPower, let event = Self.event(from: last, to: now) { onEvent?(event) }
        if AppSettings.shared.notchEventBattery, let event = SystemEvent.lowBattery(from: last, to: now) { onEvent?(event) }
    }

    // MARK: - Pure

    /// What to tell the user about a change, if anything. The first reading says nothing.
    nonisolated static func event(from old: PowerState?, to new: PowerState, now: Date = Date()) -> NotchNotification? {
        guard let old else { return nil }
        let id = Int64(now.timeIntervalSince1970 * 1000)
        func note(_ title: String, _ body: String, _ symbol: String, _ tint: String, _ accessory: String) -> NotchNotification {
            NotchNotification(
                id: id, bundleID: "com.mycss.lyrics", title: title, subtitle: "", body: body,
                date: now, symbolName: symbol, accessory: accessory, tint: tint, kind: "power"
            )
        }
        let percent = "\(new.percent) %"

        if !old.onAC, new.onAC {
            if new.isCharged || new.percent >= 100 {
                return note(tr("Batería cargada"), tr("Conectado a la corriente"), "battery.100percent.bolt", "green", percent)
            }
            var body = tr("Conectado a la corriente")
            if let minutes = new.minutesToFull, minutes > 0 {
                body = tr("Llena en \(minutes >= 60 ? tr("\(minutes / 60) h \(minutes % 60) min") : tr("\(minutes) min"))")
            }
            return note(tr("Cargando"), body, "bolt.fill", "green", percent)
        }
        if old.onAC, !new.onAC {
            return note(tr("Sin cargador"), tr("Funcionando con batería"), "bolt.slash.fill", "amber", percent)
        }
        if new.onAC, !old.isCharged, new.isCharged {
            return note(tr("Batería cargada"), tr("Ya puedes desconectarlo"), "battery.100percent", "green", percent)
        }
        return nil
    }

    /// The battery as the system says it. `nil` on a Mac without one.
    nonisolated static func read() -> PowerState? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef]
        else { return nil }
        for item in list {
            guard let description = IOPSGetPowerSourceDescription(info, item)?.takeUnretainedValue() as? [String: Any],
                  (description[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType
            else { continue }
            let current = description[kIOPSCurrentCapacityKey] as? Int ?? 0
            let maximum = max(description[kIOPSMaxCapacityKey] as? Int ?? 100, 1)
            let minutes = description[kIOPSTimeToFullChargeKey] as? Int
            return PowerState(
                onAC: (description[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue,
                percent: min(100, Int((Double(current) / Double(maximum) * 100).rounded())),
                isCharging: description[kIOPSIsChargingKey] as? Bool ?? false,
                isCharged: description[kIOPSIsChargedKey] as? Bool ?? false,
                minutesToFull: (minutes ?? -1) > 0 ? minutes : nil
            )
        }
        return nil
    }
}
