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

    /// 多词口语短语 -> 规范拼写（在单词级展开前匹配，避免 `thx u` 被逐词拆成 `thanks you`）。
    private static let phraseTable: [(tokens: [String], expansion: String)] = [
        (["thx", "u"], "thank you"),
        (["thx", "you"], "thank you"),
        (["thank", "u"], "thank you"),
    ]

    /// 展开文本中的口语缩写；未命中词不改动。
    /// 词边界 = 非字母数字字符（`guest` 中的 `u`/`r` 不会被误伤）。
    func expand(_ text: String) -> String {
        guard !text.isEmpty else { return text }

        enum Piece {
            case token(String)
            case separator(String)
        }

        var pieces: [Piece] = []
        var current = String()
        var inToken: Bool?

        func flush() {
            guard !current.isEmpty, let isToken = inToken else { return }
            pieces.append(isToken ? .token(current) : .separator(current))
            current.removeAll(keepingCapacity: true)
        }

        for char in text {
            let isTokenChar = char.isLetter || char.isNumber
            if inToken != isTokenChar {
                flush()
                inToken = isTokenChar
            }
            current.append(char)
        }
        flush()

        var output = String()
        output.reserveCapacity(text.count)
        var index = 0
        while index < pieces.count {
            if case .token(let first) = pieces[index],
               index + 2 < pieces.count,
               case .separator(let sep) = pieces[index + 1],
               sep.allSatisfy({ $0 == " " || $0 == "\t" }),
               case .token(let second) = pieces[index + 2] {
                let pair = [first.lowercased(), second.lowercased()]
                if let phrase = Self.phraseTable.first(where: { $0.tokens == pair }) {
                    output += phrase.expansion
                    index += 3
                    continue
                }
            }

            switch pieces[index] {
            case .token(let tok):
                if let expansion = Self.table[tok.lowercased()] {
                    output += expansion
                } else {
                    output += tok
                }
            case .separator(let sep):
                output += sep
            }
            index += 1
        }
        return output
    }
}
