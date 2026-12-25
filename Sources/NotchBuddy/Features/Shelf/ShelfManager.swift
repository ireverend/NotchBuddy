import AppKit
import Foundation
import SwiftUI

struct ShelfFileItem: Identifiable, Equatable {
    let id: UUID
    let url: URL
    let name: String
    let sizeDescription: String

    init(url: URL) {
        self.id = UUID()
        self.url = url.standardizedFileURL
        self.name = url.lastPathComponent
        self.sizeDescription = Self.formattedSize(for: url)
    }

    var icon: NSImage {
        let img = NSWorkspace.shared.icon(forFile: url.path)
        img.size = NSSize(width: 24, height: 24)
        return img
    }

    private static func formattedSize(for url: URL) -> String {
        guard let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey]) else {
            return "File"
        }
        if values.isDirectory == true {
            return "Folder"
        }
        guard let bytes = values.fileSize else { return "File" }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

@MainActor
final class ShelfManager: ObservableObject {
    @Published private(set) var items: [ShelfFileItem] = []
    @Published private(set) var selectedIDs: Set<UUID> = []

    var selectedItems: [ShelfFileItem] {
        items.filter { selectedIDs.contains($0.id) }
    }

    var allSelected: Bool {
        !items.isEmpty && selectedIDs.count == items.count
    }

    func addFiles(_ urls: [URL]) {
        for url in urls where url.isFileURL {
            let normalized = url.standardizedFileURL
            if !items.contains(where: { $0.url == normalized }) {
                items.insert(ShelfFileItem(url: normalized), at: 0)
            }
        }
    }

    func toggleSelection(_ item: ShelfFileItem) {
        if selectedIDs.contains(item.id) {
            selectedIDs.remove(item.id)
        } else {
            selectedIDs.insert(item.id)
        }
    }

    func selectAll() {
        selectedIDs = Set(items.map(\.id))
    }

    func clearSelection() {
        selectedIDs.removeAll()
    }

    /// Returns all selected items when dragging a selected file in a multi-selection,
    /// otherwise returns just the single dragged item.
    func itemsForDrag(startingFrom item: ShelfFileItem) -> [ShelfFileItem] {
        if selectedIDs.contains(item.id) && selectedIDs.count > 1 {
            return selectedItems
        }
        return [item]
    }

    func remove(_ item: ShelfFileItem) {
        items.removeAll { $0.id == item.id }
        selectedIDs.remove(item.id)
    }

    func clearAll() {
        items.removeAll()
        selectedIDs.removeAll()
    }
}

/// Builds an array of native NSDraggingItems backed by NSURL for batch multi-file drag-out.
private func makeBatchDraggingItems(for files: [ShelfFileItem], anchor: NSPoint) -> [NSDraggingItem] {
    files.enumerated().map { index, fileItem in
        let draggingItem = NSDraggingItem(pasteboardWriter: fileItem.url as NSURL)
        let dragImage = fileItem.icon
        dragImage.size = NSSize(width: 32, height: 32)
        let fanOffset = CGFloat(min(index, 4)) * 4.0
        let frame = NSRect(
            x: anchor.x - 16 + fanOffset,
            y: anchor.y - 16 - fanOffset,
            width: 32,
            height: 32
        )
        draggingItem.setDraggingFrame(frame, contents: dragImage)
        return draggingItem
    }
}

/// Zero-layout-impact AppKit NSDraggingSource overlay placed over the draggable portion of a SwiftUI shelf row.
/// Handles click-to-toggle selection, double-click Reveal in Finder, and native multi-file batch drag-out
/// without ever affecting SwiftUI text truncation or row sizing.
struct ShelfRowDragGestureOverlay: NSViewRepresentable {
    let item: ShelfFileItem
    let dragItemsProvider: () -> [ShelfFileItem]
    let onToggleSelect: () -> Void
    let onDragStateChange: (Bool) -> Void

    func makeNSView(context: Context) -> ShelfRowDragNSView {
        let view = ShelfRowDragNSView()
        view.configure(
            item: item,
            dragItemsProvider: dragItemsProvider,
            onToggleSelect: onToggleSelect,
            onDragStateChange: onDragStateChange
        )
        return view
    }

    func updateNSView(_ nsView: ShelfRowDragNSView, context: Context) {
        nsView.configure(
            item: item,
            dragItemsProvider: dragItemsProvider,
            onToggleSelect: onToggleSelect,
            onDragStateChange: onDragStateChange
        )
    }
}

