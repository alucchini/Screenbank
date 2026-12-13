import CoreGraphics
import Foundation

/// PDF d'un flow ou d'une session : page de titre, puis un écran par page ou une grille (A4 paysage).
public enum PDFExporter {
    public enum Layout: Sendable, Equatable {
        case onePerPage
        case grid(columns: Int)
    }

    static let margin = 36.0
    static let a4Landscape = CGSize(width: 842, height: 595)

    public static func pdf(_ session: ExportSession, layout: Layout) -> Data? {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: nil, [kCGPDFContextTitle as String: session.title] as CFDictionary)
        else { return nil }
        titlePage(session, in: context)
        for flow in session.flows {
            switch layout {
            case .onePerPage: onePerPage(flow, in: context)
            case .grid(let columns): grid(flow, columns: max(1, columns), in: context)
            }
        }
        context.closePDF()
        return data as Data
    }

    private static func titlePage(_ session: ExportSession, in context: CGContext) {
        let size = a4Landscape
        begin(size, context)
        let black = CGColor(gray: 0.1, alpha: 1)
        let gray = CGColor(gray: 0.45, alpha: 1)
        Drawing.text(session.appName, size: 36, color: black, x: 60, top: 180, pageHeight: size.height, bold: true, in: context)
        let lines = [
            session.appVersion.map { "Version \($0)" },
            session.date.formatted(date: .long, time: .shortened),
            [session.deviceName, session.deviceModel].compactMap { $0 }.joined(separator: " · "),
            session.flows.map(\.name).joined(separator: " · "),
        ].compactMap { $0 }.filter { !$0.isEmpty }
        for (index, line) in lines.enumerated() {
            Drawing.text(line, size: 16, color: gray, x: 60, top: 240 + Double(index) * 26, pageHeight: size.height, in: context)
        }
        context.endPDFPage()
    }

    /// Page à la taille de l'écran en points, avec une légende dessous.
    private static func onePerPage(_ flow: ExportFlow, in context: CGContext) {
        for screen in flow.screens {
            guard let image = Drawing.image(at: screen.url) else { continue }
            let scale = Drawing.screenScale(width: image.width, height: image.height)
            let imageSize = CGSize(width: Double(image.width) / scale, height: Double(image.height) / scale)
            let size = CGSize(width: imageSize.width + 2 * margin, height: imageSize.height + 2 * margin + 28)
            begin(size, context)
            Drawing.draw(image, in: CGRect(origin: CGPoint(x: margin, y: margin), size: imageSize), pageHeight: size.height, context: context)
            Drawing.text("\(flow.name) · \(screen.title)", size: 11, color: CGColor(gray: 0.4, alpha: 1), x: margin,
                         top: margin + imageSize.height + 10, pageHeight: size.height, maxWidth: imageSize.width, in: context)
            context.endPDFPage()
        }
    }

    /// A4 paysage : titre du flow, puis `columns` écrans par ligne, autant de lignes que la page en contient.
    private static func grid(_ flow: ExportFlow, columns: Int, in context: CGContext) {
        let size = a4Landscape
        let spacing = 18.0
        let titleHeight = 30.0
        let captionHeight = 18.0
        let cellWidth = (size.width - 2 * margin - Double(columns - 1) * spacing) / Double(columns)
        let images = flow.screens.compactMap { screen in Drawing.image(at: screen.url).map { (screen, $0) } }
        let aspect = images.map { Double($0.1.height) / Double(max(1, $0.1.width)) }.max() ?? 2.17
        let available = size.height - 2 * margin - titleHeight
        let cellHeight = min(cellWidth * aspect, available - captionHeight)
        let rows = max(1, Int((available + spacing) / (cellHeight + captionHeight + spacing)))
        let perPage = rows * columns

        for start in stride(from: 0, to: images.count, by: perPage) {
            begin(size, context)
            Drawing.text(flow.name, size: 16, color: CGColor(gray: 0.1, alpha: 1), x: margin, top: margin,
                         pageHeight: size.height, bold: true, in: context)
            for (offset, (screen, image)) in images[start..<min(images.count, start + perPage)].enumerated() {
                let column = offset % columns
                let row = offset / columns
                let box = CGRect(
                    x: margin + Double(column) * (cellWidth + spacing),
                    y: margin + titleHeight + Double(row) * (cellHeight + captionHeight + spacing),
                    width: cellWidth, height: cellHeight)
                let fit = min(box.width / Double(image.width), box.height / Double(image.height))
                let frame = CGRect(x: box.minX, y: box.minY, width: Double(image.width) * fit, height: Double(image.height) * fit)
                Drawing.draw(image, in: frame, pageHeight: size.height, context: context)
                Drawing.text(screen.title, size: 9, color: CGColor(gray: 0.4, alpha: 1), x: box.minX, top: frame.maxY + 4,
                             pageHeight: size.height, maxWidth: cellWidth, in: context)
            }
            context.endPDFPage()
        }
    }

    private static func begin(_ size: CGSize, _ context: CGContext) {
        var box = CGRect(origin: .zero, size: size)
        let boxData = Data(bytes: &box, count: MemoryLayout<CGRect>.size)
        context.beginPDFPage([kCGPDFContextMediaBox as String: boxData] as CFDictionary)
    }
}
