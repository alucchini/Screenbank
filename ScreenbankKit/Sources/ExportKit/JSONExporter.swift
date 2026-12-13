import Foundation
import LibraryKit

/// Métadonnées en JSON : une session (même format que session.json) ou toute la bibliothèque.
public enum JSONExporter {
    struct Library: Encodable {
        struct App: Encodable {
            let name: String
            let category: String?
            let sessions: [SessionDocument]
        }

        var schemaVersion = SessionDocument.currentSchemaVersion
        let exportedAt: Date
        let apps: [App]
    }

    public static func session(_ document: SessionDocument, includesOCR: Bool = true) throws -> Data {
        try encoder().encode(includesOCR ? document : withoutOCR(document))
    }

    /// Toutes les sessions lisibles sous `root`, regroupées par app.
    public static func library(root: URL, includesOCR: Bool = true, now: Date = .now) throws -> Data {
        let documents = SessionFolder.sessionURLs(in: root)
            .compactMap { try? SessionDocument.load(from: $0) }
            .map { includesOCR ? $0 : withoutOCR($0) }
        let apps = Dictionary(grouping: documents, by: \.app.name)
            .sorted { $0.key.localizedStandardCompare($1.key) == .orderedAscending }
            .map { name, sessions in
                Library.App(name: name, category: sessions.compactMap(\.app.category).first,
                            sessions: sessions.sorted { $0.startedAt < $1.startedAt })
            }
        return try encoder().encode(Library(exportedAt: Date(timeIntervalSince1970: now.timeIntervalSince1970.rounded(.down)), apps: apps))
    }

    private static func withoutOCR(_ document: SessionDocument) -> SessionDocument {
        var copy = document
        for flow in copy.flows.indices {
            for screen in copy.flows[flow].screens.indices { copy.flows[flow].screens[screen].ocrText = "" }
        }
        return copy
    }

    private static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return encoder
    }
}
