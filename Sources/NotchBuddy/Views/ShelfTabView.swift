import SwiftUI

struct ShelfTabView: View {
    @ObservedObject var shelfManager: ShelfManager
    @Binding var isDragTargeted: Bool
    let onOutboundDragChange: (Bool) -> Void

    var body: some View {
        VStack(spacing: 5) {
            if shelfManager.items.isEmpty {
                VStack(spacing: 7) {
                    Image(systemName: isDragTargeted ? "tray.and.arrow.down.fill" : "square.and.arrow.down.on.square")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(isDragTargeted ? Color.cyan : Color.white.opacity(0.45))
                        .scaleEffect(isDragTargeted ? 1.12 : 1.0)
                        .animation(.spring(response: 0.25, dampingFraction: 0.65), value: isDragTargeted)

                    Text(isDragTargeted ? "Drop to park files in NotchBuddy" : "Drag files onto the notch to park them here")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isDragTargeted ? Color.white : Color.white.opacity(0.55))

                    HStack(spacing: 8) {
                        Text("Multi-select, To PDF, Zip, or")
                            .font(.system(size: 9.5))
                            .foregroundStyle(Color.white.opacity(0.38))

                        AirDropDropZoneButton(
                            hasFiles: false,
                            onClick: { shelfManager.sendViaAirDrop() },
                            onFilesDropped: { urls in shelfManager.sendViaAirDrop(urls) }
                        )
                        .frame(width: 66, height: 20)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                // Row 1: Selection Controls (Drag Selected, Select All, Unselect All, Clear All)
                HStack(spacing: 5) {
                    if !shelfManager.selectedItems.isEmpty {
                        BatchDragHandleView(
                            selectedItems: shelfManager.selectedItems,
                            onDragStateChange: onOutboundDragChange
                        )
                        .frame(width: 78, height: 20)
                    } else {
                        Text("\(shelfManager.items.count) \(shelfManager.items.count == 1 ? "file" : "files")")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(Color.white.opacity(0.5))
                            .padding(.leading, 2)
                    }

                    Spacer(minLength: 2)

                    Button {
                        shelfManager.selectAll()
                    } label: {
                        Text("Select All")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(shelfManager.allSelected ? 0.35 : 0.85))
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                    .disabled(shelfManager.allSelected)

                    Button {
                        shelfManager.clearSelection()
                    } label: {
                        Text("Unselect All")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(shelfManager.selectedIDs.isEmpty ? 0.35 : 0.85))
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                    .disabled(shelfManager.selectedIDs.isEmpty)

                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            shelfManager.clearAll()
                        }
                    } label: {
                        Text("Clear All")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color.white.opacity(0.72))
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                }

                // Row 2: Quick Actions (To PDF, Zip Selected, AirDrop + Status Toast)
                HStack(spacing: 5) {
                    Button {
                        shelfManager.convertToPDF()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "doc.richtext")
                                .font(.system(size: 8.5, weight: .bold))
                            Text("To PDF")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(Color.white.opacity(shelfManager.isBusy ? 0.35 : 0.92))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.orange.opacity(0.24)))
                    }
                    .buttonStyle(.plain)
                    .disabled(shelfManager.isBusy)
                    .help("Convert selected (or all) files to PDF via ~/.local/bin/topdf")

                    Button {
                        shelfManager.zipSelectedFiles()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "archivebox.fill")
                                .font(.system(size: 8.5, weight: .bold))
                            Text(shelfManager.selectedItems.isEmpty ? "Zip All" : "Zip Selected")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(Color.white.opacity(shelfManager.isBusy ? 0.35 : 0.92))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.purple.opacity(0.28)))
                    }
                    .buttonStyle(.plain)
                    .disabled(shelfManager.isBusy)
                    .help("Zip selected (or all) files onto the Shelf")

                    AirDropDropZoneButton(
                        hasFiles: true,
                        onClick: { shelfManager.sendViaAirDrop() },
                        onFilesDropped: { urls in shelfManager.sendViaAirDrop(urls) }
                    )
                    .frame(width: 64, height: 20)

                    Spacer(minLength: 2)

                    if let status = shelfManager.statusMessage {
                        HStack(spacing: 4) {
                            if shelfManager.isBusy {
                                ProgressView().controlSize(.mini)
                            }
                            Text(status)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(Color.cyan)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        .transition(.opacity)
                    }
                }

                // Clean vertical 1-item-per-row scrollable list (zero overlap, middle-truncated filenames)
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 4.5) {
                        ForEach(shelfManager.items) { item in
                            ShelfFileRowView(
                                item: item,
                                isSelected: shelfManager.selectedIDs.contains(item.id),
                                dragItemsProvider: { shelfManager.itemsForDrag(startingFrom: item) },
                                onToggleSelect: { shelfManager.toggleSelection(item) },
                                onDragStateChange: onOutboundDragChange,
                                onRemove: {
                                    withAnimation(.easeInOut(duration: 0.16)) {
                                        shelfManager.remove(item)
                                    }
                                }
                            )
                        }
                    }
                    .padding(.vertical, 1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(isDragTargeted ? Color.cyan.opacity(0.14) : Color.white.opacity(0.045))
                .overlay(
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(
                            isDragTargeted ? Color.cyan.opacity(0.85) : Color.white.opacity(0.08),
                            style: StrokeStyle(lineWidth: isDragTargeted ? 1.5 : 0.75, dash: isDragTargeted ? [5, 3] : [])
                        )
                )
        )
    }
}

private struct ShelfFileRowView: View {
    let item: ShelfFileItem
    let isSelected: Bool
    let dragItemsProvider: () -> [ShelfFileItem]
    let onToggleSelect: () -> Void
    let onDragStateChange: (Bool) -> Void
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 7) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 12, weight: isSelected ? .bold : .regular))
                    .foregroundStyle(isSelected ? Color.cyan : Color.white.opacity(0.32))
                    .frame(width: 14, height: 14)

                Image(nsImage: item.icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 18, height: 18)

                Text(item.name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.white.opacity(0.94))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity, alignment: .leading)

                Text(item.sizeDescription)
                    .font(.system(size: 9.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(Color.white.opacity(0.5))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .padding(.leading, 8)
            .padding(.trailing, 6)
            .frame(maxWidth: .infinity, minHeight: 30, maxHeight: 30)
            .overlay(
                ShelfRowDragGestureOverlay(
                    item: item,
                    dragItemsProvider: dragItemsProvider,
                    onToggleSelect: onToggleSelect,
                    onDragStateChange: onDragStateChange
                )
            )

            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.white.opacity(0.55))
                    .frame(width: 24, height: 30)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Remove from Shelf")
        }
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isSelected ? Color.cyan.opacity(0.18) : Color.white.opacity(0.065))
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(
                            isSelected ? Color.cyan.opacity(0.8) : Color.white.opacity(0.09),
                            lineWidth: isSelected ? 1.0 : 0.75
                        )
                )
        )
        .clipped()
    }
}
