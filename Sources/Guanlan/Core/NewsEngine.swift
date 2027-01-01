import Foundation

/// 抓取引擎：负责单源刷新、可用性检测与正文提取。
final class NewsEngine {
    let settings: AppSettings
    private let client: NetworkClient

    init(settings: AppSettings) {
        self.settings = settings
        self.client = NetworkClient(settings: settings.network)
    }

    private var feedAccept: String {
        "application/rss+xml, application/atom+xml, application/xml;q=0.9, text/xml;q=0.9, text/html;q=0.6, */*;q=0.4"
    }

    // MARK: - 单源刷新

    func refresh(source: NewsSource) async -> SourceRefreshOutcome {
        if source.kind == .weiboHot {
            return await refreshWeiboHot(source: source)
        }
        if source.kind == .tomcatOfficial {
            return await refreshTomcatOfficial(source: source)
        }
        if source.kind == .nvdTomcat {
            return await refreshNVDTomcat(source: source)
        }

        var health = SourceHealth(state: .checking, lastChecked: Date())
        var lastError: Error?
        var sawRestricted = false
        var blockedDomains = Set<String>()
        let endpoints = source.candidateEndpoints
        let startedAt = Date()

        for (index, endpoint) in endpoints.enumerated() {
            guard URLTool.isHTTP(endpoint) else { continue }
            let endpointDomain = URLTool.registrableDomain(URL(string: endpoint)?.host ?? "")
            if blockedDomains.contains(endpointDomain) { continue }
            do {
                var request = HTTPRequest(url: endpoint)
                // cnBeta 直连链路在浏览器 Accept 下返回官网 HTML；RSS/MSN 回退仍按订阅格式请求。
                let isCnBetaDirect = endpoint.contains("cnbeta.com.tw")
                    && !endpoint.contains("rss.cnbeta.com.tw")
                    && !endpoint.contains("msn.")
                if source.kind == .hybrid && isCnBetaDirect {
                    request.accept = "text/html,application/xhtml+xml,*/*;q=0.8"
                } else {
                    request.accept = feedAccept
                }
                request.timeout = settings.network.timeoutSeconds
                let response = try await client.fetchWithRetry(request)
                let finalURL = response.finalURL?.absoluteString ?? endpoint
                let contentType = response.contentType

                if FeedParser.looksLikeFeed(data: response.data, contentType: contentType) {
                    let feed = try FeedParser.parse(data: response.data, sourceURL: response.finalURL ?? URL(string: endpoint)!)
                    let articles = makeArticles(from: feed, source: source)
                    if !articles.isEmpty {
                        health = healthForSuccess(
                            response: response,
                            endpoint: endpoint,
                            finalURL: finalURL,
                            itemCount: articles.count,
                            usedFallback: index > 0,
                            source: source,
                            latest: articles.compactMap(\.publishedAt).max(),
                            message: fallbackMessage(source: source, endpoint: endpoint, index: index, kind: .feed)
                        )
                        if let redirectNote = crossDomainRedirectNote(from: endpoint, to: finalURL) {
                            health.message = [health.message, redirectNote].compactMap { $0 }.joined(separator: " · ")
                        }
                        if source.kind == .hybrid {
                            let prefix = index == 0 ? "网页直连" : "订阅源回退"
                            health.message = [prefix + " · \(articles.count) 篇", health.message].compactMap { $0 }.joined(separator: " · ")
                        }
                        return SourceRefreshOutcome(sourceID: source.id, articles: articles, health: health, errorMessage: nil)
                    }
                    lastError = FeedParserError.noItems
                    continue
                }

                // 非订阅内容：尝试网页列表解析
                let text = TextDecoding.string(from: response.data, contentType: contentType)
                if response.looksLikeBotChallenge {
                    sawRestricted = true
                    lastError = HTTPError.httpStatus(403, "站点返回人机验证页")
                    continue
                }
                let document = HTMLDocument(html: text, baseURL: response.finalURL ?? URL(string: endpoint))
                let items = HTMLListExtractor.extract(document: document, pageURL: response.finalURL ?? URL(string: endpoint)!, limit: source.maxItems)
                if !items.isEmpty {
                    let articles = makeArticles(from: items, source: source)
                    if !articles.isEmpty {
                        let isHomepageFallback = endpoint == source.homepage
                        health = healthForSuccess(
                            response: response,
                            endpoint: endpoint,
                            finalURL: finalURL,
                            itemCount: articles.count,
                            usedFallback: index > 0,
                            source: source,
                            latest: articles.compactMap(\.publishedAt).max(),
                            message: fallbackMessage(source: source, endpoint: endpoint, index: index, kind: .html)
                        )
                        if let redirectNote = crossDomainRedirectNote(from: endpoint, to: finalURL) {
                            health.message = [health.message, redirectNote].compactMap { $0 }.joined(separator: " · ")
                        }
                        if isHomepageFallback, source.kind == .html {
                            health.message = "网页智能解析 · \(articles.count) 篇"
                        }
                        if source.kind == .hybrid {
                            let prefix = index == 0 ? "网页直连" : "订阅源回退"
                            health.message = [prefix + " · \(articles.count) 篇", health.message].compactMap { $0 }.joined(separator: " · ")
                        }
                        return SourceRefreshOutcome(sourceID: source.id, articles: articles, health: health, errorMessage: nil)
                    }
                }
                lastError = FeedParserError.noItems
            } catch {
                lastError = error
                if shouldTryWebKitFallback(error),
                   let url = URL(string: endpoint),
                   let outcome = await fetchWithWebKit(source: source, url: url, startedAt: startedAt) {
                    return outcome
                }
                if let httpError = error as? HTTPError {
                    if case .httpStatus(let code, _) = httpError, code == 403 || code == 451 || code == 407 {
                        sawRestricted = true
                    }
                    if httpError.isLikelyNetworkBlock, !endpointDomain.isEmpty {
                        // 同一网络下同域名的备用地址通常同样不可达，跳过以减少等待。
                        blockedDomains.insert(endpointDomain)
                    }
                }
            }
        }

        health.lastChecked = Date()
        health.consecutiveFailures += 1
        health.usedFallback = false
        let elapsed = Int(Date().timeIntervalSince(startedAt) * 1000)
        health.latencyMilliseconds = elapsed
        if let httpError = lastError as? HTTPError {
            health.state = sawRestricted ? .restricted : .offline
            health.message = httpError.localizedDescription
        } else if let feedError = lastError as? FeedParserError {
            health.state = .restricted
            health.message = feedError.localizedDescription
        } else {
            health.state = .offline
            health.message = lastError?.localizedDescription ?? "抓取失败"
        }
        let hint = (lastError as? HTTPError)?.userHint
        return SourceRefreshOutcome(sourceID: source.id, articles: [], health: health, errorMessage: health.message.map { [$0, hint].compactMap { $0 }.joined(separator: " · ") })
    }

