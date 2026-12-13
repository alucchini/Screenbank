import Foundation

/// Modèle d'iPhone corrigé à la main, mémorisé par nom d'appareil.
enum DeviceModels {
    private static let key = "deviceModels"

    static func model(for deviceName: String) -> String? {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: String])?[deviceName]
    }

    static func remember(_ model: String?, for deviceName: String) {
        var models = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        models[deviceName] = model
        UserDefaults.standard.set(models, forKey: key)
    }
}
