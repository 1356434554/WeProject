import SwiftUI
import Combine

/// 项目视图模型 - 通过服务器同步，所有设备随时在线
@MainActor
final class ProjectViewModel: ObservableObject {

    // MARK: - Published 状态

    @Published var currentProject: Project?
    @Published var isExpanded: Bool = true
    @Published var isConnected: Bool = false
    @Published var connectedPeers: Int = 0

    /// 项目成员列表（所有曾加入的人）
    @Published var teamMembers: [String] = [] {
        didSet {
            // 持久化成员列表
            if let code = currentProject?.code {
                UserDefaults.standard.set(teamMembers, forKey: "teamMembers_\(code)")
            }
        }
    }

    /// Sheet 控制
    @Published var showCreateProject: Bool = false
    @Published var showJoinProject: Bool = false
    @Published var showInvite: Bool = false
    @Published var showAgentGuide: Bool = false
    @Published var showSettings: Bool = false
    @Published var showNameSetup: Bool = false

    /// 筛选
    @Published var statusFilter: RequirementStatus? = nil
    @Published var assigneeFilter: String? = nil
    @Published var priorityFilter: Priority? = nil

    // MARK: - 依赖

    var serverSync: ServerSyncManager?
    weak var notificationManager: NotificationManager?

    // MARK: - 计算属性

    var milestones: [Milestone] {
        currentProject?.milestones.sorted(by: { $0.sortOrder < $1.sortOrder }) ?? []
    }

    var filteredRequirements: [Requirement] {
        guard let project = currentProject else { return [] }
        var results = project.requirements

        if let status = statusFilter {
            results = results.filter { $0.status == status }
        }
        if let assignee = assigneeFilter {
            results = results.filter { $0.assignees.contains(assignee) }
        }
        if let priority = priorityFilter {
            results = results.filter { $0.priority == priority }
        }

        return results.sorted { $0.priority.rawValue < $1.priority.rawValue }
    }

    var requirementsByStatus: [(status: RequirementStatus, items: [Requirement])] {
        let grouped = Dictionary(grouping: filteredRequirements, by: { $0.status })
        return RequirementStatus.allCases.compactMap { status in
            guard let items = grouped[status], !items.isEmpty else { return nil }
            return (status: status, items: items)
        }
    }

    var allAssignees: [String] {
        // 合并：团队在线成员 + 需求中已有的负责人 + 自己
        var all = Set(teamMembers)
        let fromRequirements = currentProject?.requirements.flatMap(\.assignees) ?? []
        all.formUnion(fromRequirements)
        if let myName = UserDefaults.standard.string(forKey: "userDisplayName"), !myName.isEmpty {
            all.insert(myName)
        }
        return Array(all).sorted()
    }

    var overallProgress: Double {
        guard let project = currentProject, !project.requirements.isEmpty else { return 0 }
        let completed = project.requirements.filter { $0.status == .completed }.count
        return Double(completed) / Double(project.requirements.count)
    }

    // MARK: - 项目操作

    /// 创建新项目
    func createProject(name: String) {
        let code = CodeGenerator.generate()
        let project = Project(
            id: UUID(),
            name: name,
            code: code,
            milestones: [],
            requirements: [],
            createdAt: Date(),
            version: 1
        )
        currentProject = project
        PersistenceManager.shared.save(project)
        showCreateProject = false

        // 在服务器上创建 + 连接 WebSocket
        Task {
            await serverSync?.createProjectOnServer(name: name, code: code)
            serverSync?.connect(projectCode: code)
        }
    }

    /// 搜索服务器上的项目
    func searchForProject(code: String, completion: @escaping (Bool, String) -> Void) {
        Task {
            let result = await serverSync?.searchProject(code: code) ?? (found: false, name: "")
            completion(result.0, result.1)
        }
    }

    /// 加入已有项目
    func joinProject(code: String, displayName: String = "") {
        showJoinProject = false
        if !displayName.isEmpty {
            UserDefaults.standard.set(displayName, forKey: "userDisplayName")
        }
        // 从服务器拉取项目数据并连接 WebSocket
        Task {
            await serverSync?.fetchProject(code: code)
            serverSync?.connect(projectCode: code)
        }
    }

