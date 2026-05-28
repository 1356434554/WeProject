import AppKit
import SwiftUI

/// 自定义 NSHostingView 子类，支持首次点击即响应（不需要先激活窗口）
final class ClickThroughHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }
}

/// 自定义 NSPanel 子类，实现悬浮窗行为
/// - 不抢占焦点 (nonactivatingPanel)
/// - 常驻桌面所有空间
/// - 半透明毛玻璃背景
/// - 首次点击即响应，无需先激活窗口
final class FloatingPanel: NSPanel {

    init<Content: View>(contentView swiftUIContent: Content) {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        // 窗口行为配置
        isFloatingPanel = true
        level = .floating
        hidesOnDeactivate = false
        isMovableByWindowBackground = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .utilityWindow

        // 在所有桌面空间显示，支持全屏辅助
        collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .fullScreenAuxiliary,
            .ignoresCycle
        ]

        // 设置毛玻璃背景
        let visualEffect = NSVisualEffectView()
        visualEffect.material = .hudWindow
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = 12
        visualEffect.layer?.maskedCorners = [.layerMinXMinYCorner, .layerMinXMaxYCorner] // 左侧圆角

        // 使用自定义 HostingView，支持首次点击直接响应
        let hostingView = ClickThroughHostingView(rootView: swiftUIContent)
        hostingView.translatesAutoresizingMaskIntoConstraints = false

        visualEffect.addSubview(hostingView)
        NSLayoutConstraint.activate([
            hostingView.topAnchor.constraint(equalTo: visualEffect.topAnchor),
            hostingView.bottomAnchor.constraint(equalTo: visualEffect.bottomAnchor),
            hostingView.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor),
            hostingView.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor),
        ])

        self.contentView = visualEffect
    }

    // 允许接收键盘输入（点击时）
    override var canBecomeKey: Bool { true }

    // 不成为主窗口，避免抢占焦点
    override var canBecomeMain: Bool { false }

    // 点击外部不自动关闭
    override func resignKey() {
        super.resignKey()
    }
}
