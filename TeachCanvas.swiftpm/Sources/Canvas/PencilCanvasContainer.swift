import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import PencilKit
import PDFKit

@MainActor
final class CanvasController: ObservableObject {
    @Published var canUndo: Bool = false
    @Published var canRedo: Bool = false
    @Published var holdShapeIndicatorVisible: Bool = false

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

    func dismissKeyboard() {
        scrollView?.endEditing(true)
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

/// Non-blocking gesture monitor that detects Draw-and-Hold (~0.45s pause at end of a Pen/Highlighter stroke)
/// without adding any touch delay or latency to normal PencilKit handwriting.
final class StrokeHoldMonitorGestureRecognizer: UIGestureRecognizer {
    var isMonitoringEnabled: Bool = true
    var pencilOnly: Bool = true
    var onHoldStateChanged: ((Bool) -> Void)?

    private(set) var didTriggerHold: Bool = false
    private var lastAnchorPoint: CGPoint = .zero
    private var holdTimer: Timer?
    private let holdDuration: TimeInterval = 0.45
    private let movementTolerance: CGFloat = 10.0

    override init(target: Any?, action: Selector?) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    func consumeTriggeredHold() -> Bool {
        let wasTriggered = didTriggerHold
        didTriggerHold = false
        return wasTriggered
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        cancelTimer()
        didTriggerHold = false
        onHoldStateChanged?(false)

        guard isMonitoringEnabled, let touch = touches.first else { return }
        if pencilOnly && touch.type != .pencil { return }
        lastAnchorPoint = touch.location(in: view)
        scheduleHoldTimer()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard isMonitoringEnabled, let touch = touches.first else { return }
        if pencilOnly && touch.type != .pencil { return }

        let current = touch.location(in: view)
        let dist = hypot(current.x - lastAnchorPoint.x, current.y - lastAnchorPoint.y)
        if dist > movementTolerance {
            lastAnchorPoint = current
            if didTriggerHold {
                didTriggerHold = false
                onHoldStateChanged?(false)
            }
            scheduleHoldTimer()
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        cancelTimer()
        onHoldStateChanged?(false)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        cancelTimer()
        didTriggerHold = false
        onHoldStateChanged?(false)
    }

    private func scheduleHoldTimer() {
        cancelTimer()
        holdTimer = Timer.scheduledTimer(withTimeInterval: holdDuration, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.didTriggerHold = true
            let haptic = UIImpactFeedbackGenerator(style: .light)
            haptic.impactOccurred()
            self.onHoldStateChanged?(true)
        }
    }

    private func cancelTimer() {
        holdTimer?.invalidate()
        holdTimer = nil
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
        // Literal ink colors always — never invert/shift colors on Dark paper
        canvasView.overrideUserInterfaceStyle = .light
        canvasView.delegate = context.coordinator
        container.addSubview(canvasView)

        // Non-blocking Draw-and-Hold monitor for Pen & Highlighter
        let holdMonitor = StrokeHoldMonitorGestureRecognizer(target: nil, action: nil)
        holdMonitor.delegate = context.coordinator
        holdMonitor.onHoldStateChanged = { [weak controller] active in
            DispatchQueue.main.async {
                controller?.holdShapeIndicatorVisible = active
            }
        }
        canvasView.addGestureRecognizer(holdMonitor)

        // Tap gesture on textBoxesLayer to create or finish editing TextBoxes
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
        context.coordinator.holdMonitor = holdMonitor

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
    final class Coordinator: NSObject, UIScrollViewDelegate, PKCanvasViewDelegate, UIGestureRecognizerDelegate {
        var store: LibraryStore
        var controller: CanvasController

        weak var scrollView: UIScrollView?
        weak var containerView: UIView?
        weak var backgroundView: PageBackgroundUIView?
        weak var imagesLayer: UIView?
        weak var textBoxesLayer: UIView?
        weak var canvasView: PKCanvasView?
        weak var holdMonitor: StrokeHoldMonitorGestureRecognizer?

        private var loadedPageID: UUID?
        private var loadedPageSize: CGSize = .zero
        private var appliedDrawingRevision: Int = -1
        private var isUpdatingProgrammatically = false
        private let toolPicker = PKToolPicker()
        private var imageViewsByID: [UUID: PlacedImageHandleView] = [:]
        private var textBoxViewsByID: [UUID: TextBoxHandleView] = [:]
        private var pendingFocusTextBoxID: UUID? = nil

        init(store: LibraryStore, controller: CanvasController) {
            self.store = store
            self.controller = controller
        }

        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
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

            // Update Paper Color x Pattern x Spacing & PDF background
            bgView.paperColor = page.paperColor
            bgView.paperPattern = page.paperPattern
            bgView.patternSpacing = page.patternSpacing
            if let pdfName = page.pdfFilename,
               let pdfIdx = page.pdfPageIndex,
               let doc = store.loadPDFDocument(named: pdfName) {
                bgView.pdfPage = doc.page(at: pdfIdx)
            } else {
                bgView.pdfPage = nil
            }

            // Literal ink colors ALWAYS (never invert on Dark paper)
            canvasView.overrideUserInterfaceStyle = .light
            canvasView.drawingPolicy = store.pencilOnly ? .pencilOnly : .anyInput

            // Configure Draw-and-Hold monitor for Pen & Highlighter
            holdMonitor?.isMonitoringEnabled = (!isPresentationMode && (store.activeTool == .pen || store.activeTool == .highlighter))
            holdMonitor?.pencilOnly = store.pencilOnly

            // Sync placed images & text boxes
            syncPlacedImages(page: page, isPresentationMode: isPresentationMode)
            syncTextBoxes(page: page, isPresentationMode: isPresentationMode)

            // Bring interactive layer to front when arranging images or editing text boxes
            if !isPresentationMode && store.activeTool == .textBox, let tbLayer = textBoxesLayer {
                container.bringSubviewToFront(tbLayer)
            } else if !isPresentationMode && store.activeTool == .moveImages, let imgLayer = imagesLayer {
                container.bringSubviewToFront(imgLayer)
            } else {
                container.bringSubviewToFront(canvasView)
            }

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

            // If user tapped inside an existing text box, focus & select it
            for (id, tbView) in textBoxViewsByID {
                if tbView.frame.insetBy(dx: -10, dy: -10).contains(location) {
                    store.selectedTextBoxID = id
                    tbView.focusEditor()
                    return
                }
            }

            // If a text box is currently open/focused, tapping outside finishes typing & deletes it if empty
            let anyEditing = textBoxViewsByID.values.contains(where: { $0.isEditingText })
            if anyEditing || store.selectedTextBoxID != nil {
                layer.endEditing(true)
                store.selectedTextBoxID = nil
                store.pruneEmptyTextBoxes(except: nil)
                return
            }

            // Otherwise create a fresh TextBox right where tapped and pop up keyboard immediately
            if let created = store.addTextBox(at: location) {
                pendingFocusTextBoxID = created.id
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
                    view.onBeginEditing = { [weak self] id in
                        self?.store.selectedTextBoxID = id
                    }
                    view.onEndEditing = { [weak self] id, isEmpty in
                        if isEmpty {
                            self?.store.deleteTextBox(id: id)
                        }
                    }
                    layer.addSubview(view)
                    textBoxViewsByID[item.id] = view
                }
                let isSelected = (store.selectedTextBoxID == item.id)
                view.apply(item: item, editable: isTextMode, highlighted: isTextMode && isSelected)

                // Immediately pop up keyboard / focus cursor for newly created text box
                if isTextMode, pendingFocusTextBoxID == item.id {
                    pendingFocusTextBoxID = nil
                    DispatchQueue.main.async {
                        view.focusEditor()
                    }
                }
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

            let heldInPenOrHighlighter = (store.activeTool == .pen || store.activeTool == .highlighter)
                && (holdMonitor?.consumeTriggeredHold() ?? false)
            let shouldSnapShape = (store.activeTool == .shape) || heldInPenOrHighlighter

            if shouldSnapShape,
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

/// Interactive formatted TextBox view (supports Font Family, Bold, Italic, Underline, Size, Color,
/// iPad software keyboard + Bluetooth / Magic Keyboard / Universal Control).
final class TextBoxHandleView: UIView, UITextViewDelegate {
    private let textView = UITextView()
    private let placeholderLabel = UILabel()
    private let borderLayer = CAShapeLayer()
    private let resizeHandle = UIView()
    private let deleteButton = UIButton(type: .system)

    private var item: TextBoxItem
    var onUpdate: ((TextBoxItem) -> Void)?
    var onDelete: ((UUID) -> Void)?
    var onBeginEditing: ((UUID) -> Void)?
    var onEndEditing: ((UUID, Bool) -> Void)?

    var isEditingText: Bool {
        textView.isFirstResponder
    }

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

        placeholderLabel.text = "Type here…"
        placeholderLabel.textColor = UIColor.secondaryLabel.withAlphaComponent(0.65)
        placeholderLabel.isUserInteractionEnabled = false
        addSubview(placeholderLabel)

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

        addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(handleDrag(_:))))
        resizeHandle.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(handleResize(_:))))
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        textView.frame = bounds
        placeholderLabel.frame = CGRect(x: 11, y: 6, width: max(40, bounds.width - 20), height: 34)
        borderLayer.path = UIBezierPath(roundedRect: bounds, cornerRadius: 6).cgPath
        resizeHandle.frame = CGRect(x: bounds.maxX - 22, y: bounds.maxY - 22, width: 22, height: 22)
        deleteButton.frame = CGRect(x: -10, y: -10, width: 26, height: 26)
    }

    func focusEditor() {
        textView.isEditable = true
        textView.becomeFirstResponder()
    }

    func apply(item: TextBoxItem, editable: Bool, highlighted: Bool) {
        self.item = item
        if !textView.isFirstResponder {
            self.frame = item.frame
        }
        applyTextStyling(item: item)
        placeholderLabel.font = item.fontFamily.uiFont(size: item.fontSize, bold: false, italic: false)
        placeholderLabel.isHidden = !editable || !item.text.isEmpty

        textView.isEditable = editable
        textView.isSelectable = editable

        borderLayer.isHidden = !editable
        borderLayer.lineWidth = highlighted ? 2.4 : 1.4
        resizeHandle.isHidden = !editable
        deleteButton.isHidden = !editable
        isUserInteractionEnabled = editable
    }

    private func applyTextStyling(item: TextBoxItem) {
        let selectedRange = textView.selectedRange
        let font = item.fontFamily.uiFont(size: item.fontSize, bold: item.isBold, italic: item.isItalic)
        var attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: item.color.uiColor
        ]
        if item.isUnderlined {
            attrs[.underlineStyle] = NSUnderlineStyle.single.rawValue
        }
        textView.typingAttributes = attrs

        if textView.text != item.text || !textView.isFirstResponder {
            textView.attributedText = NSAttributedString(string: item.text, attributes: attrs)
        } else {
            let currentText = textView.text ?? ""
            textView.attributedText = NSAttributedString(string: currentText, attributes: attrs)
            if selectedRange.location <= currentText.count {
                textView.selectedRange = selectedRange
            }
        }
    }

    func textViewDidBeginEditing(_ textView: UITextView) {
        onBeginEditing?(item.id)
    }

    func textViewDidChange(_ textView: UITextView) {
        item.text = textView.text
        placeholderLabel.isHidden = !item.text.isEmpty
        onUpdate?(item)
    }

    func textViewDidEndEditing(_ textView: UITextView) {
        let isEmpty = textView.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        onEndEditing?(item.id, isEmpty)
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
        next.size.width = max(120, next.size.width + delta.x)
        next.size.height = max(48, next.size.height + delta.y)
        frame = next
        if gesture.state == .ended || gesture.state == .cancelled {
            item.frame = frame
            onUpdate?(item)
        }
    }
}

// EOF: PencilCanvasContainer.swift (TeachCanvas v1.2.1)
