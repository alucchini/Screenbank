# Bibliothèque

> **Statut :** Implémentée · **Depuis :** phases 2 et 3 (2026-11-06), `indexVersion` en phase 6 · **Modules :** `LibraryKit`, `Screenbank/Features/Library`, `Screenbank/Features/Inspector`, `Screenbank/Features/Settings`

## Spécification

### À quoi ça sert
Les captures sont rangées dans un dossier que je choisis, lisible dans le Finder : une app, une session par jour, des flows, puis des PNG numérotés. L'app affiche ce dossier en trois colonnes (barre latérale, grille, inspecteur) pour parcourir et regarder les écrans. Si l'index interne est perdu ou périmé, il se reconstruit à partir des fichiers.

### Comportement attendu
- Le dossier fait foi : des PNG et un `session.json` par session. L'index SwiftData ne sert qu'à l'affichage et à la recherche ; on peut le supprimer sans rien perdre.
- Quand je choisis (ou change) le dossier racine, l'app s'en souvient entre les lancements et reconstruit l'index depuis ce dossier. Les fichiers ne sont pas déplacés.
- Sans dossier choisi, ou si le dossier mémorisé est introuvable, la bibliothèque affiche « Aucune bibliothèque ».
- Au lancement, si l'index est vide ou si son format a changé, il est reconstruit sans rien demander.
- « Réimporter depuis le dossier » vide l'index, relit tous les `session.json` et affiche un bilan : sessions et écrans importés, fichiers manquants, PNG non référencés, dossiers sans `session.json` lisible. Le dossier n'est jamais modifié.
- Un écran dont le PNG a disparu est ignoré. Un `session.json` d'une version plus récente rend la session illisible (elle figure dans le bilan).
- Barre latérale : « Tous les écrans », « Récents (7 jours) », « À valider », puis Apps > Sessions > Flows.
- Grille : les écrans de l'élément choisi, sélection multiple, navigation au clavier, Coup d'œil, taille des miniatures réglable.
- Inspecteur : infos de l'écran choisi, ou de la session choisie dans la barre latérale.

### Critères d'acceptation
- [x] `session.json` : aller-retour encode → decode identique ; `schemaVersion` futur refusé.
- [x] Base supprimée puis Réimporter → bibliothèque identique (test et essai à la main).
- [x] Réimporter dans une base déjà remplie la remplace.
- [x] Le bilan signale les fichiers manquants, les PNG non référencés et les dossiers sans JSON.
- [x] Session datée, suffixée « (2) » si la date est prise ; noms nettoyés pour le Finder.
- [x] Le dossier racine est retrouvé après redémarrage (bookmark).
- [x] Arborescence dans le Finder conforme au cahier des charges.
- [x] Coup d'œil essayé à la main.

### Hors périmètre
- Migration SwiftData : l'index est jeté et reconstruit.
- Nouvel OCR pendant une réimportation (le texte est déjà dans le JSON).
- Signaler les originaux orphelins de `.originals/`.
- Plusieurs bibliothèques ouvertes en même temps.

## Réalisation

### Utilisation
- Bibliothèque : ⌘1, ou le sélecteur Bibliothèque / Capture de la barre d'outils.
- Dossier racine : Réglages (⌘,) > Bibliothèque > « Changer… », ou dans la feuille de démarrage d'une capture. « Afficher dans le Finder » juste à côté.
- Réimporter : menu Bibliothèque > « Réimporter depuis le dossier », ou Réglages > Bibliothèque.
- Inspecteur : ⌥⌘I (`InspectorCommands`), ouvert par défaut.
- Grille : clic, ⌘-clic (ajoute / retire), ⇧-clic (plage depuis le dernier clic), ⌘A, flèches. ↩ renomme, ⌫ met à la Corbeille (voir [Rangement](rangement.md)).
- Coup d'œil : Espace ouvre le premier écran sélectionné ; les flèches de Coup d'œil parcourent les écrans affichés.
- Miniatures : menu Présentation > « Agrandir / Réduire les miniatures » (⌘+ / ⌘−), par pas de 40 pt, de 80 à 400 pt, 160 par défaut, mémorisé dans UserDefaults (`thumbnailSize`).
- Afficher dans le Finder : ⇧⌘R (écrans choisis), clic droit sur une app ou une session.

### Comment ça marche

**Arborescence**
```
<Racine>/
└── <App>/
    └── <AAAA-MM-JJ>/                 session : date locale, « (2) » si déjà prise
        ├── session.json
        ├── <Flow>/01.png             fichier visible ; « 02 Nom.png » si l'écran est nommé
        └── .originals/<Flow>/01.png  original, jamais modifié
```
- Noms nettoyés (`SessionFolder.sanitized`) : `/` et `:` → `-`, espaces de bord retirés, 80 caractères max, « Sans nom » si vide.
- Numéros sur 2 chiffres, 3 au-delà de 99 écrans dans le flow.
- Le fichier visible est un lien physique vers l'original tant qu'aucun traitement ne s'applique (voir [Barre de statut](barre-de-statut.md)).

