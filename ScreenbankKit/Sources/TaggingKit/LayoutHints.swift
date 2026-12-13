import Foundation

/// Indices de mise en page tirés des lignes OCR, pour aider le modèle (heuristiques simples, pas de vision lourde).
public enum LayoutHints {
    public static func hints(for lines: [TextLine]) -> [String] {
        var hints: [String] = []
        let bottomLabels = lines.filter { $0.box.minY > 0.88 && $0.text.count <= 14 }
        if (3...5).contains(bottomLabels.count),
           let spread = bottomLabels.map(\.box.midX).max().flatMap({ max in bottomLabels.map(\.box.midX).min().map { max - $0 } }),
           spread > 0.5 {
            hints.append("\(bottomLabels.count) short labels evenly spaced at the bottom (likely tab bar)")
        }
        if lines.contains(where: { $0.box.maxY < 0.2 && $0.box.height > 0.025 }) {
            hints.append("large title near the top")
        }
        if lines.contains(where: { $0.text.contains(/(?i)\b(e-?mail|mot de passe|password|identifiant|username)\b/) }) {
            hints.append("text fields for credentials")
        }
        if lines.contains(where: {
            $0.box.minY > 0.75 && abs($0.box.midX - 0.5) < 0.1
                && $0.text.contains(/(?i)^(continuer|suivant|commencer|s'abonner|essayer|continue|next|get started|subscribe|try)/)
        }) {
            hints.append("primary button at the bottom")
        }
        if lines.contains(where: { $0.text.contains(/(?i)([€$£]\s?\d|\d\s?[€$£]|par mois|par an|\/mois|\/an|per month|per year|\/month|\/year)/) }) {
            hints.append("pricing text")
        }
        if lines.count < 3 {
            hints.append("mostly visual or empty (very little text)")
        }
        return hints
    }
}
