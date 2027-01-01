import XCTest
@testable import Guanlan

// MARK: - 测试辅助

enum TestFixtures {
    static var directory: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures", isDirectory: true)
    }

    static func data(_ name: String) throws -> Data {
        try Data(contentsOf: directory.appendingPathComponent(name))
    }

    static func text(_ name: String) throws -> String {
        let url = directory.appendingPathComponent(name)
        return try String(contentsOf: url, encoding: .utf8)
    }
}

extension Article {
    static func sample(
        id: String = UUID().uuidString,
        sourceID: UUID,
        title: String = "测试文章标题",
        link: String = "https://example.com/a",
        summary: String = "这是一段用于测试的摘要内容。",
        publishedAt: Date = Date(),
        paywall: PaywallStatus = .unknown,
        isRead: Bool = false,
        isFavorite: Bool = false
    ) -> Article {
        Article(
            id: id,
            sourceID: sourceID,
            title: title,
            link: link,
            summary: summary,
            publishedAt: publishedAt,
            fetchedAt: Date(),
            paywall: paywall,
            isRead: isRead,
            isFavorite: isFavorite
        )
    }
}

// MARK: - 订阅源解析

final class FeedParserTests: XCTestCase {
    func testCNBetaRSS() throws {
        let data = try TestFixtures.data("cnbeta.xml")
        let feed = try FeedParser.parse(data: data, sourceURL: URL(string: "https://rss.cnbeta.com.tw/")!)
        XCTAssertTrue(feed.title?.contains("cnBeta") ?? false)
        XCTAssertGreaterThanOrEqual(feed.items.count, 10)

        let first = try XCTUnwrap(feed.items.first)
        XCTAssertFalse(first.title.isEmpty)
        XCTAssertTrue(first.link.hasPrefix("http"))
        XCTAssertNotNil(first.publishedAt)
        XCTAssertFalse((first.summaryHTML ?? "").isEmpty)

        // 所有条目的链接与日期都应可用
        XCTAssertTrue(feed.items.allSatisfy { URLTool.isHTTP($0.link) })
        XCTAssertGreaterThanOrEqual(feed.items.compactMap(\.publishedAt).count, feed.items.count - 2)
    }

    func testWSJWorldFeed() throws {
        let data = try TestFixtures.data("wsj-world.xml")
        let feed = try FeedParser.parse(data: data, sourceURL: URL(string: "https://feeds.content.dowjones.io/public/rss/RSSWorldNews")!)
        XCTAssertTrue(feed.title?.contains("WSJ") ?? false)
        XCTAssertGreaterThanOrEqual(feed.items.count, 4)

        let first = try XCTUnwrap(feed.items.first)
        XCTAssertNotNil(first.publishedAt)
        XCTAssertNotNil(first.author)

        let withImages = feed.items.filter { $0.imageURL != nil }
        XCTAssertGreaterThanOrEqual(withImages.count, feed.items.count / 2)
    }

    func test36KrFeed() throws {
        let data = try TestFixtures.data("36kr.xml")
        let feed = try FeedParser.parse(data: data, sourceURL: URL(string: "https://www.36kr.com/feed")!)
        XCTAssertGreaterThanOrEqual(feed.items.count, 4)

        let first = try XCTUnwrap(feed.items.first)
        XCTAssertNotNil(first.publishedAt, "36氪日期格式应被解析")
        XCTAssertNotNil(first.contentHTML)
        XCTAssertFalse(HTMLText.plainText(first.contentHTML ?? "").isEmpty)
    }

    func testSSPaiFeed() throws {
        let data = try TestFixtures.data("sspai.xml")
        let feed = try FeedParser.parse(data: data, sourceURL: URL(string: "https://sspai.com/feed")!)
        XCTAssertGreaterThanOrEqual(feed.items.count, 3)
        XCTAssertNotNil(feed.items.first?.publishedAt)
    }

