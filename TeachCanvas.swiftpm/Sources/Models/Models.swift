import Foundation
import SwiftUI
import PencilKit

// MARK: - Paper & Canvas Presets

enum PageTemplate: String, Codable, CaseIterable, Identifiable {
    case blank
    case lined
    case grid
    case dotted
    case chalkboard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blank: return "Blank"
        case .lined: return "Lined"
        case .grid: return "Grid"
        case .dotted: return "Dotted"
        case .chalkboard: return "Chalkboard"
        }
    }

    var systemImage: String {
        switch self {
        case .blank: return "doc"
        case .lined: return "line.3.horizontal"
        case .grid: return "squareshape.split.3x3"
        case .dotted: return "circle.grid.3x3"
        case .chalkboard: return "rectangle.inset.filled"
        }
    }

    var isDark: Bool {
        self == .chalkboard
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

// MARK: - Toolbar Position & Tools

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

enum CanvasToolKind: String, CaseIterable, Identifiable {
    case pen
    case marker
    case highlighter
    case eraser
    case lassoInk
    case laserPointer
    case lassoShare
    case moveImages

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pen: return "Pen"
        case .marker: return "Marker"
        case .highlighter: return "Highlighter"
        case .eraser: return "Eraser"
        case .lassoInk: return "Lasso"
        case .laserPointer: return "Laser"
        case .lassoShare: return "Snap & Share"
        case .moveImages: return "Arrange Images"
        }
    }

    var systemImage: String {
        switch self {
        case .pen: return "pencil.tip"
        case .marker: return "highlighter"
        case .highlighter: return "scribble.variable"
        case .eraser: return "eraser"
        case .lassoInk: return "lasso"
        case .laserPointer: return "dot.radiowaves.left.and.right"
        case .lassoShare: return "crop"
        case .moveImages: return "photo.on.rectangle.angled"
        }
    }

    var usesPencilKit: Bool {
        switch self {
        case .pen, .marker, .highlighter, .eraser, .lassoInk:
            return true
        case .laserPointer, .lassoShare, .moveImages:
            return false
        }
    }
}

struct InkPaletteColor: Identifiable, Equatable {
    let id: String
    let name: String
    let uiColor: UIColor

    var swiftUIColor: Color { Color(uiColor: uiColor) }

    static let presets: [InkPaletteColor] = [
        InkPaletteColor(id: "black", name: "Black", uiColor: UIColor(red: 0.09, green: 0.10, blue: 0.13, alpha: 1.0)),
        InkPaletteColor(id: "navy", name: "Navy", uiColor: UIColor(red: 0.11, green: 0.24, blue: 0.55, alpha: 1.0)),
        InkPaletteColor(id: "blue", name: "Blue", uiColor: UIColor(red: 0.14, green: 0.45, blue: 0.92, alpha: 1.0)),
        InkPaletteColor(id: "red", name: "Red", uiColor: UIColor(red: 0.86, green: 0.21, blue: 0.24, alpha: 1.0)),
        InkPaletteColor(id: "green", name: "Green", uiColor: UIColor(red: 0.13, green: 0.58, blue: 0.34, alpha: 1.0)),
        InkPaletteColor(id: "amber", name: "Amber", uiColor: UIColor(red: 0.94, green: 0.65, blue: 0.11, alpha: 1.0)),
        InkPaletteColor(id: "white", name: "Chalk White", uiColor: UIColor(red: 0.97, green: 0.98, blue: 0.99, alpha: 1.0))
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

struct PageItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var template: PageTemplate = .dotted
    var canvasPreset: CanvasSizePreset = .landscapeSlide
    var customWidth: CGFloat? = nil
    var customHeight: CGFloat? = nil
    var pdfFilename: String? = nil
    var pdfPageIndex: Int? = nil
    var placedImages: [PlacedImageItem] = []

    var pageSize: CGSize {
        if let w = customWidth, let h = customHeight, w > 100, h > 100 {
            return CGSize(width: w, height: h)
        }
        return canvasPreset.size
    }
}

struct NotebookItem: Identifiable, Codable, Hashable {
    var id: UUID = UUID()
    var title: String
    var folderID: UUID? = nil
    var defaultTemplate: PageTemplate = .dotted
    var defaultCanvasPreset: CanvasSizePreset = .landscapeSlide
    var pages: [PageItem] = [PageItem()]
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
}

struct LibraryIndex: Codable {
    var schemaVersion: Int = 1
    var folders: [FolderItem] = []
    var notebooks: [NotebookItem] = []
}

struct NotebookBackupBundle: Codable {
    var formatVersion: Int = 1
    var appVersion: String = AppMeta.version
    var notebook: NotebookItem
    var drawingsBase64: [String: String] // pageID.uuidString -> PKDrawing data base64
    var assetsBase64: [String: String]   // filename -> asset data base64
}

// EOF: Models.swift (TeachCanvas v1.0.0)
