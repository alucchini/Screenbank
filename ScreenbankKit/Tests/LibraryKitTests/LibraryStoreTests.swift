import Foundation
import SwiftData
import Testing
@testable import LibraryKit

/// Contenu de l'index, comparable entre deux bases.
struct IndexSnapshot: Equatable {
    var rows: [String]
}

extension LibraryStore {
    func snapshot() throws -> IndexSnapshot {
        let screens = try modelContext.fetch(FetchDescriptor<Screen>())
        let rows = screens.map { screen in
            let flow = screen.flow
            let session = flow?.session
            return [session?.app?.name, session?.path, session?.appVersion, session?.deviceModel, flow?.name,
                    "\(flow?.order ?? -1)", "\(screen.order)", screen.name, screen.file, "\(screen.capturedAt)",
                    "\(screen.width)×\(screen.height)", screen.captureMode]
                .map { $0 ?? "∅" }.joined(separator: " | ")
        }
        return IndexSnapshot(rows: rows.sorted())
    }

    func count<T: PersistentModel>(_ type: T.Type) throws -> Int {
        try modelContext.fetchCount(FetchDescriptor<T>())
    }
}

func makeStore() throws -> LibraryStore {
    LibraryStore(modelContainer: try LibraryStore.makeContainer(inMemory: true))
}

@Test("session.json : aller-retour identique, schéma futur refusé")
func documentRoundTrip() async throws {
    try await withTemporaryFolder { root in
        var session = try makeSession(in: root, count: 2)
        try session.setInfo(appVersion: "9.0.12", deviceModel: "iPhone 16 Pro")
        try session.renameScreen(session.document.screens[0].id, to: "Accueil")
        #expect(try SessionDocument.load(from: session.url) == session.document)

        var future = session.document
        future.schemaVersion = 99
        try future.save(to: session.url)
        #expect(throws: LibraryError.unsupportedSchema) { try SessionDocument.load(from: session.url) }
    }
}

@Test("Supprimer la base puis réimporter redonne la même bibliothèque")
func reimportRestoresLibrary() async throws {
    try await withTemporaryFolder { root in
        let store = try makeStore()
        let first = try await store.createSession(in: root, app: "Spotify", appVersion: "9.0", device: testDevice, firstFlow: "Onboarding")
        for index in 1...3 {
            try await store.edit(first.url) { session in
                try session.addScreen(toFlow: session.document.flows[0].id, mode: index == 2 ? .manual : .auto, width: 1206, height: 2622) {
                    try Data("écran \(index)".utf8).write(to: $0)
                }
            }
        }
        try await store.edit(first.url) { session in
            let flow = try session.addFlow(named: "Paywall")
            try session.moveScreens([session.document.screens[2].id], toFlow: flow)
            try session.renameScreen(session.document.screens[0].id, to: "Bienvenue")
        }
        let second = try await store.createSession(in: root, app: "Deezer", appVersion: nil, device: testDevice, firstFlow: "Flow 1")
        try await store.edit(second.url) { session in
            try session.addScreen(toFlow: session.document.flows[0].id, mode: .auto, width: 1179, height: 2556) {
                try Data("deezer".utf8).write(to: $0)
            }
        }
        let before = try await store.snapshot()
        #expect(before.rows.count == 4)

        let fresh = try makeStore() // base supprimée
        let report = try await fresh.reimport(root: root)
        #expect(report == ReimportReport(sessions: 2, screens: 4))
        #expect(try await fresh.snapshot() == before)
    }
}

@Test("La réimportation signale les fichiers manquants et non référencés, et les dossiers sans JSON")
func reimportReport() async throws {
    try await withTemporaryFolder { root in
        let session = try makeSession(in: root, count: 2)
        try FileManager.default.removeItem(at: session.url.appending(path: "Flow 1/02.png"))
        try Data().write(to: session.url.appending(path: "Flow 1/99.png"))
        try FileManager.default.createDirectory(at: root.appending(path: "Spotify/vieille session"), withIntermediateDirectories: true)

        let report = try await makeStore().reimport(root: root)
        #expect(report.sessions == 1 && report.screens == 1 && report.missingFiles == 1)
        #expect(report.unreferencedFiles == ["\(session.relativePath)/Flow 1/99.png"])
        #expect(report.unreadableSessions == ["Spotify/vieille session"])
    }
}

