import Foundation

/// What the update check remembers (spec 026).
extension AppSettings {

    /// Ask GitHub once a day.
    var updateCheckAutomatic: Bool {
        get { defaults.object(forKey: SettingKey.updateCheckAutomatic) as? Bool ?? true }
        set { defaults.set(newValue, forKey: SettingKey.updateCheckAutomatic) }
    }

    var updateLastCheck: Date? {
        get { defaults.object(forKey: SettingKey.updateLastCheck) as? Date }
        set { defaults.set(newValue, forKey: SettingKey.updateLastCheck) }
    }

    /// The version the notch already told about.
    var updateToldVersion: String {
        get { defaults.object(forKey: SettingKey.updateToldVersion) as? String ?? "" }
        set { defaults.set(newValue, forKey: SettingKey.updateToldVersion) }
    }

    /// The newer release found last, so it is still offered after restarting.
    var updateFound: UpdateChecker.Release? {
        get {
            guard let parts = defaults.object(forKey: SettingKey.updateFound) as? [String: String],
                  let version = parts["version"], let page = parts["page"].flatMap(URL.init(string:))
            else { return nil }
            return .init(version: version, page: page, download: parts["download"].flatMap(URL.init(string:)))
        }
        set {
            var parts: [String: String]?
            if let newValue {
                parts = ["version": newValue.version, "page": newValue.page.absoluteString]
                parts?["download"] = newValue.download?.absoluteString
            }
            defaults.set(parts, forKey: SettingKey.updateFound)
        }
    }
}
