import SwiftUI
import SlateResources

public struct PaletteItem: Identifiable {
    public let id: String
    public let title: String
    public let subtitle: String?
    public let shortcut: String?
    public let section: String
    /// Parts of `title` to mark, as UTF-16 ranges: the matches in find-in-tabs results.
    public let titleHighlights: [NSRange]
    public let action: () -> Void

    public init(id: String, title: String, titleHighlights: [NSRange] = [], subtitle: String? = nil, shortcut: String? = nil, section: String, action: @escaping () -> Void) {
        self.id = id
        self.title = title
        self.titleHighlights = titleHighlights
        self.subtitle = subtitle
        self.shortcut = shortcut
        self.section = section
        self.action = action
    }
}

public enum FuzzyMatch {
    /// Subsequence match score, higher is better; nil when not every query character appears in order.
    /// Rewards consecutive characters and matches at word starts, so "dupl" ranks "Duplicate Line" first.
    public static func score(_ query: String, in text: String) -> Int? {
        let needle = Array(query.lowercased().filter { !$0.isWhitespace })
        guard !needle.isEmpty else { return 0 }
        let hay = Array(text.lowercased())
        var score = 0, n = 0, previous = -2
        for (i, character) in hay.enumerated() where n < needle.count && character == needle[n] {
            score += 1
            if i == previous + 1 { score += 4 }
            if i == 0 || !hay[i - 1].isLetter { score += 6 }
            previous = i
            n += 1
        }
        return n == needle.count ? score - hay.count / 10 : nil
    }

    /// Keeps matching items, best first, preserving the original order for ties.
    public static func filter(_ items: [PaletteItem], query: String) -> [PaletteItem] {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return items }
        return items.enumerated()
            .compactMap { offset, item in score(trimmed, in: item.title).map { (item, $0, offset) } }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.2 < $1.2 }
            .map(\.0)
    }
}

/// Spotlight-style palette used for both the command palette and the tab switcher.
public struct PaletteView: View {
    private let placeholder: String
    private let items: (String) -> [PaletteItem]
    private let onDismiss: () -> Void
    @State private var query: String
    @State private var selectedIndex = 0
    @FocusState private var focused: Bool
    @State private var listHeight: CGFloat = 0

    public init(placeholder: String, initialQuery: String = "", items: @escaping (String) -> [PaletteItem], onDismiss: @escaping () -> Void) {
        self.placeholder = placeholder
        self.items = items
        self.onDismiss = onDismiss
        _query = State(initialValue: initialQuery)
    }

    public var body: some View {
        let results = items(query)
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField(placeholder, text: $query)
                    .textFieldStyle(.plain)
                    .font(.system(size: 17))
                    .focused($focused)
                    .onSubmit { run(results) }
                    .onKeyPress(.downArrow) { move(1, in: results); return .handled }
                    .onKeyPress(.upArrow) { move(-1, in: results); return .handled }
                    .onKeyPress(.escape) { onDismiss(); return .handled }
            }
            .padding(.horizontal, 18)
            .frame(height: 52)

            if !results.isEmpty {
                Divider()
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 1) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, item in
                                if index == 0 || results[index - 1].section != item.section {
                                    Text(item.section)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 12)
                                        .padding(.top, index == 0 ? 4 : 10)
                                        .padding(.bottom, 2)
                                }
                                row(item, isSelected: index == selectedIndex)
                                    .id(item.id)
                                    .onTapGesture { item.action(); onDismiss() }
                                    .onHover { if $0 { selectedIndex = index } }
                            }
                        }
                        .padding(6)
                        .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { listHeight = $0 }
                    }
                    .frame(height: min(max(listHeight, 44), 380))
                    .scrollBounceBehavior(.basedOnSize)
                    .onChange(of: selectedIndex) {
                        if results.indices.contains(selectedIndex) { proxy.scrollTo(results[selectedIndex].id) }
                    }
                }
            }
        }
        .frame(width: 620)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
        .shadow(color: Theme.paletteShadow, radius: 30, y: 12)
        // The overlay isn't in the window yet during onAppear, so focus a moment later.
        .task {
            try? await Task.sleep(for: .milliseconds(30))
            focused = true
        }
        .onChange(of: query) { selectedIndex = 0 }
    }

    private func title(of item: PaletteItem, isSelected: Bool) -> AttributedString {
        var title = AttributedString(item.title)
        for highlight in item.titleHighlights {
            guard let range = Range(highlight, in: title) else { continue }
            title[range].backgroundColor = isSelected ? Theme.paletteMatchSelectedFill : Theme.paletteMatchFill
        }
        return title
    }

    private func row(_ item: PaletteItem, isSelected: Bool) -> some View {
        HStack(spacing: 10) {
            Text(title(of: item, isSelected: isSelected)).fontWeight(.medium).lineLimit(1)
            if let subtitle = item.subtitle {
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(isSelected ? Theme.selectedRowSubtitle : Theme.rowSubtitle)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 12)
            if let shortcut = item.shortcut {
                Text(shortcut)
                    .font(.system(size: 12))
                    .foregroundStyle(isSelected ? Theme.selectedRowShortcut : Theme.rowSubtitle)
            }
        }
        .foregroundStyle(isSelected ? Theme.selectedRowText : Theme.rowText)
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(isSelected ? Theme.selectedRowFill : Color.clear, in: .rect(cornerRadius: 10))
        .contentShape(.rect)
    }

    private func move(_ delta: Int, in results: [PaletteItem]) {
        guard !results.isEmpty else { return }
        selectedIndex = (selectedIndex + delta + results.count) % results.count
    }

    private func run(_ results: [PaletteItem]) {
        guard results.indices.contains(selectedIndex) else { return }
        results[selectedIndex].action()
        onDismiss()
    }
}
