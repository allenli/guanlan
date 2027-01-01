import Foundation
import CryptoKit

// MARK: - 应用路径

enum AppPaths {
    static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("Guanlan", isDirectory: true)
    }

    static var libraryFile: URL {
        supportDirectory.appendingPathComponent("library.json")
    }

    static func ensureSupportDirectory() {
        try? FileManager.default.createDirectory(at: supportDirectory, withIntermediateDirectories: true)
    }
}

// MARK: - 稳定 ID

enum StableID {
    static func sha256(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    /// 文章 ID 由源 ID + 原文 GUID/链接派生，跨启动保持稳定。
    static func articleID(sourceID: UUID, externalKey: String) -> String {
        let key = externalKey.trimmingCharacters(in: .whitespacesAndNewlines)
        return sha256(sourceID.uuidString + "|" + key).prefix(32).description
    }
}

// MARK: - 文本清洗

enum HTMLText {
    private static let scriptRegex = try! NSRegularExpression(
        pattern: "<script[^>]*>[\\s\\S]*?</script>|<style[^>]*>[\\s\\S]*?</style>|<noscript[^>]*>[\\s\\S]*?</noscript>",
        options: [.caseInsensitive]
    )
    private static let commentRegex = try! NSRegularExpression(pattern: "<!--[\\s\\S]*?-->", options: [])
    private static let tagRegex = try! NSRegularExpression(pattern: "<[^>]+>", options: [.caseInsensitive])
    private static let spaceRegex = try! NSRegularExpression(pattern: "[ \t 　]+", options: [])
    private static let manyNewlineRegex = try! NSRegularExpression(pattern: "\\n{3,}", options: [])

    /// 将 HTML 转为可读纯文本。
    static func plainText(_ html: String, multiline: Bool = false) -> String {
        guard !html.isEmpty else { return "" }
        var text = html
        text = scriptRegex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
        text = commentRegex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
        text = text.replacingOccurrences(
            of: "<\\s*(br|/p|/div|/li|/h[1-6]|/tr|/blockquote)\\s*/?>",
            with: "\n",
            options: [.regularExpression, .caseInsensitive]
        )
        text = tagRegex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
        text = decodeEntities(text)
        text = spaceRegex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: " ")
        if multiline {
            let lines = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            text = lines.joined(separator: "\n")
            text = manyNewlineRegex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "\n\n")
        } else {
            text = text.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).joined(separator: " ")
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 转义 HTML 文本。
    static func escape(_ text: String, quote: Bool = false) -> String {
        var result = text
        result = result.replacingOccurrences(of: "&", with: "&amp;")
        result = result.replacingOccurrences(of: "<", with: "&lt;")
        result = result.replacingOccurrences(of: ">", with: "&gt;")
        if quote {
            result = result.replacingOccurrences(of: "\"", with: "&quot;")
            result = result.replacingOccurrences(of: "'", with: "&#39;")
        }
        return result
    }

    /// 解码常见 HTML 实体（命名 + 十进制 + 十六进制）。
    static func decodeEntities(_ input: String) -> String {
        guard input.contains("&") else { return input }
        var result = String()
        result.reserveCapacity(input.count)
        var index = input.startIndex
        while index < input.endIndex {
            let character = input[index]
            if character == "&", let semicolon = input[index...].firstIndex(of: ";") {
                let distance = input.distance(from: index, to: semicolon)
                if distance <= 12 {
                    let body = String(input[input.index(after: index)..<semicolon])
                    if let decoded = decodeEntityBody(body) {
                        result += decoded
                        index = input.index(after: semicolon)
                        continue
                    }
                }
            }
            result.append(character)
            index = input.index(after: index)
        }
        return result
    }

