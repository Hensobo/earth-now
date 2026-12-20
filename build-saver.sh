#!/bin/zsh
# Builds "Earth Now.saver" (the macOS screen saver, issue 4) from saver/main.swift and the web/ folder.
# build.sh calls this and puts the result into the app, which installs it from its settings.
#
#   ./build-saver.sh                  universal (Apple Silicon + Intel), with its own copy of web/
#   ARCHS=arm64 ./build-saver.sh      one architecture only
#   SAVER_WEB=0 ./build-saver.sh      without web/: the screen saver then uses the folder inside the app
#                                     (that is what build.sh does, the textures would be in the app twice)
#
# Needs only the Xcode Command Line Tools, like build.sh.
# To try it: double-click the .saver (macOS offers to install it), or copy it to ~/Library/Screen Savers/.
set -e
cd "${0:A:h}"

SAVER="Earth Now.saver"
VERSION=${VERSION:-$(cat VERSION)}
BUNDLE_ID=io.github.hensobo.earthnow.saver
MIN_MACOS=13.0
ARCHS=(${=ARCHS:-arm64 x86_64})
SDK=$(xcrun --sdk macosx --show-sdk-path)

rm -rf "$SAVER" build-saver
mkdir -p "$SAVER/Contents/MacOS" "$SAVER/Contents/Resources" build-saver

for arch in $ARCHS; do
  echo "Compiling for $arch …"
  swiftc -O -sdk "$SDK" -target $arch-apple-macos$MIN_MACOS -module-name EarthNowSaver \
    -emit-library -Xlinker -bundle -o build-saver/EarthNowSaver-$arch saver/main.swift \
    -framework AppKit -framework WebKit -framework ScreenSaver
done
lipo -create build-saver/EarthNowSaver-* -output "$SAVER/Contents/MacOS/EarthNowSaver"

if [[ ${SAVER_WEB:-1} != 0 ]]; then
  cp -R web "$SAVER/Contents/Resources/web"
  rm -rf "$SAVER/Contents/Resources/web/tests"
fi
cp saver/thumbnail.png "saver/thumbnail@2x.png" saver/thumbnail.tiff "$SAVER/Contents/Resources/"   # picture in System Settings, from the real renderer

cat > "$SAVER/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Earth Now</string>
  <key>CFBundleDisplayName</key><string>Earth Now</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>EarthNowSaver</string>
  <key>CFBundlePackageType</key><string>BNDL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>$MIN_MACOS</string>
  <key>NSPrincipalClass</key><string>EarthNowSaverView</string>
  <key>NSHumanReadableCopyright</key><string>© $(date +%Y) Henning Sobota · MIT License</string>
</dict></plist>
PLIST

codesign --force --sign - --timestamp=none "$SAVER"
rm -rf build-saver
echo "Done: $PWD/$SAVER ($VERSION, $(lipo -archs "$SAVER/Contents/MacOS/EarthNowSaver"))"
