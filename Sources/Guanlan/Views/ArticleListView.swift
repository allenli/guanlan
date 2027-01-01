import SwiftUI
import AppKit

struct ArticleListView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.instrumentAccent) private var accent
    @FocusState private var listFocused: Bool

    private var articles: [Article] { model.displayedArticles }
    private var sourceMap: [UUID: NewsSource] {
        Dictionary(uniqueKeysWithValues: model.store.sources.map { ($0.id, $0) })
    }

    private var unreadCount: Int {
        articles.reduce(into: 0) { count, article in
            if !article.isRead { count += 1 }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Rectangle()
                .fill(InstrumentColor.stroke)
                .frame(height: 1)
            if articles.isEmpty {
                emptyContent
            } else {
                articleList
            }
        }
        .background(InstrumentColor.background)
    }

    // MARK: - 头部

    private var header: some View {
        HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.currentSelectionTitle)
                    .font(InstrumentFont.display(18, weight: .semibold))
                    .foregroundStyle(InstrumentColor.textPrimary)
                    .lineLimit(1)
                Text("\(articles.count) 篇 · \(unreadCount) 未读")
                    .font(InstrumentFont.ui(10.5))
                    .foregroundStyle(InstrumentColor.textTertiary)
            }

            Spacer(minLength: 4)

            sortMenu
            moreMenu
        }
        .padding(.horizontal, 16)
        .padding(.top, 15)
        .padding(.bottom, 12)
    }

    private var sortMenu: some View {
        Menu {
            Picker("排序方式", selection: $model.sort) {
                ForEach(ArticleSort.allCases) { sort in
                    Label(sort.title, systemImage: sort.symbol).tag(sort)
                }
            }
            .pickerStyle(.inline)
        } label: {
            Image(systemName: "arrow.up.arrow.down")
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
        .help("排序：\(model.sort.title)")
    }

    private var moreMenu: some View {
        Menu {
            Button("全部标为已读") { model.markAllDisplayedRead() }
            Button("刷新所有源") { model.refreshAll() }
            Divider()
            Toggle("显示付费内容", isOn: Binding(
                get: { model.store.settings.showPaywalled },
                set: { newValue in model.updateSettings { $0.showPaywalled = newValue } }
            ))
            Divider()
            Button("添加订阅源…") { model.sheet = .addSource }
            Button("源管理…") { model.sheet = .manageSources }
            Button("分类管理…") { model.sheet = .manageCategories }
            Button("新闻源诊断…") { model.sheet = .diagnostics }
            Divider()
            Button("关于观澜") { model.sheet = .about }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 10.5, weight: .semibold))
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
        .help("更多操作")
    }

    // MARK: - 文章列表

    private var articleList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(articles) { article in
                        ArticleRow(
                            article: article,
                            source: sourceMap[article.sourceID],
                            isSelected: model.selectedArticleID == article.id,
                            accent: accent.primary
                        )
                        .id(article.id)
                        .onTapGesture {
                            listFocused = true
                            model.selectArticle(article.id)
                        }
                        .contextMenu {
                            Button(article.isRead ? "标为未读" : "标为已读") {
                                model.markRead(!article.isRead, article: article)
                            }
                            Button(article.isFavorite ? "取消收藏" : "收藏") {
                                model.toggleFavorite(article)
                            }
                            Divider()
                            Button("打开原文") { model.openOriginal(article) }
                            Button("复制链接") { model.copyLink(article) }
                            if let source = sourceMap[article.sourceID] {
                                Divider()
                                Button("只看此来源") { model.selectSidebar(.source(source.id)) }
                                Button("刷新「\(source.name)」") { model.refreshSource(source) }
                            }
                        }
                    }
                }
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .focusable()
            .focusEffectDisabled()
            .focused($listFocused)
            .onKeyPress(.upArrow) {
                model.selectPreviousArticle()
                scrollToSelection(proxy)
                return .handled
            }
            .onKeyPress(.downArrow) {
                model.selectNextArticle()
                scrollToSelection(proxy)
                return .handled
            }
            .onKeyPress(.return) {
                if let article = model.selectedArticle { model.openOriginal(article) }
                return .handled
            }
            .onKeyPress(.space) {
                if let article = model.selectedArticle {
                    model.markRead(!article.isRead, article: article)
                }
                return .handled
            }
        }
    }

    private func scrollToSelection(_ proxy: ScrollViewProxy) {
        guard let id = model.selectedArticleID else { return }
        DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.16)) {
                proxy.scrollTo(id, anchor: .center)
            }
        }
    }

    // MARK: - 空状态

    @ViewBuilder
    private var emptyContent: some View {
        if model.store.articles.isEmpty {
            if model.isRefreshing {
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.small)
                    Text("正在获取新闻…")
                        .font(InstrumentFont.ui(11.5))
                        .foregroundStyle(InstrumentColor.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                welcomeView
            }
        } else if !model.searchText.isEmpty {
            EmptyStateView(
                symbol: "doc.text.magnifyingglass",
                title: "没有找到匹配的文章",
                message: "试试更换关键词，或清空搜索查看全部内容。",
                actionTitle: "清空搜索",
                actionSymbol: "xmark",
                action: { model.searchText = "" }
            )
        } else {
            switch model.selectedSidebar {
            case .smart(.unread):
                EmptyStateView(
                    symbol: "checkmark.circle",
                    title: "全部读完了",
                    message: "当前范围内没有未读文章。",
                    actionTitle: "浏览全部文章",
                    actionSymbol: "tray.full",
                    action: { model.selectSidebar(.smart(.all)) }
                )
            case .smart(.favorites):
                EmptyStateView(
                    symbol: "star",
                    title: "还没有收藏",
                    message: "阅读时点击 ☆ 收藏文章，之后可以在这里快速找到。",
                    actionTitle: "浏览全部文章",
                    actionSymbol: "tray.full",
                    action: { model.selectSidebar(.smart(.all)) }
                )
            default:
                EmptyStateView(
                    symbol: "tray",
                    title: "暂无文章",
                    message: "刷新订阅源，或检查该源是否可用。",
                    actionTitle: "立即刷新",
                    action: { model.refreshAll() }
                )
            }
        }
    }

    private var welcomeView: some View {
        VStack(spacing: 14) {
            BrandMark(size: 58)
            Text("开始阅读")
                .font(InstrumentFont.display(24, weight: .bold))
                .foregroundStyle(InstrumentColor.textPrimary)
            Text("观澜会从内置的权威新闻源获取公开内容。\n选择左侧的订阅源或直接刷新，开始今天的阅读。")
                .font(InstrumentFont.ui(11.5))
                .foregroundStyle(InstrumentColor.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)

            HStack(spacing: 8) {
                Button {
                    model.refreshAll()
                } label: {
                    Label("获取新闻", systemImage: "arrow.down.circle")
                }
                .buttonStyle(InstrumentPrimaryButtonStyle())
                Button {
                    model.sheet = .manageSources
                } label: {
                    Label("管理新闻源", systemImage: "list.bullet.rectangle")
                }
                .buttonStyle(InstrumentQuietButtonStyle())
            }
            .padding(.top, 2)

            HStack(spacing: 6) {
                LiveDot(color: model.failedSourceCount > 0 ? InstrumentColor.amber : InstrumentColor.green, size: 4.5)
                Text("\(model.onlineSourceCount)/\(model.enabledSourceCount) 个源在线")
                    .font(InstrumentFont.ui(10))
                    .foregroundStyle(InstrumentColor.textTertiary)
                if model.failedSourceCount > 0 {
                    Text("· \(model.failedSourceCount) 个不可达")
                        .font(InstrumentFont.ui(10))
                        .foregroundStyle(InstrumentColor.amber)
                }
            }

            HStack(spacing: 12) {
                KeyCap(text: "⌘R")
                Text("刷新")
                KeyCap(text: "⌘F")
                Text("搜索")
                KeyCap(text: "⌘⇧M")
                Text("源管理")
            }
            .font(InstrumentFont.ui(9.5))
            .foregroundStyle(InstrumentColor.textTertiary)
            .padding(.top, 4)
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 文章行

private struct ArticleRow: View {
    let article: Article
    let source: NewsSource?
    let isSelected: Bool
    let accent: Color

    @State private var hovering = false
    @State private var imageFailed = false

    private var isUnread: Bool { !article.isRead }
    private var sourceTint: Color {
        Color.source(source?.accentHex ?? "#8E8E93")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            Circle()
                .fill(isUnread ? accent : Color.clear)
                .frame(width: 5, height: 5)
                .padding(.top, 7)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    SourceBadge(source: source)
                    Text(DateDisplay.relative(article.timelineDate))
                        .font(InstrumentFont.ui(10))
                        .foregroundStyle(InstrumentColor.textTertiary)
                        .lineLimit(1)
                    PaywallTag(status: article.paywall)
                    if article.isFavorite {
                        Image(systemName: "star.fill")
                            .font(.system(size: 7.5))
                            .foregroundStyle(InstrumentColor.amber)
                    }
                    Spacer(minLength: 0)
                }

                Text(article.title)
                    .font(InstrumentFont.ui(14.5, weight: isUnread ? .semibold : .regular))
                    .foregroundStyle(isUnread ? InstrumentColor.textPrimary : InstrumentColor.textSecondary)
                    .lineLimit(2)
                    .lineSpacing(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)

                if !article.summary.isEmpty {
                    Text(article.summary)
                        .font(InstrumentFont.ui(11))
                        .foregroundStyle(InstrumentColor.textTertiary)
                        .lineLimit(2)
                        .lineSpacing(1.5)
                        .multilineTextAlignment(.leading)
                }
            }

            if !imageFailed, let imageURL = article.imageURL, let url = URL(string: imageURL) {
                AsyncImage(url: url, transaction: Transaction(animation: .easeOut(duration: 0.16))) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().aspectRatio(contentMode: .fill)
                    case .failure:
                        Color.clear.onAppear { imageFailed = true }
                    case .empty:
                        thumbnailPlaceholder
                    @unknown default:
                        thumbnailPlaceholder
                    }
                }
                .frame(width: 76, height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(InstrumentColor.stroke, lineWidth: 1)
                )
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(
            Group {
                if isSelected {
                    accent.opacity(0.06)
                } else if hovering {
                    InstrumentColor.hoverFill
                } else {
                    Color.clear
                }
            }
        )
        .overlay(alignment: .leading) {
            if isSelected {
                Rectangle()
                    .fill(accent)
                    .frame(width: 2)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(InstrumentColor.separator)
                .frame(height: 1)
                .padding(.leading, 30)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
    }

    private var thumbnailPlaceholder: some View {
        ZStack {
            LinearGradient(
                colors: [sourceTint.opacity(0.16), sourceTint.opacity(0.04)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            Image(systemName: "newspaper")
                .font(.system(size: 12, weight: .light))
                .foregroundStyle(sourceTint.opacity(0.55))
        }
    }
}
