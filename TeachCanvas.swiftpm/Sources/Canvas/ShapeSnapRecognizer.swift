import Foundation
import CoreGraphics
import PencilKit

/// Zero-lag post-stroke geometric shape recognizer.
/// Runs only after the user finishes a stroke when Shape mode is active,
/// snapping freehand strokes to crisp straight lines, ellipses/circles, triangles, or rectangles.
enum ShapeSnapRecognizer {

    static func snapLastStrokeIfApplicable(in drawing: PKDrawing) -> PKDrawing? {
        guard let lastStroke = drawing.strokes.last else { return nil }
        let points = samplePoints(from: lastStroke)
        guard points.count >= 6 else { return nil }

        let avgSize = averagePointSize(from: lastStroke)
        guard let snappedPoints = recognizeShapePoints(from: points) else {
            return nil
        }

        let controlPoints: [PKStrokePoint] = snappedPoints.enumerated().map { idx, pt in
            PKStrokePoint(
                location: pt,
                timeOffset: TimeInterval(idx) * 0.004,
                size: avgSize,
                opacity: 1.0,
                force: 1.0,
                azimuth: 0,
                altitude: .pi / 2
            )
        }

        let path = PKStrokePath(controlPoints: controlPoints, creationDate: Date())
        let replacement = PKStroke(ink: lastStroke.ink, path: path)

        var newStrokes = drawing.strokes
        newStrokes[newStrokes.count - 1] = replacement
        return PKDrawing(strokes: newStrokes)
    }

    private static func samplePoints(from stroke: PKStroke) -> [CGPoint] {
        var pts: [CGPoint] = []
        let transform = stroke.transform
        for pt in stroke.path.interpolatedPoints(by: .distance(4.0)) {
            pts.append(pt.location.applying(transform))
        }
        return pts
    }

    private static func averagePointSize(from stroke: PKStroke) -> CGSize {
        let count = stroke.path.count
        guard count > 0 else { return CGSize(width: 4, height: 4) }
        var totalW: CGFloat = 0
        var totalH: CGFloat = 0
        for i in 0..<count {
            let s = stroke.path[i].size
            totalW += s.width
            totalH += s.height
        }
        return CGSize(width: max(1.5, totalW / CGFloat(count)), height: max(1.5, totalH / CGFloat(count)))
    }

    private static func recognizeShapePoints(from pts: [CGPoint]) -> [CGPoint]? {
        guard let first = pts.first, let last = pts.last else { return nil }

        let bounds = boundingBox(of: pts)
        let diag = hypot(bounds.width, bounds.height)
        guard diag >= 24 else { return nil }

        let startEndDist = hypot(last.x - first.x, last.y - first.y)

        // 1. Straight line check (open stroke whose points lie close to segment first->last)
        if startEndDist > diag * 0.65 {
            let maxDev = maxDistanceFromLine(pts: pts, a: first, b: last)
            if maxDev < max(16, diag * 0.10) {
                var endPt = last
                // Snap nearly horizontal or nearly vertical lines cleanly
                let dx = abs(last.x - first.x)
                let dy = abs(last.y - first.y)
                if dy < dx * 0.10 {
                    endPt.y = first.y
                } else if dx < dy * 0.10 {
                    endPt.x = first.x
                }
                return interpolateSegment(from: first, to: endPt, steps: 24)
            }
        }

        // 2. Closed shape checks (start and end reasonably close)
        if startEndDist < max(45, diag * 0.35) {
            let cx = bounds.midX
            let cy = bounds.midY
            let rx = max(bounds.width / 2, 1)
            let ry = max(bounds.height / 2, 1)

            // Check ellipse / circle fit
            var radialErrorSum: CGFloat = 0
            for p in pts {
                let nx = (p.x - cx) / rx
                let ny = (p.y - cy) / ry
                let r = hypot(nx, ny)
                radialErrorSum += abs(r - 1.0)
            }
            let meanRadialError = radialErrorSum / CGFloat(pts.count)

            // Check rectangle fit (how close points are to the 4 bounding box edges)
            var rectErrorSum: CGFloat = 0
            for p in pts {
                let dLeft = abs(p.x - bounds.minX)
                let dRight = abs(p.x - bounds.maxX)
                let dTop = abs(p.y - bounds.minY)
                let dBottom = abs(p.y - bounds.maxY)
                rectErrorSum += min(min(dLeft, dRight), min(dTop, dBottom))
            }
            let meanRectError = (rectErrorSum / CGFloat(pts.count)) / max(diag, 1)

            if meanRadialError < 0.18 && meanRadialError < meanRectError * 1.4 {
                // Snap near-circles to true circles
                let aspect = rx / ry
                let finalRx = (aspect > 0.85 && aspect < 1.18) ? (rx + ry) / 2 : rx
                let finalRy = (aspect > 0.85 && aspect < 1.18) ? (rx + ry) / 2 : ry
                return generateEllipse(cx: cx, cy: cy, rx: finalRx, ry: finalRy, segments: 64)
            }

            if meanRectError < 0.085 {
                let corners = [
                    CGPoint(x: bounds.minX, y: bounds.minY),
                    CGPoint(x: bounds.maxX, y: bounds.minY),
                    CGPoint(x: bounds.maxX, y: bounds.maxY),
                    CGPoint(x: bounds.minX, y: bounds.maxY),
                    CGPoint(x: bounds.minX, y: bounds.minY)
                ]
                return interpolatePolyline(corners, stepsPerEdge: 14)
            }

            // Otherwise try clean triangle (top-most, bottom-left, bottom-right)
            if let tri = fitTriangleIfPlausible(pts: pts, bounds: bounds) {
                return interpolatePolyline(tri, stepsPerEdge: 16)
            }
        }

        return nil
    }

