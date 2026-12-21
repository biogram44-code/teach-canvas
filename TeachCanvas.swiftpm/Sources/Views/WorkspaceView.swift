import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ScreenshotPreviewItem: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct WorkspaceView: View {
    @EnvironmentObject var store: LibraryStore
    @StateObject private var controller = CanvasController()

    @Binding var sharePayload: SharePayload?
    @Binding var showPresentation: Bool
    @Binding var showCreateNotebook: Bool
    @Binding var showSettings: Bool

    @State private var showPagesSidebar: Bool = false
    @State private var showPaperPopover: Bool = false
    @State private var showPDFImporter: Bool = false
    @State private var appendPDFToCurrent: Bool = false
    @State private var showImageFileImporter: Bool = false
    @State private var showBackupImporter: Bool = false
    @State private var selectedPhotoItem: PhotosPickerItem? = nil
    @State private var showClearPageAlert: Bool = false
    @State private var statusBanner: String? = nil
    @State private var screenshotPreview: ScreenshotPreviewItem? = nil

    var body: some View {
        Group {
            if let notebook = store.currentNotebook, let page = store.currentPage {
                VStack(spacing: 0) {
                    // Goodnotes-style Multi-Notebook Tab Bar
                    notebookTabBar

                    if store.toolbarPosition == .top {
                        DrawingToolbarView(store: store, controller: controller, selectedPhotoItem: $selectedPhotoItem)
                    }

                    HStack(spacing: 0) {
                        if showPagesSidebar {
                            PagesSidebarView(notebook: notebook)
                                .transition(.move(edge: .leading))
                        }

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
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .navigationBarLeading) {
                        Button {
                            store.goBackToLibrary()
                        } label: {
                            Label("Library", systemImage: "chevron.left")
                                .font(.subheadline.weight(.semibold))
                        }
                        .help("Back to Folders & Notebooks")

                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                showPagesSidebar.toggle()
                            }
                        } label: {
                            Image(systemName: showPagesSidebar ? "sidebar.left" : "rectangle.grid.1x2")
                                .foregroundColor(showPagesSidebar ? .indigo : .primary)
                        }
                        .help("Toggle Pages Sidebar")
                    }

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

                        // Paper Background & Spacing Popover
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

                        // AirPlay-Ready Presenter Mode
                        Button {
                            showPresentation = true
                        } label: {
                            Image(systemName: "airplayvideo")
                                .foregroundColor(.indigo)
                        }
                        .help("Presenter Mode (Clean Full-Screen for AirPlay + Laser Pointer)")

                        // Share & Export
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

                            Button {
                                showSettings = true
                            } label: {
                                Label("Settings", systemImage: "gearshape")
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
        .sheet(item: $screenshotPreview) { item in
            ScreenshotPreviewSheet(
                image: item.image,
                onShare: { img in
                    screenshotPreview = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        sharePayload = SharePayload(items: [img])
                    }
                },
                onCopied: {
                    screenshotPreview = nil
                    showToast("Screenshot copied to clipboard")
                }
            )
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

    // MARK: - Goodnotes-Style Multi-Notebook Tab Bar

    private var notebookTabBar: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(store.openNotebooks) { nb in
                        let isActive = (nb.id == store.selectedNotebookID)
                        HStack(spacing: 6) {
                            Button {
                                store.switchToTab(nb.id)
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: "doc.text")
                                        .font(.caption2)
                                    Text(nb.title)
                                        .font(.caption.weight(isActive ? .semibold : .regular))
                                        .lineLimit(1)
                                }
                                .foregroundColor(isActive ? .indigo : .primary)
                            }
                            .buttonStyle(.plain)

                            Button {
                                store.closeNotebookTab(nb.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(.secondary)
                                    .padding(2)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 7)
                                .fill(isActive ? Color.indigo.opacity(0.16) : Color.secondary.opacity(0.10))
                        )
                        .id(nb.id)
                    }

                    // Quick "+" button to browse Library & open another notebook in a new tab
                    Button {
                        store.goBackToLibrary()
                    } label: {
                        Image(systemName: "plus")
                            .font(.caption.weight(.bold))
                            .foregroundColor(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                    .help("Open Another Notebook in a New Tab")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            }
            .onChange(of: store.selectedNotebookID) { newID in
                if let id = newID {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }
        }
        .background(.bar)
        .overlay(alignment: .bottom) { Divider() }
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
                    ForEach(PaperColor.allCases) { col in Text(col.title).tag(col) }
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
                    ForEach(PaperPattern.allCases) { pat in Text(pat.title).tag(pat) }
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
                    ForEach(CanvasSizePreset.allCases) { preset in Text(preset.title).tag(preset) }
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
                    screenshotPreview = ScreenshotPreviewItem(image: croppedImage)
                }
            }

            if controller.holdShapeIndicatorVisible {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").foregroundColor(.indigo)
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
                    NativeSwiftUITextBoxEditorCard(
                        store: store,
                        box: activeTB,
                        onDone: {
                            store.selectedTextBoxID = nil
                            store.pruneEmptyTextBoxes(except: nil)
                        }
                    )
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                } else {
                    modeBanner(
                        icon: "textbox",
                        text: "Tap anywhere on the page to add a text box (or tap an existing one to edit)",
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

    private func modeBanner(icon: String, text: String, doneTitle: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
            Text(text).font(.caption.weight(.medium))
            Button(doneTitle) {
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
            Text("No Notebook Open")
                .font(.title3.weight(.semibold))
            Button("Back to Library") {
                store.goBackToLibrary()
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

/// Native SwiftUI TextBox editor card with @FocusState so the iPad software keyboard,
/// Bluetooth keyboard, Magic Keyboard, and Apple Universal Control ALWAYS work reliably!
struct NativeSwiftUITextBoxEditorCard: View {
    @ObservedObject var store: LibraryStore
    let box: TextBoxItem
    let onDone: () -> Void

    @FocusState private var isFocused: Bool
    @State private var draftText: String

    init(store: LibraryStore, box: TextBoxItem, onDone: @escaping () -> Void) {
        self.store = store
        self.box = box
        self.onDone = onDone
        _draftText = State(initialValue: box.text)
    }

    var body: some View {
        VStack(spacing: 10) {
            // Formatting Bar (Font, Bold, Italic, Underline, Size, Color, Delete, Done)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Menu {
                        ForEach(TextFontFamily.allCases) { family in
                            Button {
                                var updated = box; updated.text = draftText; updated.fontFamily = family
                                store.updateTextBox(updated)
                            } label: {
                                Label(family.title, systemImage: box.fontFamily == family ? "checkmark" : "textformat")
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(box.fontFamily.title).font(.caption.weight(.semibold))
                            Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Color.secondary.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Divider().frame(height: 18)

                    formatButton("B", active: box.isBold, bold: true, italic: false, underline: false) {
                        var u = box; u.text = draftText; u.isBold.toggle(); store.updateTextBox(u)
                    }
                    formatButton("I", active: box.isItalic, bold: false, italic: true, underline: false) {
                        var u = box; u.text = draftText; u.isItalic.toggle(); store.updateTextBox(u)
                    }
                    formatButton("U", active: box.isUnderlined, bold: false, italic: false, underline: true) {
                        var u = box; u.text = draftText; u.isUnderlined.toggle(); store.updateTextBox(u)
                    }

                    Divider().frame(height: 18)

                    Button("A-") {
                        var u = box; u.text = draftText; u.fontSize = max(12, u.fontSize - 3); store.updateTextBox(u)
                    }
                    .font(.caption.weight(.bold))
                    .buttonStyle(.plain)

                    Text("\(Int(box.fontSize))")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)

                    Button("A+") {
                        var u = box; u.text = draftText; u.fontSize = min(72, u.fontSize + 3); store.updateTextBox(u)
                    }
                    .font(.caption.weight(.bold))
                    .buttonStyle(.plain)

                    Divider().frame(height: 18)

                    ForEach(Array(store.paletteColors.enumerated()), id: \.offset) { _, swatch in
                        Circle()
                            .fill(swatch.swiftUIColor)
                            .frame(width: 18, height: 18)
                            .overlay(Circle().stroke(Color.primary.opacity(0.25), lineWidth: 1))
                            .overlay(
                                Circle()
                                    .stroke(Color.indigo, lineWidth: box.color == swatch ? 2 : 0)
                                    .padding(-2)
                            )
                            .onTapGesture {
                                var u = box; u.text = draftText; u.color = swatch; store.updateTextBox(u)
                            }
                    }

                    Divider().frame(height: 18)

                    Button(role: .destructive) {
                        store.deleteTextBox(id: box.id)
                    } label: {
                        Image(systemName: "trash").font(.caption)
                    }
                    .buttonStyle(.plain)

                    Button("Done") {
                        isFocused = false
                        onDone()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }

            // Native SwiftUI TextField (multi-line) — guaranteed keyboard popup on iPadOS!
            TextField("Type your text here…", text: $draftText, axis: .vertical)
                .lineLimit(1...5)
                .font(.system(size: 17))
                .textFieldStyle(.roundedBorder)
                .focused($isFocused)
                .onChange(of: draftText) { newValue in
                    var updated = box
                    updated.text = newValue
                    store.updateTextBox(updated)
                }
        }
        .padding(12)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .shadow(color: .black.opacity(0.18), radius: 10, y: 4)
        .onAppear {
            draftText = box.text
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                isFocused = true
            }
        }
        .onChange(of: box.id) { _ in
            draftText = box.text
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                isFocused = true
            }
        }
    }

    private func formatButton(
        _ label: String,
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
                .background(RoundedRectangle(cornerRadius: 6).fill(active ? Color.indigo.opacity(0.22) : Color.clear))
                .foregroundColor(active ? .indigo : .primary)
        }
        .buttonStyle(.plain)
    }
}

/// Preview sheet shown right after tapping "Screenshot" in Lasso so the user can inspect the image
/// before sharing via AirDrop / WhatsApp or copying to clipboard.
struct ScreenshotPreviewSheet: View {
    @Environment(\.dismiss) private var dismiss
    let image: UIImage
    let onShare: (UIImage) -> Void
    let onCopied: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 420)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                    )
                    .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
                    .padding(.horizontal, 20)

                HStack(spacing: 14) {
                    Button {
                        UIPasteboard.general.image = image
                        onCopied()
                    } label: {
                        Label("Copy Image", systemImage: "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)

                    Button {
                        onShare(image)
                    } label: {
                        Label("Share (AirDrop / WhatsApp)", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
                .padding(.horizontal, 20)
            }
            .padding(.vertical, 16)
            .navigationTitle("Screenshot Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// EOF: WorkspaceView.swift (TeachCanvas v1.3.0)
