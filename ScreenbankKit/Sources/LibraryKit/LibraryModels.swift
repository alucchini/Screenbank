import Foundation
import SwiftData

// Index SwiftData de la bibliothèque. Reconstructible à tout moment depuis les session.json :
// en cas de changement de schéma, on supprime la base et on réimporte (pas de migration).

@Model
public final class AppEntry {
    #Unique<AppEntry>([\.name])
    public var name: String
    public var category: String?
    @Relationship(deleteRule: .cascade, inverse: \CaptureSession.app)
    public var sessions: [CaptureSession] = []

    public init(name: String, category: String? = nil) {
        self.name = name
        self.category = category
    }
}

@Model
public final class CaptureSession {
    #Unique<CaptureSession>([\.id])
    public var id: UUID
    public var app: AppEntry?
    /// Relatif à la racine de la bibliothèque : `<App>/<date>`.
    public var path: String
    public var folderName: String
    public var startedAt: Date
    public var endedAt: Date?
    public var appVersion: String?
    public var deviceName: String
    public var deviceModel: String?
    @Relationship(deleteRule: .cascade, inverse: \Flow.session)
    public var flows: [Flow] = []

    init(document: SessionDocument, path: String) {
        id = document.id
        self.path = path
        folderName = document.folderName
        startedAt = document.startedAt
        endedAt = document.endedAt
        appVersion = document.appVersion
        deviceName = document.device.name
        deviceModel = document.device.model
    }

    public var sortedFlows: [Flow] { flows.sorted { $0.order < $1.order } }
}

@Model
public final class Flow {
    #Unique<Flow>([\.id])
    public var id: UUID
    public var session: CaptureSession?
    public var name: String
    public var order: Int
    @Relationship(deleteRule: .cascade, inverse: \Screen.flow)
    public var screens: [Screen] = []

    init(document: FlowDocument) {
        id = document.id
        name = document.name
        order = document.order
    }

    public var sortedScreens: [Screen] { screens.sorted { $0.order < $1.order } }
}

@Model
public final class Screen {
    #Unique<Screen>([\.id])
    public var id: UUID
    public var flow: Flow?
    public var name: String?
    public var order: Int
    /// Relatif au dossier de session : `Onboarding/01.png`.
    public var file: String
    public var capturedAt: Date
    public var width: Int
    public var height: Int
    public var captureMode: String
    /// Traitement de la barre de statut appliqué au fichier visible : `keep` ou `crop`.
    public var statusBar: String = "keep"
    /// Clés `kind:name` des tags posés.
    public var tags: [String] = []
    /// Clés suggérées par le modèle, en attente de validation.
    public var pendingSuggestions: [String] = []
    /// Nombre de suggestions en attente (filtrable, contrairement au tableau).
    public var pendingCount: Int = 0
    public var ocrText: String = ""
    /// Type de chaque zone floutée (e-mail, téléphone, carte), dans l'ordre du JSON.
    public var redactionKinds: [String] = []
    /// Ce dont le fichier visible est fait (barre de statut + zones floutées) : clé des miniatures en mémoire.
    public var renderKey: String = ""
    /// Texte de recherche dénormalisé (voir `SearchIndex`).
    public var searchText: String = ""
    /// Recopiés depuis l'app pour filtrer sans parcourir les relations.
    public var appName: String = ""
    public var appCategory: String?

    init(document: ScreenDocument, flow: FlowDocument, session: SessionDocument) {
        searchText = SearchIndex.text(screen: document, flow: flow, session: session)
        appName = session.app.name
        appCategory = session.app.category
        id = document.id
        name = document.name
        order = document.order
        file = document.file
        capturedAt = document.capturedAt
        width = document.width
        height = document.height
        captureMode = document.captureMode.rawValue
        statusBar = document.statusBar
        tags = document.tags.map(\.key)
        pendingSuggestions = document.pendingSuggestions
        pendingCount = document.pendingSuggestions.count
        ocrText = document.ocrText
        redactionKinds = document.redactions.map(\.kind)
        renderKey = document.renderKey
    }

    /// Emplacement du PNG dans la bibliothèque.
    public func url(in root: URL) -> URL? {
        flow?.session.map { root.appending(path: $0.path).appending(path: file) }
    }
}
