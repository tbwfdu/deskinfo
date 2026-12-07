# Readiness report: DeskInfo

Branch: `readiness/docs` (local only, nothing pushed).

## Summary

| Item | Status |
|---|---|
| 1. README | Partly done |
| 2. Screenshots | Skipped (blocked) |
| 3. Signed installer or binary | Skipped (blocked) |
| 4. Demo script and recording | Script done, recording skipped (blocked) |

## What blocked the work

Claude Code ran in a sandbox that:

- stops SwiftPM running (`swift build` fails: manifest sandbox is denied, and with `--disable-sandbox` XCBuild and the native build system cannot write under `.build/`);
- hides the keychain, so `security find-identity -v -p codesigning` reported 0 identities. Whether the Developer ID Application identity exists could not be checked;
- blocks `open`, `osascript` and (not attempted) screen capture, so the app could not be launched or captured.

No build, signature or screenshot was produced. Nothing was worked around. The existing `build/DeskInfo.app` in the working tree predates this session and was not verified or used.

## 1. README: partly done

File: `README.md`. Added what it is, who it is for, requirements, install, first-time setup, how to use, and support/license sections; kept the existing reference material.

Open points:

- The README embeds `docs/screenshots/001-overlay.png`, which does not exist yet, so the image is broken until you add screenshots (item 2).
- License: no `LICENSE` file exists and none was invented. The README says so. Decide on a license.
- The install steps assume a `.zip` or `.dmg` on the Releases page and a non-notarised build (right-click, Open). Edit if you notarise.
- The old "Status" note (not checked visually, `swift build` untested) was removed. That claim is still unverified by this session.
- The Workspace ONE section still shows the `[Org] ([TEAMID])` placeholders; the bundle ID `net.dropbearlabs.DeskInfo` is unchanged. Confirm before distributing.

## 2. Screenshots: skipped

`docs/screenshots/` is empty. Run these yourself on a clean desktop (neutral wallpaper, no personal files, Dock hidden, no real hostnames or names in the overlay; check each image before committing):

```
open build/DeskInfo.app
screencapture -x docs/screenshots/001-overlay.png
```

Suggested set: 001-overlay, 002-menubar-popover, 003-settings-content, 004-settings-appearance, 005-settings-general, 006-charts, 007-ws1-profile (Workspace ONE console, with demo values only).

## 3. Signed artifact: skipped

Run in your own terminal (not the sandbox), after checking `security find-identity -v -p codesigning` lists the identity:

```
SIGN_ID="Developer ID Application: Peter Lindley (ZV33P8H324)" OPEN=0 UNIVERSAL=1 ./scripts/build-app.sh
mkdir -p dist
ditto -c -k --keepParent build/DeskInfo.app dist/DeskInfo-1.0.0.zip
hdiutil create -volname DeskInfo -srcfolder build/DeskInfo.app -ov -format UDZO dist/DeskInfo-1.0.0.dmg
codesign --sign "Developer ID Application: Peter Lindley (ZV33P8H324)" --timestamp dist/DeskInfo-1.0.0.dmg
codesign --verify --strict --verbose=2 build/DeskInfo.app
(cd dist && shasum -a 256 DeskInfo-1.0.0.zip DeskInfo-1.0.0.dmg > SHA256SUMS.txt)
```

`UNIVERSAL=1` needs full Xcode. Notarisation was not run and needs your approval: see the script header (`NOTARY_PROFILE`, `xcrun notarytool store-credentials`). `dist/` is now in `.gitignore`.

## 4. Demo: script done, recording skipped

- Script: `docs/demo-script.md` (about 90 seconds).
- Recording: run `screencapture -v docs/demo.mp4`. Keep it out of git if over 20 MB. Not uploaded anywhere.

## Publish commands (not run)

```
git push -u origin readiness/docs
gh pr create --base main --head readiness/docs --title "Readiness: README, demo script" --body "README rewrite, demo script, screenshots, dist ignore."
gh release create v1.0.0 dist/DeskInfo-1.0.0.zip dist/DeskInfo-1.0.0.dmg dist/SHA256SUMS.txt --title "DeskInfo 1.0.0" --notes "First release."
```

Create the release only after the PR is merged and the artifacts exist.

## Build and package result (run over SSH, after the sandbox session)

- swift build via scripts/build-app.sh (UNIVERSAL=1): succeeded, universal (x86_64 and arm64), version 1.0.0.
- Developer ID signing: failed with errSecInternalComponent (signing key not unlocked in an SSH session). Run the signed build in your own Terminal with the command in section 3.
- Packages made from an ad hoc signed build: dist/DeskInfo-1.0.0-unsigned.zip and dist/DeskInfo-1.0.0-unsigned.dmg, checksums in dist/SHA256SUMS.txt. Replace them with the Developer ID signed versions before releasing.
- Screenshots and recording: still not done (need the Mac screen).
