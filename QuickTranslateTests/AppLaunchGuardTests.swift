import Foundation
import Testing
@testable import QuickTranslate

/// 启动守卫回归测试（单实例接管，AppDelegate）。
///
/// 事故背景：接管逻辑曾对任何同 bundle ID 进程生效，而测试宿主与正式
/// 应用共用 bundle ID。并行测试（多 worktree / CI）时，后启动的测试宿主
/// 会 terminate 掉先启动的测试宿主，runner 报
/// "The test runner exited with code 0 before finishing running tests"；
/// 测试宿主同样无权终止用户正在使用的正式实例。
/// 修复：接管只发生在生产实例之间（见 `AppDelegate.participatesInTakeover`）。
struct AppLaunchGuardTests {
    @Test("测试宿主判定：XCTest 运行器注入的环境变量")
    func testHostDetection() {
        #expect(AppDelegate.isTestHost(environment: ["XCTestConfigurationFilePath": "/tmp/config.xctestconfiguration"]))
        #expect(!AppDelegate.isTestHost(environment: [:]))
        #expect(!AppDelegate.isTestHost(environment: ["HOME": "/Users/dev"]))
    }

    @Test("开发实例判定：DerivedData 构建产物")
    func developmentArtifactDetection() {
        let derivedData = URL(fileURLWithPath:
            "/Users/dev/Library/Developer/Xcode/DerivedData/QuickTranslate-abc/Build/Products/Debug/QuickTranslate.app")
        let production = URL(fileURLWithPath: "/Applications/QuickTranslate.app")
        #expect(AppDelegate.isDevelopmentArtifact(bundleURL: derivedData))
        #expect(!AppDelegate.isDevelopmentArtifact(bundleURL: production))
        #expect(!AppDelegate.isDevelopmentArtifact(bundleURL: nil))
        // 路径仅包含前缀子串时不应误判。
        #expect(!AppDelegate.isDevelopmentArtifact(
            bundleURL: URL(fileURLWithPath: "/Applications/MyDerivedData-like/QuickTranslate.app")))
    }
}
