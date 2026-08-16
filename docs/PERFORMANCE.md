# QuickTranslate Performance Specification

## 1. 性能目标

QuickTranslate 是一个常驻后台应用。

性能第一原则：

> 不要让用户等待应用本身。

## 2. 核心链路

```text
Global Hotkey
      ↓
Hotkey Handler
      ↓
Window Activation
      ↓
Window Visible
      ↓
Input Focus
```

这个路径必须尽可能短。

## 3. 不允许的架构

禁止：

```text
Hotkey
↓
Launch Application
↓
Initialize Services
↓
Load UI
↓
Create Window
↓
Show Window
```

正确：

```text
Application Running
↓
Services Ready
↓
Window Ready
↓
Global Hotkey
↓
Show Existing Window
```

## 4. 常驻架构

应用启动后提前准备：
- GlobalHotkeyManager
- WindowManager
- TranslationService
- Cache

不要在用户按快捷键之后才初始化核心组件。

## 5. 性能指标

需要测量：
- Hotkey Latency
- Window Activation Latency
- Input Latency
- Translation Latency
- Total Latency

不要凭感觉判断性能。

## 6. 网络请求

网络请求必须：
- async
- cancellable
- timeout
- retry

禁止阻塞 Main Thread。

## 7. 输入 Debounce

用户快速输入不能产生大量 API 请求。

必须设计合理的 Debounce，并支持 Request Cancellation。

## 8. Cache

设计 Memory Cache。

Cache Key 至少包含：

```text
sourceText
sourceLanguage
targetLanguage
provider
```

## 9. 启动性能

启动阶段不要：
- 加载大量数据
- 读取大量文件
- 初始化无关模块
- 进行网络请求

## 10. Profiling

使用 Xcode Instruments 检查：
- CPU
- Memory
- Main Thread
- Startup
- Time Profiler
- Allocations

## 11. 性能回归

任何涉及 Window、Hotkey、Translation、Cache 的重大修改，都应该重新测试性能。
