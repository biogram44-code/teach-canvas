import Foundation
import SwiftUI
import UIKit
import PencilKit
import PDFKit

@MainActor
final class LibraryStore: ObservableObject {
    @Published var folders: [FolderItem] = []
    @Published var notebooks: [NotebookItem] = []

    // Goodnotes-style Library & Multi-Notebook Tabs state
    @Published var isShowingLibrary: Bool = false
    @Published var browsingFolderID: UUID? = nil
    @Published var openNotebookIDs: [UUID] = []
    @Published var selectedNotebookID: UUID? = nil
    @Published var selectedPageID: UUID? = nil

    // Persisted user preferences (synced to both UserDefaults and iCloud Drive settings.json)
    @Published var toolbarPosition: ToolbarPosition = .top { didSet { persistSettingsIfReady() } }
    @Published var pencilOnly: Bool = true { didSet { persistSettingsIfReady() } }
    @Published var useObjectEraser: Bool = true { didSet { persistSettingsIfReady() } }
    @Published var penStyle: PenStyle = .ballPen { didSet { persistSettingsIfReady() } }
    @Published var paletteColors: [CodableRGBA] = CodableRGBA.defaultTwelve { didSet { persistSettingsIfReady() } }

    // 3 Customizable Size & Line Style Slots for Pen, Highlighter, and Eraser
    @Published var penSlots: [SizePresetSlot] = SizePresetSlot.defaultPenSlots { didSet { persistSettingsIfReady() } }
    @Published var highlighterSlots: [SizePresetSlot] = SizePresetSlot.defaultHighlighterSlots { didSet { persistSettingsIfReady() } }
    @Published var eraserSlots: [SizePresetSlot] = SizePresetSlot.defaultEraserSlots { didSet { persistSettingsIfReady() } }
    @Published var selectedPenSlot: Int = 0 { didSet { persistSettingsIfReady() } }
    @Published var selectedHighlighterSlot: Int = 1 { didSet { persistSettingsIfReady() } }
    @Published var selectedEraserSlot: Int = 1 { didSet { persistSettingsIfReady() } }

    // Active drawing state
    @Published var activeTool: CanvasToolKind = .pen {
        didSet {
            if oldValue == .textBox && activeTool != .textBox {
                selectedTextBoxID = nil
                pruneEmptyTextBoxes(except: nil)
            }
        }
    }
    @Published var activeColor: UIColor = CodableRGBA.defaultTwelve[0].uiColor
    @Published var selectedPlacedImageID: UUID? = nil
    @Published var selectedTextBoxID: UUID? = nil

    // Revision counter bumped when Lasso / ShapeSnap / Dashed / Clear mutates PKDrawing programmatically
    @Published var drawingRevision: Int = 0
    // Revision counter bumped when a page thumbnail needs to refresh
    @Published var thumbnailRevision: Int = 0

    // In-app clipboard for Lasso Copy / Cut / Paste across pages & notebooks
    @Published var copiedStrokes: [PKStroke] = []

    // External folder storage state (iCloud Drive / Files)
    @Published var isUsingExternalFolder: Bool = false
    @Published var storageLocationName: String = "On This iPad (Local)"
    @Published var storageStatusMessage: String? = nil

    // Computed widths & stroke line style from active slots
    var penWidth: CGFloat { penSlots[safeSlotIndex(selectedPenSlot)].width }
    var highlighterWidth: CGFloat { highlighterSlots[safeSlotIndex(selectedHighlighterSlot)].width }
    var eraserWidth: CGFloat { eraserSlots[safeSlotIndex(selectedEraserSlot)].width }
    var activePenLineStyle: StrokeLineStyle { penSlots[safeSlotIndex(selectedPenSlot)].lineStyle }

    private var isBootstrapping: Bool = true

    // Lightweight caches so page switching and thumbnail previews feel instant
    private var drawingCache: [UUID: PKDrawing] = [:]
    private var imageCache: [String: UIImage] = [:]
    private var pdfDocCache: [String: PDFDocument] = [:]
    private var thumbnailCache: [UUID: UIImage] = [:]

