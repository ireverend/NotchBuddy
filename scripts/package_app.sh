#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="NotchBuddy"
BUILD_DIR="$PROJECT_DIR/.build/release"
DIST_DIR="$PROJECT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
INSTALL_PATH="/Applications/$APP_NAME.app"

echo "==> Building $APP_NAME (release, arm64)..."
cd "$PROJECT_DIR"
swift build -c release -Xswiftc -warnings-as-errors
BUILD_DIR="$(swift build -c release --show-bin-path)"

echo "==> Packaging $APP_BUNDLE..."
rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"

cp "$BUILD_DIR/$APP_NAME" "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
chmod +x "$APP_BUNDLE/Contents/MacOS/$APP_NAME"
cp "$PROJECT_DIR/Resources/Info.plist" "$APP_BUNDLE/Contents/Info.plist"

# Generate a crisp native AppIcon.icns using Swift + CoreGraphics + iconutil
ICONSET_DIR="$DIST_DIR/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" << 'SWIFT_ICON'
import AppKit
import CoreGraphics

let outDir = CommandLine.arguments[1]

func renderIcon(size: Int) -> NSImage {
    let s = CGFloat(size)
    let img = NSImage(size: NSSize(width: s, height: s))
    img.lockFocus()
    defer { img.unlockFocus() }

    guard let ctx = NSGraphicsContext.current?.cgContext else { return img }
    let rect = CGRect(x: 0, y: 0, width: s, height: s)
    let inset = s * 0.06
    let cardRect = rect.insetBy(dx: inset, dy: inset)
    let radius = s * 0.22

    // Dark matte squircle background
    let bgPath = CGPath(roundedRect: cardRect, cornerWidth: radius, cornerHeight: radius, transform: nil)
    ctx.addPath(bgPath)
    ctx.clip()

    let colors = [
        CGColor(red: 0.11, green: 0.12, blue: 0.16, alpha: 1.0),
        CGColor(red: 0.03, green: 0.03, blue: 0.04, alpha: 1.0)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
        ctx.drawLinearGradient(grad, start: CGPoint(x: 0, y: s), end: CGPoint(x: 0, y: 0), options: [])
    }

    // Subtle notch cutout at top center
    let notchW = s * 0.46
    let notchH = s * 0.14
    let notchRect = CGRect(x: (s - notchW) / 2, y: cardRect.maxY - notchH, width: notchW, height: notchH + s * 0.04)
    let notchPath = CGPath(roundedRect: notchRect, cornerWidth: s * 0.06, cornerHeight: s * 0.06, transform: nil)
    ctx.setFillColor(CGColor(red: 0.0, green: 0.0, blue: 0.0, alpha: 1.0))
    ctx.addPath(notchPath)
    ctx.fillPath()

    // Cute warm ginger cat silhouette peeking below the notch
    let headW = s * 0.40
    let headH = s * 0.30
    let headRect = CGRect(x: (s - headW) / 2, y: s * 0.30, width: headW, height: headH)

    // Ears
    let furColor = CGColor(red: 1.0, green: 0.67, blue: 0.32, alpha: 1.0)
    ctx.setFillColor(furColor)
    let leftEar = CGMutablePath()
    leftEar.move(to: CGPoint(x: headRect.minX + headW * 0.06, y: headRect.maxY - headH * 0.25))
    leftEar.addLine(to: CGPoint(x: headRect.minX + headW * 0.18, y: headRect.maxY + headH * 0.34))
    leftEar.addLine(to: CGPoint(x: headRect.minX + headW * 0.38, y: headRect.maxY - headH * 0.06))
    leftEar.closeSubpath()
    ctx.addPath(leftEar)
    ctx.fillPath()

    let rightEar = CGMutablePath()
    rightEar.move(to: CGPoint(x: headRect.maxX - headW * 0.06, y: headRect.maxY - headH * 0.25))
    rightEar.addLine(to: CGPoint(x: headRect.maxX - headW * 0.18, y: headRect.maxY + headH * 0.34))
    rightEar.addLine(to: CGPoint(x: headRect.maxX - headW * 0.38, y: headRect.maxY - headH * 0.06))
    rightEar.closeSubpath()
    ctx.addPath(rightEar)
    ctx.fillPath()

    // Head
    let headPath = CGPath(roundedRect: headRect, cornerWidth: headH * 0.45, cornerHeight: headH * 0.45, transform: nil)
    ctx.addPath(headPath)
    ctx.fillPath()

    // Eyes
    ctx.setFillColor(CGColor(red: 0.10, green: 0.10, blue: 0.14, alpha: 1.0))
    let eyeR = s * 0.032
    ctx.fillEllipse(in: CGRect(x: headRect.midX - headW * 0.22 - eyeR, y: headRect.midY - eyeR * 0.4, width: eyeR * 2, height: eyeR * 2))
    ctx.fillEllipse(in: CGRect(x: headRect.midX + headW * 0.22 - eyeR, y: headRect.midY - eyeR * 0.4, width: eyeR * 2, height: eyeR * 2))

    // Pink nose
    ctx.setFillColor(CGColor(red: 0.98, green: 0.48, blue: 0.58, alpha: 1.0))
    let noseW = s * 0.055
    let noseH = s * 0.036
    let nose = CGMutablePath()
    nose.move(to: CGPoint(x: headRect.midX - noseW / 2, y: headRect.midY - s * 0.03))
    nose.addLine(to: CGPoint(x: headRect.midX + noseW / 2, y: headRect.midY - s * 0.03))
    nose.addLine(to: CGPoint(x: headRect.midX, y: headRect.midY - s * 0.03 - noseH))
    nose.closeSubpath()
    ctx.addPath(nose)
    ctx.fillPath()

    return img
}

let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"),
    (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"),
    (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"),
    (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"),
    (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"),
    (1024, "icon_512x512@2x.png")
]

for (px, filename) in sizes {
    let image = renderIcon(size: px)
    if let tiff = image.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff),
       let png = rep.representation(using: .png, properties: [:]) {
        let url = URL(fileURLWithPath: outDir).appendingPathComponent(filename)
        try png.write(to: url)
    }
}
SWIFT_ICON

iconutil -c icns "$ICONSET_DIR" -o "$APP_BUNDLE/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET_DIR"

echo "==> Ad-hoc code signing $APP_BUNDLE..."
codesign --force --deep --sign - "$APP_BUNDLE"

echo "==> Installing to $INSTALL_PATH..."
rm -rf "$INSTALL_PATH"
cp -R "$APP_BUNDLE" "$INSTALL_PATH"

echo "==> Done! Installed at $INSTALL_PATH"
