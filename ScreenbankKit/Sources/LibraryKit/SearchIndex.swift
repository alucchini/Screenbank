import Foundation

/// Texte de recherche d'un écran, calculé à l'indexation (voir .claude/06-tagging-search.md).
public enum SearchIndex {
    /// App, catégorie, session, flow, nom, tags (clés et noms) et texte OCR, en minuscules sans accents.
    public static func text(screen: ScreenDocument, flow: FlowDocument, session: SessionDocument) -> String {
        let parts = [session.app.name, session.app.category ?? "", session.folderName, flow.name, screen.name ?? ""]
            + screen.tags.flatMap { [$0.key, $0.name] }
            + [screen.ocrText]
        return folded(parts.joined(separator: "\n"))
    }

    /// Minuscules, sans accents : « Écran » → « ecran ».
    public static func folded(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased()
    }
}