    /// 退出当前项目
    func leaveProject() {
        serverSync?.disconnect()
        isConnected = false
        connectedPeers = 0
        currentProject = nil
        UserDefaults.standard.removeObject(forKey: "lastProjectCode")
    }

    /// 切换到另一个本地项目
    func switchToProject(_ project: Project) {
        serverSync?.disconnect()
        isConnected = false
        connectedPeers = 0
        currentProject = project
        PersistenceManager.shared.save(project)
        // 重新连接到该项目
        serverSync?.connect(projectCode: project.code)
    }

    // MARK: - 里程碑操作

    func addMilestone(title: String, targetDate: Date, reminderDays: [Int] = [3, 2, 1], reminderTime: String = "16:00") {
        guard var project = currentProject else { return }
        let milestone = Milestone(
            id: UUID(),
            title: title,
            targetDate: targetDate,
            status: .upcoming,
            sortOrder: project.milestones.count,
            lastModified: LamportTimestamp.now(),
            reminderDays: reminderDays,
            reminderTime: reminderTime
        )
        project.milestones.append(milestone)
        currentProject = project
        save()
        // 通知服务器
        pushToServer()
    }

    func updateMilestoneStatus(_ id: UUID, status: MilestoneStatus) {
        guard var project = currentProject,
              let index = project.milestones.firstIndex(where: { $0.id == id }) else { return }
        project.milestones[index].status = status
        project.milestones[index].lastModified = LamportTimestamp.now()
        currentProject = project
        save()
        pushToServer()
    }

    func updateMilestoneDate(_ id: UUID, date: Date) {
        guard var project = currentProject,
              let index = project.milestones.firstIndex(where: { $0.id == id }) else { return }
        project.milestones[index].targetDate = date
        project.milestones[index].lastModified = LamportTimestamp.now()
        currentProject = project
        save()
        pushToServer()
    }

    func updateMilestoneTitle(_ id: UUID, title: String) {
        guard var project = currentProject,
              let index = project.milestones.firstIndex(where: { $0.id == id }) else { return }
        project.milestones[index].title = title
        project.milestones[index].lastModified = LamportTimestamp.now()
        currentProject = project
        save()
        pushToServer()
    }

    func updateMilestoneReminder(_ id: UUID, reminderDays: [Int], reminderTime: String?) {
        guard var project = currentProject,
              let index = project.milestones.firstIndex(where: { $0.id == id }) else { return }
        project.milestones[index].reminderDays = reminderDays
        if let time = reminderTime {
            project.milestones[index].reminderTime = time
        }
        project.milestones[index].lastModified = LamportTimestamp.now()
        currentProject = project
        save()
    }

    // MARK: - 需求操作

    func addRequirement(title: String, description: String = "", assignees: [String] = [], priority: Priority = .p2, milestoneId: UUID? = nil) {
        guard var project = currentProject else { return }
        let now = LamportTimestamp.now()
        let myName = UserDefaults.standard.string(forKey: "userDisplayName") ?? ""
        let requirement = Requirement(
            id: UUID(),
            title: title,
            description: description,
            assignees: assignees,
            createdBy: myName,
            status: .todo,
            priority: priority,
            milestoneId: milestoneId,
            fieldTimestamps: [
                "title": now, "description": now, "assignees": now, "status": now, "priority": now,
            ],
            createdAt: Date()
        )
        project.requirements.append(requirement)
        currentProject = project
        save()
        pushToServer()

        // 本地：如果负责人列表包含自己，弹强提醒
        let projectName = currentProject?.name ?? ""
        if assignees.contains(myName) && !myName.isEmpty {
            notificationManager?.sendAssignmentPush(
                title: "【\(projectName)】你有新的需求",
                body: "「\(title)」已分配给你"
            )
        }
    }

