import Foundation

// MARK: - 解析后的订阅源

struct ParsedFeedItem {
    var title: String
    var link: String
    var guid: String?
    var summaryHTML: String?
    var contentHTML: String?
    var author: String?
    var publishedAt: Date?
    var tags: [String] = []
    var imageURL: String?
    var paywall: PaywallStatus = .unknown
    var language: String?
}

struct ParsedFeed {
    var title: String?
    var siteURL: String?
    var description: String?
    var language: String?
    var items: [ParsedFeedItem]
}

enum FeedParserError: LocalizedError {
    case emptyDocument
    case unsupportedFormat
    case malformedXML(String)
    case noItems

    var errorDescription: String? {
        switch self {
        case .emptyDocument: return "订阅源内容为空"
        case .unsupportedFormat: return "无法识别的订阅格式（支持 RSS 2.0 / Atom / RSS 1.0）"
        case let .malformedXML(message): return "XML 解析失败：\(message)"
        case .noItems: return "解析成功但未找到任何文章"
        }
    }
}

// MARK: - 轻量 XML 树

final class XMLNode {
    let name: String
    let attributes: [String: String]
    var children: [XMLNode] = []
    var text: String = ""
    weak var parent: XMLNode?

    init(name: String, attributes: [String: String], parent: XMLNode?) {
        self.name = name
        self.attributes = attributes
        self.parent = parent
    }

    var localName: String {
        name.split(separator: ":").last.map(String.init)?.lowercased() ?? name.lowercased()
    }

    var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func children(named names: String...) -> [XMLNode] {
        let set = Set(names.map { $0.lowercased() })
        return children.filter { set.contains($0.localName) }
    }

    func firstChild(named names: String...) -> XMLNode? {
        let set = Set(names.map { $0.lowercased() })
        return children.first { set.contains($0.localName) }
    }

    func firstValue(_ names: String...) -> String? {
        for name in names {
            if let child = firstChild(named: name) {
                let value = child.trimmedText
                if !value.isEmpty { return value }
            }
        }
        return nil
    }

    /// 元素内部文本：CDATA 与转义 HTML 都保存在 text 中。
    var innerText: String {
        if children.isEmpty { return text }
        var result = text
        for child in children {
            result += child.innerText
        }
        return result
    }

    /// 序列化子元素（用于 Atom xhtml 内容）。
    func innerHTML() -> String {
        var result = ""
        if !text.isEmpty {
            result += HTMLText.escape(text)
        }
        for child in children {
            result += child.outerHTML()
        }
        return result
    }

    func outerHTML() -> String {
        let attrs = attributes.map { key, value in
            " \(key)=\"\(HTMLText.escape(value, quote: true))\""
        }.joined()
        if children.isEmpty && text.isEmpty {
            return "<\(name)\(attrs)/>"
        }
        return "<\(name)\(attrs)>\(innerHTML())</\(name)>"
    }

    /// 深度优先收集同名后代。
    func descendants(named name: String) -> [XMLNode] {
        var result: [XMLNode] = []
        let target = name.lowercased()
        func walk(_ node: XMLNode) {
            for child in node.children {
                if child.localName == target { result.append(child) }
                walk(child)
            }
        }
        walk(self)
        return result
    }
}

private final class XMLTreeBuilder: NSObject, XMLParserDelegate {
    var root: XMLNode?
    private var stack: [XMLNode] = []

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let parent = stack.last
        let node = XMLNode(name: elementName, attributes: attributeDict, parent: parent)
        if let parent {
            parent.children.append(node)
        } else if root == nil {
            root = node
        }
        stack.append(node)
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        stack.last?.text += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        guard let string = String(data: CDATABlock, encoding: .utf8) else { return }
        stack.last?.text += string
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        if !stack.isEmpty {
            stack.removeLast()
        }
    }
}

// MARK: - 订阅源解析

