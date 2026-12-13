import Foundation
import ImageIO

/// Une session sur disque : son dossier et son `session.json`. Chaque opération modifie les fichiers,
/// puis réécrit le JSON (voir .claude/05-library-data.md). Arborescence :
/// `<racine>/<App>/<date>/<Flow>/NN.png`, originaux dans `.originals/`.
public struct SessionFolder: Sendable {
    public private(set) var url: URL
    public private(set) var document: SessionDocument

    /// Chemin relatif à la racine : `<App>/<date>`.
    public var relativePath: String {
        url.deletingLastPathComponent().lastPathComponent + "/" + url.lastPathComponent
    }

    // MARK: Création et lecture

    /// Crée `<racine>/<App>/<date>` (« (2) », « (3) »… si déjà pris) et son session.json.
    public static func create(
        in root: URL, app: String, category: String? = nil, appVersion: String? = nil, device: SessionDocument.Device,
        firstFlow: String, date: Date = .now
    ) throws -> SessionFolder {
        let appURL = root.appending(path: sanitized(app), directoryHint: .isDirectory)
        let day = date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        let name = uniqueName(day, in: appURL)
        let url = appURL.appending(path: name, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let document = SessionDocument(
            app: .init(name: app, category: category), appVersion: appVersion, folderName: name, startedAt: date.wholeSeconds,
            device: device, flows: [FlowDocument(name: firstFlow)])
        let folder = SessionFolder(url: url, document: document)
        try folder.save()
        return folder
    }

    public static func open(_ url: URL) throws -> SessionFolder {
        SessionFolder(url: url, document: try SessionDocument.load(from: url))
    }

    init(url: URL, document: SessionDocument) {
        self.url = url
        self.document = document
    }

    public func save() throws {
        try document.save(to: url)
    }

    /// Dossiers de toutes les sessions (`<racine>/<App>/<date>`) qui ont un session.json.
    public static func sessionURLs(in root: URL) -> [URL] {
        subfolders(of: root).flatMap(subfolders(of:)).filter {
            FileManager.default.fileExists(atPath: $0.appending(path: SessionDocument.fileName).path(percentEncoded: false))
        }
    }

    /// Noms des apps déjà présentes dans la bibliothèque (dossiers de premier niveau).
    public static func existingApps(in root: URL) -> [String] {
        subfolders(of: root).map(\.lastPathComponent).sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    // MARK: Capture

    /// Ajoute un écran à la fin d'un flow : `write` écrit l'original. Le fichier visible est écrit par
    /// `writeVisible` s'il y a un traitement, sinon c'est un lien physique vers l'original (aucun espace en plus).
    /// `width` et `height` : taille du fichier visible.
    @discardableResult
    public mutating func addScreen(
        id: UUID = UUID(), toFlow flowID: UUID, mode: CaptureMode, width: Int, height: Int, statusBar: String = "keep",
        date: Date = .now, write: (URL) throws -> Void, writeVisible: ((URL) throws -> Void)? = nil
    ) throws -> ScreenDocument {
        guard let index = flowIndex(flowID) else { throw LibraryError.notFound }
        let flow = document.flows[index]
        let file = "\(Self.sanitized(flow.name))/\(Self.fileName(number: flow.screens.count + 1))"
        var screen = ScreenDocument(
            id: id, order: flow.screens.count, file: file, original: ".originals/\(file)",
            capturedAt: date.wholeSeconds, width: width, height: height, captureMode: mode)
        screen.statusBar = statusBar
        let files = FileManager.default
        try files.createDirectory(at: location(screen.original).deletingLastPathComponent(), withIntermediateDirectories: true)
        try files.createDirectory(at: location(screen.file).deletingLastPathComponent(), withIntermediateDirectories: true)
        try write(location(screen.original))
        if let writeVisible {
            try writeVisible(location(screen.file))
        } else {
            try files.linkItem(at: location(screen.original), to: location(screen.file))
        }
        document.flows[index].screens.append(screen)
        try save()
        return screen
    }

    /// Refait le fichier visible des écrans depuis leur original (l'original n'est jamais modifié),
    /// après avoir changé leur barre de statut si `statusBar` est donné.
    /// `render` reçoit l'écran (barre de statut, zones floutées), écrit le fichier visible traité et renvoie sa taille ;
    /// s'il renvoie `nil` (rien à traiter), le fichier visible redevient un lien vers l'original.
    public mutating func reprocess(
        _ ids: Set<UUID>, statusBar: String? = nil,
        render: (_ screen: ScreenDocument, _ original: URL, _ visible: URL) throws -> (width: Int, height: Int)?
    ) throws {
        let files = FileManager.default
        for flow in document.flows.indices {
            for index in document.flows[flow].screens.indices where ids.contains(document.flows[flow].screens[index].id) {
                if let statusBar { document.flows[flow].screens[index].statusBar = statusBar }
                let screen = document.flows[flow].screens[index]
                let original = location(screen.original)
                let visible = location(screen.file)
                var size = try render(screen, original, visible)
                if size == nil {
                    try? files.removeItem(at: visible)
                    try files.linkItem(at: original, to: visible)
                    size = Self.pixelSize(of: original)
                }
                if let size {
                    document.flows[flow].screens[index].width = size.width
                    document.flows[flow].screens[index].height = size.height
                }
            }
        }
        try save()
    }

    // MARK: Texte, zones floutées, tags

    /// Résultat de l'OCR : texte et zones à flouter (le fichier visible n'est pas refait ici, voir `reprocess`).
    public mutating func annotate(_ id: UUID, ocrText: String, redactions: [Redaction]) throws {
        try updateScreens([id]) {
            $0.ocrText = ocrText
            $0.redactions = redactions
        }
    }

    public mutating func setRedactions(_ redactions: [Redaction], for id: UUID) throws {
        try updateScreens([id]) { $0.redactions = redactions }
    }

    /// Pose un tag sur des écrans (une seule fois) et le retire de leurs suggestions.
    public mutating func addTag(_ tag: TagDocument, to ids: Set<UUID>) throws {
        try updateScreens(ids) { screen in
            if !screen.tags.contains(where: { $0.key == tag.key }) { screen.tags.append(tag) }
            screen.pendingSuggestions.removeAll { $0 == tag.key }
        }
    }

    public mutating func removeTag(_ key: String, from ids: Set<UUID>) throws {
        try updateScreens(ids) { $0.tags.removeAll { $0.key == key } }
    }

    /// Suggestions du modèle, sans les tags déjà posés ni ceux déjà rejetés.
    public mutating func setSuggestions(_ keys: [String], for id: UUID) throws {
        try updateScreens([id]) { screen in
            let known = Set(screen.tags.map(\.key) + screen.rejectedSuggestions)
            var seen = Set<String>()
            screen.pendingSuggestions = keys.filter { !known.contains($0) && seen.insert($0).inserted }
        }
    }

    /// Accepte les suggestions en attente (toutes, ou seulement `key`) : elles deviennent des tags `ai`.
    public mutating func acceptSuggestions(for ids: Set<UUID>, only key: String? = nil) throws {
        try updateScreens(ids) { screen in
            let accepted = screen.pendingSuggestions.filter { key == nil || $0 == key }
            for tag in accepted.compactMap({ TagDocument(key: $0, source: "ai") })
            where !screen.tags.contains(where: { $0.key == tag.key }) {
                screen.tags.append(tag)
            }
            screen.pendingSuggestions.removeAll { accepted.contains($0) }
        }
    }

    public mutating func rejectSuggestion(_ key: String, for id: UUID) throws {
        try updateScreens([id]) { screen in
            screen.pendingSuggestions.removeAll { $0 == key }
            if !screen.rejectedSuggestions.contains(key) { screen.rejectedSuggestions.append(key) }
        }
    }

    /// Catégorie App Store de l'app (portée par chaque session de l'app).
    public mutating func setCategory(_ category: String?) throws {
        document.app.category = category
        try save()
    }

    /// Emplacement d'un fichier de la session (chemin relatif au dossier de session).
    public func fileURL(_ relativePath: String) -> URL {
        location(relativePath)
    }

    private mutating func updateScreens(_ ids: Set<UUID>, _ change: (inout ScreenDocument) -> Void) throws {
        var found = false
        for flow in document.flows.indices {
            for index in document.flows[flow].screens.indices where ids.contains(document.flows[flow].screens[index].id) {
                change(&document.flows[flow].screens[index])
                found = true
            }
        }
        guard found else { throw LibraryError.notFound }
        try save()
    }

    /// Fin de session.
    public mutating func finish(at date: Date = .now) throws {
        document.endedAt = date.wholeSeconds
        try save()
    }

    // MARK: Flows

    /// Crée un flow (nom rendu unique), après `flowID` ou à la fin.
    @discardableResult
    public mutating func addFlow(named name: String, after flowID: UUID? = nil) throws -> UUID {
        let flow = FlowDocument(name: uniqueFlowName(name))
        let position = flowID.flatMap(flowIndex).map { $0 + 1 } ?? document.flows.count
        document.flows.insert(flow, at: position)
        try sync()
        return flow.id
    }

    public mutating func renameFlow(_ flowID: UUID, to name: String) throws {
        guard let index = flowIndex(flowID) else { throw LibraryError.notFound }
        document.flows[index].name = uniqueFlowName(name, excluding: flowID)
        try sync()
    }

    /// Supprime un flow et met ses écrans à la Corbeille.
    public mutating func deleteFlow(_ flowID: UUID, trash: (URL) throws -> Void) throws {
        guard let index = flowIndex(flowID) else { throw LibraryError.notFound }
        try deleteScreens(Set(document.flows[index].screens.map(\.id)), trash: trash)
        document.flows.removeAll { $0.id == flowID }
        try sync()
    }

    // MARK: Écrans

    /// Déplace des écrans (dans l'ordre de la session) vers un flow, avant `anchor` ou à la fin.
    /// Sert à réordonner, déplacer et découper.
    public mutating func moveScreens(_ ids: [UUID], toFlow flowID: UUID, before anchor: UUID? = nil) throws {
        let moving = Set(ids)
        guard flowIndex(flowID) != nil else { throw LibraryError.notFound }
        if let anchor, moving.contains(anchor) { return }
        var screens: [ScreenDocument] = []
        for index in document.flows.indices {
            screens += document.flows[index].screens.filter { moving.contains($0.id) }
            document.flows[index].screens.removeAll { moving.contains($0.id) }
        }
        guard let target = flowIndex(flowID) else { throw LibraryError.notFound }
        let position = anchor.flatMap { anchor in document.flows[target].screens.firstIndex { $0.id == anchor } }
            ?? document.flows[target].screens.count
        document.flows[target].screens.insert(contentsOf: screens, at: position)
        try sync()
    }

    /// Met des écrans (fichier + original) à la Corbeille et renumérote.
    public mutating func deleteScreens(_ ids: Set<UUID>, trash: (URL) throws -> Void) throws {
        do {
            for flow in document.flows.indices {
                for screen in document.flows[flow].screens where ids.contains(screen.id) {
                    for path in [screen.file, screen.original] where exists(path) { try trash(location(path)) }
                    document.flows[flow].screens.removeAll { $0.id == screen.id }
                }
            }
        } catch {
            try? sync() // garder le JSON fidèle à ce qui a déjà été supprimé
            throw error
        }
        try sync()
    }

    /// Nom affiché et ajouté au nom de fichier (« 02 Nom.png ») ; `nil` ou vide pour l'enlever.
    public mutating func renameScreen(_ id: UUID, to name: String?) throws {
        guard let (flow, screen) = screenIndex(id) else { throw LibraryError.notFound }
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        document.flows[flow].screens[screen].name = trimmed?.isEmpty == false ? trimmed : nil
        try sync()
    }

    // MARK: Session

    public mutating func setInfo(appVersion: String?, deviceModel: String?) throws {
        document.appVersion = appVersion?.isEmpty == true ? nil : appVersion
        document.device.model = deviceModel?.isEmpty == true ? nil : deviceModel
        try save()
    }

    /// Renomme le dossier de session.
    public mutating func rename(to name: String) throws {
        let parent = url.deletingLastPathComponent()
        try move(to: parent, folderName: Self.sanitized(name))
    }

    /// Range la session sous une autre app (renommer une app = déplacer toutes ses sessions).
    public mutating func moveToApp(named app: String, in root: URL) throws {
        document.app.name = app
        let appURL = root.appending(path: Self.sanitized(app), directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: appURL, withIntermediateDirectories: true)
        try move(to: appURL, folderName: document.folderName)
    }

    // MARK: Interne

    private mutating func move(to parent: URL, folderName: String) throws {
        let name = parent == url.deletingLastPathComponent() && folderName == url.lastPathComponent
            ? folderName : Self.uniqueName(folderName, in: parent)
        let destination = parent.appending(path: name, directoryHint: .isDirectory)
        if destination != url { try FileManager.default.moveItem(at: url, to: destination) }
        url = destination
        document.folderName = name
        try save()
    }

    /// Renumérote, renomme les fichiers selon leur flow, leur position et leur nom, puis écrit le JSON.
    /// Renommage en deux passes (noms temporaires puis finaux) pour éviter les collisions.
    private mutating func sync() throws {
        var moves: [(from: String, to: String)] = []
        for flow in document.flows.indices {
            document.flows[flow].order = flow
            let folder = Self.sanitized(document.flows[flow].name)
            let digits = document.flows[flow].screens.count > 99 ? 3 : 2
            for index in document.flows[flow].screens.indices {
                document.flows[flow].screens[index].order = index
                let screen = document.flows[flow].screens[index]
                let file = "\(folder)/\(Self.fileName(number: index + 1, name: screen.name, digits: digits))"
                if screen.file != file {
                    moves.append((screen.file, file))
                    document.flows[flow].screens[index].file = file
                }
                if screen.original != ".originals/\(file)" {
                    moves.append((screen.original, ".originals/\(file)"))
                    document.flows[flow].screens[index].original = ".originals/\(file)"
                }
            }
        }
        let files = FileManager.default
        let staged = try moves.filter { exists($0.from) }.map { move in
            let temporary = ".move-\(UUID().uuidString).png"
            try files.moveItem(at: location(move.from), to: location(temporary))
            return (temporary, move.to)
        }
        for (temporary, destination) in staged {
            try files.createDirectory(at: location(destination).deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.moveItem(at: location(temporary), to: location(destination))
        }
        removeEmptyFolders()
        try save()
    }

    private func removeEmptyFolders() {
        let files = FileManager.default
        for base in [url, url.appending(path: ".originals")] {
            for folder in Self.subfolders(of: base) {
                let contents = (try? files.contentsOfDirectory(atPath: folder.path(percentEncoded: false))) ?? []
                if contents.allSatisfy({ $0 == ".DS_Store" }) { try? files.removeItem(at: folder) }
            }
        }
    }

    private func uniqueFlowName(_ name: String, excluding id: UUID? = nil) -> String {
        let base = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Flow" : name
        let taken = Set(document.flows.filter { $0.id != id }.map { Self.sanitized($0.name).lowercased() })
        var candidate = base
        var index = 1
        while taken.contains(Self.sanitized(candidate).lowercased()) {
            index += 1
            candidate = "\(base) \(index)"
        }
        return candidate
    }

    private func flowIndex(_ id: UUID) -> Int? {
        document.flows.firstIndex { $0.id == id }
    }

    private func screenIndex(_ id: UUID) -> (Int, Int)? {
        for flow in document.flows.indices {
            if let screen = document.flows[flow].screens.firstIndex(where: { $0.id == id }) { return (flow, screen) }
        }
        return nil
    }

    func location(_ relativePath: String) -> URL {
        url.appending(path: relativePath)
    }

    private func exists(_ relativePath: String) -> Bool {
        FileManager.default.fileExists(atPath: location(relativePath).path(percentEncoded: false))
    }

    /// Taille en pixels d'une image, lue dans son en-tête.
    static func pixelSize(of url: URL) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int
        else { return nil }
        return (width, height)
    }

    static func subfolders(of url: URL) -> [URL] {
        let contents = (try? FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []
        return contents.filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true }
    }

    /// `name`, ou `name (2)`, `name (3)`… s'il existe déjà dans `parent`.
    static func uniqueName(_ name: String, in parent: URL) -> String {
        var candidate = name
        var index = 1
        while FileManager.default.fileExists(atPath: parent.appending(path: candidate).path(percentEncoded: false)) {
            index += 1
            candidate = "\(name) (\(index))"
        }
        return candidate
    }

    /// `3` → `03.png` ; avec un nom : `03 Accueil.png`.
    static func fileName(number: Int, name: String? = nil, digits: Int = 2) -> String {
        String(format: "%0\(digits)d", number) + (name.map { " " + sanitized($0) } ?? "") + ".png"
    }

    /// Nom utilisable dans le Finder : sans `/` ni `:`, sans espaces aux bords, 80 caractères max.
    static func sanitized(_ name: String) -> String {
        let cleaned = name
            .replacing("/", with: "-")
            .replacing(":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "Sans nom" : String(cleaned.prefix(80))
    }
}
