> 说明：本文档是公开新闻源的可达性与页面结构调研记录，不包含账号、凭据、Cookie 值或用户隐私数据；站点结构和访问策略可能变化。

# 观澜 · 内置新闻源目录（Source Catalog）

> 调研对象：macOS 本地新闻聚合客户端「观澜」的 7 个指定新闻源 + 3 个额外推荐源
> 调研时间：2026-11-26 14:37–15:10（Asia/Shanghai，机器时区 +08:00）
> 调研网络：中国大陆家宽，直连；不使用任何代理、镜像翻墙或付费墙绕过手段
> 取证方式：`curl` 实测（状态码 / content-type / 字节数 / 条目数 / 最新 pubDate）+ 实际下载 HTML 做结构取证；被墙站点改用 `web_search` 搜索摘要，并给出来源链接
> 本文只描述公开、可自动抓取的地址与页面结构；被墙站点一律标注「本地不可达」，不提供任何绕过方案

---

## 0. 结论速览（TL;DR）

| # | 源 | 类型 | 主地址（结论） | 本地可达性 | 建议默认状态 |
|---|----|------|----------------|-----------|--------------|
| 1 | cnBeta（科技） | RSS 2.0 | `https://rss.cnbeta.com.tw/` | ✅ 直连可用（150 条，最新 2026-11-26 14:34 +08） | **默认启用**（官网已 302 到 MSN，只能靠 RSS） |
| 2 | 财新网（财经） | 无官方 RSS → HTML + 非公开 JSON 接口 | 首页 `https://www.caixin.com/`；发现接口 `https://gateway.caixin.com/api/extapi/homeInterface.jsp` | ✅ 直连可用（首页 99 KB / 86 篇文章链接） | **默认启用**（注意付费墙） |
| 3 | 联合早报（国际/东南亚/中国） | 无官方 RSS → HTML 列表页 | `https://www.zaobao.com/realtime/world` 等 | ✅ 直连可用（首页 306 KB） | **默认启用** |
| 4 | WSJ 英文 | RSS 2.0（Dow Jones 官方） | `https://feeds.content.dowjones.io/public/rss/RSSWorldNews` 等 | ✅ 直连可用（最新 2026-11-26 03:00 GMT，71 条） | **默认启用**（仅标题+摘要+外链） |
| 5 | 华尔街日报中文 | 官方 RSS 目录页 | `https://cn.wsj.com/zh-hans/rss` | ❌ 本地 TCP 超时（`cn.wsj.com` 被墙） | 默认关闭（需代理；feed 反爬 401/403） |
| 6 | FT 中文网 | RSS 2.0（官方 5 个栏目）+ CloudFront 镜像 | `https://www.ftchinese.com/rss/feed` 等 | ⚠️ 官网域名不可达；官方 CloudFront 镜像 `https://dvbgwk9uh6agi.cloudfront.net/` 可直连 | 默认关闭（需代理）；镜像仅备用 |
| 7 | 中文维基百科 | Atom / MediaWiki API / 页面 raw wikitext | `Portal:新闻动态` raw / `action=featuredfeed` / `Special:RecentChanges` Atom | ❌ 所有 Wikimedia 域名 TCP 超时 | 默认关闭（需代理） |
| 8 | 中国新闻网（推荐） | RSS 2.0 | `https://www.chinanews.com.cn/rss/scroll-news.xml` | ✅ 直连可用（30 条，最新 2026-11-26 14:44） | 可选启用 |
| 9 | 界面新闻（推荐） | RSS 2.0 | `https://a.jiemian.com/index.php?m=article&a=rss` | ✅ 直连可用（30 条，最新 2026-11-26 14:44） | 可选启用 |
| 10 | 36氪（推荐） | RSS 2.0 | `https://www.36kr.com/feed` | ✅ 直连可用（30 条，最新 2026-11-26 14:34） | 可选启用 |

**三条最重要的结论：**

1. **WSJ 英文的旧 feed 域名 `feeds.a.dj.com` 已于 2025-01-27 停更**（实测 20 条、最新 pubDate `Mon, 27 Jan 2025`），当前可用的是 **`https://feeds.content.dowjones.io/public/rss/…`**（实测 2026-11-26 仍高频更新）。任务描述里的「RSSWorldNews 疑似停更」应理解为「旧域名停更，换域名后正常」。
2. **7 个源里只有 cnBeta 和 WSJ 英文提供真正可用的官方 RSS**；财新、联合早报的官方 RSS 均已下线（财新 `/rss/` 跳 404，早报 `/rss` 是「软 404」的 SPA 页面），必须走 HTML/JSON 发现；FT 中文网与维基百科需要代理。
3. **CNBeta 的网站本身已不可用**：`www.cnbeta.com.tw`、`m.cnbeta.com.tw` 以及**文章页**全部 302 到 `www.msn.com/zh-cn/channel/source/cnBeta.COM/…` → 最终落到 `www.msn.cn` 的频道页（拿不到文章正文）。因此 CNBeta 源在 App 内应**以 RSS description 作为摘要**，并明确「原文入口已迁移」；不要指望抓文章页正文。

---

## 1. 调研环境与方法

| 项目 | 说明 |
|------|------|
| 时间基准 | 2026-11-26（周四）14:37–15:10 +08:00；所有「最新」判断按此时间 |
| 网络 | 中国大陆直连。被墙域名：`www.wsj.com`、`cn.wsj.com`、`www.ftchinese.com`、`big5.ftchinese.com`、`zh.wikipedia.org`（以及 `api.wikimedia.org`、`commons.wikimedia.org`、`meta.wikimedia.org` 等全部 Wikimedia 域名） |
| 可达域名（实测） | `www.caixin.com`、`www.zaobao.com`、`rss.cnbeta.com.tw`、`feeds.content.dowjones.io`、`dvbgwk9uh6agi.cloudfront.net`（FT 官方 CloudFront 分发） |
| 工具 | `curl -m 15 -L -D headers -o body`；`python3` 解析 XML/HTML/JSON；`web_search` 查被墙站点的官方地址与依据 |
| 判定规则 | 200 + `application/rss+xml`/`application/xml`/`text/xml` 才算 feed 可用；HTML 站点需存在稳定的文章列表容器；返回 200 但正文是「Page Not Found」的记为**软 404**（联合早报 `/rss` 即此类） |

---

## 2. 七个指定源

### 2.1 cnBeta（中文科技新闻）

#### 基本信息
| 字段 | 内容 |
|------|------|
| 中文名 | cnBeta（cnBeta.COM.TW） |
| 首页 | `https://www.cnbeta.com.tw/`（**已失效，302 到 MSN**，见下） |
| 官方 RSS | **`https://rss.cnbeta.com.tw/`**（RSS 2.0，推荐，唯一稳定入口） |
| 备用/镜像 | 无（`m.cnbeta.com.tw`、`www.cnbeta.com.tw` 都 302 到 MSN；`static.cnbetacdn.com` 只剩图片资源） |
| 栏目 RSS | 无。RSS 为全站混排（150 条），频道信息只能从文章 URL 的 section 段推断 |
| 语言 / 类别 | 简体中文 / 科技、互联网 |

#### 本地可达性验证（2026-11-26 实测）
| URL | HTTP | content-type | 大小 | 条目数 | 最新条目 |
|-----|------|--------------|------|--------|----------|
| `https://rss.cnbeta.com.tw/` | **200** | `application/xml; charset=utf-8` | 125,375 B | **150 条** | `Thu, 26 Nov 2026 06:34:52 GMT`（=14:34:52 +08）标题：**GTA6非官方PC移植项目被删除 R星发送DMCA侵权通知函后GitHub删除3007个仓库** |
| `https://www.cnbeta.com.tw/` | **302** | `text/html; charset=UTF-8` | — | — | `location: https://www.msn.com/zh-cn/channel/source/cnBeta.COM/sr-vid-yigrey3aqwvu8msgcwqkicf3gvj43va4rtcwf4wgrgici2gi2eps` |
| `https://www.cnbeta.com.tw/articles/tech/1588040.htm` | **302→200** | `text/html; charset=utf-8` | 43,539 B | — | 最终 URL `https://www.msn.cn/zh-cn/channel/source/cnBeta.COM/…`，`<title>MSN</title>`，**拿不到文章正文** |
| `https://rss.cnbeta.com.tw/rss.xml` | 404 | `text/html` | 35,763 B | — | 无此子路径 |

**RSS 结构要点（实测样本）：**
- `<channel>`：`title=cnBeta.COM.TW RSS订阅`、`link=https://www.cnbeta.com.tw`、`language=zh-cn`、`pubDate=Thu, 26 Nov 2026 06:37:52 GMT`（channel 级时间就是抓取时刻）。
- `<item>` 字段：`title`、`link`、`description`（CDATA，HTML 片段：一段摘要 `<p>` + `<a>阅读全文</a>`）、`author`（如 `ugmbbc`）、`source`（`cnBeta.COM`）、`pubDate`、`guid`（= 文章链接）。
- **无 `<category>` 标签**；描述纯文本长度：最短 52、中位数 126、最长 227 字符 → 适合直接做列表摘要，不适合当正文。
- 文章链接正则：
  ```regex
  ^https://www\.cnbeta\.com\.tw/articles/(?<section>[a-z]+)/(?<id>\d+)\.htm$
  ```
  例：`https://www.cnbeta.com.tw/articles/tech/1588040.htm`、`…/articles/game/1588042.htm`。
- 头条/时间示例（RSS 最新一条）：`2026-11-26 06:34:52 GMT` → 北京时间 `14:34:52`。

#### 首页与文章页 HTML 结构
- 本地可达性：首页/文章页 **不可作为内容源**。`www.cnbeta.com.tw` 全站 302 到 MSN 频道页，文章页也一样（HTTP 200 但内容是 MSN 页面，`<title>MSN</title>`）。因此**无需解析其 HTML**，也不应把 `link` 当作正文页抓取目标。
- 可用的只有 RSS 里的 `title/description/link/pubDate`。

#### 特殊处理
| 项 | 说明 |
|----|------|
| 跳转异常 | `www.cnbeta.com.tw` → 302 `www.msn.com/zh-cn/channel/source/cnBeta.COM/…` → 最终 `www.msn.cn/…`；**文章页同样跳转**，正文不可得 |
| 编码 | UTF-8（RSS 声明 `encoding="utf-8"`，实测无 BOM、无 GBK） |
| UA/Referer | `curl` 默认 UA 即可 200；建议 App 侧设置常规浏览器 UA 作为未来防护 |
| 付费墙 | 无 |
| 分页 | RSS 固定返回最新 150 条；未发现分页参数（`/rss.xml`、`/rss/news` 均为 404） |
| 缓存 | 响应头无 `ETag`/`Last-Modified`/`Cache-Control`；`Server: nginx`、`X-Powered-By: PHP/8.5.12` |

#### 内置说明文案（App 展示）
> cnBeta 以快讯方式报道全球科技、互联网与数码动态，更新频繁（单次 150 条滚动）。受站点迁移影响，官网已跳转至 MSN，客户端以 RSS 摘要展示并保留原文入口。

---

### 2.2 财新网（财经）

#### 基本信息
| 字段 | 内容 |
|------|------|
| 中文名 | 财新网 |
| 首页 | `https://www.caixin.com/` |
| 官方 RSS | **已下线**。`https://www.caixin.com/rss/` 等路径均 302/跳转到 `https://other.caixin.com/404/index.html`；`https://rss.caixin.com/` 连接失败（DNS/端口不可用）。截至 2026-11-26 无官方 RSS |
| 备用/镜像 | 无官方镜像；有移动站 `https://m.caixin.com/`、`https://mobile.caixin.com/home/` |
| 栏目/频道页（官方、可直连） | 要闻 `https://other.caixin.com/news/`；经济 `https://economy.caixin.com/`；金融 `https://finance.caixin.com/`；公司 `https://companies.caixin.com/`；政经 `https://china.caixin.com/`；世界 `https://international.caixin.com/`；观点 `https://opinion.caixin.com/`；周刊 `https://weekly.caixin.com/`；英文 `https://en.caixin.com/`；图片 `https://photos.caixin.com/`；视频 `https://video.caixin.com/` |
| 语言 / 类别 | 简体中文 / 财经、政经 |

