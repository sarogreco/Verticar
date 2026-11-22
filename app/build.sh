#!/bin/bash
# Compila "Verticar.app" nella cartella del progetto. Servono solo i Command Line Tools di Xcode.
set -euo pipefail
cd "$(dirname "$0")"

APP="${VERTICAR_OUT:-../Verticar.app}"
VERSION="1.1.1"
MIN_MACOS="14.0"
ARCHS="${VERTICAR_ARCHS:-$(uname -m)}"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

# Icona: disegnata da make_icon.swift e convertita in .icns
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
ICONSET="$WORK/Verticar.iconset"
swift make_icon.swift "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/Verticar.icns"

SLICES=()
for ARCH in $ARCHS; do
  swiftc -O -swift-version 5 -suppress-warnings -target "$ARCH-apple-macos$MIN_MACOS" \
    -import-objc-header Bridge.h main.swift \
    -framework AppKit -framework ScreenCaptureKit -framework Carbon -framework ServiceManagement \
    -o "$WORK/Verticar-$ARCH"
  strip -S "$WORK/Verticar-$ARCH" 2>/dev/null
  SLICES+=("$WORK/Verticar-$ARCH")
done
lipo -create "${SLICES[@]}" -output "$APP/Contents/MacOS/Verticar"

# La licenza MIT va distribuita con ogni copia
cp ../LICENSE "$APP/Contents/Resources/LICENSE"

cat > "$APP/Contents/Info.plist" <<EOF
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
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>3</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
EOF

# Con un certificato "Apple Development" la firma resta stabile e macOS non dimentica i permessi
# a ogni ricompilazione. Senza certificato si usa la firma ad-hoc.
# VERTICAR_IDENTITY=- forza la firma ad-hoc (usata per le release).
IDENTITY="${VERTICAR_IDENTITY:-$(security find-identity -v -p codesigning | grep -m1 "Apple Development" | awk '{print $2}' || true)}"
codesign --force --sign "${IDENTITY:--}" "$APP"
echo "Compilata: $APP"
