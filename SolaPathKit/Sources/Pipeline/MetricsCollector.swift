import Foundation
import Store
#if canImport(MetricKit) && os(iOS)
import MetricKit

/// Stores MetricKit's daily payloads (`MetricDay`) for the Diagnostics screen. On-device only.
public final class MetricsCollector: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    let writer: StoreWriter

    public init(writer: StoreWriter) {
        self.writer = writer
        super.init()
        MXMetricManager.shared.add(self)
    }

    public func didReceive(_ payloads: [MXMetricPayload]) {
        let items = payloads.map { ($0.timeStampBegin, $0.jsonRepresentation()) }
        Task { [writer] in
            for (day, data) in items { try? await writer.addMetricDay(day: day, payload: data) }
        }
    }
}
#endif
