import Foundation

/// 提醒调度器 — 每分钟检查所有本地项目的里程碑
/// 支持补发：开机后如果发现有错过的提醒（到期但未确认），立即补发
@MainActor
final class ReminderScheduler {

    private var timer: Timer?
    private weak var projectVM: ProjectViewModel?
    private weak var notificationManager: NotificationManager?

    func configure(projectVM: ProjectViewModel, notifications: NotificationManager) {
        self.projectVM = projectVM
        self.notificationManager = notifications
    }

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.checkAllProjectReminders()
            }
        }
        // 启动后立即检查一次（包含补发逻辑）
        checkMissedReminders()
        print("[ReminderScheduler] 已启动，每分钟检查所有项目的提醒")
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - 补发错过的提醒

    /// 启动时检查：是否有里程碑在提醒时间范围内但没有被确认
    private func checkMissedReminders() {
        let allProjects = PersistenceManager.shared.listProjects()
        let now = Date()
        let calendar = Calendar.current
        let todayStr = formatDate(now)

        for project in allProjects {
            for milestone in project.milestones {
                if milestone.status == .completed { continue }

                let daysLeft = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: milestone.targetDate)).day ?? 999

                // 检查是否有应该发送但没有发送的提醒
                for reminderDay in milestone.reminderDays {
                    // 如果今天正好是提醒日，或者已经过了提醒日（错过了）
                    if daysLeft <= reminderDay && daysLeft >= 0 {
                        let key = "\(reminderDay)天_\(todayStr)"
                        if !milestone.sentReminders.contains(key) {
                            // 补发
                            let title = "⏰ 里程碑提醒（补发）"
                            let body = "【\(project.name)】\n「\(milestone.title)」还有 \(daysLeft) 天截止\n截止日期: \(formatDateChinese(milestone.targetDate))"
                            notificationManager?.sendAssignmentPush(title: title, body: body)

                            // 标记（避免重复）
                            var mutableProject = project
                            if let idx = mutableProject.milestones.firstIndex(where: { $0.id == milestone.id }) {
                                mutableProject.milestones[idx].sentReminders.insert(key)
                                PersistenceManager.shared.save(mutableProject)
                            }
                        }
                    }

                    // 超期补发
                    if daysLeft < 0 {
                        let overdueKey = "超期_\(todayStr)"
                        if !milestone.sentReminders.contains(overdueKey) {
                            let title = "🚨 里程碑已超期"
                            let body = "【\(project.name)】\n「\(milestone.title)」已超期 \(-daysLeft) 天！"
                            notificationManager?.sendAssignmentPush(title: title, body: body)

                            var mutableProject = project
                            if let idx = mutableProject.milestones.firstIndex(where: { $0.id == milestone.id }) {
                                mutableProject.milestones[idx].sentReminders.insert(overdueKey)
                                mutableProject.milestones[idx].status = .delayed
                                PersistenceManager.shared.save(mutableProject)
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - 核心逻辑

    /// 检查所有本地项目的里程碑提醒（不仅限当前项目）
    private func checkAllProjectReminders() {
        let allProjects = PersistenceManager.shared.listProjects()

        for project in allProjects {
            checkProjectReminders(project)
        }
    }

    /// 检查单个项目的里程碑提醒
    private func checkProjectReminders(_ project: Project) {
        var project = project
        let now = Date()
        let calendar = Calendar.current
        let todayStr = formatDate(now)
        var hasChanges = false

        for index in project.milestones.indices {
            let milestone = project.milestones[index]

            // 已完成的不提醒
            if milestone.status == .completed { continue }

            // 计算距离截止日期的天数
            let daysUntilDeadline = calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: milestone.targetDate)).day ?? 999

            // 检查每个提醒天数
            for reminderDay in milestone.reminderDays {
                if daysUntilDeadline == reminderDay {
                    if isTimeToRemind(now: now, reminderTime: milestone.reminderTime) {
                        let reminderKey = "\(reminderDay)天_\(todayStr)"

                        if !milestone.sentReminders.contains(reminderKey) {
                            triggerReminder(milestone: milestone, daysLeft: reminderDay, projectName: project.name)
                            project.milestones[index].sentReminders.insert(reminderKey)
                            hasChanges = true
                        }
                    }
                }
            }

            // 超期检查
            if daysUntilDeadline < 0 && milestone.status != .delayed && milestone.status != .completed {
                project.milestones[index].status = .delayed
                hasChanges = true

                let overdueKey = "超期_\(todayStr)"
                if !milestone.sentReminders.contains(overdueKey) {
                    triggerOverdueReminder(milestone: milestone, overdueDays: -daysUntilDeadline, projectName: project.name)
                    project.milestones[index].sentReminders.insert(overdueKey)
                }
            }
        }

        // 保存变更
        if hasChanges {
            PersistenceManager.shared.save(project)
            // 如果是当前项目，同步更新 UI
            if project.code == projectVM?.currentProject?.code {
                projectVM?.currentProject = project
            }
        }
    }

    // MARK: - 提醒触发

    private func triggerReminder(milestone: Milestone, daysLeft: Int, projectName: String) {
        let title = "⏰ 里程碑即将到期"
        let body = "【\(projectName)】\n「\(milestone.title)」还有 \(daysLeft) 天截止\n截止日期: \(formatDateChinese(milestone.targetDate))"

        notificationManager?.sendAssignmentPush(title: title, body: body)
        print("[ReminderScheduler] 触发提醒: [\(projectName)] \(milestone.title) - 还有\(daysLeft)天")
    }

    private func triggerOverdueReminder(milestone: Milestone, overdueDays: Int, projectName: String) {
        let title = "🚨 里程碑已超期"
        let body = "【\(projectName)】\n「\(milestone.title)」已超期 \(overdueDays) 天！\n原定截止: \(formatDateChinese(milestone.targetDate))"

        notificationManager?.sendAssignmentPush(title: title, body: body)
        print("[ReminderScheduler] 超期提醒: [\(projectName)] \(milestone.title) - 超期\(overdueDays)天")
    }

    // MARK: - 辅助方法

    private func isTimeToRemind(now: Date, reminderTime: String) -> Bool {
        let parts = reminderTime.split(separator: ":").map { Int($0) ?? 0 }
        guard parts.count == 2 else { return false }

        let targetHour = parts[0]
        let targetMinute = parts[1]

        let calendar = Calendar.current
        let currentHour = calendar.component(.hour, from: now)
        let currentMinute = calendar.component(.minute, from: now)

        return currentHour == targetHour && currentMinute == targetMinute
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    private func formatDateChinese(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "M月d日"
        return formatter.string(from: date)
    }
}
