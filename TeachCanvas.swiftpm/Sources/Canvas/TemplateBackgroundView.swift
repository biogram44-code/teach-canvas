import UIKit
import PDFKit
import PencilKit

/// Renders paper backgrounds (Color x Pattern x Spacing), PDF pages, placed images, formatted text boxes,
/// and literal-color PKDrawing ink consistently for both the live canvas and PDF/PNG/Lasso exports.
enum PageRenderer {

    static func drawPaper(
        color: PaperColor,
        pattern: PaperPattern,
        spacing rawSpacing: CGFloat = 38,
        in rect: CGRect,
        context: CGContext
    ) {
        context.saveGState()
        defer { context.restoreGState() }

        let spacing = max(18, min(80, rawSpacing))
        color.uiColor.setFill()
        context.fill(rect)

        let lineColor: UIColor
        let dotColor: UIColor
        let marginColor: UIColor

        switch color {
        case .white:
            lineColor = UIColor(red: 0.85, green: 0.88, blue: 0.93, alpha: 1.0)
            dotColor = UIColor(red: 0.74, green: 0.78, blue: 0.83, alpha: 0.95)
            marginColor = UIColor(red: 0.94, green: 0.72, blue: 0.74, alpha: 0.85)
        case .cream:
            lineColor = UIColor(red: 0.85, green: 0.80, blue: 0.68, alpha: 0.85)
            dotColor = UIColor(red: 0.74, green: 0.68, blue: 0.55, alpha: 0.90)
            marginColor = UIColor(red: 0.88, green: 0.58, blue: 0.54, alpha: 0.75)
        case .dark:
            lineColor = UIColor(white: 1.0, alpha: 0.13)
            dotColor = UIColor(white: 1.0, alpha: 0.18)
            marginColor = UIColor(red: 0.95, green: 0.45, blue: 0.45, alpha: 0.35)
        }

        switch pattern {
        case .blank:
            break

        case .lined:
            let topMargin: CGFloat = max(48, spacing * 1.5)
            context.setStrokeColor(lineColor.cgColor)
            context.setLineWidth(1.0)
            var y = topMargin
            while y < rect.maxY - 20 {
                context.move(to: CGPoint(x: rect.minX, y: y))
                context.addLine(to: CGPoint(x: rect.maxX, y: y))
                y += spacing
            }
            context.strokePath()

            context.setStrokeColor(marginColor.cgColor)
            context.setLineWidth(1.2)
            let marginX: CGFloat = 88
            context.move(to: CGPoint(x: marginX, y: rect.minY))
            context.addLine(to: CGPoint(x: marginX, y: rect.maxY))
            context.strokePath()

        case .grid:
            context.setStrokeColor(lineColor.cgColor)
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
            context.setFillColor(dotColor.cgColor)
            var y: CGFloat = spacing
            while y < rect.maxY {
                var x: CGFloat = spacing
                while x < rect.maxX {
                    context.fillEllipse(in: CGRect(x: x - 1.3, y: y - 1.3, width: 2.6, height: 2.6))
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

        context.translateBy(x: offsetX, y: offsetY + drawHeight)
        context.scaleBy(x: scale, y: -scale)
        context.translateBy(x: -mediaBox.minX, y: -mediaBox.minY)
        pdfPage.draw(with: .mediaBox, to: context)
    }

    static func attributedString(for box: TextBoxItem) -> NSAttributedString {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byWordWrapping
        let font = box.fontFamily.uiFont(size: box.fontSize, bold: box.isBold, italic: box.isItalic)
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: box.color.uiColor,
            .paragraphStyle: paragraph
        ]
        if box.isUnderlined {
            attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        return NSAttributedString(string: box.text, attributes: attrs)
    }

    static func drawTextBoxes(_ boxes: [TextBoxItem]) {
        for box in boxes where !box.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let insetRect = box.frame.insetBy(dx: 8, dy: 6)
            attributedString(for: box).draw(in: insetRect)
        }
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
            drawPaper(
                color: page.paperColor,
                pattern: page.paperPattern,
                spacing: page.patternSpacing,
                in: rect,
                context: context
            )
        }

        // Draw placed images
        for placed in page.placedImages {
            if let img = store.loadAssetImage(named: placed.filename) {
                img.draw(in: placed.frame)
            }
        }

        // Draw formatted text boxes
        drawTextBoxes(page.textBoxes)

        // Always render PencilKit ink in literal (.light) color space so Dark paper never shifts ink colors
        let trait = UITraitCollection(userInterfaceStyle: .light)
        var inkImage: UIImage?
        trait.performAsCurrent {
            inkImage = drawing.image(from: rect, scale: inkScale)
        }
        inkImage?.draw(in: rect)
    }
}

/// Lightweight UIView backing the paper background or imported PDF page inside the zoomable canvas.
final class PageBackgroundUIView: UIView {
    var paperColor: PaperColor = .white {
        didSet { if oldValue != paperColor { setNeedsDisplay() } }
    }
    var paperPattern: PaperPattern = .dotted {
        didSet { if oldValue != paperPattern { setNeedsDisplay() } }
    }
    var patternSpacing: CGFloat = 38 {
        didSet { if abs(oldValue - patternSpacing) > 0.25 { setNeedsDisplay() } }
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
            PageRenderer.drawPaper(
                color: paperColor,
                pattern: paperPattern,
                spacing: patternSpacing,
                in: bounds,
                context: ctx
            )
        }
    }
}

// EOF: TemplateBackgroundView.swift (TeachCanvas v1.2.1)
