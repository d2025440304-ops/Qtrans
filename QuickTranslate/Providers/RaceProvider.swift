import Foundation

/// 竞速 Provider：并发发起链上 Provider，返回第一个成功结果。
///
/// 用于「主端点在某网络区域不可达但客户端无法预知」的场景（如大陆网络屏蔽
/// Google 端点）：并行竞争、谁先成功用谁，显著降低兜底延迟。
///
/// 自适应网络（VPN 开/关均无需重启）：
/// - 熔断冷却：某 Provider 失败后短暂跳过（默认 60s），避免每次翻译都
///   陪跑不可达端点，也避免对被限流主机（HTTP 429）持续加压；
/// - 冷却期满自动重新试探，网络路径恢复后回到最优 Provider；
/// - 全部处于冷却期时放行全部（重新试探总比直接失败好）。
struct RaceProvider: TranslationProvider {
    let providers: [any TranslationProvider]
    /// 错峰启动间隔：首选立即发起，后续候选依次延迟。
    /// 正常网络下首选先返回，后续请求根本不会发出（请求预算优先）；
    /// 首选变慢或不可达时，兜底仍在可接受时间内接管。
    let hedgeDelay: Duration

    /// 熔断状态表。类引用随 struct 拷贝共享；按数组下标记录，
    /// 避免同名 Provider（如测试 mock）互相干扰。
    private let health: HealthBoard

    var name: String {
        providers.map(\.name).joined(separator: "+")
    }

    init(
        _ providers: [any TranslationProvider],
        cooldown: Duration = .seconds(60),
        hedgeDelay: Duration = .zero
    ) {
        self.providers = providers
        self.hedgeDelay = hedgeDelay
        self.health = HealthBoard(cooldown: cooldown)
    }

    func translate(text: String, sourceLanguage: String?, targetLanguage: String) async throws -> ProviderOutput {
        try Task.checkCancellation()
        let candidates = health.availableIndices(count: providers.count)
        var firstError: (any Error)?

        return try await withThrowingTaskGroup(of: (Int, Result<ProviderOutput, Error>).self) { group in
            for (offset, index) in candidates.enumerated() {
                let provider = providers[index]
                let delaySteps = offset
                let hedgeDelay = hedgeDelay
                group.addTask {
                    // 错峰启动：前 offset 个候选各等待一个 hedgeDelay。
                    // 被取消时 sleep 抛出，走下面的失败分支但不计入熔断。
                    if delaySteps > 0, hedgeDelay > .zero {
                        for _ in 0..<delaySteps {
                            try await Task.sleep(for: hedgeDelay)
                        }
                    }
                    // 子任务不抛出：把结果连同下标带回，便于记录熔断状态。
                    // 健康状态在子任务内回写：胜者提前 return 后，晚到的失败
                    // 结果不再经过消费循环，若在循环里记录会被静默丢弃，
                    // 导致熔断时好时坏（竞态）。子任务自身回写则与消费时序无关。
                    do {
                        let value = try await provider.translate(
                            text: text, sourceLanguage: sourceLanguage, targetLanguage: targetLanguage
                        )
                        health.recordSuccess(index)
                        return (index, .success(value))
                    } catch {
                        // 取消不是 Provider 故障（输入作废/任务被替换），不计入熔断；
                        // 其余失败记录后，冷却期内跳过该 Provider。
                        if !(error is CancellationError) {
                            health.recordFailure(index)
                        }
                        return (index, .failure(error))
                    }
                }
            }

            while let (_, outcome) = try await group.next() {
                switch outcome {
                case .success(let value):
                    // Structured task groups wait for their children on exit.
                    // Cancel the losing requests immediately so URLSession can
                    // release their sockets and response buffers.
                    group.cancelAll()
                    return value
                case .failure(let error):
                    if firstError == nil { firstError = error }
                }
            }
            throw (Task.isCancelled ? CancellationError() : (firstError ?? TranslationError.network))
        }
    }

    /// Provider 健康状态表：记录每个下标最近一次失败时间，冷却期内跳过。
    /// 锁保护字典：竞速子任务并发回写（AGENTS.md §5）。
    private final class HealthBoard: @unchecked Sendable {
        private let lock = NSLock()
        private var lastFailure: [Int: ContinuousClock.Instant] = [:]
        private let cooldown: Duration

        init(cooldown: Duration) {
            self.cooldown = cooldown
        }

        /// 可参与竞速的下标：不在冷却期的全部下标；若全部冷却，放行全部。
        func availableIndices(count: Int) -> [Int] {
            lock.withLock {
                let now = ContinuousClock.now
                var available: [Int] = []
                for index in 0..<count {
                    if let failure = lastFailure[index], now < failure.advanced(by: cooldown) {
                        continue
                    }
                    available.append(index)
                }
                return available.isEmpty ? Array(0..<count) : available
            }
        }

        func recordFailure(_ index: Int) {
            lock.withLock { lastFailure[index] = ContinuousClock.now }
        }

        func recordSuccess(_ index: Int) {
            _ = lock.withLock { lastFailure.removeValue(forKey: index) }
        }
    }
}
