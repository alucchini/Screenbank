# 03 — Détection des écrans (DetectionKit)

## Principe
Deux questions, deux outils :
1. **L'écran est-il stable ?** → diff de pixels en basse résolution entre deux échantillons (très rapide).
2. **Est-il nouveau ?** → comparaison avec **tous** les écrans capturés de la session : diff de pixels **ou** distance de feature print Vision (robuste aux petits décalages).

Vision ne tourne qu'une fois par période stable → coût négligeable.

## Paramètres par défaut
| Paramètre | Défaut | Réglable |
|---|---|---|
| `sampleRate` | 5 fps | 1–15 |
| `analysisWidth` | 128 px, niveaux de gris, hauteur proportionnelle | non |
| `pixelDelta` | 16/255 (au-delà, un pixel « a changé ») | non |
| `motionRatio` | 0,2 % des pixels | via préréglage |
| `stabilityDuration` | 400 ms | 100–2000 ms |
| `duplicatePixelRatio` | 1,5 % | via préréglage |
| `duplicatePrintDistance` | 0,01 | via préréglage |
| `blackLuminance` | 2/255 | non |
| Zone barre de statut | 7,5 % du haut | on/off |
| Zone clavier | 42 % du bas | on/off (⌥⌘K) |

Préréglages (calibrés le 2026-11-06 sur l'app Réglages d'un iPhone 1206×2622) :
| | `motionRatio` | `duplicatePixelRatio` | `duplicatePrintDistance` | Effet |
|---|---|---|---|---|
| Strict | 0,3 % | 3 % | 0,02 | seulement les écrans clairement différents |
| Normal | 0,2 % | 1,5 % | 0,01 | défaut |
| Sensible | 0,1 % | 0,5 % | 0,005 | aussi les petits changements d'état |

Mesures réelles (session de calibrage, 12 captures, 5 doublons) :
| | Pixels changés | Distance d'empreinte |
|---|---|---|
| Retour sur un écran déjà vu (doublon) | 0 – 0,55 % | 0,00001 – 0,0018 |
| Écrans différents | 24 – 83 % | 0,11 – 0,93 |
| Même liste, défilée d'environ une ligne | 39 % | 0,11 |

Le premier seuil prévu (0,25) venait d'une mauvaise estimation de l'échelle Vision : il aurait classé presque tout en doublon.

## Algorithme
Entrée : `(pixelBuffer, time)` à `sampleRate` fps. L'échantillonneur renvoie la dernière frame reçue même si elle n'a pas changé.

```
pour chaque échantillon (img, t) :
  gray = img réduite à 128 px, niveaux de gris (vImage)
  si luminance moyenne(gray) < blackLuminance → émettre .black ; continuer   // avant le masque, qui ajoute du gris
  small = gray avec zones ignorées remplies en gris 128
  si dimensions ≠ précédentes → stableSince = nil ; armed = true ; previous = small ; continuer

  moving = ratio(|small − previous| > pixelDelta) > motionRatio
  previous = small
  si moving → stableSince = nil ; armed = true ; émettre .moving ; continuer
  si stableSince == nil → stableSince = t
  si !armed ou t − stableSince < stabilityDuration → continuer

  // stable assez longtemps et pas encore traité
  armed = false
  print = featurePrint(small)       // Vision, sur l'image 128 px masquée
  si ∃ s ∈ capturés tel que isDuplicate(small, print, s) → émettre .duplicate(of: s.id) ; continuer
  capturés.ajouter(id, small, print) ; émettre .captured(id, frame: img, reason: .auto)

isDuplicate(a, s) = ratio(|a.small − s.small| > pixelDelta) < duplicatePixelRatio
                 ou distance(a.print, s.print) < duplicatePrintDistance
```
- `armed` garantit **une seule** capture par période stable : il faut un mouvement avant la suivante.
- `forceCapture()` : capture la frame courante tout de suite (`reason: .manual`), ajoute son empreinte aux capturés, sans test de doublon.
- `removeCapture(id)` (annulation) : retire l'empreinte → l'écran pourra être recapturé.
- `reset()` (nouvelle session) : vide les capturés. Pause → reprise : `armed = true`, capturés conservés.

## Zones à ignorer
- Rectangles normalisés (0–1) par rapport à l'image → indépendants de la résolution.
- Sources : barre de statut (auto), clavier (bascule), zones dessinées sur l'aperçu (glisser pour créer ; sélection + ⌫ pour supprimer).
- Durée de vie : la session en cours.
- Remplies en gris neutre avant **tous** les calculs (mouvement, doublon, feature print). L'image enregistrée reste intacte.

## Cas limites
| Cas | Comportement |
|---|---|
| Transition, animation | jamais stable 400 ms → ignorée |
| Animation en boucle (Lottie, vidéo) | jamais stable → dessiner une zone à ignorer, ou capture manuelle |
| Curseur qui clignote | quelques pixels, sous `motionRatio` → ignoré |
| Horloge de la barre de statut | zone ignorée |
| Retour sur un écran déjà vu | doublon → ignoré |
| Même liste défilée, même d'une seule ligne | empreinte aussi éloignée qu'un autre écran (~0,11) → **capturée**. Limite connue ; piste : comparer avec un décalage vertical |
| Même écran défilé de quelques pixels | empreinte proche (~0,002 mesuré en synthétique) → doublon |
| Saisie au clavier | zone clavier ignorée ; capture possible une fois la saisie stable 400 ms |
| Chargement (spinner) | mouvement → attend la fin. Squelette statique → capturé (tag « chargement » ensuite) |
| Écran noir (contenu protégé) | aucune capture, bandeau d'avertissement |
| iPhone verrouillé | plus aucune image : aucune capture, bandeau ; à la reprise, `armed = true` |
| Rotation | reset de la stabilité, capturés conservés |
| Écran figé | l'iPhone envoie quand même ~60 img/s (vérifié en phase 1) ; l'échantillonneur par minuterie reste utile pour une cadence fixe |

## Performance
- Réduction, gris, diff : vImage / vDSP. ~35 k pixels par échantillon.
- Feature print : ~10–30 ms, au plus une fois par écran stable.
- Comparaison aux capturés : O(n) par écran stable, n ≈ quelques centaines. `// ponytail:` si une session dépasse ~5 000 écrans, indexer les empreintes.
- Metal : seulement si Instruments montre un goulot.

## Tests (Swift Testing, sans iPhone)
Séquences d'images synthétiques (générées en code) et réelles (fixtures), horodatages fournis à la main :
- Écran A stable 500 ms → 1 capture ; stable 300 ms → 0.
- A → images intermédiaires → B stable → 2 captures, aucune intermédiaire.
- A → B → A → 2 captures (le second A est un doublon).
- Changement dans une zone ignorée → aucune nouvelle capture.
- Curseur clignotant → considéré stable.
- Frames noires → `.blackScreen`, 0 capture.
- `forceCapture` sur un doublon → capturé.
- `removeCapture` puis retour sur l'écran → recapturé.
- Changement de dimensions → reset, pas de crash.
