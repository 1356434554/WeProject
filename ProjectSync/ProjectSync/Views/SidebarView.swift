import SwiftUI

/// 主侧边栏视图 - 包含 Tab 切换和内容区域
struct SidebarView: View {
    @EnvironmentObject var projectVM: ProjectViewModel
    @EnvironmentObject var notificationManager: NotificationManager

    @State private var selectedTab: SidebarTab = .timeline

    enum SidebarTab: String, CaseIterable {
        case timeline = "时间线"
        case requirements = "需求"
        case activity = "动态"

        var icon: String {
            switch self {
            case .timeline: return "calendar.badge.clock"
            case .requirements: return "list.bullet.rectangle"
            case .activity: return "bell.badge"
            }
        }
    }

    var body: some View {
        Group {
            if projectVM.isExpanded {
                expandedView
            } else {
                collapsedView
            }
        }
    }

    // MARK: - 展开态

    private var expandedView: some View {
        ZStack(alignment: .top) {
            VStack(spacing: 0) {
                // 头部：项目信息 + 折叠按钮
                headerView

                // Tab 栏
                tabBar

                // 内容区域
                contentArea
            }

            // Toast 通知层
            notificationOverlay
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .sheet(isPresented: $projectVM.showCreateProject) {
            CreateProjectView()
                .environmentObject(projectVM)
        }
        .sheet(isPresented: $projectVM.showJoinProject) {
            JoinProjectView()
                .environmentObject(projectVM)
        }
        .sheet(isPresented: $projectVM.showInvite) {
            InviteView()
                .environmentObject(projectVM)
        }
        .sheet(isPresented: $projectVM.showAgentGuide) {
            AgentGuideView()
                .environmentObject(projectVM)
        }
        .sheet(isPresented: $projectVM.showSettings) {
            SettingsView()
                .environmentObject(projectVM)
        }
        .sheet(isPresented: $projectVM.showNameSetup) {
            NameSetupView()
                .environmentObject(projectVM)
        }
    }

    // MARK: - 折叠态 (44pt 窄条)

    private var collapsedView: some View {
        VStack(spacing: 16) {
            // 展开按钮
            collapsedButton(icon: "chevron.left", tooltip: "展开侧边栏") {
                projectVM.isExpanded = true
            }
            .padding(.top, 12)

            Divider()
                .frame(width: 24)

            // Tab 图标 (点击后展开并切换到对应 tab)
            ForEach(SidebarTab.allCases, id: \.self) { tab in
                collapsedTabButton(tab: tab)
            }

            Spacer()

            // 连接状态指示
            Circle()
                .fill(projectVM.isConnected ? Color.green : Color.orange)
                .frame(width: 8, height: 8)
                .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // 折叠态的 tab 按钮（带红点）
    private func collapsedTabButton(tab: SidebarTab) -> some View {
        ZStack(alignment: .topTrailing) {
            Image(systemName: tab.icon)
                .font(.system(size: 16))
                .foregroundStyle(selectedTab == tab ? .primary : .secondary)
                .frame(width: 32, height: 32)
                .background(selectedTab == tab ? Color.accentColor.opacity(0.12) : Color.clear)
                .cornerRadius(6)
                .contentShape(Rectangle())
                .onTapGesture {
                    selectedTab = tab
                    projectVM.isExpanded = true
                    if tab == .activity {
                        notificationManager.markAllRead()
                    }
                }

            // 红点 badge (仅动态 tab 有未读时显示)
            if tab == .activity && notificationManager.unreadCount > 0 {
                ZStack {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 14, height: 14)
                    Text(notificationManager.unreadCount > 9 ? "9+" : "\(notificationManager.unreadCount)")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(.white)
                }
                .offset(x: 4, y: -4)
            }
        }
    }

    private func collapsedButton(icon: String, tooltip: String, action: @escaping () -> Void) -> some View {
        Image(systemName: icon)
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.secondary)
            .frame(width: 28, height: 28)
            .background(Color.primary.opacity(0.06))
            .cornerRadius(6)
            .contentShape(Rectangle())
            .onTapGesture { action() }
            .help(tooltip)
    }

    // MARK: - Header

    private var headerView: some View {
        HStack(spacing: 8) {
            if let project = projectVM.currentProject {
                // 单一下拉菜单：项目名 + 码
                Menu {
                    projectContextMenu
                } label: {
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(project.name)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.primary)
                                Text(project.code)
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Color.primary.opacity(0.06))
                                    .cornerRadius(3)
                            }
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(projectVM.isConnected ? Color.green : Color.orange)
                                    .frame(width: 6, height: 6)
                                Text(projectVM.isConnected ? "已连接 (\(projectVM.connectedPeers)人)" : "离线")
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            } else {
                Text("ProjectSync")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                Text("创建或加入项目开始协作")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            // 折叠按钮
            Image(systemName: "chevron.right")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(.tertiary)
                .frame(width: 24, height: 24)
                .background(Color.primary.opacity(0.06))
                .cornerRadius(4)
                .contentShape(Rectangle())
                .onTapGesture {
                    projectVM.isExpanded = false
                }
                .help("折叠侧边栏")

            // 关闭按钮
            Image(systemName: "xmark")
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(.tertiary)
                .frame(width: 24, height: 24)
                .background(Color.primary.opacity(0.06))
                .cornerRadius(4)
                .contentShape(Rectangle())
                .onTapGesture {
                    // 直接通过 NSApp 的 windows 找到 FloatingPanel 并隐藏
                    if let panel = NSApp.windows.first(where: { $0 is FloatingPanel }) {
                        panel.orderOut(nil)
                    }
                }
                .help("关闭窗口")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    // MARK: - 项目右键菜单

    @ViewBuilder
    private var projectContextMenu: some View {
        // 直接列出其他本地项目（一级菜单，不嵌套）
        let localProjects = PersistenceManager.shared.listProjects()
        let otherProjects = localProjects.filter { $0.id != projectVM.currentProject?.id }

        if !otherProjects.isEmpty {
            ForEach(otherProjects, id: \.id) { project in
                Button {
                    projectVM.switchToProject(project)
                } label: {
                    Label(project.name, systemImage: "folder")
                }
            }
            Divider()
        }

        Button {
            projectVM.showCreateProject = true
        } label: {
            Label("创建新项目", systemImage: "plus.rectangle")
        }

        Button {
            projectVM.showJoinProject = true
        } label: {
            Label("加入其他项目", systemImage: "person.badge.plus")
        }

        Button {
            projectVM.showInvite = true
        } label: {
            Label("邀请他人加入此项目", systemImage: "square.and.arrow.up")
        }

        Divider()

        Button {
            projectVM.showAgentGuide = true
        } label: {
            Label("Agent 服务", systemImage: "cpu")
        }

        Button {
            projectVM.showSettings = true
        } label: {
            Label("设置", systemImage: "gearshape")
        }

        Divider()

        Button(role: .destructive) {
            projectVM.leaveProject()
        } label: {
            Label("退出当前项目", systemImage: "arrow.left.circle")
        }
    }

    // MARK: - Tab Bar (使用 onTapGesture 替代 Button，解决点击不响应)

    private var tabBar: some View {
        HStack(spacing: 0) {
            ForEach(SidebarTab.allCases, id: \.self) { tab in
                ZStack(alignment: .topTrailing) {
                    VStack(spacing: 4) {
                        Image(systemName: tab.icon)
                            .font(.system(size: 14))
                        Text(tab.rawValue)
                            .font(.system(size: 10))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .foregroundStyle(selectedTab == tab ? .primary : .secondary)
                    .background(
                        selectedTab == tab
                            ? Color.accentColor.opacity(0.1)
                            : Color.clear
                    )
                    .cornerRadius(6)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        selectedTab = tab
                        if tab == .activity {
                            notificationManager.markAllRead()
                        }
                    }

                    // 动态 tab 红点
                    if tab == .activity && notificationManager.unreadCount > 0 {
                        Circle()
                            .fill(Color.red)
                            .frame(width: 8, height: 8)
                            .offset(x: -8, y: 4)
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    // MARK: - Content

    @ViewBuilder
    private var contentArea: some View {
        if projectVM.currentProject != nil {
            switch selectedTab {
            case .timeline:
                TimelineView()
                    .environmentObject(projectVM)
            case .requirements:
                RequirementListView()
                    .environmentObject(projectVM)
            case .activity:
                activityView
            }
        } else {
            emptyStateView
        }
    }

    // MARK: - Empty State

    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Spacer()

            Image(systemName: "person.3.sequence")
                .font(.system(size: 40))
                .foregroundStyle(.tertiary)

            Text("开始协作")
                .font(.system(size: 16, weight: .medium))

            VStack(spacing: 10) {
                Button("创建项目") {
                    projectVM.showCreateProject = true
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.regular)

                Button("加入项目") {
                    projectVM.showJoinProject = true
                }
                .buttonStyle(.bordered)
                .controlSize(.regular)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Activity View

    private var activityView: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                if notificationManager.activities.isEmpty {
                    Text("暂无动态")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                        .padding(.top, 40)
                } else {
                    ForEach(notificationManager.activities) { activity in
                        ActivityRowView(activity: activity)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
        }
    }

    // MARK: - Notification Overlay

    private var notificationOverlay: some View {
        VStack(spacing: 6) {
            ForEach(notificationManager.visibleToasts) { toast in
                NotificationToastView(toast: toast) {
                    notificationManager.dismiss(toast)
                }
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .padding(.top, 8)
        .padding(.horizontal, 8)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: notificationManager.visibleToasts.count)
    }
}

// MARK: - Activity Row

struct ActivityRowView: View {
    let activity: ActivityItem

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(activity.color)
                .frame(width: 8, height: 8)
                .padding(.top, 4)

            VStack(alignment: .leading, spacing: 2) {
                Text(activity.message)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Text(activity.timeAgo)
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
            }

            Spacer()
        }
        .padding(.vertical, 6)
        .padding(.horizontal, 8)
        .background(Color.primary.opacity(0.03))
        .cornerRadius(6)
    }
}