    private static let namedEntities: [String: String] = [
        "amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'",
        "nbsp": "\u{00A0}", "ensp": " ", "emsp": " ", "thinsp": " ",
        "hellip": "…", "mdash": "—", "ndash": "–", "middot": "·",
        "lsquo": "‘", "rsquo": "’", "ldquo": "“", "rdquo": "”",
        "laquo": "«", "raquo": "»", "bull": "•", "copy": "©",
        "reg": "®", "trade": "™", "times": "×", "divide": "÷",
        "deg": "°", "plusmn": "±", "sup2": "²", "sup3": "³",
        "frac12": "½", "frac14": "¼", "frac34": "¾", "euro": "€",
        "pound": "£", "yen": "¥", "cent": "¢", "sect": "§",
        "para": "¶", "dagger": "†", "permil": "‰", "prime": "′",
        "larr": "←", "rarr": "→", "uarr": "↑", "darr": "↓",
        "harr": "↔", "hearts": "♥", "spades": "♠", "clubs": "♣",
        "diams": "♦", "loz": "◊", "infin": "∞", "ne": "≠",
        "le": "≤", "ge": "≥", "minus": "−", "star": "☆"
    ]

    private static func decodeEntityBody(_ body: String) -> String? {
        if body.hasPrefix("#") {
            let raw = String(body.dropFirst())
            let value: UInt32?
            if raw.lowercased().hasPrefix("x") {
                value = UInt32(raw.dropFirst(), radix: 16)
            } else {
                value = UInt32(raw, radix: 10)
            }
            if let value, let scalar = UnicodeScalar(value) {
                return String(scalar)
            }
            return nil
        }
        return namedEntities[body.lowercased()]
    }

    /// 移除危险标签与属性，将相对链接、图片地址转换为绝对地址。
    static func sanitize(_ html: String, baseURL: URL?) -> String {
        guard !html.isEmpty else { return "" }
        var output = html
        // 去掉脚本、iframe、表单等可执行/嵌入内容
        output = stripTags(
            andContentOf: ["script", "style", "iframe", "frame", "object", "embed", "form", "input", "button", "textarea", "select", "noscript", "svg"],
            in: output
        )
        // 去掉事件属性
        output = output.replacingOccurrences(
            of: "\\s+on[a-zA-Z]+\\s*=\\s*(\"[^\"]*\"|'[^']*'|[^\\s>]+)",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        // 阻止 javascript: 等协议
        output = output.replacingOccurrences(
            of: "(href|src)\\s*=\\s*([\"'])\\s*javascript:[^\"']*\\2",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        output = output.replacingOccurrences(
            of: "(href|src)\\s*=\\s*([\"'])\\s*data:[^\"']*\\2",
            with: "",
            options: [.regularExpression, .caseInsensitive]
        )
        if let baseURL {
            output = rewriteRelativeURLs(in: output, base: baseURL)
        }
        return output
    }

    /// 移除指定标签及其内部内容。
    static func stripTags(andContentOf tags: [String], in html: String) -> String {
        var output = html
        for tag in tags {
            let pattern = "<\(tag)\\b[^>]*>[\\s\\S]*?</\(tag)\\s*>"
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) {
                output = regex.stringByReplacingMatches(in: output, range: NSRange(output.startIndex..., in: output), withTemplate: " ")
            }
        }
        return output
    }

    /// 将 src/href 相对地址转换为绝对地址。
    static func rewriteRelativeURLs(in html: String, base: URL) -> String {
        guard let regex = try? NSRegularExpression(
            pattern: "(href|src)\\s*=\\s*(\"|')([^\"']+)(\"|')",
            options: [.caseInsensitive]
        ) else { return html }
        let ns = html as NSString
        let matches = regex.matches(in: html, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return html }
        var result = html
        for match in matches.reversed() {
            guard match.numberOfRanges >= 4 else { continue }
            let attr = ns.substring(with: match.range(at: 1))
            let quote = ns.substring(with: match.range(at: 2))
            let value = ns.substring(with: match.range(at: 3))
            guard let absolute = URLTool.absolute(value, base: base)?.absoluteString else { continue }
            let replacement = "\(attr)=\(quote)\(absolute)\(quote)"
            if let range = Range(match.range, in: result) {
                result.replaceSubrange(range, with: replacement)
            }
        }
        return result
    }

    /// 从 HTML 中提取最具代表性的图片地址。
    static func firstImageURL(in html: String, baseURL: URL?) -> String? {
        guard let regex = try? NSRegularExpression(
            pattern: "<img[^>]+(?:data-src|data-original|data-lazy-src|src)\\s*=\\s*(\"|')([^\"']+)\\1",
            options: [.caseInsensitive]
        ) else { return nil }
        let ns = html as NSString
        for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            guard match.numberOfRanges >= 3 else { continue }
            let candidate = ns.substring(with: match.range(at: 2))
            if candidate.hasPrefix("data:") { continue }
            if let url = URLTool.absolute(candidate, base: baseURL)?.absoluteString {
                return url
            }
        }
        return nil
    }
}

