# Slate

Slate is a native macOS 26 text editor. SwiftUI provides the app chrome, and AppKit provides the
TextKit 2 editor. Unsaved tabs are restored on launch. Read [docs/architecture.md](docs/architecture.md)
before changing code. It covers the modules, conventions, and known pitfalls.

## Commands

```bash
xcodegen generate                                   # after adding or removing files; don't edit the .xcodeproj by hand
swift test --package-path Packages/SlateKit         # unit tests (SlateCore, SessionStore)
xcodebuild -project Slate.xcodeproj -scheme Slate -configuration Debug -derivedDataPath build build
scripts/release.sh <version> [notes.txt]            # signed and notarized DMG in build/release/
scripts/update-homebrew.sh <version>                # after publishing: points the Homebrew cask at it
scripts/preview-update.sh [notes.txt]               # the update window with those notes, from a local feed
```

## Rules

- Keep app logic in the `SlateKit` package. Dependencies may only point down the module list in the
  architecture doc.
- Use `SlateResources/Strings.swift` for all user-facing strings, `Shortcuts.swift` for shortcuts,
  and `Theme.swift` for colors. Get the app name from `AppInfo.name`. The menu and command palette
  share these constants.
- Never access `NSTextView.layoutManager` because it switches the view back to TextKit 1. Use
  `textLayoutManager`.
- Keep state in `Workspace` and `Document`. Views keep only hover and focus state.
- Keep user-facing copy short and plain. Flag new or changed copy for review.
- Use the imperative mood in commit messages ("Add …", "Fix …").

## Checking changes in the app

- The developer's Slate tabs may contain private notes. Never read, screenshot, or overwrite them.
  Before launching a test build, back up the app's session folder
  (`Library/Application Support/Slate/Session` in its sandbox container) and preferences
  (`defaults export <bundle id>`). Restore both afterward and verify with `diff -r`.
- If Slate is running, someone is using it. Never quit or relaunch it during testing. A debug build
  with `SLATE_DEMO=1` runs alongside it with its own tabs and settings. See Debug hooks in the
  architecture doc. Window layout still goes into shared preferences, so export them before
  testing and import them afterward.
- Someone may be using the machine while you work. Avoid sending keystrokes or bringing windows
  to the front. Launch with `open -g` and control the app with the `SLATE_*` debug hooks. Capture
  only Slate's windows with `screencapture -l <window id>`.
- Include design feedback alongside functional findings when checking the UI.
