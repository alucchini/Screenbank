# Exports

> **Statut :** Implémentée · **Depuis :** phase 7 (2026-11-06) · **Modules :** `ExportKit`, `Screenbank/Features/Export`, `Screenbank/Features/Library`

## Spécification

### À quoi ça sert
Sortir les captures vers les outils de design ou pour les partager. Une planche PNG montre un flow d'un coup d'œil. Un PDF se feuillette. Un `.sketch` s'ouvre dans Sketch ou s'importe dans Figma. Un JSON garde toutes les métadonnées.

### Comportement attendu
- ⌘E (menu Bibliothèque > Exporter…) ouvre la feuille d'export selon la barre latérale : un flow choisi → ce flow ; une session → cette session ; sinon (Tous les écrans, Récents, À valider, une app) → toute la bibliothèque. La commande est grisée sans dossier de bibliothèque.
- Clic droit > Exporter… sur un flow ou une session de la barre latérale ouvre la même feuille.
- Formats proposés selon la portée :

  | Portée | Formats |
  |---|---|
  | Flow | Planche PNG, PDF, Sketch, JSON |
  | Session | PDF, Sketch, JSON |
  | Bibliothèque | JSON |

- La feuille affiche la portée, le format, ses options, puis « Exporter… » ouvre le panneau d'enregistrement du système avec un nom proposé : `Spotify – Onboarding.png` (un flow), `Spotify – 2026-11-05.pdf` (une session), `Bibliothèque Screenbank.json`.
- Erreur (PNG illisible pour le Sketch, planche impossible à réduire) : message dans la feuille, rien n'est écrit.
- Planche de plus de 32 000 px de côté : l'échelle est réduite automatiquement.

### Critères d'acceptation
- [x] Titres d'écran « 01 », « 02 Nom »… ; titre d'export selon la portée.
- [x] Le ZIP est relu par l'outil du système (`ditto`), contenus et noms UTF-8 intacts.
- [x] Sketch : une page par flow, un artboard nommé par écran dans l'ordre, chaque image présente dans l'archive.
- [x] `.sketch` importé dans Figma sans erreur, pages et artboards nommés et ordonnés (validé par l'utilisateur).
- [x] PDF : page de titre, puis un écran par page ou une page de grille par flow.
- [x] Planche : dimensions selon échelle, colonnes et marges ; échelle réduite au-delà de 32 000 px.
- [x] JSON : session identique à `session.json` ; bibliothèque regroupée par app ; OCR retiré si demandé.
- [x] Planche et PDF (grille et page) vérifiés à l'œil sur de vraies captures.

### Hors périmètre
- Pas de portée « sélection d'écrans ».
- Pas de signets dans le PDF.
- Pas de format Figma natif (`.fig` fermé) : Figma importe le `.sketch`.
- Planche seulement pour un flow.

## Réalisation

### Utilisation
- ⌘E : menu Bibliothèque > Exporter… (bascule en mode Bibliothèque). Clic droit > Exporter… sur un flow ou une session.
- Format par défaut : Sketch (JSON pour la bibliothèque). Les options ne sont pas mémorisées d'une ouverture à l'autre.
- **Planche PNG** : échelle 100 / 50 / 25 % (défaut 50 %) ; écrans par ligne 1 à 30 (défaut 10) ; fond blanc / noir / transparent (défaut blanc) ; légendes aucune / numéro / numéro et nom (défaut numéro et nom) ; titre du flow en en-tête (défaut oui). Fixes : espacement 80 px, marge 120 px.
- **PDF** : un écran par page (défaut) ou grille A4 paysage, 2 à 8 colonnes (défaut 4).
- **Sketch** : aucune option. Pour Figma : Fichier > Importer le `.sketch`.
- **JSON** : « Inclure le texte reconnu (OCR) » (défaut oui), pour la session comme pour la bibliothèque.

### Comment ça marche
**Source.** Session et flow partent du `session.json` lu sur le disque (pas de l'index SwiftData), converti en `ExportSession` : flows dans l'ordre, filtrés si la portée est un flow, écrans titrés numéro sur 2 chiffres + nom (« 02 Choix des artistes », ou « 03 » sans nom). Titre : « App – Flow » pour un seul flow, sinon « App – <dossier de session> ». Les images sont les **fichiers visibles** : barre de statut recadrée et floutage compris. Les originaux ne sont jamais exportés.

**Flux et concurrence.** `ExportSheet.prepare()` tourne sur le main actor :
1. lit le document par l'actor `LibraryStore` (`read`, sans toucher à l'index) ;
2. calcule tout le fichier en mémoire (`Data`) dans un `Task.detached`, hors du main thread ;
3. emballe les octets dans `ExportFile`, un `FileDocument` qui les écrit tels quels ;
4. ouvre `.fileExporter` (panneau système). Succès : la feuille se ferme. Échec : message dans la feuille.

**Planche PNG** (`ContactSheet`). Hauteur de ligne = plus grande hauteur d'écran × échelle ; chaque écran est mis à cette hauteur ; largeur de colonne = écran le plus large. Colonnes = min(nombre d'écrans, écrans par ligne). Taille de légende = max(14, 56 × échelle) px ; titre 2× plus grand, en gras ; en-tête = 4 tailles de légende. Garde-fou : tant que la planche dépasse 32 000 px, l'échelle est multipliée par min(0,95, 32 000 ÷ côté), 10 essais au plus. Seules les images rétrécissent, pas les marges. Toujours trop grande : échec. Rendu Core Graphics (sRGB 8 bits avec alpha), texte Core Text en police système, PNG via ImageIO.

