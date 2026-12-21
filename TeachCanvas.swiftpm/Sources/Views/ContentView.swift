import SwiftUI

struct ContentView: View {
    @EnvironmentObject var store: LibraryStore

    @State private var sharePayload: SharePayload? = nil
    @State private var showPresentation: Bool = false
    @State private var showCreateFolder: Bool = false
    @State private var createFolderParentID: UUID? = nil
    @State private var showCreateNotebook: Bool = false
    @State private var createNotebookFolderID: UUID? = nil
    @State private var showSettings: Bool = false
    @State private var moveNotebookTarget: NotebookItem? = nil

    var body: some View {
        Group {
            if store.isShowingLibrary || store.currentNotebook == nil {
                LibraryHomeView(
                    sharePayload: $sharePayload,
                    showCreateFolder: $showCreateFolder,
                    createFolderParentID: $createFolderParentID,
                    showCreateNotebook: $showCreateNotebook,
                    createNotebookFolderID: $createNotebookFolderID,
                    showSettings: $showSettings,
                    moveNotebookTarget: $moveNotebookTarget
                )
            } else {
                NavigationStack {
                    WorkspaceView(
                        sharePayload: $sharePayload,
                        showPresentation: $showPresentation,
                        showCreateNotebook: $showCreateNotebook,
                        showSettings: $showSettings
                    )
                }
            }
        }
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

// EOF: ContentView.swift (TeachCanvas v1.3.0)
