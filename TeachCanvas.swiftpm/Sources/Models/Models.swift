import Foundation
import SwiftUI
import UIKit
import PencilKit

// MARK: - Paper Color & Pattern (Goodnotes-style Independent Selection)

enum PaperColor: String, Codable, CaseIterable, Identifiable {
    case white
    case cream
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .white: return "White"
        case .cream: return "Yellowish"
        case .dark: return "Dark"
        }
    }

    var isDark: Bool {
        self == .dark
    }

    var uiColor: UIColor {
        switch self {
        case .white: return UIColor.white
        case .cream: return UIColor(red: 0.99, green: 0.965, blue: 0.89, alpha: 1.0)
        case .dark: return UIColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 1.0)
        }
    }

    var swiftUIColor: Color { Color(uiColor: uiColor) }
}

enum PaperPattern: String, Codable, CaseIterable, Identifiable {
    case blank
    case lined
    case dotted
    case grid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blank: return "Empty"
        case .lined: return "Lined"
        case .dotted: return "Dotted"
        case .grid: return "Grid"
        }
    }

    var systemImage: String {
        switch self {
        case .blank: return "doc"
        case .lined: return "line.3.horizontal"
        case .dotted: return "circle.grid.3x3"
        case .grid: return "squareshape.split.3x3"
        }
    }
}

/// Legacy v1.0/v1.1 template enum kept for backwards-compatible JSON decoding.
enum PageTemplate: String, Codable, CaseIterable, Identifiable {
    case blank
    case lined
    case grid
    case dotted
    case chalkboard

    var id: String { rawValue }

    var mappedColor: PaperColor {
        self == .chalkboard ? .dark : .white
    }

    var mappedPattern: PaperPattern {
        switch self {
        case .blank: return .blank
        case .lined: return .lined
        case .grid: return .grid
        case .dotted: return .dotted
        case .chalkboard: return .dotted
        }
    }
}

enum CanvasSizePreset: String, Codable, CaseIterable, Identifiable {
    case landscapeSlide
    case portraitPage
    case wideBoard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .landscapeSlide: return "Slide (4:3)"
        case .portraitPage: return "Portrait (A4)"
        case .wideBoard: return "Large Board"
        }
    }

    var size: CGSize {
        switch self {
        case .landscapeSlide: return CGSize(width: 1400, height: 1050)
        case .portraitPage: return CGSize(width: 1050, height: 1485)
        case .wideBoard: return CGSize(width: 2400, height: 1800)
        }
    }
}

// MARK: - Toolbar Position, Pen Styles & Tools

enum ToolbarPosition: String, Codable, CaseIterable, Identifiable {
    case top
    case bottom
    case left
    case right
    case appleFloating

    var id: String { rawValue }

    var title: String {
        switch self {
        case .top: return "Top (Default)"
        case .bottom: return "Bottom"
        case .left: return "Left Side"
        case .right: return "Right Side"
        case .appleFloating: return "Apple Floating"
        }
    }

    var systemImage: String {
        switch self {
        case .top: return "rectangle.topthird.inset.filled"
        case .bottom: return "rectangle.bottomthird.inset.filled"
        case .left: return "rectangle.leadingthird.inset.filled"
        case .right: return "rectangle.trailingthird.inset.filled"
        case .appleFloating: return "capsule.portrait"
        }
    }

    var isVertical: Bool {
        self == .left || self == .right
    }
}

enum PenStyle: String, Codable, CaseIterable, Identifiable {
    case ballPen
    case fountainPen
    case brushPen

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ballPen: return "Ball Pen"
        case .fountainPen: return "Fountain Pen"
        case .brushPen: return "Brush Pen"
        }
    }

    var systemImage: String {
        switch self {
        case .ballPen: return "pencil.tip"
        case .fountainPen: return "pencil.and.outline"
        case .brushPen: return "paintbrush.pointed"
        }
    }
}

enum StrokeLineStyle: String, Codable, CaseIterable, Identifiable {
    case solid
    case dashed
    case dotted

    var id: String { rawValue }

    var title: String {
        switch self {
        case .solid: return "Solid"
        case .dashed: return "Dashed"
        case .dotted: return "Dotted"
        }
    }
}

