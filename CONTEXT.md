# Screenbank — contexte du projet

> Point d'entrée pour toute nouvelle session : lire ce fichier, puis `documentation/` (une fiche par feature, fidèle au code). Le cahier des charges d'origine est dans `.claude/` (00 → 10).

## État actuel
- **Phase 0 (fondations) ✅** : projet Xcode + package `ScreenbankKit`, plan de tests.
- **Phase 1 (capture) ✅ terminée le 2026-11-06 :** iPhone détecté, aperçu en direct, sélecteur, états de session (⌘R / ⌘.), pause auto au débranchement, alertes iPhone verrouillé / écran noir. Vérifiée sur un vrai iPhone.
- **Phase 2 (détection + PNG) ✅ terminée le 2026-11-06 :** détection à 5 img/s, doublons sur toute la session, zones ignorées, PNG natifs dans `<Racine>/<App>/<date>/<Flow>/NN.png` + `.originals/`. Testée sur un vrai iPhone, seuils calibrés (voir `.claude/03-detection.md`).
- **Phase 3 (bibliothèque) ✅ terminée le 2026-11-06 :** `session.json` + index SwiftData reconstructible, navigation Apps > Sessions > Flows, grille, inspecteur, rangement (réordonner, déplacer, découper, renommer, Corbeille), Réglages. Validée par tests et essais manuels.
- **Phase 4 (traitement) ✅ terminée le 2026-11-06 :** barre de statut garder / recadrer, à la capture ou après coup depuis l'original (jamais modifié).
- **Phase 5 (OCR, floutage, tags) ✅ terminée le 2026-11-06 :** analyse en tâche de fond après chaque capture, « À valider », tags manuels, floutage des données perso. Essayée de bout en bout dans l'app avec l'iPhone.
- **Phase 6 (recherche) ✅ terminée le 2026-11-06 :** champ de recherche (⌘F), mots + jetons de filtre, libellés français compris.
- **Phase 7 (exports) ✅ terminée le 2026-11-06 :** planche PNG, PDF, Sketch (import Figma validé), JSON.
- **V1 complète** (phases 0 à 7). Version **1.0.0** : tag `v1.0.0`, `.dmg` publié par le workflow `Release`, envoi Mac App Store par le workflow `App Store`. Pistes notées en cours de route : listes défilées d'une ligne comptées comme nouvel écran (`03`), signets PDF et portée « sélection d'écrans » à l'export (`07`), originaux orphelins non signalés au réimport (`05`).
- Bon à savoir : si l'app est tuée pendant qu'elle diffuse l'écran de l'iPhone, macOS met ~60–75 s à republier l'iPhone comme caméra (débrancher/rebrancher va plus vite).
- Diagnostic : `/usr/bin/log show --last 10m --predicate 'subsystem == "Screenbank"'` (chaque capture / doublon avec ses distances).

## Résumé
App macOS personnelle qui construit une bibliothèque de captures d'écrans d'apps iOS, façon Mobbin.
L'iPhone est branché en câble ; l'app reçoit le flux vidéo de son écran, détecte chaque nouvel écran stable, l'enregistre en PNG natif, puis permet de le ranger (App > Session > Flow > Écran), de le tagger, de le chercher et de l'exporter (planche PNG, PDF, Sketch, JSON).

Usage perso, sur un seul Mac. Pas d'App Store.

## Objectifs
1. Capturer sans effort : je navigue sur l'iPhone, les écrans arrivent seuls dans la bibliothèque.
2. Zéro écran de transition, zéro doublon sur la session.
3. Bibliothèque lisible dans le Finder et reconstructible depuis les fichiers.
4. Retrouver un écran en quelques secondes (OCR + tags + filtres).
5. Exporter vers les outils de design.

## Contraintes
- macOS 26 minimum. Swift 6, concurrence stricte. SwiftUI ; AppKit seulement isolé dans un wrapper.
- Aucune dépendance tierce : frameworks Apple uniquement.
- DerivedData par défaut. Jamais de `-derivedDataPath` ni de dossier de build personnalisé.
- Un seul dossier projet, jamais dupliqué. Git = historique.
- Nouvelle feature : sa fiche dans `documentation/` d'abord, validée avant le code (skill `/create-feature`). Rien sur `main` sans pull request (imposée par la règle GitHub « Protect main » : pull request obligatoire, ni force-push ni suppression, aucune exception).
- Toujours répondre en français, simple, clair, concis.

## Architecture (détail : `.claude/01-architecture.md`)
```
Screenbank.xcodeproj
Screenbank/                 app SwiftUI (MVVM léger, @Observable, une feature par dossier)
ScreenbankKit/              Swift Package local
  CaptureKit                iPhone → frames
  DetectionKit              frames → « nouvel écran stable »
  ProcessingKit             barre de statut, floutage, PNG
  LibraryKit                SwiftData + fichiers + session.json
  TaggingKit                OCR, données perso, tags, suggestions IA, recherche
  ExportKit                 planche, PDF, Sketch, JSON
```
Pipeline : `CaptureKit → DetectionKit → TaggingKit (OCR) → ProcessingKit → LibraryKit`, chaque étape dans un `actor`. Le main thread ne fait que l'UI.
Les modules ne dépendent pas les uns des autres (sauf ExportKit → LibraryKit pour le format JSON). L'app orchestre.

