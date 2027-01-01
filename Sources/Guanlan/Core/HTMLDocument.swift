import Foundation

// MARK: - HTML 节点

final class HTMLNode {
    let tag: String
    let attributes: [String: String]
    weak var parent: HTMLNode?
    private(set) var children: [HTMLNode] = []
    var text: String?
    let order: Int
    let depth: Int
    private var textCache: String?

    init(tag: String, attributes: [String: String] = [:], text: String? = nil, parent: HTMLNode? = nil, order: Int, depth: Int = 0) {
        self.tag = tag
        self.attributes = attributes
        self.text = text
        self.parent = parent
        self.order = order
        self.depth = depth
    }

    var isText: Bool { tag == "#text" }

    func append(_ child: HTMLNode) {
        children.append(child)
        child.parent = self
        textCache = nil
    }

    func appendText(_ value: String) {
        guard !value.isEmpty else { return }
        if let last = children.last, last.isText, let existing = last.text {
            last.text = existing + value
        } else {
            let node = HTMLNode(tag: "#text", text: value, parent: self, order: -1, depth: depth + 1)
            children.append(node)
        }
        textCache = nil
    }

    func attribute(_ name: String) -> String? {
        attributes[name.lowercased()]
    }

    var idValue: String? {
        guard let id = attributes["id"], !id.isEmpty else { return nil }
        return id
    }

    var classList: [String] {
        guard let value = attributes["class"] else { return [] }
        return value.split(whereSeparator: { $0.isWhitespace }).map(String.init)
    }

    var classAndID: String {
        (attributes["class"] ?? "") + " " + (attributes["id"] ?? "")
    }

    func hasClassOrID(containing keywords: [String]) -> Bool {
        let haystack = classAndID.lowercased()
        return keywords.contains { haystack.contains($0) }
    }

    /// 规范化后的文本内容，块级元素之间保留换行。
    var textContent: String {
        if let textCache { return textCache }
        let result: String
        if isText {
            result = text ?? ""
        } else {
            var buffer = ""
            for child in children {
                let childText = child.textContent
                guard !childText.isEmpty else { continue }
                if child.isText {
                    buffer += childText
                } else if HTMLNode.blockTags.contains(child.tag) {
                    if !buffer.isEmpty && !buffer.hasSuffix("\n") { buffer += "\n" }
                    buffer += childText + "\n"
                } else {
                    buffer += childText
                }
            }
            result = buffer
        }
        let normalized = Self.normalizeText(result)
        textCache = normalized
        return normalized
    }

    /// 单行文本（把换行折叠为空格）。
    var inlineText: String {
        textContent.split(whereSeparator: \.isNewline).joined(separator: " ")
    }

    private static let blockTags: Set<String> = [
        "p", "div", "section", "article", "main", "header", "footer", "aside",
        "li", "ul", "ol", "h1", "h2", "h3", "h4", "h5", "h6", "blockquote",
        "pre", "figure", "figcaption", "table", "tr", "td", "th", "br", "hr",
        "dl", "dt", "dd", "form", "nav"
    ]

    static func normalizeText(_ raw: String) -> String {
        let lines = raw.components(separatedBy: .newlines)
        var result: [String] = []
        for line in lines {
            let collapsed = line.split(whereSeparator: { $0 == " " || $0 == "\t" || $0 == "\u{00A0}" || $0 == "\u{3000}" }).joined(separator: " ")
            let trimmed = collapsed.trimmingCharacters(in: .whitespaces)
            if !trimmed.isEmpty {
                result.append(trimmed)
            }
        }
        return result.joined(separator: "\n")
    }

    /// 所有元素后代（不含文本节点）。
    func descendantElements(includingSelf: Bool = false) -> [HTMLNode] {
        var result: [HTMLNode] = []
        if includingSelf && !isText { result.append(self) }
        for child in children {
            if !child.isText {
                result.append(child)
                result.append(contentsOf: child.descendantElements())
            }
        }
        return result
    }

    func firstDescendant(where predicate: (HTMLNode) -> Bool) -> HTMLNode? {
        for child in children where !child.isText {
            if predicate(child) { return child }
            if let found = child.firstDescendant(where: predicate) { return found }
        }
        return nil
    }

    var descendantImages: [HTMLNode] {
        descendantElements().filter { $0.tag == "img" }
    }

    var descendantParagraphs: [HTMLNode] {
        descendantElements().filter { $0.tag == "p" }
    }

    var descendantAnchors: [HTMLNode] {
        descendantElements().filter { $0.tag == "a" }
    }
}

// MARK: - HTML 文档

struct FeedLinkCandidate {
    var url: String
    var type: String
    var title: String?
    var source: String
}

final class HTMLDocument {
    let root: HTMLNode
    let rawHTML: String
    let requestedURL: URL?
    let baseURL: URL?
    let title: String?
    private(set) var isTruncated = false

