import Foundation

// MARK: - 新闻源

/// 新闻源的抓取方式。
enum SourceKind: String, Codable, CaseIterable, Identifiable, Hashable {
    /// 标准 RSS / Atom / RDF 订阅源。
    case feed
    /// 没有可用订阅源时，直接解析网页列表。
    case html
    /// 微博公开热搜接口（趋势榜，非全文新闻）。
    case weiboHot
    /// Apache Tomcat 官方安全公告页面。
    case tomcatOfficial
    /// NIST NVD Tomcat 关键字漏洞检索。
    case nvdTomcat
    /// 直连网页优先，失败时回退到订阅源 / 镜像节点。
    case hybrid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .feed: return "RSS / Atom 订阅源"
        case .html: return "网页智能解析"
        case .weiboHot: return "微博公开热搜接口"
        case .tomcatOfficial: return "Apache Tomcat 官方安全公告"
        case .nvdTomcat: return "NIST NVD Tomcat 漏洞检索"
        case .hybrid: return "网页直连 / 订阅源回退"
        }
    }

    var shortTitle: String {
        switch self {
        case .feed: return "RSS"
        case .html: return "网页"
        case .weiboHot: return "热搜"
        case .tomcatOfficial: return "Tomcat"
        case .nvdTomcat: return "NVD"
        case .hybrid: return "直连"
        }
    }

    var symbol: String {
        switch self {
        case .feed: return "dot.radiowaves.left.and.right"
        case .html: return "safari"
        case .weiboHot: return "flame"
        case .tomcatOfficial: return "server.rack"
        case .nvdTomcat: return "magnifyingglass"
        case .hybrid: return "arrow.triangle.branch"
        }
    }
}

/// 源的可用性状态。
enum HealthState: String, Codable, CaseIterable, Hashable {
    case unknown
    case checking
    case online
    case slow
    case offline
    case restricted

    var title: String {
        switch self {
        case .unknown: return "尚未检测"
        case .checking: return "检测中"
        case .online: return "在线"
        case .slow: return "响应缓慢"
        case .offline: return "无法连接"
        case .restricted: return "受限"
        }
    }

    var symbol: String {
        switch self {
        case .unknown: return "circle.dashed"
        case .checking: return "arrow.triangle.2.circlepath"
        case .online: return "checkmark.circle.fill"
        case .slow: return "clock.badge.exclamationmark"
        case .offline: return "exclamationmark.octagon.fill"
        case .restricted: return "lock.shield.fill"
        }
    }

    var tintHex: String {
        switch self {
        case .unknown: return "#8E8E93"
        case .checking: return "#0A84FF"
        case .online: return "#30D158"
        case .slow: return "#FF9F0A"
        case .offline: return "#FF453A"
        case .restricted: return "#BF5AF2"
        }
    }
}

/// 一次可用性检测的结果。
struct SourceHealth: Codable, Hashable {
    var state: HealthState = .unknown
    var lastChecked: Date?
    var lastSuccess: Date?
    var latencyMilliseconds: Int?
    var httpStatus: Int?
    var message: String?
    var consecutiveFailures: Int = 0
    var itemCount: Int?
    var resolvedEndpoint: String?
    var latestArticleAt: Date?
    var usedFallback: Bool = false
}

