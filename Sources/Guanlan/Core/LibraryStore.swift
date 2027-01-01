import Foundation

/// 本地资料库：负责源、分类、文章与设置的持久化，以及所有阅读状态变更。
/// 所有写操作都在主线程执行，写盘采用防抖 + 原子写入。
@MainActor
final class LibraryStore: ObservableObject {
    @Published private(set) var categories: [NewsCategory]
    @Published private(set) var sources: [NewsSource]
    @Published private(set) var articles: [Article]
    @Published var settings: AppSettings {
        didSet {
            scheduleSave()
            persistProxyCredentialChange()
        }
    }
    @Published private(set) var lastRefresh: Date?
    @Published private(set) var persistenceError: String?

    let fileURL: URL
    private let credentialStore: any ProxyCredentialStoring.Type
    private var saveTask: Task<Void, Never>?

    // MARK: - 初始化

    init(
        fileURL: URL? = nil,
        seedIfEmpty: Bool = true,
        credentialStore: any ProxyCredentialStoring.Type = ProxyCredentialStore.self
    ) {
        let url = fileURL ?? AppPaths.libraryFile
        self.fileURL = url
        self.credentialStore = credentialStore

        let loaded = Self.loadSnapshot(from: url)
        if let snapshot = loaded.snapshot {
            self.categories = snapshot.categories
            self.sources = snapshot.sources
            self.articles = snapshot.articles
            self.settings = snapshot.settings
            self.lastRefresh = snapshot.lastRefresh
        } else {
            self.categories = SeedData.categories
            self.sources = SeedData.sources()
            self.articles = []
            self.settings = AppSettings()
            self.lastRefresh = nil
        }

        if seedIfEmpty {
            if categories.isEmpty { categories = SeedData.categories }
            if sources.isEmpty { sources = SeedData.sources() }
        }

        if loaded.error != nil {
            self.persistenceError = "资料库文件读取失败，已使用内置数据。"
        }

        applyCatalogMigrationIfNeeded()
        repairImplausibleArticleDates()
        migrateProxyCredentialsIfNeeded()
        secureLibraryPermissions()

        if !FileManager.default.fileExists(atPath: url.path) {
            saveNow()
        }
    }

    // MARK: - 代理凭据与本地权限

    /// 旧版本把代理密码明文写在 library.json；升级时迁移到钥匙串并立即重写资料库。
    private func migrateProxyCredentialsIfNeeded() {
        let legacyPassword = settings.network.proxyPassword
        var migratedLegacy = false
        if !legacyPassword.isEmpty {
            do {
                try credentialStore.savePassword(legacyPassword)
                migratedLegacy = true
            } catch {
                persistenceError = "旧代理密码迁移到 macOS 钥匙串失败：\(error.localizedDescription)。请重新输入代理密码。"
            }
        }

        if migratedLegacy {
            // 立即重写资料库，确保旧 JSON 中的明文密码很快被清除。
            saveNow()
        }
        if let stored = credentialStore.loadPassword(), !stored.isEmpty {
            if settings.network.proxyPassword != stored {
                settings.network.proxyPassword = stored
            }
        } else if migratedLegacy {
            // 写入成功但立即回读失败时，保留内存中的值供本次运行使用；下次保存仍不会写入 JSON。
            persistenceError = "代理密码已写入钥匙串但回读失败，请检查钥匙串访问权限。"
        }
    }

    /// 设置变化时同步代理密码到钥匙串；密码为空则删除凭据。
    private func persistProxyCredentialChange() {
        let desired = settings.network.proxyPassword
        let stored = credentialStore.loadPassword() ?? ""
        guard desired != stored else { return }
        do {
            if desired.isEmpty {
                try credentialStore.deletePassword()
            } else {
                try credentialStore.savePassword(desired)
            }
        } catch {
            persistenceError = "代理密码写入 macOS 钥匙串失败：\(error.localizedDescription)"
        }
    }