**`session.json`** (`SessionDocument`, `schemaVersion` 1) : chemins relatifs au dossier de session, dates ISO 8601 à la seconde, clés triées, écriture atomique. Les champs inconnus sont ignorés, les valeurs absentes ne sont pas écrites.
- Session : `schemaVersion`, `id`, `app {name, category}`, `appVersion`, `folderName`, `startedAt`, `endedAt`, `device {name, model}`, `flows`.
- Flow : `id`, `name`, `order`, `screens`.
- Écran : `id`, `order`, `name`, `file`, `original`, `capturedAt`, `width` et `height` (du fichier visible), `captureMode` (`auto` / `manual`), `statusBar` (`keep` / `crop`), `redactions`, `tags`, `pendingSuggestions`, `rejectedSuggestions`, `ocrText`.

**Ordre des écritures** : fichiers (atomiques) → `session.json` → index. Si l'app s'arrête entre deux, Réimporter répare.

**Index SwiftData** : `AppEntry` > `CaptureSession` (`path` = `<App>/<date>`) > `Flow` > `Screen` (`file` relatif à la session), suppression en cascade. `Screen` recopie aussi tags, OCR, suggestions, `searchText`, `appName` et `appCategory` pour filtrer sans parcourir les relations. Pas de modèle `Tag`. La base (`default.store`) est dans le conteneur de l'app, pas dans le dossier racine.

**Un seul chemin d'écriture vers l'index** : après chaque opération, `LibraryStore` supprime la session de l'index (cascade), la recrée entièrement depuis le JSON, puis retire les apps sans session. Capture, rangement et analyse passent tous par là : l'index reflète toujours le JSON.

