import SwiftUI
import UniformTypeIdentifiers

struct CreateFolderSheet: View {
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var selectedParentID: UUID?

    init(initialParentID: UUID?) {
        _selectedParentID = State(initialValue: initialParentID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Folder Name") {
                    TextField("e.g. Calculus 101 or Week 4", text: $name)
                }

                Section("Location (Supports Subfolders)") {
                    Picker("Parent Folder", selection: $selectedParentID) {
                        Text("Top Level (Root)").tag(UUID?.none)
                        ForEach(flattenedFolders(), id: \.folder.id) { entry in
                            Text(entry.label).tag(Optional(entry.folder.id))
                        }
                    }
                }
            }
            .navigationTitle(selectedParentID == nil ? "New Folder" : "New Subfolder")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        store.createFolder(name: name, parentID: selectedParentID)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func flattenedFolders() -> [(folder: FolderItem, label: String)] {
        var result: [(FolderItem, String)] = []
        func walk(parentID: UUID?, depth: Int) {
            for f in store.subfolders(of: parentID) {
                let prefix = String(repeating: "   ", count: depth) + (depth > 0 ? "↳ " : "")
                result.append((f, prefix + f.name))
                walk(parentID: f.id, depth: depth + 1)
            }
        }
        walk(parentID: nil, depth: 0)
        return result
    }
}

struct CreateNotebookSheet: View {
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    @State private var title: String = ""
    @State private var selectedFolderID: UUID?
    @State private var paperColor: PaperColor = .white
    @State private var paperPattern: PaperPattern = .dotted
    @State private var preset: CanvasSizePreset = .landscapeSlide

    init(initialFolderID: UUID?) {
        _selectedFolderID = State(initialValue: initialFolderID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Notebook Title") {
                    TextField("e.g. Lecture 5 - Differential Equations", text: $title)
                }

                Section("Save In Folder") {
                    Picker("Folder", selection: $selectedFolderID) {
                        Text("Unfiled (Root)").tag(UUID?.none)
                        ForEach(flattenedFolders(), id: \.folder.id) { entry in
                            Text(entry.label).tag(Optional(entry.folder.id))
                        }
                    }
                }

                Section("Paper Background") {
                    Picker("Paper Color", selection: $paperColor) {
                        ForEach(PaperColor.allCases) { col in
                            Text(col.title).tag(col)
                        }
                    }

                    Picker("Paper Pattern", selection: $paperPattern) {
                        ForEach(PaperPattern.allCases) { pat in
                            Label(pat.title, systemImage: pat.systemImage).tag(pat)
                        }
                    }

                    Picker("Canvas Size", selection: $preset) {
                        ForEach(CanvasSizePreset.allCases) { size in
                            Text(size.title).tag(size)
                        }
                    }
                }
            }
            .navigationTitle("New Notebook")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") {
                        store.createNotebook(
                            title: title,
                            folderID: selectedFolderID,
                            paperColor: paperColor,
                            paperPattern: paperPattern,
                            preset: preset
                        )
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func flattenedFolders() -> [(folder: FolderItem, label: String)] {
        var result: [(FolderItem, String)] = []
        func walk(parentID: UUID?, depth: Int) {
            for f in store.subfolders(of: parentID) {
                let prefix = String(repeating: "   ", count: depth) + (depth > 0 ? "↳ " : "")
                result.append((f, prefix + f.name))
                walk(parentID: f.id, depth: depth + 1)
            }
        }
        walk(parentID: nil, depth: 0)
        return result
    }
}

struct MoveNotebookSheet: View {
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    let notebook: NotebookItem
    @State private var targetFolderID: UUID?

