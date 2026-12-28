import Foundation
import Testing

@testable import Tinycast

@MainActor
struct TranslateTests {
    // MARK: Languages

    @Test func aSwapMovesThePairAndAPinnedSourceBecomesTheTarget() {
        let english = Locale.Language(identifier: "en")
        let german = Locale.Language(identifier: "de")
        let french = Locale.Language(identifier: "fr")

        let pinned = TranslateLanguages.swapped(
            source: english, detected: nil, target: german)
        #expect(pinned.source.minimalIdentifier == "de")
        #expect(pinned.target.minimalIdentifier == "en")

        let detected = TranslateLanguages.swapped(
            source: nil, detected: french, target: german)
        #expect(detected.source.minimalIdentifier == "de")
        #expect(detected.target.minimalIdentifier == "fr")
    }

    @Test func theStoredQuickActionsTargetWinsOverThePreferredLanguage() {
        let english = Locale.Language(identifier: "en-ID")
        let indonesian = Locale.Language(identifier: "id-ID")
        let preferred = [english, indonesian]
        #expect(
            TranslateLanguages.defaultTarget(stored: "", preferred: preferred, ui: english)
                .minimalIdentifier == "id")
        #expect(
            TranslateLanguages.defaultTarget(stored: "de", preferred: preferred, ui: english)
                .minimalIdentifier == "de")
    }

    @Test func countsFollowTheSourceText() {
        #expect(TranslateLanguages.wordCount("one two\nthree") == 3)
        #expect(TranslateLanguages.characterCount("hello") == 5)
    }

    // MARK: Coordinator

    private static func coordinator(
        _ translate: @escaping @MainActor (String, Locale.Language?, Locale.Language) async throws ->
            String
    ) -> TranslateCoordinator {
        TranslateCoordinator(
            defaultTarget: { Locale.Language(identifier: "de") },
            debounce: .zero, translate: translate)
    }

    @Test func aRunWritesTheTranslation() async {
        let coordinator = Self.coordinator { _, _, _ in "Hallo" }
        coordinator.source = "Hello"
        await coordinator.translateNow()
        #expect(coordinator.translation == "Hallo")
        #expect(!coordinator.isTranslating)
        #expect(coordinator.errorMessage == nil)
    }

    @Test func aFailedRunShowsItsMessage() async {
        let coordinator = Self.coordinator { _, _, _ in
            throw TextTranslator.Failure.unsupported
        }
        coordinator.source = "Hello"
        await coordinator.translateNow()
        #expect(coordinator.translation.isEmpty)
        #expect(coordinator.errorMessage != nil)
    }

    @Test func aSwapMovesTheTranslationIntoTheSourceAndFlipsThePair() async {
        let coordinator = Self.coordinator { _, _, _ in "Hallo" }
        coordinator.source = "Hello"
        await coordinator.translateNow()
        coordinator.swap()
        #expect(coordinator.source == "Hallo")
        #expect(coordinator.sourceLanguage?.minimalIdentifier == "de")
        #expect(coordinator.targetLanguage.minimalIdentifier == "en")
    }

    @Test func clearingDropsEverything() {
        let coordinator = Self.coordinator { _, _, _ in "Hallo" }
        coordinator.source = "Hello"
        coordinator.clearSource()
        #expect(coordinator.source.isEmpty)
        #expect(coordinator.translation.isEmpty)
        #expect(coordinator.errorMessage == nil)
    }
}
