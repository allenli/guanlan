import SwiftUI
import AppKit

// MARK: - 健康状态灯

struct HealthDot: View {
    let state: HealthState
    var size: CGFloat = 7
    @Environment(\.instrumentAccent) private var accent

    private var color: Color {
        state == .unknown ? InstrumentColor.meterTrack : InstrumentColor.health(state)
    }

    var body: some View {
        LiveDot(color: color, size: size, pulsing: state == .checking)
            .frame(width: size * 2.4, height: size * 2.4)
            .help(state.title)
    }
}

// MARK: - 计数

struct CountBadge: View {
    let count: Int
    var highlighted: Bool = false
    @Environment(\.instrumentAccent) private var accent

    var body: some View {
        if count > 0 {
            Text(count > 999 ? "999+" : "\(count)")
                .font(InstrumentFont.mono(9.5, weight: .semibold))
                .foregroundStyle(highlighted ? accent.primary : InstrumentColor.textSecondary)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 1.5)
                .background(
                    Capsule()
                        .fill(highlighted ? accent.primary.opacity(0.14) : InstrumentColor.subtleFill)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(highlighted ? accent.primary.opacity(0.28) : .clear, lineWidth: 1)
                )
        }
    }
}

// MARK: - 来源徽章

struct SourceBadge: View {
    let source: NewsSource?
    var showHealth: Bool = false

    private var tint: Color {
        guard let source else { return InstrumentColor.textSecondary }
        return Color.source(source.accentHex)
    }

    var body: some View {
        HStack(spacing: 5) {
            if showHealth {
                HealthDot(state: source?.health.state ?? .unknown, size: 5)
            } else {
                Circle()
                    .fill(tint)
                    .frame(width: 5, height: 5)
                    .shadow(color: tint.opacity(0.6), radius: 2.5)
            }
            Text(source?.name ?? "未知来源")
                .font(InstrumentFont.ui(10.5, weight: .medium))
                .foregroundStyle(tint)
                .lineLimit(1)
        }
    }
}

// MARK: - 付费标签

struct PaywallTag: View {
    let status: PaywallStatus

    var body: some View {
        if status == .paid || status == .metered {
            let tint = status == .paid ? InstrumentColor.amber : InstrumentColor.cyan
            HStack(spacing: 3) {
                Image(systemName: status.symbol)
                    .font(.system(size: 7.5, weight: .semibold))
                Text(status == .paid ? "PAID" : "METERED")
                    .font(InstrumentFont.label(7.5, weight: .semibold))
                    .tracking(0.5)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 4.5)
            .padding(.vertical, 1.5)
            .background(
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(tint.opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .strokeBorder(tint.opacity(0.28), lineWidth: 1)
            )
            .help(status == .paid ? "该文章可能需要付费订阅，客户端只展示公开内容" : "该文章可能有阅读次数限制")
        }
    }
}

// MARK: - 图标按钮

struct IconActionButton: View {
    let symbol: String
    var help: String = ""
    var active: Bool = false
    var size: CGFloat = 26
    var action: () -> Void

    @Environment(\.instrumentAccent) private var accent
    @State private var hovering = false

    init(symbol: String, help: String = "", active: Bool = false, size: CGFloat = 26, action: @escaping () -> Void) {
        self.symbol = symbol
        self.help = help
        self.active = active
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(active ? accent.primary : (hovering ? InstrumentColor.textPrimary : InstrumentColor.textSecondary))
                .frame(width: size, height: size)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(active ? accent.primary.opacity(0.12) : (hovering ? InstrumentColor.hoverFill : InstrumentColor.subtleFill))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(active ? accent.primary.opacity(0.4) : InstrumentColor.stroke, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help(help)
    }
}

// MARK: - 按钮样式

struct InstrumentPrimaryButtonStyle: ButtonStyle {
    var compact: Bool = false
    @Environment(\.instrumentAccent) private var accent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(InstrumentFont.ui(compact ? 11 : 11.5, weight: .semibold))
            .foregroundStyle(accent.primary)
            .padding(.horizontal, compact ? 9 : 12)
            .padding(.vertical, compact ? 5 : 7)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(accent.primary.opacity(configuration.isPressed ? 0.22 : 0.12))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(accent.primary.opacity(configuration.isPressed ? 0.65 : 0.40), lineWidth: 1)
            )
            .shadow(color: accent.primary.opacity(0.12), radius: 5)
            .opacity(configuration.isPressed ? 0.9 : 1)
    }
}

