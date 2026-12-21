import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct WorkspaceView: View {
    @EnvironmentObject var store: LibraryStore
    @StateObject private var controller = CanvasController()

    @Binding var sharePayload: SharePayload?
    @Binding var showPresentation: Bool
    @Binding var showCreateNotebook: Bool

    @State private var showPaperPopover: Bool = false
    @State private var showPDFImporter: Bool = false
    @State private var appendPDFToCurrent: Bool = false
    @State private var showImageFileImporter: Bool = false
    @State private var showBackupImporter: Bool = false
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var showClearPageAlert: Bool = false
    @State private var statusBanner: String? = nil

    var body: some View {
        Group {
            if let notebook = store.currentNotebook, let page = store.currentPage {
                VStack(spacing: 0) {
                    if store.toolbarPosition == .top {
                        DrawingToolbarView(store: store, controller: controller, selectedPhotoItem: $selectedPhotoItem)
                    }

                    HStack(spacing: 0) {
                        if store.toolbarPosition == .left {
                            DrawingToolbarView(store: store, controller: controller, selectedPhotoItem: $selectedPhotoItem)
                        }

                        canvasStage(notebook: notebook, page: page)

                        if store.toolbarPosition == .right {
                            DrawingToolbarView(store: store, controller: controller, selectedPhotoItem: $selectedPhotoItem)
                        }
                    }

                    if store.toolbarPosition == .bottom {
                        DrawingToolbarView(store: store, controller: controller, selectedPhotoItem: $selectedPhotoItem)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        breadcrumbTitle(notebook: notebook)
                    }

                    ToolbarItemGroup(placement: .navigationBarTrailing) {
                        // Page navigation + Add Page
                        HStack(spacing: 4) {
                            Button { store.goToPreviousPage() } label: {
                                Image(systemName: "chevron.left")
                            }
                            .disabled(store.currentPageIndex <= 0)

                            Text("\(store.currentPageIndex + 1)/\(notebook.pages.count)")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundColor(.secondary)

                            Button { store.goToNextPage() } label: {
                                Image(systemName: "chevron.right")
                            }
                            .disabled(store.currentPageIndex + 1 >= notebook.pages.count)

                            Button { store.addPage(to: notebook.id) } label: {
                                Image(systemName: "plus.rectangle.on.rectangle")
                            }
                            .help("Add Page")
                        }

                        // Paper Background Popover (Color x Pattern x Spacing + Canvas Size)
                        Button {
                            showPaperPopover.toggle()
                        } label: {
                            Image(systemName: "square.grid.2x2")
                        }
                        .help("Paper Background, Spacing & Canvas Size")
                        .popover(isPresented: $showPaperPopover) {
                            paperBackgroundPopover(page: page)
                        }

                        // Import PDF / Image from Files / Backup
                        Menu {
                            Button {
                                appendPDFToCurrent = false
                                showPDFImporter = true
                            } label: {
                                Label("Import PDF as New Notebook", systemImage: "doc.badge.plus")
                            }
                            Button {
                                appendPDFToCurrent = true
                                showPDFImporter = true
                            } label: {
                                Label("Append PDF Pages Here", systemImage: "doc.on.doc")
                            }
                            Button {
                                showImageFileImporter = true
                            } label: {
                                Label("Import Image from Files", systemImage: "folder")
                            }
                            Divider()
                            Button {
                                showBackupImporter = true
                            } label: {
                                Label("Import Notebook Backup (.json)", systemImage: "square.and.arrow.down")
                            }
                        } label: {
                            Image(systemName: "doc.badge.arrow.up")
                        }
                        .help("Import PDF, Image File, or Backup")

                        // AirPlay-Ready Presentation Mode
                        Button {
                            showPresentation = true
                        } label: {
                            Image(systemName: "airplayvideo")
                                .foregroundColor(.indigo)
                        }
                        .help("Presenter Mode (Clean Full-Screen for AirPlay + Laser Pointer)")

                        // Share & Export (AirDrop / WhatsApp / PDF / PNG / Backup)
                        Menu {
                            Button {
                                if let url = ExportManager.exportNotebookToPDF(notebook: notebook, store: store) {
                                    sharePayload = SharePayload(items: [url])
                                }
                            } label: {
                                Label("Share Notebook as PDF", systemImage: "doc.richtext")
                            }

                            Button {
                                if let url = ExportManager.exportPageToPNG(page: page, title: notebook.title, store: store) {
                                    sharePayload = SharePayload(items: [url])
                                }
                            } label: {
                                Label("Share Page as Image (PNG)", systemImage: "photo")
                            }

                            Button {
                                if let url = ExportManager.exportPageToPDF(page: page, title: notebook.title, store: store) {
                                    sharePayload = SharePayload(items: [url])
                                }
                            } label: {
                                Label("Share Page as PDF", systemImage: "doc")
                            }

                            Divider()

                            Button {
                                store.activeTool = .lasso
                            } label: {
                                Label("Lasso & Screenshot Snippet", systemImage: "lasso")
                            }

                            Divider()

                            Button {
                                if let backupURL = store.exportNotebookBackup(notebookID: notebook.id) {
                                    sharePayload = SharePayload(items: [backupURL])
                                }
                            } label: {
                                Label("Export Editable Backup", systemImage: "externaldrive.badge.icloud")
                            }
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .help("Share via AirDrop / WhatsApp / Export")
                    }
                }
            } else {
                emptyWorkspaceView
            }
        }
        .fileImporter(
            isPresented: $showPDFImporter,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let ok = store.importPDF(from: url, appendToCurrentNotebook: appendPDFToCurrent)
                showToast(ok ? "PDF imported cleanly" : "Could not read PDF file")
            }
        }
        .fileImporter(
            isPresented: $showImageFileImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
                    store.addImageToCurrentPage(img)
                    showToast("Image added — drag to move or resize")
                }
            }
        }
        .fileImporter(
            isPresented: $showBackupImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                let imported = store.importNotebookBackup(from: url)
                showToast(imported != nil ? "Notebook backup imported" : "Invalid backup file")
            }
        }
        .onChange(of: selectedPhotoItem) { newItem in
            guard let item = newItem else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    await MainActor.run {
                        store.addImageToCurrentPage(img)
                        selectedPhotoItem = nil
                        showToast("Image added — drag to move or resize")
                    }
                }
            }
        }
        .alert("Clear all ink on this page?", isPresented: $showClearPageAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Clear Page", role: .destructive) {
                store.clearCurrentPageInk()
            }
        }
    }

    // MARK: - Paper Background & Spacing Popover

    private func paperBackgroundPopover(page: PageItem) -> some View {
        let spacingBinding = Binding<Double>(
            get: { Double(page.patternSpacing) },
            set: { store.updateCurrentPagePatternSpacing(CGFloat($0)) }
        )

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Paper Color")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                Picker("Paper Color", selection: Binding(
                    get: { page.paperColor },
                    set: { store.updateCurrentPagePaperColor($0) }
                )) {
                    ForEach(PaperColor.allCases) { col in
                        Text(col.title).tag(col)
                    }
                }
                .pickerStyle(.segmented)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Paper Pattern")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                Picker("Paper Pattern", selection: Binding(
                    get: { page.paperPattern },
                    set: { store.updateCurrentPagePaperPattern($0) }
                )) {
                    ForEach(PaperPattern.allCases) { pat in
                        Text(pat.title).tag(pat)
                    }
                }
                .pickerStyle(.segmented)
            }

            if page.paperPattern != .blank {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(spacingLabel(for: page.paperPattern))
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        Text("\(Int(page.patternSpacing)) pt")
                            .font(.caption.monospacedDigit())
                    }
                    Slider(value: spacingBinding, in: 18...80, step: 2)

                    HStack(spacing: 8) {
                        spacingPresetButton("Narrow", value: 24, current: page.patternSpacing)
                        spacingPresetButton("Medium", value: 38, current: page.patternSpacing)
                        spacingPresetButton("Wide", value: 56, current: page.patternSpacing)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 6) {
                Text("Canvas Size")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(.secondary)
                Picker("Canvas Size", selection: Binding(
                    get: { page.canvasPreset },
                    set: { store.updateCurrentPageSize($0) }
                )) {
                    ForEach(CanvasSizePreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                .pickerStyle(.segmented)
            }

            Divider()

            HStack(spacing: 10) {
                Button {
                    controller.zoomToFit()
                    showPaperPopover = false
                } label: {
                    Label("Fit Page", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)

                if !page.placedImages.isEmpty {
                    Button {
                        store.activeTool = (store.activeTool == .moveImages) ? .pen : .moveImages
                        showPaperPopover = false
                    } label: {
                        Label("Images", systemImage: "photo.on.rectangle.angled")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                }

                Spacer()

                Button(role: .destructive) {
                    showPaperPopover = false
                    showClearPageAlert = true
                } label: {
                    Label("Clear Ink", systemImage: "trash")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(16)
        .frame(width: 320)
    }

    private func spacingLabel(for pattern: PaperPattern) -> String {
        switch pattern {
        case .lined: return "Line Height"
        case .dotted: return "Dot Spacing"
        case .grid: return "Grid Size"
        case .blank: return "Spacing"
        }
    }

    private func spacingPresetButton(_ title: String, value: CGFloat, current: CGFloat) -> some View {
        let selected = abs(current - value) < 2
        return Button(title) {
            store.updateCurrentPagePatternSpacing(value)
        }
        .font(.caption2.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(selected ? Color.indigo.opacity(0.18) : Color.secondary.opacity(0.12), in: Capsule())
        .foregroundColor(selected ? .indigo : .primary)
        .buttonStyle(.plain)
    }

    // MARK: - Canvas Stage

    private func canvasStage(notebook: NotebookItem, page: PageItem) -> some View {
        ZStack(alignment: .bottom) {
            ZoomablePencilCanvasView(
                store: store,
                controller: controller,
                page: page,
                isPresentationMode: false
            )

            if store.activeTool == .laserPointer {
                LaserPointerOverlay()
            } else if store.activeTool == .lasso {
                GoodnotesLassoOverlay(store: store, controller: controller, page: page) { croppedImage in
                    sharePayload = SharePayload(items: [croppedImage])
                }
            }

            // Draw-and-Hold subtle feedback indicator
            if controller.holdShapeIndicatorVisible {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .foregroundColor(.indigo)
                    Text("Shape locked — lift Pencil to snap")
                        .font(.caption.weight(.semibold))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
                .shadow(radius: 6)
                .padding(.bottom, 18)
                .allowsHitTesting(false)
            }

            if store.activeTool == .shape {
                modeBanner(
                    icon: "square.on.circle",
                    text: "Shape Mode — draw lines, circles, triangles, or rectangles",
                    doneTitle: "Pen"
                )
            } else if store.activeTool == .textBox {
                if let activeTB = store.selectedTextBox {
                    textFormattingBar(for: activeTB)
                } else {
                    modeBanner(
                        icon: "textbox",
                        text: "Tap anywhere on the page to add a text box (supports Bluetooth / Universal Control keyboard)",
                        doneTitle: "Done"
                    )
                }
            } else if store.activeTool == .moveImages {
                modeBanner(
                    icon: "hand.point.up.left.fill",
                    text: "Drag images to move • Bottom-right dot to resize",
                    doneTitle: "Done"
                )
            }

            if let toast = statusBanner {
                Text(toast)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())
                    .shadow(radius: 6)
                    .padding(.bottom, 18)
                    .transition(.opacity)
            }
        }
    }

    // MARK: - Floating Text Formatting Bar (Font, Bold, Italic, Underline, Size, Color)

    private func textFormattingBar(for box: TextBoxItem) -> some View {
        HStack(spacing: 8) {
            // Font Family Menu
            Menu {
                ForEach(TextFontFamily.allCases) { family in
                    Button {
                        var updated = box
                        updated.fontFamily = family
                        store.updateTextBox(updated)
                    } label: {
                        Label(family.title, systemImage: box.fontFamily == family ? "checkmark" : "textformat")
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(box.fontFamily.title)
                        .font(.caption.weight(.semibold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .bold))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.secondary.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.plain)

            Divider().frame(height: 18)

            // Bold / Italic / Underline toggles
            formatToggleButton(label: "B", active: box.isBold, bold: true, italic: false, underline: false) {
                var updated = box; updated.isBold.toggle(); store.updateTextBox(updated)
            }
            formatToggleButton(label: "I", active: box.isItalic, bold: false, italic: true, underline: false) {
                var updated = box; updated.isItalic.toggle(); store.updateTextBox(updated)
            }
            formatToggleButton(label: "U", active: box.isUnderlined, bold: false, italic: false, underline: true) {
                var updated = box; updated.isUnderlined.toggle(); store.updateTextBox(updated)
            }

            Divider().frame(height: 18)

            // Font Size A- / A+
            Button("A-") {
                var updated = box
                updated.fontSize = max(12, updated.fontSize - 3)
                store.updateTextBox(updated)
            }
            .font(.caption.weight(.bold))
            .buttonStyle(.plain)

            Text("\(Int(box.fontSize))")
                .font(.caption2.monospacedDigit())
                .foregroundColor(.secondary)

            Button("A+") {
                var updated = box
                updated.fontSize = min(72, updated.fontSize + 3)
                store.updateTextBox(updated)
            }
            .font(.caption.weight(.bold))
            .buttonStyle(.plain)

            Divider().frame(height: 18)

            // Text Color Picker (12 palette colors)
            Menu {
                ForEach(Array(store.paletteColors.enumerated()), id: \.offset) { idx, swatch in
                    Button {
                        var updated = box
                        updated.color = swatch
                        store.updateTextBox(updated)
                    } label: {
                        Label("Color \(idx + 1)", systemImage: "circle.fill")
                    }
                }
            } label: {
                Circle()
                    .fill(box.color.swiftUIColor)
                    .frame(width: 20, height: 20)
                    .overlay(Circle().stroke(Color.primary.opacity(0.35), lineWidth: 1))
            }

            Divider().frame(height: 18)

            Button("Done") {
                controller.dismissKeyboard()
                store.selectedTextBoxID = nil
                store.pruneEmptyTextBoxes(except: nil)
                store.activeTool = .pen
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(.ultraThinMaterial, in: Capsule())
        .shadow(radius: 6)
        .padding(.bottom, 16)
    }

    private func formatToggleButton(
        label: String,
        active: Bool,
        bold: Bool,
        italic: Bool,
        underline: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 14, weight: bold ? .bold : .semibold))
                .italic(italic)
                .underline(underline)
                .frame(width: 28, height: 26)
                .background(
                    RoundedRectangle(cornerRadius: 6)
                        .fill(active ? Color.indigo.opacity(0.22) : Color.clear)
                )
                .foregroundColor(active ? .indigo : .primary)
        }
        .buttonStyle(.plain)
    }

    private func modeBanner(icon: String, text: String, doneTitle: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
            Text(text)
                .font(.caption.weight(.medium))
            Button(doneTitle) {
                controller.dismissKeyboard()
                store.activeTool = .pen
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial, in: Capsule())
        .shadow(radius: 6)
        .padding(.bottom, 16)
    }

    private func breadcrumbTitle(notebook: NotebookItem) -> some View {
        let crumbs = store.breadcrumbPath(for: notebook.folderID)
        return VStack(spacing: 1) {
            Text(notebook.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            if !crumbs.isEmpty {
                Text(crumbs.map(\.name).joined(separator: " › "))
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var emptyWorkspaceView: some View {
        VStack(spacing: 14) {
            Image(systemName: "pencil.and.outline")
                .font(.system(size: 48))
                .foregroundColor(.indigo.opacity(0.7))
            Text("Select or Create a Notebook")
                .font(.title3.weight(.semibold))
            Text("Zero-latency native PencilKit canvas for teaching.")
                .font(.subheadline)
                .foregroundColor(.secondary)
            Button {
                showCreateNotebook = true
            } label: {
                Label("New Notebook", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
    }

    private func showToast(_ text: String) {
        withAnimation { statusBanner = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
            withAnimation {
                if statusBanner == text { statusBanner = nil }
            }
        }
    }
}

// EOF: WorkspaceView.swift (TeachCanvas v1.2.1)
