# Releasing Active Clipboard

Active Clipboard is free software from Skeptacular Apps. The only payment method is Buy Me a Coffee: `https://buymeacoffee.com/skeptacularapps`. A release does not add a network client.

The bundle id is `com.skeptacularapps.ActiveClipboard` (`Brand.bundleIdentifier` and `AppBundle/Info.plist`). It has not shipped under another id.

## Cut a tag

On a clean `main` checkout:

```
git tag v0.1.0
git push origin v0.1.0
```

`.github/workflows/release.yml` runs on a GitHub-hosted macOS runner for tags that look like `vMAJOR.MINOR.PATCH`. The package deployment target stays macOS 14. The same tag also builds the Linux and Windows tray app.

## What the workflow does

1. `swift test`
2. `scripts/build-app.sh`, with `ACTIVE_CLIPBOARD_VERSION` set from the tag (the leading `v` is removed and written into the app's short version and bundle version)
3. If every signing secret below is set, `scripts/sign-release.sh` signs the `.app` with the Developer ID Application identity inside the certificate, builds `dist/ActiveClipboard-<version>.dmg`, notarizes that DMG with `notarytool`, staples the ticket, and attaches the DMG to a GitHub Release for the tag
4. If any of those secrets is missing, the macOS job still succeeds. It uploads `dist/ActiveClipboard-<version>-unsigned.zip` as a workflow artifact named `ActiveClipboard-unsigned`. It does not create a GitHub Release in that case
5. The Linux job runs the Rust contract tests and `tauri build` for an unsigned `.deb` and an AppImage. The Windows job does the same for an unsigned NSIS installer
6. When the macOS signing secrets are complete, a publish job attaches the DMG, the `.deb`, the AppImage, and the NSIS installer to one GitHub Release. When they are not, the Linux and Windows packages stay as workflow artifacts and no Release is created

Signing uses the hardened runtime and a secure timestamp. The app is not sandboxed.

Linux packages are not GPG-signed. The Windows installer is not Authenticode-signed. Both are TODOs in `.github/workflows/release.yml`. Unsigned is the current release shape.

## Secrets

Create these as Actions secrets on this repository. The names are the whole contract. Do not commit the values.

| Secret | What it is |
| --- | --- |
| `DEVELOPER_ID_CERTIFICATE_P12` | Base64-encoded Developer ID Application certificate and private key, exported as a `.p12` |
| `DEVELOPER_ID_CERTIFICATE_PASSWORD` | Password for that `.p12` |
| `NOTARYTOOL_APPLE_ID` | Apple ID passed to `xcrun notarytool` |
| `NOTARYTOOL_TEAM_ID` | Apple Developer Team ID passed to `notarytool` |
| `NOTARYTOOL_APP_PASSWORD` | App-specific password for that Apple ID, passed to `notarytool` |

All five are required for a signed release. A partial set is treated as unsigned, so a half-signed app is never published.

The codesign identity string (`Developer ID Application: ...`) is read from the imported certificate. It is not its own secret.

Encode the `.p12` with `base64 -i Certificate.p12` (macOS) and paste the output into `DEVELOPER_ID_CERTIFICATE_P12`.

## Homebrew

The cask template is [`packaging/active-clipboard.rb`](../packaging/active-clipboard.rb). It is meant for the `skeptacularapps/tap` tap, which is the `github.com/skeptacularapps/homebrew-tap` repository, at `Casks/active-clipboard.rb`.

The tap is not published yet. When a signed DMG is on a GitHub Release:

```
shasum -a 256 ActiveClipboard-0.1.0.dmg
```

Put that version and checksum into the cask. The cask downloads the DMG from this repository's GitHub Releases (`mskepner88/active-clipboard`).

After the tap exists, install with:

```
brew tap skeptacularapps/tap
brew install --cask active-clipboard
```

## Linux packages

The tag workflow installs WebKitGTK and builds from `cross-platform/`:

```
npx tauri build --bundles deb,appimage
```

Artifacts land under `cross-platform/src-tauri/target/release/bundle/deb/` and `.../appimage/`. Install the `.deb` with apt. For the AppImage, mark it executable and run it. If FUSE is missing, set `APPIMAGE_EXTRACT_AND_RUN=1`.

To build the same package on a Debian or Ubuntu machine, install the libraries listed in the README, then from `cross-platform` run `npm install` and the `tauri build` command above as two separate commands.

## Windows installer

The tag workflow, on `windows-latest`, runs:

```
npx tauri build --bundles nsis
```

The setup executable is under `cross-platform/src-tauri/target/release/bundle/nsis/`. Tauri names it from the product name, for example `Active Clipboard_0.1.0_x64-setup.exe`.

In PowerShell, from the folder that contains that file:

```
Start-Process -FilePath ".\Active Clipboard_0.1.0_x64-setup.exe"
```

Replace the version with the tag you built. SmartScreen warns because the file is unsigned.

### winget and Scoop templates

[`packaging/winget/`](../packaging/winget/) is a three-file winget manifest for `SkeptacularApps.ActiveClipboard`, installer type `nullsoft`. [`packaging/scoop/active-clipboard.json`](../packaging/scoop/active-clipboard.json) is the Scoop bucket template.

Neither is published. Before a winget or Scoop submission:

```
Get-FileHash ".\Active Clipboard_0.1.0_x64-setup.exe" -Algorithm SHA256
```

Put that hash in place of `REPLACE_WITH_THE_INSTALLER_SHA256`, and point the URL at the real release asset. Authenticode signing is still a TODO.

## Unsigned builds

Download `ActiveClipboard-unsigned` from the workflow run. macOS Gatekeeper will warn the first time. In Finder, right-click Active Clipboard, choose Open, and confirm. A stapled Developer ID build does not need that step.
