import AppKit

/// Seul accès AppKit pour le Finder.
enum Finder {
    static func reveal(_ urls: [URL]) {
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }
}
