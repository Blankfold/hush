# Hush

**Quiet the noisy ports.**

A tiny macOS menu bar app that shows which processes are listening on TCP ports, and lets you stop them with one click. The first app from **Blankfold**: small, polished, privacy-first, local-only.

- Lists listening TCP ports with process name, PID, user and project folder
- Common dev ports (3000, 5173, 8080, …) are highlighted
- Open `http://localhost:<port>`, copy the port, reveal the project in Finder, or stop the process
- Stops with SIGTERM, offers Force Quit (SIGKILL) if the process won't exit
- Only your own processes can be stopped; asks before stopping anything that isn't a typical dev server; warns before stopping Docker/OrbStack
- No network access, no analytics, no accounts. Everything stays on your Mac.

Requires macOS 14 Sonoma or later. Universal (Apple silicon + Intel).

## Download and install

> **Hush is not notarized by Apple.** The release build has only an ad-hoc signature (no Apple Developer ID), so Apple has not checked it for malware and macOS cannot confirm who built it. macOS will block it the first time you open it. If you are not comfortable allowing that, [build it from source](#build-from-source) instead.

### 1. Download

Get `Hush-<version>.dmg` and `Hush-<version>.dmg.sha256` from this repository's [Releases page](https://github.com/Blankfold/hush/releases).

### 2. Verify the SHA-256

With both files in your Downloads folder, run this in Terminal:

```bash
cd ~/Downloads && shasum -a 256 -c Hush-*.dmg.sha256
```

It must print `Hush-<version>.dmg: OK`. You can also run `shasum -a 256 ~/Downloads/Hush-*.dmg` and compare the result with the SHA-256 in the release notes. If it does not match, delete the download and do not open it.

A matching checksum shows the file arrived exactly as published. It is not a substitute for notarization.

### 3. Install

Open the DMG, drag **Hush** onto the **Applications** shortcut, then eject the DMG. Run Hush from Applications, not from the DMG.

### 4. Allow it to open

1. Open Hush from Applications. macOS warns that it could not verify the app. Click **Done** (not *Move to Trash*).
2. Choose Apple menu > **System Settings** > **Privacy & Security**, then scroll down to **Security**.
3. Next to the message about Hush, click **Open Anyway**. The button is there for about an hour after step 1; if it is gone, open Hush again.
4. Confirm in the dialog that appears (**Open Anyway** or **Open**) and enter your login password if asked.

Hush then appears in the menu bar (it has no Dock icon). You only need to do this once per downloaded version. On a Mac managed by your company or school, this option may be unavailable.

These steps follow Apple's [Open a Mac app from an unknown developer](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac) and [Safely open apps on your Mac](https://support.apple.com/en-us/102445).

### Updating

There is no automatic update check (Hush never uses the network). **Check for Updates…** in the menu (or in Settings › About) only opens the [latest release](https://github.com/blankfold/hush/releases/latest) in your browser; compare it with the version shown next to it. To get notified about new releases, click **Watch › Custom › Releases** on the [GitHub repository](https://github.com/Blankfold/hush). To update, quit Hush, download the new DMG, replace the app in Applications and allow it again as above. If you use **Launch at login**, check afterwards that it is still on.

## Build from source

You need Xcode with Swift 6 (16 or later) and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The Xcode project is generated from `project.yml` and is not committed.

```bash
brew install xcodegen
```

```bash
git clone https://github.com/Blankfold/hush.git && cd hush
```

```bash
xcodegen generate && open Hush.xcodeproj
```

Then pick the **Hush** scheme and press ⌘R. Hush appears in the menu bar (no Dock icon).

From the command line:

```bash
xcodegen generate
xcodebuild -project Hush.xcodeproj -scheme Hush -configuration Debug -derivedDataPath build build
open build/Build/Products/Debug/Hush.app
```

If `xcodebuild` says the active developer directory is the Command Line Tools, either run `sudo xcode-select -s /Applications/Xcode.app` once, or prefix commands with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

Run `xcodegen generate` again whenever files are added or removed.

## Tests

Parser tests use Swift Testing and real `lsof -F` output fixtures.

```bash
xcodebuild -project Hush.xcodeproj -scheme Hush -destination 'platform=macOS' -derivedDataPath build test
```

## Keyboard

With the menu open: type to filter, ↑/↓ to select, ↩ to open in browser, ⌘C to copy the port, ⌘⌫ to stop, Esc to clear the filter.

## How it works

- `lsof +c 0 -nP -iTCP -sTCP:LISTEN -F pcuLn` lists listening sockets; IPv4/IPv6 entries for the same PID and port are merged.
- `lsof -a -p <pid> -d cwd -Fn` gives the process's working directory (cached per PID); its last path component is shown as the project.
- Refreshes when the menu opens and every 3 s while open. While closed it only polls (every 15 s by default) if the menu bar count is enabled.

## Why no App Sandbox

Hush needs to inspect other processes (via `/usr/sbin/lsof`) and send them signals. The App Sandbox forbids both, so the sandbox is disabled and the app will ship outside the Mac App Store. Hardened Runtime is on, and the app has no network entitlements.

## Making a release build

```bash
Scripts/release.sh
```

This does a clean universal Release build, signs it ad-hoc with Hardened Runtime, and writes `build/release/Hush-<version>.dmg` (styled window with an Applications shortcut, laid out by Finder via AppleScript, so run it in a logged-in session) plus its `.sha256`. The window background is `Design/DMGBackground.svg`; after changing it, run `Scripts/make-icons.sh` to re-render `Design/DMGBackground.tiff`. The version comes from `MARKETING_VERSION` in `project.yml`. The result is **not notarized**.

## Distribution (later)

Once there is an Apple Developer account, Hush will be distributed directly, signed with a **Developer ID Application** certificate and **notarized** by Apple, so Gatekeeper opens it without warnings:

1. Join the Apple Developer Program and create a *Developer ID Application* certificate.
2. In `project.yml`, set `DEVELOPMENT_TEAM`, `CODE_SIGN_STYLE: Manual` and `CODE_SIGN_IDENTITY: "Developer ID Application"` for Release.
3. Archive: `xcodebuild -scheme Hush -configuration Release archive -archivePath build/Hush.xcarchive`, then export with `-exportArchive` and an `ExportOptions.plist` using `method = developer-id`.
4. Notarize: `xcrun notarytool submit Hush.zip --keychain-profile <profile> --wait` (store credentials once with `xcrun notarytool store-credentials`).
5. Staple: `xcrun stapler staple Hush.app`, then ship it as a zip or DMG (notarize and staple the DMG too).

Hardened Runtime is already enabled, which notarization requires.

## Icons

`Design/AppIcon.svg` is the source of truth for the app icon; `Design/MenuBarFilled.svg` and `Design/MenuBarHollow.svg` are the template menu bar images. `Scripts/make-icons.sh` renders them into `Hush/Resources/Assets.xcassets` (dev-time only, needs `brew install librsvg`). Change the accent by editing the one `.accent` hex at the top of `AppIcon.svg`, or try one out with `Scripts/make-icons.sh --accent "#A78BFA"` (this overwrites the catalog; rerun without the flag to restore). `Design/icon-accent-options.png` compares the candidates.
