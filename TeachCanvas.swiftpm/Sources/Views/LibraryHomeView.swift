import SwiftUI
import UniformTypeIdentifiers

/// Goodnotes-style full-screen Library & Folder Browser:
/// - Grid of Folders, Subfolders, and Notebooks
/// - `< Back` button and breadcrumb bar to navigate folders & subfolders
/// - Tappable iCloud Drive folder menu, Search, + Folder, + Notebook, Import PDF, Settings
struct LibraryHomeView: View {
    @EnvironmentObject var store: LibraryStore

    @Binding var sharePayload: SharePayload?
    @Binding var showCreateFolder: Bool
    @Binding var createFolderParentID: UUID?
    @Binding var showCreateNotebook: Bool
    @Binding var createNotebookFolderID: UUID?
    @Binding var showSettings: Bool
    @Binding var moveNotebookTarget: NotebookItem?

    @State private var searchText: String = ""
    @State private var showFolderPicker: Bool = false
    @State private var showRenameExternalFolder: Bool = false
    @State private var showPDFImporter: Bool = false
    @State private var showBackupImporter: Bool = false
    @State private var renameFolderTarget: FolderItem? = nil
    @State private var renameNotebookTarget: NotebookItem? = nil
    @State private var folderPendingDelete: FolderItem? = nil
    @State private var notebookPendingDelete: NotebookItem? = nil

