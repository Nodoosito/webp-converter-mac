#!/bin/zsh
# Prépare une version d'Orlo, à partir d'une seule archive Release :
#   1. App Store : l'archive est rangée dans l'Organizer d'Xcode
#      (Window › Organizer › Distribute App › App Store Connect) ;
#   2. Hors App Store (Gumroad) : export « Developer ID » → DMG signé
#      → notarisation Apple → agrafage → vérification Gatekeeper ;
#   3. Avec --publish : le DMG part sur GitHub Releases (Tools/publish.sh),
#      derrière le lien permanent utilisé par Gumroad.
#
# Prérequis (une fois) :
#   1. Certificat « Developer ID Application » dans le Trousseau.
#   2. Identifiants de notarisation dans le Trousseau. Le profil est commun à
#      l'équipe D7A5727TMX (celui d'Uptimist par défaut) :
#        xcrun notarytool store-credentials <profil> --apple-id <e-mail> --team-id D7A5727TMX
#   3. CURRENT_PROJECT_VERSION (project.yml) plus grand que celui du dernier
#      build envoyé sur App Store Connect.
#
# Usage : Tools/release.sh            (profil de notarisation : uptimist)
#         Tools/release.sh --publish  (et publie sur GitHub Releases)
#         NOTARY_PROFILE=xxx Tools/release.sh
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT=$PWD
TEAM=D7A5727TMX
PROFILE=${NOTARY_PROFILE:-uptimist}

fail() { echo "✘ $*" >&2; exit 1; }
step() { echo "› $*"; }

# MARK: Vérifications

step "Vérifications"
# (Sortie lue en entier : avec pipefail, « | grep -q » ferait échouer la commande qui écrit encore.)
[[ $(security find-identity -v -p codesigning) == *"Developer ID Application"* ]] \
  || fail "Certificat « Developer ID Application » absent : Xcode › Réglages › Comptes › Gérer les certificats."
xcrun notarytool history --keychain-profile "$PROFILE" >/dev/null 2>&1 \
  || fail "Profil de notarisation « $PROFILE » absent : xcrun notarytool store-credentials $PROFILE --apple-id <e-mail> --team-id $TEAM"
[[ -z $(git status --porcelain) ]] || fail "Des modifications ne sont pas commitées : une version doit correspondre à un commit."

VERSION=$(sed -n 's/^ *MARKETING_VERSION: *"\(.*\)"/\1/p' project.yml)
BUILD=$(sed -n 's/^ *CURRENT_PROJECT_VERSION: *"\(.*\)"/\1/p' project.yml)
NAME="Orlo-$VERSION-$BUILD"
echo "  version $VERSION ($BUILD), commit $(git rev-parse --short HEAD)"

WORK=$ROOT/build/release/$NAME
rm -rf "$WORK" && mkdir -p "$WORK"
git rev-parse HEAD > "$WORK/commit"

# MARK: Archive

step "Tests"
swift test -q >/dev/null 2>&1 || fail "Les tests échouent : swift test"

step "Archive (Release)"
xcodegen generate -q
ARCHIVE=$WORK/Orlo.xcarchive
xcodebuild archive -project Orlo.xcodeproj -scheme Orlo -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$ROOT/build/DerivedData" -archivePath "$ARCHIVE" -quiet
[[ $(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:CFBundleVersion' "$ARCHIVE/Info.plist") == "$BUILD" ]] \
  || fail "Le numéro de build de l'archive ne correspond pas à project.yml."

# MARK: App Store

step "Archive rangée dans l'Organizer d'Xcode"
ORGANIZER=~/Library/Developer/Xcode/Archives/$(date +%Y-%m-%d)
mkdir -p "$ORGANIZER"
ditto "$ARCHIVE" "$ORGANIZER/Orlo $VERSION ($BUILD).xcarchive"

# MARK: Developer ID

step "Export signé Developer ID"
cat > "$WORK/export-developer-id.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>teamID</key><string>$TEAM</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Developer ID Application</string>
</dict></plist>
PLIST
EXPORT=$WORK/developer-id
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$EXPORT" \
  -exportOptionsPlist "$WORK/export-developer-id.plist" -quiet
APP=$EXPORT/Orlo.app
codesign --verify --deep --strict "$APP" || fail "Signature de l'app invalide."
[[ $(codesign -dvv "$APP" 2>&1) == *"Authority=Developer ID Application"* ]] || fail "L'app n'est pas signée Developer ID."
[[ $(codesign -d --entitlements - "$APP" 2>&1) == *"com.apple.security.app-sandbox"* ]] || fail "L'app n'est pas sandboxée."

step "Image disque"
mkdir -p "$WORK/dmg"
ditto "$APP" "$WORK/dmg/Orlo.app"
ln -s /Applications "$WORK/dmg/Applications"
DMG=$WORK/$NAME.dmg
hdiutil create -volname "Orlo" -srcfolder "$WORK/dmg" -ov -format UDZO "$DMG" -quiet
codesign --sign "Developer ID Application" --timestamp "$DMG"

step "Notarisation Apple (quelques minutes)"
xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait | tee "$WORK/notary.txt"
grep -q "status: Accepted" "$WORK/notary.txt" || fail "Notarisation refusée : xcrun notarytool log <id> --keychain-profile $PROFILE"
xcrun stapler staple "$DMG"
[[ $(spctl -a -t open --context context:primary-signature -v "$DMG" 2>&1) == *accepted* ]] \
  || fail "Gatekeeper refuse l'image disque."

shasum -a 256 "$DMG" | awk '{print $1}' > "$DMG.sha256"
echo "✔ App Store : Xcode › Window › Organizer › « Orlo $VERSION ($BUILD) » › Distribute App"
echo "✔ DMG       : $DMG"

if [[ ${1:-} == --publish ]]; then
  Tools/publish.sh "$VERSION" "$BUILD"
else
  echo "  Publication GitHub (lien Gumroad) : Tools/publish.sh"
fi
