import Combine
import Observation
import Sparkle
import SwiftUI

/// Updates for the copy downloaded from GitHub, through Sparkle. The feed is the `appcast.xml`
/// attached to the latest GitHub release (see `scripts/release.sh`). Debug builds never check, so
/// test builds can't replace themselves with a release.
@Observable
final class Updater {
    @ObservationIgnored private let controller: SPUStandardUpdaterController
    @ObservationIgnored private var observers: Set<AnyCancellable> = []
    #if DEBUG
    @ObservationIgnored private let debugLog = UpdateDebugLog()
    #endif

    private(set) var canCheckForUpdates = false

    var automaticallyChecks: Bool {
        didSet {
            if controller.updater.automaticallyChecksForUpdates != automaticallyChecks {
                controller.updater.automaticallyChecksForUpdates = automaticallyChecks
            }
        }
    }

    init() {
        #if DEBUG
        // SLATE_UPDATE_CHECK=1 checks the real feed once, to test the sandboxed update helpers.
        // SLATE_UPDATE_FEED=<url> checks that feed instead and shows the result, like Check for
        // Updates… (scripts/preview-update.sh).
        let environment = ProcessInfo.processInfo.environment
        let start = environment["SLATE_UPDATE_CHECK"] != nil || environment["SLATE_UPDATE_FEED"] != nil
        #else
        let start = true
        let debugLog: SPUUpdaterDelegate? = nil
        #endif
        controller = SPUStandardUpdaterController(startingUpdater: start, updaterDelegate: debugLog, userDriverDelegate: nil)
        if start, ProcessInfo.processInfo.environment["SLATE_UPDATE_CHECK"] != nil {
            controller.updater.checkForUpdatesInBackground()
        }
        #if DEBUG
        if environment["SLATE_UPDATE_FEED"] != nil {
            DispatchQueue.main.async { [controller] in controller.checkForUpdates(nil) }
        }
        #endif
        automaticallyChecks = controller.updater.automaticallyChecksForUpdates
        controller.updater.publisher(for: \.canCheckForUpdates)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] in self?.canCheckForUpdates = $0 }
            .store(in: &observers)
    }

    func checkForUpdates() {
        controller.checkForUpdates(nil)
    }
}

#if DEBUG
/// Prints the outcome of each update check, for testing the update helpers from a debug build.
final class UpdateDebugLog: NSObject, SPUUpdaterDelegate {
    func feedURLString(for updater: SPUUpdater) -> String? {
        ProcessInfo.processInfo.environment["SLATE_UPDATE_FEED"]
    }

    func updater(_ updater: SPUUpdater, didFinishLoading appcast: SUAppcast) {
        NSLog("UPDATE appcast loaded with %d items", appcast.items.count)
    }

    func updater(_ updater: SPUUpdater, didFindValidUpdate item: SUAppcastItem) {
        NSLog("UPDATE found %@", item.displayVersionString)
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
        NSLog("UPDATE none: %@", error.localizedDescription)
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
        NSLog("UPDATE aborted: %@", (error as NSError).description)
    }
}
#endif
