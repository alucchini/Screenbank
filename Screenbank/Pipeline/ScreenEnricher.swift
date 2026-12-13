import CoreGraphics
import Foundation
import LibraryKit
import os
import ProcessingKit
import TaggingKit

/// Analyse les écrans en tâche de fond, un à la fois : OCR, floutage des données perso, suggestions de tags.
/// Les réglages sont relus à chaque écran (Réglages > Traitement et Tags).
actor ScreenEnricher {
    nonisolated struct Job: Sendable {
        let sessionURL: URL
        let screenID: UUID
    }

    /// Ce qu'il faut savoir de l'écran pour l'analyser.
    private struct Target: Sendable {
        let screen: ScreenDocument
        let original: URL
        let context: ScreenContext
    }

    /// Nombre d'écrans en attente d'analyse.
    nonisolated let pendingCounts: AsyncStream<Int>
    private let continuation: AsyncStream<Int>.Continuation
    private let store: LibraryStore
    private var pending: [Job] = []
    private var worker: Task<Void, Never>?

    init(store: LibraryStore) {
        self.store = store
        (pendingCounts, continuation) = AsyncStream.makeStream(of: Int.self, bufferingPolicy: .bufferingNewest(1))
    }

    func enqueue(_ jobs: [Job]) {
        pending += jobs
        continuation.yield(pending.count)
        if worker == nil { worker = Task { await drain() } }
    }

    private func drain() async {
        while !pending.isEmpty {
            let job = pending.removeFirst()
            await process(job)
            continuation.yield(pending.count)
        }
        worker = nil
    }

    private func process(_ job: Job) async {
        let defaults = UserDefaults.standard
        let redacts = defaults.bool(forKey: "redactPII")
        let kinds = Set((defaults.string(forKey: "redactKinds") ?? "email,phone,card").split(separator: ",")
            .compactMap { PIIKind(rawValue: String($0)) })
        let suggests = defaults.object(forKey: "suggestTags") as? Bool ?? true
        let id = job.screenID
        do {
            let target = try await store.read(job.sessionURL) { folder -> Target in
                guard let flow = folder.document.flows.first(where: { $0.screens.contains { $0.id == id } }),
                      let screen = flow.screens.first(where: { $0.id == id })
                else { throw LibraryError.notFound }
                let context = ScreenContext(
                    appName: folder.document.app.name, appCategory: folder.document.app.category, flowName: flow.name,
                    position: screen.order + 1, count: flow.screens.count, width: screen.width, height: screen.height, lines: [])
                return Target(screen: screen, original: folder.fileURL(screen.original), context: context)
            }
            guard let image = ImageFile.read(target.original) else { return }

            let statusBar = image.height > image.width
                ? Double(StatusBar.height(width: image.width, height: image.height)) / Double(image.height) : 0
            let ocr = try await TextRecognizer.recognize(image, piiKinds: redacts ? kinds : [], ignoringTop: statusBar)
            let redactions = ocr.regions.map { region in
                Redaction(
                    kind: region.kind.rawValue, x: Int(region.rect.minX.rounded(.down)), y: Int(region.rect.minY.rounded(.down)),
                    width: Int(region.rect.width.rounded(.up)), height: Int(region.rect.height.rounded(.up)))
            }
            let redactionsChanged = redactions != target.screen.redactions
            let text = ocr.text
            try await store.edit(job.sessionURL) { folder in
                try folder.annotate(id, ocrText: text, redactions: redactions)
                if redactionsChanged { try folder.reprocess([id], render: ScreenRenderer.render) }
            }
            log.notice("Analysé : \(ocr.lines.count) lignes, \(redactions.count) zones floutées")

            guard suggests, TagSuggester.isAvailable else { return }
            var context = target.context
            context.lines = ocr.lines
            let keys = try await TagSuggester.suggest(for: context)
            try await store.edit(job.sessionURL) { try $0.setSuggestions(keys, for: id) }
            log.notice("Suggestions : \(keys.joined(separator: ", "), privacy: .public)")
        } catch {
            log.error("Analyse impossible : \(error.localizedDescription, privacy: .public)")
        }
    }
}
