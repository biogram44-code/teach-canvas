import SwiftUI

public enum AppMeta {
    public static let name = "TeachCanvas"
    public static let version = "1.2.0"
    public static let displayVersion = "v1.2.0"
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

// EOF: TeachCanvasApp.swift (TeachCanvas v1.2.0)