**PDF** (`PDFExporter`). Contexte `CGContext(consumer:mediaBox:)`, titre du PDF = titre d'export.
- Page de titre A4 paysage (842 × 595 pt) : app (36 pt, gras), version, date, appareil · modèle, liste des flows.
- Un écran par page : page = taille de l'écran en points + marge de 36 pt + 28 pt de légende « Flow · 01 Nom » (11 pt). Points = pixels ÷ 2 si le petit côté fait au plus 828 px, sinon ÷ 3.
- Grille : A4 paysage, marge 36 pt, espacement 18 pt, titre du flow en haut (16 pt, gras), légendes 9 pt. Hauteur des cases selon l'écran le plus allongé ; autant de lignes que la page en contient ; chaque flow commence une nouvelle page.
- Un PNG illisible est sauté (planche aussi).

**Sketch** (`SketchExporter`). Une page par flow, un artboard par écran, nommé comme l'écran. Taille de l'artboard = pixels ÷ échelle (même règle 2 / 3 que le PDF). Les artboards sont en ligne à partir de x = 0, avec 100 pt d'écart. Dans chaque artboard, un calque `bitmap` le remplit et pointe vers son image. Les PNG sont copiés octet pour octet, nommés par leur SHA-1 (CryptoKit) : une image identique n'est stockée qu'une fois. `meta.json` déclare le format 136 (Sketch 70.3, build 109185, compatibilité 99) et liste pages et artboards. Les JSON sont écrits par `JSONSerialization` (clés triées) ; tous les champs requis par le schéma sont remplis avec leurs valeurs par défaut. Les identifiants sont des UUID aléatoires : deux exports ne sont jamais identiques à l'octet.

```
document.json        liste des pages
meta.json            version du format, pages et artboards
user.json
pages/<UUID>.json    une page par flow
images/<sha1>.png    un PNG par image distincte
```

**ZIP** (`ZipWriter`, écrit à la main). Méthode « stored » (sans compression : les PNG le sont déjà), CRC32 via `zlib`, noms en UTF-8 (drapeau 0x0800), date fixe au 1er janvier 1980. En-têtes locaux, puis répertoire central, puis enregistrement de fin. ZIP32 : 4 Go et 65 535 fichiers au plus.

