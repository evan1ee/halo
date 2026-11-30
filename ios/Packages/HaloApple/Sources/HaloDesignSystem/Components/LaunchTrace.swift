#if canImport(UIKit) && DEBUG
import QuartzCore
import SwiftUI
import UIKit

/// Debug-only startup trace: what the chat list does during app launch (hunting a visual flash at launch).
///
/// With the launch argument `-halo.debug.launchTrace YES`, call sites record `(ms since the first note, event)` and
/// `LaunchTraceView` exposes them as the accessibility value of the element `launch-trace` ("ms:event;ms:event;…").
/// Nothing is recorded otherwise, and Release builds only contain no-op stubs.
@MainActor
public enum LaunchTrace {
    public static var isEnabled: Bool { UserDefaults.standard.bool(forKey: "halo.debug.launchTrace") }

    private static var origin: CFTimeInterval?
    private static var entries: [(ms: Int, event: String)] = []
    private static var limitedCounts: [String: Int] = [:]
    private static let capacity = 400

    public static var events: [String] { entries.map { "\($0.ms):\($0.event)" } }

    public static func note(_ event: String) {
        guard isEnabled else { return }
        let now = CACurrentMediaTime()
        let start = origin ?? now
        origin = start
        entries.append((Int((now - start) * 1000), event))
        if entries.count > capacity { entries.removeFirst(entries.count - capacity) }
    }

    /// Notes `event` only the first `limit` times it is reported.
    public static func noteLimited(_ event: String, limit: Int) {
        guard isEnabled else { return }
        let count = limitedCounts[event, default: 0]
        guard count < limit else { return }
        limitedCounts[event] = count + 1
        note(event)
    }
}

public struct LaunchTraceView: UIViewRepresentable {
    public init() {}

    public func makeUIView(context: Context) -> TraceView { TraceView() }
    public func updateUIView(_ uiView: TraceView, context: Context) {}

    public final class TraceView: UIView {
        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            isAccessibilityElement = true
            accessibilityIdentifier = "launch-trace"
            accessibilityLabel = "Launch trace"  // l10n:exempt: debug trace
        }

        required init?(coder: NSCoder) { nil }

        override public var accessibilityValue: String? {
            get { MainActor.assumeIsolated { LaunchTrace.events.joined(separator: ";") } }
            set {}
        }
    }
}
#else
/// Release stub: call sites need no `#if`.
@MainActor
public enum LaunchTrace {
    public static var isEnabled: Bool { false }
    public static func note(_ event: String) {}
    public static func noteLimited(_ event: String, limit: Int) {}
}
#endif
