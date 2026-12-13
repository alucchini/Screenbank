# 04 — Traitement des images (ProcessingKit)

## Chaîne
```
CGImage original (pleine résolution)
  → floutage des zones PII fournies par TaggingKit (optionnel)
  → barre de statut : garder | recadrer
  → PNG sans perte
```
L'original est toujours écrit tel quel dans `.originals/` (voir `05`). Le traitement est donc **rejouable** : changer un réglage ou retirer un floutage repart de l'original.

## Barre de statut
Hauteur en pixels déduite de la résolution (`StatusBar.height`). **1206×2622 mesuré sur capture réelle** (icônes lignes 78–117, contenu de l'app dès ~222 → 186 px ne coupe rien). Les autres valeurs viennent des points × échelle, non vérifiées.
| Résolution (px) | Exemples | Hauteur (px) |
|---|---|---|
| 750×1334 | SE 2/3 | 40 |
| 828×1792 | XR, 11 | 96 |
| 1125×2436, 1242×2688 | X, XS, 11 Pro (Max) | 132 |
| 1080×2340 | 12/13 mini | 150 |
| 1170×2532, 1284×2778 | 12 à 14, 14 Plus | 141 |
| 1179×2556, 1290×2796 | 14 Pro à 16 (Plus) | 162 |
| 1206×2622, 1320×2868 | 16 Pro (Max), 17 | 186 |
| autre | | 7,5 % de la hauteur |

Modes :
- **Garder** (défaut) : rien. iOS fournit déjà une barre propre pendant la capture (09:41, réseau, Wi‑Fi et batterie pleins — vérifié en phase 1).
- **Recadrer** : retire les N pixels du haut.

Le mode « remplacer » prévu au départ est supprimé : iOS le fait déjà.

Paysage : barre de statut non traitée.

### Où le traitement s'applique
- **À la capture** : réglage « Barre de statut des nouvelles captures » (Réglages > Traitement). En `crop`, le fichier visible est un PNG recadré distinct ; en `keep`, c'est un lien physique vers l'original.
- **Après coup, depuis la bibliothèque** : clic droit > Barre de statut, menu Bibliothèque, ou sélecteur dans l'inspecteur. `SessionFolder.reprocess` refait le fichier visible **depuis l'original** (jamais modifié) ; « garder » recrée le lien vers l'original. `statusBar`, `width` et `height` du JSON suivent.
- Les miniatures sont mises en cache par écran **et** traitement, pour suivre un retraitement.

## Floutage des données personnelles (phase 5)
- Réglage, désactivé par défaut. Types cochables : e-mail, téléphone, carte bancaire.
- Entrée : rectangles en pixels fournis par `PIIDetector` (TaggingKit, voir `06`).
- Rendu : chaque rectangle reçoit une marge proportionnelle à la hauteur du texte (30 % sur les côtés, 20 % en haut et en bas ; une marge en % de la largeur débordait sur les libellés), puis **flou gaussien fort d'abord, pixellisation ensuite** (dans l'autre ordre, la pixellisation gardait des pixels noirs et blancs nets). Le reste de l'image est recopié tel quel.
- Fait par l'analyse en tâche de fond après la capture (voir `06`) ; le fichier visible est toujours refait depuis l'original (zones floutées, puis barre de statut).
- Les zones sont listées dans `session.json` (`redactions`) ; on peut en retirer une depuis l'inspecteur (retraitement depuis l'original).

## PNG
- ImageIO (`CGImageDestination`, `UTType.png`), profil colorimétrique d'origine conservé, aucun redimensionnement.
- Écriture atomique (fichier temporaire puis remplacement).

## Tests
- Hauteur de barre correcte pour la table, repli à 7,5 % sinon.
- Recadrer : hauteur = H − N, largeur inchangée, plus aucun pixel de la barre (image test rouge/bleu).
- Garder et paysage : image inchangée (même objet).
- Retraitement (LibraryKit) : fichier visible remplacé, original intact, « garder » restaure ; capture avec traitement : visible distinct de l'original.
- Vérifié sur vraie capture (2026-11-06) : recadrer → 1206×2436, original 1206×2622 intact ; restaurer → lien physique rétabli.
- Floutage : pixels changés dans les rectangles, identiques ailleurs.
