import AVFoundation

/// The voices that read a book aloud: those of the language the books are written in, never Apple's novelty voices,
/// the best quality first.
nonisolated enum BookSpeechVoices {
    /// The speech locale for each language the books are written in.
    private static let speechLocales = [
        "en": "en-US", "da": "da-DK", "de": "de-DE", "es": "es-ES", "fi": "fi-FI", "fr": "fr-FR", "is": "is-IS",
        "it": "it-IT", "ja": "ja-JP", "ko": "ko-KR", "nb": "nb-NO", "pl": "pl-PL", "pt-BR": "pt-BR", "sv": "sv-SE",
        "zh-Hans": "zh-CN", "zh-Hant": "zh-TW",
    ]

    /// The speech locale of the books: they are written in the app's content language, else in English.
    static var bookLocale: String {
        speechLocales[ContentLoader.contentLanguage ?? "en"] ?? "en-US"
    }

    /// The installed voices that speak the books' language, enhanced and premium voices first, at most `limit`.
    static func available(limit: Int = 5) -> [AVSpeechSynthesisVoice] {
        let locale = bookLocale
        return AVSpeechSynthesisVoice.speechVoices()
            .filter { speaks($0, locale) && !$0.voiceTraits.contains(.isNoveltyVoice) }
            .sorted { lhs, rhs in
                lhs.quality.rawValue != rhs.quality.rawValue ? lhs.quality.rawValue > rhs.quality.rawValue : lhs.name < rhs.name
            }
            .prefix(limit)
            .map { $0 }
    }

    /// The names of the available voices, looked up off the main thread.
    @concurrent
    static func names() async -> [String] {
        available().map(\.name)
    }

    /// The voice named `name` when it speaks the books' language, else the system voice for that language, else
    /// English.
    static func voice(named name: String?) -> AVSpeechSynthesisVoice? {
        let locale = bookLocale
        if let name, let chosen = AVSpeechSynthesisVoice.speechVoices().first(where: { $0.name == name && speaks($0, locale) }) {
            return chosen
        }
        return AVSpeechSynthesisVoice(language: locale) ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    /// Whether `voice` speaks the language of `locale`; Chinese also needs the region, which tells the script.
    private static func speaks(_ voice: AVSpeechSynthesisVoice, _ locale: String) -> Bool {
        let spoken = Locale(identifier: voice.language)
        let wanted = Locale(identifier: locale)
        guard spoken.language.languageCode == wanted.language.languageCode else { return false }
        guard wanted.language.languageCode == .chinese else { return true }
        return spoken.region == wanted.region
    }
}
