import CaptureKit
import DetectionKit
import Foundation
import LibraryKit
import os
import ProcessingKit
import SwiftUI

/// Appareils, flux, session de capture et réglages de détection.
@Observable
final class CaptureModel {
    enum Permission {
        case unknown
        case granted
        case denied
    }

    /// Dernier résultat notable de la détection, pour l'indicateur.
    enum DetectionStatus {
        case moving
        case settling
        case duplicate
        case captured
    }

    // MARK: Appareils et flux

    private(set) var permission = Permission.unknown
    private(set) var devices: [CaptureDeviceInfo] = []
    var selectedDeviceID: String? {
        didSet {
            guard selectedDeviceID != oldValue else { return }
            UserDefaults.standard.set(selectedDeviceID, forKey: "lastDeviceID")
            updateStream()
        }
    }
    private(set) var resolution: CGSize?
    private(set) var screenAlert: ScreenWatch.Alert?
    private(set) var errorMessage: String?
    /// Le mode Capture est affiché : l'aperçu tourne même sans session.
    var isVisible = false {
        didSet { updateStream() }
    }

    // MARK: Session

    private(set) var state = SessionState.idle
    private(set) var flowName = ""
    private(set) var captures: [CapturePipeline.Capture] = []
    private(set) var detection: DetectionStatus?
    var isStartSheetPresented = false

    // MARK: Réglages de détection

