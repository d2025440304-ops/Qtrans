<div align="center">

# ⚡ QuickTranslate

**Native macOS instant translation · Global hotkey · Multi-provider racing**

[![CI](https://github.com/d2025440304-ops/QuickTrans_macOS/actions/workflows/ci.yml/badge.svg)](https://github.com/d2025440304-ops/QuickTrans_macOS/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-macOS%2026%2B-black)](#-getting-started)
[![Swift](https://img.shields.io/badge/Swift-6.3-orange)](#-getting-started)

English | [简体中文](README.md)

</div>

---

See a word you don't know, press **⌃⌘M**, and the translation panel appears instantly — no app switching, no focus stealing, no flow interruption. Selected text is translated automatically; typed text translates as you go.

<!-- TODO: add a success-state screenshot or a 3–5s GIF here (docs/assets/demo.gif), ideally showing: summon → auto-read selection → result → ⌘C copy -->

```text
Spot unfamiliar content
      ↓
⌃⌘M global hotkey (non-focus-stealing)
      ↓
Auto-read selection / type directly
      ↓
Multi-provider racing (first success wins)
      ↓
⌘C copy result, Esc dismiss
```

## ✨ Features

**Speed**
- ⌨️ **Keyboard-first**: ⌃⌘M to summon/dismiss, Esc to close, ⌘C to copy — mouse optional
- 🪟 **Instant panel**: nonactivating panel that never steals focus from your current app; the input field is ready the moment it appears
- ⚡ **Provider racing + circuit breaker**: 4 translation endpoints fire concurrently and the first success wins; failing endpoints enter a 60s cooldown and are skipped automatically, then re-probed when the cooldown expires — no restart needed when toggling a VPN or switching networks

**Quality**
- 🧠 **On-device language detection** via `NLLanguageRecognizer`: English in → Chinese out, Chinese in → English out, with a manual direction menu
- 💬 **Slang expansion**: `u` → `you`, `thx` → `thanks` — text is normalized before translation for noticeably better results on casual input
- 📖 **Word dictionary card**: for single-word lookups, a card below the translation shows the phonetic (IPA/pinyin), part-of-speech meanings, and pronunciation — progressively enhanced, never delaying the translation
- 📦 **Translation cache**: repeated lookups never hit the network twice

**Engineering**
- 🔑 **Privacy-first**: API keys live in the Keychain; selected text never touches the log files; no account required
- 🎛 **Tabbed settings**: direction, debounce, text size, dictionary card, selection reading, paste-to-translate, shortcut recording, launch at login and cache; appearance follows system / light / dark
- 🔁 **Single-instance guard**, menu bar resident, launch at login
- ✅ **117 unit tests** (Swift Testing) covering race/circuit-breaker logic, cache eviction, provider parsing, language detection, and more

## 🚀 Getting Started

### Requirements

- macOS 26.0+ (uses newer system APIs such as Liquid Glass)
- Xcode 26+ to build

### Build from source

```bash
git clone https://github.com/d2025440304-ops/QuickTrans_macOS.git
cd QuickTrans_macOS
open QuickTranslate.xcodeproj
# Press ⌘R in Xcode
```

The app lives in the menu bar (no Dock icon).

### First run

1. Press **⌃⌘M** to summon the panel
2. (Optional) To **auto-read selected text**, grant the app Accessibility access in System Settings → Privacy & Security → Accessibility; manual input works without it
3. Type or select text — translation starts automatically

## 🏗 Translation Engine

The following endpoints are raced concurrently by default — **first success wins**:

| Provider | Key required | Notes |
|----------|-------------|-------|
| ldfy | ✅ Keychain | Primary endpoint, active once a key is configured |
| Google (`translate_a/single`) | ❌ | Free public endpoint (unofficial) |
| Google Mobile | ❌ | Free public endpoint (unofficial) |
| MyMemory | ❌ | Free public endpoint, daily quota applies |

**Circuit breaker**: a failed endpoint enters a 60s cooldown and stops slowing down the race; after the cooldown it is re-probed automatically. When every endpoint is cooling down, all are allowed through (retrying beats failing outright). Task cancellation is never counted as a failure.

Want DeepL / Cloud Translation / a local model? Implement the `TranslationProvider` protocol (one method) and add it to the race. See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## 🔒 Privacy

- API keys are stored only in the macOS Keychain — never uploaded, never committed
- Selected text is used solely for translation and is never logged
- Free endpoints send the source text to the respective providers. **These are unofficial endpoints and may change or disappear at any time**; for production reliability, wire up an official API — the protocol abstraction makes that a one-file change

## 🧪 Running Tests

```bash
xcodebuild test -scheme QuickTranslate -destination 'platform=macOS,arch=arm64'
```

117 tests across 24 suites, done in about a second.

## 🗺 Roadmap

See [docs/ROADMAP.md](docs/ROADMAP.md): word dictionary card shipped (phonetic / part of speech / meanings / pronunciation) — next up: settings UI, custom hotkeys, example sentences, more providers.

Design docs: [Product](docs/PRODUCT.md) · [Architecture](docs/ARCHITECTURE.md) · [Performance](docs/PERFORMANCE.md) · [Translation quality](docs/TRANSLATION.md) · [Decision records](docs/DECISIONS.md)

## 🤝 Contributing

Issues and PRs are welcome. Please make sure tests pass and follow the one-way dependency rules in [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## 📄 License

[MIT](LICENSE)
