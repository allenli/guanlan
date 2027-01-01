import Foundation

/// 首次启动时内置的分类与新闻源。
/// 内置源使用固定 UUID，便于升级版本时保留用户的阅读状态。
enum SeedData {
    // MARK: 固定 UUID

    enum CategoryID {
        static let tech = UUID(uuidString: "A1000000-0000-4000-8000-000000000001")!
        static let finance = UUID(uuidString: "A1000000-0000-4000-8000-000000000002")!
        static let world = UUID(uuidString: "A1000000-0000-4000-8000-000000000003")!
        static let knowledge = UUID(uuidString: "A1000000-0000-4000-8000-000000000004")!
        static let security = UUID(uuidString: "A1000000-0000-4000-8000-000000000006")!

        /// v1.3 曾使用的「综合」分类；v1.4 默认源调整后移除。
        static let retiredComprehensive = UUID(uuidString: "A1000000-0000-4000-8000-000000000005")!
    }

    enum SourceID {
        // v1 内置源
        static let cnbeta = UUID(uuidString: "B1000000-0000-4000-8000-000000000001")!
        static let caixin = UUID(uuidString: "B1000000-0000-4000-8000-000000000002")!
        static let zaobao = UUID(uuidString: "B1000000-0000-4000-8000-000000000003")!
        static let wsj = UUID(uuidString: "B1000000-0000-4000-8000-000000000004")!
        static let wsjChinese = UUID(uuidString: "B1000000-0000-4000-8000-000000000005")!
        static let ftChinese = UUID(uuidString: "B1000000-0000-4000-8000-000000000006")!
        static let wikipedia = UUID(uuidString: "B1000000-0000-4000-8000-000000000007")!

        // v1.4 保留的小众 / 技术新增源
        static let infoq = UUID(uuidString: "B1000000-0000-4000-8000-000000000011")!
        static let solidot = UUID(uuidString: "B1000000-0000-4000-8000-000000000013")!
        static let appinn = UUID(uuidString: "B1000000-0000-4000-8000-000000000014")!

        // v1.4 新版自动加入的小众 / 优质科技源
        static let lobsters = UUID(uuidString: "B1000000-0000-4000-8000-000000000015")!
        static let arsTechnica = UUID(uuidString: "B1000000-0000-4000-8000-000000000016")!
        static let mitTechReview = UUID(uuidString: "B1000000-0000-4000-8000-000000000017")!
        static let ieeeSpectrum = UUID(uuidString: "B1000000-0000-4000-8000-000000000018")!
        static let qbitai = UUID(uuidString: "B1000000-0000-4000-8000-000000000019")!

        // v1.5 安全分类
        static let cisa = UUID(uuidString: "B1000000-0000-4000-8000-000000000020")!
        static let krebs = UUID(uuidString: "B1000000-0000-4000-8000-000000000021")!
        static let darkReading = UUID(uuidString: "B1000000-0000-4000-8000-000000000022")!
        static let sansISC = UUID(uuidString: "B1000000-0000-4000-8000-000000000023")!
        static let exploitDB = UUID(uuidString: "B1000000-0000-4000-8000-000000000024")!
        static let freebuf = UUID(uuidString: "B1000000-0000-4000-8000-000000000025")!

        // v1.6 系统 / 数据库 / 中间件 / Java / 教育 / 国产化 安全源
        static let msrc = UUID(uuidString: "B1000000-0000-4000-8000-000000000026")!
        static let ubuntuSecurity = UUID(uuidString: "B1000000-0000-4000-8000-000000000027")!
        static let debianSecurity = UUID(uuidString: "B1000000-0000-4000-8000-000000000028")!
        static let jenkinsSecurity = UUID(uuidString: "B1000000-0000-4000-8000-000000000029")!
        static let secrssVulnerability = UUID(uuidString: "B1000000-0000-4000-8000-000000000030")!
        static let fullDisclosure = UUID(uuidString: "B1000000-0000-4000-8000-000000000031")!
        static let cernetGuilin = UUID(uuidString: "B1000000-0000-4000-8000-000000000032")!

        // Tomcat 专项安全源
        static let tomcatOfficial = UUID(uuidString: "B1000000-0000-4000-8000-000000000033")!
        static let tomcatNVD = UUID(uuidString: "B1000000-0000-4000-8000-000000000034")!

