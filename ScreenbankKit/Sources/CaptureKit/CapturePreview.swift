import AVFoundation
import SwiftUI

/// Aperçu en direct d'une session AVFoundation (seul code AppKit du module).
public struct CapturePreview: NSViewRepresentable {
    let session: AVCaptureSession

    public init(session: AVCaptureSession) {
        self.session = session
    }

    public func makeNSView(context: Context) -> NSView {
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspect
        let view = NSView()
        view.layer = layer // vue « layer-hosting » : la couche suit la taille de la vue
        view.wantsLayer = true
        return view
    }

    public func updateNSView(_ nsView: NSView, context: Context) {}
}