#### 本地可达性验证（2026-11-26 实测）
| URL | HTTP | content-type | 大小 | 关键结果 |
|-----|------|--------------|------|----------|
| `https://www.caixin.com/` | **200** | `text/html; charset=UTF-8` | 99,165 B | 86 个唯一文章链接；首条可见文章时间 2026-11-26 13:38 |
| `https://www.caixin.com/2026-11-26/102508891.html` | **200** | `text/html; charset=UTF-8` | 70,332 B | 标题「香港接连发生大规模资料外泄 AI时代网络安全风险加剧」，发布时间 `2026-11-26 13:38:14` |
| `https://other.caixin.com/news/` | **200** | `text/html; charset=UTF-8` | 20,520 B | `<title>要闻_其他_财新网</title>` |
| `https://economy.caixin.com/` | **200** | `text/html; charset=UTF-8` | 102,762 B | 经济频道 |
| `https://finance.caixin.com/` | **200** | `text/html; charset=UTF-8` | 104,784 B | 金融频道 |
| `https://companies.caixin.com/` | **200** | `text/html; charset=UTF-8` | 40,979 B | 公司频道 |
| `https://china.caixin.com/` | **200** | `text/html; charset=UTF-8` | 102,075 B | 政经频道 |
| `https://international.caixin.com/` | **200** | `text/html; charset=UTF-8` | 97,506 B | 世界频道 |
| `https://opinion.caixin.com/` | **200** | `text/html; charset=UTF-8` | 45,842 B | 观点频道 |
| `https://weekly.caixin.com/` | **200** | `text/html; charset=UTF-8` | 256,141 B | 财新周刊 |
| `https://www.caixin.com/rss/` | 200（跳 404） | `text/html` | 21,638 B | **软 404**：最终 URL `https://other.caixin.com/404/index.html`，`<title>404_财新网</title>` |
| 同上 `/rss/index.html`、`/rss/news.xml`、`/rss/finance.xml`、`/rss/economy.xml` | 200（跳 404） | `text/html` | 21,638 B | 同上，**确认无官方 RSS** |
| `https://rss.caixin.com/` | 连接失败 | — | — | 域名不可用 |

**关键发现：官方未公开、但确实在用的 JSON 发现接口（首页「加载更多文章」所调用）**

```
GET https://gateway.caixin.com/api/extapi/homeInterface.jsp?subject=<频道ID>&start=<起始序号，从1开始>&count=<条数，建议≤8>&type=2
返回：application/json;charset=UTF-8
```
- 响应字段：`count / datas[] / maxes / start / version`；`datas[]` 单条含：
  `desc`(标题)、`link`(文章 URL)、`time`(如 `2026-11-26 12:28:02`)、`attr`(**4=免费，5=收费**)、`channelDesc`(频道名)、`channelUrl`、`pict.imgs[]`(图片)、`summ`、`tags`、`nid`(文章 ID)。
- `maxes=1000`：接口最多可翻到约 1000 条，适合增量轮询。
- 已核实的 `subject` 频道 ID（2026-11-26 实测各频道最新一条）：

| subject | 频道 | 最新一条（时间 / 标题 / attr） |
|---------|------|--------------------------------|
| `100589266` | 要闻 | 2026-11-26 12:28:02 / 理想汽车三季度业绩改善 新车发布周期改为两年 / 5（收费） |
| `100300000` | 首页混合（推荐流） | 2026-11-26 12:28:02 / 同上（混排汽车+政经） / 5 |
| `100300001` | 金融频道 | 2026-11-26 09:29:53 / 今日开盘：两市双双高开 沪指涨幅0.39% / 4（免费） |
| `100300002` | 观点频道 | 2026-11-26 11:47:48 / 以貌取官？权力的相貌 / 5 |
| `100300005` | 经济频道 | 2026-11-18 23:04:36 / 瑞银宋宇预计2027年中国GDP增4.6%左右… / 5（更新频率较低） |
| `100300006` | 公司频道 | 2026-11-26 12:28:02 / 理想汽车三季度业绩改善 新车发布周期改为两年 / 5 |
| `100300007` | 政经频道 | 2026-11-25 17:43:14 / 敛财超6000万元 原中央防邪办副主任高以忱获刑11年 / 5 |
| `100300008` | 世界频道 | 2026-11-25 22:46:45 / 特朗普政府欲以“产能过剩”为由对华加征20%关税… / 5 |

> ⚠️ 该接口是网页前端使用的非公开接口，不属于官方承诺的 API；建议 App 以「gateway JSON 为主、频道页 HTML 为兜底」，并控制频率（例如 10–15 分钟一次）。若接口变更，频道页仍可解析。

#### 首页与文章页 HTML 结构要点（已用实际 HTML 取证）

**文章链接 URL 正则：**
```regex
^https?://(?:www|economy|finance|companies|china|international|opinion|weekly)\.caixin\.com/(?<date>\d{4}-\d{2}-\d{2})/(?<id>\d{9})\.html$
```
例：`https://www.caixin.com/2026-11-26/102508891.html`、`https://opinion.caixin.com/2026-11-26/102508902.html`（实测 86 个链接的 ID 全部为 9 位数字）

**首页列表容器（实测片段）：**
```html
<div class="news_list">
  <dl>
    <dt><img data-src="https://img.caixin.com/…_266_177.jpg" class="cx-img-loader"><span></span></dt>
    <dd>
      <div class="tit"><em><a href="http://china.caixin.com">政经</a></em>…</div>
      <p><a href="https://china.caixin.com/2026-11-26/102508821.html">人事观察｜曾善后秦岭违建事件 王青峰升任陕西副省长</a>
         <em attr="5" class="icon_key" title="收费文章"></em></p>
      <span>文｜财新 林韵诗 11月26日 10:30</span>
    </dd>
  </dl>
  …
</div>
```
- 列表容器：`.news_list > dl`；标题链接 `.news_list dd p > a`；**付费标记 `.icon_key[attr="5"][title="收费文章"]`**；列表时间文本格式 `11月26日 10:30`（无年份，跨年需按当天推断）。

**文章页结构（实测 `102508891.html`）：**
| 元素 | 选择器 / 值 |
|------|-------------|
| 标题 | `#conTit h1`（如「香港接连发生大规模资料外泄 AI时代网络安全风险加剧」） |
| 隐藏时间 | `#pubtime_baidu` → `2026-11-26 13:38:14`（`display:none`，但 DOM 中有） |
| 可见时间 | `.artInfo` 文本 → `2026年11月26日 13:38` |
| 作者 | `.top-author`（如 `文｜财新 文思敏 发自香港`）、`#author_baidu` |
| 正文容器 | `#Main_Content_Val.text`（外层 `.textbox`，整体 `#the_content.article`） |
| 正文段落 | `#Main_Content_Val p`（含 `【财新网】` 前缀） |
| 付费墙容器 | `#chargeWall.payreadwarp`（模板，免费文也有） |
| 真正的付费标记 | 页面内 JS 变量 `var attr = "5";`（收费）/ `var attr = "4";`（免费）；以及标题旁 `<em class="icon_key">` |
| 订阅按钮 | `.Btn_dingyue`/`https://www.caixin.com/subscribe/` |

#### 特殊处理
| 项 | 说明 |
|----|------|
| 付费墙 | `attr=5` 为收费文章（占多数深度稿）。免费文也会渲染 `#chargeWall` 容器，**不要按容器存在与否判断付费**；应读 `attr`（文章页 JS 变量 / gateway `attr` / 列表 `em[attr=5]`）。App 对付费文建议只显示标题+摘要+「付费」角标并外链 |
| 编码 | 全站 UTF-8（`<meta http-equiv="Content-Type" content="text/html;charset=utf-8"/>`），无 GBK |
| UA/Referer | `curl` 默认 UA 即可 200；建议常规浏览器 UA |
| robots.txt | 存在且对普通爬虫基本放开：仅禁 `/*100923808.html`、`/*?$`、`/?*`、`/*?NOJP`、`/*?*=*`；另对 GPTBot/CCBot/Twitterbot 全禁。**列表页/文章页可抓** |
| 跳转异常 | 不存在的路径会 302 到 `other.caixin.com/404/index.html` 且返回 **HTTP 200**，判断时需看最终 URL 与 title |
| 缓存 | 文章页响应头 `x-cache: HIT from …`（自建 CDN），无标准 ETag |

#### 内置说明文案
> 财新网以专业、独立的财经调查报道著称，覆盖政经、金融、公司与世界；多数深度文章为付费内容，客户端展示可读摘要并标注付费。

---

### 2.3 联合早报（国际 / 东南亚 / 中国）

#### 基本信息
| 字段 | 内容 |
|------|------|
| 中文名 | 联合早报（新加坡） |
| 首页 | `https://www.zaobao.com/`（中国版首页） |
| 官方 RSS | **已关闭**。`/rss`、`/rss.xml`、`/feed`、`/rss/news`、`/rss/world`、`/rss/realtime/world`、`/rss/realtime/china`、`/rss/realtime` 全部返回 HTTP 200 但内容是 **「Page Not Found」SPA 页面**（软 404，228–342 KB HTML）；`/news/rss` 为真 404。搜索依据：教程《联合早报网RSS订阅怎么用？》称「《联合早报》官网（www.zaobao.com）已关闭原生RSS功能」（https://m.php.cn/faq/2866443.html）；RSSHub 也仅提供社区镜像路由 `https://rsshub.app/zaobao/realtime/:section`（https://docs.rsshub.app/zh/routes/zaobao） |
| 备用/镜像 | 官网无 RSS 镜像；`https://www.zaobao.com.sg/rss` 会 301 回 `www.zaobao.com/rss`（软 404）。社区方案：RSSHub 路由（非官方，本目录不内置） |
| 栏目/频道页（官方、可直连） | 即时新闻：`/realtime/world`、`/realtime/china`、`/realtime/sea`、`/realtime/singapore`；对应主题列表：`/news/world`、`/news/china`、`/news/sea`、`/news/singapore`；评论 `/forum/views`；财经 `/finance` |
| 语言 / 类别 | 简体中文 / 国际、中国、东南亚、新加坡、财经、评论 |

#### 本地可达性验证（2026-11-26 实测）
| URL | HTTP | content-type | 大小 | 关键结果 |
|-----|------|--------------|------|----------|
| `https://www.zaobao.com/` | **200** | `text/html`（meta 声明 UTF-8） | 306,520 B | 首页 73 个唯一文章链接；最新条目显示「1分钟前」 |
| `https://www.zaobao.com/realtime/world` | **200** | `text/html` | 188,797 B | `<title>国际即时新闻 ｜ 联合早报网</title>`，27 个 `<article>` 卡片 |
| `https://www.zaobao.com/realtime/china` | **200** | `text/html` | 191,082 B | 中国即时新闻 |
| `https://www.zaobao.com/realtime/sea` | **200** | `text/html` | 187,858 B | 东南亚 |
| `https://www.zaobao.com/realtime/singapore` | **200** | `text/html` | 192,626 B | 新加坡即时新闻 |
| `https://www.zaobao.com/news/world` | **200** | `text/html` | 161,108 B | 国际新闻 |
| `https://www.zaobao.com/news/china` | **200** | `text/html` | 155,681 B | 中国新闻 |
| `https://www.zaobao.com/news/sea` | **200** | `text/html` | 160,225 B | 东南亚新闻 |
| `https://www.zaobao.com/news/singapore` | **200** | `text/html` | 161,717 B | 新加坡新闻 |
| `https://www.zaobao.com/finance` | **200** | `text/html` | 143,277 B | 财经新闻 |
| `https://www.zaobao.com/forum/views` | **200** | `text/html` | 160,300 B | 评论 |
| `https://www.zaobao.com/news/world/story20261126-10060115` | **200** | `text/html` | 215,288 B | 文章页，标题「分析：中期选举重挫后 特朗普转以关税巩固权力」 |
| `https://www.zaobao.com/rss.xml` / `/rss` / `/feed` | 200 | `text/html` | 228,743–342,124 B | **软 404**：`<title>Page Not Found</title>`，不是 feed |
| `https://www.zaobao.com/sitemap.xml` | **200** | `application/xml` | 76,749 B | sitemapindex（10 个子 sitemap）；但抽样子 sitemap 是 **2016–2019 年的历史存档**（`lastmod` 最大 2019-04），**不能用于最新新闻发现** |

