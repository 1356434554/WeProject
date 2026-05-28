import SwiftUI
import AppKit

/// 通知管理器 - 管理 Toast 通知、活动记录、全屏弹窗提醒
@MainActor
final class NotificationManager: ObservableObject {

    // MARK: - Published

    /// 当前显示的 Toast (最多3条)
    @Published var visibleToasts: [ToastItem] = []

    /// 活动记录 (最多保留50条)
    @Published var activities: [ActivityItem] = []

    /// 未读动态数量 (折叠时累计，展开动态 tab 时清零)
    @Published var unreadCount: Int = 0

    /// 侧边栏是否展开 (用于判断是否发系统通知)
    var isSidebarExpanded: Bool = true

    // MARK: - 全屏弹窗

    private var alertWindow: NSWindow?

    // MARK: - Init

    init() {}

    // MARK: - Toast 方法

    /// 显示一条 Toast 通知
    func showToast(message: String, type: ToastType = .info) {
        let toast = ToastItem(message: message, type: type)

        if visibleToasts.count >= Constants.UI.maxToastCount {
            visibleToasts.removeFirst()
        }
        visibleToasts.append(toast)

        // 记录到活动
        let activity = ActivityItem(message: message, type: type, timestamp: Date())
        activities.insert(activity, at: 0)
        if activities.count > 50 { activities.removeLast() }

        // 未读计数 +1（折叠时或非活跃时）
        if !isSidebarExpanded || !NSApplication.shared.isActive {
            unreadCount += 1
        }

        // 自动消失
        Task {
            try? await Task.sleep(for: .seconds(Constants.UI.toastDismissDelay))
            dismiss(toast)
        }
    }

    /// 手动关闭 Toast
    func dismiss(_ toast: ToastItem) {
        visibleToasts.removeAll { $0.id == toast.id }
    }

    /// 标记所有已读
    func markAllRead() {
        unreadCount = 0
    }

    /// 任务分配提醒 — 弹出全屏窗口，必须点击"我知道了"才能关闭
    func sendAssignmentPush(title: String, body: String) {
        // Toast
        let toast = ToastItem(message: body, type: .warning)
        if visibleToasts.count >= Constants.UI.maxToastCount {
            visibleToasts.removeFirst()
        }
        visibleToasts.append(toast)

        // 活动记录
        let activity = ActivityItem(message: "\(title): \(body)", type: .warning, timestamp: Date())
        activities.insert(activity, at: 0)
        if activities.count > 50 { activities.removeLast() }

        // 未读 +1
        unreadCount += 1

        // 播放提示音
        NSSound(named: .init("Ping"))?.play()

        // 弹出全屏提醒窗口
        showFullScreenAlert(title: title, body: body)

        // Toast 自动消失
        Task {
            try? await Task.sleep(for: .seconds(Constants.UI.toastDismissDelay))
            dismiss(toast)
        }
    }

    // MARK: - 全屏弹窗提醒

    /// 弹出几乎占满全屏的提醒窗口，大字显示内容，必须点"我知道了"关闭
    func showFullScreenAlert(title: String, body: String) {
        // 如果已有弹窗，先关闭
        alertWindow?.orderOut(nil)
        alertWindow = nil

        guard let screen = NSScreen.main else { return }

        // 窗口尺寸：屏幕 90%
        let screenFrame = screen.frame
        let windowWidth = screenFrame.width * 0.9
        let windowHeight = screenFrame.height * 0.9
        let windowX = screenFrame.origin.x + (screenFrame.width - windowWidth) / 2
        let windowY = screenFrame.origin.y + (screenFrame.height - windowHeight) / 2

        let windowFrame = NSRect(x: windowX, y: windowY, width: windowWidth, height: windowHeight)

        // 创建窗口
        let window = NSWindow(
            contentRect: windowFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.level = .screenSaver
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = true
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        window.isReleasedWhenClosed = false  // 关键：防止释放后导致 app 退出

        // SwiftUI 内容
        let alertView = FullScreenAlertView(alertTitle: title, alertMessage: body) { [weak self] in
            self?.dismissAlert()
        }

        window.contentView = NSHostingView(rootView: alertView)
        window.makeKeyAndOrderFront(nil)

        // 激活 app 让窗口可见
        NSApplication.shared.activate(ignoringOtherApps: true)

        self.alertWindow = window
    }

    /// 关闭弹窗（不退出 app）
    private func dismissAlert() {
        alertWindow?.orderOut(nil)
        alertWindow?.contentView = nil  // 释放 SwiftUI 视图
        alertWindow = nil
    }
}

// MARK: - 全屏提醒视图

struct FullScreenAlertView: View {
    let alertTitle: String
    let alertMessage: String
    let onDismiss: () -> Void

    @State private var appeared = false

    var body: some View {
        ZStack {
            // 半透明黑色背景
            Color.black.opacity(0.85)

            // 内容
            VStack(spacing: 40) {
                Spacer()

                // 图标
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 60))
                    .foregroundStyle(.orange)
                    .scaleEffect(appeared ? 1.0 : 0.5)
                    .animation(.spring(response: 0.5, dampingFraction: 0.6), value: appeared)

                // 标题
                Text(alertTitle)
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)

                // 内容大字
                Text(alertMessage)
                    .font(.system(size: 48, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 60)
                    .lineSpacing(12)

                Spacer()

                // "我知道了" 按钮
                Button {
                    onDismiss()
                } label: {
                    Text("我知道了")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 60)
                        .padding(.vertical, 18)
                        .background(Color.orange)
                        .cornerRadius(16)
                }
                .buttonStyle(.plain)
                .padding(.bottom, 60)
            }
            .opacity(appeared ? 1.0 : 0.0)
            .offset(y: appeared ? 0 : 30)
            .animation(.easeOut(duration: 0.4), value: appeared)
        }
        .ignoresSafeArea()
        .onAppear {
            appeared = true
        }
    }
}

// MARK: - 数据类型

struct ToastItem: Identifiable {
    let id = UUID()
    let message: String
    let type: ToastType
    let timestamp = Date()
}

enum ToastType {
    case info
    case success
    case warning
    case error

    var color: Color {
        switch self {
        case .info: return .blue
        case .success: return .green
        case .warning: return .orange
        case .error: return .red
        }
    }

    var icon: String {
        switch self {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.circle.fill"
        }
    }
}

struct ActivityItem: Identifiable {
    let id = UUID()
    let message: String
    let type: ToastType
    let timestamp: Date

    var color: Color { type.color }

    var timeAgo: String {
        let interval = Date().timeIntervalSince(timestamp)
        if interval < 60 { return "刚刚" }
        if interval < 3600 { return "\(Int(interval / 60))分钟前" }
        if interval < 86400 { return "\(Int(interval / 3600))小时前" }
        return "\(Int(interval / 86400))天前"
    }
}