        // 英文维基百科精选（排在中文维基百科之前）
        static let wikipediaEnglish = UUID(uuidString: "B1000000-0000-4000-8000-000000000035")!
    }

    /// v1.3 默认源的 UUID，v1.4 从默认列表移除并从旧资料库清理。
    static let retiredSourceIDs: [UUID] = [
        UUID(uuidString: "B1000000-0000-4000-8000-000000000008")!, // 腾讯新闻
        UUID(uuidString: "B1000000-0000-4000-8000-000000000009")!, // 中国新闻网
        UUID(uuidString: "B1000000-0000-4000-8000-000000000010")!, // 界面新闻
        UUID(uuidString: "B1000000-0000-4000-8000-000000000012")!  // 微博热搜
    ]

    // MARK: 分类

    static var categories: [NewsCategory] {
        [
            NewsCategory(id: CategoryID.tech, name: "科技", symbol: "cpu", accentHex: "#0A84FF", sortOrder: 0),
            NewsCategory(id: CategoryID.finance, name: "财经", symbol: "chart.line.uptrend.xyaxis", accentHex: "#30D158", sortOrder: 1),
            NewsCategory(id: CategoryID.world, name: "国际", symbol: "globe.asia.australia", accentHex: "#FF9F0A", sortOrder: 2),
            NewsCategory(id: CategoryID.knowledge, name: "百科", symbol: "books.vertical", accentHex: "#BF5AF2", sortOrder: 3),
            NewsCategory(id: CategoryID.security, name: "安全", symbol: "shield.lefthalf.filled", accentHex: "#FF453A", sortOrder: 4)
        ]
    }

    // MARK: 内置新闻源

    static func sources(now: Date = Date()) -> [NewsSource] {
        baseSources(now: now) + catalogAddedSources(now: now)
    }

