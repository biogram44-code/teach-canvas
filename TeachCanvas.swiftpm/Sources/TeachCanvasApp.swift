import SwiftUI

public enum AppMeta {
    public static let name = "TeachCanvas"
    public static let version = "1.3.1"
    public static let displayVersion = "v1.3.1"
}

@main
struct TeachCanvasApp: App {
    @StateObject private var store = LibraryStore()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}

// EOF: TeachCanvasApp.swift (TeachCanvas v1.3.1)
