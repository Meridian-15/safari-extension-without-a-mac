#!/bin/bash
# Builds the generated macOS containing app and embedded Safari Web Extension unsigned.
set -euo pipefail
# shellcheck source=ci/common.sh
. "$(dirname "$0")/common.sh"

validate_platforms
if [ "$CI_PLATFORMS" = "ios" ]; then
  echo "Skipping macOS build because CI_PLATFORMS=ios."
  exit 0
fi

proj="$(find_xcodeproj || true)"
if [ -z "$proj" ] || [ ! -d "$proj" ]; then
  stop "Missing generated Xcode project" "Run ci/convert.sh before ci/build-macos.sh."
fi

scheme="$(pick_scheme "$proj" macos)"
derived="$CI_WORK_DIR/derived-macos"
rm -rf "$derived"

echo "=== Building macOS app unsigned ($scheme, $CI_CONFIGURATION) ==="
xcodebuild \
  -project "$proj" \
  -scheme "$scheme" \
  -configuration "$CI_CONFIGURATION" \
  -derivedDataPath "$derived" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  DEVELOPMENT_TEAM="" \
  build

app="$(find "$derived/Build/Products" -maxdepth 3 -type d -name '*.app' | sort | head -n 1 || true)"
if [ -z "$app" ] || [ ! -d "$app" ]; then
  stop "macOS .app bundle was not created" "Expected a .app bundle under $derived/Build/Products."
fi

appex="$(find "$app" -type d -name '*.appex' | sort | head -n 1 || true)"
if [ -z "$appex" ] || [ ! -d "$appex" ]; then
  stop "Embedded macOS .appex extension was not found" "Expected a Safari Web Extension .appex inside $app."
fi

slug="$(slugify "$CI_APP_NAME")"
out_zip="$CI_OUT_DIR/${slug}-macos-unsigned.app.zip"
zip_dir "$app" "$out_zip"
ls -lh "$out_zip"
echo "Verified macOS app: $app"
echo "Verified embedded extension: $appex"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    printf '### macOS unsigned build\n\n'
    printf -- '- Scheme: `%s` (`%s`)\n' "$scheme" "$CI_CONFIGURATION"
    printf -- '- Embedded extension: `%s`\n' "$(basename "$appex")"
    printf -- '- Artifact: `safari-macos-unsigned-app` (`%s`)\n\n' "$(basename "$out_zip")"
  } >> "$GITHUB_STEP_SUMMARY"
fi
