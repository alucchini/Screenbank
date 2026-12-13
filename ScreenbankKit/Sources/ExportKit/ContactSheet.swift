import CoreGraphics
import Foundation

/// Planche d'un flow : les écrans côte à côte, même hauteur, dans l'ordre (PNG).
public enum ContactSheet {
    public enum Background: String, CaseIterable, Sendable {
        case white, black, transparent
    }

    public enum Captions: String, CaseIterable, Sendable {
        case none, number, numberAndName
    }

    public struct Options: Sendable {
        /// 1, 0,5 ou 0,25 de la résolution native.
        public var scale: Double = 0.5
        /// Retour à la ligne au-delà de ce nombre d'écrans.
        public var maxColumns = 10
        public var spacing: Double = 80
        public var margin: Double = 120
        public var background = Background.white
        public var captions = Captions.numberAndName
        public var showsTitle = true

        public init() {}
    }

    /// Plus grand côté accepté : au-delà, l'échelle est réduite automatiquement.
    public static let maximumSide = 32_000.0

    /// Image de la planche, et l'échelle réellement utilisée (réduite si la planche dépassait 32 000 px).
    public static func render(_ flow: ExportFlow, title: String, options: Options) -> (image: CGImage, scale: Double)? {
        let images = flow.screens.compactMap { screen in Drawing.image(at: screen.url).map { (screen, $0) } }
        guard !images.isEmpty else { return nil }
        var options = options
        var layout = Layout(images: images.map(\.1), options: options)
        // Seules les images rétrécissent avec l'échelle (pas les marges) : quelques essais suffisent.
        for _ in 0..<10 where max(layout.width, layout.height) > maximumSide {
            options.scale *= min(0.95, maximumSide / max(layout.width, layout.height))
            layout = Layout(images: images.map(\.1), options: options)
        }
        guard max(layout.width, layout.height) <= maximumSide else { return nil }

        guard let context = CGContext(
            data: nil, width: Int(layout.width), height: Int(layout.height), bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        let height = layout.height
        switch options.background {
        case .white: context.setFillColor(CGColor(gray: 1, alpha: 1))
        case .black: context.setFillColor(CGColor(gray: 0, alpha: 1))
        case .transparent: context.setFillColor(CGColor(gray: 0, alpha: 0))
        }
        context.fill(CGRect(x: 0, y: 0, width: layout.width, height: height))
        let textColor = options.background == .white ? CGColor(gray: 0.15, alpha: 1) : CGColor(gray: 0.9, alpha: 1)
        let captionColor = options.background == .white ? CGColor(gray: 0.45, alpha: 1) : CGColor(gray: 0.7, alpha: 1)

        if options.showsTitle {
            Drawing.text(title, size: layout.titleSize, color: textColor, x: options.margin, top: options.margin,
                         pageHeight: height, bold: true, in: context)
        }
        for (index, (screen, image)) in images.enumerated() {
            let frame = layout.frame(at: index, image: image)
            Drawing.draw(image, in: frame, pageHeight: height, context: context)
            let caption: String? = switch options.captions {
            case .none: nil
            case .number: String(screen.title.prefix { $0.isNumber })
            case .numberAndName: screen.title
            }
            if let caption {
                Drawing.text(caption, size: layout.captionSize, color: captionColor, x: frame.minX,
                             top: frame.maxY + layout.captionSize * 0.5, pageHeight: height,
                             maxWidth: layout.columnWidth, in: context)
            }
        }
        return context.makeImage().map { ($0, options.scale) }
    }

    public static func png(_ flow: ExportFlow, title: String, options: Options) -> Data? {
        render(flow, title: title, options: options).flatMap { Drawing.png($0.image) }
    }

    /// Géométrie de la planche (en pixels, depuis le haut).
    struct Layout {
        let options: Options
        let rowHeight: Double
        let columnWidth: Double
        let columns: Int
        let rows: Int
        let captionSize: Double
        let titleSize: Double
        let header: Double
        let width: Double
        let height: Double

        init(images: [CGImage], options: Options) {
            let rowHeight = Double(images.map(\.height).max() ?? 0) * options.scale
            let columnWidth = images.map { Double($0.width) * rowHeight / Double(max(1, $0.height)) }.max() ?? 0
            let columns = max(1, min(images.count, options.maxColumns))
            let rows = (images.count + columns - 1) / columns
            let captionSize = max(14, 56 * options.scale)
            let header = options.showsTitle ? captionSize * 4 : 0
            let captionBlock = options.captions == .none ? 0 : captionSize * 2
            self.options = options
            self.rowHeight = rowHeight
            self.columnWidth = columnWidth
            self.columns = columns
            self.rows = rows
            self.captionSize = captionSize
            titleSize = captionSize * 2
            self.header = header
            width = (2 * options.margin + Double(columns) * columnWidth + Double(columns - 1) * options.spacing).rounded(.up)
            height = (2 * options.margin + header + Double(rows) * (rowHeight + captionBlock)
                + Double(rows - 1) * options.spacing).rounded(.up)
        }

        func frame(at index: Int, image: CGImage) -> CGRect {
            let captionBlock = options.captions == .none ? 0 : captionSize * 2
            let column = index % columns
            let row = index / columns
            let imageWidth = Double(image.width) * rowHeight / Double(max(1, image.height))
            return CGRect(
                x: options.margin + Double(column) * (columnWidth + options.spacing),
                y: options.margin + header + Double(row) * (rowHeight + captionBlock + options.spacing),
                width: imageWidth, height: rowHeight)
        }
    }
}
