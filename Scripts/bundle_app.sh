#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
RAW_VERSION="${1:-1.0.0}"
SHORT_VERSION="${RAW_VERSION#v}"
DIST_DIR="$PROJECT_DIR/dist"
APP_BUNDLE="$DIST_DIR/ClearLens.app"
CONTENTS_DIR="$APP_BUNDLE/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"
ICONSET_DIR="$DIST_DIR/AppIcon.iconset"

echo "🔨 Building ClearLens (release)..."
cd "$PROJECT_DIR"
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN_PATH="$BIN_DIR/ClearLens"
CORE_BUNDLE_PATH="$BIN_DIR/ClearLens_ClearLensCore.bundle"
if [[ ! -f "$BIN_PATH" ]]; then
    echo "❌ Release binary not found at $BIN_PATH"
    exit 1
fi
if [[ ! -d "$CORE_BUNDLE_PATH" ]]; then
    echo "❌ ClearLensCore resource bundle not found at $CORE_BUNDLE_PATH"
    exit 1
fi

echo "📦 Assembling ClearLens.app bundle..."
rm -rf "$APP_BUNDLE" "$ICONSET_DIR"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR" "$ICONSET_DIR"

cp "$BIN_PATH" "$MACOS_DIR/ClearLens"
chmod +x "$MACOS_DIR/ClearLens"

# Copy SwiftPM resource bundle (required for Bundle.module inside .app)
cp -R "$CORE_BUNDLE_PATH" "$RESOURCES_DIR/"