final class ShelfRowDragNSView: NSView, NSDraggingSource {
    private var item: ShelfFileItem?
    private var dragItemsProvider: (() -> [ShelfFileItem])?
    private var onToggleSelect: (() -> Void)?
    private var onDragStateChange: ((Bool) -> Void)?

    private var mouseDownPoint: NSPoint?
    private var didBeginDrag = false

    override var intrinsicContentSize: NSSize {
        NSSize(width: NSView.noIntrinsicMetric, height: NSView.noIntrinsicMetric)
    }

    func configure(
        item: ShelfFileItem,
        dragItemsProvider: @escaping () -> [ShelfFileItem],
        onToggleSelect: @escaping () -> Void,
        onDragStateChange: @escaping (Bool) -> Void
    ) {
        self.item = item
        self.dragItemsProvider = dragItemsProvider
        self.onToggleSelect = onToggleSelect
        self.onDragStateChange = onDragStateChange
        self.toolTip = "\(item.url.path)\nClick to select • Double-click to reveal • Drag to copy/move"
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
        didBeginDrag = false
        if event.clickCount == 2, let url = item?.url {
            mouseDownPoint = nil
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let item, let start = mouseDownPoint else { return }
        let current = convert(event.locationInWindow, from: nil)
        guard hypot(current.x - start.x, current.y - start.y) >= 4 else { return }

        mouseDownPoint = nil
        didBeginDrag = true

        let filesToDrag = dragItemsProvider?() ?? [item]
        guard !filesToDrag.isEmpty else { return }

        let draggingItems = makeBatchDraggingItems(for: filesToDrag, anchor: current)
        beginDraggingSession(with: draggingItems, event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        let wasClick = (mouseDownPoint != nil && !didBeginDrag)
        mouseDownPoint = nil
        didBeginDrag = false
        if wasClick {
            onToggleSelect?()
        }
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .link] : .copy
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        onDragStateChange?(true)
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDragStateChange?(false)
    }
}

/// Dedicated compact "Drag Selected (N)" native NSDraggingSource handle for batch-dragging all selected files at once.
struct BatchDragHandleView: NSViewRepresentable {
    let selectedItems: [ShelfFileItem]
    let onDragStateChange: (Bool) -> Void

    func makeNSView(context: Context) -> BatchDragHandleNSView {
        let view = BatchDragHandleNSView()
        view.configure(items: selectedItems, onDragStateChange: onDragStateChange)
        return view
    }

    func updateNSView(_ nsView: BatchDragHandleNSView, context: Context) {
        nsView.configure(items: selectedItems, onDragStateChange: onDragStateChange)
    }
}

final class BatchDragHandleNSView: NSView, NSDraggingSource {
    private var items: [ShelfFileItem] = []
    private var onDragStateChange: ((Bool) -> Void)?
    private var mouseDownPoint: NSPoint?

    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.backgroundColor = NSColor.systemCyan.cgColor

        iconView.translatesAutoresizingMaskIntoConstraints = false
        if let sym = NSImage(systemSymbolName: "square.stack.3d.up.fill", accessibilityDescription: nil) {
            let cfg = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .bold)
            iconView.image = sym.withSymbolConfiguration(cfg)
        }
        iconView.contentTintColor = .black

        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = .systemFont(ofSize: 9.5, weight: .bold)
        label.textColor = .black
        label.lineBreakMode = .byTruncatingTail
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        addSubview(iconView)
        addSubview(label)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 7),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 12),
            iconView.heightAnchor.constraint(equalToConstant: 12),

            label.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 4),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -7),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(items: [ShelfFileItem], onDragStateChange: @escaping (Bool) -> Void) {
        self.items = items
        self.onDragStateChange = onDragStateChange
        label.stringValue = "Drag Selected (\(items.count))"
        toolTip = "Drag all \(items.count) selected files together into Finder or another app"
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownPoint = convert(event.locationInWindow, from: nil)
    }

    override func mouseDragged(with event: NSEvent) {
        guard !items.isEmpty, let start = mouseDownPoint else { return }
        let current = convert(event.locationInWindow, from: nil)
        guard hypot(current.x - start.x, current.y - start.y) >= 3 else { return }
        mouseDownPoint = nil

        let draggingItems = makeBatchDraggingItems(for: items, anchor: current)
        beginDraggingSession(with: draggingItems, event: event, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        mouseDownPoint = nil
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .move, .link] : .copy
    }

    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        onDragStateChange?(true)
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        onDragStateChange?(false)
    }
}
