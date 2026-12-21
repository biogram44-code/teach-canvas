import SwiftUI

/// Distraction-free full-screen teaching presentation mode with fading Laser Pointer
/// and optional live pen annotation.
struct PresentationView: View {
    @EnvironmentObject var store: LibraryStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var controller = CanvasController()

    @State private var laserActive: Bool = true
    @State private var previousTool: CanvasToolKind = .pen

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            if let page = store.currentPage {
                ZoomablePencilCanvasView(
                    store: store,
                    controller: controller,
                    page: page,
                    isPresentationMode: true
                )
                .ignoresSafeArea()

                if laserActive {
                    LaserPointerOverlay()
                        .ignoresSafeArea()
                }
            }

            // Minimal translucent corner control pill
            HStack(spacing: 14) {
                Button {
                    store.goToPreviousPage()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .disabled(store.currentPageIndex <= 0)
                .opacity(store.currentPageIndex <= 0 ? 0.35 : 1)

                if let nb = store.currentNotebook {
                    Text("\(store.currentPageIndex + 1) / \(nb.pages.count)")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundColor(.secondary)
                }

                Button {
                    store.goToNextPage()
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .disabled(store.currentNotebook == nil || store.currentPageIndex + 1 >= (store.currentNotebook?.pages.count ?? 1))
                .opacity(store.currentPageIndex + 1 >= (store.currentNotebook?.pages.count ?? 1) ? 0.35 : 1)

                Divider().frame(height: 18)

                // Laser Pointer Toggle
                Button {
                    laserActive = true
                    store.activeTool = .laserPointer
                } label: {
                    Image(systemName: "circle.fill")
                        .font(.system(size: 13))
                        .foregroundColor(.red)
                        .frame(width: 32, height: 32)
                        .background(
                            Circle().fill(laserActive ? Color.red.opacity(0.20) : Color.clear)
                        )
                }
                .help("Laser Pointer")

                // Quick Live Pen Toggle
                Button {
                    laserActive = false
                    store.activeTool = .pen
                } label: {
                    Image(systemName: "pencil.tip")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(!laserActive ? .indigo : .primary)
                        .frame(width: 32, height: 32)
                        .background(
                            Circle().fill(!laserActive ? Color.indigo.opacity(0.18) : Color.clear)
                        )
                }
                .help("Write Live")

                Divider().frame(height: 18)

                Button {
                    store.activeTool = previousTool
                    dismiss()
                } label: {
                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
                .help("Exit Presentation Mode")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: Capsule())
            .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
            .padding(24)
        }
        .statusBarHidden(true)
        .onAppear {
            previousTool = store.activeTool
            laserActive = true
            store.activeTool = .laserPointer
        }
        .onDisappear {
            store.activeTool = previousTool
        }
    }
}

// EOF: PresentationView.swift (TeachCanvas v1.0.0)
