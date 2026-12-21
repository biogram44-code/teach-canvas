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

    func convertOverlayPointToPage(_ point: CGPoint) -> CGPoint {
        guard let scrollView = scrollView,
              let container = pageContainerView else { return point }
        return scrollView.convert(point, to: container)
    }

    func convertOverlayPointsToPage(_ points: [CGPoint]) -> [CGPoint] {
        guard let scrollView = scrollView,
              let container = pageContainerView else { return points }
        return points.map { scrollView.convert($0, to: container) }
    }

    func convertPageRectToOverlay(_ rect: CGRect) -> CGRect {
        guard let scrollView = scrollView,
              let container = pageContainerView else { return rect }
        return container.convert(rect, to: scrollView)
    }

    var currentZoomScale: CGFloat {
        scrollView?.zoomScale ?? 1.0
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
            ? (page.paperColor.isDark ? UIColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1.0) : UIColor.black)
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

        let textBoxesLayer = UIView(frame: container.bounds)
        textBoxesLayer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        textBoxesLayer.backgroundColor = .clear
        container.addSubview(textBoxesLayer)

        let canvasView = PKCanvasView(frame: container.bounds)
        canvasView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        canvasView.isScrollEnabled = false
        canvasView.isOpaque = false
        canvasView.backgroundColor = .clear
        canvasView.delegate = context.coordinator
        container.addSubview(canvasView)

        // Tap gesture on textBoxesLayer to create a new TextBox anywhere on the page
        let tapToAddText = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTextLayerTap(_:)))
        tapToAddText.cancelsTouchesInView = false
        textBoxesLayer.addGestureRecognizer(tapToAddText)

        scrollView.addSubview(container)
        scrollView.contentSize = page.pageSize

        context.coordinator.scrollView = scrollView
        context.coordinator.containerView = container
        context.coordinator.backgroundView = bgView
        context.coordinator.imagesLayer = imagesLayer
        context.coordinator.textBoxesLayer = textBoxesLayer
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
            ? (page.paperColor.isDark ? UIColor(red: 0.08, green: 0.09, blue: 0.12, alpha: 1.0) : UIColor.black)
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
        weak var textBoxesLayer: UIView?
        weak var canvasView: PKCanvasView?

        private var loadedPageID: UUID?
        private var loadedPageSize: CGSize = .zero
        private var appliedDrawingRevision: Int = -1
        private var isUpdatingProgrammatically = false
        private let toolPicker = PKToolPicker()
        private var imageViewsByID: [UUID: PlacedImageHandleView] = [:]
        private var textBoxViewsByID: [UUID: TextBoxHandleView] = [:]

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
            let revisionChanged = (appliedDrawingRevision != store.drawingRevision)

            if pageChanged || sizeChanged {
                loadedPageID = page.id
                loadedPageSize = page.pageSize
                appliedDrawingRevision = store.drawingRevision

                scrollView.setZoomScale(1.0, animated: false)
                container.frame = CGRect(origin: .zero, size: page.pageSize)
                bgView.frame = container.bounds
                imagesLayer?.frame = container.bounds
                textBoxesLayer?.frame = container.bounds
                canvasView.frame = container.bounds
                scrollView.contentSize = page.pageSize

                isUpdatingProgrammatically = true
                canvasView.drawing = store.loadDrawing(for: page.id)
                isUpdatingProgrammatically = false
                controller.refreshUndoState()

                DispatchQueue.main.async { [weak self] in
                    self?.fitPageToViewport(animated: false)
                }
            } else {
                if revisionChanged {
                    appliedDrawingRevision = store.drawingRevision
                    isUpdatingProgrammatically = true
                    canvasView.drawing = store.loadDrawing(for: page.id)
                    isUpdatingProgrammatically = false
                    controller.refreshUndoState()
                }
                if forceFit {
                    DispatchQueue.main.async { [weak self] in
                        self?.fitPageToViewport(animated: false)
                    }
                }
            }

            // Update Paper Color x Pattern & PDF background
            bgView.paperColor = page.paperColor
            bgView.paperPattern = page.paperPattern
            if let pdfName = page.pdfFilename,
               let pdfIdx = page.pdfPageIndex,
               let doc = store.loadPDFDocument(named: pdfName) {
                bgView.pdfPage = doc.page(at: pdfIdx)
            } else {
                bgView.pdfPage = nil
            }

            // Match PencilKit ink contrast to dark vs light/cream paper
            canvasView.overrideUserInterfaceStyle = page.paperColor.isDark ? .dark : .light
            canvasView.drawingPolicy = store.pencilOnly ? .pencilOnly : .anyInput

            // Sync placed images & text boxes
            syncPlacedImages(page: page, isPresentationMode: isPresentationMode)
            syncTextBoxes(page: page, isPresentationMode: isPresentationMode)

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

        @objc func handleTextLayerTap(_ gesture: UITapGestureRecognizer) {
            guard store.activeTool == .textBox,
                  let layer = textBoxesLayer else { return }
            let location = gesture.location(in: layer)
            // Ignore taps that hit an existing text box
            for (_, tbView) in textBoxViewsByID {
                if tbView.frame.insetBy(dx: -12, dy: -12).contains(location) {
                    return
                }
            }
            if let created = store.addTextBox(at: location) {
                DispatchQueue.main.async { [weak self] in
                    self?.textBoxViewsByID[created.id]?.focusEditor()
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

        private func syncTextBoxes(page: PageItem, isPresentationMode: Bool) {
            guard let layer = textBoxesLayer else { return }
            let isTextMode = (!isPresentationMode && store.activeTool == .textBox)
            layer.isUserInteractionEnabled = isTextMode

            let currentIDs = Set(page.textBoxes.map(\.id))
            for (id, view) in textBoxViewsByID where !currentIDs.contains(id) {
                view.removeFromSuperview()
                textBoxViewsByID.removeValue(forKey: id)
            }

            for item in page.textBoxes {
                let view: TextBoxHandleView
                if let existing = textBoxViewsByID[item.id] {
                    view = existing
                } else {
                    view = TextBoxHandleView(item: item)
                    view.onUpdate = { [weak self] updated in
                        self?.store.updateTextBox(updated)
                    }
                    view.onDelete = { [weak self] id in
                        self?.store.deleteTextBox(id: id)
                    }
                    layer.addSubview(view)
                    textBoxViewsByID[item.id] = view
                }
                view.apply(item: item, editable: isTextMode)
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
            let renderScale = min(UIScreen.main.scale * max(scale, 1.0), 6.0)
            backgroundView?.contentScaleFactor = renderScale
            backgroundView?.setNeedsDisplay()
        }

        // MARK: - PKCanvasViewDelegate

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !isUpdatingProgrammatically, let pageID = loadedPageID else { return }

            // Zero-lag post-stroke Shape Snap when Shape tool is active
            if store.activeTool == .shape,
               let snapped = ShapeSnapRecognizer.snapLastStrokeIfApplicable(in: canvasView.drawing) {
                isUpdatingProgrammatically = true
                canvasView.drawing = snapped
                isUpdatingProgrammatically = false
                store.saveDrawing(snapped, for: pageID, bumpRevision: false)
                controller.refreshUndoState()
                return
            }

            store.saveDrawing(canvasView.drawing, for: pageID, bumpRevision: false)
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

        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(handleDrag(_:))))
        resizeHandle.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(handleResize(_:))))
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

    @objc private func handleDelete() { onDelete?(item.id) }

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

