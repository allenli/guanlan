import SwiftUI
import AppKit

// MARK: - 颜色扩展

extension Color {
    init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        var int: UInt64 = 0
        Scanner(string: value).scanHexInt64(&int)
        switch value.count {
        case 8:
            self.init(
                .sRGB,
                red: Double((int >> 24) & 0xFF) / 255,
                green: Double((int >> 16) & 0xFF) / 255,
                blue: Double((int >> 8) & 0xFF) / 255,
                opacity: Double(int & 0xFF) / 255
            )
        default:
            self.init(
                .sRGB,
                red: Double((int >> 16) & 0xFF) / 255,
                green: Double((int >> 8) & 0xFF) / 255,
                blue: Double(int & 0xFF) / 255,
                opacity: 1
            )
        }
    }

    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }

    /// 来源身份色：在深色界面背景上自动提亮，浅色背景上略微压暗。
    static func source(_ hex: String) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let base = NSColor(hexString: hex) ?? NSColor.systemGray
            if isDark {
                return base.blended(withFraction: 0.42, of: .white) ?? base
            }
            return base.blended(withFraction: 0.08, of: .black) ?? base
        })
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha
        )
    }

    convenience init?(hexString: String) {
        var value = hexString.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6 || value.count == 8 else { return nil }
        var int: UInt64 = 0
        Scanner(string: value).scanHexInt64(&int)
        let hasAlpha = value.count == 8
        self.init(
            srgbRed: CGFloat((int >> (hasAlpha ? 24 : 16)) & 0xFF) / 255,
            green: CGFloat((int >> (hasAlpha ? 16 : 8)) & 0xFF) / 255,
            blue: CGFloat((int >> (hasAlpha ? 8 : 0)) & 0xFF) / 255,
            alpha: hasAlpha ? CGFloat(int & 0xFF) / 255 : 1
        )
    }
}

// MARK: - 主题

enum InstrumentAccent: String, Codable, CaseIterable, Identifiable {
    case phosphor
    case amber
    case ice

    var id: String { rawValue }

    var title: String {
        switch self {
        case .phosphor: return "荧光绿"
        case .amber: return "琥珀"
        case .ice: return "冰蓝"
        }
    }

    var code: String {
        switch self {
        case .phosphor: return "PHOSPHOR"
        case .amber: return "AMBER"
        case .ice: return "ICE"
        }
    }

    var primary: Color {
        switch self {
        case .phosphor:
            return InstrumentColor.adaptive(light: 0x3F7B0E, dark: 0xB8FF3C)
        case .amber:
            return InstrumentColor.adaptive(light: 0x946000, dark: 0xFFB000)
        case .ice:
            return InstrumentColor.adaptive(light: 0x0D67A8, dark: 0x5CC8FF)
        }
    }

    var secondary: Color {
        switch self {
        case .phosphor:
            return InstrumentColor.adaptive(light: 0x00758D, dark: 0x4DE0F0)
        case .amber:
            return InstrumentColor.adaptive(light: 0xB94C00, dark: 0xFF8A40)
        case .ice:
            return InstrumentColor.adaptive(light: 0x5E49C0, dark: 0x9A6BFF)
        }
    }

    var soft: Color {
        switch self {
        case .phosphor:
            return InstrumentColor.adaptive(light: 0x2F6504, dark: 0x73D132)
        case .amber:
            return InstrumentColor.adaptive(light: 0x6E4A00, dark: 0xD99A20)
        case .ice:
            return InstrumentColor.adaptive(light: 0x0A527F, dark: 0x3FA8DE)
        }
    }
}

// MARK: - 颜色体系