**JSON** (`JSONExporter`). Même encodeur que `session.json` : dates ISO 8601, indenté, clés triées, barres obliques non échappées.
- Session : le `SessionDocument` réencodé (`ocrText` vidé si l'option est décochée).
- Bibliothèque : tous les `session.json` trouvés sous la racine (`<App>/<session>/`), les illisibles ignorés. Regroupés par app (ordre alphabétique), sessions par date de début, catégorie = la première renseignée. Racine : `schemaVersion` (1), `exportedAt` (à la seconde), `apps`.

### Implémentation
- [ExportSheet.swift](../Screenbank/Features/Export/ExportSheet.swift) : `ExportScope` (flow, session, bibliothèque), `ExportSheet` (formats par portée, options, `prepare()`, `.fileExporter`), `ExportFile`.
- [LibraryModel.swift](../Screenbank/Features/Library/LibraryModel.swift) : `exportScope` et `beginExport()` (portée selon la barre latérale).
- [LibraryView.swift](../Screenbank/Features/Library/LibraryView.swift) : `.sheet(item: $library.exportScope)`.
- [LibrarySidebar.swift](../Screenbank/Features/Library/LibrarySidebar.swift) : « Exporter… » dans le clic droit des flows et sessions.
- [AppCommands.swift](../Screenbank/App/AppCommands.swift) : commande « Exporter… » (⌘E).
- ExportKit, fonctions statiques pures sur des types `Sendable` (pas d'actor, appelées depuis le `Task.detached`) :
  - [ExportSource.swift](../ScreenbankKit/Sources/ExportKit/ExportSource.swift) : `ExportSession`, `ExportFlow`, `ExportScreen`.
  - [ContactSheet.swift](../ScreenbankKit/Sources/ExportKit/ContactSheet.swift) : planche (options, géométrie `Layout`, garde-fou).
  - [PDFExporter.swift](../ScreenbankKit/Sources/ExportKit/PDFExporter.swift) : page de titre, page par écran, grille.
  - [SketchExporter.swift](../ScreenbankKit/Sources/ExportKit/SketchExporter.swift) : JSON Sketch et archive.
  - [ZipWriter.swift](../ScreenbankKit/Sources/ExportKit/ZipWriter.swift) : ZIP « stored ».
  - [JSONExporter.swift](../ScreenbankKit/Sources/ExportKit/JSONExporter.swift) : session et bibliothèque.
  - [Drawing.swift](../ScreenbankKit/Sources/ExportKit/Drawing.swift) : lecture d'image, PNG, texte Core Text, échelle 2 / 3.
- Seule dépendance : LibraryKit (`SessionDocument`, `SessionFolder.sessionURLs`). Aucun AppKit. Rien n'est écrit dans la bibliothèque.

### Tests
- [ExportTests.swift](../ScreenbankKit/Tests/ExportKitTests/ExportTests.swift), sur une session fabriquée (2 flows, 5 PNG de 120 × 260 px) :
  - `exportSource` : titres d'écran et d'export ;
  - `zip` : archive relue par `ditto -x -k`, nom accentué ;
  - `sketch` : pages, noms et ordre des artboards, taille 60 × 130 pt (échelle 2), images présentes, version du format ;
  - `pdf` : nombre de pages (`PDFDocument.pageCount`), taille d'une page « un écran par page » ;
  - `contactSheet` : dimensions sur une ligne et sur deux, garde-fou 32 000 px ;
  - `json` : aller-retour de la session, apps triées, OCR présent ou retiré.
- À la main : planche, PDF grille et page vérifiés à l'œil ; `.sketch` importé dans Figma par l'utilisateur.

### Limites connues et pistes
- Le JSON d'un flow contient toute la session : le filtre de flow n'est pas appliqué au JSON (le fichier s'appelle pourtant « App – Flow.json »).
- L'échelle réduite par le garde-fou de la planche n'est pas affichée : `render` la renvoie, `png` l'ignore.
- Le fichier est calculé entièrement en mémoire avant l'enregistrement (images décodées pour la planche et le PDF).
- Écran illisible : sauté sans message dans la planche et le PDF, erreur dans le Sketch.
- Le `.sketch` n'a été validé que par l'import Figma (Sketch n'est pas installé).
- Pistes notées : signets PDF, portée « sélection d'écrans ».
