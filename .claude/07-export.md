# 07 — Exports (ExportKit)

Tous les exports partent d'un `SessionDocument` (+ URL du dossier de session) → `ExportSession` (flows, écrans titrés « 01 Nom »). Portées : **flow** (planche, PDF, Sketch, JSON), **session** (PDF, Sketch, JSON), **bibliothèque** (JSON). La sélection d'écrans n'est pas une portée en V1. Feuille d'export : ⌘E (menu Bibliothèque, selon la barre latérale) ou clic droit > Exporter… sur un flow ou une session. Le fichier est calculé hors du main thread, puis enregistré par `.fileExporter` (panneau système).

Mise en œuvre (phase 7) : Core Graphics + Core Text (pas d'AppKit) pour la planche et le PDF ; ZIP écrit à la main, CRC32 via `zlib` ; SHA-1 via CryptoKit pour les noms d'images Sketch.

## 1. Planche d'un flow (PNG)
- Écrans côte à côte, même hauteur, dans l'ordre.
- Options : échelle (100 / 50 / 25 %, défaut 50 %), colonnes max (défaut : une ligne, retour à la ligne au-delà de 10 écrans), espacement 80 px, marge 120 px, fond (blanc / noir / transparent), légendes (aucune / numéro / numéro + nom), titre du flow en en-tête.
- Rendu Core Graphics, écriture ImageIO. Garde-fou : plus de 32 000 px de côté → échelle réduite par essais successifs (seules les images rétrécissent, pas les marges) ; l'échelle utilisée est renvoyée.
- Nom proposé : `Spotify – Onboarding.png`.

## 2. PDF
- Portée : un flow, ou une session (un chapitre par flow).
- Mise en page : **un écran par page** (page à la taille de l'écran en points, marge, légende dessous) ou **grille** (A4 paysage, 4 colonnes par défaut, légendes).
- Page de titre : app, version, date, appareil.
- Rendu : contexte PDF Core Graphics (`CGContext(consumer:mediaBox:)`). Grille : une nouvelle page par flow, titre du flow en haut. Pas de signets en V1.

## 3. Sketch (`.sketch`)
Format ouvert : archive ZIP de JSON + images. Référence : schéma `@sketch-hq/sketch-file-format` (github.com/sketch-hq/sketch-file-format).

### Contenu
```
document.json
meta.json
user.json
pages/<pageUUID>.json      une page par flow
images/<sha1>.png          un fichier par écran (PNG d'origine, non recompressé)
```

### Correspondance
| Screenbank | Sketch |
|---|---|
| Flow | `page` nommée comme le flow, dans l'ordre |
| Écran | `artboard` nommé `01 Nom` ; taille en points = pixels ÷ échelle (3 en général, 2 pour SE / XR) ; artboards en ligne, 100 pt d'écart |
| Image | calque `bitmap` qui remplit l'artboard, `image._ref = "images/<sha1>.png"` |

### Squelette (champs clés ; tous les champs requis par le schéma sont remplis avec leurs valeurs par défaut)
```jsonc
// document.json
{ "_class": "document", "do_objectID": "…", "colorSpace": 0, "currentPageIndex": 0,
  "assets": { "_class": "assetCollection", "…": "…" },
  "foreignLayerStyles": [], "foreignSymbols": [], "foreignTextStyles": [],
  "layerStyles": { "_class": "sharedStyleContainer", "objects": [] },
  "layerTextStyles": { "_class": "sharedTextStyleContainer", "objects": [] },
  "pages": [ { "_class": "MSJSONFileReference", "_ref_class": "MSImmutablePage", "_ref": "pages/<pageUUID>" } ] }

// pages/<pageUUID>.json
{ "_class": "page", "do_objectID": "<pageUUID>", "name": "Onboarding",
  "layers": [
    { "_class": "artboard", "do_objectID": "…", "name": "01 Bienvenue",
      "frame": { "_class": "rect", "x": 0, "y": 0, "width": 402, "height": 874, "constrainProportions": false },
      "layers": [
        { "_class": "bitmap", "do_objectID": "…", "name": "01 Bienvenue",
          "frame": { "_class": "rect", "x": 0, "y": 0, "width": 402, "height": 874, "constrainProportions": true },
          "image": { "_class": "MSJSONFileReference", "_ref_class": "MSImageData", "_ref": "images/<sha1>.png" } } ] } ] }

// meta.json
{ "app": "com.bohemiancoding.sketch3", "compatibilityVersion": 99, "version": "<version du schéma visé>",
  "pagesAndArtboards": { "<pageUUID>": { "name": "Onboarding", "artboards": { "<abUUID>": { "name": "01 Bienvenue" } } } } }

// user.json
{}
```
- ZIP : `ZipWriter` maison, méthode « stored » (sans compression), CRC32 calculé en Swift. ~100 lignes, testé.
- Version du format : 136 (Sketch 70.3). Artboards à l'échelle 2 (largeur ≤ 828 px) ou 3, en ligne avec 100 pt d'écart ; images identiques dédoublonnées par SHA-1.
- Validation : import dans Figma par l'utilisateur (Sketch n'étant pas installé).

### Figma
Pas de format dédié : **Figma importe les fichiers `.sketch`**. Le `.sketch` sert donc d'export Figma.

## 4. JSON
- Session : copie de `session.json`.
- Bibliothèque entière :
```json
{ "schemaVersion": 1, "exportedAt": "2026-11-06T09:30:00Z",
  "apps": [ { "name": "Spotify", "category": "music", "sessions": [ "…SessionDocument…" ] } ] }
```
- Option : inclure ou non `ocrText` (volumineux).

## Tests
- `ZipWriter` : archive relue par `ditto -x -k` (test d'intégration), CRC corrects.
- Sketch : JSON décodable, une page par flow, un artboard par écran, ordre et noms, chaque `_ref` présent dans l'archive.
- PDF : nombre de pages attendu (relu avec `PDFDocument.pageCount`).
- Planche : dimensions attendues selon échelle, colonnes, marges.
- JSON : aller-retour identique.