/// 一个可订阅的新闻源。
struct NewsSource: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var homepage: String
    /// 主订阅地址；为 nil 时使用网页智能解析。
    var feedURL: String?
    /// 备用订阅地址（镜像 / 备用栏目），按顺序尝试。
    var alternateFeedURLs: [String]
    var kind: SourceKind
    var categoryID: UUID?
    var isEnabled: Bool
    var language: String
    /// 内置说明，展示在源详情与阅读器底部。
    var notes: String
    var accentHex: String
    var symbol: String
    var health: SourceHealth
    var isBuiltIn: Bool
    var htmlFallbackEnabled: Bool
    var maxItems: Int
    var sortOrder: Int
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        homepage: String,
        feedURL: String? = nil,
        alternateFeedURLs: [String] = [],
        kind: SourceKind? = nil,
        categoryID: UUID? = nil,
        isEnabled: Bool = true,
        language: String = "zh",
        notes: String = "",
        accentHex: String = "#0A84FF",
        symbol: String = "newspaper",
        health: SourceHealth = SourceHealth(),
        isBuiltIn: Bool = false,
        htmlFallbackEnabled: Bool = true,
        maxItems: Int = 120,
        sortOrder: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.homepage = homepage
        self.feedURL = feedURL
        self.alternateFeedURLs = alternateFeedURLs
        self.kind = kind ?? (feedURL == nil ? .html : .feed)
        self.categoryID = categoryID
        self.isEnabled = isEnabled
        self.language = language
        self.notes = notes
        self.accentHex = accentHex
        self.symbol = symbol
        self.health = health
        self.isBuiltIn = isBuiltIn
        self.htmlFallbackEnabled = htmlFallbackEnabled
        self.maxItems = maxItems
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var host: String {
        URL(string: homepage)?.host ?? homepage
    }

    var displayURL: String {
        feedURL ?? homepage
    }

    /// 源实际可用于抓取的地址，依次尝试。
    var candidateEndpoints: [String] {
        var result: [String] = []
        if let feedURL, !feedURL.isEmpty { result.append(feedURL) }
        result.append(contentsOf: alternateFeedURLs.filter { !$0.isEmpty })
        if htmlFallbackEnabled, !homepage.isEmpty { result.append(homepage) }
        var seen = Set<String>()
        return result.filter { seen.insert($0).inserted }
    }

    var canUseHTMLFallback: Bool {
        htmlFallbackEnabled && !homepage.isEmpty
    }

    /// 订阅源未标明付费状态时，按媒体惯例给出保守提示（仅影响提示与筛选，不影响抓取）。
    var inferredPaywall: PaywallStatus {
        let value = host.lowercased()
        if value.contains("wsj.com") { return .paid }
        if value.contains("ftchinese.com") || value.contains("ft.com") { return .metered }
        return .unknown
    }
}

// MARK: - 分类

struct NewsCategory: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var symbol: String
    var accentHex: String
    var sortOrder: Int

    init(
        id: UUID = UUID(),
        name: String,
        symbol: String = "folder",
        accentHex: String = "#0A84FF",
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.accentHex = accentHex
        self.sortOrder = sortOrder
    }
}

// MARK: - 文章

/// 付费墙状态：仅用于提示，客户端不会绕过付费限制。
enum PaywallStatus: String, Codable, CaseIterable, Hashable {
    case free
    case metered
    case paid
    case unknown

    var title: String {
        switch self {
        case .free: return "免费"
        case .metered: return "有限免费"
        case .paid: return "付费内容"
        case .unknown: return "未知"
        }
    }

    var symbol: String {
        switch self {
        case .free: return "lock.open"
        case .metered: return "hourglass"
        case .paid: return "lock"
        case .unknown: return "questionmark.circle"
        }
    }
}

struct Article: Identifiable, Codable, Hashable {
    /// 由源 ID + 原文 GUID 派生的稳定 ID。
    var id: String
    var sourceID: UUID
    var title: String
    var link: String
    /// 纯文本摘要。
    var summary: String
    /// 订阅源中的 HTML 正文（已清洗，可能只是摘要）。
    var contentHTML: String?
    var author: String?
    var publishedAt: Date?
    var fetchedAt: Date
    var imageURL: String?
    var tags: [String]
    var paywall: PaywallStatus
    var isRead: Bool
    var isFavorite: Bool
    var readAt: Date?
    var wordCount: Int
    var language: String
    /// 抓取到的全文在内存中缓存，不持久化。
    var didFailFullText: Bool = false

