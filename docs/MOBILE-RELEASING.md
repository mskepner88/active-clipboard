# Releasing Active Clipboard Keyboard

Active Clipboard Keyboard is the iPhone and Android companion to the Mac menu bar app. It is free software from Skeptacular Apps. The only payment method is a tip through GitHub Sponsors: `https://skeptacularapps.com/tip`.

Phones do not allow a background clipboard history. This product is a snippets keyboard instead. The container app holds the library. The keyboard inserts a snippet or a context pack into the text field that is open. The keyboard does not read the system clipboard and does not open network connections.

| | iPhone | Android |
| --- | --- | --- |
| App id | `com.skeptacularapps.ActiveClipboard.Snippets` | `com.skeptacularapps.activeclipboard.snippets` |
| Keyboard | Custom Keyboard Extension `…Snippets.Keyboard` | `SnippetsInputMethodService` in the same package |
| Shared storage | App Group `group.com.skeptacularapps.ActiveClipboard.Snippets` | The app's private files directory (`library.json`) |
| Network | `RequestsOpenAccess` is false. No network entitlement. | `INTERNET` is removed from the merged manifest. |

The tip link, the one-time tip nudge, and the link to Token Usage Monitor (`https://github.com/mskepner88/token-usage-monitor`) are in the container app only. The store name and the home-screen name are Active Clipboard Keyboard.

## Privacy labels

Use **Data Not Collected** on both stores.

- The app has no account, no analytics, and no advertising.
- Snippets, packs, and the tip-nudge flag stay on the device.
- The keyboard does not upload what the user types. It has no network client.
- Import and export are files the user picks. The app does not send them anywhere.
- Opening the tip page or Token Usage Monitor hands the URL to the system browser. The app does not attach clipboard text.

### App Store privacy nutrition label

In App Store Connect, under App Privacy, answer that you do not collect data. Tracking is off. `PrivacyInfo.xcprivacy` in the app and the keyboard extension declares `NSPrivacyTracking` false and an empty collected-data array.

Do not add a usage string for contacts, location, photos, or tracking.

### Google Play Data safety

In Play Console, Data safety:

- Data collected: no
- Data shared: no
- Data encrypted in transit: not applicable, because the app does not transmit data
- Users can request deletion: not applicable, because nothing is stored on a server

The manifest removes `android.permission.INTERNET` and `android.permission.ACCESS_NETWORK_STATE` even if a library merges them in.

## iPhone

The Xcode project is `mobile/ios/ActiveClipboardSnippets.xcodeproj`. It links the local Swift package products `ActiveClipboardCore` and `ActiveClipboardSnippetsKit`. The deployment target is iOS 16.

Continuous integration, on a macOS runner, builds and tests an unsigned simulator app:

```
bash mobile/ios/ci.sh
```

That script refuses to run if the keyboard Info.plist sets `RequestsOpenAccess` to true, or if the keyboard Swift sources mention a tip URL, `URLSession`, or an old payment host. The test action passes `CODE_SIGNING_ALLOWED=NO`. A signed App Store build uses the entitlements files, which contain only the App Group.

### App Store Connect

1. Create an App ID `com.skeptacularapps.ActiveClipboard.Snippets` with the App Groups capability. Create a second App ID `com.skeptacularapps.ActiveClipboard.Snippets.Keyboard` with the same group.
2. Register the group `group.com.skeptacularapps.ActiveClipboard.Snippets` and add it to both App IDs.
3. Create an iOS app record in App Store Connect with the app bundle id. The public name is Active Clipboard Keyboard. The keyboard ships inside the app. It does not get its own store listing.
4. Archive from Xcode with a distribution certificate and an App Store provisioning profile for both targets. Upload with the Organizer or `xcodebuild -exportArchive`.
5. Leave `RequestsOpenAccess` false. Do not tell users to turn on Allow Full Access. That switch is what would allow the keyboard to use the network, and this keyboard does not.
6. In the privacy questionnaire, choose Data Not Collected.
7. Age rating: no unrestricted web access, no user-generated content that is shared. The keyboard inserts text the user saved on the device.
8. Review notes can say: the keyboard is added in Settings, General, Keyboard, Keyboards. Allow Full Access stays off. Sample snippet "Task handoff" is created the first time the app opens.

Apple's keyboard documentation has historically required Allow Full Access before an extension may read an App Group container. This project still sets `RequestsOpenAccess` to false, because Full Access is also network access. If a review device hides the shared library from the keyboard, the keyboard still inserts the built-in sample when the container cannot be read, and the container app still stores the user's snippets. Do not flip `RequestsOpenAccess` to true to get through review.

`Brand.tipURL` (`https://skeptacularapps.com/tip`) is the only payment link. There is no in-app purchase.

## Android

The Gradle project is `mobile/android`. `snippets-core` is a plain Kotlin library (models, secret masking, JSON exchange) and does not need the Android SDK. `:app` is the Compose application and the input method.

```
cd mobile/android
./gradlew test assembleDebug
```

On Windows PowerShell, from the repository:

```
cd mobile\android; .\gradlew.bat test assembleDebug
```

### Play Console

1. Create the app with package name `com.skeptacularapps.activeclipboard.snippets`. The store name is Active Clipboard Keyboard.
2. Build a release bundle: `./gradlew bundleRelease`. Sign it with your upload key. Play App Signing can hold the app signing key.
3. Confirm the merged manifest has no `INTERNET` permission. The source manifest removes it with `tools:node="remove"`.
4. The input method is declared with `android.permission.BIND_INPUT_METHOD`. That is a signature permission the system uses to bind the keyboard. It is not a network permission.
5. Data safety form: Data Not Collected, nothing shared.
6. Content rating: the app does not browse the web. The tip and Token Usage Monitor buttons open the browser via an `ACTION_VIEW` intent.
7. Store listing should use the name Active Clipboard Keyboard and say the user enables the keyboard under system Languages and input, then switches to it from a text field.

`allowBackup` is false so a device backup does not sweep snippet text into cloud backup by default.

## Moving snippets to the Mac app

Export writes `active-clipboard-snippets.json`.

- `format` is `active-clipboard-snippets` and `version` is `1`.
- `snippets` uses the same fields as the Mac `Snippet` model: `id`, `title`, `body`, `tags`, `notes`, `createdAt`, `updatedAt`, `filename`. Dates are ISO-8601.
- `secretIDs` lists snippets the keyboard must mask. Detected tokens are flagged on import even if this list omits them.
- `packs` uses the Mac `ContextPack` fields. Template values are `plainBundle` and `handoffTaskRecord`.
- `markdownFiles` maps each snippet filename to the Markdown document the Mac app stores under `~/Library/Application Support/ActiveClipboard/snippets/`. Copy those files into that folder to use them in the Mac app. The Mac app does not import the JSON itself.

Import on either phone accepts that JSON file, a JSON array of snippets, one snippet object, or a Mac `.md` snippet file.

## What CI checks

`.github/workflows/mobile.yml` runs when mobile sources, the core package, or that workflow change.

- macOS: `swift test` for `ActiveClipboardSnippetsKitTests`, then `mobile/ios/ci.sh` (unsigned simulator).
- Ubuntu: `./gradlew test assembleDebug`, which runs the Kotlin library tests and compiles the app and keyboard.
