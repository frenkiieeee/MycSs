import AppKit
import CoreAudio
import Foundation
import IOKit
import IOKit.hid
import Network

/// One thing of the Mac the notch can tell about (spec 022). None of them needs a
/// permission, and each says nothing about how things are when it starts, only about
/// what changes.
@MainActor
protocol SystemWatcher: AnyObject {
    var onEvent: ((NotchNotification) -> Void)? { get set }
    var isRunning: Bool { get }
    func start()
    func stop()
}

// MARK: - Audio output and microphone

@MainActor
private func audioAddress(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
    AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
}

@MainActor
private func defaultDevice(_ selector: AudioObjectPropertySelector) -> AudioObjectID? {
    var address = audioAddress(selector)
    var id = AudioObjectID(0)
    var size = UInt32(MemoryLayout<AudioObjectID>.size)
    guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr, id != 0
    else { return nil }
    return id
}

@MainActor
private func audioName(_ id: AudioObjectID) -> String? {
    var address = audioAddress(kAudioObjectPropertyName)
    var value: Unmanaged<CFString>?
    var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
    guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr, let value else { return nil }
    return value.takeRetainedValue() as String
}

/// A CoreAudio property listener that can be taken away again.
@MainActor
private final class AudioListener {
    private let object: AudioObjectID
    private var address: AudioObjectPropertyAddress
    private let block: AudioObjectPropertyListenerBlock

    init(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, changed: @escaping @MainActor () -> Void) {
        self.object = object
        self.address = audioAddress(selector)
        self.block = { _, _ in MainActor.assumeIsolated { changed() } }
        AudioObjectAddPropertyListenerBlock(object, &address, DispatchQueue.main, block)
    }

    func remove() {
        AudioObjectRemovePropertyListenerBlock(object, &address, DispatchQueue.main, block)
    }
}

/// The sound going somewhere else: the speakers, headphones, a screen.
@MainActor
final class OutputWatcher: SystemWatcher {
    var onEvent: ((NotchNotification) -> Void)?
    private var listener: AudioListener?
    private var last: AudioObjectID?
    private var settle: Task<Void, Never>?

    var isRunning: Bool { listener != nil }

    func start() {
        guard listener == nil else { return }
        last = defaultDevice(kAudioHardwarePropertyDefaultOutputDevice)
        listener = AudioListener(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice) { [weak self] in
            self?.changed()
        }
    }

    func stop() {
        listener?.remove()
        listener = nil
        settle?.cancel()
    }

    /// It can change twice in a moment while a device settles: read a little later.
    private func changed() {
        settle?.cancel()
        settle = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 700_000_000)
            guard !Task.isCancelled, let self, let now = defaultDevice(kAudioHardwarePropertyDefaultOutputDevice),
                  now != last, let name = audioName(now)
            else { return }
            last = now
            onEvent?(SystemEvent.output(name: name))
        }
    }
}

/// Some app recording from the microphone.
@MainActor
final class MicrophoneWatcher: SystemWatcher {
    var onEvent: ((NotchNotification) -> Void)?
    private var deviceListener: AudioListener?
    private var runningListener: AudioListener?
    private var device: AudioObjectID?
    private var inUse = false
    private var settle: Task<Void, Never>?

    var isRunning: Bool { deviceListener != nil }

    func start() {
        guard deviceListener == nil else { return }
        deviceListener = AudioListener(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultInputDevice) { [weak self] in
            self?.follow()
        }
        follow()
        inUse = running()
    }

    func stop() {
        deviceListener?.remove()
        runningListener?.remove()
        deviceListener = nil
        runningListener = nil
        settle?.cancel()
        device = nil
    }

    private func follow() {
        runningListener?.remove()
        runningListener = nil
        device = defaultDevice(kAudioHardwarePropertyDefaultInputDevice)
        guard let device else { return }
        runningListener = AudioListener(device, kAudioDevicePropertyDeviceIsRunningSomewhere) { [weak self] in
            self?.changed()
        }
    }

    private func running() -> Bool {
        guard let device else { return false }
        var address = audioAddress(kAudioDevicePropertyDeviceIsRunningSomewhere)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr && value != 0
    }

    private func changed() {
        settle?.cancel()
        settle = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled, let self else { return }
            let now = running()
            guard now != inUse else { return }
            inUse = now
            onEvent?(SystemEvent.microphone(inUse: now))
        }
    }
}

// MARK: - Mice and keyboards

/// USB and Bluetooth mice, keyboards and trackpads, from the I/O registry (reading it
/// needs no permission, unlike reading what they type).
@MainActor
final class InputDeviceWatcher: SystemWatcher {
    var onEvent: ((NotchNotification) -> Void)?
    private var port: IONotificationPortRef?
    private var iterators: [io_iterator_t] = []
    /// What is there, by registry id, to name it when it goes.
    private var known: [UInt64: (kind: SystemEvent.InputDevice, name: String)] = [:]
    private var recent: [String: Date] = [:]

    var isRunning: Bool { port != nil }

    func start() {
        guard port == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        self.port = port
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .commonModes)
        let context = Unmanaged.passUnretained(self).toOpaque()