    // MARK: - 微博热搜

    private func refreshWeiboHot(source: NewsSource) async -> SourceRefreshOutcome {
        var request = HTTPRequest(url: "https://weibo.com/ajax/side/hotSearch")
        request.accept = "application/json, text/plain, */*"
        request.headers = [
            "Referer": "https://weibo.com/",
            "X-Requested-With": "XMLHttpRequest",
            "Accept": "application/json, text/plain, */*"
        ]
        let startedAt = Date()
        do {
            let response = try await client.fetchWithRetry(request)
            let articles = WeiboHotParser.parse(data: response.data, source: source)
            guard !articles.isEmpty else {
                var health = SourceHealth(
                    state: .restricted,
                    lastChecked: Date(),
                    latencyMilliseconds: Int(Date().timeIntervalSince(startedAt) * 1000),
                    httpStatus: response.statusCode,
                    message: "微博热搜接口返回了空列表或全部为广告条目",
                    consecutiveFailures: 1,
                    itemCount: 0,
                    resolvedEndpoint: "https://weibo.com/ajax/side/hotSearch",
                    latestArticleAt: nil,
                    usedFallback: false
                )
                health.lastSuccess = nil
                return SourceRefreshOutcome(sourceID: source.id, articles: [], health: health, errorMessage: health.message)
            }
            let health = SourceHealth(
                state: .online,
                lastChecked: Date(),
                lastSuccess: Date(),
                latencyMilliseconds: Int(Date().timeIntervalSince(startedAt) * 1000),
                httpStatus: response.statusCode,
                message: "微博公开热搜 · 已过滤广告条目",
                consecutiveFailures: 0,
                itemCount: articles.count,
                resolvedEndpoint: "https://weibo.com/ajax/side/hotSearch",
                latestArticleAt: Date(),
                usedFallback: false
            )
            return SourceRefreshOutcome(sourceID: source.id, articles: articles, health: health, errorMessage: nil)
        } catch {
            var health = SourceHealth(state: .offline, lastChecked: Date())
            health.consecutiveFailures += 1
            health.latencyMilliseconds = Int(Date().timeIntervalSince(startedAt) * 1000)
            health.message = (error as? HTTPError)?.localizedDescription ?? error.localizedDescription
            return SourceRefreshOutcome(sourceID: source.id, articles: [], health: health, errorMessage: health.message)
        }
    }

// MARK: - Tomcat 专项

