import SlateResources
import SwiftUI
import WorkspaceFeature

@main
struct SlateApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window(AppInfo.name, id: "main") {
            WorkspaceView(workspace: appDelegate.workspace)
                .frame(minWidth: 620, minHeight: 380)
        }
        .defaultSize(width: 1180, height: 760)
        .commands {
            SlateCommands(workspace: appDelegate.workspace)
            CommandGroup(after: .appInfo) {
                Button(Strings.Command.checkForUpdates) { appDelegate.updater.checkForUpdates() }
                    .disabled(!appDelegate.updater.canCheckForUpdates)
            }
        }

        Settings {
            SettingsView(settings: appDelegate.workspace.settings,
                         automaticUpdates: Bindable(appDelegate.updater).automaticallyChecks)
        }
    }
}