    private let columns = [
        GridItem(.adaptive(minimum: 175, maximum: 220), spacing: 18)
    ]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                topStatusAndBreadcrumbBar
                Divider()

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            searchResultsGrid
                        } else {
                            let childFolders = store.subfolders(of: store.browsingFolderID)
                            let childNotebooks = store.notebooks(in: store.browsingFolderID)

                            if !childFolders.isEmpty {
                                VStack(alignment: .leading, spacing: 12) {
                                    Text(store.browsingFolderID == nil ? "Folders" : "Subfolders")
                                        .font(.headline)
                                        .foregroundColor(.secondary)

                                    LazyVGrid(columns: columns, spacing: 16) {
                                        ForEach(childFolders) { folder in
                                            folderCard(folder)
                                        }
                                    }
                                }
                            }

                            VStack(alignment: .leading, spacing: 12) {
                                HStack {
                                    Text("Notebooks")
                                        .font(.headline)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                }

                                if childNotebooks.isEmpty && childFolders.isEmpty {
                                    emptyFolderState
                                } else if childNotebooks.isEmpty {
                                    Text("No notebooks in this folder yet — tap + Notebook to create one.")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                        .padding(.vertical, 10)
                                } else {
                                    LazyVGrid(columns: columns, spacing: 18) {
                                        ForEach(childNotebooks) { notebook in
                                            notebookCard(notebook)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(24)
                }
                .background(Color(.systemGroupedBackground))
            }
            .navigationTitle(currentFolderTitle)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, prompt: "Search notebooks & folders")
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarLeading) {
                    if store.browsingFolderID != nil {
                        Button {
                            store.browsingFolderID = store.parentFolderID(of: store.browsingFolderID)
                        } label: {
                            Label("Back", systemImage: "chevron.left")
                        }
                    }

                    if !store.openNotebooks.isEmpty {
                        Button {
                            store.isShowingLibrary = false
                        } label: {
                            Label("Open Tabs (\(store.openNotebooks.count))", systemImage: "rectangle.stack")
                                .font(.subheadline.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }

                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button {
                        createFolderParentID = store.browsingFolderID
                        showCreateFolder = true
                    } label: {
                        Label("New Folder", systemImage: "folder.badge.plus")
                    }

                    Button {
                        createNotebookFolderID = store.browsingFolderID
                        showCreateNotebook = true
                    } label: {
                        Label("New Notebook", systemImage: "doc.badge.plus")
                    }

                    Menu {
                        Button {
                            showPDFImporter = true
                        } label: {
                            Label("Import PDF as Notebook", systemImage: "doc.richtext")
                        }
                        Button {
                            showBackupImporter = true
                        } label: {
                            Label("Import Notebook Backup (.json)", systemImage: "square.and.arrow.down")
                        }
                    } label: {
                        Image(systemName: "doc.badge.arrow.up")
                    }

                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                }
            }
        }
        .fileImporter(
            isPresented: $showFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let folderURL = urls.first {
                store.connectExternalFolder(folderURL)
            }
        }
        .fileImporter(
            isPresented: $showPDFImporter,
            allowedContentTypes: [.pdf],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                _ = store.importPDF(from: url, appendToCurrentNotebook: false)
            }
        }
        .fileImporter(
            isPresented: $showBackupImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                _ = store.importNotebookBackup(from: url)
            }
        }
        .sheet(isPresented: $showRenameExternalFolder) {
            RenameItemSheet(title: "Rename Notes Folder", initialValue: store.storageLocationName) { newName in
                store.renameExternalFolder(to: newName)
            }
        }
        .sheet(item: $renameFolderTarget) { folder in
            RenameItemSheet(title: "Rename Folder", initialValue: folder.name) { newName in
                store.renameFolder(id: folder.id, newName: newName)
            }
        }
        .sheet(item: $renameNotebookTarget) { notebook in
            RenameItemSheet(title: "Rename Notebook", initialValue: notebook.title) { newTitle in
                store.renameNotebook(id: notebook.id, newTitle: newTitle)
            }
        }
        .alert("Delete Folder?", isPresented: Binding(
            get: { folderPendingDelete != nil },
            set: { if !$0 { folderPendingDelete = nil } }
        )) {
            Button("Cancel", role: .cancel) { folderPendingDelete = nil }
            Button("Delete", role: .destructive) {
                if let f = folderPendingDelete { store.deleteFolder(id: f.id) }
                folderPendingDelete = nil
            }
        } message: {
            Text("This will permanently delete \"\(folderPendingDelete?.name ?? "")\", all subfolders inside it, and their notebooks.")
        }
        .alert("Delete Notebook?", isPresented: Binding(
            get: { notebookPendingDelete != nil },
            set: { if !$0 { notebookPendingDelete = nil } }
        )) {
            Button("Cancel", role: .cancel) { notebookPendingDelete = nil }
            Button("Delete", role: .destructive) {
                if let nb = notebookPendingDelete { store.deleteNotebook(id: nb.id) }
                notebookPendingDelete = nil
            }
        } message: {
            Text("This will permanently delete \"\(notebookPendingDelete?.title ?? "")\" and all its pages.")
        }
    }

    private var currentFolderTitle: String {
        if let id = store.browsingFolderID,
           let folder = store.folders.first(where: { $0.id == id }) {
            return folder.name
        }
        return AppMeta.name
    }

    // MARK: - Breadcrumb & Tappable iCloud Storage Bar

    private var topStatusAndBreadcrumbBar: some View {
        HStack(spacing: 12) {
            // Breadcrumbs
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Button {
                        store.browsingFolderID = nil
                    } label: {
                        Label("Library", systemImage: "books.vertical")
                            .font(.caption.weight(store.browsingFolderID == nil ? .bold : .medium))
                            .foregroundColor(store.browsingFolderID == nil ? .indigo : .secondary)
                    }
                    .buttonStyle(.plain)

                    ForEach(store.breadcrumbPath(for: store.browsingFolderID)) { crumb in
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Button(crumb.name) {
                            store.browsingFolderID = crumb.id
                        }
                        .font(.caption.weight(store.browsingFolderID == crumb.id ? .bold : .medium))
                        .foregroundColor(store.browsingFolderID == crumb.id ? .indigo : .secondary)
                        .buttonStyle(.plain)
                    }
                }
            }

            Spacer()

            // Tappable iCloud Drive Folder menu
            if store.isUsingExternalFolder {
                Menu {
                    Button { showFolderPicker = true } label: {
                        Label("Change Notes Folder…", systemImage: "folder.badge.gearshape")
                    }
                    Button { showRenameExternalFolder = true } label: {
                        Label("Rename Folder…", systemImage: "pencil")
                    }
                    Button { store.reloadFromDisk() } label: {
                        Label("Refresh Notes & Settings", systemImage: "arrow.clockwise")
                    }
                    Divider()
                    Button(role: .destructive) { store.disconnectExternalFolder() } label: {
                        Label("Switch Back to Local Storage", systemImage: "ipad")
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "icloud.fill").foregroundColor(.indigo)
                        Text(store.storageLocationName).lineLimit(1)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
                    }
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.indigo.opacity(0.10), in: Capsule())
                }
                .buttonStyle(.plain)

                Button { store.reloadFromDisk() } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.indigo)
                }
                .buttonStyle(.plain)
                .help("Refresh from iCloud Drive")
            } else {
                Button {
                    showFolderPicker = true
                } label: {
                    Label("Link iCloud Drive Folder", systemImage: "icloud.and.arrow.up")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.indigo.opacity(0.12), in: Capsule())
                        .foregroundColor(.indigo)
                }
                .buttonStyle(.plain)
            }

            Text(AppMeta.displayVersion)
                .font(.caption2.monospaced())
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    // MARK: - Folder & Notebook Cards

    private func folderCard(_ folder: FolderItem) -> some View {
        let subCount = store.subfolders(of: folder.id).count
        let nbCount = store.notebooks(in: folder.id).count
        return Button {
            store.browsingFolderID = folder.id
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 38))
                        .foregroundColor(.indigo)
                    Spacer()
                }
                Text(folder.name)
                    .font(.headline)
                    .foregroundColor(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text("\(nbCount) \(nbCount == 1 ? "notebook" : "notebooks")" + (subCount > 0 ? " • \(subCount) folders" : ""))
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 128, alignment: .topLeading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.05), radius: 5, y: 2)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                createFolderParentID = folder.id
                showCreateFolder = true
            } label: {
                Label("New Subfolder", systemImage: "folder.badge.plus")
            }
            Button {
                createNotebookFolderID = folder.id
                showCreateNotebook = true
            } label: {
                Label("New Notebook Here", systemImage: "doc.badge.plus")
            }
            Divider()
            Button { renameFolderTarget = folder } label: {
                Label("Rename Folder", systemImage: "pencil")
            }
            Button(role: .destructive) { folderPendingDelete = folder } label: {
                Label("Delete Folder", systemImage: "trash")
            }
        }
    }

    private func notebookCard(_ notebook: NotebookItem) -> some View {
        let _ = store.thumbnailRevision
        let firstPage = notebook.pages.first
        let isOpenInTab = store.openNotebookIDs.contains(notebook.id)
        return Button {
            store.openNotebook(notebook)
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                ZStack(alignment: .topTrailing) {
                    if let page = firstPage {
                        Image(uiImage: store.thumbnail(for: page))
                            .resizable()
                            .scaledToFill()
                            .frame(height: 118)
                            .frame(maxWidth: .infinity)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(isOpenInTab ? Color.indigo : Color.secondary.opacity(0.25), lineWidth: isOpenInTab ? 2 : 1)
                            )
                    } else {
                        RoundedRectangle(cornerRadius: 12)
                            .fill(Color.white)
                            .frame(height: 118)
                            .overlay(
                                RoundedRectangle(cornerRadius: 12)
                                    .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                            )
                    }

                    if isOpenInTab {
                        Text("OPEN")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Color.indigo, in: Capsule())
                            .foregroundColor(.white)
                            .padding(8)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(notebook.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.primary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text("\(notebook.pages.count) \(notebook.pages.count == 1 ? "page" : "pages")")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
            .shadow(color: .black.opacity(0.05), radius: 5, y: 2)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button { store.openNotebook(notebook) } label: {
                Label("Open in Tab", systemImage: "rectangle.stack.badge.plus")
            }
            Button { renameNotebookTarget = notebook } label: {
                Label("Rename", systemImage: "pencil")
            }
            Button { moveNotebookTarget = notebook } label: {
                Label("Move to Folder…", systemImage: "folder")
            }
            Button {
                if let url = ExportManager.exportNotebookToPDF(notebook: notebook, store: store) {
                    sharePayload = SharePayload(items: [url])
                }
            } label: {
                Label("Share PDF (AirDrop / WhatsApp)", systemImage: "square.and.arrow.up")
            }
            Button {
                if let url = store.exportNotebookBackup(notebookID: notebook.id) {
                    sharePayload = SharePayload(items: [url])
                }
            } label: {
                Label("Export Editable Backup", systemImage: "externaldrive.badge.icloud")
            }
            Divider()
            Button(role: .destructive) { notebookPendingDelete = notebook } label: {
                Label("Delete Notebook", systemImage: "trash")
            }
        }
    }

    private var searchResultsGrid: some View {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matchedFolders = store.folders.filter { $0.name.localizedCaseInsensitiveContains(q) }
        let matchedNotebooks = store.notebooks.filter { $0.title.localizedCaseInsensitiveContains(q) }

        return VStack(alignment: .leading, spacing: 18) {
            if !matchedFolders.isEmpty {
                Text("Matching Folders").font(.headline).foregroundColor(.secondary)
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(matchedFolders) { folder in folderCard(folder) }
                }
            }
            if !matchedNotebooks.isEmpty {
                Text("Matching Notebooks").font(.headline).foregroundColor(.secondary)
                LazyVGrid(columns: columns, spacing: 18) {
                    ForEach(matchedNotebooks) { nb in notebookCard(nb) }
                }
            }
            if matchedFolders.isEmpty && matchedNotebooks.isEmpty {
                Text("No matching folders or notebooks.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var emptyFolderState: some View {
        VStack(spacing: 12) {
            Image(systemName: "folder")
                .font(.system(size: 42))
                .foregroundColor(.secondary.opacity(0.6))
            Text("This folder is empty")
                .font(.headline)
            HStack(spacing: 12) {
                Button {
                    createFolderParentID = store.browsingFolderID
                    showCreateFolder = true
                } label: {
                    Label("New Folder", systemImage: "folder.badge.plus")
                }
                .buttonStyle(.bordered)

                Button {
                    createNotebookFolderID = store.browsingFolderID
                    showCreateNotebook = true
                } label: {
                    Label("New Notebook", systemImage: "doc.badge.plus")
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}

// EOF: LibraryHomeView.swift (TeachCanvas v1.3.0)
