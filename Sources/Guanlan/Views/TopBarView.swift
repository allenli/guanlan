import SwiftUI

/// 全局顶部栏：品牌、搜索、同步状态与全局操作。
/// 只有这一层常驻 chrome，其余空间全部留给新闻阅读。
struct TopBarView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.instrumentAccent) private var accent

    var body: some View {
        HStack(spacing: 10) {
            IconActionButton(
                symbol: "sidebar.left",
                help: model.isSidebarVisible ? "隐藏侧栏（⌥⌘S）" : "显示侧栏（⌥⌘S）",
                active: model.isSidebarVisible,
                size: 26
            ) {
                model.isSidebarVisible.toggle()
            }

            HStack(spacing: 7) {
                BrandMark(size: 23, showsPanel: false)
                Text("观澜")
                    .font(InstrumentFont.display(15, weight: .semibold))
                    .foregroundStyle(InstrumentColor.textPrimary)
            }
            .contentShape(Rectangle())
            .onTapGesture(count: 2) {
                WindowZoomController.toggleForKeyWindow()
            }
            .help("双击标题栏放大 / 还原窗口")

            Spacer(minLength: 10)

            SearchField(text: $model.searchText, focusTicket: model.searchFocusTicket)
                .frame(maxWidth: 430)
                .layoutPriority(1)

            Spacer(minLength: 10)

            syncStatusButton

            IconActionButton(symbol: "arrow.triangle.2.circlepath", help: "刷新（⌘R）", size: 26) {
                model.refreshAll()
            }
            .disabled(model.isRefreshing)

            IconActionButton(symbol: "plus", help: "添加订阅源（⇧⌘N）", size: 26) {
                model.sheet = .addSource
            }

            SettingsLink {
                Image(systemName: "gearshape")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(InstrumentColor.textSecondary)
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(InstrumentColor.subtleFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(InstrumentColor.stroke, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .help("设置（⌘,）")
        }
        .background(
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    WindowZoomController.toggleForKeyWindow()
                }
        )
        .padding(.leading, 78)
        .padding(.trailing, 14)
        .frame(height: 52)
        .background(InstrumentColor.panelDeep)
        .overlay(alignment: .bottom) {
            Rectangle().fill(InstrumentColor.stroke).frame(height: 1)
        }
    }

    private var syncStatusButton: some View {
        Button {
            model.sheet = .diagnostics
        } label: {
            HStack(spacing: 6) {
                LiveDot(
                    color: model.isRefreshing ? accent.primary : (model.failedSourceCount > 0 ? InstrumentColor.amber : InstrumentColor.green),
                    size: 4.5,
                    pulsing: model.isRefreshing
                )
                Text(syncText)
                    .font(InstrumentFont.ui(9.5, weight: .medium))
                    .foregroundStyle(model.isRefreshing ? accent.primary : InstrumentColor.textSecondary)
                    .lineLimit(1)
                if model.failedSourceCount > 0 {
                    Text("· \(model.failedSourceCount) 不可用")
                        .font(InstrumentFont.ui(9))
                        .foregroundStyle(InstrumentColor.amber)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(InstrumentColor.subtleFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(InstrumentColor.stroke, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .help(model.failedSourceCount > 0 ? "\(model.failedSourceCount) 个源不可达，点击查看诊断" : "点击查看新闻源诊断")
    }

    private var syncText: String {
        if model.isRefreshing {
            return "同步中 \(model.refreshStatus.completed)/\(model.refreshStatus.total)"
        }
        return "\(model.onlineSourceCount)/\(model.enabledSourceCount) 源在线"
    }
}