    private static func fitTriangleIfPlausible(pts: [CGPoint], bounds: CGRect) -> [CGPoint]? {
        guard let top = pts.min(by: { $0.y < $1.y }),
              let bottomLeft = pts.max(by: { ($0.y - $0.x) < ($1.y - $1.x) }),
              let bottomRight = pts.max(by: { ($0.y + $0.x) < ($1.y + $1.x) }) else { return nil }
        let verts = [top, bottomRight, bottomLeft, top]
        var errSum: CGFloat = 0
        for p in pts {
            let d1 = distanceToSegment(p, a: top, b: bottomRight)
            let d2 = distanceToSegment(p, a: bottomRight, b: bottomLeft)
            let d3 = distanceToSegment(p, a: bottomLeft, b: top)
            errSum += min(d1, min(d2, d3))
        }
        let diag = hypot(bounds.width, bounds.height)
        if (errSum / CGFloat(pts.count)) < diag * 0.09 {
            return verts
        }
        return nil
    }

    private static func boundingBox(of pts: [CGPoint]) -> CGRect {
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

    private static func maxDistanceFromLine(pts: [CGPoint], a: CGPoint, b: CGPoint) -> CGFloat {
        var maxD: CGFloat = 0
        for p in pts {
            maxD = max(maxD, distanceToSegment(p, a: a, b: b))
        }
        return maxD
    }

    private static func distanceToSegment(_ p: CGPoint, a: CGPoint, b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let lenSq = dx * dx + dy * dy
        guard lenSq > 0.0001 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / lenSq))
        let proj = CGPoint(x: a.x + t * dx, y: a.y + t * dy)
        return hypot(p.x - proj.x, p.y - proj.y)
    }

    private static func interpolateSegment(from a: CGPoint, to b: CGPoint, steps: Int) -> [CGPoint] {
        (0...steps).map { i in
            let t = CGFloat(i) / CGFloat(steps)
            return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
        }
    }

    private static func interpolatePolyline(_ verts: [CGPoint], stepsPerEdge: Int) -> [CGPoint] {
        var result: [CGPoint] = []
        for i in 0..<(verts.count - 1) {
            let seg = interpolateSegment(from: verts[i], to: verts[i + 1], steps: stepsPerEdge)
            if i > 0 { result.append(contentsOf: seg.dropFirst()) }
            else { result.append(contentsOf: seg) }
        }
        return result
    }

    private static func generateEllipse(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat, segments: Int) -> [CGPoint] {
        (0...segments).map { i in
            let angle = (CGFloat(i) / CGFloat(segments)) * .pi * 2.0
            return CGPoint(x: cx + cos(angle) * rx, y: cy + sin(angle) * ry)
        }
    }
}

// EOF: ShapeSnapRecognizer.swift (TeachCanvas v1.2.0)