    /// v1.3 / v1.4 新增且保留的内置源。
    static func catalogAddedSources(now: Date = Date()) -> [NewsSource] {
        [
            NewsSource(
                id: SourceID.wikipediaEnglish,
                name: "Wikipedia · Featured",
                homepage: "https://en.wikipedia.org/wiki/Main_Page",
                feedURL: "https://en.wikipedia.org/w/api.php?action=featuredfeed&feedformat=atom&feed=featured",
                alternateFeedURLs: [
                    "https://en.wikipedia.org/w/index.php?title=Special:RecentChanges&feed=atom"
                ],
                kind: .feed,
                categoryID: CategoryID.knowledge,
                language: "en",
                notes: "English Wikipedia official Atom featured feed (CC BY-SA 4.0). Featured articles, lists and pictures from the English Wikipedia.",
                accentHex: "#636466",
                symbol: "books.vertical",
                isBuiltIn: true,
                htmlFallbackEnabled: false,
                maxItems: 60,
                sortOrder: 6,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.infoq,
                name: "InfoQ 中文",
                homepage: "https://www.infoq.cn/",
                feedURL: "https://www.infoq.cn/feed",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.tech,
                language: "zh-Hans",
                notes: "InfoQ 中文官方 RSS，面向软件架构、AI、工程实践与技术趋势，适合技术阅读。",
                accentHex: "#0891B2",
                symbol: "chevron.left.forwardslash.chevron.right",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 60,
                sortOrder: 8,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.solidot,
                name: "奇客 Solidot",
                homepage: "https://www.solidot.org/",
                feedURL: "https://www.solidot.org/index.rss",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.tech,
                language: "zh-Hans",
                notes: "小众独立科技媒体 Solidot 官方 RSS，提供简洁的科技情报与科学新闻。正文一般不含新闻配图，页面小图标会被过滤，适合安静阅读。",
                accentHex: "#22C55E",
                symbol: "terminal",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 40,
                sortOrder: 9,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.appinn,
                name: "小众软件",
                homepage: "https://www.appinn.com/",
                feedURL: "https://www.appinn.com/feed/",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.tech,
                language: "zh-Hans",
                notes: "小众软件官方 RSS，专注独立、实用的小众工具与应用介绍，适合作为科技阅读的补充。",
                accentHex: "#8B5CF6",
                symbol: "app.badge",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 40,
                sortOrder: 10,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.lobsters,
                name: "Lobsters",
                homepage: "https://lobste.rs/",
                feedURL: "https://lobste.rs/rss",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.tech,
                language: "en",
                notes: "Lobsters 社区官方 RSS。由工程师投票筛选的技术链接社区，偏编程、系统、安全与开源，是英文技术圈公认的小众高质量信息源。",
                accentHex: "#E4572E",
                symbol: "text.bubble",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 50,
                sortOrder: 11,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.arsTechnica,
                name: "Ars Technica",
                homepage: "https://arstechnica.com/",
                feedURL: "https://feeds.arstechnica.com/arstechnica/index",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.tech,
                language: "en",
                notes: "Ars Technica 官方 RSS。长期深耕软件、硬件、科学与互联网政策的科技媒体，以技术细节和深度报道著称。",
                accentHex: "#FF4E00",
                symbol: "flask",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 60,
                sortOrder: 12,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.mitTechReview,
                name: "MIT 科技评论",
                homepage: "https://www.technologyreview.com/",
                feedURL: "https://www.technologyreview.com/feed/",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.tech,
                language: "en",
                notes: "MIT Technology Review 官方 RSS。关注前沿科技、AI、生物科技与气候技术，适合作为严肃科技阅读来源。",
                accentHex: "#E50000",
                symbol: "atom",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 30,
                sortOrder: 13,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.ieeeSpectrum,
                name: "IEEE Spectrum",
                homepage: "https://spectrum.ieee.org/",
                feedURL: "https://spectrum.ieee.org/customfeeds/feed/all-topics/rss",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.tech,
                language: "en",
                notes: "IEEE Spectrum 官方 RSS。IEEE 旗下工程科技媒体，面向工程师与研究者，覆盖芯片、机器人、能源、通信与生物医学工程。",
                accentHex: "#00629B",
                symbol: "waveform.path.ecg",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 40,
                sortOrder: 14,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.qbitai,
                name: "量子位 · QbitAI",
                homepage: "https://www.qbitai.com/",
                feedURL: "https://www.qbitai.com/feed",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.tech,
                language: "zh-Hans",
                notes: "量子位官方 RSS。中文 AI 垂直媒体，追踪大模型、具身智能、AI 芯片与前沿研究动态，适合作为中文 AI 技术新闻来源。",
                accentHex: "#6366F1",
                symbol: "brain.head.profile",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 40,
                sortOrder: 15,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.cisa,
                name: "CISA 网络安全公告",
                homepage: "https://www.cisa.gov/news-events/cybersecurity-advisories",
                feedURL: "https://www.cisa.gov/cybersecurity-advisories/all.xml",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.security,
                language: "en",
                notes: "美国 CISA 官方网络安全公告 RSS，收录已知被利用漏洞、ICS 工控安全公告与安全提醒，适合作为漏洞与攻击面的权威信息源。",
                accentHex: "#005288",
                symbol: "shield.lefthalf.filled",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 80,
                sortOrder: 16,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.krebs,
                name: "Krebs on Security",
                homepage: "https://krebsonsecurity.com/",
                feedURL: "https://krebsonsecurity.com/feed/",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.security,
                language: "en",
                notes: "资深安全记者 Brian Krebs 的独立调查博客，深入报道网络犯罪、勒索软件、数据泄露与黑产链条，安全社区公认的高质量信源。",
                accentHex: "#B91C1C",
                symbol: "magnifyingglass.circle",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 30,
                sortOrder: 17,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.darkReading,
                name: "Dark Reading",
                homepage: "https://www.darkreading.com/",
                feedURL: "https://www.darkreading.com/rss.xml",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.security,
                language: "en",
                notes: "Dark Reading 官方 RSS，老牌企业安全媒体，覆盖攻击事件、数据泄露、云安全、身份安全与安全运营。",
                accentHex: "#7C3AED",
                symbol: "newspaper",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 50,
                sortOrder: 18,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.sansISC,
                name: "SANS ISC",
                homepage: "https://isc.sans.edu/",
                feedURL: "https://isc.sans.edu/rssfeed.xml",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.security,
                language: "en",
                notes: "SANS Internet Storm Center 官方 RSS，安全研究者与运维人员记录的实时攻击、扫描与漏洞利用观察。",
                accentHex: "#0F766E",
                symbol: "exclamationmark.shield",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 30,
                sortOrder: 19,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.exploitDB,
                name: "Exploit-DB",
                homepage: "https://www.exploit-db.com/",
                feedURL: "https://www.exploit-db.com/rss.xml",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.security,
                language: "en",
                notes: "Offensive Security 维护的 Exploit-DB 官方 RSS，发布公开漏洞利用与 PoC，适合跟踪实际在野攻击面。仅作安全研究与防御参考。",
                accentHex: "#DC2626",
                symbol: "terminal",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 60,
                sortOrder: 20,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.freebuf,
                name: "FreeBuf 网络安全",
                homepage: "https://www.freebuf.com/",
                feedURL: "https://www.freebuf.com/feed",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.security,
                language: "zh-Hans",
                notes: "FreeBuf 官方 RSS，中文网络安全行业门户，覆盖漏洞分析、攻防技术、安全事件与行业动态。",
                accentHex: "#16A34A",
                symbol: "shield",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 40,
                sortOrder: 21,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.msrc,
                name: "Microsoft 安全更新指南",
                homepage: "https://msrc.microsoft.com/update-guide/",
                feedURL: "https://api.msrc.microsoft.com/update-guide/rss",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.security,
                language: "en",
                notes: "Microsoft MSRC 官方 Security Update Guide RSS，覆盖 Windows Server、SQL Server、Office 等微软产品漏洞；官方全量条目较多，客户端按最新 100 条截断。CVE 详情页为前端应用，阅读模式展示 RSS 中的官方摘要。",
                accentHex: "#0078D4",
                symbol: "pc",
                isBuiltIn: true,
                htmlFallbackEnabled: false,
                maxItems: 100,
                sortOrder: 22,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.ubuntuSecurity,
                name: "Ubuntu 安全公告",
                homepage: "https://ubuntu.com/security/notices",
                feedURL: "https://ubuntu.com/security/notices/rss.xml",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.security,
                language: "en",
                notes: "Ubuntu 官方 USN 安全公告 RSS，适合跟踪 Linux 内核、系统组件与开源软件漏洞。",
                accentHex: "#E95420",
                symbol: "terminal",
                isBuiltIn: true,
                htmlFallbackEnabled: false,
                maxItems: 60,
                sortOrder: 23,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.debianSecurity,
                name: "Debian 安全公告",
                homepage: "https://www.debian.org/security/",
                feedURL: "https://www.debian.org/security/dsa",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.security,
                language: "en",
                notes: "Debian 官方 DSA 安全公告（RDF/RSS），覆盖 Debian 系统组件与服务端软件漏洞。",
                accentHex: "#A81D33",
                symbol: "terminal",
                isBuiltIn: true,
                htmlFallbackEnabled: false,
                maxItems: 60,
                sortOrder: 24,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.jenkinsSecurity,
                name: "Jenkins 安全公告",
                homepage: "https://www.jenkins.io/security/",
                feedURL: "https://www.jenkins.io/security/advisories/rss.xml",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.security,
                language: "en",
                notes: "Jenkins 官方安全公告 RSS，覆盖 Jenkins 核心与插件中的 Java 生态漏洞、XSS、反序列化与权限问题。",
                accentHex: "#D33833",
                symbol: "gearshape.2",
                isBuiltIn: true,
                htmlFallbackEnabled: false,
                maxItems: 60,
                sortOrder: 25,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.secrssVulnerability,
                name: "安全内参 · 漏洞",
                homepage: "https://www.secrss.com/articles?tag=%E6%BC%8F%E6%B4%9E",
                feedURL: nil,
                alternateFeedURLs: [],
                kind: .html,
                categoryID: CategoryID.security,
                language: "zh-Hans",
                notes: "安全内参「漏洞」栏目网页智能解析，提供中文漏洞预警、在野利用与国产化软件安全通告，适合关注数据库、中间件与行业应用漏洞。",
                accentHex: "#B45309",
                symbol: "exclamationmark.triangle",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 40,
                sortOrder: 26,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.fullDisclosure,
                name: "Full Disclosure",
                homepage: "https://seclists.org/fulldisclosure/",
                feedURL: "https://seclists.org/rss/fulldisclosure.rss",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.security,
                language: "en",
                notes: "Full Disclosure 公开漏洞披露邮件列表 RSS，覆盖操作系统、数据库、中间件与 Java 组件；内容来自研究者，需自行判断真实性。",
                accentHex: "#7F1D1D",
                symbol: "envelope.open",
                isBuiltIn: true,
                htmlFallbackEnabled: false,
                maxItems: 60,
                sortOrder: 27,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.cernetGuilin,
                name: "CERNET 桂林节点 · 高校安全预警",
                homepage: "http://www.nc.gxnu.edu.cn/wlaq/list1.htm",
                feedURL: nil,
                alternateFeedURLs: [],
                kind: .html,
                categoryID: CategoryID.security,
                language: "zh-Hans",
                notes: "CERNET 桂林主节点 / 广西师范大学网络信息中心发布的网络安全预警，面向高校信息化场景，涵盖 Linux、Java、PHP、nginx 等系统与中间件漏洞。",
                accentHex: "#0E7490",
                symbol: "graduationcap",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 30,
                sortOrder: 28,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.tomcatOfficial,
                name: "Apache Tomcat 官方安全公告",
                homepage: "https://tomcat.apache.org/security.html",
                feedURL: "https://tomcat.apache.org/security-11.html",
                alternateFeedURLs: [],
                kind: .tomcatOfficial,
                categoryID: CategoryID.security,
                language: "en",
                notes: "Apache Tomcat 官方 Security 页面解析，覆盖当前 11.x 与 10.x 分支的 CVE、严重级别、受影响版本与修复版本。页面无 RSS，客户端按官方分节解析。",
                accentHex: "#F8DC75",
                symbol: "server.rack",
                isBuiltIn: true,
                htmlFallbackEnabled: false,
                maxItems: 120,
                sortOrder: 29,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.tomcatNVD,
                name: "Tomcat 漏洞 · NVD",
                homepage: "https://nvd.nist.gov/vuln/search/results?query=Apache+Tomcat",
                feedURL: nil,
                alternateFeedURLs: [],
                kind: .nvdTomcat,
                categoryID: CategoryID.security,
                language: "en",
                notes: "NIST NVD 公开 API 的 Apache Tomcat 关键字检索，覆盖历史 CVE、英文描述与发布/修改时间，作为官方页面之外的独立漏洞数据源。",
                accentHex: "#64748B",
                symbol: "magnifyingglass",
                isBuiltIn: true,
                htmlFallbackEnabled: false,
                maxItems: 60,
                sortOrder: 30,
                createdAt: now,
                updatedAt: now
            )
        ]
    }

