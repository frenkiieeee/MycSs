import CoreAudio
import Foundation

/// Hears Bluetooth speakers and headphones connecting and disconnecting (spec 019).
///
/// **No Bluetooth permission is needed**: it does not ask the Bluetooth stack, it listens to
/// the list of audio devices, where a Bluetooth device appears when it connects and goes
/// when it does not. A device that is not audio (a mouse, a keyboard) is not seen.
@MainActor
final class AudioDeviceWatcher {

    struct Device: Equatable, Hashable {
        let uid: String
        let name: String
    }

    /// Called with the devices that appeared and the ones that went.
    var onChange: ((_ connected: [Device], _ gone: [Device]) -> Void)?

    private var known: [String: Device] = [:]
    private var listener: AudioObjectPropertyListenerBlock?
    private var settle: Task<Void, Never>?

    var isRunning: Bool { listener != nil }

    func start() {
        guard listener == nil else { return }
        known = Dictionary(Self.bluetoothOutputs().map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
        var address = Self.address(kAudioHardwarePropertyDevices)
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            MainActor.assumeIsolated { self?.devicesChanged() }
        }
        listener = block
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, DispatchQueue.main, block)
    }

    func stop() {
        if let listener {
            var address = Self.address(kAudioHardwarePropertyDevices)
            AudioObjectRemovePropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, DispatchQueue.main, listener)
        }
        listener = nil
        settle?.cancel()
        known = [:]
    }

    /// A device often shows up in two steps, or twice: the list is read again a moment later.
    private func devicesChanged() {
        settle?.cancel()
        settle = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled, let self else { return }
            let now = Dictionary(Self.bluetoothOutputs().map { ($0.uid, $0) }, uniquingKeysWith: { first, _ in first })
            let (connected, gone) = Self.difference(from: known, to: now)
            known = now
            if !connected.isEmpty || !gone.isEmpty { onChange?(connected, gone) }
        }
    }

    // MARK: - Pure

    nonisolated static func difference(from old: [String: Device], to new: [String: Device]) -> (connected: [Device], gone: [Device]) {
        let connected = new.filter { old[$0.key] == nil }.values.sorted { $0.name < $1.name }
        let gone = old.filter { new[$0.key] == nil }.values.sorted { $0.name < $1.name }
        return (connected, gone)
    }

    // MARK: - CoreAudio

    nonisolated private static func address(
        _ selector: AudioObjectPropertySelector,
        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    /// The Bluetooth devices that can play sound right now.
    nonisolated static func bluetoothOutputs() -> [Device] {
        var address = Self.address(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size) == noErr,
              size > 0
        else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &ids) == noErr
        else { return [] }

        return ids.compactMap { id in
            guard isBluetooth(id), hasOutput(id), let uid = string(id, kAudioDevicePropertyDeviceUID),
                  let name = string(id, kAudioObjectPropertyName)
            else { return nil }
            return Device(uid: uid, name: name)
        }
    }

    nonisolated private static func isBluetooth(_ id: AudioObjectID) -> Bool {
        var address = Self.address(kAudioDevicePropertyTransportType)
        var transport: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &transport) == noErr else { return false }
        return transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE
    }

    nonisolated private static func hasOutput(_ id: AudioObjectID) -> Bool {
        var address = Self.address(kAudioDevicePropertyStreams, scope: kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr && size > 0
    }

    nonisolated private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = Self.address(selector)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr, let value else { return nil }
        return value.takeRetainedValue() as String
    }
}
