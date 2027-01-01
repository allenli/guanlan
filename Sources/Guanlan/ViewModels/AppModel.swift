import Foundation
import SwiftUI
import Combine
import AppKit
import WebKit

// MARK: - 界面状态类型

enum AppSheet: Identifiable {
    case addSource
    case editSource(NewsSource)
    case manageSources
    case manageCategories
    case diagnostics
    case about

    var id: String {
        switch self {
        case .addSource: return "addSource"
        case .editSource(let source): return "editSource-\(source.id)"
        case .manageSources: return "manageSources"
        case .manageCategories: return "manageCategories"
        case .diagnostics: return "diagnostics"
        case .about: return "about"
        }
    }
}

enum ReaderMode: String, CaseIterable, Identifiable {
    case reader
    case original

    var id: String { rawValue }

    var title: String {
        switch self {
        case .reader: return "阅读模式"
        case .original: return "原网页"
        }
    }

    var symbol: String {
        switch self {
        case .reader: return "text.alignleft"
        case .original: return "safari"
        }
    }
}

struct RefreshStatus: Equatable {
    var isRefreshing: Bool = false
    var total: Int = 0
    var completed: Int = 0
    var online: Int = 0
    var failed: Int = 0
    var newArticles: Int = 0
    var currentSource: String?

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(completed) / Double(total))
    }
}

struct AppToast: Identifiable, Equatable {
    enum Style: Equatable {
        case info
        case success
        case warning
        case error
    }

    let id = UUID()
    var message: String
    var style: Style = .info
}

// MARK: - AppModel

@MainActor
final class AppModel: ObservableObject {
    let store: LibraryStore

    // 导航与筛选
    @Published var selectedSidebar: SidebarSelection? = .smart(.all)
    @Published var selectedArticleID: String? {
        didSet {
            if oldValue != selectedArticleID {
                scheduleSelectionWork()
            }
        }
    }
    @Published var searchText: String = ""
    @Published var sort: ArticleSort = .newest

    // 窗口 / 弹层
    @Published var isSidebarVisible = true
    @Published var sheet: AppSheet?
    @Published var toast: AppToast?
    @Published var searchFocusTicket: Int = 0

    // 刷新
    @Published private(set) var refreshStatus = RefreshStatus()
    @Published private(set) var lastRefreshDisplay: Date?
    @Published private(set) var isCheckingHealth = false
    @Published private(set) var healthCheckCompleted = 0
    @Published private(set) var healthCheckTotal = 0

    // 阅读器
    @Published var readerMode: ReaderMode = .reader
    @Published private(set) var bodyCache: [String: ExtractedArticleBody] = [:]
    @Published private(set) var bodyLoadingID: String?
    @Published private(set) var bodyErrors: [String: String] = [:]

    // 源发现
    @Published var discoveryURL: String = ""
    @Published private(set) var isDiscovering = false
    @Published private(set) var discoveryReport: DiscoveryReport?
    @Published private(set) var discoveryError: String?

    private var engine: NewsEngine
    private var cancellables = Set<AnyCancellable>()
    private var refreshTask: Task<Void, Never>?
    private var autoRefreshTask: Task<Void, Never>?
    private var selectionTask: Task<Void, Never>?
    private var markReadTask: Task<Void, Never>?
    private var toastTask: Task<Void, Never>?
    private var bodyTasks: [String: Task<Void, Never>] = [:]
    private var didStart = false

    init(store: LibraryStore? = nil) {
        let resolvedStore = store ?? LibraryStore()
        self.store = resolvedStore
        self.engine = NewsEngine(settings: resolvedStore.settings)

        // 将资料库变化转发给界面。
        resolvedStore.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)

