#!/bin/bash
set -eu
cd "$(dirname "$0")"
d="$HOME/Applications/LightGrid.app/Contents"
mkdir -p "$d/MacOS" "$d/Resources"
swiftc -swift-version 5 -parse-as-library Mac.swift -o "$d/MacOS/LightGrid"
cp LightGrid.icns "$d/Resources/"
cp panel.py station.py Guide.txt ../LightGrid.apk "$d/Resources/"
cat > "$d/Info.plist" <<'PL'
<?xml version="1.0" encoding="UTF-8"?><plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.lightgrid.GrayPanel</string>
<key>CFBundleExecutable</key><string>LightGrid</string><key>CFBundleIconFile</key><string>LightGrid.icns</string><key>CFBundleName</key><string>光阶</string>
<key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>2</string><key>CFBundleShortVersionString</key><string>2.0</string>
<key>NSLocalNetworkUsageDescription</key><string>连接你的 GrayPhone 与小米电视，接收色块测量值。</string>
</dict></plist>
PL
codesign --force --sign - "$HOME/Applications/LightGrid.app"
codesign --verify "$HOME/Applications/LightGrid.app"