        var added: io_iterator_t = 0
        IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, IOServiceMatching(kIOHIDDeviceKey), { context, iterator in
            guard let context else { return }
            let watcher = Unmanaged<InputDeviceWatcher>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.arrived(iterator, announce: true) }
        }, context, &added)
        arrived(added, announce: false)

        var removed: io_iterator_t = 0
        IOServiceAddMatchingNotification(port, kIOTerminatedNotification, IOServiceMatching(kIOHIDDeviceKey), { context, iterator in
            guard let context else { return }
            let watcher = Unmanaged<InputDeviceWatcher>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { watcher.left(iterator) }
        }, context, &removed)
        left(removed)
        iterators = [added, removed]
    }

    func stop() {
        iterators.forEach { IOObjectRelease($0) }
        iterators = []
        if let port { IONotificationPortDestroy(port) }
        port = nil
        known = [:]
    }

    private func arrived(_ iterator: io_iterator_t, announce: Bool) {
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            func property(_ key: String) -> Any? {
                IORegistryEntryCreateCFProperty(service, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
            }
            let name = property(kIOHIDProductKey) as? String ?? ""
            let transport = property(kIOHIDTransportKey) as? String ?? ""
            guard !name.isEmpty, SystemEvent.InputDevice.isExternal(transport: transport),
                  let kind = SystemEvent.InputDevice.from(
                    page: property(kIOHIDPrimaryUsagePageKey) as? Int ?? 0,
                    usage: property(kIOHIDPrimaryUsageKey) as? Int ?? 0, name: name)
            else { continue }
            var id: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(service, &id)
            known[id] = (kind, name)
            if announce, isNew(name + "+") { onEvent?(SystemEvent.input(kind, name: name, connected: true)) }
        }
    }

    private func left(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var id: UInt64 = 0
            IORegistryEntryGetRegistryEntryID(service, &id)
            guard let device = known.removeValue(forKey: id), isNew(device.name + "-") else { continue }
            onEvent?(SystemEvent.input(device.kind, name: device.name, connected: false))
        }
    }

    /// One device shows up as several interfaces at once: said once.
    private func isNew(_ key: String) -> Bool {
        let now = Date()
        defer { recent[key] = now }
        return now.timeIntervalSince(recent[key] ?? .distantPast) > 3
    }
}

// MARK: - Drives and displays

/// Disks that are not the Mac's own being mounted and ejected.
@MainActor
final class DriveWatcher: SystemWatcher {
    var onEvent: ((NotchNotification) -> Void)?
    private var observers: [NSObjectProtocol] = []
    private var external: [String: String] = [:]

    var isRunning: Bool { !observers.isEmpty }

    func start() {
        guard observers.isEmpty else { return }
        for url in FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil) ?? [] {
            if let name = Self.externalName(url) { external[url.path] = name }
        }
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let url = note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL else { return }
                let mounted = note.name == NSWorkspace.didMountNotification
                MainActor.assumeIsolated { self?.changed(url, mounted: mounted) }
            })
        }
    }

    func stop() {
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
        observers = []
        external = [:]
    }

    private func changed(_ url: URL, mounted: Bool) {
        if mounted {
            guard let name = Self.externalName(url) else { return }
            external[url.path] = name
            onEvent?(SystemEvent.drive(name: name, mounted: true))
        } else if let name = external.removeValue(forKey: url.path) {
            // Once ejected it cannot be asked about any more, so it was remembered.
            onEvent?(SystemEvent.drive(name: name, mounted: false))
        }
    }

    private static func externalName(_ url: URL) -> String? {
        let values = try? url.resourceValues(forKeys: [.volumeIsInternalKey, .volumeNameKey, .volumeIsBrowsableKey])
        guard values?.volumeIsInternal == false, values?.volumeIsBrowsable == true else { return nil }
        return values?.volumeName
    }
}

/// A monitor plugged in or taken out.
@MainActor
final class DisplayWatcher: SystemWatcher {
    var onEvent: ((NotchNotification) -> Void)?
    private var observer: NSObjectProtocol?
    private var known: [CGDirectDisplayID: String] = [:]

    var isRunning: Bool { observer != nil }

    func start() {
        guard observer == nil else { return }
        known = Self.screens()
        observer = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.changed() }
        }
    }

    func stop() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        known = [:]
    }

    private func changed() {
        let now = Self.screens()
        // With the lid closed or the screens asleep the list is empty for a moment.
        guard !now.isEmpty else { return }
        for (id, name) in now where known[id] == nil { onEvent?(SystemEvent.display(name: name, connected: true)) }
        for (id, name) in known where now[id] == nil { onEvent?(SystemEvent.display(name: name, connected: false)) }
        known = now
    }

    private static func screens() -> [CGDirectDisplayID: String] {
        var result: [CGDirectDisplayID: String] = [:]
        for screen in NSScreen.screens {
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { continue }
            result[number.uint32Value] = screen.localizedName
        }
        return result
    }
}

// MARK: - Internet

/// The connection lost and back. It waits a few seconds before saying it, so changing
/// from one network to another says nothing.
@MainActor
final class NetworkWatcher: SystemWatcher {
    var onEvent: ((NotchNotification) -> Void)?
    private var monitor: NWPathMonitor?
    private var online: Bool?
    private var settle: Task<Void, Never>?

    var isRunning: Bool { monitor != nil }

    func start() {
        guard monitor == nil else { return }
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let up = path.status == .satisfied
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.changed(up) } }
        }
        monitor.start(queue: DispatchQueue.global(qos: .utility))
        self.monitor = monitor
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
        settle?.cancel()
        online = nil
    }

    private func changed(_ up: Bool) {
        guard online != nil else {
            online = up
            return
        }
        settle?.cancel()
        settle = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled, let self, up != online else { return }
            online = up
            onEvent?(SystemEvent.network(online: up))
        }
    }
}