    init(
        id: String,
        sourceID: UUID,
        title: String,
        link: String,
        summary: String,
        contentHTML: String? = nil,
        author: String? = nil,
        publishedAt: Date? = nil,
        fetchedAt: Date = Date(),
        imageURL: String? = nil,
        tags: [String] = [],
        paywall: PaywallStatus = .unknown,
        isRead: Bool = false,
        isFavorite: Bool = false,
        readAt: Date? = nil,
        wordCount: Int = 0,
        language: String = "zh"
    ) {
        self.id = id
        self.sourceID = sourceID
        self.title = title
        self.link = link
        self.summary = summary
        self.contentHTML = contentHTML
        self.author = author
        self.publishedAt = publishedAt
        self.fetchedAt = fetchedAt
        self.imageURL = imageURL
        self.tags = tags
        self.paywall = paywall
        self.isRead = isRead
        self.isFavorite = isFavorite
        self.readAt = readAt
        self.wordCount = wordCount
        self.language = language
    }

    /// 用于排序的时间：优先发布时间，否则抓取时间。
    var timelineDate: Date { publishedAt ?? fetchedAt }

    var readingMinutes: Int {
        guard wordCount > 0 else { return 1 }
        return max(1, Int(ceil(Double(wordCount) / 380.0)))
    }

    var host: String {
        URL(string: link)?.host ?? ""
    }
}

// MARK: - 列表 / 排序

enum SmartList: String, CaseIterable, Identifiable, Hashable {
    case all
    case unread
    case favorites
    case today

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部文章"
        case .unread: return "未读"
        case .favorites: return "收藏"
        case .today: return "今日更新"
        }
    }

    var symbol: String {
        switch self {
        case .all: return "tray.full"
        case .unread: return "circle.inset.filled"
        case .favorites: return "star"
        case .today: return "sun.max"
        }
    }
}

enum SidebarSelection: Hashable {
    case smart(SmartList)
    case category(UUID)
    case source(UUID)
}

enum ArticleSort: String, CaseIterable, Identifiable, Hashable {
    case newest
    case oldest
    case recentlyFetched
    case source

    var id: String { rawValue }

    var title: String {
        switch self {
        case .newest: return "最新发布"
        case .oldest: return "最早发布"
        case .recentlyFetched: return "最近抓取"
        case .source: return "按来源"
        }
    }

    var symbol: String {
        switch self {
        case .newest: return "arrow.down"
        case .oldest: return "arrow.up"
        case .recentlyFetched: return "arrow.down.circle"
        case .source: return "square.grid.2x2"
        }
    }
}

// MARK: - 资料库种子目录版本

enum AppCatalog {
    /// 增加内置源时递增；旧资料库启动时会自动补齐新增内置源。
    static let seedVersion = 13
}

// MARK: - 设置

enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }
}

enum ReaderTheme: String, Codable, CaseIterable, Identifiable {
    case paper
    case sepia
    case night

    var id: String { rawValue }

    var title: String {
        switch self {
        case .paper: return "纸白"
        case .sepia: return "护眼"
        case .night: return "夜间"
        }
    }
}

extension ReaderTheme {
    var code: String {
        switch self {
        case .paper: return "PAPER"
        case .sepia: return "SEPIA"
        case .night: return "NIGHT"
        }
    }
}

enum ReaderFontFamily: String, Codable, CaseIterable, Identifiable {
    case sans
    case serif

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sans: return "黑体"
        case .serif: return "宋体"
        }
    }
}

enum ProxyMode: String, Codable, CaseIterable, Identifiable {
    case system
    case manual
    case disabled

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .manual: return "手动配置"
        case .disabled: return "不使用代理"
        }
    }
}

enum ProxyType: String, Codable, CaseIterable, Identifiable {
    case http
    case https
    case socks5

    var id: String { rawValue }

    var title: String {
        switch self {
        case .http: return "HTTP"
        case .https: return "HTTPS"
        case .socks5: return "SOCKS5"
        }
    }
}

