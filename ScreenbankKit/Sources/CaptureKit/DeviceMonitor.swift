import AVFoundation
import CoreMediaIO

/// Un iPhone exposé comme caméra.
public struct CaptureDeviceInfo: Identifiable, Hashable, Sendable {
    /// `uniqueID` AVFoundation.
    public let id: String
    /// Nom de l'appareil (« iPhone de … »).
    public let name: String
}

public enum DeviceMonitor {
    /// Liste des iPhones branchés, republiée à chaque changement.
    public static func devices() -> AsyncStream<[CaptureDeviceInfo]> {
        allowScreenCaptureDevices()
        return AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                // ponytail: scrutation toutes les 0,5 s, suffisante pour un branchement à la main.
                // Passer au KVO sur `devices` si la latence devient gênante.
                let discovery = AVCaptureDevice.DiscoverySession(
                    deviceTypes: [.external], mediaType: .muxed, position: .unspecified)
                var last: [CaptureDeviceInfo]?
                while !Task.isCancelled {
                    let current = discovery.devices.map { CaptureDeviceInfo(id: $0.uniqueID, name: $0.localizedName) }
                    if current != last {
                        log.notice("Appareils : \(current.map(\.name), privacy: .public)")
                        continuation.yield(current)
                        last = current
                    }
                    try? await Task.sleep(for: .milliseconds(500))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Demande à CoreMediaIO d'exposer l'écran des iPhones branchés comme une caméra (comme QuickTime).
    private static func allowScreenCaptureDevices() {
        var address = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyAllowScreenCaptureDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
        var allow: UInt32 = 1
        let status = CMIOObjectSetPropertyData(
            CMIOObjectID(kCMIOObjectSystemObject), &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &allow)
        if status != 0 { log.error("CoreMediaIO a refusé d'exposer les iPhones (code \(status))") }
    }
}