    func testAtomParsing() throws {
        let atom = """
        <?xml version="1.0" encoding="utf-8"?>
        <feed xmlns="http://www.w3.org/2005/Atom">
          <title>示例 Atom</title>
          <link rel="alternate" href="https://example.com/"/>
          <entry>
            <title>第一条 Atom 文章</title>
            <link rel="alternate" href="https://example.com/a1"/>
            <id>tag:example.com,2026:1</id>
            <updated>2026-11-26T10:00:00+08:00</updated>
            <summary>这是一段摘要</summary>
            <author><name>作者甲</name></author>
            <content type="html">&lt;p&gt;Atom 正文内容&lt;/p&gt;</content>
          </entry>
        </feed>
        """
        let feed = try FeedParser.parse(data: Data(atom.utf8), sourceURL: URL(string: "https://example.com/feed")!)
        XCTAssertEqual(feed.items.count, 1)
        let item = try XCTUnwrap(feed.items.first)
        XCTAssertEqual(item.title, "第一条 Atom 文章")
        XCTAssertEqual(item.link, "https://example.com/a1")
        XCTAssertEqual(item.author, "作者甲")
        XCTAssertNotNil(item.publishedAt)
        XCTAssertTrue(item.contentHTML?.contains("Atom 正文内容") ?? false)
    }

    func testMalformedXMLRepair() throws {
        let rss = """
        <?xml version="1.0"?>
        <rss version="2.0"><channel><title>修复测试</title>
          <item><title>A & B 测试标题</title><link>https://example.com/a</link>
          <description>这里有一个未转义的 & 符号</description>
          <pubDate>Thu, 26 Nov 2026 10:00:00 GMT</pubDate></item>
        </channel></rss>
        """
        let feed = try FeedParser.parse(data: Data(rss.utf8), sourceURL: URL(string: "https://example.com/rss")!)
        XCTAssertEqual(feed.items.count, 1)
        XCTAssertEqual(feed.items.first?.title, "A & B 测试标题")
    }

    func testPaywallDetection() throws {
        let rss = """
        <?xml version="1.0"?>
        <rss version="2.0"><channel><title>付费测试</title>
          <item><title>付费文章</title><link>https://example.com/paid</link>
          <description>摘要</description>
          <category domain="AccessClassName">PAID</category>
          <pubDate>Thu, 26 Nov 2026 10:00:00 GMT</pubDate></item>
        </channel></rss>
        """
        let feed = try FeedParser.parse(data: Data(rss.utf8), sourceURL: URL(string: "https://example.com/rss")!)
        XCTAssertEqual(feed.items.first?.paywall, .paid)
    }

    func testAdvertisementItemsAreFiltered() throws {
        let rss = """
        <?xml version="1.0"?>
        <rss version="2.0"><channel><title>广告过滤测试</title>
          <item><title>正常新闻标题</title><link>https://example.com/news/1</link>
          <description>正常摘要</description><pubDate>Thu, 26 Nov 2026 10:00:00 GMT</pubDate></item>
          <item><title>【广告】品牌合作推广内容</title><link>https://example.com/ad/promo</link>
          <description>广告内容</description><pubDate>Thu, 26 Nov 2026 10:01:00 GMT</pubDate></item>
          <item><title>品牌合作</title><link>https://example.com/story/2</link>
          <description>推广</description><pubDate>Thu, 26 Nov 2026 10:02:00 GMT</pubDate></item>
        </channel></rss>
        """
        let feed = try FeedParser.parse(data: Data(rss.utf8), sourceURL: URL(string: "https://example.com/rss")!)
        XCTAssertEqual(feed.items.count, 1)
        XCTAssertEqual(feed.items.first?.title, "正常新闻标题")
    }

    func testImageURLNormalization() throws {
        let rss = """
        <?xml version="1.0"?>
        <rss version="2.0"><channel><title>图片地址测试</title>
          <item><title>界面新闻测试文章</title><link>https://www.jiemian.com/article/1.html</link>
          <description>摘要</description>
          <enclosure url="https:https://img.jiemian.com/cover.jpg" type="image/jpeg"/>
          <pubDate>Thu, 26 Nov 2026 10:00:00 GMT</pubDate></item>
        </channel></rss>
        """
        let feed = try FeedParser.parse(data: Data(rss.utf8), sourceURL: URL(string: "https://a.jiemian.com/rss")!)
        XCTAssertEqual(feed.items.first?.imageURL, "https://img.jiemian.com/cover.jpg")
    }