@Test("Supprimer une session la met à la corbeille et retire l'app vide de l'index")
func deleteSession() async throws {
    try await withTemporaryFolder { root in
        let store = try makeStore()
        let session = try await store.createSession(in: root, app: "Spotify", appVersion: nil, device: testDevice, firstFlow: "Flow 1")
        #expect(try await store.count(AppEntry.self) == 1)
        try await store.deleteSession(session.url) { try FileManager.default.removeItem(at: $0) }
        #expect(!exists(session.url))
        #expect(try await store.count(AppEntry.self) == 0)
        #expect(try await store.count(CaptureSession.self) == 0)
    }
}

@Test("Renommer une app déplace ses sessions et met l'index à jour")
func renameApp() async throws {
    try await withTemporaryFolder { root in
        let store = try makeStore()
        let session = try await store.createSession(in: root, app: "Spotfy", appVersion: nil, device: testDevice, firstFlow: "Flow 1")
        let trash = TestTrash()
        try await store.renameApp(in: root, folder: "Spotfy", to: "Spotify", trash: trash.callAsFunction)
        #expect(SessionFolder.existingApps(in: root) == ["Spotify"])
        #expect(trash.paths == ["Spotfy"]) // ancien dossier vide : Corbeille, pas suppression
        #expect(try await store.snapshot().rows.isEmpty) // pas d'écran, mais…
        #expect(try await store.count(AppEntry.self) == 1)
        #expect(exists(root.appending(path: "Spotify/\(session.url.lastPathComponent)/session.json")))
    }
}

@Test("Renommer une app : toutes les sessions lisibles partent, un dossier sans session.json reste, rien n'est jeté")
func renameAppWithUnreadableFolder() async throws {
    try await withTemporaryFolder { root in
        let store = try makeStore()
        var sessions: [SessionFolder] = []
        for _ in 1...2 {
            sessions.append(try await store.createSession(in: root, app: "Spotfy", appVersion: nil, device: testDevice, firstFlow: "Flow 1"))
        }
        let notes = root.appending(path: "Spotfy/0 notes", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: notes, withIntermediateDirectories: true)
        let trash = TestTrash()
        try await store.renameApp(in: root, folder: "Spotfy", to: "Spotify", trash: trash.callAsFunction)
        for session in sessions {
            #expect(exists(root.appending(path: "Spotify/\(session.url.lastPathComponent)/session.json")))
        }
        #expect(exists(notes) && trash.paths.isEmpty)
        #expect(try await store.count(CaptureSession.self) == 2)
    }
}

@Test("Le modèle d'iPhone est déduit de la résolution, dans les deux orientations")
func deviceCatalog() {
    #expect(DeviceCatalog.model(width: 1206, height: 2622) == "iPhone 16 Pro / 17 / 17 Pro")
    #expect(DeviceCatalog.model(width: 2622, height: 1206) == "iPhone 16 Pro / 17 / 17 Pro")
    #expect(DeviceCatalog.model(width: 100, height: 200) == "iPhone (100×200)")
}

extension LibraryStore {
    /// OCR, types de zones floutées, suggestions et leur nombre, tels qu'indexés.
    func indexedScreen(_ id: UUID) throws -> [String] {
        let screen = try #require(try modelContext.fetch(FetchDescriptor<Screen>(predicate: #Predicate { $0.id == id })).first)
        return [screen.ocrText, screen.redactionKinds.joined(), screen.pendingSuggestions.joined(), "\(screen.pendingCount)"]
    }
}

extension LibraryStore {
    func indexedSearch(_ id: UUID) throws -> (String, String, String?) {
        let screen = try #require(try modelContext.fetch(FetchDescriptor<Screen>(predicate: #Predicate { $0.id == id })).first)
        return (screen.searchText, screen.appName, screen.appCategory)
    }

    func indexedRenderKey(_ id: UUID) throws -> String {
        try #require(try modelContext.fetch(FetchDescriptor<Screen>(predicate: #Predicate { $0.id == id })).first).renderKey
    }
}

@Test("Réimporter dans une base déjà remplie la remplace (pas seulement dans une base vide)")
func reimportOverExistingIndex() async throws {
    try await withTemporaryFolder { root in
        let store = try makeStore()
        let session = try await store.createSession(in: root, app: "Spotify", appVersion: nil, device: testDevice, firstFlow: "Flow 1")
        try await store.edit(session.url) { folder in
            try folder.addScreen(toFlow: folder.document.flows[0].id, mode: .auto, width: 10, height: 20) { try Data().write(to: $0) }
        }
        let before = try await store.snapshot()
        let report = try await store.reimport(root: root)
        #expect(report.sessions == 1 && report.screens == 1)
        #expect(try await store.snapshot() == before)
        #expect(try await store.count(Screen.self) == 1)
    }
}