    // MARK: 最初的 7 个内置源

    private static func baseSources(now: Date) -> [NewsSource] {
        [
            NewsSource(
                id: SourceID.cnbeta,
                name: "cnBeta 科技资讯",
                homepage: "https://www.cnbeta.com.tw",
                feedURL: "https://www.cnbeta.com.tw/",
                alternateFeedURLs: [
                    "https://cnbeta.com.tw/",
                    "https://rss.cnbeta.com.tw/",
                    "https://www.msn.cn/zh-cn/channel/source/cnBeta.COM/sr-vid-yigrey3aqwvu8msgcwqkicf3gvj43va4rtcwf4wgrgici2gi2eps"
                ],
                kind: .hybrid,
                categoryID: CategoryID.tech,
                language: "zh-Hans",
                notes: "优先直连 www.cnbeta.com.tw；若 TLS 握手异常自动切换 cnbeta.com.tw 备用域名，再回退官方 RSS 与 MSN 节点。",
                accentHex: "#E11D48",
                symbol: "cpu",
                isBuiltIn: true,
                htmlFallbackEnabled: false,
                maxItems: 200,
                sortOrder: 0,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.caixin,
                name: "财新网",
                homepage: "https://www.caixin.com/",
                feedURL: nil,
                alternateFeedURLs: [],
                kind: .html,
                categoryID: CategoryID.finance,
                language: "zh-Hans",
                notes: "财新网公开首页，客户端通过智能列表解析获取公开报道。财新多数深度报道需订阅，阅读器只展示公开内容，不绕过付费限制。",
                accentHex: "#0EA5E9",
                symbol: "newspaper",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 100,
                sortOrder: 1,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.zaobao,
                name: "联合早报",
                homepage: "https://www.zaobao.com/",
                feedURL: nil,
                alternateFeedURLs: [],
                kind: .html,
                categoryID: CategoryID.world,
                language: "zh-Hans",
                notes: "新加坡《联合早报》中国版首页，覆盖中国、东南亚与国际时事。部分深度内容需订阅。",
                accentHex: "#F59E0B",
                symbol: "globe.asia.australia",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 100,
                sortOrder: 2,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.wsj,
                name: "华尔街日报 · WSJ",
                homepage: "https://www.wsj.com/",
                feedURL: "https://feeds.content.dowjones.io/public/rss/RSSWorldNews",
                alternateFeedURLs: [
                    "https://feeds.content.dowjones.io/public/rss/RSSOpinion",
                    "https://feeds.content.dowjones.io/public/rss/WSJcomUSBusiness",
                    "https://feeds.content.dowjones.io/public/rss/RSSMarketsMain",
                    "https://feeds.content.dowjones.io/public/rss/RSSWSJD"
                ],
                kind: .feed,
                categoryID: CategoryID.finance,
                language: "en",
                notes: "道琼斯官方公开 RSS（World News / Opinion / Business / Markets）。WSJ 多数文章需订阅，客户端仅展示 RSS 公开摘要并标记为付费内容，可跳转原文阅读。",
                accentHex: "#1F2937",
                symbol: "building.columns",
                isBuiltIn: true,
                htmlFallbackEnabled: false,
                maxItems: 120,
                sortOrder: 3,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.wsjChinese,
                name: "华尔街日报中文网",
                homepage: "https://cn.wsj.com/zh-hans",
                feedURL: "https://cn.wsj.com/zh-hans/rss",
                alternateFeedURLs: [],
                kind: .feed,
                categoryID: CategoryID.finance,
                language: "zh-Hans",
                notes: "华尔街日报中文网官方中文 RSS。站点有 JS/反爬校验，URLSession 请求返回 401 时自动改用隐藏 WebKit 浏览器引擎加载，无需手动配置。",
                accentHex: "#334155",
                symbol: "building.columns",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 100,
                sortOrder: 4,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.ftChinese,
                name: "FT 中文网",
                homepage: "https://www.ftchinese.com/",
                feedURL: "https://www.ftchinese.com/rss/feed",
                alternateFeedURLs: [
                    "https://www.ftchinese.com/rss/news"
                ],
                kind: .feed,
                categoryID: CategoryID.finance,
                language: "zh-Hans",
                notes: "FT 中文网官方 RSS。部分文章需付费订阅，客户端展示公开摘要并尊重内容版权。该域名在部分网络环境不可达，可配置代理后使用。",
                accentHex: "#990F3D",
                symbol: "chart.bar.doc.horizontal",
                isBuiltIn: true,
                htmlFallbackEnabled: true,
                maxItems: 120,
                sortOrder: 5,
                createdAt: now,
                updatedAt: now
            ),
            NewsSource(
                id: SourceID.wikipedia,
                name: "维基百科 · 精选",
                homepage: "https://zh.wikipedia.org/wiki/Wikipedia:%E9%A6%96%E9%A1%B5",
                feedURL: "https://zh.wikipedia.org/w/api.php?action=featuredfeed&feedformat=atom&feed=featured",
                alternateFeedURLs: [
                    "https://zh.wikipedia.org/w/index.php?title=Special:RecentChanges&feed=atom"
                ],
                kind: .feed,
                categoryID: CategoryID.knowledge,
                language: "zh-Hans",
                notes: "维基百科中文版官方 Atom 精选内容（CC BY-SA 4.0）。该域名在部分网络环境不可达，可配置代理后使用。",
                accentHex: "#636466",
                symbol: "books.vertical",
                isBuiltIn: true,
                htmlFallbackEnabled: false,
                maxItems: 60,
                sortOrder: 7,
                createdAt: now,
                updatedAt: now
            )
        ]
    }

    /// 内置源被删除后用于「恢复内置源」。
    static func missingBuiltIns(existing: [NewsSource]) -> [NewsSource] {
        let existingIDs = Set(existing.map(\.id))
        return sources().filter { !existingIDs.contains($0.id) }
    }

    /// 旧资料库升级时自动补齐的新增内置源。
    static func missingCatalogAddedSources(existing: [NewsSource]) -> [NewsSource] {
        let existingIDs = Set(existing.map(\.id))
        return catalogAddedSources().filter { !existingIDs.contains($0.id) }
    }
}
