import SwiftUI

struct SourceManagerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var pendingDeletion: NewsSource?
    @State private var showRestoreConfirmation = false

    private var groupedSources: [(title: String, colorHex: String, sources: [NewsSource])] {
        var groups: [(String, String, [NewsSource])] = []
        for category in model.store.orderedCategories {
            let sources = model.store.orderedSources.filter { $0.categoryID == category.id }
            if !sources.isEmpty {
                groups.append((category.name, category.accentHex, sources))
            }
        }
        let knownCategoryIDs = Set(model.store.orderedCategories.map(\.id))
        let uncategorized = model.store.orderedSources.filter { source in
            source.categoryID == nil || !knownCategoryIDs.contains(source.categoryID!)
        }
        if !uncategorized.isEmpty {
            groups.append(("未分类", "#8E8E93", uncategorized))
        }
        return groups
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ThinDivider()
            if model.store.sources.isEmpty {
                EmptyStateView(
                    symbol: "dot.radiowaves.left.and.right",
                    title: "还没有新闻源",
                    message: "添加一个 RSS 订阅源，或粘贴网站首页让观澜自动发现。",
                    actionTitle: "添加订阅源",
                    actionSymbol: "plus",
                    action: { model.sheet = .addSource }
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 16) {
                        ForEach(Array(groupedSources.enumerated()), id: \.offset) { _, group in
                            VStack(alignment: .leading, spacing: 7) {
                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(Color(hex: group.colorHex))
                                        .frame(width: 6, height: 6)
                                    Text(group.title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Text("\(group.sources.count)")
                                        .font(AppFont.monospacedDigits(9.5))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.leading, 3)
                                VStack(spacing: 6) {
                                    ForEach(group.sources) { source in
                                        sourceRow(source)
                                    }
                                }
                            }
                        }
                    }
                    .padding(16)
                }
            }
            ThinDivider()
            footer
        }
        .background(InstrumentColor.background)
        .confirmationDialog(
            "删除订阅源「\(pendingDeletion?.name ?? "")」？",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ),
            presenting: pendingDeletion
        ) { source in
            Button("删除订阅源及其文章", role: .destructive) {
                model.deleteSource(source)
                pendingDeletion = nil
            }
            Button("取消", role: .cancel) { pendingDeletion = nil }
        } message: { _ in
            Text("该操作会同时删除此源已缓存的文章。内置源可以通过「恢复内置源」重新添加。")
        }
        .confirmationDialog(
            "恢复内置新闻源？",
            isPresented: $showRestoreConfirmation
        ) {
            Button("恢复缺失的内置源") {
                model.restoreBuiltInSources()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只会添加被删除的内置源，不会影响你自定义的订阅源。")
        }
    }

    // MARK: 顶部

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("新闻源管理")
                    .font(.system(size: 16, weight: .semibold))
                Text("\(model.store.enabledSources.count) 个启用 · 共 \(model.store.sources.count) 个源 · RSS / Atom / 网页智能解析")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                model.sheet = .addSource
            } label: {
                Label("添加源", systemImage: "plus")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(Palette.accent)
            .controlSize(.small)

            Button {
                model.checkAllHealth()
            } label: {
                Label(model.isCheckingHealth ? "检测中 \(model.healthCheckCompleted)/\(model.healthCheckTotal)" : "检测全部",
                      systemImage: "stethoscope")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(model.isCheckingHealth)

            Button {
                showRestoreConfirmation = true
            } label: {
                Label("恢复内置", systemImage: "arrow.uturn.backward")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .buttonStyle(.bordered)
            .controlSize(.small)

            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
            }
            .buttonStyle(.plain)
            .padding(.leading, 2)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .background(InstrumentColor.panelDeep)
    }

    // MARK: 行

    private func sourceRow(_ source: NewsSource) -> some View {
        HStack(alignment: .top, spacing: 10) {
            HealthDot(state: source.isEnabled ? source.health.state : .unknown, size: 8)
                .padding(.top, 5)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(source.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(source.isEnabled ? .primary : .secondary)
                        .lineLimit(1)
                    if source.isBuiltIn {
                        Text("内置")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.primary.opacity(0.06)))
                    }
                    Text(source.kind.shortTitle)
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Palette.accent.opacity(0.09)))
                    if !source.isEnabled {
                        Text("已停用")
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(.tertiary)
                    }
                }
                Text(source.displayURL)
                    .font(.system(size: 9.8, design: .monospaced))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    Text(healthDescription(source))
                        .font(.system(size: 10.2))
                        .foregroundStyle(healthColor(source))
                        .lineLimit(2)
                    if let latest = source.health.latestArticleAt {
                        Text("· 最新 \(DateDisplay.relative(latest))")
                            .font(.system(size: 9.8))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Spacer(minLength: 6)

            HStack(spacing: 5) {
                Toggle("", isOn: Binding(
                    get: { source.isEnabled },
                    set: { model.setSourceEnabled(source, enabled: $0) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .help(source.isEnabled ? "停用此源" : "启用此源")

                IconActionButton(symbol: "arrow.clockwise", help: "刷新此源") {
                    model.refreshSource(source)
                }
                IconActionButton(symbol: "pencil", help: "编辑此源") {
                    model.sheet = .editSource(source)
                }
                IconActionButton(symbol: "trash", help: "删除此源") {
                    pendingDeletion = source
                }
            }
            .padding(.top, 1)
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
        .contentShape(Rectangle())
        .onTapGesture(count: 2) {
            model.sheet = .editSource(source)
        }
        .contextMenu {
            Button("编辑订阅源…") { model.sheet = .editSource(source) }
            Button("刷新此源") { model.refreshSource(source) }
            Button("检测可用性") { model.checkSourceHealth(source) }
            Divider()
            Button("打开网站主页") { model.openSourceHomepage(source) }
            Button("复制订阅地址") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(source.displayURL, forType: .string)
                model.showToast("订阅地址已复制", style: .success)
            }
            Divider()
            Button("删除订阅源", role: .destructive) { pendingDeletion = source }
        }
    }

    private func healthDescription(_ source: NewsSource) -> String {
        if !source.isEnabled { return "已停用" }
        if source.health.state == .unknown { return "尚未检测" }
        var parts: [String] = [source.health.state.title]
        if let latency = source.health.latencyMilliseconds {
            parts.append("\(latency) ms")
        }
        if let count = source.health.itemCount {
            parts.append("\(count) 篇")
        }
        if let message = source.health.message {
            parts.append(message)
        }
        return parts.joined(separator: " · ")
    }

    private func healthColor(_ source: NewsSource) -> Color {
        if !source.isEnabled { return .secondary }
        switch source.health.state {
        case .online: return Color(hex: "#16A34A")
        case .slow: return Color(hex: "#D97706")
        case .offline, .restricted: return Color(hex: "#DC2626")
        default: return .secondary
        }
    }

    // MARK: 底部

    private var footer: some View {
        HStack(spacing: 10) {
            Image(systemName: "folder")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
            Text(model.storageLocationDescription)
                .font(.system(size: 9.8, design: .monospaced))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
                .truncationMode(.middle)
            Button("在 Finder 中显示") {
                model.revealStorageInFinder()
            }
            .buttonStyle(.plain)
            .font(.system(size: 10))
            .foregroundStyle(.secondary)

            Spacer()

            if let error = model.store.persistenceError {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundStyle(Color(hex: "#DC2626"))
            }
            Button("完成") { dismiss() }
                .buttonStyle(.borderedProminent)
                .tint(Palette.accent)
                .controlSize(.small)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(InstrumentColor.panelDeep)
    }
}
