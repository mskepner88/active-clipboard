# Active Clipboard

A native macOS menu bar clipboard manager. It keeps history, classifies what you copy, offers deterministic paste transforms, stores a prompt/snippet library as Markdown, and assembles context packs you can paste into another tool.

The product spec is [SPEC.md](SPEC.md). AI features are opt-in and off by default. This MVP does not make network calls.

## What it does

- Menu bar app with no Dock icon (`LSUIElement`, plus an accessory activation policy).
- Global hotkey, default **⌃⇧Space**, configurable. Known macOS shortcuts such as Spotlight (⌘Space) are flagged.
- Searchable history panel. Arrow keys move the selection. Return pastes.
- Focus-safe paste-back: the panel waits until modifier keys are released, activates the previous app, then sends ⌘V if Accessibility is granted. Otherwise it copies the clip and the HUD says to press ⌘V.
- A small non-activating HUD shows **Copied** or **Pasted**.
- History for text, URLs, images, and file references, with pins, dedupe, and count/age retention. Pinned clips stay except when a detected secret expires.
- Local rules classify URL, email, phone, code (with a language guess), JSON, color (hex/rgb/hsl swatch), path, number, date, Markdown, image, file, and sensitive text.
- Paste transforms: plain text, trim/collapse whitespace, upper/lower/title case, strip URL tracking parameters, pretty-print JSON, minify JSON, Markdown code fence, Markdown blockquote, list to comma line, and comma line to list.
- Snippet library with `{{variables}}` and built-ins `{{clipboard}}`, `{{date}}`, and `{{selection}}`. Snippets are Markdown files with YAML front matter. Any non-sensitive clip can be promoted in one step.
- Context packs from two or more clips. Templates: **Plain bundle** and **Handoff / Task Record** (Requester, Desired outcome, Sources, Acceptance criteria, Boundaries, Blocker rule, Receipts).

## Build and run

Requires macOS 14 or later and a Swift 5.9+ toolchain (Xcode 15 or newer). Run these in Terminal on the Mac.

Core library and tests, which also run on Linux:

```
swift test
```

Debug app (no Dock icon once the process sets the accessory policy):

```
swift run ActiveClipboard
```

Release `.app` bundle:

```
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open dist/ActiveClipboard.app
```

You can also open `Package.swift` in Xcode. The package declares a macOS 14 minimum. On macOS the products are the `ActiveClipboardCore` library and the `ActiveClipboard` executable. On Linux the executable target is omitted because it imports AppKit.

## Using ActiveClipboardCore in another project

The core library is platform-independent (Foundation only, no AppKit) and builds on macOS and Linux. Add the package as a dependency and link the `ActiveClipboardCore` target:

```swift
// Package.swift of your project
dependencies: [
    .package(path: "../active-clipboard") // or a git URL
],
targets: [
    .target(name: "MyTarget", dependencies: ["ActiveClipboardCore"])
]
```

```swift
import ActiveClipboardCore
```

The examples below are real API from the library.

Store and read clipboard history with `AppStore`, which keeps its files under one folder you choose:

```swift
let store = try AppStore(root: appSupportDir)
let result = try store.ingest(
    ClipDraft(plainText: "hello", sourceAppName: "Notes"),
    settings: .default
)
let clips = store.loadClips() // newest first, deduped and classified
```

Classify a copy without storing it:

```swift
let classification = Classifier.classify(ClipInput(plainText: "func main() {}"))
// classification.primary == .code
```

Apply a paste transform:

```swift
let cleaned = Transforms.apply(.trimWhitespace,
    to: TransformContext(plainText: "hello   world"))
// cleaned == "hello world"
```

Render a snippet template:

```swift
let text = SnippetEngine.render(
    "Today is {{date}}: {{clipboard}}",
    context: SnippetContext(clipboard: "notes", date: Date(), timeZone: .current)
)
```

Check a draft against a privacy policy before storing:

```swift
let verdict = PrivacyFilter.verdict(for: ClipDraft(plainText: "hello"), policy: .default)
```

Search history, hash content, and check the AI network gate:

```swift
let matches = HistoryQuery.filter(clips, search: "report", kind: nil)
let hash = ContentHash.sha256Hex("hello")
let allowed = NetworkGate.mayContactNetwork(.default) // false unless you turned AI on
```

