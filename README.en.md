<div align="center">

# QuickTranslate

**Native macOS instant translation. Select text, press ⌃⌘M, and the translation is right there.**

No app switching, no focus stealing — keep reading.

[![CI](https://github.com/d2025440304-ops/Qtrans/actions/workflows/ci.yml/badge.svg)](https://github.com/d2025440304-ops/Qtrans/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Platform](https://img.shields.io/badge/macOS-26%2B-black)
![Swift](https://img.shields.io/badge/Swift-6.3-orange)

[Website](https://d2025440304-ops.github.io/Qtrans/) · English | [简体中文](README.md) · [Report an issue](https://github.com/d2025440304-ops/Qtrans/issues)

</div>

<p align="center"><img src="docs/assets/demo.gif" width="720" alt="Demo: select an English sentence, press ⌃⌘M, the translation panel appears, then Esc dismisses it"></p>

## What it does

When you hit an English phrase you don't know:

1. Select the text
2. Press `⌃⌘M`
3. The translation panel appears over your current app, cursor already in the input field
4. `⌘C` copies the translation, `Esc` closes — keep reading

No selection? Type directly and translation starts once you pause typing.

<p align="center"><img src="docs/assets/screenshot.jpg" width="720" alt="QuickTranslate panel floating over an article showing the translation of the selected sentence"></p>

## Features

| Area | Details |
|---|---|
| Keyboard-first | `⌃⌘M` to summon/dismiss, `Esc` to close, `⌘C` to copy, `⌘↵` to translate now |
| Never steals focus | A nonactivating panel — summoning it doesn't take focus from your current app |
| Automatic direction | On-device language detection (`NLLanguageRecognizer`): English → Chinese, Chinese → English; you can also pin a direction manually |
| Multi-provider racing | Several endpoints work in parallel and the first success wins; failed endpoints cool down for 60s, then retry automatically |
| Slang restoration | `u` → `you`, `thx` → `thanks` — casual spellings are normalized before translation |
| Word dictionary card | For single words: phonetic transcription, part-of-speech meanings, and pronunciation |
| Translation cache | Identical content is never requested twice |
| Privacy | API keys live in the macOS Keychain; selected text is never logged; no account required |
| Settings | Direction, default target language, presets, layout (vertical/horizontal), debounce, text size, hotkey, launch at login, appearance (system / light / dark) |

## Getting started

**Download (not notarized)**: [QuickTranslate-0.1.0-arm64.dmg](https://github.com/d2025440304-ops/Qtrans/releases/latest/download/QuickTranslate-0.1.0-arm64.dmg) (macOS 26+, Apple Silicon). Open the DMG and double-click `安装.command` to install to /Applications (admin password) or ~/Applications (no password) — it overwrites any existing version and launches the app. This build is not notarized by Apple; when opening the app manually, right-click and choose "Open" once to confirm.

**Build from source**:

**Requirements**

- macOS 26.0 or later
- Xcode 26 or later

**Build and run**

```bash
git clone https://github.com/d2025440304-ops/Qtrans.git
cd Qtrans
open QuickTranslate.xcodeproj
# Press ⌘R in Xcode
```

The app lives in the menu bar (no Dock icon).

**First run**

1. Press `⌃⌘M` to summon the panel
2. To auto-read selected text, grant the app Accessibility access in System Settings → Privacy & Security → Accessibility. Manual input works without it
3. Select or type text — translation starts automatically

## How it works

```mermaid
flowchart LR
    A[Select or type text] --> B[On-device language detection]
    B --> C{Multi-provider racing}
    C --> D[ldfy]
    C --> E[Google]
    C --> F[MyMemory]
    D --> G[First reply wins]
    E --> G
    F --> G
```

- A failed endpoint cools down for 60s and sits out the race; after the cooldown it is re-probed automatically
- When every endpoint is cooling down, all are allowed through — retrying beats failing outright
- Cancelled requests never count against an endpoint's health

### Translation endpoints

| Endpoint | Key required | Notes |
|---|---|---|
| ldfy | Yes (stored in Keychain) | Active once a key is configured |
| Google | No | Free public endpoint, unofficial |
| MyMemory | No | Free public endpoint, daily quota applies |

Want DeepL, Cloud Translation or a local model? You only need to implement one method of the `TranslationProvider` protocol — see [Architecture](docs/ARCHITECTURE.md).

## Privacy & data

- API keys live only in the macOS Keychain — never uploaded, never committed
- Selected text is used solely for translation and is never written to logs
- Free endpoints send your text to their servers. These are unofficial endpoints and may change or disappear at any time; wire up an official API when you need reliability

## Status & limitations

- The DMG is not notarized by Apple — first launch requires a right-click "Open" confirmation; a notarized release is planned
- No screenshot or OCR translation yet
- macOS 26 or later only
- Free-endpoint availability and quality are outside this project's control

## FAQ

**Is Accessibility access required?**
No. With it, selected text is read automatically; without it, type manually.

**Is my translation saved anywhere?**
It is never logged or uploaded.

**Can I use my own translation service?**
Yes — implement `TranslationProvider` and it joins the race.

## Development

Run the tests:

```bash
xcodebuild test -scheme QuickTranslate -destination 'platform=macOS,arch=arm64'
```

Docs:

- [Product spec](docs/PRODUCT.md)
- [Architecture](docs/ARCHITECTURE.md)
- [Performance](docs/PERFORMANCE.md)
- [Translation quality](docs/TRANSLATION.md)
- [Decision records](docs/DECISIONS.md)
- [Roadmap](docs/ROADMAP.md)

## Contributing

Issues and PRs are welcome. Make sure the tests pass first, and follow the one-way dependency rules in the architecture doc.

## License

[MIT](LICENSE)
