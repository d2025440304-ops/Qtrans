# QuickTranslate Architecture

## 1. 总体架构

```text
                 ┌──────────────────┐
                 │      SwiftUI     │
                 └────────┬─────────┘
                          ↓
                 ┌──────────────────┐
                 │    ViewModel     │
                 └────────┬─────────┘
                          ↓
                 ┌──────────────────┐
                 │     Service      │
                 └────────┬─────────┘
                          ↓
       ┌──────────────────┼──────────────────┐
       ↓                  ↓                  ↓
 Translation          System              Storage
 Provider             APIs                Cache
```

## 2. UI Layer

UI 只负责：
- Rendering
- User Interaction
- State Presentation

UI 不负责：
- Network
- API
- Accessibility
- Cache
- Keychain

## 3. ViewModel

负责：
- UI State
- User Intent
- Service 调用
- Cancellation
- Loading

## 4. TranslationService

负责：
- Translation
- Language Detection
- Provider Selection
- Cache
- Error Mapping

## 5. TranslationProvider

建议：

```swift
protocol TranslationProvider {
    func translate(
        text: String,
        sourceLanguage: String?,
        targetLanguage: String
    ) async throws -> ProviderOutput
}

struct ProviderOutput {
    let text: String
    let provider: String
    let dictionary: DictionaryEntry?
}
```

单词模式由 Provider 在同一次响应中带回词典；`RaceProvider` 负责错峰竞速与熔断，
具体 Provider 不应该污染 UI。

## 6. GlobalHotkeyManager

职责：
- 注册快捷键
- 注销快捷键
- 响应快捷键
- Shortcut Conflict

不能包含翻译逻辑。

## 7. WindowManager

负责：
- Window Creation
- Window Activation
- Show
- Hide
- Focus
- Position

窗口应该尽可能复用。

## 8. SelectionReader

负责：
- Accessibility Permission
- 在窗口激活前捕获系统焦点元素
- 异步读取选中文字（`kAXSelectedTextAttribute`）
- 错误与超时静默降级

不模拟 ⌘C，因此不会覆盖用户剪贴板。不能把 Accessibility 逻辑散落在 UI。

## 9. TranslationCache

负责：
- Get
- Set
- Evict
- Clear

内存缓存、FIFO 淘汰，键包含 provider / 源语言 / 目标语言 / 原文摘要。
采用简单可靠的实现。

## 10. Storage

敏感信息使用 Keychain。

普通配置使用 UserDefaults。

历史数据根据实际规模选择轻量方案。

## 11. Dependency Direction

允许：

```text
UI
→ ViewModel
→ Service
→ Provider/System/Storage
```

禁止：
- Service → UI
- Model → UI
- Provider → View
- System → ViewModel

必须保持单向依赖。

## 12. 设计原则

优先：

Simple
Explicit
Testable
Maintainable

不要为了体现架构能力而过度抽象。
