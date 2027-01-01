import SwiftUI

struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    private var version: String {
        let bundleVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        return bundleVersion ?? "1.0.0"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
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
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)

            ScrollView {
                VStack(spacing: 16) {
                    BrandMark(size: 72)
                    VStack(spacing: 4) {
                        Text("观澜")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                        Text("GUANLAN · 本地新闻聚合阅读器")
                            .font(.system(size: 10, weight: .medium))
                            .tracking(1.1)
                            .foregroundStyle(.tertiary)
                        Text("版本 \(version)")
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                    }

                    Text("在信息洪流中，安静地读几篇好文章。\n观澜完全运行在你的 Mac 本地，不收集任何阅读数据。")
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)

                    VStack(alignment: .leading, spacing: 9) {
                        featureRow("dot.radiowaves.left.and.right", "多源聚合", "内置 cnBeta、财新、联合早报、华尔街日报、FT中文网、维基百科等权威来源；支持自动发现与手工添加任意 RSS / Atom 源。")
                        featureRow("checkmark.shield", "可用性检测", "自动标记在线、缓慢、受限与无法连接，并提供网络与线路诊断。")
                        featureRow("text.alignleft", "沉浸阅读", "正文智能提取、纸白 / 护眼 / 夜间主题、字号行距调整、收藏与已读标记。")
                        featureRow("lock.open", "尊重版权", "只读取公开 RSS 与公开网页内容，不绕过付费墙，不内置任何访问限制规避服务。")
                        featureRow("waveform.path.ecg", "克制的阅读界面", "单层顶栏、安静侧栏、聚焦阅读卡片；支持荧光绿 / 琥珀 / 冰蓝三套强调色，界面保持低装饰密度。")
                        featureRow("internaldrive", "本地优先", "新闻源、分类、文章与阅读状态全部保存在本机 Application Support 目录。")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.primary.opacity(0.035))
                    )

                    VStack(spacing: 4) {
                        Text("作者  Allen")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Link("@allenli · GitHub", destination: URL(string: "https://github.com/allenli")!)
                            .font(.system(size: 10.5))
                        Text("代码以 Apache-2.0 开源 · 内容版权归原媒体及作者所有")
                        Text("数据抓取遵循各站点公开 RSS / 网页的访问规则")
                    }
                    .font(.system(size: 9.8))
                    .foregroundStyle(.tertiary)
                    .multilineTextAlignment(.center)
                    .padding(.bottom, 10)
                }
                .padding(24)
                .frame(maxWidth: .infinity)
            }
        }
        .background(InstrumentColor.background)
    }

    private func featureRow(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Palette.accent)
                .frame(width: 17)
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11.8, weight: .semibold))
                Text(detail)
                    .font(.system(size: 10.6))
                    .foregroundStyle(.secondary)
                    .lineSpacing(2)
            }
        }
    }
}