/// Interactive TextBox view that lives inside the zoomable page container (pixel-locked to canvas).
final class TextBoxHandleView: UIView, UITextViewDelegate {
    private let textView = UITextView()
    private let borderLayer = CAShapeLayer()
    private let resizeHandle = UIView()
    private let deleteButton = UIButton(type: .system)
    private let smallerFontButton = UIButton(type: .system)
    private let largerFontButton = UIButton(type: .system)

    private var item: TextBoxItem
    var onUpdate: ((TextBoxItem) -> Void)?
    var onDelete: ((UUID) -> Void)?

    init(item: TextBoxItem) {
        self.item = item
        super.init(frame: item.frame)
        setupUI()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupUI() {
        backgroundColor = .clear

        textView.backgroundColor = .clear
        textView.delegate = self
        textView.isScrollEnabled = false
        textView.textContainerInset = UIEdgeInsets(top: 6, left: 6, bottom: 6, right: 6)
        addSubview(textView)

        borderLayer.strokeColor = UIColor.systemIndigo.cgColor
        borderLayer.fillColor = UIColor.clear.cgColor
        borderLayer.lineWidth = 1.8
        borderLayer.lineDashPattern = [5, 4]
        layer.addSublayer(borderLayer)

        resizeHandle.backgroundColor = .systemIndigo
        resizeHandle.layer.cornerRadius = 11
        resizeHandle.layer.borderColor = UIColor.white.cgColor
        resizeHandle.layer.borderWidth = 2
        addSubview(resizeHandle)

        deleteButton.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        deleteButton.tintColor = .systemRed
        deleteButton.backgroundColor = .white
        deleteButton.layer.cornerRadius = 13
        deleteButton.addTarget(self, action: #selector(handleDelete), for: .touchUpInside)
        addSubview(deleteButton)

        smallerFontButton.setTitle("A-", for: .normal)
        smallerFontButton.titleLabel?.font = .systemFont(ofSize: 12, weight: .bold)
        smallerFontButton.backgroundColor = UIColor.secondarySystemBackground
        smallerFontButton.layer.cornerRadius = 10
        smallerFontButton.addTarget(self, action: #selector(decreaseFont), for: .touchUpInside)
        addSubview(smallerFontButton)

        largerFontButton.setTitle("A+", for: .normal)
        largerFontButton.titleLabel?.font = .systemFont(ofSize: 12, weight: .bold)
        largerFontButton.backgroundColor = UIColor.secondarySystemBackground
        largerFontButton.layer.cornerRadius = 10
        largerFontButton.addTarget(self, action: #selector(increaseFont), for: .touchUpInside)
        addSubview(largerFontButton)

        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(handleDrag(_:))))
        resizeHandle.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(handleResize(_:))))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        textView.frame = bounds
        borderLayer.path = UIBezierPath(roundedRect: bounds, cornerRadius: 6).cgPath
        resizeHandle.frame = CGRect(x: bounds.maxX - 22, y: bounds.maxY - 22, width: 22, height: 22)
        deleteButton.frame = CGRect(x: -10, y: -10, width: 26, height: 26)
        smallerFontButton.frame = CGRect(x: bounds.maxX - 66, y: -12, width: 28, height: 22)
        largerFontButton.frame = CGRect(x: bounds.maxX - 32, y: -12, width: 28, height: 22)
    }

