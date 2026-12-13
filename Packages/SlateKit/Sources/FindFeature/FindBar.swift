import SwiftUI
import SlateResources

/// Floating find and replace panel shown over the top-right of the editor.
public struct FindBar: View {
    @Bindable var model: FindModel
    @FocusState private var focus: Field?

    private enum Field { case find, replace }

    public init(model: FindModel) {
        self.model = model
    }

    public var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 4) {
                field {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(Strings.Find.title, text: $model.query)
                        .textFieldStyle(.plain)
                        .focused($focus, equals: .find)
                        .onSubmit { model.next() }
                        .onKeyPress(.return, phases: .down) { press in
                            guard press.modifiers.contains(.shift) else { return .ignored }
                            model.previous()
                            return .handled
                        }
                    Text(model.statusText)
                        .font(.caption)
                        .monospacedDigit()
                        .foregroundStyle(model.errorMessage == nil ? Theme.findStatusText : Theme.findErrorText)
                        .fixedSize()
                }
                OptionToggle(label: "Aa", help: Strings.Command.matchCase, shortcut: Shortcuts.matchCase.display, isOn: $model.matchCase)
                OptionToggle(label: ".*", help: Strings.Command.regularExpression, shortcut: Shortcuts.regularExpression.display, isOn: $model.isRegex)
                OptionToggle(label: "W", help: Strings.Command.wholeWord, shortcut: Shortcuts.wholeWord.display, isOn: $model.wholeWord)
                IconButton(systemImage: "chevron.up", help: Strings.Find.previousMatch, shortcut: Shortcuts.findPrevious.display) { model.previous() }
                IconButton(systemImage: "chevron.down", help: Strings.Find.nextMatch, shortcut: Shortcuts.findNext.display) { model.next() }
                IconButton(systemImage: model.showsReplace ? "arrow.left.arrow.right.square.fill" : "arrow.left.arrow.right.square",
                           help: model.showsReplace ? Strings.Find.hideReplace : Strings.Find.showReplace, shortcut: Shortcuts.findAndReplace.display) { model.showsReplace.toggle() }
                IconButton(systemImage: "xmark", help: Strings.Find.close, shortcut: Shortcuts.escape.display) { model.hide() }
            }
            if model.showsReplace {
                HStack(spacing: 6) {
                    field {
                        TextField(Strings.Find.replacePlaceholder, text: $model.replacement)
                            .textFieldStyle(.plain)
                            .focused($focus, equals: .replace)
                            .onSubmit { model.replaceCurrent() }
                    }
                    Button(Strings.Find.replace) { model.replaceCurrent() }
                        .disabled(model.matches.isEmpty)
                        .hoverHint(Strings.Command.replaceAndFindNext, shortcut: Shortcuts.replaceAndFindNext.display)
                    Button(Strings.Find.all) { model.replaceAll() }
                        .disabled(model.matches.isEmpty)
                        .hoverHint(Strings.Command.replaceAll, shortcut: Shortcuts.replaceAll.display)
                }
                .controlSize(.regular)
            }
        }
        .padding(8)
        .frame(width: 470)
        .glassEffect(.regular, in: .rect(cornerRadius: 16))
        .onExitCommand { model.hide() }
        .onAppear { focus = .find }
        .onChange(of: model.focusRequest) { focus = .find }
    }

    private func field<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 6) { content() }
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(.quaternary.opacity(0.7), in: .rect(cornerRadius: 8))
    }
}

private struct OptionToggle: View {
    let label: String
    let help: String
    let shortcut: String
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            Text(label)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .frame(width: 26, height: 26)
                .foregroundStyle(isOn ? Theme.optionOnText : Theme.optionOffText)
                .background(isOn ? Theme.optionOnFill : Color.clear, in: .rect(cornerRadius: 7))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHint(help, shortcut: shortcut)
        .accessibilityLabel(help)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct IconButton: View {
    let systemImage: String
    let help: String
    let shortcut: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 12, weight: .medium))
                .frame(width: 24, height: 26)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .hoverHint(help, shortcut: shortcut)
        .accessibilityLabel(help)
    }
}

extension View {
    /// A name-and-shortcut hint shown under the control after a short hover. System tooltips don't
    /// appear here because the bar floats over the AppKit text view.
    func hoverHint(_ title: String, shortcut: String) -> some View {
        modifier(HoverHint(title: title, shortcut: shortcut))
    }
}

private struct HoverHint: ViewModifier {
    let title: String
    let shortcut: String
    @State private var isHovering = false
    @State private var isShown = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                isHovering = hovering
                if !hovering { isShown = false }
            }
            .task(id: isHovering) {
                guard isHovering else { return }
                try? await Task.sleep(for: .milliseconds(450))
                if !Task.isCancelled { withAnimation(.easeOut(duration: 0.12)) { isShown = true } }
            }
            .overlay(alignment: .top) {
                if isShown {
                    HStack(spacing: 8) {
                        Text(title)
                        Text(shortcut).foregroundStyle(.secondary)
                    }
                    .font(.system(size: 11.5))
                    .fixedSize()
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .glassEffect(.regular, in: .capsule)
                    .offset(y: 34)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
            .zIndex(isShown ? 1 : 0)
    }
}
