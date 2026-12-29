#if canImport(UIKit)
import AVFoundation
import CoreImage
import HaloDomain
import SwiftUI
import UIKit

/// The camera's picture, reading QR codes. Nothing is recorded or kept.
struct QRScannerView: UIViewRepresentable {
    let onCode: @MainActor (QRSignInCode) -> Void
    let onFailure: @MainActor () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.videoGravity = .resizeAspectFill
        if let camera = CameraSession(delegate: context.coordinator) {
            view.previewLayer.session = camera.session
            context.coordinator.camera = camera
            camera.start()
        } else {
            let onFailure = onFailure
            Task { onFailure() }  // not during the view update
        }
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}

    static func dismantleUIView(_ view: PreviewView, coordinator: Coordinator) {
        coordinator.camera?.stop()
        view.previewLayer.session = nil
    }

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        // `layerClass` above decides the layer's type.
        var previewLayer: AVCaptureVideoPreviewLayer { layer as? AVCaptureVideoPreviewLayer ?? AVCaptureVideoPreviewLayer() }

        override func layoutSubviews() {
            super.layoutSubviews()
            guard let connection = previewLayer.connection, let orientation = window?.windowScene?.effectiveGeometry.interfaceOrientation else { return }
            let angle: CGFloat = switch orientation {
            case .landscapeLeft: 180
            case .landscapeRight: 0
            case .portraitUpsideDown: 270
            default: 90
            }
            if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
        }
    }

    @MainActor
    final class Coordinator: NSObject, @preconcurrency AVCaptureMetadataOutputObjectsDelegate {
        fileprivate var camera: CameraSession?
        private let onCode: @MainActor (QRSignInCode) -> Void

        init(onCode: @escaping @MainActor (QRSignInCode) -> Void) { self.onCode = onCode }

        // Called on the main queue, which `CameraSession` asks for.
        func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objects: [AVMetadataObject], from connection: AVCaptureConnection) {
            for case let object as AVMetadataMachineReadableCodeObject in objects {
                // Not `stringValue`: a sign-in code is bytes, which the text loses.
                guard let descriptor = object.descriptor as? CIQRCodeDescriptor, let code = Self.code(descriptor) else { continue }
                onCode(code)
                return
            }
        }

        nonisolated static func code(_ descriptor: CIQRCodeDescriptor) -> QRSignInCode? {
            QRPayloadReader.bytes(payload: descriptor.errorCorrectedPayload, version: descriptor.symbolVersion).map(QRSignInCode.init(bytes:))
        }
    }
}

/// `@unchecked Sendable` justification: the session is set up before anybody else sees it; afterwards it is only started and stopped,
/// on `queue`, as Apple asks (both calls block).
private final class CameraSession: @unchecked Sendable {
    let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "one.mbm.halo.qr-scanner")

    /// `nil` when this device has no camera that can be used.
    @MainActor
    init?(delegate: any AVCaptureMetadataOutputObjectsDelegate) {
        let output = AVCaptureMetadataOutput()
        guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input), session.canAddOutput(output) else { return nil }
        session.addInput(input)
        session.addOutput(output)
        guard output.availableMetadataObjectTypes.contains(.qr) else { return nil }
        output.metadataObjectTypes = [.qr]
        output.setMetadataObjectsDelegate(delegate, queue: .main)
    }

    func start() { queue.async { self.session.startRunning() } }
    func stop() { queue.async { self.session.stopRunning() } }
}
#endif