struct SizePresetSlot: Codable, Equatable, Hashable {
    var width: CGFloat
    var lineStyle: StrokeLineStyle = .solid

    static let defaultPenSlots: [SizePresetSlot] = [
        SizePresetSlot(width: 2.5, lineStyle: .solid),
        SizePresetSlot(width: 6.0, lineStyle: .solid),
        SizePresetSlot(width: 12.0, lineStyle: .solid)
    ]

    static let defaultHighlighterSlots: [SizePresetSlot] = [
        SizePresetSlot(width: 14.0, lineStyle: .solid),
        SizePresetSlot(width: 24.0, lineStyle: .solid),
        SizePresetSlot(width: 38.0, lineStyle: .solid)
    ]

    static let defaultEraserSlots: [SizePresetSlot] = [
        SizePresetSlot(width: 12.0, lineStyle: .solid),
        SizePresetSlot(width: 26.0, lineStyle: .solid),
        SizePresetSlot(width: 46.0, lineStyle: .solid)
    ]
}

struct AppSettingsBundle: Codable {
    var schemaVersion: Int = 1
    var toolbarPosition: ToolbarPosition = .top
    var pencilOnly: Bool = true
    var useObjectEraser: Bool = true
    var penStyle: PenStyle = .ballPen
    var paletteColors: [CodableRGBA] = CodableRGBA.defaultTwelve
    var penSlots: [SizePresetSlot] = SizePresetSlot.defaultPenSlots
    var highlighterSlots: [SizePresetSlot] = SizePresetSlot.defaultHighlighterSlots
    var eraserSlots: [SizePresetSlot] = SizePresetSlot.defaultEraserSlots
    var selectedPenSlot: Int = 0
    var selectedHighlighterSlot: Int = 1
    var selectedEraserSlot: Int = 1
}

enum CanvasToolKind: String, CaseIterable, Identifiable {
    case pen
    case highlighter
    case shape
    case eraser
    case lasso
    case textBox
    case laserPointer
    case moveImages

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pen: return "Pen"
        case .highlighter: return "Highlighter"
        case .shape: return "Shapes"
        case .eraser: return "Eraser"
        case .lasso: return "Lasso"
        case .textBox: return "Text Box"
        case .laserPointer: return "Laser"
        case .moveImages: return "Arrange Images"
        }
    }

    var systemImage: String {
        switch self {
        case .pen: return "pencil.tip"
        case .highlighter: return "highlighter"
        case .shape: return "square.on.circle"
        case .eraser: return "eraser"
        case .lasso: return "lasso"
        case .textBox: return "textbox"
        case .laserPointer: return "dot.radiowaves.left.and.right"
        case .moveImages: return "photo.on.rectangle.angled"
        }
    }

    var usesPencilKit: Bool {
        switch self {
        case .pen, .highlighter, .shape, .eraser:
            return true
        case .lasso, .textBox, .laserPointer, .moveImages:
            return false
        }
    }
}

// MARK: - 12 Customizable Palette Colors

struct CodableRGBA: Codable, Equatable, Hashable {
    var r: CGFloat
    var g: CGFloat
    var b: CGFloat
    var a: CGFloat = 1.0

    var uiColor: UIColor {
        UIColor(red: r, green: g, blue: b, alpha: a)
    }

    var swiftUIColor: Color {
        Color(uiColor: uiColor)
    }

    init(r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat = 1.0) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    init(uiColor: UIColor) {
        var rr: CGFloat = 0, gg: CGFloat = 0, bb: CGFloat = 0, aa: CGFloat = 1
        if uiColor.getRed(&rr, green: &gg, blue: &bb, alpha: &aa) {
            self.r = rr; self.g = gg; self.b = bb; self.a = aa
        } else {
            self.r = 0.1; self.g = 0.1; self.b = 0.12; self.a = 1
        }
    }

