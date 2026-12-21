import UIKit
import PDFKit
import PencilKit

/// Renders paper templates, PDF pages, placed images, and PKDrawing ink consistently
/// for both the live canvas and PDF/PNG/Lasso exports.
enum PageRenderer {

    static func drawTemplate(_ template: PageTemplate, in rect: CGRect, context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }

        // Background fill
        if template == .chalkboard {
            UIColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 1.0).setFill()
        } else {
            UIColor.white.setFill()
        }
        context.fill(rect)

        switch template {
        case .blank:
            break

        case .lined:
            let spacing: CGFloat = 44
            let topMargin: CGFloat = 72
            context.setStrokeColor(UIColor(red: 0.84, green: 0.88, blue: 0.94, alpha: 1.0).cgColor)
            context.setLineWidth(1.0)
            var y = topMargin
            while y < rect.maxY - 24 {
                context.move(to: CGPoint(x: rect.minX, y: y))
                context.addLine(to: CGPoint(x: rect.maxX, y: y))
                y += spacing
            }
            context.strokePath()

            // Subtle vertical margin rule
            context.setStrokeColor(UIColor(red: 0.94, green: 0.72, blue: 0.74, alpha: 0.85).cgColor)
            context.setLineWidth(1.2)
            let marginX: CGFloat = 88
            context.move(to: CGPoint(x: marginX, y: rect.minY))
            context.addLine(to: CGPoint(x: marginX, y: rect.maxY))
            context.strokePath()

        case .grid:
            let spacing: CGFloat = 36
            context.setStrokeColor(UIColor(red: 0.88, green: 0.90, blue: 0.93, alpha: 1.0).cgColor)
            context.setLineWidth(0.85)
            var x: CGFloat = spacing
            while x < rect.maxX {
                context.move(to: CGPoint(x: x, y: rect.minY))
                context.addLine(to: CGPoint(x: x, y: rect.maxY))
                x += spacing
            }
            var y: CGFloat = spacing
            while y < rect.maxY {
                context.move(to: CGPoint(x: rect.minX, y: y))
                context.addLine(to: CGPoint(x: rect.maxX, y: y))
                y += spacing
            }
            context.strokePath()

        case .dotted:
            let spacing: CGFloat = 36
            context.setFillColor(UIColor(red: 0.76, green: 0.79, blue: 0.84, alpha: 0.9).cgColor)
            var y: CGFloat = spacing
            while y < rect.maxY {
                var x: CGFloat = spacing
                while x < rect.maxX {
                    context.fillEllipse(in: CGRect(x: x - 1.3, y: y - 1.3, width: 2.6, height: 2.6))
                    x += spacing
                }
                y += spacing
            }

        case .chalkboard:
            let spacing: CGFloat = 40
            context.setFillColor(UIColor(white: 1.0, alpha: 0.14).cgColor)
            var y: CGFloat = spacing
            while y < rect.maxY {
                var x: CGFloat = spacing
                while x < rect.maxX {
                    context.fillEllipse(in: CGRect(x: x - 1.1, y: y - 1.1, width: 2.2, height: 2.2))
                    x += spacing
                }
                y += spacing
            }
        }
    }

    static func drawPDFPage(_ pdfPage: PDFPage, in rect: CGRect, context: CGContext) {
        context.saveGState()
        defer { context.restoreGState() }

        UIColor.white.setFill()
        context.fill(rect)

        let mediaBox = pdfPage.bounds(for: .mediaBox)
        guard mediaBox.width > 0 && mediaBox.height > 0 else { return }

        let scaleX = rect.width / mediaBox.width
        let scaleY = rect.height / mediaBox.height
        let scale = min(scaleX, scaleY)
        let drawWidth = mediaBox.width * scale
        let drawHeight = mediaBox.height * scale
        let offsetX = rect.minX + (rect.width - drawWidth) / 2
        let offsetY = rect.minY + (rect.height - drawHeight) / 2

        // Flip coordinate system for PDFKit drawing
        context.translateBy(x: offsetX, y: offsetY + drawHeight)
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -mediaBox.minX, y: -mediaBox.minY)
        pdfPage.draw(with: .mediaBox, to: context)
    }

    @MainActor
    static func renderCompositeImage(
        page: PageItem,
        drawing: PKDrawing,
        store: LibraryStore,
        scale: CGFloat = 2.0
    ) -> UIImage {
        let size = page.pageSize
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = true

        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { ctx in
            let rect = CGRect(origin: .zero, size: size)
            drawPageContent(page: page, drawing: drawing, store: store, in: rect, context: ctx.cgContext, inkScale: scale)
        }
    }

    @MainActor
    static func drawPageContent(
        page: PageItem,
        drawing: PKDrawing,
        store: LibraryStore,
        in rect: CGRect,
        context: CGContext,
        inkScale: CGFloat = 2.0
    ) {
        if let pdfName = page.pdfFilename,
           let pdfIdx = page.pdfPageIndex,
           let doc = store.loadPDFDocument(named: pdfName),
           let pdfPage = doc.page(at: pdfIdx) {
            drawPDFPage(pdfPage, in: rect, context: context)
        } else {
            drawTemplate(page.template, in: rect, context: context)
        }

        // Draw placed images
        for placed in page.placedImages {
            if let img = store.loadAssetImage(named: placed.filename) {
                img.draw(in: placed.frame)
            }
        }

        // Draw PencilKit ink on top with matching userInterfaceStyle
        let style: UIUserInterfaceStyle = page.template.isDark ? .dark : .light
        let trait = UITraitCollection(userInterfaceStyle: style)
        var inkImage: UIImage?
        trait.performAsCurrent {
            inkImage = drawing.image(from: rect, scale: inkScale)
        }
        inkImage?.draw(in: rect)
    }
}

/// Lightweight UIView backing the paper template or imported PDF page inside the zoomable canvas.
final class PageBackgroundUIView: UIView {
    var template: PageTemplate = .dotted {
        didSet { if oldValue != template { setNeedsDisplay() } }
    }
    var pdfPage: PDFPage? = nil {
        didSet { if oldValue !== pdfPage { setNeedsDisplay() } }
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = true
        contentMode = .redraw
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        if let pdfPage = pdfPage {
            PageRenderer.drawPDFPage(pdfPage, in: bounds, context: ctx)
        } else {
            PageRenderer.drawTemplate(template, in: bounds, context: ctx)
        }
    }
}

// EOF: TemplateBackgroundView.swift (TeachCanvas v1.0.0)
