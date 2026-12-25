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
    @Published private(set) var isBusy: Bool = false
    @Published private(set) var statusMessage: String?

    private let workerQueue = DispatchQueue(label: "com.ireverend.notchbuddy.shelf", qos: .userInitiated)
    private var statusResetWorkItem: DispatchWorkItem?

    deinit {
        statusResetWorkItem?.cancel()
    }

    var selectedItems: [ShelfFileItem] {
        items.filter { selectedIDs.contains($0.id) }
    }

    /// Selected items if any are selected, otherwise all parked items.
    var actionTargetItems: [ShelfFileItem] {
        selectedItems.isEmpty ? items : selectedItems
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

    // MARK: - To PDF (~/.local/bin/topdf)

    func convertToPDF() {
        let targets = actionTargetItems
        guard !targets.isEmpty else {
            showStatus("No files to convert")
            return
        }

        let topdfURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/bin/topdf")

        guard FileManager.default.isExecutableFile(atPath: topdfURL.path) else {
            showStatus("~/.local/bin/topdf not found")
            return
        }

        guard !isBusy else { return }
        isBusy = true
        showStatus("Converting to PDF…", duration: 10.0)

        let inputPaths = targets.map { $0.url.path }

        workerQueue.async { [weak self] in
            let process = Process()
            process.executableURL = topdfURL
            process.arguments = inputPaths

            let outPipe = Pipe()
            let errPipe = Pipe()
            process.standardOutput = outPipe
            process.standardError = errPipe

            do {
                try process.run()
                process.waitUntilExit()
            } catch {
                Task { @MainActor [weak self] in
                    self?.isBusy = false
                    self?.showStatus("Failed to run topdf")
                }
                return
            }

            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let stdoutStr = String(data: outData, encoding: .utf8) ?? ""
            let generatedURLs: [URL] = stdoutStr
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && FileManager.default.fileExists(atPath: $0) }
                .map { URL(fileURLWithPath: $0) }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isBusy = false
                if !generatedURLs.isEmpty {
                    self.addFiles(generatedURLs)
                    self.showStatus("Added \(generatedURLs.count) PDF\(generatedURLs.count == 1 ? "" : "s")")
                } else {
                    self.showStatus("No PDFs generated")
                }
            }
        }
    }

    // MARK: - One-Click Zip Selected (/usr/bin/ditto)

    func zipSelectedFiles() {
        let targets = actionTargetItems
        guard !targets.isEmpty else {
            showStatus("No files to zip")
            return
        }
        guard !isBusy else { return }
        isBusy = true
        showStatus("Zipping \(targets.count) file\(targets.count == 1 ? "" : "s")…", duration: 10.0)

        let sourceURLs = targets.map(\.url)

        workerQueue.async { [weak self] in
            let fm = FileManager.default
            let zipsDir = fm.temporaryDirectory.appendingPathComponent("NotchBuddy-Zips", isDirectory: true)
            try? fm.createDirectory(at: zipsDir, withIntermediateDirectories: true)

            let formatter = DateFormatter()
            formatter.dateFormat = "HHmmss"
            let stamp = formatter.string(from: Date())

            let zipName: String
            if sourceURLs.count == 1 {
                let stem = sourceURLs[0].deletingPathExtension().lastPathComponent
                zipName = "\(stem)-\(stamp).zip"
            } else {
                zipName = "NotchBuddy-\(sourceURLs.count)files-\(stamp).zip"
            }
            let zipURL = zipsDir.appendingPathComponent(zipName)
            try? fm.removeItem(at: zipURL)

            var stagingDir: URL?
            let dittoSourcePath: String

            if sourceURLs.count == 1 {
                dittoSourcePath = sourceURLs[0].path
            } else {
                let stage = zipsDir.appendingPathComponent("stage-\(UUID().uuidString)", isDirectory: true)
                let bundleFolder = stage.appendingPathComponent("Archive", isDirectory: true)
                try? fm.createDirectory(at: bundleFolder, withIntermediateDirectories: true)
                stagingDir = stage

                for url in sourceURLs {
                    var dest = bundleFolder.appendingPathComponent(url.lastPathComponent)
                    var suffix = 2
                    while fm.fileExists(atPath: dest.path) {
                        let stem = url.deletingPathExtension().lastPathComponent
                        let ext = url.pathExtension
                        let name = ext.isEmpty ? "\(stem)-\(suffix)" : "\(stem)-\(suffix).\(ext)"
                        dest = bundleFolder.appendingPathComponent(name)
                        suffix += 1
                    }
                    // Try fast hard-link first, fall back to copy (e.g. directories / cross-volume)
                    do {
                        try fm.linkItem(at: url, to: dest)
                    } catch {
                        try? fm.copyItem(at: url, to: dest)
                    }
                }
                dittoSourcePath = bundleFolder.path
            }

            defer {
                if let stagingDir {
                    try? fm.removeItem(at: stagingDir)
                }
            }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            process.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", dittoSourcePath, zipURL.path]

            var success = false
            do {
                try process.run()
                process.waitUntilExit()
                success = (process.terminationStatus == 0 && fm.fileExists(atPath: zipURL.path))
            } catch {
                success = false
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isBusy = false
                if success {
                    self.addFiles([zipURL])
                    self.showStatus("Created \(zipURL.lastPathComponent)")
                } else {
                    self.showStatus("Zip failed")
                }
            }
        }
    }

    // MARK: - AirDrop

    func sendViaAirDrop(_ urls: [URL]? = nil) {
        let targetURLs = (urls ?? actionTargetItems.map(\.url)).filter(\.isFileURL)
        guard !targetURLs.isEmpty else {
            showStatus("Drop or select files for AirDrop")
            return
        }

        guard let service = NSSharingService(named: .sendViaAirDrop) else {
            showStatus("AirDrop unavailable")
            return
        }

        if service.canPerform(withItems: targetURLs) {
            service.perform(withItems: targetURLs)
            showStatus("Opening AirDrop…")
        } else {
            showStatus("AirDrop cannot share selected items")
        }
    }

    func showStatus(_ message: String, duration: TimeInterval = 2.6) {
        statusResetWorkItem?.cancel()
        statusMessage = message
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                if self?.statusMessage == message {
                    self?.statusMessage = nil
                }
            }
        }
        statusResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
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
        label.stringValue = "Drag (\(items.count))"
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

