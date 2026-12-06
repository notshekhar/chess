#!/usr/bin/env bash
# Builds Chess.app into ./build: the Go engine (chess-engine) inside the
# SwiftUI app. Needs Go and the Xcode Command Line Tools; Stockfish is found
# at run time (brew install stockfish).
set -euo pipefail
cd "$(dirname "$0")/.."

# Flags: --zip  also write build/Chess-macos.zip (+ .sha256) for a GitHub release.
# Env:   VERSION=1.2.3   UNIVERSAL=1 (arm64 + x86_64, merged with lipo; used by CI)
ZIP=0
for arg in "$@"; do
  case "$arg" in
    --zip) ZIP=1 ;;
    *) echo "unknown flag: $arg" >&2; exit 1 ;;
  esac
done

# In a ".noindex" folder so Spotlight only lists the installed copy.
APP="build/app.noindex/Chess.app"
VERSION="${VERSION:-0.1.0}"
ARCHS=("$(uname -m)")
[ "${UNIVERSAL:-0}" = 1 ] && ARCHS=(arm64 x86_64)
mkdir -p build bin

# One build per architecture, merged with lipo when there are two.
merge() { # merge <out> <slices…>
  local out="$1"; shift
  if [ $# -eq 1 ]; then /bin/cp "$1" "$out"; else lipo -create "$@" -output "$out"; fi
}

ENGINES=()
for arch in "${ARCHS[@]}"; do
  goarch="$arch"; [ "$arch" = x86_64 ] && goarch=amd64
  echo "› go build chess-engine ($arch)"
  GOOS=darwin GOARCH="$goarch" go build -o "bin/chess-engine-$arch" ./cmd/chess-engine
  ENGINES+=("bin/chess-engine-$arch")
done
merge bin/chess-engine "${ENGINES[@]}"

APPS=()
for arch in "${ARCHS[@]}"; do
  echo "› swift build -c release ($arch)"
  (cd app && swift build -c release --arch "$arch")
  APPS+=("$(cd app && swift build -c release --arch "$arch" --show-bin-path)/Chess")
done
merge build/Chess-bin "${APPS[@]}"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
/bin/cp build/Chess-bin "$APP/Contents/MacOS/Chess"
/bin/cp bin/chess-engine "$APP/Contents/Resources/chess-engine"
/bin/cp -R app/Sounds "$APP/Contents/Resources/Sounds"

echo "› rendering the icon"
swiftc -O scripts/make-icon.swift -o build/make-icon
rm -rf build/AppIcon.iconset build/knight.svg
sed -n 's/.*"wN": "\(.*\)",$/\1/p' app/Sources/Chess/Board/PieceArt.swift | sed 's/\\"/"/g' > build/knight.svg
build/make-icon build/knight.svg build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Chess</string>
  <key>CFBundleDisplayName</key><string>Chess</string>
  <key>CFBundleIdentifier</key><string>app.chess.board</string>
  <key>CFBundleExecutable</key><string>Chess</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.board-games</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSLocalNetworkUsageDescription</key><string>Chess finds the other Macs on this network running Chess, so you can challenge them.</string>
  <key>NSBonjourServices</key><array><string>_chessboard._tcp</string></array>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key><string>Chess game</string>
      <key>CFBundleTypeRole</key><string>Viewer</string>
      <key>LSHandlerRank</key><string>Alternate</string>
      <key>CFBundleTypeExtensions</key><array><string>pgn</string></array>
    </dict>
  </array>
</dict>
</plist>
PLIST

# Finder metadata makes codesign refuse the bundle.
xattr -cr "$APP"
codesign --force --deep --sign - "$APP" >/dev/null
echo "✓ built $APP ($VERSION, ${ARCHS[*]})"

if [ "$ZIP" = 1 ]; then
  rm -f build/Chess-macos.zip build/Chess-macos.zip.sha256
  ditto -c -k --sequesterRsrc --keepParent "$APP" build/Chess-macos.zip
  (cd build && shasum -a 256 Chess-macos.zip > Chess-macos.zip.sha256)
  echo "✓ build/Chess-macos.zip"
fi
echo "  open it:     open $APP"
echo "  install it:  ./install.sh --source   (or cp -R $APP /Applications/)"
