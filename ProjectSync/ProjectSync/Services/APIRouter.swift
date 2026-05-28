import Foundation

/// API 路由处理器 — 将 HTTP 请求映射到 ProjectViewModel 操作
@MainActor
final class APIRouter {

    private let projectVM: ProjectViewModel
    private let notificationManager: NotificationManager

    init(projectVM: ProjectViewModel, notificationManager: NotificationManager) {
        self.projectVM = projectVM
        self.notificationManager = notificationManager
    }

    /// 处理 API 请求
    func handle(_ request: APIRequest) async -> APIResponse {
        // OPTIONS (CORS preflight)
        if request.method == "OPTIONS" {
            return .ok()
        }

        let path = request.path.split(separator: "?").first.map(String.init) ?? request.path

        switch (request.method, path) {
        // --- 项目 ---
        case ("GET", "/api/project"):
            return await getProject()

        case ("GET", "/api/status"):
            return await getStatus()

        // --- 里程碑 ---
        case ("GET", "/api/milestones"):
            return await getMilestones()

        case ("POST", "/api/milestones"):
            return await createMilestone(body: request.body)

        case ("PATCH", let p) where p.hasPrefix("/api/milestones/"):
            let id = String(p.dropFirst("/api/milestones/".count))
            return await updateMilestone(id: id, body: request.body)

        // --- 需求 ---
        case ("GET", "/api/requirements"):
            return await getRequirements()

        case ("POST", "/api/requirements"):
            return await createRequirement(body: request.body)

        case ("PATCH", let p) where p.hasPrefix("/api/requirements/"):
            let id = String(p.dropFirst("/api/requirements/".count))
            return await updateRequirement(id: id, body: request.body)

        case ("DELETE", let p) where p.hasPrefix("/api/requirements/"):
            let id = String(p.dropFirst("/api/requirements/".count))
            return await deleteRequirement(id: id)

        // --- 通知 ---
        case ("POST", "/api/notify"):
            return await sendNotification(body: request.body)

        default:
            return .error("Not found: \(request.method) \(path)", status: 404)
        }
    }

    // MARK: - Project

    private func getProject() async -> APIResponse {
        guard let project = projectVM.currentProject else {
            return .error("没有当前项目", status: 404)
        }
        return .encodable(project)
    }

    private func getStatus() async -> APIResponse {
        let status: [String: Any] = [
            "hasProject": projectVM.currentProject != nil,
            "projectName": projectVM.currentProject?.name ?? "",
            "projectCode": projectVM.currentProject?.code ?? "",
            "isConnected": projectVM.isConnected,
            "connectedPeers": projectVM.connectedPeers,
            "overallProgress": projectVM.overallProgress,
            "apiPort": 9801,
            "serverURL": ServerSyncManager.serverURL
        ]
        return .json(status)
    }

    // MARK: - Milestones

    private func getMilestones() async -> APIResponse {
        return .encodable(projectVM.milestones)
    }

    private func createMilestone(body: Data?) async -> APIResponse {
        guard let body = body,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let title = json["title"] as? String else {
            return .error("需要 title 字段")
        }

        let dateString = json["targetDate"] as? String
        let targetDate: Date
        if let dateString = dateString {
            let formatter = ISO8601DateFormatter()
            targetDate = formatter.date(from: dateString) ?? Date()
        } else {
            targetDate = Date().addingTimeInterval(7 * 86400)
        }

        // 提醒配置
        let reminderDays: [Int]
        if let days = json["reminderDays"] as? [Int] {
            reminderDays = days
        } else {
            reminderDays = [3, 2, 1]  // 默认提前3天、2天、1天
        }

        let reminderTime = json["reminderTime"] as? String ?? "09:00"

        projectVM.addMilestone(title: title, targetDate: targetDate, reminderDays: reminderDays, reminderTime: reminderTime)
        return .ok("里程碑已创建: \(title)，提醒: 截止前\(reminderDays)天，每天\(reminderTime)")
    }

