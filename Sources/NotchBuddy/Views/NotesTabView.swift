import AppKit
import SwiftUI

struct NotesTabView: View {
    @ObservedObject var notesManager: NotesManager
    let isFocused: Bool
    let onFocusChange: (Bool) -> Void

    private var hasDraft: Bool {
        !notesManager.draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 6) {
            // Instant always-ready scratchpad box
            ZStack(alignment: .topLeading) {
                ScratchpadTextView(
                    text: $notesManager.draftText,
                    onFocusChange: onFocusChange
                )
                .frame(height: notesManager.savedNotes.isEmpty ? 94 : 62)

                if notesManager.draftText.isEmpty {
                    Text("Type an urgent note… (auto-saved, Esc to unfocus)")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.white.opacity(0.35))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .allowsHitTesting(false)
                }
            }
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Color.white.opacity(isFocused ? 0.10 : 0.06))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(
                                isFocused ? Color.cyan.opacity(0.75) : Color.white.opacity(0.10),
                                lineWidth: isFocused ? 1.0 : 0.75
                            )
                    )
            )
            .clipped()

            // Quick Actions Row
            HStack(spacing: 5) {
                if isFocused {
                    HStack(spacing: 3) {
                        Circle().fill(Color.cyan).frame(width: 5, height: 5)
                        Text("Locked open")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(Color.cyan.opacity(0.9))
                    }
                } else {
                    Text("Auto-saved")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Color.white.opacity(0.38))
                }

                Spacer()

                Button {
                    notesManager.copyDraft()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: notesManager.copiedBadgeKey == "draft" ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 8.5, weight: .bold))
                        Text(notesManager.copiedBadgeKey == "draft" ? "Copied" : "Copy")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .foregroundStyle(notesManager.copiedBadgeKey == "draft" ? .black : Color.white.opacity(hasDraft ? 0.85 : 0.35))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(notesManager.copiedBadgeKey == "draft" ? Color.green : Color.white.opacity(0.09))
                    )
                }
                .buttonStyle(.plain)
                .disabled(!hasDraft)

                Button {
                    notesManager.clearDraft()
                } label: {
                    Text("Clear")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(Color.white.opacity(hasDraft ? 0.78 : 0.32))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.09)))
                }
                .buttonStyle(.plain)
                .disabled(!hasDraft)

                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        notesManager.saveDraftAsNote()
                    }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 8.5, weight: .bold))
                        Text("Save Note")
                            .font(.system(size: 9.5, weight: .bold))
                    }
                    .foregroundStyle(hasDraft ? .black : Color.white.opacity(0.35))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(hasDraft ? Color.white : Color.white.opacity(0.08))
                    )
                }
                .buttonStyle(.plain)
                .disabled(!hasDraft)
            }

            // Saved Pinned Notes List
            if !notesManager.savedNotes.isEmpty {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 4) {
                        ForEach(notesManager.savedNotes) { note in
                            SavedNoteRowView(
                                note: note,
                                isCopied: notesManager.copiedBadgeKey == note.id.uuidString,
                                onCopy: { notesManager.copyNote(note) },
                                onDelete: {
                                    withAnimation(.easeInOut(duration: 0.15)) {
                                        notesManager.deleteNote(note)
                                    }
                                }
                            )
                        }
                    }
                }
                .frame(maxHeight: .infinity)
                .clipped()
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color.white.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.75)
                )
        )
    }
}

private struct SavedNoteRowView: View {
    let note: SavedNote
    let isCopied: Bool
    let onCopy: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: isCopied ? "checkmark.circle.fill" : "pin.fill")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(isCopied ? Color.green : Color.orange.opacity(0.8))
                .frame(width: 12)

            Text(note.singleLinePreview)
                .font(.system(size: 10.5))
                .foregroundStyle(Color.white.opacity(0.9))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            if isCopied {
                Text("Copied")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(Color.green))
            }

            Button(action: onDelete) {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(Color.white.opacity(0.08)))
            }
            .buttonStyle(.plain)
            .help("Delete Note")
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4.5)
        .background(
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(isCopied ? Color.green.opacity(0.14) : Color.white.opacity(0.06))
        )
        .contentShape(Rectangle())
        .onTapGesture {
            onCopy()
        }
    }
}

/// Native AppKit NSTextView inside NSScrollView that reliably claims key-window focus inside NSPanel,
/// auto-saves on every keystroke, and unfocuses cleanly on Esc.
struct ScratchpadTextView: NSViewRepresentable {
    @Binding var text: String
    let onFocusChange: (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, onFocusChange: onFocusChange)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = FocusableScratchpadNSTextView()
        textView.delegate = context.coordinator
        textView.onFocusChanged = { focused in
            onFocusChange(focused)
        }
        textView.string = text
        textView.font = .systemFont(ofSize: 11.5, weight: .regular)
        textView.textColor = .white
        textView.insertionPointColor = .systemCyan
        textView.drawsBackground = false
        textView.isRichText = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = true
        textView.allowsUndo = true
        textView.textContainerInset = NSSize(width: 4, height: 5)
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)

        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.text = $text
        context.coordinator.onFocusChange = onFocusChange
        guard let textView = scrollView.documentView as? FocusableScratchpadNSTextView else { return }
        if textView.string != text {
            textView.string = text
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        var onFocusChange: (Bool) -> Void

        init(text: Binding<String>, onFocusChange: @escaping (Bool) -> Void) {
            self.text = text
            self.onFocusChange = onFocusChange
        }

        func textDidChange(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            let updated = tv.string
            if text.wrappedValue != updated {
                text.wrappedValue = updated
            }
        }

        func textDidBeginEditing(_ notification: Notification) {
            onFocusChange(true)
        }

        func textDidEndEditing(_ notification: Notification) {
            onFocusChange(false)
        }
    }
}

final class FocusableScratchpadNSTextView: NSTextView {
    var onFocusChanged: ((Bool) -> Void)?

    override func mouseDown(with event: NSEvent) {
        NSApp.activate(ignoringOtherApps: true)
        if let panel = window {
            panel.makeKeyAndOrderFront(nil)
            panel.makeFirstResponder(self)
        }
        onFocusChanged?(true)
        super.mouseDown(with: event)
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted {
            onFocusChanged?(true)
        }
        return accepted
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned {
            onFocusChanged?(false)
        }
        return resigned
    }

    override func cancelOperation(_ sender: Any?) {
        // Pressing Esc unfocuses the text field and restores normal hover collapse
        window?.makeFirstResponder(nil)
        onFocusChanged?(false)
    }
}
