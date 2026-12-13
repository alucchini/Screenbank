# Capture

> **Statut :** Implémentée · **Depuis :** phase 1 (2026-11-06) ; capture manuelle, annulation, nouveau flow et feuille de démarrage en phase 2 ; version de l'app en phase 3 · **Modules :** `CaptureKit`, `Screenbank/Features/Capture`, `Screenbank/Pipeline`

## Spécification

### À quoi ça sert
Je branche mon iPhone en câble et son écran s'affiche en direct dans Screenbank. Je démarre une session pour une app, je navigue sur l'iPhone, et les nouveaux écrans arrivent seuls dans la bibliothèque. Je peux mettre en pause, forcer une capture, annuler la dernière ou changer de flow sans quitter le clavier.

### Comportement attendu
- Mode Capture affiché, iPhone branché et déverrouillé : aperçu en direct à la résolution native, même sans session.
- Plusieurs iPhones : sélecteur dans la barre d'outils. Par défaut, le dernier utilisé s'il est branché, sinon le premier.
- ⌘R sans session : feuille de démarrage (app autocomplétée, version facultative, premier flow « Flow 1 »). Pendant la session, ⌘R alterne Pause / Reprendre. ⌘. arrête.
- Pause : l'aperçu continue, la détection et l'enregistrement s'arrêtent.
- Arrêter : la session est close dans la bibliothèque ; le flux se coupe si le mode Capture n'est plus affiché.
- Session en cours et mode Bibliothèque affiché : le flux et la détection continuent.
- ⌘↩ : enregistre l'image courante, même si elle bouge ou est un doublon.
- ⌘Z en mode Capture : met la dernière capture à la Corbeille ; l'écran pourra être recapturé.
- ⇧⌘N : nouveau flow ; les captures suivantes y vont.
- Cas d'erreur :
  - Aucun iPhone, ou « Faire confiance » refusé (indiscernables) : « Branche ton iPhone en câble, déverrouille-le et accepte « Faire confiance à cet ordinateur ». »
  - iPhone verrouillé ou en veille : plus aucune image depuis plus de 2 s → bandeau, aperçu figé, aucune capture.
  - Contenu protégé : images noires (luminance < 2/255) depuis plus de 2 s → bandeau, aucune capture.
  - iPhone pris par une autre app : « L'iPhone est utilisé par une autre app (QuickTime ?). »
  - Débranchement pendant une session : pause automatique ; reprise automatique au retour du même iPhone. Une pause manuelle n'est pas levée par un rebranchement.
  - Autorisation caméra refusée : écran d'explication et bouton vers Réglages Système.
  - Rotation : la détection repart de zéro, la session continue.

### Critères d'acceptation
- [x] iPhone branché → aperçu en moins de 3 s, à la résolution native (1206×2622 sur l'iPhone de test).
- [x] Débranché → message et pause ; rebranché → reprise automatique (~1 s).
- [x] iPhone verrouillé → bandeau, aucune capture.
- [x] Fonctionne avec l'App Sandbox (seul l'entitlement caméra est nécessaire).
- [x] Machine d'états : transitions valides et invalides (tests).
- [x] Détection d'image noire par la luminance (tests).
- [x] Capture auto, capture manuelle et annulation essayées sur iPhone réel.
- [ ] Bandeau « Écran noir » vérifié avec un vrai contenu protégé.
- [ ] Message « appareil occupé » vérifié avec QuickTime ouvert.
- [ ] `FrameSource` factice (séquence de PNG) pour faire tourner le pipeline sans iPhone.

### Hors périmètre
- Capture sans fil (AirPlay, Wi‑Fi), iPad (non testé), Android.
- Audio : aucune sortie audio dans la session AVFoundation.
- Remplacer la barre de statut : iOS fournit déjà une barre propre (09:41) pendant la capture.
- Raccourcis globaux quand Screenbank n'est pas au premier plan.

## Réalisation

