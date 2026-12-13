import AVFoundation
import Synchronization

/// État du flux : dernière image reçue et son âge.
public struct FrameInfo: Sendable {
    /// Taille de la dernière image ; 0 si aucune image reçue.
    public let width: Int
    public let height: Int
    /// Luminance de la dernière image ; `nil` si aucune image reçue.
    public let luminance: Double?
    /// Temps depuis la dernière image (ou depuis le branchement du flux). L'iPhone verrouillé n'envoie plus rien.
    public let age: Duration
}

/// Flux vidéo d'un iPhone. Toute la configuration AVFoundation passe par cet actor,
/// qui s'exécute sur la file série où arrivent aussi les images.
public actor CaptureService {
    // SAFETY: partagée avec la couche d'aperçu (main thread), qui ne fait que s'y attacher ;
    // configuration, démarrage et arrêt passent tous par cet actor.
    public nonisolated(unsafe) let session = AVCaptureSession()
    /// Erreurs survenues pendant que le flux tourne (appareil pris par une autre app…).
    public nonisolated let errors: AsyncStream<CaptureError>

    private let queue: DispatchSerialQueue
    private let output: AVCaptureVideoDataOutput
    private let receiver = FrameReceiver()
    private var input: AVCaptureDeviceInput?

    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    public init() {
        let queue = DispatchSerialQueue(label: "Screenbank.capture")
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(receiver, queue: queue)
        self.queue = queue
        self.output = output

        let (errors, continuation) = AsyncStream.makeStream(of: CaptureError.self, bufferingPolicy: .bufferingNewest(1))
        self.errors = errors
        NotificationCenter.default.addObserver(
            forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil
        ) { notification in
            continuation.yield(CaptureError(notification.userInfo?[AVCaptureSessionErrorKey] as? any Error))
        }
    }

    /// Branche le flux sur l'appareil `deviceID`, ou le coupe si `nil`. Sans effet si rien ne change.
    public func setDevice(_ deviceID: String?) throws(CaptureError) {
        guard deviceID != input?.device.uniqueID else { return }
        log.notice("Flux : \(deviceID ?? "coupé", privacy: .public)")

        session.beginConfiguration()
        if let input { session.removeInput(input) }
        input = nil
        receiver.reset()
        guard let deviceID else {
            session.commitConfiguration()
            session.stopRunning()
            return
        }
        do {
            guard let device = AVCaptureDevice(uniqueID: deviceID) else { throw CaptureError.deviceNotFound }
            let newInput = try AVCaptureDeviceInput(device: device)
            guard session.canAddInput(newInput) else { throw CaptureError.cannotUseDevice }
            session.addInput(newInput)
            input = newInput
            if session.outputs.isEmpty, session.canAddOutput(output) { session.addOutput(output) }
            session.commitConfiguration()
        } catch {
            session.commitConfiguration()
            session.stopRunning()
            throw error as? CaptureError ?? CaptureError(error)
        }
        if !session.isRunning { session.startRunning() }
    }

    /// État du flux, ou `nil` s'il est coupé.
    public func snapshot() -> FrameInfo? {
        guard input != nil else { return nil }
        let (frame, receivedAt) = receiver.latest()
        return FrameInfo(
            width: frame?.width ?? 0, height: frame?.height ?? 0, luminance: frame?.meanLuminance,
            age: .now - receivedAt)
    }

    /// Dernière image reçue et son âge, sans attendre l'actor (lue à 5 img/s par la détection).
    public nonisolated func latestFrame() -> (frame: Frame, age: Duration)? {
        let (frame, receivedAt) = receiver.latest()
        return frame.map { ($0, .now - receivedAt) }
    }
}

/// Garde la dernière image reçue. Écrit sur la file de capture, lisible de partout.
private final class FrameReceiver: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, Sendable {
    private let state = Mutex<(frame: Frame?, receivedAt: ContinuousClock.Instant)>((nil, .now))

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = sampleBuffer.imageBuffer else { return }
        let frame = Frame(pixelBuffer: buffer, time: sampleBuffer.presentationTimeStamp)
        state.withLock { $0 = (frame, .now) }
    }

    func latest() -> (Frame?, ContinuousClock.Instant) {
        state.withLock { ($0.frame, $0.receivedAt) }
    }

    func reset() {
        state.withLock { $0 = (nil, .now) }
    }
}
