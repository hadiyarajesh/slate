import AppKit
import WorkspaceFeature

final class AppDelegate: NSObject, NSApplicationDelegate {
    let workspace: Workspace = {
        #if DEBUG
        if let demo = DebugHooks.makeWorkspace() { return demo }
        #endif
        return Workspace()
    }()
    let updater = Updater()

    func applicationWillFinishLaunching(_ notification: Notification) {
        // Restore before Finder open events arrive, so opened files join the restored tabs.
        workspace.restoreSession()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        workspace.settings.applyAppearance()
        installTabCycling()
        #if DEBUG
        DebugHooks.run(workspace)
        #endif
    }

    /// Control-Tab and Control-Shift-Tab step through tabs, wrapping at the ends. A local key
    /// monitor sees them before the text view, which would otherwise move focus out of the editor.
    private func installTabCycling() {
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, event.keyCode == 48 /* Tab */,
                  event.window?.identifier?.rawValue.hasPrefix("main") == true  // the editor window, not Settings
            else { return event }
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            switch modifiers {
            case [.control]: workspace.selectAdjacentTab(offset: 1)
            case [.control, .shift]: workspace.selectAdjacentTab(offset: -1)
            default: return event
            }
            return nil
        }
    }


    func application(_ application: NSApplication, open urls: [URL]) {
        workspace.open(urls)
        NSApp.activate()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        workspace.checkForExternalChanges()
    }

    func applicationDidResignActive(_ notification: Notification) {
        workspace.saveSessionSoon()
    }

    /// No "save changes?" on quit: unsaved tabs are written to app storage and come back next launch.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        workspace.flushSessionNow()
        return .terminateNow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}
