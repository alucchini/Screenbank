import LibraryKit
import ProcessingKit
import SwiftData
import SwiftUI
import TaggingKit

/// Infos, tags, suggestions, texte reconnu et zones floutées de l'écran choisi ; tags communs d'une sélection ;
/// infos modifiables de la session choisie dans la barre latérale.
/// Chaque vue lit la base avec `@Query` : elle se met à jour dès qu'une modification aboutit.
struct LibraryInspector: View {
    @Bindable var library: LibraryModel

    var body: some View {
        if library.selection.count == 1, let id = library.selection.first {
            ScreenInfo(library: library, id: id)
        } else if library.selection.count > 1 {
            SelectionInfo(library: library, ids: library.selection)
        } else if case .session(let id) = library.sidebarSelection {
            SessionInfo(library: library, id: id)
        } else {
            ContentUnavailableView("Aucune sélection", systemImage: "info.circle")
        }
    }
}

// MARK: Un écran

private struct ScreenInfo: View {
    let library: LibraryModel
    @Query private var screens: [Screen]

    init(library: LibraryModel, id: UUID) {
        self.library = library
        _screens = Query(filter: #Predicate { $0.id == id })
    }

    var body: some View {
        if let screen = screens.first {
            let ids: Set<UUID> = [screen.id]
            let session = screen.flow?.session
            Form {
                Section("Écran") {
                    LabeledContent("Nom") {
                        Button(screen.name ?? "Sans nom") { library.beginRename(.screen(screen.id)) }
                            .buttonStyle(.link)
                    }
                    LabeledContent("Flow", value: screen.flow?.name ?? "—")
                    LabeledContent("Position", value: "\(screen.order + 1) / \(screen.flow?.screens.count ?? 0)")
                    LabeledContent("Capturé le", value: screen.capturedAt.formatted(date: .abbreviated, time: .standard))
                    LabeledContent("Mode", value: screen.captureMode == "manual" ? "Manuel" : "Automatique")
                    LabeledContent("Résolution", value: "\(screen.width) × \(screen.height) px")
                    Picker("Barre de statut", selection: statusBar(of: screen)) {
                        Text("Gardée").tag(StatusBarMode.keep)
                        Text("Recadrée").tag(StatusBarMode.crop)
                    }
                }
                if !screen.pendingSuggestions.isEmpty {
                    Section {
                        ForEach(screen.pendingSuggestions, id: \.self) { key in
                            LabeledContent(TagVocabulary.label(for: key)) {
                                Button("Accepter", systemImage: "checkmark") { library.acceptSuggestions(for: ids, only: key) }
                                Button("Rejeter", systemImage: "xmark") { library.rejectSuggestion(key, for: screen.id) }
                            }
                            .labelStyle(.iconOnly)
                        }
                        Button("Tout accepter") { library.acceptSuggestions(for: ids) }
                    } header: {
                        Label("Suggestions", systemImage: "sparkles")
                    }
                }
                TagsSection(library: library, ids: ids, tags: screen.tags)
                Section("Texte reconnu") {
                    if screen.ocrText.isEmpty {
                        Button("Analyser (texte, floutage, tags)") { library.analyze(ids) }
                    } else {
                        Text(screen.ocrText)
                            .font(.callout)
                            .textSelection(.enabled)
                        Button("Réanalyser") { library.analyze(ids) }
                    }
                }
                if !screen.redactionKinds.isEmpty {
                    Section("Zones floutées") {
                        ForEach(Array(screen.redactionKinds.enumerated()), id: \.offset) { index, kind in
                            LabeledContent(PIIKind(rawValue: kind)?.label ?? kind) {
                                Button("Retirer") { library.removeRedaction(at: index, from: screen.id) }
                            }
                        }
                    }
                }
                if let session {
                    Section("Session") {
                        LabeledContent("App", value: session.app?.name ?? "—")
                        LabeledContent("Catégorie", value: TagVocabulary.categoryLabel(for: session.app?.category) ?? "—")
                        LabeledContent("Version", value: session.appVersion ?? "—")
                        LabeledContent("Appareil", value: session.deviceName)
                        LabeledContent("Modèle", value: session.deviceModel ?? "—")
                        LabeledContent("Dossier", value: session.path)
                    }
                }
            }
            .formStyle(.grouped)
        } else {
            ContentUnavailableView("Écran introuvable", systemImage: "questionmark.square.dashed")
        }
    }

    /// Changer la valeur retraite l'écran depuis son original.
    private func statusBar(of screen: Screen) -> Binding<StatusBarMode> {
        Binding {
            StatusBarMode(rawValue: screen.statusBar) ?? .keep
        } set: { mode in
            library.setStatusBar(mode, for: [screen.id])
        }
    }
}

// MARK: Plusieurs écrans

private struct SelectionInfo: View {
    let library: LibraryModel
    let ids: Set<UUID>
    @Query private var screens: [Screen]