enum UserAgentPreset: String, Codable, CaseIterable, Identifiable {
    case safariMac
    case safariIOS
    case chromeMac
    case wechat
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .safariMac: return "Safari · Mac"
        case .safariIOS: return "Safari · iPhone"
        case .chromeMac: return "Chrome · Mac"
        case .wechat: return "微信内置浏览器"
        case .custom: return "自定义"
        }
    }

    var value: String {
        switch self {
        case .safariMac:
            return "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15"
        case .safariIOS:
            return "Mozilla/5.0 (iPhone; CPU iPhone OS 17_4 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Mobile/15E148 Safari/604.1"
        case .chromeMac:
            return "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36"
        case .wechat:
            return "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 MicroMessenger/8.0.49"
        case .custom:
            return ""
        }
    }
}

struct NetworkSettings: Codable, Hashable {
    var proxyMode: ProxyMode = .system
    var proxyType: ProxyType = .http
    var proxyHost: String = ""
    var proxyPort: Int = 7890
    var proxyUsername: String = ""
    /// 运行时使用；密码只保存在 macOS 钥匙串，不写入 library.json。
    var proxyPassword: String = ""
    var timeoutSeconds: Double = 12
    var retryCount: Int = 1
    var userAgentPreset: UserAgentPreset = .safariMac
    var customUserAgent: String = ""
    var allowInsecureTLS: Bool = false
    var maxConcurrentSources: Int = 4

    var effectiveUserAgent: String {
        if userAgentPreset == .custom {
            return customUserAgent.isEmpty ? UserAgentPreset.safariMac.value : customUserAgent
        }
        return userAgentPreset.value
    }

    init() {}

    enum CodingKeys: String, CodingKey {
        case proxyMode
        case proxyType
        case proxyHost
        case proxyPort
        case proxyUsername
        case proxyPassword
        case timeoutSeconds
        case retryCount
        case userAgentPreset
        case customUserAgent
        case allowInsecureTLS
        case maxConcurrentSources
    }

    /// 编码时故意省略 proxyPassword；它由 ProxyCredentialStore 存入钥匙串。
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(proxyMode, forKey: .proxyMode)
        try c.encode(proxyType, forKey: .proxyType)
        try c.encode(proxyHost, forKey: .proxyHost)
        try c.encode(proxyPort, forKey: .proxyPort)
        try c.encode(proxyUsername, forKey: .proxyUsername)
        try c.encode(timeoutSeconds, forKey: .timeoutSeconds)
        try c.encode(retryCount, forKey: .retryCount)
        try c.encode(userAgentPreset, forKey: .userAgentPreset)
        try c.encode(customUserAgent, forKey: .customUserAgent)
        try c.encode(allowInsecureTLS, forKey: .allowInsecureTLS)
        try c.encode(maxConcurrentSources, forKey: .maxConcurrentSources)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        proxyMode = try c.decodeIfPresent(ProxyMode.self, forKey: .proxyMode) ?? .system
        proxyType = try c.decodeIfPresent(ProxyType.self, forKey: .proxyType) ?? .http
        proxyHost = try c.decodeIfPresent(String.self, forKey: .proxyHost) ?? ""
        proxyPort = try c.decodeIfPresent(Int.self, forKey: .proxyPort) ?? 7890
        proxyUsername = try c.decodeIfPresent(String.self, forKey: .proxyUsername) ?? ""
        proxyPassword = try c.decodeIfPresent(String.self, forKey: .proxyPassword) ?? ""
        timeoutSeconds = try c.decodeIfPresent(Double.self, forKey: .timeoutSeconds) ?? 12
        retryCount = try c.decodeIfPresent(Int.self, forKey: .retryCount) ?? 1
        userAgentPreset = try c.decodeIfPresent(UserAgentPreset.self, forKey: .userAgentPreset) ?? .safariMac
        customUserAgent = try c.decodeIfPresent(String.self, forKey: .customUserAgent) ?? ""
        allowInsecureTLS = try c.decodeIfPresent(Bool.self, forKey: .allowInsecureTLS) ?? false
        maxConcurrentSources = try c.decodeIfPresent(Int.self, forKey: .maxConcurrentSources) ?? 4
    }
}