// MARK: - URL 工具

enum URLTool {
    /// 补全相对地址；拒绝 javascript:、data: 等非网页地址。
    static func absolute(_ raw: String, base: URL?) -> URL? {
        let value = HTMLText.decodeEntities(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return nil }
        let lowered = value.lowercased()
        guard !lowered.hasPrefix("javascript:"),
              !lowered.hasPrefix("data:"),
              !lowered.hasPrefix("mailto:"),
              !lowered.hasPrefix("#") else { return nil }
        if lowered.hasPrefix("//") {
            let scheme = base?.scheme ?? "https"
            return URL(string: scheme + ":" + value)
        }
        if let url = URL(string: value), url.scheme != nil {
            return url
        }
        return URL(string: value, relativeTo: base)?.absoluteURL
    }

    /// 用于去重的规范化链接：去掉 fragment 与跟踪参数，统一末尾斜杠。
    static func dedupeKey(_ raw: String) -> String {
        guard let url = URL(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        }
        components.fragment = nil
        let trackingPrefixes = ["utm_", "spm", "from", "ref", "share", "fbclid", "gclid", "cmp", "mod", "siteid"]
        components.queryItems = components.queryItems?.filter { item in
            let name = item.name.lowercased()
            return !trackingPrefixes.contains(where: { name.hasPrefix($0) })
        }
        if components.queryItems?.isEmpty == true {
            components.queryItems = nil
        }
        var path = components.path
        if path.count > 1, path.hasSuffix("/") {
            path.removeLast()
        }
        components.path = path
        components.host = components.host?.lowercased()
        return components.string ?? raw
    }

    static func isHTTP(_ url: String) -> Bool {
        guard let scheme = URL(string: url)?.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https"
    }

    static func host(_ url: String) -> String {
        URL(string: url)?.host ?? ""
    }

    /// 注册域（近似实现，足以识别跨站跳转）。
    static func registrableDomain(_ host: String) -> String {
        let parts = host.lowercased().split(separator: ".")
        guard parts.count > 2 else { return host.lowercased() }
        return parts.suffix(2).joined(separator: ".")
    }

    static func join(parent: String, child: String) -> String {
        guard let parentURL = URL(string: parent) else { return child }
        return URLTool.absolute(child, base: parentURL)?.absoluteString ?? child
    }
}

// MARK: - 文本度量

enum TextMetrics {
    private static let cjkRanges: [ClosedRange<UInt32>] = [
        0x4E00...0x9FFF,   // CJK 统一表意文字
        0x3400...0x4DBF,   // 扩展 A
        0x3040...0x30FF,   // 日文假名
        0xAC00...0xD7AF,   // 韩文
        0xF900...0xFAFF
    ]

    static func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        cjkRanges.contains { $0.contains(scalar.value) }
    }

    /// 中文字符按字计数，拉丁文按词计数。
    static func wordCount(_ text: String) -> Int {
        var count = 0
        var inLatinWord = false
        for scalar in text.unicodeScalars {
            if isCJK(scalar) {
                count += 1
                inLatinWord = false
            } else if scalar.properties.isAlphabetic {
                if !inLatinWord {
                    count += 1
                    inLatinWord = true
                }
            } else {
                inLatinWord = false
            }
        }
        return count
    }

    static func readingMinutes(_ text: String) -> Int {
        let count = wordCount(text)
        return max(1, Int(ceil(Double(count) / 380.0)))
    }
}

// MARK: - 日期解析

