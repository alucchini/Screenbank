import Foundation

/// Filtre ajouté dans le champ de recherche (voir .claude/06-tagging-search.md).
public struct SearchToken: Hashable, Identifiable, Sendable {
    public enum Kind: Hashable, Sendable {
        /// Clé `kind:name`.
        case tag(String)
        case app(String)
        case category(String)
        /// `auto` ou `manual`.
        case captureMode(String)
        /// Capturé dans les `days` derniers jours ; 0 = aujourd'hui.
        case period(days: Int)
    }

    public let kind: Kind
    public let label: String
    public var id: Kind { kind }

    public var systemImage: String {
        switch kind {
        case .tag: "tag"
        case .app: "app.dashed"
        case .category: "square.grid.3x3"
        case .captureMode: "camera"
        case .period: "calendar"
        }
    }
}

/// Recherche : tous les mots doivent être présents (ET) et tous les jetons respectés (ET).
/// Un mot trouve aussi les tags et catégories dont le libellé français le contient (« abonnement » → paywall).
public struct SearchQuery: Sendable {
    /// Pour chaque mot : le mot et les clés de vocabulaire dont le libellé le contient ; au moins un doit être présent.
    private let words: [[String]]
    private let tokens: [SearchToken]
    private let now: Date

    public init(text: String, tokens: [SearchToken] = [], now: Date = .now) {
        self.tokens = tokens
        self.now = now
        words = Self.fold(text).split(whereSeparator: \.isWhitespace).map { word in
            let word = String(word)
            return [word] + Self.vocabulary.filter { $0.label.contains(word) }.map(\.key)
        }
    }

    public var isEmpty: Bool { words.isEmpty && tokens.isEmpty }

    public func matches(
        searchText: String, tags: [String], captureMode: String, capturedAt: Date, appName: String, appCategory: String?
    ) -> Bool {
        for token in tokens {
            let ok = switch token.kind {
            case .tag(let key): tags.contains(key)
            case .app(let name): appName == name
            case .category(let key): appCategory == key
            case .captureMode(let mode): captureMode == mode
            case .period(let days):
                capturedAt >= (days == 0 ? Calendar.current.startOfDay(for: now) : now.addingTimeInterval(-Double(days) * 86_400))
            }
            if !ok { return false }
        }
        var haystack = searchText
        return haystack.withUTF8 { text in
            words.allSatisfy { alternatives in alternatives.contains { Self.contains(text, $0) } }
        }
    }

    /// Recherche d'octets (memmem) : les deux côtés sont repliés de la même façon, donc équivalente à
    /// `String.contains`, mais ~10× plus rapide (pas de comparaison caractère Unicode par caractère).
    private static func contains(_ text: UnsafeBufferPointer<UInt8>, _ word: String) -> Bool {
        var word = word
        return word.withUTF8 { needle in
            needle.isEmpty || memmem(text.baseAddress, text.count, needle.baseAddress, needle.count) != nil
        }
    }

    /// Jetons proposés pendant la frappe : tags, apps, catégories, mode de capture, période dont le libellé correspond.
    public static func suggestions(for text: String, customTags: [String], apps: [String], limit: Int = 12) -> [SearchToken] {
        let query = fold(text.trimmingCharacters(in: .whitespaces))
        guard !query.isEmpty else { return [] }
        let candidates: [SearchToken] =
            ScreenType.allCases.map { SearchToken(kind: .tag(TagVocabulary.key(kind: TagVocabulary.screenTypeKind, name: $0.rawValue)), label: $0.label) }
            + ComponentType.allCases.map { SearchToken(kind: .tag(TagVocabulary.key(kind: TagVocabulary.componentKind, name: $0.rawValue)), label: $0.label) }
            + customTags.map { SearchToken(kind: .tag(TagVocabulary.key(kind: TagVocabulary.customKind, name: $0)), label: $0) }
            + apps.map { SearchToken(kind: .app($0), label: $0) }
            + TagVocabulary.appCategories.map { SearchToken(kind: .category($0.key), label: "Catégorie : \($0.label)") }
            + [SearchToken(kind: .captureMode("manual"), label: "Capture manuelle"),
               SearchToken(kind: .captureMode("auto"), label: "Capture automatique"),
               SearchToken(kind: .period(days: 0), label: "Aujourd'hui"),
               SearchToken(kind: .period(days: 7), label: "7 derniers jours"),
               SearchToken(kind: .period(days: 30), label: "30 derniers jours")]
        return Array(candidates.filter { fold($0.label).contains(query) }.prefix(limit))
    }

    /// Libellés repliés → clés présentes dans le texte de recherche (tags `kind:name`, catégories).
    private static let vocabulary: [(label: String, key: String)] =
        ScreenType.allCases.map { (fold($0.label), fold(TagVocabulary.key(kind: TagVocabulary.screenTypeKind, name: $0.rawValue))) }
        + ComponentType.allCases.map { (fold($0.label), fold(TagVocabulary.key(kind: TagVocabulary.componentKind, name: $0.rawValue))) }
        + TagVocabulary.appCategories.map { (fold($0.label), $0.key) }

    /// Même repli que l'index (LibraryKit `SearchIndex.folded`) : minuscules, sans accents.
    static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }
}
