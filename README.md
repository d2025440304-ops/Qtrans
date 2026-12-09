<div align="center">

# QuickTranslate

**macOS 上的即时翻译工具。选中文字，按 ⌃⌘M，译文就在眼前。**

不切应用，不抢焦点，读完接着干活。

[![CI](https://github.com/d2025440304-ops/Qtrans/actions/workflows/ci.yml/badge.svg)](https://github.com/d2025440304-ops/Qtrans/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
![Platform](https://img.shields.io/badge/macOS-26%2B-black)
![Swift](https://img.shields.io/badge/Swift-6.3-orange)

[官网](https://d2025440304-ops.github.io/Qtrans/) · [English](README.en.md) · [反馈问题](https://github.com/d2025440304-ops/Qtrans/issues)

</div>

<p align="center"><img src="docs/assets/demo.gif" width="720" alt="演示：选中一句英文，按 ⌃⌘M，译文窗口随即出现，按 Esc 收起继续阅读"></p>

## 它做什么

读到不认识的英文时：

1. 选中文字
2. 按 `⌃⌘M`
3. 译文窗口出现在当前应用之上，光标已在输入框里
4. `⌘C` 复制译文，`Esc` 关闭，继续阅读

没有选中文字也可以直接输入，停止输入后自动翻译。

<p align="center"><img src="docs/assets/screenshot.jpg" width="720" alt="QuickTranslate 窗口浮在文章上方，显示选中句子的译文"></p>

## 特性

| 方面 | 说明 |
|---|---|
| 键盘优先 | `⌃⌘M` 唤起或关闭，`Esc` 退出，`⌘C` 复制译文，`⌘↵` 立即翻译 |
| 不抢焦点 | 使用非激活面板，唤起窗口时不会夺走当前应用的焦点 |
| 自动判断方向 | 本地语言检测（`NLLanguageRecognizer`），英文译中文，中文译英文；也可手动固定方向 |
| 多源竞速 | 多个翻译端点同时工作，先成功者胜出；失败的端点冷却 60 秒后自动重试 |
| 口语还原 | `u` → `you`，`thx` → `thanks`，先还原规范拼写再翻译 |
| 单词词典卡片 | 输入单词时显示音标、按词性分组的释义，并可朗读 |
| 翻译缓存 | 相同内容不重复请求 |
| 隐私 | API Key 存在 macOS Keychain；选中文字不写日志；无需账号 |
| 设置 | 方向、输入防抖、字号、快捷键、登录启动、外观（跟随系统 / 浅色 / 深色） |

## 快速开始

**下载（未公证）**：[QuickTranslate-0.1.0-arm64.dmg](https://github.com/d2025440304-ops/Qtrans/releases/latest/download/QuickTranslate-0.1.0-arm64.dmg)（macOS 26 及以上，Apple Silicon）。打开 DMG 后双击「安装.command」，选择安装到 /Applications（需管理员密码）或 ~/Applications（免密码），会自动覆盖旧版并启动；该构建未经 Apple 公证，手动打开 App 时请右键选择「打开」确认一次。

**从源码构建**：

**环境要求**

- macOS 26.0 或更高版本
- Xcode 26 或更高版本

**构建并运行**

```bash
git clone https://github.com/d2025440304-ops/Qtrans.git
cd Qtrans
open QuickTranslate.xcodeproj
# 在 Xcode 中按 ⌘R 运行
```

应用常驻菜单栏，没有 Dock 图标。

**首次使用**

1. 按 `⌃⌘M` 唤起窗口
2. 如需自动读取选中文字，在「系统设置 → 隐私与安全性 → 辅助功能」中授权本应用。不授权也能用，手动输入照常翻译
3. 选中或输入文字，翻译自动开始

## 工作原理

```mermaid
flowchart LR
    A[选中或输入文字] --> B[本地语言检测]
    B --> C{多源竞速}
    C --> D[ldfy]
    C --> E[Google]
    C --> F[MyMemory]
    D --> G[先返回者上屏]
    E --> G
    F --> G
```

- 失败的端点进入 60 秒冷却，期间不参与竞速；冷却结束后自动重新试探
- 全部端点都在冷却时，会放行全部，重试好过直接失败
- 取消的请求不计入故障统计

### 翻译端点

| 端点 | 是否需要 Key | 说明 |
|---|---|---|
| ldfy | 需要（存入 Keychain） | 配置 Key 后启用 |
| Google | 不需要 | 免费公共端点，非官方 |
| MyMemory | 不需要 | 免费公共端点，有每日配额 |

想接入 DeepL、Cloud Translation 或本地模型，只需实现 `TranslationProvider` 协议里的一个方法，详见 [架构文档](docs/ARCHITECTURE.md)。

## 隐私与数据

- API Key 只保存在 macOS Keychain，不上传，不进仓库
- 选中的文字只进入翻译流程，不写入任何日志
- 免费端点会把待翻译的文字发送给对应服务商。这些端点不是官方 API，可能随时变动或失效。需要稳定服务时，请接入官方 API

## 现状与限制

- DMG 未经 Apple 公证，首次打开需右键确认；正式公证版在计划中
- 暂不支持截图或 OCR 翻译
- 仅支持 macOS 26 及以上
- 免费端点的可用性和译文质量不由本项目控制

## 常见问题

**必须授权辅助功能吗？**
不必须。授权后可以自动读取选中的文字，不授权则手动输入。

**译文会被保存吗？**
不会写入日志，也不上传。

**可以用自己的翻译服务吗？**
可以，实现 `TranslationProvider` 即可加入竞速链。

## 开发

运行测试：

```bash
xcodebuild test -scheme QuickTranslate -destination 'platform=macOS,arch=arm64'
```

文档：

- [产品规格](docs/PRODUCT.md)
- [架构](docs/ARCHITECTURE.md)
- [性能要求](docs/PERFORMANCE.md)
- [翻译质量](docs/TRANSLATION.md)
- [决策记录](docs/DECISIONS.md)
- [路线图](docs/ROADMAP.md)

## 参与贡献

欢迎提交 Issue 和 PR。提交前请先跑通测试，并遵循架构文档中的单向依赖约束。

## 许可

[MIT](LICENSE)
