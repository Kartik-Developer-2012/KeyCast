#!/bin/zsh
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> Building KeyCast (release)..."
swift build -c release

BIN_PATH="$ROOT_DIR/.build/release/KeyCast"
APP_DIR="$ROOT_DIR/build/KeyCast.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR"
mkdir -p "$MACOS_DIR" "$RES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/KeyCast"
chmod +x "$MACOS_DIR/KeyCast"
cp "$ROOT_DIR/Sources/KeyCast/Resources/KeyCastLogo.png" "$RES_DIR/KeyCastLogo.png"
if [ -d "$ROOT_DIR/.build/release/KeyCast_KeyCast.bundle" ]; then
    cp -R "$ROOT_DIR/.build/release/KeyCast_KeyCast.bundle" "$RES_DIR/"
fi

# Generate KeyCast.icns from the official KeyCastLogo.png with macOS rounded squircle corners
ICONSET_DIR="$ROOT_DIR/build/AppIcon.iconset"
rm -rf "$ICONSET_DIR"
mkdir -p "$ICONSET_DIR"

swift - "$ICONSET_DIR" "$ROOT_DIR/Sources/KeyCast/Resources/KeyCastLogo.png" <<'SWIFT'
import AppKit

func renderIcon(size: Int, outPath: String, logo: NSImage) {
    let s = CGFloat(size)
    let img = NSImage(size: NSSize(width: s, height: s))
    img.lockFocus()
    let rect = NSRect(x: 0, y: 0, width: s, height: s)
    let inset = rect.insetBy(dx: s * 0.05, dy: s * 0.05)
    let clipPath = NSBezierPath(roundedRect: inset, xRadius: s * 0.22, yRadius: s * 0.22)
    clipPath.addClip()

    logo.draw(in: inset, from: .zero, operation: .sourceOver, fraction: 1.0)

    NSColor(calibratedRed: 1.0, green: 0.12, blue: 0.18, alpha: 0.28).setStroke()
    clipPath.lineWidth = max(1, s * 0.015)
    clipPath.stroke()

    img.unlockFocus()
    if let tiff = img.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff),
       let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: outPath))
    }
}

let dir = CommandLine.arguments[1]
let logoPath = CommandLine.arguments[2]
let logo = NSImage(contentsOfFile: logoPath) ?? NSImage(size: NSSize(width: 1024, height: 1024))
for (sz, name) in [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png")
] {
    renderIcon(size: sz, outPath: "\(dir)/\(name)", logo: logo)
}
SWIFT

iconutil -c icns "$ICONSET_DIR" -o "$RES_DIR/AppIcon.icns"
rm -rf "$ICONSET_DIR"

cat > "$CONTENTS_DIR/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>KeyCast</string>
    <key>CFBundleExecutable</key>
    <string>KeyCast</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.keycast.macos</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>KeyCast</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSApplicationCategoryType</key>
    <string>public.app-category.productivity</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSAppleEventsUsageDescription</key>
    <string>KeyCast needs Apple Events access to control system appearance, Finder, and Shortcuts.</string>
    <key>NSCalendarsFullAccessUsageDescription</key>
    <string>KeyCast needs Calendar access to show your upcoming schedule and create events.</string>
    <key>NSCalendarsUsageDescription</key>
    <string>KeyCast needs Calendar access to show your upcoming schedule and create events.</string>
    <key>NSContactsUsageDescription</key>
    <string>KeyCast needs Contacts access to search and copy contact details.</string>
    <key>NSMicrophoneUsageDescription</key>
    <string>KeyCast needs Microphone access for voice-to-text dictation.</string>
    <key>NSSpeechRecognitionUsageDescription</key>
    <string>KeyCast needs Speech Recognition access to transcribe your dictation locally.</string>
</dict>
</plist>
PLIST

echo "==> Ad-hoc signing KeyCast.app..."
codesign --force --deep --sign - "$APP_DIR"

echo "==> Built: $APP_DIR"