**文章 URL 正则：**
```regex
^https://www\.zaobao\.com/news/(?<section>china|world|singapore|sea)/story(?<date>\d{8})-(?<id>\d{8})$
```
例：`https://www.zaobao.com/news/world/story20261126-10060115`（`date=20261126`，`id=10060115`）；实测首页出现的 section 有 `china` / `world` / `singapore` / `sea`。

#### 列表页与文章页 HTML 结构要点（已用实际 HTML 取证）

**列表页（`/realtime/world`）卡片：**
```html
<article class="px-5 w-full …">
  <div class="py-4 …">
    <div class="order-5 flex-1 flex gap-2 flex-col …">
      <a class="text-lg break-words article-link …"
         href="/news/world/story20261126-10061319"
         title="印度瓶装水市场面临严查 涉及百事和可口可乐等品牌">…</a>
      <div class="text-xs dark:text-grey-300 text-grey-400 "><span>4分钟前</span></div>
    </div>
  </div>
</article>
```
- 列表容器：`div.common-no-image-article-list-page-load-more-div`（React/Astro 会做「加载更多」，SSR 首屏已渲染 `<article>`）。
- 标题链接：`a.article-link`（`title` 属性即完整标题）；**时间格式两种**：相对时间「4分钟前 / 1分钟前」或绝对时间「13:23」。
- 首页侧栏即时新闻：`a.realtime_item`，链接带 `?ref=home-sidebar-{section}-realtime` 跟踪参数（入库前建议去掉 query）。
- 页面还内嵌 `<astro-island>` 的 SSR props（HTML 实体内为 `&quot;` 转义 JSON），其中含每条文章的 `url`、`title`、`createTime`（如 `2026-11-25 21:39:21`）、`payMode`、`type`（如 `breakingNews`）、`mainSitemapName` 等字段；若担心 DOM class 变动，可作为结构化兜底。

**文章页结构：**
| 元素 | 选择器 / 值 |
|------|-------------|
| 标题 | `h1.article-title`（如「分析：中期选举重挫后  特朗普转以关税巩固权力」） |
| 正文 | `article#article-body[data-testid="article-body"]`，内为多个 `<p>`（实测 7 段 / 778 字符） |
| 时间 | `<script type="application/ld+json">` 的 `NewsArticle.datePublished` = `2026-11-26T11:20:34+08:00`；页面另有可见文本 `2026年11月26日 13:37` 页脚时间 |
| 结构化数据 | JSON-LD：`headline`、`articleBody`、`articleSection`（如 `World`）、`wordCount`（721）、`keywords`、`publisher=联合早报` |
| 付费/登录标记 | **抽样未检出**：无 `paywall`/`premium`/`locked`/`subscriber` 关键字，正文完整返回；列表 SSR props 中存在 `payMode` 字段（当前样本=1），可留作后续监控 |

**发现策略建议（无 RSS 的替代方案）：**
1. 轮询 `/realtime/{world,china,sea,singapore}`（首屏 SSR 已有约 27 条/页），解析 `a.article-link` + 时间；
2. 需要更多时再读 `/news/{section}` 主题列表；
3. 首页 `/` 作为兜底（含多栏目混合），侧栏 `a.realtime_item` 可取最新动态；
4. **不要用 sitemap.xml**（历史存档，2019 年为止）。

#### 特殊处理
| 项 | 说明 |
|----|------|
| 编码 | UTF-8（HTML meta），响应头不带 charset，需按 meta 判断 |
| 站点形态 | Astro 静态站，文章 JSON-LD 完整，正文在 `article#article-body`；资源域 `dss0.zbstatic5.com` |
| 时间 | 列表页相对时间（「X分钟前」）+ 文章页 JSON-LD ISO8601（带 +08:00）→ 建议入库统一用 ISO8601，列表相对时间仅用于展示 |
| 付费 | 未检出硬付费墙；`payMode` 字段保留观察 |
| UA/Referer | `curl` 默认 UA 即可；`server: ESA`（阿里云边缘），带 `set-cookie: sph_user_area=CN`（地区标识，无碍） |
| robots.txt | `User-agent: * / Allow: /`（全部允许） |

#### 内置说明文案
> 新加坡《联合早报》中文网，聚焦中国、东南亚与国际时政，兼顾财经与评论。官网不提供 RSS，客户端按栏目抓取即时新闻列表并展示摘要。

---

### 2.4 WSJ 英文（The Wall Street Journal / Dow Jones 官方 RSS）

#### 基本信息
| 字段 | 内容 |
|------|------|
| 中文名 | 华尔街日报（英文） |
| 首页 | `https://www.wsj.com/`（**本地不可达**，TCP 超时） |
| 官方 RSS（**当前有效域名**） | `https://feeds.content.dowjones.io/public/rss/…`（推荐，属 Dow Jones 内容分发） |
| 已停更的旧域名 | `https://feeds.a.dj.com/rss/…`（**2025-01-27 起停更**，仍返回 200 但内容冻结，勿用） |
| 备用/镜像 | 无第三方镜像建议；同一 feed 家族另有 `RSSArtsCulture`、`RSSStyle`、`RSSPersonalFinance` 等可选频道 |
| 语言 / 类别 | 英文 / 国际、财经、市场、科技、评论 |

**官方 feed 实测对照表（2026-11-26 15:00 前后，逐一 `curl`）：**

| Feed（`https://feeds.content.dowjones.io/public/rss/`） | HTTP | content-type | 大小 | 条目 | 最新 pubDate（GMT） | 最新标题 |
|---|---|---|---|---|---|---|
| `RSSWorldNews`（国际，**首选**） | 200 | `application/xml; charset=utf-8` | 51,797 B | 71 | `Thu, 26 Nov 2026 03:00:00` | Behind France's Unrest Lies a Historic Decline in Spending Power |
| `RSSOpinion`（评论） | 200 | `application/xml; charset=utf-8` | 63,451 B | 100 | `Wed, 25 Nov 2026 22:28:00` | Brace for the Trump-Warren Credit Card |
| `RSSMarketsMain`（市场） | 200 | `application/xml; charset=utf-8` | 40,453 B | 61 | `Thu, 26 Nov 2026 05:22:00` | Asian Stocks Rise as Investors Shrug Off U.S. Tariff Plan |
| `WSJcomUSBusiness`（美国商业） | 200 | `application/xml; charset=utf-8` | 60,383 B | 85 | `Thu, 26 Nov 2026 03:03:00` | Judge Says FCC Must Stop ABC License Review |
| `RSSWSJD`（科技） | 200 | `application/xml; charset=utf-8` | 28,131 B | 40 | `Thu, 26 Nov 2026 02:00:00` | The Mad Dash for Memory Chips—and the Pain It's Causing |
| `RSSUSNews`（美国） | 200 | `application/xml; charset=utf-8` | 28,100 B | 40 | `Wed, 25 Nov 2026 23:38:00` | — |
| `RSSArtsCulture`（文化） | 200 | `application/xml; charset=utf-8` | 36,494 B | 51 | `Thu, 26 Nov 2026 00:00:00` | The Big Western Epic Uniting a Divided America |
| `RSSStyle`（时尚） | 200 | `application/xml; charset=utf-8` | 30,036 B | 45 | `Thu, 26 Nov 2026 00:00:00` | — |
| `RSSPersonalFinance`（个人理财） | 200 | `application/xml; charset=utf-8` | 22,100 B | 31 | `Wed, 25 Nov 2026 11:02:00` | The Car Industry Has a Seat-Belt Problem It Can't Fix |
| `RSSWorldNewsNow` / `RSSBusiness` / `RSSTechnology` / `RSSEconomy` / `RSSPolitics` / `RSSHealth` / `RSSSports` / `RSSRealEstate` / `RSSTravel` / `RSSMarketWatch` / `RSSBarons` / `RSSMansionGlobal` / `RSSChinaNews` / `RSSAsiaNews` … | **403** 或 **404** | `application/xml` | 111 B / 66 B | — | — | 已下线（403）或不存在（404），**不要使用** |

**旧域名（`feeds.a.dj.com`）实测——确认已停更：**
| Feed | HTTP | 大小 | 条目 | 最新 pubDate | 备注 |
|---|---|---|---|---|---|
| `RSSWorldNews.xml` | 200 | 13,317 B | 20 | `Mon, 27 Jan 2025 14:23:00 -0500` | 内容冻结在 2025-01-27 |
| `RSSOpinion.xml` | 200 | 8,494 B | 13 | `Mon, 27 Jan 2025 13:47:00 -0500` | 同上 |
| `RSSMarketsMain.xml` | 200 | 12,752 B | 20 | `Mon, 27 Jan 2025 14:26:00 -0500` | 同上 |
| `WSJcomUSBusiness.xml` | 200 | 18,269 B | 20 | `Fri, 24 Jan 2025 15:37:00 -0500` | 同上 |
| `RSSWSJD.xml` | 200 | 12,604 B | 20 | `Mon, 27 Jan 2025 13:17:00 -0500` | 同上 |
| `RSSBusiness/RSSTechnology/RSSEconomy/RSSWorldNewsNow…` | 403 | 111 B | — | — | 已下线 |

> 搜索依据与实测完全一致：feeder.co 的 WSJ feed 知识库写明「`wsj.com/xml/rss` 下的订阅源于 2018/2019 年停止更新，`feeds.a.dj.com` 下的订阅源于 **2025 年 1 月 27 日**停止更新」，并给出新地址 `feeds.content.dowjones.io`：https://feeder.co/zh-hans/knowledge-base/rss-content/wall-street-journal-rss-feeds/

**RSS item 结构要点（新域名实测）：**
```xml
<item>
  <guid isPermaLink="false">WP-WSJ-0004087766</guid>
  <title>Behind France&#x2019;s Unrest Lies a Historic Decline in Spending Power</title>
  <description>As inflation rises, real wages in France are going in the opposite direction, fueling protests.</description>
  <link>https://www.wsj.com/world/europe/behind-frances-unrest-…-ab0c7d65?mod=rss_worldnews</link>
  <pubDate>Thu, 26 Nov 2026 03:00:00 GMT</pubDate>
  <dc:creator>Noemie Bisserbe</dc:creator>
  <media:content url="https://images.wsj.net/im-66108926" medium="image" type="image/jpeg">
    <media:credit>Gabriel Gauffre</media:credit>
  </media:content>
</item>
```
- 字段：标题、1–2 句摘要（`description`）、`link`、`pubDate`、`dc:creator`、`media:content` 配图；**无 `content:encoded`（无全文）**。
- **付费标记差异（重要）**：
  - 旧域名 `feeds.a.dj.com` 的 item **带付费标记**：`<category domain="AccessClassName">PAID</category>`（实测 `RSSWorldNews` 旧 feed 20 条中 20 条带 PAID，`RSSOpinion` 13/13、`RSSMarketsMain` 20/20）。
  - **新域名 `feeds.content.dowjones.io` 的 item 已不带任何 `<category>` / PAID 标记** → 不能用 `AccessClassName=PAID` 判断付费墙；App 对 WSJ 统一按「摘要 + 外链」处理即可。
- 文章链接正则（两种并存）：
  ```regex
  ^https://www\.wsj\.com/articles/[a-z0-9-]+-[0-9a-f]{6,}$
  ^https://www\.wsj\.com/(?:world|business|markets|tech|opinion|finance|politics|us|economy|life-arts|real-estate)/[a-z0-9-]+-[0-9a-f]{6,}(?:\?.*)?$
  ```

