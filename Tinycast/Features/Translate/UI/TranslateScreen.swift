import SwiftUI

/// The two-pane Translate screen: source left, translation right, language menus above each.
@MainActor
struct TranslateScreen: PaletteScreen {
    struct Row: Identifiable { let id: String }

    let coordinator: TranslateCoordinator
    let core: AppCore
    let onBack: () -> Void

    var rows: [Row] { [] }
    var primaryActionTitle: String { String(localized: "Copy Translation") }
    let hidesSearchField = true
    let actsWithoutRows = true

    func ownsVerticalKeys(at selection: Int) -> Bool { true }

    func hasPrimaryAction(at selection: Int) -> Bool { !coordinator.translation.isEmpty }
    func isPrimaryActionEnabled(at selection: Int) -> Bool { !coordinator.translation.isEmpty }
    func hasActions(at selection: Int) -> Bool {
        !coordinator.source.isEmpty || !coordinator.translation.isEmpty
    }

    func activate(at selection: Int) {
        coordinator.copyTranslation()
    }

    func secondary(at selection: Int) -> Bool { false }

    func pasteKeepingWindowOpen(at selection: Int) -> Bool {
        guard !coordinator.translation.isEmpty else { return false }
        coordinator.pasteKeepingWindowOpen(into: core.paletteCoordinator.targetApp)
        return true
    }

    func actions(at selection: Int) -> PopoverMenuContent? {
        guard hasActions(at: selection) else { return nil }
        return PopoverMenuContent(items: [
            PopoverMenuItem(
                title: String(localized: "Copy Translation"), systemImage: "doc.on.doc",
                isEnabled: !coordinator.translation.isEmpty
            ) { coordinator.copyTranslation() },
            PopoverMenuItem(
                title: String(localized: "Copy Source"), systemImage: "doc.text",
                isEnabled: !coordinator.source.isEmpty
            ) { coordinator.copySource() },
            PopoverMenuItem(
                title: String(localized: "Paste to Active App"),
                systemImage: "arrow.right.doc.on.clipboard",
                isEnabled: !coordinator.translation.isEmpty,
                startsSection: true
            ) { coordinator.paste(to: core.paletteCoordinator.targetApp) },
            PopoverMenuItem(
                title: String(localized: "Swap Languages"),
                systemImage: "arrow.left.arrow.right"
            ) { coordinator.swap() },
        ])
    }

    func escape() -> Bool {
        guard !coordinator.source.isEmpty else { return false }
        coordinator.clearSource()
        return true
    }

    func body(selection: Int, scroll: ScrollIntent) -> AnyView {
        AnyView(TranslateView(coordinator: coordinator, core: core, onBack: onBack))
    }
}

private struct TranslateView: View {
    @Bindable var coordinator: TranslateCoordinator
    let core: AppCore
    let onBack: () -> Void
    @Environment(\.metrics) private var metrics
    @FocusState private var sourceFocused: Bool

    /// Raycast leaves room for the seam's swap control, not just the field's normal inset.
    private var textInset: CGFloat { metrics.spacing.xxl + metrics.spacing.xs }

    /// The card sits one inset inside the panel, so its corners stay concentric with it.
    private var cardRadius: CGFloat { max(0, metrics.radius.panel - metrics.spacing.lg) }

    var body: some View {
        HStack(spacing: 0) {
            pane(isSource: true)
            pane(isSource: false)
        }
        .overlay(alignment: .topLeading) { backButton }
        .overlay(alignment: .center) { swapButton }
        .padding(.horizontal, metrics.spacing.lg)
        .padding(.top, metrics.spacing.lg)
        .padding(.bottom, metrics.spacing.sm)
        .onAppear {
            coordinator.loadLanguages()
            sourceFocused = true
        }
        .onDisappear { coordinator.stopSpeaking() }
        .onKeyPress(keys: ["s"], phases: .down) { press in
            guard press.modifiers.contains(.command) else { return .ignored }
            coordinator.swap()
            return .handled
        }
    }