struct InstrumentQuietButtonStyle: ButtonStyle {
    var compact: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(InstrumentFont.ui(compact ? 10.5 : 11, weight: .medium))
            .foregroundStyle(InstrumentColor.textSecondary)
            .padding(.horizontal, compact ? 8 : 10)
            .padding(.vertical, compact ? 4.5 : 6)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(InstrumentColor.subtleFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(InstrumentColor.stroke, lineWidth: 1)
            )
            .opacity(configuration.isPressed ? 0.72 : 1)
    }
}

// MARK: - 搜索框

struct SearchField: View {
    @Binding var text: String
    var placeholder: String = "搜索标题、摘要、来源"
    var focusTicket: Int = 0
    @FocusState private var focused: Bool
    @Environment(\.instrumentAccent) private var accent

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(focused ? accent.primary : InstrumentColor.textTertiary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(InstrumentFont.ui(11.5))
                .foregroundStyle(InstrumentColor.textPrimary)
                .focused($focused)
                .onSubmit { focused = false }
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(InstrumentColor.textTertiary)
                }
                .buttonStyle(.plain)
                .help("清除搜索")
            } else if !focused {
                KeyCap(text: "⌘F")
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(InstrumentColor.fieldFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(focused ? accent.primary.opacity(0.55) : InstrumentColor.stroke, lineWidth: 1)
        )
        .shadow(color: focused ? accent.primary.opacity(0.16) : .clear, radius: 6)
        .onChange(of: focusTicket) { _ in
            focused = true
        }
    }
}

// MARK: - 空状态

struct EmptyStateView: View {
    var symbol: String
    var title: String
    var message: String
    var actionTitle: String?
    var actionSymbol: String = "arrow.clockwise"
    var action: (() -> Void)?
    @Environment(\.instrumentAccent) private var accent

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(accent.primary.opacity(0.07))
                    .frame(width: 64, height: 64)
                    .blur(radius: 8)
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(InstrumentColor.panelDeep)
                    .frame(width: 54, height: 54)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .strokeBorder(accent.primary.opacity(0.35), lineWidth: 1)
                    )
                Image(systemName: symbol)
                    .font(.system(size: 22, weight: .light))
                    .foregroundStyle(accent.primary)
            }
            VStack(spacing: 6) {
                Text(title)
                    .font(InstrumentFont.ui(14, weight: .semibold))
                    .foregroundStyle(InstrumentColor.textPrimary)
                Text(message)
                    .font(InstrumentFont.ui(11.5))
                    .foregroundStyle(InstrumentColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineSpacing(3)
                    .frame(maxWidth: 330)
            }
            if let actionTitle, let action {
                Button(action: action) {
                    Label(actionTitle, systemImage: actionSymbol)
                }
                .buttonStyle(InstrumentPrimaryButtonStyle())
            }
        }
        .padding(26)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Toast

struct ToastView: View {
    let toast: AppToast
    var onClose: () -> Void
    @Environment(\.instrumentAccent) private var accent

    private var tint: Color {
        switch toast.style {
        case .info: return accent.primary
        case .success: return InstrumentColor.green
        case .warning: return InstrumentColor.amber
        case .error: return InstrumentColor.red
        }
    }

    private var symbol: String {
        switch toast.style {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        }
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .font(.system(size: 12))
            Text(toast.message)
                .font(InstrumentFont.ui(11.5, weight: .medium))
                .foregroundStyle(InstrumentColor.textPrimary)
                .lineLimit(2)
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(InstrumentColor.textTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(InstrumentColor.panelRaised)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(tint.opacity(0.35), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
    }
}

// MARK: - 状态栏

struct StatusBarView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.instrumentAccent) private var accent

