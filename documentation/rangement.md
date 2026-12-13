# Rangement

> **Statut :** Implémentée · **Depuis :** phase 3 (2026-11-06) · **Modules :** `LibraryKit`, `Screenbank/Features/Library`

## Spécification

### À quoi ça sert
Après une capture, je réorganise la bibliothèque : changer l'ordre des écrans, les répartir entre flows, découper un flow en deux, donner des noms parlants, jeter ce qui ne sert pas. Chaque action se voit aussitôt dans le Finder : fichiers renommés, renumérotés, déplacés.

### Comportement attendu
- Réordonner : je glisse une miniature sur une autre, elle se place avant. Les fichiers du flow sont renumérotés (`01.png`, `02.png`…).
- Déplacer : clic droit > Déplacer vers ▸ un flow de la session, ou glisser sur un flow de la barre latérale (ajout à la fin). Les deux flows sont renumérotés.
- Si je glisse un écran qui fait partie de la sélection, toute la sélection suit.
- Nouveau flow à partir de la sélection : crée « Nouveau flow » juste après le flow du premier écran choisi, et y déplace les écrans dans leur ordre.
- Renommer un écran : son nom s'ajoute au fichier (« 02 Choix des artistes.png ») ; un nom vide le retire.
- Renommer un flow, une session ou une app : renomme le dossier. Un nom vide est ignoré.
- Mettre à la Corbeille : des écrans (fichier visible + original), un flow, une session ou une app. Rien n'est supprimé définitivement. Session et app demandent une confirmation.
- Erreurs (alerte) :
  - écrans de sessions différentes : « Choisis des écrans d'une même session. » (découper), « Un écran ne peut être déplacé que dans sa propre session. » (déplacer) ;
  - session en cours de capture : « Cette session est en cours de capture : arrête-la pour la ranger. »

### Critères d'acceptation
- [x] Réordonner : noms finaux corrects, aucune collision, JSON à jour.
- [x] Déplacer vers un autre flow : même fonction que réordonner et découper, couverte par leurs tests et par le test de réimport.
- [x] Découper : nouveau flow placé après l'actuel, nom rendu unique, écrans renumérotés.
- [x] Renommer un écran : nom dans le fichier ; nom vide → retiré.
- [x] Renommer un flow : dossiers visible et `.originals/` renommés, ancien dossier retiré.
- [x] Renommer une session (nom nettoyé) et la ranger sous une autre app.
- [x] Renommer une app : ses sessions sont déplacées, l'index est à jour, l'ancien dossier part à la Corbeille.
- [x] Supprimer des écrans : fichier et original à la Corbeille, renumérotation.
- [x] Supprimer une session : Corbeille, app vide retirée de l'index.
- [x] Essais à la main : renommer, réordonner, découper, Corbeille.
- [ ] Rangement refusé sur la session en cours de capture : implémenté, sans test automatique.

### Hors périmètre
- Déplacer des écrans d'une session à une autre (V1).
- Annuler un rangement (⌘Z) : on récupère depuis la Corbeille du Finder.
- Fusionner ou déplacer des sessions autrement qu'en renommant l'app.

## Réalisation

### Utilisation
| Action | Où | Raccourci |
|---|---|---|
| Réordonner | glisser une miniature sur une autre (dépôt avant elle) | — |
| Déplacer | clic droit > Déplacer vers ▸ ; glisser sur un flow de la barre latérale | — |
| Nouveau flow à partir de la sélection | clic droit ; menu Bibliothèque | ⌥⌘N |
| Renommer un écran | ↩ (un seul écran choisi) ; clic droit ; menu Bibliothèque > Renommer… ; nom dans l'inspecteur | ↩ |
| Renommer flow, session, app | clic droit dans la barre latérale > Renommer… | — |
| Écrans à la Corbeille | clic droit ; menu Bibliothèque ; ⌫ dans la grille | ⌘⌫ |
| Flow à la Corbeille | clic droit sur le flow > Supprimer le flow et ses écrans (sans confirmation) | — |
| Session ou app à la Corbeille | clic droit > Mettre à la Corbeille… (confirmation) | — |

- Un clic droit sur un écran sélectionné agit sur toute la sélection (`LibraryModel.targets(for:)`).
- Renommer ouvre une alerte « Renommer » préremplie avec le nom actuel.

### Comment ça marche
Chaque action suit le même chemin :
1. `LibraryModel` (main actor) vérifie la cible (même session, session non verrouillée) et regroupe les écrans par session.
2. Il met en file ([SerialQueue](../Screenbank/Shared/SerialQueue.swift)) un `store.edit(sessionURL) { folder in … }`.
3. Sur l'actor `LibraryStore` : `SessionFolder.open` relit `session.json` ; l'opération modifie le document en mémoire, déplace les fichiers, réécrit `session.json` ; puis `LibraryStore` remplace la session dans l'index.
4. Grille, barre latérale et inspecteur (`@Query`) se mettent à jour.

**Renumérotation** (`SessionFolder.sync`, privée), après réordonner, déplacer, découper, renommer un écran ou un flow, supprimer :
- recalcule l'`order` des flows et des écrans ;
- calcule le nom attendu de chaque fichier : `<Flow nettoyé>/NN[ Nom].png` (2 chiffres, 3 au-delà de 99 écrans), même chemin sous `.originals/` ;
- renomme en deux passes : chaque fichier à déplacer part vers un nom temporaire `.move-<UUID>.png` à la racine de la session, puis vers son nom final (dossiers créés au besoin). Aucune collision quand deux écrans échangent leur numéro ;
- supprime les dossiers de flow vides (ou ne contenant que `.DS_Store`), côté visible et côté `.originals/` ;
- réécrit `session.json`.

