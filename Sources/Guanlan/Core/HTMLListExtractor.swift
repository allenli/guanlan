import Foundation

// MARK: - 网页列表解析

struct ExtractedListItem {
    var title: String
    var url: String
    var summary: String?
    var imageURL: String?
    var publishedAt: Date?
    var order: Int
    var score: Int
}

enum HTMLListExtractor {
    /// 从新闻首页 / 栏目页中智能提取文章列表。
    /// 优先解析语义化 <article> 卡片，再退回锚点扫描 + 卡片容器聚类。
    static func extract(document: HTMLDocument, pageURL: URL, limit: Int = 80) -> [ExtractedListItem] {
        let pageHost = pageURL.host ?? ""
        let pageDomain = URLTool.registrableDomain(pageHost)
        let pageKey = URLTool.dedupeKey(pageURL.absoluteString)
        let baseURL = document.baseURL ?? pageURL

        var byURL: [String: ExtractedListItem] = [:]

        func isInScope(_ url: URL) -> Bool {
            guard let host = url.host else { return false }
            return URLTool.registrableDomain(host) == pageDomain
        }

        func resolve(_ anchor: HTMLNode) -> URL? {
            guard let href = anchor.attribute("href") else { return nil }
            guard let url = URLTool.absolute(href, base: baseURL) else { return nil }
            guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return nil }
            guard isInScope(url) else { return nil }
            guard URLTool.dedupeKey(url.absoluteString) != pageKey else { return nil }
            guard !isExcludedURL(url) else { return nil }
            return url
        }

        func register(_ item: ExtractedListItem) {
            let key = URLTool.dedupeKey(item.url)
            if let existing = byURL[key] {
                if item.score > existing.score {
                    byURL[key] = item
                }
            } else {
                byURL[key] = item
            }
        }

        // 1. 语义化文章卡片
        let articleNodes = document.allElements.filter { $0.tag == "article" }
        if articleNodes.count >= 3 {
            for article in articleNodes.prefix(200) {
                if let item = item(fromArticle: article, resolve: resolve, now: Date()) {
                    register(item)
                }
            }
        }

        // 2. 锚点扫描
        for anchor in document.allElements where anchor.tag == "a" {
            guard let url = resolve(anchor) else { continue }
            let container = cardContainer(for: anchor)
            guard let rawTitle = bestTitle(anchor: anchor, container: container, article: nil) else { continue }
            let title = cleanTitle(rawTitle)
            guard title.count >= 6, title.count <= 160 else { continue }
            guard !isNoiseTitle(title) else { continue }
            guard !AdFilter.isLikelyAdTitle(title) else { continue }

            var score = urlScore(url)
            if hasAncestor(anchor, tag: "article", maxDepth: 6) { score += 3 }
            if let container, hasContentHint(container) { score += 1 }
            let date = dateForItem(url: url, container: container, anchor: anchor)
            let image = imageForItem(container: container)
            let summary = summaryForItem(container: container, title: title)
            if date != nil { score += 2 }
            if image != nil { score += 1 }
            guard score >= 2 else { continue }

            register(ExtractedListItem(
                title: title,
                url: url.absoluteString,
                summary: summary,
                imageURL: image,
                publishedAt: date,
                order: anchor.order,
                score: score
            ))
        }

        var items = Array(byURL.values)
        guard !items.isEmpty else { return [] }

        // 过滤低分噪声：先高阈值，过少则放宽。
        let high = items.filter { $0.score >= 4 }
        if high.count >= 4 {
            items = high
        } else {
            let medium = items.filter { $0.score >= 2 }
            if medium.count >= 3 { items = medium }
        }

        // 封面图去重：同一图片被大量条目引用通常是站点默认图/横幅。
        var imageUsage: [String: Int] = [:]
        for item in items {
            if let image = item.imageURL { imageUsage[image, default: 0] += 1 }
        }
        for index in items.indices {
            if let image = items[index].imageURL, (imageUsage[image] ?? 0) > 2 {
                items[index].imageURL = nil
            }
        }

        // 摘要去重：相同摘要通常说明容器选错。
        var summaryUsage: [String: Int] = [:]
        for item in items {
            if let summary = item.summary, summary.count > 8 { summaryUsage[summary, default: 0] += 1 }
        }
        for index in items.indices {
            if let summary = items[index].summary, (summaryUsage[summary] ?? 0) > 1 {
                items[index].summary = nil
            }
        }

