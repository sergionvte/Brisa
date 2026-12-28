#!/bin/zsh
# Prepara una versión: tests, compilación final, .zip y suma SHA-256 en dist/.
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
xcodebuild build -project Brisa.xcodeproj -scheme Brisa -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath build/release -quiet
app=build/release/Build/Products/Release/Brisa.app
# La firma de desarrollo lleva dentro el correo de la cuenta de Apple; lo que se publica va con firma anónima.
# Los símbolos de depuración guardan las rutas del equipo donde se compiló.
strip -S -x "$app/Contents/MacOS/Brisa"
codesign --force --deep --options runtime --entitlements App/Brisa.entitlements --sign - "$app"
codesign --verify --deep --strict "$app"
if codesign -dvv "$app" 2>&1 | grep -q "^Authority=" || grep -rqaE "Apple Development: |$HOME/" "$app"; then
  echo "La app contiene datos personales; no se publica."; exit 1
fi

mkdir -p dist
zip="Brisa-$version.zip"
ditto -c -k --norsrc --noextattr --keepParent "$app" "dist/$zip"
(cd dist && shasum -a 256 "$zip" | tee "$zip.sha256")
echo "Listo: dist/$zip"

if [[ "${1:-}" == "--publicar" ]]; then
  gh release create "$tag" "dist/$zip" "dist/$zip.sha256" --target "$(git rev-parse HEAD)" --title "Brisa $version" --notes "$notes"
fi
