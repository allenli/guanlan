import SwiftUI
import AppKit
import WebKit

// MARK: - 阅读器根视图

struct ReaderView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            if let article = model.selectedArticle {
                ReaderDetailView(article: article, source: model.selectedSource)
                    .id(article.id)
            } else {
                ReaderPlaceholderView()
            }
        }
        .background(InstrumentColor.background)
    }
}

// MARK: - 阅读详情

struct ReaderDetailView: View {
    let article: Article
    let source: NewsSource?

    @EnvironmentObject private var model: AppModel
    @Environment(\.instrumentAccent) private var accent
    @State private var originalLoading = false
    @State private var originalError: String?
    @State private var readerProgress: Double = 0
    @State private var translatedArticle: TranslatedArticle?
    @State private var showingTranslation = false

    private var settings: AppSettings { model.store.settings }
    private var readerSettings: ReaderSettings { settings.reader }
    private var cachedBody: ExtractedArticleBody? { model.bodyCache[article.id] }
    private var bodyError: String? { model.bodyErrors[article.id] }
    private var isLoadingBody: Bool { model.bodyLoadingID == article.id }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle().fill(InstrumentColor.stroke).frame(height: 1)
            contentPane
        }
        .background(InstrumentColor.background)
        .onChange(of: cachedBody?.textLength) { _, _ in
            translatedArticle = nil
            showingTranslation = false
        }
    }

    // MARK: 顶部

    private var header: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 6) {
                SourceBadge(source: source, showHealth: false)
                Text("·")
                    .foregroundStyle(InstrumentColor.textFaint)
                Text(DateDisplay.relative(article.timelineDate))
                    .font(InstrumentFont.ui(10.5))
                    .foregroundStyle(InstrumentColor.textSecondary)
                Text("· 阅读约 \(displayReadingMinutes) 分钟")
                    .font(InstrumentFont.ui(10.5))
                    .foregroundStyle(InstrumentColor.textTertiary)
                PaywallTag(status: article.paywall)

                Spacer(minLength: 4)

                if let position = model.selectedArticlePosition {
                    Text("\(position.index)/\(position.total)")
                        .font(InstrumentFont.mono(8.5))
                        .foregroundStyle(InstrumentColor.textFaint)
                }

                IconActionButton(symbol: "chevron.up", help: "上一篇（⌘[）", size: 24) {
                    model.selectPreviousArticle()
                }
                .disabled(!canGoPrevious)

                IconActionButton(symbol: "chevron.down", help: "下一篇（⌘]）", size: 24) {
                    model.selectNextArticle()
                }
                .disabled(!canGoNext)

                IconActionButton(
                    symbol: article.isFavorite ? "star.fill" : "star",
                    help: article.isFavorite ? "取消收藏（⌘D）" : "收藏（⌘D）",
                    active: article.isFavorite,
                    size: 24
                ) {
                    model.toggleFavorite(article)
                }

                IconActionButton(
                    symbol: article.isRead ? "envelope.open" : "envelope.badge",
                    help: article.isRead ? "标为未读（⇧⌘E）" : "标为已读（⇧⌘E）",
                    size: 24
                ) {
                    model.markRead(!article.isRead, article: article)
                }

                moreMenu
            }

            Text(article.title)
                .font(InstrumentFont.display(25, weight: .bold))
                .foregroundStyle(InstrumentColor.textPrimary)
                .lineSpacing(3)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if showingTranslation,
               let translatedArticle,
               !translatedArticle.title.isEmpty,
               translatedArticle.title != article.title {
                Text(translatedArticle.title)
                    .font(InstrumentFont.display(16, weight: .medium))
                    .foregroundStyle(InstrumentColor.textSecondary)
                    .lineSpacing(2)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 7) {
                modePicker
                if #available(macOS 15.0, *), model.readerMode == .reader, isEnglishContent {
                    ReaderTranslationControl(
                        title: article.title,
                        contentHTML: translatableContentHTML,
                        isBodyLoading: isLoadingBody,
                        showingTranslation: $showingTranslation,
                        hasTranslation: translatedArticle != nil,
                        onTranslated: { translated in
                            translatedArticle = translated
                            showingTranslation = true
                        },
                        onError: { message in
                            model.showToast(message, style: .warning)
                        }
                    )
                }
                Button {
                    model.readerMode = .reader
                    translatedArticle = nil
                    showingTranslation = false
                    Task { await model.loadBody(for: article, force: true) }
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                        .font(InstrumentFont.ui(9.5, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(InstrumentColor.textSecondary)
                .help("重新抓取正文")

                Button {
                    model.openOriginal(article)
                } label: {
                    Label("原文", systemImage: "arrow.up.right.square")
                        .font(InstrumentFont.ui(9.5, weight: .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent.primary)
                .help("在默认浏览器中打开原文")

                Spacer(minLength: 4)

                fontStepper
                readerSettingsMenu
            }
        }
        .padding(.horizontal, 26)
        .padding(.top, 18)
        .padding(.bottom, 11)
        .background(InstrumentColor.background)
        .overlay(alignment: .bottom) {
            readingProgressBar
        }
    }

    private var translatableContentHTML: String {
        if let body = cachedBody, body.textLength > 0 {
            return body.contentHTML
        }
        let feedText = HTMLText.plainText(article.contentHTML ?? "")
        if feedText.count >= 60, let content = article.contentHTML {
            return content
        }
        let summary = article.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !summary.isEmpty else { return "" }
        return summary
            .components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { "<p>\(HTMLText.escape($0))</p>" }
            .joined()
    }

    private var isEnglishContent: Bool {
        ArticleTranslation.isLikelyEnglish(
            title: article.title,
            contentHTML: translatableContentHTML,
            sourceLanguage: source?.language
        )
    }

    private var displayReadingMinutes: Int {
        if let body = cachedBody {
            return max(1, Int(ceil(Double(body.textLength) / 380.0)))
        }
        return article.readingMinutes
    }

    private var readingProgressBar: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Color.clear
                if model.readerMode == .reader {
                    Rectangle()
                        .fill(accent.primary.opacity(0.85))
                        .frame(width: max(0, geometry.size.width * readerProgress), height: 1.5)
                }
            }
        }
        .frame(height: 1.5)
        .allowsHitTesting(false)
    }

    private var modePicker: some View {
        HStack(spacing: 1) {
            ForEach(ReaderMode.allCases) { mode in
                Button {
                    model.readerMode = mode
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: mode.symbol)
                            .font(.system(size: 8, weight: .semibold))
                        Text(mode.title)
                            .font(InstrumentFont.ui(9.5, weight: .medium))
                    }
                    .foregroundStyle(model.readerMode == mode ? accent.primary : InstrumentColor.textTertiary)
                    .padding(.horizontal, 7)
                    .frame(height: 22)
                    .background(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(model.readerMode == mode ? accent.primary.opacity(0.12) : Color.clear)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(InstrumentColor.subtleFill)
        )
    }

    private var fontStepper: some View {
        HStack(spacing: 1) {
            Button {
                changeFontSize(-1)
            } label: {
                Image(systemName: "textformat.size.smaller")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(InstrumentColor.textSecondary)
                    .frame(width: 22, height: 24)
            }
            .buttonStyle(.plain)
            .help("缩小字号")

            Text("\(Int(readerSettings.fontSize))")
                .font(InstrumentFont.mono(8.5, weight: .medium))
                .foregroundStyle(InstrumentColor.textTertiary)
                .frame(width: 18)

            Button {
                changeFontSize(1)
            } label: {
                Image(systemName: "textformat.size.larger")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(InstrumentColor.textSecondary)
                    .frame(width: 22, height: 24)
            }
            .buttonStyle(.plain)
            .help("放大字号")
        }
        .padding(2)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(InstrumentColor.subtleFill)
        )
    }

    private var readerSettingsMenu: some View {
        Menu {
            Section("主题") {
                Picker("主题", selection: Binding(
                    get: { readerSettings.theme },
                    set: { theme in model.updateSettings { $0.reader.theme = theme } }
                )) {
                    ForEach(ReaderTheme.allCases) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
                .pickerStyle(.inline)
            }
            Section("字体") {
                Picker("字体", selection: Binding(
                    get: { readerSettings.fontFamily },
                    set: { family in model.updateSettings { $0.reader.fontFamily = family } }
                )) {
                    ForEach(ReaderFontFamily.allCases) { family in
                        Text(family.title).tag(family)
                    }
                }
                .pickerStyle(.inline)
            }
            Section("行距") {
                Picker("行距", selection: Binding(
                    get: { readerSettings.lineHeight },
                    set: { value in model.updateSettings { $0.reader.lineHeight = value } }
                )) {
                    Text("紧凑").tag(1.6)
                    Text("标准").tag(1.8)
                    Text("宽松").tag(2.05)
                }
                .pickerStyle(.inline)
            }
            Section("自动阅读") {
                Toggle("自动标记已读", isOn: Binding(
                    get: { readerSettings.autoMarkRead },
                    set: { value in model.updateSettings { $0.reader.autoMarkRead = value } }
                ))
                Toggle("自动抓取全文", isOn: Binding(
                    get: { readerSettings.autoFetchFullText },
                    set: { value in model.updateSettings { $0.reader.autoFetchFullText = value } }
                ))
            }
            Divider()
            Button("恢复阅读器默认设置") { model.resetReaderSettings() }
        } label: {
            Image(systemName: "textformat")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(InstrumentColor.textSecondary)
                .frame(width: 26, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(InstrumentColor.subtleFill)
                )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("阅读设置")
    }

    private var moreMenu: some View {
        Menu {
            Button("刷新正文") {
                model.readerMode = .reader
                Task { await model.loadBody(for: article, force: true) }
            }
            Divider()
            Button("复制文章标题") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(article.title, forType: .string)
                model.showToast("标题已复制", style: .success)
            }
            Button("复制文章链接") { model.copyLink(article) }
            Divider()
            Button("在浏览器中打开原文") { model.openOriginal(article) }
            if let source {
                Button("打开「\(source.name)」主页") { model.openSourceHomepage(source) }
                Button("只看「\(source.name)」的文章") {
                    model.selectSidebar(.source(source.id))
                }
            }
            Divider()
            Button(article.isRead ? "标为未读" : "标为已读") {
                model.markRead(!article.isRead, article: article)
            }
            Button(article.isFavorite ? "取消收藏" : "收藏") {
                model.toggleFavorite(article)
            }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(InstrumentColor.textSecondary)
                .frame(width: 24, height: 24)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("更多操作")
    }

    private var canGoPrevious: Bool {
        guard let position = model.selectedArticlePosition else { return false }
        return position.index > 1
    }

    private var canGoNext: Bool {
        guard let position = model.selectedArticlePosition else { return false }
        return position.index < position.total
    }

    // MARK: 内容区

    private var contentPane: some View {
        ZStack {
            InstrumentColor.background

            VStack(spacing: 0) {
                if hasStatusBanner {
                    statusBanner
                        .padding(.horizontal, 26)
                        .padding(.top, 12)
                }

                ZStack {
                    Palette.readerBackground(readerSettings.theme)

                    switch model.readerMode {
                    case .reader:
                        ReaderWebView(
                            html: readerHTML,
                            baseURL: URL(string: article.link),
                            readerSettings: readerSettings,
                            onProgress: { progress in
                                readerProgress = progress
                            }
                        )
                        .id("reader-\(article.id)")
                        .overlay(alignment: .center) {
                            if isBodyLoadingOverlayVisible {
                                loadingOverlay
                            }
                        }
                    case .original:
                        OriginalWebView(
                            url: URL(string: article.link),
                            userAgent: settings.network.effectiveUserAgent,
                            isLoading: $originalLoading,
                            errorMessage: $originalError
                        )
                        .id("original-\(article.id)")
                        .overlay(alignment: .center) {
                            if originalLoading {
                                loadingOverlay
                            } else if let originalError {
                                originalErrorOverlay(originalError)
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(InstrumentColor.stroke, lineWidth: 1)
                )
                .padding(.horizontal, 24)
                .padding(.top, hasStatusBanner ? 10 : 18)
                .padding(.bottom, 20)
                .frame(maxHeight: .infinity)
            }
            .frame(maxWidth: 1000)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var isBodyLoadingOverlayVisible: Bool {
        isLoadingBody && cachedBody == nil && HTMLText.plainText(article.contentHTML ?? article.summary).count < 120
    }

    private var loadingOverlay: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.7)
                .frame(width: 14, height: 14)
            Text("正在抓取正文…")
                .font(InstrumentFont.ui(10.5))
                .foregroundStyle(InstrumentColor.textSecondary)
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(InstrumentColor.panelRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .strokeBorder(InstrumentColor.stroke, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.3), radius: 12, y: 4)
    }

    private func originalErrorOverlay(_ message: String) -> some View {
        VStack(spacing: 9) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 20, weight: .light))
                .foregroundStyle(InstrumentColor.amber)
            Text("原网页无法加载")
                .font(InstrumentFont.ui(12, weight: .semibold))
                .foregroundStyle(InstrumentColor.textPrimary)
            Text(message)
                .font(InstrumentFont.ui(10.5))
                .foregroundStyle(InstrumentColor.textTertiary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
            HStack(spacing: 8) {
                Button("重试") { reloadOriginal() }
                    .buttonStyle(InstrumentQuietButtonStyle(compact: true))
                Button("在浏览器中打开") { model.openOriginal(article) }
                    .buttonStyle(InstrumentPrimaryButtonStyle(compact: true))
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(InstrumentColor.panelRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(InstrumentColor.stroke, lineWidth: 1)
        )
    }

    // MARK: 提示条

    private var hasStatusBanner: Bool {
        bodyError != nil
            || cachedBody?.fallbackNote != nil
            || cachedBody?.paywallHint != nil
            || (article.paywall == .paid && cachedBody == nil)
            || shouldShowFetchHint
    }

    @ViewBuilder
    private var statusBanner: some View {
        if let bodyError {
            bannerView(
                code: "正文抓取失败",
                symbol: "exclamationmark.triangle.fill",
                tint: InstrumentColor.amber,
                text: "无法抓取全文：\(bodyError)",
                actions: [
                    BannerAction(title: "重试") { Task { await model.loadBody(for: article, force: true) } },
                    BannerAction(title: "打开原文") { model.openOriginal(article) }
                ]
            )
        } else if let note = cachedBody?.fallbackNote {
            bannerView(
                code: "RSS 摘要",
                symbol: "arrow.triangle.branch",
                tint: accent.primary,
                text: note,
                actions: [
                    BannerAction(title: "重试") { Task { await model.loadBody(for: article, force: true) } },
                    BannerAction(title: "打开原文") { model.openOriginal(article) }
                ]
            )
        } else if let hint = cachedBody?.paywallHint ?? (article.paywall == .paid && cachedBody == nil ? "该文章可能受订阅限制，当前仅展示公开可见内容。" : nil) {
            bannerView(
                code: "付费内容提示",
                symbol: "lock.fill",
                tint: InstrumentColor.amber,
                text: hint,
                actions: [BannerAction(title: "打开原文") { model.openOriginal(article) }]
            )
        } else if shouldShowFetchHint {
            bannerView(
                code: "当前为 RSS 摘要",
                symbol: "text.magnifyingglass",
                tint: accent.primary,
                text: "可尝试抓取原文进入完整阅读模式。",
                actions: [
                    BannerAction(title: "抓取全文") { Task { await model.loadBody(for: article, force: true) } },
                    BannerAction(title: "打开原文") { model.openOriginal(article) }
                ]
            )
        }
    }

    private var shouldShowFetchHint: Bool {
        guard model.readerMode == .reader else { return false }
        guard cachedBody == nil, !isLoadingBody, bodyError == nil else { return false }
        guard model.shouldLoadFullBody(for: article) else { return false }
        guard !article.link.isEmpty else { return false }
        return true
    }

    private struct BannerAction {
        var title: String
        var action: () -> Void
    }

    private func bannerView(code: String, symbol: String, tint: Color, text: String, actions: [BannerAction]) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(code)
                .font(InstrumentFont.ui(10, weight: .semibold))
                .foregroundStyle(tint)
            Text("· \(text)")
                .font(InstrumentFont.ui(10.5))
                .foregroundStyle(InstrumentColor.textSecondary)
                .lineLimit(2)
            Spacer(minLength: 6)
            ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
                Button(action.title, action: action.action)
                    .buttonStyle(.plain)
                    .font(InstrumentFont.ui(9.5, weight: .medium))
                    .foregroundStyle(tint)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(InstrumentColor.panelDeep)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(tint.opacity(0.25), lineWidth: 1)
        )
    }

    private var readerHTML: String {
        if showingTranslation, let translatedArticle {
            return ReaderHTMLBuilder.document(
                contentHTML: translatedArticle.contentHTML,
                article: article,
                source: source,
                settings: readerSettings,
                heroImage: cachedBody?.imageURL ?? article.imageURL,
                videoHTML: cachedBody?.videoHTML
            )
        }
        if let body = cachedBody, body.textLength > 0 {
            return ReaderHTMLBuilder.document(
                contentHTML: body.contentHTML,
                article: article,
                source: source,
                settings: readerSettings,
                heroImage: body.imageURL ?? article.imageURL,
                videoHTML: body.videoHTML
            )
        }
        let feedText = HTMLText.plainText(article.contentHTML ?? "")
        if feedText.count >= 60, let content = article.contentHTML {
            return ReaderHTMLBuilder.document(
                contentHTML: content,
                article: article,
                source: source,
                settings: readerSettings,
                heroImage: article.imageURL
            )
        }
        return ReaderHTMLBuilder.summaryDocument(
            summary: article.summary,
            article: article,
            source: source,
            settings: readerSettings,
            heroImage: article.imageURL
        )
    }

    // MARK: 辅助

    private func changeFontSize(_ delta: Double) {
        model.updateSettings {
            $0.reader.fontSize = min(26, max(13, $0.reader.fontSize + delta))
        }
    }

    private func reloadOriginal() {
        originalError = nil
        originalLoading = true
        model.readerMode = .reader
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            model.readerMode = .original
        }
    }
}

// MARK: - 阅读器占位

struct ReaderPlaceholderView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.instrumentAccent) private var accent

    var body: some View {
        VStack(spacing: 14) {
            BrandMark(size: 62)
            Text("在信息洪流中，安静地读几篇好文章")
                .font(InstrumentFont.display(22, weight: .semibold))
                .foregroundStyle(InstrumentColor.textPrimary)
                .multilineTextAlignment(.center)
            Text("从左侧选择一篇文章开始阅读。\n阅读模式会提取正文并重新排版，关闭后会保留你的阅读进度与收藏。")
                .font(InstrumentFont.ui(11.5))
                .foregroundStyle(InstrumentColor.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            HStack(spacing: 7) {
                LiveDot(color: model.failedSourceCount > 0 ? InstrumentColor.amber : InstrumentColor.green, size: 4.5)
                Text("\(model.onlineSourceCount)/\(model.enabledSourceCount) 个源在线")
                    .font(InstrumentFont.ui(10))
                    .foregroundStyle(InstrumentColor.textTertiary)
                Text("· \(model.store.articles.count) 篇文章")
                    .font(InstrumentFont.ui(10))
                    .foregroundStyle(InstrumentColor.textFaint)
            }
            .padding(.top, 2)

            HStack(spacing: 12) {
                KeyCap(text: "⌘R")
                Text("刷新")
                KeyCap(text: "⌘F")
                Text("搜索")
                KeyCap(text: "⌘[ / ⌘]")
                Text("上一篇 / 下一篇")
            }
            .font(InstrumentFont.ui(9.5))
            .foregroundStyle(InstrumentColor.textTertiary)
            .padding(.top, 4)

            Text("所有数据保存在本机 · 不采集阅读记录 · 尊重内容版权，不绕过付费墙")
                .font(InstrumentFont.ui(9))
                .foregroundStyle(InstrumentColor.textFaint)
                .padding(.top, 6)
        }
        .padding(30)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 阅读器 WebView

/// 阅读模式与原网页模式的默认静音脚本。
/// 注入到主页面与 iframe 子 frame，页面加载后和新增 video/audio 时都会静音。
enum WebVideoMuteScript {
    static let source = """
    (function () {
      // 默认静音，但不锁死音量：用户第一次点击/按键后交还播放器控制权。
      var unlocked = false;
      function unlock() { unlocked = true; }
      ['pointerdown', 'click', 'keydown'].forEach(function (type) {
        try { document.addEventListener(type, unlock, { capture: true, once: true }); } catch (e) {}
      });
      function muteOne(el) {
        if (unlocked) return;
        if (!el || (el.tagName !== 'VIDEO' && el.tagName !== 'AUDIO')) return;
        try { el.muted = true; el.defaultMuted = true; } catch (e) {}
      }
      function muteAll() {
        if (unlocked) return;
        try { document.querySelectorAll('video,audio').forEach(muteOne); } catch (e) {}
      }
      function start() {
        muteAll();
        try {
          new MutationObserver(muteAll).observe(document.documentElement, { childList: true, subtree: true });
        } catch (e) {}
      }
      if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', start);
      } else {
        start();
      }
    })();
    """
}

struct ReaderWebView: NSViewRepresentable {
    let html: String
    let baseURL: URL?
    let readerSettings: ReaderSettings
    var onProgress: (Double) -> Void = { _ in }

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.userContentController.add(context.coordinator, name: "readerProgress")
        configuration.userContentController.addUserScript(WKUserScript(
            source: WebVideoMuteScript.source,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        ))
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsMagnification = true
        webView.underPageBackgroundColor = .clear
        webView.setValue(false, forKey: "drawsBackground")
        context.coordinator.load(html: html, baseURL: baseURL, in: webView)
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.lastHTML != html {
            context.coordinator.load(html: html, baseURL: baseURL, in: webView)
        } else {
            context.coordinator.apply(settings: readerSettings, to: webView)
        }
    }

    static func dismantleNSView(_ webView: WKWebView, coordinator: Coordinator) {
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "readerProgress")
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        var parent: ReaderWebView
        var lastHTML: String?

        init(parent: ReaderWebView) {
            self.parent = parent
        }

        func load(html: String, baseURL: URL?, in webView: WKWebView) {
            lastHTML = html
            parent.onProgress(0)
            webView.loadHTMLString(html, baseURL: baseURL)
        }

        func apply(settings: ReaderSettings, to webView: WKWebView) {
            let script = """
            if (window.__applyReaderPrefs) {
              window.__applyReaderPrefs({
                fontSize: \(settings.fontSize),
                lineHeight: \(settings.lineHeight),
                width: \(settings.contentWidth),
                theme: '\(settings.theme.rawValue)',
                font: '\(settings.fontFamily.rawValue)'
              });
            }
            """
            webView.evaluateJavaScript(script, completionHandler: nil)
        }

        func userContentController(
            _ userContentController: WKUserContentController,
            didReceive message: WKScriptMessage
        ) {
            guard message.name == "readerProgress" else { return }
            let value: Double
            if let number = message.body as? NSNumber {
                value = number.doubleValue
            } else if let string = message.body as? String, let parsed = Double(string) {
                value = parsed
            } else {
                return
            }
            let clamped = min(max(value, 0), 1)
            DispatchQueue.main.async { [weak self] in
                self?.parent.onProgress(clamped)
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            guard navigationAction.navigationType == .linkActivated,
                  let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            if url.scheme == "http" || url.scheme == "https" {
                NSWorkspace.shared.open(url)
            }
            decisionHandler(.cancel)
        }
    }
}

// MARK: - 原网页 WebView

struct OriginalWebView: NSViewRepresentable {
    let url: URL?
    let userAgent: String
    @Binding var isLoading: Bool
    @Binding var errorMessage: String?

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        configuration.userContentController.addUserScript(WKUserScript(
            source: WebVideoMuteScript.source,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        ))
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.customUserAgent = userAgent.isEmpty ? nil : userAgent
        webView.allowsMagnification = true
        if let url {
            webView.load(URLRequest(url: url))
        }
        return webView
    }

    func updateNSView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        guard let url else { return }
        if context.coordinator.loadedURL != url {
            context.coordinator.loadedURL = url
            errorMessage = nil
            isLoading = true
            webView.load(URLRequest(url: url))
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var parent: OriginalWebView
        var loadedURL: URL?

        init(parent: OriginalWebView) {
            self.parent = parent
            self.loadedURL = parent.url
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.parent.isLoading = true
                self.parent.errorMessage = nil
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
                self.parent.errorMessage = error.localizedDescription
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            DispatchQueue.main.async {
                self.parent.isLoading = false
                self.parent.errorMessage = Self.friendlyMessage(error)
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
        ) {
            decisionHandler(.allow)
        }

        private static func friendlyMessage(_ error: Error) -> String {
            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain {
                switch nsError.code {
                case NSURLErrorTimedOut:
                    return "连接超时。该域名可能在当前网络不可达，可在「设置 › 网络」配置代理后重试。"
                case NSURLErrorCannotConnectToHost, NSURLErrorCannotFindHost:
                    return "无法连接到该站点。可能受网络限制，或站点暂时不可用。"
                case NSURLErrorNotConnectedToInternet:
                    return "当前网络不可用。"
                default:
                    break
                }
            }
            return error.localizedDescription
        }
    }
}

// MARK: - 阅读 HTML 构建

enum ReaderHTMLBuilder {
    static func document(
        contentHTML: String,
        article: Article,
        source: NewsSource?,
        settings: ReaderSettings,
        heroImage: String? = nil,
        videoHTML: String? = nil
    ) -> String {
        let cleaned = HTMLText.sanitize(contentHTML, baseURL: URL(string: article.link))
        let withHero = heroFigureHTML(heroImage, contentHTML: cleaned)
            + (videoHTML ?? "")
            + cleaned
        return page(contentHTML: withHero, article: article, source: source, settings: settings)
    }

    static func summaryDocument(
        summary: String,
        article: Article,
        source: NewsSource?,
        settings: ReaderSettings,
        heroImage: String? = nil
    ) -> String {
        let paragraphs: String
        if summary.isEmpty {
            paragraphs = "<p class=\"placeholder\">暂无可展示的正文。请点击上方「打开原文」阅读完整内容。</p>"
        } else {
            paragraphs = summary
                .components(separatedBy: "\n")
                .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
                .map { "<p>\(HTMLText.escape($0))</p>" }
                .joined()
        }
        let withHero = heroFigureHTML(heroImage, contentHTML: paragraphs) + paragraphs
        return page(contentHTML: withHero, article: article, source: source, settings: settings)
    }

    private static func heroFigureHTML(_ imageURL: String?, contentHTML: String) -> String {
        guard !contentHTML.contains("<img") else { return "" }
        guard let imageURL,
              ArticleBodyExtractor.isUsableHeroImage(imageURL),
              URLTool.isHTTP(imageURL) else {
            return ""
        }
        return """
        <figure class="reader-hero">
          <img src="\(HTMLText.escape(imageURL, quote: true))" alt="" loading="eager" referrerpolicy="origin">
        </figure>
        """
    }

    private static func page(
        contentHTML: String,
        article: Article,
        source: NewsSource?,
        settings: ReaderSettings
    ) -> String {
        let sourceName = source?.name ?? article.host
        let noteText = source?.notes ?? ""
        let escapedLink = HTMLText.escape(article.link, quote: true)
        let noteParagraph = noteText.isEmpty ? "" : "<p>\(HTMLText.escape(noteText))</p>"
        let attribution = """
        <div class="source-note">
          <p><strong>\(HTMLText.escape(sourceName))</strong> · 本文来自该媒体公开的 RSS / 网页内容，版权归原作者及媒体所有。</p>
          \(noteParagraph)
          <p>原文链接：<a href="\(escapedLink)">\(HTMLText.escape(article.link))</a></p>
        </div>
        """
        return """
        <!DOCTYPE html>
        <html lang="zh-CN">
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>\(css(settings))</style>
        </head>
        <body class="theme-\(settings.theme.rawValue) font-\(settings.fontFamily.rawValue)">
        <div id="content">\(contentHTML)</div>
        \(attribution)
        <script>\(script(settings))</script>
        </body>
        </html>
        """
    }

    private static func css(_ settings: ReaderSettings) -> String {
        """
        :root {
          --font-size: \(settings.fontSize)px;
          --line-height: \(settings.lineHeight);
          --content-width: \(settings.contentWidth)px;
          --bg: #FBFAF7;
          --fg: #1F2328;
          --muted: #6B7280;
          --link: #1D5BFF;
          --border: rgba(0,0,0,0.10);
          --quote: rgba(0,0,0,0.04);
          --accent: #1D5BFF;
        }
        body.theme-paper { --bg:#F7F3EA; --fg:#1F2328; --muted:#6B7280; --link:#1D5BFF; --border:rgba(0,0,0,0.10); --quote:rgba(0,0,0,0.04); --accent:#1D5BFF; }
        body.theme-sepia { --bg:#F0E6D2; --fg:#3B3024; --muted:#7A6A54; --link:#8A5A1B; --border:rgba(90,70,40,0.16); --quote:rgba(120,90,40,0.07); --accent:#8A5A1B; }
        body.theme-night { --bg:#141719; --fg:#E6E6E8; --muted:#9A9AA0; --link:#6CB4FF; --border:rgba(255,255,255,0.12); --quote:rgba(255,255,255,0.06); --accent:#6CB4FF; }
        * { box-sizing: border-box; }
        html, body { margin:0; padding:0; background: var(--bg); color: var(--fg); }
        body { font-size: var(--font-size); line-height: var(--line-height); -webkit-font-smoothing: antialiased; }
        #content {
          max-width: var(--content-width);
          margin: 0 auto;
          padding: 28px 40px 64px;
          font-family: "PingFang SC", -apple-system, BlinkMacSystemFont, "Hiragino Sans GB", "Microsoft YaHei", sans-serif;
          overflow-wrap: break-word;
          word-wrap: break-word;
        }
        body.font-serif #content { font-family: "Songti SC", "Noto Serif CJK SC", "Times New Roman", serif; }
        #content > *:first-child { margin-top: 0; }
        p { margin: 0 0 1.08em; text-align: justify; letter-spacing: .01em; }
        p.placeholder { color: var(--muted); text-align: center; margin: 3em 0; }
        h2 { font-size: 1.42em; line-height: 1.45; margin: 1.7em 0 .7em; }
        h3 { font-size: 1.2em; line-height: 1.5; margin: 1.5em 0 .6em; }
        h4 { font-size: 1.08em; margin: 1.3em 0 .5em; }
        a { color: var(--link); text-decoration: none; }
        a:hover { text-decoration: underline; }
        img { max-width: 100%; height: auto; display: block; margin: 1.5em auto; border-radius: 10px; }
        figure { margin: 1.5em 0; }
        figcaption { font-size: .8em; color: var(--muted); text-align: center; margin-top: .5em; }
        blockquote {
          margin: 1.4em 0; padding: .7em 1.1em; color: var(--muted);
          border-left: 3px solid var(--accent);
          background: var(--quote);
          border-radius: 0 8px 8px 0;
        }
        ul, ol { margin: 0 0 1.1em; padding-left: 1.5em; }
        li { margin: .35em 0; }
        hr { border: 0; border-top: 1px solid var(--border); margin: 2em auto; width: 38%; }
        pre { background: var(--quote); padding: 14px; border-radius: 9px; overflow-x: auto; font-size: .86em; line-height: 1.6; }
        code { background: var(--quote); padding: 1px 5px; border-radius: 4px; font-size: .9em; font-family: "SF Mono", Menlo, monospace; }
        table { border-collapse: collapse; width: 100%; margin: 1.3em 0; font-size: .88em; }
        th, td { border: 1px solid var(--border); padding: 7px 9px; text-align: left; }
        .reader-video { margin: 1.6em 0; }
        .reader-video video,
        .reader-video iframe {
          display: block;
          width: 100%;
          aspect-ratio: 16 / 9;
          border: 0;
          border-radius: 10px;
          background: #000;
        }
        .reader-hero { margin: 0 0 1.6em; }
        .reader-hero img {
          width: 100%;
          max-height: 560px;
          object-fit: cover;
          margin: 0;
          border-radius: 10px;
        }
        .reader-figure { margin: 1.6em 0; }
        .reader-figure img { margin: 0; }
        .reader-figure figcaption { margin-top: .6em; }
        .bilingual-original { color: var(--fg); }
        .bilingual-translation {
          display: block;
          margin: -.55em 0 1.15em;
          padding: .55em .85em;
          border-left: 2px solid var(--accent);
          border-radius: 0 6px 6px 0;
          background: var(--quote);
          color: var(--muted);
          font-size: .94em;
          line-height: 1.72;
          text-align: left;
        }
        h2 + .bilingual-translation,
        h3 + .bilingual-translation {
          margin-top: -.2em;
          font-weight: 600;
          font-size: .9em;
        }
        figcaption .bilingual-translation {
          display: block;
          margin: .35em 0 0;
          padding: 0;
          border: 0;
          background: transparent;
          font-size: .95em;
        }
        li .bilingual-translation {
          display: block;
          margin: .3em 0 .25em;
          padding: 4px 8px;
          font-size: .92em;
        }
        .source-note {
          max-width: var(--content-width);
          margin: 0 auto;
          padding: 18px 40px 60px;
          border-top: 1px solid var(--border);
          font-size: .78em;
          line-height: 1.75;
          color: var(--muted);
          font-family: -apple-system, "PingFang SC", sans-serif;
        }
        .source-note p { margin: 0 0 .55em; text-align: left; }
        .source-note a { color: var(--link); word-break: break-all; }
        ::selection { background: rgba(29,91,255,0.18); }
        """
    }

    private static func script(_ settings: ReaderSettings) -> String {
        """
        function __applyReaderPrefs(p) {
          var root = document.documentElement;
          if (p.fontSize) root.style.setProperty('--font-size', p.fontSize + 'px');
          if (p.lineHeight) root.style.setProperty('--line-height', p.lineHeight);
          if (p.width) root.style.setProperty('--content-width', p.width + 'px');
          document.body.className = 'theme-' + (p.theme || 'paper') + ' font-' + (p.font || 'sans');
        }
        __applyReaderPrefs({ fontSize: \(settings.fontSize), lineHeight: \(settings.lineHeight), width: \(settings.contentWidth), theme: '\(settings.theme.rawValue)', font: '\(settings.fontFamily.rawValue)' });
        function __notifyReaderProgress() {
          try {
            var doc = document.documentElement;
            var max = doc.scrollHeight - window.innerHeight;
            var value = max > 0 ? (window.scrollY || doc.scrollTop || 0) / max : 0;
            value = Math.min(1, Math.max(0, value));
            if (window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.readerProgress) {
              window.webkit.messageHandlers.readerProgress.postMessage(value);
            }
          } catch (e) {}
        }
        window.addEventListener('scroll', __notifyReaderProgress, { passive: true });
        window.addEventListener('resize', __notifyReaderProgress);
        window.addEventListener('load', function () {
          __notifyReaderProgress();
          setTimeout(__notifyReaderProgress, 300);
        });
        setTimeout(__notifyReaderProgress, 120);
        """
    }
}
