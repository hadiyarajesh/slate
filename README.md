<h3><img src="assets/icon.png" width="64" align="left" alt="Slate app icon">Slate</h3>
A modern, lightweight, and powerful text editor for macOS.<br clear="left">

---

Slate combines a clean, native macOS experience with powerful editing capabilities. Built for speed,
simplicity, and productivity, it offers syntax highlighting, large file support, integrated
previews, advanced text manipulation, and persistent editing sessions.

https://github.com/user-attachments/assets/c401542d-24c9-43a2-b224-323ff292d244

![Slate in light mode, previewing JSON as a tree](assets/light.png)

![Slate in dark mode](assets/dark.png)

## Features

- **Persistent Sessions** — Automatically restore open tabs, unsaved changes, and cursor positions
  across app launches and system restarts.
- **Flexible Tab Management** — Choose between horizontal and vertical tabs, reorder with drag and
  drop, pin important tabs, and reopen closed tabs.
- **High-Performance Editing** — Open and edit large files of 100 MB and more with smooth scrolling
  and responsive performance.
- **Syntax Highlighting** — Built-in support for Swift, Kotlin, Java, JavaScript, TypeScript, Python,
  SQL, Shell, JSON, YAML, HTML, XML, Markdown, and more.
- **Integrated Previews** — Render Markdown and explore JSON through an interactive, expandable tree
  view.
- **Advanced Text Tools** — Format and minify JSON, sort lines, remove duplicates, transform text
  case, and encode or decode Base64 and URLs.
- **Split Editor** — Work with multiple documents side by side or view different sections of the
  same document.
- **Advanced Search & Replace** — Search across open documents with regular expressions, case
  sensitivity, and whole-word matching.
- **Command Palette & Quick Navigation** — Access editor commands, switch between documents, and
  navigate to specific lines without leaving your keyboard.
- **Intelligent File Handling** — Automatically detect character encoding, line endings, and
  indentation.
- **Customizable Themes** — Personalize your editing experience with a collection of light and dark
  themes.
- **Keyboard-First Experience** — Comprehensive keyboard shortcuts for efficient editing and
  navigation.
- **Native macOS Design** — Built with a modern Liquid Glass interface that integrates naturally
  with macOS.

## Download

Download the latest DMG from [Releases](../../releases/latest), open it, and drag Slate into your
Applications folder.

Or install it with [Homebrew](https://brew.sh):

```bash
brew install --cask hadiyarajesh/tap/slate
```

**System requirements:** macOS 26 or later.

## Build from Source

Open `Slate.xcodeproj` in Xcode 26 or later and run the project.

If you encounter a signing error, select your development team or choose Sign to Run Locally under
Signing & Capabilities.

To run the tests:

```bash
swift test --package-path Packages/SlateKit
```

## Documentation

- [Architecture](docs/architecture.md) — Project structure, architectural conventions, and release
  process.
- [CLAUDE.md](CLAUDE.md) — Development guidelines for AI coding agents working on Slate.

## License

Slate is open-source software available under the [MIT License](LICENSE).
