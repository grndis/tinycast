import Foundation

/// Pure rules the Translate screen shares; no AppKit, no SwiftUI.
enum TranslateLanguages {
    /// The pair left after a swap. A detected source becomes the target, since it is not pinned.
    static func swapped(
        source: Locale.Language?, detected: Locale.Language?, target: Locale.Language
    ) -> (source: Locale.Language, target: Locale.Language) {
        (source: target, target: source ?? detected ?? target)
    }

    /// The stored Quick Actions target, else the first preferred language that is not the UI's.
    static func defaultTarget(
        stored: String, preferred: [Locale.Language], ui: Locale.Language
    ) -> Locale.Language {
        if !stored.isEmpty { return Locale.Language(identifier: stored) }
        return preferred.first { $0.languageCode != ui.languageCode } ?? ui
    }

    static func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }

    static func characterCount(_ text: String) -> Int { text.count }
}
