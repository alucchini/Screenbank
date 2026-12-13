import Foundation

/// Dossier racine de la bibliothèque, mémorisé en security-scoped bookmark.
public enum LibraryFolder {
    static let key = "libraryBookmark"

    /// Mémorise `url` (choisie par l'utilisateur) et garde l'accès ouvert.
    public static func remember(_ url: URL, in defaults: UserDefaults = .standard) throws {
        _ = url.startAccessingSecurityScopedResource()
        let bookmark = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        defaults.set(bookmark, forKey: key)
    }

    /// Dossier mémorisé, accès ouvert ; `nil` s'il n'a jamais été choisi ou n'existe plus.
    public static func restore(from defaults: UserDefaults = .standard) -> URL? {
        guard let bookmark = defaults.data(forKey: key) else { return nil }
        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, options: .withSecurityScope, bookmarkDataIsStale: &isStale)
        else { return nil }
        _ = url.startAccessingSecurityScopedResource()
        if isStale { try? remember(url, in: defaults) }
        return url
    }
}
