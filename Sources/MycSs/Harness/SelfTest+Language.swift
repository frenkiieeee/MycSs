import Foundation

/// Checks of spec 028: which language is used, how a text gets its values and its English,
/// and that the dates follow the language. `scripts/check-strings.py` checks the texts themselves.
extension SelfTest {

    private static func check028(_ ok: Bool, _ what: String) {
        print(ok ? "  OK: \(what)" : "  !! FAIL: \(what)")
    }

    @MainActor
    static func testLanguage() {
        print("\n-- Spanish and English (spec 028) --")

        // Which one.
        func automatic(_ system: [String]) -> Language { Language.resolve(.automatic, system: system) }
        check028(automatic(["es-ES", "en-GB"]) == .spanish && automatic(["en-ES", "es-ES"]) == .english,
                 "the first language of the Mac that MycSs speaks is the one used")
        check028(automatic(["fr-FR", "es-MX"]) == .spanish && automatic(["ja-JP"]) == .english && automatic([]) == .english,
                 "with none of the two, English")
        check028(Language.resolve(.spanish, system: ["en-US"]) == .spanish && Language.resolve(.english, system: ["es-ES"]) == .english,
                 "what is chosen in the settings wins")

        // The texts.
        check028(Language.catalog.count > 500, "the English texts are found (\(Language.catalog.count))")
        let name = "Ana %@"
        let phrase: Phrase = "Esta canción: \(name) s"
        check028(phrase.key == "Esta canción: %@ s" && phrase.text(in: .spanish) == "Esta canción: Ana %@ s",
                 "a value goes in its place, and one with a % does not break it")
        check028(phrase.text(in: .english) == "This song: Ana %@ s", "and in English too")
        check028(Phrase.fill("%2$@ of %1$@, 100 %", with: ["May", "5"]) == "5 of May, 100 %",
                 "English can put the values in another order")
        check028(Phrase(stringLiteral: "Inicio").text(in: .english, context: "sesión") != Phrase(stringLiteral: "Inicio").text(in: .english),
                 "one Spanish text can have two in English")
        check028(Phrase(stringLiteral: "sin traducir").text(in: .english) == "sin traducir",
                 "a text without English shows in Spanish, not empty")

        // The dates.
        let day = Date(timeIntervalSince1970: 1_798_200_000) // 25 December 2026, at noon.
        func month(_ language: Language) -> String {
            day.formatted(.dateTime.month(.wide).locale(Language.locale(for: language))).lowercased()
        }
        check028(month(.spanish) == "diciembre" && month(.english) == "december", "the months are in the language of the app")
        check028(Language.locale(for: .spanish).region == Locale.current.region, "with the region of the Mac")
    }
}
