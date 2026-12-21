import SwiftUI

struct LaserTrailPoint: Identifiable {
    let id = UUID()
    let location: CGPoint
    let timestamp: Date
}

/// Silky-smooth glowing red laser pointer overlay using quadratic Bezier curve smoothing
/// and continuous tapered glow (zero jagged corners or overlapping joint dots).
struct LaserPointerOverlay: View {
    @State private var points: [LaserTrailPoint] = []
    @State private var currentHead: CGPoint? = nil

    private let fadeDuration: TimeInterval = 1.15

    var body: some View {
        TimelineView(.animation) { timeline in
            let now = timeline.date
            Canvas { context, _ in
                let active = points.filter { now.timeIntervalSince($0.timestamp) < fadeDuration }
                let ribbons = splitIntoRibbons(active)

                for ribbon in ribbons where ribbon.count >= 2 {
                    drawSmoothRibbon(ribbon, now: now, in: &context)
                }

                if let head = currentHead {
                    drawLaserHead(at: head, in: &context)
                }
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let now = Date()
                    currentHead = value.location
                    if let last = points.last {
                        let d = hypot(value.location.x - last.location.x, value.location.y - last.location.y)
                        if d < 2.0 { return }
                    }
                    points.append(LaserTrailPoint(location: value.location, timestamp: now))
                    if points.count > 240 {
                        points.removeFirst(points.count - 180)
                    }
                }
                .onEnded { _ in
                    currentHead = nil
                }
        )
    }

    private func splitIntoRibbons(_ pts: [LaserTrailPoint]) -> [[LaserTrailPoint]] {
        guard !pts.isEmpty else { return [] }
        var ribbons: [[LaserTrailPoint]] = []
        var current: [LaserTrailPoint] = [pts[0]]

        for i in 1..<pts.count {
            let prev = pts[i - 1]
            let curr = pts[i]
            let dist = hypot(curr.location.x - prev.location.x, curr.location.y - prev.location.y)
            let dt = curr.timestamp.timeIntervalSince(prev.timestamp)
            if dist > 85 || dt > 0.25 {
                ribbons.append(current)
                current = [curr]
            } else {
                current.append(curr)
            }
        }
        if !current.isEmpty { ribbons.append(current) }
        return ribbons
    }

    /// Renders a smooth quadratic Bezier curve with layered neon glow (no overlapping round-cap dots).
    private func drawSmoothRibbon(_ ribbon: [LaserTrailPoint], now: Date, in context: inout GraphicsContext) {
        let smoothPts = subdivideQuadratic(ribbon)
        guard smoothPts.count >= 2 else { return }

        // Group into 6 smooth alpha/width bands from tail (fading) to head (bright)
        let bands = 6
        let total = smoothPts.count - 1
        for b in 0..<bands {
            let startIdx = (b * total) / bands
            let endIdx = min(total, ((b + 1) * total) / bands)
            guard endIdx > startIdx else { continue }

            let midSample = smoothPts[(startIdx + endIdx) / 2]
            let age = now.timeIntervalSince(midSample.timestamp)
            let life = max(0.0, min(1.0, 1.0 - (age / fadeDuration)))
            let taper = CGFloat(b + 1) / CGFloat(bands)
            let intensity = life * (0.25 + 0.75 * taper)

            var path = Path()
            path.move(to: smoothPts[startIdx].location)
            for idx in (startIdx + 1)...endIdx {
                path.addLine(to: smoothPts[idx].location)
            }

            // Soft outer neon halo
            context.stroke(
                path,
                with: .color(Color.red.opacity(0.22 * intensity)),
                style: StrokeStyle(lineWidth: 16 * intensity + 2, lineCap: .round, lineJoin: .round)
            )
            // Mid vibrant red body
            context.stroke(
                path,
                with: .color(Color(red: 1.0, green: 0.22, blue: 0.20).opacity(0.85 * intensity)),
                style: StrokeStyle(lineWidth: 6.5 * intensity + 1.2, lineCap: .round, lineJoin: .round)
            )
            // Subtle hot white-pink center near head
            if intensity > 0.45 {
                context.stroke(
                    path,
                    with: .color(Color.white.opacity(0.65 * (intensity - 0.45) / 0.55)),
                    style: StrokeStyle(lineWidth: 2.2 * intensity, lineCap: .round, lineJoin: .round)
                )
            }
        }
    }

    private func subdivideQuadratic(_ pts: [LaserTrailPoint]) -> [LaserTrailPoint] {
        guard pts.count >= 3 else { return pts }
        var out: [LaserTrailPoint] = [pts[0]]
        for i in 1..<(pts.count - 1) {
            let p0 = midPoint(pts[i - 1].location, pts[i].location)
            let ctrl = pts[i].location
            let p2 = midPoint(pts[i].location, pts[i + 1].location)
            let ts = pts[i].timestamp
            let steps = 4
            for s in 1...steps {
                let t = CGFloat(s) / CGFloat(steps)
                let inv = 1.0 - t
                let x = inv * inv * p0.x + 2 * inv * t * ctrl.x + t * t * p2.x
                let y = inv * inv * p0.y + 2 * inv * t * ctrl.y + t * t * p2.y
                out.append(LaserTrailPoint(location: CGPoint(x: x, y: y), timestamp: ts))
            }
        }
        out.append(pts[pts.count - 1])
        return out
    }

    private func midPoint(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
        CGPoint(x: (a.x + b.x) * 0.5, y: (a.y + b.y) * 0.5)
    }

    private func drawLaserHead(at point: CGPoint, in context: inout GraphicsContext) {
        let glowRect = CGRect(x: point.x - 15, y: point.y - 15, width: 30, height: 30)
        context.fill(Path(ellipseIn: glowRect), with: .color(Color.red.opacity(0.32)))

        let midRect = CGRect(x: point.x - 7, y: point.y - 7, width: 14, height: 14)
        context.fill(Path(ellipseIn: midRect), with: .color(Color.red))

        let coreRect = CGRect(x: point.x - 3, y: point.y - 3, width: 6, height: 6)
        context.fill(Path(ellipseIn: coreRect), with: .color(Color.white))
    }
}

// EOF: LaserPointerOverlay.swift (TeachCanvas v1.3.0)
