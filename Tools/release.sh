#!/bin/zsh
# Prepara una versión: tests, compilación final, .dmg, .zip y sumas SHA-256 en dist/.
#   Tools/release.sh             solo prepara los archivos
#   Tools/release.sh --publicar  además crea la etiqueta y la release en GitHub
set -eu
cd "${0:A:h}/.."

version=$(awk '/MARKETING_VERSION:/ { gsub(/"/, "", $2); print $2 }' project.yml)
tag="v$version"
notes=$(awk -v v="## [$version]" 'index($0, v) == 1 { on = 1; next } /^## \[/ { on = 0 } on' CHANGELOG.md)
[[ -n "${notes//[[:space:]]/}" ]] || { echo "Falta la sección [$version] en CHANGELOG.md"; exit 1; }

if [[ "${1:-}" == "--publicar" ]]; then
  [[ -z "$(git status --porcelain)" ]] || { echo "Hay cambios sin guardar en Git."; exit 1; }
  git fetch -q origin
  git merge-base --is-ancestor HEAD origin/main || { echo "Sube antes tus commits a main."; exit 1; }
  if gh release view "$tag" >/dev/null 2>&1; then echo "$tag ya está publicada."; exit 1; fi
fi

Tools/test.sh
# Sin la firma de desarrollo, que lleva dentro el correo de la cuenta de Apple: aunque se firme encima, quedan restos.
rm -rf build/release/Build/Products/Release/Brisa.app
xcodebuild build -project Brisa.xcodeproj -scheme Brisa -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath build/release -quiet CODE_SIGNING_ALLOWED=NO
app=build/release/Build/Products/Release/Brisa.app
# Lo que se publica va con el certificado «Brisa», que no dice de quién es. Tiene que ser siempre el mismo: las versiones instaladas solo aceptan ese al actualizarse.
# Los símbolos de depuración guardan las rutas del equipo donde se compiló.
strip -S -x "$app/Contents/MacOS/Brisa"
codesign --force --deep --options runtime --entitlements App/Brisa.entitlements --timestamp=none --sign Brisa "$app"
signer=$(sed -n 's/.*static let signer = #"\(.*\)"#$/\1/p' Core/UpdateInstaller.swift)
[[ -n "$signer" ]] && codesign --verify --deep --strict -R="$signer" "$app" || { echo "La firma no es la que espera Brisa al actualizarse."; exit 1; }
if codesign -dvv "$app" 2>&1 | grep "^Authority=" | grep -qvx "Authority=Brisa" || grep -rqaE "Apple Development: |$HOME/" "$app"; then
  echo "La app contiene datos personales; no se publica."; exit 1
fi

mkdir -p dist
zip="Brisa-$version.zip"
ditto -c -k --norsrc --noextattr --keepParent "$app" "dist/$zip"
# El .dmg es lo que descarga la gente, siempre con el mismo nombre para que el enlace de la página no cambie.
# El .zip no se puede quitar: es el que buscan las copias instaladas para actualizarse (UpdateInstaller.archive).
python3 Tools/dmg.py "dist/$zip" dist/Brisa.dmg
(cd dist && for file in "$zip" Brisa.dmg; do shasum -a 256 "$file" | tee "$file.sha256"; done)
echo "Listo: dist/Brisa.dmg y dist/$zip"

if [[ "${1:-}" == "--publicar" ]]; then
  gh release create "$tag" dist/Brisa.dmg dist/Brisa.dmg.sha256 "dist/$zip" "dist/$zip.sha256" --target "$(git rev-parse HEAD)" --title "Brisa $version" \
    --notes "**[Download Brisa.dmg](https://github.com/sergionvte/Brisa/releases/download/$tag/Brisa.dmg)**, open it and drag Brisa to Applications. The .zip is for Brisa’s own updates.
$notes"
fi
