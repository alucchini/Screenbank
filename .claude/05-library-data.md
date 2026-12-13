# 05 — Bibliothèque et données (LibraryKit)

## Principe
- **Le dossier fait foi** : PNG + `session.json` dans un dossier racine choisi par l'utilisateur.
- **SwiftData = index** pour l'UI et la recherche. Supprimable et reconstructible (« Réimporter depuis le dossier »).
- Ordre d'écriture : fichiers (atomiques) → `session.json` → base. Si la base échoue, une réimportation répare.
- **Un seul point d'écriture : l'actor `LibraryStore`** (capture comme rangement). `edit(sessionURL) { folder in … }` ouvre la session, applique l'opération (fichiers + JSON) puis **remplace toute la session dans l'index** à partir du JSON. Un seul chemin d'écriture vers la base, donc la base reflète toujours le JSON.
- **Pas de migration SwiftData** : si la base ne s'ouvre plus (schéma changé), elle est supprimée puis reconstruite. Au lancement, base vide **ou `indexVersion` changé** → réimport automatique (SwiftData ajoute sinon les nouveaux champs vides aux écrans existants). **Augmenter `indexVersion` (LibraryModel) à chaque changement des modèles.**
- Réimport : suppression objet par objet (la suppression en bloc `delete(model:)` échoue avec les relations écran → flow).
- La session en cours de capture est verrouillée : pas de rangement tant qu'elle tourne.
- Déplacer des écrans d'une session à une autre n'est pas pris en charge (V1).

## Dossier racine
- Choisi au premier lancement (`.fileImporter`, dossiers seulement), modifiable dans les Réglages.
- Mémorisé en **security-scoped bookmark** (`bookmarkData(options: .withSecurityScope)`) dans `UserDefaults`. Résolu au lancement ; `isStale` → recréé ; introuvable → redemandé.
- `startAccessingSecurityScopedResource()` pendant toute la vie de l'app.
- Entitlements (si sandbox) : `com.apple.security.app-sandbox`, `com.apple.security.files.user-selected.read-write`, `com.apple.security.files.bookmarks.app-scope`, `com.apple.security.device.camera`.

## Arborescence
```
<Racine>/
└── Spotify/                               App
    └── 2026-11-05/                        Session (date locale ; « 2026-11-05 (2) » si déjà prise)
        ├── session.json
        ├── Onboarding/                    Flow
        │   ├── 01.png
        │   ├── 02 Choix des artistes.png  écran renommé : « NN Nom.png »
        │   └── 03.png
        ├── Réglages/
        │   └── 01.png
        └── .originals/                    originaux non traités, même structure
            ├── Onboarding/01.png
            └── …
```
- Noms nettoyés : `/` et `:` remplacés par `-`, espaces de bord retirés, 80 caractères max.
- Numéros sur 2 chiffres (3 au-delà de 99 écrans dans un flow).
- Flow par défaut : « Flow 1 » ; ⇧⌘N en capture crée « Flow 2 »… (renommables).

## Opérations
Toujours : fichiers → `session.json` → base.
| Opération | Effet sur les fichiers |
|---|---|
| Ajouter un écran | écrit `.originals/<flow>/NN.png`, puis `<flow>/NN.png` en **lien physique** vers lui (aucun espace en plus) ; un traitement remplacera plus tard le fichier visible sans toucher l'original |
| Réordonner (glisser) | renomme les fichiers du flow en 2 passes (noms temporaires, puis finaux) pour éviter les collisions |
| Supprimer | PNG + original vers la **Corbeille** (`FileManager.trashItem`), renumérotation |
| Renommer écran / flow / session / app | renomme le fichier ou le dossier |
| Déplacer vers un autre flow | déplace les fichiers, renumérote les deux flows |
| Découper | « Nouveau flow à partir de la sélection » : crée un flow et y déplace les écrans choisis |
| Annuler la dernière capture | comme Supprimer, pendant la session |

`session.json` est réécrit atomiquement après chaque opération (regroupé toutes les 300 ms pendant la capture).

