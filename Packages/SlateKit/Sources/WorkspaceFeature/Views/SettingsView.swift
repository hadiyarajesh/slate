import EditorKit
import SlateCore
import SwiftUI
import SlateResources

public struct SettingsView: View {
    @Bindable var settings: AppSettings
    /// Set by builds that update themselves; nil hides the Updates section.
    private let automaticUpdates: Binding<Bool>?

    public init(settings: AppSettings, automaticUpdates: Binding<Bool>? = nil) {
        self.settings = settings
        self.automaticUpdates = automaticUpdates
    }

    /// Common sizes for quick jumps; ⌘+ and ⌘− still step by one point, so the current size is
    /// always listed even when it's in between.
    private var fontSizes: [Int] {
        let common = [10, 11, 12, 13, 14, 15, 16, 18, 20, 22, 24, 28, 32, 36]
        return Array(Set(common + [Int(settings.fontSize)])).sorted()
    }

    private var fontSize: Binding<Int> {
        Binding(get: { Int(settings.fontSize) }, set: { settings.fontSize = Double($0) })
    }

    public var body: some View {
        Form {
            Section {
                Picker(Strings.Settings.appearance, selection: $settings.appearance) {
                    Text(Strings.Settings.appearanceSystem).tag(AppearanceMode.system)
                    Text(Strings.Settings.appearanceLight).tag(AppearanceMode.light)
                    Text(Strings.Settings.appearanceDark).tag(AppearanceMode.dark)
                }
                .pickerStyle(.segmented)
                // Following macOS needs a theme for each mode; otherwise only the one in use matters.
                // The hidden mode keeps its choice.
                if settings.appearance != .dark {
                    Picker(settings.appearance == .system ? Strings.Settings.lightTheme : Strings.Settings.theme,
                           selection: $settings.lightTheme) {
                        ForEach(LightTheme.allCases) { Text($0.name).tag($0) }
                    }
                }
                if settings.appearance != .light {
                    Picker(settings.appearance == .system ? Strings.Settings.darkTheme : Strings.Settings.theme,
                           selection: $settings.darkTheme) {
                        ForEach(DarkTheme.allCases) { Text($0.name).tag($0) }
                    }
                }
            }
            Section(Strings.Settings.editorSection) {
                Picker(Strings.Settings.fontSize, selection: fontSize) {
                    ForEach(fontSizes, id: \.self) { Text(Strings.Settings.points($0)).tag($0) }
                }
                Toggle(Strings.Settings.wrapLongLines, isOn: $settings.wrapLines)
                Toggle(Strings.Settings.showLineNumbers, isOn: $settings.showLineNumbers)
                Toggle(Strings.Settings.highlightCurrentLine, isOn: $settings.highlightCurrentLine)
                Picker(Strings.Settings.indentationForNewTabs, selection: $settings.defaultIndentation) {
                    ForEach(Indentation.menuChoices, id: \.self) { Text($0.label).tag($0) }
                }
            }
            Section(Strings.Settings.windowSection) {
                Picker(Strings.Settings.tabs, selection: $settings.tabsOnTop) {
                    Text(Strings.Settings.tabsInSidebar).tag(false)
                    Text(Strings.Settings.tabsAlongTop).tag(true)
                }
                .pickerStyle(.radioGroup)
            }
            if let automaticUpdates {
                Section(Strings.Settings.updatesSection) {
                    Toggle(Strings.Settings.checkAutomatically, isOn: automaticUpdates)
                }
            }
            Section {
                Text(Strings.Settings.autosaveNote(AppInfo.name))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)   // everything fits; without this a scroll bar shows when scroll bars are set to always show
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }
}
