# Barre de statut

> **Statut :** Implémentée · **Depuis :** phase 4 (2026-11-06) · **Modules :** `ProcessingKit`, `LibraryKit`, `Screenbank/Pipeline`, `Screenbank/Features/Library`, `Screenbank/Features/Inspector`, `Screenbank/Features/Settings`

## Spécification

### À quoi ça sert
Pendant la capture, iOS affiche déjà une barre de statut propre (09:41, réseau et batterie pleins). Je peux la garder telle quelle ou la recadrer, pour les nouvelles captures ou après coup sur des écrans existants. L'original est toujours conservé : je peux revenir en arrière à tout moment.

### Comportement attendu
- Garder (défaut) : le fichier visible est l'image capturée.
- Recadrer : le fichier visible perd les N pixels du haut ; N dépend de la résolution.
- Paysage : jamais recadré.
- À la capture : le réglage s'applique aux nouvelles captures.
- Après coup, sur un ou plusieurs écrans : Recadrer ou Garder refait le fichier visible depuis l'original. Garder rétablit l'image d'origine.
- La résolution affichée (inspecteur, JSON) est celle du fichier visible ; les miniatures suivent le retraitement.
- Session en cours de capture : retraitement refusé (voir [Rangement](rangement.md)).

### Critères d'acceptation
- [x] Hauteur de barre lue dans la table, sinon 7,5 % de la hauteur.
- [x] Recadrer : hauteur = H − N, largeur inchangée, plus aucun pixel de la barre.
- [x] Garder et paysage : image inchangée (même objet).
- [x] Retraiter : fichier visible remplacé, original intact ; Garder restaure.
- [x] À la capture en mode Recadrer : fichier visible distinct de l'original (test ; pas encore essayé en direct).
- [x] Sur une vraie capture 1206×2622 : recadrée en 1206×2436, original intact ; restaurée → lien physique rétabli.

### Hors périmètre
- Remplacer la barre (heure, icônes) : supprimé, iOS le fait déjà.
- Recadrer en paysage.
- Masquer la barre pour la détection : c'est le réglage « Ignorer la barre de statut » (Réglages > Détection), sans rapport avec ce traitement.

## Réalisation