struct ReaderSettings: Codable, Hashable {
    var theme: ReaderTheme = .paper
    var fontSize: Double = 18
    var lineHeight: Double = 1.8
    var fontFamily: ReaderFontFamily = .sans
    var contentWidth: Double = 720
    var autoMarkRead: Bool = true
    var autoFetchFullText: Bool = true

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        theme = try c.decodeIfPresent(ReaderTheme.self, forKey: .theme) ?? .paper
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize) ?? 18
        lineHeight = try c.decodeIfPresent(Double.self, forKey: .lineHeight) ?? 1.8
        fontFamily = try c.decodeIfPresent(ReaderFontFamily.self, forKey: .fontFamily) ?? .sans
        contentWidth = try c.decodeIfPresent(Double.self, forKey: .contentWidth) ?? 720
        autoMarkRead = try c.decodeIfPresent(Bool.self, forKey: .autoMarkRead) ?? true
        autoFetchFullText = try c.decodeIfPresent(Bool.self, forKey: .autoFetchFullText) ?? true
    }
}

struct AppSettings: Codable, Hashable {
    var seedCatalogVersion: Int = AppCatalog.seedVersion
    var appearance: AppearanceMode = .system
    var instrumentAccent: InstrumentAccent = .phosphor
    var refreshIntervalMinutes: Int = 15
    var autoRefresh: Bool = true
    var refreshOnLaunch: Bool = true
    var maxArticlesPerSource: Int = 300
    var retentionDays: Int = 90
    var showPaywalled: Bool = true
    var network = NetworkSettings()
    var reader = ReaderSettings()

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        seedCatalogVersion = try c.decodeIfPresent(Int.self, forKey: .seedCatalogVersion) ?? 1
        appearance = try c.decodeIfPresent(AppearanceMode.self, forKey: .appearance) ?? .system
        instrumentAccent = try c.decodeIfPresent(InstrumentAccent.self, forKey: .instrumentAccent) ?? .phosphor
        refreshIntervalMinutes = try c.decodeIfPresent(Int.self, forKey: .refreshIntervalMinutes) ?? 15
        autoRefresh = try c.decodeIfPresent(Bool.self, forKey: .autoRefresh) ?? true
        refreshOnLaunch = try c.decodeIfPresent(Bool.self, forKey: .refreshOnLaunch) ?? true
        maxArticlesPerSource = try c.decodeIfPresent(Int.self, forKey: .maxArticlesPerSource) ?? 300
        retentionDays = try c.decodeIfPresent(Int.self, forKey: .retentionDays) ?? 90
        showPaywalled = try c.decodeIfPresent(Bool.self, forKey: .showPaywalled) ?? true
        network = try c.decodeIfPresent(NetworkSettings.self, forKey: .network) ?? NetworkSettings()
        reader = try c.decodeIfPresent(ReaderSettings.self, forKey: .reader) ?? ReaderSettings()
    }
}

// MARK: - 持久化载荷

struct LibrarySnapshot: Codable {
    var schemaVersion: Int = 1
    var exportedAt: Date = Date()
    var categories: [NewsCategory]
    var sources: [NewsSource]
    var articles: [Article]
    var settings: AppSettings
    var lastRefresh: Date?
}

// MARK: - 健康 / 抓取结果（运行时）

struct SourceRefreshOutcome {
    var sourceID: UUID
    var articles: [Article]
    var health: SourceHealth
    var errorMessage: String?
}

/// 阅读器正文提取结果。
struct ExtractedArticleBody {
    var title: String?
    var contentHTML: String
    var imageURL: String?
    var textLength: Int
    var byline: String?
    var publishedAt: Date?
    var paywallHint: String?
    /// 正文中的视频播放器 HTML（video / 视频 iframe），在 sanitize 之后插入阅读器。
    var videoHTML: String? = nil
    /// 正文并非来自原文页时的说明（例如 cnBeta TLS 异常回退到 RSS 摘要）。
    var fallbackNote: String? = nil
}
