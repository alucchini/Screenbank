import DetectionKit
import SwiftUI

/// Zones ignorées par la détection, dessinées par-dessus l'aperçu. En mode dessin, glisser crée une zone.
struct ZoneOverlay: View {
    @Bindable var model: CaptureModel
    /// Taille de l'image de l'iPhone, pour retrouver où elle est affichée (aspect fit).
    let imageSize: CGSize
    @State private var draft: CGRect?

    var body: some View {
        GeometryReader { geometry in
            let frame = fittedFrame(in: geometry.size)
            ZStack(alignment: .topLeading) {
                Color.clear
                if model.ignoresStatusBar { zone(DetectionSettings.statusBarZone, in: frame) }
                if model.ignoresKeyboard { zone(DetectionSettings.keyboardZone, in: frame) }
                ForEach(Array(model.customZones.enumerated()), id: \.offset) { index, rect in
                    zone(rect, in: frame)
                        .overlay(alignment: .topTrailing) {
                            Button("Supprimer la zone", systemImage: "xmark.circle.fill") {
                                model.customZones.remove(at: index)
                            }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.plain)
                            .padding(4)
                        }
                }
                if let draft { zone(draft, in: frame) }
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in draft = normalized(from: value.startLocation, to: value.location, in: frame) }
                    .onEnded { _ in
                        if let draft, draft.width > 0.02, draft.height > 0.01 { model.customZones.append(draft) }
                        draft = nil
                        model.isDrawingZone = false
                    },
                including: model.isDrawingZone ? .all : .subviews)
        }
    }

    private func zone(_ rect: CGRect, in frame: CGRect) -> some View {
        Rectangle()
            .fill(.yellow.opacity(0.15))
            .strokeBorder(.yellow, style: StrokeStyle(lineWidth: 1, dash: [4]))
            .frame(width: rect.width * frame.width, height: rect.height * frame.height)
            .offset(x: frame.minX + rect.minX * frame.width, y: frame.minY + rect.minY * frame.height)
            .accessibilityLabel("Zone ignorée")
    }

    /// Rectangle où l'image est affichée dans la vue (aspect fit, centré).
    private func fittedFrame(in size: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return CGRect(origin: .zero, size: size) }
        let scale = min(size.width / imageSize.width, size.height / imageSize.height)
        let width = imageSize.width * scale
        let height = imageSize.height * scale
        return CGRect(x: (size.width - width) / 2, y: (size.height - height) / 2, width: width, height: height)
    }

    /// Rectangle normalisé 0–1 dans l'image, à partir de deux points de la vue.
    private func normalized(from start: CGPoint, to end: CGPoint, in frame: CGRect) -> CGRect {
        func clamp(_ value: Double) -> Double { min(1, max(0, value)) }
        let x0 = clamp((min(start.x, end.x) - frame.minX) / frame.width)
        let x1 = clamp((max(start.x, end.x) - frame.minX) / frame.width)
        let y0 = clamp((min(start.y, end.y) - frame.minY) / frame.height)
        let y1 = clamp((max(start.y, end.y) - frame.minY) / frame.height)
        return CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }
}
