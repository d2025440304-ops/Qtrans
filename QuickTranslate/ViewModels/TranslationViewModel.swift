import AppKit
import AVFoundation
import Foundation

/// 翻译视图模型（ARCHITECTURE.md §3）。
///
/// 职责：UI 状态、输入 debounce、请求编排、Cancellation、错误映射（AGENTS.md §5/§6）。
/// 网络请求在 async/await 中执行，不阻塞主线程；每个新输入会取消上一个未完成请求。
@MainActor
final class TranslationViewModel: ObservableObject {
    /// 翻译结果。
    @Published private(set) var resultText = ""
    /// 是否正在请求。
    @Published private(set) var isLoading = false
    /// 用户可见的错误信息（不含原始错误码）。
    @Published private(set) var errorMessage: String?
    /// 单词模式的词典卡片（PRODUCT.md 场景 C）。渐进增强：
    /// 译文先上屏，词典数据异步补齐；非单词/查询失败保持 nil。
    @Published private(set) var dictionary: DictionaryEntry?

    /// 输入文本。变化时自动调度翻译（带 debounce）。
    @Published var inputText = "" {
        didSet { scheduleTranslation() }
    }

    /// 当前翻译方向（如 "中文 -> English"）。
    @Published private(set) var directionText = "自动检测 · 中英互译"

    /// 手动选择的目标语言；nil = 跟随设置中的默认目标语言（未设置时传统中英互译）。
    /// 手动方向优先于自动检测（Phase 7 设置页的前置能力）。
    @Published var targetLanguageOverride: String? = nil {
        didSet { scheduleTranslation() }
    }

    /// 常用方案锁定的源语言；nil = 自动检测。仅由方案应用时设置。
    @Published var sourceLanguageOverride: String? = nil {
        didSet { scheduleTranslation() }
    }

    private let service: TranslationService
    private let dictionaryService: DictionaryService
    /// 测试注入的固定防抖；nil 时读取设置中的档位（改动即时生效）。
    private let debounceOverride: Duration?
    private var task: Task<Void, Never>?
    /// 词典增强任务。独立于主翻译任务：失败/取消不影响译文展示。
    private var dictionaryTask: Task<Void, Never>?
    /// 最近一次译文的源语言与目标语言，发音与词典查询使用。
    private var lastTargetLanguage = "en"
    /// 调度代数：每次调度/取消递增。回主线程写状态前校验，
    /// 保证只有最新任务能更新 UI，避免过期译文覆盖新译文。
    private var generation = 0
    /// 发音合成器（PRODUCT.md 场景 C）。
    private let speechSynthesizer = AVSpeechSynthesizer()

    init(service: TranslationService = TranslationService(),
         dictionaryService: DictionaryService = DictionaryService(),
         debounce: Duration? = nil) {
        self.service = service
        self.dictionaryService = dictionaryService
        self.debounceOverride = debounce
    }

    /// 取消当前进行中的请求。
    func cancel() {
        task?.cancel()
        task = nil
        dictionaryTask?.cancel()
        dictionaryTask = nil
        generation += 1
        isLoading = false
    }

    /// 清除结果与错误。
    func clearResult() {
        resultText = ""
        errorMessage = nil
        isLoading = false
        dictionary = nil
        directionText = Self.pendingDirectionText(
            for: targetLanguageOverride,
            defaultTarget: AppSettings().defaultTargetLanguageCode
        )
    }

    /// 恢复为设置中的默认目标语言（nil = 自动）。
    /// 面板每次唤起时调用：上一轮会话内面板中的临时切换不跨唤起保留。
    func applyDefaultTarget(_ code: String?) {
        targetLanguageOverride = code
        sourceLanguageOverride = nil
    }

    /// 应用一个常用方案：锁定源语言（可为自动）与目标语言。
    func applyPreset(_ preset: TranslationPreset) {
        sourceLanguageOverride = preset.sourceCode
        targetLanguageOverride = preset.targetCode
    }

