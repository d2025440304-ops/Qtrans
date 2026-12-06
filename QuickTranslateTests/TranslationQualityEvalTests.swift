import Foundation
import Testing
@testable import QuickTranslate

/// 翻译质量评估语料（Tests/Fixtures/translation_cases.json，TRANSLATION.md §13）。
///
/// 评估语义遵循语料自述（`evaluationNote`）：本语料是质量信号而非逐字断言——
/// - `mustPreserve`：必须原样保留的 token（代码/API/专有名词），硬性断言；
/// - `forbiddenKeywords`：禁止出现的误译，硬性断言；
/// - `expectedKeywords`：核心语义词，按命中率打分（软信号，不作断言）。
struct QualityFixture: Decodable {
    struct Category: Decodable {
        let id: String
        let name: String
    }

    struct EvalCase: Decodable {
        let id: String
        let category: String
        let mode: String
        let sourceText: String
        let sourceLanguage: String
        let targetLanguage: String
        let mustPreserve: [String]
        let expectedKeywords: [String]
        let forbiddenKeywords: [String]?
        let notes: String?
    }

    let schemaVersion: Int
    let categories: [Category]
    let cases: [EvalCase]
}

/// 单个用例的评估结果。
struct QualityCaseResult {
    let id: String
    let category: String
    let sourceText: String
    let translatedText: String
    let requestFailed: Bool
    let mustPreserveMisses: [String]
    let forbiddenHits: [String]
    let keywordHits: Int
    let keywordTotal: Int
    let latency: TimeInterval

    /// 硬性断言：保留项全部命中且未出现禁用词。请求失败的用例视为不通过。
    var passed: Bool { !requestFailed && mustPreserveMisses.isEmpty && forbiddenHits.isEmpty }

    var keywordRate: Double { keywordTotal == 0 ? 1 : Double(keywordHits) / Double(keywordTotal) }
}

/// 翻译质量评估 runner（TODO「翻译质量测试工具」/ TRANSLATION.md §13）。
///
/// 真实联网调用默认 Provider 链执行语料，校验 mustPreserve / forbiddenKeywords
/// 硬性断言，统计 expectedKeywords 命中率，输出 Markdown 报告到
/// `Tests/Reports/translation-quality-report.md` 并打印。
///
/// 依赖网络、总耗时约 30s，不进常规测试循环。触发方式（二选一）：
/// 1. `touch Tests/run-quality-eval` 后运行测试，跑完删除标记；
///    （xcodebuild 不会把 shell 环境变量透传给测试进程，故用标记文件触发）
/// 2. 在 Xcode scheme 的 Test Action 环境变量中设置 `RUN_QUALITY_EVAL=1`。
struct TranslationQualityEvalTests {
    /// 用例间隔，避免连续请求触发免费端点限流。
    private static let requestInterval: Duration = .milliseconds(300)

    /// 评估是否被请求：标记文件存在，或环境变量 RUN_QUALITY_EVAL=1。
    static var evalRequested: Bool {
        if ProcessInfo.processInfo.environment["RUN_QUALITY_EVAL"] == "1" { return true }
        let marker = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Tests/run-quality-eval")
        return FileManager.default.fileExists(atPath: marker.path)
    }

