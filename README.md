<div align="center">

# ⚡ QuickTranslate

**macOS 原生即时翻译 · 全局热键即刻唤起 · 多源竞速翻译**

[![CI](https://github.com/d2025440304-ops/QuickTrans_macOS/actions/workflows/ci.yml/badge.svg)](https://github.com/d2025440304-ops/QuickTrans_macOS/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-macOS%2026%2B-black)](#-快速开始)
[![Swift](https://img.shields.io/badge/Swift-6.3-orange)](#-快速开始)

[English](README.en.md) | 简体中文

</div>

---

看到不认识的英文，按下 **⌃⌘M**，翻译窗口立刻出现——不切应用、不抢焦点、不打断心流。选中的文字自动进入翻译，手打的文字边输入边翻。

<!-- TODO: 在此处放一张成功翻译状态截图或 3~5 秒 GIF（docs/assets/demo.gif），建议展示：唤起 → 自动读取选中 → 出结果 → ⌘C 复制 的完整流程 -->

```text
看到不会的内容
      ↓
⌃⌘M 全局热键（不抢焦点）
      ↓
自动读取选中文字 / 直接输入
      ↓
多源竞速翻译（先到先用）
      ↓
⌘C 复制结果，Esc 关闭
```

## ✨ 特性

**速度**
- ⌨️ **键盘优先**：⌃⌘M 唤起/关闭，Esc 退出，⌘C 复制结果，全程不碰鼠标
- 🪟 **即时窗口**：非激活面板（nonactivating panel），唤起不抢走当前应用焦点，输入框即刻可输入
- ⚡ **多源竞速 + 熔断**：首选端点立即发起，兜底端点错峰接力；谁先成功用谁；失败的端点进入 60 秒冷却期自动跳过，恢复后自动回归——VPN 开关、网络切换无需重启应用

**质量**
- 🧠 **本地语言检测**：基于 `NLLanguageRecognizer`，英文输入自动译为中文，中文输入自动译为英文，也支持手动切换方向
- 💬 **口语缩写展开**：`u` → `you`、`thx` → `thanks`，先恢复规范拼写再翻译，短句翻译质量明显提升
- 📖 **单词词典卡片**：查询单个单词时在译文下方展示音标（IPA/拼音）、按词性分组的释义，可朗读；译文与词典同一次请求取回，不额外发请求
- 📦 **翻译缓存**：相同内容不重复请求

**工程**
- 🔑 **隐私优先**：API Key 存 Keychain；选中文本只进翻译流程，绝不写日志；无需账号
- 🎛 **分页设置**：方向、输入防抖、文字大小、词典卡片、选中读取、粘贴即译、快捷键录制、登录启动与缓存管理；外观支持跟随系统 / 浅色 / 深色
- 🔁 **单实例保护**、菜单栏常驻、随登录自启
- ✅ **117 个单元测试**（Swift Testing），覆盖竞速熔断、缓存淘汰、Provider 解析、语言检测等核心逻辑

## 🚀 快速开始

### 环境要求

- macOS 26.0 或更高版本（使用了 Liquid Glass 等新系统 API）
- 构建需要 Xcode 26+

### 从源码构建

```bash
git clone https://github.com/d2025440304-ops/QuickTrans_macOS.git
cd QuickTrans_macOS
open QuickTranslate.xcodeproj
# Xcode 中按 ⌘R 运行
```

运行后应用驻留菜单栏（无 Dock 图标）。

### 首次使用

1. 按 **⌃⌘M** 唤起翻译窗口
2. （可选）如需**自动读取选中文字**，请在「系统设置 → 隐私与安全性 → 辅助功能」中授权本应用；不授权也不影响手动输入翻译
3. 输入或选中文本，翻译自动开始

## 🏗 翻译引擎

默认并发竞速以下端点，**先成功者胜出**：

| Provider | 需要 Key | 说明 |
|----------|---------|------|
| ldfy | ✅ Keychain | 主力端点，配置 Key 后启用 |
| Google (`translate_a/single`) | ❌ | 免费公共端点（非官方） |
| MyMemory | ❌ | 免费公共端点，有每日配额 |

**熔断机制**：某端点失败后进入 60 秒冷却，期间不再陪跑；冷却期满自动重新试探。全部端点处于冷却期时放行全部（重试总比直接失败好）。取消请求不计入故障统计。

想接入 DeepL / Cloud Translation / 本地模型？实现 `TranslationProvider` 协议（一个方法）即可加入竞速链，见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

## 🔒 隐私说明

- API Key 仅存于 macOS Keychain，不上传、不进仓库
- 选中文本仅用于翻译，不写入任何日志
- 免费端点会将待翻译文本发送至相应服务商服务器。**这些均为非官方端点，随时可能变动或失效**；如需生产级稳定性，请自行接入官方 API（协议抽象已就位，替换成本一个文件）

## 🧪 运行测试

```bash
xcodebuild test -scheme QuickTranslate -destination 'platform=macOS,arch=arm64'
```

117 个测试 / 24 个套件，约 1 秒跑完。

## 🗺 路线图

详见 [docs/ROADMAP.md](docs/ROADMAP.md)：单词词典卡片已上线（音标/词性/释义/朗读）、设置页、热键自定义、例句、更多 Provider。

设计与决策文档：[产品规格](docs/PRODUCT.md) · [架构](docs/ARCHITECTURE.md) · [性能要求](docs/PERFORMANCE.md) · [翻译质量](docs/TRANSLATION.md) · [决策记录](docs/DECISIONS.md)

## 🤝 贡献

Issue 和 PR 欢迎。提交前请跑通测试，并遵循 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) 的单向依赖约束。

## 📄 许可

[MIT](LICENSE)
