import AppKit
import Sparkle

@MainActor
final class Updates: NSObject, SPUUpdaterDelegate {
    private weak var session: Session?
    private var controller: SPUStandardUpdaterController?
    private var pendingInstall: (() -> Void)?

    func start(for session: Session) {
        guard controller == nil else { return }
        self.session = session
        // Preserve the local engine location across portable Apple Silicon updates.
        if let location = Bundle.main.url(forResource: "whisper-root", withExtension: nil),
           let root = try? String(contentsOf: location, encoding: .utf8) {
            UserDefaults.standard.set(root, forKey: "whisperRoot")
        }
        let controller = SPUStandardUpdaterController(startingUpdater: false,
            updaterDelegate: self, userDriverDelegate: nil)
        self.controller = controller
        controller.startUpdater()
        if controller.updater.automaticallyChecksForUpdates {
            controller.updater.checkForUpdatesInBackground()
        }
    }

    func check() { controller?.checkForUpdates(nil) }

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
