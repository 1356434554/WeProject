import Foundation
import Network

/// 同步管理器 - 协调 Bonjour 发现、WebSocket 连接和数据同步
@MainActor
final class SyncManager: ObservableObject {

    // MARK: - 类型

    enum Role {
        case host     // 创建项目的人，运行 WebSocket Server
        case client   // 加入项目的人，连接到 Host
        case offline  // 未连接
    }

    enum ConnectionState {
        case disconnected
        case connecting
        case connected
        case reconnecting
    }

    // MARK: - Published State

    @Published var role: Role = .offline
    @Published var connectionState: ConnectionState = .disconnected
    @Published var connectedPeerCount: Int = 0
    @Published var peers: [PeerInfo] = []

    struct PeerInfo: Identifiable {
        let id: String
        var displayName: String
        var connectedAt: Date
    }

    // MARK: - Dependencies

    private var advertiser: BonjourAdvertiser?
    private var browser: BonjourBrowser?
    private var searchBrowser: BonjourBrowser?  // 仅用于搜索预览，不建立连接
    private var server: WebSocketServer?
    private var client: WebSocketClient?

    /// 缓存搜索到的 Host（供 join 直接使用，避免重新搜索）
    private var cachedHost: BonjourBrowser.DiscoveredHost?

    private weak var projectViewModel: ProjectViewModel?
    private weak var notificationManager: NotificationManager?

    // MARK: - 消息队列

    private var outboundQueue: [UUID: (SyncMessage, Date)] = [:]
    private var offlineQueue: [SyncMessage] = []

    // MARK: - Init

    func configure(projectVM: ProjectViewModel, notifications: NotificationManager) {
        self.projectViewModel = projectVM
        self.notificationManager = notifications
    }

    // MARK: - Host 操作

    /// 作为 Host 启动 (创建项目时调用)
    func startAsHost(projectCode: String) async throws {
        role = .host
        connectionState = .connecting

        // 1. 启动 WebSocket Server
        server = WebSocketServer(
            onMessage: { [weak self] message, peerId in
                Task { @MainActor in
                    self?.handleIncomingMessage(message, from: peerId)
                }
            },
            onPeerConnected: { [weak self] peerId in
                Task { @MainActor in
                    self?.handlePeerConnected(peerId)
                }
            },
            onPeerDisconnected: { [weak self] peerId in
                Task { @MainActor in
                    self?.handlePeerDisconnected(peerId)
                }
            }
        )

        let port = try await server!.start()

        // 2. 启动 Bonjour 广播
        advertiser = BonjourAdvertiser()
        try advertiser?.startAdvertising(code: projectCode) { [weak self] connection in
            // 新的 TCP 连接 - WebSocket Server 通过 NIO 处理
            print("[SyncManager] 新连接到达")
        }

        connectionState = .connected
        print("[SyncManager] Host 模式已启动，端口: \(port)")
    }

    /// 停止 Host
    func stopHost() async {
        advertiser?.stopAdvertising()
        await server?.stop()
        advertiser = nil
        server = nil
        role = .offline
        connectionState = .disconnected
        connectedPeerCount = 0
        peers.removeAll()
    }

    // MARK: - Client 操作

