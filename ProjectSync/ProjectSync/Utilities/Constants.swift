import Foundation

/// 应用常量
enum Constants {
    /// 网络相关
    enum Network {
        /// Bonjour 服务类型
        static let bonjourServiceType = "_projectsync._tcp"
        /// Bonjour 域
        static let bonjourDomain = "local."
        /// WebSocket 心跳间隔 (秒)
        static let pingInterval: TimeInterval = 30
        /// Pong 超时 (秒)
        static let pongTimeout: TimeInterval = 10
        /// 重连初始延迟 (秒)
        static let reconnectBaseDelay: TimeInterval = 1
        /// 重连最大延迟 (秒)
        static let reconnectMaxDelay: TimeInterval = 30
    }

    /// 项目码相关
    enum ProjectCode {
        /// 码长度
        static let length = 6
        /// 可用字符集 (排除 0/O/1/I/L)
        static let charset = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
    }

    /// UI 相关
    enum UI {
        /// 侧边栏展开宽度
        static let sidebarExpandedWidth: CGFloat = 320
        /// 侧边栏折叠宽度
        static let sidebarCollapsedWidth: CGFloat = 44
        /// Toast 最大堆叠数
        static let maxToastCount = 3
        /// Toast 自动消失时间 (秒)
        static let toastDismissDelay: TimeInterval = 5
        /// 编辑防抖延迟 (毫秒)
        static let editDebounceMs = 300
    }

    /// 持久化相关
    enum Persistence {
        /// 自动保存防抖 (毫秒)
        static let autosaveDebounceMs = 500
        /// 数据目录名
        static let directoryName = "ProjectSync"
    }
}
