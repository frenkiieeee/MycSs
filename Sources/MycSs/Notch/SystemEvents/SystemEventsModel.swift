import Foundation

/// The things the Mac does that the notch tells the user about, besides the notifications of
/// other apps (spec 019): the charger going in or out, and Bluetooth speakers and headphones
/// (AirPods among them, with their model and battery) connecting or disconnecting.
///
/// It only hands over `NotchNotification`s: they travel the same road as every notification,
/// the closed island comes out for them and the open notch shows them in its header. They are
/// not kept in the history, because they say what is happening now, not something to answer.
@MainActor
final class SystemEventsModel {

    /// Called, on the main thread, for every event to show.
    var onEvent: ((NotchNotification) -> Void)?

    private let power = PowerWatcher()
    private let audio = AudioDeviceWatcher()
    private var lookups: [String: Task<Void, Never>] = [:]
    private let output = OutputWatcher()
    private let microphone = MicrophoneWatcher()
    private let input = InputDeviceWatcher()
    private let drives = DriveWatcher()
    private let displays = DisplayWatcher()
    private let network = NetworkWatcher()

    /// Each watcher and whether the user wants it.
    private var watchers: [(SystemWatcher, Bool)] {
        let settings = AppSettings.shared
        return [
            (output, settings.notchEventOutput), (microphone, settings.notchEventMicrophone),
            (input, settings.notchEventInput), (drives, settings.notchEventDrives),
            (displays, settings.notchEventDisplays), (network, settings.notchEventNetwork),
        ]
    }
    /// Headphones that just connected: the sound moving to them is not a second thing.
    private var justConnected: [String: Date] = [:]
    /// Every ten minutes, the battery of what is connected.
    private var batteryCheck: Task<Void, Never>?
    private var toldLow: Set<String> = []

    init() {
        power.onEvent = { [weak self] event in self?.onEvent?(event) }
        for (watcher, _) in watchers {
            watcher.onEvent = { [weak self] event in self?.forward(event) }
        }
        audio.onChange = { [weak self] connected, gone in
            guard let self else { return }
            for device in gone { self.disconnected(device) }
            for device in connected { self.connected(device) }
        }
    }

    /// Starts or stops each source according to the settings. Cheap: called every tick.
    func reload() {
        let settings = AppSettings.shared
        let wantsPower = settings.notchEventPower || settings.notchEventBattery
        if wantsPower, !power.isRunning { power.start() }
        if !wantsPower, power.isRunning { power.stop() }
        if settings.notchEventAudio, !audio.isRunning { audio.start() }
        if !settings.notchEventAudio, audio.isRunning { audio.stop() }
        for (watcher, wanted) in watchers {
            if wanted, !watcher.isRunning { watcher.start() }
            if !wanted, watcher.isRunning { watcher.stop() }
        }
        if settings.notchEventAccessoryBattery, batteryCheck == nil { startBatteryCheck() }
        if !settings.notchEventAccessoryBattery, batteryCheck != nil {
            batteryCheck?.cancel()
            batteryCheck = nil
        }
    }

    private func forward(_ event: NotchNotification) {
        if event.kind == "output", justConnected.values.contains(where: { Date().timeIntervalSince($0) < 5 }) { return }
        onEvent?(event)
    }

    private func startBatteryCheck() {
        batteryCheck = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 600_000_000_000)
                for device in AudioDeviceWatcher.bluetoothOutputs() {
                    guard let found = await BluetoothAccessory.lookUp(name: device.name), let self else { continue }
                    if let event = SystemEvent.lowAccessory(found, alreadyTold: toldLow.contains(device.uid)) {
                        toldLow.insert(device.uid)
                        onEvent?(event)
                    } else if (found.lowest ?? 100) > SystemEvent.lowAccessoryLevel {
                        toldLow.remove(device.uid)
                    }
                }
            }
        }
    }

    func stop() {
        power.stop()
        audio.stop()
        watchers.forEach { $0.0.stop() }
        batteryCheck?.cancel()
        batteryCheck = nil
        lookups.values.forEach { $0.cancel() }
        lookups = [:]
    }

    // MARK: - Bluetooth audio

    private func connected(_ device: AudioDeviceWatcher.Device) {
        justConnected[device.uid] = Date()
        let guess = BluetoothAccessory.guess(name: device.name)
        let id = Int64(Date().timeIntervalSince1970 * 1000)
        onEvent?(Self.connectedEvent(for: guess, id: id))

        // The model and the battery take a moment to ask for; the same event is shown again,
        // with them, and the island fills in what it did not know.
        lookups[device.uid]?.cancel()
        lookups[device.uid] = Task { [weak self] in
            // The system lists the device a little after the audio does.
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard !Task.isCancelled, let found = await BluetoothAccessory.lookUp(name: device.name),
                  !Task.isCancelled, found != guess
            else { return }
            self?.onEvent?(Self.connectedEvent(for: found, id: id))
        }
    }

    private func disconnected(_ device: AudioDeviceWatcher.Device) {
        lookups[device.uid]?.cancel()
        let accessory = BluetoothAccessory.guess(name: device.name)
        onEvent?(Self.disconnectedEvent(for: accessory, id: Int64(Date().timeIntervalSince1970 * 1000)))
    }

    // MARK: - Pure

    nonisolated static func connectedEvent(for accessory: BluetoothAccessory, id: Int64, now: Date = Date()) -> NotchNotification {
        let battery = accessory.batteryText
        return NotchNotification(
            id: id, bundleID: "com.mycss.lyrics",
            title: accessory.name,
            // The battery fills the line; without it, the model says what it is.
            subtitle: battery.isEmpty ? accessory.model : "",
            body: battery.isEmpty ? tr("Conectado") : battery,
            date: now, symbolName: accessory.symbol,
            accessory: accessory.lowest.map { "\($0) %" } ?? tr("Conectado"),
            tint: "blue", kind: "audio"
        )
    }

    nonisolated static func disconnectedEvent(for accessory: BluetoothAccessory, id: Int64, now: Date = Date()) -> NotchNotification {
        NotchNotification(
            id: id, bundleID: "com.mycss.lyrics",
            title: accessory.name, subtitle: "", body: tr("Dejó de estar conectado a este Mac"),
            date: now, symbolName: accessory.symbol, accessory: tr("Desconectado"), tint: "gray", kind: "audio"
        )
    }
}
