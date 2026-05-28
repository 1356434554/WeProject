import SwiftUI

@main
struct ProjectSyncApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // 使用 Settings scene 作为占位，实际 UI 通过 FloatingPanel 显示
        Settings {
            EmptyView()
        }
    }
}
