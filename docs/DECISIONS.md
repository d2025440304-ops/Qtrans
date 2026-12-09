# QuickTranslate - Architecture Decision Record

本文件记录开发过程中的关键决策。每条记录包含：日期、决策、理由、影响、状态。

状态说明：`Accepted`（已确认执行） / `Pending`（待定） / `Superseded`（已被替代）。

---

## ADR-001: 使用标准 Xcode 工程（.xcodeproj）

- **日期**：2026-08-16（约）
- **状态**：Accepted
- **决策**：项目采用标准 Xcode Project（`.xcodeproj`）+ SwiftUI App 生命周期，而非 Swift Package 可执行目标。
- **理由**：需要 Instruments 性能分析（PERFORMANCE.md §10）、签名与公证（ROADMAP Phase 9）、标准 macOS App 打包流程。
- **影响**：开发机必须安装完整 Xcode。在 Xcode 安装完成前，Phase 0 的代码编写无法开始；等待期间仅进行不需要 Xcode 的准备工作（git、文档、测试语料）。

## ADR-002: 首个翻译 Provider 为 Google 翻译

- **日期**：2026-08-16（约）
- **状态**：Superseded（由 ADR-011 取代）
- **决策**：首个具体 `TranslationProvider` 实现为 Google 翻译。
- **理由**：用户选择。速度与免费额度有优势。
- **影响**：接入方式在 ADR-011 中细化；`TranslationProvider` 协议抽象保持不变。

## ADR-003: 默认翻译方向为 中文 → 英文

- **日期**：2026-08-16（约）
- **状态**：Accepted
- **决策**：默认目标语言为英文（`targetLanguage = en`），源语言自动检测；设置中可切换方向。
- **理由**：用户定制要求（文档示例以 en→zh 为主，本项目默认方向按用户偏好为 zh→en）。
- **影响**：
  - `LanguageDetector` 仍须自动识别源语言（中/英/其他）。
  - 设置页提供方向与目标语言配置（ROADMAP Phase 7）。
  - 翻译质量测试语料须覆盖双向（en→zh 与 zh→en）。

## ADR-004: 默认全局热键为 ⌃⌘M

- **日期**：2026-08-16（约）；2026-08 修订为 ⌃⌘M
- **状态**：Accepted（原决策 Cmd+Shift+T 已修订）
- **决策**：`GlobalHotkeyManager` 默认注册 `⌃⌘M`（Ctrl+Cmd+M，见 `AppDefaults.Hotkey`），可在设置中修改。
- **理由**：双修饰键 + 冷门字母，几乎无全局占用，也不干扰其他应用的基础快捷键。
- **影响**：热键冲突检测（ARCHITECTURE.md §6）需在注册时检查并提示。

## ADR-005: 全局热键使用 Carbon RegisterEventHotKey

- **日期**：2026-08-16（约）
- **状态**：Accepted
- **决策**：使用 Carbon `RegisterEventHotKey` 实现全局热键，而非 `NSEvent.addGlobalMonitorForEvents`。
- **理由**：全局监听器无法在按键被前台应用消费时可靠触发；Carbon 热键是 macOS 全局热键的标准做法，回调延迟最低。
- **影响**：热键回调在 Carbon 事件线程触发，需切换到主线程展示窗口；回调中不得包含翻译逻辑（ARCHITECTURE.md §6）。

## ADR-006: 翻译窗口为单例复用的 NSPanel

- **日期**：2026-08-16（约）
- **状态**：Accepted
- **决策**：`WindowManager` 维护一个可复用的浮动 `NSPanel`，显示/隐藏复用，不重复创建。
- **理由**：窗口复用是 "Hotkey → Window Visible" 低延迟的关键（PERFORMANCE.md §3）；浮动面板符合 Spotlight/Raycast 风格（PRODUCT.md §7）。
- **影响**：`WindowManager` 负责创建/复用/定位/聚焦；UI 层不直接管理窗口生命周期。

## ADR-007: 选中文字通过 Accessibility + 剪贴板回退

- **日期**：2026-08-16（约）
- **状态**：Accepted（Phase 4 实现）
- **决策**：`AccessibilityManager` 使用 AXUIElement 读取前台应用选中文字；权限缺失或读取失败时回退到剪贴板读取。
- **理由**：原生方案，用户无需手动复制；文档要求 Accessibility 失败不崩溃（ROADMAP 最终验收）。
- **影响**：需实现权限申请与状态引导；剪贴板读写视为外部系统，须假设失败并隐藏错误细节。

## ADR-008: 语言检测使用 NLLanguageRecognizer

- **日期**：2026-08-16（约）
- **状态**：Accepted
- **决策**：使用系统 `NLLanguageRecognizer`（NaturalLanguage framework）进行源语言检测，辅以启发式分类输入类型（Word/Phrase/Sentence/Paragraph/Code Mixed）。
- **理由**：本地离线、零网络延迟、系统原生，符合隐私优先（AGENTS.md §8）。
- **影响**：`TranslationService` 在请求前完成分类与检测，分类结果影响展示模式（词典 vs 句子 vs 技术文本）。

## ADR-009: 缓存使用 NSCache 内存缓存

