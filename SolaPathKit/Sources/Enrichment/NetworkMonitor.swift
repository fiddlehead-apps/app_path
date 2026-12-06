import Domain
import Foundation
#if canImport(Network)
import Network
import Synchronization

/// Whether the phone is online (`NWPathMonitor`). The geocode queue pauses while it's offline.
public final class NetworkMonitor: NetworkStatus, Sendable {
    private let monitor = NWPathMonitor()
    private let online = Mutex(true)

    public init() {
        monitor.pathUpdateHandler = { [weak self] path in
            self?.online.withLock { $0 = path.status == .satisfied }
        }
        monitor.start(queue: DispatchQueue(label: "SolaPath.NetworkMonitor"))
    }

    deinit { monitor.cancel() }

    public var isOnline: Bool { online.withLock { $0 } }
}
#endif
