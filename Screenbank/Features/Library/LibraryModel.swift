import Foundation
import LibraryKit
import ProcessingKit
import SwiftData
import SwiftUI
import TaggingKit

enum SidebarItem: Hashable {
    case all
    case recent
    /// Écrans avec des suggestions de tags à valider.
    case pending
    case app(String)
    case session(UUID)
    case flow(UUID)
}

/// Navigation, sélection et rangement de la bibliothèque. Toute écriture passe par `LibraryStore`.
@Observable
final class LibraryModel {
    enum RenameTarget {
        case screen(UUID)
        case flow(UUID)
        case session(UUID)
        case app(String)
    }

    struct RenameRequest {
        let target: RenameTarget
        var text: String
    }

    /// Suppressions qui demandent une confirmation.
    enum Deletion {
        case session(UUID)
        case app(String)
    }

    let store: LibraryStore
    let context: ModelContext
    private(set) var root = LibraryFolder.restore()
    var sidebarSelection: SidebarItem? = .all {
        didSet { if oldValue != sidebarSelection { selection = [] } }
    }
    var selection: Set<UUID> = []
    var thumbnailSize = UserDefaults.standard.object(forKey: "thumbnailSize") as? Double ?? 160 {
        didSet { UserDefaults.standard.set(thumbnailSize, forKey: "thumbnailSize") }
    }
    var isInspectorPresented = true
    var previewURL: URL?
    var rename: RenameRequest?
    var pendingDeletion: Deletion?
    var errorMessage: String?
    var report: ReimportReport?
    /// Session en cours de capture : on ne la range pas tant qu'elle tourne.
    var lockedSessionID: UUID?
    /// Écrans en attente d'analyse (OCR, floutage, suggestions).
    private(set) var analysisPending = 0
    /// Recherche : mots (tous requis) et jetons de filtre, appliqués à l'élément choisi dans la barre latérale.
    var searchText = ""
    var searchTokens: [SearchToken] = []
    /// Demande de focus du champ de recherche (⌘F).
    var searchFocusRequest = 0
    /// Feuille d'export ouverte, avec sa portée.
    var exportScope: ExportScope?
    let enricher: ScreenEnricher
    private var anchor: UUID?
    private let queue = SerialQueue()

    init(container: ModelContainer) {
        store = LibraryStore(modelContainer: container)
        enricher = ScreenEnricher(store: store)
        context = container.mainContext
    }

    /// Tourne tant que la fenêtre est ouverte.
    func watchAnalysis() async {
        for await count in enricher.pendingCounts { analysisPending = count }
    }

    // MARK: Lecture