#### 首页与文章页 HTML 结构
- **本地不可达**（`www.wsj.com` TCP 超时，`www.wsj.com/rss` 亦超时）：未做 HTML 取证。App 应**只做 RSS 标题/摘要展示 + 外链打开**，不要内置文章正文抓取（即使有代理，WSJ 付费墙与反爬也很强）。
- `feeds.content.dowjones.io` 实测响应头带 `ETag`（如 `etag: W/"ca55-…"`）→ 支持条件请求，可降低流量。

#### 特殊处理
| 项 | 说明 |
|----|------|
| 付费墙 | 原文需订阅；新 feed 无 PAID 标记，旧 feed 有 `AccessClassName=PAID`（但旧 feed 已停更，仅作知识记录） |
| UA/Referer | 新域名 `curl` 默认 UA 即可 200；无需 Referer。若未来出现 403，先尝试常规浏览器 UA |
| 编码 | UTF-8（`application/xml; charset=utf-8`） |
| 时间 | RFC 822 GMT；新 feed 内条目大致按发布时间倒序，但同一时间点条目较多，入库应按 `guid` 去重并按 pubDate 排序 |
| 缓存 | `ETag` 可用；无 `Last-Modified` |

#### 内置说明文案
> 《华尔街日报》英文 RSS（Dow Jones 官方 feed），覆盖全球政治、市场与科技。旧域名已于 2025 年 1 月停更，本目录使用新分发域名；原文需订阅，客户端展示标题与摘要。

---

### 2.5 华尔街日报中文（cn.wsj.com）

#### 基本信息
| 字段 | 内容 |
|------|------|
| 中文名 | 华尔街日报中文网 |
| 首页 | `https://cn.wsj.com/`（**本地不可达**，TCP 超时） |
| 官方 RSS 目录页 | **`https://cn.wsj.com/zh-hans/rss`**（官方 RSS 页面；需代理访问；具体子 feed 地址**本地无法核验**，见下） |
| 备用/镜像 | 无官方镜像。旧版地址（`http://cn.wsj.com/gb/rss02.xml`、`http://chinese.wsj.com/gb/rss02.xml` 等）为 2013 年前后旧版 RSS，早已废弃（见 2019 年 OPML 存档 https://raw.githubusercontent.com/inchoong/go/master/tips/feedly(2019-10-25).opml），**不要内置** |
| 语言 / 类别 | 简体中文（另有繁体 `/zh-hant/`） / 国际、中国、金融市场、经济、商业、科技、生活与理财、专栏与观点 |

#### 本地可达性验证
| URL | 结果 |
|-----|------|
| `https://cn.wsj.com/`、`https://cn.wsj.com/zh-hans`、`https://cn.wsj.com/zh-hans/rss`、`http://cn.wsj.com/`、`https://cn.wsj.com/zh-hans/rss/RSSWorldNews.xml` | **全部 TCP 超时（本地不可达）**，`curl` 返回码 000 |
| `https://feeds.cn.wsj.com/` | TCP 超时（不存在/不可达） |

**从搜索中查到的官方地址与依据：**
- 官方 RSS 页面：`https://cn.wsj.com/zh-hans/rss`
  - feeder.co 的 RSS 源发现页给出的「cn.wsj.com 的 RSS 订阅源 URL」即此地址：https://feeder.co/discover/0198012770/cn-wsj-com
  - 多个 OPML/社区列表同样把它当作 WSJ 中文源入口（如 linux.do 讨论帖中的 OPML：`xmlUrl="https://cn.wsj.com/zh-hans/rss"`）
- 该页在浏览器可正常打开，但**对 RSS 阅读器有反爬**：Folo 的 issue 记录「链接在浏览器上可以正常打开，在 Follow 上 401」——https://github.com/RSSNext/Folo/issues/1037 ；V2EX 讨论亦佐证「网页访问完全没问题，但大部分 RSS reader 无法获取」——https://global.v2ex.co/t/1026893
- 因此**具体子 feed 的 XML 地址无法从大陆网络确认**。目录中应把该源标为「官方 RSS 目录页（待核验子 feed）+ 反爬 + 需代理」，而不是伪造一个 feed URL。

#### 建议的核验步骤（留给有代理的构建/测试环境）
1. 用浏览器/`curl`（带常规浏览器 UA、Referer `https://cn.wsj.com/`）打开 `https://cn.wsj.com/zh-hans/rss`；
2. 在返回 HTML 中找 `<link rel="alternate" type="application/rss+xml" href="…">` 或页面里的 `.xml` 链接，得到每个栏目的真实 feed；
3. 验证 feed 的 `Content-Type` 与最新 `pubDate`；若返回 401/403，尝试补 `Cookie`/`Referer`，或将请求频率降至 ~30 分钟一次；
4. 若仍不可用，App 侧降级为「只显示栏目入口外链」或直接关闭该源。

#### 首页与文章页 HTML 结构
- **本地不可达，未取证**。搜索快照显示栏目结构为：首页 / 国际 / 中国 / 金融市场 / 经济 / 商业 / 科技 / 生活与理财 / 专栏与观点；文章链接形如 `https://cn.wsj.com/articles/<中文标题编码>-<id>`（来自 RSSHub 相关 PR 的样例：https://fastgit.hanada.info/DIYgod/RSSHub/pull/19577）。
- 建议：即使将来可访问，也优先使用官方 feed；HTML 抓取仅作兜底。

#### 特殊处理
| 项 | 说明 |
|----|------|
| 网络 | 大陆直连不可用（TCP 超时）；需代理 |
| 反爬 | 阅读器访问 401/403；需要合适 UA/Referer/Cookie，且不保证稳定 |
| 付费墙 | WSJ 中文同样有订阅墙；未核验 feed 是否带 PAID 标记 |
| 编码 | 预期 UTF-8（未本地验证） |
| 替代方案 | 若产品只想要「WSJ 内容」，可改内置 **WSJ 英文 feed**（`feeds.content.dowjones.io`，已实测可用）；英文源与中文源内容不完全对应，需在 UI 说明 |

#### 内置说明文案
> 《华尔街日报》中文网，提供国际、中国与市场的深度报道。官网 RSS 需代理访问且对阅读器有反爬限制，默认不启用；可在设置中手动开启。

---

### 2.6 FT 中文网（Financial Times 中文版）

#### 基本信息
| 字段 | 内容 |
|------|------|
| 中文名 | FT 中文网 |
| 首页 | `https://www.ftchinese.com/`（**本地不可达**，TCP 超时） |
| 官方 RSS 目录页 | `https://www.ftchinese.com/channel/rss.html`（本地不可达；已通过官方 CloudFront 镜像核验） |
| 官方 RSS（5 个栏目，推荐按列表顺序） | ① 每日更新 `https://www.ftchinese.com/rss/feed`；② 今日焦点 `https://www.ftchinese.com/rss/news`；③ 十大热门文章 `https://www.ftchinese.com/rss/hotstoryby7day`；④ 生活时尚 `https://www.ftchinese.com/rss/lifestyle`；⑤ 马丁·沃尔夫专栏 `https://www.ftchinese.com/rss/column/007000012` |
| 备用/镜像 | **`https://dvbgwk9uh6agi.cloudfront.net/`（FT 官方 CloudFront 分发，本地可直连）**，实测可访问 `/channel/rss.html`、`/rss/*`、`/story/*`；但该域 `robots.txt` 为 `User-agent: * / Disallow: /`，**合规上只建议作调试/核验用途，不建议作为 App 默认抓取入口** |
| 语言 / 类别 | 简体中文（另有繁体 `big5.ftchinese.com`，本地不可达） / 财经、商业、观点、国际 |

#### 本地可达性验证（2026-11-26 实测）
**官方域名：**
| URL | 结果 |
|-----|------|
| `https://www.ftchinese.com/rss/feed` | **TCP 超时（000）** |
| `http://www.ftchinese.com/channel/rss.html`、`https://big5.ftchinese.com/`、`http://big5.ftchinese.com/channel/rss.html`、`http://app003.ftchinese.com/` | TCP 超时 / 连接失败（000） |

**官方 CloudFront 镜像（可直连，用于取证）：**
| URL | HTTP | content-type | 大小 | 条目 | 最新 pubDate（GMT） | 最新标题 |
|-----|------|--------------|------|------|---------------------|----------|
| `https://dvbgwk9uh6agi.cloudfront.net/channel/rss.html` | **200** | `text/html; charset=utf-8` | 45,073 B | — | — | RSS 目录页（列出 5 个 feed 及说明文案） |
| `…/rss/feed` | **200** | `application/rss+xml; charset=utf-8` | 12,383 B | 20 | `Wed, 25 Nov 2026 16:00:00` | 顶住双重压力 达势股份借新店扩张实现增长 |
| `…/rss/news` | **200** | `application/rss+xml; charset=utf-8` | 10,714 B | 20 | `Mon, 16 Nov 2026 16:00:00` | 英伟达董事会不考虑恢复黄仁勋的CEO职位 |
| `…/rss/hotstoryby7day` | **200** | `application/rss+xml; charset=utf-8` | 11,544 B | 20 | `Tue, 24 Nov 2026 16:00:00` | APEC峰会：中美从更加均衡走向战略稳定 |
| `…/rss/lifestyle` | **200** | `application/rss+xml; charset=utf-8` | 12,123 B | 20 | `Thu, 12 Nov 2026 16:00:00` | 从JD•万斯的《共融》看美国新右翼的思想图景 |
| `…/rss/column/007000012` | **200** | `application/rss+xml; charset=utf-8` | 10,384 B | 20 | `Wed, 04 Nov 2026 16:00:00` | AI投资热潮带来的经济风险 |
| `…/story/001111390` | **200** | `text/html; charset=utf-8` | 58,661 B | — | — | 文章页可取证：「英伟达董事会不考虑恢复黄仁勋的CEO职位」 |

- **canonical 地址的证明**：每条 feed 内部都有 `<atom:link href="https://www.ftchinese.com/rss/feed" rel="self" type="application/rss+xml"/>`，即镜像内容对应的官方地址就是 `www.ftchinese.com/rss/*`。
- **注意更新节奏差异**：`/rss/feed` 最新为 11-25（较新）；`/rss/news` 最新仅 11-16（该频道更新偏慢）；`/rss/lifestyle` 11-12；`/rss/column/007000012` 11-04。App 若只选一个，选 **`/rss/feed`**。

**RSS item 结构：**
```xml
<item>
  <title><![CDATA[英伟达董事会不考虑恢复黄仁勋的CEO职位]]></title>
  <link>https://www.ftchinese.com/story/001111390</link>
  <guid isPermaLink="true">https://www.ftchinese.com/story/001111390</guid>
  <pubDate>Mon, 16 Nov 2026 16:00:00 GMT</pubDate>
  <description><![CDATA[特朗普表示对黄仁勋复出持开放态度。董事会表示，在遴选新任首席执行官时，将同时考虑内部和外部候选人。]]></description>
</item>
```
- 只有标题、链接、**1–2 句摘要**、pubDate；无全文。
- pubDate 规律：多为 `16:00:00 GMT`（= 北京时间次日 00:00，按日期批处理发布）。

#### 文章页结构（通过镜像实际 HTML 取证）
| 元素 | 选择器 / 值 |
|------|-------------|
| 标题 | `<h1>`（如「英伟达董事会不考虑恢复黄仁勋的CEO职位」） |
| 正文 | `.story-body` / `#story-body-container`，内部 `<p>` |
| 导语 | `.story-lead`；顶栏 `.story-topper` / `.story-theme`（标签） |
| 作者 | `.story-byline` |
| 时间 | `.story-time` 的 `data-publish-time`（如 `Mon Nov 16 2026 16:00:00 GMT+0000 (Coordinated Universal Time)`），页面可见日期 `2026年11月17日` |
| 付费墙 | 文章页在约 12% 处截断并插入**中文订阅墙**：`您已阅读12%（228字），剩余88%（1691字）包含更多重要信息，订阅以继续探索完整内容…`；结构：`.subscribe-lock-container` → `.lock-block` → `.lock-content`（两条：成为付费会员 / 已会员请登录）→ `.subscribe-btn`（`/subscription`）；被折叠段落 `<p class="greyed-out">` |
| 列表页付费标记 | 首页/栏目列表的标题链接 class 带 `locked`（如 `class="item-headline-link standard locked"`）或 `vip locked`（如 `class="item-headline-link vip locked"`）→ **可据此在列表阶段标注「会员文章」** |

