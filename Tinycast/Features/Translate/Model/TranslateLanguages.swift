import Foundation

/// Pure rules the Translate screen shares; no AppKit, no SwiftUI.
enum TranslateLanguages {
    /// The pair left after a swap. A detected source becomes the target, since it is not pinned.
    static func swapped(
        source: Locale.Language?, detected: Locale.Language?, target: Locale.Language
    ) -> (source: Locale.Language, target: Locale.Language) {
        (source: target, target: source ?? detected ?? target)
    }

    /// The stored Quick Actions target, or the Mac's own language.
    static func defaultTarget(stored: String, system: Locale.Language) -> Locale.Language {
        stored.isEmpty ? system : Locale.Language(identifier: stored)
    }

    static func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }

    static func characterCount(_ text: String) -> Int { text.count }
}
