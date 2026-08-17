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

    /// 输入文本。变化时自动调度翻译（带 debounce）。
    @Published var inputText = "" {
        didSet { scheduleTranslation() }
    }

    private let service: TranslationService
    private let debounce: Duration
    private var task: Task<Void, Never>?

    init(service: TranslationService = TranslationService(),
         debounce: Duration = .milliseconds(250)) {
        self.service = service
        self.debounce = debounce
    }

    /// 取消当前进行中的请求。
    func cancel() {
        task?.cancel()
        task = nil
        isLoading = false
    }

    /// 清除结果与错误。
    func clearResult() {
        resultText = ""
        errorMessage = nil
        isLoading = false
    }

    // MARK: - Private

    private func scheduleTranslation() {
        task?.cancel()

        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            clearResult()
            return
        }

        let target = AppDefaults.TargetLanguage.code
        isLoading = true
        errorMessage = nil

        task = Task { [weak self] in
            do {
                try await Task.sleep(for: self?.debounce ?? .milliseconds(250))
                try Task.checkCancellation()

                let result = try await self?.service.translate(text: text, targetLanguage: target)
                guard let result, !Task.isCancelled else { return }

                self?.resultText = result.translatedText
                self?.isLoading = false
            } catch is CancellationError {
                self?.isLoading = false
            } catch {
                guard !Task.isCancelled else { return }
                // 统一用户可理解信息（TRANSLATION.md §12），不泄露原始错误。
                self?.resultText = ""
                self?.errorMessage = "翻译失败，请检查网络后重试"
                self?.isLoading = false
            }
        }
    }
}
