import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            InstrumentColor.background

            VStack(spacing: 0) {
                TopBarView()

                HStack(spacing: 0) {
                    if model.isSidebarVisible {
                        SidebarView()
                            .frame(width: 218)
                            .transition(.move(edge: .leading).combined(with: .opacity))
                        Rectangle()
                            .fill(InstrumentColor.stroke)
                            .frame(width: 1)
                            .ignoresSafeArea()
                    }

                    HSplitView {
                        ArticleListView()
                            .frame(minWidth: 320, idealWidth: 352, maxWidth: 500)
                        ReaderView()
                            .frame(minWidth: 520)
                    }
                    .background(InstrumentColor.background)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(WindowConfigurator().frame(width: 0, height: 0))
        .overlay(alignment: .bottom) {
            if let toast = model.toast {
                ToastView(toast: toast) {
                    model.toast = nil
                }
                .padding(.bottom, 22)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: model.toast)
        .animation(.easeInOut(duration: 0.22), value: model.isSidebarVisible)
        .environment(\.instrumentAccent, model.store.settings.instrumentAccent)
        .tint(model.store.settings.instrumentAccent.primary)
        .sheet(item: $model.sheet) { sheet in
            sheetView(for: sheet)
                .environmentObject(model)
                .environment(\.instrumentAccent, model.store.settings.instrumentAccent)
                .tint(model.store.settings.instrumentAccent.primary)
        }
        .onAppear {
            model.start()
        }
        .preferredColorScheme(preferredColorScheme)
        .frame(minWidth: 1120, minHeight: 700)
    }

    private var preferredColorScheme: ColorScheme? {
        switch model.store.settings.appearance {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    @ViewBuilder
    private func sheetView(for sheet: AppSheet) -> some View {
        switch sheet {
        case .addSource:
            SourceEditorView(mode: .add)
                .frame(minWidth: 620, minHeight: 620)
        case .editSource(let source):
            SourceEditorView(mode: .edit(source))
                .frame(minWidth: 620, minHeight: 620)
        case .manageSources:
            SourceManagerView()
                .frame(minWidth: 780, minHeight: 620)
        case .manageCategories:
            CategoryManagerView()
                .frame(minWidth: 560, minHeight: 540)
        case .diagnostics:
            DiagnosticsView()
                .frame(minWidth: 720, minHeight: 600)
        case .about:
            AboutView()
                .frame(minWidth: 520, minHeight: 480)
        }
    }
}