enum InstrumentColor {
    // 表面
    static let background = adaptive(light: 0xF2F5F4, dark: 0x070A0B)
    static let backgroundDeep = adaptive(light: 0xE9EEEC, dark: 0x040607)
    static let sidebarTop = adaptive(light: 0xEDF1F0, dark: 0x0B0F10)
    static let sidebarBottom = adaptive(light: 0xE4EAE8, dark: 0x06090A)
    static let panel = adaptive(light: 0xFFFFFF, dark: 0x0E1213)
    static let panelRaised = adaptive(light: 0xFFFFFF, dark: 0x14191A)
    static let panelDeep = adaptive(light: 0xF7F9F8, dark: 0x0A0D0E)
    static let headerTint = adaptive(light: 0xFFFFFF, dark: 0x000000, lightAlpha: 0.30, darkAlpha: 0.14)
    static let fieldFill = adaptive(light: 0x000000, dark: 0x000000, lightAlpha: 0.045, darkAlpha: 0.32)
    static let statusFill = adaptive(light: 0xFFFFFF, dark: 0x000000, lightAlpha: 0.55, darkAlpha: 0.30)
    static let tableHeaderFill = adaptive(light: 0x000000, dark: 0x000000, lightAlpha: 0.028, darkAlpha: 0.16)
    static let hoverFill = adaptive(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.045, darkAlpha: 0.055)
    static let subtleFill = adaptive(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.032, darkAlpha: 0.030)
    static let selectedFill = adaptive(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.055, darkAlpha: 0.075)

    // 线条
    static let stroke = adaptive(light: 0x0A1512, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.075)
    static let strokeStrong = adaptive(light: 0x0A1512, dark: 0xFFFFFF, lightAlpha: 0.16, darkAlpha: 0.14)
    static let separator = adaptive(light: 0x0A1512, dark: 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.032)
    static let grid = adaptive(light: 0x0A1512, dark: 0xFFFFFF, lightAlpha: 0.065, darkAlpha: 0.045)
    static let meterTrack = adaptive(light: 0x0A1512, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.065)

    // 文字
    static let textPrimary = adaptive(light: 0x0D1714, dark: 0xE9F1EB)
    static let textSecondary = adaptive(light: 0x0D1714, dark: 0xFFFFFF, lightAlpha: 0.66, darkAlpha: 0.62)
    static let textTertiary = adaptive(light: 0x0D1714, dark: 0xFFFFFF, lightAlpha: 0.50, darkAlpha: 0.38)
    static let textFaint = adaptive(light: 0x0D1714, dark: 0xFFFFFF, lightAlpha: 0.34, darkAlpha: 0.22)

    // 语义色
    static let green = adaptive(light: 0x2F6504, dark: 0x64E572)
    static let amber = adaptive(light: 0x946000, dark: 0xFFC73B)
    static let orange = adaptive(light: 0xB94C00, dark: 0xFF8A40)
    static let red = adaptive(light: 0xC12B2B, dark: 0xFF6058)
    static let violet = adaptive(light: 0x8733C7, dark: 0xCF61FF)
    static let cyan = adaptive(light: 0x00758D, dark: 0x4DE0F0)
    static let blue = adaptive(light: 0x0D67A8, dark: 0x4DB0FF)

    static func health(_ state: HealthState) -> Color {
        switch state {
        case .online: return green
        case .slow: return amber
        case .offline: return red
        case .restricted: return violet
        case .checking: return blue
        case .unknown: return textTertiary
        }
    }

    static func adaptive(
        light: UInt32,
        dark: UInt32,
        lightAlpha: CGFloat = 1,
        darkAlpha: CGFloat = 1
    ) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(
                hex: isDark ? dark : light,
                alpha: isDark ? darkAlpha : lightAlpha
            )
        })
    }
}

