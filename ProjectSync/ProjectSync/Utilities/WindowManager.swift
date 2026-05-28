import AppKit

/// 管理悬浮窗口的位置、尺寸、折叠/展开状态
final class WindowManager {

    // MARK: - 常量

    static let expandedWidth: CGFloat = 320
    static let collapsedWidth: CGFloat = 44
    static let edgePadding: CGFloat = 0  // 贴边

    // MARK: - 状态

    private(set) var isExpanded: Bool = true

    init() {
        self.isExpanded = UserDefaults.standard.object(forKey: "sidebarExpanded") as? Bool ?? true
    }

    // MARK: - 配置

    /// 初始化面板的位置和尺寸
    func configurePanel(_ panel: FloatingPanel) {
        repositionPanel(panel)
    }

    /// 重新定位面板到屏幕右侧（保持当前展开/折叠状态）
    func repositionPanel(_ panel: FloatingPanel) {
        guard let screen = NSScreen.main else { return }

        let visibleFrame = screen.visibleFrame
        let width = isExpanded ? Self.expandedWidth : Self.collapsedWidth
        let height = visibleFrame.height - 40  // 上下留些边距

        let frame = NSRect(
            x: visibleFrame.maxX - width - Self.edgePadding,
            y: visibleFrame.minY + 20,
            width: width,
            height: height
        )

        panel.setFrame(frame, display: true, animate: false)
    }

    // MARK: - 折叠/展开

    /// 设置展开/折叠状态（带动画）
    func setExpanded(_ expanded: Bool, panel: FloatingPanel) {
        guard expanded != isExpanded else { return }
        isExpanded = expanded
        UserDefaults.standard.set(expanded, forKey: "sidebarExpanded")

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.25
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

            guard let screen = NSScreen.main else { return }
            let visibleFrame = screen.visibleFrame
            let width = expanded ? Self.expandedWidth : Self.collapsedWidth
            let height = visibleFrame.height - 40

            let frame = NSRect(
                x: visibleFrame.maxX - width - Self.edgePadding,
                y: visibleFrame.minY + 20,
                width: width,
                height: height
            )

            panel.animator().setFrame(frame, display: true)
        }
    }

    /// 切换侧边栏折叠状态
    func toggleExpanded(_ panel: FloatingPanel) {
        setExpanded(!isExpanded, panel: panel)
    }
}
