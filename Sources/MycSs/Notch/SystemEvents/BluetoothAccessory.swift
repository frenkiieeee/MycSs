import AppKit
import Foundation

/// What a Bluetooth audio device is, for the notch to say it (spec 019): the model of the
/// AirPods, the right symbol, and the battery of each earbud and of the case.
struct BluetoothAccessory: Equatable {
    var name: String
    /// "AirPods Pro (2.ª gen.)", or empty when it is not known.
    var model: String = ""
    var symbol: String
    var isAirPods = false
    var left: Int?
    var right: Int?
    var caseLevel: Int?
    /// A device with a single battery (a speaker, a headset).
    var single: Int?

    /// The lowest battery of the device, which is the one worth showing.
    var lowest: Int? { [left, right, single].compactMap { $0 }.min() }

    /// The battery line: "Izq. 100 % · Der. 98 % · Estuche 85 %".
    var batteryText: String {
        var parts: [String] = []
        if let left { parts.append(tr("Izq. \(left) %")) }
        if let right { parts.append(tr("Der. \(right) %")) }
        if let caseLevel { parts.append(tr("Estuche \(caseLevel) %")) }
        if let single, left == nil, right == nil { parts.append(tr("Batería \(single) %")) }
        return parts.joined(separator: " · ")
    }

    // MARK: - From the name

    /// What can be said at once, from the name alone; the system's report refines it.
    static func guess(name: String) -> BluetoothAccessory {
        let lower = name.lowercased()
        var accessory = BluetoothAccessory(name: name, symbol: "headphones")
        if lower.contains("airpods max") {
            accessory.symbol = "airpodsmax"; accessory.model = "AirPods Max"; accessory.isAirPods = true
        } else if lower.contains("airpods pro") {
            accessory.symbol = "airpodspro"; accessory.model = "AirPods Pro"; accessory.isAirPods = true
        } else if lower.contains("airpods") {
            accessory.symbol = "airpods"; accessory.model = "AirPods"; accessory.isAirPods = true
        } else if lower.contains("beats") {
            accessory.symbol = "beats.headphones"
        } else if lower.contains("homepod") {
            accessory.symbol = "homepod.fill"
        } else if ["speaker", "altavoz", "jbl", "bose", "sonos", "soundcore", "marshall", "boom", "echo", "sound"]
                    .contains(where: lower.contains) {
            accessory.symbol = "hifispeaker.fill"
        } else if lower.contains("car") || lower.contains("coche") {
            accessory.symbol = "car.fill"
        }
        return accessory
    }

    // MARK: - From the system's report

    /// Apple's own products, by the id the system reports (vendor 0x004C).
    private static var apple: [String: (model: String, symbol: String)] { [
        "0x2002": ("AirPods", "airpods"),
        "0x200F": (tr("AirPods (2.ª gen.)"), "airpods"),
        "0x2013": (tr("AirPods (3.ª gen.)"), "airpods.gen3"),
        "0x2019": (tr("AirPods (4.ª gen.)"), "airpods.gen4"),
        "0x201B": (tr("AirPods 4 con cancelación"), "airpods.gen4"),
        "0x200E": ("AirPods Pro", "airpodspro"),
        "0x2014": (tr("AirPods Pro (2.ª gen.)"), "airpodspro"),
        "0x2024": (tr("AirPods Pro (2.ª gen., USB-C)"), "airpodspro"),
        "0x2027": (tr("AirPods Pro (3.ª gen.)"), "airpodspro"),
        "0x200A": ("AirPods Max", "airpodsmax"),
        "0x201F": ("AirPods Max (USB-C)", "airpodsmax"),
    ] }

    /// Refines `guess` with what `system_profiler SPBluetoothDataType -json` says about the
    /// connected device of this name. `nil` when it is not in the report.
    static func parse(profiler data: Data, name: String) -> BluetoothAccessory? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sections = root["SPBluetoothDataType"] as? [[String: Any]],
              let connected = sections.first?["device_connected"] as? [[String: Any]]
        else { return nil }

        for entry in connected {
            guard let info = entry[name] as? [String: Any] else { continue }
            var accessory = guess(name: name)
            if let product = info["device_productID"] as? String,
               (info["device_vendorID"] as? String)?.uppercased() == "0X004C" {
                let key = "0x" + product.uppercased().replacingOccurrences(of: "0X", with: "")
                if let known = apple.first(where: { $0.key.uppercased() == key.uppercased() })?.value {
                    accessory.model = known.model
                    accessory.symbol = known.symbol
                    accessory.isAirPods = known.model.hasPrefix("AirPods")
                }
            }
            func level(_ key: String) -> Int? {
                guard let text = info[key] as? String else { return nil }
                return Int(text.filter(\.isNumber))
            }
            accessory.left = level("device_batteryLevelLeft")
            accessory.right = level("device_batteryLevelRight")
            accessory.caseLevel = level("device_batteryLevelCase")
            accessory.single = level("device_batteryLevelMain") ?? level("device_batteryLevel")
            return accessory
        }
        return nil
    }

    /// Asks the system, off the main thread. It takes a second or two, so the notch shows
    /// what it knows first and this fills in the rest.
    static func lookUp(name: String, timeout: TimeInterval = 8) async -> BluetoothAccessory? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
                process.arguments = ["SPBluetoothDataType", "-json"]
                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = FileHandle.nullDevice
                do { try process.run() } catch {
                    continuation.resume(returning: nil)
                    return
                }
                let watchdog = DispatchWorkItem { if process.isRunning { process.terminate() } }
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: watchdog)
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                watchdog.cancel()
                continuation.resume(returning: parse(profiler: data, name: name))
            }
        }
    }
}
