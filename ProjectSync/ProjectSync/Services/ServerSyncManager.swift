import Foundation

/// 服务器同步管理器 — 连接远程服务器，所有设备通过服务器同步
@MainActor
final class ServerSyncManager: ObservableObject {

    // MARK: - 配置（部署时修改为你自己的服务器地址）

    static let serverHost = "YOUR_SERVER_IP"
    static let serverPort = 9800
    static var serverURL: String { "\(serverHost):\(serverPort)" }
    static var httpBase: String { "http://\(serverURL)" }
    static var wsURL: String { "ws://\(serverURL)/ws" }

    // MARK: - 状态

    @Published var isConnected: Bool = false
    @Published var onlinePeers: Int = 0

    // MARK: - Private

    private var webSocket: URLSessionWebSocketTask?
    private var session: URLSession?
    private var projectCode: String?
    private var reconnectTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?
    private var isReconnecting = false
    private var isDisconnecting = false  // 防止 disconnect 和 reconnect 竞争
    private var isSilentReconnect = false  // 重连时不弹 Toast

    private weak var projectVM: ProjectViewModel?
    private weak var notificationManager: NotificationManager?

    // MARK: - 配置

    func configure(projectVM: ProjectViewModel, notifications: NotificationManager) {
        self.projectVM = projectVM
        self.notificationManager = notifications
    }

    // MARK: - 连接

    func connect(projectCode: String) {
        self.projectCode = projectCode
        isReconnecting = false
        isDisconnecting = false
        isSilentReconnect = false  // 首次连接不静默
        doConnect()
    }

    func disconnect() {
        isDisconnecting = true
        isReconnecting = false
        reconnectTask?.cancel()
        reconnectTask = nil
        pingTask?.cancel()
        pingTask = nil
        webSocket?.cancel(with: .goingAway, reason: nil)
        webSocket = nil
        session?.invalidateAndCancel()
        session = nil
        isConnected = false
        onlinePeers = 0
    }

    /// 发送消息到服务器
    func send(_ text: String) async throws {
        guard let ws = webSocket else {
            throw URLError(.notConnectedToInternet)
        }
        try await ws.send(.string(text))
    }

    // MARK: - Private Connect

    private func doConnect() {
        guard !isDisconnecting else { return }
        guard let code = projectCode else { return }

        // 关闭旧连接
        webSocket?.cancel(with: .goingAway, reason: nil)
        webSocket = nil
        pingTask?.cancel()
        pingTask = nil

        let peerId = UserDefaults.standard.string(forKey: "localPeerId") ?? {
            let id = UUID().uuidString.prefix(8).lowercased()
            UserDefaults.standard.set(String(id), forKey: "localPeerId")
            return String(id)
        }()
        let displayName = UserDefaults.standard.string(forKey: "userDisplayName") ?? "Unknown"

        guard let url = URL(string: Self.wsURL) else { return }

        session = URLSession(configuration: .default)
        webSocket = session?.webSocketTask(with: url)
        webSocket?.resume()

        // 发送 hello
        let hello: [String: String] = [
            "peerId": peerId,
            "projectCode": code,
            "displayName": displayName
        ]
        if let data = try? JSONSerialization.data(withJSONObject: hello),
           let text = String(data: data, encoding: .utf8) {
            webSocket?.send(.string(text)) { _ in }
        }

        // 注意：不在这里设 isConnected = true
        // 等收到第一条 fullSync 消息后才确认连接成功

        // 开始接收
        receiveLoop()

        // 启动客户端 ping (每 15 秒)
        startPing()

        print("[ServerSync] 尝试连接到 \(Self.serverURL)，项目码: \(code)")
    }

    // MARK: - 接收消息

    private func receiveLoop() {
        guard !isDisconnecting else { return }

        webSocket?.receive { [weak self] result in
            Task { @MainActor in
                guard let self = self, !self.isDisconnecting else { return }

                switch result {
                case .success(let message):
                    switch message {
                    case .string(let text):
                        self.handleMessage(text)
                    case .data(let data):
                        if let text = String(data: data, encoding: .utf8) {
                            self.handleMessage(text)
                        }
                    @unknown default:
                        break
                    }
                    self.receiveLoop()

                case .failure(let error):
                    // 避免重复处理：如果已经在重连或已断开，直接忽略
                    guard !self.isDisconnecting, !self.isReconnecting else { return }
                    print("[ServerSync] 连接断开: \(error.localizedDescription)")
                    self.isConnected = false
                    self.projectVM?.isConnected = false
                    self.scheduleReconnect()
                }
            }
        }
    }

    private func handleMessage(_ text: String) {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }

        let type = json["type"] as? String ?? ""