    private let fileManager = FileManager.default
    private let localSandboxRoot: URL
    private var rootDirectory: URL
    private var activeSecurityScopedURL: URL? = nil
    private let bookmarkDefaultsKey = "tc.externalFolderBookmark"
    private let settingsDefaultsKey = "tc.appSettingsBundle.v1"

    private var drawingsDirectory: URL { rootDirectory.appendingPathComponent("drawings", isDirectory: true) }
    private var assetsDirectory: URL { rootDirectory.appendingPathComponent("assets", isDirectory: true) }
    private var indexFileURL: URL { rootDirectory.appendingPathComponent("index.json") }
    private var settingsFileURL: URL { rootDirectory.appendingPathComponent("settings.json") }

    init() {
        let docs = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let sandbox = docs.appendingPathComponent("TeachCanvasLibrary", isDirectory: true)
        self.localSandboxRoot = sandbox
        self.rootDirectory = sandbox

        loadSettingsFromUserDefaults()
        restoreExternalFolderBookmarkIfAvailable()
        ensureDirectories()
        loadSettingsFromFolderIfPresent()
        loadIndex()

        if folders.isEmpty && notebooks.isEmpty {
            seedStarterLibrary()
        }
        selectInitialNotebookIfNeeded()
        isBootstrapping = false
    }

    private func safeSlotIndex(_ idx: Int) -> Int {
        max(0, min(2, idx))
    }

    // MARK: - Settings Persistence (UserDefaults + iCloud Drive settings.json)

    private func makeSettingsBundle() -> AppSettingsBundle {
        AppSettingsBundle(
            schemaVersion: 1,
            toolbarPosition: toolbarPosition,
            pencilOnly: pencilOnly,
            useObjectEraser: useObjectEraser,
            penStyle: penStyle,
            paletteColors: paletteColors,
            penSlots: penSlots,
            highlighterSlots: highlighterSlots,
            eraserSlots: eraserSlots,
            selectedPenSlot: selectedPenSlot,
            selectedHighlighterSlot: selectedHighlighterSlot,
            selectedEraserSlot: selectedEraserSlot
        )
    }

    private func applySettingsBundle(_ bundle: AppSettingsBundle) {
        let prev = isBootstrapping
        isBootstrapping = true
        toolbarPosition = bundle.toolbarPosition
        pencilOnly = bundle.pencilOnly
        useObjectEraser = bundle.useObjectEraser
        penStyle = bundle.penStyle
        if bundle.paletteColors.count == 12 {
            paletteColors = bundle.paletteColors
            activeColor = bundle.paletteColors[0].uiColor
        }
        if bundle.penSlots.count == 3 { penSlots = bundle.penSlots }
        if bundle.highlighterSlots.count == 3 { highlighterSlots = bundle.highlighterSlots }
        if bundle.eraserSlots.count == 3 { eraserSlots = bundle.eraserSlots }
        selectedPenSlot = safeSlotIndex(bundle.selectedPenSlot)
        selectedHighlighterSlot = safeSlotIndex(bundle.selectedHighlighterSlot)
        selectedEraserSlot = safeSlotIndex(bundle.selectedEraserSlot)
        isBootstrapping = prev
    }

    private func loadSettingsFromUserDefaults() {
        if let data = UserDefaults.standard.data(forKey: settingsDefaultsKey),
           let decoded = try? JSONDecoder().decode(AppSettingsBundle.self, from: data) {
            applySettingsBundle(decoded)
        }
    }

    private func loadSettingsFromFolderIfPresent() {
        guard let data = try? Data(contentsOf: settingsFileURL),
              let decoded = try? JSONDecoder().decode(AppSettingsBundle.self, from: data) else {
            return
        }
        applySettingsBundle(decoded)
        UserDefaults.standard.set(data, forKey: settingsDefaultsKey)
    }

