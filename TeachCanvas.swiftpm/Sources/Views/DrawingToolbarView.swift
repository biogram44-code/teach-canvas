import SwiftUI
import UIKit
import PhotosUI

/// Goodnotes-style dockable tool panel (v1.3.0):
/// - Pen button switches Ball Pen / Fountain Pen / Brush Pen only
/// - 3 customizable Size Dots: 1-tap switches slot; tap active dot or long-press any dot
///   to adjust thickness slider AND Solid / Dashed / Dotted stroke style!
/// - 12 customizable color slots (synced via iCloud Drive settings.json)
struct DrawingToolbarView: View {
    @ObservedObject var store: LibraryStore
    @ObservedObject var controller: CanvasController
    @Binding var selectedPhotoItem: PhotosPickerItem?

    @State private var showPenStylePopover: Bool = false
    @State private var showEraserPopover: Bool = false
    @State private var editingSizeSlotIndex: Int? = nil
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

        // 1. Pen (Ball / Fountain / Brush ONLY — size lives in the 3 dots!)
        Button {
            if store.activeTool == .pen {
                showPenStylePopover.toggle()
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
        .popover(isPresented: $showPenStylePopover) {
            penStyleOnlyPopover
        }

        // 2. Highlighter
        Button {
            store.activeTool = .highlighter
        } label: {
            Image(systemName: "highlighter")
                .font(.system(size: 15, weight: store.activeTool == .highlighter ? .bold : .regular))
                .foregroundColor(store.activeTool == .highlighter ? .indigo : .primary)
                .frame(width: 34, height: 34)
                .background(toolHighlight(store.activeTool == .highlighter))
        }
        .buttonStyle(.plain)
        .help("Highlighter")

        // 3. Shapes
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
        .help("Shapes (Snap lines, circles, triangles, rectangles)")

        // 4. Eraser (Stroke vs Precision)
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
        .help("Eraser (Tap again to switch Stroke / Precision)")
        .popover(isPresented: $showEraserPopover) {
            eraserModePopover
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
        .help("Lasso (Screenshot & Preview, Copy, Cut, Duplicate, Resize, Color, Delete)")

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

        // 8. Laser Pointer (Smooth Bezier Tail)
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
        .help("Laser Pointer")

        barDivider

        // 12 Direct Customizable Color Swatches
        ForEach(Array(store.paletteColors.enumerated()), id: \.offset) { idx, swatch in
            let isSelected = colorsAreClose(store.activeColor, swatch.uiColor)
            Circle()
                .fill(swatch.swiftUIColor)
                .frame(width: 22, height: 22)
                .overlay(Circle().stroke(Color.primary.opacity(0.28), lineWidth: 1))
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
                .help("Tap to pick • Long-press to customize color \(idx + 1)")
        }

        barDivider

        // 3 Customizable Size & Line Style Dots (Solid / Dashed / Dotted)
        let slots = store.activeSlotsForToolbar()
        let activeIdx = store.activeSlotIndexForToolbar()
        ForEach(0..<3, id: \.self) { idx in
            let slot = slots[idx]
            let isSelected = (idx == activeIdx)
            let dotSize: CGFloat = [7, 11, 16][idx]

            ZStack {
                RoundedRectangle(cornerRadius: 8)
                    .fill(isSelected ? Color.indigo.opacity(0.20) : Color.clear)
                    .frame(width: 30, height: 30)

                if slot.lineStyle == .solid || store.activeTool == .eraser || store.activeTool == .highlighter {
                    Circle()
                        .fill(isSelected ? Color.indigo : Color.primary)
                        .frame(width: dotSize, height: dotSize)
                } else if slot.lineStyle == .dashed {
                    Circle()
                        .stroke(isSelected ? Color.indigo : Color.primary, style: StrokeStyle(lineWidth: 2.5, dash: [3, 2]))
                        .frame(width: max(12, dotSize), height: max(12, dotSize))
                } else {
                    Circle()
                        .stroke(isSelected ? Color.indigo : Color.primary, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [1, 3.5]))
                        .frame(width: max(12, dotSize), height: max(12, dotSize))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if isSelected {
                    editingSizeSlotIndex = idx
                } else {
                    store.selectSizeSlot(idx)
                }
            }
            .onLongPressGesture(minimumDuration: 0.35) {
                store.selectSizeSlot(idx)
                editingSizeSlotIndex = idx
            }
            .popover(isPresented: Binding(
                get: { editingSizeSlotIndex == idx },
                set: { if !$0 { editingSizeSlotIndex = nil } }
            )) {
                sizeAndStrokeStylePopover(slotIndex: idx)
            }
            .help("Tap to select • Tap again or long-press for thickness & Solid/Dashed/Dotted")
        }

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

    private var penStyleOnlyPopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Pen Style")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)

            Picker("Pen Style", selection: $store.penStyle) {
                ForEach(PenStyle.allCases) { style in
                    Label(style.title, systemImage: style.systemImage).tag(style)
                }
            }
            .pickerStyle(.segmented)
        }
        .padding(16)
        .frame(width: 280)
    }

    private var eraserModePopover: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Eraser Mode")
                .font(.caption.weight(.semibold))
                .foregroundColor(.secondary)

            Picker("Eraser Mode", selection: $store.useObjectEraser) {
                Text("Stroke Eraser").tag(true)
                Text("Precision Eraser").tag(false)
            }
            .pickerStyle(.segmented)

            Text(store.useObjectEraser
                 ? "Erases the entire stroke on touch."
                 : "Use the 3 size dots on the toolbar to adjust Precision Eraser width.")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding(16)
        .frame(width: 270)
    }

    private func sizeAndStrokeStylePopover(slotIndex: Int) -> some View {
        let slots = store.activeSlotsForToolbar()
        let currentSlot = slots[max(0, min(2, slotIndex))]
        let range: ClosedRange<Double> = {
            switch store.activeTool {
            case .highlighter: return 8.0...48.0
            case .eraser: return 6.0...60.0
            default: return 1.0...24.0
            }
        }()
        let title: String = {
            switch store.activeTool {
            case .highlighter: return "Highlighter Slot \(slotIndex + 1)"
            case .eraser: return "Precision Eraser Slot \(slotIndex + 1)"
            default: return "Pen Slot \(slotIndex + 1)"
            }
        }()

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                Spacer()
                Text(String(format: "%.1f pt", currentSlot.width))
                    .font(.caption.monospacedDigit().weight(.semibold))
            }

            Slider(
                value: Binding(
                    get: { Double(currentSlot.width) },
                    set: { store.updateSlotWidth(CGFloat($0), at: slotIndex) }
                ),
                in: range,
                step: store.activeTool == .pen || store.activeTool == .shape ? 0.5 : 2.0
            )

            if store.activeTool != .eraser && store.activeTool != .highlighter {
                Divider()

                VStack(alignment: .leading, spacing: 6) {
                    Text("Stroke Style")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)

                    Picker("Stroke Style", selection: Binding(
                        get: { currentSlot.lineStyle },
                        set: { store.updateSlotLineStyle($0, at: slotIndex) }
                    )) {
                        ForEach(StrokeLineStyle.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                }
            }
        }
        .padding(16)
        .frame(width: 270)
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

    private func colorsAreClose(_ a: UIColor, _ b: UIColor) -> Bool {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        guard a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1),
              b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2) else { return false }
        return abs(r1 - r2) < 0.05 && abs(g1 - g2) < 0.05 && abs(b1 - b2) < 0.05
    }
}

// EOF: DrawingToolbarView.swift (TeachCanvas v1.3.0)
