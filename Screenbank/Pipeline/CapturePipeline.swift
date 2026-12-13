import CaptureKit
import CoreGraphics
import DetectionKit
import Foundation
import LibraryKit
import os
import ProcessingKit

/// Pendant une session : échantillonne le flux, détecte les nouveaux écrans et les enregistre dans la bibliothèque.
/// Tout se passe hors du main thread (voir .claude/01-architecture.md).
actor CapturePipeline {
    nonisolated struct Capture: Identifiable, Sendable {
        let id: UUID
        let flow: String
        let number: Int
        let isManual: Bool
        let thumbnail: CGImage
    }

    nonisolated struct Start: Sendable {
        let root: URL
        let app: String
        let appCategory: String?
        let appVersion: String?
        let device: SessionDocument.Device
        let flow: String
        let settings: DetectionSettings
        let sampleInterval: Duration
        let statusBar: StatusBarMode
    }

    nonisolated enum Event: Sendable {
        case detection(DetectionEvent)
        case captured(Capture)
        case removed(UUID)
        case failed(String)
    }

    nonisolated let events: AsyncStream<Event>
    private let continuation: AsyncStream<Event>.Continuation
    private let service: CaptureService
    private let store: LibraryStore
    private let enricher: ScreenEnricher
    private let engine = DetectionEngine()
    private var sessionURL: URL?
    private var flowID: UUID?
    private var flowName = ""
    private var captures: [Capture] = []
    private var isRunning = false
    private var sampleInterval = Duration.milliseconds(200)
    private var statusBar = StatusBarMode.keep
    private var sampler: Task<Void, Never>?

    init(service: CaptureService, store: LibraryStore, enricher: ScreenEnricher) {
        self.service = service
        self.store = store
        self.enricher = enricher
        (events, continuation) = AsyncStream.makeStream(of: Event.self)
    }

    /// Crée la session dans la bibliothèque et lance la détection. Renvoie l'identifiant de session.
    func start(_ start: Start) async throws -> UUID {
        let session = try await store.createSession(
            in: start.root, app: start.app, category: start.appCategory, appVersion: start.appVersion,
            device: start.device, firstFlow: start.flow)
        sessionURL = session.url
        flowID = session.document.flows.first?.id
        flowName = session.document.flows.first?.name ?? start.flow
        captures = []
        sampleInterval = start.sampleInterval
        statusBar = start.statusBar
        await engine.reset()
        await engine.update(start.settings)
        isRunning = true
        sampler?.cancel()
        sampler = Task { await sample() }
        log.notice("Session : \(session.url.path(percentEncoded: false), privacy: .public)")
        return session.document.id
    }

    func setRunning(_ running: Bool) async {
        if running, !isRunning { await engine.rearm() }
        isRunning = running
    }

    func stop() async {
        sampler?.cancel()
        sampler = nil
        isRunning = false
        if let sessionURL { _ = try? await store.edit(sessionURL) { try $0.finish() } }
        sessionURL = nil
        flowID = nil
    }

    func update(_ settings: DetectionSettings, sampleInterval: Duration) async {
        self.sampleInterval = sampleInterval
        await engine.update(settings)
    }

    /// Passe à un nouveau flow (« Flow 2 »…) et renvoie son nom.
    func newFlow() async -> String? {
        guard let sessionURL else { return nil }
        do {
            let (id, name) = try await store.edit(sessionURL) { session in
                let id = try session.addFlow(named: "Flow \(session.document.flows.count + 1)")
                return (id, session.document.flows.first { $0.id == id }?.name ?? "")
            }
            flowID = id
            flowName = name
            return name
        } catch {
            continuation.yield(.failed(error.localizedDescription))
            return nil
        }
    }

    /// Capture l'image courante, même si elle bouge ou est un doublon (⌘↩).
    func forceCapture() async {
        guard sessionURL != nil, let (frame, age) = service.latestFrame(), age < .seconds(1),
              let gray = GrayImage(pixelBuffer: frame.pixelBuffer)
        else {
            continuation.yield(.failed("Aucune image récente à capturer."))
            return
        }
        do {
            let id = try await engine.forceCapture(gray)
            try await save(frame, id: id, isManual: true)
        } catch {
            continuation.yield(.failed(error.localizedDescription))
        }
    }

    /// Met la dernière capture à la Corbeille (⌘Z).
    func undoLast() async {
        guard let sessionURL, let last = captures.popLast() else { return }
        do {
            try await store.edit(sessionURL) { session in
                try session.deleteScreens([last.id]) { try FileManager.default.trashItem(at: $0, resultingItemURL: nil) }
            }
            await engine.removeCapture(last.id)
            continuation.yield(.removed(last.id))
        } catch {
            captures.append(last)
            continuation.yield(.failed(error.localizedDescription))
        }
    }

    private func sample() async {
        let clock = ContinuousClock()
        let start = clock.now
        while !Task.isCancelled {
            try? await clock.sleep(for: sampleInterval)
            // Image vieille de plus de 0,5 s : iPhone verrouillé ou débranché, on n'analyse pas une image figée.
            guard isRunning, let (frame, age) = service.latestFrame(), age < .milliseconds(500),
                  let gray = GrayImage(pixelBuffer: frame.pixelBuffer)
            else { continue }
            do {
                let event = try await engine.process(gray, at: clock.now - start)
                continuation.yield(.detection(event))
                switch event {
                case .captured(let id, let closest):
                    log.notice("Capturé (plus proche : pixels \(closest?.pixelRatio ?? -1), empreinte \(closest?.printDistance ?? -1))")
                    try await save(frame, id: id, isManual: false)
                case .duplicate(_, let similarity):
                    log.notice("Doublon (pixels \(similarity.pixelRatio), empreinte \(similarity.printDistance))")
                default:
                    break
                }
            } catch {
                continuation.yield(.failed(error.localizedDescription))
            }
        }
    }

    private func save(_ frame: Frame, id: UUID, isManual: Bool) async throws {
        guard let sessionURL, let flowID else { return }
        guard let image = frame.makeImage() else { throw CocoaError(.fileWriteUnknown) }
        let visible = StatusBar.apply(statusBar, to: image)
        let isProcessed = visible !== image
        let screen = try await store.edit(sessionURL) { session in
            try session.addScreen(
                id: id, toFlow: flowID, mode: isManual ? .manual : .auto, width: visible.width, height: visible.height,
                statusBar: isProcessed ? StatusBarMode.crop.rawValue : StatusBarMode.keep.rawValue,
                write: { try PNGWriter.write(image, to: $0) },
                writeVisible: isProcessed ? { try PNGWriter.write(visible, to: $0) } : nil)
        }
        let capture = Capture(
            id: id, flow: flowName, number: screen.order + 1, isManual: isManual,
            thumbnail: Thumbnail.make(from: image, height: 440) ?? image)
        captures.append(capture)
        continuation.yield(.captured(capture))
        await enricher.enqueue([ScreenEnricher.Job(sessionURL: sessionURL, screenID: id)])
    }
}
