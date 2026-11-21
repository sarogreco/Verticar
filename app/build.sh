#!/bin/bash
# Compila "Verticar.app" nella cartella del progetto. Servono solo i Command Line Tools di Xcode.
set -euo pipefail
cd "$(dirname "$0")"

APP="../Verticar.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Icona: disegnata da make_icon.swift e convertita in .icns
ICONSET="$(mktemp -d)/Verticar.iconset"
swift make_icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Verticar.icns"

swiftc -O -swift-version 5 -import-objc-header Bridge.h main.swift \
  -framework AppKit -framework ScreenCaptureKit -framework Carbon -framework ServiceManagement \
  -o "$APP/Contents/MacOS/Verticar"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <!-- Identificativo invariato: così macOS conserva permessi e impostazioni della versione precedente -->
  <key>CFBundleIdentifier</key><string>local.sidecarverticale</string>
  <key>CFBundleName</key><string>Verticar</string>
  <key>CFBundleDisplayName</key><string>Verticar</string>
  <key>CFBundleExecutable</key><string>Verticar</string>
  <key>CFBundleIconFile</key><string>Verticar</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.1</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

# Con un certificato "Apple Development" la firma resta stabile e macOS non dimentica i permessi
# a ogni ricompilazione. Senza certificato si usa la firma ad-hoc.
IDENTITY=$(security find-identity -v -p codesigning | grep -m1 "Apple Development" | awk '{print $2}' || true)
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Compilata: $APP"
