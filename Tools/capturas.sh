#!/bin/zsh
# Capturas de la web: Inicio y el panel de la barra en los seis temas, claro y oscuro, en los dos idiomas.
# Datos inventados y una copia aparte de la app: no toca la instalada ni sus ajustes. Necesita python3 con Pillow.
set -eu
cd "${0:A:h}/.."
work=$(mktemp -d)
trap 'rm -rf "$work"; defaults delete prueba.brisa.capturas 2>/dev/null || true' EXIT
app="$work/Capturas.app/Contents"
mkdir -p "$work/src" "$work/png" "$app/MacOS" "$app/Resources"
cp Core/*.swift App/*.swift "$work/src/"
cp Tools/capturas.swift "$work/src/main.swift"
perl -pi -e 's/^\@main//' "$work/src/BrisaApp.swift"
perl -pi -e 's/private\(set\) var/var/' "$work/src/AppModel.swift" "$work/src/Monitor.swift"
# Unas cuantas encendidas, sin encenderlas de verdad.
perl -pi -e 's/let isOn = utility\.isOn, isBlocked = utility\.isBlocked/let isOn = [Utility.awake, .edges, .windows, .notes, .pocket].contains(utility), isBlocked = false/' "$work/src/MenuBarView.swift"
grep -q "isBlocked = false" "$work/src/MenuBarView.swift" || { echo "Ha cambiado UtilityCell: revisa este script."; exit 1; }
cp -R ~/Applications/Brisa.app/Contents/Resources/{en,es}.lproj ~/Applications/Brisa.app/Contents/Resources/Assets.car "$app/Resources/"
plutil -create xml1 "$app/Info.plist"
for pair in CFBundleIdentifier=prueba.brisa.capturas CFBundleExecutable=Capturas CFBundlePackageType=APPL CFBundleDevelopmentRegion=es; do plutil -insert "${pair%%=*}" -string "${pair#*=}" "$app/Info.plist"; done
plutil -insert LSUIElement -bool true "$app/Info.plist"
swiftc -swift-version 6 -target arm64-apple-macos26.0 -Onone "$work"/src/*.swift -o "$app/MacOS/Capturas" 2>&1 | grep "error:" && exit 1
codesign -s - --force "$work/Capturas.app" 2>/dev/null
for lang in en es; do "$app/MacOS/Capturas" "$work/png" $lang -AppleLanguages "($lang)" & done
wait
python3 - "$work/png" docs/imagenes <<'PY'
import sys
from pathlib import Path
from PIL import Image
png, images = map(Path, sys.argv[1:])
(images/'temas').mkdir(exist_ok=True)
# Las esquinas redondas, de las capturas del README.
masks = {kind: Image.open(images/name).convert('RGBA').getchannel('A') for kind, name in (('home', 'home.png'), ('menu', 'menubar.png'))}
for file in sorted(png.glob('*.png')):
    shot = Image.open(file).convert('RGBA')
    shot.putalpha(masks[file.stem[:4]])
    shot.save(images/'temas'/f'{file.stem}.webp', quality=86, method=6)
print(len(list(png.glob('*.png'))), 'capturas')
PY