**文章链接正则：**
```regex
^https://www\.ftchinese\.com/story/(?:\d{9}|[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12})$
^https://www\.ftchinese\.com/interactive/[0-9a-f-]{36}$
```
实测首页 **28 个唯一** `/story/` 链接：9 位数字 15 个（如 `/story/001111390`）+ UUID 13 个（如 `/story/03d86fff-81d4-416a-8b5f-b81fe0c15aec`）（按出现次数统计为 29+24=53 处）；另有 `/interactive/<uuid>` 互动报道。

**首页列表结构（镜像实测）：**
- 条目容器：`div.item-container`（含 `XL4 L6 L-half M12 … has-image` 等栅格 class）；标题链接 `a.item-headline-link`；摘要 `.item-lead`；标签 `.item-tag`；付费/会员项在 `a.item-headline-link` 上追加 `locked` / `vip`。

#### 特殊处理
| 项 | 说明 |
|----|------|
| 网络 | 官方域名 `www.ftchinese.com` 大陆不可达；**官方 CloudFront 镜像可直连**（但 robots 禁止抓取，仅建议人工核验/调试） |
| 付费墙 | 是。文章约 12% 后为订阅墙；列表 class `locked`/`vip` 可提前标注。feed 只给摘要 → 正好匹配「摘要+外链」策略 |
| 编码 | 全 UTF-8 |
| UA/Referer | 镜像 `curl` 默认 UA 即可；无需 Referer |
| 缓存 | 镜像响应带 `ETag`（`W/"305f-…"`）与 `x-cache: Miss from cloudfront` |
| 更新节奏 | `/rss/feed` 最勤；`/rss/news` 约每周；`/rss/lifestyle`、专栏更慢 |

#### 内置说明文案
> FT 中文网（英国《金融时报》中文版）提供全球财经、商业与观点文章，多数深度内容需会员订阅。客户端展示标题与摘要，并可标注会员文章。官方域名需代理访问。

---

### 2.7 中文维基百科（zh.wikipedia.org）

#### 基本信息
| 字段 | 内容 |
|------|------|
| 中文名 | 中文维基百科 · 新闻动态（Portal:新闻动态） |
| 首页 | `https://zh.wikipedia.org/`（**本地不可达**） |
| 官方 Atom / API | `https://zh.wikipedia.org/w/api.php`（**本地不可达**）；`action=featuredfeed` 官方栏目 feed（见下） |
| 推荐「新闻/时事」方案 | **方案 A（首选）：`Portal:新闻动态` 页面 raw wikitext / API parse**；方案 B：首页 `Template:Itn` 模板 5–6 条；方案 C：`Special:RecentChanges` Atom（噪音大）；方案 D：`action=featuredfeed` 官方栏目 Atom（无「新闻动态」，只有特色内容/历史上的今天） |
| 语言 / 类别 | 中文（简体/繁体自动转换） / 百科、时事、背景资料 |

#### 本地可达性验证
| URL | 结果 |
|-----|------|
| `https://zh.wikipedia.org/w/api.php`、`https://zh.wikipedia.org/w/index.php?title=Portal:新闻动态&action=raw` | **TCP 超时（000）→ 本地不可达** |
| `https://www.wikipedia.org/`、`https://zh.m.wikipedia.org/`、`https://zh.wiktionary.org/`、`https://commons.wikimedia.org/`、`https://meta.wikimedia.org/`、`https://api.wikimedia.org/`、`https://zh.wikinews.org/` | **全部 TCP 超时（000）** → Wikimedia 全站不可达，不单是 zh.wikipedia |
| 结论 | 维基百科源**必须经代理**才能抓取；本目录只给出官方 API/Atom 方案与解析建议，本地无法做 HTML 取证 |

#### 推荐方案（按优先级）

**方案 A（首选）— `Portal:新闻动态` 的 raw wikitext（适合「新闻/时事」）**
```
# 最新版本 wikitext
https://zh.wikipedia.org/w/index.php?title=Portal:新闻动态&action=raw

# 或走 API（返回 JSON，含页面标题/时间戳，便于增量去重）
https://zh.wikipedia.org/w/api.php?action=parse&page=Portal:新闻动态&prop=wikitext&format=json&formatversion=2

# 增量：只取某次修订之后的版本
https://zh.wikipedia.org/w/api.php?action=query&prop=revisions&titles=Portal:新闻动态&rvprop=ids|timestamp|content&rvslots=main&format=json&formatversion=2&rvstartid=<上次revid>
```
- 页面结构：按月归档，**每月一个子页面**（子页命名推断为 `Portal:新闻动态/2026年11月`，需在代理环境核验；依据：「新闻动态候选」页多次出现「现时是2026年11月」「提交新闻时请同时具列于相关月份页面」），首页只显示最新 5–6 条（`Template:Itn`，候选页提到「管理员更新{{Itn}}后…」）。
- 解析建议：raw wikitext 是「* 日期 - 事件描述（含 `[[条目]]` 链接）」的列表；用正则提取 `\[\[([^\]|]+)` 得到条目名，拼 `https://zh.wikipedia.org/wiki/<条目>`；同时保留事件文字做摘要。需处理模板（`{{...}}`）、引用（`<ref>`）、繁简与 `-{}-` 转换标记。
- 依据：维基百科《首页更新指南》「新闻动态」一节（通常 5 条，允许增至 6 条，新消息置前）：https://www.wikiwand.com/zh/Wikipedia:%E9%A6%96%E9%A1%B5%E6%9B%B4%E6%96%B0%E6%8C%87%E5%8D%97 ；《维基百科:新闻动态》说明：https://www.wikiwand.com/zh-cn/Wikipedia:%E6%96%B0%E8%81%9E%E5%8B%95%E6%85%8B

**方案 B（兜底）— 首页 `Template:Itn` 模板内容**
```
https://zh.wikipedia.org/w/api.php?action=query&prop=revisions&titles=Template:Itn&rvprop=content&rvslots=main&format=json&formatversion=2
```
- 与首页「新闻动态」栏目同源，条数少（5–6 条），但结构稳定、变更频率低。

**方案 C（不推荐单独作为新闻源）— `Special:RecentChanges` 的 Atom feed**
```
https://zh.wikipedia.org/w/index.php?title=Special:RecentChanges&feed=atom&hidebots=1&namespace=0
```
- 这是**全站编辑流**（每天数千条），不是新闻条目；仅适合做「条目更新监控」。若要关联新闻动态，可用 `Special:RecentChangesLinked/Portal:新闻动态?feed=atom` 只看该门户链出页面的改动，但仍是编辑流。

**方案 D（官方栏目 Atom，但无「新闻动态」栏目）— `action=featuredfeed`**
```
https://zh.wikipedia.org/w/api.php?action=featuredfeed&feedformat=atom&feed=featured   # 特色内容
https://zh.wikipedia.org/w/api.php?action=featuredfeed&feedformat=atom&feed=dyk        # 你知道吗
https://zh.wikipedia.org/w/api.php?action=featuredfeed&feedformat=atom&feed=good       # 优良条目
https://zh.wikipedia.org/w/api.php?action=featuredfeed&feedformat=atom&feed=onthisday   # 历史上的今天
https://zh.wikipedia.org/w/api.php?action=featuredfeed&feedformat=atom&feed=potd       # 每日图片
```
- 官方参数：`feedformat` 取 `atom|rss`（默认 rss），`feed` 必填，可选值 `dyk、featured、good、onthisday、potd`；**官方没有「新闻动态」feed**。
- 依据：MediaWiki API 帮助（`action=featuredfeed`）：https://zh.wikipedia.org/w/api.php?action=help&modules=featuredfeed
- 建议：`feed=onthisday`（历史上的今天）可作为「资讯补充」小栏目，但不是时事新闻；`featured/dyk/good` 与新闻无关。

**方案 E（可选补充）— 中文维基新闻 `zh.wikinews.org`**
```
https://zh.wikinews.org/w/index.php?title=Special:RecentChanges&feed=atom
```
- 维基新闻是「新闻写作」项目，更新量与活跃度远低于维基百科「新闻动态」；同样本地不可达，仅作可选。

**推荐组合**：方案 A（主，取最新 5–6 条新闻动态 + 条目外链）+ 方案 B（兜底）；`feed=onthisday` 可做彩蛋栏目。

#### 特殊处理
| 项 | 说明 |
|----|------|
| 网络 | 所有 Wikimedia 域名大陆不可达（TCP 超时），必须代理 |
| 反爬 | MediaWiki 对匿名 API 有频率限制；建议每 10–30 分钟一次、带 `User-Agent`（Wikimedia 要求 UA 可识别） |
| 内容形态 | raw wikitext 需解析；条目摘要可再调 `action=query&prop=extracts&exintro=1&explaintext=1`（需代理） |
| 编码 | UTF-8 |
| 版权 | 正文 CC BY-SA；App 展示需署名与链接 |

#### 内置说明文案
> 中文维基百科「新闻动态」栏目，每日精选 5–6 条已更新的百科条目，适合作为时事背景补充；需要代理访问。

---

## 3. 额外推荐源（权威可靠 + 中国大陆可直连，均已实测）

### 3.1 中国新闻网（中新网）即时新闻 —— 推荐指数 ★★★★★

| 字段 | 内容 |
|------|------|
| 中文名 | 中国新闻网（中新网）即时新闻 |
| 首页 | `https://www.chinanews.com.cn/` |
| 官方 RSS（主） | **`https://www.chinanews.com.cn/rss/scroll-news.xml`** |
| 栏目 RSS | 国内 `https://www.chinanews.com.cn/rss/china.xml`；国际 `…/rss/world.xml`；财经 `…/rss/finance.xml`；社会 `…/rss/society.xml`（均实测 200、30 条、当日更新） |
| 实测（2026-11-26） | HTTP 200，`text/xml`（UTF-8），14,877 B，30 条；最新 `Thu, 26 Nov 2026 14:44:51 +0800`，标题「爱泼斯坦的死亡谜团」；响应头带 `Last-Modified`/`ETag`（可条件请求） |
| 频道实测 | 国内 15,126 B / 最新 14:46:23；国际 14,909 B / 14:44:51；财经 17,164 B / 14:39:43；社会 14,944 B / 14:19:06 |
| 语言 / 类别 | 简体中文 / 综合、时政、国际、财经 |
| 特殊处理 | 编码 UTF-8；无付费墙；`<item>` 仅 `title/link/description/pubDate`（description 很短，常为作者/栏目名）；无需特殊 UA；China News Service 官方，权威性高、更新极快 |
| 内置文案 | 中新网即时新闻，由中国新闻社主办，24 小时滚动播报国内外时政与社会新闻，更新快、权威可靠。 |

### 3.2 界面新闻 —— 推荐指数 ★★★★☆

| 字段 | 内容 |
|------|------|
| 中文名 | 界面新闻 |
| 首页 | `https://www.jiemian.com/` |
| 官方 RSS | **`https://a.jiemian.com/index.php?m=article&a=rss`** |
| 实测（2026-11-26） | HTTP 200，`text/xml; charset=utf-8`，21,735 B，30 条；最新 `Thu, 26 Nov 2026 14:44:32 +0800`，标题「电池板块震荡走弱，野马电池尾盘跌停」；`lastBuildDate` 同步更新 |
| 语言 / 类别 | 简体中文 / 财经、商业、市场快讯 |
| 特殊处理 | UTF-8；无付费墙标记；item 为 `title/link/description(CDATA, 常含图片)/pubDate/author/guid`；无需特殊 UA；description 较简陋，建议列表只显示标题 |
| 备注 | 属上海报业集团，财经/商业报道权威性较好；以快讯为主，深度稿需外链 |
| 内置文案 | 界面新闻，上海报业集团旗下财经商业媒体，提供市场快讯、公司与行业报道，更新及时。 |

