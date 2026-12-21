import Foundation
import SwiftUI
import UIKit
import PencilKit
import PDFKit

@MainActor
final class LibraryStore: ObservableObject {
    @Published var folders: [FolderItem] = []
    @Published var notebooks: [NotebookItem] = []

    @Published var selectedFolderID: UUID? = nil
    @Published var selectedNotebookID: UUID? = nil
    @Published var selectedPageID: UUID? = nil

    // User preferences (persisted in UserDefaults)
    @Published var toolbarPosition: ToolbarPosition = .top {
        didSet { UserDefaults.standard.set(toolbarPosition.rawValue, forKey: "tc.toolbarPosition") }
    }
    @Published var pencilOnly: Bool = true {
        didSet { UserDefaults.standard.set(pencilOnly, forKey: "tc.pencilOnly") }
    }
    @Published var useObjectEraser: Bool = true {
        didSet { UserDefaults.standard.set(useObjectEraser, forKey: "tc.useObjectEraser") }
    }

    // Active drawing state
    @Published var activeTool: CanvasToolKind = .pen
    @Published var activeColor: UIColor = InkPaletteColor.presets[0].uiColor
    @Published var penWidth: CGFloat = 3.5
    @Published var markerWidth: CGFloat = 8.0
    @Published var highlighterWidth: CGFloat = 22.0
    @Published var selectedPlacedImageID: UUID? = nil

    // External folder storage state (iCloud Drive / Files)
    @Published var isUsingExternalFolder: Bool = false
    @Published var storageLocationName: String = "On This iPad (Local)"
    @Published var storageStatusMessage: String? = nil

    // Lightweight caches so page switching feels instant
    private var drawingCache: [UUID: PKDrawing] = [:]
    private var imageCache: [String: UIImage] = [:]
    private var pdfDocCache: [String: PDFDocument] = [:]

    private let fileManager = FileManager.default
    private let localSandboxRoot: URL
    private var rootDirectory: URL
    private var activeSecurityScopedURL: URL? = nil
    private let bookmarkDefaultsKey = "tc.externalFolderBookmark"

    private var drawingsDirectory: URL {
        rootDirectory.appendingPathComponent("drawings", isDirectory: true)
    }
    private var assetsDirectory: URL {
        rootDirectory.appendingPathComponent("assets", isDirectory: true)
    }
    private var indexFileURL: URL {
        rootDirectory.appendingPathComponent("index.json")
    }

    init() {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let sandbox = docs.appendingPathComponent("TeachCanvasLibrary", isDirectory: true)
        self.localSandboxRoot = sandbox
        self.rootDirectory = sandbox

        loadPreferences()
        restoreExternalFolderBookmarkIfAvailable()
        ensureDirectories()
        loadIndex()

        if folders.isEmpty && notebooks.isEmpty {
            seedStarterLibrary()
        }
        selectInitialNotebookIfNeeded()
    }

    // MARK: - External Folder (iCloud Drive / Files) Storage

    private func restoreExternalFolderBookmarkIfAvailable() {
        guard let data = UserDefaults.standard.data(forKey: bookmarkDefaultsKey) else {
            return
        }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            return
        }
        guard url.startAccessingSecurityScopedResource() else {
            return
        }
        activeSecurityScopedURL = url
        rootDirectory = url
        isUsingExternalFolder = true
        storageLocationName = url.lastPathComponent

