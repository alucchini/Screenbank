import Foundation
import Testing
@testable import TaggingKit

/// Écran de test (texte déjà replié, comme celui de l'index).
struct Indexed {
    var searchText: String
    var tags: [String] = []
    var captureMode = "auto"
    var capturedAt = Date(timeIntervalSince1970: 1_800_000_000)
    var appName = "Spotify"
    var appCategory: String? = "music"

    func matches(_ query: SearchQuery) -> Bool {
        query.matches(
            searchText: searchText, tags: tags, captureMode: captureMode, capturedAt: capturedAt,
            appName: appName, appCategory: appCategory)
    }
}

let now = Date(timeIntervalSince1970: 1_800_000_000 + 3600)

@Test("Tous les mots doivent être présents, sans tenir compte des accents ni des majuscules")
func words() {
    let screen = Indexed(searchText: "spotify\nonboarding\nessai gratuit de 30 jours")
    #expect(screen.matches(SearchQuery(text: "Essai GRATUIT")))
    #expect(screen.matches(SearchQuery(text: "  gratuit   spotify ")))
    #expect(!screen.matches(SearchQuery(text: "gratuit annuel")))
    #expect(Indexed(searchText: "ecran d'accueil").matches(SearchQuery(text: "Écran")))
    #expect(SearchQuery(text: "  ").isEmpty)
}

@Test("Un mot trouve les tags et catégories par leur libellé français")
func labelExpansion() {
    let paywall = Indexed(searchText: "screentype:paywall\npaywall")
    #expect(paywall.matches(SearchQuery(text: "abonnement")))
    #expect(Indexed(searchText: "component:tabbar").matches(SearchQuery(text: "onglets")))
    #expect(Indexed(searchText: "music").matches(SearchQuery(text: "musique")))
    #expect(!Indexed(searchText: "screentype:login").matches(SearchQuery(text: "abonnement")))
}

@Test("Les jetons filtrent par tag, app, catégorie, mode de capture et période")
func tokens() {
    let screen = Indexed(searchText: "x", tags: ["screenType:paywall"], captureMode: "manual")
    func query(_ kind: SearchToken.Kind) -> SearchQuery { SearchQuery(text: "", tokens: [SearchToken(kind: kind, label: "")], now: now) }
    #expect(screen.matches(query(.tag("screenType:paywall"))))
    #expect(!screen.matches(query(.tag("screenType:login"))))
    #expect(screen.matches(query(.app("Spotify"))) && !screen.matches(query(.app("Deezer"))))
    #expect(screen.matches(query(.category("music"))) && !screen.matches(query(.category("games"))))
    #expect(screen.matches(query(.captureMode("manual"))) && !screen.matches(query(.captureMode("auto"))))
    #expect(screen.matches(query(.period(days: 7))))
    var old = screen
    old.capturedAt = now.addingTimeInterval(-10 * 86_400)
    #expect(!old.matches(query(.period(days: 7))) && old.matches(query(.period(days: 30))))
}

@Test("Mots et jetons se combinent (ET)")
func combined() {
    let screen = Indexed(searchText: "essai gratuit", tags: ["screenType:paywall"])
    let paywall = SearchToken(kind: .tag("screenType:paywall"), label: "Paywall")
    #expect(screen.matches(SearchQuery(text: "essai", tokens: [paywall])))
    #expect(!screen.matches(SearchQuery(text: "essai", tokens: [paywall, SearchToken(kind: .app("Deezer"), label: "")])))
}

@Test("Les suggestions de jetons suivent la frappe")
func suggestions() {
    let tokens = SearchQuery.suggestions(for: "pay", customTags: ["Paywall annuel"], apps: ["PayPal"])
    #expect(tokens.map(\.label).contains("Paywall / Abonnement"))
    #expect(tokens.map(\.label).contains("Paywall annuel"))
    #expect(tokens.contains { $0.kind == .app("PayPal") })
    #expect(SearchQuery.suggestions(for: "musi", customTags: [], apps: []).contains { $0.kind == .category("music") })
    #expect(SearchQuery.suggestions(for: "", customTags: [], apps: []).isEmpty)
}

@Test("Recherche en moins de 200 ms sur 5 000 écrans")
func performance() {
    let filler = (0..<120).map { "ligne de texte reconnu numero \($0)" }.joined(separator: "\n")
    let screens = (0..<5_000).map { index in
        Indexed(
            searchText: "app \(index % 50)\nflow \(index % 7)\n" + (index % 10 == 0 ? "essai gratuit\nscreentype:paywall\n" : "") + filler,
            tags: index % 10 == 0 ? ["screenType:paywall"] : [], appName: "App \(index % 50)")
    }
    let query = SearchQuery(
        text: "essai abonnement numero", tokens: [SearchToken(kind: .period(days: 30), label: "")], now: now)
    let start = ContinuousClock.now
    let results = screens.filter { $0.matches(query) }
    let elapsed = ContinuousClock.now - start
    #expect(results.count == 500)
    #expect(elapsed < .milliseconds(200), "\(elapsed)")
}
