import SwiftUI
import UniformTypeIdentifiers

/// Feuille « Démarrer une session » : app, version, premier flow, dossier de la bibliothèque.
struct StartSessionSheet: View {
    @Bindable var model: CaptureModel
    @State private var appName = UserDefaults.standard.string(forKey: "lastAppName") ?? ""
    @State private var appVersion = ""
    @State private var flowName = "Flow 1"
    @State private var isChoosingFolder = false
    @Environment(\.dismiss) private var dismiss

    private var canStart: Bool {
        model.library.root != nil && !appName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Form {
                TextField("App", text: $appName, prompt: Text("Spotify"))
                    .textInputSuggestions(model.knownApps, id: \.self) { name in
                        Text(name).textInputCompletion(name)
                    }
                TextField("Version", text: $appVersion, prompt: Text("Facultatif"))
                TextField("Premier flow", text: $flowName)
                LabeledContent("Bibliothèque") {
                    HStack {
                        Text(model.library.root?.path(percentEncoded: false) ?? "Aucun dossier choisi")
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(.secondary)
                        Button("Choisir…") { isChoosingFolder = true }
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Annuler", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Démarrer") {
                    let flow = flowName.trimmingCharacters(in: .whitespaces)
                    model.startSession(
                        appName: appName.trimmingCharacters(in: .whitespaces),
                        appVersion: appVersion.trimmingCharacters(in: .whitespaces),
                        flowName: flow.isEmpty ? "Flow 1" : flow)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!canStart)
            }
            .padding()
        }
        .frame(width: 480)
        .fileImporter(isPresented: $isChoosingFolder, allowedContentTypes: [.folder]) { result in
            if case .success(let url) = result { model.library.chooseRoot(url) }
        }
    }
}