    func testLooksLikeFeed() {
        XCTAssertTrue(FeedParser.looksLikeFeed(data: Data("<rss version=\"2.0\"><channel></channel></rss>".utf8), contentType: "text/xml"))
        XCTAssertTrue(FeedParser.looksLikeFeed(data: Data("<?xml version=\"1.0\"?><feed></feed>".utf8), contentType: "application/atom+xml"))
        XCTAssertFalse(FeedParser.looksLikeFeed(data: Data("<!DOCTYPE html><html><body>hello</body></html>".utf8), contentType: "text/html"))
    }
}

// MARK: - 微博热搜解析

final class WeiboHotParserTests: XCTestCase {
    func testParsesHotSearchAndFiltersAds() throws {
        let json = """
        {"ok":1,"data":{"hotgovs":[{"word":"官方发布重要通知","num":1000000}],"realtime":[
          {"word":"正常热搜话题","num":12345,"note":"话题备注","flag_desc":"社会"},
          {"word":"广告话题","num":999,"note":"推广","is_ad":1,"topic_ad":1},
          {"word":"【广告】品牌合作","num":888,"note":"广告"},
          {"word":"另一个话题","num":500,"topic_flag":1}
        ]}}
        """
        let source = NewsSource(
            id: UUID(),
            name: "微博热搜",
            homepage: "https://s.weibo.com/top/summary",
            kind: .weiboHot,
            categoryID: nil,
            language: "zh-Hans",
            maxItems: 60
        )
        let now = DateParsing.parse("2026-11-26 17:30:00 +0800")!
        let articles = WeiboHotParser.parse(data: Data(json.utf8), source: source, now: now)

        XCTAssertEqual(articles.count, 3)
        XCTAssertTrue(articles.allSatisfy { $0.sourceID == source.id })
        XCTAssertTrue(articles.allSatisfy { $0.link.contains("s.weibo.com/weibo?q=") })
        XCTAssertEqual(articles.first?.title, "官方发布重要通知")
        XCTAssertTrue(articles[1].summary.contains("热度"))
        XCTAssertFalse(articles.contains { $0.title.contains("广告") })
        XCTAssertTrue(articles.allSatisfy { $0.paywall == .free })
        XCTAssertEqual(articles.first?.publishedAt, now)
    }

    func testAdFilterDirectly() {
        XCTAssertTrue(AdFilter.isAdvertisement(title: "【广告】限时优惠", link: "https://example.com/a"))
        XCTAssertTrue(AdFilter.isAdvertisement(title: "正常标题", link: "https://example.com/ad/item"))
        XCTAssertTrue(AdFilter.isAdvertisement(title: "赞助内容：新品发布", link: "https://example.com/a"))
        XCTAssertFalse(AdFilter.isAdvertisement(title: "广告行业观察：市场正在变化", link: "https://example.com/news/1"))
        XCTAssertFalse(AdFilter.isAdvertisement(title: "普通新闻", link: "https://example.com/news/2"))
    }
}

// MARK: - 日期解析与展示

final class DateParsingTests: XCTestCase {
    func testRFC822() {
        let date = DateParsing.parse("Thu, 26 Nov 2026 06:34:52 GMT")
        XCTAssertNotNil(date)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let components = calendar.dateComponents([.year, .month, .day, .hour], from: try! XCTUnwrap(date))
        XCTAssertEqual(components.year, 2026)
        XCTAssertEqual(components.month, 11)
        XCTAssertEqual(components.day, 26)
        XCTAssertEqual(components.hour, 6)
    }