    var sensitivity = Sensitivity(rawValue: UserDefaults.standard.string(forKey: "sensitivity") ?? "") ?? .normal {
        didSet {
            UserDefaults.standard.set(sensitivity.rawValue, forKey: "sensitivity")
            applySettings()
        }
    }
    var ignoresStatusBar = UserDefaults.standard.object(forKey: "ignoresStatusBar") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(ignoresStatusBar, forKey: "ignoresStatusBar")
            applySettings()
        }
    }
    var sampleRate = UserDefaults.standard.object(forKey: "sampleRate") as? Double ?? 5 {
        didSet {
            UserDefaults.standard.set(sampleRate, forKey: "sampleRate")
            applySettings()
        }
    }
    var stabilityMilliseconds = UserDefaults.standard.object(forKey: "stabilityMilliseconds") as? Double ?? 400 {
        didSet {
            UserDefaults.standard.set(stabilityMilliseconds, forKey: "stabilityMilliseconds")
            applySettings()
        }
    }
    /// Traitement de la barre de statut appliqué aux nouvelles captures.
    var statusBarMode = StatusBarMode(rawValue: UserDefaults.standard.string(forKey: "statusBarMode") ?? "") ?? .keep {
        didSet { UserDefaults.standard.set(statusBarMode.rawValue, forKey: "statusBarMode") }
    }
    var ignoresKeyboard = false {
        didSet { applySettings() }
    }
    var customZones: [CGRect] = [] {
        didSet { applySettings() }
    }
    var isDrawingZone = false

    let library: LibraryModel
    let service = CaptureService()
    let pipeline: CapturePipeline
    private let queue = SerialQueue()

    init(library: LibraryModel) {
        self.library = library
        pipeline = CapturePipeline(service: service, store: library.store, enricher: library.enricher)
    }

    var selectedDevice: CaptureDeviceInfo? {
        devices.first { $0.id == selectedDeviceID }
    }

    var isSessionActive: Bool { state != .idle }

    var canToggle: Bool {
        state != .disconnected && (state != .idle || selectedDevice != nil)
    }

    var canUndoCapture: Bool { isSessionActive && !captures.isEmpty && !isStartSheetPresented }

    var toggleTitle: LocalizedStringKey {
        switch state {
        case .idle: "Démarrer…"
        case .running: "Pause"
        case .paused, .disconnected: "Reprendre"
        }
    }

    var detectionSettings: DetectionSettings {
        var settings = DetectionSettings(sensitivity: sensitivity)
        settings.stabilityDuration = .milliseconds(Int(stabilityMilliseconds))
        settings.ignoresStatusBar = ignoresStatusBar
        settings.ignoresKeyboard = ignoresKeyboard
        settings.customZones = customZones
        return settings
    }

    private var sampleInterval: Duration { .milliseconds(Int(1000 / max(1, sampleRate))) }

    var knownApps: [String] {
        library.root.map(SessionFolder.existingApps(in:)) ?? []
    }

    // MARK: Actions

    /// ⌘R : ouvre la feuille de démarrage, ou met en pause / reprend.
    func toggle() {
        guard state != .idle else {
            isStartSheetPresented = true
            return
        }
        state.toggle()
        applyState()
    }

    func stop() {
        state.stop()
        applyState()
    }

    func startSession(appName: String, appVersion: String, flowName: String) {
        guard let root = library.root, let device = selectedDevice, state == .idle else { return }
        let model = DeviceModels.model(for: device.name)
            ?? resolution.map { DeviceCatalog.model(width: Int($0.width), height: Int($0.height)) }
        let start = CapturePipeline.Start(
            root: root, app: appName, appCategory: library.app(appName)?.category,
            appVersion: appVersion.isEmpty ? nil : appVersion,
            device: SessionDocument.Device(name: device.name, model: model), flow: flowName,
            settings: detectionSettings, sampleInterval: sampleInterval, statusBar: statusBarMode)
        UserDefaults.standard.set(appName, forKey: "lastAppName")
        captures = []
        detection = nil
        customZones = []
        ignoresKeyboard = false
        self.flowName = flowName
        state.toggle()
        queue.run {
            do {
                self.library.lockedSessionID = try await self.pipeline.start(start)
            } catch {
                self.errorMessage = "Impossible de créer la session : \(error.localizedDescription)"
                self.stop()
            }
        }
        applyState()
    }

    func captureNow() {
        queue.run { await self.pipeline.forceCapture() }
    }

    func undoLastCapture() {
        queue.run { await self.pipeline.undoLast() }
    }

    func newFlow() {
        queue.run {
            if let name = await self.pipeline.newFlow() { self.flowName = name }
        }
    }

    // MARK: Boucles

    /// Tourne tant que la fenêtre est ouverte.
    func run() async {
        permission = await CameraAccess.request() ? .granted : .denied
        guard permission == .granted else { return }
        await withDiscardingTaskGroup { group in
            group.addTask { await self.watchDevices() }
            group.addTask { await self.watchFrames() }
            group.addTask { await self.watchErrors() }
            group.addTask { await self.watchPipeline() }
        }
    }

    private func watchDevices() async {
        for await list in DeviceMonitor.devices() {
            devices = list
            if selectedDevice == nil, state == .idle {
                let last = UserDefaults.standard.string(forKey: "lastDeviceID")
                selectedDeviceID = list.first { $0.id == last }?.id ?? list.first?.id
            }
            if selectedDevice == nil {
                if state.deviceLost() { announce("iPhone débranché : capture en pause") }
            } else {
                state.deviceBack()
            }
            applyState()
        }
    }

    /// Résolution, iPhone verrouillé, écran noir : deux fois par seconde.
    private func watchFrames() async {
        var watch = ScreenWatch()
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(500))
            guard let info = await service.snapshot() else {
                if resolution != nil { resolution = nil }
                watch.reset()
                if screenAlert != nil { screenAlert = nil }
                continue
            }
            if info.width > 0 {
                let size = CGSize(width: info.width, height: info.height)
                if resolution != size { resolution = size }
            }
            if watch.update(age: info.age, luminance: info.luminance, now: .now) == .black {
                announce("Écran noir : contenu protégé")
            }
            if screenAlert != watch.alert { screenAlert = watch.alert }
        }
    }

    private func watchErrors() async {
        for await error in service.errors {
            errorMessage = error.localizedDescription
        }
    }

    private func watchPipeline() async {
        for await event in pipeline.events {
            switch event {
            case .detection(let result):
                let status: DetectionStatus? = switch result {
                case .moving: .moving
                case .settling: .settling
                case .duplicate: .duplicate
                case .captured: .captured
                case .black, .stable: detection
                }
                if detection != status { detection = status }
            case .captured(let capture):
                captures.append(capture)
                detection = .captured
                announce("Écran \(captures.count) capturé")
            case .removed(let id):
                captures.removeAll { $0.id == id }
            case .failed(let message):
                errorMessage = message
            }
        }
    }

    // MARK: Effets

    private func announce(_ message: String) {
        AccessibilityNotification.Announcement(message).post()
    }

    private func applyState() {
        let running = state == .running
        let stopped = state == .idle
        queue.run {
            if stopped {
                await self.pipeline.stop()
                self.library.lockedSessionID = nil
            } else {
                await self.pipeline.setRunning(running)
            }
        }
        updateStream()
    }

    private func applySettings() {
        let settings = detectionSettings
        let interval = sampleInterval
        queue.run { await self.pipeline.update(settings, sampleInterval: interval) }
    }

    /// Branche le flux sur l'iPhone choisi quand il est utile (mode Capture affiché ou session en cours).
    private func updateStream() {
        let wanted = (isVisible || state != .idle) ? selectedDevice?.id : nil
        queue.run {
            do {
                try await self.service.setDevice(wanted)
                self.errorMessage = nil
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
    }
}
