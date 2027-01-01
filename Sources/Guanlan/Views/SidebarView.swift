import SwiftUI

struct SidebarView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.instrumentAccent) private var accent
    @State private var sourcePendingDeletion: NewsSource?
    @State private var categoryPendingDeletion: NewsCategory?

    var body: some View {
        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    smartListSection
                    categorySection
                    sourceSection
                }
                .padding(.horizontal, 8)
                .padding(.top, 12)
                .padding(.bottom, 14)
            }

            footer
        }
        .background(sidebarBackground)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(InstrumentColor.stroke)
                .frame(width: 1)
                .ignoresSafeArea()
        }
        .confirmationDialog(
            "删除订阅源「\(sourcePendingDeletion?.name ?? "")」？",
            isPresented: Binding(
                get: { sourcePendingDeletion != nil },
                set: { if !$0 { sourcePendingDeletion = nil } }
            ),
            presenting: sourcePendingDeletion
        ) { source in
            Button("删除订阅源及其文章", role: .destructive) {
                model.deleteSource(source)
                sourcePendingDeletion = nil
            }
            Button("取消", role: .cancel) { sourcePendingDeletion = nil }
        } message: { _ in
            Text("该操作会同时删除此源已缓存的文章。")
        }
        .confirmationDialog(
            "删除分类「\(categoryPendingDeletion?.name ?? "")」？",
            isPresented: Binding(
                get: { categoryPendingDeletion != nil },
                set: { if !$0 { categoryPendingDeletion = nil } }
            ),
            presenting: categoryPendingDeletion
        ) { category in
            Button("删除分类", role: .destructive) {
                model.deleteCategory(category)
                categoryPendingDeletion = nil
            }
            Button("取消", role: .cancel) { categoryPendingDeletion = nil }
        } message: { _ in
            Text("分类下的新闻源会保留，并移动到未分类。")
        }
    }

    private var sidebarBackground: some View {
        ZStack {
            LinearGradient(
                colors: [InstrumentColor.sidebarTop, InstrumentColor.sidebarBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [accent.primary.opacity(0.04), .clear],
                center: UnitPoint(x: 0.1, y: 0),
                startRadius: 0,
                endRadius: 260
            )
        }
        .ignoresSafeArea()
    }

    // MARK: - 阅读

    private var smartListSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            sectionHeader(title: "阅读", code: "READ")
            ForEach(SmartList.allCases) { list in
                SidebarRow(
                    leading: .icon(list.symbol, list == .favorites ? InstrumentColor.amber : accent.primary),
                    title: list.title,
                    count: model.unreadCount(for: .smart(list)),
                    selected: model.selectedSidebar == .smart(list),
                    accent: accent.primary
                ) {
                    model.selectSidebar(.smart(list))
                }
            }
        }
    }

    // MARK: - 分类

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 2) {
            sectionHeader(
                title: "分类",
                code: "CLASSES",
                addAction: { model.sheet = .manageCategories }
            )
            ForEach(model.store.orderedCategories) { category in
                SidebarRow(
                    leading: .icon(category.symbol, Color.source(category.accentHex)),
                    title: category.name,
                    count: model.unreadCount(for: .category(category.id)),
                    selected: model.selectedSidebar == .category(category.id),
                    accent: accent.primary
                ) {
                    model.selectSidebar(.category(category.id))
                }
                .contextMenu {
                    Button("管理分类…") { model.sheet = .manageCategories }
                    Button("删除分类", role: .destructive) { categoryPendingDeletion = category }
                }
            }
        }
    }

    // MARK: - 订阅源

    private var sourceSection: some View {
        VStack(alignment: .leading, spacing: 2) {
            sectionHeader(
                title: "订阅源",
                code: "FEEDS",
                addAction: { model.sheet = .addSource }
            )
            ForEach(model.store.orderedSources) { source in
                SidebarRow(
                    leading: .health(source.isEnabled ? source.health.state : .unknown),
                    title: source.name,
                    count: model.unreadCount(for: .source(source.id)),
                    selected: model.selectedSidebar == .source(source.id),
                    accent: accent.primary,
                    dimmed: !source.isEnabled
                ) {
                    model.selectSidebar(.source(source.id))
                }
                .help("\(source.displayURL)\n\(source.health.state.title)\(source.health.message.map { " · " + $0 } ?? "")")
                .contextMenu {
                    Button("刷新此源") { model.refreshSource(source) }
                    Button("检测可用性") { model.checkSourceHealth(source) }
                    Divider()
                    Button("编辑订阅源…") { model.sheet = .editSource(source) }
                    Button(source.isEnabled ? "停用此源" : "启用此源") {
                        model.setSourceEnabled(source, enabled: !source.isEnabled)
                    }
                    Button("打开网站主页") { model.openSourceHomepage(source) }
                    Divider()
                    Button("删除订阅源", role: .destructive) { sourcePendingDeletion = source }
                }
            }
        }
    }

    private func sectionHeader(title: String, code: String, addAction: (() -> Void)? = nil) -> some View {
        HStack(spacing: 5) {
            Text(code)
                .font(InstrumentFont.label(7.5))
                .tracking(1)
                .foregroundStyle(accent.primary.opacity(0.85))
            Text(title)
                .font(InstrumentFont.ui(9.5, weight: .medium))
                .foregroundStyle(InstrumentColor.textTertiary)
            Spacer()
            if let addAction {
                Button(action: addAction) {
                    Image(systemName: "plus")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(InstrumentColor.textTertiary)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("添加")
            }
        }
        .padding(.horizontal, 7)
        .padding(.top, 2)
        .padding(.bottom, 4)
    }

    // MARK: - 底部

    private var footer: some View {
        HStack(spacing: 6) {
            Button {
                model.sheet = .addSource
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "plus")
                        .font(.system(size: 8.5, weight: .bold))
                    Text("添加订阅源")
                        .font(InstrumentFont.ui(10, weight: .semibold))
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(InstrumentPrimaryButtonStyle(compact: true))

            IconActionButton(symbol: "list.bullet.rectangle", help: "源管理", size: 24) {
                model.sheet = .manageSources
            }
            IconActionButton(symbol: "folder.badge.gearshape", help: "分类管理", size: 24) {
                model.sheet = .manageCategories
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(InstrumentColor.statusFill)
        .overlay(alignment: .top) {
            Rectangle().fill(InstrumentColor.stroke).frame(height: 1)
        }
    }
}

// MARK: - 侧栏行

private struct SidebarRow: View {
    enum Leading {
        case icon(String, Color)
        case health(HealthState)
    }

    let leading: Leading
    let title: String
    let count: Int
    let selected: Bool
    let accent: Color
    var dimmed: Bool = false
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                leadingView
                    .frame(width: 16, alignment: .center)
                Text(title)
                    .font(InstrumentFont.ui(11.2, weight: selected ? .semibold : .regular))
                    .foregroundStyle(
                        dimmed
                            ? InstrumentColor.textFaint
                            : (selected ? InstrumentColor.textPrimary : InstrumentColor.textSecondary)
                    )
                    .lineLimit(1)
                Spacer(minLength: 3)
                if count > 0 {
                    Text("\(count)")
                        .font(InstrumentFont.mono(8.5, weight: .medium))
                        .foregroundStyle(selected ? accent : InstrumentColor.textTertiary)
                }
            }
            .padding(.horizontal, 7)
            .frame(height: 28)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(selected ? accent.opacity(0.09) : (hovering ? InstrumentColor.hoverFill : Color.clear))
            )
            .overlay(alignment: .leading) {
                if selected {
                    Rectangle()
                        .fill(accent)
                        .frame(width: 2, height: 13)
                        .padding(.leading, 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }

    @ViewBuilder
    private var leadingView: some View {
        switch leading {
        case .icon(let symbol, let color):
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(selected ? accent : color.opacity(0.85))
        case .health(let state):
            HealthDot(state: state, size: 5)
        }
    }
}