    /// 循环切换目标语言（⌘L）：自动 → 默认目标语言 → 英文 → 中文 → 自动（去重）。
    func cycleTargetOverride() {
        var options: [String?] = [nil]
        if let code = AppSettings().defaultTargetLanguageCode, !options.contains(code) {
            options.append(code)
        }
        for code in ["en", "zh-CN"] where !options.contains(code) {
            options.append(code)
        }
        let current = targetLanguageOverride
        let index = options.firstIndex(of: current) ?? 0
        sourceLanguageOverride = nil
        targetLanguageOverride = options[(index + 1) % options.count]
    }

    /// 结果未上屏时的方向占位文案：手动方向立即反映，自动跟随默认目标语言。
    static func pendingDirectionText(for override: String?, defaultTarget: String? = nil) -> String {
        guard let override else {
            if let defaultTarget {
                return "自动检测 → \(SupportedLanguage.named(defaultTarget))"
            }
            return "自动检测 · 中英互译"
        }
        switch override {
        case "en": return "中文 → English"
        case "zh-CN": return "English → 中文"
        default: return "自动检测 → \(SupportedLanguage.named(override))"
        }
    }

    /// 完全重置（面板每次唤起时调用）：取消任务、清空输入与结果。
    /// 唤起即空白可输入（Spotlight 行为，PRODUCT.md §2）。
    func reset() {
        cancel()
        inputText = ""
        // didSet 会触发 scheduleTranslation，但空输入路径只做 clearResult。
        clearResult()
    }

    /// 填充文本并立即翻译（跳过 debounce）。
    /// 用于选中文字自动读取与粘贴场景：内容一次性到位，无需等待防抖窗口。
    func translateImmediately(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        inputText = trimmed
        // inputText 的 didSet 只调度 debounce 任务；此处立即再调度一次
        // 无意义（会互相取消）。直接复用 scheduleTranslation 的机制：
        // 将 debounce 任务替换为零等待任务即可 -> 通过 translateNow 实现。
        translateNow()
    }

    /// 选中文字回填策略：仅当用户尚未输入且读取结果未过期。
    /// 过期判定避免用户在唤起后先打字、半秒后又被旧选中覆盖。
    nonisolated static func shouldFillSelection(
        input: String,
        age: TimeInterval,
        maxAge: TimeInterval = 1.5
    ) -> Bool {
        input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && age <= maxAge
    }

    /// 回填唤起前读取到的选中文字；不满足条件时静默丢弃。
    func fillSelection(_ text: String, capturedAt: Date) {
        let age = Date().timeIntervalSince(capturedAt)
        guard Self.shouldFillSelection(input: inputText, age: age) else { return }
        translateImmediately(text)
    }

    /// 立即发起翻译（绕过 debounce），供粘贴/选中填充使用。
    private func translateNow() {
        scheduleTranslation(skipDebounce: true)
    }

    /// 将当前译文写入系统剪贴板。
    func copyResult() {
        guard !resultText.isEmpty else { return }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(resultText, forType: .string)
    }

    /// 朗读当前译文（PRODUCT.md 场景 C「发音」）：按目标语言选择系统语音。
    func speakResult() {
        guard !resultText.isEmpty else { return }
        let utterance = AVSpeechUtterance(string: resultText)
        let voiceCode = SupportedLanguage(rawValue: lastTargetLanguage)?.voiceCode ?? lastTargetLanguage
        utterance.voice = AVSpeechSynthesisVoice(language: voiceCode)
        speechSynthesizer.stopSpeaking(at: .immediate)
        speechSynthesizer.speak(utterance)
    }

    /// 生成用户可见的翻译方向文本；源目标相同时标注原文（默认目标语言原样显示）。
    static func directionText(source: String, target: String) -> String {
        if source == target {
            return "\(SupportedLanguage.named(target))（原文）"
        }
        let sourceName = source == "auto" ? "自动检测" : SupportedLanguage.named(source)
        return "\(sourceName) → \(SupportedLanguage.named(target))"
    }