    static let defaultTwelve: [CodableRGBA] = [
        CodableRGBA(r: 0.09, g: 0.10, b: 0.13), // 1. Black
        CodableRGBA(r: 0.11, g: 0.24, b: 0.55), // 2. Navy
        CodableRGBA(r: 0.14, g: 0.45, b: 0.92), // 3. Royal Blue
        CodableRGBA(r: 0.06, g: 0.65, b: 0.91), // 4. Sky Blue
        CodableRGBA(r: 0.86, g: 0.18, b: 0.22), // 5. Crimson Red
        CodableRGBA(r: 0.95, g: 0.45, b: 0.13), // 6. Orange
        CodableRGBA(r: 0.13, g: 0.58, b: 0.34), // 7. Forest Green
        CodableRGBA(r: 0.08, g: 0.72, b: 0.65), // 8. Teal
        CodableRGBA(r: 0.55, g: 0.27, b: 0.88), // 9. Purple
        CodableRGBA(r: 0.86, g: 0.22, b: 0.62), // 10. Magenta
        CodableRGBA(r: 0.96, g: 0.77, b: 0.12), // 11. Highlighter Yellow
        CodableRGBA(r: 0.97, g: 0.98, b: 0.99)  // 12. Chalk White
    ]
}

// MARK: - Library Data Models

struct FolderItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var name: String
    var parentID: UUID? = nil
    var createdAt: Date = Date()
    var iconName: String = "folder"
}

struct PlacedImageItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var filename: String
    var x: CGFloat
    var y: CGFloat
    var width: CGFloat
    var height: CGFloat

    var frame: CGRect {
        get { CGRect(x: x, y: y, width: width, height: height) }
        set {
            x = newValue.origin.x
            y = newValue.origin.y
            width = max(60, newValue.size.width)
            height = max(60, newValue.size.height)
        }
    }
}

enum TextFontFamily: String, Codable, CaseIterable, Identifiable {
    case sans
    case serif
    case rounded
    case mono
    case handwriting

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sans: return "Sans"
        case .serif: return "Serif"
        case .rounded: return "Rounded"
        case .mono: return "Mono"
        case .handwriting: return "Handwriting"
        }
    }

    func uiFont(size: CGFloat, bold: Bool, italic: Bool) -> UIFont {
        var traits: UIFontDescriptor.SymbolicTraits = []
        if bold { traits.insert(.traitBold) }
        if italic { traits.insert(.traitItalic) }

        let baseFont: UIFont
        switch self {
        case .sans:
            baseFont = UIFont.systemFont(ofSize: size)
        case .serif:
            baseFont = UIFont(name: "Georgia", size: size) ?? UIFont.systemFont(ofSize: size)
        case .rounded:
            if let desc = UIFont.systemFont(ofSize: size).fontDescriptor.withDesign(.rounded) {
                baseFont = UIFont(descriptor: desc, size: size)
            } else {
                baseFont = UIFont.systemFont(ofSize: size)
            }
        case .mono:
            baseFont = UIFont.monospacedSystemFont(ofSize: size, weight: bold ? .bold : .regular)
        case .handwriting:
            baseFont = UIFont(name: "MarkerFelt-Thin", size: size) ?? UIFont.systemFont(ofSize: size)
        }

        if let styled = baseFont.fontDescriptor.withSymbolicTraits(traits) {
            return UIFont(descriptor: styled, size: size)
        }
        return baseFont
    }
}

