# QuickTranslate - TODO / 架构待办

记录「不阻碍当前任务，但值得跟进」的问题。不擅自扩大任务范围，仅在对应阶段处理。

## 待办列表

### [阻塞] 开发环境
- [ ] 安装完整 Xcode（用户进行中）。阻塞 Phase 0 代码工作；完成后执行 `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`、`xcodebuild -license accept`、`xcodebuild -runFirstLaunch`

### [Phase 2 前确认] Google Provider 接入方式
- [ ] 确认 Google 翻译接入方式：官方 Cloud Translation API（需 API Key + 付费账号）vs 非官方端点（无需 Key，稳定性/合规性存疑）
- [ ] 确认 API Key 存储与获取流程（Keychain，AGENTS.md §8）

### [Phase 5 前决策] 词典数据源
- [ ] Google Translate 不提供结构化词典数据（IPA/词性/释义/例句）。Phase 5 词典模式需要决策：本地词典文件 / 第三方词典 API / AI 生成结构化输出

### [Phase 7 前] 设置细节
- [ ] 默认方向为 zh→en（ADR-003），与文档示例 en→zh 不同 → 设置页须支持双向切换，且翻译质量语料已覆盖双向
- [ ] 热键冲突检测与提示（Cmd+Shift+T 默认值）

### [Phase 3] 性能测量
- [ ] Instruments 需要 Xcode（ADR-001 已覆盖）；Phase 3 应建立可重复的延迟基准流程

### [Phase 2] 翻译质量测试工具
- [ ] 实现读取 `Tests/Fixtures/translation_cases.json` 的评估 runner：校验 mustPreserve 全部命中 + expectedKeywords 命中率，输出报告

## 历史

- 2026-08-16：项目启动。文档基线提交（c2cfa93）。ADR-001~010 记录于 docs/DECISIONS.md。