    private func persistSettingsIfReady() {
        guard !isBootstrapping else { return }
        let bundle = makeSettingsBundle()
        guard let data = try? JSONEncoder().encode(bundle) else { return }
        UserDefaults.standard.set(data, forKey: settingsDefaultsKey)
        let targetURL = settingsFileURL
        DispatchQueue.global(qos: .utility).async {
            try? data.write(to: targetURL, options: [.atomic])
        }
    }

    // MARK: - 12 Customizable Palette Colors & 3 Customizable Size/Style Slots

    func updatePaletteColor(at index: Int, color: UIColor) {
        guard paletteColors.indices.contains(index) else { return }
        paletteColors[index] = CodableRGBA(uiColor: color)
        activeColor = color
    }

    func resetPaletteColors() {
        paletteColors = CodableRGBA.defaultTwelve
        activeColor = paletteColors[0].uiColor
    }

    func activeSlotsForToolbar() -> [SizePresetSlot] {
        switch activeTool {
        case .highlighter: return highlighterSlots
        case .eraser: return eraserSlots
        default: return penSlots
        }
    }

    func activeSlotIndexForToolbar() -> Int {
        switch activeTool {
        case .highlighter: return safeSlotIndex(selectedHighlighterSlot)
        case .eraser: return safeSlotIndex(selectedEraserSlot)
        default: return safeSlotIndex(selectedPenSlot)
        }
    }

    func selectSizeSlot(_ index: Int) {
        let idx = safeSlotIndex(index)
        switch activeTool {
        case .highlighter:
            selectedHighlighterSlot = idx
        case .eraser:
            useObjectEraser = false
            selectedEraserSlot = idx
        default:
            selectedPenSlot = idx
        }
    }

    func updateSlotWidth(_ width: CGFloat, at index: Int) {
        let idx = safeSlotIndex(index)
        switch activeTool {
        case .highlighter:
            highlighterSlots[idx].width = max(8, min(48, width))
        case .eraser:
            useObjectEraser = false
            eraserSlots[idx].width = max(6, min(60, width))
        default:
            penSlots[idx].width = max(1, min(24, width))
        }
    }

    func updateSlotLineStyle(_ style: StrokeLineStyle, at index: Int) {
        let idx = safeSlotIndex(index)
        switch activeTool {
        case .highlighter:
            highlighterSlots[idx].lineStyle = style
        case .eraser:
            break
        default:
            penSlots[idx].lineStyle = style
        }
    }

    // MARK: - External Folder (iCloud Drive / Files) Storage