    private func secureLibraryPermissions() {
        let directory = fileURL.deletingLastPathComponent()
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: fileURL.path)
        }
    }

    /// 升级时清理已移出默认列表的内置源，并补入新版本保留的内置源。
    private func applyCatalogMigrationIfNeeded() {
        guard settings.seedCatalogVersion < AppCatalog.seedVersion else { return }

        let retiredIDs = Set(SeedData.retiredSourceIDs)
        let removedSourceIDs = Set(sources.filter { $0.isBuiltIn && retiredIDs.contains($0.id) }.map(\.id))
        if !removedSourceIDs.isEmpty {
            sources.removeAll { removedSourceIDs.contains($0.id) }
            articles.removeAll { removedSourceIDs.contains($0.sourceID) }
        }

        // v1.16 在中文维基百科之前插入英文维基百科：旧资料库先为它让出一个排序位。
        if !sources.contains(where: { $0.id == SeedData.SourceID.wikipediaEnglish }),
           let chineseWikipedia = sources.first(where: { $0.id == SeedData.SourceID.wikipedia }),
           chineseWikipedia.sortOrder <= 6 {
            for index in sources.indices where sources[index].sortOrder >= 6 {
                sources[index].sortOrder += 1
            }
        }

        // v1.16.1 英文维基百科源名改为英文显示。
        if let index = sources.firstIndex(where: { $0.id == SeedData.SourceID.wikipediaEnglish }),
           let definition = SeedData.catalogAddedSources().first(where: { $0.id == SeedData.SourceID.wikipediaEnglish }) {
            sources[index].name = definition.name
        }

        let missing = SeedData.missingCatalogAddedSources(existing: sources)
        if !missing.isEmpty {
            sources.append(contentsOf: missing)
        }

        let retiredCategoryID = SeedData.CategoryID.retiredComprehensive
        if !sources.contains(where: { $0.categoryID == retiredCategoryID }) {
            categories.removeAll { $0.id == retiredCategoryID }
        }

        // v1.5 新增「安全」分类；旧资料库只补这一个分类，不恢复用户已删除的其他分类。
        if !categories.contains(where: { $0.id == SeedData.CategoryID.security }),
           let security = SeedData.categories.first(where: { $0.id == SeedData.CategoryID.security }) {
            categories.append(security)
        }

        syncBuiltInDefinitions()

        settings.seedCatalogVersion = AppCatalog.seedVersion
        scheduleSave()
    }

    // MARK: - 读取

    var orderedCategories: [NewsCategory] {
        categories.sorted { lhs, rhs in
            if lhs.sortOrder == rhs.sortOrder { return lhs.name < rhs.name }
            return lhs.sortOrder < rhs.sortOrder
        }
    }

    var orderedSources: [NewsSource] {
        sources.sorted { lhs, rhs in
            if lhs.sortOrder == rhs.sortOrder { return lhs.name < rhs.name }
            return lhs.sortOrder < rhs.sortOrder
        }
    }

    var enabledSources: [NewsSource] {
        orderedSources.filter(\.isEnabled)
    }

    func source(id: UUID?) -> NewsSource? {
        guard let id else { return nil }
        return sources.first { $0.id == id }
    }

    func category(id: UUID?) -> NewsCategory? {
        guard let id else { return nil }
        return categories.first { $0.id == id }
    }

    func category(for source: NewsSource) -> NewsCategory? {
        category(id: source.categoryID)
    }

    func source(for article: Article) -> NewsSource? {
        source(id: article.sourceID)
    }

    func sources(in categoryID: UUID) -> [NewsSource] {
        orderedSources.filter { $0.categoryID == categoryID }
    }

    func article(id: String?) -> Article? {
        guard let id else { return nil }
        return articles.first { $0.id == id }
    }

    func index(ofArticle id: String) -> Int? {
        articles.firstIndex { $0.id == id }
    }

    // MARK: - 分类维护

    @discardableResult
    func addCategory(name: String, symbol: String, accentHex: String) -> NewsCategory {
        let order = (categories.map(\.sortOrder).max() ?? 0) + 1
        let category = NewsCategory(name: name, symbol: symbol, accentHex: accentHex, sortOrder: order)
        categories.append(category)
        scheduleSave()
        return category
    }

    func updateCategory(_ category: NewsCategory) {
        guard let index = categories.firstIndex(where: { $0.id == category.id }) else { return }
        categories[index] = category
        scheduleSave()
    }

    func deleteCategory(id: UUID) {
        categories.removeAll { $0.id == id }
        for index in sources.indices where sources[index].categoryID == id {
            sources[index].categoryID = nil
        }
        scheduleSave()
    }

    func reorderCategories(_ orderedIDs: [UUID]) {
        for (position, id) in orderedIDs.enumerated() {
            if let index = categories.firstIndex(where: { $0.id == id }) {
                categories[index].sortOrder = position
            }
        }
        scheduleSave()
    }

    /// 升级时同步内置源的线路与说明，但保留用户的启用状态、分类与排序。
    private func syncBuiltInDefinitions() {
        let definitions = Dictionary(uniqueKeysWithValues: SeedData.sources().map { ($0.id, $0) })
        for index in sources.indices where sources[index].isBuiltIn {
            guard let definition = definitions[sources[index].id] else { continue }
            sources[index].homepage = definition.homepage
            sources[index].feedURL = definition.feedURL
            sources[index].alternateFeedURLs = definition.alternateFeedURLs
            sources[index].kind = definition.kind
            sources[index].notes = definition.notes
            sources[index].accentHex = definition.accentHex
            sources[index].symbol = definition.symbol
            sources[index].htmlFallbackEnabled = definition.htmlFallbackEnabled
            sources[index].maxItems = definition.maxItems
        }
    }

    // MARK: - 源维护

    func addSource(_ source: NewsSource) {
        var newSource = source
        if newSource.sortOrder == 0 {
            newSource.sortOrder = (sources.map(\.sortOrder).max() ?? 0) + 1
        }
        newSource.updatedAt = Date()
        sources.append(newSource)
        scheduleSave()
    }

    func updateSource(_ source: NewsSource) {
        guard let index = sources.firstIndex(where: { $0.id == source.id }) else { return }
        var updated = source
        updated.updatedAt = Date()
        sources[index] = updated
        scheduleSave()
    }

    func updateSourceHealth(_ health: SourceHealth, for sourceID: UUID) {
        guard let index = sources.firstIndex(where: { $0.id == sourceID }) else { return }
        sources[index].health = health
        scheduleSave()
    }

    func setSourceEnabled(_ enabled: Bool, sourceID: UUID) {
        guard let index = sources.firstIndex(where: { $0.id == sourceID }) else { return }
        sources[index].isEnabled = enabled
        sources[index].updatedAt = Date()
        scheduleSave()
    }

    func deleteSource(id: UUID) {
        sources.removeAll { $0.id == id }
        articles.removeAll { $0.sourceID == id }
        scheduleSave()
    }

    func restoreBuiltInSources() -> Int {
        let missing = SeedData.missingBuiltIns(existing: sources)
        guard !missing.isEmpty else { return 0 }
        let base = (sources.map(\.sortOrder).max() ?? -1) + 1
        for (offset, source) in missing.enumerated() {
            var restored = source
            restored.sortOrder = base + offset
            sources.append(restored)
        }
        scheduleSave()
        return missing.count
    }

    func moveSources(orderedIDs: [UUID]) {
        for (position, id) in orderedIDs.enumerated() {
            if let index = sources.firstIndex(where: { $0.id == id }) {
                sources[index].sortOrder = position
            }
        }
        scheduleSave()
    }

    /// 编辑源时同步更新该源已有文章的语言/付费提示。
    func refreshArticleSourceMetadata() {
        scheduleSave()
    }

    // MARK: - 文章合并

    /// 合并抓取结果，保留既有阅读状态与收藏状态。返回新增文章数。
    @discardableResult
    func merge(_ incoming: [Article], sourceID: UUID, maxPerSource: Int) -> Int {
        guard !incoming.isEmpty else { return 0 }

        var result = articles
        var indexByID: [String: Int] = [:]
        var indexByLink: [String: Int] = [:]
        for (index, article) in result.enumerated() {
            indexByID[article.id] = index
            indexByLink[URLTool.dedupeKey(article.link)] = index
        }

        var inserted = 0
        var touchedIDs = Set<String>()
        for var article in incoming {
            guard article.sourceID == sourceID else { continue }
            article.fetchedAt = Date()
            article.publishedAt = Self.normalizedPublishedDate(
                publishedAt: article.publishedAt,
                link: article.link
            )
            let linkKey = URLTool.dedupeKey(article.link)
            if let existingIndex = indexByID[article.id] ?? indexByLink[linkKey] {
                let existing = result[existingIndex]
                article.isRead = existing.isRead
                article.isFavorite = existing.isFavorite
                article.readAt = existing.readAt
                article.didFailFullText = existing.didFailFullText
                article.fetchedAt = existing.fetchedAt
                result[existingIndex] = article
                indexByID[article.id] = existingIndex
                indexByLink[linkKey] = existingIndex
                touchedIDs.insert(article.id)
            } else {
                result.append(article)
                let newIndex = result.count - 1
                indexByID[article.id] = newIndex
                indexByLink[linkKey] = newIndex
                inserted += 1
            }
        }

        // 强制单源容量上限：保留最新文章与全部收藏。
        if maxPerSource > 0 {
            let sourceIndexes = result.indices.filter { result[$0].sourceID == sourceID }
            let sorted = sourceIndexes.sorted { result[$0].timelineDate > result[$1].timelineDate }
            var kept = 0
            var removeIndexes = Set<Int>()
            for index in sorted {
                if result[index].isFavorite { continue }
                kept += 1
                if kept > maxPerSource {
                    removeIndexes.insert(index)
                }
            }
            if !removeIndexes.isEmpty {
                result = result.enumerated().compactMap { removeIndexes.contains($0.offset) ? nil : $0.element }
            }
        }

        result.sort { lhs, rhs in
            if lhs.timelineDate == rhs.timelineDate { return lhs.id < rhs.id }
            return lhs.timelineDate > rhs.timelineDate
        }
        articles = result
        if inserted > 0 || !touchedIDs.isEmpty {
            scheduleSave()
        }
        return inserted
    }

    // MARK: - 日期修复

    /// 发布时间超过当前时间 2 天的条目通常是解析错误（例如标题里的“2027年5月28日”
    /// 被当成发布日期）。修复时优先使用文章 URL 中的日期，否则清空 publishedAt，
    /// 让排序与展示回退到 fetchedAt。
    private func repairImplausibleArticleDates(now: Date = Date()) {
        var changed = false
        for index in articles.indices {
            let repaired = Self.repairedArticleDate(
                publishedAt: articles[index].publishedAt,
                link: articles[index].link,
                now: now
            )
            if repaired != articles[index].publishedAt {
                articles[index].publishedAt = repaired
                changed = true
            }
        }
        if changed {
            scheduleSave()
        }
    }

    private static let implausibleFutureTolerance: TimeInterval = 2 * 86_400

    static func normalizedPublishedDate(
        publishedAt: Date?,
        link: String,
        now: Date = Date()
    ) -> Date? {
        guard let publishedAt else { return nil }
        if publishedAt.timeIntervalSince(now) <= implausibleFutureTolerance {
            return publishedAt
        }
        // 财新等站点把真实日期放在文章 URL 中（/2026-12-01/…），可精确修复。
        if let urlDate = DateParsing.dateFromURL(link),
           urlDate.timeIntervalSince(now) <= implausibleFutureTolerance {
            return urlDate
        }
        return nil
    }

    /// 载入资料库时的日期修复：未来日期改为 URL 日期或清空；
    /// 无发布时间的旧文章如果 URL 含日期，则补回真实日期，避免全部回退到 fetchedAt。
    static func repairedArticleDate(
        publishedAt: Date?,
        link: String,
        now: Date = Date()
    ) -> Date? {
        if let publishedAt {
            if publishedAt.timeIntervalSince(now) <= implausibleFutureTolerance {
                return publishedAt
            }
            if let urlDate = DateParsing.dateFromURL(link),
               urlDate.timeIntervalSince(now) <= implausibleFutureTolerance {
                return urlDate
            }
            return nil
        }
        if let urlDate = DateParsing.dateFromURL(link),
           urlDate.timeIntervalSince(now) <= implausibleFutureTolerance {
            return urlDate
        }
        return nil
    }

    func removeAllArticles(sourceID: UUID) {
        articles.removeAll { $0.sourceID == sourceID }
        scheduleSave()
    }

    /// 清理超出保留期限且未收藏的文章。
    func prune(retentionDays: Int) {
        guard retentionDays > 0 else { return }
        let cutoff = Date().addingTimeInterval(-Double(retentionDays) * 86_400)
        let before = articles.count
        articles.removeAll { !$0.isFavorite && $0.timelineDate < cutoff }
        if articles.count != before {
            scheduleSave()
        }
    }

    // MARK: - 阅读状态

    func setRead(_ isRead: Bool, articleIDs: Set<String>) {
        guard !articleIDs.isEmpty else { return }
        var changed = false
        for index in articles.indices where articleIDs.contains(articles[index].id) {
            if articles[index].isRead != isRead {
                articles[index].isRead = isRead
                articles[index].readAt = isRead ? Date() : nil
                changed = true
            }
        }
        if changed { scheduleSave() }
    }

    func setRead(_ isRead: Bool, articleID: String) {
        setRead(isRead, articleIDs: [articleID])
    }

    func toggleRead(articleID: String) {
        guard let article = article(id: articleID) else { return }
        setRead(!article.isRead, articleID: articleID)
    }

    func toggleFavorite(articleID: String) {
        guard let index = index(ofArticle: articleID) else { return }
        articles[index].isFavorite.toggle()
        scheduleSave()
    }

    func setFavorite(_ isFavorite: Bool, articleID: String) {
        guard let index = index(ofArticle: articleID) else { return }
        if articles[index].isFavorite != isFavorite {
            articles[index].isFavorite = isFavorite
            scheduleSave()
        }
    }

    func markAllRead(articleIDs: [String]) {
        setRead(true, articleIDs: Set(articleIDs))
    }

    func markAllUnread(articleIDs: [String]) {
        setRead(false, articleIDs: Set(articleIDs))
    }

    // MARK: - 刷新时间

    func setLastRefresh(_ date: Date) {
        lastRefresh = date
        scheduleSave()
    }

    // MARK: - 持久化

    func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        let snapshot = LibrarySnapshot(
            categories: categories,
            sources: sources,
            articles: articles,
            settings: settings,
            lastRefresh: lastRefresh
        )
        do {
            try Self.writeSnapshot(snapshot, to: fileURL)
            if persistenceError != nil { persistenceError = nil }
        } catch {
            persistenceError = "保存失败：\(error.localizedDescription)"
        }
    }

    func flush() {
        saveTask?.cancel()
        saveNow()
    }

    private static func writeSnapshot(_ snapshot: LibrarySnapshot, to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = []
        let data = try encoder.encode(snapshot)
        try data.write(to: url, options: [.atomic])
        // 本地资料库可能包含订阅列表与阅读状态；限制为仅当前用户可读写。
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    private static func loadSnapshot(from url: URL) -> (snapshot: LibrarySnapshot?, error: Error?) {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return (nil, nil)
        }
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let snapshot = try decoder.decode(LibrarySnapshot.self, from: data)
            return (snapshot, nil)
        } catch {
            // 保留损坏文件，便于排查。
            let backup = url.deletingPathExtension().appendingPathExtension("corrupt-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: url, to: backup)
            return (nil, error)
        }
    }

    // MARK: - 测试辅助

    #if DEBUG
    /// 内存中的资料库，用于预览与单元测试。
    static func inMemory(seed: Bool = true) -> LibraryStore {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("guanlan-preview-\(UUID().uuidString).json")
        return LibraryStore(fileURL: url, seedIfEmpty: seed)
    }
    #endif
}
