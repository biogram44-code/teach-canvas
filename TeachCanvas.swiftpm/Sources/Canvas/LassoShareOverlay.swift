import SwiftUI
import UIKit

/// Freeform "Lasso & Share" overlay: circle any area of the canvas to crop
/// ink + template/PDF + images and open the iPad Share Sheet (WhatsApp / AirDrop).
struct LassoShareOverlay: View {
    @ObservedObject var store: LibraryStore
    @ObservedObject var controller: CanvasController
    let page: PageItem
    let onCapturedImage: (UIImage) -> Void

    @State private var screenPoints: [CGPoint] = []

    var body: some View {
        ZStack(alignment: .top) {
            Canvas { context, _ in
                guard screenPoints.count >= 2 else { return }
                var path = Path()
                path.move(to: screenPoints[0])
                for pt in screenPoints.dropFirst() {
                    path.addLine(to: pt)
                }
                path.closeSubpath()

                context.fill(path, with: .color(Color.indigo.opacity(0.10)))
                context.stroke(
                    path,
                    with: .color(Color.indigo),
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round, dash: [8, 6])
                )
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 4)
                    .onChanged { value in
                        screenPoints.append(value.location)
                    }
                    .onEnded { _ in
                        captureSelection()
                        screenPoints = []
                    }
            )

            // Subtle helper pill so the user knows Lasso & Share is active
            HStack(spacing: 8) {
                Image(systemName: "crop")
                Text("Circle any area to snap & share via WhatsApp or AirDrop")
                    .font(.subheadline.weight(.medium))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
            .shadow(radius: 4)
            .padding(.top, 14)
            .allowsHitTesting(false)
        }
    }

    private func captureSelection() {
        guard screenPoints.count >= 5 else { return }
        let pagePoints = controller.convertOverlayPointsToPage(screenPoints)

        let pageBounds = CGRect(origin: .zero, size: page.pageSize)
        var minX = CGFloat.greatestFiniteMagnitude
        var minY = CGFloat.greatestFiniteMagnitude
        var maxX = -CGFloat.greatestFiniteMagnitude
        var maxY = -CGFloat.greatestFiniteMagnitude

        for pt in pagePoints {
            minX = min(minX, pt.x)
            minY = min(minY, pt.y)
            maxX = max(maxX, pt.x)
            maxY = max(maxY, pt.y)
        }

        let padding: CGFloat = 14
        let rawCrop = CGRect(
            x: minX - padding,
            y: minY - padding,
            width: (maxX - minX) + padding * 2,
            height: (maxY - minY) + padding * 2
        ).intersection(pageBounds)

        guard rawCrop.width >= 24, rawCrop.height >= 24 else { return }

        let drawing = store.loadDrawing(for: page.id)
        let fullImage = PageRenderer.renderCompositeImage(page: page, drawing: drawing, store: store, scale: 2.0)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = true
        let cropped = UIGraphicsImageRenderer(size: rawCrop.size, format: format).image { _ in
            fullImage.draw(at: CGPoint(x: -rawCrop.origin.x, y: -rawCrop.origin.y))
        }

        onCapturedImage(cropped)
    }
}

// EOF: LassoShareOverlay.swift (TeachCanvas v1.0.0)