    func testISO8601() {
        let date = DateParsing.parse("2026-11-26T10:00:00+08:00")
        XCTAssertNotNil(date)
        XCTAssertEqual(date!.timeIntervalSince1970, DateParsing.parse("2026-11-26T02:00:00Z")!.timeIntervalSince1970, accuracy: 1)
    }

    func testChineseAndFeedFormats() {
        XCTAssertNotNil(DateParsing.parse("2026年11月26日 14:30"))
        XCTAssertNotNil(DateParsing.parse("2026-11-26 14:34:16  +0800"))
        XCTAssertNotNil(DateParsing.parse("2026/11/26 14:34"))
        XCTAssertNotNil(DateParsing.parse("11-26 14:26", now: DateParsing.parse("2026-11-26 15:00:00 +0800")!))
    }

    func testDateFromURL() throws {
        let caixin = DateParsing.dateFromURL("https://www.caixin.com/2026-11-26/102508891.html")
        XCTAssertNotNil(caixin)
        var calendar = Calendar.current
        calendar.timeZone = TimeZone(identifier: "Asia/Shanghai")!
        XCTAssertEqual(calendar.component(.year, from: caixin!), 2026)
        XCTAssertEqual(calendar.component(.month, from: caixin!), 11)
        XCTAssertEqual(calendar.component(.day, from: caixin!), 26)

        XCTAssertNotNil(DateParsing.dateFromURL("https://www.zaobao.com/news/china/story20261126-10059263"))
        XCTAssertNotNil(DateParsing.dateFromURL("https://news.qq.com/rain/a/20261126A0BIZU00"), "腾讯文章 ID 中的紧凑日期应被识别")
        let campusDate = DateParsing.dateFromURL("http://www.nc.gxnu.edu.cn/2025/1013/c6209a327443/page.htm")
        let campusComponents = Calendar.current.dateComponents([.year, .month, .day], from: try XCTUnwrap(campusDate))
        XCTAssertEqual(campusComponents.year, 2025, "高校站点 /年/月日/ 路径应识别发布日期")
        XCTAssertEqual(campusComponents.month, 10)
        XCTAssertEqual(campusComponents.day, 13)
        let cisaDate = DateParsing.parse("Wed, 25 Nov 26 12:00:00 +0000")
        XCTAssertNotNil(cisaDate)
        XCTAssertEqual(Calendar.current.component(.year, from: cisaDate!), 2026, "RFC822 两位年份应归一化为 2026")
        XCTAssertNil(DateParsing.dateFromURL("https://example.com/about"))
    }

    func testFindDateInText() {
        let now = DateParsing.parse("2026-11-26 15:00:00 +0800")!
        XCTAssertNotNil(DateParsing.findDate(in: "发布于 11-26 14:26", now: now))
        XCTAssertNotNil(DateParsing.findDate(in: "2026-11-20 09:30", now: now))
        XCTAssertNotNil(DateParsing.findDate(in: "3 小时前", now: now))
    }
}

// MARK: - 夹具卫生

final class FixtureHygieneTests: XCTestCase {
    func testFixturesAreSyntheticAndSanitized() throws {
        let files = try FileManager.default.contentsOfDirectory(
            at: TestFixtures.directory,
            includingPropertiesForKeys: nil
        ).filter { $0.lastPathComponent != "README.md" }
        XCTAssertGreaterThanOrEqual(files.count, 8)

        let emailPattern = try NSRegularExpression(pattern: #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            XCTAssertLessThan(text.utf8.count, 50_000, "\(file.lastPathComponent) 应保持最小化")
            XCTAssertNil(emailPattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                         "\(file.lastPathComponent) 不应包含第三方邮箱")
            for forbidden in ["apiKey", "token=", "mailto:", "set-cookie", "subscriber-only", "在早报应用继续阅读"] {
                if file.lastPathComponent == "zaobao-article.html" && forbidden == "在早报应用继续阅读" {
                    // 该噪声字符串仅用于验证正文提取会将其剔除，不得出现在提取结果中。
                    continue
                }
                XCTAssertFalse(text.contains(forbidden), "\(file.lastPathComponent) 不应包含 \(forbidden)")
            }
        }
    }
}

