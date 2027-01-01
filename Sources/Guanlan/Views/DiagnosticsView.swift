import SwiftUI

struct DiagnosticsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        VStack(spacing: 0) {
            header
            ThinDivider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    summaryCard
                    sourcesSection
                    networkTipsCard
                }
                .padding(16)
            }
            ThinDivider()
            footer
        }
        .background(InstrumentColor.background)
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("新闻源诊断")
                    .font(.system(size: 16, weight: .semibold))
                Text("检测每个订阅源的连接、响应速度与内容抓取情况")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                model.checkAllHealth()
            } label: {
                Label(model.isCheckingHealth ? "检测中…" : "重新检测全部", systemImage: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 11.5, weight: .medium))
            }
            .buttonStyle(.borderedProminent)
            .tint(Palette.accent)
            .controlSize(.small)
            .disabled(model.isCheckingHealth)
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
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .background(InstrumentColor.panelDeep)
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 18) {
                summaryStat(
                    value: "\(model.onlineSourceCount)",
                    label: "在线",
                    color: Color(hex: "#16A34A")
                )
                summaryStat(
                    value: "\(model.store.enabledSources.filter { $0.health.state == .slow }.count)",
                    label: "缓慢",
                    color: Color(hex: "#D97706")
                )
                summaryStat(
                    value: "\(model.store.enabledSources.filter { $0.health.state == .offline }.count)",
                    label: "无法连接",
                    color: Color(hex: "#DC2626")
                )
                summaryStat(
                    value: "\(model.store.enabledSources.filter { $0.health.state == .restricted }.count)",
                    label: "受限",
                    color: Color(hex: "#BF5AF2")
                )
                summaryStat(
                    value: "\(model.store.enabledSources.filter { $0.health.state == .unknown }.count)",
                    label: "未检测",
                    color: .secondary
                )
                Spacer()
            }
            if model.isCheckingHealth {
                ProgressView(value: Double(model.healthCheckCompleted), total: Double(max(model.healthCheckTotal, 1)))
                    .frame(maxWidth: 260)
                Text("正在检测 \(model.healthCheckCompleted) / \(model.healthCheckTotal)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            } else {
                Text("上次检测：\(model.effectiveLastRefresh.map { DateDisplay.relative($0) } ?? "尚未检测")")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }
        }
        .cardBackground()
    }

    private func summaryStat(value: String, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(AppFont.monospacedDigits(20, weight: .semibold))
                .foregroundStyle(color)
            Text(label)
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary)
        }
        .frame(minWidth: 42, alignment: .leading)
    }

    private var sourcesSection: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("订阅源状态")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.leading, 2)
            VStack(spacing: 6) {
                ForEach(model.store.orderedSources) { source in
                    diagnosticRow(source)
                }
            }
        }
    }

    private func diagnosticRow(_ source: NewsSource) -> some View {
        HStack(alignment: .top, spacing: 9) {
            HealthDot(state: source.isEnabled ? source.health.state : .unknown, size: 7.5)
                .padding(.top, 4)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(source.name)
                        .font(.system(size: 12, weight: .medium))
                    Text(healthTitle(source))
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(healthColor(source))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(healthColor(source).opacity(0.1)))
                    if !source.isEnabled {
                        Text("已停用")
                            .font(.system(size: 8.5))
                            .foregroundStyle(.tertiary)
                    }
                }
                HStack(spacing: 8) {
                    if let latency = source.health.latencyMilliseconds {
                        Text("\(latency) ms")
                            .font(AppFont.monospacedDigits(9.5))
                            .foregroundStyle(.secondary)
                    }
                    if let status = source.health.httpStatus {
                        Text("HTTP \(status)")
                            .font(AppFont.monospacedDigits(9.5))
                            .foregroundStyle(.secondary)
                    }
                    if let count = source.health.itemCount {
                        Text("\(count) 篇文章")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                    if source.health.usedFallback {
                        Text(source.kind == .feed ? "自动降级" : "网页解析")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Color(hex: "#D97706"))
                    }
                    if let latest = source.health.latestArticleAt {
                        Text("最新 \(DateDisplay.relative(latest))")
                            .font(.system(size: 9.5))
                            .foregroundStyle(.tertiary)
                    }
                }
                if let message = source.health.message {
                    Text(message)
                        .font(.system(size: 10))
                        .foregroundStyle(healthColor(source).opacity(0.9))
                        .lineLimit(2)
                }
                if let endpoint = source.health.resolvedEndpoint, endpoint != source.displayURL {
                    Text("实际线路：\(endpoint)")
                        .font(.system(size: 9.2, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            HStack(spacing: 5) {
                Button("检测") { model.checkSourceHealth(source) }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(Palette.accent)
                Button("编辑") { model.sheet = .editSource(source) }
                    .buttonStyle(.plain)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.032))
        )
    }

    private var networkTipsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("网络与内容限制说明", systemImage: "network")
                .font(.system(size: 11.5, weight: .semibold))
            tipLine("在中国大陆等受限网络环境中，WSJ、FT中文网、维基百科等域名可能无法直接连接。可在「设置 › 网络」配置你自己信任的本地代理或 VPN 系统代理；客户端会如实标注源状态，不内置任何绕过服务。")
            tipLine("部分来源（如 cnBeta）的网站首页会跳转到其他域名，但官方 RSS 仍可用；观澜会优先使用 RSS，并在失败时自动降级为网页解析。")
            tipLine("财新、WSJ、FT 等媒体设有付费墙。观澜只展示公开 RSS 摘要与公开页面内容，不会绕过付费限制；需要完整内容请在浏览器中订阅或阅读原文。")
            tipLine("如果所有源都显示「无法连接」，请检查 macOS 网络、系统时间与代理设置，或在诊断中先检测一个已知可访问站点。")
            HStack(spacing: 8) {
                Button {
                    openSettings()
                } label: {
                    Label("打开网络设置", systemImage: "gearshape")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button {
                    model.sheet = .manageSources
                } label: {
                    Label("打开源管理", systemImage: "list.bullet.rectangle")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            .padding(.top, 2)
        }
        .cardBackground()
    }

    private func tipLine(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Circle()
                .fill(Color.secondary.opacity(0.45))
                .frame(width: 3.5, height: 3.5)
                .padding(.top, 6)
            Text(text)
                .font(.system(size: 10.5))
                .foregroundStyle(.secondary)
                .lineSpacing(2.5)
        }
    }

    private func healthTitle(_ source: NewsSource) -> String {
        if !source.isEnabled { return "停用" }
        return source.health.state.title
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

    private var footer: some View {
        HStack {
            Text("提示：检测只会访问公开 RSS / 网页，不包含登录与付费操作。")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)
            Spacer()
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
