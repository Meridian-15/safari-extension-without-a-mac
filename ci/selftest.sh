#!/bin/bash
# Fast offline checks for scripts, starter extension manifest/icons, compatibility
# detection, Xcode 27 selection, mocked conversion + unsigned builds, and workflows.
# Needs no real Xcode build and no Apple account. Runs on Linux or macOS.
set -euo pipefail

cd "$(dirname "$0")/.."
passed=0

ok() {
  passed=$((passed + 1))
  printf 'PASS: %s\n' "$1"
}

fail() {
  printf 'FAIL: %s\n' "$1" >&2
  exit 1
}

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# 1. Shell syntax check on every script.
for s in ci/*.sh; do
  bash -n "$s" || fail "bash -n $s"
done
ok "bash -n on all ci/*.sh scripts"

# 2. Starter extension icons are valid PNGs matching manifest sizes, and manifest check passes cleanly.
python3 - <<'PY'
import json, struct

with open("extension/manifest.json", "r", encoding="utf-8") as f:
    m = json.load(f)
assert m["manifest_version"] == 3, m["manifest_version"]
for size_str, rel in m["icons"].items():
    expected = int(size_str)
    with open(f"extension/{rel}", "rb") as img:
        header = img.read(24)
    assert header[:8] == b"\x89PNG\r\n\x1a\n", f"{rel} is not a PNG"
    w, h = struct.unpack(">II", header[16:24])
    assert (w, h) == (expected, expected), f"{rel} is {w}x{h}, expected {expected}x{expected}"
PY

audit_out="$(CI_OUT_DIR="$tmp/clean-out" bash ci/check-manifest.sh)"
case "$audit_out" in
  *"no known unsupported manifest keys or permissions found"*) ;;
  *) fail "Starter extension unexpectedly flagged unsupported keys: $audit_out" ;;
esac
ok "Starter MV3 extension manifest and PNG icons validated cleanly"

# 3. Manifest checker catches unsupported Chrome keys, iOS omissions, and missing files.
mkdir -p "$tmp/bad-ext"
cat > "$tmp/bad-ext/manifest.json" <<'JSON'
{
  "manifest_version": 3,
  "name": "Chrome Heavy",
  "version": "1.0.0",
  "update_url": "https://clients2.google.com/service/update2/crx",
  "side_panel": {"default_path": "panel.html"},
  "devtools_page": "devtools.html",
  "externally_connectable": {"ids": ["aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"]},
  "background": {"service_worker": "bg.js", "persistent": true},
  "permissions": ["webRequestBlocking", "identity", "contextMenus", "storage", "offscreen"]
}
JSON
touch "$tmp/bad-ext/bg.js" "$tmp/bad-ext/devtools.html"

bad_out="$(CI_EXTENSION_DIR="$tmp/bad-ext" CI_OUT_DIR="$tmp/bad-out" bash ci/check-manifest.sh)"
for needle in "side_panel" "update_url" "webRequestBlocking" "identity" "contextMenus" "devtools_page" "externally_connectable.ids" "background.persistent" "offscreen"; do
  case "$bad_out" in
    *"$needle"*) ;;
    *) fail "ci/check-manifest.sh missed '$needle' in output: $bad_out" ;;
  esac
done

rm -f "$tmp/bad-ext/bg.js"
if CI_EXTENSION_DIR="$tmp/bad-ext" CI_OUT_DIR="$tmp/bad-out2" bash ci/check-manifest.sh >/dev/null 2>&1; then
  fail "ci/check-manifest.sh should fail when background.service_worker file is missing"
fi
ok "ci/check-manifest.sh flags Safari-unsupported Chrome keys and missing files"

# 4. macOS-specific Xcode picker test (skips Release Candidate and selects finished 27.2).
if command -v plutil >/dev/null 2>&1; then
  xc_dir="$tmp/apps"
  make_xcode() {
    local name="$1" ver="$2"
    mkdir -p "$xc_dir/$name/Contents/Developer"
    cat > "$xc_dir/$name/Contents/version.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict><key>CFBundleShortVersionString</key><string>$ver</string></dict></plist>
PLIST
  }
  make_xcode "Xcode_27.1.app" "27.1"
  make_xcode "Xcode_27.2.app" "27.2"
  make_xcode "Xcode_27.3_Release_Candidate.app" "27.3"
  ln -s "$xc_dir/Xcode_27.3_Release_Candidate.app" "$xc_dir/Xcode_27.3.app"

  picked="$(CI_APPLICATIONS="$xc_dir" bash ci/xcode.sh 27)"
  case "$picked" in
    *"Selected Xcode 27.2"*) ;;
    *) fail "ci/xcode.sh 27 did not skip RC and pick 27.2: $picked" ;;
  esac

  if CI_APPLICATIONS="$xc_dir" bash ci/xcode.sh 28 >/dev/null 2>&1; then
    fail "ci/xcode.sh 28 should fail when Xcode 28 is absent"
  fi
  ok "ci/xcode.sh skips Release Candidate symlink and picks finished 27.2"
fi

# 5. Mocked end-to-end test of ci/convert.sh, ci/build-macos.sh, and ci/build-ios.sh
#    including spaced app names, packager warning capture, and single-platform skips.
mockbin="$tmp/mockbin"
mkdir -p "$mockbin"

cat > "$mockbin/xcrun" <<'MOCK'
#!/bin/bash
set -euo pipefail
tool="$1"
shift
[ "$tool" = "safari-web-extension-packager" ] || { echo "unexpected xcrun tool: $tool" >&2; exit 1; }
proj_loc="" app_name="" has_copy=0 has_no_open=0 has_no_prompt=0 has_swift=0
while [ "$#" -gt 0 ]; do
  case "$1" in
    --project-location) proj_loc="$2"; shift 2 ;;
    --app-name) app_name="$2"; shift 2 ;;
    --bundle-identifier) shift 2 ;;
    --copy-resources) has_copy=1; shift ;;
    --no-open) has_no_open=1; shift ;;
    --no-prompt) has_no_prompt=1; shift ;;
    --swift) has_swift=1; shift ;;
    --macos-only|--ios-only|--force) shift ;;
    *) shift ;;
  esac
done
[ "$has_copy" -eq 1 ] && [ "$has_no_open" -eq 1 ] && [ "$has_no_prompt" -eq 1 ] && [ "$has_swift" -eq 1 ] || {
  echo "missing required packager flags" >&2; exit 1;
}
mkdir -p "$proj_loc/$app_name/$app_name.xcodeproj"
echo "// mock pbxproj" > "$proj_loc/$app_name/$app_name.xcodeproj/project.pbxproj"
echo "Xcode Project Location: $proj_loc/$app_name"
echo "Warning: The following keys in your manifest.json are not supported by your current version of Safari:"
printf '\tside_panel\n\tupdate_url\n'
MOCK

cat > "$mockbin/xcodebuild" <<'MOCK'
#!/bin/bash
set -euo pipefail
proj="" scheme="" derived="" dest="" is_list=0 is_json=0
for arg in "$@"; do
  case "$arg" in
    -list) is_list=1 ;;
    -json) is_json=1 ;;
  esac
done
while [ "$#" -gt 0 ]; do
  case "$1" in
    -project) proj="$2"; shift 2 ;;
    -scheme) scheme="$2"; shift 2 ;;
    -derivedDataPath) derived="$2"; shift 2 ;;
    -destination) dest="$2"; shift 2 ;;
    *) shift ;;
  esac
done
app_name="$(basename "$proj" .xcodeproj)"
if [ "$is_list" -eq 1 ]; then
  if [ "$is_json" -eq 1 ]; then
    printf '{"project":{"name":"%s","schemes":["%s (iOS)","%s (macOS)"]}}\n' "$app_name" "$app_name" "$app_name"
  else
    printf 'Information about project "%s":\n    Schemes:\n        %s (iOS)\n        %s (macOS)\n' "$app_name" "$app_name" "$app_name"
  fi
  exit 0
fi
if [ -n "$dest" ]; then
  [ "$dest" = "generic/platform=iOS Simulator" ] || { echo "unexpected destination: $dest" >&2; exit 1; }
  case "$scheme" in *"(iOS)") ;; *) echo "wrong iOS scheme: $scheme" >&2; exit 1 ;; esac
  app_dir="$derived/Build/Products/Debug-iphonesimulator/$app_name.app"
  mkdir -p "$app_dir/PlugIns/$app_name Extension.appex"
else
  case "$scheme" in *"(macOS)") ;; *) echo "wrong macOS scheme: $scheme" >&2; exit 1 ;; esac
  app_dir="$derived/Build/Products/Debug/$app_name.app"
  mkdir -p "$app_dir/Contents/PlugIns/$app_name Extension.appex"
fi
echo "BUILD SUCCEEDED"
MOCK
chmod +x "$mockbin/xcrun" "$mockbin/xcodebuild"

summary_file="$tmp/summary.md"
PATH="$mockbin:$PATH" \
  CI_APP_NAME="macOS Helper" \
  CI_BUNDLE_ID="com.example.macoshelper" \
  CI_OUT_DIR="$tmp/out" \
  CI_WORK_DIR="$tmp/out/work" \
  GITHUB_STEP_SUMMARY="$summary_file" \
  bash -c 'ci/convert.sh && ci/build-macos.sh && ci/build-ios.sh' >/dev/null

[ -s "$tmp/out/macos-helper-xcode-project.zip" ] || fail "missing zipped Xcode project"
[ -s "$tmp/out/macos-helper-macos-unsigned.app.zip" ] || fail "missing macOS unsigned app zip"
[ -s "$tmp/out/macos-helper-ios-simulator.app.zip" ] || fail "missing iOS Simulator app zip"
grep -q "side_panel" "$tmp/out/packager-report.txt" || fail "packager warning missing from packager-report.txt"
grep -q "side_panel" "$summary_file" || fail "indented packager warning key side_panel missing from GITHUB_STEP_SUMMARY"
grep -q "update_url" "$summary_file" || fail "indented packager warning key update_url missing from GITHUB_STEP_SUMMARY"

# Single-platform skips work cleanly.
skip_ios="$(CI_PLATFORMS=macos bash ci/build-ios.sh)"
case "$skip_ios" in *"Skipping iOS build"*) ;; *) fail "CI_PLATFORMS=macos did not skip iOS build" ;; esac
skip_mac="$(CI_PLATFORMS=ios bash ci/build-macos.sh)"
case "$skip_mac" in *"Skipping macOS build"*) ;; *) fail "CI_PLATFORMS=ios did not skip macOS build" ;; esac
ok "Mocked convert, multi-line warning capture, platform-named apps, and macOS/iOS unsigned builds"

# 6. Workflows are valid, pin versions, use minimal permissions, enforce LF on scripts, and reference executable scripts.
python3 - <<'PY'
import os, re, stat

with open(".gitattributes", "r", encoding="utf-8") as f:
    attrs = f.read()
assert "*.sh text eol=lf" in attrs, ".gitattributes missing LF rule for *.sh"

for wf in (".github/workflows/safari.yml", ".github/workflows/scripts.yml"):
    with open(wf, "r", encoding="utf-8") as f:
        text = f.read()
    assert "permissions:\n  contents: read" in text, f"{wf} missing minimal contents: read permission"
    assert "actions/checkout@v7.0.1" in text, f"{wf} missing pinned actions/checkout@v7.0.1"
    for match in re.findall(r"\bci/[a-z0-9_-]+\.sh\b", text):
        assert os.path.isfile(match), f"Workflow {wf} references missing script {match}"
        mode = os.stat(match).st_mode
        assert bool(mode & stat.S_IXUSR), f"Script {match} is not executable"
PY
ok "Workflow permissions, pinned actions, LF .gitattributes, and executable script references"

echo "All $passed offline checks passed."