**Reconstruction**
- Au lancement (`refreshIndexIfNeeded`, appelé par `RootView`) : si la version mémorisée (UserDefaults `indexVersion`) diffère de `LibraryModel.indexVersion` (3 aujourd'hui), ou si l'index n'a aucune session, réimport sans bilan puis enregistrement de la version. Sans cela, SwiftData ajouterait les nouveaux champs avec leur valeur par défaut aux écrans existants. **Augmenter `indexVersion` à chaque changement des modèles SwiftData.**
- Si le `ModelContainer` ne s'ouvre pas (schéma incompatible), `AppModel` supprime `default.store` (+ `-shm`, `-wal`) et le recrée vide ; le réimport du lancement le remplit.
- `reimport(root:)` : supprime les objets un par un (écrans, flows, sessions, apps ; la suppression en bloc `delete(model:)` échoue à cause de la relation écran → flow), parcourt `<racine>/*/*` (dossiers cachés ignorés), décode chaque `session.json`, retire en mémoire les écrans dont le PNG manque, liste les PNG non référencés, puis indexe.

**Dossier racine** (`LibraryFolder`) : security-scoped bookmark dans UserDefaults (`libraryBookmark`). Résolu au lancement ; périmé (`isStale`) → recréé ; introuvable → `nil`. L'accès (`startAccessingSecurityScopedResource`) reste ouvert toute la vie de l'app. Entitlements : sandbox, `files.user-selected.read-write`, `files.bookmarks.app-scope`.

**Navigation**
- Barre latérale : `List` + `OutlineGroup` (chaque ligne est sélectionnable). Apps par nom, sessions de la plus récente à la plus ancienne (icône d'enregistrement pour la session en capture), flows dans leur ordre avec leur nombre d'écrans. « À valider » : badge = nombre d'écrans avec suggestions. Changer d'élément vide la sélection.
- Grille : `@Query` filtré selon l'élément de la barre latérale, trié par date de capture décroissante. Tous / Récents / À valider : un seul bloc. App, session ou flow : un bloc par flow (sessions récentes d'abord, puis ordre des flows ; titre « date · flow » pour une app), écrans dans leur ordre. `LazyVGrid` adaptatif à la taille des miniatures ; le nombre de colonnes calculé sert aux flèches haut / bas. Vide : « Aucun écran ».
- Miniatures : `ThumbnailCache` (actor), décodage ImageIO hors du main thread (`Task.detached`, priorité utilitaire), 800 px max, `NSCache` de 300 images, clé = écran + `Screen.renderKey` (barre de statut et zones floutées, coordonnées comprises) : la miniature suit un floutage ou le retrait d'une zone.
- Inspecteur (`LibraryInspector`) :
  - un écran : nom (cliquable pour renommer), flow, position, date, mode, résolution, barre de statut, puis suggestions, tags, texte reconnu, zones floutées et infos de session ;
  - plusieurs écrans : tags communs ;
  - aucun écran mais une session dans la barre latérale : version et modèle d'iPhone modifiables (« Enregistrer »), catégorie de l'app ;
  - sinon « Aucune sélection ». Chaque vue lit la base par `@Query` et suit donc chaque écriture.
- Modèle d'iPhone : déduit de la résolution ([DeviceCatalog.swift](../ScreenbankKit/Sources/LibraryKit/DeviceCatalog.swift)), correction mémorisée par nom d'appareil ([DeviceModels.swift](../Screenbank/Shared/DeviceModels.swift)).

### Implémentation
- [LibraryStore.swift](../ScreenbankKit/Sources/LibraryKit/LibraryStore.swift) : `@ModelActor actor`, seul point d'écriture. `createSession`, `edit(sessionURL) { folder in … }`, `read`, `deleteSession`, `renameApp`, `reimport`, `isEmpty`, `makeContainer`.
- [SessionFolder.swift](../ScreenbankKit/Sources/LibraryKit/SessionFolder.swift) : une session sur disque (struct `Sendable`) ; création, ajout d'écran, rangement, retraitement. Ne touche pas à l'index.
- [SessionDocument.swift](../ScreenbankKit/Sources/LibraryKit/SessionDocument.swift) : seul type qui lit et écrit `session.json`.
- [LibraryModels.swift](../ScreenbankKit/Sources/LibraryKit/LibraryModels.swift) : modèles SwiftData. [SearchIndex.swift](../ScreenbankKit/Sources/LibraryKit/SearchIndex.swift) : `searchText` calculé à l'indexation.
- [LibraryFolder.swift](../ScreenbankKit/Sources/LibraryKit/LibraryFolder.swift) : bookmark du dossier racine.
- [AppModel.swift](../Screenbank/App/AppModel.swift) : container, suppression de la base illisible. [RootView.swift](../Screenbank/App/RootView.swift) : reconstruction au lancement.
- [LibraryModel.swift](../Screenbank/Features/Library/LibraryModel.swift) : `@Observable`, navigation, sélection, rangement, dossier, réimport. Les écritures partent vers `LibraryStore` par une [SerialQueue](../Screenbank/Shared/SerialQueue.swift), dans l'ordre des demandes ; une erreur ouvre une alerte.
- [LibraryView.swift](../Screenbank/Features/Library/LibraryView.swift) (`NavigationSplitView` + `.inspector`, alertes et bilan), [LibrarySidebar.swift](../Screenbank/Features/Library/LibrarySidebar.swift), [ScreenGrid.swift](../Screenbank/Features/Library/ScreenGrid.swift) (grille, `ScreenCell`, clavier, Coup d'œil), [ThumbnailCache.swift](../Screenbank/Features/Library/ThumbnailCache.swift).
- [LibraryInspector.swift](../Screenbank/Features/Inspector/LibraryInspector.swift), [SettingsView.swift](../Screenbank/Features/Settings/SettingsView.swift) (onglet Bibliothèque), [AppCommands.swift](../Screenbank/App/AppCommands.swift) (menus Bibliothèque et Présentation).

**Concurrence**
- La cible app est isolée `MainActor` par défaut : vues et `LibraryModel` tournent sur le main thread.
- Écritures : `LibraryModel` → `SerialQueue` → `await store.edit(...)`. La fermeture `@Sendable` s'exécute sur l'actor `LibraryStore` : fichiers, JSON et index hors du main thread, une opération à la fois. `CapturePipeline` et `ScreenEnricher` (actors) passent par le même `LibraryStore`.
- Lectures : `@Query` sur `container.mainContext` ; SwiftData y propage les sauvegardes du contexte de l'actor.

### Tests
- [LibraryStoreTests.swift](../ScreenbankKit/Tests/LibraryKitTests/LibraryStoreTests.swift) : aller-retour JSON et schéma futur ; base supprimée → réimport identique ; bilan (manquants, non référencés, sans JSON) ; réimport sur base remplie ; suppression d'une session ; renommage d'une app ; `DeviceCatalog`. Index en mémoire (`makeContainer(inMemory: true)`).
- [SessionFolderTests.swift](../ScreenbankKit/Tests/LibraryKitTests/SessionFolderTests.swift) : nommage daté + « (2) », nettoyage des noms, écran capturé (original, visible, JSON), bookmark sur un dossier temporaire.
- [Support.swift](../ScreenbankKit/Tests/LibraryKitTests/Support.swift) : dossier temporaire, session de test dont chaque « PNG » contient « écran N », corbeille de test.
- À la main (phase 3) : base supprimée + Réimporter → identique, arborescence Finder, Coup d'œil. Phase 6 : « Réimporter » échouait sur une base remplie, corrigé avec un test.

### Limites connues et pistes
- Originaux orphelins (fichier visible supprimé depuis le Finder) non signalés au réimport.
- Un dossier de session sans `session.json` n'apparaît pas ; seul un Réimporter manuel le signale (le réimport du lancement n'affiche pas de bilan).
- Dossier racine introuvable : pas redemandé automatiquement, il faut le rechoisir.
- `session.json` est réécrit à chaque capture (pas de regroupement toutes les 300 ms comme prévu au cahier des charges).
- Bibliothèque vide : l'index l'est aussi, donc un réimport (sans effet) a lieu à chaque lancement.
- VoiceOver : la miniature annonce « Écran NN Nom, Flow », sans l'app ni les tags prévus au cahier des charges ; son action par défaut sélectionne.
