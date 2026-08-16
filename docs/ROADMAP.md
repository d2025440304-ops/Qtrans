# QuickTranslate Roadmap

## Phase 0 - Foundation

目标：建立最小可运行工程。

完成：
- Xcode Project
- SwiftUI
- App Lifecycle
- Menu Bar
- Git
- 基础目录
- Logger

验收：

App 可以正常启动并退出。

---

## Phase 1 - Instant Window

第一核心阶段。

完成：
- Global Hotkey
- WindowManager
- Translation Window
- Input Focus
- Esc Close
- Window Reuse

验收：

```text
App Running
↓
Global Hotkey
↓
Window Appears
↓
Input Ready
```

重点：性能。

---

## Phase 2 - Translation

完成：
- TranslationService
- Provider
- Language Detection
- async/await
- Error Handling
- Cancellation

验收：

输入：

```text
What is virtual memory?
```

可以返回准确翻译。

---

## Phase 3 - Performance

重点不是增加功能，而是性能优化。

进行：
- Instruments
- Startup Analysis
- Window Latency
- Main Thread Analysis
- Memory Analysis
- Network Latency

---

## Phase 4 - Selected Text

完成：
- Accessibility Permission
- Selected Text
- Clipboard Fallback

验收：

Chrome / Safari / VS Code：

选中文字 → Hotkey → Translation

---

## Phase 5 - Dictionary

完成：
- Word Detection
- IPA
- Part of Speech
- Definitions
- Examples
- Pronunciation

---

## Phase 6 - Cache

完成：
- Memory Cache
- Request Deduplication
- Cache Expiration
- Cache Management

---

## Phase 7 - Settings

完成：
- Shortcut
- Target Language
- Provider
- API Key
- Launch at Login
- Appearance

---

## Phase 8 - Stability

重点：
- Crash Prevention
- Error Handling
- Cancellation
- Memory
- Edge Cases

---

## Phase 9 - Release

完成：
- App Icon
- Signing
- Notarization
- DMG
- Release Build
- README

---

## 禁止事项

在 Phase 1 没有稳定之前，禁止开发：
- OCR
- AI 总结
- 云同步
- 生词本
- 社交
- 复杂设置
- 复杂动画

核心闭环优先。

---

## 最终验收

必须满足：

1. 全局快捷键稳定
2. 窗口快速出现
3. 输入无需点击
4. 翻译准确
5. 请求可以取消
6. 网络失败不崩溃
7. Accessibility 失败不崩溃
8. App 长时间后台运行稳定
9. 多次唤起没有明显延迟
10. 不影响其他 App 正常工作