## Modèles SwiftData
État réel (phase 3) dans `LibraryModels.swift` : `AppEntry`, `CaptureSession` (avec `path` = `<App>/<date>` relatif à la racine), `Flow`, `Screen` (avec `file` relatif à la session). Les champs `tags`, `ocrText`, `searchText`, `redactions`, suggestions et le modèle `Tag` arrivent en phases 5–6 (ajout sans migration, voir plus haut). Cible complète :
```swift
@Model final class AppEntry {
    #Unique<AppEntry>([\.name])
    var name: String
    var category: String?                    // clé de TagVocabulary.appCategories
    @Relationship(deleteRule: .cascade, inverse: \CaptureSession.app)
    var sessions: [CaptureSession] = []
}

@Model final class CaptureSession {
    #Unique<CaptureSession>([\.id])
    var id: UUID
    var app: AppEntry?
    var folderName: String                   // "2026-11-05" ou "2026-11-05 (2)"
    var startedAt: Date
    var endedAt: Date?
    var appVersion: String?                  // saisie manuelle
    var deviceName: String                   // "iPhone de …"
    var deviceModel: String?                 // déduit de la résolution, modifiable
    @Relationship(deleteRule: .cascade, inverse: \Flow.session)
    var flows: [Flow] = []
}

@Model final class Flow {
    #Unique<Flow>([\.id])
    var id: UUID
    var session: CaptureSession?
    var name: String
    var order: Int
    @Relationship(deleteRule: .cascade, inverse: \Screen.flow)
    var screens: [Screen] = []
}

@Model final class Screen {
    #Unique<Screen>([\.id])
    var id: UUID
    var flow: Flow?
    var name: String?
    var order: Int
    var fileName: String                     // "02 Choix des artistes.png"
    var capturedAt: Date
    var width: Int                           // pixels du PNG enregistré
    var height: Int
    var captureMode: String                  // "auto" ou "manual"
    var statusBar: String                    // "keep" ou "crop"
    var ocrText: String = ""
    var tags: [Tag] = []
    var pendingSuggestions: [String] = []    // clés "screenType:login"
    var rejectedSuggestions: [String] = []
    var redactions: [Redaction] = []         // struct Codable
    var searchText: String = ""              // dénormalisé, voir 06
}

@Model final class Tag {
    #Unique<Tag>([\.key])
    var key: String                          // "screenType:login"
    var kind: String                         // "screenType", "component" ou "custom"
    var name: String                         // "login"
    @Relationship(inverse: \Screen.tags) var screens: [Screen] = []
}
```
- Enums stockés en `String` (les prédicats SwiftData sur enums sont fragiles) ; enums Swift côté API.
- Origine d'un tag (`manual` / `ai`) : seulement dans le JSON (`source`), pas besoin en base. `// ponytail:` à ajouter si on veut filtrer dessus.
- `ModelContainer` dans le conteneur de l'app, pas dans le dossier racine.
- Écritures via `@ModelActor LibraryStore` ; l'UI lit avec `@Query` sur le contexte principal.

## Format `session.json` (schemaVersion 1)
```json
{
  "schemaVersion": 1,
  "id": "7C1E2A40-…",
  "app": { "name": "Spotify", "category": "music" },
  "appVersion": "9.0.12",
  "folderName": "2026-11-05",
  "startedAt": "2026-11-05T14:32:10Z",
  "endedAt": "2026-11-05T14:51:44Z",
  "device": { "name": "iPhone de …", "model": "iPhone 16 Pro" },
  "flows": [
    {
      "id": "A9F0C3D1-…",
      "name": "Onboarding",
      "order": 0,
      "screens": [
        {
          "id": "51B2E8F7-…",
          "order": 0,
          "name": null,
          "file": "Onboarding/01.png",
          "original": ".originals/Onboarding/01.png",
          "capturedAt": "2026-11-05T14:32:18Z",
          "width": 1206,
          "height": 2622,
          "captureMode": "auto",
          "statusBar": "keep",
          "redactions": [
            { "kind": "email", "x": 120, "y": 880, "width": 640, "height": 54 }
          ],
          "tags": [
            { "kind": "screenType", "name": "onboarding", "source": "manual" },
            { "kind": "component", "name": "pageControl", "source": "ai" }
          ],
          "pendingSuggestions": ["component:button"],
          "rejectedSuggestions": ["screenType:paywall"],
          "ocrText": "Bienvenue sur Spotify\nDes millions de titres…"
        }
      ]
    }
  ]
}
```
Règles :
- Dates ISO 8601 en UTC, clés camelCase, `JSONEncoder` avec `.prettyPrinted` et `.sortedKeys`.
- Chemins **relatifs au dossier de session**. Coordonnées des `redactions` en pixels de l'original.
- `source` : `manual` ou `ai` (suggestion acceptée).
- Champ inconnu → ignoré à la lecture. `schemaVersion` supérieur au supporté → session ignorée avec avertissement.
- `SessionDocument` (Codable) est le seul type qui lit/écrit ce format ; ExportKit le réutilise.

## Réimporter depuis le dossier
1. Repartir d'une base vide.
2. Parcourir `<Racine>/*/*/session.json`.
3. Pour chaque session : décoder, créer App / Session / Flows / Screens / Tags, recalculer `searchText`.
4. Écran dont le fichier manque → ignoré et compté. PNG absent du JSON → listé comme « non référencé ».
5. Rapport : « 12 sessions, 418 écrans importés · 2 fichiers manquants · 1 PNG non référencé ».
Pas de nouvel OCR : le texte est déjà dans le JSON. Le dossier n'est jamais modifié pendant une réimportation.
Limite : les originaux orphelins (dans `.originals/`, fichier visible supprimé depuis le Finder) ne sont pas signalés.

## Modèle d'iPhone
Déduit de la résolution par une table (`DeviceCatalog`, ex. 1206×2622 → « iPhone 16 Pro / 17 »), modifiable dans l'inspecteur de session, mémorisé par nom d'appareil dans `UserDefaults`.

## Tests
- Aller-retour JSON (encode → decode → égal), champs optionnels compris.
- Réimport : bibliothèque de fixtures → base en mémoire → comptes et contenus attendus, rapport correct.
- Réordonner : noms finaux corrects, aucune collision, JSON à jour.
- Supprimer : corbeille injectée (closure), renumérotation.
- Nettoyage des noms (`/`, `:`, longueur), suffixe « (2) » de session.
- Bookmark : création et résolution sur un dossier temporaire.