    private var onlineColor: Color {
        model.failedSourceCount > 0 ? InstrumentColor.amber : InstrumentColor.green
    }

    var body: some View {
        HStack(spacing: 9) {
            LiveDot(color: onlineColor, size: 5.5, pulsing: model.isRefreshing)
            Text("PROVIDERS")
                .font(InstrumentFont.label(7.5))
                .tracking(1)
                .foregroundStyle(InstrumentColor.textTertiary)
            Text("\(model.onlineSourceCount)/\(model.enabledSourceCount)")
                .font(InstrumentFont.mono(10, weight: .semibold))
                .foregroundStyle(onlineColor)

            SourceSignalMeter(sources: model.store.orderedSources, segmentHeight: 7, maxWidth: 92)

            Text("GEN \(generationText)")
                .font(InstrumentFont.mono(8))
                .foregroundStyle(InstrumentColor.textFaint)
                .lineLimit(1)

            Spacer(minLength: 8)

            HStack(spacing: 10) {
                statusMetric("ART", "\(model.store.articles.count)")
                statusMetric("UNREAD", "\(model.totalUnread)")
                statusMetric("FAV", "\(model.store.articles.filter(\.isFavorite).count)")
            }

            Spacer(minLength: 8)

            if model.refreshStatus.isRefreshing {
                HStack(spacing: 5) {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.6)
                        .frame(width: 10, height: 10)
                    Text("SYNC \(model.refreshStatus.completed)/\(model.refreshStatus.total)")
                        .font(InstrumentFont.mono(8.5, weight: .medium))
                        .foregroundStyle(accent.primary)
                }
            } else {
                Text("IDLE")
                    .font(InstrumentFont.label(7.5))
                    .tracking(1)
                    .foregroundStyle(InstrumentColor.textFaint)
            }

            TimelineView(.periodic(from: .now, by: 1)) { context in
                Text(timeString(context.date))
                    .font(InstrumentFont.mono(9))
                    .foregroundStyle(InstrumentColor.textSecondary)
            }

            Button {
                model.sheet = .diagnostics
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "stethoscope")
                        .font(.system(size: 8.5, weight: .semibold))
                    Text("DIAG")
                        .font(InstrumentFont.label(7.5))
                        .tracking(0.8)
                }
                .foregroundStyle(InstrumentColor.textSecondary)
                .padding(.horizontal, 6)
                .frame(height: 18)
                .background(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(InstrumentColor.subtleFill)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .strokeBorder(InstrumentColor.stroke, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .help("打开新闻源诊断")
        }
        .padding(.horizontal, 12)
        .frame(height: 30)
        .background(InstrumentColor.statusFill)
        .overlay(alignment: .top) {
            Rectangle().fill(InstrumentColor.stroke).frame(height: 1)
        }
    }

    private func statusMetric(_ label: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(InstrumentFont.label(7))
                .tracking(0.7)
                .foregroundStyle(InstrumentColor.textFaint)
            Text(value)
                .font(InstrumentFont.mono(9, weight: .medium))
                .foregroundStyle(InstrumentColor.textSecondary)
                .contentTransition(.numericText())
        }
    }

    private var generationText: String {
        guard let date = model.effectiveLastRefresh else { return "--:--:--" }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }

    private func timeString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: date)
    }
}

// MARK: - 源详情行

struct HealthSummaryRow: View {
    let source: NewsSource
    @Environment(\.instrumentAccent) private var accent

    var body: some View {
        HStack(spacing: 8) {
            HealthDot(state: source.health.state, size: 6)
            Text(source.name)
                .font(InstrumentFont.ui(11, weight: .medium))
                .foregroundStyle(InstrumentColor.textPrimary)
                .lineLimit(1)
            Spacer()
            Text(healthText)
                .font(InstrumentFont.mono(9))
                .foregroundStyle(InstrumentColor.textSecondary)
        }
    }

    private var healthText: String {
        if let latency = source.health.latencyMilliseconds, source.health.state != .unknown {
            return "\(source.health.state.title) · \(latency)ms"
        }
        return source.health.state.title
    }
}
