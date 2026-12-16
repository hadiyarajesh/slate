# Architecture and conventions

Slate uses a thin SwiftUI app target backed by a local Swift package, `SlateKit`. SwiftUI draws
the sidebar, tab strip, status bar, find bar, palette, and settings. Each tab uses one AppKit
`NSTextView` with TextKit 2. The editor needs line numbers, custom drawing, and support for 100 MB
files, which SwiftUI's `TextEditor` cannot provide.

## Modules

```text
App (Slate target)        @main app, AppDelegate, menus, Sparkle updater
 └─ WorkspaceFeature      Workspace + Document models, all window views
     ├─ EditorKit         EditorController, EditorTextView, gutter, syntax coloring
     ├─ FindFeature       FindModel, FindBar
     ├─ PaletteFeature    PaletteView, fuzzy matching
     ├─ PreviewFeature    Markdown and JSON previews (swift-markdown, WebKit)
     ├─ SessionStore      session.json + buffer files, atomic writes
     └─ SlateCore         encodings, line endings, line index, syntax scanner, JSON, text tools
SlateResources            AppInfo, Strings, Shortcuts, Theme (used by everything above)
```

| Module | Owns | Isolation | Tests |
| --- | --- | --- | --- |
| `SlateResources` | App name, all user-facing strings (String Catalog), all shortcuts, and all UI colors | nonisolated | |
| `SlateCore` | Pure text logic in `TextCodec` (reads and writes text with encoding detection), `LineEnding`, `Indentation`, `LineIndex`, `FileKind`, `UntitledTitle`, `SyntaxScanner` (one line at a time, per language), `JSON` (parse, format, minify), `TextTransform` (the palette's text tools), and `BracketMatcher` | nonisolated | `SlateCoreTests` |
| `SessionStore` | `SessionSnapshot` model and `SessionStore` (atomic JSON and per-tab buffer writes, orphan pruning) | nonisolated | `SessionStoreTests` |
| `EditorKit` | `EditorController` (one tab's scroll view, text view, gutter, and line index, plus mirrors for split view), `EditorTextView` (auto-indent, line operations, and drawing for the current line, find matches, and matched brackets), `SyntaxHighlighter`, and `LineNumberRulerView` | MainActor | |
| `FindFeature` | `FindModel` (debounced background search, match stepping, and replace) and `FindBar` | MainActor | |
| `PaletteFeature` | `PaletteView` and `FuzzyMatch`, shared by the command palette, tab switcher, go to line, and reopen closed tab | MainActor | |
| `PreviewFeature` | `PreviewView`, `MarkdownHTML` (Markdown to HTML with escaping and code coloring), `MarkdownWebView`, and `JSONTreeView` | MainActor | |
| `WorkspaceFeature` | `Workspace` (tabs, pinning, selection, split panes, open, save, close, session coordination, and palette items), `Document` (one tab), `AppSettings`, and the views | MainActor | |

Module rules:

- Dependencies point down only. `SlateCore` and `SessionStore` avoid importing AppKit or SwiftUI
  to keep their tests fast.
- UI modules use `.defaultIsolation(MainActor.self)`. Find and file decoding run in detached tasks
  and return their results to the main actor.
- The app target handles launch, open events, quit, menus, and updates. App behavior belongs in
  the package.
- Two outside dependencies: Sparkle (app target only) and swift-markdown (`PreviewFeature` only).
  Keep the rest of the package free of them.

## How it fits together

**Workspace** (`@Observable`, one per window) owns the ordered `documents`, `selectedID`, the
`FindModel`, the open palette request, recently closed tabs, and settings. Views read `Workspace`
and call its methods. They keep only local view state for hover and focus.

**Document** represents one tab. It holds the file URL and bookmark, encoding, line ending,
indentation, dirty state, and untitled title. The document holds the text until the tab is first
shown. The `EditorController` then owns the text, and the document reads it from there.

**EditorController** is created on demand and retained for the lifetime of its tab. Each tab keeps
its own undo stack, selection, and scroll position. When the selection changes, `EditorHost` swaps
the hosted scroll view without rebuilding text views.

**Session restore (hot exit).** `Workspace+Session` writes a snapshot about 1 s after typing stops,
when the app resigns active, and on quit. On quit, `applicationShouldTerminate` flushes
synchronously. `SessionStore` writes `session.json` and one `Buffers/<tab-id>.txt` per tab with
unsaved text. It writes them atomically and prunes unreferenced buffers. The sandboxed app reopens
saved files using security-scoped bookmarks. On launch, `restoreSession()` runs in
`applicationWillFinishLaunching` before Finder open events arrive.

**Start page.** With no tabs open (first launch, or after closing the last tab), the window shows
`EmptyWorkspaceView`: the main actions and the five most recent files. The sidebar and its toggle
are hidden meanwhile; that doesn't change the tabs-on-top setting. A file joins Recent Files when
it's opened and leaves again if it fails to load.

**Find.** `FindModel` debounces typing by 120 ms and searches a copy of the text in a detached task.
It caps the search for very large files and uses generation numbers to discard stale results.
`EditorTextView.drawBackground` draws matches without adding text attributes. This keeps find
highlights out of the document and undo history. Closing find selects the current match and clears
all highlights.

**Palette.** One `PaletteView` serves four modes (`commands`, `tabs`, `line`, `closedTabs`).
`Workspace+Palette` builds the items. Palette commands share the menu's strings and shortcuts from
`SlateResources` to keep both in sync.

**Syntax coloring.** `SyntaxHighlighter` colors only the lines on screen, as text storage
attributes, and recolors after edits and scrolls. `SyntaxScanner` reads one line at a time and
carries a small `LineState` (inside a block comment, a string, a code fence) to the next line, so an
edit that opens `/*` recolors the lines below it. Documents over 4M UTF-16 units stay plain unless
their language has no multi-line constructs (logs, YAML). Colors live in `Theme.Syntax`, which also
gives the Markdown preview its CSS variables.

**Text tools and previews.** Text tools (`TextTransform`) run on the selection, or the whole text,
through `EditorController.apply`, so each is one undo step. JSON and Markdown tabs can switch to a
preview (⌥⌘P). The preview renders off the main thread and follows edits through
`Document.previewRevision`. The Markdown preview is a `WKWebView` with JavaScript off and a content
policy that blocks every load, and links open in the browser.

**Find in all tabs** (⇧⌘F) is a palette mode. It searches every tab's text, one result per line,
capped at 300, and picking one selects the match in its tab.

**Split view.** `Workspace.split` holds the tab in the pane without focus; the focused pane's tab is
always `selectedID`, so find, the status bar, and every command act on the focused pane. When both
panes show the same tab, the right one gets a mirror from `EditorController.makeMirror()`: a second
text view on the same `NSTextContentStorage`, with its own selection and scroll position. The owner
keeps the line index and fans edits, settings, and language changes out to its mirrors.

**Large files.** Opening reads the file with a plain `Data(contentsOf:)`, decodes it, and builds the
`LineIndex` from UTF-8 bytes in the background, then hands both to the editor. Files over 8M UTF-16
units open with word wrap off.

**Updates.** Sparkle checks the appcast attached to the latest GitHub release. Debug builds don't
check unless `SLATE_UPDATE_CHECK` or `SLATE_UPDATE_FEED` is set. The sandboxed app uses Sparkle's
installer and downloader XPC services. `scripts/preview-update.sh` shows the update window with a
made-up newer version from a local feed, to check the release notes before publishing.

**Disk changes.** When the app becomes active, `checkForExternalChanges` reloads clean tabs whose
files have changed on disk. It shows a banner on affected tabs with unsaved edits.

## Conventions

- **No literals in UI code.** Use `Strings` for user-facing text, `Shortcuts` for shortcuts, and
  `Theme` for colors. Get the app name from `AppInfo.name`. Menu items and palette commands for the
  same action share one constant.
- **Copy** uses plain language and one idea per sentence. Write for people who have never seen the
  code. Keep internal terms such as buffer, session, and snapshot out of the UI.
- **TextKit 2 only.** Accessing `NSTextView.layoutManager` silently switches the view to TextKit 1.
  Use `textLayoutManager` and `textContentStorage`.
- **Comments** explain intent or constraints that are hard to infer from the code. Leave routine
  behavior to the code itself.
- **Tests** cover the pure modules (`SlateCore`, `SessionStore`). Check the UI by running the app.
- **Project file.** `Slate.xcodeproj` is generated from `project.yml` with
  [XcodeGen](https://github.com/yonaskolb/XcodeGen). Run `xcodegen generate` after adding or removing
  files in `App/`. Files in `Packages/SlateKit` need no project changes.
- **Commits** use the imperative mood ("Add …", "Fix …"). Work on `main` unless a change needs review.

## Known pitfalls

These issues have taken time to diagnose.

- AppKit views do not clip by default on macOS 14+. The line-number ruler painted over the text
  until it set `clipsToBounds = true`.
- TextKit 2's `textViewportLayoutController.viewportRange` can be empty during layout. Determine
  which text is visible from the rectangle being drawn.
- AppKit draws text above and below the visible area in advance to keep scrolling smooth.
  Invalidate the whole view (`needsDisplay = true`) when highlights change so stale highlights
  do not appear after scrolling.
- `GlassEffectContainer` with `glassEffectID` morphing prevented unselected tabs from rendering.
  Apply plain glass only to the selected tab.
- A SwiftUI `List` takes focus on double-click and turns its selection blue. Use plain rows in
  the sidebar.
- Menus cannot receive Control-Tab from a focused text view. Tab cycling uses a local key monitor
  in `AppDelegate` that only handles the editor window (identifier `main`).
- A menu anchored at the window's right edge extends past it. Status bar pickers use popovers
  centered on their items.
- In the sandbox, `WKWebView` needs `com.apple.security.network.client` even for
  `loadHTMLString`. Without it the WebContent process dies and the preview stays blank.
- An `NSView` can only have one superview. When two SwiftUI views host the same scroll view, the
  last one to update takes it, even one that is about to go away. The left pane therefore stays
  the same view with or without a split; only the right pane comes and goes.
- `NSScrollView` lays the line-number ruler over the clip view and insets the content instead of
  narrowing it. Wrap width is the content width minus those insets, and it changes when the gutter
  gains a digit.
- The text view follows the scroll view's width and reflows the moment its frame changes. Read the
  paragraph at the top before that (`containerWillResize`) and scroll it back after the rewrap, or
  showing the sidebar or opening a split lands on other text.
- macOS 26 draws the toolbar differently over content that isn't in a scroll view. Keep every
  preview state (loading, invalid JSON) inside one, or the toolbar flashes on Raw/Preview switches.
  The toolbar also draws a background whenever the content is scrolled even slightly under it, so
  center short content with a minimum height (`GeometryReader` plus `.frame(minHeight:)`), not
  `.defaultScrollAnchor(.center)`. The anchor re-centers by scrolling, a fraction of a point each
  frame while the content resizes, and the toolbar flickers with it.
- A mirror must join the shared text storage only after its text view is set up. Configuring a
  text view restyles all the text it shows, which wipes the syntax colors.
- Memory-mapping a large file made opening slower, not faster: page faults during decoding cost
  more than one read.

## App icon

`App/AppIcon.icon` is an Icon Composer file. macOS 26 applies its own shape, shadow, and highlights.
`Tools/AppIcon.swift` draws both layers in code. One layer is the wood frame. The other is the slate
with chalk lines. Generate the layers with this command.

```bash
swiftc -O Tools/AppIcon.swift -o /tmp/appicon && /tmp/appicon App/AppIcon.icon/Assets layers
```

## Debug hooks

Debug builds read environment variables so you can check features without sending keystrokes.
See `App/DebugHooks.swift`.

- `SLATE_FIND_DEMO=<query>` opens find, runs the search, and steps through matches every 1.5 s.
- `SLATE_FIND_DEMO_HIDE=1` then closes find and scrolls to the top.
- `SLATE_SHOW_SETTINGS=1` opens Settings and switches to dark appearance after 4 s.
- `SLATE_DEMO=1` uses its own session folder and preferences and starts with sample tabs. It can
  run alongside your regular Slate instance. Set `SLATE_DEMO_APPEARANCE` to light or dark,
  `SLATE_DEMO_TABS=top` for tabs along the top, `SLATE_DEMO_TAB=<index>` to select a tab, and
  `SLATE_DEMO_SCENE` to find, palette, switcher or settings. The README screenshots use this mode
  with `SLATE_DEMO_APPEARANCE` set to light and dark.
- `SLATE_DEMO_FONT_SIZE` sets the editor font size (14 by default).
- `SLATE_DEMO_EXPAND=1` with the preview scene opens every row of a JSON tree.
- `SLATE_DEMO_THEME_LIGHT` and `SLATE_DEMO_THEME_DARK` pick the themes (Slate by default).
  `SLATE_DEMO_THEME_SWITCH=<light>,<dark>` switches to other themes after 3 seconds, to check that
  open tabs redraw.
- `SLATE_DEMO_OPEN=<folder>` opens every file in `<sandbox tmp>/<folder>`, in name order.
  `SLATE_DEMO_PIN=<indices>` pins tabs. `SLATE_DEMO_TYPE=<text>` types into the selected tab and
  `SLATE_DEMO_CARET=<line>,<column>` moves the caret. `SLATE_DEMO_TOOL=<name>` runs a text tool,
  such as `formatJSON`. `SLATE_DEMO_GOTO=<line>` jumps to a line and logs how long it took.
  `SLATE_DEMO_SNAPSHOT=<name>` draws the window into `<sandbox tmp>/<name>.png`, which works while
  the screen is locked but leaves out glass and web views.
- `SLATE_DEMO_ACTION=tabs|preview|split|new|close` moves the tabs, switches Raw/Preview, toggles a
  split, opens a tab or closes every tab after `SLATE_DEMO_ACTION_AT` seconds (default 3). SwiftUI animations don't run while the screen
  is locked, so the sidebar stays put in a snapshot then.
- `SLATE_DEMO_SCENE=preview` shows the selected tab's preview. `findtabs` searches all tabs for
  `SLATE_DEMO_QUERY` and, with `SLATE_DEMO_PICK=<index>`, picks a result. `split` splits the
  window; `SLATE_DEMO_SPLIT_TAB=<index>` puts another tab on the left, and
  `SLATE_DEMO_SPLIT_STEP` then runs close, focus, preview or find.
- `SLATE_DEMO_ACTIVATE=1` brings the demo window to the front so screenshots show it active. It
  takes focus, so use it only when nobody is using the Mac.
- `SLATE_UPDATE_CHECK=1` lets a debug build check for updates and logs what Sparkle does.
- `SLATE_UPDATE_FEED=<url>` checks that appcast on launch and shows the result, as Check for
  Updates… does. Sparkle writes its state (skipped version, last check) to the shared preferences;
  `scripts/preview-update.sh` removes it afterwards.
- `SLATE_DEMO_SCENE=start` shows the start page with recent files. `promo` plays the scripted tour
  used for the promo video and logs `PROMO <step> <time>` to stderr so the recording can be cut
  against it; `restore` only relaunches into the saved demo tabs. Both bring the demo window to the
  front, so run them only when nobody is using the Mac. In debug builds,
  `Document.debugPathAliases` shows sandbox paths as tidy ones in recordings.

## Releasing

`scripts/release.sh <version> [notes.txt]` archives a Release build and signs it with the team's
Developer ID certificate. It packages, notarizes, and staples the DMG, then writes a signed
`appcast.xml` next to it in `build/release/`. The notes file has one line per change; those lines
become the release notes shown in the update window. Supply notary credentials through
`NOTARY_PROFILE` (a `notarytool` keychain profile) or through `NOTARY_KEY`, `NOTARY_KEY_ID`, and
`NOTARY_ISSUER` (an App Store Connect API key). Publish both files with this command.

```bash
gh release create v<version> build/release/Slate-<version>.dmg build/release/appcast.xml --title "Slate <version>" --notes-file <notes>
```

Then run `scripts/update-homebrew.sh <version>`. It puts the new version and the published DMG's
checksum into the cask in [hadiyarajesh/homebrew-tap](https://github.com/hadiyarajesh/homebrew-tap).
The cask is marked `auto_updates`, so `brew upgrade` leaves existing copies to Sparkle.

Existing copies find updates through `SUFeedURL`, which points at the latest release's
`appcast.xml`, so every release must attach one. The appcast is signed with Sparkle's EdDSA key,
which lives in the login keychain under the account `slate`; `SUPublicEDKey` in `project.yml` is its
public half. Losing the private key means existing copies can no longer verify updates, so keep a
backup (`generate_keys --account slate -x <file>`) somewhere safe.

Before running the release script, bump `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in
`project.yml` and run `xcodegen generate`. The app reads its version from those settings.
