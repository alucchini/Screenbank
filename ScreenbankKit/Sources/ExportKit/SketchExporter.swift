import CryptoKit
import Foundation

/// Fichier `.sketch` (format ouvert : ZIP de JSON + images), une page par flow, un artboard par écran.
/// Figma l'importe aussi : c'est l'export Figma (voir .claude/07-export.md).
public enum SketchExporter {
    /// Version du format visée : celle de Sketch 70, que Figma importe.
    static let formatVersion = 136
    static let appVersion = "70.3"
    static let build = 109_185

    public static func sketch(_ session: ExportSession) throws -> Data {
        var zip = ZipWriter()
        var pageReferences: [[String: Any]] = []
        var pagesAndArtboards: [String: Any] = [:]
        var storedImages = Set<String>()

        for flow in session.flows {
            let pageID = id()
            var artboards: [[String: Any]] = []
            var artboardNames: [String: Any] = [:]
            var x = 0.0
            for screen in flow.screens {
                let data = try Data(contentsOf: screen.url)
                let hash = Insecure.SHA1.hash(data: data).map { String(format: "%02x", $0) }.joined()
                let imagePath = "images/\(hash).png"
                if storedImages.insert(imagePath).inserted { zip.add(imagePath, data) }
                let scale = Drawing.screenScale(width: screen.width, height: screen.height)
                let width = Double(screen.width) / scale
                let height = Double(screen.height) / scale
                let artboardID = id()
                artboards.append(artboard(id: artboardID, name: screen.title, x: x, width: width, height: height, image: imagePath))
                artboardNames[artboardID] = ["name": screen.title]
                x += width + 100
            }
            let page = layer("page", id: pageID, name: flow.name, frame: rect(0, 0, 0, 0), extra: [
                "layers": artboards,
                "hasClickThrough": true,
                "groupLayout": ["_class": "MSImmutableFreeformGroupLayout"],
                "horizontalRulerData": ["_class": "rulerData", "base": 0, "guides": [Any]()],
                "verticalRulerData": ["_class": "rulerData", "base": 0, "guides": [Any]()],
                "includeInCloudUpload": true,
            ])
            zip.add("pages/\(pageID).json", try json(page))
            pageReferences.append(["_class": "MSJSONFileReference", "_ref_class": "MSImmutablePage", "_ref": "pages/\(pageID)"])
            pagesAndArtboards[pageID] = ["name": flow.name, "artboards": artboardNames]
        }

        let document: [String: Any] = [
            "_class": "document",
            "do_objectID": id(),
            "assets": [
                "_class": "assetCollection", "do_objectID": id(), "colorAssets": [Any](), "gradientAssets": [Any](),
                "images": [Any](), "colors": [Any](), "gradients": [Any](), "exportPresets": [Any](),
            ],
            "colorSpace": 1,
            "currentPageIndex": 0,
            "foreignLayerStyles": [Any](),
            "foreignSymbols": [Any](),
            "foreignTextStyles": [Any](),
            "foreignSwatches": [Any](),
            "layerStyles": ["_class": "sharedStyleContainer", "do_objectID": id(), "objects": [Any]()],
            "layerTextStyles": ["_class": "sharedTextStyleContainer", "do_objectID": id(), "objects": [Any]()],
            "sharedSwatches": ["_class": "swatchContainer", "do_objectID": id(), "objects": [Any]()],
            "pages": pageReferences,
        ]
        let identity: [String: Any] = [
            "commit": "screenbank", "appVersion": appVersion, "build": build, "app": "com.bohemiancoding.sketch3",
            "compatibilityVersion": 99, "version": formatVersion, "variant": "NONAPPSTORE",
        ]
        var meta = identity
        meta["pagesAndArtboards"] = pagesAndArtboards
        meta["fonts"] = [Any]()
        meta["autosaved"] = 0
        meta["created"] = identity
        meta["saveHistory"] = ["NONAPPSTORE.\(build)"]

        zip.add("document.json", try json(document))
        zip.add("meta.json", try json(meta))
        zip.add("user.json", try json(["document": ["pageListHeight": 85, "pageListCollapsed": 0]]))
        return zip.finish()
    }

    // MARK: Calques

    private static func artboard(id: String, name: String, x: Double, width: Double, height: Double, image: String) -> [String: Any] {
        let bitmap = layer("bitmap", id: Self.id(), name: name, frame: rect(0, 0, width, height, proportional: true), extra: [
            "clippingMask": "{{0, 0}, {1, 1}}",
            "fillReplacesImage": false,
            "image": ["_class": "MSJSONFileReference", "_ref_class": "MSImageData", "_ref": image],
            "intendedDPI": 72,
        ])
        return layer("artboard", id: id, name: name, frame: rect(x, 0, width, height), extra: [
            "layers": [bitmap],
            "hasClickThrough": true,
            "groupLayout": ["_class": "MSImmutableFreeformGroupLayout"],
            "backgroundColor": ["_class": "color", "alpha": 1, "blue": 1, "green": 1, "red": 1],
            "hasBackgroundColor": false,
            "horizontalRulerData": ["_class": "rulerData", "base": 0, "guides": [Any]()],
            "verticalRulerData": ["_class": "rulerData", "base": 0, "guides": [Any]()],
            "includeBackgroundColorInExport": true,
            "includeInCloudUpload": true,
            "isFlowHome": false,
            "resizesContent": false,
            "presetDictionary": [String: Any](),
        ])
    }

    /// Champs communs à tous les calques, avec leurs valeurs par défaut.
    private static func layer(_ kind: String, id: String, name: String, frame: [String: Any], extra: [String: Any]) -> [String: Any] {
        var layer: [String: Any] = [
            "_class": kind,
            "do_objectID": id,
            "booleanOperation": -1,
            "exportOptions": [
                "_class": "exportOptions", "exportFormats": [Any](), "includedLayerIds": [Any](), "layerOptions": 0,
                "shouldTrim": false,
            ],
            "frame": frame,
            "isFixedToViewport": false,
            "isFlippedHorizontal": false,
            "isFlippedVertical": false,
            "isLocked": false,
            "isVisible": true,
            "layerListExpandedType": 0,
            "name": name,
            "nameIsFixed": true,
            "resizingConstraint": 63,
            "resizingType": 0,
            "rotation": 0,
            "shouldBreakMaskChain": false,
            "style": [
                "_class": "style", "do_objectID": Self.id(), "endMarkerType": 0, "miterLimit": 10, "startMarkerType": 0,
                "windingRule": 1,
                "colorControls": ["_class": "colorControls", "isEnabled": false, "brightness": 0, "contrast": 1, "hue": 0, "saturation": 1],
            ],
        ]
        layer.merge(extra) { _, new in new }
        return layer
    }

    private static func rect(_ x: Double, _ y: Double, _ width: Double, _ height: Double, proportional: Bool = false) -> [String: Any] {
        ["_class": "rect", "constrainProportions": proportional, "x": x, "y": y, "width": width, "height": height]
    }

    private static func id() -> String { UUID().uuidString }

    private static func json(_ object: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }
}