### Utilisation
- Nouvelles captures : Réglages (⌘,) > Traitement > « Barre de statut des nouvelles captures » : Garder (défaut) ou Recadrer. Mémorisé dans UserDefaults (`statusBarMode`) et lu au démarrage de la session : un changement pendant une session vaut pour la suivante.
- Écrans existants :
  - clic droit sur une miniature > Barre de statut ▸ « Recadrer » / « Garder (restaurer l'original) » ;
  - menu Bibliothèque > « Recadrer la barre de statut » / « Restaurer la barre de statut » (actifs avec une sélection) ;
  - inspecteur d'un écran : sélecteur « Barre de statut » Gardée / Recadrée.

### Comment ça marche
**Hauteur** (`StatusBar.height`, portrait, en pixels) :

| Résolution | Hauteur |
|---|---|
| 750×1334 | 40 |
| 1242×2208 | 60 |
| 828×1792 | 96 |
| 1125×2436, 1242×2688 | 132 |
| 1080×2340 | 150 |
| 1170×2532, 1284×2778 | 141 |
| 1179×2556, 1290×2796 | 162 |
| 1206×2622, 1320×2868 | 186 |
| autre | 7,5 % de la hauteur, arrondi |

Seule 1206×2622 est mesurée (icônes lignes 78–117, contenu dès ~222) ; les autres valeurs viennent des points × échelle. `StatusBar.apply` renvoie la même image pour `keep` ou si l'image n'est pas en portrait (hauteur ≤ largeur), sinon un recadrage qui retire le haut.

**Fichier visible et original**
- `.originals/<Flow>/NN.png` : capture brute, jamais modifiée.
- `<Flow>/NN.png` : lien physique vers l'original s'il n'y a rien à traiter (aucun espace disque en plus), sinon PNG distinct.
- `PNGWriter` écrit de façon atomique (fichier temporaire puis remplacement) : écrire le visible remplace le lien au lieu d'écrire dans l'original. **Ne jamais écrire le fichier visible sur place** : tant que c'est un lien, on écrirait dans l'original.
- `statusBar`, `width` et `height` du JSON décrivent le fichier visible.

**À la capture** (`CapturePipeline.save`, sur l'actor `CapturePipeline`) : `StatusBar.apply` sur l'image pleine résolution. Si l'image a changé, `addScreen` écrit l'original puis le PNG recadré (`writeVisible`), avec `statusBar: "crop"` et la taille recadrée ; sinon un lien physique et `"keep"`. Le tout dans un `store.edit` : fichiers → JSON → index.

**Après coup** (`LibraryModel.setStatusBar`) : pour chaque session concernée, `store.edit` appelle `SessionFolder.reprocess(ids, statusBar:, render: ScreenRenderer.render)`, sur l'actor `LibraryStore`. Pour chaque écran :
1. `statusBar` est changé dans le document ;
2. `ScreenRenderer.render` relit l'original, applique les zones floutées puis la barre de statut, écrit le PNG visible et renvoie sa taille ;
3. s'il n'y a rien à traiter (`keep` sans zone floutée, ou paysage sans zone), il renvoie `nil` : le visible est supprimé puis recréé en lien vers l'original, taille lue dans l'en-tête de l'original ;
4. `width` et `height` sont mis à jour ; ensuite `session.json` est réécrit, puis l'index.

Le même `reprocess` sert au floutage (analyse en tâche de fond, retrait d'une zone dans l'inspecteur) : le visible est toujours refait depuis l'original, zones floutées puis barre de statut, et le choix de barre de statut est conservé.

**Miniatures** : `ThumbnailCache` utilise la clé `<id de l'écran>|<renderKey>`, où `renderKey` réunit la barre de statut et les zones floutées. Changer la barre ou une zone change la clé : la grille relit le fichier visible. Un renommage ne change pas la clé, donc pas de nouveau décodage.

### Implémentation
- [StatusBar.swift](../ScreenbankKit/Sources/ProcessingKit/StatusBar.swift) : `StatusBarMode` (`keep`, `crop`), `height`, `apply`.
- [PNGWriter.swift](../ScreenbankKit/Sources/ProcessingKit/PNGWriter.swift) (PNG sans perte, atomique), [ImageFile.swift](../ScreenbankKit/Sources/ProcessingKit/ImageFile.swift) (lecture), [Thumbnail.swift](../ScreenbankKit/Sources/ProcessingKit/Thumbnail.swift) (miniatures du mode Capture).
- [ScreenRenderer.swift](../Screenbank/Pipeline/ScreenRenderer.swift) : rendu du fichier visible depuis l'original (`nonisolated`, appelé depuis `LibraryStore`).
- [SessionFolder.swift](../ScreenbankKit/Sources/LibraryKit/SessionFolder.swift) : `addScreen(…, statusBar:, writeVisible:)` et `reprocess`.
- [CapturePipeline.swift](../Screenbank/Pipeline/CapturePipeline.swift) : traitement à la capture.
- [LibraryModel.swift](../Screenbank/Features/Library/LibraryModel.swift) : `setStatusBar(_:for:)`. Points d'entrée : [ScreenGrid.swift](../Screenbank/Features/Library/ScreenGrid.swift), [AppCommands.swift](../Screenbank/App/AppCommands.swift), [LibraryInspector.swift](../Screenbank/Features/Inspector/LibraryInspector.swift).
- Réglage : [SettingsView.swift](../Screenbank/Features/Settings/SettingsView.swift), valeur portée par [CaptureModel.swift](../Screenbank/Features/Capture/CaptureModel.swift).

### Tests
- [StatusBarTests.swift](../ScreenbankKit/Tests/ProcessingKitTests/StatusBarTests.swift) : hauteurs (table et repli 7,5 %), recadrage exact (image rouge / bleu : plus de rouge), garder et paysage renvoient le même objet, PNG relu à la bonne taille.
- [PNGWriterTests.swift](../ScreenbankKit/Tests/ProcessingKitTests/PNGWriterTests.swift) : PNG sans perte, miniature aux bonnes proportions.
- [SessionFolderTests.swift](../ScreenbankKit/Tests/LibraryKitTests/SessionFolderTests.swift) : `reprocessFromOriginal` (visible remplacé, original intact, autres écrans intacts, Garder restaure), `addProcessedScreen` (visible distinct à la capture).
- À la main (2026-11-06) : recadrer puis restaurer sur une vraie capture. Pas encore essayé en direct : le recadrage au moment de la capture.

### Limites connues et pistes
- Hauteurs non mesurées, sauf 1206×2622. L'iPhone Air (1260×2736, connu de `DeviceCatalog`) n'est pas dans la table : repli à 7,5 % (205 px).
- Les miniatures du mode Capture sont faites depuis l'original : la barre y reste visible même en mode Recadrer.
- Paysage : à la capture, le JSON note `keep` ; un « Recadrer » après coup note `crop` sans rien recadrer.