/// Compact native NSDraggingDestination AirDrop button & drop zone:
/// click to AirDrop selected/parked files, or drop files directly onto it to send immediately via AirDrop.
struct AirDropDropZoneButton: NSViewRepresentable {
    let hasFiles: Bool
    let onClick: () -> Void
    let onFilesDropped: ([URL]) -> Void

    func makeNSView(context: Context) -> AirDropDropZoneNSView {
        let view = AirDropDropZoneNSView()
        view.configure(hasFiles: hasFiles, onClick: onClick, onFilesDropped: onFilesDropped)
        return view
    }

    func updateNSView(_ nsView: AirDropDropZoneNSView, context: Context) {
        nsView.configure(hasFiles: hasFiles, onClick: onClick, onFilesDropped: onFilesDropped)
    }
}

final class AirDropDropZoneNSView: NSView {
    private var hasFiles: Bool = false
    private var isDropTargeted: Bool = false
    private var onClick: (() -> Void)?
    private var onFilesDropped: (([URL]) -> Void)?

    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "AirDrop")

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.cornerRadius = 9
        layer?.borderWidth = 0.75

        registerForDraggedTypes([.fileURL])

        iconView.translatesAutoresizingMaskIntoConstraints = false
        if let sym = NSImage(systemSymbolName: "dot.radiowaves.left.and.right", accessibilityDescription: "AirDrop") {
            let cfg = NSImage.SymbolConfiguration(pointSize: 9.5, weight: .bold)
            iconView.image = sym.withSymbolConfiguration(cfg)
        }

        label.translatesAutoresizingMaskIntoConstraints = false
        label.font = .systemFont(ofSize: 9.5, weight: .semibold)

        addSubview(iconView)
        addSubview(label)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 6),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
            iconView.widthAnchor.constraint(equalToConstant: 12),
            iconView.heightAnchor.constraint(equalToConstant: 12),

            label.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 3),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -6),
            label.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])

        toolTip = "Click to AirDrop selected files, or drag files directly here"
        updateAppearance()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(hasFiles: Bool, onClick: @escaping () -> Void, onFilesDropped: @escaping ([URL]) -> Void) {
        self.hasFiles = hasFiles
        self.onClick = onClick
        self.onFilesDropped = onFilesDropped
        updateAppearance()
    }

    private func updateAppearance() {
        if isDropTargeted {
            layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(0.85).cgColor
            layer?.borderColor = NSColor.white.withAlphaComponent(0.9).cgColor
            iconView.contentTintColor = .white
            label.textColor = .white
        } else if hasFiles {
            layer?.backgroundColor = NSColor.systemBlue.withAlphaComponent(0.24).cgColor
            layer?.borderColor = NSColor.systemBlue.withAlphaComponent(0.55).cgColor
            iconView.contentTintColor = NSColor.systemBlue
            label.textColor = .white
        } else {
            layer?.backgroundColor = NSColor.white.withAlphaComponent(0.08).cgColor
            layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
            iconView.contentTintColor = NSColor.white.withAlphaComponent(0.55)
            label.textColor = NSColor.white.withAlphaComponent(0.60)
        }
    }

    override func mouseDown(with event: NSEvent) {
        onClick?()
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        guard !extractFileURLs(from: sender).isEmpty else { return [] }
        isDropTargeted = true
        updateAppearance()
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        isDropTargeted = false
        updateAppearance()
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        isDropTargeted = false
        updateAppearance()
        let urls = extractFileURLs(from: sender)
        guard !urls.isEmpty else { return false }
        onFilesDropped?(urls)
        return true
    }

    private func extractFileURLs(from info: NSDraggingInfo) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        let objects = info.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: options)
        return (objects as? [URL]) ?? []
    }
}