// MARK: - 公开身份策略

final class IdentityPolicyTests: XCTestCase {
    private var repoRoot: URL {
        TestFixtures.directory
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    func testPublicIdentityFilesContainNoPersonalEmail() throws {
        let files = [
            "README.md",
            "Package.swift",
            "Support/Info.plist",
            "SECURITY.md",
            "PRIVACY.md",
            "CODE_OF_CONDUCT.md",
            "Sources/Guanlan/Views/AboutView.swift",
            "docs/releases/v1.17.0.md"
        ]
        let emailPattern = try NSRegularExpression(pattern: #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#)
        for relative in files {
            let text = try String(contentsOf: repoRoot.appendingPathComponent(relative), encoding: .utf8)
            XCTAssertNil(
                emailPattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
                "\(relative) 不应包含公开个人邮箱"
            )
            XCTAssertFalse(text.contains("mailto:"), "\(relative) 不应包含 mailto 个人联系链接")
        }

        let readme = try String(contentsOf: repoRoot.appendingPathComponent("README.md"), encoding: .utf8)
        XCTAssertTrue(readme.contains("Allen"), "保留作者署名")
        XCTAssertTrue(readme.contains("https://github.com/allenli"), "GitHub 身份链接应存在")
        let security = try String(contentsOf: repoRoot.appendingPathComponent("SECURITY.md"), encoding: .utf8)
        XCTAssertTrue(security.contains("Private Vulnerability Reporting"), "安全问题使用 GitHub PVR")
    }
}

// MARK: - 网页解析

final class HTMLExtractionTests: XCTestCase {
    func testCaixinHomepageExtraction() throws {
        let html = try TestFixtures.text("caixin-home.html")
        let pageURL = URL(string: "https://www.caixin.com/")!
        let document = HTMLDocument(html: html, baseURL: pageURL)
        XCTAssertTrue(document.title?.contains("财新") ?? false)
        XCTAssertGreaterThan(document.feedLinks().count, 0)
        XCTAssertGreaterThan(document.allElements.count, 80)

        let items = HTMLListExtractor.extract(document: document, pageURL: pageURL)
        XCTAssertGreaterThanOrEqual(items.count, 20)
        XCTAssertTrue(items.allSatisfy { URLTool.isHTTP($0.url) })
        XCTAssertTrue(items.allSatisfy { $0.title.count >= 6 })

        let uniqueURLs = Set(items.map { URLTool.dedupeKey($0.url) })
        XCTAssertEqual(uniqueURLs.count, items.count, "列表 URL 不应重复")

        let withDates = items.filter { $0.publishedAt != nil }
        XCTAssertGreaterThanOrEqual(withDates.count, items.count / 2, "财新列表应能解析出大部分日期")
    }

    func testZaobaoHomepageExtraction() throws {
        let html = try TestFixtures.text("zaobao-home.html")
        let pageURL = URL(string: "https://www.zaobao.com/")!
        let document = HTMLDocument(html: html, baseURL: pageURL)

        let items = HTMLListExtractor.extract(document: document, pageURL: pageURL)
        XCTAssertGreaterThanOrEqual(items.count, 20)

        let storyItems = items.filter { $0.url.contains("story") }
        XCTAssertGreaterThanOrEqual(storyItems.count, items.count / 2)
        XCTAssertGreaterThanOrEqual(items.filter { $0.imageURL != nil }.count, 5)
        XCTAssertGreaterThanOrEqual(items.compactMap(\.publishedAt).count, items.count / 2)
    }

    func testArticleTitleDatesAreNotUsedAsPublishDates() throws {
        let html = """
        <html><body>
          <article><a href="https://example.com/2026-11-26/news-a.html">某游戏定档2027年5月28日 全球同步</a><span>11-26 14:26</span></article>
          <article><a href="https://example.com/2026-12-01/news-b.html">财新闻｜条例公布 自2027年1月1日起施行</a></article>
          <article><a href="https://example.com/2026-11-25/news-c.html">普通新闻标题 C</a><span>11-25 10:00</span></article>
          <article><a href="https://example.com/2026-11-24/news-d.html">普通新闻标题 D</a></article>
          <article><a href="https://example.com/2019-04-26/news-old.html">历史旧闻标题（2019）</a></article>
        </body></html>
        """
        let pageURL = URL(string: "https://example.com/")!
        let document = HTMLDocument(html: html, baseURL: pageURL)
        let items = HTMLListExtractor.extract(document: document, pageURL: pageURL)
        let now = Date()

        XCTAssertFalse(items.contains { ($0.publishedAt ?? .distantPast).timeIntervalSince(now) > 7_200 },
                       "标题中的未来日期不应成为发布时间")

        let game = try XCTUnwrap(items.first { $0.title.contains("定档") })
        let gameDate = try XCTUnwrap(game.publishedAt)
        let gameComponents = Calendar.current.dateComponents([.year, .month, .day], from: gameDate)
        XCTAssertEqual(gameComponents.year, 2026)
        XCTAssertEqual(gameComponents.month, 11)
        XCTAssertEqual(gameComponents.day, 26)

        let caixin = try XCTUnwrap(items.first { $0.title.contains("跨境") || $0.title.contains("条例") })
        let caixinDate = try XCTUnwrap(caixin.publishedAt)
        let caixinComponents = Calendar.current.dateComponents([.year, .month, .day], from: caixinDate)
        XCTAssertEqual(caixinComponents.year, 2026)
        XCTAssertEqual(caixinComponents.month, 12)
        XCTAssertEqual(caixinComponents.day, 1, "无元信息时应回退到 URL 中的日期")

        let old = try XCTUnwrap(items.first { $0.title.contains("历史旧闻") })
        let oldComponents = Calendar.current.dateComponents([.year, .month, .day], from: try XCTUnwrap(old.publishedAt))
        XCTAssertEqual(oldComponents.year, 2019, "旧文章的 URL 日期不应被丢弃")
        XCTAssertEqual(oldComponents.month, 4)
        XCTAssertEqual(oldComponents.day, 26)
    }

    func testCaixinArticleExtraction() throws {
        let html = try TestFixtures.text("caixin-article.html")
        let body = try XCTUnwrap(ArticleBodyExtractor.extract(html: html, pageURL: URL(string: "https://www.caixin.com/2026-11-26/102508891.html")!))

        XCTAssertTrue(body.title?.contains("合成") ?? false)
        XCTAssertGreaterThan(body.textLength, 200)
        XCTAssertGreaterThan(body.textLength, 250)
        XCTAssertNotNil(body.paywallHint, "财新文章页应识别出付费墙")
        XCTAssertTrue(body.contentHTML.contains("<p>"))
        XCTAssertFalse(body.contentHTML.contains("<script"))
        XCTAssertLessThan(body.textLength, 5000, "不应把整页推荐内容当作正文")
        XCTAssertNotNil(body.imageURL, "文章页首发图片应被提取")
        XCTAssertTrue(body.contentHTML.contains("<img"), "阅读模式正文应包含原页面图片")
        XCTAssertTrue(body.contentHTML.contains("reader-figure"), "图片应带有图注容器")
        XCTAssertTrue(body.contentHTML.contains("referrerpolicy=\"origin\""), "图片应携带来源站 Referer，兼容防盗链图床")
    }

    func testZaobaoArticleExtraction() throws {
        let html = try TestFixtures.text("zaobao-article.html")
        let body = try XCTUnwrap(ArticleBodyExtractor.extract(html: html, pageURL: URL(string: "https://www.zaobao.com/news/china/story20261126-10059263")!))

        XCTAssertTrue(body.title?.contains("合成") ?? false)
        XCTAssertGreaterThan(body.textLength, 500)
        XCTAssertFalse(body.contentHTML.contains("<script"))
        XCTAssertFalse(HTMLText.plainText(body.contentHTML).contains("展开全文"))
        XCTAssertFalse(HTMLText.plainText(body.contentHTML).contains("在早报应用继续阅读"))
    }

    func testReaderBuilderHeroImage() {
        let article = Article.sample(
            sourceID: UUID(),
            title: "测试文章标题",
            link: "https://example.com/a",
            summary: "测试摘要正文"
        )
        let settings = ReaderSettings()
        let withHero = ReaderHTMLBuilder.document(
            contentHTML: "<p>这是一段没有图片的正文内容。</p>",
            article: article,
            source: nil,
            settings: settings,
            heroImage: "https://example.com/hero.jpg"
        )
        XCTAssertTrue(withHero.contains("class=\"reader-hero\""))
        XCTAssertTrue(withHero.contains("https://example.com/hero.jpg"))

        let inlineImage = ReaderHTMLBuilder.document(
            contentHTML: "<p><img src=\"https://example.com/inline.jpg\">正文</p>",
            article: article,
            source: nil,
            settings: settings,
            heroImage: "https://example.com/hero.jpg"
        )
        XCTAssertFalse(inlineImage.contains("class=\"reader-hero\""), "正文已有图片时不应重复添加主图")

        let summary = ReaderHTMLBuilder.summaryDocument(
            summary: "只有 RSS 摘要的情况。",
            article: article,
            source: nil,
            settings: settings,
            heroImage: "https://example.com/hero.jpg"
        )
        XCTAssertTrue(summary.contains("class=\"reader-hero\""))
    }

    func testVideoExtractionAndMuteParams() throws {
        let html = """
        <html><body><article>
        <h2>Video report</h2>
        <p>This is a sufficiently long article paragraph used to select the article body for extraction. It contains more than eighty characters so the extractor accepts it.</p>
        <p>Another substantial paragraph makes the article body clear and gives the extractor enough content to choose the correct article container rather than navigation or sidebar blocks.</p>
        <p>A third paragraph is included for the same reason, making the example resemble a real news story with body text surrounding an embedded video player.</p>
        <video src="https://cdn.example.com/report.mp4" poster="https://cdn.example.com/poster.jpg"></video>
        <iframe src="https://www.youtube.com/embed/abc123?autoplay=1"></iframe>
        </article></body></html>
        """
        let body = try XCTUnwrap(ArticleBodyExtractor.extract(
            html: html,
            pageURL: URL(string: "https://example.com/story")!
        ))
        let videoHTML = try XCTUnwrap(body.videoHTML)
        XCTAssertTrue(videoHTML.contains("<video"))
        XCTAssertTrue(videoHTML.contains("muted"))
        XCTAssertTrue(videoHTML.contains("poster="))
        XCTAssertTrue(videoHTML.contains("youtube.com/embed/abc123"))
        XCTAssertTrue(videoHTML.contains("mute=1"))
        XCTAssertFalse(videoHTML.contains("autoplay=1"))
    }

    func testHTMLSanitizer() {
        let html = """
        <div><script>alert(1)</script><iframe src="https://evil.example"></iframe>
        <p onclick="steal()">正文 <a href="javascript:alert(2)">恶意链接</a>
        <a href="/story/1">相对链接</a></p></div>
        """
        let sanitized = HTMLText.sanitize(html, baseURL: URL(string: "https://example.com/news/")!)
        XCTAssertFalse(sanitized.lowercased().contains("<script"))
        XCTAssertFalse(sanitized.lowercased().contains("<iframe"))
        XCTAssertFalse(sanitized.lowercased().contains("onclick"))
        XCTAssertFalse(sanitized.lowercased().contains("javascript:"))
        XCTAssertTrue(sanitized.contains("https://example.com/story/1"))
    }

    func testHTMLTextTools() {
        XCTAssertEqual(HTMLText.plainText("<p>你好&nbsp;世界</p>"), "你好 世界")
        XCTAssertEqual(HTMLText.plainText("A &amp; B &lt; C"), "A & B < C")
        XCTAssertEqual(HTMLText.escape("<b>"), "&lt;b&gt;")
        XCTAssertEqual(URLTool.dedupeKey("https://a.com/x?utm_source=z&id=1#frag"), "https://a.com/x?id=1")
    }
}

// MARK: - 筛选与排序

final class ArticleQueryTests: XCTestCase {
    private let categoryID = UUID()
    private let sourceA = UUID()
    private let sourceB = UUID()

    private var sources: [NewsSource] {
        [
            NewsSource(id: sourceA, name: "财新网", homepage: "https://www.caixin.com", categoryID: categoryID),
            NewsSource(id: sourceB, name: "cnBeta", homepage: "https://www.cnbeta.com.tw", categoryID: nil)
        ]
    }

    private var articles: [Article] {
        let now = Date()
        return [
            Article.sample(id: "1", sourceID: sourceA, title: "财新深度报道", summary: "宏观经济", publishedAt: now, paywall: .paid),
            Article.sample(id: "2", sourceID: sourceB, title: "苹果发布新品", summary: "科技新闻", publishedAt: now.addingTimeInterval(-3600), isRead: true),
            Article.sample(id: "3", sourceID: sourceB, title: "开源项目更新", summary: "开发工具", publishedAt: now.addingTimeInterval(-7200), isFavorite: true)
        ]
    }

    func testUnreadFilter() {
        let result = ArticleQuery.filter(
            articles: articles,
            selection: .smart(.unread),
            searchText: "",
            sort: .newest,
            includePaywalled: true,
            sources: sources
        )
        XCTAssertEqual(result.map(\.id), ["1", "3"])
    }

    func testCategoryFilter() {
        let categories = [NewsCategory(id: categoryID, name: "财经")]
        let result = ArticleQuery.filter(
            articles: articles,
            selection: .category(categoryID),
            searchText: "",
            sort: .newest,
            includePaywalled: true,
            sources: sources
        )
        XCTAssertEqual(result.map(\.id), ["1"])
        XCTAssertEqual(ArticleQuery.filter(articles: articles, selection: .category(categoryID), searchText: "", sort: .newest, includePaywalled: true, sources: sources).count, 1)
        _ = categories
    }

    func testPaywallFilter() {
        let result = ArticleQuery.filter(
            articles: articles,
            selection: .smart(.all),
            searchText: "",
            sort: .newest,
            includePaywalled: false,
            sources: sources
        )
        XCTAssertEqual(result.map(\.id), ["2", "3"])
    }

    func testSearchAcrossTitleAndSource() {
        let byTitle = ArticleQuery.filter(articles: articles, selection: .smart(.all), searchText: "苹果", sort: .newest, includePaywalled: true, sources: sources)
        XCTAssertEqual(byTitle.map(\.id), ["2"])

        let bySource = ArticleQuery.filter(articles: articles, selection: .smart(.all), searchText: "财新", sort: .newest, includePaywalled: true, sources: sources)
        XCTAssertEqual(bySource.map(\.id), ["1"])

        let noResult = ArticleQuery.filter(articles: articles, selection: .smart(.all), searchText: "不存在的关键词", sort: .newest, includePaywalled: true, sources: sources)
        XCTAssertTrue(noResult.isEmpty)
    }

    func testUnreadCount() {
        let count = ArticleQuery.unreadCount(
            articles: articles,
            selection: .smart(.all),
            includePaywalled: true,
            sources: sources
        )
        XCTAssertEqual(count, 2)
    }

    func testSorting() {
        let sorted = ArticleQuery.filter(articles: articles, selection: .smart(.all), searchText: "", sort: .newest, includePaywalled: true, sources: sources)
        XCTAssertEqual(sorted.map(\.id), ["1", "2", "3"])

        let oldest = ArticleQuery.filter(articles: articles, selection: .smart(.all), searchText: "", sort: .oldest, includePaywalled: true, sources: sources)
        XCTAssertEqual(oldest.map(\.id), ["3", "2", "1"])
    }
}
