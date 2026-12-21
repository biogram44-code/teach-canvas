import SwiftUI
import UIKit
import PencilKit
import PDFKit

@MainActor
final class CanvasController: ObservableObject {
    @Published var canUndo: Bool = false
    @Published var canRedo: Bool = false

    weak var canvasView: PKCanvasView?
    weak var scrollView: UIScrollView?
    weak var pageContainerView: UIView?

    func undo() {
        canvasView?.undoManager?.undo()
        refreshUndoState()
    }

    func redo() {
        canvasView?.undoManager?.redo()
        refreshUndoState()
    }

    func refreshUndoState() {
        canUndo = canvasView?.undoManager?.canUndo ?? false
        canRedo = canvasView?.undoManager?.canRedo ?? false
    }

    func zoomToFit() {
        guard let scrollView = scrollView,
              let container = pageContainerView else { return }
        let boundsSize = scrollView.bounds.size
        let pageSize = container.bounds.size
        guard boundsSize.width > 10, boundsSize.height > 10,
              pageSize.width > 10, pageSize.height > 10 else { return }

        let padding: CGFloat = 32
        let scaleX = (boundsSize.width - padding) / pageSize.width
        let scaleY = (boundsSize.height - padding) / pageSize.height
        let fitScale = min(scaleX, scaleY, 1.5)
        scrollView.minimumZoomScale = min(0.3, fitScale * 0.6)
        scrollView.setZoomScale(fitScale, animated: true)
        centerContent(in: scrollView, container: container)
    }

    func centerContent(in scrollView: UIScrollView, container: UIView) {
        let boundsSize = scrollView.bounds.size
        let contentSize = scrollView.contentSize
        let offsetX = max((boundsSize.width - contentSize.width) * 0.5, 0)
        let offsetY = max((boundsSize.height - contentSize.height) * 0.5, 0)
        scrollView.contentInset = UIEdgeInsets(top: offsetY, left: offsetX, bottom: offsetY, right: offsetX)
    }

    /// Converts points in the SwiftUI overlay coordinate space (matching scrollView bounds)
    /// into page-local coordinates (0...pageSize.width, 0...pageSize.height).
    func convertOverlayPointsToPage(_ points: [CGPoint]) -> [CGPoint] {
        guard let scrollView = scrollView,
              let container = pageContainerView else { return points }
        return points.map { pt in
            scrollView.convert(pt, to: container)
        }
    }
}

