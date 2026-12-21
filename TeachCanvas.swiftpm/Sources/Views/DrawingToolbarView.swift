import SwiftUI
import UIKit

/// Goodnotes-style dockable drawing toolbar (Top by default, movable to Bottom / Left / Right / Apple Floating).
struct DrawingToolbarView: View {
    @ObservedObject var store: LibraryStore
    @ObservedObject var controller: CanvasController

    private var isVertical: Bool {
        store.toolbarPosition.isVertical
    }

    private var customColorBinding: Binding<Color> {
        Binding(
            get: { Color(uiColor: store.activeColor) },
            set: { store.activeColor = UIColor($0) }
        )
    }

    var body: some View {
        Group {
            if isVertical {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 10) {
                        toolbarContents
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 8)
                }
                .frame(width: 60)
                .background(.ultraThinMaterial)
                .overlay(alignment: store.toolbarPosition == .left ? .trailing : .leading) {
                    Divider()
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        toolbarContents
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
                .frame(height: 54)
                .background(.ultraThinMaterial)
                .overlay(alignment: store.toolbarPosition == .top ? .bottom : .top) {
                    Divider()
                }
            }
        }
    }

    @ViewBuilder
    private var toolbarContents: some View {
        // Undo & Redo
        Button {
            controller.undo()
        } label: {
            Image(systemName: "arrow.uturn.backward")
                .font(.system(size: 16, weight: .medium))
                .frame(width: 34, height: 34)
        }
        .buttonStyle(.plain)
        .disabled(!controller.canUndo)
        .opacity(controller.canUndo ? 1 : 0.35)
        .help("Undo")

        Button {
            controller.redo()
        } label: {
            Image(systemName: "arrow.uturn.forward")
                .font(.system(size: 16, weight: .medium))
                .frame(width: 34, height: 34)
        }
        .buttonStyle(.plain)
        .disabled(!controller.canRedo)
        .opacity(controller.canRedo ? 1 : 0.35)
        .help("Redo")

        barDivider

        // Primary Ink & Canvas Tools
        ForEach(CanvasToolKind.allCases) { tool in
            Button {
                store.activeTool = tool
            } label: {
                Image(systemName: tool.systemImage)
                    .font(.system(size: 16, weight: store.activeTool == tool ? .bold : .regular))
                    .foregroundColor(toolForegroundColor(for: tool))
                    .frame(width: 36, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(store.activeTool == tool ? Color.indigo.opacity(0.18) : Color.clear)
                    )
            }
            .buttonStyle(.plain)
            .help(tool.title)
        }

        // Eraser mode quick toggle when Eraser is active
        if store.activeTool == .eraser {
            Button {
                store.useObjectEraser.toggle()
            } label: {
                Text(store.useObjectEraser ? "Stroke" : "Pixel")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.secondary.opacity(0.15), in: Capsule())
            }
            .buttonStyle(.plain)
        }

        barDivider

        // Color Swatches
        ForEach(InkPaletteColor.presets) { preset in
            let isSelected = colorsAreClose(store.activeColor, preset.uiColor)
            Button {
                store.activeColor = preset.uiColor
                if !store.activeTool.usesPencilKit || store.activeTool == .eraser || store.activeTool == .lassoInk {
                    store.activeTool = .pen
                }
            } label: {
                Circle()
                    .fill(preset.swiftUIColor)
                    .frame(width: 22, height: 22)
                    .overlay(
                        Circle()
                            .stroke(Color.primary.opacity(0.25), lineWidth: 1)
                    )
                    .overlay(
                        Circle()
                            .stroke(Color.indigo, lineWidth: isSelected ? 2.5 : 0)
                            .padding(-3)
                    )
            }
            .buttonStyle(.plain)
            .help(preset.name)
        }

        ColorPicker("", selection: customColorBinding, supportsOpacity: false)
            .labelsHidden()
            .frame(width: 28, height: 28)

        barDivider

        // Quick Stroke Width Presets
        strokeWidthButton(label: "Fine", width: activeWidthPreset(index: 0), dotSize: 6)
        strokeWidthButton(label: "Medium", width: activeWidthPreset(index: 1), dotSize: 10)
        strokeWidthButton(label: "Thick", width: activeWidthPreset(index: 2), dotSize: 15)

        barDivider

        // Pencil-only palm rejection toggle
        Button {
            store.pencilOnly.toggle()
        } label: {
            Image(systemName: store.pencilOnly ? "applepencil" : "hand.draw")
                .font(.system(size: 16, weight: .medium))
                .foregroundColor(store.pencilOnly ? .indigo : .secondary)
                .frame(width: 34, height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(store.pencilOnly ? Color.indigo.opacity(0.14) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .help(store.pencilOnly ? "Apple Pencil Only (Palm Rejection ON)" : "Finger + Apple Pencil Drawing")

        // Toolbar Position Switcher
        Menu {
            ForEach(ToolbarPosition.allCases) { pos in
                Button {
                    store.toolbarPosition = pos
                } label: {
                    Label(pos.title, systemImage: pos.systemImage)
                }
            }
        } label: {
            Image(systemName: store.toolbarPosition.systemImage)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(.secondary)
                .frame(width: 34, height: 34)
        }
        .help("Move Tool Panel Position")
    }

    @ViewBuilder
    private var barDivider: some View {
        if isVertical {
            Divider().frame(width: 28)
        } else {
            Divider().frame(height: 22)
        }
    }

    private func toolForegroundColor(for tool: CanvasToolKind) -> Color {
        if tool == .laserPointer && store.activeTool == .laserPointer {
            return .red
        }
        return store.activeTool == tool ? .indigo : .primary
    }

    private func activeWidthPreset(index: Int) -> CGFloat {
        switch store.activeTool {
        case .highlighter:
            return [14, 22, 32][index]
        case .marker:
            return [5, 8, 13][index]
        default:
            return [2.0, 3.8, 6.5][index]
        }
    }

    private func currentToolWidth() -> CGFloat {
        switch store.activeTool {
        case .highlighter: return store.highlighterWidth
        case .marker: return store.markerWidth
        default: return store.penWidth
        }
    }

    private func setCurrentToolWidth(_ value: CGFloat) {
        switch store.activeTool {
        case .highlighter: store.highlighterWidth = value
        case .marker: store.markerWidth = value
        default: store.penWidth = value
        }
    }

    private func strokeWidthButton(label: String, width: CGFloat, dotSize: CGFloat) -> some View {
        let isSelected = abs(currentToolWidth() - width) < 0.8
        return Button {
            setCurrentToolWidth(width)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? Color.indigo.opacity(0.18) : Color.clear)
                    .frame(width: 30, height: 30)
                Circle()
                    .fill(Color.primary)
                    .frame(width: dotSize, height: dotSize)
            }
        }
        .buttonStyle(.plain)
        .help(label)
    }

    private func colorsAreClose(_ a: UIColor, _ b: UIColor) -> Bool {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        guard a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1),
              b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2) else { return false }
        return abs(r1 - r2) < 0.05 && abs(g1 - g2) < 0.05 && abs(b1 - b2) < 0.05
    }
}

// EOF: DrawingToolbarView.swift (TeachCanvas v1.0.0)
