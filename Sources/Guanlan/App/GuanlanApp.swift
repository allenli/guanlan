import SwiftUI

struct GuanlanApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup("观澜") {
            RootView()
                .environmentObject(model)
        }
        .defaultSize(width: 1500, height: 940)
        .windowStyle(.hiddenTitleBar)
        .commands {
            GuanlanCommands(model: model)
        }

        Settings {
            SettingsView()
                .environmentObject(model)
        }
    }
}
