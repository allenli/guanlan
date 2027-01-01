import Foundation

// MARK: - 源发现

struct DiscoveryCandidate: Identifiable {
    var url: String
    var kind: SourceKind
    var title: String?
    var itemCount: Int
    var sampleTitles: [String]
    var note: String
    var score: Int

    var id: String { url }
}

struct DiscoveryReport {
    var inputURL: String
    var finalURL: String?
    var pageTitle: String?
    var httpStatus: Int?
    var latencyMilliseconds: Int?
    var isReachable: Bool = false
    var candidates: [DiscoveryCandidate] = []
    var htmlListPreview: [ExtractedListItem] = []
    var errors: [String] = []
    var suggestion: String = ""
    var usedHTTPFallback: Bool = false

    var bestCandidate: DiscoveryCandidate? {
        candidates.max { $0.score < $1.score }
    }
}

/// 自动发现流程：
/// 1. 若输入本身是订阅源，直接解析；
/// 2. 抓取网页，读取 <link rel="alternate"> 声明的订阅源；
/// 3. 并发探测常见订阅路径；
/// 4. 若都没有，尝试网页列表智能解析，作为「网页模式」候选。
struct FeedDiscoverer {
    let client: NetworkClient

    init(settings: NetworkSettings) {
        self.client = NetworkClient(settings: settings)
    }

    static let feedAccept = "application/rss+xml, application/atom+xml, application/xml;q=0.9, text/xml;q=0.9, text/html;q=0.6, */*;q=0.4"

    static let commonFeedPaths: [String] = [
        "/feed", "/rss", "/rss.xml", "/atom.xml", "/feed.xml", "/index.xml",
        "/rss/feed", "/rss/news", "/feed/rss", "/feeds/all.rss",
        "/backend.php?op=rss", "/?feed=rss2", "/feed/", "/rss/"
    ]

