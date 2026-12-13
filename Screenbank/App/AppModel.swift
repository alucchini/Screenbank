import Foundation
import LibraryKit
import Observation
import SwiftData

@Observable
final class AppModel {
    enum Mode: Hashable {
        case library
        case capture
    }

    var mode = Mode.library
    let container: ModelContainer
    let library: LibraryModel
    let capture: CaptureModel

    init() {
        container = Self.makeContainer()
        library = LibraryModel(container: container)
        capture = CaptureModel(library: library)
    }

    /// L'index est reconstructible : s'il ne s'ouvre pas (schéma changé), on le supprime et on réimporte au lancement.
    private static func makeContainer() -> ModelContainer {
        if let container = try? LibraryStore.makeContainer() { return container }
        let store = URL.applicationSupportDirectory.appending(path: "default.store")
        for suffix in ["", "-shm", "-wal"] {
            try? FileManager.default.removeItem(at: URL(filePath: store.path(percentEncoded: false) + suffix))
        }
        do {
            return try LibraryStore.makeContainer()
        } catch {
            fatalError("Index de la bibliothèque impossible à créer : \(error)")
        }
    }
}