    init(html: String, baseURL: URL?) {
        self.rawHTML = html
        self.requestedURL = baseURL
        let result = HTMLTreeParser.parse(html: html, baseURL: baseURL)
        self.root = result.root
        self.title = result.title
        self.isTruncated = result.truncated
        var resolvedBase = baseURL
        if let href = result.baseHref, let hrefURL = URLTool.absolute(href, base: baseURL) {
            resolvedBase = hrefURL
        }
        self.baseURL = resolvedBase
    }

    lazy var allElements: [HTMLNode] = root.descendantElements()

    var siteName: String? {
        metaContent("og:site_name") ?? metaContent("application-name")
    }

    var representativeImage: String? {
        for key in ["og:image", "twitter:image", "twitter:image:src"] {
            if let value = metaContent(key), let url = URLTool.absolute(value, base: baseURL)?.absoluteString {
                return url
            }
        }
        return nil
    }

    func metaContent(_ key: String) -> String? {
        let target = key.lowercased()
        for element in allElements where element.tag == "meta" {
            let property = (element.attribute("property") ?? element.attribute("name") ?? element.attribute("itemprop") ?? "").lowercased()
            if property == target {
                let value = element.attribute("content")?.trimmingCharacters(in: .whitespacesAndNewlines)
                if let value, !value.isEmpty { return value }
            }
        }
        return nil
    }

    var canonicalURL: String? {
        for element in allElements where element.tag == "link" {
            let rel = element.attribute("rel")?.lowercased() ?? ""
            if rel == "canonical", let href = element.attribute("href"),
               let url = URLTool.absolute(href, base: baseURL)?.absoluteString {
                return url
            }
        }
        return nil
    }

    /// 页面中声明的订阅源（RSS / Atom）。
    func feedLinks() -> [FeedLinkCandidate] {
        var candidates: [FeedLinkCandidate] = []
        var seen = Set<String>()
        for element in allElements where element.tag == "link" {
            let rel = element.attribute("rel")?.lowercased() ?? ""
            let type = element.attribute("type")?.lowercased() ?? ""
            guard let href = element.attribute("href") else { continue }
            let isAlternate = rel.contains("alternate") || rel.contains("feed")
            let isFeedType = type.contains("rss") || type.contains("atom") || type.contains("xml")
            let looksFeed = href.lowercased().contains("rss") || href.lowercased().contains("atom") || href.lowercased().contains("feed")
            guard isAlternate || isFeedType || looksFeed else { continue }
            guard let url = URLTool.absolute(href, base: baseURL)?.absoluteString else { continue }
            guard !seen.contains(url) else { continue }
            seen.insert(url)
            let title = element.attribute("title")
            let source: String
            if type.contains("atom") { source = "Atom" } else if type.contains("rss") { source = "RSS" } else { source = "订阅" }
            candidates.append(FeedLinkCandidate(url: url, type: type, title: title, source: source))
        }
        // 常见的“RSS / 订阅”文字链接作为补充。
        for anchor in allElements where anchor.tag == "a" {
            let text = anchor.inlineText.lowercased()
            let href = anchor.attribute("href") ?? ""
            guard text.contains("rss") || text.contains("订阅") || href.lowercased().contains(".xml") else { continue }
            guard let url = URLTool.absolute(href, base: baseURL)?.absoluteString else { continue }
            guard !seen.contains(url) else { continue }
            seen.insert(url)
            candidates.append(FeedLinkCandidate(url: url, type: "", title: anchor.inlineText, source: "页面链接"))
        }
        return candidates
    }

    /// 页面上的所有链接（用于调试）。
    func anchorLinks() -> [(text: String, url: String)] {
        var result: [(String, String)] = []
        for element in allElements where element.tag == "a" {
            guard let href = element.attribute("href"),
                  let url = URLTool.absolute(href, base: baseURL)?.absoluteString else { continue }
            result.append((element.inlineText, url))
        }
        return result
    }
}

// MARK: - 容错 HTML 解析

enum HTMLTreeParser {
    struct Result {
        var root: HTMLNode
        var title: String?
        var baseHref: String?
        var truncated: Bool
    }

    private static let voidTags: Set<String> = [
        "area", "base", "br", "col", "embed", "hr", "img", "input", "link",
        "meta", "param", "source", "track", "wbr"
    ]

    private static let rawTextTags: Set<String> = ["script", "style", "textarea", "title", "xmp"]