    /// 搜索项目 (不连接，仅发现并缓存)
    func searchForProject(code: String, completion: @escaping (SearchResult) -> Void) {
        // 停止之前的搜索
        searchBrowser?.stopBrowsing()
        cachedHost = nil

        searchBrowser = BonjourBrowser()
        var found = false

        searchBrowser?.startBrowsing(forCode: code) { [weak self] host in
            found = true
            self?.cachedHost = host  // 缓存，供 join 直接使用
            self?.searchBrowser?.stopBrowsing()
            completion(.found(hostName: host.name))
        }

        // 超时 5 秒
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            if !found {
                self?.searchBrowser?.stopBrowsing()
                completion(.notFound)
            }
        }
    }

    enum SearchResult {
        case found(hostName: String)
        case notFound
        case error(String)
    }

    /// 作为 Client 加入 (输入项目码后调用)
    /// 如果之前搜索已缓存了 Host，直接连接；否则重新搜索
    func joinAsClient(projectCode: String) {
        role = .client
        connectionState = .connecting

        // 优先使用缓存的 Host（搜索时已经找到了）
        if let host = cachedHost, host.code == projectCode {
            cachedHost = nil
            Task { @MainActor in
                await self.connectToHost(host)
            }
            return
        }

        // 没有缓存，重新通过 Bonjour 搜索
        browser = BonjourBrowser()
        browser?.startBrowsing(forCode: projectCode) { [weak self] host in
            Task { @MainActor in
                await self?.connectToHost(host)
            }
        }
    }

    /// 连接到发现的 Host — 解析 NWEndpoint 并建立 WebSocket
    private func connectToHost(_ host: BonjourBrowser.DiscoveredHost) async {
        client = WebSocketClient(
            onMessage: { [weak self] message in
                Task { @MainActor in
                    self?.handleIncomingMessage(message, from: "host")
                }
            },
            onConnected: { [weak self] in
                Task { @MainActor in
                    self?.connectionState = .connected
                    self?.projectViewModel?.isConnected = true
                    self?.notificationManager?.showToast(message: "已连接到项目", type: .success)
                }
            },
            onDisconnected: { [weak self] in
                Task { @MainActor in
                    self?.connectionState = .reconnecting
                    self?.projectViewModel?.isConnected = false
                    self?.notificationManager?.showToast(message: "连接已断开，正在重连...", type: .warning)
                }
            }
        )

        // 解析 NWEndpoint 获取 IP 和端口
        do {
            let (ipAddress, port) = try await resolveEndpoint(host.endpoint)
            print("[SyncManager] 已解析 Host 地址: \(ipAddress):\(port)")

            // 建立 WebSocket 连接
            try await client?.connect(host: ipAddress, port: port)

            // 发送 hello 消息
            let displayName = UserDefaults.standard.string(forKey: "userDisplayName") ?? "Unknown"
            let hello = SyncMessage.hello(
                peerId: LamportTimestamp.localPeerId,
                projectCode: host.code,
                displayName: displayName
            )
            try await client?.send(hello)

            // 回放离线队列
            for message in offlineQueue {
                try await client?.send(message)
            }
            offlineQueue.removeAll()

            connectionState = .connected
            projectViewModel?.isConnected = true

        } catch {
            print("[SyncManager] 连接 Host 失败: \(error)")
            connectionState = .disconnected
            projectViewModel?.isConnected = false
            notificationManager?.showToast(message: "连接失败: \(error.localizedDescription)", type: .error)
        }
    }

    /// 使用 NWConnection 解析 Bonjour 服务端点为 IP:Port
    private func resolveEndpoint(_ endpoint: NWEndpoint) async throws -> (String, Int) {
        return try await withCheckedThrowingContinuation { continuation in
            let connection = NWConnection(to: endpoint, using: .tcp)

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    // 连接就绪，提取远端地址
                    if let remoteEndpoint = connection.currentPath?.remoteEndpoint,
                       case .hostPort(let host, let port) = remoteEndpoint {
                        let ipString: String
                        switch host {
                        case .ipv4(let addr):
                            ipString = "\(addr)"
                        case .ipv6(let addr):
                            ipString = "\(addr)"
                        case .name(let hostname, _):
                            ipString = hostname
                        @unknown default:
                            ipString = "\(host)"
                        }
                        connection.cancel()
                        continuation.resume(returning: (ipString, Int(port.rawValue)))
                    } else {
                        connection.cancel()
                        continuation.resume(throwing: WebSocketError.connectionFailed("无法解析地址"))
                    }

                case .failed(let error):
                    connection.cancel()
                    continuation.resume(throwing: error)

                case .cancelled:
                    break

                default:
                    break
                }
            }

            connection.start(queue: .main)

            // 超时 5 秒
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                if connection.state != .ready && connection.state != .cancelled {
                    connection.cancel()
                    continuation.resume(throwing: WebSocketError.connectionFailed("连接超时"))
                }
            }
        }
    }

    /// 断开 Client
    func disconnectClient() {
        browser?.stopBrowsing()
        client?.disconnect()
        browser = nil
        client = nil
        role = .offline
        connectionState = .disconnected
    }

    // MARK: - 消息处理

    /// 处理收到的同步消息
    private func handleIncomingMessage(_ message: SyncMessage, from peerId: String) {
        switch message {
        case .hello(let id, let code, let name):
            handleHello(peerId: id, code: code, displayName: name)

        case .fullSync(let project):
            handleFullSync(project)

        case .update(let fieldUpdate):
            handleFieldUpdate(fieldUpdate)

        case .create(let entityCreate):
            handleEntityCreate(entityCreate)

        case .delete(let entityDelete):
            handleEntityDelete(entityDelete)

        case .ack(let messageId):
            outboundQueue.removeValue(forKey: messageId)

        case .ping:
            if role == .client {
                Task { try? await client?.send(.pong) }
            }

        case .pong:
            break  // 心跳正常

        case .error(let msg):
            notificationManager?.showToast(message: "同步错误: \(msg)", type: .error)
        }
    }

    private func handleHello(peerId: String, code: String, displayName: String) {
        guard role == .host else { return }

        // 发送全量同步
        if let project = projectViewModel?.currentProject {
            server?.send(.fullSync(project: project), to: peerId)
        }

        // 更新 peer 列表
        let peer = PeerInfo(id: peerId, displayName: displayName, connectedAt: Date())
        peers.append(peer)
        connectedPeerCount = peers.count

        notificationManager?.showToast(message: "\(displayName) 加入了项目", type: .info)
    }

    private func handleFullSync(_ project: Project) {
        guard role == .client else { return }
        projectViewModel?.currentProject = project
        notificationManager?.showToast(message: "项目数据已同步", type: .success)
    }

    private func handleFieldUpdate(_ update: FieldUpdate) {
        // 更新 Lamport 时钟
        LamportTimestamp.updateGlobal(with: update.timestamp.counter)

        guard var project = projectViewModel?.currentProject else { return }

        switch update.entityType {
        case .requirement:
            guard let index = project.requirements.firstIndex(where: { $0.id == update.entityId }) else { return }
            let currentTimestamp = project.requirements[index].fieldTimestamps[update.field] ?? LamportTimestamp(counter: 0, peerId: "")

            // LWW: 只接受更新的时间戳
            if update.timestamp > currentTimestamp {
                applyFieldUpdate(&project.requirements[index], field: update.field, value: update.value)
                project.requirements[index].fieldTimestamps[update.field] = update.timestamp
                projectViewModel?.currentProject = project

                let myName = UserDefaults.standard.string(forKey: "userDisplayName") ?? ""
                let req = project.requirements[index]

                // 检查是否把需求分配给了我
                if update.field == "assignee" || update.field == "assignees",
                   let newAssignee = update.value.stringValue,
                   !myName.isEmpty && newAssignee.contains(myName) {
                    let projectName = projectViewModel?.currentProject?.name ?? ""
                    notificationManager?.sendAssignmentPush(
                        title: "【\(projectName)】需求已分配给你",
                        body: "「\(req.title)」现在由你负责"
                    )
                }
                // 需求完成 → 通知创建者
                else if update.field == "status", let newStatus = update.value.stringValue,
                        newStatus == "completed",
                        !myName.isEmpty && req.createdBy == myName {
                    let projectName = projectViewModel?.currentProject?.name ?? ""
                    notificationManager?.sendAssignmentPush(
                        title: "【\(projectName)】需求已完成 ✅",
                        body: "「\(req.title)」已由 \(req.assignees.joined(separator: "、")) 完成"
                    )
                }
                else {
                    notificationManager?.showToast(
                        message: "\(update.senderId) 更新了 \"\(req.title)\" 的\(update.field)",
                        type: .info
                    )
                }
            }

        case .milestone:
            guard let index = project.milestones.firstIndex(where: { $0.id == update.entityId }) else { return }
            if update.timestamp > project.milestones[index].lastModified {
                // 应用更新
                project.milestones[index].lastModified = update.timestamp
                projectViewModel?.currentProject = project
            }
        }

        // 如果是 Host，转发给其他 Client
        if role == .host {
            server?.broadcast(.update(update), except: update.senderId)
        }

        // 发送 ACK
        sendAck(messageId: update.id, to: update.senderId)
    }

    private func handleEntityCreate(_ create: EntityCreate) {
        LamportTimestamp.updateGlobal(with: create.timestamp.counter)
        guard var project = projectViewModel?.currentProject else { return }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        switch create.entityType {
        case .requirement:
            if let req = try? decoder.decode(Requirement.self, from: create.data) {
                if !project.requirements.contains(where: { $0.id == req.id }) {
                    project.requirements.append(req)
                    projectViewModel?.currentProject = project

                    // 判断是否分配给了我 → 强制推送
                    let myName = UserDefaults.standard.string(forKey: "userDisplayName") ?? ""
                    if !myName.isEmpty && req.assignees.contains(myName) {
                        let projectName = projectViewModel?.currentProject?.name ?? ""
                        notificationManager?.sendAssignmentPush(
                            title: "【\(projectName)】你有新的需求",
                            body: "「\(req.title)」已分配给你"
                        )
                    } else {
                        notificationManager?.showToast(message: "新增需求: \(req.title)", type: .info)
                    }
                }
            }
        case .milestone:
            if let milestone = try? decoder.decode(Milestone.self, from: create.data) {
                if !project.milestones.contains(where: { $0.id == milestone.id }) {
                    project.milestones.append(milestone)
                    projectViewModel?.currentProject = project
                    notificationManager?.showToast(message: "新增里程碑: \(milestone.title)", type: .info)
                }
            }
        }

        // Host 转发
        if role == .host {
            server?.broadcast(.create(create), except: create.senderId)
        }
    }

    private func handleEntityDelete(_ delete: EntityDelete) {
        guard var project = projectViewModel?.currentProject else { return }

        switch delete.entityType {
        case .requirement:
            let name = project.requirements.first(where: { $0.id == delete.entityId })?.title ?? ""
            project.requirements.removeAll { $0.id == delete.entityId }
            projectViewModel?.currentProject = project
            if !name.isEmpty {
                notificationManager?.showToast(message: "需求已删除: \(name)", type: .warning)
            }
        case .milestone:
            project.milestones.removeAll { $0.id == delete.entityId }
            projectViewModel?.currentProject = project
        }

        if role == .host {
            server?.broadcast(.delete(delete), except: delete.senderId)
        }
    }

    // MARK: - 发送更新

    /// 发布本地字段变更到网络
    func publishUpdate(_ update: FieldUpdate) {
        let message = SyncMessage.update(update)

        if connectionState == .connected {
            if role == .host {
                server?.broadcast(message)
            } else {
                Task { try? await client?.send(message) }
            }
            outboundQueue[update.id] = (message, Date())
        } else {
            offlineQueue.append(message)
        }
    }

    /// 发布新建实体到网络
    func publishCreate(_ create: EntityCreate) {
        let message = SyncMessage.create(create)

        if connectionState == .connected {
            if role == .host {
                server?.broadcast(message)
            } else {
                Task { try? await client?.send(message) }
            }
        } else {
            offlineQueue.append(message)
        }
    }

    /// 发布删除实体到网络
    func publishDelete(_ delete: EntityDelete) {
        let message = SyncMessage.delete(delete)

        if connectionState == .connected {
            if role == .host {
                server?.broadcast(message)
            } else {
                Task { try? await client?.send(message) }
            }
        } else {
            offlineQueue.append(message)
        }
    }

    // MARK: - Helpers

    private func applyFieldUpdate(_ requirement: inout Requirement, field: String, value: CodableValue) {
        switch field {
        case "status":
            if let str = value.stringValue, let status = RequirementStatus(rawValue: str) {
                requirement.status = status
            }
        case "assignee", "assignees":
            if let str = value.stringValue {
                requirement.assignees = str.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            }
        case "title":
            if let str = value.stringValue {
                requirement.title = str
            }
        case "description":
            if let str = value.stringValue {
                requirement.description = str
            }
        case "priority":
            if let intVal = value.intValue, let priority = Priority(rawValue: intVal) {
                requirement.priority = priority
            }
        default:
            break
        }
    }

    private func sendAck(messageId: UUID, to peerId: String) {
        let ack = SyncMessage.ack(messageId: messageId)
        if role == .host {
            server?.send(ack, to: peerId)
        } else {
            Task { try? await client?.send(ack) }
        }
    }

    private func handlePeerConnected(_ peerId: String) {
        connectedPeerCount = server?.connectedPeerCount ?? 0
    }

    private func handlePeerDisconnected(_ peerId: String) {
        peers.removeAll { $0.id == peerId }
        connectedPeerCount = peers.count
    }
}
