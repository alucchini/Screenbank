# Analyse du texte et floutage

> **Statut :** Implémentée · **Depuis :** 2026-11-06 (phase 5) · **Modules :** `TaggingKit`, `ProcessingKit`, `LibraryKit`, `Screenbank/Pipeline`, `Screenbank/Features/Inspector`, `Screenbank/Features/Settings`

## Spécification

### À quoi ça sert
Après chaque capture, l'app lit le texte de l'écran (OCR français et anglais) pour le rendre cherchable et pour proposer des tags.
Si je l'active, elle repère aussi les données personnelles (e-mail, téléphone, carte bancaire) et les floute dans le fichier visible.
L'original n'est jamais modifié : un floutage se retire, et un écran peut être réanalysé.

### Comportement attendu
- Je capture un écran : il arrive tout de suite dans la bibliothèque, puis il est analysé en tâche de fond quelques secondes plus tard.
- Le texte reconnu est rangé de haut en bas, sans la barre de statut (pas de « 09:41 » partout).
- Floutage activé : chaque e-mail, téléphone ou numéro de carte (valide au contrôle de Luhn) lu à l'écran est flouté puis pixellisé dans le fichier visible. Le reste de l'image ne change pas.
- Un numéro de commande à 16 chiffres qui échoue au contrôle de Luhn n'est pas flouté.
- Je retire une zone floutée dans l'inspecteur : le fichier visible est refait depuis l'original, sans cette zone, et la miniature de la grille suit.
- Je lance « Analyser » sur des écrans existants (ou « Réanalyser » sur un écran) : texte et zones sont recalculés avec les réglages du moment.
- Pendant l'analyse, le bas de la barre latérale affiche « Analyse : n écrans en attente ».
- Un écran supprimé entre-temps fait échouer son analyse (erreur notée dans le journal) ; un original illisible est ignoré. Dans les deux cas, la file continue.