    init(notebook: NotebookItem) {
        self.notebook = notebook
        _targetFolderID = State(initialValue: notebook.folderID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Move \"\(notebook.title)\" To") {
                    Picker("Destination Folder", selection: $targetFolderID) {
                        Text("Unfiled (Root)").tag(UUID?.none)
                        ForEach(flattenedFolders(), id: \.folder.id) { entry in
                            Text(entry.label).tag(Optional(entry.folder.id))
                        }
                    }
                }
            }
            .navigationTitle("Move Notebook")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Move") {
                        store.moveNotebook(id: notebook.id, toFolderID: targetFolderID)
                        dismiss()
                    }
                }
            }
        }
    }

    private func flattenedFolders() -> [(folder: FolderItem, label: String)] {
        var result: [(FolderItem, String)] = []
        func walk(parentID: UUID?, depth: Int) {
            for f in store.subfolders(of: parentID) {
                let prefix = String(repeating: "   ", count: depth) + (depth > 0 ? "↳ " : "")
                result.append((f, prefix + f.name))
                walk(parentID: f.id, depth: depth + 1)
            }
        }
        walk(parentID: nil, depth: 0)
        return result
    }
}

struct RenameItemSheet: View {
    @Environment(\.dismiss) private var dismiss

    let title: String
    @State private var value: String
    let onSave: (String) -> Void

    init(title: String, initialValue: String, onSave: @escaping (String) -> Void) {
        self.title = title
        _value = State(initialValue: initialValue)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $value)
            }
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(value)
                        dismiss()
                    }
                    .disabled(value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

struct SettingsSheet: View {
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) private var dismiss

    @State private var showFolderPicker: Bool = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Image(systemName: store.isUsingExternalFolder ? "icloud.fill" : "ipad")
                            .foregroundColor(store.isUsingExternalFolder ? .indigo : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(store.storageLocationName)
                                .font(.subheadline.weight(.medium))
                            Text(store.isUsingExternalFolder
                                 ? "Safe across app updates & synced via iCloud Drive"
                                 : "Stored inside this playground only")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }

                    Button {
                        showFolderPicker = true
                    } label: {
                        Label(
                            store.isUsingExternalFolder ? "Change Notes Folder…" : "Choose iCloud Drive / Files Folder…",
                            systemImage: "folder.badge.gearshape"
                        )
                    }

                    if store.isUsingExternalFolder {
                        Button {
                            store.reloadFromDisk()
                        } label: {
                            Label("Refresh Notes from Folder", systemImage: "arrow.clockwise")
                        }

                        Button(role: .destructive) {
                            store.disconnectExternalFolder()
                        } label: {
                            Label("Switch Back to Local Storage", systemImage: "ipad")
                        }
                    }

                    if let msg = store.storageStatusMessage {
                        Text(msg)
                            .font(.caption)
                            .foregroundColor(.indigo)
                    }
                } header: {
                    Text("Notes Storage (iCloud Drive / Files)")
                } footer: {
                    Text("Tip: Create a folder like \"TeachCanvas Notes\" in iCloud Drive and select it here. When you install a new app version or switch iPads, just pick the same folder and all your notes appear immediately.")
                }

                Section("Tool Panel Position") {
                    Picker("Dock Position", selection: $store.toolbarPosition) {
                        ForEach(ToolbarPosition.allCases) { pos in
                            Label(pos.title, systemImage: pos.systemImage).tag(pos)
                        }
                    }
                    .pickerStyle(.inline)
                }

                Section("Apple Pencil & Performance") {
                    Toggle("Apple Pencil Only (Palm Rejection)", isOn: $store.pencilOnly)
                    Toggle("Stroke Eraser (Off = Pixel Eraser)", isOn: $store.useObjectEraser)
                }

                Section("About") {
                    HStack {
                        Text("App")
                        Spacer()
                        Text(AppMeta.name).foregroundColor(.secondary)
                    }
                    HStack {
                        Text("Version")
                        Spacer()
                        Text(AppMeta.displayVersion).foregroundColor(.secondary)
                    }
                    Text("Zero-latency PencilKit teaching canvas — no background spellcheck, no handwriting indexing, no AI bloat.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showFolderPicker,
                allowedContentTypes: [.folder],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    store.connectExternalFolder(url)
                }
            }
        }
    }
}

// EOF: Sheets.swift (TeachCanvas v1.1.0)
