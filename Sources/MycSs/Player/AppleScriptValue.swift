import Foundation

/// Reading values out of Apple Event descriptors.
enum AppleScriptValue {

    static func string(_ descriptor: NSAppleEventDescriptor?) -> String {
        descriptor?.stringValue ?? ""
    }

    /// Parses a number that may use a comma as the decimal separator.
    ///
    /// The system locale is `en_ES`, so AppleScript renders `157.53` as
    /// `"157,53"`. Without this the position would silently become 0 and the
    /// karaoke would freeze.
    static func number(_ descriptor: NSAppleEventDescriptor?) -> Double {
        guard let raw = descriptor?.stringValue else { return 0 }
        return Double(raw.replacingOccurrences(of: ",", with: ".")) ?? 0
    }
}

extension AppleScriptValue {

    /// The AppleScript statement for a command. Spotify and Music use the same
    /// words for these four.
    ///
    /// The position is written with a **point**: AppleScript source code always
    /// uses a point, even when the system locale prints results with a comma.
    static func statement(for command: PlayerCommand) -> String {
        switch command {
        case .playPause: return "playpause"
        case .next: return "next track"
        case .previous: return "previous track"
        case .seek(let seconds):
            return "set player position to " + String(format: "%.2f", max(0, seconds))
        case .toggleShuffle, .toggleRepeat:
            return ""  // they differ between the apps: see `body(for:app:)`
        }
    }

    /// What goes inside `tell application`, for a player that has the command.
    static func body(for command: PlayerCommand, app: String) -> String {
        let spotify = app == "Spotify"
        switch command {
        case .toggleShuffle:
            return spotify ? "set shuffling to not shuffling" : "set shuffle enabled to not shuffle enabled"
        case .toggleRepeat:
            // Spotify has one switch; Music cycles off, all and one.
            return spotify
                ? "set repeating to not repeating"
                : "if song repeat is off then\nset song repeat to all\nelse if song repeat is all then\nset song repeat to one\nelse\nset song repeat to off\nend if"
        default:
            return statement(for: command)
        }
    }

    /// Runs a command on the app's own queue, so it never overlaps a reading.
    static func run(_ command: PlayerCommand, app: String, on queue: DispatchQueue) {
        let source = """
        if application "\(app)" is running then
            tell application "\(app)"
        \(body(for: command, app: app))
            end tell
        end if
        """
        queue.async {
            var error: NSDictionary?
            NSAppleScript(source: source)?.executeAndReturnError(&error)
            if let error, (error[NSAppleScript.errorNumber] as? Int) != -600 {
                Log.warn("\(app): command \(command) failed: \(error)")
            }
        }
    }
}
