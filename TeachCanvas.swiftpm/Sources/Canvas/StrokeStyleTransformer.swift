import Foundation
import CoreGraphics
import PencilKit

/// Converts the last finished PKStroke into crisp evenly-spaced Dashed or Dotted PKStrokes
/// along its arc length (works on both freehand strokes and Draw-and-Hold shapes).
enum StrokeStyleTransformer {

    static func applyLineStyle(_ style: StrokeLineStyle, toLastStrokeIn drawing: PKDrawing) -> PKDrawing? {
        guard style != .solid, let lastStroke = drawing.strokes.last else { return nil }

        let transform = lastStroke.transform
        var sampled: [(point: CGPoint, size: CGSize)] = []
        for pt in lastStroke.path.interpolatedPoints(by: .distance(2.5)) {
            sampled.append((pt.location.applying(transform), pt.size))
        }
        guard sampled.count >= 3 else { return nil }

        let avgWidth = max(2.0, sampled.map(\.size.width).reduce(0, +) / CGFloat(sampled.count))
        let dashLength: CGFloat
        let gapLength: CGFloat

        switch style {
        case .solid:
            return nil
        case .dashed:
            dashLength = max(14.0, avgWidth * 3.4)
            gapLength = max(10.0, avgWidth * 2.4)
        case .dotted:
            dashLength = max(1.8, avgWidth * 0.45)
            gapLength = max(10.0, avgWidth * 2.5)
        }

        var outputStrokes: [PKStroke] = []
        var currentSegment: [(point: CGPoint, size: CGSize)] = []
        var inDash = true
        var distInPhase: CGFloat = 0

        currentSegment.append(sampled[0])

        for i in 1..<sampled.count {
            let prev = sampled[i - 1]
            let curr = sampled[i]
            let stepDist = hypot(curr.point.x - prev.point.x, curr.point.y - prev.point.y)
            distInPhase += stepDist

            if inDash {
                currentSegment.append(curr)
                if distInPhase >= dashLength {
                    if let stroke = buildStroke(from: currentSegment, ink: lastStroke.ink) {
                        outputStrokes.append(stroke)
                    }
                    currentSegment = []
                    inDash = false
                    distInPhase = 0
                }
            } else {
                if distInPhase >= gapLength {
                    inDash = true
                    distInPhase = 0
                    currentSegment = [curr]
                }
            }
        }

        if inDash && !currentSegment.isEmpty {
            if let stroke = buildStroke(from: currentSegment, ink: lastStroke.ink) {
                outputStrokes.append(stroke)
            }
        }

        guard !outputStrokes.isEmpty else { return nil }
        var newStrokes = Array(drawing.strokes.dropLast())
        newStrokes.append(contentsOf: outputStrokes)
        return PKDrawing(strokes: newStrokes)
    }

    private static func buildStroke(from pts: [(point: CGPoint, size: CGSize)], ink: PKInk) -> PKStroke? {
        guard !pts.isEmpty else { return nil }
        var finalPts = pts
        if finalPts.count == 1 {
            // PKStroke needs at least 2 control points for a clean crisp dot
            let p = finalPts[0]
            finalPts.append((CGPoint(x: p.point.x + 0.6, y: p.point.y + 0.6), p.size))
        }
        let controls: [PKStrokePoint] = finalPts.enumerated().map { idx, item in
            PKStrokePoint(
                location: item.point,
                timeOffset: TimeInterval(idx) * 0.002,
                size: item.size,
                opacity: 1.0,
                force: 1.0,
                azimuth: 0,
                altitude: .pi / 2
            )
        }
        let path = PKStrokePath(controlPoints: controls, creationDate: Date())
        return PKStroke(ink: ink, path: path)
    }
}

// EOF: StrokeStyleTransformer.swift (TeachCanvas v1.3.0)
