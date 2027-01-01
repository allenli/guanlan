import XCTest
@testable import Guanlan

private enum MockProxyCredentialStore: ProxyCredentialStoring {
    static var stored: String?
    static var saveCount = 0
    static var deleteCount = 0

    static func reset() {
        stored = nil
        saveCount = 0
        deleteCount = 0
    }

    static func loadPassword() -> String? { stored }

    static func savePassword(_ password: String) throws {
        stored = password
        saveCount += 1
    }

    static func deletePassword() throws {
        stored = nil
        deleteCount += 1
    }
}

@MainActor
final class LibraryStoreTests: XCTestCase {
    private var temporaryDirectory: URL!
    private var fileURL: URL!

    override func setUp() {
        super.setUp()
        temporaryDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("guanlan-tests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: temporaryDirectory, withIntermediateDirectories: true)
        fileURL = temporaryDirectory.appendingPathComponent("library.json")
        MockProxyCredentialStore.reset()
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: temporaryDirectory)
        super.tearDown()
    }

    func testSeeding() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        XCTAssertEqual(store.sources.count, 31)
        XCTAssertEqual(store.categories.count, 5)
        XCTAssertNotNil(store.source(for: Article.sample(sourceID: SeedData.SourceID.cnbeta)))
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
        let names = store.orderedSources.map(\.name)
        if let en = names.firstIndex(of: "Wikipedia · Featured"),
           let zh = names.firstIndex(of: "维基百科 · 精选") {
            XCTAssertLessThan(en, zh, "英文维基百科应排在中文维基百科之前")
        } else {
            XCTFail("缺少维基百科源")
        }
    }

    func testMergePreservesReadAndFavorite() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        let sourceID = SeedData.SourceID.cnbeta
        let first = Article.sample(id: "a1", sourceID: sourceID, title: "文章一", link: "https://example.com/1")
        let second = Article.sample(id: "a2", sourceID: sourceID, title: "文章二", link: "https://example.com/2")

        let inserted = store.merge([first, second], sourceID: sourceID, maxPerSource: 100)
        XCTAssertEqual(inserted, 2)
        XCTAssertEqual(store.articles.count, 2)

        store.setRead(true, articleID: "a1")
        store.setFavorite(true, articleID: "a2")

        // 重新抓取同一批文章，阅读状态必须保留。
        let insertedAgain = store.merge([first, second], sourceID: sourceID, maxPerSource: 100)
        XCTAssertEqual(insertedAgain, 0)
        XCTAssertEqual(store.articles.count, 2)
        XCTAssertTrue(store.article(id: "a1")?.isRead ?? false)
        XCTAssertTrue(store.article(id: "a2")?.isFavorite ?? false)
    }

    func testMergeDeduplicatesByLink() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        let sourceID = SeedData.SourceID.caixin
        let first = Article.sample(id: "id-a", sourceID: sourceID, title: "同一篇文章", link: "https://example.com/story/1?utm_source=x")
        let second = Article.sample(id: "id-b", sourceID: sourceID, title: "同一篇文章（重复）", link: "https://example.com/story/1")
        store.merge([first], sourceID: sourceID, maxPerSource: 100)
        let inserted = store.merge([second], sourceID: sourceID, maxPerSource: 100)
        XCTAssertEqual(inserted, 0)
        XCTAssertEqual(store.articles.count, 1)
    }

    func testMergeRepairsImplausibleFutureDate() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        let sourceID = SeedData.SourceID.caixin
        let now = Date()
        let future = now.addingTimeInterval(365 * 86_400)
        let link = "https://www.caixin.com/2026-12-01/102510273.html"
        let article = Article.sample(
            id: "bad-date",
            sourceID: sourceID,
            title: "财新闻｜条例公布 自2027年1月1日起施行",
            link: link,
            publishedAt: future
        )

        store.merge([article], sourceID: sourceID, maxPerSource: 100)
        let stored = store.article(id: "bad-date")
        let corrected = stored?.publishedAt
        XCTAssertNotEqual(corrected, future)
        let components = Calendar.current.dateComponents([.year, .month, .day], from: corrected ?? now)
        XCTAssertEqual(components.year, 2026)
        XCTAssertEqual(components.month, 12)
        XCTAssertEqual(components.day, 1)
        XCTAssertLessThanOrEqual(corrected?.timeIntervalSince(now) ?? 0, 0)
    }

    func testFutureDateWithoutURLDateFallsBackToFetchTime() {
        let now = Date()
        let future = now.addingTimeInterval(365 * 86_400)
        XCTAssertNil(
            LibraryStore.normalizedPublishedDate(
                publishedAt: future,
                link: "https://www.cnbeta.com.tw/articles/game/1590362.htm",
                now: now
            ),
            "没有 URL 日期时清空 publishedAt，让排序回退到 fetchedAt"
        )
    }

    func testUndatedArticleGetsDateFromURLDuringRepair() {
        let now = Date()
        let repaired = LibraryStore.repairedArticleDate(
            publishedAt: nil,
            link: "http://www.caixin.com/2019-04-26/101409065.html",
            now: now
        )
        let components = Calendar.current.dateComponents([.year, .month, .day], from: try! XCTUnwrap(repaired))
        XCTAssertEqual(components.year, 2019)
        XCTAssertEqual(components.month, 4)
        XCTAssertEqual(components.day, 26)
    }

    func testPerSourceCap() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        let sourceID = SeedData.SourceID.cnbeta
        var articles: [Article] = []
        for index in 0..<10 {
            articles.append(Article.sample(
                id: "cap-\(index)",
                sourceID: sourceID,
                title: "文章 \(index)",
                link: "https://example.com/cap/\(index)",
                publishedAt: Date().addingTimeInterval(Double(index) * 60)
            ))
        }
        store.merge(articles, sourceID: sourceID, maxPerSource: 5)
        XCTAssertEqual(store.articles.filter { $0.sourceID == sourceID }.count, 5)
        // 保留的应是最新的 5 篇
        let titles = Set(store.articles.map(\.title))
        XCTAssertTrue(titles.contains("文章 9"))
        XCTAssertFalse(titles.contains("文章 0"))
    }

    func testCategoryDeletionKeepsSources() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        let category = store.addCategory(name: "测试分类", symbol: "folder", accentHex: "#123456")
        var source = store.orderedSources[0]
        source.categoryID = category.id
        store.updateSource(source)

        store.deleteCategory(id: category.id)
        XCTAssertNil(store.category(id: category.id))
        XCTAssertNil(store.source(id: source.id)?.categoryID)
        XCTAssertEqual(store.sources.count, 31)
    }

    func testSourceDeletionRemovesArticles() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        let source = store.orderedSources[0]
        store.merge([Article.sample(id: "del-1", sourceID: source.id)], sourceID: source.id, maxPerSource: 100)
        XCTAssertEqual(store.articles.count, 1)
        store.deleteSource(id: source.id)
        XCTAssertEqual(store.sources.count, 30)
        XCTAssertTrue(store.articles.isEmpty)
    }

    func testPersistenceRoundTrip() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        let sourceID = SeedData.SourceID.zaobao
        store.merge([
            Article.sample(id: "p1", sourceID: sourceID, title: "持久化文章", link: "https://example.com/p1")
        ], sourceID: sourceID, maxPerSource: 100)
        store.setRead(true, articleID: "p1")
        store.setFavorite(true, articleID: "p1")
        store.addCategory(name: "自定义分类", symbol: "star", accentHex: "#FF0000")
        store.settings.reader.fontSize = 21
        store.flush()

        let reloaded = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        XCTAssertEqual(reloaded.articles.count, 1)
        XCTAssertEqual(reloaded.article(id: "p1")?.title, "持久化文章")
        XCTAssertTrue(reloaded.article(id: "p1")?.isRead ?? false)
        XCTAssertTrue(reloaded.article(id: "p1")?.isFavorite ?? false)
        XCTAssertEqual(reloaded.settings.reader.fontSize, 21)
        XCTAssertTrue(reloaded.categories.contains { $0.name == "自定义分类" })
    }

    func testPruneKeepsFavorites() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        let sourceID = SeedData.SourceID.cnbeta
        let oldDate = Date().addingTimeInterval(-200 * 86_400)
        store.merge([
            Article.sample(id: "old-read", sourceID: sourceID, title: "旧文章", link: "https://example.com/old1", publishedAt: oldDate, isRead: true),
            Article.sample(id: "old-favorite", sourceID: sourceID, title: "旧收藏", link: "https://example.com/old2", publishedAt: oldDate)
        ], sourceID: sourceID, maxPerSource: 100)
        store.setFavorite(true, articleID: "old-favorite")
        store.prune(retentionDays: 90)
        XCTAssertNil(store.article(id: "old-read"))
        XCTAssertNotNil(store.article(id: "old-favorite"))
    }

    func testRestoreBuiltIns() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        let source = store.orderedSources[0]
        store.deleteSource(id: source.id)
        XCTAssertEqual(store.sources.count, 30)
        let restored = store.restoreBuiltInSources()
        XCTAssertEqual(restored, 1)
        XCTAssertEqual(store.sources.count, 31)
    }

    func testCatalogMigrationAddsKeptNewBuiltIns() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        let addedIDs = Set(SeedData.catalogAddedSources().map(\.id))
        for source in store.sources where addedIDs.contains(source.id) {
            store.deleteSource(id: source.id)
        }
        XCTAssertEqual(store.sources.count, 7)

        store.settings.seedCatalogVersion = 1
        store.flush()

        let reloaded = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        XCTAssertEqual(reloaded.sources.count, 31)
        XCTAssertEqual(reloaded.settings.seedCatalogVersion, AppCatalog.seedVersion)
        XCTAssertEqual(Set(reloaded.sources.map(\.id)).intersection(addedIDs).count, 24)
        XCTAssertNotNil(reloaded.category(id: SeedData.CategoryID.security))
        XCTAssertEqual(reloaded.sources.filter { $0.categoryID == SeedData.CategoryID.security }.count, 15)
        XCTAssertFalse(reloaded.sources.contains { $0.name == "腾讯新闻" })
        XCTAssertFalse(reloaded.sources.contains { $0.name == "微博热搜" })
    }

    func testCatalogMigrationSyncsBuiltInFeedURL() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        var ieee = store.sources.first { $0.name == "IEEE Spectrum" }!
        ieee.feedURL = "https://spectrum.ieee.org/feeds/feed.rss"
        store.updateSource(ieee)
        store.settings.seedCatalogVersion = 3
        store.flush()

        let reloaded = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        let synced = reloaded.sources.first { $0.name == "IEEE Spectrum" }
        XCTAssertEqual(synced?.feedURL, "https://spectrum.ieee.org/customfeeds/feed/all-topics/rss")
    }

    func testCatalogMigrationRemovesRetiredBuiltIns() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        let retiredID = SeedData.retiredSourceIDs[0]
        let retired = NewsSource(
            id: retiredID,
            name: "腾讯新闻",
            homepage: "https://www.qq.com/",
            kind: .html,
            categoryID: SeedData.CategoryID.tech,
            language: "zh-Hans",
            isBuiltIn: true,
            maxItems: 60
        )
        store.addSource(retired)
        store.merge([
            Article.sample(id: "retired-1", sourceID: retiredID, title: "旧默认源文章", link: "https://example.com/retired")
        ], sourceID: retiredID, maxPerSource: 100)
        XCTAssertEqual(store.sources.count, 32)
        XCTAssertEqual(store.articles.count, 1)

        store.settings.seedCatalogVersion = 2
        store.flush()

        let reloaded = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        XCTAssertEqual(reloaded.sources.count, 31)
        XCTAssertEqual(reloaded.articles.count, 0)
        XCTAssertNil(reloaded.source(id: retiredID))
        XCTAssertEqual(reloaded.settings.seedCatalogVersion, AppCatalog.seedVersion)
    }

    func testCnbetaUsesDirectSiteBeforeFallback() {
        let source = SeedData.sources().first { $0.id == SeedData.SourceID.cnbeta }!
        XCTAssertEqual(source.kind, .hybrid)
        XCTAssertEqual(source.candidateEndpoints.first, "https://www.cnbeta.com.tw/")
        XCTAssertTrue(source.candidateEndpoints.contains { $0.contains("rss.cnbeta.com.tw") })
        XCTAssertTrue(source.candidateEndpoints.contains { $0.contains("msn.cn") })
    }

    func testNetworkSettingsNeverEncodesProxyPassword() throws {
        var settings = NetworkSettings()
        settings.proxyMode = .manual
        settings.proxyUsername = "tester"
        settings.proxyPassword = "legacy-secret-value"
        let encoded = try JSONEncoder().encode(settings)
        let json = String(decoding: encoded, as: UTF8.self)
        XCTAssertFalse(json.contains("legacy-secret-value"), "代理密码不得写入 JSON")
        XCTAssertFalse(json.contains("proxyPassword"), "JSON 不应包含 proxyPassword 字段")
        XCTAssertTrue(json.contains("tester"), "非敏感代理设置仍可持久化")

        // 旧资料库仍可解码 legacy 密码，供启动时迁移到钥匙串。
        let legacy = #"{"proxyMode":"manual","proxyUsername":"tester","proxyPassword":"legacy-secret-value"}"#
        let decoded = try JSONDecoder().decode(NetworkSettings.self, from: Data(legacy.utf8))
        XCTAssertEqual(decoded.proxyPassword, "legacy-secret-value")
    }

    func testLegacyProxyPasswordMigratesToKeychainAndIsRemovedFromJSON() throws {
        // 先创建一份正常资料库文件。
        let initial = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        initial.flush()
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))

        // 模拟旧版本资料库：在 network 对象中注入明文密码。
        var json = try String(contentsOf: fileURL, encoding: .utf8)
        XCTAssertTrue(json.contains("\"network\":{"))
        json = json.replacingOccurrences(of: "\"network\":{", with: "\"network\":{\"proxyPassword\":\"legacy-secret-value\",")
        try Data(json.utf8).write(to: fileURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o644], ofItemAtPath: fileURL.path)

        MockProxyCredentialStore.reset()
        let migrated = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        XCTAssertEqual(MockProxyCredentialStore.stored, "legacy-secret-value")
        XCTAssertEqual(migrated.settings.network.proxyPassword, "legacy-secret-value")

        let rewritten = try String(contentsOf: fileURL, encoding: .utf8)
        XCTAssertFalse(rewritten.contains("legacy-secret-value"), "迁移后资料库不得保留明文代理密码")
        let attrs = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.intValue, 0o600, "资料库权限应为 0600")
    }

    func testProxyPasswordChangesSyncToKeychain() {
        let store = LibraryStore(fileURL: fileURL, seedIfEmpty: true, credentialStore: MockProxyCredentialStore.self)
        store.settings.network.proxyPassword = "new-secret-value"
        XCTAssertEqual(MockProxyCredentialStore.stored, "new-secret-value")
        store.flush()
        let json = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
        XCTAssertFalse(json.contains("new-secret-value"))

        store.settings.network.proxyPassword = ""
        XCTAssertNil(MockProxyCredentialStore.stored)
        XCTAssertGreaterThanOrEqual(MockProxyCredentialStore.deleteCount, 1)
    }
}