**Déplacer, réordonner, découper** : une seule fonction, `moveScreens(ids, toFlow:, before:)`. Les écrans sont retirés de leurs flows dans l'ordre de la session (pas l'ordre de sélection), puis insérés avant `before` ou à la fin. Déposer sur un écran qui fait partie du déplacement ne fait rien. Découper = `addFlow(named: "Nouveau flow", after:)` puis `moveScreens`.

**Noms**
- Le JSON garde le nom saisi ; seul le nom de fichier ou de dossier est nettoyé (`/` et `:` → `-`, 80 caractères max).
- Flow : nom rendu unique dans la session (comparaison sur le nom nettoyé, sans casse) en ajoutant « 2 », « 3 »… ; vide → « Flow ».
- Session : dossier renommé, suffixe « (2) » si le nom existe déjà ; `folderName` du JSON suit.
- App : `LibraryStore.renameApp` déplace chaque session du dossier de l'app sous `<racine>/<nouveau nom>/` (`moveToApp`, suffixe « (2) » si la date existe déjà), met `app.name` à jour dans chaque JSON et réindexe chaque session. Renommer vers une app existante fusionne donc les deux. Toutes les sessions sont ouvertes avant le premier déplacement : un sous-dossier sans `session.json` lisible est laissé dans l'ancien dossier, sans interrompre les autres. L'ancien dossier d'app part à la Corbeille s'il n'a plus de sous-dossier (un fichier posé à la main y reste récupérable).

**Corbeille** (`FileManager.trashItem`, passé en closure pour pouvoir le remplacer dans les tests)
- Écrans : `deleteScreens` envoie le fichier visible et l'original (deux entrées « NN.png » dans la Corbeille), puis renumérote. En cas d'erreur en cours de route, le JSON est réécrit pour refléter ce qui est déjà parti.
- Flow : `deleteFlow` met ses écrans à la Corbeille puis retire le flow.
- Session : `LibraryStore.deleteSession` met tout le dossier à la Corbeille, retire la session de l'index, puis les apps vides. Pour une app : chaque session, puis le dossier d'app s'il ne contient plus que `.DS_Store`.

**Session verrouillée** : pendant une capture, `CaptureModel` renseigne `LibraryModel.lockedSessionID`. Toute écriture sur cette session, et le renommage ou la suppression de son app, est refusée avec un message. La session porte une icône d'enregistrement dans la barre latérale.

### Implémentation
- [SessionFolder.swift](../ScreenbankKit/Sources/LibraryKit/SessionFolder.swift) : `moveScreens`, `addFlow`, `renameFlow`, `renameScreen`, `deleteScreens`, `deleteFlow`, `rename`, `moveToApp`, `sync`.
- [LibraryStore.swift](../ScreenbankKit/Sources/LibraryKit/LibraryStore.swift) : `edit`, et les opérations sur un dossier entier ou plusieurs sessions (`renameApp`, `deleteSession`).
- [LibraryModel.swift](../Screenbank/Features/Library/LibraryModel.swift) : `move`, `drop`, `newFlow`, `delete`, `deleteFlow`, `beginRename` / `commitRename`, `confirmDeletion`, vérification du verrou.
- [ScreenGrid.swift](../Screenbank/Features/Library/ScreenGrid.swift) : glisser-déposer (`.draggable` / `.dropDestination`, l'UUID de l'écran en texte), menu contextuel, ↩ et ⌫.
- [LibrarySidebar.swift](../Screenbank/Features/Library/LibrarySidebar.swift) : dépôt sur un flow, menus contextuels app, session et flow.
- [LibraryView.swift](../Screenbank/Features/Library/LibraryView.swift) : alerte Renommer, confirmation de Corbeille, alerte d'erreur.
- [AppCommands.swift](../Screenbank/App/AppCommands.swift) : menu Bibliothèque.

### Tests
- [SessionFolderTests.swift](../ScreenbankKit/Tests/LibraryKitTests/SessionFolderTests.swift) : réordonner (3, 1, 2 → fichiers et originaux aux bons noms), supprimer (corbeille de test, renumérotation), renommer un écran (nom puis vide), renommer un flow (dossiers renommés, ancien retiré), découper (nom « Flow 1 2 », fichiers renumérotés), déplacer et renommer une session.
- [LibraryStoreTests.swift](../ScreenbankKit/Tests/LibraryKitTests/LibraryStoreTests.swift) : supprimer une session, renommer une app (ancien dossier à la Corbeille ; sous-dossier sans `session.json` laissé en place, sessions lisibles toutes déplacées), réimport après déplacement entre flows et renommage.
- Chaque fichier de test contient « écran N » ([Support.swift](../ScreenbankKit/Tests/LibraryKitTests/Support.swift)) : on suit un écran à travers les renommages.
- À la main (phase 3) : renommer, réordonner, découper, Corbeille.

### Limites connues et pistes
- Un flow vidé (par déplacement ou découpe) reste dans la session ; on le supprime par clic droit.
- Supprimer un flow ne demande pas de confirmation (ses écrans vont à la Corbeille).
- Remettre un écran depuis la Corbeille ne le réintègre pas : le JSON ne le référence plus (« PNG non référencé » au réimport) et son numéro a pu être repris.
- Renommer une app laisse sans le dire un sous-dossier sans `session.json` dans l'ancien dossier (seul un Réimporter le signale).
- Pas d'annulation d'un rangement.
