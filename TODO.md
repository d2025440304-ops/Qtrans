# QuickTranslate - TODO / 架构待办

记录「不阻碍当前任务，但值得跟进」的问题。不擅自扩大任务范围，仅在对应阶段处理。

## 待办列表

### [已解决] 开发环境
- [x] ~~安装完整 Xcode~~：**Xcode 26.6 已安装并激活**（`xcode-select -p` 指向 /Applications/Xcode.app，SDK 26.5，Swift 6.3.3）。环境阻塞解除，可开始 Phase 0。

### [Phase 2 实现] Google 免费端点（ADR-011）
- [ ] 实现 `GoogleTranslateProvider`：调用 `translate.googleapis.com/translate_a/single?client=gtx`（GET，sl/tl/dt=t/q），解析嵌套 JSON
- [ ] 错误处理：网络失败/超时/非 200 → 统一错误映射（"翻译失败，请检查网络后重试"）
- [ ] 注意：非官方端点，随时可能变动 → 协议抽象内隔离解析逻辑，便于切换
- [ ] 备选方案（记录，不实现）：官方 Cloud Translation API（需 Key+付费）、DeepL、Apple `Translation.framework`（本机实测模型未安装，暂不可用）

### [Phase 3 前] 手动验证
- [ ] **Phase 1 交互待用户实测**：App 已运行，按 Cmd+Shift+T 应弹出翻译窗口且输入框聚焦；再按一次关闭。命令行模拟按键因无辅助功能权限受限，需人工确认（PRODUCT.md §2「按一下就出来」）

### [Phase 5 前决策] 词典数据源
- [ ] Google Translate 不提供结构化词典数据（IPA/词性/释义/例句）。Phase 5 词典模式需要决策：本地词典文件 / 第三方词典 API / AI 生成结构化输出

### [Phase 7 前] 设置细节
- [ ] 默认方向为 zh→en（ADR-003），与文档示例 en→zh 不同 → 设置页须支持双向切换，且翻译质量语料已覆盖双向
- [ ] 热键冲突检测与提示（Cmd+Shift+T 默认值）
- [ ] 隐私提示：免费端点将文本发送至 Google 服务器（与官方 API 等价），设置页明示

### [Phase 3] 性能测量
- [ ] Instruments 已可用（Xcode 26.6 就绪）；Phase 3 建立可重复的延迟基准流程（Hotkey→Window、翻译延迟）

### [Phase 2] 翻译质量测试工具
- [ ] 实现读取 `Tests/Fixtures/translation_cases.json` 的评估 runner：校验 mustPreserve 全部命中 + expectedKeywords 命中率，输出报告

## 历史

- 2026-08-16：项目启动。文档基线提交（c2cfa93）。ADR-001~010 记录于 docs/DECISIONS.md。
- 2026-08-16：Xcode 26.6 安装完成。实测免费 Google 端点（无需 Key）可用；Apple Translation.framework 本机模型未安装。新增 ADR-011，ADR-002 标记 Superseded。
- 2026-08-17：**Phase 0 完成**（6e7be11）：Xcode 工程骨架、菜单栏应用壳、Logger，构建+测试通过。
- 2026-08-17：**Phase 1 完成**（5eb0c84）：Carbon 全局热键 Cmd+Shift+T、可复用 NSPanel 即时窗口、输入聚焦、Esc 关闭、热键切换、延迟埋点。构建+测试通过，App 已启动，热键注册成功。