    func focusEditor() {
        textView.becomeFirstResponder()
    }

    func apply(item: TextBoxItem, editable: Bool) {
        self.item = item
        if !textView.isFirstResponder {
            self.frame = item.frame
            if textView.text != item.text {
                textView.text = item.text
            }
        }
        textView.font = UIFont.systemFont(ofSize: item.fontSize, weight: .regular)
        textView.textColor = item.color.uiColor
        textView.isEditable = editable
        textView.isSelectable = editable

        borderLayer.isHidden = !editable
        resizeHandle.isHidden = !editable
        deleteButton.isHidden = !editable
        smallerFontButton.isHidden = !editable
        largerFontButton.isHidden = !editable
        isUserInteractionEnabled = editable
    }

    func textViewDidChange(_ textView: UITextView) {
        item.text = textView.text
        onUpdate?(item)
    }

    @objc private func handleDelete() { onDelete?(item.id) }

    @objc private func decreaseFont() {
        item.fontSize = max(12, item.fontSize - 3)
        textView.font = UIFont.systemFont(ofSize: item.fontSize, weight: .regular)
        onUpdate?(item)
    }

    @objc private func increaseFont() {
        item.fontSize = min(72, item.fontSize + 3)
        textView.font = UIFont.systemFont(ofSize: item.fontSize, weight: .regular)
        onUpdate?(item)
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
        next.size.width = max(120, next.size.width + delta.x)
        next.size.height = max(48, next.size.height + delta.y)
        frame = next
        if gesture.state == .ended || gesture.state == .cancelled {
            item.frame = frame
            onUpdate?(item)
        }
    }
}

// EOF: PencilCanvasContainer.swift (TeachCanvas v1.2.0)
