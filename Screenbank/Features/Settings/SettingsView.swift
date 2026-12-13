import DetectionKit
import ProcessingKit
import SwiftUI
import TaggingKit
import UniformTypeIdentifiers

/// Fenêtre Réglages (⌘,).
struct SettingsView: View {
    let model: AppModel

    var body: some View {
        TabView {
            Tab("Détection", systemImage: "viewfinder") { DetectionSettings(capture: model.capture) }
            Tab("Traitement", systemImage: "crop") { ProcessingSettings(capture: model.capture) }
            Tab("Tags", systemImage: "tag") { TagSettings() }
            Tab("Bibliothèque", systemImage: "folder") { LibrarySettings(library: model.library) }
            Tab("Raccourcis", systemImage: "keyboard") { ShortcutsSettings() }
        }
        .frame(width: 520)
    }
}

private struct DetectionSettings: View {
    @Bindable var capture: CaptureModel

    var body: some View {
        Form {
            Picker("Sensibilité", selection: $capture.sensitivity) {
                Text("Strict").tag(Sensitivity.strict)
                Text("Normal").tag(Sensitivity.normal)
                Text("Sensible").tag(Sensitivity.sensitive)
            }
            LabeledContent("Analyse") {
                Stepper("\(Int(capture.sampleRate)) images/s", value: $capture.sampleRate, in: 1...15)
            }
            LabeledContent("Stabilité avant capture") {
                Stepper("\(Int(capture.stabilityMilliseconds)) ms", value: $capture.stabilityMilliseconds, in: 100...2000, step: 100)
            }
            Toggle("Ignorer la barre de statut", isOn: $capture.ignoresStatusBar)
        }
        .formStyle(.grouped)
    }
}

private struct ProcessingSettings: View {
    @Bindable var capture: CaptureModel
    // Lus par l'analyse en tâche de fond (ScreenEnricher) à chaque écran.
    @AppStorage("redactPII") private var redacts = false
    @AppStorage("redactKinds") private var kinds = "email,phone,card"

    var body: some View {
        Form {
            Section {
                Picker("Barre de statut des nouvelles captures", selection: $capture.statusBarMode) {
                    Text("Garder").tag(StatusBarMode.keep)
                    Text("Recadrer").tag(StatusBarMode.crop)
                }
                Text("iOS affiche déjà une barre propre (09:41) pendant la capture. L'original est toujours conservé : un écran peut être retraité plus tard depuis la bibliothèque.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("Flouter les données personnelles", isOn: $redacts)
                ForEach(PIIKind.allCases, id: \.self) { kind in
                    Toggle(kind.label, isOn: kindBinding(kind))
                        .disabled(!redacts)
                }
                Text("Repérées par l'OCR après chaque capture. Pour les écrans existants : clic droit > Analyser.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func kindBinding(_ kind: PIIKind) -> Binding<Bool> {
        Binding {
            kinds.split(separator: ",").contains(Substring(kind.rawValue))
        } set: { isOn in
            var set = Set(kinds.split(separator: ",").map(String.init))
            if isOn { set.insert(kind.rawValue) } else { set.remove(kind.rawValue) }
            kinds = set.sorted().joined(separator: ",")
        }
    }
}

private struct TagSettings: View {
    @AppStorage("suggestTags") private var suggests = true

    var body: some View {
        Form {
            Toggle("Suggérer des tags après chaque capture", isOn: $suggests)
            if let reason = TagSuggester.unavailabilityReason {
                Label(reason, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            } else {
                Label("Modèle local d'Apple disponible", systemImage: "checkmark.circle")
                    .foregroundStyle(.secondary)
            }
            Text("Les suggestions apparaissent dans « À valider » : tu les acceptes ou les rejettes une à une.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }
}

private struct LibrarySettings: View {
    @Bindable var library: LibraryModel
    @State private var isChoosing = false

    var body: some View {
        Form {
            LabeledContent("Dossier") {
                Text(library.root?.path(percentEncoded: false) ?? "Aucun")
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Changer…") { isChoosing = true }
                Button("Afficher dans le Finder") { library.reveal(library.root.map { [$0] } ?? []) }
                    .disabled(library.root == nil)
                Spacer()
                Button("Réimporter depuis le dossier") { library.reimport() }
                    .disabled(library.root == nil)
            }
            Text("La base est reconstruite à partir des session.json. Les fichiers ne sont pas modifiés.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
        .fileImporter(isPresented: $isChoosing, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { library.chooseRoot(url) }
        }
    }
}

private struct ShortcutsSettings: View {
    @Environment(\.openURL) private var openURL

    private let shortcuts: [(String, String)] = [
        ("Bibliothèque / Capture", "⌘1 / ⌘2"),
        ("Démarrer, pause, reprendre", "⌘R"),
        ("Arrêter la session", "⌘."),
        ("Capturer maintenant", "⌘↩"),
        ("Annuler la dernière capture", "⌘Z"),
        ("Nouveau flow", "⇧⌘N"),
        ("Nouveau flow à partir de la sélection", "⌥⌘N"),
        ("Ignorer le clavier", "⌥⌘K"),
        ("Dessiner une zone à ignorer", "⌥⌘M"),
        ("Inspecteur", "⌥⌘I"),
        ("Coup d'œil", "Espace"),
        ("Renommer", "↩"),
        ("Mettre à la Corbeille", "⌘⌫"),
        ("Afficher dans le Finder", "⇧⌘R"),
        ("Taille des miniatures", "⌘+ / ⌘−"),
    ]

    var body: some View {
        Form {
            ForEach(shortcuts, id: \.0) { name, keys in
                LabeledContent(name) { Text(keys).monospaced() }
            }
            Button("Modifier dans Réglages Système…") {
                if let url = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension") { openURL(url) }
            }
        }
        .formStyle(.grouped)
    }
}