    private func restoreExternalFolderBookmarkIfAvailable() {
        guard let data = UserDefaults.standard.data(forKey: bookmarkDefaultsKey) else { return }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else { return }
        guard url.startAccessingSecurityScopedResource() else { return }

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
            clearCaches()
            folders = []
            notebooks = []
            openNotebookIDs = []
            loadSettingsFromFolderIfPresent()
            loadIndex()
            if let first = notebooks.first {
                openNotebook(first)
            } else {
                selectedNotebookID = nil
                selectedPageID = nil
                isShowingLibrary = true
            }
            drawingRevision += 1
            storageStatusMessage = "Loaded notes & settings from \"\(url.lastPathComponent)\""
        } else if previousRoot != url {
            migrateFiles(from: previousRoot, to: url)
            saveIndex()
            persistSettingsIfReady()
            clearCaches()
            drawingRevision += 1
            storageStatusMessage = "Moved notes & settings to \"\(url.lastPathComponent)\""
        } else {
            persistSettingsIfReady()
            storageStatusMessage = "Connected to \"\(url.lastPathComponent)\""
        }
        return true
    }

    func reloadFromDisk() {
        let prevNotebookID = selectedNotebookID
        let prevPageID = selectedPageID

        ensureDirectories()
        clearCaches()
        loadSettingsFromFolderIfPresent()
        loadIndex()

        // Keep only open tabs that still exist
        openNotebookIDs = openNotebookIDs.filter { id in notebooks.contains(where: { $0.id == id }) }

        if let prevNB = prevNotebookID, notebooks.contains(where: { $0.id == prevNB }) {
            selectedNotebookID = prevNB
            if !openNotebookIDs.contains(prevNB) { openNotebookIDs.append(prevNB) }
            if let nb = currentNotebook,
               let prevP = prevPageID,
               nb.pages.contains(where: { $0.id == prevP }) {
                selectedPageID = prevP
            } else {
                selectedPageID = currentNotebook?.pages.first?.id
            }
        } else if let first = notebooks.first {
            openNotebook(first)
        } else {
            selectedNotebookID = nil
            selectedPageID = nil
            isShowingLibrary = true
        }
        drawingRevision += 1
        storageStatusMessage = "Refreshed notes & settings from \"\(storageLocationName)\""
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
        openNotebookIDs = []
        loadIndex()
        if folders.isEmpty && notebooks.isEmpty {
            seedStarterLibrary()
        }
        if let first = notebooks.first {
            openNotebook(first)
        } else {
            selectedNotebookID = nil
            selectedPageID = nil
            isShowingLibrary = true
        }
        drawingRevision += 1
        storageStatusMessage = "Switched to local storage (iCloud folder kept untouched)"
    }

    @discardableResult
    func renameExternalFolder(to newName: String) -> Bool {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isUsingExternalFolder,
              !trimmed.isEmpty,
              let currentURL = activeSecurityScopedURL else { return false }

        let destURL = currentURL.deletingLastPathComponent().appendingPathComponent(trimmed, isDirectory: true)
        if destURL == currentURL { return true }

        do {
            try fileManager.moveItem(at: currentURL, to: destURL)
            if let newBookmark = try? destURL.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                UserDefaults.standard.set(newBookmark, forKey: bookmarkDefaultsKey)
            }
            activeSecurityScopedURL = destURL
            rootDirectory = destURL
            storageLocationName = destURL.lastPathComponent
            storageStatusMessage = "Renamed folder to \"\(destURL.lastPathComponent)\""
            return true
        } catch {
            storageStatusMessage = "iPadOS requires renaming this folder in the Files app, then tap Change Notes Folder."
            return false
        }
    }

    private func clearCaches() {
        drawingCache.removeAll()
        imageCache.removeAll()
        pdfDocCache.removeAll()
        thumbnailCache.removeAll()
        thumbnailRevision += 1
    }

    func thumbnail(for page: PageItem) -> UIImage {
        if let cached = thumbnailCache[page.id] {
            return cached
        }
        let drawing = loadDrawing(for: page.id)
        let rendered = PageRenderer.renderCompositeImage(page: page, drawing: drawing, store: self, scale: 0.22)
        thumbnailCache[page.id] = rendered
        return rendered
    }

    func invalidateThumbnail(for pageID: UUID) {
        thumbnailCache.removeValue(forKey: pageID)
        thumbnailRevision += 1
    }

    private func migrateFiles(from sourceRoot: URL, to destRoot: URL) {
        for sub in ["drawings", "assets"] {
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
        let index = LibraryIndex(schemaVersion: 2, folders: folders, notebooks: notebooks)
        if let data = try? JSONEncoder().encode(index) {
            try? data.write(to: indexFileURL, options: [.atomic])
        }
    }

    private func seedStarterLibrary() {
        let termFolder = FolderItem(name: "2026 Term 1", parentID: nil)
        let calcFolder = FolderItem(name: "Calculus 101", parentID: termFolder.id)
        let physicsFolder = FolderItem(name: "Physics 202", parentID: termFolder.id)

        let page1 = PageItem(paperColor: .white, paperPattern: .dotted, canvasPreset: .landscapeSlide)
        let page2 = PageItem(paperColor: .dark, paperPattern: .dotted, canvasPreset: .landscapeSlide)
        let sampleNotebook = NotebookItem(
            title: "Week 4 - Integration",
            folderID: calcFolder.id,
            defaultPaperColor: .white,
            defaultPaperPattern: .dotted,
            defaultCanvasPreset: .landscapeSlide,
            pages: [page1, page2]
        )

        self.folders = [termFolder, calcFolder, physicsFolder]
        self.notebooks = [sampleNotebook]
        self.browsingFolderID = calcFolder.id
        self.openNotebookIDs = [sampleNotebook.id]
        self.selectedNotebookID = sampleNotebook.id
        self.selectedPageID = page1.id
        self.isShowingLibrary = false
        saveIndex()
    }

    private func selectInitialNotebookIfNeeded() {
        if selectedNotebookID == nil, let first = notebooks.first {
            openNotebook(first)
        } else if let nb = currentNotebook {
            if !openNotebookIDs.contains(nb.id) { openNotebookIDs.append(nb.id) }
            if selectedPageID == nil { selectedPageID = nb.pages.first?.id }
        } else {
            isShowingLibrary = true
        }
    }

    // MARK: - Multi-Notebook Tabs & Selection Helpers

    var openNotebooks: [NotebookItem] {
        openNotebookIDs.compactMap { id in notebooks.first(where: { $0.id == id }) }
    }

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

    func openNotebook(_ notebook: NotebookItem) {
        if !openNotebookIDs.contains(notebook.id) {
            openNotebookIDs.append(notebook.id)
        }
        selectedNotebookID = notebook.id
        browsingFolderID = notebook.folderID
        selectedPageID = notebook.pages.first?.id
        selectedPlacedImageID = nil
        selectedTextBoxID = nil
        isShowingLibrary = false
    }

    func switchToTab(_ notebookID: UUID) {
        guard let nb = notebooks.first(where: { $0.id == notebookID }) else { return }
        selectedNotebookID = nb.id
        selectedPageID = nb.pages.first?.id
        selectedPlacedImageID = nil
        selectedTextBoxID = nil
        isShowingLibrary = false
    }

    func closeNotebookTab(_ notebookID: UUID) {
        guard let idx = openNotebookIDs.firstIndex(of: notebookID) else { return }
        openNotebookIDs.remove(at: idx)
        if selectedNotebookID == notebookID {
            if let nextID = openNotebookIDs[safe: max(0, idx - 1)] ?? openNotebookIDs.first {
                switchToTab(nextID)
            } else {
                selectedNotebookID = nil
                selectedPageID = nil
                isShowingLibrary = true
            }
        }
    }

    func goBackToLibrary() {
        if let nb = currentNotebook {
            browsingFolderID = nb.folderID
        }
        isShowingLibrary = true
    }

    func selectPage(_ pageID: UUID) {
        selectedPageID = pageID
        selectedPlacedImageID = nil
        selectedTextBoxID = nil
    }

    func goToPreviousPage() {
        guard let nb = currentNotebook else { return }
        let idx = currentPageIndex
        if idx > 0 { selectPage(nb.pages[idx - 1].id) }
    }

    func goToNextPage() {
        guard let nb = currentNotebook else { return }
        let idx = currentPageIndex
        if idx + 1 < nb.pages.count { selectPage(nb.pages[idx + 1].id) }
    }

    // MARK: - Recursive Folder Operations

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

    func parentFolderID(of folderID: UUID?) -> UUID? {
        guard let id = folderID else { return nil }
        return folders.first(where: { $0.id == id })?.parentID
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
            openNotebookIDs.removeAll { $0 == nb.id }
        }
        notebooks.removeAll { nb in
            guard let fid = nb.folderID else { return false }
            return idsToDelete.contains(fid)
        }
        folders.removeAll { idsToDelete.contains($0.id) }

        if let selFolder = browsingFolderID, idsToDelete.contains(selFolder) {
            browsingFolderID = nil
        }
        if let selNB = selectedNotebookID, !notebooks.contains(where: { $0.id == selNB }) {
            if let nextID = openNotebookIDs.first {
                switchToTab(nextID)
            } else {
                selectedNotebookID = nil
                selectedPageID = nil
                isShowingLibrary = true
            }
        }
        saveIndex()
    }

    // MARK: - Notebook Operations

    @discardableResult
    func createNotebook(
        title: String,
        folderID: UUID?,
        paperColor: PaperColor = .white,
        paperPattern: PaperPattern = .dotted,
        preset: CanvasSizePreset = .landscapeSlide
    ) -> NotebookItem {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstPage = PageItem(paperColor: paperColor, paperPattern: paperPattern, canvasPreset: preset)
        let notebook = NotebookItem(
            title: trimmed.isEmpty ? "Untitled Notebook" : trimmed,
            folderID: folderID,
            defaultPaperColor: paperColor,
            defaultPaperPattern: paperPattern,
            defaultCanvasPreset: preset,
            pages: [firstPage]
        )
        notebooks.insert(notebook, at: 0)
        openNotebook(notebook)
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
        openNotebookIDs.removeAll { $0 == id }
        if selectedNotebookID == id {
            if let nextID = openNotebookIDs.first {
                switchToTab(nextID)
            } else {
                selectedNotebookID = nil
                selectedPageID = nil
                isShowingLibrary = true
            }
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
        paperColor: PaperColor? = nil,
        paperPattern: PaperPattern? = nil,
        preset: CanvasSizePreset? = nil
    ) -> PageItem? {
        guard let idx = notebooks.firstIndex(where: { $0.id == notebookID }) else { return nil }
        let nb = notebooks[idx]
        let newPage = PageItem(
            paperColor: paperColor ?? nb.defaultPaperColor,
            paperPattern: paperPattern ?? nb.defaultPaperPattern,
            patternSpacing: nb.defaultPatternSpacing,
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
        copy.placedImages = source.placedImages.map { img in var c = img; c.id = UUID(); return c }
        copy.textBoxes = source.textBoxes.map { tb in var c = tb; c.id = UUID(); return c }
        let sourceDrawing = loadDrawing(for: source.id)
        saveDrawing(sourceDrawing, for: copy.id, bumpRevision: false)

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

    func updateCurrentPagePaperColor(_ color: PaperColor) {
        guard let nbID = selectedNotebookID,
              let pID = currentPage?.id,
              let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pID }) else { return }
        notebooks[nbIdx].pages[pIdx].paperColor = color
        notebooks[nbIdx].defaultPaperColor = color
        notebooks[nbIdx].updatedAt = Date()
        invalidateThumbnail(for: pID)
        saveIndex()
    }

    func updateCurrentPagePaperPattern(_ pattern: PaperPattern) {
        guard let nbID = selectedNotebookID,
              let pID = currentPage?.id,
              let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pID }) else { return }
        notebooks[nbIdx].pages[pIdx].paperPattern = pattern
        notebooks[nbIdx].defaultPaperPattern = pattern
        notebooks[nbIdx].updatedAt = Date()
        invalidateThumbnail(for: pID)
        saveIndex()
    }

    func updateCurrentPagePatternSpacing(_ spacing: CGFloat) {
        let clamped = max(18, min(80, spacing))
        guard let nbID = selectedNotebookID,
              let pID = currentPage?.id,
              let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pID }) else { return }
        notebooks[nbIdx].pages[pIdx].patternSpacing = clamped
        notebooks[nbIdx].defaultPatternSpacing = clamped
        notebooks[nbIdx].updatedAt = Date()
        invalidateThumbnail(for: pID)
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
        invalidateThumbnail(for: pID)
        saveIndex()
    }

    // MARK: - TextBox CRUD

    var selectedTextBox: TextBoxItem? {
        guard let id = selectedTextBoxID, let page = currentPage else { return nil }
        return page.textBoxes.first(where: { $0.id == id })
    }

    @discardableResult
    func addTextBox(at pagePoint: CGPoint) -> TextBoxItem? {
        pruneEmptyTextBoxes(except: nil)
        guard let nbID = selectedNotebookID,
              let pID = currentPage?.id,
              let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pID }) else { return nil }
        let pageSize = notebooks[nbIdx].pages[pIdx].pageSize
        let boxW: CGFloat = 340
        let boxH: CGFloat = 96
        let clampedX = max(20, min(pagePoint.x - boxW * 0.25, pageSize.width - boxW - 20))
        let clampedY = max(20, min(pagePoint.y - boxH * 0.25, pageSize.height - boxH - 20))

        let item = TextBoxItem(
            text: "",
            x: clampedX,
            y: clampedY,
            width: boxW,
            height: boxH,
            fontSize: 26,
            color: CodableRGBA(uiColor: activeColor)
        )
        notebooks[nbIdx].pages[pIdx].textBoxes.append(item)
        notebooks[nbIdx].updatedAt = Date()
        selectedTextBoxID = item.id
        saveIndex()
        return item
    }

    func updateTextBox(_ updated: TextBoxItem) {
        guard let nbID = selectedNotebookID,
              let pID = currentPage?.id,
              let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pID }),
              let tbIdx = notebooks[nbIdx].pages[pIdx].textBoxes.firstIndex(where: { $0.id == updated.id }) else { return }
        notebooks[nbIdx].pages[pIdx].textBoxes[tbIdx] = updated
        notebooks[nbIdx].updatedAt = Date()
        saveIndex()
    }

    func deleteTextBox(id: UUID) {
        guard let nbID = selectedNotebookID,
              let pID = currentPage?.id,
              let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pID }) else { return }
        notebooks[nbIdx].pages[pIdx].textBoxes.removeAll { $0.id == id }
        if selectedTextBoxID == id { selectedTextBoxID = nil }
        notebooks[nbIdx].updatedAt = Date()
        saveIndex()
    }

    func pruneEmptyTextBoxes(except keepID: UUID? = nil) {
        guard let nbID = selectedNotebookID,
              let pID = currentPage?.id,
              let nbIdx = notebooks.firstIndex(where: { $0.id == nbID }),
              let pIdx = notebooks[nbIdx].pages.firstIndex(where: { $0.id == pID }) else { return }
        let beforeCount = notebooks[nbIdx].pages[pIdx].textBoxes.count
        notebooks[nbIdx].pages[pIdx].textBoxes.removeAll { tb in
            tb.id != keepID && tb.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        if let sel = selectedTextBoxID,
           !notebooks[nbIdx].pages[pIdx].textBoxes.contains(where: { $0.id == sel }) {
            selectedTextBoxID = nil
        }
        if notebooks[nbIdx].pages[pIdx].textBoxes.count != beforeCount {
            notebooks[nbIdx].updatedAt = Date()
            saveIndex()
        }
    }

    // MARK: - Drawings Persistence

    func drawingURL(for pageID: UUID) -> URL {
        drawingsDirectory.appendingPathComponent("\(pageID.uuidString).pkdrawing")
    }

    func loadDrawing(for pageID: UUID) -> PKDrawing {
        if let cached = drawingCache[pageID] { return cached }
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

    func saveDrawing(_ drawing: PKDrawing, for pageID: UUID, bumpRevision: Bool = false) {
        drawingCache[pageID] = drawing
        thumbnailCache.removeValue(forKey: pageID)
        thumbnailRevision += 1
        let data = drawing.dataRepresentation()
        let url = drawingURL(for: pageID)
        DispatchQueue.global(qos: .utility).async {
            try? data.write(to: url, options: [.atomic])
        }
        if let nbID = selectedNotebookID,
           let idx = notebooks.firstIndex(where: { $0.id == nbID }) {
            notebooks[idx].updatedAt = Date()
        }
        if bumpRevision { drawingRevision += 1 }
    }

    func clearCurrentPageInk() {
        guard let pID = currentPage?.id else { return }
        saveDrawing(PKDrawing(), for: pID, bumpRevision: true)
    }

    // MARK: - PDF & Image Assets

    func assetURL(for filename: String) -> URL {
        assetsDirectory.appendingPathComponent(filename)
    }

    func loadAssetImage(named filename: String) -> UIImage? {
        if let cached = imageCache[filename] { return cached }
        let url = assetURL(for: filename)
        guard let data = try? Data(contentsOf: url),
              let image = UIImage(data: data) else { return nil }
        imageCache[filename] = image
        return image
    }

    func loadPDFDocument(named filename: String) -> PDFDocument? {
        if let cached = pdfDocCache[filename] { return cached }
        let url = assetURL(for: filename)
        guard let doc = PDFDocument(url: url) else { return nil }
        pdfDocCache[filename] = doc
        return doc
    }

    @discardableResult
    func importPDF(from sourceURL: URL, appendToCurrentNotebook: Bool) -> Bool {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: sourceURL),
              let pdfDoc = PDFDocument(data: data),
              pdfDoc.pageCount > 0 else { return false }

        let filename = "pdf_\(UUID().uuidString).pdf"
        let destURL = assetURL(for: filename)
        do { try data.write(to: destURL, options: [.atomic]) } catch { return false }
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
                paperColor: .white,
                paperPattern: .blank,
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
                folderID: browsingFolderID,
                defaultPaperColor: .white,
                defaultPaperPattern: .blank,
                defaultCanvasPreset: .landscapeSlide,
                pages: importedPages
            )
            notebooks.insert(notebook, at: 0)
            openNotebook(notebook)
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
        if selectedPlacedImageID == id { selectedPlacedImageID = nil }
        notebooks[nbIdx].updatedAt = Date()
        saveIndex()
    }

    // MARK: - PencilKit Active Tool Construction

    func currentPKTool() -> PKTool {
        switch activeTool {
        case .pen, .shape:
            return makePenTool(style: penStyle, color: activeColor, width: penWidth)
        case .highlighter:
            return PKInkingTool(.marker, color: activeColor.withAlphaComponent(0.32), width: highlighterWidth)
        case .eraser:
            if useObjectEraser {
                return PKEraserTool(.vector)
            } else {
                if #available(iOS 16.4, *) {
                    return PKEraserTool(.bitmap, width: eraserWidth)
                } else {
                    return PKEraserTool(.bitmap)
                }
            }
        case .lasso, .textBox, .laserPointer, .moveImages:
            return makePenTool(style: penStyle, color: activeColor, width: penWidth)
        }
    }

    private func makePenTool(style: PenStyle, color: UIColor, width: CGFloat) -> PKInkingTool {
        switch style {
        case .ballPen:
            if #available(iOS 17.0, *) {
                return PKInkingTool(.monoline, color: color, width: width)
            } else {
                return PKInkingTool(.pen, color: color, width: width)
            }
        case .fountainPen:
            if #available(iOS 17.0, *) {
                return PKInkingTool(.fountainPen, color: color, width: width)
            } else {
                return PKInkingTool(.pen, color: color, width: width)
            }
        case .brushPen:
            return PKInkingTool(.marker, color: color, width: max(width * 1.35, 4.0))
        }
    }

    // MARK: - 1-Tap Notebook Backup Export & Import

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
            formatVersion: 2,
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
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: sourceURL),
              let bundle = try? JSONDecoder().decode(NotebookBackupBundle.self, from: data) else {
            return nil
        }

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
        importedNotebook.folderID = browsingFolderID
        importedNotebook.updatedAt = Date()

        var newPages: [PageItem] = []
        for oldPage in bundle.notebook.pages {
            var newPage = oldPage
            newPage.id = UUID()
            if let oldPDF = oldPage.pdfFilename, let mapped = assetRenameMap[oldPDF] {
                newPage.pdfFilename = mapped
            }
            newPage.placedImages = oldPage.placedImages.map { img in
                var copy = img; copy.id = UUID()
                if let mapped = assetRenameMap[img.filename] { copy.filename = mapped }
                return copy
            }
            newPage.textBoxes = oldPage.textBoxes.map { tb in
                var copy = tb; copy.id = UUID(); return copy
            }
            if let b64 = bundle.drawingsBase64[oldPage.id.uuidString],
               let raw = Data(base64Encoded: b64),
               let drawing = try? PKDrawing(data: raw) {
                saveDrawing(drawing, for: newPage.id, bumpRevision: false)
            }
            newPages.append(newPage)
        }
        importedNotebook.pages = newPages.isEmpty ? [PageItem()] : newPages
        notebooks.insert(importedNotebook, at: 0)
        openNotebook(importedNotebook)
        saveIndex()
        return importedNotebook
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

// EOF: LibraryStore.swift (TeachCanvas v1.3.0)
