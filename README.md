# How do I turn my Chrome extension into a Safari extension without a Mac?

If your Chrome extension is plain JavaScript, HTML, and CSS with no native Swift or Objective-C code, you don't even need a CI pipeline to package it: Apple's [Safari Web Extension Packager in App Store Connect](https://developer.apple.com/documentation/safariservices/packaging-and-distributing-safari-web-extensions-with-app-store-connect) wraps a `.zip` of your extension into macOS and iOS apps right in your browser (using the 25 monthly Xcode Cloud hours included in the US$99/year Apple Developer Program).

This repository adds what App Store Connect's browser packager does not give you: a free public GitHub Actions workflow on `xcode-27` that needs **no Apple account**, checks your `manifest.json` for Chrome-to-Safari gaps, runs `xcrun safari-web-extension-packager` and prints what Safari doesn't support, compiles both the macOS app and the iOS Simulator app unsigned, and saves the generated Xcode project as a downloadable `.zip` so you can keep it in Git, add native Swift code (`nativeMessaging`, App Groups), or sign with Developer ID outside the Mac App Store.

## Start with the free way

### Option 1: App Store Connect in your browser (plain web extensions, Apple Developer account)

If you already pay US$99/year for the [Apple Developer Program](https://developer.apple.com/programs/) and your extension needs no custom Swift code:

1. In [App Store Connect](https://appstoreconnect.apple.com/), open **Apps**, click **+**, choose **New App**, pick **macOS**, **iOS**, or both, enter a reverse-DNS bundle ID and SKU, and create the record ([Add a new app](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/)).
2. Open **Users and Access**, choose the **Xcode Cloud** tab, select **Safari Web Extension Packager**, and click **Upload**.
3. Upload a `.zip` containing your `manifest.json` and all scripts, HTML, CSS, and icon files. Safari 15.4+ supports both Manifest V2 and Manifest V3.
4. Review any reported compatibility exceptions against [Apple's browser compatibility guide](https://developer.apple.com/documentation/safariservices/assessing-your-safari-web-extension-s-browser-compatibility).
5. Test the packaged build on your devices through [TestFlight](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/) and submit to the App Store in the browser. The packaged iOS app and extension also run on iPadOS and visionOS.

### Option 2: This template on GitHub Actions (no Apple account, free on public repos)

1. **Create your repository from this template.** Click **Use this template** on GitHub, choose **Public** so GitHub's standard `xcode-27` macOS runner is free, and clone it on Windows or Linux.
2. **Drop in your Chrome extension.** Replace the files in `extension/` with your built Manifest V2 or V3 extension (including `manifest.json` and all referenced scripts, HTML, CSS, and icons). To use a different folder, app name, bundle ID, or platform (`both`, `macos`, `ios`), edit the defaults in `.github/workflows/safari.yml` or pass them under **Actions -> Safari Extension -> Run workflow**.
3. **Push to `main` and download the outputs.** Open the **Actions** tab, read the Safari compatibility summary in the workflow log, and download the generated Xcode project (`.zip`) and unsigned macOS and iOS Simulator app bundles.

### Adding this workflow to an existing Chrome extension repo

Copy `.github/workflows/safari.yml` and `ci/` into your repository, point `CI_EXTENSION_DIR` at your built extension folder (add your `npm ci && npm run build` step before `ci/check-manifest.sh` if your extension uses Vite, Webpack, WXT, or Plasmo), and mark the scripts executable from Windows PowerShell, Git Bash, or Linux before committing:

```sh
git add --chmod=+x ci/*.sh
```

## What comes out

Every push to `main` and every pull request runs two workflows with `permissions: contents: read` and no secrets. Live GitHub Actions execution on `xcode-27` is **pending the first run**. The exact `xcrun safari-web-extension-packager` and unsigned `xcodebuild` commands were run on a Mac mini M6 with Xcode 27.3 on December 30, 2026: 5 seconds converting the Manifest V3 starter extension, 11 seconds building the macOS app, and 9 seconds building the iOS Simulator app (34 seconds across 6 verification steps).

| Workflow / Job | Runner | Needs Apple account? | Artifact | What it gives you |
| --- | --- | --- | --- | --- |
| `Safari Extension` / `package-and-build` | `xcode-27` | No | `safari-xcode-project` (`*-xcode-project.zip`, `packager-report.txt`, `manifest-audit.txt`) | Self-contained Xcode project (`--copy-resources`) plus every warning from `safari-web-extension-packager` and our static manifest check. Pending the first run on GitHub Actions. |
| `Safari Extension` / `package-and-build` | `xcode-27` | No | `safari-macos-unsigned-app` (`*-macos-unsigned.app.zip`) | Unsigned macOS container `.app` with embedded Safari Web Extension `.appex`. Pending the first run on GitHub Actions. |
| `Safari Extension` / `package-and-build` | `xcode-27` | No | `safari-ios-simulator-app` (`*-ios-simulator.app.zip`) | Unsigned iOS Simulator container `.app` with embedded `.appex` (`generic/platform=iOS Simulator`). Pending the first run on GitHub Actions. |
| `Scripts` / `selftest` | `ubuntu-slim` | No | None | Runs `ci/selftest.sh` in seconds to check shell syntax, starter manifest/icons, compatibility detection, and mocked conversion/build scripts. |

## Signing from Windows (no Mac required)

How you sign depends on whether you have custom Swift or Objective-C code:

1. **Pure web extension (no custom native code):** Skip manual signing and upload your extension `.zip` to App Store Connect's Safari Web Extension Packager in your browser. Apple signs and packages the macOS and iOS builds on its own servers using your included Xcode Cloud hours, so you don't need `.p12` certificates or provisioning profiles.
2. **Generated Xcode project (native Swift, `nativeMessaging`, App Groups, or manual CI archiving):** Unlike a single-target iOS app, a Safari Web Extension Xcode project has **two bundle identifiers per platform**: the containing app (`com.example.myextension`) and the embedded extension target (`com.example.myextension.Extension`). Register both under [Apple Identifiers](https://developer.apple.com/account/resources/identifiers/add/bundleId) and create an **App Store Connect** provisioning profile for each under [Profiles](https://developer.apple.com/account/resources/profiles/add).

To create your Apple Distribution certificate and `.p12` file from Windows (Git Bash or WSL) without a Mac (`MSYS_NO_PATHCONV=1` stops Git Bash from rewriting `-subj`):

```sh
MSYS_NO_PATHCONV=1 openssl req -new -newkey rsa:2048 -nodes \
  -keyout app.key -out app.csr \
  -subj "/emailAddress=you@example.com/CN=Your Name/C=US"
```

Upload `app.csr` at [Apple Certificates](https://developer.apple.com/account/resources/certificates/add), pick **Apple Distribution**, download `distribution.cer`, and export a `.p12` with `-legacy` so macOS `security import` accepts it under OpenSSL 3 (omit `-legacy` on OpenSSL 1.1):

```sh
openssl x509 -inform der -in distribution.cer -out distribution.pem
openssl pkcs12 -export -legacy -inkey app.key -in distribution.pem -out certificate.p12
```

Never commit `app.key`. For automated uploads to App Store Connect, create an API key (`.p8`) with the **App Manager** role under **Users and Access -> Integrations -> App Store Connect API**. If you want to distribute a macOS extension **outside** the Mac App Store, Apple requires a **Developer ID Application** certificate and notarization (`xcrun notarytool`), which App Store Connect's browser packager does not support ([Distributing your Safari web extension](https://developer.apple.com/documentation/safariservices/distributing-your-safari-web-extension)).

## What goes wrong and why

| What fails | Why it happens and how to handle it | Source |
| --- | --- | --- |
| Extension packages cleanly, then silently misses features in Safari | Safari ignores unsupported manifest keys and JS APIs instead of refusing to install. `webRequestBlocking` (use `declarativeNetRequest`), `identity` (run OAuth in a new tab), `side_panel`, `update_url`, `notifications`, `downloads`, `history`, `bookmarks`, `proxy`, `privacy`, `browsingData`, `management`, `omnibox`, `sessions`, `search`, and `topSites` are unsupported; `storage.sync` stores locally only; iOS also omits `contextMenus`/`menus`, `devtools`, and `windows.create`/`remove`/`update`. Safari 27.3 added `offscreen`. `ci/check-manifest.sh` and `ci/convert.sh` flag these in every run. | [Apple compatibility guide](https://developer.apple.com/documentation/safariservices/assessing-your-safari-web-extension-s-browser-compatibility), [Safari 27.3 release notes](https://developer.apple.com/documentation/safari-release-notes/safari-27_3-release-notes), [MDN manifest table](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Browser_compatibility_for_manifest.json), [MDN JS API table](https://developer.mozilla.org/en-US/docs/Mozilla/Add-ons/WebExtensions/Browser_support_for_JavaScript_APIs) |
| Older tutorials say `safari-web-extension-converter` | Apple renamed the tool to `safari-web-extension-packager`. On Xcode 27.3, `safari-web-extension-converter` remains a symlink to `safari-web-extension-packager`, so this template calls `xcrun safari-web-extension-packager` directly. | [Packaging a Web Extension for Safari](https://developer.apple.com/documentation/safariservices/packaging-a-web-extension-for-safari) |
| Downloaded Xcode project has broken file links | Without `--copy-resources`, `safari-web-extension-packager` references your original extension folder by path instead of copying the files in. `ci/convert.sh` passes `--copy-resources` so the zipped Xcode project is self-contained. | [Packaging a Web Extension for Safari](https://developer.apple.com/documentation/safariservices/packaging-a-web-extension-for-safari) |
| Unsigned macOS extension does not show up in Safari | Turn on **Show features for web developers** under **Safari -> Settings -> Advanced**, check **Allow unsigned extensions** under **Developer**, and launch the built `.app` once (or use **Add Temporary Extension...** on a raw folder or zip). Run `pluginkit -mAvvv -p com.apple.Safari.web-extension` to check what Safari sees. | [Running your Safari web extension](https://developer.apple.com/documentation/safariservices/running-your-safari-web-extension), [Troubleshooting your Safari web extension](https://developer.apple.com/documentation/safariservices/troubleshooting-your-safari-web-extension) |
| Trying to test extension JavaScript with XCTest | XCTest only tests native Swift or Objective-C code in the containing app, not the extension's JavaScript APIs or Safari UI. Debug JS in real Safari with Web Inspector. | [Creating a Safari web extension](https://developer.apple.com/documentation/safariservices/creating-a-safari-web-extension) |
| Manual signing fails on the embedded `.appex` target | A Safari Web Extension Xcode project signs both the container app (`<bundle-id>`) and the extension (`<bundle-id>.Extension`), each needing its own registered App ID and provisioning profile. | [Distributing your Safari web extension](https://developer.apple.com/documentation/safariservices/distributing-your-safari-web-extension) |
| `Permission denied` on `ci/*.sh` after editing on Windows | Windows NTFS does not preserve POSIX executable bits. Stage scripts with `git add --chmod=+x ci/*.sh`. | Git index mode |
| `security import` rejects `.p12` with wrong password on macOS | OpenSSL 3 defaults to AES-256-CBC encryption that macOS Keychain rejects. Export with `openssl pkcs12 -export -legacy`. | [GitHub Xcode signing docs](https://docs.github.com/en/actions/how-tos/deploy/deploy-to-third-party-platforms/sign-xcode-applications) |
| `xcode-27` runner has Xcode 27.3 as Release Candidate | As of December 30, 2026, GitHub's `xcode-27` image ships finished Xcode 27.2 alongside `Xcode_27.3_Release_Candidate.app`. `ci/xcode.sh 27` picks the newest finished Xcode 27 today (27.2) and switches to 27.3 automatically when GitHub promotes it. | [GitHub `xcode-27` image README](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md) |

## What costs what

- **GitHub Actions (this template):** Free on standard runners (`xcode-27` and `ubuntu-slim`) in **public repositories** ([GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)). In **private repositories**, standard macOS runners cost **US$0.062 per minute** (`ubuntu-slim` is US$0.002 per minute), rounded up to whole minutes ([runner pricing](https://docs.github.com/en/billing/reference/actions-runner-pricing)), using your monthly included allowance first (US$12 on Free, about 193 macOS minutes).
- **Apple Developer Program and App Store Connect packager:** **US$99 a year** ([Apple Developer Program](https://developer.apple.com/programs/)), which includes **25 compute hours a month** of [Xcode Cloud](https://developer.apple.com/xcode-cloud/) used by App Store Connect's Safari Web Extension Packager, plus TestFlight and App Store distribution.

## When you need real Safari and Web Inspector

GitHub Actions and App Store Connect can package and compile your extension, but neither gives you a live Safari window or Web Inspector to debug WebKit CSS, content scripts, popups, or service-worker bugs on macOS or in the iOS Simulator. If you need to test in real Safari from Windows or Linux, [Roomier](https://roomier.dev/docs/macs) rents a whole Mac mini M6 in Calgary (12 cores, 16 GB of memory, 245 GB of disk with 130 GB free, macOS 27) with Xcode 27.3 and the iPhone simulator already on it, no ID check, and the macOS desktop right in your browser.

Note that `npx -y roomier up` is for Expo, React Native, Flutter, Capacitor, Tauri, Electron, and plain Xcode projects, not a raw browser extension folder before conversion. Copy your folder with `npx -y roomier bring` (or `scp`), connect over `npx -y roomier ssh`, run `xcrun safari-web-extension-packager`, and open Safari and Web Inspector in your browser desktop (standard user by default, no `sudo` needed; administrator rights are available if you say so when you order, same price, with less memory). It costs US$139 a month and you can leave on any day and [pay only for the days you had it](https://roomier.dev/mac/order?for=month), or take a day (US$15) or a week (US$59) that ends by itself.

## Pinned versions and what was checked

Checked December 30, 2026:

- **GitHub runner `xcode-27`:** macOS 27.0.1, finished Xcode 27.2 alongside `Xcode_27.3_Release_Candidate.app` ([image README](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md))
- **GitHub Actions:** `actions/checkout@v7.0.1`, `actions/upload-artifact@v7.0.2`
- **Starter extension:** Manifest V3 (`extension/manifest.json`, `background.js`, `content.js`, `popup.html`, `popup.js`, 48x48 and 128x128 PNG icons)

Verification status:

- **Checked offline (`ci/selftest.sh`):** `bash -n` on all 7 scripts, starter `manifest.json` and PNG icon dimension validation, Chrome-only key/permission and missing-file detection in `ci/check-manifest.sh`, `ci/xcode.sh 27` Release Candidate skipping, mocked end-to-end `ci/convert.sh` / `ci/build-macos.sh` / `ci/build-ios.sh` (including spaced app names, warning capture, and single-platform skips), and workflow permissions/script checks.
- **Run on a Mac mini M6 (Xcode 27.3, December 30, 2026):** `xcrun safari-web-extension-packager` (5 s), unsigned macOS app + `.appex` build (11 s), and unsigned iOS Simulator app + `.appex` build (9 s), 6 of 6 checks passing in 34 s (run outside GitHub Actions).
- **Pending the first run:** live GitHub Actions `xcode-27` workflow execution and uploaded artifacts (`safari-xcode-project`, `safari-macos-unsigned-app`, `safari-ios-simulator-app`).
- **Not tried:** clicking through App Store Connect's live Safari Web Extension Packager web UI or real Apple code signing (requires a signed-in Apple Developer account).

---

Made by [Roomier](https://roomier.dev), Meridian 15 Ltd., Calgary, Canada. Questions or corrections: hello@roomier.dev.

[MIT License](LICENSE). Not affiliated with Apple, Google, or GitHub. Apple, Safari, Xcode, TestFlight, iPhone, iPad, visionOS, and macOS are trademarks of Apple Inc. Chrome is a trademark of Google LLC. GitHub is a trademark of GitHub, Inc.
