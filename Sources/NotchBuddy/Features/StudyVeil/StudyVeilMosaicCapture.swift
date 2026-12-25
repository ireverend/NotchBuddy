import AppKit
import CoreGraphics
import CoreImage
import Foundation
import ScreenCaptureKit

/// Captures the screen region directly behind the Study Veil window using ScreenCaptureKit
/// (excluding the Study Veil panel itself) and applies GPU-accelerated CoreImage `CIPixellate`.
actor StudyVeilMosaicCapturer {
    private let ciContext = CIContext(options: [
        .useSoftwareRenderer: false,
        .cacheIntermediates: false
    ])

    private var cachedContent: SCShareableContent?
    private var cachedContentDate: Date = .distantPast
    private var lastRawImage: CGImage?

    /// Returns `true` when macOS Screen Recording permission is already granted (without prompting).
    nonisolated static func hasScreenRecordingPermission() -> Bool {
        CGPreflightScreenCaptureAccess()
    }

    func invalidateCache() {
        cachedContent = nil
        cachedContentDate = .distantPast
        lastRawImage = nil
    }

    /// Re-runs `CIPixellate` immediately on the most recent raw frame so dragging the pixel-size slider feels instant.
    func repixellateLastFrame(blockSize: CGFloat) -> CGImage? {
        guard let raw = lastRawImage else { return nil }
        return applyPixellate(to: raw, blockSize: blockSize)
    }

    /// Captures the exact screen region behind `panelFrame` (in Cocoa screen coordinates) on `displayID`,
    /// excluding `excludedWindowID`, and returns the pixelated mosaic `CGImage`.
    func captureAndPixellate(
        panelFrame: CGRect,
        screenFrame: CGRect,
        displayID: CGDirectDisplayID,
        excludedWindowID: CGWindowID,
        blockSize: CGFloat
    ) async -> CGImage? {
        guard Self.hasScreenRecordingPermission() else {
            lastRawImage = nil
            return nil
        }

        // Convert Cocoa screen rect (bottom-left origin) to display-local top-left coordinates in points.
        let relX = panelFrame.minX - screenFrame.minX
        let relY = screenFrame.maxY - panelFrame.maxY
        let displayBounds = CGRect(x: 0, y: 0, width: screenFrame.width, height: screenFrame.height)
        let sourceRect = CGRect(x: relX, y: relY, width: panelFrame.width, height: panelFrame.height)
            .intersection(displayBounds)

        guard !sourceRect.isNull, sourceRect.width >= 4, sourceRect.height >= 4 else {
            return nil
        }

        do {
            let content = try await shareableContent(containing: excludedWindowID, displayID: displayID)
            guard let display = content.displays.first(where: { $0.displayID == displayID }) ?? content.displays.first else {
                return nil
            }

            let myPID = ProcessInfo.processInfo.processIdentifier
            let exactWindowMatches = content.windows.filter { $0.windowID == excludedWindowID }
            let excludedWindows: [SCWindow]
            if !exactWindowMatches.isEmpty {
                excludedWindows = exactWindowMatches
            } else {
                // Safety fallback while WindowServer finishes registering a newly shown panel
                excludedWindows = content.windows.filter { $0.owningApplication?.processID == myPID }
            }

            let filter = SCContentFilter(display: display, excludingWindows: excludedWindows)

            let config = SCStreamConfiguration()
            config.sourceRect = sourceRect
            config.width = max(2, Int(round(sourceRect.width)))
            config.height = max(2, Int(round(sourceRect.height)))
            config.scalesToFit = true
            config.showsCursor = false

            let rawImage = try await SCScreenshotManager.captureImage(
                contentFilter: filter,
                configuration: config
            )
            lastRawImage = rawImage
            return applyPixellate(to: rawImage, blockSize: blockSize)
        } catch {
            // Permission revoked or capture unavailable — clear cache and let the UI use graceful fallback
            cachedContent = nil
            lastRawImage = nil
            return nil
        }
    }

    private func shareableContent(
        containing windowID: CGWindowID,
        displayID: CGDirectDisplayID
    ) async throws -> SCShareableContent {
        let now = Date()
        if let existing = cachedContent,
           now.timeIntervalSince(cachedContentDate) < 1.5,
           existing.displays.contains(where: { $0.displayID == displayID }),
           existing.windows.contains(where: { $0.windowID == windowID }) {
            return existing
        }

        let fresh = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        if fresh.windows.contains(where: { $0.windowID == windowID }) {
            cachedContent = fresh
            cachedContentDate = now
        } else {
            cachedContent = nil
        }
        return fresh
    }

    private func applyPixellate(to image: CGImage, blockSize: CGFloat) -> CGImage? {
        let clampedScale = max(6.0, min(40.0, blockSize))
        let ciInput = CIImage(cgImage: image)
        let extent = ciInput.extent

        guard let filter = CIFilter(name: "CIPixellate") else { return nil }
        // Clamp edges before filtering so boundary mosaic blocks stay solid with zero dark halo
        filter.setValue(ciInput.clampedToExtent(), forKey: kCIInputImageKey)
        filter.setValue(CIVector(x: extent.midX, y: extent.midY), forKey: kCIInputCenterKey)
        filter.setValue(clampedScale, forKey: kCIInputScaleKey)

        guard let output = filter.outputImage?.cropped(to: extent) else { return nil }
        return ciContext.createCGImage(output, from: extent)
    }
}