    private func loadTomcatPage(_ url: String) async -> Result<(HTTPResponse, String), Error> {
        var request = HTTPRequest(url: url)
        request.accept = feedAccept
        request.timeout = 30
        do {
            let response = try await client.fetchWithRetry(request, retries: 0)
            let text = TextDecoding.string(from: response.data, contentType: response.contentType)
            return .success((response, text))
        } catch {
            return .failure(error)
        }
    }

    private func refreshTomcatOfficial(source: NewsSource) async -> SourceRefreshOutcome {
        let pages = [
            "https://tomcat.apache.org/security-11.html",
            "https://tomcat.apache.org/security-10.html"
        ]
        async let page11 = loadTomcatPage(pages[0])
        async let page10 = loadTomcatPage(pages[1])
        let results = [await page11, await page10]

        var articles: [Article] = []
        var maxLatency = 0
        var httpStatus: Int?
        var failures: [String] = []

        for (index, result) in results.enumerated() {
            switch result {
            case .success(let (response, html)):
                maxLatency = max(maxLatency, response.latencyMilliseconds)
                httpStatus = response.statusCode
                articles.append(contentsOf: TomcatOfficialParser.parse(
                    html: html,
                    pageURL: pages[index],
                    source: source
                ))
            case .failure(let error):
                failures.append(error.localizedDescription)
            }
        }

        var unique: [String: Article] = [:]
        for article in articles {
            let key = article.title.split(separator: "·").first.map(String.init) ?? article.title
            if unique[key] == nil { unique[key] = article }
        }
        let sorted = unique.values.sorted {
            ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast)
        }
        let trimmed = Array(sorted.prefix(source.maxItems))

        guard !trimmed.isEmpty else {
            var health = SourceHealth(state: .offline, lastChecked: Date())
            health.latencyMilliseconds = maxLatency
            health.httpStatus = httpStatus
            health.consecutiveFailures += 1
            health.message = failures.first ?? "未解析到 Tomcat 安全公告"
            return SourceRefreshOutcome(sourceID: source.id, articles: [], health: health, errorMessage: health.message)
        }

