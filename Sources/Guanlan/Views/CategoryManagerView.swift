import SwiftUI

struct CategoryManagerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss

    @State private var newName = ""
    @State private var newSymbol = "folder"
    @State private var newColor = "#0A84FF"
    @State private var pendingDeletion: NewsCategory?

    private let symbolOptions = [
        "folder", "cpu", "chart.line.uptrend.xyaxis", "globe.asia.australia",
        "books.vertical", "newspaper", "building.columns", "briefcase",
        "leaf", "heart.text.square", "graduationcap", "film",
        "sportscourt", "microscope", "paintpalette", "bubble.left.and.text.bubble.right",
        "lightbulb", "map"
    ]
    private let colorOptions = [
        "#0A84FF", "#30D158", "#FF9F0A", "#BF5AF2", "#FF453A",
        "#0EA5E9", "#F59E0B", "#636466", "#16A34A", "#E11D48"
    ]

    var body: some View {
        VStack(spacing: 0) {
            header
            ThinDivider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    newCategoryCard
                    VStack(alignment: .leading, spacing: 7) {
                        Text("已有分类")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.leading, 2)
                        if model.store.orderedCategories.isEmpty {
                            Text("还没有分类。新闻源可以保持未分类，也可以随时归类。")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 10)
                        } else {
                            ForEach(model.store.orderedCategories) { category in
                                categoryRow(category)
                            }
                        }
                    }
                }
                .padding(16)
            }
            ThinDivider()
            footer
        }
        .background(InstrumentColor.background)
        .confirmationDialog(
            "删除分类「\(pendingDeletion?.name ?? "")」？",
            isPresented: Binding(
                get: { pendingDeletion != nil },
                set: { if !$0 { pendingDeletion = nil } }
            ),
            presenting: pendingDeletion
        ) { category in
            Button("删除分类", role: .destructive) {
                model.deleteCategory(category)
                pendingDeletion = nil
            }
            Button("取消", role: .cancel) { pendingDeletion = nil }
        } message: { _ in
            Text("分类下的新闻源会保留，并移动到「未分类」。")
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("分类管理")
                    .font(.system(size: 16, weight: .semibold))
                Text("\(model.store.categories.count) 个分类 · 分类只影响浏览与筛选，不会影响订阅")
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
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 13)
        .background(InstrumentColor.panelDeep)
    }

    private var newCategoryCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("新建分类")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                Menu {
                    ForEach(symbolOptions, id: \.self) { symbol in
                        Button {
                            newSymbol = symbol
                        } label: {
                            Label(symbol, systemImage: symbol)
                        }
                    }
                } label: {
                    Image(systemName: newSymbol)
                        .font(.system(size: 13))
                        .foregroundStyle(Color(hex: newColor))
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color(hex: newColor).opacity(0.12))
                        )
                }
                .menuStyle(.borderlessButton)
                .frame(width: 30)

                TextField("分类名称，例如：深度 / 商业 / 观点", text: $newName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { addCategory() }

                colorMenu(selected: $newColor)

                Button {
                    addCategory()
                } label: {
                    Label("添加", systemImage: "plus")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .buttonStyle(.borderedProminent)
                .tint(Palette.accent)
                .controlSize(.small)
                .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .cardBackground()
    }

    private func categoryRow(_ category: NewsCategory) -> some View {
        HStack(spacing: 9) {
            Menu {
                ForEach(colorOptions, id: \.self) { hex in
                    Button {
                        var updated = category
                        updated.accentHex = hex
                        model.updateCategory(updated)
                    } label: {
                        HStack {
                            Circle().fill(Color(hex: hex)).frame(width: 9, height: 9)
                            Text(hex)
                        }
                    }
                }
            } label: {
                Image(systemName: category.symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color(hex: category.accentHex))
                    .frame(width: 26, height: 26)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(hex: category.accentHex).opacity(0.12))
                    )
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 30)

            TextField("分类名称", text: nameBinding(category))
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))

            Spacer()

            Text("\(model.store.sources(in: category.id).count) 个源")
                .font(.system(size: 10))
                .foregroundStyle(.tertiary)

            Menu {
                ForEach(symbolOptions, id: \.self) { symbol in
                    Button {
                        var updated = category
                        updated.symbol = symbol
                        model.updateCategory(updated)
                    } label: {
                        Label(symbol, systemImage: symbol)
                    }
                }
            } label: {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .frame(width: 24)

            IconActionButton(symbol: "trash", help: "删除分类") {
                pendingDeletion = category
            }
        }
        .padding(9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }

    private func colorMenu(selected: Binding<String>) -> some View {
        Menu {
            ForEach(colorOptions, id: \.self) { hex in
                Button {
                    selected.wrappedValue = hex
                } label: {
                    HStack {
                        Circle().fill(Color(hex: hex)).frame(width: 9, height: 9)
                        Text(hex)
                    }
                }
            }
        } label: {
            Circle()
                .fill(Color(hex: selected.wrappedValue))
                .frame(width: 16, height: 16)
                .overlay(Circle().strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
                .frame(width: 26, height: 26)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 30)
    }

    private func nameBinding(_ category: NewsCategory) -> Binding<String> {
        Binding(
            get: { model.store.category(id: category.id)?.name ?? category.name },
            set: { newValue in
                var updated = model.store.category(id: category.id) ?? category
                updated.name = newValue
                model.updateCategory(updated)
            }
        )
    }

    private func addCategory() {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        model.addCategory(name: trimmed, symbol: newSymbol, accentHex: newColor)
        newName = ""
    }

    private var footer: some View {
        HStack {
            Text("提示：分类变色和图标会显示在侧栏与文章列表中。")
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