- **日期**：2026-08-16（约）
- **状态**：Accepted（Phase 6 实现）
- **决策**：`CacheManager` 基于 `NSCache`，缓存键为 `sourceText + sourceLanguage + targetLanguage + provider`，支持容量上限与清除。
- **理由**：简单可靠（ARCHITECTURE.md §9）；第一阶段无持久化缓存需求（非目标：复杂数据库）。
- **影响**：缓存命中路径须与网络路径完全解耦，便于性能测试。

## ADR-010: Swift 6 严格并发

- **日期**：2026-08-16（约）
- **状态**：Accepted
- **决策**：启用 Swift 6 严格并发检查：UI/ViewModel 标注 `@MainActor`，缓存等共享可变状态使用 `actor`，所有网络请求 async/await 且可取消。
- **理由**：AGENTS.md §5 明确并发要求；编译器保证线程安全，避免手写锁。
- **影响**：第三方代码或系统 API 若不符合 Sendable 要求，需显式隔离适配。

## ADR-011: 默认翻译实现为 Google 免费端点（无需 API Key）

- **日期**：2026-08-16（约）
- **状态**：Accepted
- **决策**：`GoogleTranslateProvider` 默认调用非官方免费端点 `https://translate.googleapis.com/translate_a/single?client=gtx`（GET，参数 `sl/tl/dt=t/q`），**无需 API Key**。取代 ADR-002 中"需 API Key"的预期。
- **理由**：用户要求"自己联网搜索翻译"（不依赖 API Key）。实测验证（2026-08-16，本机）：双向翻译正确，冷请求约 1.8s（含 TLS 握手），质量满足 TRANSLATION.md 语料要求；开源社区广泛使用（translate-shell 等）。
- **影响**：
  - 无需 Keychain 存储 API Key（Phase 7 设置项简化）；隐私上文本仍发送至 Google 服务器，与官方 API 等价，设置页需明示"使用 Google 在线翻译"。
  - 该端点非官方、未文档化，存在随时变动或合规风险 → 保留 `TranslationProvider` 协议抽象，可无缝切换官方 Cloud Translation API / DeepL；`docs/TODO.md` 记录备选方案。
  - 大陆网络下 Google 端点不可达：默认链已并发竞争 gtx / mobile / MyMemory（`RaceProvider`），MyMemory（`api.mymemory.translated.net`，免 key、单次 ≤500 字符）在国内可达，失败不再串行等超时。
  - 备选方案记录：Apple `Translation.framework`（原生、隐私最好，但本机实测语言模型未安装 `Cause.notInstalled`，且 macOS 仅暴露 `installedSource:` 设备端接口，暂不作为默认）。
- **验证记录**：`curl` 实测 `translate_a/single?client=gtx`；`swift` 脚本实测 `Translation.framework` 返回 `notInstalled`。

## ADR-012: 单词词典（场景 C）数据源复用 gtx 端点 dt=bd/dt=rm

- **日期**：2026-09-16
- **状态**：Accepted
- **决策**：单词模式的音标/词性/释义由 `DictionaryService` 查询同一 gtx 端点（追加 `dt=bd` 词典板 + `dt=rm` 罗马音参数）获得，不引入本地词典文件或第三方词典 API。
- **理由**：零新依赖、零新 Key、与主翻译同一网络路径；实测（2026-09-16）`hello/run/concurrency` 均返回音标（源词 IPA/拼音）与词性分组释义。词典作为**渐进增强**：译文先上屏（速度优先，PRODUCT.md §5），词典卡片异步补齐，失败静默。
- **影响**：
  - `DictionaryEntry`（phonetic + senses）新增于 Models；`TranslationViewModel.scheduleEnrichment` 独立任务 + 代数校验，过期结果不上屏。
  - gtx 不提供例句（场景 C 的"例句"项），后续如需再评估（本地词典 / AI 结构化输出）。
  - 端点同样非官方，风险与 ADR-011 一致，由竞速链整体兜底。
- **验证记录**：`curl` 实测三词响应结构；解析 fixture 取自真实响应，82 项测试全过。

## ADR-013: 单词单请求 + 错峰竞速

- **日期**：2026-12-06
- **状态**：Accepted
- **决策**：
  - 单词输入时，Google gtx 请求同时携带 `dt=t/bd/rm`，一次响应解析译文与词典。
  - 默认链顺序为 Google → ldfy → MyMemory，后两者各延迟 250ms 启动（hedge）；首选成功即取消其余。
  - 移除与 gtx 同主机、仅 `client` 参数不同的 mobile 端点。
- **理由**：旧链路一次单词翻译最多 5 个请求（4 个竞速 + 1 个词典），免费端点限流风险与延迟都翻倍；同主机重复端点没有网络路径收益。错峰启动让正常网络只发一个请求，异常网络仍能在 250ms 后兜底。
- **影响**：
  - `TranslationProvider` 返回 `ProviderOutput`（译文 + 可选词典 + 真实提供者），`TranslationResult.provider` 不再是最长链名。
  - MyMemory 不提供词典；它胜出时由 ViewModel 的兜底查询补齐（渐进增强）。
  - 竞速语义从“全部并发”变为“首选优先、兜底接力”，p95 需用 `scripts/bench.sh` 复测。