struct ZoomablePencilCanvasView: UIViewRepresentable {
    @ObservedObject var store: LibraryStore
    @ObservedObject var controller: CanvasController
    let page: PageItem
    let isPresentationMode: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(store: store, controller: controller)
    }

    func makeUIView(context: Context) -> UIScrollView {
        let scrollView = UIScrollView()
        scrollView.delegate = context.coordinator
        scrollView.minimumZoomScale = 0.3
        scrollView.maximumZoomScale = 4.0
        scrollView.bouncesZoom = true
        scrollView.delaysContentTouches = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.backgroundColor = isPresentationMode
            ? (page.template.isDark ? UIColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1.0) : UIColor.black)
            : UIColor.systemGroupedBackground

        let container = UIView(frame: CGRect(origin: .zero, size: page.pageSize))
        container.backgroundColor = .clear
        container.layer.shadowColor = UIColor.black.cgColor
        container.layer.shadowOpacity = isPresentationMode ? 0.0 : 0.12
        container.layer.shadowRadius = 14
        container.layer.shadowOffset = CGSize(width: 0, height: 4)

        let bgView = PageBackgroundUIView(frame: container.bounds)
        bgView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(bgView)

        let imagesLayer = UIView(frame: container.bounds)
        imagesLayer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        imagesLayer.backgroundColor = .clear
        container.addSubview(imagesLayer)

        let canvasView = PKCanvasView(frame: container.bounds)
        canvasView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        canvasView.isScrollEnabled = false
        canvasView.isOpaque = false
        canvasView.backgroundColor = .clear
        canvasView.delegate = context.coordinator
        container.addSubview(canvasView)

        scrollView.addSubview(container)
        scrollView.contentSize = page.pageSize

        context.coordinator.scrollView = scrollView
        context.coordinator.containerView = container
        context.coordinator.backgroundView = bgView
        context.coordinator.imagesLayer = imagesLayer
        context.coordinator.canvasView = canvasView

        controller.scrollView = scrollView
        controller.pageContainerView = container
        controller.canvasView = canvasView

        context.coordinator.applyState(page: page, isPresentationMode: isPresentationMode, forceFit: true)
        return scrollView
    }

    func updateUIView(_ scrollView: UIScrollView, context: Context) {
        context.coordinator.store = store
        context.coordinator.controller = controller
        scrollView.backgroundColor = isPresentationMode
            ? (page.template.isDark ? UIColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1.0) : UIColor.black)
            : UIColor.systemGroupedBackground
        context.coordinator.applyState(page: page, isPresentationMode: isPresentationMode, forceFit: false)
    }

    // MARK: - Coordinator

    @MainActor
    final class Coordinator: NSObject, UIScrollViewDelegate, PKCanvasViewDelegate {
        var store: LibraryStore
        var controller: CanvasController

        weak var scrollView: UIScrollView?
        weak var containerView: UIView?
        weak var backgroundView: PageBackgroundUIView?
        weak var imagesLayer: UIView?
        weak var canvasView: PKCanvasView?

        private var loadedPageID: UUID?
        private var loadedPageSize: CGSize = .zero
        private var isUpdatingProgrammatically = false
        private let toolPicker = PKToolPicker()
        private var imageViewsByID: [UUID: PlacedImageHandleView] = [:]

        init(store: LibraryStore, controller: CanvasController) {
            self.store = store
            self.controller = controller
        }

        func applyState(page: PageItem, isPresentationMode: Bool, forceFit: Bool) {
            guard let scrollView = scrollView,
                  let container = containerView,
                  let bgView = backgroundView,
                  let canvasView = canvasView else { return }

            let pageChanged = (loadedPageID != page.id)
            let sizeChanged = (loadedPageSize != page.pageSize)

            if pageChanged || sizeChanged {
                loadedPageID = page.id
                loadedPageSize = page.pageSize

                scrollView.setZoomScale(1.0, animated: false)
                container.frame = CGRect(origin: .zero, size: page.pageSize)
                bgView.frame = container.bounds
                imagesLayer?.frame = container.bounds
                canvasView.frame = container.bounds
                scrollView.contentSize = page.pageSize

                isUpdatingProgrammatically = true
                canvasView.drawing = store.loadDrawing(for: page.id)
                isUpdatingProgrammatically = false
                controller.refreshUndoState()

                DispatchQueue.main.async { [weak self] in
                    self?.fitPageToViewport(animated: false)
                }
            } else if forceFit {
                DispatchQueue.main.async { [weak self] in
                    self?.fitPageToViewport(animated: false)
                }
            }

            // Update template & PDF background
            bgView.template = page.template
            if let pdfName = page.pdfFilename,
               let pdfIdx = page.pdfPageIndex,
               let doc = store.loadPDFDocument(named: pdfName) {
                bgView.pdfPage = doc.page(at: pdfIdx)
            } else {
                bgView.pdfPage = nil
            }

            // Match PencilKit ink contrast to chalkboard vs light paper
            canvasView.overrideUserInterfaceStyle = page.template.isDark ? .dark : .light
            canvasView.drawingPolicy = store.pencilOnly ? .pencilOnly : .anyInput

            // Sync placed images
            syncPlacedImages(page: page, isPresentationMode: isPresentationMode)

            // Determine if PencilKit should accept ink right now
            let allowDrawing: Bool
            if isPresentationMode {
                allowDrawing = (store.activeTool == .pen || store.activeTool == .highlighter || store.activeTool == .eraser)
            } else {
                allowDrawing = store.activeTool.usesPencilKit
            }
            canvasView.isUserInteractionEnabled = allowDrawing

            // Sync docked vs Apple Floating PKToolPicker
            if !isPresentationMode && store.toolbarPosition == .appleFloating && allowDrawing {
                toolPicker.addObserver(canvasView)
                toolPicker.setVisible(true, forFirstResponder: canvasView)
                if !canvasView.isFirstResponder {
                    canvasView.becomeFirstResponder()
                }
            } else {
                toolPicker.setVisible(false, forFirstResponder: canvasView)
                toolPicker.removeObserver(canvasView)
                if allowDrawing {
                    canvasView.tool = store.currentPKTool()
                }
            }
        }

        private func fitPageToViewport(animated: Bool) {
            guard let scrollView = scrollView,
                  let container = containerView else { return }
            let boundsSize = scrollView.bounds.size
            let pageSize = container.bounds.size
            guard boundsSize.width > 10, boundsSize.height > 10,
                  pageSize.width > 10, pageSize.height > 10 else { return }

            let padding: CGFloat = 28
            let scaleX = (boundsSize.width - padding) / pageSize.width
            let scaleY = (boundsSize.height - padding) / pageSize.height
            let fitScale = min(scaleX, scaleY, 1.4)
            scrollView.minimumZoomScale = min(0.3, fitScale * 0.6)
            scrollView.setZoomScale(fitScale, animated: animated)
            controller.centerContent(in: scrollView, container: container)
        }

        private func syncPlacedImages(page: PageItem, isPresentationMode: Bool) {
            guard let layer = imagesLayer else { return }
            let isArrangeMode = (!isPresentationMode && store.activeTool == .moveImages)
            layer.isUserInteractionEnabled = isArrangeMode

            let currentIDs = Set(page.placedImages.map(\.id))
            for (id, view) in imageViewsByID where !currentIDs.contains(id) {
                view.removeFromSuperview()
                imageViewsByID.removeValue(forKey: id)
            }

            for item in page.placedImages {
                let view: PlacedImageHandleView
                if let existing = imageViewsByID[item.id] {
                    view = existing
                } else {
                    view = PlacedImageHandleView(item: item)
                    view.onUpdate = { [weak self] updated in
                        self?.store.updatePlacedImage(updated)
                    }
                    view.onDelete = { [weak self] id in
                        self?.store.deletePlacedImage(id: id)
                    }
                    layer.addSubview(view)
                    imageViewsByID[item.id] = view
                }
                view.imageView.image = store.loadAssetImage(named: item.filename)
                view.apply(item: item, editable: isArrangeMode)
            }
        }

        // MARK: - UIScrollViewDelegate

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            containerView
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            if let container = containerView {
                controller.centerContent(in: scrollView, container: container)
            }
        }

        func scrollViewDidEndZooming(_ scrollView: UIScrollView, with view: UIView?, atScale scale: CGFloat) {
            // Keep vector template & ink razor-sharp after zooming in
            let renderScale = min(UIScreen.main.scale * max(scale, 1.0), 6.0)
            backgroundView?.contentScaleFactor = renderScale
            backgroundView?.setNeedsDisplay()
        }

        // MARK: - PKCanvasViewDelegate

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isUpdatingProgrammatically, let pageID = loadedPageID else { return }
            store.saveDrawing(canvasView.drawing, for: pageID)
            controller.refreshUndoState()
        }
    }
}