enum InstrumentFont {
    static func display(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    static func ui(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static func label(_ size: CGFloat = 8.5, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }
}

// MARK: - 环境值：强调色

private struct InstrumentAccentKey: EnvironmentKey {
    static let defaultValue: InstrumentAccent = .phosphor
}

extension EnvironmentValues {
    var instrumentAccent: InstrumentAccent {
        get { self[InstrumentAccentKey.self] }
        set { self[InstrumentAccentKey.self] = newValue }
    }
}

// MARK: - 背景

struct InstrumentBackground: View {
    @Environment(\.instrumentAccent) private var accent

    var body: some View {
        ZStack {
            InstrumentColor.background
            RadialGradient(
                colors: [accent.primary.opacity(0.055), .clear],
                center: UnitPoint(x: 0.94, y: 0.02),
                startRadius: 0,
                endRadius: 680
            )
            RadialGradient(
                colors: [accent.secondary.opacity(0.035), .clear],
                center: UnitPoint(x: 0.08, y: 0.98),
                startRadius: 0,
                endRadius: 560
            )
            Canvas { context, size in
                let spacing: CGFloat = 36
                var path = Path()
                var x: CGFloat = 0
                while x < size.width {
                    path.move(to: CGPoint(x: x, y: 0))
                    path.addLine(to: CGPoint(x: x, y: size.height))
                    x += spacing
                }
                var y: CGFloat = 0
                while y < size.height {
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                    y += spacing
                }
                context.stroke(path, with: .color(InstrumentColor.grid.opacity(0.42)), lineWidth: 0.5)
            }
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }
}

// MARK: - 面板

extension View {
    func instrumentPanel(
        padding: CGFloat = 12,
        corner: CGFloat = 10,
        fill: Color = InstrumentColor.panel,
        stroke: Color = InstrumentColor.stroke
    ) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .strokeBorder(stroke, lineWidth: 1)
            )
    }

    func hoverCursor() -> some View {
        onHover { inside in
            if inside {
                NSCursor.pointingHand.push()
            } else {
                NSCursor.pop()
            }
        }
    }

    func instrumentDivider() -> some View {
        overlay(alignment: .bottom) {
            Rectangle()
                .fill(InstrumentColor.separator)
                .frame(height: 1)
        }
    }
}

// MARK: - 计量条

struct SegmentedMeter: View {
    var fill: Double
    var segments: Int = 24
    var color: Color
    var trackColor: Color = InstrumentColor.meterTrack
    var height: CGFloat = 8
    var glow: Bool = true

    var body: some View {
        Canvas { context, size in
            let count = max(segments, 1)
            let gap = max(1.2, size.width / CGFloat(count) * 0.22)
            let segmentWidth = max(0.6, (size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            let lit = Int((min(max(fill, 0), 1) * Double(count)).rounded())

            var trackPath = Path()
            var litPath = Path()
            for index in 0..<count {
                let rect = CGRect(
                    x: CGFloat(index) * (segmentWidth + gap),
                    y: 0,
                    width: segmentWidth,
                    height: size.height
                )
                let path = Path(roundedRect: rect, cornerRadius: min(1.6, segmentWidth * 0.28))
                if index < lit {
                    litPath.addPath(path)
                } else {
                    trackPath.addPath(path)
                }
            }
            context.fill(trackPath, with: .color(trackColor))
            context.fill(litPath, with: .color(color))
        }
        .frame(height: height)
        .shadow(color: glow ? color.opacity(0.35) : .clear, radius: glow ? 3 : 0)
    }
}

/// 按每个源的健康状态显示的 LED 信号条。
struct SourceSignalMeter: View {
    let sources: [NewsSource]
    var segmentHeight: CGFloat = 8
    var maxWidth: CGFloat = 120

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(sources.prefix(12).enumerated()), id: \.offset) { _, source in
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(source.health.state == .unknown ? InstrumentColor.meterTrack : InstrumentColor.health(source.health.state))
                    .frame(width: max(4, (maxWidth - CGFloat(max(sources.count - 1, 0)) * 3) / CGFloat(max(sources.count, 1))), height: segmentHeight)
                    .shadow(color: source.health.state == .online ? InstrumentColor.green.opacity(0.4) : .clear, radius: 2)
            }
        }
        .frame(width: maxWidth, alignment: .leading)
    }
}

// MARK: - 迷你柱状图

struct MiniBarChart: View {
    var values: [Double]
    var color: Color
    var height: CGFloat = 20
    var dimOpacity: Double = 0.35

