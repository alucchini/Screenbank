# Détection des écrans

> **Statut :** Implémentée · **Depuis :** phase 2 (2026-11-06) ; réglages avancés dans la fenêtre Réglages en phase 3 · **Modules :** `DetectionKit`, `Screenbank/Pipeline`, `Screenbank/Features/Capture`

## Spécification

### À quoi ça sert
Pendant une session, je navigue sur l'iPhone sans toucher au Mac. Chaque écran qui reste immobile est enregistré une seule fois ; les transitions et animations sont ignorées ; un écran déjà capturé dans la session n'est pas réenregistré. Je peux masquer les zones qui bougent tout le temps et régler la sensibilité.

### Comportement attendu
- Écran immobile pendant la durée de stabilité (400 ms par défaut) → capturé une fois. Il faut un mouvement avant la capture suivante.
- Transition, animation, spinner → jamais stable → ignoré.
- Retour sur un écran déjà capturé dans la session → « Doublon ignoré ».
- Curseur qui clignote, petit changement sous le seuil de mouvement → ignoré.
- Changement dans une zone ignorée (horloge, clavier, zone dessinée) → ni mouvement, ni capture.
- Animation en boucle → jamais stable : dessiner une zone ou capturer à la main (⌘↩).
- Écran noir → jamais capturé.
- iPhone verrouillé (plus d'image) → rien n'est analysé.
- Pause puis reprise, ou rebranchement → l'écran courant est réévalué (doublon s'il est déjà connu).
- Rotation → la stabilité repart de zéro ; les écrans capturés restent connus.
- Capture annulée (⌘Z) → l'écran pourra être recapturé.
- Sensibilité : Strict (seulement les écrans clairement différents), Normal (défaut), Sensible (aussi les petits changements d'état).

### Critères d'acceptation
- [x] Écran stable assez longtemps → 1 capture ; stable 400 ms puis transition → 0 (tests).
- [x] A → transition → B → 2 captures, aucune image intermédiaire (tests).
- [x] A → B → A → 2 captures, le second A est un doublon (tests).
- [x] Changement dans la barre de statut ou une zone dessinée → aucune capture (tests).
- [x] Curseur clignotant → considéré stable (tests).
- [x] Images noires → 0 capture (tests).
- [x] Capture manuelle d'un doublon → capturée (tests).
- [x] Capture annulée puis retour sur l'écran → recapturé (tests).
- [x] Changement de dimensions → reset sans plantage (tests).
- [x] Parcours réel (app Réglages iOS, 1206×2622) : aucune transition capturée, 5/5 retours reconnus comme doublons.
- [x] Seuils calibrés sur iPhone réel et notés dans [03-detection.md](../.claude/03-detection.md).

### Hors périmètre
- Détection automatique du clavier : la zone s'active à la main.
- Captures longues (assemblage d'un écran défilé).
- Reconnaître une liste défilée comme le même écran (voir limites).
- Metal : seulement si une mesure le justifie.

## Réalisation

### Utilisation
- Automatique quand une session est en cours (pas en pause, pas débranchée).
- Barre d'outils du mode Capture : « Sensibilité » (Strict / Normal / Sensible) et menu « Zones ignorées » (Barre de statut, Clavier, Dessiner une zone, Effacer les zones dessinées).
- Menu **Capture** : Ignorer la barre de statut, Ignorer le clavier (⌥⌘K), Dessiner une zone à ignorer (⌥⌘M).
- Dessiner : ⌥⌘M, puis glisser sur l'aperçu. Une zone par glissement ; une zone de moins de 2 % de large ou 1 % de haut est ignorée. Bouton ✕ sur chaque zone pour la supprimer. Zones en jaune pointillé, affichées dès la première image reçue.
- Réglages > Détection :

  | Réglage | Défaut | Plage |
  |---|---|---|
  | Sensibilité | Normal | Strict / Normal / Sensible |
  | Analyse | 5 images/s | 1–15 |
  | Stabilité avant capture | 400 ms | 100–2000 ms, pas de 100 |
  | Ignorer la barre de statut | oui | — |

- Ces 4 réglages sont gardés dans `UserDefaults` (`sensitivity`, `sampleRate`, `stabilityMilliseconds`, `ignoresStatusBar`). La zone clavier et les zones dessinées ne sont pas mémorisées : remises à zéro à chaque nouvelle session.
- Tout changement s'applique tout de suite, même en pleine session.

### Comment ça marche
1. **Échantillonner.** Pendant la session, `CapturePipeline` boucle : attente de `1000 / sampleRate` ms (200 ms à 5 img/s), puis lecture de la dernière image reçue, même inchangée. L'échantillon est sauté si la session est en pause ou si l'image a 500 ms ou plus (iPhone verrouillé ou débranché). Le temps transmis au moteur est le temps écoulé depuis le début de la session (`ContinuousClock`).
2. **Réduire.** `GrayImage(pixelBuffer:)` met l'image à 128 px de large (hauteur proportionnelle : 278 px pour 1206×2622) puis la passe en gris Rec. 709, avec vImage. Environ 35 000 pixels.
3. **Écran noir.** Luminance moyenne < 2/255 → `.black`, on s'arrête là. Testé avant le masque, dont le gris fausserait la moyenne.
4. **Masquer.** Les zones ignorées (rectangles normalisés 0–1, origine en haut à gauche) sont remplies de gris 128. Tous les calculs suivants utilisent l'image masquée ; l'image enregistrée reste intacte.
   - barre de statut : 7,5 % du haut ;
   - clavier : 42 % du bas ;
   - zones dessinées.
5. **Taille changée** (rotation, premier échantillon) → `.moving`, stabilité remise à zéro.
6. **Mouvement ?** Part des pixels dont l'écart avec l'échantillon précédent dépasse 16 niveaux (sur 255). Au-dessus de `motionRatio` → `.moving`, stabilité remise à zéro, moteur réarmé.
7. **Stabilité.** Le premier échantillon immobile fixe `stableSince`. Si l'écran a déjà été évalué (`armed == false`) → `.stable`. Si la durée de stabilité n'est pas atteinte → `.settling`. À 5 img/s, un écran est donc évalué au 4e échantillon qui le montre (≈ 600 ms).
8. **Nouveau ou doublon ?** Le moteur se désarme (une seule évaluation par période stable), calcule l'empreinte Vision (`GenerateImageFeaturePrintRequest`) de l'image 128 px masquée, puis la compare à **chaque** écran capturé de la session. Doublon dès qu'un écran vérifie :
   `pixels changés < duplicatePixelRatio` **ou** `distance d'empreinte < duplicatePrintDistance`.
   - doublon → `.duplicate(of: id, similarité)` ;
   - sinon → nouvel écran mémorisé, `.captured(id, closest:)` (`closest` = écran le plus proche par empreinte, pour le journal). Le pipeline enregistre l'image (voir [capture.md](capture.md)).
9. **Journal.** Chaque capture et chaque doublon sont logués avec leurs distances (commande de diagnostic dans `CONTEXT.md`).

**Préréglages** (calibrés le 2026-11-06 sur l'app Réglages, iPhone 1206×2622) :

| | `motionRatio` | `duplicatePixelRatio` | `duplicatePrintDistance` |
|---|---|---|---|
| Strict | 0,3 % | 3 % | 0,02 |
| Normal (défaut) | 0,2 % | 1,5 % | 0,01 |
| Sensible | 0,1 % | 0,5 % | 0,005 |

Mesures réelles : doublons de 0 à 0,55 % de pixels changés et de 0,00001 à 0,0018 d'empreinte ; écrans différents de 24 à 83 % et de 0,11 à 0,93. Le premier seuil d'empreinte (0,25) aurait classé presque tout en doublon.

**Autres opérations du moteur**
- `forceCapture(image)` (⌘↩) : mémorise l'empreinte sans test de doublon et désarme le moteur.
- `removeCapture(id)` (⌘Z) : oublie l'écran.
- `rearm()` (reprise, rebranchement) : réarme et remet la stabilité à zéro ; écrans capturés conservés.
- `reset()` (nouvelle session) : vide tout.
- `update(settings)` : nouveaux réglages, sans perdre l'état.

### Implémentation
- [DetectionEngine.swift](../ScreenbankKit/Sources/DetectionKit/DetectionEngine.swift) : `actor` ; état `previous`, `stableSince`, `armed`, liste des écrans capturés (id, image masquée, empreinte). Moteur pur : le temps vient de l'appelant. Types `DetectionEvent`, `Similarity`.
- [DetectionSettings.swift](../ScreenbankKit/Sources/DetectionKit/DetectionSettings.swift) : seuils, préréglages (`Sensitivity`), zones barre de statut et clavier, liste `zones`.
- [GrayImage.swift](../ScreenbankKit/Sources/DetectionKit/GrayImage.swift) : réduction vImage, masque, `changedRatio` (boucle simple), luminance, conversion en `CGImage` pour Vision.
- [CapturePipeline.swift](../Screenbank/Pipeline/CapturePipeline.swift) : possède le moteur, échantillonneur (`Task` dans l'actor), enregistrement, journal.
- [CaptureModel.swift](../Screenbank/Features/Capture/CaptureModel.swift) : réglages (`UserDefaults`), assemblage de `detectionSettings`, envoi au pipeline par la `SerialQueue`, traduction des événements pour l'indicateur.
- [ZoneOverlay.swift](../Screenbank/Features/Capture/ZoneOverlay.swift) : affichage et dessin des zones sur l'aperçu (calcul du cadre « aspect fit » de l'image).
- [CaptureView.swift](../Screenbank/Features/Capture/CaptureView.swift), [SettingsView.swift](../Screenbank/Features/Settings/SettingsView.swift), [AppCommands.swift](../Screenbank/App/AppCommands.swift) : barre d'outils, onglet Détection, menu Capture.

**Concurrence** : l'échantillonneur tourne dans l'actor `CapturePipeline` ; il lit l'image via `CaptureService.latestFrame()` (`nonisolated`, sans attendre l'actor de capture), puis attend le moteur (`actor` séparé) et l'enregistrement avant l'échantillon suivant. Rien ne s'accumule : si une analyse est lente, la cadence baisse. Vision ne tourne qu'une fois par période stable.

### Tests
- [DetectionEngineTests.swift](../ScreenbankKit/Tests/DetectionKitTests/DetectionEngineTests.swift) : tous les critères ci-dessus, plus la réévaluation après une pause et l'empreinte Vision avec les réglages par défaut (léger décalage = doublon, autre écran = nouveau).
- [GrayImageTests.swift](../ScreenbankKit/Tests/DetectionKitTests/GrayImageTests.swift) : réduction 1206×2622 → 128×278, masque, part de pixels changés (seuil, tailles différentes).
- [Support.swift](../ScreenbankKit/Tests/DetectionKitTests/Support.swift) : écrans synthétiques (six barres sombres), `Feeder` qui joue des images à 5 img/s sur une horloge simulée, `pixelOnlySettings` (empreinte désactivée pour des tests déterministes).
- À la main : session de calibrage sur l'app Réglages (12 captures, 5 doublons), seuils d'empreinte recalibrés de 0,25 à 0,01.

### Limites connues et pistes
- Une liste défilée d'environ une ligne compte comme un nouvel écran (empreinte ~0,11). Piste : comparer avec un décalage vertical.
- Comparaison en O(n) avec tous les écrans de la session : indexer les empreintes au-delà de ~5 000 écrans.
- `changedRatio` en boucle simple : passer à vDSP si une mesure le demande.
- La cadence réelle est un peu sous `sampleRate` : l'attente se fait après chaque analyse, pas sur une échéance fixe.
- Le temps vient de l'horloge du Mac, pas de l'horodatage des images.
- L'indicateur n'affiche ni « Stable » ni « Écran noir » : il garde le dernier état notable. L'écran noir passe par le bandeau de l'aperçu.
- Zones dessinées et zone clavier non mémorisées d'une session à l'autre.
