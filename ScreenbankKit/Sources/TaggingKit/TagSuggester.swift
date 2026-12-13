import FoundationModels

/// Ce que le modèle sait d'un écran.
public struct ScreenContext: Sendable {
    public var appName: String
    public var appCategory: String?
    public var flowName: String
    public var position: Int
    public var count: Int
    public var width: Int
    public var height: Int
    public var lines: [TextLine]

    public init(
        appName: String, appCategory: String?, flowName: String, position: Int, count: Int, width: Int, height: Int,
        lines: [TextLine]
    ) {
        self.appName = appName
        self.appCategory = appCategory
        self.flowName = flowName
        self.position = position
        self.count = count
        self.width = width
        self.height = height
        self.lines = lines
    }
}

@Generable
struct ScreenTagSuggestion {
    @Guide(description: "The single screen type that best describes this screen. Add a second one only if the screen clearly serves two purposes.", .maximumCount(2))
    var screenTypes: [ScreenType]
    @Guide(description: "UI components clearly visible on this screen. Leave out 'button' unless there is a large call-to-action button.", .maximumCount(6))
    var components: [ComponentType]
}

/// Suggestions de tags par le modèle local de macOS (Foundation Models), en génération guidée :
/// il ne peut répondre qu'avec des valeurs du vocabulaire.
public enum TagSuggester {
    public static var isAvailable: Bool { SystemLanguageModel.default.isAvailable }

    /// Raison lisible si le modèle n'est pas disponible.
    public static var unavailabilityReason: String? {
        switch SystemLanguageModel.default.availability {
        case .available: nil
        case .unavailable(let reason): "Modèle indisponible (\(reason)). Active Apple Intelligence dans Réglages Système."
        }
    }

    static let instructions = """
        You label screenshots of iOS apps for a personal design-reference library.
        You get the text read on the screen (OCR) with its position, and simple layout hints.
        Answer only with the allowed values. Prefer a few confident labels over many guesses.
        Never add a component that the text or the hints do not support.
        Use "home" only for the main landing screen of the app, not for any list.
        Use "button" only when a prominent call-to-action button is visible (e.g. "Continue", "Subscribe").
        Describe what the screen is for, not which app it belongs to.
        """

    /// Clés `screenType:…` et `component:…` proposées pour l'écran.
    public static func suggest(for context: ScreenContext) async throws -> [String] {
        let session = LanguageModelSession(instructions: instructions)
        let suggestion = try await session.respond(to: prompt(for: context), generating: ScreenTagSuggestion.self).content
        return suggestion.screenTypes.map { TagVocabulary.key(kind: TagVocabulary.screenTypeKind, name: $0.rawValue) }
            + suggestion.components.map { TagVocabulary.key(kind: TagVocabulary.componentKind, name: $0.rawValue) }
    }

    /// Texte limité à ~1 500 caractères (fenêtre de contexte ~4 k tokens).
    static func prompt(for context: ScreenContext) -> String {
        let hints = LayoutHints.hints(for: context.lines)
        var text = ""
        for line in context.lines {
            let zone = line.box.midY < 0.25 ? "top" : line.box.midY > 0.75 ? "bottom" : "middle"
            let entry = "[\(zone)] \(line.text)\n"
            if text.count + entry.count > 1500 { break }
            text += entry
        }
        return """
            App: \(context.appName) (\(context.appCategory ?? "unknown category"))
            Flow: \(context.flowName), screen \(context.position) of \(context.count)
            Screen: \(context.width)×\(context.height) px, \(context.width > context.height ? "landscape" : "portrait")
            Layout hints:
            \(hints.isEmpty ? "- none" : hints.map { "- \($0)" }.joined(separator: "\n"))
            On-screen text, top to bottom, as [zone] text:
            \(text.isEmpty ? "(no text)" : text)
            """
    }
}
