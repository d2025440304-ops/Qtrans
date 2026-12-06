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

## 12. 基线测量（Benchmark）

延迟结论必须来自可重复的实测，工具为 `scripts/bench.sh`：

```bash
scripts/bench.sh -n 20          # 自动合成 ⌃⌘M（需一次性授予终端辅助功能权限）
scripts/bench.sh --manual       # 无权限时手动按热键
```

- 构建：Release，独立派生数据目录，避免开发构建干扰。
- 采样：默认 10 次窗口显示，统计 p50 / p95。
- 指标定义：
  - `WindowOrderedOnScreen`：`makeKeyAndOrderFront` 返回，窗口已排序但尚未绘制。
  - `WindowVisible`：`occlusionState` 变为可见，最接近“用户看到窗口”。
  - `InputFocus`：窗口成为 key，可开始输入。
  - 热键回调经 Carbon → 主线程的耗时包含在 `WindowVisible` 内。
- 记录要求：同一台机器、同一构建配置下的数字才可比较；测试宿主里的数值不算基线。

| 日期 | 提交 | 构建 | 样本 | WindowVisible p50 | p95 | InputFocus p50 | p95 |
|---|---|---|---|---|---|---|---|
| 2026-12-06 | 工具建立 | Release | 待实测 | 待实测 | 待实测 | 待实测 | 待实测 |

首次运行后把实际数字补入上表，并在每次涉及 Hotkey / Window / 启动路径的改动后追加一行。