### 3.3 36氪 —— 推荐指数 ★★★★☆

| 字段 | 内容 |
|------|------|
| 中文名 | 36氪 |
| 首页 | `https://36kr.com/` |
| 官方 RSS | **`https://www.36kr.com/feed`** |
| 实测（2026-11-26） | HTTP 200，`application/rss+xml; charset=utf-8`，124,668 B，30 条；最新 `2026-11-26 14:34:16 +0800`，标题「OBSBOT寻影发布三款新品，加速AI影像自动化落地｜最前线」；item 的 `description` 含较完整的正文 HTML 段落（可作为内容源） |
| 语言 / 类别 | 简体中文 / 科技、创投、商业 |
| 特殊处理 | pubDate 为 `yyyy-MM-dd HH:mm:ss +0800`（注意双空格，部分宽松解析器会失败，建议自定义 formatter）；无付费墙；无需特殊 UA |
| 备注 | 与 cnBeta 同属科技赛道但视角偏创投/商业；若 App 科技源只保留一个，优先 cnBeta（RSS 更规范），36氪作为可选补充 |
| 内置文案 | 36氪，专注科技与创投的财经媒体，报道新公司、新产品与融资动态，适合科技商业资讯补充。 |

**另可备选（已知可直连，非本目录主推）：**

| 源 | 官方 RSS | 实测 |
|----|----------|------|
| IT之家 | `https://www.ithome.com/rss/` | 200，`text/xml; charset=utf-8`，200,313 B，60 条，最新 2026-11-26 14:42 +08（科技快讯，量大） |
| 少数派 | `https://sspai.com/feed` | 200，`application/xml; charset=UTF-8`，5,865 B，10 条，最新 2026-11-26 11:13 +08（效率/数码生活） |

> 不建议作为「新闻源」接入的已测不可用项：人民网 RSS（`people.com.cn/rss/*` 最新内容停在 2025-06-05，已停更）、新华网 RSS（`xinhuanet.com/politics/news_politics.xml` 返回 200 但 300 条 item 无 pubDate、内容停在 2022-12，格式已损坏）、中国日报 RSS（`/rss/*.xml` 均 404）、澎湃 `/rss`（返回 HTML 页面）、央视 RSS（403/404）。

---

## 4. 横向对比与接入建议

### 4.1 抓取方式分类

| 类型 | 源 | 实现要点 |
|------|----|----------|
| 标准 RSS/Atom（XML 解析） | cnBeta、WSJ 英文、中国新闻网、界面新闻、36氪、FT（镜像/代理后） | 用 `XMLParser`（Foundation）或第三方，注意 `<![CDATA[`、`dc:creator`、`media:content`、`content:encoded` |
| HTML 列表页发现（无 feed） | 财新、联合早报 | 专用解析器；列表页 → 文章 URL → 文章页取摘要/正文；注意软 404 与相对时间 |
| JSON 接口发现（非公开） | 财新 `gateway.caixin.com/.../homeInterface.jsp` | 作为主路径，HTML 列表作兜底；`attr=5` 判付费 |
| MediaWiki API / raw wikitext | 维基百科 | `action=parse` / `action=raw`；解析 wikitext；需代理 |
| 仅目录页（待核验） | WSJ 中文 | 在代理环境按 §2.5 步骤核验后再接入，否则默认关闭 |

### 4.2 各源付费墙与正文可得性

| 源 | 付费墙 | feed 中正文 | App 内可展示 |
|----|--------|-------------|--------------|
| cnBeta | 无 | 仅摘要（52–227 字） | 标题+摘要+外链（外链会跳 MSN） |
| 财新 | **有**（按 `attr=5`，收费稿占多数） | 无 RSS；文章页免费稿全文、收费稿截断 | 标题+摘要+「付费」角标+外链 |
| 联合早报 | 未检出（抽样） | 无 RSS；文章页全文可取 | 标题+摘要（可抓正文前几段）+外链 |
| WSJ 英文 | 有（原文订阅） | 仅 1–2 句摘要 | 标题+摘要+配图+外链 |
| WSJ 中文 | 有 | 未见 feed | 默认关闭；开启后同 WSJ 英文策略 |
| FT 中文 | **有**（约 12% 处订阅墙） | 仅 1–2 句摘要 | 标题+摘要+「会员」角标+外链 |
| 维基百科 | 无 | raw wikitext（条目链接+事件文字） | 事件文字+条目外链（需代理） |
| 中国新闻网 | 无 | RSS 只有极短 description | 标题+外链（列表页可补摘要） |
| 界面新闻 | 无 | description 含图片、文本少 | 标题+外链 |
| 36氪 | 无 | description 含较完整段落 | 标题+摘要（可用 description 做摘要） |

### 4.3 抓取频率建议

| 源 | 建议间隔 | 理由 |
|----|----------|------|
| cnBeta | 10–15 分钟 | 150 条滚动、更新频繁 |
| 中国新闻网 / 界面 / 36氪 | 10–15 分钟 | 快讯型 |
| 财新（gateway） | 15–30 分钟 | 深度稿为主，降低接口压力 |
| 联合早报 | 15–30 分钟 | 列表页较大（~190 KB），不宜高频 |
| WSJ 英文 | 15–30 分钟 | 带 ETag，可条件请求 |
| FT / WSJ 中文 / 维基百科 | 30 分钟；仅在用户开启代理时启用 | 需代理 + 反爬 + 付费墙，降低触发风控 |

### 4.4 通用实现注意

1. **时间统一**：所有源入库统一转成 ISO8601 UTC；RSS 的 RFC822（含 `-0500`/`GMT`/`+0800`）与时区混用，`ISO8601DateFormatter` 需多格式回退；联合早报列表页的「X分钟前」「13:23」只能做展示，文章页 JSON-LD 才有可靠时间。
2. **软 404 检测**：财新、联合早报、cnBeta 都有「HTTP 200 但内容不是目标」的情况（财新 404 跳转、早报 Page Not Found、cnBeta 跳 MSN）。判定必须看 `Content-Type`、最终 URL、`<title>` 或关键选择器，不能只看状态码。
3. **编码**：本目录所有已实测源均为 UTF-8；但建议解析器保留 **GB18030 兜底**（先读 HTTP `Content-Type` → 再读 XML 声明 → 再读 `<meta charset>` → 最后尝试 UTF-8/GB18030 解码），避免未来接入老中文站点时乱码。本项目 7 源不需要 GBK 特殊处理。
4. **去重**：优先 `guid`/文章 URL（去掉 `?ref=`、`?mod=` 等跟踪参数后归一化）；联合早报、cnBeta 的链接可能带 query。
5. **UA**：建议统一设置可识别 UA，例如 `Guanlan/1.0 (macOS; +https://example.local)`，并在设置中允许用户覆盖；本目录所有可达源用默认 UA 即可，但财新/WSJ/FT 未来可能升级反爬。
6. **法律与版权**：只存标题、摘要、缩略图与外链；不要缓存全文（尤其 FT/WSJ/财新付费文）；维基百科内容按 CC BY-SA 署名。

---

## 5. Seed JSON 建议（Swift Codable）

### 5.1 建议的 Swift 模型

```swift
import Foundation

enum SourceCategory: String, Codable, CaseIterable {
    case tech          // 科技
    case finance       // 财经
    case international // 国际
    case china         // 中国时政
    case southeastAsia // 东南亚/新加坡
    case opinion       // 评论
    case encyclopedia  // 百科/背景
    case lifestyle     // 生活
}

/// 发现方式：决定 App 用哪个解析器
enum DiscoveryKind: String, Codable {
    case rss                    // 标准 RSS/Atom
    case htmlList               // 列表页 HTML（配合 itemLinkRegex）
    case jsonAPI                // 非公开 JSON 接口（财新）
    case mediaWikiRaw           // MediaWiki raw wikitext / API parse
    case mediaWikiFeaturedFeed  // action=featuredfeed
}

struct NewsSourceSeed: Codable, Identifiable {
    let id: String                  // 稳定 slug，如 "cnbeta"
    let name: String                // 中文名
    let homepage: URL
    let feedURL: URL?               // 主 feed；无 RSS 时为 nil
    let alternateURLs: [URL]        // 备用 feed / 镜像 / 频道页
    let category: SourceCategory
    let language: String            // BCP-47，如 "zh-Hans" / "en"
    let discovery: DiscoveryKind
    let parserKey: String           // 解析器标识，如 "cnbeta.rss" / "caixin.json" / "zaobao.list"
    let itemLinkRegex: String?      // htmlList 用：文章链接正则
    let channelURLs: [URL]          // 栏目/频道页（htmlList / jsonAPI 用）
    let requiresProxy: Bool         // 大陆是否必须代理
    let isPaywalled: Bool           // 是否含付费内容（用于 UI 角标）
    let refreshMinutes: Int         // 建议刷新间隔
    let displayDescription: String  // App 内 1–2 句说明
    let notes: String?              // 特殊处理说明（跳转/软404/镜像等）
}
```

### 5.2 示例 seed（可直接映射为 Swift 常量数组 / 远程 JSON）

