import Foundation
import SwiftUI

/// 需求模型
struct Requirement: Codable, Identifiable, Sendable {
    let id: UUID
    var title: String
    var description: String
    var assignees: [String]  // 负责人列表（支持多人）
    var createdBy: String
    var status: RequirementStatus
    var priority: Priority
    var milestoneId: UUID?
    var fieldTimestamps: [String: LamportTimestamp]
    var createdAt: Date

    /// 兼容旧数据：单个负责人字符串
    var assignee: String {
        get { assignees.joined(separator: ", ") }
        set { assignees = newValue.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }
    }

    init(id: UUID = UUID(), title: String, description: String = "", assignees: [String] = [],
         createdBy: String = "", status: RequirementStatus = .todo, priority: Priority = .p2,
         milestoneId: UUID? = nil, fieldTimestamps: [String: LamportTimestamp] = [:], createdAt: Date = Date()) {
        self.id = id
        self.title = title
        self.description = description
        self.assignees = assignees
        self.createdBy = createdBy
        self.status = status
        self.priority = priority
        self.milestoneId = milestoneId
        self.fieldTimestamps = fieldTimestamps
        self.createdAt = createdAt
    }

    // 向旧 JSON 兼容解码（如果 JSON 里是 "assignee": "张三" 而不是 "assignees"）
    enum CodingKeys: String, CodingKey {
        case id, title, description, assignees, createdBy, status, priority, milestoneId, fieldTimestamps, createdAt
        case legacyAssignee = "assignee"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        description = try container.decodeIfPresent(String.self, forKey: .description) ?? ""
        createdBy = try container.decodeIfPresent(String.self, forKey: .createdBy) ?? ""
        status = try container.decodeIfPresent(RequirementStatus.self, forKey: .status) ?? .todo
        priority = try container.decodeIfPresent(Priority.self, forKey: .priority) ?? .p2
        milestoneId = try container.decodeIfPresent(UUID.self, forKey: .milestoneId)
        fieldTimestamps = try container.decodeIfPresent([String: LamportTimestamp].self, forKey: .fieldTimestamps) ?? [:]
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()

        // 先尝试读 assignees 数组，兼容旧格式 assignee 字符串
        if let arr = try? container.decode([String].self, forKey: .assignees) {
            assignees = arr
        } else if let single = try? container.decode(String.self, forKey: .legacyAssignee) {
            assignees = single.isEmpty ? [] : [single]
        } else {
            assignees = []
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(description, forKey: .description)
        try container.encode(assignees, forKey: .assignees)
        try container.encode(createdBy, forKey: .createdBy)
        try container.encode(status, forKey: .status)
        try container.encode(priority, forKey: .priority)
        try container.encodeIfPresent(milestoneId, forKey: .milestoneId)
        try container.encode(fieldTimestamps, forKey: .fieldTimestamps)
        try container.encode(createdAt, forKey: .createdAt)
    }
}

/// 需求状态
enum RequirementStatus: String, Codable, CaseIterable, Sendable {
    case todo = "todo"
    case developing = "developing"
    case testing = "testing"
    case completed = "completed"

    var label: String {
        switch self {
        case .todo: return "待开发"
        case .developing: return "开发中"
        case .testing: return "测试中"
        case .completed: return "已完成"
        }
    }

    var color: Color {
        switch self {
        case .todo: return .gray
        case .developing: return .blue
        case .testing: return .orange
        case .completed: return .green
        }
    }

    var icon: String {
        switch self {
        case .todo: return "circle.dashed"
        case .developing: return "hammer.fill"
        case .testing: return "ladybug.fill"
        case .completed: return "checkmark.circle.fill"
        }
    }

    /// 下一个状态 (循环切换)
    var next: RequirementStatus {
        switch self {
        case .todo: return .developing
        case .developing: return .testing
        case .testing: return .completed
        case .completed: return .todo
        }
    }
}

/// 优先级
enum Priority: Int, Codable, CaseIterable, Sendable, Comparable {
    case p0 = 0
    case p1 = 1
    case p2 = 2
    case p3 = 3

    var label: String {
        switch self {
        case .p0: return "P0"
        case .p1: return "P1"
        case .p2: return "P2"
        case .p3: return "P3"
        }
    }

    var color: Color {
        switch self {
        case .p0: return .red
        case .p1: return .orange
        case .p2: return .yellow
        case .p3: return .gray
        }
    }

    static func < (lhs: Priority, rhs: Priority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
