#!/bin/zsh
# Compila la versión final y la deja en ~/Applications.
set -eu
cd "${0:A:h}/.."
xcodegen generate -q
xcodebuild build -project Brisa.xcodeproj -scheme Brisa -configuration Release -destination 'platform=macOS,arch=arm64' -derivedDataPath build -quiet
mkdir -p ~/Applications
# Cierra la copia instalada, si está abierta, para no reemplazarla en marcha.
pkill -f "$HOME/Applications/Brisa.app/Contents/MacOS/Brisa" && sleep 1 || true
ditto build/Build/Products/Release/Brisa.app ~/Applications/Brisa.app
open ~/Applications/Brisa.app
