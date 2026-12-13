import Foundation
import Testing
@testable import LibraryKit

@Test("La session est datée, suffixée « (2) » si besoin, et a un session.json")
func sessionFolderNaming() async throws {
    try await withTemporaryFolder { root in
        let date = try Date("2026-11-05T14:32:10Z", strategy: .iso8601)
        let first = try SessionFolder.create(in: root, app: "Spotify", device: testDevice, firstFlow: "Flow 1", date: date)
        let second = try SessionFolder.create(in: root, app: "Spotify", device: testDevice, firstFlow: "Flow 1", date: date)
        let day = date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        #expect(first.url.lastPathComponent == day)
        #expect(second.url.lastPathComponent == "\(day) (2)")
        #expect(second.relativePath == "Spotify/\(day) (2)")
        #expect(try SessionDocument.load(from: second.url) == second.document)
        #expect(SessionFolder.existingApps(in: root) == ["Spotify"])
    }
}

@Test("Les noms sont nettoyés pour le Finder")
func sanitizing() {
    #expect(SessionFolder.sanitized("  Réglages/Compte: Pro ") == "Réglages-Compte- Pro")
    #expect(SessionFolder.sanitized("   ") == "Sans nom")
    #expect(SessionFolder.sanitized(String(repeating: "a", count: 100)).count == 80)
    #expect(SessionFolder.fileName(number: 3) == "03.png")
    #expect(SessionFolder.fileName(number: 3, name: "Accueil") == "03 Accueil.png")
    #expect(SessionFolder.fileName(number: 7, digits: 3) == "007.png")
}

@Test("Un écran capturé est écrit en original, visible dans son flow, et noté dans le JSON")
func addScreen() async throws {
    try await withTemporaryFolder { root in
        let session = try makeSession(in: root, count: 1)
        let screen = try #require(session.document.screens.first)
        #expect(screen.file == "Flow 1/01.png" && screen.original == ".originals/Flow 1/01.png")
        #expect(content(session.url.appending(path: screen.file)) == "écran 1")
        #expect(content(session.url.appending(path: screen.original)) == "écran 1")
        #expect(try SessionDocument.load(from: session.url).screens.count == 1)
    }
}

@Test("Réordonner renomme les fichiers sans collision et met le JSON à jour")
func reorder() async throws {
    try await withTemporaryFolder { root in
        var session = try makeSession(in: root, count: 3)
        let flow = session.document.flows[0].id
        let ids = session.document.screens.map(\.id)
        try session.moveScreens([ids[2]], toFlow: flow, before: ids[0]) // 3, 1, 2
        #expect(session.document.screens.map(\.id) == [ids[2], ids[0], ids[1]])
        #expect(content(session.url.appending(path: "Flow 1/01.png")) == "écran 3")
        #expect(content(session.url.appending(path: "Flow 1/02.png")) == "écran 1")
        #expect(content(session.url.appending(path: ".originals/Flow 1/03.png")) == "écran 2")
        #expect(try SessionDocument.load(from: session.url) == session.document)
    }
}

@Test("Supprimer met à la corbeille et renumérote")
func deleteScreens() async throws {
    try await withTemporaryFolder { root in
        var session = try makeSession(in: root, count: 3)
        let trash = TestTrash()
        try session.deleteScreens([session.document.screens[0].id], trash: trash.callAsFunction)
        #expect(trash.paths == ["01.png", "01.png"])
        #expect(session.document.screens.map(\.file) == ["Flow 1/01.png", "Flow 1/02.png"])
        #expect(content(session.url.appending(path: "Flow 1/01.png")) == "écran 2")
        #expect(!exists(session.url.appending(path: "Flow 1/03.png")))
    }
}

@Test("Renommer un écran ajoute son nom au fichier")
func renameScreen() async throws {
    try await withTemporaryFolder { root in
        var session = try makeSession(in: root, count: 2)
        try session.renameScreen(session.document.screens[1].id, to: "Choix des artistes")
        #expect(content(session.url.appending(path: "Flow 1/02 Choix des artistes.png")) == "écran 2")
        try session.renameScreen(session.document.screens[1].id, to: "  ")
        #expect(content(session.url.appending(path: "Flow 1/02.png")) == "écran 2")
    }
}

