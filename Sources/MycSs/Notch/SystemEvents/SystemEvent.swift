import Foundation

/// What the Mac says, as the notification the notch shows (specs 019 and 022). Pure.
enum SystemEvent {

    static func make(
        _ kind: String, title: String, body: String, symbol: String, tint: String,
        accessory: String = "", now: Date = Date()
    ) -> NotchNotification {
        NotchNotification(
            id: Int64(now.timeIntervalSince1970 * 1000), bundleID: "com.mycss.lyrics",
            title: title, subtitle: "", body: body, date: now,
            symbolName: symbol, accessory: accessory, tint: tint, kind: kind
        )
    }

    /// The battery crossing 20 % or 10 % on the way down, without the charger.
    static func lowBattery(from old: PowerState?, to new: PowerState) -> NotchNotification? {
        guard let old, !new.onAC else { return nil }
        for level in [10, 20] where old.percent > level && new.percent <= level {
            return make(
                "battery", title: tr("Batería baja"), body: tr("Conecta el cargador"),
                symbol: level == 10 ? "battery.0percent" : "battery.25percent",
                tint: "amber", accessory: "\(new.percent) %"
            )
        }
        return nil
    }

    /// Headphones about to run out: told once, again only after they went up.
    static func lowAccessory(_ accessory: BluetoothAccessory, alreadyTold: Bool) -> NotchNotification? {
        guard !alreadyTold, let level = accessory.lowest, level <= lowAccessoryLevel else { return nil }
        return make(
            "accessory", title: accessory.name, body: tr("Le queda poca batería"),
            symbol: accessory.symbol, tint: "amber", accessory: "\(level) %"
        )
    }
    static let lowAccessoryLevel = 15

    /// The kind of thing a USB or Bluetooth input device is, from its HID usage.
    enum InputDevice: String {
        case mouse, keyboard, trackpad

        /// «Ratón conectado», «Ratón desconectado».
        func text(connected: Bool) -> String {
            switch self {
            case .mouse: return connected ? tr("Ratón conectado") : tr("Ratón desconectado")
            case .keyboard: return connected ? tr("Teclado conectado") : tr("Teclado desconectado")
            case .trackpad: return connected ? tr("Trackpad conectado") : tr("Trackpad desconectado")
            }
        }

        var symbol: String {
            switch self {
            case .mouse: return "computermouse.fill"
            case .keyboard: return "keyboard.fill"
            case .trackpad: return "rectangle.and.hand.point.up.left.fill"
            }
        }

        static func from(page: Int, usage: Int, name: String) -> InputDevice? {
            if name.lowercased().contains("trackpad") { return .trackpad }
            switch (page, usage) {
            case (1, 2): return .mouse
            case (1, 6): return .keyboard
            case (13, 5): return .trackpad
            default: return nil
            }
        }

        /// Only what was plugged in or paired: the Mac's own are on an internal bus.
        static func isExternal(transport: String) -> Bool {
            ["usb", "bluetooth", "bluetoothlowenergy", "bluetooth low energy"].contains(transport.lowercased())
        }
    }

    static func input(_ device: InputDevice, name: String, connected: Bool) -> NotchNotification {
        make(
            "input", title: name, body: device.text(connected: connected),
            symbol: device.symbol, tint: connected ? "blue" : "gray",
            accessory: connected ? tr("Conectado") : tr("Desconectado")
        )
    }

    static func drive(name: String, mounted: Bool) -> NotchNotification {
        make(
            "drive", title: name, body: mounted ? tr("Disco conectado") : tr("Disco expulsado"),
            symbol: "externaldrive.fill", tint: mounted ? "blue" : "gray",
            accessory: mounted ? tr("Conectado") : tr("Expulsado")
        )
    }

    static func display(name: String, connected: Bool) -> NotchNotification {
        make(
            "display", title: name, body: connected ? tr("Pantalla conectada") : tr("Pantalla desconectada"),
            symbol: "display", tint: connected ? "blue" : "gray",
            accessory: connected ? tr("Conectada") : tr("Desconectada")
        )
    }

    static func network(online: Bool) -> NotchNotification {
        make(
            "network", title: online ? tr("Internet recuperado") : tr("Sin internet"),
            body: online ? tr("Vuelve a haber conexión") : tr("Se perdió la conexión"),
            symbol: online ? "wifi" : "wifi.slash", tint: online ? "green" : "amber"
        )
    }

    static func output(name: String) -> NotchNotification {
        make("output", title: name, body: tr("Salida de audio"), symbol: "speaker.wave.2.fill", tint: "blue")
    }

    static func microphone(inUse: Bool) -> NotchNotification {
        make(
            "microphone", title: inUse ? tr("Micrófono en uso") : tr("Micrófono libre"),
            body: inUse ? tr("Una app te está escuchando") : tr("Nadie lo está usando"),
            symbol: inUse ? "mic.fill" : "mic.slash.fill", tint: inUse ? "amber" : "gray"
        )
    }
}
