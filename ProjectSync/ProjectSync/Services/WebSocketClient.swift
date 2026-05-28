import Foundation

/// WebSocket 客户端 (Client 端)
/// 使用 URLSessionWebSocketTask 连接到 Host
final class WebSocketClient {

    // MARK: - Properties

    private var webSocketTask: URLSessionWebSocketTask?
    private var session: URLSession?
    private var isConnected = false
    private var reconnectAttempts = 0

    private let onMessage: (SyncMessage) -> Void
    private let onConnected: () -> Void
    private let onDisconnected: () -> Void

    // MARK: - Init

    init(
        onMessage: @escaping (SyncMessage) -> Void,
        onConnected: @escaping () -> Void,
        onDisconnected: @escaping () -> Void
    ) {
        self.onMessage = onMessage
        self.onConnected = onConnected
        self.onDisconnected = onDisconnected
    }

    // MARK: - 连接

    /// 连接到指定地址
    func connect(host: String, port: Int) async throws {
        let urlString = "ws://\(host):\(port)"
        guard let url = URL(string: urlString) else {
            throw WebSocketError.invalidURL
        }

        let config = URLSessionConfiguration.default
        config.waitsForConnectivity = true
        session = URLSession(configuration: config)

        webSocketTask = session?.webSocketTask(with: url)
        webSocketTask?.resume()

        isConnected = true
        reconnectAttempts = 0
        onConnected()

        // 开始接收循环
        startReceiveLoop()
        // 开始心跳
        startPingLoop()

        print("[WebSocketClient] 已连接到 \(urlString)")
    }

    /// 断开连接
    func disconnect() {
        isConnected = false
        webSocketTask?.cancel(with: .goingAway, reason: nil)
        webSocketTask = nil
        session?.invalidateAndCancel()
        session = nil
        onDisconnected()
        print("[WebSocketClient] 已断开")
    }

    // MARK: - 消息发送

    /// 发送同步消息
    func send(_ message: SyncMessage) async throws {
        guard let task = webSocketTask else {
            throw WebSocketError.notConnected
        }

        let data = try JSONEncoder().encode(message)
        guard let text = String(data: data, encoding: .utf8) else {
            throw WebSocketError.encodingFailed
        }

        try await task.send(.string(text))
    }

    // MARK: - 接收循环

    private func startReceiveLoop() {
        Task { [weak self] in
            while self?.isConnected == true {
                guard let task = self?.webSocketTask else { break }

                do {
                    let message = try await task.receive()
                    switch message {
                    case .string(let text):
                        self?.handleReceivedText(text)
                    case .data(let data):
                        if let text = String(data: data, encoding: .utf8) {
                            self?.handleReceivedText(text)
                        }
                    @unknown default:
                        break
                    }
                } catch {
                    if self?.isConnected == true {
                        print("[WebSocketClient] 接收错误: \(error)")
                        self?.handleDisconnection()
                    }
                    break
                }
            }
        }
    }

    private func handleReceivedText(_ text: String) {
        guard let data = text.data(using: .utf8),
              let message = try? JSONDecoder().decode(SyncMessage.self, from: data) else {
            print("[WebSocketClient] 解码消息失败")
            return
        }
        onMessage(message)
    }

    // MARK: - 心跳

    private func startPingLoop() {
        Task { [weak self] in
            while self?.isConnected == true {
                try? await Task.sleep(for: .seconds(Constants.Network.pingInterval))
                guard self?.isConnected == true else { break }

                self?.webSocketTask?.sendPing { error in
                    if let error = error {
                        print("[WebSocketClient] Ping 失败: \(error)")
                        Task { @MainActor in
                            self?.handleDisconnection()
                        }
                    }
                }
            }
        }
    }

    // MARK: - 重连

    private func handleDisconnection() {
        guard isConnected else { return }
        isConnected = false
        onDisconnected()

        // 指数退避重连
        Task {
            reconnectAttempts += 1
            let delay = min(
                Constants.Network.reconnectBaseDelay * pow(2, Double(reconnectAttempts - 1)),
                Constants.Network.reconnectMaxDelay
            )
            print("[WebSocketClient] 将在 \(delay)s 后重连 (第\(reconnectAttempts)次)")
            try? await Task.sleep(for: .seconds(delay))
            // TODO: 调用 SyncManager 触发重连
        }
    }
}

// MARK: - Errors

enum WebSocketError: Error, LocalizedError {
    case invalidURL
    case notConnected
    case encodingFailed
    case connectionFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidURL: return "无效的 WebSocket URL"
        case .notConnected: return "WebSocket 未连接"
        case .encodingFailed: return "消息编码失败"
        case .connectionFailed(let msg): return "连接失败: \(msg)"
        }
    }
}