    init(library: LibraryModel, ids: Set<UUID>) {
        self.library = library
        self.ids = ids
        let list = Array(ids)
        _screens = Query(filter: #Predicate { list.contains($0.id) })
    }

    var body: some View {
        let common = screens.dropFirst().reduce(Set(screens.first?.tags ?? [])) { $0.intersection($1.tags) }
        Form {
            Section {
                Text("^[\(ids.count) écran](inflect: true) sélectionnés")
                Button("Analyser (texte, floutage, tags)") { library.analyze(ids) }
                if screens.contains(where: { $0.pendingCount > 0 }) {
                    Button("Accepter toutes les suggestions") { library.acceptSuggestions(for: ids) }
                }
            }
            TagsSection(library: library, ids: ids, tags: common.sorted(), title: "Tags communs (appliqués à tous)")
        }
        .formStyle(.grouped)
    }
}

// MARK: Tags

private struct TagsSection: View {
    let library: LibraryModel
    let ids: Set<UUID>
    let tags: [String]
    var title = "Tags"
    @State private var custom = ""

    var body: some View {
        Section(title) {
            ForEach(tags, id: \.self) { key in
                LabeledContent(TagVocabulary.label(for: key)) {
                    Button("Retirer", systemImage: "xmark.circle") { library.removeTag(key, from: ids) }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                }
            }
            Menu("Ajouter un type d'écran") {
                ForEach(ScreenType.allCases, id: \.self) { type in
                    Button(type.label) { library.addTag(kind: TagVocabulary.screenTypeKind, name: type.rawValue, to: ids) }
                }
            }
            Menu("Ajouter un composant") {
                ForEach(ComponentType.allCases, id: \.self) { component in
                    Button(component.label) { library.addTag(kind: TagVocabulary.componentKind, name: component.rawValue, to: ids) }
                }
            }
            HStack {
                TextField("Tag libre", text: $custom, prompt: Text("Ajouter un tag libre ↩"))
                    .textInputSuggestions(library.customTags(), id: \.self) { Text($0).textInputCompletion($0) }
                    .onSubmit(addCustom)
                Button("Ajouter", action: addCustom)
                    .disabled(custom.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    private func addCustom() {
        library.addTag(kind: TagVocabulary.customKind, name: custom, to: ids)
        custom = ""
    }
}

// MARK: Session

private struct SessionInfo: View {
    let library: LibraryModel
    @Query private var sessions: [CaptureSession]

    init(library: LibraryModel, id: UUID) {
        self.library = library
        _sessions = Query(filter: #Predicate { $0.id == id })
    }

    var body: some View {
        if let session = sessions.first {
            // Recréé quand les valeurs enregistrées changent, pour repartir des valeurs à jour.
            SessionInfoForm(library: library, session: session)
                .id("\(session.id)|\(session.appVersion ?? "")|\(session.deviceModel ?? "")")
        }
    }
}

private struct SessionInfoForm: View {
    let library: LibraryModel
    let session: CaptureSession
    @State private var appVersion: String
    @State private var deviceModel: String

    init(library: LibraryModel, session: CaptureSession) {
        self.library = library
        self.session = session
        _appVersion = State(initialValue: session.appVersion ?? "")
        _deviceModel = State(initialValue: session.deviceModel ?? "")
    }

    var body: some View {
        Form {
            Section("Session") {
                LabeledContent("App", value: session.app?.name ?? "—")
                Picker("Catégorie de l'app", selection: category) {
                    Text("Aucune").tag(String?.none)
                    ForEach(TagVocabulary.appCategories, id: \.key) { Text($0.label).tag(Optional($0.key)) }
                }
                LabeledContent("Début", value: session.startedAt.formatted(date: .abbreviated, time: .shortened))
                LabeledContent("Fin", value: session.endedAt?.formatted(date: .omitted, time: .shortened) ?? "—")
                LabeledContent("Appareil", value: session.deviceName)
                LabeledContent("Écrans", value: "\(session.flows.reduce(0) { $0 + $1.screens.count })")
            }
            Section("Modifiable") {
                TextField("Version de l'app", text: $appVersion, prompt: Text("9.0.12"))
                TextField("Modèle d'iPhone", text: $deviceModel)
                Button("Enregistrer") { library.setInfo(of: session, appVersion: appVersion, deviceModel: deviceModel) }
                    .disabled(appVersion == (session.appVersion ?? "") && deviceModel == (session.deviceModel ?? ""))
            }
        }
        .formStyle(.grouped)
    }

    private var category: Binding<String?> {
        Binding {
            session.app?.category
        } set: { key in
            if let name = session.app?.name { library.setCategory(key, ofApp: name) }
        }
    }
}
