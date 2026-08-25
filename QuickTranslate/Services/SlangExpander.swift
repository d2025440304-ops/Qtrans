import Foundation

/// 英文口语缩写展开（本地词边界替换，零网络开销、零延迟、隐私安全）。
///
/// 只负责把常见短信/网络缩写恢复成规范拼写，不做上下文消歧。
/// 实现：按非字母数字边界切 token，`Set` 查表替换，单次遍历，
/// 无正则编译/匹配开销（旧实现对每条规则跑一次全文正则替换）。
struct SlangExpander: Sendable {
    /// 缩写 -> 规范拼写（全小写）。查表大小写不敏感。
    private static let table: [String: String] = Dictionary(
        uniqueKeysWithValues: [
            ("gotta", "got to"), ("gonna", "going to"), ("wanna", "want to"),
            ("gimme", "give me"), ("lemme", "let me"), ("kinda", "kind of"),
            ("sorta", "sort of"), ("dunno", "don't know"), ("ttyl", "talk to you later"),
            ("rofl", "rolling on the floor laughing"), ("idk", "I don't know"),
            ("imo", "in my opinion"), ("tbh", "to be honest"), ("btw", "by the way"),
            ("brb", "be right back"), ("gtg", "got to go"), ("omg", "oh my god"),
            ("smh", "shaking my head"), ("nvm", "never mind"), ("afk", "away from keyboard"),
            ("fyi", "for your information"), ("omw", "on my way"), ("ppl", "people"),
            ("ikr", "I know, right"), ("thx", "thanks"), ("pls", "please"),
            ("plz", "please"), ("cuz", "because"), ("bc", "because"),
            ("tho", "though"), ("lol", "laugh out loud"), ("ur", "you're"),
            ("im", "I'm"), ("rn", "right now"), ("jk", "just kidding"),
            ("ty", "thank you"), ("np", "no problem"), ("yw", "you're welcome"),
            ("r", "are"), ("u", "you"),
        ].map { ($0.0, $0.1) }
    )

    /// 展开文本中的口语缩写；未命中词不改动。
    /// 词边界 = 非字母数字字符（`guest` 中的 `u`/`r` 不会被误伤）。
    func expand(_ text: String) -> String {
        guard !text.isEmpty else { return text }

        var output = String()
        output.reserveCapacity(text.count)
        var currentToken = String()

        func flushToken() {
            guard !currentToken.isEmpty else { return }
            if let expansion = Self.table[currentToken.lowercased()] {
                output += expansion
            } else {
                output += currentToken
            }
            currentToken.removeAll(keepingCapacity: true)
        }

        for char in text {
            if char.isLetter || char.isNumber {
                currentToken.append(char)
            } else {
                flushToken()
                output.append(char)
            }
        }
        flushToken()
        return output
    }
}
