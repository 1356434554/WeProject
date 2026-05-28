import Foundation

/// 同步消息类型 - WebSocket 传输的消息格式
enum SyncMessage: Codable, Sendable {
    /// 握手: 连接后发送身份和项目码
    case hello(peerId: String, projectCode: String, displayName: String)
    /// 全量同步: Host 发送完整项目数据
    case fullSync(project: Project)
    /// 增量更新: 字段级变更
    case update(FieldUpdate)
    /// 新增实体
    case create(EntityCreate)
    /// 删除实体
    case delete(EntityDelete)
    /// 确认收到
    case ack(messageId: UUID)
    /// 心跳
    case ping
    case pong
    /// 错误
    case error(message: String)
}

/// 字段更新
struct FieldUpdate: Codable, Identifiable, Sendable {
    let id: UUID  // messageId
    let entityType: EntityType
    let entityId: UUID
    let field: String
    let value: CodableValue
    let timestamp: LamportTimestamp
    let senderId: String
}

/// 新增实体
struct EntityCreate: Codable, Sendable {
    let id: UUID  // messageId
    let entityType: EntityType
    let data: Data  // JSON encoded entity
    let timestamp: LamportTimestamp
    let senderId: String
}

/// 删除实体
struct EntityDelete: Codable, Sendable {
    let id: UUID  // messageId
    let entityType: EntityType
    let entityId: UUID
    let timestamp: LamportTimestamp
    let senderId: String
}

/// 实体类型
enum EntityType: String, Codable, Sendable {
    case milestone
    case requirement
}

/// 类型擦除的 Codable 值
enum CodableValue: Codable, Sendable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case date(Date)
    case uuid(UUID)
    case null

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let v = try? container.decode(String.self) { self = .string(v); return }
        if let v = try? container.decode(Int.self) { self = .int(v); return }
        if let v = try? container.decode(Double.self) { self = .double(v); return }
        if let v = try? container.decode(Bool.self) { self = .bool(v); return }
        if let v = try? container.decode(Date.self) { self = .date(v); return }
        if let v = try? container.decode(UUID.self) { self = .uuid(v); return }
        if container.decodeNil() { self = .null; return }
        throw DecodingError.typeMismatch(CodableValue.self, .init(codingPath: decoder.codingPath, debugDescription: "Unsupported type"))
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .string(let v): try container.encode(v)
        case .int(let v): try container.encode(v)
        case .double(let v): try container.encode(v)
        case .bool(let v): try container.encode(v)
        case .date(let v): try container.encode(v)
        case .uuid(let v): try container.encode(v)
        case .null: try container.encodeNil()
        }
    }

    var stringValue: String? {
        if case .string(let v) = self { return v }
        return nil
    }

    var intValue: Int? {
        if case .int(let v) = self { return v }
        return nil
    }
}
