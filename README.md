# How do I turn my Chrome extension into a Safari extension without a Mac?

For a plain JavaScript, HTML, and CSS extension, Apple's [Safari Web Extension Packager in App Store Connect](https://developer.apple.com/documentation/safariservices/packaging-and-distributing-safari-web-extensions-with-app-store-connect) wraps a `.zip` of your extension into macOS and iOS apps right in your browser. It needs no Mac, no Xcode, and no CI pipeline, and it uses the 25 monthly Xcode Cloud hours included in Apple's US$99/year Developer Program.

This template adds what App Store Connect does not give you: a free public GitHub Actions workflow on `xcode-27` with no Apple account required. It checks `manifest.json` for Chrome-to-Safari gaps, runs `xcrun safari-web-extension-packager` and prints what Safari flags, compiles the macOS and iOS Simulator apps unsigned, and uploads the self-contained Xcode project as a `.zip` for Git, native Swift code, or Developer ID distribution outside the Mac App Store.

We're [Roomier](https://roomier.dev), and we rent out Macs. If you need a real Safari window and Web Inspector to look for a fault, you can open both on a rented Mac mini M6, with its desktop in your browser. Xcode 27.3 and the iPhone simulator are on it, and nobody asks for your ID. It's [US$15 a day](https://roomier.dev/mac/order?for=day&from=github), US$59 a week or US$139 a month. [What it's good for](#when-you-need-real-safari-and-web-inspector)

## Start without renting a Mac

### Option 1: App Store Connect in your browser (plain web extensions, Apple Developer account)

If you already belong to the [Apple Developer Program](https://developer.apple.com/programs/) and need no custom Swift or Objective-C code:

1. In [App Store Connect](https://appstoreconnect.apple.com/), open **Apps**, click **+**, choose **New App**, pick **macOS**, **iOS**, or both, enter a reverse-DNS bundle ID and SKU, and click **Create** ([Add a new app](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/)).
2. Open **Users and Access** (under the **…** menu if hidden), pick the **Xcode Cloud** tab, select **Safari Web Extension Packager**, and click **Upload**.
3. Upload a `.zip` containing `manifest.json` and all scripts, HTML, CSS, and icon files. Safari 15.4+ supports Manifest V2 and Manifest V3.
4. Review reported exceptions against [Apple's browser compatibility guide](https://developer.apple.com/documentation/safariservices/assessing-your-safari-web-extension-s-browser-compatibility), test through [TestFlight](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/), and submit in your browser. The packaged iOS app also runs on iPadOS and visionOS.

### Option 2: This template on GitHub Actions (free on public repos, no Apple account)

1. Click **Use this template** on GitHub, choose **Public** so GitHub's standard `xcode-27` runner is free, and clone the repo on Windows or Linux.
2. Replace the files in `extension/` with your built Manifest V2 or V3 extension, then update your defaults in `.github/workflows/safari.yml` (or pass them under **Actions -> Safari Extension -> Run workflow**).
3. Push to `main`, read the Safari compatibility summary in the **Actions** log, and download the generated Xcode project (`.zip`) and unsigned app bundles.

### Copying this workflow into your own repo (Windows or Linux)

Copy `.github/workflows/safari.yml`, `ci/`, and `.gitattributes` (keeps LF line endings on `ci/*.sh` under Windows `core.autocrlf=true`) into your repo, then update these settings in `.github/workflows/safari.yml`:

- **`CI_EXTENSION_DIR` and `inputs.extension_dir.default`:** change `extension` to your built extension folder (such as `dist`, `build`, or `.output/chrome-mv3`). If your built files are not committed, add your build step (for example `npm ci && npm run build`) right before `ci/check-manifest.sh`.
- **`CI_APP_NAME` and `inputs.app_name.default`:** change `SafariExtStarter` to your extension's app name.
- **`CI_BUNDLE_ID` and `inputs.bundle_id.default`:** change `com.example.safariextstarter` to your own reverse-DNS bundle ID (for example `com.yourcompany.myextension`). Apple's packager assigns `<bundle-id>.Extension` to the embedded extension target.
- **`CI_PLATFORMS` and `inputs.platforms.default`:** leave `both`, or set `macos` or `ios`.
- **`branches: [main]`:** change `main` if your default branch has another name (such as `master`).

Stage the shell scripts with executable bits from Windows PowerShell, Git Bash, or Linux before committing, because Windows NTFS does not preserve POSIX file modes:

```sh
git add --chmod=+x ci/*.sh
```

## What comes out

Every push to `main` and every pull request runs two workflows with `permissions: contents: read` and no secrets. [The first run on GitHub's Mac](https://github.com/Meridian-15/safari-extension-without-a-mac/actions/runs/52649429963) took 2 minutes and 24 seconds on December 30, 2026: 24 s to convert the extension, 48 s for the Mac app, 49 s for the iPhone app.

| Workflow / Job | Runner | Artifact | What it gives you |
| --- | --- | --- | --- |
| `Safari Extension` / `package-and-build` | `xcode-27` | `safari-xcode-project` (`*-xcode-project.zip`, `packager-report.txt`, `manifest-audit.txt`) | Self-contained Xcode project (`--copy-resources`) plus every warning from `safari-web-extension-packager` and our manifest check. |
| `Safari Extension` / `package-and-build` | `xcode-27` | `safari-macos-unsigned-app` (`*-macos-unsigned.app.zip`) | Unsigned macOS `.app` with embedded Safari Web Extension `.appex`. |
| `Safari Extension` / `package-and-build` | `xcode-27` | `safari-ios-simulator-app` (`*-ios-simulator.app.zip`) | Unsigned iOS Simulator `.app` with embedded `.appex` (`generic/platform=iOS Simulator`). |
| `Scripts` / `selftest` | `ubuntu-slim` | None | Runs `ci/selftest.sh` to check shell syntax, starter manifest/icons, compatibility detection, and mocked conversion/build scripts. |

## Signing from Windows (no Mac required)

For a **pure web extension**, skip manual signing: App Store Connect's browser packager signs and builds your macOS and iOS apps on Apple's servers.

If you keep the **generated Xcode project** (for native Swift, `nativeMessaging`, App Groups, or manual CI archiving), register **two bundle IDs per platform** under [Apple Identifiers](https://developer.apple.com/account/resources/identifiers/add/bundleId) and create an **App Store Connect** profile for each under [Profiles](https://developer.apple.com/account/resources/profiles/add): the containing app (`<bundle-id>`) and the embedded extension (`<bundle-id>.Extension`).

To create an Apple Distribution certificate and `.p12` on Windows (Git Bash or WSL; `MSYS_NO_PATHCONV=1` stops Git Bash from rewriting `-subj`):

```sh
MSYS_NO_PATHCONV=1 openssl req -new -newkey rsa:2048 -nodes \
  -keyout app.key -out app.csr \
  -subj "/emailAddress=you@example.com/CN=Your Name/C=US"
```

Upload `app.csr` at [Apple Certificates](https://developer.apple.com/account/resources/certificates/add), choose **Apple Distribution**, download `distribution.cer`, and export a `.p12` with `-legacy` under OpenSSL 3 so macOS Keychain accepts it (omit `-legacy` on OpenSSL 1.1; see [OpenSSL 3 pkcs12 docs](https://docs.openssl.org/3.0/man1/openssl-pkcs12/)):

```sh
openssl x509 -inform der -in distribution.cer -out distribution.pem
openssl pkcs12 -export -legacy -inkey app.key -in distribution.pem -out certificate.p12
```

Never commit `app.key`. For automated App Store Connect uploads, create an API key (`.p8`) with the **App Manager** role under **Users and Access -> Integrations -> App Store Connect API**. Distributing a macOS extension **outside** the Mac App Store requires a **Developer ID Application** certificate and notarization (`xcrun notarytool`), which App Store Connect's browser packager does not support ([Distributing your Safari web extension](https://developer.apple.com/documentation/safariservices/distributing-your-safari-web-extension)).

## What goes wrong and why

| What fails | Why it happens and how to handle it | Source |
| --- | --- | --- |
| Extension packages cleanly, then misses features in Safari | Safari ignores unsupported manifest keys and JS APIs instead of refusing to install. `webRequestBlocking` (use `declarativeNetRequest`), `identity` (run OAuth in a new tab), `side_panel`, `update_url`, `notifications`, `downloads`, `history`, `bookmarks`, `proxy`, `privacy`, `browsingData`, `management`, `omnibox`, `sessions`, `search`, and `topSites` are unsupported; `storage.sync` stores locally only; iOS also omits `contextMenus`/`menus`, `devtools`, and `windows.create`/`remove`/`update`. Safari 27.3 added `offscreen`. `ci/check-manifest.sh` and `ci/convert.sh` flag these on every run. | [Apple compatibility guide](https://developer.apple.com/documentation/safariservices/assessing-your-safari-web-extension-s-browser-compatibility), [Safari 27.3 release notes](https://developer.apple.com/documentation/safari-release-notes/safari-27_3-release-notes), [MDN manifest table](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Browser_compatibility_for_manifest.json), [MDN JS API table](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Browser_support_for_JavaScript_APIs) |
| Older guides say `safari-web-extension-converter` | Apple renamed the tool to `safari-web-extension-packager`. On Xcode 27.3, `safari-web-extension-converter` remains a symlink to `safari-web-extension-packager`; this template calls `xcrun safari-web-extension-packager` directly. | [Packaging a Web Extension for Safari](https://developer.apple.com/documentation/safariservices/packaging-a-web-extension-for-safari) |
| Downloaded Xcode project has broken file links | Without `--copy-resources`, the packager links to your original extension folder by path instead of copying files in. `ci/convert.sh` passes `--copy-resources` so the zipped project is self-contained. | [Packaging a Web Extension for Safari](https://developer.apple.com/documentation/safariservices/packaging-a-web-extension-for-safari) |
| Unsigned macOS extension does not show up in Safari | Turn on **Show features for web developers** under **Safari -> Settings -> Advanced**, check **Allow unsigned extensions** under **Developer**, and launch the built `.app` once (or use **Add Temporary Extension...** on a raw folder or zip). Run `pluginkit -mAvvv -p com.apple.Safari.web-extension` to check what Safari sees. | [Running your Safari web extension](https://developer.apple.com/documentation/safariservices/running-your-safari-web-extension), [Troubleshooting your Safari web extension](https://developer.apple.com/documentation/safariservices/troubleshooting-your-safari-web-extension) |
| Trying to test extension JS with XCTest | XCTest only tests native Swift or Objective-C code in the container app, not extension JavaScript APIs or Safari UI. Debug JS in real Safari with Web Inspector. | [Creating a Safari web extension](https://developer.apple.com/documentation/safariservices/creating-a-safari-web-extension) |
| `xcode-27` runner ships Xcode 27.3 as Release Candidate | As of December 30, 2026, `xcode-27` ships finished Xcode 27.2 alongside `Xcode_27.3_Release_Candidate.app`. `ci/xcode.sh 27` picks the newest finished Xcode 27 today (27.2) and switches to 27.3 once GitHub promotes it. | [GitHub `xcode-27` image README](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md) |

## What costs what

- **GitHub Actions (this template):** Free on standard runners (`xcode-27` and `ubuntu-slim`) in **public repositories** ([GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)). In **private repositories**, standard macOS runners cost **US$0.062 per minute** (`ubuntu-slim` is US$0.002 per minute), rounded up to whole minutes ([runner pricing](https://docs.github.com/en/billing/reference/actions-runner-pricing)), using your monthly included allowance first (US$12 on Free, about 193 macOS minutes).
- **Apple Developer Program:** **US$99 a year** ([Apple Developer Program](https://developer.apple.com/programs/)), including **25 compute hours a month** of [Xcode Cloud](https://developer.apple.com/xcode-cloud/) used by App Store Connect's packager, plus TestFlight and App Store distribution.

## When you need real Safari and Web Inspector

GitHub Actions and App Store Connect package and compile your extension, but neither gives you a live Safari window or Web Inspector to debug WebKit CSS, content scripts, popups, or service-worker bugs. We're [Roomier](https://roomier.dev/docs/macs), and we rent a whole 16 GB Mac mini M6 in Calgary (12 cores, 245 GB of disk with 130 GB free, macOS 27) with Xcode 27.3 and the iPhone simulator already on it, no ID check, and the macOS desktop in your browser.

`npx -y roomier up` is for Expo, React Native, Flutter, Capacitor, Tauri, Electron, and plain Xcode projects, not a raw browser extension folder before conversion, so connect over `npx -y roomier ssh` or the browser desktop (standard user by default, no `sudo` needed; administrator rights are available if you say so when you order, same price, with less memory). It costs US$139 a month and you can leave on any day and [pay only for the days you had it](https://roomier.dev/mac/order?for=month&from=github), or take [a day (US$15)](https://roomier.dev/mac/order?for=day&from=github) or a week (US$59) that ends by itself.

## Pinned versions and what was checked

Checked December 30, 2026:

- **GitHub runner `xcode-27`:** macOS 27.0.1, finished Xcode 27.2 alongside `Xcode_27.3_Release_Candidate.app` ([image README](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md))
- **GitHub Actions:** `actions/checkout@v7.0.1`, `actions/upload-artifact@v7.0.2`
- **Starter extension:** Manifest V3 (`extension/manifest.json`, `background.js`, `content.js`, `popup.html`, `popup.js`, 48x48 and 128x128 PNG icons)

Verification status:

- **Checked offline (`ci/selftest.sh`):** `bash -n` on all 7 scripts, starter manifest and PNG icon sizes, Chrome-only key/permission and missing-file checks, `ci/xcode.sh 27` Release Candidate skipping, mocked `ci/convert.sh` / `ci/build-macos.sh` / `ci/build-ios.sh` (including multi-line warning capture, platform-named apps, and single-platform skips), workflow permissions/pinned actions, and `.gitattributes` LF rules.
- **Run on a Mac mini M6 (Xcode 27.3, December 30, 2026, outside GitHub Actions):** `xcrun safari-web-extension-packager` (5 s), unsigned macOS app + `.appex` build (11 s), and unsigned iOS Simulator app + `.appex` build (9 s), 6 of 6 checks passing in 34 s.
- **Run on GitHub's Mac:** all three builds and their files, with Xcode 27.2 on `xcode-27` ([run](https://github.com/Meridian-15/safari-extension-without-a-mac/actions/runs/52649429963)).
- **Not tried:** clicking through App Store Connect's live browser packager UI, real Apple code signing and Windows OpenSSL `.p12` export against an Apple `.cer`, opening the unsigned `.app` inside real Safari or the iOS Simulator, and live single-platform (`--macos-only` / `--ios-only`) packager runs.

---

Made by [Roomier](https://roomier.dev), Meridian 15 Ltd., Calgary, Canada. Questions or corrections: hello@roomier.dev.

[MIT License](LICENSE). Not affiliated with Apple, Google, or GitHub. Apple, Safari, Xcode, TestFlight, iPhone, iPad, visionOS, and macOS are trademarks of Apple Inc. Chrome is a trademark of Google LLC. GitHub is a trademark of GitHub, Inc.
