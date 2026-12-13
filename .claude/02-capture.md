# 02 — Capture (CaptureKit)

## Exposer l'iPhone comme caméra
Au lancement, une fois :
```swift
var address = CMIOObjectPropertyAddress(
    mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyAllowScreenCaptureDevices),
    mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
    mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
var allow: UInt32 = 1
CMIOObjectSetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil,
                          UInt32(MemoryLayout<UInt32>.size), &allow)
```
L'iPhone apparaît ensuite (1 à 3 s) comme `AVCaptureDevice` de type `.external`, média `.muxed`.

## Appareils
- `AVCaptureDevice.DiscoverySession(deviceTypes: [.external], mediaType: .muxed, position: .unspecified)`.
- Branchement / débranchement : la liste `devices` de la `DiscoverySession` est relue toutes les 0,5 s (plus simple que les notifications en Swift 6 strict ; latence négligeable).
- `DeviceMonitor` publie un `AsyncStream<[CaptureDeviceInfo]>` (`id` = `uniqueID`, `name` = `localizedName`).
- Plusieurs iPhones : sélecteur dans la barre d'outils. Par défaut : le dernier utilisé s'il est branché, sinon le premier.
- Débranchement en cours de session : pause automatique (rien n'est perdu) ; reprise au rebranchement du même appareil.

## Session AVFoundation
- `AVCaptureSession` + `AVCaptureDeviceInput` + `AVCaptureVideoDataOutput` (pas de sortie audio).
- `videoSettings = [kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA]` → non compressé. Pas de taille imposée → résolution native.
- `alwaysDiscardsLateVideoFrames = true`.
- Configuration et `startRunning()` hors main thread (exécuteur de l'actor).
- Aperçu : `AVCaptureVideoPreviewLayer` dans un `NSViewRepresentable` (seul code AppKit du module), `videoGravity = .resizeAspect`.

## États
```
idle ──démarrer──▶ running ──pause──▶ paused ──reprendre──▶ running
                      │                  │
                      └─────arrêter──────┴──▶ idle
```
- Le flux (et l'aperçu) tourne dès que le mode Capture est affiché et qu'un iPhone est choisi, même sans session, ou tant qu'une session est en cours (même en mode Bibliothèque).
- **Pause** : le flux continue ; la détection et l'enregistrement s'arrêtent.
- **Arrêter** : clôt la session dans la bibliothèque ; le flux s'arrête si on n'est plus en mode Capture.
- ⌘R bascule Démarrer / Pause / Reprendre ; ⌘. arrête.
- État `disconnected` : session en pause automatique, iPhone débranché ; reprise automatique au rebranchement. Une pause manuelle n'est pas levée par un rebranchement.

## Capture manuelle
⌘↩ envoie `forceCapture` au moteur : la frame courante est enregistrée, même si l'écran bouge ou est un doublon.

## Autorisation et signature
- `Info.plist` : `NSCameraUsageDescription` = « Screenbank utilise la caméra pour recevoir l'écran de ton iPhone branché en câble. »
- Entitlement : `com.apple.security.device.camera` (sandbox : voir `05`).
- Demande via `AVCaptureDevice.requestAccess(for: .video)` au premier démarrage.
- Refus : écran qui explique comment l'activer + bouton vers Réglages Système > Confidentialité > Caméra.
- Signature Apple Development (pas « Sign to Run Locally ») pour que la permission survive aux rebuilds.

## Cas d'erreur
| Situation | Comment on le voit | Réaction |
|---|---|---|
| Aucun iPhone | liste vide | « Branche ton iPhone en câble, déverrouille-le et accepte « Faire confiance à cet ordinateur ». » |
| « Faire confiance » refusé | l'appareil n'apparaît jamais | même message (indiscernable sans API privée) |
| iPhone verrouillé ou en veille | **plus aucune image** depuis plus de 2 s (l'iPhone verrouillé n'envoie rien ; l'aperçu reste figé) | bandeau « iPhone verrouillé ou en veille : plus d'image reçue ». Aucune capture. |
| Contenu protégé (DRM) | images noires (luminance moyenne < 2/255) pendant plus de 2 s | bandeau « Écran noir : contenu protégé ». Aucune capture. |
| Appareil déjà utilisé (QuickTime…) | `AVCaptureSessionRuntimeError` | « L'iPhone est utilisé par une autre app (QuickTime ?) » |
| Débranchement | notification | pause auto, bandeau « iPhone débranché » |
| Rotation (paysage) | dimensions des frames changent | le moteur de détection se réinitialise, la session continue |

## Vérifié en phase 1 (2026-11-06, iPhone en 1206×2622)
1. **Résolution native** : 1206×2622 reçus tels quels.
2. **Cadence** : ~60 img/s en continu tant que l'iPhone est déverrouillé, **même écran immobile**. Verrouillé : 0 img/s (plus rien n'arrive).
3. **Barre de statut propre fournie par iOS** pendant la capture : 09:41, réseau, Wi‑Fi et batterie pleins. → Le mode « remplacer » de `04` est supprimé.
4. **App Sandbox** : l'iPhone est détecté et capturé avec la sandbox activée. Seul l'entitlement caméra est nécessaire.
5. Débranchement → pause automatique ; rebranchement → reprise automatique (~1 s).
6. Modèle d'iPhone : AVFoundation ne donne que le nom (« iPhone de … »). On le déduit de la résolution (`DeviceCatalog`, voir `05`), modifiable.

## Tests
- `FrameSource` factice : séquence de PNG avec horodatages → le pipeline tourne sans iPhone.
- Machine d'états : transitions valides / invalides (ex. pause depuis idle → ignorée).
- Détection d'écran noir.
