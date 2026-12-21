import SwiftUI
import UniformTypeIdentifiers

struct SidebarView: View {
    @EnvironmentObject var store: LibraryStore

    @Binding var sharePayload: SharePayload?
    @Binding var showCreateFolder: Bool
    @Binding var createFolderParentID: UUID?
    @Binding var showCreateNotebook: Bool
    @Binding var createNotebookFolderID: UUID?
    @Binding var showSettings: Bool
    @Binding var moveNotebookTarget: NotebookItem?

    @State private var searchText: String = ""
    @State private var renameFolderTarget: FolderItem? = nil
    @State private var renameNotebookTarget: NotebookItem? = nil
    @State private var folderPendingDelete: FolderItem? = nil
    @State private var notebookPendingDelete: NotebookItem? = nil
    @State private var showFolderPicker: Bool = false
    @State private var showRenameExternalFolder: Bool = false

    var body: some View {
        VStack(spacing: 0) {
            storageStatusBar

            List {
                if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    searchResultsSection
                } else {
                    foldersSection
                    unfiledNotebooksSection
                    if let nb = store.currentNotebook {
                        pagesSection(for: nb)
                    }
                }
            }
            .listStyle(.sidebar)
            .searchable(text: $searchText, placement: .sidebar, prompt: "Search folders & notebooks")

            Divider()

            // Footer with quick create actions & visible APP_VERSION
            HStack(spacing: 10) {
                Button {
                    createFolderParentID = nil
                    showCreateFolder = true
                } label: {
                    Label("Folder", systemImage: "folder.badge.plus")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.borderless)

                Button {
                    createNotebookFolderID = store.selectedFolderID
                    showCreateNotebook = true
                } label: {
                    Label("Notebook", systemImage: "doc.badge.plus")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(.borderless)

                Spacer()

                Text(AppMeta.displayVersion)
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)

                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Settings")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial)
        }
        .navigationTitle(AppMeta.name)
        .fileImporter(
            isPresented: $showFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let folderURL = urls.first {
                store.connectExternalFolder(folderURL)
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
                if let f = folderPendingDelete {
                    store.deleteFolder(id: f.id)
                }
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
                if let nb = notebookPendingDelete {
                    store.deleteNotebook(id: nb.id)
                }
                notebookPendingDelete = nil
            }
        } message: {
            Text("This will permanently delete \"\(notebookPendingDelete?.title ?? "")\" and all its pages.")
        }
    }

    // MARK: - Sections

    private var storageStatusBar: some View {
        HStack(spacing: 8) {
            if store.isUsingExternalFolder {
                Menu {
                    Button {
                        showFolderPicker = true
                    } label: {
                        Label("Change Notes Folder…", systemImage: "folder.badge.gearshape")
                    }

                    Button {
                        showRenameExternalFolder = true
                    } label: {
                        Label("Rename Folder…", systemImage: "pencil")
                    }

                    Button {
                        store.reloadFromDisk()
                    } label: {
                        Label("Refresh from iCloud Drive", systemImage: "arrow.clockwise")
                    }

                    Divider()

                    Button(role: .destructive) {
                        store.disconnectExternalFolder()
                    } label: {
                        Label("Switch Back to Local Storage", systemImage: "ipad")
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "icloud.fill")
                            .font(.caption)
                            .foregroundColor(.indigo)
                        Text(store.storageLocationName)
                            .font(.caption.weight(.medium))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundColor(.secondary)
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    store.reloadFromDisk()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.indigo)
                }
                .buttonStyle(.plain)
                .help("Refresh notes from iCloud Drive / Files")
            } else {
                Button {
                    showFolderPicker = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "icloud.and.arrow.up")
                            .font(.caption)
                        Text("Link iCloud Drive Folder")
                            .font(.caption.weight(.semibold))
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .foregroundColor(.indigo)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.indigo.opacity(store.isUsingExternalFolder ? 0.06 : 0.10))
    }

