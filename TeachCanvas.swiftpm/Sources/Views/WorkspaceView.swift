import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct WorkspaceView: View {
    @EnvironmentObject var store: LibraryStore
    @StateObject private var controller = CanvasController()

    @Binding var sharePayload: SharePayload?
    @Binding var showPresentation: Bool
    @Binding var showCreateNotebook: Bool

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
                        DrawingToolbarView(store: store, controller: controller)
                    }

                    HStack(spacing: 0) {
                        if store.toolbarPosition == .left {
                            DrawingToolbarView(store: store, controller: controller)
                        }

                        canvasStage(notebook: notebook, page: page)

                        if store.toolbarPosition == .right {
                            DrawingToolbarView(store: store, controller: controller)
                        }
                    }

                    if store.toolbarPosition == .bottom {
                        DrawingToolbarView(store: store, controller: controller)
                    }
                }
                .toolbar {
                    ToolbarItem(placement: .principal) {
                        breadcrumbTitle(notebook: notebook)
                    }

                    ToolbarItemGroup(placement: .navigationBarTrailing) {
                        // Page navigation + Add Page
                        HStack(spacing: 4) {
                            Button {
                                store.goToPreviousPage()
                            } label: {
                                Image(systemName: "chevron.left")
                            }
                            .disabled(store.currentPageIndex <= 0)

                            Text("\(store.currentPageIndex + 1)/\(notebook.pages.count)")
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .foregroundColor(.secondary)

                            Button {
                                store.goToNextPage()
                            } label: {
                                Image(systemName: "chevron.right")
                            }
                            .disabled(store.currentPageIndex + 1 >= notebook.pages.count)

                            Button {
                                store.addPage(to: notebook.id)
                            } label: {
                                Image(systemName: "plus.rectangle.on.rectangle")
                            }
                            .help("Add Page")
                        }

                        // Paper Templates & Canvas Size
                        Menu {
                            Section("Paper Template") {
                                ForEach(PageTemplate.allCases) { tpl in
                                    Button {
                                        store.updateCurrentPageTemplate(tpl)
                                    } label: {
                                        Label(tpl.title, systemImage: tpl.systemImage)
                                    }
                                }
                            }
                            Section("Canvas Size") {
                                ForEach(CanvasSizePreset.allCases) { preset in
                                    Button {
                                        store.updateCurrentPageSize(preset)
                                    } label: {
                                        Text(preset.title)
                                    }
                                }
                            }
                            Divider()
                            Button {
                                controller.zoomToFit()
                            } label: {
                                Label("Fit Page to Screen", systemImage: "arrow.up.left.and.arrow.down.right")
                            }
                            Button(role: .destructive) {
                                showClearPageAlert = true
                            } label: {
                                Label("Clear Ink on Page", systemImage: "trash")
                            }
                        } label: {
                            Image(systemName: "square.grid.2x2")
                        }
                        .help("Templates & Page Size")

                        // Import PDF / Slides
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
                            Divider()
                            Button {
                                showBackupImporter = true
                            } label: {
                                Label("Import Notebook Backup (.json)", systemImage: "square.and.arrow.down")
                            }
                        } label: {
                            Image(systemName: "doc.badge.arrow.up")
                        }
                        .help("Import PDF or Backup")

                        // Insert Image (Photos or Files)
                        Menu {
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                Label("From Photos Library", systemImage: "photo.on.rectangle")
                            }
                            Button {
                                showImageFileImporter = true
                            } label: {
                                Label("From Files / iCloud Drive", systemImage: "folder")
                            }
                            if !page.placedImages.isEmpty {
                                Divider()
                                Button {
                                    store.activeTool = (store.activeTool == .moveImages) ? .pen : .moveImages
                                } label: {
                                    Label(
                                        store.activeTool == .moveImages ? "Done Arranging Images" : "Move / Resize Images",
                                        systemImage: "arrow.up.and.down.and.arrow.left.and.right"
                                    )
                                }
                            }
                        } label: {
                            Image(systemName: "photo.badge.plus")
                        }
                        .help("Insert Image")

                        // Present Mode
                        Button {
                            showPresentation = true
                        } label: {
                            Image(systemName: "play.rectangle.fill")
                                .foregroundColor(.indigo)
                        }
                        .help("Presentation Mode + Laser Pointer")

                        // Share & Export (AirDrop / WhatsApp / PDF / PNG / Lasso)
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
                                store.activeTool = .lassoShare
                            } label: {
                                Label("Lasso & Share Snippet", systemImage: "crop")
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
                    showToast("Image added — drag to position or resize")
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
                        showToast("Image added — drag to position or resize")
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
            } else if store.activeTool == .lassoShare {
                LassoShareOverlay(store: store, controller: controller, page: page) { croppedImage in
                    store.activeTool = .pen
                    sharePayload = SharePayload(items: [croppedImage])
                }
            }

            if store.activeTool == .moveImages {
                HStack(spacing: 12) {
                    Image(systemName: "hand.point.up.left.fill")
                    Text("Drag images to move • Bottom-right dot to resize")
                        .font(.caption.weight(.medium))
                    Button("Done") {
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

// EOF: WorkspaceView.swift (TeachCanvas v1.0.0)