struct TextBoxItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var text: String = ""
    var x: CGFloat
    var y: CGFloat
    var width: CGFloat = 320
    var height: CGFloat = 90
    var fontSize: CGFloat = 24
    var color: CodableRGBA = CodableRGBA.defaultTwelve[0]
    var fontFamily: TextFontFamily = .sans
    var isBold: Bool = false
    var isItalic: Bool = false
    var isUnderlined: Bool = false

    var frame: CGRect {
        get { CGRect(x: x, y: y, width: width, height: height) }
        set {
            x = newValue.origin.x
            y = newValue.origin.y
            width = max(120, newValue.size.width)
            height = max(48, newValue.size.height)
        }
    }

    init(
        id: UUID = UUID(),
        text: String = "",
        x: CGFloat,
        y: CGFloat,
        width: CGFloat = 320,
        height: CGFloat = 90,
        fontSize: CGFloat = 24,
        color: CodableRGBA = CodableRGBA.defaultTwelve[0],
        fontFamily: TextFontFamily = .sans,
        isBold: Bool = false,
        isItalic: Bool = false,
        isUnderlined: Bool = false
    ) {
        self.id = id
        self.text = text
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.fontSize = fontSize
        self.color = color
        self.fontFamily = fontFamily
        self.isBold = isBold
        self.isItalic = isItalic
        self.isUnderlined = isUnderlined
    }

    enum CodingKeys: String, CodingKey {
        case id, text, x, y, width, height, fontSize, color
        case fontFamily, isBold, isItalic, isUnderlined
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        x = try c.decodeIfPresent(CGFloat.self, forKey: .x) ?? 80
        y = try c.decodeIfPresent(CGFloat.self, forKey: .y) ?? 80
        width = try c.decodeIfPresent(CGFloat.self, forKey: .width) ?? 320
        height = try c.decodeIfPresent(CGFloat.self, forKey: .height) ?? 90
        fontSize = try c.decodeIfPresent(CGFloat.self, forKey: .fontSize) ?? 24
        color = try c.decodeIfPresent(CodableRGBA.self, forKey: .color) ?? CodableRGBA.defaultTwelve[0]
        fontFamily = try c.decodeIfPresent(TextFontFamily.self, forKey: .fontFamily) ?? .sans
        isBold = try c.decodeIfPresent(Bool.self, forKey: .isBold) ?? false
        isItalic = try c.decodeIfPresent(Bool.self, forKey: .isItalic) ?? false
        isUnderlined = try c.decodeIfPresent(Bool.self, forKey: .isUnderlined) ?? false
    }
}

struct PageItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var paperColor: PaperColor = .white
    var paperPattern: PaperPattern = .dotted
    var patternSpacing: CGFloat = 38
    var canvasPreset: CanvasSizePreset = .landscapeSlide
    var customWidth: CGFloat? = nil
    var customHeight: CGFloat? = nil
    var pdfFilename: String? = nil
    var pdfPageIndex: Int? = nil
    var placedImages: [PlacedImageItem] = []
    var textBoxes: [TextBoxItem] = []

    var pageSize: CGSize {
        if let w = customWidth, let h = customHeight, w > 100, h > 100 {
            return CGSize(width: w, height: h)
        }
        return canvasPreset.size
    }

    init(
        id: UUID = UUID(),
        paperColor: PaperColor = .white,
        paperPattern: PaperPattern = .dotted,
        patternSpacing: CGFloat = 38,
        canvasPreset: CanvasSizePreset = .landscapeSlide,
        customWidth: CGFloat? = nil,
        customHeight: CGFloat? = nil,
        pdfFilename: String? = nil,
        pdfPageIndex: Int? = nil,
        placedImages: [PlacedImageItem] = [],
        textBoxes: [TextBoxItem] = []
    ) {
        self.id = id
        self.paperColor = paperColor
        self.paperPattern = paperPattern
        self.patternSpacing = patternSpacing
        self.canvasPreset = canvasPreset
        self.customWidth = customWidth
        self.customHeight = customHeight
        self.pdfFilename = pdfFilename
        self.pdfPageIndex = pdfPageIndex
        self.placedImages = placedImages
        self.textBoxes = textBoxes
    }

    enum CodingKeys: String, CodingKey {
        case id, paperColor, paperPattern, patternSpacing, template, canvasPreset
        case customWidth, customHeight, pdfFilename, pdfPageIndex
        case placedImages, textBoxes
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        if let color = try c.decodeIfPresent(PaperColor.self, forKey: .paperColor),
           let pattern = try c.decodeIfPresent(PaperPattern.self, forKey: .paperPattern) {
            paperColor = color
            paperPattern = pattern
        } else if let legacy = try c.decodeIfPresent(PageTemplate.self, forKey: .template) {
            paperColor = legacy.mappedColor
            paperPattern = legacy.mappedPattern
        } else {
            paperColor = .white
            paperPattern = .dotted
        }
        patternSpacing = try c.decodeIfPresent(CGFloat.self, forKey: .patternSpacing) ?? 38
        canvasPreset = try c.decodeIfPresent(CanvasSizePreset.self, forKey: .canvasPreset) ?? .landscapeSlide
        customWidth = try c.decodeIfPresent(CGFloat.self, forKey: .customWidth)
        customHeight = try c.decodeIfPresent(CGFloat.self, forKey: .customHeight)
        pdfFilename = try c.decodeIfPresent(String.self, forKey: .pdfFilename)
        pdfPageIndex = try c.decodeIfPresent(Int.self, forKey: .pdfPageIndex)
        placedImages = try c.decodeIfPresent([PlacedImageItem].self, forKey: .placedImages) ?? []
        textBoxes = try c.decodeIfPresent([TextBoxItem].self, forKey: .textBoxes) ?? []
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(paperColor, forKey: .paperColor)
        try c.encode(paperPattern, forKey: .paperPattern)
        try c.encode(patternSpacing, forKey: .patternSpacing)
        try c.encode(canvasPreset, forKey: .canvasPreset)
        try c.encodeIfPresent(customWidth, forKey: .customWidth)
        try c.encodeIfPresent(customHeight, forKey: .customHeight)
        try c.encodeIfPresent(pdfFilename, forKey: .pdfFilename)
        try c.encodeIfPresent(pdfPageIndex, forKey: .pdfPageIndex)
        try c.encode(placedImages, forKey: .placedImages)
        try c.encode(textBoxes, forKey: .textBoxes)
    }
}