```json
[
  {
    "id": "cnbeta",
    "name": "cnBeta",
    "homepage": "https://www.cnbeta.com.tw/",
    "feedURL": "https://rss.cnbeta.com.tw/",
    "alternateURLs": [],
    "category": "tech",
    "language": "zh-Hans",
    "discovery": "rss",
    "parserKey": "cnbeta.rss",
    "itemLinkRegex": "^https://www\\.cnbeta\\.com\\.tw/articles/[a-z]+/\\d+\\.htm$",
    "channelURLs": [],
    "requiresProxy": false,
    "isPaywalled": false,
    "refreshMinutes": 15,
    "displayDescription": "cnBeta 以快讯方式报道全球科技与互联网动态，更新频繁；受站点迁移影响，客户端展示 RSS 摘要并保留原文入口。",
    "notes": "www.cnbeta.com.tw 及文章页均 302 到 www.msn.com→www.msn.cn，正文不可抓；RSS 固定 150 条、无 category、UTF-8、无缓存头。"
  },
  {
    "id": "caixin",
    "name": "财新网",
    "homepage": "https://www.caixin.com/",
    "feedURL": null,
    "alternateURLs": [
      "https://other.caixin.com/news/",
      "https://economy.caixin.com/",
      "https://finance.caixin.com/",
      "https://companies.caixin.com/",
      "https://china.caixin.com/",
      "https://international.caixin.com/",
      "https://opinion.caixin.com/"
    ],
    "category": "finance",
    "language": "zh-Hans",
    "discovery": "jsonAPI",
    "parserKey": "caixin.gateway",
    "itemLinkRegex": "^https?://(?:www|economy|finance|companies|china|international|opinion|weekly)\\.caixin\\.com/\\d{4}-\\d{2}-\\d{2}/\\d{9}\\.html$",
    "channelURLs": [
      "https://www.caixin.com/",
      "https://other.caixin.com/news/",
      "https://economy.caixin.com/",
      "https://finance.caixin.com/",
      "https://companies.caixin.com/",
      "https://china.caixin.com/",
      "https://international.caixin.com/",
      "https://opinion.caixin.com/"
    ],
    "requiresProxy": false,
    "isPaywalled": true,
    "refreshMinutes": 20,
    "displayDescription": "财新网以专业、独立的财经调查报道著称，覆盖政经、金融、公司与世界；多数深度文章为付费内容，客户端展示可读摘要。",
    "notes": "官方 RSS 已下线（/rss/ 跳 other.caixin.com/404 且 200）。发现主接口：https://gateway.caixin.com/api/extapi/homeInterface.jsp?subject=100589266&start=1&count=8&type=2（maxes=1000）；attr=4 免费 / attr=5 收费；文章页正文 #Main_Content_Val，时间 #pubtime_baidu，付费判断读 JS 'var attr = \"5\"' 或列表 em[attr=5]。UTF-8。"
  },
  {
    "id": "zaobao",
    "name": "联合早报",
    "homepage": "https://www.zaobao.com/",
    "feedURL": null,
    "alternateURLs": [
      "https://www.zaobao.com/realtime/world",
      "https://www.zaobao.com/realtime/china",
      "https://www.zaobao.com/realtime/sea",
      "https://www.zaobao.com/realtime/singapore",
      "https://www.zaobao.com/news/world",
      "https://www.zaobao.com/news/china",
      "https://www.zaobao.com/finance",
      "https://www.zaobao.com/forum/views"
    ],
    "category": "international",
    "language": "zh-Hans",
    "discovery": "htmlList",
    "parserKey": "zaobao.list",
    "itemLinkRegex": "^https://www\\.zaobao\\.com/news/(?:china|world|singapore|sea)/story\\d{8}-\\d{8}$",
    "channelURLs": [
      "https://www.zaobao.com/realtime/world",
      "https://www.zaobao.com/realtime/china",
      "https://www.zaobao.com/realtime/sea",
      "https://www.zaobao.com/realtime/singapore",
      "https://www.zaobao.com/news/world",
      "https://www.zaobao.com/news/china",
      "https://www.zaobao.com/news/sea",
      "https://www.zaobao.com/news/singapore",
      "https://www.zaobao.com/finance",
      "https://www.zaobao.com/forum/views"
    ],
    "requiresProxy": false,
    "isPaywalled": false,
    "refreshMinutes": 20,
    "displayDescription": "新加坡《联合早报》中文网，聚焦中国、东南亚与国际时政，兼顾财经与评论；官网不提供 RSS，客户端按栏目抓取即时新闻。",
    "notes": "官方 RSS 已关闭，/rss* 均返回 200 的 'Page Not Found' 软 404；sitemap 仅 2016–2019 存档不可用于发现。列表容器 div.common-no-image-article-list-page-load-more-div 内 article > a.article-link；文章页 h1.article-title、正文 article#article-body、时间取 JSON-LD datePublished。相对时间（X分钟前）仅展示用。robots 全允许。"
  },
  {
    "id": "wsj_en",
    "name": "华尔街日报（英文）",
    "homepage": "https://www.wsj.com/",
    "feedURL": "https://feeds.content.dowjones.io/public/rss/RSSWorldNews",
    "alternateURLs": [
      "https://feeds.content.dowjones.io/public/rss/RSSOpinion",
      "https://feeds.content.dowjones.io/public/rss/RSSMarketsMain",
      "https://feeds.content.dowjones.io/public/rss/WSJcomUSBusiness",
      "https://feeds.content.dowjones.io/public/rss/RSSWSJD",
      "https://feeds.content.dowjones.io/public/rss/RSSUSNews",
      "https://feeds.content.dowjones.io/public/rss/RSSArtsCulture",
      "https://feeds.content.dowjones.io/public/rss/RSSStyle",
      "https://feeds.content.dowjones.io/public/rss/RSSPersonalFinance"
    ],
    "category": "international",
    "language": "en",
    "discovery": "rss",
    "parserKey": "dowjones.rss",
    "itemLinkRegex": "^https://www\\.wsj\\.com/(?:articles|[a-z-]+)/[a-z0-9-]+-[0-9a-f]{6,}(?:\\?.*)?$",
    "channelURLs": [],
    "requiresProxy": false,
    "isPaywalled": true,
    "refreshMinutes": 20,
    "displayDescription": "《华尔街日报》英文 RSS（Dow Jones 官方 feed），覆盖全球政治、市场与科技；旧域名已于 2025 年 1 月停更，本目录使用新分发域名。",
    "notes": "可用域名 feeds.content.dowjones.io（feeds.a.dj.com 已于 2025-01-27 停更、勿用）；部分 feed 403 已下线。新 feed 无 <category AccessClassName=PAID>（旧 feed 有）；仅 1–2 句摘要 + dc:creator + media:content 配图，无全文。带 ETag。原文需订阅。"
  },
  {
    "id": "wsj_cn",
    "name": "华尔街日报中文",
    "homepage": "https://cn.wsj.com/",
    "feedURL": null,
    "alternateURLs": ["https://cn.wsj.com/zh-hans/rss"],
    "category": "finance",
    "language": "zh-Hans",
    "discovery": "rss",
    "parserKey": "wsjcn.manual",
    "itemLinkRegex": "^https://cn\\.wsj\\.com/articles/[^/]+$",
    "channelURLs": [],
    "requiresProxy": true,
    "isPaywalled": true,
    "refreshMinutes": 30,
    "displayDescription": "《华尔街日报》中文网，提供国际、中国与市场的深度报道。官网 RSS 需代理访问且对阅读器有反爬限制，默认不启用。",
    "notes": "本地不可达（TCP 超时）。官方 RSS 目录页 https://cn.wsj.com/zh-hans/rss 在浏览器可用，但 reading 器访问 401/403（见 Folo issue #1037、V2EX t/1026893）。具体子 feed 地址需在代理环境核验（找 <link rel=alternate type=application/rss+xml>）。旧版 cn.wsj.com/gb/rss0x.xml 已废弃。"
  },
  {
    "id": "ftchinese",
    "name": "FT 中文网",
    "homepage": "https://www.ftchinese.com/",
    "feedURL": "https://www.ftchinese.com/rss/feed",
    "alternateURLs": [
      "https://www.ftchinese.com/rss/news",
      "https://www.ftchinese.com/rss/hotstoryby7day",
      "https://www.ftchinese.com/rss/lifestyle",
      "https://www.ftchinese.com/rss/column/007000012",
      "https://www.ftchinese.com/channel/rss.html",
      "https://dvbgwk9uh6agi.cloudfront.net/"
    ],
    "category": "finance",
    "language": "zh-Hans",
    "discovery": "rss",
    "parserKey": "ftchinese.rss",
    "itemLinkRegex": "^https://www\\.ftchinese\\.com/(?:story/(?:\\d{9}|[0-9a-f-]{36})|interactive/[0-9a-f-]{36})$",
    "channelURLs": [
      "https://www.ftchinese.com/channel/rss.html"
    ],
    "requiresProxy": true,
    "isPaywalled": true,
    "refreshMinutes": 30,
    "displayDescription": "FT 中文网（英国《金融时报》中文版）提供全球财经、商业与观点文章，多数深度内容需会员订阅；官方域名需代理访问。",
    "notes": "官网域名大陆不可达；官方 CloudFront 镜像 https://dvbgwk9uh6agi.cloudfront.net 可直连（/rss/*、/story/* 实测可用，但 robots Disallow: /，仅建议调试）。feed 仅摘要；/rss/news 更新偏慢（最新 2026-11-16），主推 /rss/feed。文章约 12% 处订阅墙：文本「您已阅读X%…订阅」+ .subscribe-lock-container/.lock-content/.greyed-out；列表 locked/vip class 可标注会员文章。UTF-8。"
  },
  {
    "id": "wikipedia_zh",
    "name": "中文维基百科·新闻动态",
    "homepage": "https://zh.wikipedia.org/",
    "feedURL": null,
    "alternateURLs": [
      "https://zh.wikipedia.org/w/index.php?title=Portal:新闻动态&action=raw",
      "https://zh.wikipedia.org/w/api.php?action=parse&page=Portal:新闻动态&prop=wikitext&format=json&formatversion=2",
      "https://zh.wikipedia.org/w/api.php?action=featuredfeed&feedformat=atom&feed=onthisday"
    ],
    "category": "encyclopedia",
    "language": "zh-Hans",
    "discovery": "mediaWikiRaw",
    "parserKey": "wikipedia.portal",
    "itemLinkRegex": "\\[\\[([^\\]|#]+)",
    "channelURLs": [
      "https://zh.wikipedia.org/wiki/Portal:新闻动态",
      "https://zh.wikipedia.org/wiki/Wikipedia:新闻动态"
    ],
    "requiresProxy": true,
    "isPaywalled": false,
    "refreshMinutes": 30,
    "displayDescription": "中文维基百科「新闻动态」栏目，每日精选 5–6 条已更新的百科条目，适合作为时事背景补充；需要代理访问。",
    "notes": "所有 Wikimedia 域名本地 TCP 超时。首选 Portal:新闻动态 的 raw wikitext / action=parse（按月归档，当月子页如 Portal:新闻动态/2026年11月）；首页 Template:Itn 兜底；action=featuredfeed 只有 featured/dyk/good/onthisday/potd，无「新闻动态」栏目；Special:RecentChanges Atom 噪音大。需解析 wikitext 模板/引用，UTF-8。"
  },
  {
    "id": "chinanews",
    "name": "中国新闻网",
    "homepage": "https://www.chinanews.com.cn/",
    "feedURL": "https://www.chinanews.com.cn/rss/scroll-news.xml",
    "alternateURLs": [
      "https://www.chinanews.com.cn/rss/china.xml",
      "https://www.chinanews.com.cn/rss/world.xml",
      "https://www.chinanews.com.cn/rss/finance.xml",
      "https://www.chinanews.com.cn/rss/society.xml"
    ],
    "category": "china",
    "language": "zh-Hans",
    "discovery": "rss",
    "parserKey": "chinanews.rss",
    "itemLinkRegex": "^https://www\\.chinanews\\.com\\.cn/[a-z]+/\\d{4}/\\d{2}-\\d{2}/\\d+\\.shtml$",
    "channelURLs": [],
    "requiresProxy": false,
    "isPaywalled": false,
    "refreshMinutes": 15,
    "displayDescription": "中新网即时新闻，由中国新闻社主办，24 小时滚动播报国内外时政与社会新闻，更新快、权威可靠。",
    "notes": "200 text/xml UTF-8，30 条/feed，最新 2026-11-26 14:44；channel 4 个栏目均可用；description 极短（多为作者/栏目），App 列表建议只显示标题+外链；带 Last-Modified/ETag。"
  },
  {
    "id": "jiemian",
    "name": "界面新闻",
    "homepage": "https://www.jiemian.com/",
    "feedURL": "https://a.jiemian.com/index.php?m=article&a=rss",
    "alternateURLs": [],
    "category": "finance",
    "language": "zh-Hans",
    "discovery": "rss",
    "parserKey": "jiemian.rss",
    "itemLinkRegex": "^https://www\\.jiemian\\.com/article/\\d+\\.html$",
    "channelURLs": [],
    "requiresProxy": false,
    "isPaywalled": false,
    "refreshMinutes": 15,
    "displayDescription": "界面新闻，上海报业集团旗下财经商业媒体，提供市场快讯、公司与行业报道，更新及时。",
    "notes": "200 text/xml; charset=utf-8，30 条，最新 2026-11-26 14:44；item 含 title/link/description(常含图片)/pubDate/author/guid；无缓存头。"
  },
  {
    "id": "36kr",
    "name": "36氪",
    "homepage": "https://36kr.com/",
    "feedURL": "https://www.36kr.com/feed",
    "alternateURLs": [],
    "category": "tech",
    "language": "zh-Hans",
    "discovery": "rss",
    "parserKey": "36kr.rss",
    "itemLinkRegex": "^https://36kr\\.com/p/\\d+",
    "channelURLs": [],
    "requiresProxy": false,
    "isPaywalled": false,
    "refreshMinutes": 15,
    "displayDescription": "36氪，专注科技与创投的财经媒体，报道新公司、新产品与融资动态，适合科技商业资讯补充。",
    "notes": "200 application/rss+xml; charset=utf-8，30 条，最新 2026-11-26 14:34；pubDate 格式 'yyyy-MM-dd HH:mm:ss +0800'（注意双空格）；description 含较完整 HTML 段落；无缓存头。"
  }
]
```

> 字段说明：`parserKey` 建议在 App 端做成注册表（`protocol SourceParser`），`discovery` 决定用哪类解析器；`channelURLs` 对 RSS 源留空、对 HTML/JSON 源用于多栏目抓取；`requiresProxy` 控制「默认关闭 + 需用户开启」的逻辑；`isPaywalled` 用于列表角标与「仅摘要」策略。

---

## 6. 证据附录

### 6.1 实测命令（节选）

