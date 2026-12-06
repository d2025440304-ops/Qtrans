// send-hotkey.swift —— 为 bench.sh 合成 ⌃⌘M
//
// 用法：swift scripts/send-hotkey.swift [次数] [间隔秒]
// 需要运行进程具备「辅助功能」权限，否则退出码 2。

import ApplicationServices
import Foundation

let args = Array(CommandLine.arguments.dropFirst())
let count = args.first.flatMap(Int.init) ?? 10
let interval = args.dropFirst().first.flatMap(Double.init) ?? 1.2

guard AXIsProcessTrusted() else {
    FileHandle.standardError.write(Data(
        "send-hotkey: 当前进程没有辅助功能权限\n".utf8
    ))
    exit(2)
}

let source = CGEventSource(stateID: .hidSystemState)
let keyCodeM: CGKeyCode = 0x2E

func pressHotkey() {
    guard let down = CGEvent(keyboardEventSource: source, virtualKey: keyCodeM, keyDown: true),
          let up = CGEvent(keyboardEventSource: source, virtualKey: keyCodeM, keyDown: false) else {
        return
    }
    down.flags = [.maskControl, .maskCommand]
    up.flags = [.maskControl, .maskCommand]
    down.post(tap: .cghidEventTap)
    up.post(tap: .cghidEventTap)
}

for index in 0..<count {
    pressHotkey()
    usleep(useconds_t(interval * 1_000_000))
    // 第二次按下隐藏窗口，保证下一轮是「显示」而非「隐藏」。
    pressHotkey()
    usleep(400_000)
    FileHandle.standardError.write(Data("sample \(index + 1)/\(count)\n".utf8))
}
