import Foundation

/// Contenu de `session.json` (format : .claude/05-library-data.md). Seul type qui lit ou écrit ce fichier.
public struct SessionDocument: Codable, Equatable, Sendable {
    public static let currentSchemaVersion = 1
    public static let fileName = "session.json"

    public struct App: Codable, Equatable, Sendable {
        public var name: String
        public var category: String?

        public init(name: String, category: String? = nil) {
            self.name = name
            self.category = category
        }
    }

    public struct Device: Codable, Equatable, Sendable {
        public var name: String
        public var model: String?

        public init(name: String, model: String? = nil) {
            self.name = name
            self.model = model
        }
    }

    public var schemaVersion = Self.currentSchemaVersion
    public var id: UUID
    public var app: App
    public var appVersion: String?
    public var folderName: String
    public var startedAt: Date
    public var endedAt: Date?
    public var device: Device
    public var flows: [FlowDocument]

    public init(
        id: UUID = UUID(), app: App, appVersion: String? = nil, folderName: String, startedAt: Date,
        endedAt: Date? = nil, device: Device, flows: [FlowDocument]
    ) {
        self.id = id
        self.app = app
        self.appVersion = appVersion
        self.folderName = folderName
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.device = device
        self.flows = flows
    }

    public var screens: [ScreenDocument] { flows.flatMap(\.screens) }

    /// Lit `<session>/session.json`.
    public static func load(from sessionURL: URL) throws -> SessionDocument {
        let data = try Data(contentsOf: sessionURL.appending(path: fileName))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        struct Version: Decodable { let schemaVersion: Int }
        guard try decoder.decode(Version.self, from: data).schemaVersion <= currentSchemaVersion else {
            throw LibraryError.unsupportedSchema
        }
        return try decoder.decode(SessionDocument.self, from: data)
    }

    /// Écrit `<session>/session.json` de façon atomique.
    public func save(to sessionURL: URL) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(self).write(to: sessionURL.appending(path: Self.fileName), options: .atomic)
    }
}

public struct FlowDocument: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var order: Int
    public var screens: [ScreenDocument]

    public init(id: UUID = UUID(), name: String, order: Int = 0, screens: [ScreenDocument] = []) {
        self.id = id
        self.name = name
        self.order = order
        self.screens = screens
    }
}

public enum CaptureMode: String, Codable, Sendable {
    case auto
    case manual
}

/// Zone floutée, en pixels de l'original (origine en haut à gauche).
public struct Redaction: Codable, Equatable, Sendable {
    public var kind: String
    public var x: Int
    public var y: Int
    public var width: Int
    public var height: Int

    public init(kind: String, x: Int, y: Int, width: Int, height: Int) {
        self.kind = kind
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public struct TagDocument: Codable, Equatable, Sendable {
    public var kind: String
    public var name: String
    /// `manual` ou `ai` (suggestion acceptée).
    public var source: String

    public init(kind: String, name: String, source: String = "manual") {
        self.kind = kind
        self.name = name
        self.source = source
    }

    /// À partir d'une clé `kind:name`.
    public init?(key: String, source: String) {
        let parts = key.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        self.init(kind: parts[0], name: parts[1], source: source)
    }

    /// `screenType:login`
    public var key: String { "\(kind):\(name)" }
}

public struct ScreenDocument: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var order: Int
    public var name: String?
    /// Relatif au dossier de session : `Onboarding/01.png`.
    public var file: String
    /// Relatif au dossier de session : `.originals/Onboarding/01.png`.
    public var original: String
    public var capturedAt: Date
    public var width: Int
    public var height: Int
    public var captureMode: CaptureMode
    public var statusBar = "keep"
    public var redactions: [Redaction] = []
    public var tags: [TagDocument] = []
    public var pendingSuggestions: [String] = []
    public var rejectedSuggestions: [String] = []
    public var ocrText = ""

    /// Change dès que le fichier visible est refait autrement depuis l'original.
    public var renderKey: String {
        ([statusBar] + redactions.map { "\($0.kind) \($0.x) \($0.y) \($0.width) \($0.height)" }).joined(separator: "|")
    }

    public init(
        id: UUID = UUID(), order: Int, name: String? = nil, file: String, original: String, capturedAt: Date,
        width: Int, height: Int, captureMode: CaptureMode
    ) {
        self.id = id
        self.order = order
        self.name = name
        self.file = file
        self.original = original
        self.capturedAt = capturedAt
        self.width = width
        self.height = height
        self.captureMode = captureMode
    }
}

public enum LibraryError: LocalizedError, Equatable {
    case unsupportedSchema
    case notFound

    public var errorDescription: String? {
        switch self {
        case .unsupportedSchema: "Ce session.json vient d'une version plus récente de Screenbank."
        case .notFound: "Élément introuvable dans la session."
        }
    }
}

extension Date {
    /// Arrondi à la seconde : le JSON (ISO 8601) n'a pas de fractions, l'aller-retour reste exact.
    var wholeSeconds: Date { Date(timeIntervalSince1970: timeIntervalSince1970.rounded(.down)) }
}
