import AppKit

/// 关闭最后一个窗口后，SwiftUI 默认不会在 Dock 点击时重新打开窗口。
/// 保留主窗口引用，在 applicationShouldHandleReopen 中恢复。
@MainActor
final class WindowRegistry {
    static let shared = WindowRegistry()
    private(set) var mainWindow: NSWindow?

    func register(_ window: NSWindow) {
        if mainWindow !== window {
            mainWindow = window
        }
    }

    @discardableResult
    func reopenMainWindow() -> Bool {
        guard let window = mainWindow else { return false }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        return true
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            sender.activate(ignoringOtherApps: true)
            Task { @MainActor in
                _ = WindowRegistry.shared.reopenMainWindow()
            }
        }
        return true
    }
}