    // MARK: - Private

    private func scheduleTranslation(skipDebounce: Bool = false) {
        task?.cancel()
        dictionaryTask?.cancel()
        dictionaryTask = nil
        generation += 1
        // 新输入立即作废旧词典卡片：旧词条与当前原文无关，
        // 继续展示会在译文更新前误导用户（错误状态下也不应残留）。
        dictionary = nil

        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            clearResult()
            return
        }

        let service = service
        let debounce: Duration = skipDebounce
            ? .zero
            : (debounceOverride ?? AppSettings().debounce.duration)
        let targetOverride = targetLanguageOverride
        let sourceOverride = sourceLanguageOverride
        let defaultTarget = AppSettings().defaultTargetLanguageCode
        let generation = generation
        isLoading = true
        errorMessage = nil

        // 网络请求、语言检测与 JSON 解析在后台执行（AGENTS.md §5）；
        // UI 状态只回到主线程更新。
        task = Task.detached {
            do {
                if debounce > .zero {
                    try await Task.sleep(for: debounce)
                }
                try Task.checkCancellation()

                let result = try await service.translate(
                    text: text,
                    sourceLanguage: sourceOverride,
                    targetLanguage: targetOverride,
                    defaultTargetLanguage: defaultTarget
                )

                await MainActor.run { [weak self] in
                    // 在主线程校验代数：避免「快照 isCancelled 后又取消」的窗口
                    // 导致过期结果覆盖新结果。
                    guard let self, self.generation == generation else { return }
                    self.resultText = result.translatedText
                    self.errorMessage = nil
                    self.directionText = TranslationViewModel.directionText(
                        source: result.sourceLanguage,
                        target: result.targetLanguage
                    )
                    self.isLoading = false
                    self.lastTargetLanguage = result.targetLanguage
                    // 译文与词典同源返回：先上屏，缺词典时才走兜底查询。
                    // 源目标相同（默认语言原样显示）时不查词典，免得同语种释义误导。
                    self.dictionary = result.dictionary
                    if result.sourceLanguage != result.targetLanguage, result.dictionary?.isEmpty != false {
                        self.scheduleEnrichment(
                            text: text,
                            source: result.sourceLanguage,
                            target: result.targetLanguage,
                            generation: generation
                        )
                    }
                    // 端到端延迟埋点：输入停止 -> 译文上屏。只记录长度与毫秒数，
                    // 不记录任何用户内容（AGENTS.md §8）。
                    AppLogger.perf.info(
                        "Translate latency: \(result.latency * 1000, format: .fixed(precision: 1)) ms, provider=\(result.provider, privacy: .public), chars=\(text.count)"
                    )
                }
            } catch is CancellationError {
                // 被取消的任务不修改状态：新任务（若有）已经接管 isLoading。
            } catch {
                await MainActor.run { [weak self] in
                    guard let self, self.generation == generation else { return }
                    // 统一用户可理解信息（TRANSLATION.md §12），不泄露原始错误。
                    self.resultText = ""
                    self.errorMessage = "翻译失败，请检查网络后重试"
                    self.isLoading = false
                }
            }
        }
    }

    /// 单词渐进增强（PRODUCT.md 场景 C）：译文上屏后异步补充词典卡片。
    /// 仅单词触发；失败静默（增强信息不干扰主流程）；新输入到来即取消。
    private func scheduleEnrichment(text: String, source: String, target: String, generation: Int) {
        guard AppSettings().showDictionary,
              DictionaryService.isWordLike(text) else { return }
        let service = dictionaryService
        dictionaryTask = Task.detached { [weak self] in
            let entry = try? await service.lookup(text, source, target)
            await MainActor.run { [weak self] in
                guard let self, self.generation == generation, !Task.isCancelled else { return }
                self.dictionary = entry
            }
        }
    }
}
