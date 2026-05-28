import SwiftUI
import AppKit
import Combine

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var floatingPanel: FloatingPanel!
    private var windowManager: WindowManager!

    // 共享状态
    private var projectViewModel: ProjectViewModel!
    private var notificationManager: NotificationManager!
    private var serverSync: ServerSyncManager!
    private var apiServer: APIServer?
    private var reminderScheduler: ReminderScheduler!

    // Combine 订阅
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        projectViewModel = ProjectViewModel()
        notificationManager = NotificationManager()
        serverSync = ServerSyncManager()

        // 连接依赖
        serverSync.configure(projectVM: projectViewModel, notifications: notificationManager)
        projectViewModel.serverSync = serverSync
        projectViewModel.notificationManager = notificationManager

        setupStatusItem()
        setupFloatingPanel()
        setupObservers()
        startAPIServer()
        startReminderScheduler()

        // 启动后隐藏 Dock 图标（保留菜单栏图标和 Launchpad 显示）
        NSApp.setActivationPolicy(.accessory)

        // 自动连接服务器（如果有之前的项目）
        autoConnect()

        // 设置开机自启动
        setupAutoLaunch()
    }

    // MARK: - 开机自启动

    private func setupAutoLaunch() {
        // 首次启动提示用户设置开机自启
        if !UserDefaults.standard.bool(forKey: "autoLaunchHinted") {
            UserDefaults.standard.set(true, forKey: "autoLaunchHinted")
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
                self?.notificationManager.showToast(
                    message: "建议: 系统设置 → 通用 → 登录项 → 添加 ProjectSync 实现开机自启",
                    type: .info
                )
            }
        }
    }

    // MARK: - 自动连接

    private func autoConnect() {
        if let project = projectViewModel.currentProject {
            serverSync.connect(projectCode: project.code)
        }
    }

    // MARK: - Reminder Scheduler

    private func startReminderScheduler() {
        reminderScheduler = ReminderScheduler()
        reminderScheduler.configure(projectVM: projectViewModel, notifications: notificationManager)
        reminderScheduler.start()
    }

    // MARK: - API Server

    private func startAPIServer() {
        let router = APIRouter(projectVM: projectViewModel, notificationManager: notificationManager)

        apiServer = APIServer(port: 9801) { request in
            await router.handle(request)
        }

        Task {
            do {
                try await apiServer?.start()
            } catch {
                print("[AppDelegate] API Server 启动失败: \(error)")
            }
        }
    }

    // MARK: - 观察者

    private func setupObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )

        // 监听侧边栏展开/折叠
        projectViewModel.$isExpanded
            .removeDuplicates()
            .sink { [weak self] isExpanded in
                self?.handleExpandedChange(isExpanded)
            }
            .store(in: &cancellables)

        // 监听连接状态 → 更新菜单栏图标
        projectViewModel.$isConnected
            .removeDuplicates()
            .sink { [weak self] connected in
                self?.updateConnectionStatus(connected)
            }
            .store(in: &cancellables)

        // 监听未读数 → 更新菜单栏 badge
        notificationManager.$unreadCount
            .removeDuplicates()
            .sink { [weak self] count in
                self?.updateBadge(count)
            }
            .store(in: &cancellables)
    }

    // MARK: - Status Item (菜单栏图标)

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "square.stack.3d.up", accessibilityDescription: "ProjectSync")
            button.image?.size = NSSize(width: 18, height: 18)
        }

        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "显示/隐藏侧边栏", action: #selector(toggleSidebar), keyEquivalent: "p"))
        menu.items.last?.keyEquivalentModifierMask = [.option, .command]
        menu.addItem(NSMenuItem(title: "展开/折叠", action: #selector(toggleExpanded), keyEquivalent: "e"))
        menu.items.last?.keyEquivalentModifierMask = [.option, .command]
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "创建项目", action: #selector(createProject), keyEquivalent: "n"))
        menu.items.last?.keyEquivalentModifierMask = [.command]
        menu.addItem(NSMenuItem(title: "加入项目", action: #selector(joinProject), keyEquivalent: "j"))
        menu.items.last?.keyEquivalentModifierMask = [.command]
        menu.addItem(NSMenuItem.separator())
        menu.addItem(NSMenuItem(title: "退出", action: #selector(quitApp), keyEquivalent: "q"))

        statusItem.menu = menu
    }

    // MARK: - Floating Panel

    private func setupFloatingPanel() {
        windowManager = WindowManager()

        let sidebarView = SidebarView()
            .environmentObject(projectViewModel)
            .environmentObject(notificationManager)

        floatingPanel = FloatingPanel(contentView: sidebarView)
        windowManager.configurePanel(floatingPanel)
        floatingPanel.orderFront(nil)
    }

    // MARK: - 折叠/展开

    /// 从 Dock/Launchpad 再次点击时唤起窗口
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag || !floatingPanel.isVisible {
            floatingPanel.orderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        }
        return true
    }

    private func handleExpandedChange(_ isExpanded: Bool) {
        notificationManager.isSidebarExpanded = isExpanded
        windowManager.setExpanded(isExpanded, panel: floatingPanel)
    }

    // MARK: - Actions

    @objc private func toggleSidebar() {
        if floatingPanel.isVisible { floatingPanel.orderOut(nil) }
        else { floatingPanel.orderFront(nil) }
    }

    @objc private func toggleExpanded() { projectViewModel.isExpanded.toggle() }

    @objc private func createProject() {
        projectViewModel.showCreateProject = true
        if !floatingPanel.isVisible { floatingPanel.orderFront(nil) }
        if !projectViewModel.isExpanded { projectViewModel.isExpanded = true }
    }

    @objc private func joinProject() {
        projectViewModel.showJoinProject = true
        if !floatingPanel.isVisible { floatingPanel.orderFront(nil) }
        if !projectViewModel.isExpanded { projectViewModel.isExpanded = true }
    }

    @objc private func quitApp() { NSApplication.shared.terminate(nil) }

    @objc private func screenParametersChanged() { windowManager.repositionPanel(floatingPanel) }

    @objc private func systemDidWake() {
        // 唤醒后自动重连
        if let project = projectViewModel.currentProject {
            serverSync.connect(projectCode: project.code)
        }
    }

    // MARK: - 菜单栏图标

    private func updateConnectionStatus(_ connected: Bool) {
        if let button = statusItem.button {
            let name = connected ? "square.stack.3d.up.fill" : "square.stack.3d.up"
            button.image = NSImage(systemSymbolName: name, accessibilityDescription: "ProjectSync")
            button.image?.size = NSSize(width: 18, height: 18)
        }
    }

    private func updateBadge(_ count: Int) {
        if let button = statusItem.button {
            if count > 0 {
                button.image = createBadgedImage(count: count)
                button.image?.size = NSSize(width: 18, height: 18)
            } else {
                updateConnectionStatus(projectViewModel.isConnected)
            }
        }
    }

    private func createBadgedImage(count: Int) -> NSImage {
        let name = projectViewModel.isConnected ? "square.stack.3d.up.fill" : "square.stack.3d.up"
        let baseImage = NSImage(systemSymbolName: name, accessibilityDescription: "ProjectSync")!
        let size = NSSize(width: 22, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            baseImage.draw(in: NSRect(x: 0, y: 0, width: 18, height: 18))
            let badgeRect = NSRect(x: 14, y: 10, width: 8, height: 8)
            NSColor.red.setFill()
            NSBezierPath(ovalIn: badgeRect).fill()
            return true
        }
        image.isTemplate = false
        return image
    }
}