    private func pane(isSource: Bool) -> some View {
        VStack(spacing: 0) {
            languageMenu(isSource: isSource)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.top, metrics.spacing.lg)
                .padding(.bottom, metrics.spacing.xxl)

            Group {
                if isSource {
                    sourceEditor
                } else {
                    translationView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            footer(isSource: isSource)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if isSource {
                RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                    .fill(Theme.Colors.controlSurface)
            }
        }
        .overlay {
            if isSource {
                RoundedRectangle(cornerRadius: cardRadius, style: .continuous)
                    .strokeBorder(Theme.Colors.separator, lineWidth: 0.5)
            }
        }
    }

    @ViewBuilder
    private func footer(isSource: Bool) -> some View {
        HStack(spacing: metrics.spacing.sm) {
            Button {
                if isSource {
                    coordinator.speakSource()
                } else {
                    coordinator.speakTranslation()
                }
            } label: {
                Image(systemName: "speaker.wave.2")
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.Colors.textSecondary)
            .help(String(localized: "Speak"))
            if isSource {
                Spacer()
                Text(coordinator.countLabel(for: coordinator.source))
                    .font(metrics.typography.rowTrailing)
                    .foregroundStyle(Theme.Colors.textSecondary)
            }
        }
        .padding(.horizontal, textInset)
        .padding(.vertical, metrics.spacing.md)
    }

    private func languageMenu(isSource: Bool) -> some View {
        Menu {
            if isSource {
                Button {
                    coordinator.setSourceLanguage(nil)
                } label: {
                    if coordinator.sourceLanguage == nil {
                        Label(String(localized: "Detect Language"), systemImage: "checkmark")
                    } else {
                        Text(String(localized: "Detect Language"))
                    }
                }
                Divider()
            }
            ForEach(offeredLanguages, id: \.minimalIdentifier) { language in
                Button {
                    if isSource {
                        coordinator.setSourceLanguage(language)
                    } else {
                        coordinator.setTargetLanguage(language)
                    }
                } label: {
                    if isCurrent(language, source: isSource) {
                        Label(TextTranslator.displayName(of: language), systemImage: "checkmark")
                    } else {
                        Text(TextTranslator.displayName(of: language))
                    }
                }
            }
        } label: {
            HStack(spacing: metrics.spacing.xxs) {
                if isSource && coordinator.sourceLanguage == nil {
                    Image(systemName: "sparkles")
                        .font(.system(size: metrics.scaled(10)))
                        .foregroundStyle(Theme.Colors.textSecondary)
                }
                Text(isSource ? coordinator.sourceTitle : coordinator.targetTitle)
                    .font(metrics.typography.rowTitle)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: metrics.scaled(9), weight: .semibold))
            }
            .foregroundStyle(Theme.Colors.textPrimary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var offeredLanguages: [Locale.Language] {
        var offered = coordinator.languages
        if let source = coordinator.sourceLanguage,
            !offered.contains(where: { $0.isEquivalent(to: source) })
        {
            offered.insert(source, at: 0)
        }
        if !offered.contains(where: { $0.isEquivalent(to: coordinator.targetLanguage) }) {
            offered.insert(coordinator.targetLanguage, at: 0)
        }
        return offered
    }

    private func isCurrent(_ language: Locale.Language, source: Bool) -> Bool {
        if source {
            guard let chosen = coordinator.sourceLanguage else { return false }
            return chosen.isEquivalent(to: language)
        }
        return coordinator.targetLanguage.isEquivalent(to: language)
    }

    private var sourceEditor: some View {
        TextEditor(text: $coordinator.source)
            .font(metrics.typography.rowTitle)
            .foregroundStyle(Theme.Colors.textPrimary)
            .scrollContentBackground(.hidden)
            // The text system's own line-fragment inset, taken off before the field's 20 pt.
            .padding(.horizontal, -metrics.scaled(5))
            .padding(.horizontal, textInset)
            .padding(.vertical, metrics.spacing.md)
            .focused($sourceFocused)
            .focusEffectDisabled()
            .overlay(alignment: .topLeading) {
                if coordinator.source.isEmpty {
                    Text(String(localized: "Enter text to translate…"))
                        .font(metrics.typography.rowTitle)
                        .foregroundStyle(Theme.Colors.textTertiary)
                        .padding(.horizontal, textInset)
                        .padding(.vertical, metrics.spacing.md)
                        .allowsHitTesting(false)
                }
            }
            .onChange(of: coordinator.source) { coordinator.sourceChanged() }
    }

    private var translationView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: metrics.spacing.sm) {
                if coordinator.isTranslating {
                    ProgressView()
                        .controlSize(.small)
                } else if let error = coordinator.errorMessage {
                    Text(error)
                        .font(metrics.typography.rowTrailing)
                        .foregroundStyle(Theme.Colors.destructive)
                } else if coordinator.translation.isEmpty {
                    Text(String(localized: "Translation appears here."))
                        .font(metrics.typography.rowTitle)
                        .foregroundStyle(Theme.Colors.textTertiary)
                } else {
                    Text(coordinator.translation)
                        .font(metrics.typography.rowTitle)
                        .foregroundStyle(Theme.Colors.textPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.horizontal, textInset)
            .padding(.vertical, metrics.spacing.md)
        }
    }

    private var backButton: some View {
        Button(action: onBack) {
            Image(systemName: "chevron.left")
                .font(.system(size: metrics.scaled(12), weight: .semibold))
                .foregroundStyle(Theme.Colors.textSecondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(metrics.spacing.md)
        .help(String(localized: "Back"))
    }

    private var swapButton: some View {
        Button {
            coordinator.swap()
        } label: {
            Image(systemName: "arrow.left.arrow.right")
                .font(.system(size: metrics.scaled(12), weight: .semibold))
                .foregroundStyle(Theme.Colors.textPrimary)
                .frame(width: 36, height: 36)
                .background(Theme.Colors.windowSurface, in: Circle())
                .overlay(Circle().strokeBorder(Theme.Colors.border, lineWidth: 0.5))
                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .help(String(localized: "Swap Languages"))
    }
}