See `Tests/ActiveClipboardCoreTests/` for more working examples of each API.

## Permissions

Accessibility is used for one thing: synthesizing ⌘V into the app that was frontmost when the panel opened. Grant it in System Settings, Privacy & Security, Accessibility, or from the in-app Settings button.

The hotkey itself uses Carbon `RegisterEventHotKey` and does not need Accessibility. Without Accessibility, paste-back still puts the clip on the general pasteboard and the HUD reads **Copied — press ⌘V**.

Launch at login uses `SMAppService` and only works for the bundled `ActiveClipboard.app`.

## Privacy model

Storage is local, under:

`~/Library/Application Support/ActiveClipboard/`

| Path | Contents |
| --- | --- |
| `history.json` | Clip metadata and text |
| `images/` | PNG bytes for image clips |
| `snippets/*.md` | Prompt library |
| `packs/*.json` | Saved context packs |
| `settings.json` | Hotkey, retention, denylist, AI endpoint. No API key field |

The app does not ship a network client. `URLSession` is not used. With default settings the AI gate refuses every request. Turning AI on in Settings only records an endpoint; this build still does not send clipboard text anywhere, and the Settings screen says so.

Clips are never stored when the pasteboard carries:

- `org.nspasteboard.ConcealedType`
- `org.nspasteboard.TransientType`
- `org.nspasteboard.AutoGeneratedType`

or when the source app matches the denylist. Defaults are 1Password, Bitwarden, Keychain Access, LastPass, and Dashlane (bundle ids and names). The list is editable.

Heuristic secret detection (private key blocks, AWS access key ids, GitHub/Slack/Stripe/OpenAI-style tokens, JWTs, bearer tokens, and `api_key` / `password` assignments with a long value) marks a clip sensitive:

- The panel shows a mask (`••••••••`), not the secret.
- Sensitive clips are omitted from context packs.
- They cannot be promoted to snippets.
- They are never eligible for AI.
- They auto-expire. The default lifetime is 2 minutes, including pinned secrets.

Until expiry, the raw text stays in `history.json` so you can still paste it on this Mac. That file is not encrypted.

`{{clipboard}}` fills from the newest clip that is not sensitive. `{{selection}}` is reserved and currently empty; this build does not read the other app's selection.

## Snippet files

```markdown
---
id: 550e8400-e29b-41d4-a716-446655440000
title: "Task handoff"
tags: ["handoff", "prompt"]
notes: "Use when carrying a task between tools."
created: 2026-10-16T15:04:00Z
updated: 2026-10-16T15:04:00Z
---

Requester: {{requester}}
Desired outcome: {{outcome}}

{{clipboard}}
```

The first launch seeds one handoff snippet if the folder is empty. The folder is plain files so you can put it in git yourself. Sync is not built in.

## Verification

`swift test` was run on Linux (Ubuntu 24.04, Swift 6.2.1) against `ActiveClipboardCore`. That covers the classifier, transforms, snippet variables and Markdown round-trip, both pack templates, the privacy filter, retention, dedupe, pins, and the default-off network gate.

The menu bar app was not compiled or launched here. This environment is not macOS, so the hotkey, pasteboard watcher, Accessibility paste-back, HUD, and SwiftUI panel were not exercised. `scripts/build-app.sh` exits with a message on non-Mac hosts.

## Known limitations

- Source app is the frontmost app when the pasteboard change is observed (about a half-second poll), or `org.nspasteboard.source` when that type is present. It can be wrong if you switch apps immediately after copying.
- Opening the panel from the menu bar can already have activated this process, so paste-back is most reliable from the hotkey, which records the previous app before we take focus.
- Restoring the previous clipboard waits about 0.45 seconds after ⌘V. A slow target app can read the restored contents instead of the clip. Turn the setting off if that happens.
- Hotkey conflicts are a short built-in list (Spotlight, Character Viewer, input source, Paste and Match Style), not a live scan of every app shortcut.
- Image paste writes a PNG. Proprietary pasteboard types are not round-tripped except during clipboard restore, which puts back the types we were able to read as data.
- No drag-and-drop shelf, image OCR, or iCloud/git sync.
- AI cleanup, summarize, and compress are not implemented. The settings exist so the switch stays off and a future client has a place to read an endpoint without putting a key in `settings.json`.
