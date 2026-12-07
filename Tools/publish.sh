#!/bin/zsh
# Publie le DMG notarisé d'une version sur GitHub Releases.
#
# Chaque version reçoit le même nom de fichier, Orlo.dmg, et devient la
# release « Latest ». Le lien de téléchargement est donc permanent : Gumroad
# (et la future page Orlo de nodoo.studio) pointent dessus une fois pour toutes.
#   https://github.com/Nodoosito/webp-converter-mac/releases/latest/download/Orlo.dmg
#
# Usage : Tools/publish.sh                (version et build lus dans project.yml)
#         Tools/publish.sh 1.0 3          (une version déjà construite)
# Appelé automatiquement par Tools/release.sh --publish.
# Notes de version facultatives : docs/release-notes/<version>.md
set -euo pipefail

cd "$(dirname "$0")/.."
REPO=Nodoosito/webp-converter-mac

fail() { echo "✘ $*" >&2; exit 1; }
step() { echo "› $*"; }

VERSION=${1:-$(sed -n 's/^ *MARKETING_VERSION: *"\(.*\)"/\1/p' project.yml)}
BUILD=${2:-$(sed -n 's/^ *CURRENT_PROJECT_VERSION: *"\(.*\)"/\1/p' project.yml)}
NAME="Orlo-$VERSION-$BUILD"
TAG="orlo-$VERSION-$BUILD"
WORK=build/release/$NAME
DMG=$WORK/$NAME.dmg

step "Vérifications"
gh auth status >/dev/null 2>&1 || fail "gh n'est pas connecté : gh auth login"
[[ -f $DMG ]] || fail "$DMG introuvable : lancer d'abord Tools/release.sh"
xcrun stapler validate -q "$DMG" || fail "Le DMG n'est pas agrafé (notarisation)."
[[ $(spctl -a -t open --context context:primary-signature -v "$DMG" 2>&1) == *accepted* ]] \
  || fail "Gatekeeper refuse l'image disque."
[[ -f $WORK/commit ]] || fail "$WORK/commit absent : le commit construit est inconnu."
COMMIT=$(<"$WORK/commit")
git cat-file -e "$COMMIT^{commit}" 2>/dev/null || fail "Commit $COMMIT introuvable."
gh release view "$TAG" --repo "$REPO" >/dev/null 2>&1 && fail "La release $TAG existe déjà."
echo "  $NAME, commit $(git rev-parse --short "$COMMIT")"

step "Tag $TAG"
git rev-parse -q --verify "refs/tags/$TAG" >/dev/null \
  || git tag -a "$TAG" "$COMMIT" -m "Orlo $VERSION ($BUILD)"
git push -q origin "refs/tags/$TAG"

step "Release GitHub"
ASSETS=$WORK/github
rm -rf "$ASSETS" && mkdir -p "$ASSETS"
cp "$DMG" "$ASSETS/Orlo.dmg"
(cd "$ASSETS" && shasum -a 256 Orlo.dmg > Orlo.dmg.sha256)

NOTES=docs/release-notes/$VERSION.md
if [[ ! -f $NOTES ]]; then
  NOTES=$ASSETS/notes.md
  echo "Orlo $VERSION (build $BUILD) : image disque signée et notarisée par Apple. macOS 14 ou ultérieur." > "$NOTES"
fi

gh release create "$TAG" "$ASSETS/Orlo.dmg" "$ASSETS/Orlo.dmg.sha256" \
  --repo "$REPO" --title "Orlo $VERSION ($BUILD)" --notes-file "$NOTES" --latest

URL="https://github.com/$REPO/releases/latest/download/Orlo.dmg"
step "Vérification du lien permanent"
[[ $(curl -sIL -o /dev/null -w '%{http_code}' "$URL") == 200 ]] || fail "$URL ne répond pas."
echo "✔ $URL"
