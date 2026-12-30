#!/bin/bash
# Converts the Chrome extension folder into a Safari Xcode project using
# `xcrun safari-web-extension-packager`, prints every unsupported/warning line,
# and archives the generated Xcode project as a downloadable zip.
set -euo pipefail
# shellcheck source=ci/common.sh
. "$(dirname "$0")/common.sh"

validate_platforms

if [ ! -f "$CI_EXTENSION_DIR/manifest.json" ]; then
  stop "Missing extension manifest" "Could not find $CI_EXTENSION_DIR/manifest.json."
fi

if [ -z "$CI_APP_NAME" ]; then
  stop "Missing CI_APP_NAME" "Set CI_APP_NAME (or the app_name workflow input) to a non-empty app name."
fi

if ! printf '%s' "$CI_BUNDLE_ID" | grep -Eq '^[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$'; then
  stop "Invalid bundle identifier: $CI_BUNDLE_ID" "Use reverse-DNS format such as com.example.myextension."
fi

proj_root="$CI_WORK_DIR/project"
rm -rf "$proj_root"
mkdir -p "$proj_root" "$CI_OUT_DIR"

args=(
  "$CI_EXTENSION_DIR"
  --project-location "$proj_root"
  --app-name "$CI_APP_NAME"
  --bundle-identifier "$CI_BUNDLE_ID"
  --swift
  --copy-resources
  --no-open
  --no-prompt
  --force
)

case "$CI_PLATFORMS" in
  macos) args+=(--macos-only) ;;
  ios)   args+=(--ios-only) ;;
  both)  ;;
esac

report="$CI_OUT_DIR/packager-report.txt"
echo "=== Running xcrun safari-web-extension-packager ==="
echo "Extension: $CI_EXTENSION_DIR"
echo "App name:  $CI_APP_NAME"
echo "Bundle ID: $CI_BUNDLE_ID"
echo "Platforms: $CI_PLATFORMS"

set +e
xcrun safari-web-extension-packager "${args[@]}" > "$report" 2>&1
rc=$?
set -e

cat "$report"
if [ "$rc" -ne 0 ]; then
  stop "safari-web-extension-packager failed (exit $rc)" "Review the packager output above and fix any manifest.json errors."
fi

warnings="$(python3 - "$report" <<'PY'
import re, sys

pattern = re.compile(r"warning|not supported|unsupported|skipped|ignored|cannot|error", re.I)
with open(sys.argv[1], "r", encoding="utf-8", errors="replace") as f:
    lines = f.read().splitlines()

out = []
in_block = False
for line in lines:
    if pattern.search(line):
        out.append(line)
        in_block = line.rstrip().endswith(":")
    elif in_block and line and (line[0] in (" ", "\t")):
        out.append(line)
    else:
        in_block = False

if out:
    sys.stdout.write("\n".join(out))
PY
)"
echo ""
echo "=== What Safari's packager flagged ==="
if [ -n "$warnings" ]; then
  printf '%s\n' "$warnings"
else
  echo "No unsupported manifest keys or warnings reported by safari-web-extension-packager."
fi

proj="$(find_xcodeproj "$proj_root" || true)"
if [ -z "$proj" ] || [ ! -d "$proj" ]; then
  stop "Xcode project was not created" "Expected a .xcodeproj bundle under $proj_root."
fi

echo ""
echo "=== Generated Xcode project ==="
echo "Project: $proj"
xcodebuild -list -project "$proj"

proj_dir="$(dirname "$proj")"
slug="$(slugify "$CI_APP_NAME")"
out_zip="$CI_OUT_DIR/${slug}-xcode-project.zip"
zip_dir "$proj_dir" "$out_zip"
ls -lh "$out_zip"

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    printf '### Safari Web Extension Packager (`%s`)\n\n' "$CI_APP_NAME"
    printf -- '- Bundle ID: `%s`\n' "$CI_BUNDLE_ID"
    printf -- '- Platforms: `%s`\n' "$CI_PLATFORMS"
    printf -- '- Xcode project archive: `%s`\n\n' "$(basename "$out_zip")"
    if [ -n "$warnings" ]; then
      printf '**Warnings / unsupported items reported by `safari-web-extension-packager`:**\n\n```text\n%s\n```\n\n' "$warnings"
    else
      printf 'No unsupported manifest keys or warnings reported by `safari-web-extension-packager`.\n\n'
    fi
  } >> "$GITHUB_STEP_SUMMARY"
fi
