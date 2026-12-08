# Translate

The two-pane manual translator, opened by the **Translate** command. The inline quick action remains
**Quick Translate**: it acts on the current selection and keeps its existing id, shortcut and panel.
This screen is for a passage typed or pasted into the palette.

The engine is Apple's Translation framework through `TextTranslator`, exactly like the inline action:
on device, no AI provider, no network.

## Invariants

- **The screen is not a native editor.** `PaletteMode.translate` sets `hidesSearchField` and
  `actsWithoutRows`, but not `isNativeEditor`: ↵ stays the footer's **Copy Translation**, and Esc goes
  through `PaletteScreen.escape` and then the palette's normal walk.
- **Source text lives on `TranslateCoordinator`, never `PaletteState.query`.** The query is one line
  and rewrites line breaks; a translation needs both.
- **One run at a time.** Every edit, language change and swap cancels the previous task; a newer run
  carries a token so an older result cannot land after it.
- **No feature switch of its own.** The screen never reads a selection, so it stays available when Quick
  Actions is off; the inline **Quick Translate** is the one that switch gates.
- **The target default is the Quick Actions "Translate to" setting**, otherwise the first preferred
  language that is not the UI's — an English UI on an Indonesian Mac starts on Indonesian. The setting
  is read, not owned: V1 adds no preference and no `SettingsFileKey`.
- **The picker offers Apple's own supported languages.** `TextTranslator.supportedLanguages()` is the
  list, so a pair that would only fail at press time is never offered.
- **Esc clears before it leaves.** A non-empty source is the screen's first Escape stop; the second
  reaches the palette.

## Flow

```
Translate command → PaletteCoordinator.togglePalette(mode: .translate)
                  → AppCore.onScreenOpening(.translate) → TranslateCoordinator.prepare()
                  → TranslateScreen.body → TranslateView

source edit → 500 ms debounce → TextTranslator.translate(text, from: source?, to: target)
            → translation pane (progress, then result or the framework's failure)
```

The source language is `nil` for **Detect Language**; `TextTranslator.detectedLanguage(of:)` feeds the
`(Detected)` subtitle and the swap. Pinning either language re-runs immediately.

The screen owns its top edge: the palette's header is not shown in Translate, so the language
pickers are the topmost row and the text runs to the panel's full height. The source is one rounded
card; the translation sits directly on the palette glass, like Raycast's two-pane Translate. The swap
button is a solid control on the seam, not a transparent overlay. A back chevron sits inside the top
row at the leading edge, and Esc still clears the source before it leaves.

The text uses the extension form's metrics — `rowTitle` body font, 12 pt horizontal and 8 pt vertical
inset, `cardFill`/`border` chrome — so a translated word starts on the same line as every other field.
The source footer carries the word/character count; the translation footer carries only the speaker.

## Keyboard

| Key | Does |
| --- | --- |
| ↵ / ⌘↵ | Copy Translation (the footer's primary action) |
| ⌥↵ | Paste the translation into the app behind the palette |
| ⌘S | Swap languages and move the translation into the source |
| ⌘K | Actions: Copy Translation, Copy Source, Paste to Active App, Swap Languages |
| Esc | Clear the source; a second Esc leaves the screen |

## Speech

The speaker button beside each pane reads it with `AVSpeechSynthesizer`, in the pane's language when
the system has that voice. Speaking stops when the screen disappears or another utterance starts.