enum DateParsing {
    private static let lock = NSLock()
    private static let locales = [Locale(identifier: "en_US_POSIX"), Locale(identifier: "zh_CN")]

    private static let patterns: [String] = [
        "EEE, dd MMM yyyy HH:mm:ss Z",
        "EEE, d MMM yyyy HH:mm:ss Z",
        "EEE, dd MMM yyyy HH:mm:ss zzz",
        "EEE, dd MMM yyyy HH:mm Z",
        "EEEE, dd MMM yyyy HH:mm:ss Z",
        "dd MMM yyyy HH:mm:ss Z",
        "EEE MMM dd HH:mm:ss yyyy",
        "yyyy-MM-dd'T'HH:mm:ssZ",
        "yyyy-MM-dd'T'HH:mm:ss.SSSZ",
        "yyyy-MM-dd'T'HH:mm:ss",
        "yyyy-MM-dd HH:mm:ss Z",
        "yyyy-MM-dd HH:mm:ss",
        "yyyy-MM-dd HH:mm",
        "yyyy-MM-dd",
        "yyyy/MM/dd HH:mm:ss",
        "yyyy/MM/dd HH:mm",
        "yyyy/MM/dd",
        "yyyy.MM.dd HH:mm",
        "yyyy年M月d日 HH:mm",
        "yyyy年MM月dd日 HH:mm",
        "yyyy年M月d日HH时mm分",
        "yyyy年M月d日",
        "M月d日 HH:mm",
        "MM-dd HH:mm",
        "MM-dd",
        "yyyyMMddHHmmss",
        "yyyyMMdd"
    ]

    private static let isoWithFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    private static let isoBasic: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    /// 解析常见订阅源与新闻网站日期格式。
    static func parse(_ raw: String, now: Date = Date()) -> Date? {
        let rawValue = HTMLText.decodeEntities(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rawValue.isEmpty else { return nil }
        // 部分政府/安全公告源使用 RFC822 两位年份（如 Wed, 25 Nov 26 12:00:00 +0000）。
        let value = normalizedTwoDigitYear(rawValue)

        if let date = isoWithFractional.date(from: value) ?? isoBasic.date(from: value) {
            return date
        }
        if let relative = parseRelative(value, now: now) {
            return relative
        }
        lock.lock()
        defer { lock.unlock() }
        for locale in locales {
            for pattern in patterns {
                let formatter = DateFormatter()
                formatter.locale = locale
                formatter.timeZone = TimeZone.current
                formatter.dateFormat = pattern
                formatter.isLenient = true
                if let date = formatter.date(from: value) {
                    return date
                }
            }
        }
        // 处理 "2026-11-26T14:30:00+08:00" 截断后仍失败的情况
        if let range = value.range(of: #"\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}:\d{2}"#, options: .regularExpression) {
            let trimmed = String(value[range])
            for pattern in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss"] {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.timeZone = TimeZone.current
                formatter.dateFormat = pattern
                if let date = formatter.date(from: trimmed) { return date }
            }
        }
        return nil
    }

