import Foundation

// MARK: - 阅读模式正文提取

enum ArticleBodyExtractor {
    /// 调试信息：最近一次选中的正文容器。
    static var lastSelectionDescription: String?

    /// 从新闻详情页中提取正文，生成可安全渲染的 HTML。
    static func extract(html: String, pageURL: URL) -> ExtractedArticleBody? {
        let document = HTMLDocument(html: html, baseURL: pageURL)
        let jsonLD = extractStructuredData(from: html)
        let metaTitle = document.metaContent("og:title")
            ?? document.metaContent("twitter:title")
            ?? document.title
            ?? jsonLD.title

        let selection = selectBestContainer(document: document)
        if let selection {
            lastSelectionDescription = "tag=\(selection.tag) id=\(selection.idValue ?? "-") class=\(selection.attributes["class"] ?? "-") depth=\(selection.depth)"
        } else {
            lastSelectionDescription = nil
        }
        let domHTML = selection.map { render(node: $0, baseURL: document.baseURL ?? pageURL) } ?? ""
        let domText = HTMLText.plainText(domHTML)

        var finalHTML = domHTML
        var finalText = domText
        if let body = jsonLD.articleBody, body.count >= 250 {
            let jsonHTML = paragraphsHTML(from: body)
            let jsonText = HTMLText.plainText(jsonHTML)
            if jsonText.count > finalText.count {
                finalHTML = jsonHTML
                finalText = jsonText
            }
        }

        var cleanedHTML = tidy(finalHTML)
        if !cleanedHTML.contains("<img"),
           let leadFigures = leadFiguresHTML(
               document: document,
               selection: selection,
               baseURL: document.baseURL ?? pageURL
           ) {
            cleanedHTML = leadFigures + "\n" + cleanedHTML
        }
        finalHTML = tidy(cleanedHTML)
        finalText = HTMLText.plainText(finalHTML)
        let trimmed = finalText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 80 else { return nil }

        let pageText = document.root.textContent.lowercased()
        let rawLower = html.lowercased()
        let paywallHint = detectPaywallHint(pageText: pageText, rawHTML: rawLower, textLength: trimmed.count)

        var title: String?
        if let selected = selection {
            title = selected.firstDescendant(where: { ["h1", "h2"].contains($0.tag) })?.inlineText
        }
        if title == nil || title?.isEmpty == true { title = metaTitle }

        var byline = document.metaContent("author") ?? document.metaContent("article:author") ?? jsonLD.author
        if byline == nil {
            byline = document.allElements.first(where: {
                let hint = $0.classAndID.lowercased()
                guard hint.contains("author") || hint.contains("byline") || hint.contains("writer") else { return false }
                return !isNoiseNode($0)
            })?.inlineText
        }
        if let value = byline, value.count > 60 {
            byline = String(value.prefix(60))
        }

        var publishedAt: Date?
        for key in ["article:published_time", "datePublished", "pubdate", "publishdate", "og:published_time"] {
            if let raw = document.metaContent(key), let date = DateParsing.parse(raw) {
                publishedAt = date
                break
            }
        }
        if publishedAt == nil, let raw = jsonLD.datePublished {
            publishedAt = DateParsing.parse(raw)
        }
        if publishedAt == nil {
            publishedAt = DateParsing.dateFromURL(pageURL.absoluteString)
        }

        var imageURL: String?
        if let regex = try? NSRegularExpression(pattern: #"<img[^>]+src="([^"]+)""#, options: .caseInsensitive),
           let match = regex.firstMatch(in: finalHTML, range: NSRange(finalHTML.startIndex..., in: finalHTML)),
           match.numberOfRanges > 1, let range = Range(match.range(at: 1), in: finalHTML) {
            imageURL = String(finalHTML[range])
        }
        if imageURL == nil {
            imageURL = metaHeroImage(
                document: document,
                structured: jsonLD,
                baseURL: document.baseURL ?? pageURL
            )
        }

        return ExtractedArticleBody(
            title: title?.trimmingCharacters(in: .whitespacesAndNewlines),
            contentHTML: finalHTML,
            imageURL: imageURL,
            textLength: trimmed.count,
            byline: byline?.trimmingCharacters(in: .whitespacesAndNewlines),
            publishedAt: publishedAt,
            paywallHint: paywallHint,
            videoHTML: videoEmbedHTML(document: document, baseURL: document.baseURL ?? pageURL)
        )
    }

    // MARK: 容器选择

    private struct Metrics {
        var textLength: Int = 0
        var linkTextLength: Int = 0
        var paragraphTextLength: Int = 0
        var paragraphCount: Int = 0
        var imageCount: Int = 0
    }

    private static func selectBestContainer(document: HTMLDocument) -> HTMLNode? {
        let elements = document.allElements
        guard !elements.isEmpty else { return nil }

        // 1. 段落投票（类似 Readability）：把段落得分累加给父级与祖父级，
        //    避免选中包含导航、推荐栏的页面大容器。
        let positiveHints = ["article", "content", "detail", "post", "story", "entry", "body", "main", "text", "正文", "rich_media"]
        let negativeHints = ["comment", "related", "recommend", "share", "footer", "header", "sidebar", "nav", "menu", "advert", "banner", "copyright", "toolbar", "popup", "modal", "subscribe", "login", "breadcrumb", "hotlist", "rank", "topic", "special", "more", "tuijian", "recommend"]

        var scores: [ObjectIdentifier: Double] = [:]
        var nodes: [ObjectIdentifier: HTMLNode] = [:]

        for node in elements where node.tag == "p" || (node.tag == "div" && !hasBlockChildren(node)) {
            guard !hasNoiseAncestor(node) else { continue }
            let text = node.inlineText
            if text.count < 30 { continue }
            let linkTextLength = node.descendantAnchors.reduce(0) { $0 + $1.inlineText.count }
            let linkDensity = Double(linkTextLength) / Double(max(text.count, 1))
            if linkDensity > 0.4 { continue }

            var paragraphScore = 1.0
            for character in text where "，。！？；、".contains(character) {
                paragraphScore += 1
                if paragraphScore >= 8 { break }
            }
            paragraphScore += min(Double(text.count) / 80.0, 4)

            if let parent = node.parent, parent.tag != "#document" {
                scores[ObjectIdentifier(parent), default: 0] += paragraphScore
                nodes[ObjectIdentifier(parent)] = parent
                if let grandparent = parent.parent, grandparent.tag != "#document" {
                    scores[ObjectIdentifier(grandparent), default: 0] += paragraphScore * 0.5
                    nodes[ObjectIdentifier(grandparent)] = grandparent
                    if let great = grandparent.parent, great.tag != "#document" {
                        scores[ObjectIdentifier(great), default: 0] += paragraphScore * 0.25
                        nodes[ObjectIdentifier(great)] = great
                    }
                }
            }
        }

        var best: (node: HTMLNode, score: Double)?
        for (id, baseScore) in scores {
            guard let node = nodes[id], baseScore >= 4 else { continue }
            var score = baseScore
            let hint = node.classAndID.lowercased()
            if node.tag == "article" || node.tag == "main" { score += 6 }
            if positiveHints.contains(where: { hint.contains($0) }) { score += 4 }
            if negativeHints.contains(where: { hint.contains($0) }) { score -= 12 }
            if node.tag == "body" || node.tag == "html" { score *= 0.3 }
            score += min(Double(node.depth), 40) * 0.05
            if best == nil || score > best!.score {
                best = (node, score)
            }
        }

        if let best, best.score >= 4 {
            // 若选中节点本身是段落，提升到父级容器。
            var result = best.node
            if result.tag == "p" || result.tag == "span" {
                result = result.parent ?? result
            }
            return result
        }

        // 2. 兜底：按容器正文长度评分。
        var metrics: [ObjectIdentifier: Metrics] = [:]
        for node in elements.reversed() {
            if isNoiseNode(node) {
                metrics[ObjectIdentifier(node)] = Metrics()
                continue
            }
            var own = Metrics()
            var directTextLength = 0
            for child in node.children {
                if child.isText {
                    directTextLength += child.text?.count ?? 0
                } else if let childMetrics = metrics[ObjectIdentifier(child)] {
                    own.textLength += childMetrics.textLength
                    own.linkTextLength += childMetrics.linkTextLength
                    own.paragraphTextLength += childMetrics.paragraphTextLength
                    own.paragraphCount += childMetrics.paragraphCount
                    own.imageCount += childMetrics.imageCount
                }
            }
            own.textLength += directTextLength
            if node.tag == "a" { own.linkTextLength += own.textLength }
            if node.tag == "p" {
                own.paragraphTextLength += own.textLength
                own.paragraphCount += 1
            }
            if node.tag == "img" { own.imageCount += 1 }
            metrics[ObjectIdentifier(node)] = own
        }

        var fallback: (node: HTMLNode, score: Double)?
        for node in elements {
            guard let stat = metrics[ObjectIdentifier(node)] else { continue }
            guard stat.paragraphTextLength >= 300 || stat.textLength >= 800 else { continue }
            let total = max(stat.textLength, 1)
            let linkDensity = Double(stat.linkTextLength) / Double(total)
            guard linkDensity < 0.5 else { continue }
            var score = Double(stat.paragraphTextLength) * (1 - min(linkDensity, 0.8))
            score += Double(stat.paragraphCount) * 50
            let hint = node.classAndID.lowercased()
            if positiveHints.contains(where: { hint.contains($0) }) { score += 200 }
            if negativeHints.contains(where: { hint.contains($0) }) { score -= 500 }
            if node.tag == "body" || node.tag == "html" { score *= 0.2 }
            score *= 1 + min(Double(node.depth), 40) * 0.004
            if fallback == nil || score > fallback!.score {
                fallback = (node, score)
            }
        }
        return fallback?.node
    }

    private static func hasBlockChildren(_ node: HTMLNode) -> Bool {
        let blockTags: Set<String> = ["p", "div", "section", "article", "ul", "ol", "li", "h1", "h2", "h3", "h4", "h5", "h6", "table", "figure", "blockquote", "pre", "header", "footer", "aside", "nav"]
        return node.children.contains { !$0.isText && blockTags.contains($0.tag) }
    }

    private static func hasNoiseAncestor(_ node: HTMLNode) -> Bool {
        var current: HTMLNode? = node.parent
        var depth = 0
        while let parent = current, parent.tag != "#document", depth < 8 {
            if isNoiseNode(parent) { return true }
            current = parent.parent
            depth += 1
        }
        return false
    }

    // MARK: 渲染清洗后的正文

    private static let allowedTags: Set<String> = [
        "p", "h2", "h3", "h4", "blockquote", "ul", "ol", "li", "figure", "figcaption",
        "img", "a", "strong", "b", "em", "i", "code", "pre", "br", "hr",
        "table", "thead", "tbody", "tr", "td", "th", "sup", "sub"
    ]

    private static let skipTags: Set<String> = [
        "script", "style", "nav", "header", "footer", "aside", "form", "button",
        "iframe", "svg", "canvas", "video", "audio", "noscript", "select", "input",
        "textarea", "meta", "link", "object", "embed", "template", "dialog", "h1"
    ]

    private static let noiseHints: [String] = [
        "comment", "related", "recommend", "share", "footer", "header", "sidebar",
        "nav", "menu", "advert", "ads-", "banner", "copyright", "toolbar", "popup",
        "modal", "subscribe", "subscription", "login", "breadcrumb", "crumb",
        "fontsize", "hotlist", "rank", "pagination", "shareto", "social",
        "newsletter", "news-nav", "article-nav", "lanmu_textend", "textend",
        "morereport", "recommend-read", "readmore", "end-ad", "further-link",
        "sponsor", "promotion", "advertorial", "guanggao", "tuiguang", "ad-slot"
    ]

    private static func isNoiseNode(_ node: HTMLNode) -> Bool {
        guard !node.isText else { return false }
        if node.tag == "article" || node.tag == "main" { return false }
        let hint = node.classAndID.lowercased()
        guard !hint.isEmpty else { return false }
        let positive = ["article-body", "article-content", "article_content", "content-body", "main-content", "post-content", "story-body", "entry-content", "rich_media"]
        if positive.contains(where: { hint.contains($0) }) { return false }
        return noiseHints.contains { hint.contains($0) }
    }

    private static let relatedMarkers: [String] = [
        "延伸阅读", "相关阅读", "相关新闻", "相关报道", "相关文章", "推荐阅读",
        "热门推荐", "猜你喜欢", "更多精彩", "编辑推荐", "专题推荐", "更多阅读",
        "recommended", "related stories", "more to read"
    ]

    private static let skippedParagraphPrefixes: [String] = [
        "责任编辑", "责编：", "校对：", "版权声明", "免责声明", "发布 /", "发布/",
        "本文来源", "扫码关注", "未经授权", "免责申明", "在早报应用继续阅读",
        "展开全文", "下载APP", "打开APP", "APP内阅读", "继续阅读全文",
        "推荐进入", "财新数据库", "财新机器人", "本页内容", "推广", "广告",
        "更多精彩", "点击了解", "订阅我们的", "关注我们的",
        "广告", "推广", "赞助内容", "品牌合作", "本页广告"
    ]

    private static func render(node: HTMLNode, baseURL: URL) -> String {
        var imageBudget = 40
        return renderNode(node, baseURL: baseURL, imageBudget: &imageBudget)
    }

    private static func renderNode(_ node: HTMLNode, baseURL: URL, imageBudget: inout Int) -> String {
        if node.isText {
            return HTMLText.escape(node.text ?? "")
        }
        let tag = node.tag
        if skipTags.contains(tag) || isNoiseNode(node) {
            return ""
        }
        if tag == "br" { return "<br>" }
        if tag == "hr" { return "<hr>" }

        if tag == "img" {
            guard imageBudget > 0,
                  let url = resolvedImageURL(node, baseURL: baseURL, minWidth: 60, minHeight: 40) else { return "" }
            imageBudget -= 1
            let alt = HTMLText.escape(node.attribute("alt") ?? "", quote: true)
            return "<img src=\"\(HTMLText.escape(url, quote: true))\" alt=\"\(alt)\" loading=\"lazy\" referrerpolicy=\"origin\">"
        }

        if tag == "a" {
            let inner = node.children.map { renderNode($0, baseURL: baseURL, imageBudget: &imageBudget) }.joined()
            guard !HTMLText.plainText(inner).isEmpty else { return inner }
            if let href = node.attribute("href"),
               let url = URLTool.absolute(href, base: baseURL)?.absoluteString,
               URLTool.isHTTP(url) {
                return "<a href=\"\(HTMLText.escape(url, quote: true))\" rel=\"noopener noreferrer\">\(inner)</a>"
            }
            return inner
        }

        // 列表：分享按钮、字号按钮、面包屑等短列表直接丢弃。
        if tag == "ul" || tag == "ol" {
            let textLength = node.textContent.count
            let listItems = node.children.filter { $0.tag == "li" }
            let linkCount = node.descendantAnchors.count
            let imageCount = node.descendantImages.count
            if textLength < 80 && (linkCount + imageCount >= 2 || listItems.count >= 2) {
                return ""
            }
        }

        // 相关阅读 / 推荐阅读区块整段丢弃。
        let inlineText = node.inlineText
        if !inlineText.isEmpty, node.textContent.count < 500 {
            let lower = inlineText.lowercased()
            if relatedMarkers.contains(where: { lower.hasPrefix($0) || (inlineText.count < 40 && lower.contains($0)) }),
               node.descendantAnchors.count >= 1 {
                return ""
            }
        }

        if ["div", "section", "span", "p"].contains(tag) {
            let blockText = HTMLText.plainText(node.textContent)
            if blockText.hasPrefix("发布 /") || blockText.hasPrefix("发布/") {
                if node.descendantParagraphs.isEmpty && blockText.count < 80 { return "" }
            }
            if skippedParagraphPrefixes.contains(where: { blockText.hasPrefix($0) }),
               node.descendantParagraphs.isEmpty, blockText.count < 120 {
                return ""
            }
        }

        var inner = node.children.map { renderNode($0, baseURL: baseURL, imageBudget: &imageBudget) }.joined()

        if allowedTags.contains(tag) {
            if tag == "p" || tag == "h2" || tag == "h3" || tag == "h4" {
                let text = HTMLText.plainText(inner)
                if text.count < 2 && !inner.contains("<img") { return "" }
                if skippedParagraphPrefixes.contains(where: { text.hasPrefix($0) }) { return "" }
            }
            if tag == "figure" || tag == "figcaption" {
                if HTMLText.plainText(inner).isEmpty && !inner.contains("<img") { return "" }
            }
            if tag == "li" {
                let text = HTMLText.plainText(inner)
                if text.isEmpty && !inner.contains("<img") { return "" }
            }
            if tag == "p" {
                return "<p>\(inner)</p>\n"
            }
            return "<\(tag)>\(inner)</\(tag)>"
        }

        if ["div", "section", "article", "main", "td", "th"].contains(tag) {
            let hasBlockChild = node.children.contains { child in
                !child.isText && (allowedTags.contains(child.tag) || child.tag == "div" || child.tag == "section")
            }
            if !hasBlockChild {
                let text = HTMLText.plainText(inner)
                if text.count > 40 {
                    return "<p>\(inner)</p>\n"
                }
            }
            return inner + "\n"
        }

        return inner
    }

    private static func tidy(_ html: String) -> String {
        var output = html
        output = output.replacingOccurrences(of: "[\t\r]+", with: " ", options: .regularExpression)
        output = output.replacingOccurrences(of: " *\n *", with: "\n", options: .regularExpression)
        output = output.replacingOccurrences(of: "\n{2,}", with: "\n", options: .regularExpression)
        output = output.replacingOccurrences(of: ">[ ]+<", with: "><", options: .regularExpression)
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }


    // MARK: 视频提取

    private static let allowedVideoFrameHosts: [String] = [
        "youtube.com", "youtu.be", "vimeo.com", "bilibili.com", "v.qq.com",
        "youku.com", "iqiyi.com", "ixigua.com", "douyin.com", "weibo.com",
        "weibo.cn", "thepaper.cn", "pearvideo.com", "cctv.com", "news.cn",
        "xinhuanet.com", "ifeng.com", "sohu.com", "sina.com.cn", "1905.com"
    ]

    private static func videoEmbedHTML(document: HTMLDocument, baseURL: URL) -> String? {
        var blocks: [String] = []
        var seen = Set<String>()

        for element in document.allElements {
            guard blocks.count < 3 else { break }
            if hasNoiseAncestor(element) { continue }

            if element.tag == "video" {
                var raw = element.attribute("src") ?? ""
                if raw.isEmpty {
                    raw = element.firstDescendant(where: { $0.tag == "source" })?.attribute("src") ?? ""
                }
                guard !raw.isEmpty,
                      let url = URLTool.absolute(raw, base: baseURL)?.absoluteString,
                      URLTool.isHTTP(url),
                      seen.insert(url).inserted else { continue }
                let poster = element.attribute("poster")
                    .flatMap { URLTool.absolute($0, base: baseURL)?.absoluteString }
                var video = "<div class=\"reader-video\"><video controls playsinline muted preload=\"metadata\""
                if let poster, URLTool.isHTTP(poster) {
                    video += " poster=\"\(HTMLText.escape(poster, quote: true))\""
                }
                video += "><source src=\"\(HTMLText.escape(url, quote: true))\"></video></div>"
                blocks.append(video)
                continue
            }

            guard element.tag == "iframe" else { continue }
            var raw = element.attribute("src") ?? ""
            if raw.isEmpty { raw = element.attribute("data-src") ?? "" }
            guard !raw.isEmpty,
                  let url = URLTool.absolute(raw, base: baseURL)?.absoluteString,
                  let host = URL(string: url)?.host?.lowercased(),
                  allowedVideoFrameHosts.contains(where: { host.contains($0) }),
                  seen.insert(url).inserted else { continue }
            let mutedURL = mutedVideoFrameURL(url)
            let iframe = "<div class=\"reader-video\"><iframe src=\"\(HTMLText.escape(mutedURL, quote: true))\" title=\"视频\" allow=\"fullscreen; picture-in-picture\" allowfullscreen loading=\"lazy\" referrerpolicy=\"origin\"></iframe></div>"
            blocks.append(iframe)
        }

        guard !blocks.isEmpty else { return nil }
        return blocks.joined(separator: "\n")
    }

    private static func mutedVideoFrameURL(_ raw: String) -> String {
        guard var components = URLComponents(string: raw) else { return raw }
        var items = components.queryItems ?? []
        let host = components.host?.lowercased() ?? ""
        // 先移除自动播放，避免打开文章时突然响起来；再为支持的平台加静音参数。
        items.removeAll { $0.name.lowercased() == "autoplay" }
        if host.contains("youtube.com") || host.contains("youtu.be") {
            items.removeAll { $0.name.lowercased() == "mute" }
            items.append(URLQueryItem(name: "mute", value: "1"))
        } else if host.contains("vimeo.com") {
            items.removeAll { $0.name.lowercased() == "muted" }
            items.append(URLQueryItem(name: "muted", value: "1"))
        }
        components.queryItems = items
        return components.string ?? raw
    }

    // MARK: 图片提取

    /// 从 img 节点解析可用的图片地址，优先使用懒加载真实地址。
    private static func resolvedImageURL(
        _ node: HTMLNode,
        baseURL: URL,
        minWidth: Int = 60,
        minHeight: Int = 40
    ) -> String? {
        if let width = Int(node.attribute("width") ?? ""), let height = Int(node.attribute("height") ?? ""),
           width < minWidth || height < minHeight {
            return nil
        }
        let hint = (node.classAndID + " " + (node.attribute("alt") ?? "")).lowercased()
        let blockedHints = [
            "logo", "icon", "avatar", "qrcode", "emoji", "sprite", "badge", "share",
            "wechat", "weibo", "sina", "fontsize", "read on app", "arrow", "download",
            "keyword-tag", "blank", "loading", "头像", "二维码", "扫码",
            "公众号", "广告", "推广", "avatar"
        ]
        if blockedHints.contains(where: { hint.contains($0) }) {
            return nil
        }

        var raw: String?
        for key in ["data-src", "data-original", "data-lazy-src", "data-actualsrc", "data-url", "src"] {
            if let value = node.attribute(key), !value.isEmpty, !value.hasPrefix("data:") {
                raw = value
                break
            }
        }
        guard let raw else { return nil }
        guard let url = URLTool.absolute(raw, base: baseURL)?.absoluteString else { return nil }
        let lowercased = url.lowercased()
        if let host = URL(string: url)?.host?.lowercased(),
           host.hasPrefix("icon.") || host.hasPrefix("icons.") || host.contains(".icon.") {
            return nil
        }
        if lowercased.hasSuffix(".svg")
            || lowercased.contains("blank.gif")
            || lowercased.contains("placeholder")
            || lowercased.contains("pic-default")
            || lowercased.contains("weixin_code")
            || lowercased.contains("/logo") {
            return nil
        }
        return url
    }

    /// 当正文容器本身没有图片时，从文章外层容器补入正文之前的首发图片。
    private static func leadFiguresHTML(
        document: HTMLDocument,
        selection: HTMLNode?,
        baseURL: URL
    ) -> String? {
        guard let selection else { return nil }

        // 向上找到最外层的文章容器（article / class 含 article、content、detail）。
        var root: HTMLNode?
        var node = selection.parent
        var depth = 0
        while let current = node, current.tag != "#document", depth < 5 {
            let hint = current.classAndID.lowercased()
            if current.tag == "article" || current.tag == "main"
                || hint.contains("article") || hint.contains("content") || hint.contains("detail") {
                root = current
            }
            node = current.parent
            depth += 1
        }
        guard let root else { return nil }

        var figures: [String] = []
        for image in root.descendantElements() where image.tag == "img" {
            guard image.order < selection.order else { continue }
            guard !isDescendant(image, of: selection) else { continue }
            guard !hasNoiseAncestor(image) else { continue }

            var ancestorHint = ""
            var parent = image.parent
            var hops = 0
            while let current = parent, current.tag != "#document", hops < 4 {
                ancestorHint += " " + current.classAndID.lowercased()
                parent = current.parent
                hops += 1
            }
            let allowedHints = ["media", "article_media", "hero", "lead", "cover", "article-photo", "photo-gallery"]
            guard allowedHints.contains(where: { ancestorHint.contains($0) }) else { continue }
            guard !isInsideRelatedSection(image) else { continue }
            guard let url = resolvedImageURL(image, baseURL: baseURL, minWidth: 120, minHeight: 80) else { continue }

            let caption = imageCaption(image)
            let alt = HTMLText.escape(image.attribute("alt") ?? "", quote: true)
            var figure = "<figure class=\"reader-figure\"><img src=\"\(HTMLText.escape(url, quote: true))\" alt=\"\(alt)\" loading=\"eager\" referrerpolicy=\"origin\">"
            if let caption, !caption.isEmpty {
                figure += "<figcaption>\(HTMLText.escape(caption))</figcaption>"
            }
            figure += "</figure>"
            figures.append(figure)
            if figures.count >= 2 { break }
        }
        return figures.isEmpty ? nil : figures.joined(separator: "\n")
    }

    private static func isInsideRelatedSection(_ image: HTMLNode) -> Bool {
        var current = image.parent
        var depth = 0
        while let node = current, node.tag != "#document", depth < 6 {
            let hint = node.classAndID.lowercased()
            if node.tag == "aside" || hint.contains("sidebar") || hint.contains("further-link") {
                return true
            }
            let text = node.inlineText
            if text.count < 400 {
                let lower = text.lowercased()
                if relatedMarkers.contains(where: { lower.hasPrefix($0) }) {
                    return true
                }
            }
            current = node.parent
            depth += 1
        }
        return false
    }

    private static func isDescendant(_ node: HTMLNode, of ancestor: HTMLNode) -> Bool {
        var current: HTMLNode? = node
        while let value = current {
            if value === ancestor { return true }
            current = value.parent
        }
        return false
    }

    private static func imageCaption(_ image: HTMLNode) -> String? {
        if let figure = ancestorNode(of: image, named: "figure"),
           let caption = figure.firstDescendant(where: { $0.tag == "figcaption" }) {
            return caption.inlineText
        }
        if let list = ancestorNode(of: image, named: "dl"),
           let description = list.children.first(where: { $0.tag == "dd" }) {
            let text = description.inlineText
            if text.count > 4 { return text }
        }
        let alt = image.attribute("alt") ?? ""
        return alt.count > 8 ? alt : nil
    }

    private static func ancestorNode(of node: HTMLNode, named tag: String) -> HTMLNode? {
        var current = node.parent
        var depth = 0
        while let value = current, depth < 5 {
            if value.tag == tag { return value }
            current = value.parent
            depth += 1
        }
        return nil
    }

    /// 页面元信息中的主图（og:image / JSON-LD image），过滤站点默认图。
    private static func metaHeroImage(
        document: HTMLDocument,
        structured: StructuredData,
        baseURL: URL
    ) -> String? {
        for key in ["og:image", "twitter:image", "twitter:image:src"] {
            if let raw = document.metaContent(key),
               let url = URLTool.absolute(raw, base: baseURL)?.absoluteString,
               isUsableHeroImage(url) {
                return url
            }
        }
        if let raw = structured.image,
           let url = URLTool.absolute(raw, base: baseURL)?.absoluteString,
           isUsableHeroImage(url) {
            return url
        }
        return nil
    }

    static func isUsableHeroImage(_ url: String) -> Bool {
        let lowercased = url.lowercased()
        let blocked = [
            "pic-default", "default-cover", "placeholder", "blank.gif", "weixin_code",
            "/logo", "logo.", "avatar", "icon.", "/icon/", "qrcode", "share."
        ]
        return !blocked.contains(where: { lowercased.contains($0) })
    }

    /// 收集页面中的首发图片，供阅读器作为补充主图使用。
    static func pageHeroCandidates(html: String, pageURL: URL, limit: Int = 3) -> [String] {
        let document = HTMLDocument(html: html, baseURL: pageURL)
        var results: [String] = []
        for image in document.allElements where image.tag == "img" {
            if hasNoiseAncestor(image) { continue }
            guard let url = resolvedImageURL(image, baseURL: document.baseURL ?? pageURL, minWidth: 200, minHeight: 120) else { continue }
            if !results.contains(url) { results.append(url) }
            if results.count >= limit { break }
        }
        return results
    }

    // MARK: JSON-LD

    private struct StructuredData {
        var articleBody: String?
        var title: String?
        var author: String?
        var datePublished: String?
        var image: String?
    }

    private static func extractStructuredData(from html: String) -> StructuredData {
        var result = StructuredData()
        guard let regex = try? NSRegularExpression(
            pattern: #"<script[^>]+type=[\"']application/ld\+json[\"'][^>]*>([\s\S]*?)</script>"#,
            options: [.caseInsensitive]
        ) else { return result }
        let ns = html as NSString
        for match in regex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            guard match.numberOfRanges > 1 else { continue }
            let jsonText = ns.substring(with: match.range(at: 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let data = jsonText.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: data) else { continue }
            walkJSON(object, into: &result)
        }
        return result
    }

    private static func walkJSON(_ object: Any, into result: inout StructuredData) {
        if let dictionary = object as? [String: Any] {
            if let body = dictionary["articleBody"] as? String, !body.isEmpty {
                if body.count > (result.articleBody?.count ?? 0) {
                    result.articleBody = body
                }
            }
            if result.title == nil, let headline = dictionary["headline"] as? String, !headline.isEmpty {
                result.title = HTMLText.plainText(headline)
            }
            if result.articleBody == nil, let description = dictionary["description"] as? String,
               description.count > 600 {
                result.articleBody = description
            }
            if result.datePublished == nil, let date = dictionary["datePublished"] as? String {
                result.datePublished = date
            }
            if result.image == nil {
                if let image = dictionary["image"] as? String, !image.isEmpty {
                    result.image = image
                } else if let image = dictionary["image"] as? [String: Any], let url = image["url"] as? String {
                    result.image = url
                } else if let images = dictionary["image"] as? [Any] {
                    if let url = images.first as? String {
                        result.image = url
                    } else if let dict = images.first as? [String: Any], let url = dict["url"] as? String {
                        result.image = url
                    }
                }
            }
            if result.author == nil {
                if let author = dictionary["author"] as? String {
                    result.author = author
                } else if let author = dictionary["author"] as? [String: Any], let name = author["name"] as? String {
                    result.author = name
                } else if let authors = dictionary["author"] as? [[String: Any]],
                          let name = authors.first?["name"] as? String {
                    result.author = name
                }
            }
            for value in dictionary.values {
                walkJSON(value, into: &result)
            }
        } else if let array = object as? [Any] {
            for item in array {
                walkJSON(item, into: &result)
            }
        }
    }

    private static func paragraphsHTML(from body: String) -> String {
        var paragraphs: [String] = []
        let lines = body.components(separatedBy: "\n")
        var buffer = ""
        func flush() {
            let text = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.count >= 2 {
                paragraphs.append("<p>\(HTMLText.escape(text))</p>")
            }
            buffer = ""
        }
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                flush()
            } else if buffer.isEmpty {
                buffer = trimmed
            } else {
                buffer += "\n" + trimmed
            }
        }
        flush()
        return paragraphs.joined(separator: "\n")
    }

    // MARK: 付费提示

    private static func detectPaywallHint(pageText: String, rawHTML: String, textLength: Int) -> String? {
        let structuralMarkers = ["chargewall", "paywall", "pay-box", "payreadwarp", "subscribe-wall", "meteredwall", "premium-wall"]
        if textLength < 1600, structuralMarkers.contains(where: { rawHTML.contains($0) }) {
            return "该文章设有付费墙，当前仅能获取公开可见的部分内容，未做任何绕过处理。"
        }
        guard textLength < 1600 else { return nil }
        let markers = [
            "订阅后继续阅读", "订阅继续阅读", "付费阅读", "付费订阅", "开通会员",
            "剩余内容", "剩余部分", "成为会员", "解锁全文", "登录后阅读全文",
            "subscribe to continue", "for subscribers", "subscriber-only",
            "sign in to read", "already a subscriber", "premium content"
        ]
        if markers.contains(where: { pageText.contains($0) }) {
            return "该文章可能受订阅限制，当前仅展示公开可见内容。"
        }
        return nil
    }
}
