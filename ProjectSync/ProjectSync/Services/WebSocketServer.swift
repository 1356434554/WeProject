import Foundation
import NIOCore
import NIOPosix
import NIOHTTP1
import NIOWebSocket

/// WebSocket 服务器 (Host 端)
/// 基于 swift-nio 实现，接受客户端连接并转发同步消息
final class WebSocketServer: @unchecked Sendable {

    // MARK: - Properties

    private var group: EventLoopGroup?
    private var channel: Channel?
    private let connectionsLock = NSLock()
    private var _connections: [String: WebSocketConnection] = [:]

    private let syncHandler: @Sendable (SyncMessage, String) -> Void
    private let onPeerConnected: @Sendable (String) -> Void
    private let onPeerDisconnected: @Sendable (String) -> Void

    var port: Int { Int(channel?.localAddress?.port ?? 0) }
    var isRunning: Bool { channel != nil }
    var connectedPeerCount: Int {
        connectionsLock.lock()
        defer { connectionsLock.unlock() }
        return _connections.count
    }

    // MARK: - Init

    init(
        onMessage: @escaping @Sendable (SyncMessage, String) -> Void,
        onPeerConnected: @escaping @Sendable (String) -> Void,
        onPeerDisconnected: @escaping @Sendable (String) -> Void
    ) {
        self.syncHandler = onMessage
        self.onPeerConnected = onPeerConnected
        self.onPeerDisconnected = onPeerDisconnected
    }

    // MARK: - Lifecycle

    /// 启动 WebSocket 服务器
    func start(port: Int = 0) async throws -> Int {
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 2)
        self.group = group

        let server = self

        let bootstrap = ServerBootstrap(group: group)
            .serverChannelOption(.backlog, value: 256)
            .serverChannelOption(.socketOption(.so_reuseaddr), value: 1)
            .childChannelInitializer { channel in
                let upgrader = NIOWebSocketServerUpgrader(
                    shouldUpgrade: { channel, head in
                        channel.eventLoop.makeSucceededFuture(HTTPHeaders())
                    },
                    upgradePipelineHandler: { channel, _ in
                        channel.pipeline.addHandler(WebSocketChannelHandler(server: server))
                    }
                )

                return channel.pipeline.configureHTTPServerPipeline(
                    withServerUpgrade: (
                        upgraders: [upgrader] as [any HTTPServerProtocolUpgrader],
                        completionHandler: { ctx in
                            // upgrade complete
                        }
                    )
                )
            }

        let ch = try await bootstrap.bind(host: "0.0.0.0", port: port).get()
        self.channel = ch

        let actualPort = ch.localAddress?.port ?? 0
        print("[WebSocketServer] 已启动，端口: \(actualPort)")
        return actualPort
    }

    /// 停止服务器
    func stop() async {
        try? await channel?.close()
        try? await group?.shutdownGracefully()
        channel = nil
        group = nil
        connectionsLock.lock()
        _connections.removeAll()
        connectionsLock.unlock()
        print("[WebSocketServer] 已停止")
    }

    // MARK: - 消息发送

    /// 广播消息给所有连接的客户端
    func broadcast(_ message: SyncMessage, except peerId: String? = nil) {
        guard let data = try? JSONEncoder().encode(message),
              let text = String(data: data, encoding: .utf8) else { return }

        connectionsLock.lock()
        let connections = _connections
        connectionsLock.unlock()

        for (id, conn) in connections where id != peerId {
            conn.send(text: text)
        }
    }

    /// 发送消息给指定客户端
    func send(_ message: SyncMessage, to peerId: String) {
        connectionsLock.lock()
        let conn = _connections[peerId]
        connectionsLock.unlock()

        guard let conn = conn,
              let data = try? JSONEncoder().encode(message),
              let text = String(data: data, encoding: .utf8) else { return }
        conn.send(text: text)
    }

    // MARK: - 连接管理

    func registerConnection(_ connection: WebSocketConnection, peerId: String) {
        connectionsLock.lock()
        _connections[peerId] = connection
        connectionsLock.unlock()
        onPeerConnected(peerId)
    }

    func removeConnection(peerId: String) {
        connectionsLock.lock()
        _connections.removeValue(forKey: peerId)
        connectionsLock.unlock()
        onPeerDisconnected(peerId)
    }

    func handleMessage(_ text: String, from peerId: String) {
        guard let data = text.data(using: .utf8),
              let message = try? JSONDecoder().decode(SyncMessage.self, from: data) else { return }
        syncHandler(message, peerId)
    }
}

// MARK: - WebSocket Connection Wrapper

final class WebSocketConnection: @unchecked Sendable {
    let peerId: String
    private var context: ChannelHandlerContext?
    private let lock = NSLock()

    init(peerId: String) {
        self.peerId = peerId
    }

    func setContext(_ ctx: ChannelHandlerContext) {
        lock.lock()
        self.context = ctx
        lock.unlock()
    }

    func send(text: String) {
        lock.lock()
        guard let ctx = context else {
            lock.unlock()
            return
        }
        lock.unlock()

        var buffer = ctx.channel.allocator.buffer(capacity: text.utf8.count)
        buffer.writeString(text)
        let frame = WebSocketFrame(fin: true, opcode: .text, data: buffer)
        ctx.writeAndFlush(NIOAny(frame), promise: nil)
    }

    func close() {
        lock.lock()
        guard let ctx = context else {
            lock.unlock()
            return
        }
        lock.unlock()

        var buffer = ctx.channel.allocator.buffer(capacity: 0)
        let frame = WebSocketFrame(fin: true, opcode: .connectionClose, data: buffer)
        ctx.writeAndFlush(NIOAny(frame), promise: nil)
        ctx.close(promise: nil)
    }
}

// MARK: - Channel Handler

private final class WebSocketChannelHandler: ChannelInboundHandler {
    typealias InboundIn = WebSocketFrame
    typealias OutboundOut = WebSocketFrame

    private let server: WebSocketServer
    private var peerId: String?
    private var connection: WebSocketConnection?

    init(server: WebSocketServer) {
        self.server = server
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let frame = unwrapInboundIn(data)

        switch frame.opcode {
        case .text:
            var frameData = frame.unmaskedData
            guard let text = frameData.readString(length: frameData.readableBytes) else { return }
            handleText(text, context: context)

        case .ping:
            let emptyBuffer = context.channel.allocator.buffer(capacity: 0)
            let pong = WebSocketFrame(fin: true, opcode: .pong, data: emptyBuffer)
            context.writeAndFlush(wrapOutboundOut(pong), promise: nil)

        case .connectionClose:
            handleDisconnect()
            context.close(promise: nil)

        default:
            break
        }
    }

    func channelInactive(context: ChannelHandlerContext) {
        handleDisconnect()
    }

    private func handleText(_ text: String, context: ChannelHandlerContext) {
        // 如果还没有 peerId，尝试解析 hello 消息
        if peerId == nil {
            if let data = text.data(using: .utf8),
               let message = try? JSONDecoder().decode(SyncMessage.self, from: data),
               case .hello(let id, _, _) = message {
                self.peerId = id
                let conn = WebSocketConnection(peerId: id)
                conn.setContext(context)
                self.connection = conn
                server.registerConnection(conn, peerId: id)
            }
        }

        if let peerId = peerId {
            server.handleMessage(text, from: peerId)
        }
    }

    private func handleDisconnect() {
        if let peerId = peerId {
            server.removeConnection(peerId: peerId)
        }
    }
}
