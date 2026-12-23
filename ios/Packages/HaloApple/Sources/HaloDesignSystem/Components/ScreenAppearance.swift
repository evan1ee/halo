#if canImport(UIKit)
import SwiftUI
import UIKit

/// Reports when a screen has actually finished appearing or disappearing. SwiftUI's `onAppear` fires as a navigation
/// transition starts; UIKit's `viewDidAppear` fires once it has ended. Put it in the screen's `background`.
public struct ScreenAppearance: UIViewControllerRepresentable {
    private let onChange: @MainActor (Bool) -> Void

    public init(onChange: @escaping @MainActor (Bool) -> Void) { self.onChange = onChange }

    public func makeUIViewController(context: Context) -> Controller { Controller() }
    public func updateUIViewController(_ controller: Controller, context: Context) { controller.onChange = onChange }

    public final class Controller: UIViewController {
        var onChange: (@MainActor (Bool) -> Void)?

        override public func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            onChange?(true)
        }

        override public func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            onChange?(false)
        }
    }
}
#endif
