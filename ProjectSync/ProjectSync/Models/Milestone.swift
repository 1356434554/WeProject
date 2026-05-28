import Foundation
import SwiftUI

/// 里程碑模型
struct Milestone: Codable, Identifiable, Sendable {
    let id: UUID
    var title: String
    var targetDate: Date
    var status: MilestoneStatus
    var sortOrder: Int
    var lastModified: LamportTimestamp

    /// 提前提醒天数 (如 [3, 2, 1] 表示截止前3天、2天、1天提醒)
    var reminderDays: [Int]

    /// 每天提醒的时间 (24小时制，如 "09:00")
    var reminderTime: String

    /// 已发送过提醒的记录 (防止重复提醒) key = "距截止N天_日期"
    var sentReminders: Set<String>

    init(id: UUID = UUID(), title: String, targetDate: Date, status: MilestoneStatus = .upcoming,
         sortOrder: Int = 0, lastModified: LamportTimestamp = LamportTimestamp.now(),
         reminderDays: [Int] = [3, 2, 1], reminderTime: String = "16:00",
         sentReminders: Set<String> = []) {
        self.id = id
        self.title = title
        self.targetDate = targetDate
        self.status = status
        self.sortOrder = sortOrder
        self.lastModified = lastModified
        self.reminderDays = reminderDays
        self.reminderTime = reminderTime
        self.sentReminders = sentReminders
    }
}

/// 里程碑状态
enum MilestoneStatus: String, Codable, CaseIterable, Sendable {
    case upcoming = "upcoming"
    case inProgress = "in_progress"
    case completed = "completed"
    case delayed = "delayed"

    var label: String {
        switch self {
        case .upcoming: return "待开始"
        case .inProgress: return "进行中"
        case .completed: return "已完成"
        case .delayed: return "已延期"
        }
    }

    var color: Color {
        switch self {
        case .upcoming: return .gray
        case .inProgress: return .blue
        case .completed: return .green
        case .delayed: return .red
        }
    }

    var icon: String {
        switch self {
        case .upcoming: return "circle"
        case .inProgress: return "circle.inset.filled"
        case .completed: return "checkmark.circle.fill"
        case .delayed: return "exclamationmark.circle.fill"
        }
    }
}