    func discover(urlString: String) async -> DiscoveryReport {
        var normalized = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalized.isEmpty {
            return DiscoveryReport(inputURL: urlString, errors: ["请输入网址"], suggestion: "请输入新闻站点首页或订阅源地址。")
        }
        if !normalized.contains("://") {
            normalized = "https://" + normalized
        }
        guard let inputURL = URL(string: normalized), URLTool.isHTTP(normalized) else {
            return DiscoveryReport(inputURL: urlString, errors: ["网址格式不正确"], suggestion: "请输入完整的 http(s) 网址。")
        }

        var report = DiscoveryReport(inputURL: normalized)
        var response: HTTPResponse
        do {
            var request = HTTPRequest(url: normalized)
            request.accept = Self.feedAccept
            response = try await client.fetchWithRetry(request, retries: 1)
        } catch {
            report.errors.append("无法访问 \(inputURL.host ?? normalized)：\(error.localizedDescription)")
            if let httpError = error as? HTTPError {
                report.errors.append(httpError.userHint)
            }
            // 尝试 HTTP 回退
            if inputURL.scheme?.lowercased() == "https", var components = URLComponents(url: inputURL, resolvingAgainstBaseURL: false) {
                components.scheme = "http"
                if let httpURL = components.url {
                    do {
                        var request = HTTPRequest(url: httpURL.absoluteString)
                        request.accept = Self.feedAccept
                        response = try await client.fetchWithRetry(request, retries: 1)
                        report.usedHTTPFallback = true
                    } catch {
                        report.errors.append("HTTPS 与 HTTP 均无法访问，请检查网络或在设置中配置代理。")
                        report.suggestion = "该站点当前网络不可达。可配置代理后重试，或改用手动 RSS 地址。"
                        return report
                    }
                } else {
                    report.suggestion = "该站点当前网络不可达。可配置代理后重试，或改用手动 RSS 地址。"
                    return report
                }
            } else {
                report.suggestion = "该站点当前网络不可达。可配置代理后重试，或改用手动 RSS 地址。"
                return report
            }
        }

        report.finalURL = response.finalURL?.absoluteString
        report.httpStatus = response.statusCode
        report.latencyMilliseconds = response.latencyMilliseconds
        report.isReachable = response.isSuccess

        let contentType = response.contentType
        // 直接是订阅源
        if FeedParser.looksLikeFeed(data: response.data, contentType: contentType) {
            let sourceURL = response.finalURL ?? inputURL
            if let feed = try? FeedParser.parse(data: response.data, sourceURL: sourceURL) {
                report.pageTitle = feed.title
                let candidate = DiscoveryCandidate(
                    url: sourceURL.absoluteString,
                    kind: .feed,
                    title: feed.title,
                    itemCount: feed.items.count,
                    sampleTitles: feed.items.prefix(3).map(\.title),
                    note: "输入地址本身即为订阅源",
                    score: 100
                )
                report.candidates = [candidate]
                report.suggestion = "该地址是有效的订阅源（\(feed.items.count) 篇文章），可直接添加。"
                return report
            }
        }

        // 网页
        let html = TextDecoding.string(from: response.data, contentType: contentType)
        let document = HTMLDocument(html: html, baseURL: response.finalURL ?? inputURL)
        report.pageTitle = document.title

        if response.looksLikeBotChallenge {
            report.errors.append("站点返回了人机验证页面，自动发现可能失败。")
        }

        let pageHTMLURL = response.finalURL ?? inputURL
        let feedLinks = document.feedLinks()
        var discovered: [DiscoveryCandidate] = []

        // 校验页面声明的订阅源
        discovered.append(contentsOf: await validateFeeds(links: feedLinks.map(\.url), baseURL: pageHTMLURL, origin: "页面声明"))

        // 探测常见路径（仅在声明不足时）
        if discovered.count < 2 {
            var probeURLs: [String] = []
            for path in Self.commonFeedPaths {
                if let url = URL(string: path, relativeTo: pageHTMLURL)?.absoluteURL {
                    probeURLs.append(url.absoluteString)
                }
            }
            discovered.append(contentsOf: await validateFeeds(links: probeURLs, baseURL: pageHTMLURL, origin: "常见路径"))
        }

        // 去重
        var seen = Set<String>()
        discovered = discovered.filter { seen.insert(URLTool.dedupeKey($0.url)).inserted }
        discovered.sort {
            if $0.score == $1.score { return $0.itemCount > $1.itemCount }
            return $0.score > $1.score
        }
        report.candidates = discovered

        // 网页列表解析预览
        let list = HTMLListExtractor.extract(document: document, pageURL: pageHTMLURL)
        report.htmlListPreview = Array(list.prefix(8))

        if !discovered.isEmpty {
            report.suggestion = "已发现 \(discovered.count) 个可用订阅源，推荐使用文章数量较多的那一个。"
        } else if list.count >= 3 {
            report.suggestion = "未发现订阅源，但网页智能解析识别到 \(list.count) 篇文章；可使用「网页智能解析」模式添加。"
        } else {
            report.suggestion = "未能自动发现订阅源或文章列表。可尝试直接填写 RSS 地址，或在浏览器中确认该站点是否支持订阅。"
        }

        if let finalURL = report.finalURL,
           let originalHost = inputURL.host,
           let finalHost = URL(string: finalURL)?.host,
           URLTool.registrableDomain(originalHost) != URLTool.registrableDomain(finalHost) {
            report.errors.append("站点发生了跨域跳转：\(originalHost) → \(finalHost)，内容可能并非原站。")
        }
        return report
    }

    private func validateFeeds(links: [String], baseURL: URL, origin: String) async -> [DiscoveryCandidate] {
        let unique = Array(Set(links)).prefix(8)
        var results: [DiscoveryCandidate] = []
        await withTaskGroup(of: DiscoveryCandidate?.self) { group in
            for link in unique {
                group.addTask {
                    await Self.validateFeed(urlString: link, origin: origin)
                }
            }
            for await candidate in group {
                if let candidate { results.append(candidate) }
            }
        }
        return results
    }

    static func validateFeed(urlString: String, origin: String) async -> DiscoveryCandidate? {
        guard let url = URL(string: urlString), URLTool.isHTTP(urlString) else { return nil }
        let settings = NetworkSettings()
        let client = NetworkClient(settings: settings)
        var request = HTTPRequest(url: urlString)
        request.accept = feedAccept
        request.timeout = 10
        do {
            let response = try await client.fetch(request)
            guard FeedParser.looksLikeFeed(data: response.data, contentType: response.contentType) else {
                return nil
            }
            let feed = try FeedParser.parse(data: response.data, sourceURL: response.finalURL ?? url)
            guard !feed.items.isEmpty else { return nil }
            var title = feed.title
            if title == nil { title = URL(string: urlString)?.host }
            return DiscoveryCandidate(
                url: response.finalURL?.absoluteString ?? urlString,
                kind: .feed,
                title: title,
                itemCount: feed.items.count,
                sampleTitles: feed.items.prefix(3).map(\.title),
                note: origin,
                score: origin == "页面声明" ? 90 : 60
            )
        } catch {
            return nil
        }
    }
}