    @Test("翻译质量评估（联网，需显式触发）",
          .enabled(if: evalRequested))
    func evaluateFixtureCases() async throws {
        let fixture = try Self.loadFixture()
        // 免 Key 链路：排除 ldfy（其 API Key 在 Keychain，测试进程签名不同，
        // 读取会触发系统密码弹窗；评估只考察翻译质量，无需 ldfy 参与）。
        let service = TranslationService(
            provider: RaceProvider([GoogleTranslateProvider(), MyMemoryProvider()])
        )
        var results: [QualityCaseResult] = []

        for evalCase in fixture.cases {
            let start = Date()
            let result: TranslationResult
            do {
                result = try await service.translate(
                    text: evalCase.sourceText,
                    targetLanguage: Self.mapTargetLanguage(evalCase.targetLanguage)
                )
            } catch {
                // 单例失败不中断评估：记为不通过并继续，报告里标注请求失败。
                results.append(QualityCaseResult(
                    id: evalCase.id, category: evalCase.category,
                    sourceText: evalCase.sourceText, translatedText: "",
                    requestFailed: true, mustPreserveMisses: evalCase.mustPreserve,
                    forbiddenHits: [], keywordHits: 0, keywordTotal: evalCase.expectedKeywords.count,
                    latency: Date().timeIntervalSince(start)
                ))
                Issue.record("[\(evalCase.id)] 请求失败：\(String(describing: error))")
                continue
            }

            let translated = result.translatedText
            let misses = evalCase.mustPreserve.filter { !translated.contains($0) }
            let forbidden = (evalCase.forbiddenKeywords ?? []).filter { translated.contains($0) }
            let hits = evalCase.expectedKeywords.filter { translated.contains($0) }.count

            results.append(QualityCaseResult(
                id: evalCase.id, category: evalCase.category,
                sourceText: evalCase.sourceText, translatedText: translated,
                requestFailed: false,
                mustPreserveMisses: misses, forbiddenHits: forbidden,
                keywordHits: hits, keywordTotal: evalCase.expectedKeywords.count,
                latency: result.latency
            ))

            #expect(misses.isEmpty, "[\(evalCase.id)] mustPreserve 未保留：\(misses)，译文：\(translated)")
            #expect(forbidden.isEmpty, "[\(evalCase.id)] forbiddenKeywords 违例：\(forbidden)，译文：\(translated)")
            try await Task.sleep(for: Self.requestInterval)
        }

        let report = Self.makeReport(results: results, categories: fixture.categories)
        try Self.writeReport(report)
        print(report)
    }

    // MARK: - 语料加载与映射

    /// 语料与测试源码同仓库：从 #filePath 推导仓库根（QuickTranslateTests/..）。
    static func loadFixture() throws -> QualityFixture {
        // 优先读测试 bundle 内的副本：仓库位于 iCloud 时，直接读 Documents
        // 会触发按需下载，测试可能挂起数分钟。
        if let url = Bundle(for: FixtureBundleToken.self)
            .url(forResource: "translation_cases", withExtension: "json") {
            let data = try Data(contentsOf: url)
            return try JSONDecoder().decode(QualityFixture.self, from: data)
        }
        // 回退：非 bundle 场景（例如直接脚本读取仓库文件）。
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // QuickTranslateTests/
            .deletingLastPathComponent()   // 仓库根
            .appendingPathComponent("Tests/Fixtures/translation_cases.json")
        let data = try Data(contentsOf: url)
        return try JSONDecoder().decode(QualityFixture.self, from: data)
    }

    /// 语料目标语言（zh/en）→ 服务层代码（zh-CN/en）。
    static func mapTargetLanguage(_ language: String) -> String {
        language == "zh" ? "zh-CN" : language
    }

    // MARK: - 报告