## Choix techniques et raisons
| Choix | Raison |
|---|---|
| CoreMediaIO `kCMIOHardwarePropertyAllowScreenCaptureDevices` + AVFoundation | Méthode utilisée par QuickTime pour exposer l'écran de l'iPhone comme une caméra. |
| Échantillonnage par minuterie (5 fps) sur la dernière frame reçue | Le flux iPhone peut cesser d'envoyer des frames quand l'écran est figé ; la stabilité doit quand même progresser. |
| Stabilité = diff de pixels basse résolution ; doublon = diff de pixels **ou** empreinte Vision proche | Diff de pixels : rapide et précis pour « ça bouge ». Empreinte : reconnaît un écran revu même si quelques pixels changent. Vision ne tourne qu'au moment stable. Mesuré : doublons ≤ 0,002, écrans différents ≥ 0,11 → seuil 0,01. |
| Temps passé au moteur en paramètre (horloge du pipeline à chaque échantillon), jamais lu dedans | Moteur de détection pur, testable avec des images. L'horodatage des frames n'avance pas quand l'iPhone n'envoie plus d'images (écran figé). |
| vImage/vDSP, pas de Metal au départ | Suffisant à 5 fps en 128 px. Metal seulement si une mesure le justifie. |
| Le dossier fait foi (PNG + `session.json`) ; SwiftData = index | Lisible dans le Finder, reconstructible par « Réimporter ». |
| Originaux conservés dans `.originals/` | Floutage et barre de statut restent annulables. |
| API Swift de Vision (`RecognizeTextRequest`, `GenerateImageFeaturePrintRequest`) | Même moteur que les `VN…`, mais `async`/`Sendable` → propre en Swift 6 strict. |
| Foundation Models en génération guidée (`@Generable`, enums de tags) | Le modèle ne peut répondre qu'avec des tags autorisés. Local et gratuit. |
| Champ `searchText` dénormalisé | Recherche = un `contains` par mot. Suffisant jusqu'à ~100 k écrans. |
| ZIP « stored » écrit à la main (~100 lignes) pour le `.sketch` | Pas de lib zip tierce ; les PNG sont déjà compressés. |
| Figma = import du `.sketch` | Le format `.fig` est fermé ; Figma importe les `.sketch`. |
| Raccourcis = menus SwiftUI | Personnalisables nativement (Réglages Système > Clavier > Raccourcis d'apps). |
| Protocoles seulement où un test a besoin d'un double | `FrameSource`, `TagSuggester`. Pas d'abstraction gratuite. |
| Suppression = Corbeille | Rien n'est jamais perdu définitivement par l'app. |

## Environnement
- Dev : macOS 27.0.1, Xcode 27.2, Swift 6.4.2. Cible de déploiement : macOS 26.0.
- Signature : `Config/Signing.xcconfig` (par défaut signature locale, bundle `com.example.Screenbank`). Équipe et préfixe de bundle perso dans `Config/Local.xcconfig` (non versionné, modèle : `Local.xcconfig.example`) → l'autorisation caméra survit aux rebuilds.
- Figma installé (sert à valider l'export Sketch). Sketch non installé.

## Commandes
```bash
xcodebuild test -scheme Screenbank -destination 'platform=macOS,arch=arm64'
```
Les tests du package passent par le plan de tests `Screenbank.xctestplan` du schéma `Screenbank`.

## Notes de mise en place (non évidentes)
- Le package est référencé dans le projet comme **dossier** (comme un glisser-déposer), pas comme `XCLocalSwiftPackageReference` : avec cette dernière, `xcodebuild` ne trouvait pas les cibles de tests du package (« no test bundles available »).
- Pas de fichier `Info.plist` : clés générées par les réglages de build (`INFOPLIST_KEY_…`), dont `NSCameraUsageDescription`.
- Warnings traités comme des erreurs (app : `SWIFT_TREAT_WARNINGS_AS_ERRORS`, package : `.treatAllWarnings(as: .error)`).
- `CLAUDE.md` importe ce fichier : chaque session le charge automatiquement.
- Icône : `Screenbank/Resources/AppIcon.icon` (format Icon Composer, calques SVG ; modes sombre / teinté / transparent générés par macOS). Aperçu sans Xcode : `ictool` dans `Icon Composer.app/Contents/Executables/`. Si le Finder garde l'icône générique : `lsregister -f` sur l'app (cache).

## Faits vérifiés sur iPhone réel (phase 1)
1. Flux à la résolution native (1206×2622 sur l'iPhone de test).
2. ~60 img/s tant que l'iPhone est déverrouillé, même écran immobile ; **0 img/s verrouillé** (l'aperçu se fige, pas d'image noire).
3. iOS affiche déjà une barre de statut propre pendant la capture (09:41, pleins partout) → pas de mode « remplacer ».
4. La capture marche avec l'App Sandbox (entitlement caméra suffit).

## Journal des décisions
| Date | Décision |
|---|---|
| 2026-11-06 | Cahier des charges v1 rédigé. Floutage PII déplacé en phase 5 (il dépend de l'OCR). |
| 2026-11-06 | Validé avec l'utilisateur : sandbox si possible (sinon désactivée) · originaux gardés dans `.originals/` · Figma = import du `.sketch` · mode Capture dans la fenêtre principale (⌘1 / ⌘2). |
| 2026-11-06 | Phase 0 : package en référence de dossier (tests visibles par `xcodebuild`), plan de tests à la racine. |
| 2026-11-06 | Phase 1 : l'aperçu tourne dès que le mode Capture est affiché (même sans session) ; liste des iPhones relue toutes les 0,5 s ; iPhone verrouillé détecté par l'absence d'images (> 2 s) ; mode « remplacer la barre de statut » supprimé ; sandbox conservée. |
| 2026-11-06 | Phase 2 : empreinte Vision calculée sur l'image 128 px masquée (pas de 2e réduction) ; images de plus de 0,5 s ignorées (iPhone verrouillé) ; fichier visible = lien physique vers l'original ; ⌘Z remplace Édition > Annuler en mode Capture ; zones supprimées par un bouton ✕ ; version de l'app reportée en phase 3 ; seuil d'empreinte 0,25 → 0,01 après mesure. |
| 2026-11-06 | Phase 3 : `LibraryStore` seul point d'écriture ; chaque opération remplace la session entière dans l'index (un seul chemin d'écriture) ; pas de migration SwiftData (base supprimée et réimportée) ; réimport auto si base vide ; session en capture verrouillée ; pas de déplacement entre sessions ; barre latérale en `OutlineGroup` ; vues de détail en `@Query`. |
| 2026-11-06 | Phase 4 : hauteur de barre 1206×2622 mesurée (186 px) ; fichier visible traité = PNG distinct, non traité = lien physique ; retraitement toujours depuis l'original ; cache de miniatures par écran + traitement ; miniatures activables par l'accessibilité (VoiceOver, et contrôle en arrière-plan). |
| 2026-11-06 | Phase 5 : analyse (OCR → floutage → suggestions) en tâche de fond après la capture, réglages relus à chaque écran (UserDefaults, conteneur sandbox non modifiable de l'extérieur) ; OCR sans barre de statut ; pas de modèle `Tag` (clés sur `Screen`) ; pas de protocole `TagSuggester` ; consignes du modèle surtout dans les `@Guide` ; floutage = flou puis pixellisation, marge selon la hauteur du texte. |
| 2026-11-06 | Phase 6 : recherche filtrée en mémoire avec `memmem` (pas de `#Predicate`) ; libellés traduits en clés par la requête ; `appName`/`appCategory` recopiés sur `Screen` ; `indexVersion` (à augmenter à chaque changement de modèles SwiftData) ; réimport objet par objet (la suppression en bloc SwiftData échoue avec des relations). |
| 2026-11-06 | Phase 7 : exports calculés en mémoire puis enregistrés par `.fileExporter` (fichier déjà prêt) ; dessin Core Graphics + Core Text sans AppKit ; CRC32 via `zlib`, SHA-1 via CryptoKit ; format Sketch 136 ; planche seulement pour un flow ; pas de signets PDF ni de portée « sélection d'écrans » en V1. |
| 2026-11-07 | Partage : signature sortie dans `Config/Signing.xcconfig` + `Local.xcconfig` non versionné ; README + licence MIT ; dépôt GitHub privé. |
| 2026-11-07 | Documentation par feature dans `documentation/` (modèle `_modele.md`, fiches fidèles au code) + skill `/create-feature` (fiche → validation → code → tests → fiche à jour → PR en anglais). Protection de `main` refusée par GitHub (dépôt privé, compte gratuit) : dépôt gardé privé, règle « tout par PR » écrite seulement. |
| 2026-12-13 | Open source : dépôt public `alucchini/Screenbank`, historique repris en un seul commit (l'ancien, avec PR et tags `phase-*`, est gardé en privé dans `Screenbank-archive`) ; sous-système de log `Screenbank` (plus d'identifiant perso) ; README en anglais (`README.fr.md` en français), icône exportée dans `.github/icon.png` ; protection de `main` activée (ruleset, 0 approbation requise : on peut fusionner sa propre PR). |
| 2026-12-15 | Version 1.0.0. Workflow `release.yml` (tag `v*` → archive sur runner `xcode-27` → `.dmg` dans une GitHub Release ; signature Developer ID + notarisation seulement si les secrets existent, sinon signature ad hoc). Workflow `app-store.yml` (manuel, signature gérée dans le cloud par la clé API App Store Connect). La fiche de l'app se crée à la main dans App Store Connect : l'API ne le permet pas. |
