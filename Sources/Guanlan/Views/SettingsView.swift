import SwiftUI
import AppKit

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel

    @State private var testURL = "https://www.caixin.com/"
    @State private var testResult: String = ""
    @State private var isTesting = false
    @State private var testSucceeded = false
    @State private var showClearBrowsingConfirm = false

    var body: some View {
        TabView {
            generalTab
                .tabItem { Label("通用", systemImage: "gearshape") }
            networkTab
                .tabItem { Label("网络", systemImage: "network") }
            readingTab
                .tabItem { Label("阅读", systemImage: "text.alignleft") }
        }
        .frame(width: 560, height: 600)
        .background(InstrumentColor.background)
        .tint(model.store.settings.instrumentAccent.primary)
        .preferredColorScheme(settingsColorScheme)
        .confirmationDialog("清除站点数据与缓存？", isPresented: $showClearBrowsingConfirm) {
            Button("清除站点数据与缓存", role: .destructive) {
                model.clearWebBrowsingData()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将清除 WebKit 站点数据、Cookie 与 URL 缓存，不会删除资料库、订阅、收藏或阅读状态。")
        }
    }

    private var settingsColorScheme: ColorScheme? {
        switch model.store.settings.appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    // MARK: - 绑定

    private func setting<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { model.store.settings[keyPath: keyPath] },
            set: { newValue in
                var settings = model.store.settings
                settings[keyPath: keyPath] = newValue
                model.store.settings = settings
            }
        )
    }

    private func network<T>(_ keyPath: WritableKeyPath<NetworkSettings, T>) -> Binding<T> {
        Binding(
            get: { model.store.settings.network[keyPath: keyPath] },
            set: { newValue in
                var settings = model.store.settings
                settings.network[keyPath: keyPath] = newValue
                model.store.settings = settings
            }
        )
    }

    private func reader<T>(_ keyPath: WritableKeyPath<ReaderSettings, T>) -> Binding<T> {
        Binding(
            get: { model.store.settings.reader[keyPath: keyPath] },
            set: { newValue in
                var settings = model.store.settings
                settings.reader[keyPath: keyPath] = newValue
                model.store.settings = settings
            }
        )
    }

    // MARK: - 通用

    private var generalTab: some View {
        Form {
            Section("外观") {
                Picker("外观模式", selection: setting(\.appearance)) {
                    ForEach(AppearanceMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker("强调色", selection: setting(\.instrumentAccent)) {
                    ForEach(InstrumentAccent.allCases) { accent in
                        Text(accent.title).tag(accent)
                    }
                }
                .pickerStyle(.segmented)

                Text("强调色用于状态灯、计量条与选中状态，可在荧光绿、琥珀与冰蓝之间切换。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Section("刷新") {
                Toggle("自动刷新订阅源", isOn: setting(\.autoRefresh))
                Stepper(value: setting(\.refreshIntervalMinutes), in: 5...180, step: 5) {
                    Text("刷新间隔：\(model.store.settings.refreshIntervalMinutes) 分钟")
                }
                .disabled(!model.store.settings.autoRefresh)
                Toggle("启动时自动获取最新内容", isOn: setting(\.refreshOnLaunch))
            }

            Section("内容") {
                Toggle("显示可能收费的文章", isOn: setting(\.showPaywalled))
                Text("观澜会标注付费墙状态，只展示公开摘要，不会绕过付费限制。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Stepper(value: setting(\.maxArticlesPerSource), in: 50...1000, step: 50) {
                    Text("每个源最多保留 \(model.store.settings.maxArticlesPerSource) 篇")
                }
                Stepper(value: setting(\.retentionDays), in: 7...365, step: 7) {
                    Text("自动清理 \(model.store.settings.retentionDays) 天前的未收藏文章")
                }
            }

            Section("资料库") {
                HStack(spacing: 6) {
                    Text(model.storageLocationDescription)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Button("显示") { model.revealStorageInFinder() }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5))
                        .foregroundStyle(Palette.accent)
                    Button("保存") { model.flushStorage() }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5))
                        .foregroundStyle(Palette.accent)
                }
                HStack {
                    Text("资料库为本地 JSON 文件，不联网同步。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("恢复内置新闻源") { model.restoreBuiltInSources() }
                        .controlSize(.small)
                }
            }

            Section("隐私与站点数据") {
                Text("代理密码保存在 macOS 钥匙串中；资料库文件仅当前用户可读写（0600），不联网同步、不做遥测。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Text("WebKit 默认数据存储会保留所访问站点的 Cookie 与缓存；可随时清除。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                HStack {
                    Button("清除站点数据与缓存") { showClearBrowsingConfirm = true }
                        .controlSize(.small)
                    Spacer()
                    Text("不会删除资料库与阅读状态")
                        .font(.system(size: 10))
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .formStyle(.grouped)
        .padding(.top, 4)
    }

    // MARK: - 网络

    private var networkTab: some View {
        Form {
            Section("代理") {
                Picker("代理模式", selection: network(\.proxyMode)) {
                    ForEach(ProxyMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                if model.store.settings.network.proxyMode == .manual {
                    Picker("代理协议", selection: network(\.proxyType)) {
                        ForEach(ProxyType.allCases) { type in
                            Text(type.title).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        TextField("代理主机，例如 127.0.0.1", text: network(\.proxyHost))
                            .textFieldStyle(.roundedBorder)
                        TextField("端口", value: network(\.proxyPort), format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 80)
                    }
                    TextField("用户名（可选）", text: network(\.proxyUsername))
                        .textFieldStyle(.roundedBorder)
                    SecureField("密码（可选，保存在 macOS 钥匙串中）", text: network(\.proxyPassword))
                        .textFieldStyle(.roundedBorder)
                    if !model.store.settings.network.proxyPassword.isEmpty {
                        Button("清除已保存的代理密码") {
                            var settings = model.store.settings
                            settings.network.proxyPassword = ""
                            model.store.settings = settings
                        }
                        .controlSize(.small)
                    }
                    Text("代理地址与用户名保存在本机资料库；密码只保存在 macOS 钥匙串，不写入资料库 JSON。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }

                Text("默认使用 macOS 系统代理。需要时也可手动填写你自己信任的本地代理地址。请遵守当地法律法规与网站服务条款。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Section("请求") {
                Stepper(value: network(\.timeoutSeconds), in: 5...60, step: 5) {
                    Text("超时时间：\(Int(model.store.settings.network.timeoutSeconds)) 秒")
                }
                Stepper(value: network(\.retryCount), in: 0...5) {
                    Text("失败重试：\(model.store.settings.network.retryCount) 次")
                }
                Stepper(value: network(\.maxConcurrentSources), in: 1...6) {
                    Text("并发刷新：\(model.store.settings.network.maxConcurrentSources) 个源")
                }
                Picker("User-Agent", selection: network(\.userAgentPreset)) {
                    ForEach(UserAgentPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                if model.store.settings.network.userAgentPreset == .custom {
                    TextField("自定义 User-Agent", text: network(\.customUserAgent))
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 10.5, design: .monospaced))
                }
                Toggle("忽略 TLS 证书错误（不推荐）", isOn: network(\.allowInsecureTLS))
                if model.store.settings.network.allowInsecureTLS {
                    Text("仅在你完全信任当前网络与目标站点时开启，这会降低连接安全性。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(hex: "#B45309"))
                }
            }

            Section("连接测试") {
                HStack(spacing: 6) {
                    TextField("测试网址", text: $testURL)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11, design: .monospaced))
                    Button {
                        runNetworkTest()
                    } label: {
                        if isTesting {
                            ProgressView().controlSize(.small)
                        } else {
                            Text("测试")
                        }
                    }
                    .controlSize(.small)
                    .disabled(isTesting)
                }
                if !testResult.isEmpty {
                    Label(testResult, systemImage: testSucceeded ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(testSucceeded ? Color(hex: "#16A34A") : Color(hex: "#DC2626"))
                        .lineLimit(3)
                }
                Text("提示：本测试只访问公开网页。若 WSJ、FT中文网、维基百科等站点无法连接，通常是当前网络限制；可配置代理后重试。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(.top, 4)
    }

    // MARK: - 阅读

    private var readingTab: some View {
        Form {
            Section("阅读外观") {
                Picker("主题", selection: reader(\.theme)) {
                    ForEach(ReaderTheme.allCases) { theme in
                        Text(theme.title).tag(theme)
                    }
                }
                .pickerStyle(.segmented)
                Picker("字体", selection: reader(\.fontFamily)) {
                    ForEach(ReaderFontFamily.allCases) { family in
                        Text(family.title).tag(family)
                    }
                }
                .pickerStyle(.segmented)
                Stepper(value: reader(\.fontSize), in: 13...26, step: 1) {
                    Text("正文字号：\(Int(model.store.settings.reader.fontSize)) pt")
                }
                Picker("行距", selection: reader(\.lineHeight)) {
                    Text("紧凑").tag(1.6)
                    Text("标准").tag(1.8)
                    Text("宽松").tag(2.05)
                }
                Stepper(value: reader(\.contentWidth), in: 560...900, step: 40) {
                    Text("正文宽度：\(Int(model.store.settings.reader.contentWidth)) px")
                }
            }

            Section("阅读行为") {
                Toggle("打开文章后自动标记已读", isOn: reader(\.autoMarkRead))
                Toggle("摘要文章自动抓取全文", isOn: reader(\.autoFetchFullText))
                Text("阅读器会自动提取网页正文并重新排版。若站点设有付费墙或访问限制，会显示公开摘要并提示打开原文。")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
                Button("恢复阅读器默认设置") { model.resetReaderSettings() }
                    .controlSize(.small)
            }

            Section("快捷键") {
                shortcutRow("刷新所有源", "⌘R")
                shortcutRow("搜索文章", "⌘F")
                shortcutRow("全部标为已读", "⇧⌘A")
                shortcutRow("添加订阅源", "⇧⌘N")
                shortcutRow("上一篇 / 下一篇", "⌘[ / ⌘]")
                shortcutRow("收藏文章", "⌘D")
                shortcutRow("标为已读 / 未读", "⇧⌘E")
                shortcutRow("打开原文", "⇧⌘O")
            }
        }
        .formStyle(.grouped)
        .padding(.top, 4)
    }

    private func shortcutRow(_ title: String, _ keys: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11.5))
            Spacer()
            KeyCap(text: keys)
        }
    }

    // MARK: - 测试

    private func runNetworkTest() {
        let trimmed = testURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, URLTool.isHTTP(trimmed) else {
            testResult = "请输入有效的 http(s) 网址。"
            testSucceeded = false
            return
        }
        isTesting = true
        testResult = ""
        let settings = model.store.settings.network
        Task {
            var result = ""
            var success = false
            do {
                let response = try await NetworkClient(settings: settings).fetch(HTTPRequest(url: trimmed))
                result = "连接成功 · HTTP \(response.statusCode) · \(response.latencyMilliseconds) ms"
                success = true
            } catch {
                if let httpError = error as? HTTPError {
                    result = "连接失败：\(httpError.localizedDescription)。\(httpError.userHint)"
                } else {
                    result = "连接失败：\(error.localizedDescription)"
                }
            }
            await MainActor.run {
                testResult = result
                testSucceeded = success
                isTesting = false
            }
        }
    }
}
