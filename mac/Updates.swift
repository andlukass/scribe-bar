import AppKit
import Sparkle

@MainActor
final class Updates: NSObject, SPUUpdaterDelegate, SPUStandardUserDriverDelegate {
    private weak var session: Session?
    private var controller: SPUStandardUpdaterController?
    private var pendingInstall: (() -> Void)?

    func start(for session: Session) {
        guard controller == nil else { return }
        self.session = session
        let controller = SPUStandardUpdaterController(startingUpdater: false,
            updaterDelegate: self, userDriverDelegate: self)
        self.controller = controller
        controller.startUpdater()
        if controller.updater.automaticallyChecksForUpdates {
            controller.updater.checkForUpdatesInBackground()
        }
    }

    func check() {
        // Wait for the menu to dismiss before presenting or resuming Sparkle.
        DispatchQueue.main.async { [weak self] in
            guard let self, let controller = self.controller else { return }
            self.activateForManualCheck()
            controller.checkForUpdates(nil)
        }
    }

    private func activateForManualCheck() {
        if #available(macOS 14, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    nonisolated func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool,
                                                  forUpdate update: SUAppcastItem,
                                                  state: SPUUserUpdateState) {
        // A network request may finish after the menu bar app loses focus.
        guard handleShowingUpdate, state.userInitiated else { return }
        DispatchQueue.main.async { [weak self] in self?.activateForManualCheck() }
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock install: @escaping () -> Void) -> Bool {
        pendingInstall = install
        installWhenIdle()
        return true
    }

    private func installWhenIdle() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self, let session = self.session, let install = self.pendingInstall else { return }
            if session.stage != nil || session.result != nil || !session.input.isEmpty || NSApp.isActive {
                self.installWhenIdle()
                return
            }
            self.pendingInstall = nil
            install()
        }
    }
}

#if !arch(x86_64)
@MainActor
final class MenuDelegate: NSObject, NSApplicationDelegate {
    let session = Session()
    func applicationDidFinishLaunching(_ notification: Notification) {
        session.updates.start(for: session)
    }
}
#endif