    /// 打开新标签时需要自动闭合的栈顶标签。
    private static let autoClose: [String: Set<String>] = [
        "p": ["p"],
        "div": ["p"], "section": ["p"], "article": ["p"], "main": ["p"],
        "ul": ["p"], "ol": ["p"], "table": ["p"], "blockquote": ["p"],
        "pre": ["p"], "figure": ["p"], "nav": ["p"], "aside": ["p"],
        "h1": ["p"], "h2": ["p"], "h3": ["p"], "h4": ["p"], "h5": ["p"], "h6": ["p"],
        "li": ["li", "p"],
        "dt": ["dt", "dd", "p"], "dd": ["dt", "dd", "p"],
        "tr": ["tr", "td", "th", "p"],
        "td": ["td", "th", "p"], "th": ["td", "th", "p"],
        "thead": ["thead", "tbody", "tfoot"],
        "tbody": ["thead", "tbody", "tfoot"],
        "tfoot": ["thead", "tbody", "tfoot"],
        "option": ["option"]
    ]

    static func parse(html: String, baseURL: URL?) -> Result {
        let bytes = Array(html.utf8)
        let root = HTMLNode(tag: "#document", order: 0, depth: 0)
        var stack: [HTMLNode] = [root]
        var title: String?
        var baseHref: String?
        var orderCounter = 1
        var index = 0
        var truncated = false
        let maxNodes = 160_000
        let maxDepth = 300

        func currentParent() -> HTMLNode { stack.last ?? root }

        func appendText(_ raw: String) {
            guard !raw.isEmpty else { return }
            let decoded = HTMLText.decodeEntities(raw)
            currentParent().appendText(decoded)
        }

        func closeTag(_ name: String) {
            guard stack.count > 1 else { return }
            if let match = stack.lastIndex(where: { $0.tag == name }) {
                stack.removeSubrange(match...)
            }
        }

        func addElement(tag: String, attributes: [String: String], selfClosing: Bool) {
            guard orderCounter < maxNodes else {
                truncated = true
                return
            }
            if let closers = autoClose[tag], let top = stack.last, closers.contains(top.tag) {
                stack.removeLast()
            }
            orderCounter += 1
            let node = HTMLNode(tag: tag, attributes: attributes, order: orderCounter, depth: stack.count)
            currentParent().append(node)
            let shouldPush = !selfClosing && !voidTags.contains(tag) && stack.count < maxDepth
            if shouldPush {
                stack.append(node)
            }
        }

        while index < bytes.count {
            if truncated { break }
            let byte = bytes[index]
            if byte != 0x3C { // '<'
                let start = index
                while index < bytes.count && bytes[index] != 0x3C { index += 1 }
                appendText(String(decoding: bytes[start..<index], as: UTF8.self))
                continue
            }
            // '<' 开头
            if hasPrefix(bytes, index, "<!--") {
                if let end = find(bytes, from: index + 4, pattern: "-->") {
                    index = end + 3
                } else {
                    index = bytes.count
                }
                continue
            }
            if hasPrefix(bytes, index, "<![CDATA[") {
                if let end = find(bytes, from: index + 9, pattern: "]]>") {
                    appendText(String(decoding: bytes[(index + 9)..<end], as: UTF8.self))
                    index = end + 3
                } else {
                    index = bytes.count
                }
                continue
            }
            if hasPrefix(bytes, index, "<!") || hasPrefix(bytes, index, "<?") {
                if let end = find(bytes, from: index + 2, pattern: ">") {
                    index = end + 1
                } else {
                    index = bytes.count
                }
                continue
            }
            if hasPrefix(bytes, index, "</") {
                guard let (name, end) = parseTagName(bytes, from: index + 2) else {
                    index += 2
                    continue
                }
                closeTag(name.lowercased())
                index = end
                continue
            }
            guard let tag = parseTag(bytes, from: index + 1) else {
                index += 1
                continue
            }
            let name = tag.name.lowercased()
            if name == "base", let href = tag.attributes["href"] {
                baseHref = href
            }

            if rawTextTags.contains(name) {
                if let closeStart = findClosingTag(bytes, from: tag.end, tagName: name) {
                    if name == "title" {
                        let content = String(decoding: bytes[tag.end..<closeStart], as: UTF8.self)
                        title = HTMLText.plainText(content)
                    }
                    if name == "textarea" {
                        let content = String(decoding: bytes[tag.end..<closeStart], as: UTF8.self)
                        appendText(content)
                    }
                    index = closeStart
                } else {
                    index = tag.end
                }
                continue
            }

            addElement(tag: name, attributes: tag.attributes, selfClosing: tag.selfClosing)
            index = tag.end
        }

        return Result(root: root, title: title, baseHref: baseHref, truncated: truncated)
    }

    // MARK: 字节级辅助

    private static func isSpace(_ byte: UInt8) -> Bool {
        byte == 0x20 || byte == 0x09 || byte == 0x0A || byte == 0x0D || byte == 0x0C
    }