    func updateRequirementStatus(_ id: UUID, status: RequirementStatus) {
        guard var project = currentProject,
              let index = project.requirements.firstIndex(where: { $0.id == id }) else { return }
        let requirement = project.requirements[index]
        project.requirements[index].status = status
        project.requirements[index].fieldTimestamps["status"] = LamportTimestamp.now()
        currentProject = project
        save()
        pushToServer()

        if status == .completed {
            let myName = UserDefaults.standard.string(forKey: "userDisplayName") ?? ""
            if !requirement.createdBy.isEmpty && requirement.createdBy == myName {
                let projectName = currentProject?.name ?? ""
                notificationManager?.sendAssignmentPush(
                    title: "【\(projectName)】需求已完成 ✅",
                    body: "「\(requirement.title)」已由 \(requirement.assignees.joined(separator: "、")) 完成"
                )
            }
        }
    }

    func updateRequirementAssignee(_ id: UUID, assignee: String) {
        guard var project = currentProject,
              let index = project.requirements.firstIndex(where: { $0.id == id }) else { return }
        let title = project.requirements[index].title
        project.requirements[index].assignees = [assignee]
        project.requirements[index].fieldTimestamps["assignees"] = LamportTimestamp.now()
        currentProject = project
        save()
        pushToServer()

        let myName = UserDefaults.standard.string(forKey: "userDisplayName") ?? ""
        if !assignee.isEmpty && assignee == myName {
            let projectName = currentProject?.name ?? ""
            notificationManager?.sendAssignmentPush(
                title: "【\(projectName)】需求已分配给你",
                body: "「\(title)」现在由你负责"
            )
        }
    }

    func updateRequirementAssignees(_ id: UUID, assignees: [String]) {
        guard var project = currentProject,
              let index = project.requirements.firstIndex(where: { $0.id == id }) else { return }
        let title = project.requirements[index].title
        project.requirements[index].assignees = assignees
        project.requirements[index].fieldTimestamps["assignees"] = LamportTimestamp.now()
        currentProject = project
        save()
        pushToServer()

        let myName = UserDefaults.standard.string(forKey: "userDisplayName") ?? ""
        if !myName.isEmpty && assignees.contains(myName) {
            let projectName = currentProject?.name ?? ""
            notificationManager?.sendAssignmentPush(
                title: "【\(projectName)】需求已分配给你",
                body: "「\(title)」现在由你负责"
            )
        }
    }

    func updateRequirementTitle(_ id: UUID, title: String) {
        guard var project = currentProject,
              let index = project.requirements.firstIndex(where: { $0.id == id }) else { return }
        project.requirements[index].title = title
        project.requirements[index].fieldTimestamps["title"] = LamportTimestamp.now()
        currentProject = project
        save()
        pushToServer()
    }

    func updateRequirementDescription(_ id: UUID, description: String) {
        guard var project = currentProject,
              let index = project.requirements.firstIndex(where: { $0.id == id }) else { return }
        project.requirements[index].description = description
        project.requirements[index].fieldTimestamps["description"] = LamportTimestamp.now()
        currentProject = project
        save()
        pushToServer()
    }

    func deleteRequirement(_ id: UUID) {
        guard var project = currentProject else { return }
        project.requirements.removeAll { $0.id == id }
        currentProject = project
        save()
        pushToServer()
    }

    // MARK: - 服务器同步

    /// 将当前项目数据推送到服务器
    private func pushToServer() {
        guard let project = currentProject else { return }
        guard serverSync?.isConnected == true else { return }  // 离线时不推送，等重连后 fullSync

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(project),
              let json = String(data: data, encoding: .utf8) else { return }

        let msg = "{\"type\":\"dataUpdate\",\"project\":\(json)}"
        Task {
            try? await serverSync?.send(msg)
        }
    }

    // MARK: - 持久化

    private func save() {
        guard let project = currentProject else { return }
        PersistenceManager.shared.save(project)
    }

    // MARK: - 初始化

    init() {
        if let project = PersistenceManager.shared.loadLastProject() {
            self.currentProject = project
            // 恢复成员列表
            self.teamMembers = UserDefaults.standard.stringArray(forKey: "teamMembers_\(project.code)") ?? []
        }
        let name = UserDefaults.standard.string(forKey: "userDisplayName") ?? ""
        if name.isEmpty {
            showNameSetup = true
        }
    }

    var userDisplayName: String {
        get { UserDefaults.standard.string(forKey: "userDisplayName") ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: "userDisplayName") }
    }
}
