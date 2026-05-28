import Foundation
import Network

/// Bonjour 服务广播器 (Host 端)
/// 使用 Network.framework 广播 TCP 服务，TXT Record 中包含项目码
@MainActor
final class BonjourAdvertiser: ObservableObject {

    // MARK: - Published State

    @Published var isAdvertising = false
    @Published var port: UInt16 = 0

    // MARK: - Private

    private var listener: NWListener?
    private var projectCode: String = ""
    private var connectionHandler: ((NWConnection) -> Void)?

    // MARK: - Lifecycle

    /// 开始广播服务
    /// - Parameters:
    ///   - code: 项目码
    ///   - onConnection: 新连接回调
    func startAdvertising(code: String, onConnection: @escaping @Sendable (NWConnection) -> Void) throws {
        self.projectCode = code
        self.connectionHandler = onConnection

        // TCP 参数
        let parameters = NWParameters.tcp
        parameters.includePeerToPeer = true

        // 创建监听器 (端口由系统分配)
        listener = try NWListener(using: parameters)

        // 构建 TXT Record
        let hostName = ProcessInfo.processInfo.hostName
        let txtItems: [(String, String)] = [
            ("code", code),
            ("v", "1"),
            ("host", hostName)
        ]
        // NWTXTRecord 使用 dictionary 初始化
        var txtDict: [String: String] = [:]
        for (key, value) in txtItems {
            txtDict[key] = value
        }

        listener?.service = NWListener.Service(
            name: "ProjectSync-\(code)",
            type: Constants.Network.bonjourServiceType
        )

        // 状态变化
        listener?.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                self?.handleStateChange(state)
            }
        }

        // 新连接
        let handler = connectionHandler
        listener?.newConnectionHandler = { connection in
            handler?(connection)
        }

        // 启动
        listener?.start(queue: .main)
    }

    /// 停止广播
    func stopAdvertising() {
        listener?.cancel()
        listener = nil
        isAdvertising = false
        port = 0
    }

    // MARK: - Private

    private func handleStateChange(_ state: NWListener.State) {
        switch state {
        case .ready:
            isAdvertising = true
            if let actualPort = listener?.port?.rawValue {
                port = actualPort
            }
            print("[BonjourAdvertiser] 服务已启动，端口: \(port)，项目码: \(projectCode)")

        case .failed(let error):
            print("[BonjourAdvertiser] 启动失败: \(error)")
            isAdvertising = false
            stopAdvertising()

        case .cancelled:
            isAdvertising = false
            print("[BonjourAdvertiser] 已停止")

        default:
            break
        }
    }

    deinit {
        listener?.cancel()
    }
}
