#!/usr/bin/env sh
# Packs the macOS release from a built binary: "Old Brain Fix.app" in a
# .dmg, unsigned.
#
#   packaging/macos/pack.sh <version> <arch> <binary> <dist dir>
set -eu
version=$1
arch=$2
binary=$3
dist=$4
here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
icons=$here/../icon
mkdir -p "$dist"
stage=$(mktemp -d)
app="$stage/dmgroot/Old Brain Fix.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/oldbrainfix"
chmod 0755 "$app/Contents/MacOS/oldbrainfix"

# The icon: an iconset from the 1024 px PNG.
iconset="$stage/oldbrainfix.iconset"
mkdir -p "$iconset"
# The ten names iconutil accepts: five sizes, each with its @2x twin.
for size in 16 32 128 256 512; do
  sips -z $size $size "$icons/icon.png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z $double $double "$icons/icon.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/oldbrainfix.icns"

# The microphone needs its usage text, or macOS ends the app on the
# first recording. Markdown files list it under "Open With" (obf-1056),
# as an Alternate handler, so it never becomes their default; so do AXT
# files (obf-1146), whose type macOS does not know and the bundle
# imports: application/vnd.axt with the ending .axt.
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Old Brain Fix</string>
  <key>CFBundleDisplayName</key><string>Old Brain Fix</string>
  <key>CFBundleIdentifier</key><string>io.github.paxel.oldbrainfix</string>
  <key>CFBundleVersion</key><string>$version</string>
  <key>CFBundleShortVersionString</key><string>$version</string>
  <key>CFBundleExecutable</key><string>oldbrainfix</string>
  <key>CFBundleIconFile</key><string>oldbrainfix</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMinimumSystemVersion</key><string>11.0</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSMicrophoneUsageDescription</key><string>Old Brain Fix records voice Notes.</string>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key><string>Markdown document</string>
      <key>CFBundleTypeRole</key><string>Viewer</string>
      <key>LSHandlerRank</key><string>Alternate</string>
      <key>LSItemContentTypes</key>
      <array><string>net.daringfireball.markdown</string></array>
      <key>CFBundleTypeExtensions</key>
      <array><string>md</string><string>markdown</string></array>
    </dict>
    <dict>
      <key>CFBundleTypeName</key><string>AXT file</string>
      <key>CFBundleTypeRole</key><string>Viewer</string>
      <key>LSHandlerRank</key><string>Alternate</string>
      <key>LSItemContentTypes</key>
      <array><string>io.github.paxel.axt</string></array>
      <key>CFBundleTypeExtensions</key>
      <array><string>axt</string></array>
    </dict>
  </array>
  <key>UTImportedTypeDeclarations</key>
  <array>
    <dict>
      <key>UTTypeIdentifier</key><string>io.github.paxel.axt</string>
      <key>UTTypeDescription</key><string>AXT file</string>
      <key>UTTypeConformsTo</key>
      <array><string>public.data</string></array>
      <key>UTTypeTagSpecification</key>
      <dict>
        <key>public.filename-extension</key>
        <array><string>axt</string></array>
        <key>public.mime-type</key>
        <array><string>application/vnd.axt</string></array>
      </dict>
    </dict>
  </array>
</dict>
</plist>
PLIST
# Signed ad hoc, no Apple Developer certificate: an unsigned bundle reads
# as "damaged" on Apple silicon.
codesign --force --deep --sign - "$app"
ln -s /Applications "$stage/dmgroot/Applications"
# An explicit size: hdiutil's own estimate from -srcfolder can come out
# too small and fail with "No space left on device" inside the image.
size_mb=$(( $(du -sm "$stage/dmgroot" | cut -f1) * 3 / 2 + 20 ))
hdiutil create -volname "Old Brain Fix" -srcfolder "$stage/dmgroot" -size "${size_mb}m" -ov -format UDZO \
  "$dist/oldbrainfix-$version-macos-$arch.dmg" >/dev/null
rm -rf "$stage"
ls -1 "$dist"