    private var foldersSection: some View {
        Section {
            let rootFolders = store.subfolders(of: nil)
            if rootFolders.isEmpty {
                Text("No folders yet")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                ForEach(rootFolders) { folder in
                    FolderTreeNodeView(
                        folder: folder,
                        sharePayload: $sharePayload,
                        onCreateSubfolder: { parentID in
                            createFolderParentID = parentID
                            showCreateFolder = true
                        },
                        onCreateNotebook: { folderID in
                            createNotebookFolderID = folderID
                            showCreateNotebook = true
                        },
                        onRenameFolder: { renameFolderTarget = $0 },
                        onDeleteFolder: { folderPendingDelete = $0 },
                        onRenameNotebook: { renameNotebookTarget = $0 },
                        onMoveNotebook: { moveNotebookTarget = $0 },
                        onDeleteNotebook: { notebookPendingDelete = $0 }
                    )
                }
            }
        } header: {
            HStack {
                Text("Folders")
                Spacer()
                Button {
                    createFolderParentID = nil
                    showCreateFolder = true
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var unfiledNotebooksSection: some View {
        let rootNotebooks = store.notebooks(in: nil)
        if !rootNotebooks.isEmpty {
            Section("Notebooks") {
                ForEach(rootNotebooks) { notebook in
                    notebookRow(notebook)
                }
            }
        }
    }

    private func pagesSection(for notebook: NotebookItem) -> some View {
        Section {
            ForEach(Array(notebook.pages.enumerated()), id: \.element.id) { idx, page in
                Button {
                    store.selectPage(page.id)
                } label: {
                    HStack(spacing: 10) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 5)
                                .fill(page.paperColor.swiftUIColor)
                                .frame(width: 34, height: 26)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 5)
                                        .stroke(
                                            store.currentPage?.id == page.id ? Color.indigo : Color.secondary.opacity(0.35),
                                            lineWidth: store.currentPage?.id == page.id ? 2 : 1
                                        )
                                )
                            Image(systemName: page.pdfFilename != nil ? "doc.richtext" : page.paperPattern.systemImage)
                                .font(.caption2)
                                .foregroundColor(page.paperColor.isDark ? .white : .secondary)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Page \(idx + 1)")
                                .font(.subheadline.weight(store.currentPage?.id == page.id ? .semibold : .regular))
                                .foregroundColor(.primary)
                            Text(page.pdfFilename != nil ? "PDF Slide" : "\(page.paperColor.title) • \(page.paperPattern.title)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 2)
                }
                .listRowBackground(
                    store.currentPage?.id == page.id
                        ? Color.indigo.opacity(0.12)
                        : Color.clear
                )
                .contextMenu {
                    Button {
                        store.duplicatePage(pageID: page.id, in: notebook.id)
                    } label: {
                        Label("Duplicate Page", systemImage: "plus.square.on.square")
                    }

                    if idx > 0 {
                        Button {
                            store.movePage(pageID: page.id, in: notebook.id, offset: -1)
                        } label: {
                            Label("Move Up", systemImage: "arrow.up")
                        }
                    }

                    if idx + 1 < notebook.pages.count {
                        Button {
                            store.movePage(pageID: page.id, in: notebook.id, offset: 1)
                        } label: {
                            Label("Move Down", systemImage: "arrow.down")
                        }
                    }

                    if notebook.pages.count > 1 {
                        Button(role: .destructive) {
                            store.deletePage(pageID: page.id, in: notebook.id)
                        } label: {
                            Label("Delete Page", systemImage: "trash")
                        }
                    }
                }
            }
        } header: {
            HStack {
                Text("Pages (\(notebook.pages.count))")
                Spacer()
                Button {
                    store.addPage(to: notebook.id)
                } label: {
                    Image(systemName: "plus")
                        .font(.caption.weight(.bold))
                }
                .buttonStyle(.plain)
                .help("Add Page")
            }
        }
    }

    private var searchResultsSection: some View {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let matchedNotebooks = store.notebooks.filter {
            $0.title.localizedCaseInsensitiveContains(query)
        }
        return Section("Matching Notebooks") {
            if matchedNotebooks.isEmpty {
                Text("No matching notebooks")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                ForEach(matchedNotebooks) { notebook in
                    notebookRow(notebook)
                }
            }
        }
    }

    private func notebookRow(_ notebook: NotebookItem) -> some View {
        Button {
            store.selectNotebook(notebook)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "book.closed")
                    .foregroundColor(store.selectedNotebookID == notebook.id ? .indigo : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(notebook.title)
                        .font(.subheadline.weight(store.selectedNotebookID == notebook.id ? .semibold : .regular))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Text("\(notebook.pages.count) \(notebook.pages.count == 1 ? "page" : "pages")")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                Spacer()
            }
        }
        .listRowBackground(
            store.selectedNotebookID == notebook.id
                ? Color.indigo.opacity(0.12)
                : Color.clear
        )
        .contextMenu {
            Button {
                renameNotebookTarget = notebook
            } label: {
                Label("Rename", systemImage: "pencil")
            }

            Button {
                moveNotebookTarget = notebook
            } label: {
                Label("Move to Folder…", systemImage: "folder")
            }

            Button {
                if let pdfURL = ExportManager.exportNotebookToPDF(notebook: notebook, store: store) {
                    sharePayload = SharePayload(items: [pdfURL])
                }
            } label: {
                Label("Share PDF (AirDrop / WhatsApp)", systemImage: "square.and.arrow.up")
            }

            Button {
                if let backupURL = store.exportNotebookBackup(notebookID: notebook.id) {
                    sharePayload = SharePayload(items: [backupURL])
                }
            } label: {
                Label("Export Editable Backup", systemImage: "externaldrive.badge.icloud")
            }

            Divider()

            Button(role: .destructive) {
                notebookPendingDelete = notebook
            } label: {
                Label("Delete Notebook", systemImage: "trash")
            }
        }
    }
}

/// Recursive folder node supporting unlimited subfolders inside folders.
private struct FolderTreeNodeView: View {
    @EnvironmentObject var store: LibraryStore

