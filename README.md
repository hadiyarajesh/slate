# Slate

A fast, native text editor for macOS.

Use Slate for quick notes, commands, links, and the occasional file. Slate automatically keeps
unsaved tabs when you quit the app or restart your Mac.

| Light | Dark |
| --- | --- |
| ![Slate in light mode](docs/images/light.png) | ![Slate in dark mode](docs/images/dark.png) |

| Syntax coloring | Find |
| --- | --- |
| ![Kotlin with syntax coloring](docs/images/syntax.png) | ![Searching a log file](docs/images/find.png) |

## Features

- **Pick up where you left off.** When you reopen Slate, your tabs, text, and cursor positions are
  restored.
- **Keep tabs in the sidebar or along the top.** Drag tabs to reorder them. Press ⌘1–9 to jump to a
  tab or ⌃⇥ to go to the next one. Press ⇧⌘T to reopen a closed tab.
- **Handles large files.** Logs and data files of 100 MB open in a moment and scroll smoothly.
- **Syntax coloring** for Swift, Kotlin and Java, JavaScript and TypeScript, Python, SQL, shell,
  JSON, YAML, HTML and XML, Markdown, and logs. Matching brackets are outlined.
- **Preview JSON and Markdown.** Switch between the raw text and a rendered preview with ⌥⌘P.
  JSON opens as a tree you can expand and copy from. Invalid JSON shows the line where it breaks.
- **Text tools.** Format or minify JSON, sort lines, remove duplicates, change case, and encode or
  decode Base64 and URLs from the palette.
- **Split the window** with ⌘\ to see two tabs side by side, or two parts of one file.
- **Pin tabs** to keep them at the top of the list.
- **Drag files in** from Finder to open them in tabs, or pick one from Recent Files on the start
  page.
- **Find and replace as you type.** Use regular expressions, match case, or match whole words.
  Press ⇧⌘F to search all open tabs.
- **Run commands from the palette.** Press ⇧⌘P to run any command. Press ⌘P to switch tabs or jump
  to a line.
- **File settings are detected automatically.** Slate detects encoding, line endings, and
  indentation. You can change them from the status bar.
- **Built for macOS 26.** Slate uses Liquid Glass, supports light and dark appearances, and offers
  keyboard shortcuts for every action.

## Install

Download the latest DMG from [Releases](../../releases/latest). Open it and drag Slate to your
Applications folder. Slate is signed and notarized by Apple, and it updates itself.

Requires macOS 26 or later.

## Build from source

Open `Slate.xcodeproj` in Xcode 27 or later and press Run. If Xcode reports a signing error, choose
your own team, or Sign to Run Locally, under Signing & Capabilities.

To run the tests:

```bash
swift test --package-path Packages/SlateKit
```

The Xcode project is generated from `project.yml` with [XcodeGen](https://github.com/yonaskolb/XcodeGen).
You only need XcodeGen when you add or remove files. Run `xcodegen generate` after either change.

## Documentation

- [Architecture](docs/architecture.md) covers code organization, conventions, and release steps.
- [CLAUDE.md](CLAUDE.md) provides guidance for AI coding agents working on Slate.

## License

Slate is available under the [MIT License](LICENSE).
