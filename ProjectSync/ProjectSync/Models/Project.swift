import Foundation

/// 项目模型
struct Project: Codable, Identifiable, Sendable {
    let id: UUID
    var name: String
    var code: String  // 6位项目码
    var milestones: [Milestone]
    var requirements: [Requirement]
    var createdAt: Date
    var version: Int  // 同步版本号

    /// 总体进度 (0.0 - 1.0)
    var progress: Double {
        guard !requirements.isEmpty else { return 0 }
        let completed = requirements.filter { $0.status == .completed }.count
        return Double(completed) / Double(requirements.count)
    }
}
