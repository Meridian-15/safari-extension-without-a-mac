# shellcheck shell=bash disable=SC2034
# Shared helpers for Safari Web Extension CI scripts. Works with macOS bash 3.2 and Linux bash.

CI_EXTENSION_DIR="${CI_EXTENSION_DIR:-extension}"
CI_APP_NAME="${CI_APP_NAME:-SafariExtStarter}"
CI_BUNDLE_ID="${CI_BUNDLE_ID:-com.example.safariextstarter}"
CI_PLATFORMS="${CI_PLATFORMS:-both}"
CI_CONFIGURATION="${CI_CONFIGURATION:-Debug}"
CI_OUT_DIR="${CI_OUT_DIR:-ci-out}"
CI_WORK_DIR="${CI_WORK_DIR:-$CI_OUT_DIR/work}"

stop() {
  local title="$1" text="$2"
  echo "::error title=$title::${text%%$'\n'*}"
  printf '\n%s\n\n%s\n' "$title" "$text" >&2
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    printf '### %s\n\n%s\n' "$title" "$text" >> "$GITHUB_STEP_SUMMARY"
  fi
  exit 1
}

tell() {
  if [ -n "${GITHUB_ENV:-}" ]; then
    echo "$1=$2" >> "$GITHUB_ENV"
  else
    echo "$1=$2"
  fi
}

slugify() {
  local slug
  slug="$(printf '%s' "$1" | tr '[:upper:] ' '[:lower:]-' | tr -cd 'a-z0-9_-' | sed -e 's/-\{2,\}/-/g' -e 's/^-//' -e 's/-$//')"
  printf '%s' "${slug:-safari-extension}"
}

validate_platforms() {
  case "$CI_PLATFORMS" in
    both|macos|ios) ;;
    *) stop "Invalid CI_PLATFORMS: $CI_PLATFORMS" "Set CI_PLATFORMS to both, macos, or ios." ;;
  esac
}

find_xcodeproj() {
  local root="${1:-$CI_WORK_DIR/project}"
  if [ ! -d "$root" ]; then
    return 1
  fi
  find "$root" -maxdepth 3 -type d -name '*.xcodeproj' | sort | head -n 1
}

pick_scheme() {
  local proj="$1" platform="$2"
  xcodebuild -list -json -project "$proj" | python3 -c '
import json, sys

platform = sys.argv[1].lower()
data = json.load(sys.stdin)
schemes = data.get("project", {}).get("schemes", [])
if not schemes:
    sys.exit("No schemes found in Xcode project")

for scheme in schemes:
    if scheme.lower().endswith(f"({platform})"):
        sys.stdout.write(scheme)
        sys.exit(0)

for scheme in schemes:
    if platform in scheme.lower():
        sys.stdout.write(scheme)
        sys.exit(0)

if len(schemes) == 1:
    sys.stdout.write(schemes[0])
    sys.exit(0)

joined = ", ".join(schemes)
sys.exit(f"Could not find a {platform} scheme in: {joined}")
' "$platform"
}

zip_dir() {
  local src="$1" dest="$2"
  rm -f "$dest"
  mkdir -p "$(dirname "$dest")"
  if command -v ditto >/dev/null 2>&1; then
    ditto -c -k --keepParent "$src" "$dest"
  else
    local parent base abs_dest
    parent="$(cd "$(dirname "$src")" && pwd -P)"
    base="$(basename "$src")"
    abs_dest="$(cd "$(dirname "$dest")" && pwd -P)/$(basename "$dest")"
    (cd "$parent" && zip -ryq "$abs_dest" "$base")
  fi
}
