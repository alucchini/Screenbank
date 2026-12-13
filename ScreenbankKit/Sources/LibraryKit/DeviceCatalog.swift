/// Modèle d'iPhone déduit de la résolution de capture (AVFoundation ne donne que le nom de l'appareil).
public enum DeviceCatalog {
    public static func model(width: Int, height: Int) -> String {
        switch (min(width, height), max(width, height)) {
        case (750, 1334): "iPhone SE (2e/3e gén.) / 8"
        case (1242, 2208): "iPhone 8 Plus"
        case (828, 1792): "iPhone XR / 11"
        case (1125, 2436): "iPhone X / XS / 11 Pro"
        case (1242, 2688): "iPhone XS Max / 11 Pro Max"
        case (1080, 2340): "iPhone 12 mini / 13 mini"
        case (1170, 2532): "iPhone 12 / 13 / 14"
        case (1284, 2778): "iPhone 12 Pro Max / 13 Pro Max / 14 Plus"
        case (1179, 2556): "iPhone 14 Pro / 15 / 15 Pro / 16"
        case (1290, 2796): "iPhone 14 Pro Max / 15 Plus / 15 Pro Max / 16 Plus"
        case (1206, 2622): "iPhone 16 Pro / 17 / 17 Pro"
        case (1320, 2868): "iPhone 16 Pro Max / 17 Pro Max"
        case (1260, 2736): "iPhone Air"
        default: "iPhone (\(width)×\(height))"
        }
    }
}