    var body: some View {
        GeometryReader { geometry in
            let count = max(values.count, 1)
            let gap: CGFloat = 1.6
            let barWidth = max(1.2, (geometry.size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(Array(values.enumerated()), id: \.offset) { index, value in
                    RoundedRectangle(cornerRadius: 1.2, style: .continuous)
                        .fill(color.opacity(index >= values.count - 4 ? 1 : dimOpacity + value * 0.45))
                        .frame(width: barWidth, height: max(2, geometry.size.height * CGFloat(max(0.05, value))))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
        .frame(height: height)
    }
}

// MARK: - 状态灯

struct LiveDot: View {
    var color: Color
    var size: CGFloat = 6
    var pulsing: Bool = true
    @State private var animate = false

    var body: some View {
        ZStack {
            Circle()
                .fill(color.opacity(0.28))
                .frame(width: size * 2.6, height: size * 2.6)
                .blur(radius: 3.5)
                .scaleEffect(animate ? 1.25 : 0.85)
                .opacity(animate ? 0.8 : 0.4)
            Circle()
                .fill(color)
                .frame(width: size, height: size)
        }
        .onAppear {
            guard pulsing else { return }
            withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true)) {
                animate = true
            }
        }
    }
}

// MARK: - 读数

struct ReadoutMetric: View {
    var label: String
    var value: String
    var unit: String? = nil
    var color: Color? = nil
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(label)
                .font(InstrumentFont.label(8))
                .tracking(0.9)
                .foregroundStyle(InstrumentColor.textTertiary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(InstrumentFont.mono(15, weight: .semibold))
                    .foregroundStyle(color ?? InstrumentColor.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let unit {
                    Text(unit)
                        .font(InstrumentFont.label(8))
                        .foregroundStyle(InstrumentColor.textFaint)
                }
            }
        }
    }
}

// MARK: - 分区标题

struct InstrumentSectionHeader: View {
    var code: String
    var title: String
    var count: String? = nil
    var addAction: (() -> Void)? = nil
    @Environment(\.instrumentAccent) private var accent

    var body: some View {
        HStack(spacing: 5) {
            Text(code)
                .font(InstrumentFont.label(8))
                .tracking(1.2)
                .foregroundStyle(accent.primary.opacity(0.9))
            Text("/")
                .font(InstrumentFont.label(8))
                .foregroundStyle(InstrumentColor.textFaint)
            Text(title)
                .font(InstrumentFont.ui(10, weight: .medium))
                .foregroundStyle(InstrumentColor.textTertiary)
            if let count {
                Text(count)
                    .font(InstrumentFont.mono(8))
                    .foregroundStyle(InstrumentColor.textFaint)
            }
            Spacer()
            if let addAction {
                Button(action: addAction) {
                    Image(systemName: "plus")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(InstrumentColor.textSecondary)
                        .frame(width: 18, height: 18)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(InstrumentColor.subtleFill)
                        )
                }
                .buttonStyle(.plain)
                .help("添加")
            }
        }
    }
}

// MARK: - 旧版兼容的调色板

enum Palette {
    static var accent: Color { InstrumentAccent.phosphor.primary }
    static var brandStart: Color { InstrumentAccent.phosphor.primary }
    static var brandEnd: Color { InstrumentAccent.phosphor.secondary }

    static let paper = Color(hex: "#F7F3EA")
    static let sepia = Color(hex: "#F0E6D2")
    static let night = Color(hex: "#141719")

    static func readerBackground(_ theme: ReaderTheme) -> Color {
        switch theme {
        case .paper: return paper
        case .sepia: return sepia
        case .night: return night
        }
    }

    static func readerText(_ theme: ReaderTheme) -> Color {
        switch theme {
        case .paper, .sepia: return Color(hex: "#1F2328")
        case .night: return Color(hex: "#E6E6E8")
        }
    }
}

// MARK: - 品牌标记

struct BrandMark: View {
    var size: CGFloat = 30
    var showsPanel: Bool = true
    @Environment(\.instrumentAccent) private var accent

