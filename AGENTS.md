# QuickTranslate - Agent Development Rules

## 1. 项目目标

QuickTranslate 是一个 macOS 原生即时翻译工具。

核心目标只有两个：

1. Global Hotkey 唤起极快
2. Translation Quality 高

不要为了增加功能而牺牲这两个核心目标。

## 2. 技术原则

使用：
- Swift
- SwiftUI
- AppKit
- Swift Concurrency
- Accessibility API
- URLSession
- Keychain

优先使用 macOS 原生 API。

禁止：
- Electron
- 无必要的大型第三方框架
- 无必要的数据库
- 无必要的架构复杂化

## 3. 开发原则

每次修改前：
1. 阅读相关代码
2. 理解现有架构
3. 确认修改范围
4. 再开始编码

禁止：
- 未理解代码就大规模重构
- 修改无关文件
- 为了实现功能破坏已有架构
- 重复实现已有功能
- 把临时方案当成最终架构

## 4. 编译要求

任何代码修改完成后必须：
1. Build
2. 检查 Compiler Warning
3. 检查 Runtime Error
4. 检查相关 Tests

不能以“代码看起来应该可以”作为完成标准。

## 5. 并发原则

所有网络请求使用 async/await。

禁止在 Main Thread：
- 网络请求
- 大量 JSON 解析
- 文件 IO
- 长时间计算

所有用户输入触发的请求都必须考虑 Cancellation。

## 6. Error Handling

禁止 try! 和无理由的强制 unwrap。

所有外部系统都必须假设失败：
- Network
- API
- Accessibility
- Clipboard
- Keychain
- File System
- Global Hotkey

## 7. UI 原则

UI 应该接近 Spotlight / Raycast / macOS 原生界面。

不要做：
- 网页风 UI
- 复杂渐变
- 大量动画
- 廉价视觉效果
- 不必要的按钮

核心操作必须可以完全使用键盘完成。

## 8. Privacy

禁止在 Log 中记录：
- 用户原文
- 用户翻译内容
- API Key
- Clipboard 内容
- Access Token

API Key 必须存储在 Keychain。

## 9. 性能

任何涉及 Window、Global Hotkey、Translation、Accessibility、Cache 的修改，都必须考虑性能。

核心指标：

Hotkey → Window Visible

必须通过实际测试和 Profiling 验证。

## 10. 修改代码时

优先小范围修改，而不是大范围重构。

如果发现架构问题，先判断是否阻碍当前任务；如果不是，记录问题，不要擅自扩大任务范围。

## 11. 完成任务的定义

一个任务只有满足以下条件才算完成：
- 功能实现
- 编译成功
- 无明显 Warning
- 测试通过
- 无明显 Runtime Error
- 没有破坏已有功能
- 没有明显性能退化

## 12. 重要原则

不要追求“代码最多”，而要追求“代码最简单，但长期可靠”。
