import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: LibraryStore

    @State private var columnVisibility: NavigationSplitViewVisibility = .all
    @State private var sharePayload: SharePayload? = nil
    @State private var showPresentation: Bool = false
    @State private var showCreateFolder: Bool = false
    @State private var createFolderParentID: UUID? = nil
    @State private var showCreateNotebook: Bool = false
    @State private var createNotebookFolderID: UUID? = nil
    @State private var showSettings: Bool = false
    @State private var moveNotebookTarget: NotebookItem? = nil

    var body: some View {
        NavigationSplitView(columnVisibility: $columnVisibility) {
            SidebarView(
                sharePayload: $sharePayload,
                showCreateFolder: $showCreateFolder,
                createFolderParentID: $createFolderParentID,
                showCreateNotebook: $showCreateNotebook,
                createNotebookFolderID: $createNotebookFolderID,
                showSettings: $showSettings,
                moveNotebookTarget: $moveNotebookTarget
            )
        } detail: {
            WorkspaceView(
                sharePayload: $sharePayload,
                showPresentation: $showPresentation,
                showCreateNotebook: $showCreateNotebook
            )
        }
        .navigationSplitViewStyle(.balanced)
        .sheet(item: $sharePayload) { payload in
            ActivityShareSheet(items: payload.items)
        }
        .sheet(isPresented: $showCreateFolder) {
            CreateFolderSheet(initialParentID: createFolderParentID)
        }
        .sheet(isPresented: $showCreateNotebook) {
            CreateNotebookSheet(initialFolderID: createNotebookFolderID)
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet()
        }
        .sheet(item: $moveNotebookTarget) { notebook in
            MoveNotebookSheet(notebook: notebook)
        }
        .fullScreenCover(isPresented: $showPresentation) {
            PresentationView()
                .environmentObject(store)
        }
    }
}

// EOF: ContentView.swift (TeachCanvas v1.0.0)