    var body: some View {
        ZStack {
            if showsPanel {
                RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                    .fill(InstrumentColor.panelDeep)
                    .overlay(
                        RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                            .strokeBorder(accent.primary.opacity(0.45), lineWidth: 1)
                    )
            }
            Canvas { context, canvasSize in
                let width = canvasSize.width
                let height = canvasSize.height
                var path = Path()
                let mid = height * 0.52
                let points: [CGPoint] = [
                    CGPoint(x: width * 0.12, y: mid),
                    CGPoint(x: width * 0.28, y: mid),
                    CGPoint(x: width * 0.34, y: mid - height * 0.20),
                    CGPoint(x: width * 0.43, y: mid + height * 0.24),
                    CGPoint(x: width * 0.51, y: mid - height * 0.32),
                    CGPoint(x: width * 0.60, y: mid + height * 0.18),
                    CGPoint(x: width * 0.67, y: mid - height * 0.10),
                    CGPoint(x: width * 0.74, y: mid),
                    CGPoint(x: width * 0.88, y: mid)
                ]
                path.move(to: points[0])
                for point in points.dropFirst() {
                    path.addLine(to: point)
                }
                path = path.strokedPath(StrokeStyle(lineWidth: max(1.2, size * 0.055), lineCap: .round, lineJoin: .round))
                context.addFilter(.shadow(color: accent.primary.opacity(0.9), radius: size * 0.08))
                context.fill(path, with: .color(accent.primary))
                context.addFilter(.shadow(color: .clear, radius: 0))
                context.fill(
                    Path(ellipseIn: CGRect(x: width * 0.84, y: mid - size * 0.035, width: size * 0.07, height: size * 0.07)),
                    with: .color(accent.primary)
                )
            }
            .frame(width: size, height: size)
        }
        .frame(width: size, height: size)
    }
}

// MARK: - 旧版组件兼容

struct SectionLabel: View {
    var title: String
    var body: some View {
        Text(title)
            .font(InstrumentFont.label(8.5))
            .tracking(1.1)
            .foregroundStyle(InstrumentColor.textTertiary)
    }
}

struct ThinDivider: View {
    var body: some View {
        Rectangle()
            .fill(InstrumentColor.separator)
            .frame(height: 1)
    }
}

struct KeyCap: View {
    var text: String
    var body: some View {
        Text(text)
            .font(InstrumentFont.mono(9, weight: .medium))
            .foregroundStyle(InstrumentColor.textSecondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .fill(InstrumentColor.subtleFill)
                    .overlay(
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .strokeBorder(InstrumentColor.stroke, lineWidth: 1)
                    )
            )
    }
}

struct CardBackground: ViewModifier {
    var cornerRadius: CGFloat = 12
    var fill: Color = Color(nsColor: .controlBackgroundColor)

    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(InstrumentColor.stroke, lineWidth: 1)
            )
    }
}

extension View {
    func cardBackground(
        cornerRadius: CGFloat = 12,
        fill: Color = Color(nsColor: .controlBackgroundColor)
    ) -> some View {
        modifier(CardBackground(cornerRadius: cornerRadius, fill: fill))
    }
}

// MARK: - 窗口拖动区域

struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DragView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }

        override func mouseDown(with event: NSEvent) {
            if event.clickCount == 2 {
                window?.zoom(nil)
                return
            }
            window?.performDrag(with: event)
        }
    }
}

