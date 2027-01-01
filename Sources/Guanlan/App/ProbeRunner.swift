import Foundation

/// 开发调试用：在终端中直接探测抓取能力，不启动界面。
/// 用法：swift run Guanlan --probe <feed|html|article|discover|refresh> <url>
enum ProbeRunner {
    static func run() {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let probeIndex = args.firstIndex(of: "--probe") else { return }
        let mode = args.count > probeIndex + 1 ? args[probeIndex + 1] : "help"
        let target = args.count > probeIndex + 2 ? args[probeIndex + 2] : nil
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached(priority: .userInitiated) {
            await execute(mode: mode, target: target)
            semaphore.signal()
        }
        _ = semaphore.wait(timeout: .now() + 240)
        exit(0)
    }

    static func execute(mode: String, target: String?) async {
        var settings = AppSettings()
        settings.network.timeoutSeconds = 12
        settings.network.retryCount = 0
        if let ua = ProcessInfo.processInfo.environment["GUANLAN_UA"], !ua.isEmpty {
            settings.network.userAgentPreset = .custom
            settings.network.customUserAgent = ua
        }

        switch mode {
        case "feed":
            guard let target else { print("用法：--probe feed <url>"); return }
            let client = NetworkClient(settings: settings.network)
            do {
                let (text, response) = try await client.fetchText(HTTPRequest(url: target))
                _ = text
                guard FeedParser.looksLikeFeed(data: response.data, contentType: response.contentType) else {
                    print("不是订阅源，content-type=\(response.contentType)")
                    return
                }
                let feed = try FeedParser.parse(data: response.data, sourceURL: response.finalURL ?? URL(string: target)!)
                print("feed=\(feed.title ?? "?") site=\(feed.siteURL ?? "?") items=\(feed.items.count) lang=\(feed.language ?? "?")")
                for item in feed.items.prefix(5) {
                    print("- [\(item.publishedAt.map { DateDisplay.relative($0) } ?? "无日期")] \(item.title)")
                    print("  link=\(item.link) paywall=\(item.paywall.rawValue) image=\(item.imageURL ?? "-") author=\(item.author ?? "-")")
                }
            } catch {
                print("ERROR: \(error.localizedDescription)")
            }

        case "html":
            guard let target else { print("用法：--probe html <url>"); return }
            let client = NetworkClient(settings: settings.network)
            do {
                var request = HTTPRequest(url: target)
                request.accept = "text/html,application/xhtml+xml,*/*;q=0.8"
                let response = try await client.fetch(request)
                let text = TextDecoding.string(from: response.data, contentType: response.contentType)
                let doc = HTMLDocument(html: text, baseURL: response.finalURL ?? URL(string: target)!)
                print("title=\(doc.title ?? "?") elements=\(doc.allElements.count) feedLinks=\(doc.feedLinks().count)")
                let items = HTMLListExtractor.extract(document: doc, pageURL: response.finalURL ?? URL(string: target)!)
                print("items=\(items.count)")
                for item in items.prefix(12) {
                    print("- [\(item.publishedAt.map { DateDisplay.relative($0) } ?? "无日期")] \(item.title)")
                    print("  url=\(item.url) image=\(item.imageURL ?? "-") summary=\(item.summary ?? "-")")
                }
            } catch {
                print("ERROR: \(error.localizedDescription)")
            }

        case "body":
            guard let target else { print("用法：--probe body <url>"); return }
            let engine = NewsEngine(settings: settings)
            let article = Article(
                id: "probe",
                sourceID: UUID(),
                title: "probe",
                link: target,
                summary: ""
            )
            do {
                let body = try await engine.fetchArticleBody(article: article)
                print("textLength=\(body.textLength) fallback=\(body.fallbackNote ?? "-")")
                print(String(HTMLText.plainText(body.contentHTML).prefix(500)))
            } catch {
                print("ERROR: \(error.localizedDescription)")
            }

        case "article":
            guard let target else { print("用法：--probe article <url>"); return }
            let client = NetworkClient(settings: settings.network)
            do {
                var request = HTTPRequest(url: target)
                request.accept = "text/html,application/xhtml+xml,*/*;q=0.8"
                let response = try await client.fetch(request)
                let text = TextDecoding.string(from: response.data, contentType: response.contentType)
                if let body = ArticleBodyExtractor.extract(html: text, pageURL: response.finalURL ?? URL(string: target)!) {
                    print("title=\(body.title ?? "?") textLength=\(body.textLength) byline=\(body.byline ?? "-")")
                    print("container=\(ArticleBodyExtractor.lastSelectionDescription ?? "-")")
                    print("paywallHint=\(body.paywallHint ?? "-")")
                    print("--- html preview ---")
                    print(String(body.contentHTML.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1600)))
                    print("--- text preview ---")
                    print(String(HTMLText.plainText(body.contentHTML).trimmingCharacters(in: .whitespacesAndNewlines).prefix(800)))
                } else {
                    print("未能提取正文")
                }
            } catch {
                print("ERROR: \(error.localizedDescription)")
            }

        case "discover":
            guard let target else { print("用法：--probe discover <url>"); return }
            let report = await FeedDiscoverer(settings: settings.network).discover(urlString: target)
            print("reachable=\(report.isReachable) status=\(report.httpStatus.map(String.init) ?? "-") latency=\(report.latencyMilliseconds ?? -1) final=\(report.finalURL ?? "-")")
            print("pageTitle=\(report.pageTitle ?? "-")")
            print("suggestion=\(report.suggestion)")
            for candidate in report.candidates {
                print("candidate [\(candidate.kind.rawValue)] score=\(candidate.score) items=\(candidate.itemCount) \(candidate.url) title=\(candidate.title ?? "-")")
                for sample in candidate.sampleTitles { print("   · \(sample)") }
            }
            for error in report.errors { print("error: \(error)") }
            print("htmlPreview=\(report.htmlListPreview.count)")
            for item in report.htmlListPreview.prefix(5) { print("   · \(item.title) -> \(item.url)") }

        case "refresh":
            let engine = NewsEngine(settings: settings)
            let sources = SeedData.sources()
            await withTaskGroup(of: Void.self) { group in
                for source in sources {
                    group.addTask {
                        let outcome = await engine.refresh(source: source)
                        print("[\(source.name)] state=\(outcome.health.state.rawValue) items=\(outcome.articles.count) latency=\(outcome.health.latencyMilliseconds ?? -1) endpoint=\(outcome.health.resolvedEndpoint ?? "-")")
                        if let message = outcome.health.message { print("   message: \(message)") }
                        for article in outcome.articles.prefix(2) {
                            print("   · \(article.title)")
                        }
                    }
                }
            }

        default:
            print("用法：swift run Guanlan --probe <feed|html|article|discover|refresh> [url]")
        }
    }
}