# Copy .lproj folders directly into Contents/Resources so macOS System Settings
# (Language & Region → Applications) natively detects all 5 supported languages.
for lproj in "$PROJECT_DIR"/Sources/ClearLensCore/Resources/*.lproj; do
    cp -R "$lproj" "$RESOURCES_DIR/"
done

cat > "$CONTENTS_DIR/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleLocalizations</key>
    <array>
        <string>en</string>
        <string>zh-Hant</string>
        <string>ja</string>
        <string>zh-Hans</string>
        <string>ko</string>
    </array>
    <key>CFBundleDisplayName</key>
    <string>ClearLens</string>
    <key>CFBundleExecutable</key>
    <string>ClearLens</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.clearlens.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>ClearLens</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${SHORT_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${SHORT_VERSION}</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.utilities</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

plutil -lint "$CONTENTS_DIR/Info.plist"

echo "🎨 Generating macOS AppIcon.icns..."
swift - "$ICONSET_DIR" <<'SWIFT'
import AppKit
import CoreGraphics
import Foundation

let iconsetPath = CommandLine.arguments[1]
let sizes: [(name: String, px: Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

func renderIcon(px: Int) -> Data? {
    let size = CGFloat(px)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }

    NSGraphicsContext.saveGraphicsState()
    guard let nsCtx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let pad = size * 0.08
    let cardRect = CGRect(x: pad, y: pad, width: size - pad * 2, height: size - pad * 2)
    let corner = cardRect.width * 0.225
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    // Background gradient (deep ocean blue -> slate indigo)
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    let colorSpace = CGColorSpaceCreateDeviceRGB()
    let bgColors = [
        CGColor(red: 0.11, green: 0.45, blue: 0.94, alpha: 1.0),
        CGColor(red: 0.15, green: 0.22, blue: 0.56, alpha: 1.0)
    ] as CFArray
    if let grad = CGGradient(colorsSpace: colorSpace, colors: bgColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            grad,
            start: CGPoint(x: cardRect.minX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.maxX, y: cardRect.minY),
            options: []
        )
    }

    // Subtle top sheen
    let sheenColors = [
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.22),
        CGColor(red: 1, green: 1, blue: 1, alpha: 0.0)
    ] as CFArray
    if let sheen = CGGradient(colorsSpace: colorSpace, colors: sheenColors, locations: [0.0, 1.0]) {
        ctx.drawLinearGradient(
            sheen,
            start: CGPoint(x: cardRect.midX, y: cardRect.maxY),
            end: CGPoint(x: cardRect.midX, y: cardRect.midY),
            options: []
        )
    }

    // Stacked segmented storage bar motif (breaking down "Other")
    let barWidth = cardRect.width * 0.68
    let barHeight = cardRect.height * 0.13
    let barX = cardRect.midX - barWidth * 0.5
    let barY = cardRect.minY + cardRect.height * 0.24
    let barRect = CGRect(x: barX, y: barY, width: barWidth, height: barHeight)
    let barPath = CGPath(roundedRect: barRect, cornerWidth: barHeight * 0.45, cornerHeight: barHeight * 0.45, transform: nil)
    ctx.saveGState()
    ctx.addPath(barPath)
    ctx.clip()

    let segments: [(CGFloat, CGColor)] = [
        (0.32, CGColor(red: 0.24, green: 0.85, blue: 0.64, alpha: 1.0)),
        (0.28, CGColor(red: 0.40, green: 0.72, blue: 1.00, alpha: 1.0)),
        (0.22, CGColor(red: 0.74, green: 0.50, blue: 1.00, alpha: 1.0)),
        (0.18, CGColor(red: 1.00, green: 0.68, blue: 0.28, alpha: 1.0))
    ]
    var curX = barX
    for (ratio, color) in segments {
        let w = barWidth * ratio
        ctx.setFillColor(color)
        ctx.fill(CGRect(x: curX, y: barY, width: w, height: barHeight))
        curX += w
    }
    ctx.restoreGState()

    // Magnifying lens symbol centered slightly above bar
    let lensRadius = cardRect.width * 0.21
    let lensCenter = CGPoint(x: cardRect.midX - cardRect.width * 0.04, y: cardRect.midY + cardRect.height * 0.08)

    // Translucent glass fill
    ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.18))
    ctx.fillEllipse(in: CGRect(
        x: lensCenter.x - lensRadius,
        y: lensCenter.y - lensRadius,
        width: lensRadius * 2,
        height: lensRadius * 2
    ))

    // Handle
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.96))
    ctx.setLineWidth(max(2.0, cardRect.width * 0.068))
    ctx.setLineCap(.round)
    let angle: CGFloat = -.pi / 4.0
    let startPt = CGPoint(
        x: lensCenter.x + cos(angle) * lensRadius * 1.04,
        y: lensCenter.y + sin(angle) * lensRadius * 1.04
    )
    let endPt = CGPoint(
        x: lensCenter.x + cos(angle) * (lensRadius * 1.85),
        y: lensCenter.y + sin(angle) * (lensRadius * 1.85)
    )
    ctx.move(to: startPt)
    ctx.addLine(to: endPt)
    ctx.strokePath()

    // Lens ring
    ctx.setLineWidth(max(2.0, cardRect.width * 0.062))
    ctx.strokeEllipse(in: CGRect(
        x: lensCenter.x - lensRadius,
        y: lensCenter.y - lensRadius,
        width: lensRadius * 2,
        height: lensRadius * 2
    ))

    // Sparkle inside lens
    let sparkCenter = CGPoint(x: lensCenter.x - lensRadius * 0.18, y: lensCenter.y + lensRadius * 0.18)
    let sparkR = lensRadius * 0.32
    ctx.setFillColor(CGColor(red: 0.95, green: 1.0, blue: 0.98, alpha: 0.95))
    let star = CGMutablePath()
    star.move(to: CGPoint(x: sparkCenter.x, y: sparkCenter.y + sparkR))
    star.addQuadCurve(to: CGPoint(x: sparkCenter.x + sparkR, y: sparkCenter.y), control: sparkCenter)
    star.addQuadCurve(to: CGPoint(x: sparkCenter.x, y: sparkCenter.y - sparkR), control: sparkCenter)
    star.addQuadCurve(to: CGPoint(x: sparkCenter.x - sparkR, y: sparkCenter.y), control: sparkCenter)
    star.addQuadCurve(to: CGPoint(x: sparkCenter.x, y: sparkCenter.y + sparkR), control: sparkCenter)
    star.closeSubpath()
    ctx.addPath(star)
    ctx.fillPath()

    ctx.restoreGState()

    // Subtle rim border
    ctx.addPath(cardPath)
    ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.25))
    ctx.setLineWidth(max(1.0, size * 0.012))
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for item in sizes {
    guard let png = renderIcon(px: item.px) else {
        fputs("Failed to render \(item.name)\n", stderr)
        exit(1)
    }
    let outURL = URL(fileURLWithPath: iconsetPath).appendingPathComponent(item.name)
    try png.write(to: outURL)
}
SWIFT

iconutil -c icns "$ICONSET_DIR" -o "$RESOURCES_DIR/AppIcon.icns"
rm -rf "$ICONSET_DIR"

echo "✍️  Ad-hoc signing ClearLens.app..."
codesign --force --deep --sign - "$APP_BUNDLE"
codesign --verify --strict --verbose=2 "$APP_BUNDLE"

echo "✅ Built app bundle at: $APP_BUNDLE"