struct WindowConfigurator: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        ConfiguratorView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class ConfiguratorView: NSView {
        private var doubleClickMonitor: Any?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak self] in
                guard let window = self?.window else { return }
                window.isMovableByWindowBackground = true
                window.titlebarAppearsTransparent = true
                window.isReleasedWhenClosed = false
                WindowRegistry.shared.register(window)
                self?.installHeaderDoubleClickMonitor(for: window)
            }
        }

        deinit {
            if let doubleClickMonitor {
                NSEvent.removeMonitor(doubleClickMonitor)
            }
        }

        private func installHeaderDoubleClickMonitor(for window: NSWindow) {
            guard doubleClickMonitor == nil else { return }
            doubleClickMonitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { [weak self, weak window] event in
                guard let self,
                      let window,
                      event.window === window,
                      event.clickCount == 2,
                      let contentView = window.contentView else { return event }

                let point = contentView.convert(event.locationInWindow, from: nil)
                // SwiftUI 的 NSHostingView 可能是 flipped 坐标；两种坐标系都兼容。
                let inHeader: Bool = contentView.isFlipped
                    ? point.y <= 52
                    : point.y >= contentView.bounds.height - 52
                // 只处理顶部自定义标题栏区域；左侧 78pt 留给系统红绿灯。
                guard point.x >= 78, inHeader else { return event }

                // 搜索框、输入框、按钮等交互控件保留其原生双击行为。
                if self.isInteractiveControl(at: point, in: contentView)
                    || self.isKnownHeaderControlRegion(point, in: contentView) {
                    return event
                }

                DispatchQueue.main.async {
                    WindowZoomController.toggle(for: window)
                }
                return nil
            }
        }

        /// SwiftUI 控件不一定暴露成 NSButton/NSTextField，补充按头部布局排除搜索框和右侧操作区。
        private func isKnownHeaderControlRegion(_ point: NSPoint, in contentView: NSView) -> Bool {
            let width = contentView.bounds.width
            // 左侧标题/侧栏按钮区（红绿灯最左侧由系统处理）。
            if point.x < 190 { return true }
            // 中部搜索框：顶部栏中居中的横向区域。
            let searchWidth = min(430, max(300, width * 0.42))
            if abs(point.x - width / 2) < searchWidth / 2 + 10 { return true }
            // 右侧同步状态、刷新、添加与设置按钮区。
            if point.x > width - 230 { return true }
            return false
        }

        private func isInteractiveControl(at point: NSPoint, in contentView: NSView) -> Bool {
            var hit = contentView.hitTest(point)
            while let view = hit {
                let className = String(describing: type(of: view))
                if className.contains("TextField")
                    || className.contains("SearchField")
                    || className.contains("Button")
                    || className.contains("PopUp")
                    || className.contains("Slider")
                    || className.contains("Segmented") {
                    return true
                }
                if view === contentView { break }
                hit = view.superview
            }
            return false
        }
    }
}

/// 自定义标题栏的双击行为：放大到可见屏幕区域，但保留菜单栏、Dock 和一圈留白；
/// 与 macOS 原生标题栏双击 Zoom（非全屏）保持一致。
@MainActor
enum WindowZoomController {
    private static var previousFrames: [Int: NSRect] = [:]
    private static var lastToggleAt: Date = .distantPast

    static func toggleForKeyWindow() {
        guard let window = NSApp.keyWindow ?? NSApp.mainWindow else { return }
        toggle(for: window)
    }

    static func toggle(for window: NSWindow) {
        // 标题栏手势与 AppKit 双击事件可能同时触发，做一次去抖。
        guard Date().timeIntervalSince(lastToggleAt) > 0.35 else { return }
        lastToggleAt = Date()
        guard !window.styleMask.contains(.fullScreen) else { return }
        guard let screen = window.screen ?? NSScreen.main else { return }
        let target = zoomedFrame(for: screen.visibleFrame)
        let key = window.windowNumber

        if let previous = previousFrames[key], framesApproximatelyEqual(window.frame, target) {
            previousFrames.removeValue(forKey: key)
            window.setFrame(previous, display: true, animate: true)
        } else {
            previousFrames[key] = window.frame
            window.setFrame(target, display: true, animate: true)
        }
    }

    /// 双击后覆盖屏幕可见区域：保留菜单栏与 Dock，但不额外留白。
    static func zoomedFrame(for visibleFrame: NSRect) -> NSRect {
        visibleFrame
    }

    private static func framesApproximatelyEqual(_ lhs: NSRect, _ rhs: NSRect, tolerance: CGFloat = 2) -> Bool {
        abs(lhs.origin.x - rhs.origin.x) <= tolerance
            && abs(lhs.origin.y - rhs.origin.y) <= tolerance
            && abs(lhs.size.width - rhs.size.width) <= tolerance
            && abs(lhs.size.height - rhs.size.height) <= tolerance
    }
}

// MARK: - 旧版字体兼容

enum AppFont {
    static func articleTitle(_ size: CGFloat = 14.5) -> Font {
        InstrumentFont.ui(size, weight: .semibold)
    }

    static func readerTitle(_ size: CGFloat = 27) -> Font {
        InstrumentFont.display(size, weight: .bold)
    }

    static func monospacedDigits(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        InstrumentFont.mono(size, weight: weight)
    }
}