@Test("Renommer un flow renomme son dossier et retire l'ancien")
func renameFlow() async throws {
    try await withTemporaryFolder { root in
        var session = try makeSession(in: root, count: 2)
        try session.renameFlow(session.document.flows[0].id, to: "Onboarding")
        #expect(content(session.url.appending(path: "Onboarding/02.png")) == "écran 2")
        #expect(content(session.url.appending(path: ".originals/Onboarding/01.png")) == "écran 1")
        #expect(!exists(session.url.appending(path: "Flow 1")))
    }
}

@Test("Découper : nouveau flow après l'actuel avec les écrans choisis, noms uniques")
func split() async throws {
    try await withTemporaryFolder { root in
        var session = try makeSession(in: root, count: 4)
        let first = session.document.flows[0].id
        let ids = session.document.screens.map(\.id)
        let second = try session.addFlow(named: "Flow 1", after: first) // nom déjà pris
        try session.moveScreens([ids[2], ids[3]], toFlow: second)
        #expect(session.document.flows.map(\.name) == ["Flow 1", "Flow 1 2"])
        #expect(session.document.flows[1].screens.map(\.file) == ["Flow 1 2/01.png", "Flow 1 2/02.png"])
        #expect(content(session.url.appending(path: "Flow 1 2/01.png")) == "écran 3")
    }
}

@Test("Déplacer une session sous une autre app, renommer le dossier de session")
func moveAndRenameSession() async throws {
    try await withTemporaryFolder { root in
        var session = try makeSession(in: root, count: 1)
        try session.moveToApp(named: "Deezer", in: root)
        #expect(session.relativePath.hasPrefix("Deezer/"))
        #expect(session.document.app.name == "Deezer")
        try session.rename(to: "Test: paywall")
        #expect(session.url.lastPathComponent == "Test- paywall")
        #expect(try SessionDocument.load(from: session.url).folderName == "Test- paywall")
        #expect(content(session.url.appending(path: "Flow 1/01.png")) == "écran 1")
    }
}

@Test("Le dossier racine est retrouvé après redémarrage")
func bookmarkRoundTrip() async throws {
    try await withTemporaryFolder { root in
        let defaults = try #require(UserDefaults(suiteName: "screenbank-tests-\(UUID())"))
        #expect(LibraryFolder.restore(from: defaults) == nil)
        try LibraryFolder.remember(root, in: defaults)
        let restored = try #require(LibraryFolder.restore(from: defaults))
        #expect(restored.standardizedFileURL.resolvingSymlinksInPath() == root.standardizedFileURL.resolvingSymlinksInPath())
    }
}

@Test("Retraiter remplace le fichier visible sans toucher l'original, puis « garder » le restaure")
func reprocessFromOriginal() async throws {
    try await withTemporaryFolder { root in
        var session = try makeSession(in: root, count: 2)
        let first = session.document.screens[0]
        try session.reprocess([first.id], statusBar: "crop") { screen, original, visible in
            #expect(screen.statusBar == "crop") // déjà changé quand le rendu est appelé
            #expect(content(original) == "écran 1")
            try Data("écran 1 recadré".utf8).write(to: visible, options: .atomic)
            return (1206, 2436)
        }
        #expect(content(session.url.appending(path: first.file)) == "écran 1 recadré")
        #expect(content(session.url.appending(path: first.original)) == "écran 1")
        #expect(session.document.screens[0].statusBar == "crop")
        #expect(session.document.screens[0].height == 2436)
        #expect(session.document.screens[1].statusBar == "keep") // non concerné

        try session.reprocess([first.id], statusBar: "keep") { _, _, _ in nil } // rien à traiter : lien vers l'original
        #expect(content(session.url.appending(path: first.file)) == "écran 1")
        #expect(try SessionDocument.load(from: session.url).screens[0].statusBar == "keep")
    }
}

@Test("À la capture, un traitement écrit un fichier visible distinct de l'original")
func addProcessedScreen() async throws {
    try await withTemporaryFolder { root in
        var session = try SessionFolder.create(in: root, app: "Spotify", device: testDevice, firstFlow: "Flow 1")
        let screen = try session.addScreen(
            toFlow: session.document.flows[0].id, mode: .auto, width: 1206, height: 2436, statusBar: "crop",
            write: { try Data("original".utf8).write(to: $0) },
            writeVisible: { try Data("recadré".utf8).write(to: $0) })
        #expect(content(session.url.appending(path: screen.file)) == "recadré")
        #expect(content(session.url.appending(path: screen.original)) == "original")
        #expect(screen.statusBar == "crop" && screen.height == 2436)
    }
}
