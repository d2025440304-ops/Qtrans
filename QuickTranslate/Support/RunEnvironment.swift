import Foundation

/// 运行环境判定。
///
/// 单实例接管（`AppDelegate`）与日志隔离（`AppLogger`）依赖同一个测试宿主
/// 判定，集中在此处，避免两处条件各自演化后悄悄漂移。
enum RunEnvironment {
    /// 是否为测试宿主：XCTest 运行器会向宿主进程注入该环境变量。
    /// 参数化便于单测注入。
    static func isTestHost(environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        environment["XCTestConfigurationFilePath"] != nil
    }
}
