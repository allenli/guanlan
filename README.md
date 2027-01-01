# 观澜 · 本地新闻聚合阅读器

> 原生 macOS 新闻聚合客户端 · Swift 6 + SwiftUI + WKWebView · 无第三方依赖 · 数据全部保存在本机

观澜是一个面向 macOS 的本地新闻阅读器。它把 cnBeta、财新网、联合早报、华尔街日报、FT 中文网、维基百科等权威来源聚合到一个安静的三栏阅读界面中，支持订阅源自动发现、可用性检测、分类维护、搜索、收藏、已读同步与沉浸式阅读模式。

> 作者：Allen · [@allenli](https://github.com/allenli) · 许可证：[Apache License 2.0](LICENSE) · [隐私说明](PRIVACY.md) · [安全策略](SECURITY.md) · [参与贡献](CONTRIBUTING.md)

![观澜主界面](docs/screenshots/main.jpg)

> 截图中的新闻标题、图片与商标归原媒体及作者所有，仅用于展示界面，不随本项目的 Apache-2.0 许可授权。

## 界面风格：克制的阅读界面

v1.2 对界面做了一次明显的减法：保留磷光强调色、等宽读数、状态灯与温暖纸面，但刻意压低装饰密度，把界面重新交还给新闻阅读：

- **单层顶部栏**：品牌、全局搜索、同步状态与刷新 / 添加源 / 设置集中在一条 52pt 顶栏中，下面是完整可用的阅读面积，没有第二层工具栏或底部状态栏。
- **安静侧栏**：只保留阅读列表、分类与订阅源；订阅源以健康状态灯和未读数量标示，不再堆叠读数卡、流量图或重复统计。
- **简洁信息流**：每条文章只有来源 · 时间 · 标题 · 摘要 · 缩略图与未读点；移除序号、READ 标签、卡片边框和多余色块，滚动与扫读更轻。
- **阅读优先的阅读器**：文章头部压缩为一行元信息 + 大标题 + 一排轻量操作；正文放在纸上，阅读卡片尽量占满剩余空间，底部不再有第二套状态栏。阅读进度以标题区底部的细线呈现。
- **克制配色**：深色界面 + 暖纸色正文卡片；荧光绿 / 琥珀 / 冰蓝三套强调色可在 **设置 › 外观 › 强调色** 中切换；浅色与深色系统外观都完整适配。
- **专注细节**：无边框窗口、保留红绿灯、背景拖动、侧栏折叠（⌥⌘S）、阅读器内上一 / 下一篇、原生菜单与快捷键。

## 目录

- [功能特性](#功能特性)
- [界面风格](#界面风格克制的阅读界面)
- [内置新闻源](#内置新闻源)
- [快速开始](#快速开始)
- [使用说明](#使用说明)
- [架构设计](#架构设计)
- [网络限制与版权说明](#网络限制与版权说明)
- [开发、测试与调试](#开发测试与调试)
- [已知限制](#已知限制)
- [界面预览](#界面预览)
- [目录结构](#目录结构)
- [贡献与社区](#贡献与社区)
- [隐私与许可](#隐私与许可)

## 功能特性

### 多源聚合与源管理

- **31 个内置新闻源**：cnBeta、财新网、联合早报、华尔街日报（英文）、华尔街日报中文网、FT 中文网、Wikipedia · Featured（英文维基百科）、中文维基百科精选、InfoQ 中文、奇客 Solidot、小众软件、Lobsters、Ars Technica、MIT 科技评论、IEEE Spectrum、量子位，以及独立的**安全分类**（CISA、Krebs on Security、Dark Reading、SANS ISC、Exploit-DB、FreeBuf、Microsoft MSRC、Ubuntu、Debian、Jenkins、安全内参·漏洞、Full Disclosure、CERNET 高校安全预警、Apache Tomcat 官方公告、Tomcat NVD）。
- **订阅源自动发现**：粘贴站点首页即可自动读取页面声明的 RSS / Atom，并并发探测 `/feed`、`/rss.xml`、`/backend.php?op=rss` 等常见订阅路径；没有订阅源时，可直接使用内置的「网页智能解析」。
- **灵活的手工维护**：添加、编辑、删除、启用 / 停用订阅源，设置名称、主页、订阅地址、分类、每次最多文章数与备注；支持恢复被删除的内置源。
- **分类维护**：新建、重命名、换图标 / 换颜色、删除分类；删除分类时新闻源自动移到「未分类」。
- **源健康看板**：为每个源记录在线 / 响应缓慢 / 无法连接 / 受限状态、响应耗时、HTTP 状态、最近成功时间、最新文章时间与自动降级情况。

### 智能抓取与容错

- **解析格式**：RSS 2.0、Atom、RSS 1.0 / RDF；自动处理命名空间、CDATA、`content:encoded`、`media:content` 等字段。
- **正文提取**：类 Readability 的段落投票算法，结合 `article` / `main` / 正文容器特征、链接密度、JSON-LD `articleBody`、相关阅读 / 分享栏剔除，生成干净的阅读 HTML。
- **网页列表解析**：优先使用语义化 `<article>` 卡片，其次对锚点做文章 URL 打分、日期识别、配图 / 摘要提取、图片与摘要去重，适配没有 RSS 的站点（财新、联合早报）。
- **多线路与降级**：同一源可配置主订阅地址与多个备用地址；订阅源失败时自动降级到网页解析；同一域名被判定为网络不可达后跳过同域备用地址，避免无谓等待。
- **网络适配**：跟随系统代理，或手动配置 HTTP / HTTPS / SOCKS5 代理（支持用户名密码）、自定义 User-Agent、超时、重试、并发数与 TLS 选项；可识别人机验证页与常见 HTTP 错误并给出建议。
- **编码处理**：BOM、Content-Type、XML 声明与 meta charset 多重探测，兼容 UTF-8 / GB18030 / Big5。
- **软失败识别**：识别「HTTP 200 但跳转到无关站点」与订阅源停更（最新文章超过 7 天自动标记为「响应缓慢 — 可能停更」）。

### 阅读体验

- **简洁三栏布局**：侧栏（阅读 / 分类 / 订阅源）+ 信息流 + 阅读器；支持窗口缩放、侧栏折叠（⌥⌘S）、背景拖动窗口与原生右键菜单。
- **双击标题栏放大**：双击自定义顶部栏空白处，窗口放大到当前屏幕可见区域（保留菜单栏与 Dock，不进入全屏），再次双击恢复原尺寸。
- **Dock 重开窗口**：关闭最后一个主窗口后，点击 Dock 图标或重新打开应用会恢复主窗口，不会出现只有菜单栏、没有窗口的状态。
- **清晰信息流**：未读圆点、来源色标、相对时间、付费标签、摘要、缩略图、收藏星标；未读加粗、已读淡出。
- **筛选与搜索**：全部 / 未读 / 收藏 / 今日更新；按分类、按源筛选；标题、摘要、作者、来源、标签全文搜索（空格分词、全部命中）；按最新发布 / 最早发布 / 最近抓取 / 按来源排序。
- **收藏与已读**：打开文章约 1.2 秒后自动标为已读（可关闭），支持手动标记、一键全部已读、收藏；状态持久化。
- **浏览器引擎回退**：WSJ 中文等带 JS 反爬的源在 URLSession 被 401/403 拦截时，自动通过隐藏 WKWebView 以浏览器方式加载 RSS/页面。
- **受限来源处理**：WSJ 等硬付费源不自动抓取全文；Wikipedia、华尔街日报中文网等有访问限制的来源直接保留订阅内容，不再弹出 401/403/人机验证错误。FT 中文网可访问时自动提取公开正文与配图，仅在订阅墙处停止。
- **视频与静音**：阅读模式自动保留文章内视频和视频 iframe；两种模式首次播放默认静音，用户点击播放后可正常使用播放器音量控制，不会被强制锁在静音状态。
- **阅读模式**：正文抽取后重新排版，并自动保留原页面配图（首发大图、懒加载图片与图注）；图片请求携带来源站 origin Referer，兼容量子位等防盗链图床；支持纸白 / 护眼 / 夜间三种主题、黑体 / 宋体、字号 13–26、三档行距、正文宽度调节；正文中的链接默认在浏览器打开。
- **英文默认中英对照**：英文文章进入阅读模式后自动翻译为简体中文，以中英对照方式显示，完整保留英文原文、图片与段落结构；可一键切回纯英文。使用 macOS 系统 Translation 框架，需要 macOS 15+ 与系统翻译语言包。
- **原网页模式**：一键切换为原始网页，加载失败时给出网络排查提示。
- **原文跳转**：工具栏、键盘快捷键、右键菜单均可打开原文或复制链接。
- **桌面快捷键**：刷新 `⌘R`、搜索 `⌘F`、全部已读 `⇧⌘A`、添加源 `⇧⌘N`、源管理 `⇧⌘M`、诊断 `⌥⌘D`、上下篇 `⌘[` / `⌘]`、收藏 `⌘D`、切换阅读 / 原网页 `⇧⌘P` 等。
- **首次启动引导**：无选中文章时显示安静的欢迎页，包含内置源状态、快捷键与隐私说明。

### 本地优先

- 新闻源、分类、文章、已读 / 收藏状态、设置均保存在 `~/Library/Application Support/Guanlan/library.json`，原子写入、防抖保存；不联网同步，不上报任何阅读行为。
- 支持在设置中查看资料库路径、在 Finder 中显示、立即保存。
- 自动清理超过保留期限的未收藏文章，并为每个源保留文章数量上限。

## 内置新闻源

> 内置地址经过真实网络实测（2026-11-26，中国大陆直连环境）。观澜会在启动时自动检测可用性，并在侧栏以圆点颜色与诊断面板展示结果。

| 来源 | 分类 | 抓取方式 | 当前环境状态 | 说明 |
|------|------|---------|--------------|------|
| cnBeta 科技资讯 | 科技 | 优先直连：`https://www.cnbeta.com.tw/` / `https://cnbeta.com.tw/`；回退 RSS / MSN 频道 | ✅ 在线（网页直连） | 直连时读取官网列表、正文与配图；主域 TLS 异常会自动切换无 www 备用域名，再回退官方 RSS（无配图）与 MSN 节点 |
| 财新网 | 财经 | 网页智能解析：`https://www.caixin.com/` | ✅ 在线 | 无官方 RSS；列表页智能解析 70+ 篇公开文章；深度报道需订阅，阅读器仅展示公开段落并标注付费墙 |
| 联合早报 | 国际 | 网页智能解析：`https://www.zaobao.com/` | ✅ 在线 | 无官方 RSS；首页 `article` 卡片解析，含配图与日期；部分内容需订阅 |
| 华尔街日报 · WSJ | 财经 | 官方 RSS：`https://feeds.content.dowjones.io/public/rss/RSSWorldNews`（另有 Opinion / Business / Markets 备用） | ✅ 在线 | 旧域名 `feeds.a.dj.com` 已于 2025-01 停更；新地址为道琼斯官方 feed，内容新鲜、含配图。客户端将 WSJ 文章标记为付费内容 |
| 华尔街日报中文网 | 财经 | 官方 RSS：`https://cn.wsj.com/zh-hans/rss`；WebKit 浏览器回退 | ✅ 在线 | 官方中文 RSS 有 JS/反爬校验；URLSession 401 时自动用隐藏 WKWebView 加载，无需手动代理 |
| FT 中文网 | 财经 | 官方 RSS：`https://www.ftchinese.com/rss/feed`；文章页智能提取 + 备用主域 | ✅ 在线 | 官方 RSS 获取列表；www 主域 TLS 异常时自动切换 `ftchinese.com` / `m.ftchinese.com` 提取公开正文与配图，订阅墙后停止 |
| Wikipedia · Featured | 百科 | 官方 Atom：`https://en.wikipedia.org/w/api.php?action=featuredfeed&feedformat=atom&feed=featured` | ✅ 在线 | English Wikipedia 官方精选 feed，排在中文维基百科之前；英文标题保持英文，正文按英中翻译规则自动中英对照（CC BY-SA 4.0） |
| 维基百科 · 精选 | 百科 | 官方 Atom：`https://zh.wikipedia.org/w/api.php?action=featuredfeed&feedformat=atom&feed=featured` | ❌ 当前网络不可达 | Wikimedia 域名在当前环境被阻断；配置代理后可用（内容 CC BY-SA 4.0） |
| InfoQ 中文 | 科技 | 官方 RSS：`https://www.infoq.cn/feed` | ✅ 在线 | 官方 RSS；RSS description 仅为「点击查看原文」，已从摘要中过滤；阅读模式抓取全文与图片 |
| 奇客 Solidot | 科技 | 官方 RSS：`https://www.solidot.org/index.rss` | ✅ 在线 | 小众独立科技媒体，20 条/次；正文通常不含新闻配图，页面小图标已在阅读模式中过滤 |
| 小众软件 | 科技 | 官方 RSS：`https://www.appinn.com/feed/` | ✅ 在线 | 小众工具与应用介绍，10 条/次；适合作为科技阅读补充 |
| Lobsters | 科技 | 官方 RSS：`https://lobste.rs/rss` | ✅ 在线 | 工程师投票筛选的技术链接社区，25 条/次；偏编程、系统、安全与开源，是英文技术圈公认的小众高质量信息源 |
| Ars Technica | 科技 | 官方 RSS：`https://feeds.arstechnica.com/arstechnica/index` | ✅ 在线 | 长期深耕软件、硬件、科学与互联网政策的科技媒体，20 条/次，以技术细节与深度报道著称 |
| MIT 科技评论 | 科技 | 官方 RSS：`https://www.technologyreview.com/feed/` | ✅ 在线 | MIT Technology Review 官方 feed，10 条/次；关注前沿科技、AI、生物科技与气候技术 |
| IEEE Spectrum | 科技 | 官方 RSS：`https://spectrum.ieee.org/customfeeds/feed/all-topics/rss` | ✅ 在线 | IEEE 旗下工程科技媒体，20 条/次；覆盖芯片、机器人、能源、通信与生物医学工程。已切换轻量官方 feed，响应约 2–4 秒 |
| 量子位 · QbitAI | 科技 | 官方 RSS：`https://www.qbitai.com/feed` | ✅ 在线 | 中文 AI 垂直媒体，10 条/次；追踪大模型、具身智能、AI 芯片与前沿研究动态 |
| CISA 网络安全公告 | 安全 | 官方 RSS：`https://www.cisa.gov/cybersecurity-advisories/all.xml` | ✅ 在线 | 美国 CISA 官方公告，收录已知被利用漏洞、工控安全公告与安全提醒，30 条/次 |
| Krebs on Security | 安全 | 官方 RSS：`https://krebsonsecurity.com/feed/` | ✅ 在线 | Brian Krebs 的独立安全调查博客，聚焦网络犯罪、勒索软件与黑产 |
| Dark Reading | 安全 | 官方 RSS：`https://www.darkreading.com/rss.xml` | ✅ 在线 | 老牌企业安全媒体，覆盖攻击事件、数据泄露、云安全与安全运营 |
| SANS ISC | 安全 | 官方 RSS：`https://isc.sans.edu/rssfeed.xml` | ✅ 在线 | SANS Internet Storm Center 的实时攻击、扫描与漏洞利用观察 |
| Exploit-DB | 安全 | 官方 RSS：`https://www.exploit-db.com/rss.xml` | ✅ 在线（低频更新） | 公开漏洞利用与 PoC 数据库，适合跟踪实际攻击面；仅作防御与研究参考 |
| FreeBuf 网络安全 | 安全 | 官方 RSS：`https://www.freebuf.com/feed` | ✅ 在线 | 中文网络安全行业门户，覆盖漏洞分析、攻防技术、安全事件与行业动态 |
| Microsoft 安全更新指南 | 安全 | 官方 RSS：`https://api.msrc.microsoft.com/update-guide/rss` | ✅ 在线 | MSRC 官方更新指南，覆盖 Windows Server、SQL Server、Office 等微软产品的 CVE 与补丁 |
| Ubuntu 安全公告 | 安全 | 官方 RSS：`https://ubuntu.com/security/notices/rss.xml` | ✅ 在线 | Ubuntu 官方 USN，跟踪 Linux 内核、系统组件与开源软件漏洞 |
| Debian 安全公告 | 安全 | 官方 RSS：`https://www.debian.org/security/dsa` | ✅ 在线 | Debian 官方 DSA 安全公告，覆盖 Linux 服务端组件 |
| Jenkins 安全公告 | 安全 | 官方 RSS：`https://www.jenkins.io/security/advisories/rss.xml` | ✅ 在线 | Jenkins 核心与插件安全公告，Java 生态与 CI/CD 中间件漏洞 |
| 安全内参 · 漏洞 | 安全 | 网页智能解析：`https://www.secrss.com/articles?tag=漏洞` | ✅ 在线 | 中文漏洞预警与在野利用通告，覆盖国产化软件、数据库、中间件与行业应用 |
| Full Disclosure | 安全 | 官方 RSS：`https://seclists.org/rss/fulldisclosure.rss` | ✅ 在线 | 公开漏洞披露邮件列表，覆盖操作系统、数据库、中间件与 Java 组件 |
| CERNET 桂林节点 · 高校安全预警 | 安全 | 网页智能解析：`http://www.nc.gxnu.edu.cn/wlaq/list1.htm` | ✅ 在线 | 高校信息化安全预警，含 Linux、Java、nginx、PHP 等系统与中间件漏洞 |
| Apache Tomcat 官方安全公告 | 安全 | 官方页面解析：`https://tomcat.apache.org/security-11.html` / `security-10.html` | ✅ 在线 | Apache Tomcat 官方安全页面，按 11.x / 10.x 版本解析 CVE、严重级别、受影响版本与修复版本 |
| Tomcat 漏洞 · NVD | 安全 | NIST NVD API：`keywordSearch=Apache Tomcat` | ✅ 在线 | NIST NVD 的 Tomcat 全量 CVE 检索，作为官方公告之外的独立漏洞数据源 |


> **图片说明**：cnBeta 优先直连官网时，可获取正文与配图；只有直连失败回退 RSS 时没有配图。Solidot 正文通常不含新闻配图，页面上的站点小图标会被过滤。以上是源内容本身的限制，不是图片加载失败。阅读模式的配图功能仍适用于财新、联合早报、WSJ 等提供配图的来源。

### v1.4 默认源调整与小众科技源分析

v1.4 将腾讯新闻、中国新闻网、界面新闻、微博热搜从**默认内置源**中移除；升级时旧资料库中的这些内置源及其缓存文章会被清理。小红书从未内置，其无公开 RSS/API、需登录且反爬较强，本次继续不作为内置源。上述站点仍可通过「添加订阅源」使用公开页面或 RSS 手动添加，客户端不提供绕过登录或风控的线路。

新增的 5 个小众 / 优质科技源均使用官方 RSS，并已真实网络实测：

| 新增源 | 接入方式与实测 | 为什么加入 | 限制与广告处理 |
|--------|----------------|------------|----------------|
| **Lobsters** | 官方 RSS：`https://lobste.rs/rss`，25 条/次 | 工程师社区投票筛选，技术密度高，低噪音，是技术圈公认的小众高质量信源 | 链接指向外部原文；无原生广告，正文走通用过滤 |
| **Ars Technica** | 官方 RSS：`https://feeds.arstechnica.com/arstechnica/index`，20 条/次 | 老牌技术媒体，软件、硬件、科学与互联网政策报道扎实 | 官方 feed 干净；正文过滤推广模块与图片 |
| **MIT 科技评论** | 官方 RSS：`https://www.technologyreview.com/feed/`，10 条/次 | 前沿科技、AI、生物科技与气候技术报道权威 | 部分文章有订阅限制，只展示公开摘要；不绕过付费墙 |
| **IEEE Spectrum** | 官方 RSS：`https://spectrum.ieee.org/customfeeds/feed/all-topics/rss`，28 条/次 | IEEE 官方工程科技媒体，面向工程师与研究者，专业性强 | 服务器响应较慢（10–20 秒），状态可能显示「响应缓慢」；正文广告过滤 |
| **量子位 · QbitAI** | 官方 RSS：`https://www.qbitai.com/feed`，10 条/次 | 中文 AI 垂直媒体，覆盖大模型、具身智能与 AI 芯片，补充中文 AI 视角 | 官方 feed 干净；正文广告与推广模块过滤 |

保留的小众源：**InfoQ 中文**（工程实践）、**奇客 Solidot**（独立科技情报）、**小众软件**（实用工具）。


### 安全分类（v1.6）

新增独立「安全」分类，集中获取漏洞公告、攻击事件与安全研究动态。安全信息和 PoC 仅供防御与研究参考，客户端不会下载或执行漏洞利用代码；请勿用于未授权的测试。

| 来源 | 类型 | 适合关注 |
|------|------|----------|
| **CISA 网络安全公告** | 官方漏洞/攻击面公告 | 已知被利用漏洞、ICS 工控安全、应急提醒 |
| **Krebs on Security** | 独立调查报道 | 网络犯罪、勒索软件、数据泄露与黑产链条 |
| **Dark Reading** | 企业安全媒体 | 攻击事件、云安全、身份安全与安全运营 |
| **SANS ISC** | 安全研究与事件观察 | 实时扫描、攻击活动与漏洞利用趋势 |
| **Exploit-DB** | 公开漏洞利用库 | 漏洞 PoC 与实际攻击面跟踪（仅研究参考） |
| **FreeBuf 网络安全** | 中文安全门户 | 国内漏洞分析、攻防技术与安全事件 |
| **Microsoft 安全更新指南** | Windows Server / SQL Server 官方漏洞 | 微软产品 CVE、补丁与受影响版本 |
| **Ubuntu 安全公告** | Linux 发行版官方公告 | 内核、系统组件、OpenSSL 等漏洞 |
| **Debian 安全公告** | Linux 发行版官方公告 | Debian 系统与服务端软件漏洞 |
| **Jenkins 安全公告** | Java 生态 / CI 中间件 | Jenkins 核心与插件漏洞 |
| **安全内参 · 漏洞** | 中文漏洞情报 | 国产化软件、数据库、中间件、行业应用漏洞 |
| **Full Disclosure** | 公开漏洞披露 | 操作系统、数据库、中间件、Java 组件 |
| **CERNET 高校安全预警** | 教育行业安全预警 | 高校信息化场景中的系统、Web 与中间件漏洞 |
| **Apache Tomcat 官方安全公告** | Tomcat 官方公告 | 11.x / 10.x 的 CVE、严重级别与修复版本 |
| **Tomcat 漏洞 · NVD** | NIST 漏洞数据 | Tomcat 全量历史 CVE、英文描述与时间 |

安全类源更新频率不固定，客户端将安全分类的「停更」判断阈值放宽到 45 天，避免把低频更新的漏洞库误报为失效。

**重点产品覆盖说明**：Windows Server / SQL Server 由 MSRC 覆盖，Linux 由 Ubuntu、Debian 覆盖，Java/中间件由 Jenkins、Full Disclosure、CERNET 预警与安全内参覆盖；Oracle、MySQL、PostgreSQL、MongoDB、Redis 及达梦、金仓、统信、麒麟等国产化产品没有稳定可用的官方公告 RSS（Oracle 官网在当前网络超时，统信 SRC 等为 JS 应用），因此通过 CISA、安全内参、Full Disclosure、FreeBuf 与 CERNET 预警等综合源覆盖，可在「安全」分类内用产品名搜索。若后续官方公告提供稳定 RSS，可直接加入。

**Tomcat 专项**：官方源直接解析 Apache Tomcat 官方 Security 页面（11.x 与 10.x 两个分支），不依赖 RSS；「Tomcat 漏洞 · NVD」使用 NIST NVD 公开 API 按关键字检索并取最新 60 条，两条来源互相独立。官方条目链接到页面分节锚点，NVD 条目链接到 NVD 详情页；两类 CVE 均在「安全」分类中按 CVE 编号或产品名搜索。


**广告过滤策略**

1. **订阅源条目**：`AdFilter` 检测「【广告】」「赞助内容」「品牌合作」「advertorial」「sponsored」等强标记、广告 URL 路径（`/ad/`、`/sponsor/` 等）与广告标签；InfoQ 的「点击查看原文」模板描述从摘要中剔除。
2. **网页列表**：跳过广告 URL、广告标题与疑似广告卡片；过滤头像、二维码、公众号、分享图标等非新闻图片。
3. **正文阅读**：移除 `sponsor`、`promotion`、`advertorial` 等广告容器，以及以「广告 / 推广 / 赞助内容 / 品牌合作」开头的段落；正文图片过滤头像、二维码、logo、分享图标。
4. **第三方内容**：对仍保留的网页解析源统一应用广告过滤；若平台原生软广没有标记，可能与普通报道难以区分。
5. **边界**：观澜只使用公开 RSS / 公开页面，不做登录模拟、不绕过风控，也不保证 100% 识别所有商业内容。发现广告可在源管理中停用或删除对应源。

> 三个标记为「不可达」的源并非代码缺陷，而是当前网络环境限制。观澜不会内置或硬编码任何翻墙/绕过服务；你可以在 **设置 › 网络** 中配置你自己信任的代理，然后点击刷新或诊断即可恢复。详见 [网络限制与版权说明](#网络限制与版权说明)。

cnBeta 采用「www 直连 → 无 www 备用域名 → 官方 RSS → MSN 频道」线路：直连或备用域名可用时优先保留官网正文与配图；文章页直连失败会自动尝试备用域名，仍失败则回退 RSS 摘要。

完整的调研记录（可达性取证、HTML 结构、字段格式、seed 建议）见 [`docs/source-catalog.md`](docs/source-catalog.md)。

## 快速开始

### 环境要求

- macOS 14 Sonoma 或更高版本（英译中模式需要 macOS 15 及以上）
- Swift 5.9+ 工具链（构建使用 SwiftPM，不需要 `.xcodeproj`）
- 运行单元测试需要完整 Xcode（XCTest 由 Xcode 提供）；仅安装 Command Line Tools 时可以正常构建与运行 App

### 从 Release 下载与安装

首个公开版本为 **v1.17.0**（macOS 14+，当前发布包为 Apple Silicon/arm64）。发布后可在 [GitHub Releases](https://github.com/allenli/guanlan/releases) 下载，发布说明见 [v1.17.0 Release Notes](docs/releases/v1.17.0.md)。GitHub Release 资产使用 ASCII 文件名（避免中文文件名在不同平台被改写）：

- `Guanlan-1.17.0-macOS-arm64.zip`
- `Guanlan-1.17.0-macOS-arm64.zip.sha256`

```bash
# 1. 核对校验和（在 zip 所在目录）
shasum -a 256 -c Guanlan-1.17.0-macOS-arm64.zip.sha256

# 2. 解压并运行
unzip Guanlan-1.17.0-macOS-arm64.zip
open "观澜.app"
```

下载后也可运行 `./scripts/verify_release.sh dist/Guanlan-1.17.0-macOS-arm64.zip` 复核版本、SHA-256、zip 条目与解析后的签名（需要本机源码仓库与 Xcode 命令行工具）。

当前发布包使用 **ad-hoc 签名，未经 Apple Developer ID 签名与公证**。首次打开若被 Gatekeeper 阻止，请在确认下载来源与 SHA-256 后，在 Finder 中右键选择“打开”，或执行：

```bash
xattr -dr com.apple.quarantine "/Applications/观澜.app"
```

请只从本仓库的 GitHub Releases 下载预编译包，并核对 SHA-256。若未来具备 Developer ID，将改为正式签名与公证构建。

### 构建与启动

```bash
cd Guanlan

# 1. 构建 release 可执行文件
swift build -c release --product Guanlan

# 2. 打包含图标与 Info.plist 的 .app（输出到 dist/观澜.app，ad-hoc 签名）
./scripts/build_app.sh release

# 3. 启动
open "dist/观澜.app"

# 如需生成发布用 zip 与 SHA-256（会重新构建、ad-hoc 签名并打包）
./scripts/package_app.sh release

# 校验发布包（版本、校验和、zip 条目/UTF-8、ad-hoc 签名、仓库卫生）
./scripts/verify_release.sh
```

也可以直接用 `swift run -c release Guanlan` 启动（开发时使用；`WKWebView` 推荐通过 .app 运行）。

首次启动会自动获取内置源的最新内容，阅读器位置显示欢迎页；顶部同步状态会显示刷新进度，完成后自动选中最新的第一篇文章。

### 单元测试

```bash
# 需要使用 Xcode 自带的测试工具链
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer xcrun swift test
```

当前测试覆盖 **61 个用例**，全部通过，包括：

- RSS / Atom / RDF 解析、CDATA、Atom xhtml、损坏 XML 修复、付费标签识别；
- 中文 / RFC822 / ISO8601 / 相对时间 / 从 URL 推断日期；
- 网页列表日期只取 `<time>` / 元信息，标题里的未来日期不会被误当发布时间；资料库中异常的 future 日期自动修复；
- 基于合成/最小化 HTML 夹具的财新、联合早报首页列表解析；
- 基于合成文章页夹具的正文提取、付费墙与页面配图；
- HTML 清洗（脚本 / iframe / 事件属性 / javascript: 链接）；
- 广告过滤（订阅源条目、标题/URL、微博 `is_ad` 字段）、微博热搜解析、图片 URL 规范化；
- 英译中文本块提取、图片位置保留、英文语言判定；
- 旧资料库内置源配置升级与已停用默认源清理；
- 文章筛选、排序、搜索、未读统计；
- 资料库持久化、合并去重、已读 / 收藏保留、单源容量上限、保留期清理、分类 / 源删除与恢复、新增内置源自动迁移；
- 代理密码 Keychain 迁移/不落盘、资料库 0600 权限、合成夹具卫生检查。

## 使用说明

### 添加一个新闻源

1. 点击侧栏底部 **添加源**（或 `⇧⌘N`）。
2. 填写站点首页（例如 `https://www.ithome.com/`），点击 **探测**。
3. 观澜会列出发现的 RSS / Atom 候选（含文章数量与样例标题）；若未发现订阅源，则会给出「网页智能解析」候选与识别到的文章数量。
4. 选择线路，填写名称与分类，保存。保存后会自动抓取一次。

也可以直接粘贴订阅地址（如 `https://www.36kr.com/feed`），此时会识别为 RSS 源；想使用网页解析则把「订阅地址」留空。

### 配置网络（受限网络环境）

1. 菜单栏 **观澜 › 设置**（或 `⌘,`）。
2. 进入 **网络**：代理模式选择「手动配置」，填写协议、主机、端口（例如本机 Clash / Surge 的 `127.0.0.1:7890`），如需要可填写用户名密码。
3. 点击 **测试** 验证连通性；保存即生效，下次刷新会使用新的代理配置。
4. 内置源状态可在 **设置 › 网络**、顶部同步状态或 **新闻源诊断**（`⌥⌘D`）中查看。

> 观澜仅提供标准 HTTP / HTTPS / SOCKS5 代理配置能力，不内置任何代理、VPN、镜像站或反审查服务。请遵守你所在地区的法律法规与目标网站的服务条款。

### 阅读与整理

- 点击文章即可阅读；未读文章有左侧色条与加粗标题。
- 阅读器标题下方可切换 **阅读模式 / 原网页**，调整字号、主题与行距。
- 标题下方按钮可收藏、标记已读 / 未读、刷新正文、打开原文。
- 列表右键可标为已读、收藏、复制链接、只看此来源、刷新该源。
- 搜索框支持空格分词与来源名匹配；付费内容可在右侧「更多」菜单中隐藏。

## 架构设计

```
┌────────────────────────── 观澜.app ──────────────────────────┐
│  SwiftUI 视图层（AppKit 窗口 / NSViewRepresentable）          │
│  RootView · SidebarView · ArticleListView · ReaderView ...   │
│            ▲ @Published / EnvironmentObject                   │
│  AppModel（导航、刷新编排、正文缓存、弹层、提示）              │
│      │                      │                                │
│      │ 读写                 │ 并发抓取 + 解析                  │
│  LibraryStore          NewsEngine ── NetworkClient            │
│  （JSON 持久化）         │  ├─ FeedDiscoverer                 │
│                          │  ├─ FeedParser（XML）              │
│                          │  ├─ HTMLDocument（容错 HTML 树）    │
│                          │  ├─ HTMLListExtractor（列表解析）   │
│                          │  └─ ArticleBodyExtractor（正文）    │
└──────────────────────────────────────────────────────────────┘
```

### 关键设计

| 模块 | 说明 |
|------|------|
| `NetworkClient` | 基于 `URLSession`；代理 / UA / 超时 / 重试 / TLS 选项；编码探测；人机验证页识别；错误分类与面向用户的排查建议 |
| `FeedParser` | 字节级 XML 树 → RSS / Atom / RDF 统一模型；容错修复非法控制字符与未转义 `&`；日期、作者、分类、配图、付费标签解析 |
| `HTMLDocument` | 自研容错 HTML 解析器：处理未闭合标签、void 元素、raw-text 元素、实体解码，生成可查询的节点树（无第三方依赖） |
| `HTMLListExtractor` | 语义化卡片优先 + 锚点评分（日期 / 路径 / 关键词 / 容器线索）；日期、摘要、缩略图提取；图片与摘要交叉去重 |
| `ArticleBodyExtractor` | 段落投票 + 链接密度 + 深度加成 + 噪声容器剪枝；JSON-LD 正文合并；白名单标签渲染与 URL 绝对化；付费墙标记识别 |
| `FeedDiscoverer` | 页面 `<link rel="alternate">` 优先；并发探测 14 条常见订阅路径；订阅源预校验；网页模式预览 |
| `NewsEngine` | 单源刷新编排：多线路尝试、同域跳过、失败降级、停更检测、可用性检测、正文抓取 |
| `LibraryStore` | 主线程隔离的资料库；合并时保留已读 / 收藏；防抖原子写；容量与保留期治理 |
| `AppModel` | 刷新并发编排（限制并发数）、选中联动、自动已读、正文缓存、搜索 / 排序、源与分类维护、弹层与 Toast |

### 数据存储

- 路径：`~/Library/Application Support/Guanlan/library.json`
- 结构：`schemaVersion / categories / sources / articles / settings / lastRefresh`
- 文章 ID 由「源 UUID + 原文 GUID/链接」的 SHA-256 派生，跨启动稳定；合并去重同时按规范化链接兜底。
- 正文内容只保存在内存缓存中；收藏与已读状态持久化。资料库为纯本地 JSON，不包含账号、遥测或广告标识。
- 资料库文件权限保存为 **0600**（目录 0700）；手动代理密码保存在 macOS 钥匙串（Keychain），不写入 `library.json`；代理主机/端口/用户名等非密码设置仍保存在资料库中。
- 阅读器与隐藏 WebView 使用系统默认 WebKit 数据存储，可能保留所访问站点的 Cookie/缓存；URLSession 使用系统共享 Cookie 存储。可在 **设置 › 通用 › 隐私与站点数据** 中清除站点数据与缓存。

## 网络限制与版权说明

观澜的设计原则是 **如实抓取公开内容、明确标注限制、绝不绕过付费墙或访问控制**：

1. **合法的网络适配**：提供系统代理与手动代理配置、可调超时重试、多个备用订阅地址、网页解析降级与诊断信息。所有这些都使用站点公开的 RSS / 网页内容，不包含任何未授权抓取、登录模拟或付费墙绕过逻辑。
2. **付费墙**：财新、WSJ、FT 等媒体的付费内容只展示 RSS 摘要或页面公开可见部分，并在列表与阅读器中标记「付费 / 有限免费」，引导用户到原文页订阅或阅读。客户端不会伪造 Cookie、不会调用付费接口、不会破解反爬。
3. **内容版权**：文章版权归原媒体与作者所有；观澜仅作为个人 RSS / 网页阅读器缓存标题、摘要与公开正文。维基百科内容遵循 CC BY-SA 4.0 并在阅读器底部注明来源。
4. **受限网络**：部分内置源在当前网络不可达，观澜会标记为「无法连接」并给出诊断，不会假装成功。配置代理后即可正常使用，相关设置只保存在本机。

## 开发、测试与调试

### 开发命令

```bash
# Debug 构建
swift build

# 命令行探测（不启动 GUI，用于验证抓取/解析链路）
swift run Guanlan --probe refresh                        # 并发刷新全部内置源
swift run Guanlan --probe feed  https://rss.cnbeta.com.tw/
swift run Guanlan --probe html  https://www.caixin.com/
swift run Guanlan --probe article https://www.caixin.com/2026-11-26/102508891.html
swift run Guanlan --probe discover https://www.zaobao.com/
```

> `--probe` 是开发者调试入口，普通使用无需关心。它可能输出抓取到的公开页面内容，请仅在本地开发调试时使用，不要将其输出中的敏感信息分享给他人，也不要用它访问付费或受限内容。

### 截图辅助参数

```bash
open "dist/观澜.app" --args --sheet=manageSources
# 可选：addSource / manageSources / manageCategories / diagnostics / about
```

### 生成应用图标

```bash
python3 scripts/make_icon.py   # 需要 Pillow；生成 Support/AppIcon.icns
```

## 已知限制

- **cnBeta**：优先直连官网；主域 TLS 异常时自动切换无 www 域名，再回退官方 RSS 与 MSN 节点。直连成功时可读取正文与配图。
- **财新 / 联合早报**：没有官方 RSS，依赖网页结构解析。站点改版可能导致列表解析失效，可通过「源管理 › 编辑」调整入口或反馈修复。
- **华尔街日报中文网**：使用官方中文 RSS；URLSession 被反爬 401 拦截时自动通过隐藏 WebKit 加载。**FT 中文网** www 主域 TLS 异常时自动切换无 www / m 备用主域提取公开正文；**维基百科**正文页可能返回 403，客户端显示订阅源内容。
- **JavaScript 渲染站点**：如 36氪等的文章页为前端渲染，正文提取可能失败，此时会显示 RSS 摘要并提供原文入口。WebKit 回退仅用于通过 JS 反爬加载公开 RSS/页面，不用于绕过登录或付费墙。
- **完整正文**：部分站点通过反爬、登录或付费墙限制公开正文；观澜只展示公开可见部分。
- **测试依赖 Xcode**：XCTest 来自完整 Xcode，只有 Command Line Tools 的机器可正常构建运行，但无法执行 `swift test`。
- **未实现 OPML 导入导出 / iCloud 同步 / 通知**：当前版本聚焦本地阅读与源管理，数据 JSON 结构稳定，可作为后续扩展基础。

## 目录结构

```
Guanlan/
├── Package.swift                     # SwiftPM 清单（macOS 14+，无第三方依赖）
├── Sources/Guanlan/
│   ├── main.swift                    # 入口 + --probe 调试分支
│   ├── App/                          # App 场景、菜单、调试探测
│   │   ├── GuanlanApp.swift
│   │   ├── AppCommands.swift
│   │   └── ProbeRunner.swift
│   ├── Models/
│   │   ├── Models.swift              # 源 / 分类 / 文章 / 设置 / 健康状态
│   │   └── SeedData.swift            # 31 个内置源与分类
│   ├── Core/
│   │   ├── NetworkClient.swift       # 代理 / 重试 / 编码 / 错误分类
│   │   ├── FeedParser.swift          # RSS / Atom / RDF 解析
│   │   ├── HTMLDocument.swift        # 容错 HTML 解析器
│   │   ├── HTMLListExtractor.swift   # 网页列表智能解析
│   │   ├── ArticleBodyExtractor.swift# 正文提取与清洗
│   │   ├── FeedDiscoverer.swift      # 订阅源自动发现
│   │   ├── NewsEngine.swift          # 刷新编排 / 健康检测 / 正文抓取
│   │   ├── LibraryStore.swift        # JSON 持久化与状态管理
│   │   ├── ProxyCredentialStore.swift # 代理密码 Keychain 存储
│   │   ├── ArticleQuery.swift        # 筛选 / 排序 / 统计
│   │   └── Utilities.swift           # 日期、编码、URL、文本度量
│   ├── ViewModels/AppModel.swift     # UI 状态与业务编排
│   └── Views/                        # 全部 SwiftUI 视图
├── Tests/GuanlanTests/               # 61 个单元测试 + 合成测试夹具
├── Support/                          # Info.plist、App 图标
├── scripts/                          # 构建、打包（zip/SHA-256）与图标脚本
├── docs/
│   ├── source-catalog.md             # 新闻源调研与取证（公开来源）
│   └── screenshots/                  # 界面截图（含第三方新闻内容，仅展示）
├── LICENSE / NOTICE                  # Apache-2.0 与第三方内容声明
├── SECURITY.md / PRIVACY.md          # 安全策略与隐私说明
├── CONTRIBUTING.md / CODE_OF_CONDUCT.md
├── CHANGELOG.md / ROADMAP.md
└── dist/                             # 本地构建/打包产物，不入库
```

## 界面预览

| 主界面 · 31 个内置源 | 英文默认中英对照 |
| --- | --- |
| ![](docs/screenshots/main.jpg) | ![](docs/screenshots/bilingual.jpg) |

> 以上截图中的新闻标题、图片与商标归原媒体及作者所有，仅用于展示观澜界面，不在本项目 Apache-2.0 许可范围内。

## 贡献与社区

- **参与贡献**：见 [CONTRIBUTING.md](CONTRIBUTING.md)；行为准则见 [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md)。
- **安全漏洞**：请使用 GitHub Private Vulnerability Reporting 私密报告，详见 [SECURITY.md](SECURITY.md)；不要在公开 Issue 中发布利用细节、凭据或用户数据。
- **问题与建议**：通过 GitHub Issues 模板提交；阶段交付与版本变更通过 Issues / Milestones / Releases / [CHANGELOG.md](CHANGELOG.md) 跟踪。
- **路线图**：见 [ROADMAP.md](ROADMAP.md)。
- **维护者**：Allen（[@allenli](https://github.com/allenli)）。

## 隐私与许可

- 观澜不收集个人信息、不做阅读统计/遥测、不包含广告 SDK；仅进行网络访问与本地资料库/钥匙串读写。完整说明见 [PRIVACY.md](PRIVACY.md)。
- 手动代理密码保存在 macOS 钥匙串；资料库文件权限 0600；WebKit 站点数据与缓存可在设置中清除。
- 网络适配（系统/手动代理、超时、重试、备用线路、诊断）仅用于访问公开 RSS / 网页 / 公开接口；不包含登录模拟、付费墙绕过或访问控制绕过。ATS 为兼容用户添加的公开 HTTP/HTTPS 源与 WebView 而保留放宽；`allowInsecureTLS` 默认关闭且有明确风险提示。
- 默认源包含公开的 CERNET 桂林节点/高校安全预警等安全信息源；来源名称与机构说明为公开信息。
- 所有文章、图片、商标与站点内容版权归原媒体及作者所有；本项目仅提供本地聚合阅读工具。README 截图中的第三方新闻标题/图片仅用于界面展示，不属于 Apache-2.0 授权范围；详见 [NOTICE](NOTICE)。
- 项目自有源码与文档采用 **[Apache License 2.0](LICENSE)**；版权：`Copyright 2026-2027 Allen`。第三方新闻内容、商标与站点数据不适用该许可。
- 内置源与抓取策略遵循各站点公开 RSS / 页面的访问规则；如权利人认为有不妥，可调整或移除相应源。

---

**观澜 1.17.0** · 为 macOS 而作 · 在信息洪流中，安静地读几篇好文章。

作者：Allen · [@allenli](https://github.com/allenli) · [Apache-2.0](LICENSE)
