import SwiftUI
import UIKit
import PencilKit

/// Full Goodnotes-style Lasso overlay over PencilKit strokes:
/// - Draw a loop to select strokes (or any page region for Screenshot & Share)
/// - Drag to move selected strokes
/// - Drag bottom-right handle to resize selected strokes
/// - Action bar: Screenshot & Share (AirDrop/WhatsApp), Copy, Cut, Duplicate, Color, Delete
/// - Paste button when clipboard has copied strokes (works across pages & notebooks!)
struct GoodnotesLassoOverlay: View {
    @ObservedObject var store: LibraryStore
    @ObservedObject var controller: CanvasController
    let page: PageItem
    let onCapturedImage: (UIImage) -> Void

    @State private var lassoScreenPoints: [CGPoint] = []
    @State private var selectedStrokeIndices: Set<Int> = []
    @State private var selectionPageRect: CGRect? = nil

    // Live drag/resize state
    @State private var dragStartPageRect: CGRect? = nil
    @State private var dragStartDrawing: PKDrawing? = nil
    @State private var showRecolorPopover: Bool = false
    @State private var customRecolor: Color = .blue

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .top) {
                // Freeform lasso drawing surface
                Canvas { context, _ in
                    guard lassoScreenPoints.count >= 2 else { return }
                    var path = Path()
                    path.move(to: lassoScreenPoints[0])
                    for pt in lassoScreenPoints.dropFirst() {
                        path.addLine(to: pt)
                    }
                    path.closeSubpath()

                    context.fill(path, with: .color(Color.indigo.opacity(0.10)))
                    context.stroke(
                        path,
                        with: .color(Color.indigo),
                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round, dash: [7, 5])
                    )
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 4)
                        .onChanged { value in
                            if selectionPageRect != nil {
                                clearSelection()
                            }
                            lassoScreenPoints.append(value.location)
                        }
                        .onEnded { _ in
                            finalizeLassoSelection()
                            lassoScreenPoints = []
                        }
                )

                // Active selection box + Move/Resize + Floating Action Bar
                if let pageRect = selectionPageRect {
                    let screenRect = controller.convertPageRectToOverlay(pageRect)
                    let clampedBox = CGRect(
                        x: screenRect.minX,
                        y: screenRect.minY,
                        width: max(44, screenRect.width),
                        height: max(44, screenRect.height)
                    )

                    // Dashed selection frame (drag to move strokes)
                    ZStack(alignment: .bottomTrailing) {
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.indigo.opacity(0.06))
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(Color.indigo, style: StrokeStyle(lineWidth: 2, dash: [6, 4]))
                            )
                            .contentShape(Rectangle())
                            .gesture(
                                DragGesture(minimumDistance: 2)
                                    .onChanged { value in
                                        guard !selectedStrokeIndices.isEmpty else { return }
                                        applyLiveMove(translationInOverlay: value.translation)
                                    }
                                    .onEnded { _ in
                                        commitTransformSession()
                                    }
                            )

                        // Bottom-right Resize Handle
                        if !selectedStrokeIndices.isEmpty {
                            Circle()
                                .fill(Color.indigo)
                                .frame(width: 24, height: 24)
                                .overlay(
                                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundColor(.white)
                                )
                                .overlay(Circle().stroke(Color.white, lineWidth: 2))
                                .offset(x: 10, y: 10)
                                .gesture(
                                    DragGesture(minimumDistance: 2)
                                        .onChanged { value in
                                            applyLiveResize(translationInOverlay: value.translation)
                                        }
                                        .onEnded { _ in
                                            commitTransformSession()
                                        }
                                )
                        }
                    }
                    .frame(width: clampedBox.width, height: clampedBox.height)
                    .position(x: clampedBox.midX, y: clampedBox.midY)

                    // Floating Goodnotes-style Action Bar
                    let barY = max(44, clampedBox.minY - 34)
                    let barX = min(max(clampedBox.midX, 200), max(200, geo.size.width - 200))
                    selectionActionBar
                        .position(x: barX, y: barY)
                }

                // Top helper / Paste pill when nothing is selected
                if selectionPageRect == nil {
                    HStack(spacing: 10) {
                        Image(systemName: "lasso")
                        Text("Circle ink or any area to edit or screenshot")
                            .font(.caption.weight(.medium))

                        if !store.copiedStrokes.isEmpty {
                            Divider().frame(height: 14)
                            Button {
                                pasteCopiedStrokes()
                            } label: {
                                Label("Paste (\(store.copiedStrokes.count))", systemImage: "doc.on.clipboard")
                                    .font(.caption.weight(.semibold))
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.mini)
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .shadow(radius: 4)
                    .padding(.top, 12)
                }
            }
        }
    }

    // MARK: - Floating Action Bar

    private var selectionActionBar: some View {
        HStack(spacing: 6) {
            actionButton(title: "Screenshot", icon: "camera.viewfinder", tint: .indigo) {
                takeScreenshotAndShare()
            }

            if !selectedStrokeIndices.isEmpty {
                Divider().frame(height: 18)

                actionButton(title: "Copy", icon: "doc.on.doc") {
                    copySelectedStrokes()
                }
                actionButton(title: "Cut", icon: "scissors") {
                    cutSelectedStrokes()
                }
                actionButton(title: "Duplicate", icon: "plus.square.on.square") {
                    duplicateSelectedStrokes()
                }

                Button {
                    showRecolorPopover.toggle()
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: "paintpalette")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Color")
                            .font(.system(size: 9, weight: .medium))
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showRecolorPopover) {
                    recolorPopoverContent
                }

                actionButton(title: "Delete", icon: "trash", tint: .red) {
                    deleteSelectedStrokes()
                }
            }

            Divider().frame(height: 18)

            Button {
                clearSelection()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 16))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
        .shadow(color: .black.opacity(0.18), radius: 8, y: 3)
    }

    private func actionButton(title: String, icon: String, tint: Color = .primary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                Text(title)
                    .font(.system(size: 9, weight: .medium))
            }
            .foregroundColor(tint)
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }

    private var recolorPopoverContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Change Stroke Color")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)

            LazyVGrid(columns: Array(repeating: GridItem(.fixed(28), spacing: 8), count: 6), spacing: 8) {
                ForEach(Array(store.paletteColors.enumerated()), id: \.offset) { _, swatch in
                    Button {
                        recolorSelectedStrokes(to: swatch.uiColor)
                        showRecolorPopover = false
                    } label: {
                        Circle()
                            .fill(swatch.swiftUIColor)
                            .frame(width: 26, height: 26)
                            .overlay(Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider()

            HStack {
                ColorPicker("Custom Color", selection: $customRecolor, supportsOpacity: false)
                    .font(.caption)
                Button("Apply") {
                    recolorSelectedStrokes(to: UIColor(customRecolor))
                    showRecolorPopover = false
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.mini)
            }
        }
        .padding(14)
        .frame(width: 240)
    }

    // MARK: - Selection Geometry

    private func clearSelection() {
        selectedStrokeIndices = []
        selectionPageRect = nil
        dragStartPageRect = nil
        dragStartDrawing = nil
    }

    private func finalizeLassoSelection() {
        guard lassoScreenPoints.count >= 5 else { return }
        let pagePoly = controller.convertOverlayPointsToPage(lassoScreenPoints)
        let polyBounds = boundingRect(of: pagePoly).intersection(CGRect(origin: .zero, size: page.pageSize))
        guard polyBounds.width >= 16, polyBounds.height >= 16 else { return }

        let drawing = store.loadDrawing(for: page.id)
        var hitIndices: Set<Int> = []
        var unionRect = CGRect.null

        for (idx, stroke) in drawing.strokes.enumerated() {
            if !stroke.renderBounds.intersects(polyBounds) { continue }
            if strokeIntersectsPolygon(stroke: stroke, polygon: pagePoly) {
                hitIndices.insert(idx)
                unionRect = unionRect.union(stroke.renderBounds)
            }
        }

        selectedStrokeIndices = hitIndices
        if !hitIndices.isEmpty && !unionRect.isNull {
            selectionPageRect = unionRect.insetBy(dx: -8, dy: -8)
        } else {
            // Allow screenshot & share of PDFs / images / textboxes even with no strokes inside
            selectionPageRect = polyBounds
        }
    }

    private func strokeIntersectsPolygon(stroke: PKStroke, polygon: [CGPoint]) -> Bool {
        let transform = stroke.transform
        var insideCount = 0
        var total = 0
        for pt in stroke.path.interpolatedPoints(by: .distance(10.0)) {
            total += 1
            let p = pt.location.applying(transform)
            if pointInPolygon(p, polygon: polygon) {
                insideCount += 1
                if insideCount >= 2 { return true }
            }
        }
        return total > 0 && insideCount > 0
    }

    private func pointInPolygon(_ point: CGPoint, polygon: [CGPoint]) -> Bool {
        guard polygon.count >= 3 else { return false }
        var inside = false
        var j = polygon.count - 1
        for i in 0..<polygon.count {
            let pi = polygon[i]
            let pj = polygon[j]
            if ((pi.y > point.y) != (pj.y > point.y)) {
                let denom = (pj.y - pi.y)
                if abs(denom) > 0.0001 {
                    let xIntersect = (pj.x - pi.x) * (point.y - pi.y) / denom + pi.x
                    if point.x < xIntersect {
                        inside.toggle()
                    }
                }
            }
            j = i
        }
        return inside
    }

    private func boundingRect(of pts: [CGPoint]) -> CGRect {
        var minX = CGFloat.greatestFiniteMagnitude
        var minY = CGFloat.greatestFiniteMagnitude
        var maxX = -CGFloat.greatestFiniteMagnitude
        var maxY = -CGFloat.greatestFiniteMagnitude
        for p in pts {
            minX = min(minX, p.x); minY = min(minY, p.y)
            maxX = max(maxX, p.x); maxY = max(maxY, p.y)
        }
        return CGRect(x: minX, y: minY, width: max(0, maxX - minX), height: max(0, maxY - minY))
    }

    // MARK: - Move & Resize Selected Strokes

    private func applyLiveMove(translationInOverlay: CGSize) {
        if dragStartDrawing == nil {
            dragStartDrawing = store.loadDrawing(for: page.id)
            dragStartPageRect = selectionPageRect
        }
        guard let baseDrawing = dragStartDrawing,
              let baseRect = dragStartPageRect else { return }

        let zoom = max(controller.currentZoomScale, 0.1)
        let dx = translationInOverlay.width / zoom
        let dy = translationInOverlay.height / zoom
        let moveTransform = CGAffineTransform(translationX: dx, y: dy)

        var strokes = baseDrawing.strokes
        for idx in selectedStrokeIndices where strokes.indices.contains(idx) {
            var s = strokes[idx]
            s.transform = s.transform.concatenating(moveTransform)
            strokes[idx] = s
        }

        let updated = PKDrawing(strokes: strokes)
        store.saveDrawing(updated, for: page.id, bumpRevision: true)
        selectionPageRect = baseRect.offsetBy(dx: dx, dy: dy)
    }

    private func applyLiveResize(translationInOverlay: CGSize) {
        if dragStartDrawing == nil {
            dragStartDrawing = store.loadDrawing(for: page.id)
            dragStartPageRect = selectionPageRect
        }
        guard let baseDrawing = dragStartDrawing,
              let baseRect = dragStartPageRect,
              baseRect.width > 10, baseRect.height > 10 else { return }

        let zoom = max(controller.currentZoomScale, 0.1)
        let dx = translationInOverlay.width / zoom
        let dy = translationInOverlay.height / zoom

        let newW = max(36, baseRect.width + dx)
        let newH = max(36, baseRect.height + dy)
        let sx = newW / baseRect.width
        let sy = newH / baseRect.height

        let anchor = baseRect.origin
        let scaleAroundAnchor = CGAffineTransform(translationX: -anchor.x, y: -anchor.y)
            .concatenating(CGAffineTransform(scaleX: sx, y: sy))
            .concatenating(CGAffineTransform(translationX: anchor.x, y: anchor.y))

        var strokes = baseDrawing.strokes
        for idx in selectedStrokeIndices where strokes.indices.contains(idx) {
            var s = strokes[idx]
            s.transform = s.transform.concatenating(scaleAroundAnchor)
            strokes[idx] = s
        }

        let updated = PKDrawing(strokes: strokes)
        store.saveDrawing(updated, for: page.id, bumpRevision: true)
        selectionPageRect = CGRect(x: anchor.x, y: anchor.y, width: newW, height: newH)
    }

    private func commitTransformSession() {
        dragStartDrawing = nil
        dragStartPageRect = nil
    }

    // MARK: - Actions (Screenshot, Copy, Cut, Paste, Duplicate, Recolor, Delete)

    private func takeScreenshotAndShare() {
        guard let rect = selectionPageRect else { return }
        let pageBounds = CGRect(origin: .zero, size: page.pageSize)
        let cropRect = rect.insetBy(dx: -8, dy: -8).intersection(pageBounds)
        guard cropRect.width >= 16, cropRect.height >= 16 else { return }

        let drawing = store.loadDrawing(for: page.id)
        let fullImage = PageRenderer.renderCompositeImage(page: page, drawing: drawing, store: store, scale: 2.0)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 2.0
        format.opaque = true
        let cropped = UIGraphicsImageRenderer(size: cropRect.size, format: format).image { _ in
            fullImage.draw(at: CGPoint(x: -cropRect.origin.x, y: -cropRect.origin.y))
        }

        clearSelection()
        onCapturedImage(cropped)
    }

    private func copySelectedStrokes() {
        let drawing = store.loadDrawing(for: page.id)
        let picked = selectedStrokeIndices.sorted().compactMap { idx -> PKStroke? in
            drawing.strokes.indices.contains(idx) ? drawing.strokes[idx] : nil
        }
        store.copiedStrokes = picked
    }

    private func cutSelectedStrokes() {
        copySelectedStrokes()
        deleteSelectedStrokes()
    }

    private func pasteCopiedStrokes() {
        guard !store.copiedStrokes.isEmpty else { return }
        let drawing = store.loadDrawing(for: page.id)
        var strokes = drawing.strokes
        let startIndex = strokes.count

        let offset = CGAffineTransform(translationX: 28, y: 28)
        var unionRect = CGRect.null
        var newIndices: Set<Int> = []

        for (i, stroke) in store.copiedStrokes.enumerated() {
            var copy = stroke
            copy.transform = copy.transform.concatenating(offset)
            strokes.append(copy)
            newIndices.insert(startIndex + i)
            unionRect = unionRect.union(copy.renderBounds)
        }

        store.saveDrawing(PKDrawing(strokes: strokes), for: page.id, bumpRevision: true)
        selectedStrokeIndices = newIndices
        if !unionRect.isNull {
            selectionPageRect = unionRect.insetBy(dx: -8, dy: -8)
        }
    }

    private func duplicateSelectedStrokes() {
        let drawing = store.loadDrawing(for: page.id)
        var strokes = drawing.strokes
        let startIndex = strokes.count
        let offset = CGAffineTransform(translationX: 32, y: 32)

        var newIndices: Set<Int> = []
        var unionRect = CGRect.null

        for (i, idx) in selectedStrokeIndices.sorted().enumerated() where drawing.strokes.indices.contains(idx) {
            var copy = drawing.strokes[idx]
            copy.transform = copy.transform.concatenating(offset)
            strokes.append(copy)
            newIndices.insert(startIndex + i)
            unionRect = unionRect.union(copy.renderBounds)
        }

        store.saveDrawing(PKDrawing(strokes: strokes), for: page.id, bumpRevision: true)
        selectedStrokeIndices = newIndices
        if !unionRect.isNull {
            selectionPageRect = unionRect.insetBy(dx: -8, dy: -8)
        }
    }

    private func recolorSelectedStrokes(to color: UIColor) {
        let drawing = store.loadDrawing(for: page.id)
        var strokes = drawing.strokes

        for idx in selectedStrokeIndices where strokes.indices.contains(idx) {
            let old = strokes[idx]
            let newColor: UIColor = old.ink.inkType == .marker && old.ink.color.cgColor.alpha < 0.6
                ? color.withAlphaComponent(0.32)
                : color
            let newInk = PKInk(old.ink.inkType, color: newColor)
            let updated = PKStroke(ink: newInk, path: old.path, transform: old.transform, mask: old.mask)
            strokes[idx] = updated
        }

        store.saveDrawing(PKDrawing(strokes: strokes), for: page.id, bumpRevision: true)
    }

    private func deleteSelectedStrokes() {
        let drawing = store.loadDrawing(for: page.id)
        var remaining: [PKStroke] = []
        for (idx, stroke) in drawing.strokes.enumerated() where !selectedStrokeIndices.contains(idx) {
            remaining.append(stroke)
        }
        store.saveDrawing(PKDrawing(strokes: remaining), for: page.id, bumpRevision: true)
        clearSelection()
    }
}

// EOF: LassoShareOverlay.swift (TeachCanvas v1.2.0)
