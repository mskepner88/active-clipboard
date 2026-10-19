# Active Clipboard Keyboard

A keyboard companion to the Mac app, for iPhone and Android. Skeptacular Apps. The brand slug is `skeptacularapps`.

iOS and Android block background clipboard reads, so this is not a clipboard history. It is a snippet keyboard. You keep prompts and context packs in the app. The keyboard inserts the one you tap.

## Both platforms

- Create, edit, and delete snippets. Tags, notes, and `{{variables}}` use the same rules as the Mac app (`{{date}}` fills in; `{{clipboard}}` and `{{selection}}` stay empty because the keyboard does not read the clipboard).
- Context packs render with the same Markdown as the Mac app: Plain bundle, and Handoff / Task Record.
- A snippet you mark as secret, or one that contains a detected token, is shown as `••••••••` in the keyboard. Tapping it asks before inserting the real text.
- Paste text into the app and it offers to save that paste as a snippet. A detected token is flagged as a secret.
- Import and export `active-clipboard-snippets.json`. The file includes Markdown you can drop into the Mac app's `snippets` folder. See [docs/MOBILE-RELEASING.md](../docs/MOBILE-RELEASING.md).
- The tip nudge uses the Mac rules: 100 inserts, or 14 days after first launch, once. The tip link is `Brand.tipURL`, `https://skeptacularapps.com/tip`. There is also a link to Token Usage Monitor. Both live in the app, not in the keyboard.

## iPhone

`mobile/ios/ActiveClipboardSnippets.xcodeproj`

- Bundle id `com.skeptacularapps.ActiveClipboard.Snippets`
- Keyboard extension `com.skeptacularapps.ActiveClipboard.Snippets.Keyboard`
- App Group `group.com.skeptacularapps.ActiveClipboard.Snippets`
- `RequestsOpenAccess` is false. The keyboard has no network client.
- Snippet storage and masking go through `ActiveClipboardSnippetsKit`, which uses `ActiveClipboardCore` (the same `Snippet`, `ContextPack`, `PrivacyFilter`, and `TipJarNudge` types as the Mac app).

On a Mac:

```
swift test --filter ActiveClipboardSnippetsKitTests
bash mobile/ios/ci.sh
```

`ci.sh` needs Xcode. It builds and tests an unsigned iOS simulator app.

## Android

`mobile/android`

- Package `com.skeptacularapps.activeclipboard.snippets`
- Compose app plus an `InputMethodService` keyboard
- The manifest removes `INTERNET`. Data stays in the app's private files.
- `snippets-core` is plain Kotlin and is what the unit tests cover. It mirrors the Mac secret patterns, pack Markdown, and JSON exchange.

```
cd mobile/android
./gradlew test assembleDebug
```

Windows PowerShell, from the repository:

```
cd mobile\android; .\gradlew.bat test assembleDebug
```