        // 设置变化时重建引擎并重排自动刷新。
        resolvedStore.$settings
            .removeDuplicates()
            .sink { [weak self] settings in
                guard let self else { return }
                self.engine = NewsEngine(settings: settings)
                self.scheduleAutoRefresh()
            }
            .store(in: &cancellables)
    }

    // MARK: - 生活周期

    func start() {
        guard !didStart else { return }
        didStart = true
        let isFirstLaunch = appWasLaunchedForFirstTime
        markLaunched()
        selectedSidebar = .smart(.all)
        scheduleAutoRefresh()
        if store.settings.refreshOnLaunch || store.articles.isEmpty {
            Task {
                try? await Task.sleep(nanoseconds: 500_000_000)
                refreshAll()
            }
        }
        if isFirstLaunch {
            showToast("欢迎使用观澜：内置 \(SeedData.sources().count) 个新闻源，正在获取内容…", style: .info)
        }
        openDebugSheetIfRequested()
    }

    /// 开发/截图辅助：通过启动参数直接打开弹层，例如
    /// open dist/观澜.app --args --sheet=manageSources
    private func openDebugSheetIfRequested() {
        guard let raw = ProcessInfo.processInfo.arguments.first(where: { $0.hasPrefix("--sheet=") }) else { return }
        let name = raw.replacingOccurrences(of: "--sheet=", with: "")
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            guard let self else { return }
            switch name {
            case "addSource": self.sheet = .addSource
            case "manageSources": self.sheet = .manageSources
            case "manageCategories": self.sheet = .manageCategories
            case "diagnostics": self.sheet = .diagnostics
            case "about": self.sheet = .about
            default: break
            }
        }
    }

    private var appWasLaunchedForFirstTime: Bool {
        !UserDefaults.standard.bool(forKey: "guanlan.didLaunch")
    }

    func markLaunched() {
        UserDefaults.standard.set(true, forKey: "guanlan.didLaunch")
    }

    private func scheduleAutoRefresh() {
        autoRefreshTask?.cancel()
        guard store.settings.autoRefresh else { return }
        let interval = TimeInterval(max(60, store.settings.refreshIntervalMinutes) * 60)
        autoRefreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: UInt64(interval * 1_000_000_000))
                guard !Task.isCancelled else { return }
                self?.refreshAll()
            }
        }
    }

    // MARK: - 计算属性

    var displayedArticles: [Article] {
        var results = ArticleQuery.filter(
            articles: store.articles,
            selection: selectedSidebar,
            searchText: searchText,
            sort: sort,
            includePaywalled: store.settings.showPaywalled,
            sources: store.sources
        )
        // 自动已读后，保持当前文章仍显示在列表中，避免阅读位置跳动。
        if let id = selectedArticleID, let article = store.article(id: id),
           !results.contains(where: { $0.id == id }) {
            switch selectedSidebar {
            case .smart(.unread) where article.isRead:
                results.insert(article, at: 0)
            case .smart(.favorites) where article.isFavorite:
                results.insert(article, at: 0)
            default:
                break
            }
        }
        return results
    }

    var selectedArticle: Article? {
        store.article(id: selectedArticleID)
    }

    var selectedSource: NewsSource? {
        guard let selectedArticle else { return nil }
        return store.source(id: selectedArticle.sourceID)
    }

    var currentSelectionTitle: String {
        switch selectedSidebar {
        case .none: return "全部文章"
        case .smart(let list): return list.title
        case .category(let id): return store.category(id: id)?.name ?? "分类"
        case .source(let id): return store.source(id: id)?.name ?? "订阅源"
        }
    }

    var isRefreshing: Bool { refreshStatus.isRefreshing }

    var totalUnread: Int {
        store.articles.reduce(into: 0) { count, article in
            if !article.isRead && (store.settings.showPaywalled || article.paywall != .paid) { count += 1 }
        }
    }

    func unreadCount(for selection: SidebarSelection) -> Int {
        ArticleQuery.unreadCount(
            articles: store.articles,
            selection: selection,
            includePaywalled: store.settings.showPaywalled,
            sources: store.sources
        )
    }

    func articleCount(for selection: SidebarSelection) -> Int {
        ArticleQuery.filter(
            articles: store.articles,
            selection: selection,
            searchText: "",
            sort: .newest,
            includePaywalled: store.settings.showPaywalled,
            sources: store.sources
        ).count
    }

    var enabledSourceCount: Int { store.enabledSources.count }
    var onlineSourceCount: Int { store.enabledSources.filter { $0.health.state == .online || $0.health.state == .slow }.count }
    var failedSourceCount: Int { store.enabledSources.filter { $0.health.state == .offline || $0.health.state == .restricted }.count }

    var effectiveLastRefresh: Date? {
        lastRefreshDisplay ?? store.lastRefresh
    }

    // MARK: - 导航

    func selectSidebar(_ selection: SidebarSelection) {
        guard selectedSidebar != selection else { return }
        selectedSidebar = selection
        let articles = displayedArticles
        if let current = selectedArticleID, articles.contains(where: { $0.id == current }) {
            return
        }
        selectedArticleID = articles.first?.id
    }

    func selectArticle(_ id: String?) {
        if readerMode != .reader { readerMode = .reader }
        selectedArticleID = id
    }

    func focusSearch() {
        searchFocusTicket &+= 1
    }

    func showToast(_ message: String, style: AppToast.Style = .info) {
        toastTask?.cancel()
        toast = AppToast(message: message, style: style)
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            guard !Task.isCancelled else { return }
            if self?.toast?.message == message {
                self?.toast = nil
            }
        }
    }

    func selectPreviousArticle() {
        let articles = displayedArticles
        guard let current = selectedArticleID,
              let index = articles.firstIndex(where: { $0.id == current }),
              index > 0 else { return }
        selectArticle(articles[index - 1].id)
    }

    func selectNextArticle() {
        let articles = displayedArticles
        guard let current = selectedArticleID,
              let index = articles.firstIndex(where: { $0.id == current }),
              index + 1 < articles.count else { return }
        selectArticle(articles[index + 1].id)
    }

    var selectedArticlePosition: (index: Int, total: Int)? {
        let articles = displayedArticles
        guard let current = selectedArticleID,
              let index = articles.firstIndex(where: { $0.id == current }) else { return nil }
        return (index + 1, articles.count)
    }

    // MARK: - 阅读状态

    private func scheduleSelectionWork() {
        selectionTask?.cancel()
        markReadTask?.cancel()
        guard let article = selectedArticle else { return }
        readerMode = .reader

        if store.settings.reader.autoMarkRead, !article.isRead {
            markReadTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 1_200_000_000)
                guard !Task.isCancelled, let self else { return }
                guard self.selectedArticleID == article.id else { return }
                self.store.setRead(true, articleID: article.id)
            }
        }

        if shouldLoadFullBody(for: article), bodyCache[article.id] == nil, bodyErrors[article.id] == nil,
           store.settings.reader.autoFetchFullText {
            Task { await loadBody(for: article) }
        }
    }

    /// 订阅源正文太短或只有摘要时，抓取原文进入阅读模式。
    func shouldLoadFullBody(for article: Article) -> Bool {
        if let source = store.source(for: article), source.kind == .weiboHot {
            return false
        }
        // MSRC 的 CVE 详情页是前端应用，无法抽取正文；RSS 中的结论摘要已足够。
        if article.link.lowercased().contains("msrc.microsoft.com")
            || article.link.lowercased().contains("nvd.nist.gov")
            || article.link.lowercased().contains("tomcat.apache.org") {
            return false
        }
        // WSJ 等硬付费源通常直接返回 401；RSS 已提供标题、摘要与配图，不再制造正文失败提示。
        if isKnownSubscriptionSource(article) {
            return false
        }
        // Wikipedia / FT / 华尔街日报中文网等源在当前网络有访问限制，订阅内容已足够阅读。
        if isKnownFeedOnlySource(article) {
            return false
        }
        let feedTextLength = HTMLText.plainText(article.contentHTML ?? article.summary).count
        return feedTextLength < 600
    }

    func loadBody(for article: Article, force: Bool = false) async {
        if !force, bodyCache[article.id] != nil { return }
        if bodyLoadingID == article.id { return }
        bodyTasks[article.id]?.cancel()
        bodyLoadingID = article.id
        bodyErrors[article.id] = nil

        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let body = try await self.engine.fetchArticleBody(article: article)
                guard !Task.isCancelled else { return }
                if body.textLength < 60 {
                    self.bodyErrors[article.id] = "未能提取足够正文，可点击「打开原文」阅读。"
                } else {
                    self.bodyCache[article.id] = body
                }
            } catch {
                guard !Task.isCancelled else { return }
                if self.isKnownSubscriptionSource(article) {
                    // 用户手动点“刷新”时也不显示 401/付费墙原文，只保留 RSS 摘要与付费提示。
                    self.bodyErrors[article.id] = nil
                    self.showToast("该内容受订阅限制，已保留 RSS 公开摘要", style: .info)
                } else if self.isKnownFeedOnlySource(article) {
                    self.bodyErrors[article.id] = nil
                    self.showToast("该来源正文页有访问限制，已保留订阅内容", style: .info)
                } else {
                    self.bodyErrors[article.id] = Self.friendlyError(error)
                }
            }
            if self.bodyLoadingID == article.id {
                self.bodyLoadingID = nil
            }
        }
        bodyTasks[article.id] = task
        await task.value
    }

    private func isKnownSubscriptionSource(_ article: Article) -> Bool {
        guard let source = store.source(for: article) else { return article.paywall == .paid }
        let host = source.host.lowercased()
        if host.contains("wsj.com") { return true }
        return article.paywall == .paid && source.inferredPaywall == .paid
    }

    private func isKnownFeedOnlySource(_ article: Article) -> Bool {
        guard let source = store.source(for: article) else { return false }
        let host = source.host.lowercased()
        return host.contains("wikipedia.org")
            || host.contains("cn.wsj.com")
    }

    private static func friendlyError(_ error: Error) -> String {
        if let httpError = error as? HTTPError {
            let hint = httpError.userHint
            return hint.isEmpty ? httpError.localizedDescription : "\(httpError.localizedDescription)。\(hint)"
        }
        return error.localizedDescription
    }

    func markRead(_ isRead: Bool, article: Article) {
        store.setRead(isRead, articleID: article.id)
    }

    func toggleFavorite(_ article: Article) {
        store.toggleFavorite(articleID: article.id)
        showToast(article.isFavorite ? "已取消收藏" : "已加入收藏", style: .success)
    }

    func markAllDisplayedRead() {
        let ids = displayedArticles.map(\.id)
        guard !ids.isEmpty else { return }
        store.markAllRead(articleIDs: ids)
        showToast("已将 \(ids.count) 篇文章标为已读", style: .success)
    }

    func openOriginal(_ article: Article) {
        guard let url = URL(string: article.link) else { return }
        NSWorkspace.shared.open(url)
    }

    func copyLink(_ article: Article) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(article.link, forType: .string)
        showToast("链接已复制", style: .success)
    }

    func openSourceHomepage(_ source: NewsSource) {
        if let url = URL(string: source.homepage) {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - 刷新

    func refreshAll() {
        guard !refreshStatus.isRefreshing else { return }
        let sources = store.enabledSources
        guard !sources.isEmpty else {
            showToast("没有启用的订阅源", style: .warning)
            return
        }
        let settings = store.settings
        refreshStatus = RefreshStatus(isRefreshing: true, total: sources.count)
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            guard let self else { return }
            await withTaskGroup(of: SourceRefreshOutcome.self) { group in
                let limit = max(1, min(settings.network.maxConcurrentSources, 6))
                var nextIndex = 0
                while nextIndex < min(limit, sources.count) {
                    let source = sources[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        await NewsEngine(settings: settings).refresh(source: source)
                    }
                }
                while let outcome = await group.next() {
                    self.apply(outcome, maxPerSource: settings.maxArticlesPerSource)
                    if nextIndex < sources.count {
                        let source = sources[nextIndex]
                        nextIndex += 1
                        group.addTask {
                            await NewsEngine(settings: settings).refresh(source: source)
                        }
                    }
                }
            }
            self.finishRefresh()
        }
    }

    private func apply(_ outcome: SourceRefreshOutcome, maxPerSource: Int) {
        var inserted = 0
        if !outcome.articles.isEmpty {
            inserted = store.merge(outcome.articles, sourceID: outcome.sourceID, maxPerSource: maxPerSource)
        }
        store.updateSourceHealth(outcome.health, for: outcome.sourceID)

        if let source = store.source(id: outcome.sourceID) {
            refreshStatus.currentSource = source.name
        }
        refreshStatus.completed += 1
        refreshStatus.newArticles += inserted
        if outcome.health.state == .online || outcome.health.state == .slow {
            refreshStatus.online += 1
        } else if outcome.health.state != .checking && outcome.health.state != .unknown {
            refreshStatus.failed += 1
        }

        if !ProcessInfo.processInfo.arguments.contains("--no-selection"),
           selectedArticleID == nil,
           let first = displayedArticles.first {
            selectedArticleID = first.id
        }
    }

    private func finishRefresh() {
        store.prune(retentionDays: store.settings.retentionDays)
        store.setLastRefresh(Date())
        lastRefreshDisplay = Date()
        let status = refreshStatus
        refreshStatus.isRefreshing = false
        refreshStatus.completed = status.total
        if status.newArticles > 0 || status.failed > 0 {
            var parts: [String] = []
            if status.newArticles > 0 { parts.append("新增 \(status.newArticles) 篇") }
            if status.failed > 0 { parts.append("\(status.failed) 个源不可用") }
            showToast("刷新完成 · " + parts.joined(separator: " · "), style: status.failed > 0 ? .warning : .success)
        } else {
            showToast("刷新完成，暂无新文章", style: .info)
        }
        if !ProcessInfo.processInfo.arguments.contains("--no-selection"),
           selectedArticleID == nil {
            selectedArticleID = displayedArticles.first?.id
        }
    }

    func refreshSource(_ source: NewsSource) {
        let settings = store.settings
        showToast("正在刷新「\(source.name)」…", style: .info)
        Task { [weak self] in
            guard let self else { return }
            let outcome = await NewsEngine(settings: settings).refresh(source: source)
            let inserted = self.store.merge(outcome.articles, sourceID: source.id, maxPerSource: settings.maxArticlesPerSource)
            self.store.updateSourceHealth(outcome.health, for: source.id)
            self.store.setLastRefresh(Date())
            if inserted > 0 {
                self.showToast("「\(source.name)」新增 \(inserted) 篇", style: .success)
            } else if outcome.articles.isEmpty, let message = outcome.health.message {
                self.showToast("「\(source.name)」刷新失败：\(message)", style: .error)
            } else {
                self.showToast("「\(source.name)」已是最新", style: .info)
            }
        }
    }

    // MARK: - 可用性检测

    func checkAllHealth() {
        guard !isCheckingHealth else { return }
        let sources = store.enabledSources
        guard !sources.isEmpty else { return }
        let settings = store.settings
        isCheckingHealth = true
        healthCheckCompleted = 0
        healthCheckTotal = sources.count
        showToast("正在检测 \(sources.count) 个新闻源的可用性…", style: .info)

        Task { [weak self] in
            guard let self else { return }
            await withTaskGroup(of: (UUID, SourceHealth).self) { group in
                for source in sources {
                    group.addTask {
                        let health = await NewsEngine(settings: settings).checkAvailability(source: source)
                        return (source.id, health)
                    }
                }
                for await (sourceID, health) in group {
                    self.store.updateSourceHealth(health, for: sourceID)
                    self.healthCheckCompleted += 1
                }
            }
            self.isCheckingHealth = false
            let online = self.store.enabledSources.filter { $0.health.state == .online || $0.health.state == .slow }.count
            self.showToast("可用性检测完成 · \(online)/\(sources.count) 个源在线", style: online == sources.count ? .success : .warning)
        }
    }

    func checkSourceHealth(_ source: NewsSource) {
        let settings = store.settings
        showToast("正在检测「\(source.name)」…", style: .info)
        Task { [weak self] in
            let health = await NewsEngine(settings: settings).checkAvailability(source: source)
            self?.store.updateSourceHealth(health, for: source.id)
            self?.showToast("「\(source.name)」：\(health.state.title)\(health.message.map { " · " + $0 } ?? "")", style: health.state == .online ? .success : .warning)
        }
    }

    // MARK: - 源与分类维护

    func addSource(_ source: NewsSource, startRefresh: Bool = true) {
        store.addSource(source)
        showToast("已添加订阅源「\(source.name)」", style: .success)
        if startRefresh {
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 300_000_000)
                self?.refreshSource(source)
            }
        }
    }

    func updateSource(_ source: NewsSource) {
        store.updateSource(source)
        showToast("已保存「\(source.name)」", style: .success)
    }

    func deleteSource(_ source: NewsSource) {
        store.deleteSource(id: source.id)
        if selectedSidebar == .source(source.id) {
            selectedSidebar = .smart(.all)
        }
        if selectedArticle?.sourceID == source.id {
            selectedArticleID = nil
        }
        bodyCache.removeAll()
        bodyErrors.removeAll()
        showToast("已删除订阅源「\(source.name)」", style: .info)
    }

    func setSourceEnabled(_ source: NewsSource, enabled: Bool) {
        store.setSourceEnabled(enabled, sourceID: source.id)
    }

    func restoreBuiltInSources() {
        let count = store.restoreBuiltInSources()
        showToast(count > 0 ? "已恢复 \(count) 个内置新闻源" : "内置新闻源均存在", style: .success)
        if count > 0 {
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 300_000_000)
                self?.refreshAll()
            }
        }
    }

    func addCategory(name: String, symbol: String, accentHex: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.addCategory(name: trimmed, symbol: symbol, accentHex: accentHex)
        showToast("已添加分类「\(trimmed)」", style: .success)
    }

    func updateCategory(_ category: NewsCategory) {
        guard !category.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        store.updateCategory(category)
    }

    func deleteCategory(_ category: NewsCategory) {
        store.deleteCategory(id: category.id)
        if selectedSidebar == .category(category.id) {
            selectedSidebar = .smart(.all)
        }
        showToast("已删除分类「\(category.name)」，其下新闻源已移至未分类", style: .info)
    }

    // MARK: - 设置

    func updateSettings(_ transform: (inout AppSettings) -> Void) {
        var settings = store.settings
        transform(&settings)
        store.settings = settings
    }

    func resetReaderSettings() {
        updateSettings { $0.reader = ReaderSettings() }
        showToast("阅读器设置已恢复默认", style: .info)
    }

    // MARK: - 源发现

    func startDiscovery(url: String) {
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            discoveryError = "请输入站点首页或 RSS 地址。"
            return
        }
        discoveryURL = trimmed
        isDiscovering = true
        discoveryReport = nil
        discoveryError = nil
        let settings = store.settings.network

        Task { [weak self] in
            guard let self else { return }
            let report = await FeedDiscoverer(settings: settings).discover(urlString: trimmed)
            self.isDiscovering = false
            self.discoveryReport = report
            if report.candidates.isEmpty && report.htmlListPreview.isEmpty {
                self.discoveryError = report.errors.first ?? report.suggestion
            }
        }
    }

    func clearDiscovery() {
        discoveryURL = ""
        discoveryReport = nil
        discoveryError = nil
        isDiscovering = false
    }

    func addDiscoveredSource(report: DiscoveryReport, candidate: DiscoveryCandidate, name: String, categoryID: UUID?) {
        let homepage = report.finalURL ?? report.inputURL
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = NewsSource(
            name: trimmedName.isEmpty ? (candidate.title ?? URLTool.host(homepage)) : trimmedName,
            homepage: homepage,
            feedURL: candidate.kind == .feed ? candidate.url : nil,
            alternateFeedURLs: report.candidates.filter { $0.kind == .feed && $0.url != candidate.url }.prefix(2).map(\.url),
            kind: candidate.kind,
            categoryID: categoryID,
            language: "zh-Hans",
            notes: candidate.kind == .feed ? "自动发现于 \(report.pageTitle ?? homepage)。" : "通过网页智能解析获取公开文章列表。",
            accentHex: "#0A84FF",
            symbol: candidate.kind == .feed ? "dot.radiowaves.left.and.right" : "safari",
            htmlFallbackEnabled: true,
            maxItems: 120,
            sortOrder: (store.sources.map(\.sortOrder).max() ?? 0) + 1
        )
        addSource(source)
        sheet = nil
        clearDiscovery()
    }

    func addHTMLSource(report: DiscoveryReport, name: String, categoryID: UUID?) {
        let homepage = report.finalURL ?? report.inputURL
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = NewsSource(
            name: trimmedName.isEmpty ? (report.pageTitle ?? URLTool.host(homepage)) : trimmedName,
            homepage: homepage,
            feedURL: nil,
            kind: .html,
            categoryID: categoryID,
            language: "zh-Hans",
            notes: "网页智能解析模式：\(report.htmlListPreview.count) 篇文章来自 \(report.pageTitle ?? homepage)。",
            accentHex: "#0A84FF",
            symbol: "safari",
            htmlFallbackEnabled: true,
            maxItems: 100,
            sortOrder: (store.sources.map(\.sortOrder).max() ?? 0) + 1
        )
        addSource(source)
        sheet = nil
        clearDiscovery()
    }

    // MARK: - 数据维护

    func restartStorageRefresh() {
        showToast("正在重新加载…", style: .info)
    }

    var storageLocationDescription: String {
        store.fileURL.path
    }

    func revealStorageInFinder() {
        NSWorkspace.shared.activateFileViewerSelecting([store.fileURL])
    }

    func flushStorage() {
        store.flush()
        showToast("资料库已保存到磁盘", style: .success)
    }

    /// 清除隐藏 WebView 与阅读器留下的站点数据、Cookie 与 URL 缓存；不删除资料库/阅读状态。
    func clearWebBrowsingData() {
        let dataStore = WKWebsiteDataStore.default()
        dataStore.removeData(
            ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(),
            modifiedSince: .distantPast
        ) { [weak self] in
            Task { @MainActor in
                HTTPCookieStorage.shared.removeCookies(since: .distantPast)
                URLCache.shared.removeAllCachedResponses()
                self?.showToast("已清除站点数据与缓存", style: .success)
            }
        }
    }
}
