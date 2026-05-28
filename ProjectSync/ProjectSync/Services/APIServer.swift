import Foundation
import NIOCore
import NIOPosix
import NIOHTTP1

/// 本地 HTTP API 服务器 (localhost:9800)
/// 允许任何 agent/脚本通过 REST API 操作项目
final class APIServer: @unchecked Sendable {

    private var group: EventLoopGroup?
    private var channel: Channel?
    private let port: Int

    // 回调 (在 MainActor 上执行)
    private let handler: @Sendable (APIRequest) async -> APIResponse

    var isRunning: Bool { channel != nil }

    init(port: Int = 9800, handler: @escaping @Sendable (APIRequest) async -> APIResponse) {
        self.port = port
        self.handler = handler
    }

    func start() async throws {
        let group = MultiThreadedEventLoopGroup(numberOfThreads: 1)
        self.group = group

        let apiHandler = self.handler

        let bootstrap = ServerBootstrap(group: group)
            .serverChannelOption(.backlog, value: 64)
            .serverChannelOption(.socketOption(.so_reuseaddr), value: 1)
            .childChannelInitializer { channel in
                channel.pipeline.configureHTTPServerPipeline().flatMap {
                    channel.pipeline.addHandler(HTTPAPIHandler(apiHandler: apiHandler))
                }
            }

        let ch = try await bootstrap.bind(host: "127.0.0.1", port: port).get()
        self.channel = ch
        print("[APIServer] HTTP API 已启动: http://localhost:\(port)/api/")
    }

    func stop() async {
        try? await channel?.close()
        try? await group?.shutdownGracefully()
        channel = nil
        group = nil
    }
}

// MARK: - API 请求/响应模型

struct APIRequest: Sendable {
    let method: String   // GET, POST, PATCH, DELETE
    let path: String     // /api/requirements
    let body: Data?
}

struct APIResponse: Sendable {
    let status: Int
    let body: Data

    static func json(_ value: Any, status: Int = 200) -> APIResponse {
        let data = (try? JSONSerialization.data(withJSONObject: value, options: .prettyPrinted)) ?? Data()
        return APIResponse(status: status, body: data)
    }

    static func encodable<T: Encodable>(_ value: T, status: Int = 200) -> APIResponse {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = .prettyPrinted
        let data = (try? encoder.encode(value)) ?? Data()
        return APIResponse(status: status, body: data)
    }

    static func error(_ message: String, status: Int = 400) -> APIResponse {
        let dict = ["error": message]
        return json(dict, status: status)
    }

    static func ok(_ message: String = "success") -> APIResponse {
        return json(["status": "ok", "message": message])
    }
}

// MARK: - NIO HTTP Handler

private final class HTTPAPIHandler: ChannelInboundHandler, RemovableChannelHandler {
    typealias InboundIn = HTTPServerRequestPart
    typealias OutboundOut = HTTPServerResponsePart

    private let apiHandler: @Sendable (APIRequest) async -> APIResponse
    private var requestHead: HTTPRequestHead?
    private var body = Data()

    init(apiHandler: @escaping @Sendable (APIRequest) async -> APIResponse) {
        self.apiHandler = apiHandler
    }

    func channelRead(context: ChannelHandlerContext, data: NIOAny) {
        let part = unwrapInboundIn(data)

        switch part {
        case .head(let head):
            requestHead = head
            body = Data()

        case .body(var buffer):
            if let bytes = buffer.readBytes(length: buffer.readableBytes) {
                body.append(contentsOf: bytes)
            }

        case .end:
            guard let head = requestHead else { return }

            let request = APIRequest(
                method: head.method.rawValue,
                path: head.uri,
                body: body.isEmpty ? nil : body
            )

            let ctx = context
            let handler = apiHandler

            // 异步处理请求
            Task {
                let response = await handler(request)
                ctx.eventLoop.execute {
                    self.writeResponse(context: ctx, response: response)
                }
            }
        }
    }

    private func writeResponse(context: ChannelHandlerContext, response: APIResponse) {
        let status = HTTPResponseStatus(statusCode: response.status)
        var headers = HTTPHeaders()
        headers.add(name: "Content-Type", value: "application/json; charset=utf-8")
        headers.add(name: "Content-Length", value: "\(response.body.count)")
        headers.add(name: "Access-Control-Allow-Origin", value: "*")
        headers.add(name: "Access-Control-Allow-Methods", value: "GET, POST, PATCH, DELETE, OPTIONS")
        headers.add(name: "Access-Control-Allow-Headers", value: "Content-Type")

        let head = HTTPResponseHead(version: .http1_1, status: status, headers: headers)
        context.write(wrapOutboundOut(.head(head)), promise: nil)

        var buffer = context.channel.allocator.buffer(capacity: response.body.count)
        buffer.writeBytes(response.body)
        context.write(wrapOutboundOut(.body(.byteBuffer(buffer))), promise: nil)

        context.writeAndFlush(wrapOutboundOut(.end(nil)), promise: nil)
    }

    func errorCaught(context: ChannelHandlerContext, error: Error) {
        context.close(promise: nil)
    }
}