enum FeedParser {
    /// 根据内容判断是否为订阅源。
    static func looksLikeFeed(data: Data, contentType: String?) -> Bool {
        let type = (contentType ?? "").lowercased()
        if type.contains("rss") || type.contains("atom") || type.contains("xml") {
            let head = String(decoding: data.prefix(2048), as: UTF8.self).lowercased()
            if head.contains("<rss") || head.contains("<feed") || head.contains("<rdf") || head.contains("<?xml") {
                return true
            }
        }
        let head = String(decoding: data.prefix(2048), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard head.hasPrefix("<?xml") || head.hasPrefix("<rss") || head.hasPrefix("<feed") || head.hasPrefix("<rdf") else {
            return false
        }
        return head.contains("<rss") || head.contains("<feed") || head.contains("<rdf") || head.contains("rdf:rdf")
    }

    static func parse(data: Data, sourceURL: URL) throws -> ParsedFeed {
        guard !data.isEmpty else { throw FeedParserError.emptyDocument }
        let builder = XMLTreeBuilder()
        let parser = XMLParser(data: data)
        parser.delegate = builder
        parser.shouldProcessNamespaces = false
        parser.shouldResolveExternalEntities = false

        if !parser.parse() {
            // 部分站点输出不合法 XML（未转义的 & 等），做一次容错修复后重试。
            if let repaired = repairXML(data) {
                let secondBuilder = XMLTreeBuilder()
                let secondParser = XMLParser(data: repaired)
                secondParser.delegate = secondBuilder
                secondParser.shouldProcessNamespaces = false
                secondParser.shouldResolveExternalEntities = false
                guard secondParser.parse(), let root = secondBuilder.root else {
                    throw FeedParserError.malformedXML(parser.parserError?.localizedDescription ?? "未知错误")
                }
                return try makeFeed(root: root, sourceURL: sourceURL)
            }
            throw FeedParserError.malformedXML(parser.parserError?.localizedDescription ?? "未知错误")
        }
        guard let root = builder.root else { throw FeedParserError.unsupportedFormat }
        return try makeFeed(root: root, sourceURL: sourceURL)
    }

    // MARK: 映射

    private static func makeFeed(root: XMLNode, sourceURL: URL) throws -> ParsedFeed {
        let rootName = root.localName
        var channel: XMLNode?
        var itemNodes: [XMLNode] = []

        switch rootName {
        case "rss":
            channel = root.firstChild(named: "channel")
            itemNodes = channel?.children(named: "item") ?? []
        case "feed":
            channel = root
            itemNodes = root.children(named: "entry")
        case "rdf":
            channel = root.firstChild(named: "channel")
            itemNodes = root.children(named: "item")
        default:
            throw FeedParserError.unsupportedFormat
        }

        let feedLink = linkValue(of: channel, baseURL: sourceURL) ?? sourceURL.absoluteString
        var feed = ParsedFeed(
            title: cleanText(channel?.firstValue("title")),
            siteURL: feedLink,
            description: cleanText(channel?.firstValue("description", "subtitle")),
            language: channel?.firstValue("language"),
            items: []
        )

        var seenKeys = Set<String>()
        for node in itemNodes {
            guard let item = parseItem(node, feedURL: sourceURL, feedLanguage: feed.language) else { continue }
            guard !AdFilter.isAdvertisement(title: item.title, link: item.link, tags: item.tags) else { continue }
            let key = item.guid ?? item.link
            if seenKeys.contains(key) { continue }
            seenKeys.insert(key)
            feed.items.append(item)
        }
        guard !feed.items.isEmpty else { throw FeedParserError.noItems }
        return feed
    }

    private static func parseItem(_ node: XMLNode, feedURL: URL, feedLanguage: String?) -> ParsedFeedItem? {
        let title = cleanText(node.firstValue("title", "headline"))
        guard let title, !title.isEmpty else { return nil }

        guard let link = linkValue(of: node, baseURL: feedURL), !link.isEmpty else { return nil }

        let descriptionHTML = node.firstValue("description", "summary", "abstract", "subtitle", "encoded")
        let contentHTML = node.firstValue("encoded", "content", "body")

        let guid = node.firstValue("guid", "id", "identifier")?.trimmingCharacters(in: .whitespaces)
        let author = authorValue(of: node)
        var publishedAt: Date?
        for key in ["published", "pubDate", "updated", "date", "created", "modified", "issued"] {
            if let raw = node.firstValue(key), let parsed = DateParsing.parse(raw) {
                publishedAt = parsed
                break
            }
        }
        // 少数中文源把北京时间标注为 GMT，解析后会变成“未来时间”。
        // 对 24 小时内的异常未来时间按本地时区回拨一次；仍无法修正则取当前时间。
        if let date = publishedAt, date.timeIntervalSinceNow > 900 {
            let localOffset = TimeZone.current.secondsFromGMT(for: date)
            let adjusted = date.addingTimeInterval(-Double(localOffset))
            if adjusted.timeIntervalSinceNow <= 900 {
                publishedAt = adjusted
            } else {
                publishedAt = Date()
            }
        }

        var tags: [String] = []
        var paywall: PaywallStatus = .unknown
        for categoryNode in node.children(named: "category", "subject", "tag") {
            let value = cleanText(categoryNode.trimmedText)
            if let value, !value.isEmpty {
                tags.append(value)
            }
            let domain = categoryNode.attributes["domain"]?.lowercased() ?? ""
            let normalized = categoryNode.trimmedText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if domain.contains("accessclass") || normalized == "paid" || normalized == "premium" || normalized == "subscriber" {
                paywall = .paid
            } else if normalized == "metered" || normalized == "registered" || normalized.contains("开放阅读") {
                if paywall != .paid { paywall = .metered }
            }
        }

        let rawContent = contentHTML ?? descriptionHTML
        let imageURL = imageURL(in: node, contentHTML: rawContent, baseURL: link)
        var content = sanitizedContent(rawContent, baseURL: link)
        if isBoilerplateOnly(content) { content = nil }
        var summaryHTML = cleanedSummaryHTML(descriptionHTML ?? rawContent)
        if summaryHTML == content { summaryHTML = cleanedSummaryHTML(descriptionHTML) }
        let summary = HTMLText.plainText(summaryHTML ?? "")
        let contentPlain = HTMLText.plainText(content ?? "")
        if paywall == .unknown, contentPlain.count > 0 {
            // 订阅源若给出较长正文，通常意味着可以免费阅读；仅作为弱提示。
            if contentPlain.count > 1200 { paywall = .free }
        }

        return ParsedFeedItem(
            title: title,
            link: link,
            guid: guid,
            summaryHTML: summaryHTML,
            contentHTML: content,
            author: cleanAuthor(author),
            publishedAt: publishedAt,
            tags: Array(Set(tags)).sorted(),
            imageURL: imageURL,
            paywall: paywall,
            language: node.firstValue("language") ?? feedLanguage
        )
    }

    // MARK: 字段提取

    private static func linkValue(of node: XMLNode?, baseURL: URL) -> String? {
        guard let node else { return nil }
        // 1. Atom 风格：<link rel="alternate" href="..."/>
        for linkNode in node.children(named: "link") {
            let rel = linkNode.attributes["rel"]?.lowercased()
            if rel != nil && rel != "alternate" && rel != "self" { continue }
            if let href = linkNode.attributes["href"], !href.isEmpty {
                return URLTool.absolute(href, base: baseURL)?.absoluteString
            }
        }
        // 2. RSS 风格：<link>https://...</link>
        for linkNode in node.children(named: "link") {
            let value = linkNode.trimmedText
            if !value.isEmpty, !value.hasPrefix("<") {
                return URLTool.absolute(value, base: baseURL)?.absoluteString
            }
        }
        // 3. guid 永久链接
        if let guidNode = node.firstChild(named: "guid"),
           (guidNode.attributes["isPermaLink"] ?? "true").lowercased() != "false",
           let url = URLTool.absolute(guidNode.trimmedText, base: baseURL) {
            return url.absoluteString
        }
        if let idNode = node.firstChild(named: "id"), var value = URLTool.absolute(idNode.trimmedText, base: baseURL)?.absoluteString {
            if value.hasPrefix("http") { return value }
            value = ""
        }
        return nil
    }

    private static func authorValue(of node: XMLNode) -> String? {
        for name in ["author", "creator", "byline"] {
            if let node = node.firstChild(named: name) {
                if let nameNode = node.firstChild(named: "name") {
                    let value = nameNode.trimmedText
                    if !value.isEmpty { return value }
                }
                let value = node.trimmedText
                if !value.isEmpty { return value }
            }
        }
        return node.firstValue("dc:creator")
    }

    private static func imageURL(in node: XMLNode, contentHTML: String?, baseURL: String) -> String? {
        let base = URL(string: baseURL)
        for enclosure in node.children(named: "enclosure", "content", "thumbnail") {
            let type = enclosure.attributes["type"]?.lowercased() ?? ""
            let url = enclosure.attributes["url"] ?? enclosure.attributes["href"]
            guard let url, !url.isEmpty else { continue }
            if type.isEmpty || type.hasPrefix("image") || url.lowercased().range(of: #"\.(jpg|jpeg|png|webp|gif)"#, options: .regularExpression) != nil {
                let normalized = normalizeImageURLString(url)
                if let absolute = URLTool.absolute(normalized, base: base)?.absoluteString {
                    return absolute
                }
            }
        }
        if let html = contentHTML, let image = HTMLText.firstImageURL(in: html, baseURL: base) {
            return normalizeImageURLString(image)
        }
        return nil
    }

    /// 部分 RSS（例如界面新闻）会输出 `https:https://…` 的重复协议前缀。
    private static func normalizeImageURLString(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.lowercased().hasPrefix("https:http") {
            value = String(value.dropFirst(6))
        }
        while value.lowercased().hasPrefix("http:http") {
            value = String(value.dropFirst(5))
        }
        return value
    }

    private static func sanitizedContent(_ html: String?, baseURL: String) -> String? {
        guard let html, !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let base = URL(string: baseURL)
        let looksLikeHTML = html.contains("<") && html.contains(">")
        if looksLikeHTML {
            let sanitized = HTMLText.sanitize(html, baseURL: base)
            return sanitized.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let escaped = HTMLText.escape(html.trimmingCharacters(in: .whitespacesAndNewlines))
        return "<p>\(escaped.replacingOccurrences(of: "\n\n", with: "</p><p>"))</p>"
    }

    private static func cleanText(_ value: String?) -> String? {
        guard let value else { return nil }
        let text = HTMLText.plainText(value)
        return text.isEmpty ? nil : text
    }

    private static func cleanAuthor(_ value: String?) -> String? {
        guard let value else { return nil }
        var author = HTMLText.plainText(value).trimmingCharacters(in: .whitespacesAndNewlines)
        if author.isEmpty { return nil }
        if let open = author.firstIndex(of: "("), let close = author.lastIndex(of: ")"), open < close {
            let name = author[author.index(after: open)..<close].trimmingCharacters(in: .whitespaces)
            if !name.isEmpty { author = name }
        }
        if author.contains("@"), !author.contains(" ") {
            return nil
        }
        return author
    }

    /// InfoQ 等订阅源只用 “点击查看原文” 作为 description，不应作为新闻摘要展示。
    private static func cleanedSummaryHTML(_ html: String?) -> String? {
        guard let html else { return nil }
        let text = HTMLText.plainText(html)
        if isBoilerplateOnly(text.isEmpty ? nil : "<p>" + HTMLText.escape(text) + "</p>") {
            return nil
        }
        return html
    }

    private static func isBoilerplateOnly(_ html: String?) -> Bool {
        guard let html else { return false }
        let text = HTMLText.plainText(html).trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.count <= 36 else { return false }
        let markers = ["点击查看原文", "阅读原文", "查看原文", "阅读全文", "更多内容", "read more"]
        return markers.contains(where: { text.lowercased().contains($0) })
    }

    /// 修复不合格 XML：移除 XML 1.0 非法控制字符、转义裸 &、修补被提前关闭的 CDATA。
    private static func repairXML(_ data: Data) -> Data? {
        guard var text = String(data: data, encoding: .utf8) else { return nil }

        // XML 1.0 只允许 #x9 / #xA / #xD 与 >= #x20 的字符。
        var cleaned = String.UnicodeScalarView()
        cleaned.reserveCapacity(text.unicodeScalars.count)
        for scalar in text.unicodeScalars {
            let value = scalar.value
            if value == 0x09 || value == 0x0A || value == 0x0D || value >= 0x20 {
                cleaned.append(scalar)
            }
        }
        text = String(cleaned)

        if let regex = try? NSRegularExpression(pattern: "&(?!(?:[a-zA-Z][a-zA-Z0-9]{1,31}|#\\d{1,7}|#x[0-9a-fA-F]{1,6});)") {
            text = regex.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: "&amp;")
        }
        return text.data(using: .utf8)
    }
}