        switch type {
        case "fullSync":
            // 收到 fullSync 才算真正连接成功
            if !isConnected {
                isConnected = true
                projectVM?.isConnected = true
                print("[ServerSync] 连接确认成功")
            }

            if let projectData = json["project"],
               let projectJSON = try? JSONSerialization.data(withJSONObject: projectData),
               let project = try? JSONDecoder.iso8601Decoder.decode(Project.self, from: projectJSON) {
                projectVM?.currentProject = project
                PersistenceManager.shared.save(project)
                // 只有非静默重连时才弹 Toast
                if !isSilentReconnect {
                    notificationManager?.showToast(message: "项目数据已同步", type: .success)
                }
            }
            // 同步成员列表
            if let allMembers = json["allMembers"] as? [String] {
                projectVM?.teamMembers = allMembers
            } else if let peers = json["onlinePeers"] as? [String] {
                for name in peers where !name.isEmpty {
                    if !(projectVM?.teamMembers.contains(name) ?? false) {
                        projectVM?.teamMembers.append(name)
                    }
                }
            }

        case "refresh":
            if let code = projectCode {
                Task { await self.fetchProject(code: code) }
            }

        case "notification":
            let title = json["title"] as? String ?? "WeProject"
            let message = json["message"] as? String ?? ""
            let fullscreen = json["fullscreen"] as? Bool ?? false
            let projectName = projectVM?.currentProject?.name ?? ""

            if fullscreen {
                notificationManager?.showFullScreenAlert(title: "【\(projectName)】\(title)", body: message)
            } else {
                notificationManager?.showToast(message: "【\(projectName)】\(message)", type: .info)
            }

        case "peerJoined":
            let name = json["displayName"] as? String ?? ""
            onlinePeers = json["online"] as? Int ?? onlinePeers + 1
            projectVM?.connectedPeers = onlinePeers
            if !name.isEmpty && !(projectVM?.teamMembers.contains(name) ?? false) {
                projectVM?.teamMembers.append(name)
            }
            notificationManager?.showToast(message: "\(name) 已上线", type: .info)

        case "peerLeft":
            let name = json["displayName"] as? String ?? ""
            onlinePeers = json["online"] as? Int ?? max(0, onlinePeers - 1)
            projectVM?.connectedPeers = onlinePeers
            notificationManager?.showToast(message: "\(name) 已离线", type: .info)

        default:
            break
        }
    }

    // MARK: - HTTP API

    func fetchProject(code: String) async {
        guard let url = URL(string: "\(Self.httpBase)/api/project/\(code)") else { return }
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            guard let httpResp = response as? HTTPURLResponse, httpResp.statusCode == 200 else {
                print("[ServerSync] fetchProject 失败: HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
                return
            }
            if let project = try? JSONDecoder.iso8601Decoder.decode(Project.self, from: data) {
                projectVM?.currentProject = project
                PersistenceManager.shared.save(project)
            }
        } catch {
            print("[ServerSync] fetchProject 错误: \(error)")
        }
    }

    func createProjectOnServer(name: String, code: String) async {
        guard let url = URL(string: "\(Self.httpBase)/api/project") else { return }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["name": name, "code": code])
        _ = try? await URLSession.shared.data(for: request)
    }

    func searchProject(code: String) async -> (Bool, String) {
        guard let url = URL(string: "\(Self.httpBase)/api/project/\(code)") else { return (false, "") }
        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            if let httpResp = resp as? HTTPURLResponse, httpResp.statusCode == 200,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let name = json["name"] as? String {
                return (true, name)
            }
        } catch {}
        return (false, "")
    }

    // MARK: - 客户端 Ping (保活)

    private func startPing() {
        pingTask?.cancel()
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled else { break }
                try? await self?.webSocket?.sendPing(pongReceiveHandler: { _ in })
            }
        }
    }

    // MARK: - 重连

    private func scheduleReconnect() {
        guard !isDisconnecting, !isReconnecting else { return }
        isReconnecting = true
        isSilentReconnect = true  // 重连时静默，不弹 Toast
        pingTask?.cancel()
        pingTask = nil

        reconnectTask = Task {
            var delay: UInt64 = 3
            while !Task.isCancelled && !isDisconnecting {
                try? await Task.sleep(for: .seconds(delay))
                if Task.isCancelled || isDisconnecting { break }

                print("[ServerSync] 尝试重连... (delay=\(delay)s)")
                doConnect()

                // 等待 5 秒看是否收到 fullSync（即 isConnected 变为 true）
                try? await Task.sleep(for: .seconds(5))
                if isConnected {
                    isReconnecting = false
                    print("[ServerSync] 重连成功")
                    break
                }
                delay = min(delay * 2, 60)
            }
        }
    }
}

extension JSONDecoder {
    static let iso8601Decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}
