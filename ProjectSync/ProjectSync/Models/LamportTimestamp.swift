import Foundation

/// Lamport 逻辑时钟 - 用于分布式冲突解决
struct LamportTimestamp: Codable, Sendable, Comparable, Hashable {
    var counter: UInt64
    var peerId: String

    /// 比较规则: counter 大的胜出，相等时 peerId 字典序大的胜出
    static func < (lhs: LamportTimestamp, rhs: LamportTimestamp) -> Bool {
        if lhs.counter != rhs.counter {
            return lhs.counter < rhs.counter
        }
        return lhs.peerId < rhs.peerId
    }

    /// 递增时钟
    mutating func increment() {
        counter += 1
    }

    /// 合并远程时钟 (取最大值 + 1)
    mutating func merge(with remote: LamportTimestamp) {
        counter = max(counter, remote.counter) + 1
    }

    /// 生成当前时间戳 (使用本地 peerId)
    static func now() -> LamportTimestamp {
        LamportTimestamp(counter: Self.globalCounter, peerId: Self.localPeerId)
    }

    // MARK: - 全局状态

    /// 本机 Peer ID (每次启动生成)
    static let localPeerId: String = {
        if let saved = UserDefaults.standard.string(forKey: "localPeerId") {
            return saved
        }
        let id = UUID().uuidString.prefix(8).lowercased()
        UserDefaults.standard.set(String(id), forKey: "localPeerId")
        return String(id)
    }()

    /// 全局计数器
    private static var _counter: UInt64 = UInt64(Date().timeIntervalSince1970 * 1000)
    static var globalCounter: UInt64 {
        _counter += 1
        return _counter
    }

    /// 更新全局计数器 (收到远程消息时)
    static func updateGlobal(with remote: UInt64) {
        _counter = max(_counter, remote) + 1
    }
}
