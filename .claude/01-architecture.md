# 01 — Architecture

## Vue d'ensemble
```
┌──────────────── App Screenbank (SwiftUI, MainActor) ────────────────┐
│ Features : Library · Capture · Inspector · Search · Export · Settings │
│ Pipeline : CapturePipeline (relie les Kits)                          │
└──────┬───────────┬───────────┬────────────┬───────────┬──────────┬───┘
   CaptureKit  DetectionKit  TaggingKit  ProcessingKit  LibraryKit  ExportKit
                                                            ▲          │
                                                            └──────────┘  (format JSON)
```
Règle : les Kits ne se connaissent pas, sauf **ExportKit → LibraryKit** (type `SessionDocument`). L'app orchestre.
Chaque Kit n'échange que des types système (`CVPixelBuffer`, `CGImage`, `CGRect`, `URL`, `Data`) ou ses propres types valeur.

## Arborescence
```
Screenbank/
├── CONTEXT.md
├── CLAUDE.md                    importe CONTEXT.md
├── .claude/                     cahier des charges
├── Screenbank.xcodeproj         schéma partagé « Screenbank »
├── Screenbank.xctestplan        tests de tous les modules du package
├── Screenbank/                  app
│   ├── App/                     ScreenbankApp, commandes (menus), AppModel
│   ├── Pipeline/                CapturePipeline
│   ├── Features/
│   │   ├── Library/             barre latérale, grille, rangement
│   │   ├── Capture/             aperçu, HUD, zones à ignorer
│   │   ├── Inspector/
│   │   ├── Search/
│   │   ├── Export/
│   │   └── Settings/
│   ├── Shared/                  vues réutilisées (seulement si 2 usages ou plus)
│   └── Resources/               Localizable.xcstrings, Screenbank.entitlements (Info.plist généré par les réglages de build)
└── ScreenbankKit/
    ├── Package.swift            swift-tools 6.x, .macOS(.v26)
    ├── Sources/{CaptureKit, DetectionKit, ProcessingKit, LibraryKit, TaggingKit, ExportKit}
    └── Tests/{…}Tests/          + Fixtures/
```
Le projet Xcode utilise des dossiers synchronisés : un fichier ajouté sur disque est compilé sans toucher au `.pbxproj`.

## Modules
| Module | Entrée → sortie | API principale (indicative) |
|---|---|---|
| CaptureKit | iPhone → `Frame` (CVPixelBuffer + horodatage) | `DeviceMonitor` (appareils, AsyncStream), `CaptureService` (actor : start/pause/resume/stop, `frames`), `CapturePreview` (NSViewRepresentable), protocole `FrameSource` |
| DetectionKit | `CVPixelBuffer` + horodatage → `DetectionEvent` | `DetectionEngine` (actor), `DetectionSettings`, `IgnoreZone` |
| TaggingKit | `CGImage` → texte, PII, tags | `TextRecognizer`, `PIIDetector`, `TagVocabulary`, `LayoutHints`, protocole `TagSuggester` + `FoundationModelsTagSuggester`, `SearchText` |
| ProcessingKit | `CGImage` + options → `CGImage` / PNG | `StatusBarProcessor`, `StatusBarMetrics`, `Redactor`, `PNGWriter` |
| LibraryKit | opérations → fichiers + base | modèles `@Model`, `LibraryStore` (`@ModelActor`), `SessionDocument` (Codable), `Reimporter`, `LibraryFolder` (bookmark), `DeviceCatalog` |
| ExportKit | `SessionDocument` + dossier → fichier | `ContactSheetExporter`, `PDFExporter`, `SketchExporter`, `ZipWriter`, `JSONExporter` |

## Flux de données (capture)
1. `DeviceMonitor` signale un iPhone ; l'utilisateur démarre une session.
2. `CaptureService` reçoit les frames AVFoundation et garde **la dernière** (l'aperçu, lui, est branché directement sur la session AVFoundation).
3. Un échantillonneur (`Task` + `ContinuousClock`, 5 fps) prend la dernière frame et l'envoie au `DetectionEngine`, même si aucune nouvelle frame n'est arrivée.
4. `DetectionEngine` émet `.captured(id, frame, reason)` quand un écran nouveau est stable (ou sur capture manuelle).
5. `CapturePipeline` : copie en `CGImage` pleine résolution → OCR → détection PII → traitement → `LibraryStore.addScreen(…)` (original + PNG + `session.json` + base).
6. En tâche de fond basse priorité : suggestions de tags (Foundation Models).
7. L'UI observe la base (`@Query`) et le flux d'événements du pipeline (compteur, miniatures, état).

## Concurrence
- App : isolation par défaut `MainActor`. Vues et modèles de vue `@Observable`, sur le main actor.
- Kits : `nonisolated` par défaut, mode Swift 6 (vérification stricte complète).
- `CaptureService` : `actor` dont l'exécuteur est la `DispatchSerialQueue` du delegate AVFoundation (`unownedExecutor`). Le callback vidéo est donc déjà isolé à l'actor (`assumeIsolated`), sans saut de file.
- `DetectionEngine`, `TextRecognizer`, exporteurs : `actor` ou fonctions `async` hors main. `LibraryStore` : `@ModelActor`.
- `Frame` : `struct Frame: @unchecked Sendable` (CVPixelBuffer lu seulement). Seule exception prévue, commentée `// SAFETY:`.
- Contre-pression : `AsyncStream(bufferingPolicy: .bufferingNewest(1))` partout où circulent des frames. On jette plutôt que d'accumuler.
- Les buffers du pool AVFoundation ne sont jamais gardés : copie en `CGImage` dès qu'on capture.
- Arrêter une session annule ses `Task` (échantillonneur, OCR, suggestions).

## Injection de dépendances
- Par initialiseur, sans conteneur.
- Protocoles seulement là où les tests ont besoin d'un double :
  - `FrameSource` : vrai iPhone / séquence d'images de test.
  - `TagSuggester` : Foundation Models / réponse fixe (le modèle peut être indisponible).
- Petites dépendances = closures avec valeur par défaut (ex. `trash: (URL) throws -> Void = FileManager.default.trashItem`).
- Vision, ImageIO, SwiftData (`isStoredInMemoryOnly`) tournent tels quels en test : pas de faux.

## Persistance
Vérité = dossier racine (PNG + `session.json`). SwiftData = index pour l'UI et la recherche. Toute modification passe par l'actor `LibraryStore` : fichiers (atomiques), puis JSON, puis remplacement de la session dans l'index. L'UI lit avec `@Query` (contexte principal) et ne s'abonne jamais à des objets lus une fois. Détail : `05-library-data.md`.

## Erreurs et logs
- Chaque Kit expose un `enum …Error: LocalizedError`, messages en français.
- `Logger` (os), sous-système `Screenbank`, une catégorie par module.
