import Foundation
import Network

/// Bonjour 服务浏览器 (Client 端)
/// 搜索局域网中匹配项目码的服务
@MainActor
final class BonjourBrowser: ObservableObject {

    // MARK: - Published State

    @Published var isSearching = false
    @Published var foundHost: DiscoveredHost?

    struct DiscoveredHost: Sendable {
        let name: String
        let endpoint: NWEndpoint
        let code: String
    }

    // MARK: - Private

    private var browser: NWBrowser?
    private var targetCode: String = ""
    private var onFoundHandler: ((DiscoveredHost) -> Void)?

    // MARK: - Lifecycle

    /// 开始搜索指定项目码的服务
    func startBrowsing(forCode code: String, onFound: @escaping (DiscoveredHost) -> Void) {
        self.targetCode = code.uppercased()
        self.onFoundHandler = onFound

        let descriptor = NWBrowser.Descriptor.bonjour(
            type: Constants.Network.bonjourServiceType,
            domain: Constants.Network.bonjourDomain
        )

        let parameters = NWParameters()
        parameters.includePeerToPeer = true

        browser = NWBrowser(for: descriptor, using: parameters)

        browser?.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                self?.handleStateChange(state)
            }
        }

        browser?.browseResultsChangedHandler = { [weak self] results, changes in
            Task { @MainActor [weak self] in
                self?.handleResults(results)
            }
        }

        browser?.start(queue: .main)
        isSearching = true
    }

    /// 停止搜索
    func stopBrowsing() {
        browser?.cancel()
        browser = nil
        isSearching = false
    }

    // MARK: - Private

    private func handleStateChange(_ state: NWBrowser.State) {
        switch state {
        case .ready:
            print("[BonjourBrowser] 正在搜索项目码: \(targetCode)")

        case .failed(let error):
            print("[BonjourBrowser] 搜索失败: \(error)")
            isSearching = false

        case .cancelled:
            isSearching = false

        default:
            break
        }
    }

    private func handleResults(_ results: Set<NWBrowser.Result>) {
        for result in results {
            // 检查服务名称是否包含项目码
            if case .service(let name, _, _, _) = result.endpoint {
                // 服务名格式: "ProjectSync-{CODE}"
                if name.contains(targetCode) {
                    let host = DiscoveredHost(
                        name: name,
                        endpoint: result.endpoint,
                        code: targetCode
                    )
                    foundHost = host
                    onFoundHandler?(host)
                    print("[BonjourBrowser] 找到匹配服务: \(name)")
                    stopBrowsing()
                    return
                }
            }
        }
    }

    deinit {
        browser?.cancel()
    }
}