### Utilisation
- Mode Capture : ⌘2, ou le sélecteur « Bibliothèque / Capture » de la barre d'outils.
- Menu **Capture** : Démarrer… / Pause / Reprendre (⌘R, passe aussi en mode Capture), Arrêter la session (⌘.), Capturer maintenant (⌘↩), Nouveau flow (⇧⌘N), puis les zones ignorées (voir [detection.md](detection.md)). ⌘↩ et ⇧⌘N ne sont actifs qu'en mode Capture avec une session (en pause comprise).
- Menu **Édition** : en mode Capture, « Annuler la dernière capture » (⌘Z) remplace « Annuler » s'il y a une capture à annuler ; ailleurs, annulation normale.
- Barre du bas : Démarrer… / Pause / Reprendre, Arrêter, Capturer, Annuler la dernière, Nouveau flow ; résolution reçue ; état de détection (En mouvement, Stabilisation…, Doublon ignoré, Écran capturé) ; état de session (Prêt, En cours, En pause, En pause (iPhone débranché)).
- Barre d'outils : sélecteur d'iPhone, sensibilité, menu « Zones ignorées ».
- Colonne de droite pendant une session : « Flow : … », nombre d'écrans, miniatures (la plus récente en haut, légende « Flow 1 · 03 · manuel »). Annonce VoiceOver « Écran N capturé ».
- Annonces VoiceOver d'état : « Écran noir : contenu protégé » quand le bandeau apparaît, « iPhone débranché : capture en pause » au passage en pause automatique. Une seule fois chacune, pas à chaque relecture.
- Feuille de démarrage : App (dernière app reprise, apps de la bibliothèque proposées), Version (facultatif), Premier flow (« Flow 1 » si vide), dossier de la bibliothèque (« Choisir… »). « Démarrer » exige un dossier et un nom d'app.
- Réglage lié : Réglages > Traitement > « Barre de statut des nouvelles captures » (Garder par défaut, ou Recadrer).
- Mémorisé dans `UserDefaults` : `lastDeviceID`, `lastAppName`, `statusBarMode`, `deviceModels` (modèle d'iPhone corrigé à la main).

### Comment ça marche
1. **Exposer l'iPhone.** `DeviceMonitor.devices()` règle d'abord la propriété CoreMediaIO `kCMIOHardwarePropertyAllowScreenCaptureDevices` à 1, comme QuickTime. L'iPhone devient un `AVCaptureDevice` de type `.external`, média `.muxed`.
2. **Lister les iPhones.** Une `DiscoverySession` est relue toutes les 0,5 s. La liste (`id` = `uniqueID`, `name` = `localizedName`) n'est republiée que si elle change.
3. **Brancher le flux.** `CaptureService.setDevice(id)` monte `AVCaptureSession` + `AVCaptureDeviceInput` + `AVCaptureVideoDataOutput` en BGRA 32 bits, sans taille imposée (résolution native), avec `alwaysDiscardsLateVideoFrames`. `setDevice(nil)` coupe tout. Le flux est voulu si le mode Capture est affiché **ou** si une session est en cours.
4. **Garder la dernière image.** Le délégué de sortie ne conserve que la dernière image et son heure de réception. Rien n'est mis en file : la détection vient la lire à sa cadence (voir [detection.md](detection.md)). L'aperçu est une `AVCaptureVideoPreviewLayer` branchée directement sur la session (`.resizeAspect`).
5. **Surveiller l'image.** Toutes les 500 ms, `CaptureModel` lit `snapshot()` : taille, luminance (un pixel sur 8 dans chaque direction, coefficients Rec. 709) et âge de la dernière image. `ScreenWatch` (pur, testé) en tire l'alerte :
   - âge > 2 s → « iPhone verrouillé ou en veille : plus d'image reçue » ;
   - luminance < 2/255 depuis plus de 2 s → « Écran noir : contenu protégé ».
   - `update` renvoie l'alerte seulement quand elle apparaît : l'écran noir est alors annoncé à VoiceOver. Sans flux, `reset()` efface l'alerte et le compteur du noir.
   - Priorité des bandeaux : aide au dessin de zone, puis message d'erreur, puis ces alertes.
6. **États de session** (`SessionState`) :

   | Depuis | Action | Vers |
   |---|---|---|
   | `idle` | ⌘R → feuille → Démarrer | `running` |
   | `running` / `paused` | ⌘R | `paused` / `running` |
   | `running` | iPhone absent de la liste | `disconnected` (⌘R désactivé) |
   | `disconnected` | même `uniqueID` de retour | `running` |
   | tous | ⌘. | `idle` |

7. **Démarrer.** Le modèle d'iPhone vient de la correction manuelle (`DeviceModels`), sinon de la résolution (`DeviceCatalog`). Les zones dessinées et la zone clavier sont remises à zéro. `CapturePipeline.start` crée le dossier de session et son `session.json` (`LibraryStore.createSession`), réinitialise le moteur et lance l'échantillonneur. La session est verrouillée dans la bibliothèque (`lockedSessionID`) jusqu'à l'arrêt.
8. **Enregistrer une capture** (auto ou manuelle) : copie pleine résolution (`Frame.makeImage`), barre de statut gardée ou recadrée selon le réglage, écriture PNG dans `<Racine>/<App>/<date>/<Flow>/NN.png` et `.originals/` (détail : [05-library-data.md](../.claude/05-library-data.md)), miniature de 440 px de haut, puis analyse en tâche de fond (OCR, floutage, tags) via `ScreenEnricher`.
9. **Capture manuelle** : prend la dernière image si elle a moins de 1 s, sinon « Aucune image récente à capturer. ». Marche aussi en pause.
10. **Annuler** : le pipeline garde la pile des captures de la session. Chaque ⌘Z retire la plus récente : fichiers à la Corbeille, entrée retirée de `session.json`, empreinte oubliée par le moteur.
11. **Nouveau flow** : nommé « Flow N » (N = nombre de flows + 1), rendu unique par `SessionFolder.addFlow`.
12. **Arrêter** : l'échantillonneur s'arrête, `endedAt` est écrit dans `session.json`.
13. **Débrancher** : `disconnected` → pipeline en pause, flux coupé, annonce VoiceOver (`deviceLost()` renvoie vrai seulement à ce passage, pas aux relectures suivantes de la liste). Au retour : flux rebranché, `running`, moteur réarmé (l'écran courant est réévalué).

### Implémentation
- [DeviceMonitor.swift](../ScreenbankKit/Sources/CaptureKit/DeviceMonitor.swift) : activation CMIO, `AsyncStream<[CaptureDeviceInfo]>` (scrutation 0,5 s dans une `Task`).
- [CaptureService.swift](../ScreenbankKit/Sources/CaptureKit/CaptureService.swift) : `actor` du flux ; `setDevice`, `snapshot`, `latestFrame` ; `FrameReceiver` (délégué, dernière image sous `Mutex`) ; erreurs runtime publiées dans `errors`.
- [Frame.swift](../ScreenbankKit/Sources/CaptureKit/Frame.swift) : `CVPixelBuffer` + horodatage, `@unchecked Sendable` (lecture seule) ; copie `CGImage`, luminance moyenne.
- [SessionState.swift](../ScreenbankKit/Sources/CaptureKit/SessionState.swift) : machine d'états pure.
- [ScreenWatch.swift](../ScreenbankKit/Sources/CaptureKit/ScreenWatch.swift) : alertes iPhone verrouillé / écran noir (seuils de 2 s), signalées à leur apparition.
- [CameraAccess.swift](../ScreenbankKit/Sources/CaptureKit/CameraAccess.swift), [CaptureError.swift](../ScreenbankKit/Sources/CaptureKit/CaptureError.swift), [CapturePreview.swift](../ScreenbankKit/Sources/CaptureKit/CapturePreview.swift) (`NSViewRepresentable`, seul code AppKit du module).
- [CaptureModel.swift](../Screenbank/Features/Capture/CaptureModel.swift) : appareils, flux, état de session, alertes et annonces VoiceOver, réglages.
- [CaptureView.swift](../Screenbank/Features/Capture/CaptureView.swift), [StartSessionSheet.swift](../Screenbank/Features/Capture/StartSessionSheet.swift) : écran Capture et feuille de démarrage.
- [CapturePipeline.swift](../Screenbank/Pipeline/CapturePipeline.swift) : session dans la bibliothèque, échantillonneur, enregistrement, annulation, nouveau flow.
- [AppCommands.swift](../Screenbank/App/AppCommands.swift) : menus Capture et Édition. [RootView.swift](../Screenbank/App/RootView.swift) : bascule de mode, lance `CaptureModel.run()`.
- [Screenbank.entitlements](../Screenbank/Resources/Screenbank.entitlements) : sandbox + `com.apple.security.device.camera`. `NSCameraUsageDescription` vient des réglages de build (pas d'`Info.plist`).

**Concurrence**
- `CaptureService` est un `actor` dont l'exécuteur est une `DispatchSerialQueue` dédiée, celle où AVFoundation livre aussi les images. Configuration et `startRunning()` se font donc hors du main thread. `session` est `nonisolated(unsafe)` pour la couche d'aperçu, qui s'y attache seulement. `latestFrame()` est `nonisolated` : la détection lit l'image sans attendre l'actor.
- `CapturePipeline` est un `actor` (pool coopératif). Il possède le `DetectionEngine` (actor) et appelle `LibraryStore` et `ScreenEnricher` (actors). Il publie ses événements dans un `AsyncStream<Event>`.
- `CaptureModel` est `@Observable` sur le main actor (isolation par défaut de l'app). `run()` demande l'autorisation caméra, puis lance 4 boucles : appareils, images (500 ms), erreurs, événements du pipeline.
- Les appels du modèle vers les actors passent par [SerialQueue.swift](../Screenbank/Shared/SerialQueue.swift) : ils s'exécutent dans l'ordre demandé (ex. démarrer, puis mettre en pause).

**Persistance** : la session vit dans son dossier (`session.json` + PNG) via [LibraryStore.swift](../ScreenbankKit/Sources/LibraryKit/LibraryStore.swift) et [SessionFolder.swift](../ScreenbankKit/Sources/LibraryKit/SessionFolder.swift). Modèle d'iPhone : [DeviceModels.swift](../Screenbank/Shared/DeviceModels.swift) puis [DeviceCatalog.swift](../ScreenbankKit/Sources/LibraryKit/DeviceCatalog.swift).

### Tests
- [SessionStateTests.swift](../ScreenbankKit/Tests/CaptureKitTests/SessionStateTests.swift) : cycle ⌘R, arrêt depuis tout état, débranchement / rebranchement, pause manuelle conservée au rebranchement, débranchement sans session, débranchement signalé une seule fois ; `ScreenWatch` : écran noir signalé une fois après 2 s, priorité à « plus d'image », remise à zéro sans flux.
- [FrameTests.swift](../ScreenbankKit/Tests/CaptureKitTests/FrameTests.swift) : luminance (noir sous le seuil, blanc, gris), copie `CGImage`, dimensions.
- Lancement : `xcodebuild test -scheme Screenbank -destination 'platform=macOS,arch=arm64'`.
- Pas de test automatique pour `CaptureService`, `CapturePipeline` ni `CaptureModel` (il faut un iPhone).
- Vérifié à la main sur iPhone réel : aperçu, 1206×2622 natif, ~60 img/s déverrouillé et 0 img/s verrouillé, sandbox, débranchement / rebranchement, iPhone verrouillé (phase 1) ; capture auto + manuelle + annulation (phase 5). Annonces « écran noir » et « iPhone débranché » : couvertes par les tests de `ScreenWatch` et `SessionState`, pas encore écoutées avec VoiceOver.

### Limites connues et pistes
- App tuée pendant le flux : macOS met ~60–75 s à republier l'iPhone comme caméra. Débrancher / rebrancher va plus vite.
- Autorisation caméra accordée après un refus : il faut relancer l'app.
- Le sélecteur d'iPhone reste actif pendant une session : on peut changer d'iPhone en cours de route.
- Scrutation des appareils toutes les 0,5 s : passer au KVO sur `devices` si la latence gêne.
- Pas de `FrameSource` : le pipeline ne tourne pas sans iPhone.
