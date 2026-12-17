#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
sips -s format png art/LightGrid.svg --out art/Vector.png
mkdir -p LightGrid.iconset
swift tools/Art.swift
iconutil -c icns LightGrid.iconset -o mac/LightGrid.icns
