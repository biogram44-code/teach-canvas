import SwiftUI
import UIKit
import PhotosUI

/// Goodnotes-style dockable tool panel (Top by default, movable to Bottom / Left / Right / Apple Floating):
/// - Ball Pen, Fountain Pen, Brush Pen, Highlighter, Shapes, Eraser (Stroke / Precision + Size),
///   Lasso, TextBox (T), Direct Photo Album picker, Laser Pointer
/// - 12 direct customizable color slots (tap to pick, long-press to customize any slot)
/// - 3 quick size presets + fine slider popovers
struct DrawingToolbarView: View {
    @ObservedObject var store: LibraryStore
    @ObservedObject var controller: CanvasController
    @Binding var selectedPhotoItem: PhotosPickerItem?

    @State private var showPenPopover: Bool = false
    @State private var showHighlighterPopover: Bool = false
    @State private var showEraserPopover: Bool = false
    @State private var editingColorSlotIndex: Int? = nil
    @State private var editingSlotColor: Color = .blue

    private var isVertical: Bool {
        store.toolbarPosition.isVertical
    }

    var body: some View {
        Group {
            if isVertical {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 9) {
                        toolbarContents
                    }
                    .padding(.vertical, 10)
                    .padding(.horizontal, 6)
                }
                .frame(width: 62)
                .background(.ultraThinMaterial)
                .overlay(alignment: store.toolbarPosition == .left ? .trailing : .leading) {
                    Divider()
                }
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        toolbarContents
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                }
                .frame(height: 54)
                .background(.ultraThinMaterial)
                .overlay(alignment: store.toolbarPosition == .top ? .bottom : .top) {
                    Divider()
                }
            }
        }
        .sheet(isPresented: Binding(
            get: { editingColorSlotIndex != nil },
            set: { if !$0 { editingColorSlotIndex = nil } }
        )) {
            if let slot = editingColorSlotIndex {
                editColorSlotSheet(slotIndex: slot)
            }
        }
    }

    @ViewBuilder
    private var toolbarContents: some View {
        // Undo & Redo
        Button { controller.undo() } label: {
            Image(systemName: "arrow.uturn.backward")
                .font(.system(size: 15, weight: .medium))
                .frame(width: 30, height: 32)
        }
        .buttonStyle(.plain)
        .disabled(!controller.canUndo)
        .opacity(controller.canUndo ? 1 : 0.35)
        .help("Undo")

        Button { controller.redo() } label: {
            Image(systemName: "arrow.uturn.forward")
                .font(.system(size: 15, weight: .medium))
                .frame(width: 30, height: 32)
        }
        .buttonStyle(.plain)
        .disabled(!controller.canRedo)
        .opacity(controller.canRedo ? 1 : 0.35)
        .help("Redo")

        barDivider

        // 1. Pen (Ball / Fountain / Brush)
        Button {
            if store.activeTool == .pen {
                showPenPopover.toggle()
            } else {
                store.activeTool = .pen
            }
        } label: {
            HStack(spacing: 2) {
                Image(systemName: store.penStyle.systemImage)
                    .font(.system(size: 15, weight: store.activeTool == .pen ? .bold : .regular))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .opacity(0.6)
            }
            .foregroundColor(store.activeTool == .pen ? .indigo : .primary)
            .frame(width: 40, height: 34)
            .background(toolHighlight(store.activeTool == .pen))
        }
        .buttonStyle(.plain)
        .help("\(store.penStyle.title) (Tap again to switch Ball / Fountain / Brush)")
        .popover(isPresented: $showPenPopover) {
            penSettingsPopover
        }

        // 2. Highlighter
        Button {
            if store.activeTool == .highlighter {
                showHighlighterPopover.toggle()
            } else {
                store.activeTool = .highlighter
            }
        } label: {
            Image(systemName: "highlighter")
                .font(.system(size: 15, weight: store.activeTool == .highlighter ? .bold : .regular))
                .foregroundColor(store.activeTool == .highlighter ? .indigo : .primary)
                .frame(width: 34, height: 34)
                .background(toolHighlight(store.activeTool == .highlighter))
        }
        .buttonStyle(.plain)
        .help("Highlighter (Tap again for size)")
        .popover(isPresented: $showHighlighterPopover) {
            highlighterSettingsPopover
        }

        // 3. Shapes (Lines, Circles, Rectangles, Triangles)
        Button {
            store.activeTool = .shape
        } label: {
            Image(systemName: "square.on.circle")
                .font(.system(size: 15, weight: store.activeTool == .shape ? .bold : .regular))
                .foregroundColor(store.activeTool == .shape ? .indigo : .primary)
                .frame(width: 34, height: 34)
                .background(toolHighlight(store.activeTool == .shape))
        }
        .buttonStyle(.plain)
        .help("Shapes (Snap lines, circles, rectangles, triangles)")

        // 4. Eraser (Stroke vs Precision + Size)
        Button {
            if store.activeTool == .eraser {
                showEraserPopover.toggle()
            } else {
                store.activeTool = .eraser
            }
        } label: {
            HStack(spacing: 2) {
                Image(systemName: "eraser")
                    .font(.system(size: 15, weight: store.activeTool == .eraser ? .bold : .regular))
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .bold))
                    .opacity(0.6)
            }
            .foregroundColor(store.activeTool == .eraser ? .indigo : .primary)
            .frame(width: 40, height: 34)
            .background(toolHighlight(store.activeTool == .eraser))
        }
        .buttonStyle(.plain)
        .help("Eraser (Tap again for Stroke / Precision & Size)")
        .popover(isPresented: $showEraserPopover) {
            eraserSettingsPopover
        }

        // 5. Goodnotes Lasso
        Button {
            store.activeTool = .lasso
        } label: {
            Image(systemName: "lasso")
                .font(.system(size: 15, weight: store.activeTool == .lasso ? .bold : .regular))
                .foregroundColor(store.activeTool == .lasso ? .indigo : .primary)
                .frame(width: 34, height: 34)
                .background(toolHighlight(store.activeTool == .lasso))
        }
        .buttonStyle(.plain)
        .help("Lasso (Screenshot & Share, Copy, Cut, Duplicate, Resize, Color, Delete)")

        // 6. Text Box (T)
        Button {
            store.activeTool = .textBox
        } label: {
            Image(systemName: "textbox")
                .font(.system(size: 15, weight: store.activeTool == .textBox ? .bold : .regular))
                .foregroundColor(store.activeTool == .textBox ? .indigo : .primary)
                .frame(width: 34, height: 34)
                .background(toolHighlight(store.activeTool == .textBox))
        }
        .buttonStyle(.plain)
        .help("Text Box (Tap canvas to type)")

        // 7. Direct 1-Tap Photo Album Picker
        PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 15, weight: .regular))
                .foregroundColor(.primary)
                .frame(width: 34, height: 34)
        }
        .buttonStyle(.plain)
        .help("Add Image from iPad Photo Album")

        // 8. Laser Pointer (Pointer with Fading Tail)
        Button {
            store.activeTool = .laserPointer
        } label: {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 15, weight: store.activeTool == .laserPointer ? .bold : .regular))
                .foregroundColor(store.activeTool == .laserPointer ? .red : .primary)
                .frame(width: 34, height: 34)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(store.activeTool == .laserPointer ? Color.red.opacity(0.16) : Color.clear)
                )
        }
        .buttonStyle(.plain)
        .help("Laser Pointer (Fading Tail)")

        barDivider

        // 12 Direct Customizable Color Swatches
        ForEach(Array(store.paletteColors.enumerated()), id: \.offset) { idx, swatch in
            let isSelected = colorsAreClose(store.activeColor, swatch.uiColor)
            Circle()
                .fill(swatch.swiftUIColor)
                .frame(width: 22, height: 22)
                .overlay(
                    Circle()
                        .stroke(Color.primary.opacity(0.28), lineWidth: 1)
                )
                .overlay(
                    Circle()
                        .stroke(Color.indigo, lineWidth: isSelected ? 2.5 : 0)
                        .padding(-3)
                )
                .contentShape(Circle())
                .onTapGesture {
                    store.activeColor = swatch.uiColor
                    if store.activeTool != .pen && store.activeTool != .highlighter && store.activeTool != .shape {
                        store.activeTool = .pen
                    }
                }
                .onLongPressGesture(minimumDuration: 0.4) {
                    editingSlotColor = swatch.swiftUIColor
                    editingColorSlotIndex = idx
                }
                .help("Tap to select • Long-press to customize slot \(idx + 1)")
        }

        barDivider

        // 3 Quick Size Dots (adapts to Pen / Highlighter / Precision Eraser)
        strokeWidthButton(label: "Small", width: activeWidthPreset(index: 0), dotSize: 6)
        strokeWidthButton(label: "Medium", width: activeWidthPreset(index: 1), dotSize: 10)
        strokeWidthButton(label: "Large", width: activeWidthPreset(index: 2), dotSize: 15)

        barDivider

        // Palm rejection toggle
        Button {
            store.pencilOnly.toggle()
        } label: {
            Image(systemName: store.pencilOnly ? "applepencil" : "hand.draw")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(store.pencilOnly ? .indigo : .secondary)
                .frame(width: 32, height: 32)
                .background(toolHighlight(store.pencilOnly))
        }
        .buttonStyle(.plain)
        .help(store.pencilOnly ? "Apple Pencil Only (Palm Rejection ON)" : "Finger + Apple Pencil")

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
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(.secondary)
                .frame(width: 32, height: 32)
        }
        .help("Move Tool Panel Position")
    }

    // MARK: - Popovers

    private var penSettingsPopover: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Pen Style")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)

            Picker("Pen Style", selection: $store.penStyle) {
                ForEach(PenStyle.allCases) { style in
                    Label(style.title, systemImage: style.systemImage).tag(style)
                }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Pen Size")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text(String(format: "%.1f pt", store.penWidth))
                        .font(.caption.monospacedDigit())
                }
                Slider(value: $store.penWidth, in: 1.0...16.0, step: 0.5)
            }
        }
        .padding(16)
        .frame(width: 280)
    }

    private var highlighterSettingsPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Highlighter Size")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                Spacer()
                Text(String(format: "%.0f pt", store.highlighterWidth))
                    .font(.caption.monospacedDigit())
            }
            Slider(value: $store.highlighterWidth, in: 8.0...44.0, step: 2.0)
        }
        .padding(16)
        .frame(width: 240)
    }

    private var eraserSettingsPopover: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Eraser Mode")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)

            Picker("Eraser Mode", selection: $store.useObjectEraser) {
                Text("Stroke Eraser").tag(true)
                Text("Precision Eraser").tag(false)
            }
            .pickerStyle(.segmented)

            if !store.useObjectEraser {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Precision Eraser Size")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        Text(String(format: "%.0f pt", store.eraserWidth))
                            .font(.caption.monospacedDigit())
                    }
                    Slider(value: $store.eraserWidth, in: 6.0...60.0, step: 2.0)
                }
            } else {
                Text("Touches any part of a stroke to erase the entire stroke.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(16)
        .frame(width: 280)
    }

    private func editColorSlotSheet(slotIndex: Int) -> some View {
        NavigationStack {
            Form {
                Section("Customize Color Slot #\(slotIndex + 1)") {
                    ColorPicker("Pick New Color", selection: $editingSlotColor, supportsOpacity: false)
                }
                Section {
                    Button(role: .destructive) {
                        store.resetPaletteColors()
                        editingColorSlotIndex = nil
                    } label: {
                        Text("Reset All 12 Colors to Defaults")
                    }
                }
            }
            .navigationTitle("Edit Color Slot")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { editingColorSlotIndex = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        store.updatePaletteColor(at: slotIndex, color: UIColor(editingSlotColor))
                        editingColorSlotIndex = nil
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    // MARK: - Helpers

    private func toolHighlight(_ active: Bool) -> some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(active ? Color.indigo.opacity(0.18) : Color.clear)
    }

    @ViewBuilder
    private var barDivider: some View {
        if isVertical {
            Divider().frame(width: 28)
        } else {
            Divider().frame(height: 22)
        }
    }

    private func activeWidthPreset(index: Int) -> CGFloat {
        switch store.activeTool {
        case .highlighter:
            return [14, 22, 34][index]
        case .eraser:
            return [10, 22, 42][index]
        default:
            return [2.0, 3.8, 6.8][index]
        }
    }

    private func currentToolWidth() -> CGFloat {
        switch store.activeTool {
        case .highlighter: return store.highlighterWidth
        case .eraser: return store.eraserWidth
        default: return store.penWidth
        }
    }

    private func setCurrentToolWidth(_ value: CGFloat) {
        switch store.activeTool {
        case .highlighter: store.highlighterWidth = value
        case .eraser:
            store.useObjectEraser = false
            store.eraserWidth = value
        default: store.penWidth = value
        }
    }

    private func strokeWidthButton(label: String, width: CGFloat, dotSize: CGFloat) -> some View {
        let isSelected = abs(currentToolWidth() - width) < 1.0
        return Button {
            setCurrentToolWidth(width)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? Color.indigo.opacity(0.18) : Color.clear)
                    .frame(width: 28, height: 28)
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

// EOF: DrawingToolbarView.swift (TeachCanvas v1.2.0)
