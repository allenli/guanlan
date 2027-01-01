import SwiftUI

struct SourceEditorView: View {
    enum Mode {
        case add
        case edit(NewsSource)
    }

    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    let mode: Mode

    @State private var name = ""
    @State private var homepage = ""
    @State private var feedURL = ""
    @State private var categoryID: UUID?
    @State private var isEnabled = true
    @State private var notes = ""
    @State private var maxItems = 120
    @State private var useHTMLMode = false
    @State private var validationMessage: String?
    @State private var isDiscovering = false

    init(mode: Mode) {
        self.mode = mode
        switch mode {
        case .add:
            break
        case .edit(let source):
            _name = State(initialValue: source.name)
            _homepage = State(initialValue: source.homepage)
            _feedURL = State(initialValue: source.feedURL ?? "")
            _categoryID = State(initialValue: source.categoryID)
            _isEnabled = State(initialValue: source.isEnabled)
            _notes = State(initialValue: source.notes)
            _maxItems = State(initialValue: source.maxItems)
            _useHTMLMode = State(initialValue: source.kind == .html)
        }
    }

    private var isEditing: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var editingSource: NewsSource? {
        if case let .edit(source) = mode { return source }
        return nil
    }

    private var title: String { isEditing ? "编辑订阅源" : "添加订阅源" }

