import AVFoundation

public enum CameraAccess {
    /// Vrai si l'app peut lire la caméra (donc l'écran de l'iPhone). Demande l'autorisation la première fois.
    public static func request() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: true
        case .notDetermined: await AVCaptureDevice.requestAccess(for: .video)
        default: false
        }
    }
}