    func screens(_ ids: some Collection<UUID>) -> [Screen] {
        let ids = Array(ids)
        return (try? context.fetch(FetchDescriptor<Screen>(predicate: #Predicate { ids.contains($0.id) }))) ?? []
    }

    func session(_ id: UUID) -> CaptureSession? {
        try? context.fetch(FetchDescriptor<CaptureSession>(predicate: #Predicate { $0.id == id })).first
    }

    func flow(_ id: UUID) -> Flow? {
        try? context.fetch(FetchDescriptor<Flow>(predicate: #Predicate { $0.id == id })).first
    }

    func app(_ name: String) -> AppEntry? {
        try? context.fetch(FetchDescriptor<AppEntry>(predicate: #Predicate { $0.name == name })).first
    }

    var selectedScreens: [Screen] { screens(selection) }

    func url(of screen: Screen) -> URL? {
        root.flatMap(screen.url(in:))
    }

    func url(of session: CaptureSession) -> URL? {
        root?.appending(path: session.path, directoryHint: .isDirectory)
    }

    // MARK: Export

    /// ⌘E : exporte le flow ou la session choisi dans la barre latérale, sinon toute la bibliothèque (JSON).
    func beginExport() {
        exportScope = switch sidebarSelection {
        case .flow(let id): flow(id)?.session.map { .flow(session: $0.id, flow: id) } ?? .library
        case .session(let id): .session(id)
        default: .library
        }
    }

    // MARK: Recherche

    var searchQuery: SearchQuery {
        SearchQuery(text: searchText, tokens: searchTokens)
    }

    /// Jetons proposés pour le texte en cours (sans ceux déjà ajoutés).
    var suggestedTokens: [SearchToken] {
        let apps = ((try? context.fetch(FetchDescriptor<AppEntry>())) ?? []).map(\.name)
        return SearchQuery.suggestions(for: searchText, customTags: customTags(), apps: apps)
            .filter { !searchTokens.contains($0) }
    }

    func matches(_ screen: Screen, _ query: SearchQuery) -> Bool {
        query.matches(
            searchText: screen.searchText, tags: screen.tags, captureMode: screen.captureMode,
            capturedAt: screen.capturedAt, appName: screen.appName, appCategory: screen.appCategory)
    }

    // MARK: Sélection

    /// Clic (⌘ : ajoute ou retire ; ⇧ : plage depuis le dernier clic).
    func click(_ id: UUID, in ordered: [UUID], modifiers: EventModifiers) {
        if modifiers.contains(.command) {
            selection.formSymmetricDifference([id])
            anchor = id
        } else if modifiers.contains(.shift), let anchor,
                  let start = ordered.firstIndex(of: anchor), let end = ordered.firstIndex(of: id) {
            selection = Set(ordered[min(start, end)...max(start, end)])
        } else {
            selection = [id]
            anchor = id
        }
    }

    /// Flèches : déplace la sélection de `offset` écrans.
    func moveSelection(by offset: Int, in ordered: [UUID]) {
        guard !ordered.isEmpty else { return }
        let current = anchor.flatMap { ordered.firstIndex(of: $0) } ?? -offset.signum()
        let next = ordered[min(ordered.count - 1, max(0, current + offset))]
        selection = [next]
        anchor = next
    }

    /// Les écrans visés par une action sur `id` : toute la sélection si `id` en fait partie.
    func targets(for id: UUID) -> Set<UUID> {
        selection.contains(id) ? selection : [id]
    }

    // MARK: Rangement

    func delete(_ ids: Set<UUID>) {
        editScreens(ids) { folder, ids in try folder.deleteScreens(ids, trash: Self.trash) }
        selection.subtract(ids)
    }

    func move(_ ids: [UUID], to flow: Flow, before anchor: UUID? = nil) {
        guard let session = flow.session else { return }
        guard screens(ids).allSatisfy({ $0.flow?.session?.id == session.id }) else {
            errorMessage = "Un écran ne peut être déplacé que dans sa propre session."
            return
        }
        let flowID = flow.id
        edit(session) { try $0.moveScreens(ids, toFlow: flowID, before: anchor) }
    }

    /// Glisser-déposer : l'écran déposé, ou toute la sélection s'il en fait partie.
    func drop(_ items: [String], onto flow: Flow, before anchor: UUID?) -> Bool {
        let ids = items.compactMap(UUID.init(uuidString:))
        guard let first = ids.first else { return false }
        move(selection.contains(first) ? Array(selection) : ids, to: flow, before: anchor)
        return true
    }

    func newFlow(from ids: Set<UUID>) {
        let screens = screens(ids).sorted { ($0.flow?.order ?? 0, $0.order) < ($1.flow?.order ?? 0, $1.order) }
        guard let session = screens.first?.flow?.session,
              screens.allSatisfy({ $0.flow?.session?.id == session.id })
        else {
            errorMessage = "Choisis des écrans d'une même session."
            return
        }
        let ids = screens.map(\.id)
        let after = screens.first?.flow?.id
        edit(session) { folder in
            let flow = try folder.addFlow(named: "Nouveau flow", after: after)
            try folder.moveScreens(ids, toFlow: flow)
        }
    }

    func deleteFlow(_ flow: Flow) {
        let id = flow.id
        edit(flow.session) { try $0.deleteFlow(id, trash: Self.trash) }
        if sidebarSelection == .flow(id) { sidebarSelection = .all }
    }

    /// Refait les fichiers visibles depuis leurs originaux avec ce traitement de barre de statut.
    func setStatusBar(_ mode: StatusBarMode, for ids: Set<UUID>) {
        editScreens(ids) { folder, ids in
            try folder.reprocess(ids, statusBar: mode.rawValue, render: ScreenRenderer.render)
        }
    }

    // MARK: Analyse et tags

    /// Écrans visés par une commande de menu : la sélection, sinon tout l'élément affiché dans la barre latérale.
    var commandTargets: Set<UUID> {
        guard selection.isEmpty else { return selection }
        let all = (try? context.fetch(FetchDescriptor<Screen>())) ?? []
        let shown: [Screen] = switch sidebarSelection ?? .all {
        case .all: all
        case .recent: all.filter { $0.capturedAt > .now.addingTimeInterval(-7 * 24 * 3600) }
        case .pending: all.filter { $0.pendingCount > 0 }
        case .app(let name): all.filter { $0.flow?.session?.app?.name == name }
        case .session(let id): all.filter { $0.flow?.session?.id == id }
        case .flow(let id): all.filter { $0.flow?.id == id }
        }
        return Set(shown.map(\.id))
    }

    /// (Re)lance l'OCR, le floutage et les suggestions sur ces écrans, avec les réglages actuels.
    func analyze(_ ids: Set<UUID>) {
        let jobs = screens(ids).compactMap { screen in
            screen.flow?.session.flatMap(url(of:)).map { ScreenEnricher.Job(sessionURL: $0, screenID: screen.id) }
        }
        Task { await enricher.enqueue(jobs) }
    }

    func addTag(kind: String, name: String, to ids: Set<UUID>) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let tag = TagDocument(kind: kind, name: name)
        editScreens(ids) { folder, ids in try folder.addTag(tag, to: ids) }
    }

    func removeTag(_ key: String, from ids: Set<UUID>) {
        editScreens(ids) { folder, ids in try folder.removeTag(key, from: ids) }
    }

    func acceptSuggestions(for ids: Set<UUID>, only key: String? = nil) {
        editScreens(ids) { folder, ids in try folder.acceptSuggestions(for: ids, only: key) }
    }

    func rejectSuggestion(_ key: String, for id: UUID) {
        editScreens([id]) { folder, _ in try folder.rejectSuggestion(key, for: id) }
    }

    /// Retire une zone floutée et refait le fichier visible depuis l'original.
    func removeRedaction(at index: Int, from id: UUID) {
        editScreens([id]) { folder, _ in
            var redactions = folder.document.screens.first { $0.id == id }?.redactions ?? []
            guard redactions.indices.contains(index) else { return }
            redactions.remove(at: index)
            try folder.setRedactions(redactions, for: id)
            try folder.reprocess([id], render: ScreenRenderer.render)
        }
    }

    /// Catégorie App Store d'une app (écrite dans toutes ses sessions).
    func setCategory(_ category: String?, ofApp name: String) {
        for session in app(name)?.sessions ?? [] {
            edit(session) { try $0.setCategory(category) }
        }
    }

    /// Tags libres déjà utilisés, pour l'autocomplétion.
    func customTags() -> [String] {
        let screens = (try? context.fetch(FetchDescriptor<Screen>())) ?? []
        let prefix = "custom:"
        return Set(screens.flatMap(\.tags).filter { $0.hasPrefix(prefix) }.map { String($0.dropFirst(prefix.count)) })
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func setInfo(of session: CaptureSession, appVersion: String, deviceModel: String) {
        DeviceModels.remember(deviceModel.isEmpty ? nil : deviceModel, for: session.deviceName)
        edit(session) { try $0.setInfo(appVersion: appVersion, deviceModel: deviceModel) }
    }

    // MARK: Renommer

    func beginRename(_ target: RenameTarget) {
        let current: String? = switch target {
        case .screen(let id): screens([id]).first.map { $0.name ?? "" }
        case .flow(let id): flow(id)?.name
        case .session(let id): session(id)?.folderName
        case .app(let name): name
        }
        if let current { rename = RenameRequest(target: target, text: current) }
    }

    func commitRename() {
        guard let request = rename else { return }
        rename = nil
        let name = request.text.trimmingCharacters(in: .whitespacesAndNewlines)
        switch request.target {
        case .screen(let id):
            edit(screens([id]).first?.flow?.session) { try $0.renameScreen(id, to: name) }
        case .flow(let id):
            guard !name.isEmpty else { return }
            edit(flow(id)?.session) { try $0.renameFlow(id, to: name) }
        case .session(let id):
            guard !name.isEmpty else { return }
            edit(session(id)) { try $0.rename(to: name) }
        case .app(let oldName):
            guard !name.isEmpty, name != oldName, let root, let app = app(oldName),
                  let folder = app.sessions.first?.path.split(separator: "/").first.map(String.init)
            else { return }
            guard !app.sessions.contains(where: { $0.id == lockedSessionID }) else {
                errorMessage = Self.lockedMessage
                return
            }
            queue.run {
                do {
                    try await self.store.renameApp(in: root, folder: folder, to: name, trash: Self.trash)
                    if self.sidebarSelection == .app(oldName) { self.sidebarSelection = .app(name) }
                } catch {
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }

    // MARK: Supprimer des sessions

    func confirmDeletion() {
        guard let deletion = pendingDeletion else { return }
        pendingDeletion = nil
        let sessions: [CaptureSession] = switch deletion {
        case .session(let id): session(id).map { [$0] } ?? []
        case .app(let name): app(name)?.sessions ?? []
        }
        guard !sessions.contains(where: { $0.id == lockedSessionID }) else {
            errorMessage = Self.lockedMessage
            return
        }
        let urls = sessions.compactMap(url(of:))
        let appFolder = urls.first?.deletingLastPathComponent()
        sidebarSelection = .all
        queue.run {
            do {
                for url in urls { try await self.store.deleteSession(url, trash: Self.trash) }
                if case .app = deletion, let appFolder,
                   (try? FileManager.default.contentsOfDirectory(atPath: appFolder.path(percentEncoded: false)))?
                    .allSatisfy({ $0 == ".DS_Store" }) == true {
                    try? FileManager.default.removeItem(at: appFolder)
                }
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
    }

    // MARK: Dossier

    func chooseRoot(_ url: URL) {
        do {
            try LibraryFolder.remember(url)
            root = url
            reimport()
        } catch {
            errorMessage = "Dossier inutilisable : \(error.localizedDescription)"
        }
    }

    func reimport() {
        guard let root else { return }
        queue.run {
            do {
                self.report = try await self.store.reimport(root: root)
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
    }

    /// Version de l'index : à augmenter quand les modèles SwiftData changent. SwiftData ajoute les nouveaux champs
    /// avec leur valeur par défaut (ex. `searchText` vide) : l'index est alors reconstruit depuis les session.json.
    private static let indexVersion = 3

    /// Premier lancement, base supprimée ou modèles changés : on reconstruit l'index sans rien demander.
    func refreshIndexIfNeeded() async {
        guard let root else { return }
        var needed = UserDefaults.standard.integer(forKey: "indexVersion") != Self.indexVersion
        if !needed { needed = (try? await store.isEmpty()) == true }
        guard needed else { return }
        queue.run {
            do {
                _ = try await self.store.reimport(root: root)
                UserDefaults.standard.set(Self.indexVersion, forKey: "indexVersion")
            } catch {
                self.errorMessage = "Reconstruction de l'index impossible : \(error.localizedDescription)"
            }
        }
    }

    func reveal(_ urls: [URL]) {
        Finder.reveal(urls)
    }

    // MARK: Interne

    private static let lockedMessage = "Cette session est en cours de capture : arrête-la pour la ranger."

    nonisolated private static func trash(_ url: URL) throws {
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    /// Applique `change` session par session aux écrans `ids` (les identifiants de chaque session sont passés).
    private func editScreens(_ ids: Set<UUID>, _ change: @escaping @Sendable (inout SessionFolder, Set<UUID>) throws -> Void) {
        for (sessionID, screens) in Dictionary(grouping: screens(ids), by: { $0.flow?.session?.id }) {
            let ids = Set(screens.map(\.id))
            edit(sessionID.flatMap(session)) { try change(&$0, ids) }
        }
    }

    private func edit(_ session: CaptureSession?, _ change: @escaping @Sendable (inout SessionFolder) throws -> Void) {
        guard let session, let url = url(of: session) else { return }
        guard session.id != lockedSessionID else {
            errorMessage = Self.lockedMessage
            return
        }
        queue.run {
            do {
                try await self.store.edit(url, change)
            } catch {
                self.errorMessage = error.localizedDescription
            }
        }
    }
}