    var body: some View {
        VStack(spacing: 0) {
            header
            ThinDivider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    basicSection
                    discoverySection
                    advancedSection
                    if let validationMessage {
                        Label(validationMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(Color(hex: "#DC2626"))
                    }
                }
                .padding(20)
            }
            ThinDivider()
            footer
        }
        .background(InstrumentColor.background)
        .onAppear {
            model.clearDiscovery()
        }
        .onDisappear {
            model.clearDiscovery()
        }
    }

    // MARK: - 顶部 / 底部

    private var header: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Palette.accent.opacity(0.12))
                    .frame(width: 34, height: 34)
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Palette.accent)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 16, weight: .semibold))
                Text("支持 RSS / Atom 订阅源，也支持直接解析新闻网页")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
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
            .help("关闭")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            if let source = editingSource {
                Text("内置源" == "内置源" && source.isBuiltIn ? "这是内置新闻源，可自由修改地址或说明。" : "")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
            Spacer()
            Button("取消") { dismiss() }
                .keyboardShortcut(.cancelAction)
            Button(isEditing ? "保存修改" : "添加订阅源") { save() }
                .buttonStyle(.borderedProminent)
                .tint(Palette.accent)
                .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(InstrumentColor.panelDeep)
    }

    // MARK: - 基本信息

    private var basicSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("基本信息", symbol: "info.circle")
            VStack(spacing: 9) {
                fieldRow(title: "名称") {
                    TextField("例如：财新网 · 要闻", text: $name)
                        .textFieldStyle(.roundedBorder)
                }
                fieldRow(title: "主页") {
                    TextField("https://example.com", text: $homepage)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                }
                fieldRow(title: "订阅地址") {
                    TextField("留空则使用网页智能解析", text: $feedURL)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                }
                fieldRow(title: "分类") {
                    Picker("", selection: $categoryID) {
                        Text("未分类").tag(UUID?.none)
                        ForEach(model.store.orderedCategories) { category in
                            Text(category.name).tag(UUID?.some(category.id))
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 220, alignment: .leading)
                }
                fieldRow(title: "状态") {
                    HStack(spacing: 14) {
                        Toggle("启用此源", isOn: $isEnabled)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                        Stepper(value: $maxItems, in: 20...400, step: 20) {
                            Text("每次最多 \(maxItems) 篇")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .cardBackground()
        }
    }

    private func fieldRow<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 10) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 66, alignment: .leading)
            content()
        }
    }

    // MARK: - 自动发现

    private var discoverySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("自动发现订阅源", symbol: "sparkle.magnifyingglass")
            VStack(alignment: .leading, spacing: 10) {
                Text("粘贴站点首页（不必知道 RSS 地址），观澜会读取页面声明的订阅源，并自动探测常见订阅路径；若没有 RSS，也可以直接使用网页智能解析。")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)

                HStack(spacing: 8) {
                    TextField("https://www.example.com", text: $model.discoveryURL)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                    Button {
                        isDiscovering = true
                        model.startDiscovery(url: model.discoveryURL)
                    } label: {
                        Label("探测", systemImage: "antenna.radiowaves.left.and.right")
                            .font(.system(size: 11.5, weight: .medium))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Palette.accent)
                    .disabled(model.isDiscovering || model.discoveryURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if model.isDiscovering {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("正在分析站点结构与订阅源…")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }

                if let report = model.discoveryReport {
                    discoveryReportView(report)
                } else if let error = model.discoveryError {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.system(size: 11))
                        .foregroundStyle(Color(hex: "#B45309"))
                }
            }
            .cardBackground()
        }
    }

    @ViewBuilder
    private func discoveryReportView(_ report: DiscoveryReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: report.isReachable ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(report.isReachable ? Color(hex: "#16A34A") : Color(hex: "#DC2626"))
                Text(report.pageTitle ?? report.inputURL)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                if let latency = report.latencyMilliseconds {
                    Text("\(latency) ms")
                        .font(AppFont.monospacedDigits(9.5))
                        .foregroundStyle(.tertiary)
                }
                Spacer()
            }
            Text(report.suggestion)
                .font(.system(size: 10.8))
                .foregroundStyle(.secondary)
                .lineSpacing(2)

            ForEach(report.candidates) { candidate in
                discoveryCandidateRow(candidate, report: report)
            }

            if !report.htmlListPreview.isEmpty {
                Button {
                    useHTMLMode = true
                    feedURL = ""
                    if homepage.trimmingCharacters(in: .whitespaces).isEmpty {
                        homepage = report.finalURL ?? report.inputURL
                    }
                    if name.trimmingCharacters(in: .whitespaces).isEmpty {
                        name = report.pageTitle ?? URLTool.host(report.finalURL ?? report.inputURL)
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: useHTMLMode ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 12))
                            .foregroundStyle(useHTMLMode ? Palette.accent : .secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("网页智能解析")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(.primary)
                            Text("识别到 \(report.htmlListPreview.count) 篇文章，例如：\(report.htmlListPreview.first?.title ?? "")")
                                .font(.system(size: 10.3))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(useHTMLMode ? Palette.accent.opacity(0.08) : Color.primary.opacity(0.03))
                    )
                }
                .buttonStyle(.plain)
            }

            if !report.errors.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(report.errors, id: \.self) { error in
                        Text("· \(error)")
                            .font(.system(size: 10))
                            .foregroundStyle(Color(hex: "#B45309"))
                    }
                }
            }
        }
        .padding(.top, 2)
    }

    private func discoveryCandidateRow(_ candidate: DiscoveryCandidate, report: DiscoveryReport) -> some View {
        let selected = !useHTMLMode && feedURL == candidate.url
        return Button {
            useHTMLMode = false
            feedURL = candidate.url
            if homepage.trimmingCharacters(in: .whitespaces).isEmpty {
                homepage = report.finalURL ?? report.inputURL
            }
            if name.trimmingCharacters(in: .whitespaces).isEmpty {
                name = candidate.title ?? report.pageTitle ?? URLTool.host(candidate.url)
            }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 12))
                    .foregroundStyle(selected ? Palette.accent : .secondary)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(candidate.title ?? URLTool.host(candidate.url))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(candidate.kind.shortTitle)
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(Palette.accent)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Palette.accent.opacity(0.1)))
                        Text("\(candidate.itemCount) 篇")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                    Text(candidate.url)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                    if let sample = candidate.sampleTitles.first {
                        Text(sample)
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
            }
            .padding(8)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Palette.accent.opacity(0.08) : Color.primary.opacity(0.03))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - 高级

    private var advancedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("备注与说明", symbol: "text.alignleft")
            VStack(alignment: .leading, spacing: 6) {
                Text("说明会显示在阅读器底部，用于标注来源、版权或访问限制。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                TextEditor(text: $notes)
                    .font(.system(size: 11.5))
                    .frame(height: 64)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.primary.opacity(0.04))
                    )
                if let source = editingSource {
                    HStack(spacing: 8) {
                        HealthDot(state: source.health.state, size: 6)
                        Text("上次状态：\(source.health.state.title)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        if let message = source.health.message {
                            Text(message)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                        Spacer()
                        Button("立即检测") { model.checkSourceHealth(source) }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Palette.accent)
                    }
                }
            }
            .cardBackground()
        }
    }

    private func sectionHeader(_ title: String, symbol: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Palette.accent)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
        }
    }

    // MARK: - 保存

    private func save() {
        validationMessage = nil
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        var trimmedHomepage = homepage.trimmingCharacters(in: .whitespacesAndNewlines)
        var trimmedFeed = feedURL.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedHomepage.isEmpty && trimmedFeed.isEmpty {
            validationMessage = "请填写主页地址或订阅地址。"
            return
        }
        if !trimmedFeed.isEmpty && !URLTool.isHTTP(trimmedFeed) {
            validationMessage = "订阅地址需要以 http:// 或 https:// 开头。"
            return
        }
        if !trimmedHomepage.isEmpty && !URLTool.isHTTP(trimmedHomepage) {
            if trimmedHomepage.contains(".") {
                trimmedHomepage = "https://" + trimmedHomepage
            } else {
                validationMessage = "主页地址格式不正确。"
                return
            }
        }
        if trimmedHomepage.isEmpty, let url = URL(string: trimmedFeed) {
            trimmedHomepage = "\(url.scheme ?? "https")://\(url.host ?? "")"
        }

        var source = editingSource ?? NewsSource(
            name: "",
            homepage: trimmedHomepage,
            feedURL: trimmedFeed.isEmpty ? nil : trimmedFeed,
            kind: trimmedFeed.isEmpty ? .html : .feed,
            categoryID: categoryID
        )
        source.name = trimmedName.isEmpty
            ? (URL(string: trimmedHomepage)?.host ?? "未命名订阅源")
            : trimmedName
        source.homepage = trimmedHomepage
        source.feedURL = trimmedFeed.isEmpty ? nil : trimmedFeed
        let customBuiltInKinds: [SourceKind] = [.weiboHot, .tomcatOfficial, .nvdTomcat, .hybrid]
        if source.isBuiltIn && customBuiltInKinds.contains(source.kind) {
            // 自定义抓取协议的源保持原协议。
        } else {
            source.kind = trimmedFeed.isEmpty ? .html : .feed
        }
        source.categoryID = categoryID
        source.isEnabled = isEnabled
        source.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        source.maxItems = maxItems
        source.updatedAt = Date()
        if source.isBuiltIn && source.feedURL == nil {
            source.htmlFallbackEnabled = true
        }

        if isEditing {
            model.updateSource(source)
        } else {
            model.addSource(source)
        }
        dismiss()
    }
}