        if isStale, let refreshed = try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            UserDefaults.standard.set(refreshed, forKey: bookmarkDefaultsKey)
        }
    }

    /// Connects a user-selected iCloud Drive / Files folder as the persistent notes library.
    /// If the folder already has a TeachCanvas library (`index.json`), loads it directly (zero data loss on updates!).
    /// Otherwise, copies the current library into the new folder seamlessly.
    @discardableResult
    func connectExternalFolder(_ url: URL) -> Bool {
        guard url.startAccessingSecurityScopedResource() else {
            storageStatusMessage = "Could not access selected folder."
            return false
        }

        guard let bookmark = try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else {
            url.stopAccessingSecurityScopedResource()
            storageStatusMessage = "Could not save folder permission."
            return false
        }

        let previousRoot = rootDirectory
        let targetIndex = url.appendingPathComponent("index.json")
        let targetAlreadyHasLibrary = fileManager.fileExists(atPath: targetIndex.path)

        // Stop accessing any previous external folder before switching
        if let prevScoped = activeSecurityScopedURL, prevScoped != url {
            prevScoped.stopAccessingSecurityScopedResource()
        }

        activeSecurityScopedURL = url
        rootDirectory = url
        isUsingExternalFolder = true
        storageLocationName = url.lastPathComponent
        UserDefaults.standard.set(bookmark, forKey: bookmarkDefaultsKey)

        ensureDirectories()

        if targetAlreadyHasLibrary {
            // Load existing library from iCloud Drive / Files (app update or second iPad!)
            clearCaches()
            folders = []
            notebooks = []
            loadIndex()
            selectedNotebookID = notebooks.first?.id
            selectedFolderID = notebooks.first?.folderID
            selectedPageID = notebooks.first?.pages.first?.id
            storageStatusMessage = "Loaded existing notes from \"\(url.lastPathComponent)\""
        } else if previousRoot != url {
            // Migrate existing notes into the newly linked folder
            migrateFiles(from: previousRoot, to: url)
            saveIndex()
            clearCaches()
            storageStatusMessage = "Moved notes to \"\(url.lastPathComponent)\""
        } else {
            storageStatusMessage = "Connected to \"\(url.lastPathComponent)\""
        }
        return true
    }

    /// Reloads index and clears caches so changes synced via iCloud Drive from another iPad appear immediately.
    func reloadFromDisk() {
        let prevNotebookID = selectedNotebookID
        let prevPageID = selectedPageID

        ensureDirectories()
        clearCaches()
        loadIndex()

        if let prevNB = prevNotebookID, notebooks.contains(where: { $0.id == prevNB }) {
            selectedNotebookID = prevNB
            if let nb = currentNotebook,
               let prevP = prevPageID,
               nb.pages.contains(where: { $0.id == prevP }) {
                selectedPageID = prevP
            } else {
                selectedPageID = currentNotebook?.pages.first?.id
            }
        } else {
            selectedNotebookID = notebooks.first?.id
            selectedFolderID = notebooks.first?.folderID
            selectedPageID = notebooks.first?.pages.first?.id
        }
        objectWillChange.send()
        storageStatusMessage = "Refreshed from \"\(storageLocationName)\""
    }

    func disconnectExternalFolder() {
        activeSecurityScopedURL?.stopAccessingSecurityScopedResource()
        activeSecurityScopedURL = nil
        UserDefaults.standard.removeObject(forKey: bookmarkDefaultsKey)

        rootDirectory = localSandboxRoot
        isUsingExternalFolder = false
        storageLocationName = "On This iPad (Local)"
        ensureDirectories()
        clearCaches()
        folders = []
        notebooks = []
        loadIndex()
        if folders.isEmpty && notebooks.isEmpty {
            seedStarterLibrary()
        }
        selectedNotebookID = notebooks.first?.id
        selectedFolderID = notebooks.first?.folderID
        selectedPageID = notebooks.first?.pages.first?.id
        storageStatusMessage = "Switched to local storage (iCloud folder kept untouched)"
    }

    private func clearCaches() {
        drawingCache.removeAll()
        imageCache.removeAll()
        pdfDocCache.removeAll()
    }

    private func migrateFiles(from sourceRoot: URL, to destRoot: URL) {
        let subdirs = ["drawings", "assets"]
        for sub in subdirs {
            let srcDir = sourceRoot.appendingPathComponent(sub, isDirectory: true)
            let dstDir = destRoot.appendingPathComponent(sub, isDirectory: true)
            try? fileManager.createDirectory(at: dstDir, withIntermediateDirectories: true)
            guard let items = try? fileManager.contentsOfDirectory(atPath: srcDir.path) else { continue }
            for name in items {
                let srcFile = srcDir.appendingPathComponent(name)
                let dstFile = dstDir.appendingPathComponent(name)
                if !fileManager.fileExists(atPath: dstFile.path) {
                    try? fileManager.copyItem(at: srcFile, to: dstFile)
                }
            }
        }
    }

    // MARK: - Setup & Preferences

    private func loadPreferences() {
        if let rawPos = UserDefaults.standard.string(forKey: "tc.toolbarPosition"),
           let pos = ToolbarPosition(rawValue: rawPos) {
            self.toolbarPosition = pos
        }
        if UserDefaults.standard.object(forKey: "tc.pencilOnly") != nil {
            self.pencilOnly = UserDefaults.standard.bool(forKey: "tc.pencilOnly")
        }
        if UserDefaults.standard.object(forKey: "tc.useObjectEraser") != nil {
            self.useObjectEraser = UserDefaults.standard.bool(forKey: "tc.useObjectEraser")
        }
    }

    private func ensureDirectories() {
        try? fileManager.createDirectory(at: rootDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: drawingsDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: assetsDirectory, withIntermediateDirectories: true)
    }

    private func loadIndex() {
        guard let data = try? Data(contentsOf: indexFileURL),
              let decoded = try? JSONDecoder().decode(LibraryIndex.self, from: data) else {
            return
        }
        self.folders = decoded.folders
        self.notebooks = decoded.notebooks
    }

    func saveIndex() {
        let index = LibraryIndex(schemaVersion: 1, folders: folders, notebooks: notebooks)
        if let data = try? JSONEncoder().encode(index) {
            try? data.write(to: indexFileURL, options: [.atomic])
        }
    }

    private func seedStarterLibrary() {
        let termFolder = FolderItem(name: "2026 Term 1", parentID: nil)
        let calcFolder = FolderItem(name: "Calculus 101", parentID: termFolder.id)
        let physicsFolder = FolderItem(name: "Physics 202", parentID: termFolder.id)

        let page1 = PageItem(template: .dotted, canvasPreset: .landscapeSlide)
        let page2 = PageItem(template: .chalkboard, canvasPreset: .landscapeSlide)
        let sampleNotebook = NotebookItem(
            title: "Week 4 - Integration",
            folderID: calcFolder.id,
            defaultTemplate: .dotted,
            defaultCanvasPreset: .landscapeSlide,
            pages: [page1, page2]
        )

        self.folders = [termFolder, calcFolder, physicsFolder]
        self.notebooks = [sampleNotebook]
        self.selectedFolderID = calcFolder.id
        self.selectedNotebookID = sampleNotebook.id
        self.selectedPageID = page1.id
        saveIndex()
    }

    private func selectInitialNotebookIfNeeded() {
        if selectedNotebookID == nil, let first = notebooks.first {
            selectedNotebookID = first.id
            selectedFolderID = first.folderID
            selectedPageID = first.pages.first?.id
        } else if let nb = currentNotebook, selectedPageID == nil {
            selectedPageID = nb.pages.first?.id
        }
    }

    // MARK: - Selection Helpers

    var currentNotebook: NotebookItem? {
        guard let id = selectedNotebookID else { return nil }
        return notebooks.first(where: { $0.id == id })
    }

    var currentPage: PageItem? {
        guard let nb = currentNotebook else { return nil }
        if let pageID = selectedPageID, let found = nb.pages.first(where: { $0.id == pageID }) {
            return found
        }
        return nb.pages.first
    }

    var currentPageIndex: Int {
        guard let nb = currentNotebook, let pageID = currentPage?.id else { return 0 }
        return nb.pages.firstIndex(where: { $0.id == pageID }) ?? 0
    }

    func selectNotebook(_ notebook: NotebookItem) {
        selectedNotebookID = notebook.id
        selectedFolderID = notebook.folderID
        selectedPageID = notebook.pages.first?.id
        selectedPlacedImageID = nil
    }

    func selectPage(_ pageID: UUID) {
        selectedPageID = pageID
        selectedPlacedImageID = nil
    }

    func goToPreviousPage() {
        guard let nb = currentNotebook else { return }
        let idx = currentPageIndex
        if idx > 0 {
            selectPage(nb.pages[idx - 1].id)
        }
    }

    func goToNextPage() {
        guard let nb = currentNotebook else { return }
        let idx = currentPageIndex
        if idx + 1 < nb.pages.count {
            selectPage(nb.pages[idx + 1].id)
        }
    }

    // MARK: - Recursive Folder Operations (Subfolders Supported)

    func subfolders(of parentID: UUID?) -> [FolderItem] {
        folders
            .filter { $0.parentID == parentID }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func notebooks(in folderID: UUID?) -> [NotebookItem] {
        notebooks
            .filter { $0.folderID == folderID }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    func breadcrumbPath(for folderID: UUID?) -> [FolderItem] {
        var result: [FolderItem] = []
        var visited: Set<UUID> = []
        var cursor = folderID
        while let id = cursor, !visited.contains(id),
              let folder = folders.first(where: { $0.id == id }) {
            visited.insert(id)
            result.insert(folder, at: 0)
            cursor = folder.parentID
        }
        return result
    }

    func allDescendantFolderIDs(of folderID: UUID) -> Set<UUID> {
        var collected: Set<UUID> = [folderID]
        var queue: [UUID] = [folderID]
        while !queue.isEmpty {
            let current = queue.removeFirst()
            for child in folders where child.parentID == current {
                if !collected.contains(child.id) {
                    collected.insert(child.id)
                    queue.append(child.id)
                }
            }
        }
        return collected
    }

    @discardableResult
    func createFolder(name: String, parentID: UUID? = nil) -> FolderItem {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = FolderItem(name: trimmed.isEmpty ? "Untitled Folder" : trimmed, parentID: parentID)
        folders.append(folder)
        saveIndex()
        return folder
    }

    func renameFolder(id: UUID, newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = folders.firstIndex(where: { $0.id == id }) else { return }
        folders[idx].name = trimmed
        saveIndex()
    }

    func deleteFolder(id: UUID) {
        let idsToDelete = allDescendantFolderIDs(of: id)
        let notebooksToDelete = notebooks.filter { nb in
            guard let fid = nb.folderID else { return false }
            return idsToDelete.contains(fid)
        }
        for nb in notebooksToDelete {
            cleanupFiles(for: nb)
        }
        notebooks.removeAll { nb in
            guard let fid = nb.folderID else { return false }
            return idsToDelete.contains(fid)
        }
        folders.removeAll { idsToDelete.contains($0.id) }

        if let selFolder = selectedFolderID, idsToDelete.contains(selFolder) {
            selectedFolderID = nil
        }
        if let selNB = selectedNotebookID, !notebooks.contains(where: { $0.id == selNB }) {
            selectedNotebookID = notebooks.first?.id
            selectedPageID = currentNotebook?.pages.first?.id
        }
        saveIndex()
    }

    // MARK: - Notebook Operations

    @discardableResult
    func createNotebook(
        title: String,
        folderID: UUID?,
        template: PageTemplate = .dotted,
        preset: CanvasSizePreset = .landscapeSlide
    ) -> NotebookItem {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstPage = PageItem(template: template, canvasPreset: preset)
        let notebook = NotebookItem(
            title: trimmed.isEmpty ? "Untitled Notebook" : trimmed,
            folderID: folderID,
            defaultTemplate: template,
            defaultCanvasPreset: preset,
            pages: [firstPage]
        )
        notebooks.insert(notebook, at: 0)
        selectNotebook(notebook)
        saveIndex()
        return notebook
    }

    func renameNotebook(id: UUID, newTitle: String) {
        let trimmed = newTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let idx = notebooks.firstIndex(where: { $0.id == id }) else { return }
        notebooks[idx].title = trimmed
        notebooks[idx].updatedAt = Date()
        saveIndex()
    }

    func moveNotebook(id: UUID, toFolderID: UUID?) {
        guard let idx = notebooks.firstIndex(where: { $0.id == id }) else { return }
        notebooks[idx].folderID = toFolderID
        notebooks[idx].updatedAt = Date()
        saveIndex()
    }

    func deleteNotebook(id: UUID) {
        guard let idx = notebooks.firstIndex(where: { $0.id == id }) else { return }
        let removed = notebooks.remove(at: idx)
        cleanupFiles(for: removed)
        if selectedNotebookID == id {
            selectedNotebookID = notebooks.first?.id
            selectedPageID = currentNotebook?.pages.first?.id
        }
        saveIndex()
    }

    private func cleanupFiles(for notebook: NotebookItem) {
        for page in notebook.pages {
            drawingCache.removeValue(forKey: page.id)
            try? fileManager.removeItem(at: drawingURL(for: page.id))
        }
    }

    // MARK: - Page Operations

    @discardableResult
    func addPage(
        to notebookID: UUID,
        template: PageTemplate? = nil,
        preset: CanvasSizePreset? = nil
    ) -> PageItem? {
        guard let idx = notebooks.firstIndex(where: { $0.id == notebookID }) else { return nil }
        let nb = notebooks[idx]
        let newPage = PageItem(
            template: template ?? nb.defaultTemplate,
            canvasPreset: preset ?? nb.defaultCanvasPreset
        )
        notebooks[idx].pages.append(newPage)
        notebooks[idx].updatedAt = Date()
        selectedPageID = newPage.id
        saveIndex()
        return newPage
    }

    func duplicatePage(pageID: UUID, in notebookID: UUID) {
        guard let nbIdx = notebooks.firstIndex(where: { $0.id == notebookID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pageID }) else { return }
        let source = notebooks[nbIdx].pages[pIdx]
        var copy = source
        copy.id = UUID()
        copy.placedImages = source.placedImages.map { img in
            var c = img
            c.id = UUID()
            return c
        }
        let sourceDrawing = loadDrawing(for: source.id)
        saveDrawing(sourceDrawing, for: copy.id)

        notebooks[nbIdx].pages.insert(copy, at: pIdx + 1)
        notebooks[nbIdx].updatedAt = Date()
        selectedPageID = copy.id
        saveIndex()
    }

    func deletePage(pageID: UUID, in notebookID: UUID) {
        guard let nbIdx = notebooks.firstIndex(where: { $0.id == notebookID }),
              notebooks[nbIdx].pages.count > 1,
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pageID }) else { return }
        notebooks[nbIdx].pages.remove(at: pIdx)
        drawingCache.removeValue(forKey: pageID)
        try? fileManager.removeItem(at: drawingURL(for: pageID))
        notebooks[nbIdx].updatedAt = Date()

        if selectedPageID == pageID {
            let newIdx = min(pIdx, notebooks[nbIdx].pages.count - 1)
            selectedPageID = notebooks[nbIdx].pages[newIdx].id
        }
        saveIndex()
    }

    func movePage(pageID: UUID, in notebookID: UUID, offset: Int) {
        guard let nbIdx = notebooks.firstIndex(where: { $0.id == notebookID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pageID }) else { return }
        let targetIdx = pIdx + offset
        guard targetIdx >= 0 && targetIdx < notebooks[nbIdx].pages.count else { return }
        let page = notebooks[nbIdx].pages.remove(at: pIdx)
        notebooks[nbIdx].pages.insert(page, at: targetIdx)
        notebooks[nbIdx].updatedAt = Date()
        saveIndex()
    }

    func updateCurrentPageTemplate(_ template: PageTemplate) {
        guard let nbID = selectedNotebookID,
              let pID = currentPage?.id,
              let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pID }) else { return }
        notebooks[nbIdx].pages[pIdx].template = template
        notebooks[nbIdx].defaultTemplate = template
        notebooks[nbIdx].updatedAt = Date()
        if template == .chalkboard && activeColor == InkPaletteColor.presets[0].uiColor {
            activeColor = InkPaletteColor.presets.last?.uiColor ?? .white
        } else if template != .chalkboard && activeColor == InkPaletteColor.presets.last?.uiColor {
            activeColor = InkPaletteColor.presets[0].uiColor
        }
        saveIndex()
    }

    func updateCurrentPageSize(_ preset: CanvasSizePreset) {
        guard let nbID = selectedNotebookID,
              let pID = currentPage?.id,
              let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pID }) else { return }
        notebooks[nbIdx].pages[pIdx].canvasPreset = preset
        notebooks[nbIdx].pages[pIdx].customWidth = nil
        notebooks[nbIdx].pages[pIdx].customHeight = nil
        notebooks[nbIdx].defaultCanvasPreset = preset
        notebooks[nbIdx].updatedAt = Date()
        saveIndex()
    }

    // MARK: - Drawings Persistence (Zero-Lag Binary PKDrawing)

    func drawingURL(for pageID: UUID) -> URL {
        drawingsDirectory.appendingPathComponent("\(pageID.uuidString).pkdrawing")
    }

    func loadDrawing(for pageID: UUID) -> PKDrawing {
        if let cached = drawingCache[pageID] {
            return cached
        }
        let url = drawingURL(for: pageID)
        if let data = try? Data(contentsOf: url),
           let drawing = try? PKDrawing(data: data) {
            drawingCache[pageID] = drawing
            return drawing
        }
        let empty = PKDrawing()
        drawingCache[pageID] = empty
        return empty
    }

    func saveDrawing(_ drawing: PKDrawing, for pageID: UUID) {
        drawingCache[pageID] = drawing
        let data = drawing.dataRepresentation()
        let url = drawingURL(for: pageID)
        DispatchQueue.global(qos: .utility).async {
            try? data.write(to: url, options: [.atomic])
        }
        if let nbID = selectedNotebookID,
           let idx = notebooks.firstIndex(where: { $0.id == nbID }) {
            notebooks[idx].updatedAt = Date()
        }
    }

    func clearCurrentPageInk() {
        guard let pID = currentPage?.id else { return }
        saveDrawing(PKDrawing(), for: pID)
        objectWillChange.send()
    }

    // MARK: - PDF & Image Assets

    func assetURL(for filename: String) -> URL {
        assetsDirectory.appendingPathComponent(filename)
    }

    func loadAssetImage(named filename: String) -> UIImage? {
        if let cached = imageCache[filename] {
            return cached
        }
        let url = assetURL(for: filename)
        guard let data = try? Data(contentsOf: url),
              let image = UIImage(data: data) else { return nil }
        imageCache[filename] = image
        return image
    }

    func loadPDFDocument(named filename: String) -> PDFDocument? {
        if let cached = pdfDocCache[filename] {
            return cached
        }
        let url = assetURL(for: filename)
        guard let doc = PDFDocument(url: url) else { return nil }
        pdfDocCache[filename] = doc
        return doc
    }

    @discardableResult
    func importPDF(from sourceURL: URL, appendToCurrentNotebook: Bool) -> Bool {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { sourceURL.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: sourceURL),
              let pdfDoc = PDFDocument(data: data),
              pdfDoc.pageCount > 0 else {
            return false
        }

        let filename = "pdf_\(UUID().uuidString).pdf"
        let destURL = assetURL(for: filename)
        do {
            try data.write(to: destURL, options: [.atomic])
        } catch {
            return false
        }
        pdfDocCache[filename] = pdfDoc

        var importedPages: [PageItem] = []
        for idx in 0..<pdfDoc.pageCount {
            var width: CGFloat = 1400
            var height: CGFloat = 1050
            if let pdfPage = pdfDoc.page(at: idx) {
                let bounds = pdfPage.bounds(for: .mediaBox)
                if bounds.width > 0 && bounds.height > 0 {
                    let targetMax: CGFloat = 1400
                    let scale = targetMax / max(bounds.width, bounds.height)
                    width = round(bounds.width * scale)
                    height = round(bounds.height * scale)
                }
            }
            importedPages.append(PageItem(
                template: .blank,
                canvasPreset: .landscapeSlide,
                customWidth: width,
                customHeight: height,
                pdfFilename: filename,
                pdfPageIndex: idx
            ))
        }

        if appendToCurrentNotebook,
           let nbID = selectedNotebookID,
           let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }) {
            notebooks[nbIdx].pages.append(contentsOf: importedPages)
            notebooks[nbIdx].updatedAt = Date()
            selectedPageID = importedPages.first?.id
        } else {
            let title = sourceURL.deletingPathExtension().lastPathComponent
            let notebook = NotebookItem(
                title: title.isEmpty ? "Imported PDF" : title,
                folderID: selectedFolderID,
                defaultTemplate: .blank,
                defaultCanvasPreset: .landscapeSlide,
                pages: importedPages
            )
            notebooks.insert(notebook, at: 0)
            selectNotebook(notebook)
        }
        saveIndex()
        return true
    }

    func addImageToCurrentPage(_ image: UIImage) {
        guard let nbID = selectedNotebookID,
              let pID = currentPage?.id,
              let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pID }),
              let pngData = image.jpegData(compressionQuality: 0.9) ?? image.pngData() else { return }

        let filename = "img_\(UUID().uuidString).jpg"
        let destURL = assetURL(for: filename)
        try? pngData.write(to: destURL, options: [.atomic])
        imageCache[filename] = image

        let pageSize = notebooks[nbIdx].pages[pIdx].pageSize
        let maxDim: CGFloat = min(pageSize.width, pageSize.height) * 0.42
        let aspect = image.size.height > 0 ? (image.size.width / image.size.height) : 1.0
        let width: CGFloat = aspect >= 1 ? maxDim : maxDim * aspect
        let height: CGFloat = aspect >= 1 ? maxDim / max(aspect, 0.1) : maxDim

        let item = PlacedImageItem(
            filename: filename,
            x: (pageSize.width - width) / 2,
            y: (pageSize.height - height) / 2,
            width: width,
            height: height
        )
        notebooks[nbIdx].pages[pIdx].placedImages.append(item)
        notebooks[nbIdx].updatedAt = Date()
        selectedPlacedImageID = item.id
        activeTool = .moveImages
        saveIndex()
    }

    func updatePlacedImage(_ updated: PlacedImageItem) {
        guard let nbID = selectedNotebookID,
              let pID = currentPage?.id,
              let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pID }),
              let imgIdx = notebooks[nbIdx].pages[pIdx].placedImages.firstIndex(where: { $0.id == updated.id }) else { return }
        notebooks[nbIdx].pages[pIdx].placedImages[imgIdx] = updated
        notebooks[nbIdx].updatedAt = Date()
        saveIndex()
    }

    func deletePlacedImage(id: UUID) {
        guard let nbID = selectedNotebookID,
              let pID = currentPage?.id,
              let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pID }) else { return }
        notebooks[nbIdx].pages[pIdx].placedImages.removeAll { $0.id == id }
        if selectedPlacedImageID == id {
            selectedPlacedImageID = nil
        }
        notebooks[nbIdx].updatedAt = Date()
        saveIndex()
    }

    // MARK: - PencilKit Active Tool Construction

    func currentPKTool() -> PKTool {
        switch activeTool {
        case .pen:
            return PKInkingTool(.pen, color: activeColor, width: penWidth)
        case .marker:
            return PKInkingTool(.marker, color: activeColor, width: markerWidth)
        case .highlighter:
            return PKInkingTool(.marker, color: activeColor.withAlphaComponent(0.32), width: highlighterWidth)
        case .eraser:
            return PKEraserTool(useObjectEraser ? .vector : .bitmap)
        case .lassoInk:
            return PKLassoTool()
        case .laserPointer, .lassoShare, .moveImages:
            return PKInkingTool(.pen, color: activeColor, width: penWidth)
        }
    }

    // MARK: - 1-Tap Notebook Backup Export & Import (for AirDrop / iCloud Drive between iPads)

    func exportNotebookBackup(notebookID: UUID) -> URL? {
        guard let notebook = notebooks.first(where: { $0.id == notebookID }) else { return nil }
        var drawingsMap: [String: String] = [:]
        var assetsMap: [String: String] = [:]

        for page in notebook.pages {
            let drawing = loadDrawing(for: page.id)
            drawingsMap[page.id.uuidString] = drawing.dataRepresentation().base64EncodedString()

            if let pdfName = page.pdfFilename, assetsMap[pdfName] == nil,
               let data = try? Data(contentsOf: assetURL(for: pdfName)) {
                assetsMap[pdfName] = data.base64EncodedString()
            }
            for img in page.placedImages where assetsMap[img.filename] == nil {
                if let data = try? Data(contentsOf: assetURL(for: img.filename)) {
                    assetsMap[img.filename] = data.base64EncodedString()
                }
            }
        }

        let bundle = NotebookBackupBundle(
            formatVersion: 1,
            appVersion: AppMeta.version,
            notebook: notebook,
            drawingsBase64: drawingsMap,
            assetsBase64: assetsMap
        )
        guard let encoded = try? JSONEncoder().encode(bundle) else { return nil }
        let safeTitle = notebook.title
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
        let outURL = fileManager.temporaryDirectory
            .appendingPathComponent("\(safeTitle).teachcanvas.json")
        do {
            try encoded.write(to: outURL, options: [.atomic])
            return outURL
        } catch {
            return nil
        }
    }

    @discardableResult
    func importNotebookBackup(from sourceURL: URL) -> NotebookItem? {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { sourceURL.stopAccessingSecurityScopedResource() }
        }
        guard let data = try? Data(contentsOf: sourceURL),
              let bundle = try? JSONDecoder().decode(NotebookBackupBundle.self, from: data) else {
            return nil
        }

        // Write assets with fresh names to avoid collisions
        var assetRenameMap: [String: String] = [:]
        for (oldName, b64) in bundle.assetsBase64 {
            guard let assetData = Data(base64Encoded: b64) else { continue }
            let ext = (oldName as NSString).pathExtension
            let newName = "imp_\(UUID().uuidString).\(ext.isEmpty ? "dat" : ext)"
            try? assetData.write(to: assetURL(for: newName), options: [.atomic])
            assetRenameMap[oldName] = newName
        }

        var importedNotebook = bundle.notebook
        importedNotebook.id = UUID()
        importedNotebook.folderID = selectedFolderID
        importedNotebook.updatedAt = Date()

        var newPages: [PageItem] = []
        for oldPage in bundle.notebook.pages {
            var newPage = oldPage
            newPage.id = UUID()
            if let oldPDF = oldPage.pdfFilename, let mapped = assetRenameMap[oldPDF] {
                newPage.pdfFilename = mapped
            }
            newPage.placedImages = oldPage.placedImages.map { img in
                var copy = img
                copy.id = UUID()
                if let mapped = assetRenameMap[img.filename] {
                    copy.filename = mapped
                }
                return copy
            }
            if let b64 = bundle.drawingsBase64[oldPage.id.uuidString],
               let raw = Data(base64Encoded: b64),
               let drawing = try? PKDrawing(data: raw) {
                saveDrawing(drawing, for: newPage.id)
            }
            newPages.append(newPage)
        }
        importedNotebook.pages = newPages.isEmpty ? [PageItem()] : newPages
        notebooks.insert(importedNotebook, at: 0)
        selectNotebook(importedNotebook)
        saveIndex()
        return importedNotebook
    }
}

// EOF: LibraryStore.swift (TeachCanvas v1.0.0)
