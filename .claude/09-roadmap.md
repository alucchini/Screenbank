# 09 — Roadmap

**Fin de chaque phase :** l'app compile, `xcodebuild test` passe, `CONTEXT.md` et ce fichier sont à jour, résumé en quelques lignes, commit + tag `phase-N`, puis **feu vert** avant la phase suivante (certaines validations demandent l'iPhone en main).

État : ⬜ à faire · 🟨 en cours · ✅ fait

## Phase 0 — Fondations ✅
- `git init`, `.gitignore`.
- Projet Xcode : app macOS SwiftUI, cible macOS 26, Swift 6, isolation `MainActor` par défaut, signature Apple Development, bundle `com.example.Screenbank` (par défaut).
- Package local `ScreenbankKit` : 6 modules vides + cibles de tests, inclus dans le plan de tests du schéma `Screenbank`.
- Entitlements + `NSCameraUsageDescription`.
- `CLAUDE.md` d'une ligne (`@CONTEXT.md`) pour que chaque nouvelle session charge le contexte automatiquement.

**Validé quand :** l'app se lance (fenêtre vide) ; `xcodebuild test -scheme Screenbank -destination 'platform=macOS'` passe.

## Phase 1 — Capture : connexion + aperçu ✅
- Activation CMIO, `DeviceMonitor` (branchement / débranchement, plusieurs appareils, sélecteur).
- `CaptureService` (démarrer / pause / reprendre / arrêter), aperçu en direct, autorisation caméra.
- Cas d'erreur : aucun iPhone, écran noir, appareil occupé, débranchement.
- Vérifier les hypothèses de `02` (résolution, barre 9:41, sandbox, frames quand l'écran est figé).

**Validé quand :** iPhone branché → aperçu en moins de 3 s ; débranché → message ; rebranché → reprise ; résolution native confirmée ; hypothèses notées dans `CONTEXT.md`.

## Phase 2 — Détection + PNG ✅
- `DetectionEngine` + échantillonneur ; zones (barre de statut, clavier, dessinées) ; préréglages.
- Capture manuelle (⌘↩), annulation (⌘Z), nouveau flow (⇧⌘N).
- Écriture `<Racine>/<App>/<date>/<Flow>/NN.png` + `.originals/` ; dossier racine en bookmark.
- Mode Capture : compteur, miniatures en direct, indicateur d'état.
- Tests DetectionKit (liste de `03`).

**Validé quand :** tests verts ; parcours réel de 10 écrans distincts → 10 captures ± 1, aucune transition ; retour arrière → aucun doublon ; seuils calibrés et notés dans `03`.

## Phase 3 — Bibliothèque ✅
- Modèles SwiftData, `LibraryStore`, `session.json`, Réimporter.
- Version de l'app dans la feuille de démarrage (reportée de la phase 2 : il faut `session.json` pour la garder).
- Fenêtre Réglages (dossier racine, Réimporter, réglages avancés de détection).
- `NavigationSplitView` : barre latérale, grille, inspecteur (infos).
- Rangement : réordonner, supprimer (Corbeille), renommer, déplacer, découper.
- Tests LibraryKit (liste de `05`).

**Validé quand :** tests verts ; base supprimée + Réimporter → bibliothèque identique ; arborescence Finder conforme à `05`.

## Phase 4 — Traitement des images ✅
- Barre de statut : garder / recadrer (« remplacer » supprimé : iOS fournit déjà une barre 09:41 propre).
- Retraitement depuis l'original quand on le demande.
- Tests ProcessingKit.

**Validé quand :** tests verts ; les modes vérifiés sur de vraies captures.

## Phase 5 — OCR + floutage + tags ✅
- OCR fr/en à la capture ; `PIIDetector` + floutage (déplacé ici : il dépend de l'OCR).
- Tags manuels (inspecteur, multi-sélection).
- Suggestions Foundation Models, ✓ / ✗, « À valider » dans la barre latérale.
- Tests TaggingKit.

**Validé quand :** tests verts ; sur 20 écrans réels : OCR correct, données perso floutées, suggestions jugées utiles.

## Phase 6 — Recherche ✅
- `searchText`, `.searchable` + jetons, filtres combinables.

**Validé quand :** tests verts ; recherche en moins de 200 ms sur 5 000 écrans synthétiques.

## Phase 7 — Exports ✅
- Planche PNG, PDF (page / grille), Sketch (+ import Figma), JSON (session / bibliothèque).
- Tests ExportKit.

**Validé quand :** tests verts ; `.sketch` importé dans Figma sans erreur, pages et artboards nommés et ordonnés ; PDF et planche vérifiés à l'œil.

## Journal
| Date | Phase | Résumé |
|---|---|---|
| 2026-11-06 | — | Cahier des charges rédigé et validé. |
| 2026-11-06 | 0 | Projet Xcode (macOS 26, Swift 6, MainActor par défaut, sandbox + caméra, signé Apple Development), package `ScreenbankKit` (6 modules + 6 cibles de tests), plan de tests, `CLAUDE.md`. App lancée (fenêtre vide), 6 tests verts. |
| 2026-11-06 | 1 | CaptureKit (CMIO, appareils, flux sur actor, aperçu, écran noir / iPhone verrouillé, états de session), écran Capture + ⌘1/⌘2/⌘R/⌘. ; 14 tests verts. Vérifié sur iPhone réel : aperçu, 1206×2622 natif, sandbox OK, débranchement/rebranchement, iPhone verrouillé. iOS fournit déjà la barre 09:41 → mode « remplacer » supprimé. |
| 2026-11-06 | 2 | DetectionKit (stabilité, doublons pixels + empreinte Vision, zones, préréglages), PNG sans perte + originaux (lien physique), dossier racine en bookmark, pipeline à 5 img/s, feuille de démarrage, miniatures en direct, zones dessinées, ⌘↩ ⌘Z ⇧⌘N ⌥⌘K ⌥⌘M ; 33 tests verts. Test réel (Réglages iOS) : aucune transition, 5/5 retours reconnus comme doublons ; seuils d'empreinte recalibrés (0,25 → 0,01). Limite : une liste défilée d'une ligne compte comme un nouvel écran. |
| 2026-11-06 | 3 | LibraryKit : session.json (format exact), modèles SwiftData, SessionFolder (réordonner, déplacer, découper, renommer, Corbeille, renommer session/app), LibraryStore (seul point d'écriture, réimport avec bilan), DeviceCatalog. Capture branchée sur la bibliothèque (+ version, modèle d'iPhone). Interface : barre latérale en arborescence, grille (sélection ⌘/⇧, flèches, glisser-déposer, Coup d'œil, ↩, ⌫), inspecteur, Réglages, menu Bibliothèque. 45 tests verts ; réimport « base supprimée → identique » testé ; essais manuels validés (renommer, réordonner, découper, Coup d'œil, Corbeille). |
| 2026-11-06 | 4 | Barre de statut garder / recadrer (186 px mesurés sur 1206×2622), réglage pour les nouvelles captures, retraitement depuis l'original dans la bibliothèque (clic droit, menu, inspecteur), miniatures suivant le traitement, action d'accessibilité sur les miniatures. 51 tests verts ; recadrer / restaurer vérifiés sur une vraie capture. Non vérifié en direct : le recadrage au moment de la capture (même code, couvert par les tests). |
| 2026-11-06 | 5 (en cours) | TaggingKit (OCR fr/en sans barre de statut, données perso + Luhn, vocabulaire, indices, suggestions Foundation Models guidées), Redactor, LibraryKit (OCR, zones floutées, tags, suggestions, catégorie), analyse en tâche de fond, « À valider », inspecteur tags/suggestions/OCR, réglages. 63 tests verts. Sur vraies captures : OCR ~0,25 s, suggestions ~1,5 s et pertinentes après réglage des `@Guide` ; floutage vérifié à l'œil sur image d'exemple. Reste : essai dans l'app. |
| 2026-11-06 | 5 | Essai complet dans l'app : 11 écrans existants analysés en 23 s (suggestions cohérentes) ; accepter / rejeter / tout accepter / tag libre (bouton « Ajouter » ajouté) ; capture réelle Snatch (auto + manuelle + annulation) analysée et suggérée ; capture réelle de la page Compte Apple : e-mail flouté dans le fichier visible (contraste 53 → 2), original intact, reste de l'image identique. Corrigé : zones ignorées affichées sur toute la largeur avant la première image. |
| 2026-11-06 | 6 | Recherche : `searchText` à l'indexation, requête (mots en ET, libellés français → clés, jetons tag / app / catégorie / mode / période), suggestions de jetons, champ dans la barre d'outils + ⌘F. 5 000 écrans en < 50 ms (memmem). Essai dans l'app : « temps ecran » trouve « Temps d'écran », « navigation » trouve le tag « Barre de navigation ». **Bug de la phase 3 corrigé** : « Réimporter » échouait sur une base déjà remplie (suppression en bloc SwiftData) — test ajouté. `indexVersion` pour reconstruire l'index quand les modèles changent. 71 tests verts. Non vérifié dans l'interface : la liste des jetons proposés (couverte par les tests). |
| 2026-11-06 | 7 (en cours) | ExportKit : planche PNG (échelle, colonnes, fond, légendes, titre, garde-fou 32 000 px), PDF (page de titre, un écran par page ou grille A4), Sketch (ZIP maison + zlib, page par flow, artboard par écran), JSON (session, bibliothèque, OCR optionnel). Feuille d'export ⌘E + clic droit. 76 tests verts. Rendus réels vérifiés à l'œil (planche, PDF grille et page). Reste : import du .sketch dans Figma par l'utilisateur. |
| 2026-11-06 | 7 | Import du `.sketch` dans Figma validé par l'utilisateur. **V1 terminée.** |