    private static func hasPrefix(_ bytes: [UInt8], _ index: Int, _ pattern: String) -> Bool {
        let patternBytes = Array(pattern.utf8)
        guard index + patternBytes.count <= bytes.count else { return false }
        for offset in 0..<patternBytes.count {
            let source = bytes[index + offset]
            let target = patternBytes[offset]
            if source != target {
                if source >= 0x41, source <= 0x5A, target == source + 0x20 { continue }
                if target >= 0x41, target <= 0x5A, source == target + 0x20 { continue }
                return false
            }
        }
        return true
    }

    private static func find(_ bytes: [UInt8], from: Int, pattern: String) -> Int? {
        let patternBytes = Array(pattern.utf8)
        guard !patternBytes.isEmpty else { return nil }
        var index = from
        while index + patternBytes.count <= bytes.count {
            var matched = true
            for offset in 0..<patternBytes.count where bytes[index + offset] != patternBytes[offset] {
                matched = false
                break
            }
            if matched { return index }
            index += 1
        }
        return nil
    }

    private static func findClosingTag(_ bytes: [UInt8], from: Int, tagName: String) -> Int? {
        let pattern = "</" + tagName
        let patternBytes = Array(pattern.utf8)
        var index = from
        while index + patternBytes.count <= bytes.count {
            var matched = true
            for offset in 0..<patternBytes.count {
                let source = bytes[index + offset]
                let target = patternBytes[offset]
                if source != target {
                    let lowerSource = (source >= 0x41 && source <= 0x5A) ? source + 0x20 : source
                    if lowerSource != target {
                        matched = false
                        break
                    }
                }
            }
            if matched { return index }
            index += 1
        }
        return nil
    }

    private static func parseTagName(_ bytes: [UInt8], from: Int) -> (String, Int)? {
        var index = from
        while index < bytes.count && isSpace(bytes[index]) { index += 1 }
        guard index < bytes.count, bytes[index] != 0x3E else { return nil }
        let start = index
        while index < bytes.count, !isSpace(bytes[index]), bytes[index] != 0x3E, bytes[index] != 0x2F {
            index += 1
        }
        let name = String(decoding: bytes[start..<index], as: UTF8.self)
        var end = index
        while end < bytes.count && bytes[end] != 0x3E { end += 1 }
        return (name, min(end + 1, bytes.count))
    }

    private struct ParsedTag {
        var name: String
        var attributes: [String: String]
        var selfClosing: Bool
        var end: Int
    }

    private static func parseTag(_ bytes: [UInt8], from: Int) -> ParsedTag? {
        var index = from
        while index < bytes.count && isSpace(bytes[index]) { index += 1 }
        guard index < bytes.count, !isSpace(bytes[index]), bytes[index] != 0x3E, bytes[index] != 0x2F else {
            return nil
        }
        let nameStart = index
        while index < bytes.count, !isSpace(bytes[index]), bytes[index] != 0x3E, bytes[index] != 0x2F {
            index += 1
        }
        let name = String(decoding: bytes[nameStart..<index], as: UTF8.self)
        guard !name.isEmpty else { return nil }

        var attributes: [String: String] = [:]
        var selfClosing = false
        while index < bytes.count {
            while index < bytes.count && isSpace(bytes[index]) { index += 1 }
            guard index < bytes.count else { break }
            if bytes[index] == 0x3E {
                index += 1
                break
            }
            if bytes[index] == 0x2F {
                if index + 1 < bytes.count && bytes[index + 1] == 0x3E {
                    selfClosing = true
                    index += 2
                    break
                }
                index += 1
                continue
            }
            let attrStart = index
            while index < bytes.count, !isSpace(bytes[index]), bytes[index] != 0x3D, bytes[index] != 0x3E, bytes[index] != 0x2F {
                index += 1
            }
            let attrName = String(decoding: bytes[attrStart..<index], as: UTF8.self).lowercased()
            while index < bytes.count && isSpace(bytes[index]) { index += 1 }
            var value = ""
            if index < bytes.count && bytes[index] == 0x3D { // '='
                index += 1
                while index < bytes.count && isSpace(bytes[index]) { index += 1 }
                if index < bytes.count && (bytes[index] == 0x22 || bytes[index] == 0x27) {
                    let quote = bytes[index]
                    index += 1
                    let valueStart = index
                    while index < bytes.count && bytes[index] != quote { index += 1 }
                    value = String(decoding: bytes[valueStart..<index], as: UTF8.self)
                    if index < bytes.count { index += 1 }
                } else {
                    let valueStart = index
                    while index < bytes.count && !isSpace(bytes[index]) && bytes[index] != 0x3E { index += 1 }
                    value = String(decoding: bytes[valueStart..<index], as: UTF8.self)
                }
            }
            if !attrName.isEmpty, attributes[attrName] == nil {
                attributes[attrName] = HTMLText.decodeEntities(value)
            }
        }
        return ParsedTag(name: name, attributes: attributes, selfClosing: selfClosing, end: index)
    }
}