struct NotebookItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var folderID: UUID? = nil
    var defaultPaperColor: PaperColor = .white
    var defaultPaperPattern: PaperPattern = .dotted
    var defaultPatternSpacing: CGFloat = 38
    var defaultCanvasPreset: CanvasSizePreset = .landscapeSlide
    var pages: [PageItem] = [PageItem()]
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    init(
        id: UUID = UUID(),
        title: String,
        folderID: UUID? = nil,
        defaultPaperColor: PaperColor = .white,
        defaultPaperPattern: PaperPattern = .dotted,
        defaultPatternSpacing: CGFloat = 38,
        defaultCanvasPreset: CanvasSizePreset = .landscapeSlide,
        pages: [PageItem] = [PageItem()],
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.folderID = folderID
        self.defaultPaperColor = defaultPaperColor
        self.defaultPaperPattern = defaultPaperPattern
        self.defaultPatternSpacing = defaultPatternSpacing
        self.defaultCanvasPreset = defaultCanvasPreset
        self.pages = pages
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case id, title, folderID, defaultPaperColor, defaultPaperPattern, defaultPatternSpacing, defaultTemplate
        case defaultCanvasPreset, pages, createdAt, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "Untitled Notebook"
        folderID = try c.decodeIfPresent(UUID.self, forKey: .folderID)
        if let col = try c.decodeIfPresent(PaperColor.self, forKey: .defaultPaperColor),
           let pat = try c.decodeIfPresent(PaperPattern.self, forKey: .defaultPaperPattern) {
            defaultPaperColor = col
            defaultPaperPattern = pat
        } else if let legacy = try c.decodeIfPresent(PageTemplate.self, forKey: .defaultTemplate) {
            defaultPaperColor = legacy.mappedColor
            defaultPaperPattern = legacy.mappedPattern
        } else {
            defaultPaperColor = .white
            defaultPaperPattern = .dotted
        }
        defaultPatternSpacing = try c.decodeIfPresent(CGFloat.self, forKey: .defaultPatternSpacing) ?? 38
        defaultCanvasPreset = try c.decodeIfPresent(CanvasSizePreset.self, forKey: .defaultCanvasPreset) ?? .landscapeSlide
        pages = try c.decodeIfPresent([PageItem].self, forKey: .pages) ?? [PageItem()]
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encodeIfPresent(folderID, forKey: .folderID)
        try c.encode(defaultPaperColor, forKey: .defaultPaperColor)
        try c.encode(defaultPaperPattern, forKey: .defaultPaperPattern)
        try c.encode(defaultPatternSpacing, forKey: .defaultPatternSpacing)
        try c.encode(defaultCanvasPreset, forKey: .defaultCanvasPreset)
        try c.encode(pages, forKey: .pages)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encode(updatedAt, forKey: .updatedAt)
    }
}

struct LibraryIndex: Codable {
    var schemaVersion: Int = 2
    var folders: [FolderItem] = []
    var notebooks: [NotebookItem] = []
}

struct NotebookBackupBundle: Codable {
    var formatVersion: Int = 2
    var appVersion: String = AppMeta.version
    var notebook: NotebookItem
    var drawingsBase64: [String: String]
    var assetsBase64: [String: String]
}

// EOF: Models.swift (TeachCanvas v1.2.1)