        items.sort { lhs, rhs in
            if lhs.order == rhs.order { return lhs.title < rhs.title }
            return lhs.order < rhs.order
        }
        if items.count > limit {
            items = Array(items.prefix(limit))
        }
        return items
    }

    // MARK: 卡片解析

    private static func item(
        fromArticle article: HTMLNode,
        resolve: (HTMLNode) -> URL?,
        now: Date
    ) -> ExtractedListItem? {
        var bestAnchor: (anchor: HTMLNode, url: URL, title: String, length: Int)?
        for anchor in article.descendantAnchors {
            guard let url = resolve(anchor) else { continue }
            let title = bestTitle(anchor: anchor, container: article, article: article) ?? ""
            let cleaned = cleanTitle(title)
            guard cleaned.count >= 6, !isNoiseTitle(cleaned) else { continue }
            if cleaned.count > (bestAnchor?.title.count ?? 0) {
                bestAnchor = (anchor, url, cleaned, cleaned.count)
            }
        }
        guard let bestAnchor else { return nil }
        let title = bestAnchor.title
        let container: HTMLNode? = article
        let image = imageForItem(container: container)
        let summary = summaryForItem(container: container, title: title)
        var score = urlScore(bestAnchor.url) + 6
        let date = dateForItem(url: bestAnchor.url, container: container, anchor: bestAnchor.anchor)
        if date != nil { score += 2 }
        if image != nil { score += 1 }
        if summary != nil { score += 1 }
        return ExtractedListItem(
            title: title,
            url: bestAnchor.url.absoluteString,
            summary: summary,
            imageURL: image,
            publishedAt: date,
            order: article.order,
            score: score
        )
    }

    /// 找到最贴近文章的卡片容器，避免摘要 / 配图串到其他条目。
    private static func cardContainer(for anchor: HTMLNode) -> HTMLNode? {
        var node: HTMLNode? = anchor
        var fallback: HTMLNode? = anchor.parent
        var depth = 0
        while let parent = node?.parent, parent.tag != "#document", depth < 5 {
            node = parent
            depth += 1
            let textLength = parent.textContent.count
            let anchorCount = parent.descendantAnchors.count
            if textLength > 1000 || anchorCount > 8 { break }
            fallback = parent
            let hint = parent.classAndID.lowercased()
            let semanticHints = ["article", "item", "story", "card", "post", "entry", "news_list", "news-item", "list-item"]
            if parent.tag == "article" || parent.tag == "li" || semanticHints.contains(where: { hint.contains($0) }) {
                return parent
            }
            if anchorCount <= 2 && textLength <= 400 {
                continue
            }
            if anchorCount <= 4 && textLength <= 800 {
                return parent
            }
        }
        return fallback ?? anchor.parent
    }

    private static func bestTitle(anchor: HTMLNode, container: HTMLNode?, article: HTMLNode?) -> String? {
        var candidates: [String] = []
        let anchorText = anchor.inlineText
        if !anchorText.isEmpty { candidates.append(anchorText) }
        if let title = anchor.attribute("title"), !title.isEmpty { candidates.append(title) }
        if let aria = anchor.attribute("aria-label"), !aria.isEmpty { candidates.append(aria) }
        for image in anchor.descendantImages {
            if let alt = image.attribute("alt"), alt.count >= 8 { candidates.append(alt) }
        }
        if let heading = (article ?? container)?.firstDescendant(where: { ["h1", "h2", "h3", "h4"].contains($0.tag) }) {
            let text = heading.inlineText
            if text.count >= 6 { candidates.append(text) }
        }
        return candidates
            .map { cleanTitle($0) }
            .filter { $0.count >= 6 && !isNoiseTitle($0) }
            .max(by: { $0.count < $1.count })
    }

    private static func dateForItem(url: URL, container: HTMLNode?, anchor: HTMLNode?) -> Date? {
        let now = Date()
        // 只从明确的 <time>、元信息元素或标题链接旁的短文本读取日期。
        // 绝不能扫描整张卡片的 textContent：标题里的“定档 2027 年 5 月 28 日”
        // 或“自 2027 年 1 月 1 日起施行”会被误当成发布时间。
        for text in dateCandidates(container: container, anchor: anchor) {
            if let date = parseDateCandidate(text, now: now), isPlausibleListDate(date, now: now) {
                return date
            }
        }
        if let date = DateParsing.dateFromURL(url.absoluteString), isPlausibleListDate(date, now: now) {
            return date
        }
        return nil
    }

    private static func dateCandidates(container: HTMLNode?, anchor: HTMLNode?) -> [String] {
        guard let container else { return [] }
        var candidates: [String] = []

        // 1. 语义化 <time>，优先 datetime 属性。
        for node in container.descendantElements(includingSelf: true) where node.tag == "time" {
            if isInsideArticleAnchor(node, anchor: anchor) { continue }
            if let value = node.attribute("datetime"), !value.isEmpty {
                candidates.append(value)
            }
            let text = node.inlineText
            if !text.isEmpty { candidates.append(text) }
        }

        // 2. class / id 明确标记为日期、时间、来源、作者等元信息的元素。
        let metadataHints = ["date", "time", "pub", "publish", "meta", "info", "source", "byline", "author", "editor"]
        for node in container.descendantElements() where node.hasClassOrID(containing: metadataHints) {
            if isInsideArticleAnchor(node, anchor: anchor) { continue }
            let text = node.inlineText
            if !text.isEmpty && text.count <= 48 {
                candidates.append(text)
            }
        }

        // 3. 标题链接旁的短文本，例如财新 <li><a>标题</a><span>11-26 14:26</span></li>、
        //    联合早报卡片底部的“国际 · 11月25日”。
        if let anchor {
            candidates.append(contentsOf: siblingDateCandidates(anchor: anchor))
        }
        return candidates
    }

    private static func siblingDateCandidates(anchor: HTMLNode) -> [String] {
        var candidates: [String] = []
        var current: HTMLNode? = anchor
        for _ in 0..<3 {
            guard let currentNode = current, let parent = currentNode.parent, parent.tag != "#document" else { break }
            for child in parent.children {
                if child === currentNode || isAncestor(child, of: currentNode) { continue }
                if child.isText {
                    let text = (child.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if !text.isEmpty && text.count <= 48 {
                        candidates.append(text)
                    }
                    continue
                }
                // 只接受很短的块级/行内文本，避免把摘要段落里的日期当成发布时间。
                guard ["span", "time", "div", "em", "i", "small"].contains(child.tag) else { continue }
                let text = child.inlineText
                if !text.isEmpty && text.count <= 48 {
                    candidates.append(text)
                }
            }
            current = parent
        }
        return candidates
    }

    private static func isInsideArticleAnchor(_ node: HTMLNode, anchor: HTMLNode?) -> Bool {
        guard let anchor else { return false }
        var current: HTMLNode? = node
        while let value = current {
            if value === anchor { return true }
            current = value.parent
        }
        return false
    }

    private static func isAncestor(_ candidate: HTMLNode, of node: HTMLNode) -> Bool {
        var current: HTMLNode? = node.parent
        while let value = current {
            if value === candidate { return true }
            current = value.parent
        }
        return false
    }

    private static func parseDateCandidate(_ raw: String, now: Date) -> Date? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 48 else { return nil }
        // 完整 ISO / RFC 时间（如 <time datetime="2026-12-14T01:15:00Z">）优先保留精确时间。
        if text.contains("T") || text.contains("Z") || text.contains("+08") || text.contains(" GMT") {
            if let date = DateParsing.parse(text) { return date }
        }
        // 否则先走 findDate：它能正确处理“11-26 14:26”这类省略年份的日期；
        // 直接交给通用 parse 可能得到 2000 年等默认年份。
        if let date = DateParsing.findDate(in: text, now: now) { return date }
        return DateParsing.parse(text)
    }

    private static func isPlausibleListDate(_ date: Date, now: Date) -> Bool {
        // 列表发布时间不应在未来（允许 2 小时时区误差）。
        // 历史文章可以很旧，URL 中的真实日期应保留，排序时自然会排到后面；
        // 若在这里丢弃旧日期，旧文章会回退到 fetchedAt 并被误排成“今天”。
        date.timeIntervalSince(now) <= 2 * 3600
    }

    private static func summaryForItem(container: HTMLNode?, title: String) -> String? {
        guard let container else { return nil }
        for paragraph in container.descendantParagraphs {
            let text = paragraph.inlineText
            guard text.count >= 16, text.count <= 240 else { continue }
            if text == title || title.hasPrefix(text) || text.hasPrefix(title) { continue }
            if isNoiseTitle(text) { continue }
            return text
        }
        return nil
    }

    private static func imageForItem(container: HTMLNode?) -> String? {
        guard let container else { return nil }
        var images = container.descendantImages
        if container.tag == "img" { images.insert(container, at: 0) }
        for image in images.prefix(10) {
            if let url = usableImageURL(image) { return url }
        }
        return nil
    }

    private static func usableImageURL(_ image: HTMLNode) -> String? {
        let hint = image.classAndID.lowercased() + " " + (image.attribute("alt") ?? "").lowercased()
        let blocked = ["logo", "icon", "avatar", "qrcode", "qr_", "emoji", "sprite", "badge", "share", "wechat", "weibo", "头像", "二维码", "扫码", "公众号", "广告", "推广"]
        if blocked.contains(where: { hint.contains($0) }) { return nil }
        if let width = Int(image.attribute("width") ?? ""), let height = Int(image.attribute("height") ?? ""),
           width < 120 || height < 80 {
            return nil
        }
        for key in ["src", "data-src", "data-original", "data-lazy-src", "data-url", "data-actualsrc", "data-original-src"] {
            if let raw = image.attribute(key), !raw.isEmpty, !raw.hasPrefix("data:") {
                guard let url = URLTool.absolute(raw, base: nil)?.absoluteString else { continue }
                let lowered = url.lowercased()
                if lowered.hasSuffix(".svg") || lowered.contains("blank.gif") || lowered.contains("placeholder") {
                    continue
                }
                return url
            }
        }
        return nil
    }

    // MARK: 特征判断

    private static func urlScore(_ url: URL) -> Int {
        var score = 0
        let path = url.path.lowercased()
        let full = url.absoluteString.lowercased()
        if path.range(of: #"/20\d{2}[-/]?\d{1,2}[-/]?\d{1,2}"#, options: .regularExpression) != nil {
            score += 4
        } else if path.range(of: #"20\d{6}"#, options: .regularExpression) != nil {
            score += 3
        }
        let keywords = ["/article/", "/articles/", "/story", "/news/", "/content", "/detail/", "/post/", "/p/", "/a/", ".html", ".shtml", ".htm"]
        for keyword in keywords where full.contains(keyword) {
            score += 2
        }
        if path.split(separator: "/").count >= 3 { score += 1 }
        if url.query != nil { score += 1 }
        if path.isEmpty || path == "/" || path.hasSuffix("/") { score -= 3 }
        return score
    }

    private static func isExcludedURL(_ url: URL) -> Bool {
        let full = url.absoluteString.lowercased()
        let excluded = [
            "/login", "/register", "/signin", "/signup", "/subscribe", "/subscription",
            "/account", "/user/", "/users/", "/author/", "/profile", "/about", "/contact",
            "/privacy", "/terms", "/help", "/faq", "/download", "/app/", "/rss", "/feed",
            "/tag/", "/tags/", "/topic/", "/search", "/video/", "/photo/", "/gallery/",
            "/comment", "/share", "/advert", "/advertisement", "/copyright", "/sitemap",
            "/specials/", "/index.html", "/channel/",
            "/ad/", "/ads/", "/advert/", "/sponsor/", "/promotion/"
        ]
        return excluded.contains { full.contains($0) }
    }

    private static let noiseWords: [String] = [
        "登录", "注册", "首页", "更多", "广告", "联系我们", "关于我们", "下载客户端",
        "版权", "隐私", "用户协议", "招聘", "意见反馈", "网站地图", "无障碍",
        "English", "APP下载", "返回顶部", "查看全部", "下一页", "上一页", "猜你喜欢",
        "Sign in", "Subscribe", "Log in", "More", "Home", "About", "阅读全文"
    ]

    private static func isNoiseTitle(_ title: String) -> Bool {
        if noiseWords.contains(where: { title == $0 || (title.count < 24 && title.contains($0)) }) {
            return true
        }
        if title.contains("登录后") || title.contains("扫码") || title.contains("点击查看") || title.contains("点击进入") {
            return true
        }
        let meaningful = title.filter { $0.isLetter || $0.isNumber }
        return meaningful.count < 4
    }

    private static func cleanTitle(_ raw: String) -> String {
        var title = raw
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // 去掉标题前的装饰符号
        let decoration = CharacterSet(charactersIn: "·-—|»>：: \t\n\r")
        title = title.trimmingCharacters(in: decoration)
        // 过长的标题通常是“标题 + 摘要”粘连，截断到第一个句号。
        if title.count > 110, let period = title.firstIndex(of: "。") {
            let prefix = String(title[..<period])
            if prefix.count >= 10 {
                title = prefix + "。"
            }
        }
        // 腾讯等门户的标题链接可能粘连“来源 + 2小时前”，去掉尾部时间戳。
        if let range = title.range(
            of: #"\s+[^\s]{2,24}\d{1,2}(分钟|小时)前$"#,
            options: .regularExpression
        ) {
            title.removeSubrange(range)
        }
        // 去掉“推荐”之类的栏目前缀。
        for prefix in ["推荐 ", "推荐｜", "推荐 |", "热点 "] where title.hasPrefix(prefix) && title.count > prefix.count + 4 {
            title.removeFirst(prefix.count)
        }
        return title.trimmingCharacters(in: decoration)
    }

    private static func hasAncestor(_ node: HTMLNode, tag: String, maxDepth: Int) -> Bool {
        var current: HTMLNode? = node
        var depth = 0
        while let parent = current?.parent, parent.tag != "#document", depth < maxDepth {
            if parent.tag == tag { return true }
            current = parent
            depth += 1
        }
        return false
    }

    private static func hasContentHint(_ container: HTMLNode?) -> Bool {
        guard let container else { return false }
        let haystack = container.classAndID.lowercased()
        let hints = ["article", "item", "news", "story", "card", "post", "list", "headline", "title", "entry"]
        return hints.contains { haystack.contains($0) }
    }
}