    static func makeReport(results: [QualityCaseResult], categories: [QualityFixture.Category]) -> String {
        let total = results.count
        let passedCount = results.filter(\.passed).count
        let preserveMissed = results.reduce(0) { $0 + $1.mustPreserveMisses.count }
        let keywordHits = results.reduce(0) { $0 + $1.keywordHits }
        let keywordTotal = results.reduce(0) { $0 + $1.keywordTotal }
        let keywordRate = keywordTotal == 0 ? 1 : Double(keywordHits) / Double(keywordTotal)
        let avgLatency = total == 0 ? 0 : results.reduce(0.0) { $0 + $1.latency } / Double(total)

        var lines: [String] = []
        lines.append("# QuickTranslate 翻译质量报告")
        lines.append("")
        lines.append("- 时间：\(Self.timestamp)")
        lines.append("- 用例：\(total) ｜ 硬性断言通过：\(passedCount)（mustPreserve 缺失 \(preserveMissed) 项，forbidden 违例 \(results.reduce(0) { $0 + $1.forbiddenHits.count }) 处）")
        lines.append("- expectedKeywords 命中率：\(String(format: "%.1f%%", keywordRate * 100))（\(keywordHits)/\(keywordTotal)）")
        lines.append("- 平均延迟：\(String(format: "%.0f", avgLatency * 1000)) ms")
        lines.append("")
        lines.append("| 用例 | 类别 | 硬性断言 | 关键词 | 延迟 | 问题 |")
        lines.append("|---|---|---|---|---|---|")
        for r in results {
            let problem: String
            if r.requestFailed {
                problem = "请求失败"
            } else {
                var items: [String] = []
                if !r.mustPreserveMisses.isEmpty { items.append("缺失保留项 \(r.mustPreserveMisses.joined(separator: ", "))") }
                if !r.forbiddenHits.isEmpty { items.append("禁用词 \(r.forbiddenHits.joined(separator: ", "))") }
                problem = items.joined(separator: "；")
            }
            let verdict = r.passed ? "✅" : "❌"
            let latency = String(format: "%.0f", r.latency * 1000)
            lines.append("| \(r.id) | \(r.category) | \(verdict) | \(r.keywordHits)/\(r.keywordTotal) | \(latency)ms | \(problem) |")
        }
        lines.append("")
        lines.append("## 分类汇总")
        lines.append("")
        lines.append("| 类别 | 用例 | 硬性通过 | 关键词命中 |")
        lines.append("|---|---|---|---|")
        let categoryNames = Dictionary(uniqueKeysWithValues: categories.map { ($0.id, $0.name) })
        for categoryId in Dictionary(grouping: results, by: \.category).keys.sorted() {
            let group = results.filter { $0.category == categoryId }
            let hits = group.reduce(0) { $0 + $1.keywordHits }
            let all = group.reduce(0) { $0 + $1.keywordTotal }
            let name = categoryNames[categoryId] ?? categoryId
            lines.append("| \(name)（\(categoryId)） | \(group.count) | \(group.filter(\.passed).count) | \(hits)/\(all) |")
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    static func writeReport(_ report: String) throws {
        let dir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Tests/Reports")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try report.write(to: dir.appendingPathComponent("translation-quality-report.md"),
                         atomically: true, encoding: .utf8)
    }

    private static var timestamp: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: Date())
    }
}

/// 用于定位测试 bundle 的锚点类型。
private final class FixtureBundleToken {}

/// 语料文件本身的 schema 健全性（进常规测试循环，不联网）。
/// 防止手工编辑语料后结构漂移导致评估 runner 失真。
struct QualityFixtureSchemaTests {
    @Test("语料可解析且结构健全")
    func fixtureDecodesAndIsSane() throws {
        let fixture = try TranslationQualityEvalTests.loadFixture()

        #expect(fixture.schemaVersion == 1)
        #expect(!fixture.cases.isEmpty)

        let ids = fixture.cases.map(\.id)
        #expect(Set(ids).count == ids.count, "用例 id 必须唯一")

        let categoryIds = Set(fixture.categories.map(\.id))
        for evalCase in fixture.cases {
            #expect(categoryIds.contains(evalCase.category), "[\(evalCase.id)] category 未在 categories 中声明")
            #expect(!evalCase.sourceText.isEmpty)
            #expect(evalCase.mustPreserve.allSatisfy { !$0.isEmpty })
        }
    }

    @Test("目标语言映射 zh → zh-CN")
    func targetLanguageMapping() {
        #expect(TranslationQualityEvalTests.mapTargetLanguage("zh") == "zh-CN")
        #expect(TranslationQualityEvalTests.mapTargetLanguage("en") == "en")
    }
}
