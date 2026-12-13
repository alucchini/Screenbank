import Foundation
import Testing
@testable import LibraryKit

@Test("Tags : posés une seule fois, retirés, et suggestion correspondante effacée")
func tags() async throws {
    try await withTemporaryFolder { root in
        var session = try makeSession(in: root, count: 2)
        let ids = Set(session.document.screens.map(\.id))
        let first = session.document.screens[0].id
        try session.setSuggestions(["screenType:paywall"], for: first)
        try session.addTag(TagDocument(kind: "screenType", name: "paywall"), to: ids)
        try session.addTag(TagDocument(kind: "screenType", name: "paywall"), to: ids)
        #expect(session.document.screens.allSatisfy { $0.tags.map(\.key) == ["screenType:paywall"] })
        #expect(session.document.screens[0].pendingSuggestions.isEmpty)
        try session.removeTag("screenType:paywall", from: [first])
        #expect(session.document.screens[0].tags.isEmpty && session.document.screens[1].tags.count == 1)
        #expect(try SessionDocument.load(from: session.url) == session.document)
    }
}

@Test("Suggestions : sans doublon, ni tag déjà posé, ni suggestion rejetée ; accepter crée des tags « ai »")
func suggestions() async throws {
    try await withTemporaryFolder { root in
        var session = try makeSession(in: root, count: 1)
        let id = session.document.screens[0].id
        try session.addTag(TagDocument(kind: "component", name: "tabBar"), to: [id])
        try session.setSuggestions(["screenType:home", "component:tabBar", "component:card"], for: id)
        try session.rejectSuggestion("component:card", for: id)
        #expect(session.document.screens[0].pendingSuggestions == ["screenType:home"])

        try session.setSuggestions(["screenType:home", "screenType:home", "component:card", "component:list"], for: id)
        #expect(session.document.screens[0].pendingSuggestions == ["screenType:home", "component:list"])

        try session.acceptSuggestions(for: [id], only: "component:list")
        try session.acceptSuggestions(for: [id])
        let screen = session.document.screens[0]
        #expect(screen.pendingSuggestions.isEmpty)
        #expect(screen.tags.map(\.key) == ["component:tabBar", "component:list", "screenType:home"])
        #expect(screen.tags.map(\.source) == ["manual", "ai", "ai"])
    }
}

@Test("OCR et zones floutées sont gardés dans le JSON et l'index")
func annotations() async throws {
    try await withTemporaryFolder { root in
        let store = try makeStore()
        let session = try await store.createSession(in: root, app: "Spotify", category: "music", appVersion: nil, device: testDevice, firstFlow: "Flow 1")
        let id = try await store.edit(session.url) { folder in
            try folder.addScreen(toFlow: folder.document.flows[0].id, mode: .auto, width: 10, height: 20) { try Data().write(to: $0) }.id
        }
        try await store.edit(session.url) { folder in
            try folder.annotate(id, ocrText: "Bonjour\nmarie@exemple.fr", redactions: [Redaction(kind: "email", x: 1, y: 2, width: 3, height: 4)])
            try folder.setSuggestions(["screenType:home"], for: id)
        }
        let document = try SessionDocument.load(from: session.url)
        #expect(document.app.category == "music")
        #expect(document.screens[0].redactions.first?.kind == "email")
        let rows = try await store.indexedScreen(id)
        #expect(rows == ["Bonjour\nmarie@exemple.fr", "email", "screenType:home", "1"])
    }
}

@Test("Le texte de recherche regroupe app, catégorie, session, flow, nom, tags et OCR, sans accents ni majuscules")
func searchText() async throws {
    try await withTemporaryFolder { root in
        let store = try makeStore()
        let session = try await store.createSession(in: root, app: "Spotify", category: "music", appVersion: nil, device: testDevice, firstFlow: "Onboarding")
        let id = try await store.edit(session.url) { folder in
            let id = try folder.addScreen(toFlow: folder.document.flows[0].id, mode: .manual, width: 10, height: 20) { try Data().write(to: $0) }.id
            try folder.renameScreen(id, to: "Écran d'accueil")
            try folder.addTag(TagDocument(kind: "screenType", name: "paywall"), to: [id])
            try folder.annotate(id, ocrText: "Essai GRATUIT de 30 jours", redactions: [])
            return id
        }
        let (text, app, category) = try await store.indexedSearch(id)
        for expected in ["spotify", "music", "onboarding", "ecran d'accueil", "screentype:paywall", "essai gratuit de 30 jours"] {
            #expect(text.contains(expected), "« \(expected) » manque")
        }
        #expect(app == "Spotify" && category == "music")
    }
}

@Test("La clé de rendu change avec la barre de statut et chaque zone floutée, même de même type")
func renderKey() async throws {
    try await withTemporaryFolder { root in
        let store = try makeStore()
        let session = try await store.createSession(in: root, app: "Spotify", appVersion: nil, device: testDevice, firstFlow: "Flow 1")
        let id = try await store.edit(session.url) { folder in
            try folder.addScreen(toFlow: folder.document.flows[0].id, mode: .auto, width: 10, height: 20) { try Data().write(to: $0) }.id
        }
        var keys: [String] = [try await store.indexedRenderKey(id)]
        for redactions in [
            [Redaction(kind: "email", x: 1, y: 2, width: 3, height: 4)],
            [Redaction(kind: "email", x: 5, y: 6, width: 3, height: 4)],
            [],
        ] {
            try await store.edit(session.url) { try $0.setRedactions(redactions, for: id) }
            keys.append(try await store.indexedRenderKey(id))
        }
        #expect(keys[1] != keys[0] && keys[2] != keys[1] && keys[3] == keys[0])
        try await store.edit(session.url) { try $0.reprocess([id], statusBar: "crop") { _, _, _ in nil } }
        #expect(try await store.indexedRenderKey(id) != keys[0])
    }
}
