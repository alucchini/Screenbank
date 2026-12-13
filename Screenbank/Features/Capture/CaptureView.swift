import CaptureKit
import DetectionKit
import SwiftUI

struct CaptureView: View {
    @Bindable var model: CaptureModel
    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if model.isSessionActive || !model.captures.isEmpty {
                    Divider()
                    recentCaptures
                }
            }
            Divider()
            controls
        }
        .toolbar { toolbar }
        .sheet(isPresented: $model.isStartSheetPresented) { StartSessionSheet(model: model) }
        .onAppear { model.isVisible = true }
        .onDisappear { model.isVisible = false }
    }

    // MARK: Aperçu

    @ViewBuilder private var content: some View {
        switch model.permission {
        case .unknown:
            ProgressView()
        case .denied:
            ContentUnavailableView {
                Label("Accès à la caméra refusé", systemImage: "video.slash")
            } description: {
                Text("Screenbank reçoit l'écran de l'iPhone comme une caméra. Autorise-le dans Réglages Système > Confidentialité et sécurité > Caméra, puis relance l'app.")
            } actions: {
                Button("Ouvrir les Réglages Système") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera") {
                        openURL(url)
                    }
                }
            }
        case .granted:
            if model.selectedDevice == nil {
                ContentUnavailableView(
                    model.state == .disconnected ? "iPhone débranché" : "Aucun iPhone détecté",
                    systemImage: "iphone.slash",
                    description: Text("Branche ton iPhone en câble, déverrouille-le et accepte « Faire confiance à cet ordinateur ».")
                )
            } else {
                CapturePreview(session: model.service.session)
                    .accessibilityLabel("Aperçu de l'iPhone")
                    .overlay {
                        // Zones placées sur l'image : il faut connaître sa taille (première image reçue).
                        if let size = model.resolution { ZoneOverlay(model: model, imageSize: size) }
                    }
                    .overlay(alignment: .top) { banner }
            }
        }
    }

    @ViewBuilder private var banner: some View {
        if model.isDrawingZone {
            hud("Glisse sur l'aperçu pour dessiner une zone à ignorer", systemImage: "rectangle.dashed")
        } else if let message = model.errorMessage {
            hud(message, systemImage: "exclamationmark.triangle")
        } else if let alert = model.screenAlert {
            switch alert {
            case .frozen: hud("iPhone verrouillé ou en veille : plus d'image reçue", systemImage: "lock")
            case .black: hud("Écran noir : contenu protégé", systemImage: "eye.slash")
            }
        }
    }

    private func hud(_ text: LocalizedStringKey, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .padding(12)
            .glassEffect()
            .padding()
    }

    private func hud(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .padding(12)
            .glassEffect()
            .padding()
    }

    // MARK: Dernières captures

    private var recentCaptures: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Flow : \(model.flowName)")
                .font(.headline)
                .lineLimit(1)
            Text("^[\(model.captures.count) écran](inflect: true)")
                .foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(model.captures.reversed()) { capture in
                        VStack(spacing: 4) {
                            Image(decorative: capture.thumbnail, scale: 2)
                                .resizable()
                                .scaledToFit()
                                .clipShape(.rect(cornerRadius: 8))
                            Text("\(capture.flow) · \(capture.number.formatted(.number.precision(.integerLength(2))))\(capture.isManual ? " · manuel" : "")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Écran \(capture.number), \(capture.flow)")
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(reduceMotion ? nil : .spring, value: model.captures.count)
            }
        }
        .padding()
        .frame(width: 200)
    }

    // MARK: Barres

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem {
            Picker("iPhone", selection: $model.selectedDeviceID) {
                ForEach(model.devices) { device in
                    Text(device.name).tag(Optional(device.id))
                }
            }
            .disabled(model.devices.isEmpty)
        }
        ToolbarItem {
            Picker("Sensibilité", selection: $model.sensitivity) {
                Text("Strict").tag(Sensitivity.strict)
                Text("Normal").tag(Sensitivity.normal)
                Text("Sensible").tag(Sensitivity.sensitive)
            }
            .help("Sensibilité de la détection")
        }
        ToolbarItem {
            Menu("Zones ignorées", systemImage: "rectangle.dashed") {
                Toggle("Barre de statut", isOn: $model.ignoresStatusBar)
                Toggle("Clavier", isOn: $model.ignoresKeyboard)
                Divider()
                Button("Dessiner une zone") { model.isDrawingZone = true }
                Button("Effacer les zones dessinées") { model.customZones = [] }
                    .disabled(model.customZones.isEmpty)
            }
        }
    }

    private var controls: some View {
        HStack {
            Button(model.toggleTitle, systemImage: model.state == .running ? "pause.fill" : "record.circle") {
                model.toggle()
            }
            .disabled(!model.canToggle)
            Button("Arrêter", systemImage: "stop.fill") { model.stop() }
                .disabled(!model.isSessionActive)
            Divider().frame(height: 20)
            Button("Capturer", systemImage: "camera") { model.captureNow() }
                .disabled(!model.isSessionActive)
            Button("Annuler la dernière", systemImage: "arrow.uturn.backward") { model.undoLastCapture() }
                .disabled(!model.canUndoCapture)
            Button("Nouveau flow", systemImage: "plus.rectangle.on.rectangle") { model.newFlow() }
                .disabled(!model.isSessionActive)
            Spacer()
            if let size = model.resolution {
                Text("\(Int(size.width)) × \(Int(size.height)) px")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            if model.state == .running, let status = model.detection {
                Text(detectionTitle(status))
                    .foregroundStyle(.secondary)
            }
            stateLabel
        }
        .padding()
    }

    private func detectionTitle(_ status: CaptureModel.DetectionStatus) -> LocalizedStringKey {
        switch status {
        case .moving: "En mouvement"
        case .settling: "Stabilisation…"
        case .duplicate: "Doublon ignoré"
        case .captured: "Écran capturé"
        }
    }

    private var stateLabel: some View {
        let (title, color): (LocalizedStringKey, Color) = switch model.state {
        case .idle: ("Prêt", .secondary)
        case .running: ("En cours", .red)
        case .paused: ("En pause", .orange)
        case .disconnected: ("En pause (iPhone débranché)", .orange)
        }
        return Label {
            Text(title)
        } icon: {
            Image(systemName: "circle.fill").foregroundStyle(color)
        }
    }
}