    let folder: FolderItem
    @Binding var sharePayload: SharePayload?
    let onCreateSubfolder: (UUID) -> Void
    let onCreateNotebook: (UUID) -> Void
    let onRenameFolder: (FolderItem) -> Void
    let onDeleteFolder: (FolderItem) -> Void
    let onRenameNotebook: (NotebookItem) -> Void
    let onMoveNotebook: (NotebookItem) -> Void
    let onDeleteNotebook: (NotebookItem) -> Void

    @State private var isExpanded: Bool = true

    var body: some View {
        let childFolders = store.subfolders(of: folder.id)
        let childNotebooks = store.notebooks(in: folder.id)

        DisclosureGroup(isExpanded: $isExpanded) {
            ForEach(childFolders) { sub in
                FolderTreeNodeView(
                    folder: sub,
                    sharePayload: $sharePayload,
                    onCreateSubfolder: onCreateSubfolder,
                    onCreateNotebook: onCreateNotebook,
                    onRenameFolder: onRenameFolder,
                    onDeleteFolder: onDeleteFolder,
                    onRenameNotebook: onRenameNotebook,
                    onMoveNotebook: onMoveNotebook,
                    onDeleteNotebook: onDeleteNotebook
                )
            }

            ForEach(childNotebooks) { notebook in
                Button {
                    store.selectNotebook(notebook)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "doc.text")
                            .font(.subheadline)
                            .foregroundColor(store.selectedNotebookID == notebook.id ? .indigo : .secondary)
                        Text(notebook.title)
                            .font(.subheadline.weight(store.selectedNotebookID == notebook.id ? .semibold : .regular))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        Spacer()
                        Text("\(notebook.pages.count)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                .listRowBackground(
                    store.selectedNotebookID == notebook.id
                        ? Color.indigo.opacity(0.12)
                        : Color.clear
                )
                .contextMenu {
                    Button { onRenameNotebook(notebook) } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    Button { onMoveNotebook(notebook) } label: {
                        Label("Move to Folder…", systemImage: "folder")
                    }
                    Button {
                        if let pdfURL = ExportManager.exportNotebookToPDF(notebook: notebook, store: store) {
                            sharePayload = SharePayload(items: [pdfURL])
                        }
                    } label: {
                        Label("Share PDF (AirDrop / WhatsApp)", systemImage: "square.and.arrow.up")
                    }
                    Button {
                        if let backupURL = store.exportNotebookBackup(notebookID: notebook.id) {
                            sharePayload = SharePayload(items: [backupURL])
                        }
                    } label: {
                        Label("Export Editable Backup", systemImage: "externaldrive.badge.icloud")
                    }
                    Divider()
                    Button(role: .destructive) { onDeleteNotebook(notebook) } label: {
                        Label("Delete Notebook", systemImage: "trash")
                    }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "folder.fill")
                    .foregroundColor(.indigo.opacity(0.85))
                Text(folder.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Spacer()
            }
            .contentShape(Rectangle())
            .onTapGesture {
                store.selectedFolderID = folder.id
                withAnimation { isExpanded.toggle() }
            }
            .contextMenu {
                Button { onCreateSubfolder(folder.id) } label: {
                    Label("New Subfolder", systemImage: "folder.badge.plus")
                }
                Button { onCreateNotebook(folder.id) } label: {
                    Label("New Notebook Here", systemImage: "doc.badge.plus")
                }
                Divider()
                Button { onRenameFolder(folder) } label: {
                    Label("Rename Folder", systemImage: "pencil")
                }
                Button(role: .destructive) { onDeleteFolder(folder) } label: {
                    Label("Delete Folder", systemImage: "trash")
                }
            }
        }
    }
}

// EOF: SidebarView.swift (TeachCanvas v1.0.0)