    private func updateMilestone(id: String, body: Data?) async -> APIResponse {
        guard let uuid = UUID(uuidString: id) else {
            return .error("无效的 ID")
        }
        guard let body = body,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            return .error("需要 JSON body")
        }

        if let statusStr = json["status"] as? String,
           let status = MilestoneStatus(rawValue: statusStr) {
            projectVM.updateMilestoneStatus(uuid, status: status)
            return .ok("里程碑状态已更新: \(status.label)")
        }

        if let dateStr = json["targetDate"] as? String {
            let formatter = ISO8601DateFormatter()
            if let date = formatter.date(from: dateStr) {
                projectVM.updateMilestoneDate(uuid, date: date)
                return .ok("里程碑日期已更新")
            }
        }

        if let days = json["reminderDays"] as? [Int] {
            projectVM.updateMilestoneReminder(uuid, reminderDays: days, reminderTime: json["reminderTime"] as? String)
            return .ok("提醒设置已更新: 提前\(days)天")
        }

        return .error("需要 status / targetDate / reminderDays 字段")
    }

    // MARK: - Requirements

    private func getRequirements() async -> APIResponse {
        let requirements = projectVM.currentProject?.requirements ?? []
        return .encodable(requirements)
    }

    private func createRequirement(body: Data?) async -> APIResponse {
        guard let body = body,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let title = json["title"] as? String else {
            return .error("需要 title 字段")
        }

        let description = json["description"] as? String ?? ""
        let priorityRaw = json["priority"] as? Int ?? 2
        let priority = Priority(rawValue: priorityRaw) ?? .p2

        // 支持 assignees (数组) 和 assignee (单个字符串) 两种格式
        var assignees: [String] = []
        if let arr = json["assignees"] as? [String] {
            assignees = arr
        } else if let single = json["assignee"] as? String, !single.isEmpty {
            assignees = [single]
        }

        var milestoneId: UUID? = nil
        if let msId = json["milestoneId"] as? String {
            milestoneId = UUID(uuidString: msId)
        }

        projectVM.addRequirement(
            title: title,
            description: description,
            assignees: assignees,
            priority: priority,
            milestoneId: milestoneId
        )

        return .ok("需求已创建: \(title)")
    }

    private func updateRequirement(id: String, body: Data?) async -> APIResponse {
        guard let uuid = UUID(uuidString: id) else {
            return .error("无效的 ID")
        }
        guard let body = body,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            return .error("需要 JSON body")
        }

        if let statusStr = json["status"] as? String,
           let status = RequirementStatus(rawValue: statusStr) {
            projectVM.updateRequirementStatus(uuid, status: status)
            return .ok("需求状态已更新: \(status.label)")
        }

        if let assignee = json["assignee"] as? String {
            projectVM.updateRequirementAssignee(uuid, assignee: assignee)
            return .ok("负责人已更新: \(assignee)")
        }

        return .error("需要 status 或 assignee 字段")
    }

    private func deleteRequirement(id: String) async -> APIResponse {
        guard let uuid = UUID(uuidString: id) else {
            return .error("无效的 ID")
        }

        projectVM.deleteRequirement(uuid)
        return .ok("需求已删除")
    }

    // MARK: - Notifications

    private func sendNotification(body: Data?) async -> APIResponse {
        guard let body = body,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let message = json["message"] as? String else {
            return .error("需要 message 字段")
        }

        let title = json["title"] as? String ?? "ProjectSync"
        let typeStr = json["type"] as? String ?? "info"
        let fullscreen = json["fullscreen"] as? Bool ?? false

        let type: ToastType
        switch typeStr {
        case "success": type = .success
        case "warning": type = .warning
        case "error": type = .error
        default: type = .info
        }

        if fullscreen {
            // 全屏弹窗模式（必须点"我知道了"关闭）
            notificationManager.showFullScreenAlert(title: title, body: message)
        } else {
            notificationManager.showToast(message: message, type: type)
        }

        return .ok("通知已发送: \(message)")
    }
}
