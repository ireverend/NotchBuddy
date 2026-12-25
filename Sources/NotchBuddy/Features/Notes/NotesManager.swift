import AppKit
import Foundation

struct SavedNote: Identifiable, Codable, Equatable {
    let id: UUID
    let text: String
    let createdAt: Date

    init(id: UUID = UUID(), text: String, createdAt: Date = Date()) {
        self.id = id
        self.text = text
        self.createdAt = createdAt
    }

    var singleLinePreview: String {
        text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

private struct NotesStorePayload: Codable {
    var draftText: String
    var savedNotes: [SavedNote]
}

@MainActor
final class NotesManager: ObservableObject {
    @Published var draftText: String = "" {
        didSet {
            if draftText != oldValue {
                persist()
            }
        }
    }

    @Published private(set) var savedNotes: [SavedNote] = []
    @Published private(set) var copiedBadgeKey: String?

    private let storeURL: URL
    private var copiedResetWorkItem: DispatchWorkItem?

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let dir = appSupport.appendingPathComponent("NotchBuddy", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.storeURL = dir.appendingPathComponent("notes.json")

        load()
    }

    deinit {
        copiedResetWorkItem?.cancel()
    }

    func copyDraft() {
        let trimmed = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        writeToPasteboard(draftText)
        flashCopiedBadge(key: "draft")
    }

    func clearDraft() {
        draftText = ""
    }

    func saveDraftAsNote() {
        let trimmed = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        savedNotes.insert(SavedNote(text: trimmed), at: 0)
        if savedNotes.count > 40 {
            savedNotes = Array(savedNotes.prefix(40))
        }
        draftText = ""
        persist()
    }

    func copyNote(_ note: SavedNote) {
        writeToPasteboard(note.text)
        flashCopiedBadge(key: note.id.uuidString)
    }

    func deleteNote(_ note: SavedNote) {
        savedNotes.removeAll { $0.id == note.id }
        persist()
    }

    private func writeToPasteboard(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    private func flashCopiedBadge(key: String) {
        copiedResetWorkItem?.cancel()
        copiedBadgeKey = key
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                if self?.copiedBadgeKey == key {
                    self?.copiedBadgeKey = nil
                }
            }
        }
        copiedResetWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: work)
    }

    private func load() {
        guard let data = try? Data(contentsOf: storeURL),
              let payload = try? JSONDecoder().decode(NotesStorePayload.self, from: data) else {
            return
        }
        self.draftText = payload.draftText
        self.savedNotes = payload.savedNotes
    }

    private func persist() {
        let payload = NotesStorePayload(draftText: draftText, savedNotes: savedNotes)
        if let data = try? JSONEncoder().encode(payload) {
            try? data.write(to: storeURL, options: .atomic)
        }
    }
}
