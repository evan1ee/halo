#if canImport(UIKit)
import SwiftUI
import UIKit

/// Which ways Halo may turn (M21-8): an iPhone stays portrait except while a picture or video fills the screen; an iPad
/// turns anywhere. The app delegate answers with `supported(for:)`; a viewer says it is up with `turnsWithPhone()`.
@MainActor
public enum MediaOrientation {
    fileprivate(set) static var viewers = 0

    public static func supported(for idiom: UIUserInterfaceIdiom) -> UIInterfaceOrientationMask {
        guard idiom == .phone else { return .all }
        return viewers > 0 ? .allButUpsideDown : .portrait
    }
}

public extension View {
    /// For a view that fills the screen with a picture or video: an iPhone may turn while it is up.
    func turnsWithPhone() -> some View { background(MediaRotationAnchor().accessibilityHidden(true)) }
}

private struct MediaRotationAnchor: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> MediaRotationController { MediaRotationController() }
    func updateUIViewController(_ controller: MediaRotationController, context: Context) {}
}

/// Counts its viewer in while it is on screen and tells UIKit to ask again which ways the app may turn.
final class MediaRotationController: UIViewController {
    private weak var scene: UIWindowScene?
    private var isCounted = false

    override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        scene = view.window?.windowScene
        guard !isCounted else { return }
        isCounted = true
        MediaOrientation.viewers += 1
        orientationsChanged()
    }

    /// As the viewer starts to leave, so an iPhone turns back along with the dismissal, not after it.
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        guard isCounted else { return }
        isCounted = false
        MediaOrientation.viewers -= 1
        orientationsChanged()
    }

    private func orientationsChanged() {
        guard let scene else { return }
        var next = scene.keyWindow?.rootViewController
        while let controller = next {
            controller.setNeedsUpdateOfSupportedInterfaceOrientations()
            next = controller.presentedViewController
        }
        if MediaOrientation.viewers == 0, scene.traitCollection.userInterfaceIdiom == .phone {
            // The phone may still be held sideways: ask for portrait rather than wait for it to be turned back.
            scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait))
        }
    }
}
#endif
