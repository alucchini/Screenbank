import CoreGraphics

/// Traitement de la barre de statut (voir .claude/04-processing.md).
/// iOS affiche déjà une barre propre (09:41) pendant la capture : on la garde ou on la recadre.
public enum StatusBarMode: String, CaseIterable, Sendable {
    case keep
    case crop
}

public enum StatusBar {
    /// Hauteur de la barre de statut en pixels pour une capture portrait.
    /// 1206×2622 mesuré sur capture réelle (icônes lignes 78–117, contenu dès ~222) ; le reste d'après les points × échelle.
    public static func height(width: Int, height: Int) -> Int {
        switch (width, height) {
        case (750, 1334): 40
        case (1242, 2208): 60
        case (828, 1792): 96
        case (1125, 2436), (1242, 2688): 132
        case (1080, 2340): 150
        case (1170, 2532), (1284, 2778): 141
        case (1179, 2556), (1290, 2796): 162
        case (1206, 2622), (1320, 2868): 186
        default: Int((Double(height) * 0.075).rounded())
        }
    }

    /// Image traitée : identique pour `keep` et en paysage, sans la barre de statut pour `crop`.
    public static func apply(_ mode: StatusBarMode, to image: CGImage) -> CGImage {
        guard mode == .crop, image.height > image.width else { return image }
        let top = height(width: image.width, height: image.height)
        return image.cropping(to: CGRect(x: 0, y: top, width: image.width, height: image.height - top)) ?? image
    }
}