/// Interactive image frame used when "Arrange Images" mode is active.
final class PlacedImageHandleView: UIView {
    let imageView = UIImageView()
    private let borderLayer = CAShapeLayer()
    private let resizeHandle = UIView()
    private let deleteButton = UIButton(type: .system)

    private var item: PlacedImageItem
    var onUpdate: ((PlacedImageItem) -> Void)?
    var onDelete: ((UUID) -> Void)?

    init(item: PlacedImageItem) {
        self.item = item
        super.init(frame: item.frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        imageView.frame = bounds
        imageView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        addSubview(imageView)

        borderLayer.strokeColor = UIColor.systemIndigo.cgColor
        borderLayer.fillColor = UIColor.clear.cgColor
        borderLayer.lineWidth = 2.0
        borderLayer.lineDashPattern = [6, 4]
        layer.addSublayer(borderLayer)

        resizeHandle.backgroundColor = .systemIndigo
        resizeHandle.layer.cornerRadius = 12
        resizeHandle.layer.borderColor = UIColor.white.cgColor
        resizeHandle.layer.borderWidth = 2
        addSubview(resizeHandle)

        deleteButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        deleteButton.tintColor = .systemRed
        deleteButton.backgroundColor = .white
        deleteButton.layer.cornerRadius = 13
        deleteButton.addTarget(self, action: #selector(handleDelete), for: .touchUpInside)
        addSubview(deleteButton)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handleDrag(_:)))
        addGestureRecognizer(pan)

        let resizePan = UIPanGestureRecognizer(target: self, action: #selector(handleResize(_:)))
        resizeHandle.addGestureRecognizer(resizePan)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        borderLayer.path = UIBezierPath(rect: bounds).cgPath
        resizeHandle.frame = CGRect(x: bounds.maxX - 24, y: bounds.maxY - 24, width: 24, height: 24)
        deleteButton.frame = CGRect(x: -10, y: -10, width: 26, height: 26)
    }

    func apply(item: PlacedImageItem, editable: Bool) {
        self.item = item
        self.frame = item.frame
        borderLayer.isHidden = !editable
        resizeHandle.isHidden = !editable
        deleteButton.isHidden = !editable
        isUserInteractionEnabled = editable
    }

    @objc private func handleDelete() {
        onDelete?(item.id)
    }

    @objc private func handleDrag(_ gesture: UIPanGestureRecognizer) {
        guard let parent = superview else { return }
        let delta = gesture.translation(in: parent)
        gesture.setTranslation(.zero, in: parent)
        var next = frame
        next.origin.x += delta.x
        next.origin.y += delta.y
        frame = next
        if gesture.state == .ended || gesture.state == .cancelled {
            item.frame = frame
            onUpdate?(item)
        }
    }

    @objc private func handleResize(_ gesture: UIPanGestureRecognizer) {
        guard let parent = superview else { return }
        let delta = gesture.translation(in: parent)
        gesture.setTranslation(.zero, in: parent)
        var next = frame
        next.size.width = max(80, next.size.width + delta.x)
        next.size.height = max(80, next.size.height + delta.y)
        frame = next
        if gesture.state == .ended || gesture.state == .cancelled {
            item.frame = frame
            onUpdate?(item)
        }
    }
}

// EOF: PencilCanvasContainer.swift (TeachCanvas v1.0.0)
