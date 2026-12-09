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

## Build and run

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen) and is not committed.

```bash
brew install xcodegen
xcodegen generate
open Hush.xcodeproj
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

## Distribution (later)

Hush will be distributed directly, signed with a **Developer ID Application** certificate and **notarized** by Apple, so Gatekeeper opens it without warnings:

1. Join the Apple Developer Program and create a *Developer ID Application* certificate.
2. In `project.yml`, set `DEVELOPMENT_TEAM`, `CODE_SIGN_STYLE: Manual` and `CODE_SIGN_IDENTITY: "Developer ID Application"` for Release.
3. Archive: `xcodebuild -scheme Hush -configuration Release archive -archivePath build/Hush.xcarchive`, then export with `-exportArchive` and an `ExportOptions.plist` using `method = developer-id`.
4. Notarize: `xcrun notarytool submit Hush.zip --keychain-profile <profile> --wait` (store credentials once with `xcrun notarytool store-credentials`).
5. Staple: `xcrun stapler staple Hush.app`, then ship it as a zip or DMG (notarize and staple the DMG too).

Hardened Runtime is already enabled, which notarization requires.

## Icons

`Design/AppIcon.svg` is the source of truth for the app icon; `Design/MenuBarFilled.svg` and `Design/MenuBarHollow.svg` are the template menu bar images. `Scripts/make-icons.sh` renders them into `Hush/Resources/Assets.xcassets` (dev-time only, needs `brew install librsvg`). Change the accent by editing the one `.accent` hex at the top of `AppIcon.svg`, or try one out with `Scripts/make-icons.sh --accent "#A78BFA"` (this overwrites the catalog; rerun without the flag to restore). `Design/icon-accent-options.png` compares the candidates.
