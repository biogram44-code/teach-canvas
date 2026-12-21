import Foundation
import SwiftUI
import UIKit
import PencilKit

struct SharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

enum ExportManager {

    @MainActor
    static func exportNotebookToPDF(notebook: NotebookItem, store: LibraryStore) -> URL? {
        guard !notebook.pages.isEmpty else { return nil }

        let safeTitle = sanitizeFilename(notebook.title)
        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safeTitle).pdf")

        let firstSize = notebook.pages[0].pageSize
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: firstSize))

        do {
            try renderer.writePDF(to: outURL) { context in
                for page in notebook.pages {
                    let bounds = CGRect(origin: .zero, size: page.pageSize)
                    context.beginPage(withBounds: bounds, pageInfo: [:])
                    let drawing = store.loadDrawing(for: page.id)
                    PageRenderer.drawPageContent(
                        page: page,
                        drawing: drawing,
                        store: store,
                        in: bounds,
                        context: context.cgContext,
                        inkScale: 2.0
                    )
                }
            }
            return outURL
        } catch {
            return nil
        }
    }

    @MainActor
    static func exportPageToPDF(page: PageItem, title: String, store: LibraryStore) -> URL? {
        let safeTitle = sanitizeFilename(title)
        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safeTitle)-page.pdf")

        let bounds = CGRect(origin: .zero, size: page.pageSize)
        let renderer = UIGraphicsPDFRenderer(bounds: bounds)
        do {
            try renderer.writePDF(to: outURL) { context in
                context.beginPage(withBounds: bounds, pageInfo: [:])
                let drawing = store.loadDrawing(for: page.id)
                PageRenderer.drawPageContent(
                    page: page,
                    drawing: drawing,
                    store: store,
                    in: bounds,
                    context: context.cgContext,
                    inkScale: 2.0
                )
            }
            return outURL
        } catch {
            return nil
        }
    }

    @MainActor
    static func exportPageToPNG(page: PageItem, title: String, store: LibraryStore) -> URL? {
        let drawing = store.loadDrawing(for: page.id)
        let image = PageRenderer.renderCompositeImage(page: page, drawing: drawing, store: store, scale: 2.0)
        guard let data = image.pngData() else { return nil }

        let safeTitle = sanitizeFilename(title)
        let outURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("\(safeTitle)-page.png")
        do {
            try data.write(to: outURL, options: [.atomic])
            return outURL
        } catch {
            return nil
        }
    }

    private static func sanitizeFilename(_ raw: String) -> String {
        let cleaned = raw
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? "TeachCanvas" : cleaned
    }
}

/// Native iPadOS Share Sheet wrapper (supports AirDrop, WhatsApp, Files, Mail, etc.).
struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        return vc
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// EOF: ExportManager.swift (TeachCanvas v1.0.0)