### Critères d'acceptation
- [x] OCR fr + en : un texte connu est relu ligne par ligne, dans l'ordre (test).
- [x] Seule la sous-chaîne sensible est encadrée (l'adresse, pas « Écris à ») (test).
- [x] E-mails, téléphones FR et internationaux, cartes valides détectés ; carte au Luhn faux ignorée ; une carte n'est pas prise pour un téléphone (tests).
- [x] Zone floutée illisible (contraste effondré), reste de l'image identique au pixel près, même taille (test).
- [x] OCR, zones et suggestions conservés dans `session.json` et dans l'index (test).
- [x] Capture réelle : e-mail flouté dans le fichier visible (contraste 53 → 2), original intact, reste identique (essai du 2026-11-06).
- [x] Écrans existants analysés depuis la bibliothèque (11 écrans en 23 s, essai du 2026-11-06).

### Hors périmètre
- Pas de floutage des visages, noms, adresses postales ni IBAN : seulement e-mail, téléphone, carte.
- Pas de stockage des boîtes de texte : seules les zones floutées gardent leur position.
- Pas d'OCR de la barre de statut en portrait.

## Réalisation

### Utilisation
- **Automatique** : chaque capture (auto ou manuelle) est mise en file d'analyse.
- **À la demande** :
  - menu Bibliothèque > « Analyser (texte, floutage, tags) » : la sélection, sinon tout ce qu'affiche la barre latérale (app, session, flow, « À valider »…) ;
  - clic droit sur des miniatures > « Analyser (texte, floutage, tags) » ;
  - inspecteur, section « Texte reconnu » : « Analyser (texte, floutage, tags) » si l'écran n'a pas de texte, sinon le texte (sélectionnable) et « Réanalyser » ; plusieurs écrans choisis : « Analyser (texte, floutage, tags) ».
- **Retirer une zone** : inspecteur > « Zones floutées » > « Retirer » (une ligne par zone, avec son type).
- **Réglages > Traitement** (`@AppStorage`) :
  - « Flouter les données personnelles » (`redactPII`, désactivé par défaut) ;
  - cases E-mail, Téléphone, Carte bancaire (`redactKinds`, défaut `email,phone,card`).
- Aucun raccourci clavier dédié.

### Comment ça marche
1. **File** : `ScreenEnricher` reçoit des tâches (URL de session + identifiant d'écran) et les traite une à la fois, dans l'ordre.
2. **Réglages** : relus dans `UserDefaults` au début de chaque écran. Un changement s'applique donc à l'écran suivant.
3. **Lecture** : l'original pleine résolution (`.originals/…`) est lu, jamais le fichier visible.
4. **Barre de statut** : en portrait, la part du haut à ignorer vaut `StatusBar.height / hauteur` (186 px sur 1206×2622). Une ligne dont le centre est dans cette bande est écartée. En paysage, rien n'est écarté.
5. **OCR** : `RecognizeTextRequest`, niveau `.accurate`, langues `fr-FR` + `en-US`, correction linguistique activée. On garde le meilleur candidat de chaque ligne et sa boîte normalisée (origine en haut à gauche). Tri de haut en bas, puis de gauche à droite.
6. **Données perso** (seulement si le floutage est activé, et pour les types cochés), ligne par ligne :
   - carte : suite de 13 à 19 chiffres séparés au plus par une espace ou un tiret, puis contrôle de Luhn ;
   - e-mail : regex `[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}` (ex. `exemple@domaine.fr`) ;
   - téléphone : `NSDataDetector` `.phoneNumber`, ignoré s'il chevauche une carte ou un e-mail déjà trouvé.
7. **Zones** : la boîte de la sous-chaîne (`boundingBox(for: range)`) est convertie en pixels de l'original, arrondie vers l'extérieur, puis stockée comme `Redaction` (type, x, y, largeur, hauteur).
8. **Écriture** : le texte (lignes jointes par `\n`) et les zones sont écrits dans `session.json` puis dans l'index. Si les zones ont changé, le fichier visible est refait.
9. **Rendu** (`ScreenRenderer`), toujours depuis l'original :
   - floutage des zones, puis barre de statut (garder / recadrer) ;
   - les zones sont en coordonnées de l'original, donc valides même si la barre est recadrée ensuite ;
   - rien à faire (barre gardée, aucune zone) : le fichier visible redevient un lien physique vers l'original.
   - la grille relit le fichier : la clé de sa miniature (`Screen.renderKey`) réunit la barre et chaque zone (type et coordonnées).
10. **Floutage** (`Redactor`) : chaque zone est élargie selon la hauteur du texte (30 % de cette hauteur à gauche et à droite, 20 % en haut et en bas). On applique un flou gaussien fort, puis une pixellisation. Taille de bloc et sigma : `max(12, hauteur de la zone / 2)`. Le reste de l'image est recopié tel quel.
11. **Suite** : les suggestions de tags sont calculées avec les lignes OCR (voir [tags.md](tags.md)).

Mesuré sur vraies captures 1206×2622 : OCR ~0,25 s par écran.

Réanalyser avec le floutage désactivé donne une liste de zones vide : les zones existantes sont retirées et le fichier visible est refait.

### Implémentation
- [ScreenEnricher.swift](../Screenbank/Pipeline/ScreenEnricher.swift) : `actor` de la file.
  - `enqueue(_:)` ajoute des tâches et démarre un `Task` de vidange s'il n'y en a pas.
  - `pendingCounts` (`AsyncStream<Int>`, garde la dernière valeur) publie la taille de la file. L'écran en cours n'y compte plus.
  - Lecture via `LibraryStore.read`, OCR sur l'actor de l'enrichisseur, écriture via `LibraryStore.edit` (`annotate` puis `reprocess` si besoin).
- [CapturePipeline.swift](../Screenbank/Pipeline/CapturePipeline.swift) : après l'écriture d'une capture, `enricher.enqueue(...)`.
- [LibraryModel.swift](../Screenbank/Features/Library/LibraryModel.swift) (`@MainActor`) :
  - `analyze(_:)` et `commandTargets` (sélection, sinon élément affiché) ;
  - `removeRedaction(at:from:)` : `setRedactions` puis `reprocess` ;
  - `watchAnalysis()` recopie `pendingCounts` dans `analysisPending`. Lancé par `.task` dans [RootView.swift](../Screenbank/App/RootView.swift).
- [TextRecognizer.swift](../ScreenbankKit/Sources/TaggingKit/TextRecognizer.swift) : OCR + zones (`OCRResult`, `TextLine`, `PIIRegion`).
- [PIIDetector.swift](../ScreenbankKit/Sources/TaggingKit/PIIDetector.swift) : `PIIKind` (avec libellés français), détection et Luhn.
- [Redactor.swift](../ScreenbankKit/Sources/ProcessingKit/Redactor.swift) : flou puis pixellisation (Core Image), marges.
- [ScreenRenderer.swift](../Screenbank/Pipeline/ScreenRenderer.swift) : fichier visible = floutage puis barre de statut ([StatusBar.swift](../ScreenbankKit/Sources/ProcessingKit/StatusBar.swift)). Appelé dans la closure de `reprocess`, donc sur l'actor `LibraryStore`.
- [SessionFolder.swift](../ScreenbankKit/Sources/LibraryKit/SessionFolder.swift) : `annotate`, `setRedactions`, `reprocess`.
- UI : [LibrarySidebar.swift](../Screenbank/Features/Library/LibrarySidebar.swift) (« Analyse : n écrans en attente »), [LibraryInspector.swift](../Screenbank/Features/Inspector/LibraryInspector.swift), [ScreenGrid.swift](../Screenbank/Features/Library/ScreenGrid.swift) (clic droit), [AppCommands.swift](../Screenbank/App/AppCommands.swift) (menu Bibliothèque), [SettingsView.swift](../Screenbank/Features/Settings/SettingsView.swift) (`ProcessingSettings`).
- **Concurrence** : rien ne tourne sur le main thread hormis l'UI. L'enrichisseur est un `actor` séparé : l'analyse ne bloque ni la capture ni le rangement. Toutes les écritures passent par l'actor `LibraryStore` (fichiers, `session.json`, puis index SwiftData). L'UI suit par `@Query`.
- **Persistance** :
  - `session.json` ([SessionDocument.swift](../ScreenbankKit/Sources/LibraryKit/SessionDocument.swift)) : `ocrText` et `redactions` (`kind`, `x`, `y`, `width`, `height`, en pixels de l'original) ;
  - index ([LibraryModels.swift](../ScreenbankKit/Sources/LibraryKit/LibraryModels.swift)) : `Screen.ocrText`, `Screen.redactionKinds`, et le texte dans `searchText` ([SearchIndex.swift](../ScreenbankKit/Sources/LibraryKit/SearchIndex.swift)).
  - Réimporter ne relance pas l'OCR : le texte vient du JSON.

### Tests
- [TaggingTests.swift](../ScreenbankKit/Tests/TaggingKitTests/TaggingTests.swift) : e-mails, téléphones (FR, +33, +1), cartes (Luhn valide / faux, carte non prise pour un téléphone), filtre par type, OCR fr + en sur image dessinée (ordre des lignes, rectangle limité à l'adresse).
- [RedactorTests.swift](../ScreenbankKit/Tests/ProcessingKitTests/RedactorTests.swift) : damier contrasté → contraste < 40 dans la zone, pixels identiques ailleurs, taille conservée ; sans zone, même objet image.
- [TagsTests.swift](../ScreenbankKit/Tests/LibraryKitTests/TagsTests.swift) (`annotations`) : OCR et zones gardés dans le JSON et l'index. (`renderKey`) : la clé des miniatures change avec chaque zone (même de même type) et la barre de statut.
- Non couvert par les tests : `ScreenEnricher` et `ScreenRenderer` (côté app). Vérifiés à la main le 2026-11-06 : analyse d'écrans existants, capture réelle analysée, e-mail flouté sur une vraie capture.

### Limites connues et pistes
- Le fichier visible reste non flouté quelques secondes après la capture (le temps que l'analyse passe).
- L'analyse lit l'écran, fait l'OCR, puis écrit : une zone retirée à la main pendant ce temps peut être réécrite.
- Le compteur « en attente » passe à 0 pendant l'analyse du dernier écran.
- Le `Task` de vidange n'a pas de priorité explicite (le cahier des charges prévoyait `.utility`).
- Spécification d'origine : [04-processing.md](../.claude/04-processing.md), [06-tagging-search.md](../.claude/06-tagging-search.md).