```bash
# 通用探测：状态码 / content-type / 大小 / 最终 URL
curl -s -m 15 -o /dev/null -w "%{http_code} %{content_type} %{size_download} %{url_effective}\n" -L "<URL>"

# CNBeta RSS（150 条、最新 2026-11-26 06:34:52 GMT）
curl -s -m 20 -D - -o cnbeta-rss.xml https://rss.cnbeta.com.tw/
grep -c '<item>' cnbeta-rss.xml                       # → 150
grep -o '<pubDate>[^<]*</pubDate>' cnbeta-rss.xml | head -3

# CNBeta 官网 / 文章页跳转链
curl -s -m 15 -o /dev/null -D - https://www.cnbeta.com.tw/ | head -20
# → HTTP/2 302, location: https://www.msn.com/zh-cn/channel/source/cnBeta.COM/sr-vid-...
curl -s -m 20 -o art.html -w "%{http_code} %{url_effective}\n" -L https://www.cnbeta.com.tw/articles/tech/1588040.htm
# → 200 https://www.msn.cn/zh-cn/channel/source/cnBeta.COM/...（<title>MSN</title>）

# 财新：首页 / 文章页 / 频道页 / RSS 死亡证据
curl -s -m 20 -o caixin-home.html -w "%{http_code} %{content_type} %{size_download}\n" https://www.caixin.com/     # 200 text/html; charset=UTF-8 99165
curl -s -m 20 -o caixin-art.html  -w "%{http_code} %{content_type} %{size_download}\n" https://www.caixin.com/2026-11-26/102508891.html  # 200 70332
curl -s -m 15 -o /dev/null -w "%{http_code} %{url_effective}\n" -L https://www.caixin.com/rss/
# → 200 https://other.caixin.com/404/index.html（软 404）
curl -s -m 15 "https://gateway.caixin.com/api/extapi/homeInterface.jsp?subject=100589266&start=1&count=4&type=2"
# → JSON: count/datas/maxes(=1000)，datas 含 desc/link/time/attr(4|5)/channelDesc

# 联合早报：首页 / 列表页 / 文章页 / RSS 软 404
curl -s -m 20 -o zaobao-home.html -w "%{http_code} %{content_type} %{size_download}\n" https://www.zaobao.com/   # 200 text/html 306520
curl -s -m 20 -o z-art.html -w "%{http_code} %{size_download}\n" https://www.zaobao.com/news/world/story20261126-10060115  # 200 215288
curl -s -m 15 https://www.zaobao.com/rss.xml -o z-rss.html && grep -o '<title>[^<]*</title>' z-rss.html
# → <title>Page Not Found</title>（HTTP 200 软 404）

# WSJ 新旧域名对比
curl -s -m 15 -o wsj-new.xml https://feeds.content.dowjones.io/public/rss/RSSWorldNews
grep -c '<item>' wsj-new.xml; grep -o '<pubDate>[^<]*</pubDate>' wsj-new.xml | head -2
# → 71 条；Thu, 26 Nov 2026 03:00:00 GMT
curl -s -m 10 -o wsj-old.xml https://feeds.a.dj.com/rss/RSSWorldNews.xml
grep -o '<pubDate>[^<]*</pubDate>' wsj-old.xml | head -2
# → Mon, 27 Jan 2025 14:23:00 -0500（已停更）
grep -o 'AccessClassName">PAID' wsj-old.xml | wc -l   # → 20（旧 feed 20 条全 PAID；新 feed 无该标记）

# FT 中文网：官方域名超时 vs 官方 CloudFront 镜像可直连
curl -s -m 15 -o /dev/null -w "%{http_code}\n" https://www.ftchinese.com/rss/feed       # → 000
curl -s -m 20 -o ft-rss.html -w "%{http_code} %{content_type} %{size_download}\n" https://dvbgwk9uh6agi.cloudfront.net/channel/rss.html  # 200 45073
curl -s -m 20 https://dvbgwk9uh6agi.cloudfront.net/rss/feed | head -c 400
# → <atom:link href="https://www.ftchinese.com/rss/feed" rel="self" .../>（证明 canonical 地址）

# 维基百科：全线不可达
for u in https://zh.wikipedia.org/w/api.php https://www.wikipedia.org/ https://api.wikimedia.org/; do
  curl -s -m 8 -o /dev/null -w "$u => %{http_code}\n" "$u"; done   # 全部 000

# 额外推荐源
curl -s -m 15 https://www.chinanews.com.cn/rss/scroll-news.xml | head -c 300     # 200 text/xml
curl -s -m 15 'https://a.jiemian.com/index.php?m=article&a=rss' | head -c 300   # 200 text/xml
curl -s -m 15 https://www.36kr.com/feed | head -c 300                            # 200 application/rss+xml
```

### 6.2 关键实测输出摘要

| 检查项 | 输出 |
|--------|------|
| CNBeta RSS | `202 application/xml; charset=utf-8`（HTTP/1.1 200）、125,375 B、150 items、最新 `Thu, 26 Nov 2026 06:34:52 GMT` |
| CNBeta 官网 | `HTTP/2 302`、`location: https://www.msn.com/zh-cn/channel/source/cnBeta.COM/…`；文章页最终 `www.msn.cn`、`<title>MSN</title>` |
| 财新首页 | `HTTP/2 200`、`text/html; charset=UTF-8`、99,165 B、86 个唯一文章链接 |
| 财新文章页 | 200、70,332 B、`#pubtime_baidu=2026-11-26 13:38:14`、正文 `#Main_Content_Val`、`var attr = "5"`（收费） |
| 财新 RSS | `/rss/` → 200 最终 `https://other.caixin.com/404/index.html`、`<title>404_财新网</title>` |
| 财新 gateway | 200、`application/json;charset=UTF-8`；`maxes=1000`；字段含 `desc/link/time/attr(4/5)/channelDesc` |
| 联合早报首页 | 200、`text/html`、306,520 B、73 个唯一文章链接 |
| 联合早报文章页 | 200、215,288 B、JSON-LD `datePublished=2026-11-26T11:20:34+08:00`、`wordCount=721`、正文 `article#article-body`（7 段/778 字符） |
| 联合早报 RSS | `/rss.xml` → 200 但 `<title>Page Not Found</title>`（软 404） |
| WSJ 新 feed | `RSSWorldNews` 200、51,797 B、71 items、最新 `Thu, 26 Nov 2026 03:00:00 GMT` |
| WSJ 旧 feed | `RSSWorldNews` 200、13,317 B、20 items、最新 `Mon, 27 Jan 2025 14:23:00 -0500`；20/20 带 `AccessClassName=PAID` |
| FT 目录页（镜像） | 200、`text/html; charset=utf-8`、45,073 B，页面列出 5 个 feed |
| FT feed（镜像） | `/rss/feed` 200、`application/rss+xml; charset=utf-8`、12,383 B、20 items、最新 `Wed, 25 Nov 2026 16:00:00 GMT` |
| FT 订阅墙 | 文章页文本 `您已阅读12%（228字），剩余88%（1691字）…订阅…`；`.subscribe-lock-container`、`.lock-content`、`<p class="greyed-out">` |
| 维基百科 | `zh.wikipedia.org / www.wikipedia.org / api.wikimedia.org / commons / meta` 全部 `000`（TCP 超时） |
| 中国新闻网 | 200、`text/xml`、14,877 B、30 items、最新 `Thu, 26 Nov 2026 14:44:51 +0800` |
| 界面新闻 | 200、`text/xml; charset=utf-8`、21,735 B、30 items、最新 `Thu, 26 Nov 2026 14:44:32 +0800` |
| 36氪 | 200、`application/rss+xml; charset=utf-8`、124,668 B、30 items、最新 `2026-11-26 14:34:16 +0800` |

### 6.3 搜索依据链接（被墙站点）

| 主题 | 链接 |
|------|------|
| WSJ 新 feed 域名 / 旧域名停更时间（2025-01-27） | https://feeder.co/zh-hans/knowledge-base/rss-content/wall-street-journal-rss-feeds/ |
| WSJ feed 英文版说明（同源） | https://feeder.co/knowledge-base/rss-content/wall-street-journal-rss-feeds/ |
| cn.wsj.com 官方 RSS 入口 | https://feeder.co/discover/0198012770/cn-wsj-com |
| cn.wsj.com RSS 阅读器 401 佐证 | https://github.com/RSSNext/Folo/issues/1037 |
| WSJ 中文 RSS 反爬讨论 | https://global.v2ex.co/t/1026893 |
| FT 中文网官方 RSS 页（本地不可达，镜像可核验） | https://www.ftchinese.com/channel/rss.html（镜像 https://dvbgwk9uh6agi.cloudfront.net/channel/rss.html ） |
| 财新网 RSSHub 路由与付费说明（社区方案；本机不可达，依据为搜索摘要） | https://docs.rsshub.app/routes/caixin |
| 联合早报原生 RSS 已关闭 | https://m.php.cn/faq/2866443.html |
| 联合早报 RSSHub 路由（社区镜像，非官方；本机不可达，依据为搜索摘要） | https://docs.rsshub.app/zh/routes/zaobao |
| 维基百科 action=featuredfeed 官方参数 | https://zh.wikipedia.org/w/api.php?action=help&modules=featuredfeed |
| 维基百科《首页更新指南》新闻动态规则 | https://www.wikiwand.com/zh/Wikipedia:%E9%A6%96%E9%A1%B5%E6%9B%B4%E6%96%B0%E6%8C%87%E5%8D%97 |
| 《维基百科:新闻动态》说明 | https://www.wikiwand.com/zh-cn/Wikipedia:%E6%96%B0%E8%81%9E%E5%8B%95%E6%85%8B |
| 维基百科新闻动态候选页（当月/月度归档佐证） | https://zh.wikipedia.org/w/index.php?title=Wikipedia:%E6%96%B0%E9%97%BB%E5%8A%A8%E6%80%81%E5%80%99%E9%80%89 |

> 说明：上表中 `docs.rsshub.app`、`wikiwand.com`、`github.com`（部分页面）与全部 `zh.wikipedia.org` 链接在**本机网络下不可达**，仅用于标注「搜索摘要的来源」；它们不是观澜要抓取的目标地址。实际抓取地址均为正文中已实测的 URL。

---

## 7. 风险与后续核验清单

| # | 事项 | 风险等级 | 建议 |
|---|------|---------|------|
| 1 | CNBeta 官网迁移 MSN，RSS 是唯一入口；未来 RSS 也可能变动 | 中 | 监控 feed 的 `channel/pubDate` 与 200 状态；若连续 24h 无更新则降级并提示 |
| 2 | 财新 gateway 为非公开接口，可能变更/限流 | 中 | 以频道页 HTML 作兜底；请求加 UA、限频；接口字段做容错 |
| 3 | 联合早报列表页为 Astro SSR，DOM class 可能重构 | 中 | 优先用 JSON-LD/内嵌 astro-island props 兜底；解析失败要有降级 |
| 4 | WSJ 新 feed 域名是否长期稳定 | 低-中 | 新 feed 带 ETag、更新正常；同时监控旧域名是否恢复（不依赖） |
| 5 | cn.wsj.com 子 feed 地址未核验 | 高 | 在代理环境按 §2.5 步骤核验后再启用；否则默认关闭 |
| 6 | FT 官方域名被墙、镜像 robots 禁止抓取 | 中 | 默认关闭；镜像仅人工调试；建议在设置中明确「需代理/可能不可用」 |
| 7 | 维基百科全站不可达 | 高 | 默认关闭；提供「需要代理」说明；raw wikitext 解析器独立可测 |
| 8 | 付费墙内容合规 | 中 | 只存摘要+外链，不缓存全文；UI 明确标注「付费/会员」 |
| 9 | 编码兜底 | 低 | 本批源全 UTF-8，但保留 GB18030 尝试逻辑 |
| 10 | 软 404 误判 | 中 | 以 content-type + 最终 URL + title/关键选择器联合判断，而非仅 HTTP 状态码 |

---

*文档生成：2026-11-26，由新闻源调研员基于本地 `curl` 实测与公开搜索摘要整理。所有未能在本地验证的地址均已标注「本地不可达/待核验」，未使用任何绕过网络限制或付费墙的手段。*