    private static func parseRelative(_ value: String, now: Date) -> Date? {
        let patterns: [(String, TimeInterval)] = [
            ("刚刚", 0),
            ("\\s*(\\d+)\\s*秒前", 1),
            ("\\s*(\\d+)\\s*分钟前", 60),
            ("\\s*(\\d+)\\s*小时前", 3600),
            ("\\s*(\\d+)\\s*天前", 86400)
        ]
        for (pattern, unit) in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) {
                if pattern == "刚刚" { return now }
                if match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: value),
                   let amount = Double(value[range]) {
                    return now.addingTimeInterval(-amount * unit)
                }
            }
        }
        if value.hasPrefix("今天") { return nil }
        return nil
    }

    /// 从一段网页文本中查找日期（用于网页列表解析）。
    static func findDate(in text: String, now: Date = Date()) -> Date? {
        // 1. 明确带年份的日期时间
        let fullPatterns: [(String, String)] = [
            (#"\d{4}-\d{1,2}-\d{1,2}\s+\d{1,2}:\d{2}"#, "yyyy"),
            (#"\d{4}/\d{1,2}/\d{1,2}\s+\d{1,2}:\d{2}"#, "yyyy"),
            (#"\d{4}年\d{1,2}月\d{1,2}日\s*\d{1,2}:\d{2}"#, "yyyy"),
            (#"\d{4}-\d{1,2}-\d{1,2}"#, "yyyy"),
            (#"\d{4}/\d{1,2}/\d{1,2}"#, "yyyy"),
            (#"\d{4}年\d{1,2}月\d{1,2}日"#, "yyyy")
        ]
        for (pattern, _) in fullPatterns {
            if let raw = firstMatch(pattern, in: text), let date = parse(raw, now: now) {
                return date
            }
        }
        // 2. 当年省略年份的 "11-26 14:26"
        if let regex = try? NSRegularExpression(pattern: #"(?<!\d)(\d{1,2})-(\d{1,2})\s+(\d{1,2}):(\d{2})(?!\d)"#),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           match.numberOfRanges >= 5,
           let monthRange = Range(match.range(at: 1), in: text),
           let dayRange = Range(match.range(at: 2), in: text),
           let hourRange = Range(match.range(at: 3), in: text),
           let minuteRange = Range(match.range(at: 4), in: text),
           let month = Int(text[monthRange]), let day = Int(text[dayRange]),
           let hour = Int(text[hourRange]), let minute = Int(text[minuteRange]) {
            var components = Calendar.current.dateComponents([.year], from: now)
            components.month = month
            components.day = day
            components.hour = hour
            components.minute = minute
            components.second = 0
            if let date = Calendar.current.date(from: components) {
                if date.timeIntervalSince(now) > 86_400 {
                    components.year = (components.year ?? 2026) - 1
                    return Calendar.current.date(from: components)
                }
                return date
            }
        }
        // 3. 相对时间
        let relativePatterns: [(String, TimeInterval)] = [
            (#"\d{1,2}\s*分钟前"#, 60),
            (#"\d{1,2}\s*小时前"#, 3600),
            (#"\d{1,2}\s*天前"#, 86400)
        ]
        for (pattern, unit) in relativePatterns {
            if let raw = firstMatch(pattern, in: text),
               let digits = firstMatch(#"\d{1,2}"#, in: raw), let amount = Double(digits) {
                return now.addingTimeInterval(-amount * unit)
            }
        }
        if let raw = firstMatch(#"昨天\s*\d{1,2}:\d{2}"#, in: text) {
            let time = raw.replacingOccurrences(of: "昨天", with: "").trimmingCharacters(in: .whitespaces)
            guard let yesterday = Calendar.current.date(byAdding: .day, value: -1, to: now) else { return nil }
            let components = time.split(separator: ":")
            if components.count == 2, let hour = Int(components[0]), let minute = Int(components[1]) {
                return Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: yesterday)
            }
        }
        return nil
    }

    /// 从文章 URL 中推断发布日期（例如 /2026-11-26/、story20261126-10059263）。
    static func dateFromURL(_ urlString: String) -> Date? {
        guard let regex = try? NSRegularExpression(
            pattern: #"/(20\d{2})[-/](\d{1,2})[-/](\d{1,2})(?:/|$)"#,
            options: []
        ) else { return nil }
        let ns = urlString as NSString
        if let match = regex.firstMatch(in: urlString, range: NSRange(location: 0, length: ns.length)),
           match.numberOfRanges >= 4,
           let year = Int(ns.substring(with: match.range(at: 1))),
           let month = Int(ns.substring(with: match.range(at: 2))),
           let day = Int(ns.substring(with: match.range(at: 3))) {
            return Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
        }
        // 高校/政府站点常见的 /2025/1013/ 形式：年 / 月日。
        if let compactPathRegex = try? NSRegularExpression(
            pattern: #"/(20\d{2})/(0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])(?:/|$)"#,
            options: []
        ),
           let match = compactPathRegex.firstMatch(in: urlString, range: NSRange(location: 0, length: ns.length)),
           match.numberOfRanges >= 4,
           let year = Int(ns.substring(with: match.range(at: 1))),
           let month = Int(ns.substring(with: match.range(at: 2))),
           let day = Int(ns.substring(with: match.range(at: 3))) {
            return Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
        }
        // 腾讯等门户的文章 ID 内嵌 8 位日期，如 20261126A0BIZU00
        if let compactRegex = try? NSRegularExpression(
            pattern: #"(20[2-3]\d)(0[1-9]|1[0-2])(0[1-9]|[12]\d|3[01])(?:[A-Za-z]|\d|$)"#,
            options: [.caseInsensitive]
        ),
           let match = compactRegex.firstMatch(in: urlString, range: NSRange(location: 0, length: ns.length)),
           match.numberOfRanges >= 4,
           let year = Int(ns.substring(with: match.range(at: 1))),
           let month = Int(ns.substring(with: match.range(at: 2))),
           let day = Int(ns.substring(with: match.range(at: 3))) {
            return Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
        }

        if let storyRegex = try? NSRegularExpression(pattern: #"(?:story|article|news)(20\d{2})(\d{2})(\d{2})[-_]?"#, options: [.caseInsensitive]),
           let match = storyRegex.firstMatch(in: urlString, range: NSRange(location: 0, length: ns.length)),
           match.numberOfRanges >= 4,
           let year = Int(ns.substring(with: match.range(at: 1))),
           let month = Int(ns.substring(with: match.range(at: 2))),
           let day = Int(ns.substring(with: match.range(at: 3))) {
            return Calendar.current.date(from: DateComponents(year: year, month: month, day: day))
        }
        return nil
    }

    private static func normalizedTwoDigitYear(_ value: String) -> String {
        let pattern = #"^([A-Za-z]{3},?\s+\d{1,2}\s+[A-Za-z]{3}\s+)(\d{2})(\s+\d{2}:\d{2}(?::\d{2})?\s+[+-]\d{4})$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: value, range: NSRange(location: 0, length: (value as NSString).length)),
              match.numberOfRanges >= 4 else {
            return value
        }
        let ns = value as NSString
        guard let shortYear = Int(ns.substring(with: match.range(at: 2))) else { return value }
        let fullYear = shortYear >= 70 ? 1900 + shortYear : 2000 + shortYear
        return ns.replacingCharacters(in: match.range(at: 2), with: String(fullYear))
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else { return nil }
        return String(text[range])
    }
}

// MARK: - 日期展示

enum DateDisplay {
    static func relative(_ date: Date, now: Date = Date()) -> String {
        let interval = now.timeIntervalSince(date)
        if interval < 0 {
            return shortAbsolute(date, now: now)
        }
        if interval < 60 { return "刚刚" }
        if interval < 3600 { return "\(max(1, Int(interval / 60))) 分钟前" }

        let calendar = Calendar.current
        let isApproximate = calendar.component(.hour, from: date) == 0
            && calendar.component(.minute, from: date) == 0
            && calendar.component(.second, from: date) == 0
        if calendar.isDate(date, inSameDayAs: now) {
            return isApproximate ? "今天" : "今天 " + timeString(date)
        }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now),
           calendar.isDate(date, inSameDayAs: yesterday) {
            return isApproximate ? "昨天" : "昨天 " + timeString(date)
        }
        let dayDelta = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        if dayDelta > 1 && dayDelta < 7 {
            return "\(dayDelta) 天前"
        }
        if calendar.component(.year, from: date) == calendar.component(.year, from: now) {
            return isApproximate ? monthDayString(date) : monthDayString(date) + " " + timeString(date)
        }
        return fullDateString(date)
    }

    static func absolute(_ date: Date) -> String {
        fullDateString(date) + " " + timeString(date)
    }

    static func sessionHeader(_ date: Date?) -> String {
        guard let date else { return "未知时间" }
        return absolute(date)
    }

    private static func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }

    private static func monthDayString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }

    private static func fullDateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日"
        return formatter.string(from: date)
    }

    private static func shortAbsolute(_ date: Date, now: Date) -> String {
        if Calendar.current.component(.year, from: date) == Calendar.current.component(.year, from: now) {
            return monthDayString(date) + " " + timeString(date)
        }
        return fullDateString(date)
    }
}
