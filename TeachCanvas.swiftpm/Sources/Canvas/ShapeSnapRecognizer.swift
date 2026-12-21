import Foundation
import CoreGraphics
import PencilKit

/// Zero-lag post-stroke geometric shape recognizer (v1.2.1).
/// Used both by Shape Mode and by Draw-and-Hold in regular Pen / Highlighter.
/// Compares area-to-bounding-box ratio and edge fit across Triangle, Ellipse/Circle, and Rectangle
/// so triangles in ANY orientation snap cleanly without ever turning into rectangles/squares.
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
        guard diag >= 22 else { return nil }

        let startEndDist = hypot(last.x - first.x, last.y - first.y)

        // 1. Straight line check (open stroke whose points lie close to segment first->last)
        if startEndDist > diag * 0.62 {
            let maxDev = maxDistanceFromLine(pts: pts, a: first, b: last)
            if maxDev < max(18, diag * 0.11) {
                var endPt = last
                let dx = abs(last.x - first.x)
                let dy = abs(last.y - first.y)
                if dy < dx * 0.09 {
                    endPt.y = first.y
                } else if dx < dy * 0.09 {
                    endPt.x = first.x
                }
                return interpolateSegment(from: first, to: endPt, steps: 24)
            }
        }

        // 2. Closed shape checks (start and end reasonably close)
        guard startEndDist < max(55, diag * 0.38) else { return nil }
        let boxArea = max(bounds.width * bounds.height, 1.0)
        let polyArea = polygonArea(of: pts)
        let areaRatio = polyArea / boxArea // Ideal: Triangle ~0.50, Ellipse ~0.785, Rect ~1.00

        // Candidate A: Best-fit Triangle (any orientation via farthest-point triad)
        var bestTriVerts: [CGPoint]? = nil
        var triScore = CGFloat.greatestFiniteMagnitude
        if let tri = findBestTriangleVertices(pts: pts) {
            let edgeErr = meanDistanceToPolyline(pts: pts, closedVerts: tri) / diag
            // Penalize if areaRatio is way too close to a full rectangle (>0.72)
            let areaPenalty: CGFloat = areaRatio > 0.72 ? (areaRatio - 0.72) * 0.6 : 0
            triScore = edgeErr + areaPenalty
            bestTriVerts = tri
        }

        // Candidate B: Ellipse / Circle
        let cx = bounds.midX
        let cy = bounds.midY
        let rx = max(bounds.width / 2, 1)
        let ry = max(bounds.height / 2, 1)
        var radialErrSum: CGFloat = 0
        for p in pts {
            let nx = (p.x - cx) / rx
            let ny = (p.y - cy) / ry
            radialErrSum += abs(hypot(nx, ny) - 1.0)
        }
        let ellipseRadialErr = (radialErrSum / CGFloat(pts.count)) * 0.55
        let ellipseAreaPenalty = abs(areaRatio - 0.785) * 0.18
        let ellipseScore = ellipseRadialErr + ellipseAreaPenalty

        // Candidate C: Rectangle / Square
        let rectCorners = [
            CGPoint(x: bounds.minX, y: bounds.minY),
            CGPoint(x: bounds.maxX, y: bounds.minY),
            CGPoint(x: bounds.maxX, y: bounds.maxY),
            CGPoint(x: bounds.minX, y: bounds.maxY)
        ]
        let rectEdgeErr = meanDistanceToPolyline(pts: pts, closedVerts: rectCorners) / diag
        // Strong penalty if areaRatio is triangle-like (< 0.72)
        let rectAreaPenalty: CGFloat = areaRatio < 0.76 ? (0.76 - areaRatio) * 0.75 : 0
        let rectScore = rectEdgeErr + rectAreaPenalty

        // Pick the lowest-error shape among Triangle, Ellipse, Rectangle
        let minScore = min(triScore, min(ellipseScore, rectScore))
        guard minScore < 0.14 else { return nil }

        if minScore == triScore, let tri = bestTriVerts {
            return interpolatePolyline([tri[0], tri[1], tri[2], tri[0]], stepsPerEdge: 16)
        } else if minScore == ellipseScore {
            let aspect = rx / ry
            let snapCircle = (aspect > 0.84 && aspect < 1.19)
            let finalRx = snapCircle ? (rx + ry) / 2 : rx
            let finalRy = snapCircle ? (rx + ry) / 2 : ry
            return generateEllipse(cx: cx, cy: cy, rx: finalRx, ry: finalRy, segments: 64)
        } else {
            let closedRect = rectCorners + [rectCorners[0]]
            return interpolatePolyline(closedRect, stepsPerEdge: 14)
        }
    }

    /// Finds the 3 vertices that maximize triangle area (works for any triangle orientation!).
    private static func findBestTriangleVertices(pts: [CGPoint]) -> [CGPoint]? {
        guard pts.count >= 6 else { return nil }
        // Subsample to ~40 points for instant O(n^2) vertex discovery
        let step = max(1, pts.count / 40)
        let sample = stride(from: 0, to: pts.count, by: step).map { pts[$0] }
        guard sample.count >= 3 else { return nil }

        // 1. Find farthest pair (v1, v2)
        var v1 = sample[0]
        var v2 = sample[1]
        var maxDistSq: CGFloat = -1
        for i in 0..<sample.count {
            for j in (i + 1)..<sample.count {
                let dx = sample[i].x - sample[j].x
                let dy = sample[i].y - sample[j].y
                let d = dx * dx + dy * dy
                if d > maxDistSq {
                    maxDistSq = d
                    v1 = sample[i]
                    v2 = sample[j]
                }
            }
        }

        // 2. Find v3 maximizing area of triangle (v1, v2, v3)
        var v3 = sample[0]
        var maxArea: CGFloat = -1
        for p in sample {
            let area = triangleArea(v1, v2, p)
            if area > maxArea {
                maxArea = area
                v3 = p
            }
        }

        // 3. One refinement pass on v1 and v2 to maximize triangle area
        for p in sample {
            let a1 = triangleArea(p, v2, v3)
            if a1 > maxArea { maxArea = a1; v1 = p }
        }
        for p in sample {
            let a2 = triangleArea(v1, p, v3)
            if a2 > maxArea { maxArea = a2; v2 = p }
        }

        guard maxArea > 40 else { return nil }
        return [v1, v2, v3]
    }

    private static func triangleArea(_ a: CGPoint, _ b: CGPoint, _ c: CGPoint) -> CGFloat {
        abs((b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)) * 0.5
    }

    /// Shoelace formula for enclosed polygon area.
    private static func polygonArea(of pts: [CGPoint]) -> CGFloat {
        guard pts.count >= 3 else { return 0 }
        var sum: CGFloat = 0
        for i in 0..<pts.count {
            let p1 = pts[i]
            let p2 = pts[(i + 1) % pts.count]
            sum += (p1.x * p2.y - p2.x * p1.y)
        }
        return abs(sum) * 0.5
    }

    private static func meanDistanceToPolyline(pts: [CGPoint], closedVerts: [CGPoint]) -> CGFloat {
        guard closedVerts.count >= 3, !pts.isEmpty else { return .greatestFiniteMagnitude }
        var total: CGFloat = 0
        for p in pts {
            var best = CGFloat.greatestFiniteMagnitude
            for i in 0..<closedVerts.count {
                let a = closedVerts[i]
                let b = closedVerts[(i + 1) % closedVerts.count]
                best = min(best, distanceToSegment(p, a: a, b: b))
            }
            total += best
        }
        return total / CGFloat(pts.count)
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
        for p in pts { maxD = max(maxD, distanceToSegment(p, a: a, b: b)) }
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

// EOF: ShapeSnapRecognizer.swift (TeachCanvas v1.2.1)
