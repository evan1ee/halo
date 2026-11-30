#if os(iOS)
import Foundation
import MetricKit

/// Receives MetricKit's payloads (about once a day; crashes and hangs at the next launch) and keeps them in a `MetricPayloadStore`.
/// Create one at launch and keep it: iOS delivers only while a subscriber exists.
public final class MetricKitRecorder: NSObject, MXMetricManagerSubscriber, Sendable {
    private let store: MetricPayloadStore

    public init(store: MetricPayloadStore) {
        self.store = store
        super.init()
    }

    public func start() { MXMetricManager.shared.add(self) }

    public func didReceive(_ payloads: [MXMetricPayload]) {
        let box = Delivered(payloads: payloads)
        LargeStackThread.run(name: "halo.metrickit.metrics") { [store] in
            for payload in box.payloads { store.save(payload.jsonRepresentation(), kind: .metrics) }
        }
    }

    /// `jsonRepresentation()` recurses once per level of a hang's or crash's call-stack tree; on MetricKit's own queue a deep
    /// tree overflowed the stack, and iOS delivered the payload again at the next launch (SIGBUS in `_writeJSONObject`,
    /// iPhone 16, 2026-11-30, D140). It runs on a thread with a large stack instead.
    public func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let box = Delivered(payloads: payloads)
        LargeStackThread.run(name: "halo.metrickit.diagnostics") { [store] in
            for payload in box.payloads { store.save(payload.jsonRepresentation(), kind: .diagnostics) }
        }
    }
}

/// `@unchecked Sendable` justification (AGENTS.md §9): MetricKit hands the payloads over and never changes them; the one
/// thread that serialises them only reads them.
private struct Delivered<Payload>: @unchecked Sendable {
    let payloads: [Payload]
}
#endif
