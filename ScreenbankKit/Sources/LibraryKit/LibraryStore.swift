import Foundation
import SwiftData

/// Bilan d'une réimportation depuis le dossier.
public struct ReimportReport: Equatable, Sendable {
    public var sessions = 0
    public var screens = 0
    /// Écrans du JSON dont le PNG a disparu (ignorés).
    public var missingFiles = 0
    /// PNG présents dans un flow mais absents du JSON.
    public var unreferencedFiles: [String] = []
    /// Dossiers de session sans session.json lisible.
    public var unreadableSessions: [String] = []
}

/// Seul point d'écriture de la bibliothèque : fichiers, session.json puis index SwiftData, dans cet ordre.
/// Un seul actor pour tout, donc la capture et le rangement ne se marchent jamais dessus.
@ModelActor
public actor LibraryStore {
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([AppEntry.self, CaptureSession.self, Flow.self, Screen.self])
        return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory))
    }

    /// Vrai si l'index ne contient aucune session (premier lancement, base supprimée).
    public func isEmpty() throws -> Bool {
        try modelContext.fetchCount(FetchDescriptor<CaptureSession>()) == 0
    }

    /// Lecture seule d'une session (pas de mise à jour de l'index).
    public func read<T: Sendable>(_ sessionURL: URL, _ body: @Sendable (SessionFolder) throws -> T) throws -> T {
        try body(SessionFolder.open(sessionURL))
    }

    public func createSession(
        in root: URL, app: String, category: String? = nil, appVersion: String?, device: SessionDocument.Device,
        firstFlow: String
    ) throws -> SessionFolder {
        let folder = try SessionFolder.create(
            in: root, app: app, category: category, appVersion: appVersion, device: device, firstFlow: firstFlow)
        try index(folder.document, path: folder.relativePath)
        return folder
    }

    /// Ouvre la session, applique `change` (fichiers + JSON), puis met l'index à jour.
    @discardableResult
    public func edit<T: Sendable>(_ sessionURL: URL, _ change: @Sendable (inout SessionFolder) throws -> T) throws -> T {
        var folder = try SessionFolder.open(sessionURL)
        let result = try change(&folder)
        try index(folder.document, path: folder.relativePath)
        return result
    }

    /// Met une session entière à la Corbeille.
    public func deleteSession(_ sessionURL: URL, trash: @Sendable (URL) throws -> Void) throws {
        let document = try? SessionDocument.load(from: sessionURL)
        try trash(sessionURL)
        if let id = document?.id { try removeFromIndex(id) }
        try pruneEmptyApps()
    }

    /// Renomme une app : ses sessions lisibles passent sous le nouveau nom. Un sous-dossier sans `session.json`
    /// lisible reste dans l'ancien dossier ; vidé de ses sous-dossiers, celui-ci part à la Corbeille.
    public func renameApp(in root: URL, folder: String, to name: String, trash: @Sendable (URL) throws -> Void) throws {
        let appURL = root.appending(path: folder, directoryHint: .isDirectory)
        // Toutes ouvertes avant le premier déplacement : un dossier illisible n'interrompt rien en cours de route.
        let sessions = SessionFolder.subfolders(of: appURL).compactMap { try? SessionFolder.open($0) }
        for var session in sessions {
            try session.moveToApp(named: name, in: root)
            try index(session.document, path: session.relativePath)
        }
        if SessionFolder.subfolders(of: appURL).isEmpty, appURL != root.appending(path: SessionFolder.sanitized(name)) {
            try? trash(appURL)
        }
        try pruneEmptyApps()
    }

    /// Vide l'index et le reconstruit depuis les session.json, sans modifier le dossier.
    public func reimport(root: URL) throws -> ReimportReport {
        // Objet par objet : la suppression en bloc (`delete(model:)`) échoue dès que la base contient
        // des écrans liés à des flows (« mandatory OTO nullify inverse on Screen/flow »).
        for screen in try modelContext.fetch(FetchDescriptor<Screen>()) { modelContext.delete(screen) }
        for flow in try modelContext.fetch(FetchDescriptor<Flow>()) { modelContext.delete(flow) }
        for session in try modelContext.fetch(FetchDescriptor<CaptureSession>()) { modelContext.delete(session) }
        for app in try modelContext.fetch(FetchDescriptor<AppEntry>()) { modelContext.delete(app) }
        try modelContext.save()

        var report = ReimportReport()
        let files = FileManager.default
        for appURL in SessionFolder.subfolders(of: root) {
            for sessionURL in SessionFolder.subfolders(of: appURL) {
                let path = appURL.lastPathComponent + "/" + sessionURL.lastPathComponent
                guard var document = try? SessionDocument.load(from: sessionURL) else {
                    report.unreadableSessions.append(path)
                    continue
                }
                let referenced = Set(document.screens.map(\.file))
                for flow in document.flows.indices {
                    let before = document.flows[flow].screens.count
                    document.flows[flow].screens.removeAll {
                        !files.fileExists(atPath: sessionURL.appending(path: $0.file).path(percentEncoded: false))
                    }
                    report.missingFiles += before - document.flows[flow].screens.count
                }
                for flowURL in SessionFolder.subfolders(of: sessionURL) {
                    let pngs = (try? files.contentsOfDirectory(atPath: flowURL.path(percentEncoded: false))) ?? []
                    for png in pngs where png.hasSuffix(".png") && !referenced.contains("\(flowURL.lastPathComponent)/\(png)") {
                        report.unreferencedFiles.append("\(path)/\(flowURL.lastPathComponent)/\(png)")
                    }
                }
                try index(document, path: path)
                report.sessions += 1
                report.screens += document.screens.count
            }
        }
        return report
    }

    // MARK: Index

    private func index(_ document: SessionDocument, path: String) throws {
        try removeFromIndex(document.id)
        let appName = document.app.name
        let app = try modelContext.fetch(FetchDescriptor<AppEntry>(predicate: #Predicate { $0.name == appName })).first
            ?? AppEntry(name: appName)
        if app.modelContext == nil { modelContext.insert(app) }
        if let category = document.app.category { app.category = category }

        let session = CaptureSession(document: document, path: path)
        modelContext.insert(session)
        session.app = app
        for flowDocument in document.flows {
            let flow = Flow(document: flowDocument)
            modelContext.insert(flow)
            flow.session = session
            for screenDocument in flowDocument.screens {
                let screen = Screen(document: screenDocument, flow: flowDocument, session: document)
                modelContext.insert(screen)
                screen.flow = flow
            }
        }
        try modelContext.save()
        try pruneEmptyApps()
    }

    private func removeFromIndex(_ id: UUID) throws {
        for session in try modelContext.fetch(FetchDescriptor<CaptureSession>(predicate: #Predicate { $0.id == id })) {
            modelContext.delete(session)
        }
        try modelContext.save()
    }

    private func pruneEmptyApps() throws {
        for app in try modelContext.fetch(FetchDescriptor<AppEntry>()) where app.sessions.isEmpty {
            modelContext.delete(app)
        }
        try modelContext.save()
    }
}
