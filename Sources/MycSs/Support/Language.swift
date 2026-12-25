import SwiftUI

/// The language of the interface (spec 028, ADR 012).
///
/// The texts are written in Spanish in the code, inside `tr("…")`. In English, `tr` looks
/// them up in `Resources/en.lproj/Localizable.strings`. The language can change while the
/// app runs, so nothing keeps a translated text: it is asked for when it is drawn.
enum Language: String {
    case spanish = "es"
    case english = "en"

    /// What the user picks in the settings.
    enum Choice: String, CaseIterable {
        case automatic, spanish, english

        /// Each language is named in itself, so it is found whatever is on screen.
        var title: String {
            switch self {
            case .automatic: return tr("El de la Mac")
            case .spanish: return "Español"
            case .english: return "English"
            }
        }
    }

    /// The one in use. It only changes on the main thread; a text asked for elsewhere in that
    /// very moment comes in either of the two.
    nonisolated(unsafe) private(set) static var current = resolve(DemoFlags.language ?? AppSettings.shared.language, system: systemLanguages)

    /// Changes the language of everything drawn from now on.
    static func use(_ choice: Choice) {
        current = resolve(choice, system: systemLanguages)
        cachedLocale = nil
        // The panels of macOS (open a file, the permissions) take theirs from here, the next
        // time the app starts.
        if choice == .automatic {
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.set([current.rawValue], forKey: "AppleLanguages")
        }
    }

    /// The first of the Mac's languages that MycSs speaks, or else English.
    static func resolve(_ choice: Choice, system: [String]) -> Language {
        switch choice {
        case .spanish: return .spanish
        case .english: return .english
        case .automatic:
            for name in system {
                if name.hasPrefix("es") { return .spanish }
                if name.hasPrefix("en") { return .english }
            }
            return .english
        }
    }

    /// The languages of the Mac, without what this app has set for itself.
    private static var systemLanguages: [String] {
        UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleLanguages"] as? [String]
            ?? Locale.preferredLanguages
    }

    // MARK: - Dates

    nonisolated(unsafe) private static var cachedLocale: Locale?

    /// The user's region and habits with the language of the app, for the names of the days
    /// and the months. (The times on their own follow the Mac.)
    static var locale: Locale {
        if let cachedLocale { return cachedLocale }
        let locale = locale(for: current)
        cachedLocale = locale
        return locale
    }

    static func locale(for language: Language) -> Locale {
        var parts = Locale.Components(locale: .current)
        // The language in here can carry a region of its own («es-MX»): only its name changes.
        parts.region = Locale.current.region.map { Locale.Region($0.identifier) }
        parts.languageComponents = Locale.Language.Components(identifier: language.rawValue)
        return Locale(components: parts)
    }

    // MARK: - The texts

    /// Spanish to English. Read once.
    static let catalog: [String: String] = {
        guard let url = catalogURL, let data = try? Data(contentsOf: url),
              let table = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: String]
        else {
            Log.error("language: the English texts were not found")
            return [:]
        }
        return table
    }()

    /// Inside the app; or, while developing, in the repository (the binary of `.build` is alone).
    private static var catalogURL: URL? {
        let path = "en.lproj/Localizable.strings"
        if let bundled = Bundle.main.resourceURL?.appendingPathComponent(path), FileManager.default.fileExists(atPath: bundled.path) {
            return bundled
        }
        var folder = Bundle.main.bundleURL
        for _ in 0..<5 {
            let file = folder.appendingPathComponent("Resources/" + path)
            if FileManager.default.fileExists(atPath: file.path) { return file }
            folder.deleteLastPathComponent()
        }
        return nil
    }
}

/// A text of the interface with its values still apart: «Quedan %@» and [«5 min»].
struct Phrase: ExpressibleByStringInterpolation {
    var key: String
    var values: [String] = []

    init(stringLiteral value: String) { key = value }

    init(stringInterpolation: Interpolation) {
        key = stringInterpolation.key
        values = stringInterpolation.values
    }

    struct Interpolation: StringInterpolationProtocol {
        var key = ""
        var values: [String] = []

        init(literalCapacity: Int, interpolationCount: Int) {
            key.reserveCapacity(literalCapacity + interpolationCount * 2)
        }

        mutating func appendLiteral(_ literal: String) { key += literal }

        mutating func appendInterpolation(_ value: some Any) {
            key += "%@"
            values.append(String(describing: value))
        }
    }

    func text(in language: Language, context: String? = nil) -> String {
        var template = key
        if language == .english {
            let special = context.flatMap { Language.catalog["\(key)#\($0)"] }
            template = special ?? Language.catalog[key] ?? key
        }
        return Self.fill(template, with: values)
    }

    /// Puts the values in their places, in order (`%@`) or by number (`%2$@`).
    static func fill(_ template: String, with values: [String]) -> String {
        guard !values.isEmpty else { return template }
        var out = "", rest = Substring(template), next = 0
        while let mark = rest.firstIndex(of: "%") {
            out += rest[..<mark]
            rest = rest[rest.index(after: mark)...]
            if rest.first == "@" {
                if values.indices.contains(next) { out += values[next] }
                next += 1
                rest = rest.dropFirst()
            } else if let digit = rest.first?.wholeNumberValue, rest.dropFirst().hasPrefix("$@") {
                if values.indices.contains(digit - 1) { out += values[digit - 1] }
                rest = rest.dropFirst(3)
            } else {
                out += "%"
            }
        }
        return out + rest
    }
}

/// A text of the interface, in the language in use. Write it in Spanish; the English goes in
/// `Resources/en.lproj/Localizable.strings` (`scripts/check-strings.py` says what is missing).
///
/// - Parameter context: only when one Spanish text needs two in English; its key there is
///   `"text#context"`.
func tr(_ phrase: Phrase, context: String? = nil) -> String {
    phrase.text(in: Language.current, context: context)
}

extension Text {
    /// A translated text with bold (`**like this**`).
    init(rich phrase: Phrase) {
        let text = tr(phrase)
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        self.init((try? AttributedString(markdown: text, options: options)) ?? AttributedString(text))
    }
}
