#!/bin/bash
# Validates manifest.json and checks referenced files and known Chrome-to-Safari gaps.
# Runs offline on Linux or macOS without Xcode.
set -euo pipefail
# shellcheck source=ci/common.sh
. "$(dirname "$0")/common.sh"

ext_dir="$CI_EXTENSION_DIR"
manifest="$ext_dir/manifest.json"
if [ ! -f "$manifest" ]; then
  stop "Missing manifest.json" "Could not find $manifest. Set CI_EXTENSION_DIR (or the extension_dir workflow input) to the folder containing your built Chrome extension."
fi

mkdir -p "$CI_OUT_DIR"
audit_file="$CI_OUT_DIR/manifest-audit.txt"

python3 - "$ext_dir" "$manifest" "$audit_file" <<'PY'
import json
import os
import sys

ext_dir, manifest_path, audit_path = sys.argv[1:4]

try:
    with open(manifest_path, "r", encoding="utf-8") as f:
        data = json.load(f)
except Exception as exc:
    sys.exit(f"Invalid JSON in {manifest_path}: {exc}")

if not isinstance(data, dict):
    sys.exit(f"{manifest_path} must contain a JSON object.")

for required in ("manifest_version", "name", "version"):
    if required not in data or data[required] in (None, ""):
        sys.exit(f"Missing required key {required!r} in {manifest_path}")

mv = data["manifest_version"]
if mv not in (2, 3):
    sys.exit(f"Unsupported manifest_version {mv!r}; Safari supports Manifest V2 and V3.")

# Verify files referenced by manifest.json exist inside ext_dir.
referenced = []

def add_path(val):
    if isinstance(val, str) and val.strip():
        referenced.append(val)
    elif isinstance(val, list):
        for item in val:
            add_path(item)
    elif isinstance(val, dict):
        for item in val.values():
            add_path(item)

add_path(data.get("icons"))
for action_key in ("action", "browser_action", "page_action"):
    action = data.get(action_key)
    if isinstance(action, dict):
        add_path(action.get("default_popup"))
        add_path(action.get("default_icon"))

bg = data.get("background")
if isinstance(bg, dict):
    add_path(bg.get("service_worker"))
    add_path(bg.get("scripts"))
    add_path(bg.get("page"))

for cs in data.get("content_scripts", []) or []:
    if isinstance(cs, dict):
        add_path(cs.get("js"))
        add_path(cs.get("css"))

add_path(data.get("options_page"))
opt_ui = data.get("options_ui")
if isinstance(opt_ui, dict):
    add_path(opt_ui.get("page"))
add_path(data.get("devtools_page"))

missing_files = []
ext_real = os.path.realpath(ext_dir)
for rel in referenced:
    clean = rel.split("?", 1)[0].split("#", 1)[0].lstrip("/")
    target = os.path.realpath(os.path.join(ext_dir, clean))
    if not target.startswith(ext_real + os.sep) or not os.path.isfile(target):
        missing_files.append(rel)

if missing_files:
    sys.exit("Referenced files missing from extension directory: " + ", ".join(sorted(set(missing_files))))

# Static Chrome-to-Safari compatibility check (based on Apple docs + MDN, Dec 2026).
unsupported_all = []
ios_omissions = []
notes = []

UNSUPPORTED_KEYS = {
    "side_panel": "side_panel (chrome.sidePanel) is not supported in Safari.",
    "update_url": "update_url is ignored in Safari; App Store updates replace it.",
    "omnibox": "omnibox is not supported in Safari.",
    "oauth2": "oauth2 / chrome.identity is not supported in Safari; start OAuth in a new tab instead.",
}
for key, msg in UNSUPPORTED_KEYS.items():
    if key in data:
        unsupported_all.append(f"manifest key '{key}': {msg}")

if isinstance(bg, dict) and bg.get("persistent") is True:
    ios_omissions.append("background.persistent is true: iOS Safari requires non-persistent background scripts or a Manifest V3 service_worker.")

ext_conn = data.get("externally_connectable")
if isinstance(ext_conn, dict) and ext_conn.get("ids"):
    unsupported_all.append("externally_connectable.ids is not supported in Safari (Safari supports externally_connectable.matches only).")

if "devtools_page" in data:
    ios_omissions.append("devtools_page is not supported on iOS Safari (macOS only).")

perms = set()
for field in ("permissions", "optional_permissions"):
    val = data.get(field)
    if isinstance(val, list):
        perms.update(str(p) for p in val)

UNSUPPORTED_PERMS = {
    "webRequestBlocking": "Use declarativeNetRequest instead.",
    "identity": "Start OAuth flows in a new browser tab instead.",
    "sidePanel": "Not supported in Safari.",
    "notifications": "Not supported in Safari.",
    "downloads": "Not supported in Safari.",
    "history": "Not supported in Safari.",
    "bookmarks": "Not supported in Safari.",
    "proxy": "Not supported in Safari.",
    "privacy": "Not supported in Safari.",
    "browsingData": "Not supported in Safari.",
    "management": "Not supported in Safari.",
    "sessions": "Not supported in Safari.",
    "search": "Not supported in Safari.",
    "topSites": "Not supported in Safari.",
}
for perm in sorted(UNSUPPORTED_PERMS):
    if perm in perms:
        unsupported_all.append(f"permission '{perm}': {UNSUPPORTED_PERMS[perm]}")

for perm in ("contextMenus", "menus"):
    if perm in perms:
        ios_omissions.append(f"permission '{perm}': supported on macOS Safari, not on iOS Safari.")

if "storage" in perms:
    notes.append("permission 'storage': storage.local works; storage.sync stores locally in Safari without syncing across devices.")
if "offscreen" in perms:
    notes.append("permission 'offscreen': supported starting in Safari 27.3.")
if "webRequest" in perms:
    notes.append("permission 'webRequest': non-blocking only; Apple's compatibility guide still lists it as macOS-only while MDN marks Safari 18+ on macOS and iOS, so test on iOS.")

lines = [
    f"Extension: {data['name']} v{data['version']} (Manifest V{mv})",
    f"Checked referenced files: {len(set(referenced))} found, 0 missing",
]
if unsupported_all:
    lines.append("")
    lines.append("Unsupported in Safari (macOS and iOS):")
    for item in unsupported_all:
        lines.append(f"  - {item}")
if ios_omissions:
    lines.append("")
    lines.append("Not supported on iOS Safari:")
    for item in ios_omissions:
        lines.append(f"  - {item}")
if not unsupported_all and not ios_omissions:
    lines.append("Static Safari manifest check: no known unsupported manifest keys or permissions found.")
if notes:
    lines.append("")
    lines.append("Notes:")
    for item in notes:
        lines.append(f"  - {item}")

report = "\n".join(lines) + "\n"
with open(audit_path, "w", encoding="utf-8") as f:
    f.write(report)
sys.stdout.write(report)
PY

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    printf '### Manifest check (`%s`)\n\n```text\n' "$manifest"
    cat "$audit_file"
    printf '```\n\n'
  } >> "$GITHUB_STEP_SUMMARY"
fi
