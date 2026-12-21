import SwiftUI

struct LaserTrailPoint: Identifiable {
    let id = UUID()
    let location: CGPoint
    let timestamp: Date
}

/// Fading glowing red laser pointer overlay for teaching & presentation mode.
/// Never modifies the underlying PKDrawing.
struct LaserPointerOverlay: View {
    @State private var points: [LaserTrailPoint] = []
    @State private var currentHead: CGPoint? = nil

    private let fadeDuration: TimeInterval = 1.35

    var body: some View {
        TimelineView(.animation) { timeline in
            let now = timeline.date
            Canvas { context, _ in
                let active = points.filter { now.timeIntervalSince($0.timestamp) < fadeDuration }
                guard active.count >= 2 else {
                    if let head = currentHead {
                        drawLaserHead(at: head, in: &context)
                    }
                    return
                }

                for idx in 1..<active.count {
                    let prev = active[idx - 1]
                    let curr = active[idx]
                    // Break trail if user lifted and tapped elsewhere
                    let dist = hypot(curr.location.x - prev.location.x, curr.location.y - prev.location.y)
                    if dist > 90 { continue }

                    let age = now.timeIntervalSince(curr.timestamp)
                    let progress = max(0, min(1, 1.0 - (age / fadeDuration)))

                    var segment = Path()
                    segment.move(to: prev.location)
                    segment.addLine(to: curr.location)

                    // Outer soft red glow
                    context.stroke(
                        segment,
                        with: .color(Color.red.opacity(0.32 * progress)),
                        style: StrokeStyle(lineWidth: 14 * progress + 3, lineCap: .round, lineJoin: .round)
                    )
                    // Bright inner laser core
                    context.stroke(
                        segment,
                        with: .color(Color(red: 1.0, green: 0.25, blue: 0.22).opacity(0.95 * progress)),
                        style: StrokeStyle(lineWidth: 5 * progress + 1.5, lineCap: .round, lineJoin: .round)
                    )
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
                    points.append(LaserTrailPoint(location: value.location, timestamp: now))
                    if points.count > 260 {
                        points.removeFirst(points.count - 200)
                    }
                }
                .onEnded { _ in
                    currentHead = nil
                }
        )
    }

    private func drawLaserHead(at point: CGPoint, in context: inout GraphicsContext) {
        let glowRect = CGRect(x: point.x - 14, y: point.y - 14, width: 28, height: 28)
        context.fill(Path(ellipseIn: glowRect), with: .color(Color.red.opacity(0.35)))

        let midRect = CGRect(x: point.x - 7, y: point.y - 7, width: 14, height: 14)
        context.fill(Path(ellipseIn: midRect), with: .color(Color.red))

        let coreRect = CGRect(x: point.x - 3, y: point.y - 3, width: 6, height: 6)
        context.fill(Path(ellipseIn: coreRect), with: .color(Color.white))
    }
}

// EOF: LaserPointerOverlay.swift (TeachCanvas v1.0.0)