        var message = "官方安全公告 · 11.x/10.x · \(trimmed.count) 条"
        if !failures.isEmpty { message += " · 部分页面暂不可用" }
        let health = SourceHealth(
            state: maxLatency > 5000 ? .slow : .online,
            lastChecked: Date(),
            lastSuccess: Date(),
            latencyMilliseconds: maxLatency,
            httpStatus: httpStatus,
            message: message,
            consecutiveFailures: 0,
            itemCount: trimmed.count,
            resolvedEndpoint: pages[0],
            latestArticleAt: trimmed.compactMap(\.publishedAt).max(),
            usedFallback: false
        )
        return SourceRefreshOutcome(sourceID: source.id, articles: trimmed, health: health, errorMessage: nil)
    }

    private func refreshNVDTomcat(source: NewsSource) async -> SourceRefreshOutcome {
        let endpoint = "https://services.nvd.nist.gov/rest/json/cves/2.0?keywordSearch=Apache%20Tomcat&resultsPerPage=2000"
        var request = HTTPRequest(url: endpoint)
        request.accept = "application/json"
        request.timeout = 30
        let startedAt = Date()
        do {
            let response = try await client.fetchWithRetry(request, retries: 0)
            let articles = NVDTomcatParser.parse(data: response.data, source: source)
            guard !articles.isEmpty else {
                var health = SourceHealth(state: .restricted, lastChecked: Date())
                health.latencyMilliseconds = response.latencyMilliseconds
                health.httpStatus = response.statusCode
                health.message = "NVD 返回结果中没有可用的 Tomcat CVE"
                health.consecutiveFailures = 1
                return SourceRefreshOutcome(sourceID: source.id, articles: [], health: health, errorMessage: health.message)
            }
            let health = SourceHealth(
                state: response.latencyMilliseconds > 5000 ? .slow : .online,
                lastChecked: Date(),
                lastSuccess: Date(),
                latencyMilliseconds: response.latencyMilliseconds,
                httpStatus: response.statusCode,
                message: "NVD API · Apache Tomcat · \(articles.count) 条",
                consecutiveFailures: 0,
                itemCount: articles.count,
                resolvedEndpoint: endpoint,
                latestArticleAt: articles.compactMap(\.publishedAt).max(),
                usedFallback: false
            )
            return SourceRefreshOutcome(sourceID: source.id, articles: articles, health: health, errorMessage: nil)
        } catch {
            var health = SourceHealth(state: .offline, lastChecked: Date())
            health.consecutiveFailures += 1
            health.latencyMilliseconds = Int(Date().timeIntervalSince(startedAt) * 1000)
            health.message = (error as? HTTPError)?.localizedDescription ?? error.localizedDescription
            return SourceRefreshOutcome(sourceID: source.id, articles: [], health: health, errorMessage: health.message)
        }
    }

    // MARK: - WebKit 浏览器回退

    private func shouldTryWebKitFallback(_ error: Error) -> Bool {
        guard let httpError = error as? HTTPError else { return false }
        switch httpError {
        case .httpStatus(let code, _):
            return code == 401 || code == 403 || code == 407 || code == 451
        case .transport, .insecureTLS:
            return true
        default:
            return false
        }
    }

    /// WSJ 中文等站点的 JS 反爬无法被 URLSession 通过，但 WebKit 浏览器引擎可以正常通过。
    private func fetchWithWebKit(source: NewsSource, url: URL, startedAt: Date) async -> SourceRefreshOutcome? {
        guard let html = try? await WebViewFetcher.shared.fetchHTML(url: url) else { return nil }
        let data = Data(html.utf8)
        let latency = Int(Date().timeIntervalSince(startedAt) * 1000)

        if FeedParser.looksLikeFeed(data: data, contentType: "application/xml") {
            guard let feed = try? FeedParser.parse(data: data, sourceURL: url) else { return nil }
            let articles = makeArticles(from: feed, source: source)
            guard !articles.isEmpty else { return nil }
            let health = SourceHealth(
                state: .online,
                lastChecked: Date(),
                lastSuccess: Date(),
                latencyMilliseconds: latency,
                httpStatus: 200,
                message: "WebKit 浏览器线路 · RSS · \(articles.count) 篇",
                consecutiveFailures: 0,
                itemCount: articles.count,
                resolvedEndpoint: url.absoluteString,
                latestArticleAt: articles.compactMap(\.publishedAt).max(),
                usedFallback: true
            )
            return SourceRefreshOutcome(sourceID: source.id, articles: articles, health: health, errorMessage: nil)
        }

        let document = HTMLDocument(html: html, baseURL: url)
        let items = HTMLListExtractor.extract(document: document, pageURL: url, limit: source.maxItems)
        let articles = makeArticles(from: items, source: source)
        guard !articles.isEmpty else { return nil }
        let health = SourceHealth(
            state: .online,
            lastChecked: Date(),
            lastSuccess: Date(),
            latencyMilliseconds: latency,
            httpStatus: 200,
            message: "WebKit 浏览器线路 · 网页解析 · \(articles.count) 篇",
            consecutiveFailures: 0,
            itemCount: articles.count,
            resolvedEndpoint: url.absoluteString,
            latestArticleAt: articles.compactMap(\.publishedAt).max(),
            usedFallback: true
        )
        return SourceRefreshOutcome(sourceID: source.id, articles: articles, health: health, errorMessage: nil)
    }

    // MARK: - 可用性检测

    func checkAvailability(source: NewsSource) async -> SourceHealth {
        var lightweight = source
        lightweight.maxItems = min(source.maxItems, 10)
        // 使用更短的超时，避免设置界面长时间等待。
        var probeSettings = settings
        probeSettings.network.timeoutSeconds = min(settings.network.timeoutSeconds, 15)
        probeSettings.network.retryCount = 0
        let probeEngine = NewsEngine(settings: probeSettings)
        let outcome = await probeEngine.refresh(source: lightweight)
        return outcome.health
    }

    // MARK: - 正文抓取

    func fetchArticleBody(article: Article) async throws -> ExtractedArticleBody {
        guard URLTool.isHTTP(article.link) else {
            throw HTTPError.invalidURL(article.link)
        }
        do {
            return try await fetchDirectArticleBody(link: article.link)
        } catch {
            guard !Task.isCancelled else { throw error }

            // FT 中文 / cnBeta 等主域偶发 TLS 握手失败，备用主域通常仍可用。
            for alternate in alternateArticleLinks(for: article.link) {
                if let body = try? await fetchDirectArticleBody(link: alternate) {
                    return body
                }
            }
            // cnBeta 备用主域也不可用时，退回 RSS 中同一篇文章的摘要。
            if isCnBetaArticle(article.link),
               let fallback = try? await fetchCnBetaRSSFallback(for: article) {
                return fallback
            }
            throw error
        }
    }

    private func fetchDirectArticleBody(link: String) async throws -> ExtractedArticleBody {
        var request = HTTPRequest(url: link)
        request.accept = "text/html,application/xhtml+xml,*/*;q=0.8"
        let response = try await client.fetchWithRetry(request, retries: 1)
        if response.looksLikeBotChallenge {
            throw HTTPError.httpStatus(403, "站点返回人机验证页")
        }
        let text = TextDecoding.string(from: response.data, contentType: response.contentType)
        guard let body = ArticleBodyExtractor.extract(html: text, pageURL: response.finalURL ?? URL(string: link)!) else {
            throw HTTPError.emptyResponse
        }
        return body
    }

    private func alternateArticleLinks(for link: String) -> [String] {
        guard var components = URLComponents(string: link),
              let host = components.host?.lowercased() else { return [] }
        let alternates: [String]
        if host == "www.cnbeta.com.tw" {
            alternates = ["cnbeta.com.tw"]
        } else if host == "www.ftchinese.com" {
            alternates = ["ftchinese.com", "m.ftchinese.com"]
        } else {
            return []
        }
        return alternates.compactMap { alternateHost in
            components.host = alternateHost
            return components.string
        }
    }

    /// cnBeta 官网直连偶发 TLS 握手失败时，回退到官方 RSS 中同一篇文章的摘要，
    /// 避免阅读模式直接显示 TLS 错误（与列表的「直连 → RSS」降级策略一致）。
    private func fetchCnBetaRSSFallback(for article: Article) async throws -> ExtractedArticleBody? {
        guard let target = canonicalArticleLink(article.link) else { return nil }
        var request = HTTPRequest(url: "https://rss.cnbeta.com.tw/")
        request.accept = feedAccept
        let response = try await client.fetchWithRetry(request, retries: 1)
        guard let feedURL = response.finalURL ?? URL(string: "https://rss.cnbeta.com.tw/") else { return nil }
        let feed = try FeedParser.parse(data: response.data, sourceURL: feedURL)
        guard let item = feed.items.first(where: { canonicalArticleLink($0.link) == target }) else {
            return nil
        }
        let content = item.contentHTML ?? item.summaryHTML
        guard let content else { return nil }
        let textLength = HTMLText.plainText(content).count
        guard textLength > 0 else { return nil }
        return ExtractedArticleBody(
            title: item.title,
            contentHTML: content,
            imageURL: item.imageURL,
            textLength: textLength,
            byline: item.author,
            publishedAt: item.publishedAt,
            paywallHint: nil,
            fallbackNote: "cnBeta 官网文章页暂时无法通过直连获取，当前自动回退为 RSS 公开摘要。"
        )
    }

    private func isCnBetaArticle(_ link: String) -> Bool {
        URL(string: link)?.host?.lowercased().contains("cnbeta.com.tw") == true
    }

    private func canonicalArticleLink(_ raw: String) -> String? {
        guard var components = URLComponents(string: raw) else { return nil }
        components.fragment = nil
        components.query = nil
        components.host = components.host?.lowercased()
        if components.path.count > 1, components.path.hasSuffix("/") {
            components.path.removeLast()
        }
        return components.string
    }

    // MARK: - 数据映射

    private func makeArticles(from feed: ParsedFeed, source: NewsSource) -> [Article] {
        var articles: [Article] = []
        var seen = Set<String>()
        for item in feed.items {
            guard URLTool.isHTTP(item.link) else { continue }
            if item.link.lowercased().contains("/video/") { continue }
            let key = item.guid ?? item.link
            let id = StableID.articleID(sourceID: source.id, externalKey: key)
            guard seen.insert(id).inserted else { continue }

            let summary = HTMLText.plainText(item.summaryHTML ?? "")
            let contentText = item.contentHTML.map { HTMLText.plainText($0) } ?? ""
            let wordCount = TextMetrics.wordCount(summary + " " + contentText)
            let image = item.imageURL ?? item.contentHTML.flatMap { HTMLText.firstImageURL(in: $0, baseURL: URL(string: item.link)) }
            let article = Article(
                id: id,
                sourceID: source.id,
                title: item.title,
                link: item.link,
                summary: summary,
                contentHTML: item.contentHTML,
                author: item.author,
                publishedAt: item.publishedAt,
                fetchedAt: Date(),
                imageURL: image,
                tags: item.tags,
                paywall: item.paywall == .unknown ? source.inferredPaywall : item.paywall,
                wordCount: wordCount,
                language: item.language ?? source.language
            )
            articles.append(article)
        }
        return trim(articles: articles, limit: source.maxItems)
    }

    private func makeArticles(from items: [ExtractedListItem], source: NewsSource) -> [Article] {
        var articles: [Article] = []
        for item in items {
            guard URLTool.isHTTP(item.url) else { continue }
            let id = StableID.articleID(sourceID: source.id, externalKey: item.url)
            let summary = item.summary ?? ""
            articles.append(Article(
                id: id,
                sourceID: source.id,
                title: item.title,
                link: item.url,
                summary: summary,
                contentHTML: nil,
                author: nil,
                publishedAt: item.publishedAt,
                fetchedAt: Date(),
                imageURL: item.imageURL,
                tags: [],
                paywall: .unknown,
                wordCount: TextMetrics.wordCount(summary),
                language: source.language
            ))
        }
        return trim(articles: articles, limit: source.maxItems)
    }

    private func trim(articles: [Article], limit: Int) -> [Article] {
        let cap = min(max(limit, 1), 400)
        guard articles.count > cap else { return articles }
        let dated = articles.filter { $0.publishedAt != nil }
        if dated.count >= articles.count / 3 {
            return Array(articles.sorted { ($0.publishedAt ?? .distantPast) > ($1.publishedAt ?? .distantPast) }.prefix(cap))
        }
        return Array(articles.prefix(cap))
    }

    // MARK: 健康信息

    private func healthForSuccess(
        response: HTTPResponse,
        endpoint: String,
        finalURL: String,
        itemCount: Int,
        usedFallback: Bool,
        source: NewsSource,
        latest: Date?,
        message: String?
    ) -> SourceHealth {
        var state: HealthState = .online
        if response.latencyMilliseconds > 5000 { state = .slow }
        var parts: [String] = []
        if let message { parts.append(message) }
        // 安全公告 / 漏洞库更新频率不固定，避免把正常的低频更新误判为停更。
        let staleAfter: TimeInterval = source.categoryID == SeedData.CategoryID.security ? 45 * 86_400 : 7 * 86_400
        if latest != nil, let latest, Date().timeIntervalSince(latest) > staleAfter {
            state = .slow
            let days = Int(Date().timeIntervalSince(latest) / 86_400)
            parts.append("最新文章发布于 \(days) 天前，订阅源可能停更")
        }
        return SourceHealth(
            state: state,
            lastChecked: Date(),
            lastSuccess: Date(),
            latencyMilliseconds: response.latencyMilliseconds,
            httpStatus: response.statusCode,
            message: parts.isEmpty ? nil : parts.joined(separator: " · "),
            consecutiveFailures: 0,
            itemCount: itemCount,
            resolvedEndpoint: finalURL,
            latestArticleAt: latest,
            usedFallback: usedFallback
        )
    }

    private func fallbackMessage(source: NewsSource, endpoint: String, index: Int, kind: SourceKind) -> String? {
        guard index > 0 else {
            if source.kind == .feed && kind == .html { return "订阅源返回网页内容，已自动切换为网页解析" }
            return nil
        }
        if endpoint == source.homepage {
            return "原订阅线路不可用，已自动降级为网页智能解析"
        }
        return "已切换到备用线路 \(index + 1)"
    }

    private func crossDomainRedirectNote(from endpoint: String, to finalURL: String) -> String? {
        guard let fromHost = URL(string: endpoint)?.host, let toHost = URL(string: finalURL)?.host else { return nil }
        if URLTool.registrableDomain(fromHost) == URLTool.registrableDomain(toHost) { return nil }
        return "已跳转到 \(toHost)"
    }
}
