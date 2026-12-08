import AVFoundation
import AppKit
import Observation

/// The Translate screen's state: the text, the pair, one cancellable run and the speech voice.
@MainActor
@Observable
final class TranslateCoordinator {
    var source = ""
    private(set) var translation = ""
    private(set) var sourceLanguage: Locale.Language?
    private(set) var targetLanguage: Locale.Language
    private(set) var detectedLanguage: Locale.Language?
    private(set) var languages: [Locale.Language] = []
    private(set) var isTranslating = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let defaultTarget: () -> Locale.Language
    @ObservationIgnored private let translate:
        @MainActor (String, Locale.Language?, Locale.Language) async throws -> String
    @ObservationIgnored private let debounce: Duration
    @ObservationIgnored private let onHide: () -> Void
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var languageLoad: Task<Void, Never>?
    @ObservationIgnored private var runID = UUID()
    @ObservationIgnored private let speech = AVSpeechSynthesizer()

    init(
        defaultTarget: @escaping () -> Locale.Language,
        debounce: Duration = .milliseconds(500),
        translate: @escaping @MainActor (String, Locale.Language?, Locale.Language) async throws ->
            String = { try await TextTranslator.translate($0, from: $1, to: $2) },
        onHide: @escaping () -> Void = {}
    ) {
        self.defaultTarget = defaultTarget
        self.debounce = debounce
        self.translate = translate
        self.onHide = onHide
        targetLanguage = defaultTarget()
    }

    var sourceTitle: String {
        if let sourceLanguage { return TextTranslator.displayName(of: sourceLanguage) }
        if let detectedLanguage {
            return "\(TextTranslator.displayName(of: detectedLanguage)) (\(String(localized: "Detected")))"
        }
        return String(localized: "Detect Language")
    }

    var targetTitle: String { TextTranslator.displayName(of: targetLanguage) }

    var countLabel: String {
        let words = TranslateLanguages.wordCount(source)
        let characters = TranslateLanguages.characterCount(source)
        return "\(words) \(String(localized: "Words")) · \(characters) \(String(localized: "Characters"))"
    }

    /// A fresh presentation: no text, the default pair and the framework's languages.
    func prepare() {
        cancel()
        source = ""
        translation = ""
        sourceLanguage = nil
        targetLanguage = defaultTarget()
        detectedLanguage = nil
        errorMessage = nil
        loadLanguages()
    }

    func loadLanguages() {
        guard languages.isEmpty, languageLoad == nil else { return }
        languageLoad = Task { [weak self] in
            let offered = await TextTranslator.supportedLanguages()
            guard let self else { return }
            self.languages = offered
            self.languageLoad = nil
            if !offered.contains(where: { $0.isEquivalent(to: self.targetLanguage) }) {
                self.languages.insert(self.targetLanguage, at: 0)
            }
        }
    }

    func sourceChanged() {
        schedule()
    }

    func setSourceLanguage(_ language: Locale.Language?) {
        guard sourceLanguage != language else { return }
        sourceLanguage = language
        schedule(immediately: true)
    }

    func setTargetLanguage(_ language: Locale.Language) {
        guard !targetLanguage.isEquivalent(to: language) else { return }
        targetLanguage = language
        schedule(immediately: true)
    }

    func swap() {
        let next = TranslateLanguages.swapped(
            source: sourceLanguage, detected: detectedLanguage, target: targetLanguage)
        if !translation.isEmpty {
            source = translation
            translation = ""
        }
        sourceLanguage = next.source
        targetLanguage = next.target
        detectedLanguage = nil
        schedule(immediately: true)
    }

    func clearSource() {
        cancel()
        source = ""
        translation = ""
        detectedLanguage = nil
        errorMessage = nil
    }

    func copyTranslation() {
        guard !translation.isEmpty else { return }
        Paster.copyString(translation)
    }

    func copySource() {
        guard !source.isEmpty else { return }
        Paster.copyString(source)
    }

    func pasteKeepingWindowOpen(into app: NSRunningApplication?) {
        guard !translation.isEmpty else { return }
        Paster.pasteStringInPlace(translation, into: app)
    }

    func paste(to app: NSRunningApplication?) {
        guard !translation.isEmpty else { return }
        Paster.pasteString(translation, previousApp: app)
    }

    func speakSource() {
        speak(source, language: sourceLanguage ?? detectedLanguage)
    }

    func speakTranslation() {
        speak(translation, language: targetLanguage)
    }

    func stopSpeaking() {
        speech.stopSpeaking(at: .immediate)
    }

    func applyEnabled(_ enabled: Bool) {
        guard !enabled else { return }
        cancel()
        stopSpeaking()
        onHide()
    }

    private func speak(_ text: String, language: Locale.Language?) {
        guard !text.isEmpty else { return }
        speech.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        if let language, let voice = AVSpeechSynthesisVoice(language: language.minimalIdentifier) {
            utterance.voice = voice
        }
        speech.speak(utterance)
    }

    private func schedule(immediately: Bool = false) {
        cancel()
        guard !source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            translation = ""
            detectedLanguage = nil
            errorMessage = nil
            isTranslating = false
            return
        }
        task = Task { [weak self, debounce] in
            if !immediately, debounce > .zero {
                try? await Task.sleep(for: debounce)
            }
            guard !Task.isCancelled else { return }
            await self?.translateNow()
        }
    }

    /// Internal for tests: run one translation without waiting out the debounce.
    func translateNow() async {
        let text = source
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            translation = ""
            return
        }
        let id = UUID()
        runID = id
        isTranslating = true
        errorMessage = nil
        defer { if runID == id { isTranslating = false } }
        do {
            let result = try await translate(text, sourceLanguage, targetLanguage)
            guard runID == id, text == source else { return }
            translation = result
            if sourceLanguage == nil {
                detectedLanguage = TextTranslator.detectedLanguage(of: text)
            }
        } catch is CancellationError {
            return
        } catch {
            guard runID == id, text == source else { return }
            translation = ""
            errorMessage = error.localizedDescription
        }
    }

    private func cancel() {
        task?.cancel()
        task = nil
        runID = UUID()
        isTranslating = false
    }
}
