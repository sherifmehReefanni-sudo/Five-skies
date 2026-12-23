import Combine
import SwiftUI

/// Counts restored backups for a screen that is showing saved values. `RestoreObserver` does the listening.
final class BackupRestoreTicker: ObservableObject {
    @Published private(set) var count = 0
    private var observer: AnyCancellable?

    init(center: NotificationCenter = .default) {
        observer = RestoreObserver.observe(center: center) { [weak self] in
            self?.count += 1
        }
    }
}

private struct BackupReloadModifier: ViewModifier {
    let reload: () -> Void

    @StateObject private var ticker = BackupRestoreTicker()

    // Written out because the private @StateObject above would make the memberwise init private.
    init(reload: @escaping () -> Void) {
        self.reload = reload
    }

    func body(content: Content) -> some View {
        content.onChange(of: ticker.count) { _, _ in
            reload()
        }
    }
}

extension View {
    /// Runs `reload` after a backup was restored. For a screen that keeps saved values in its own
    /// state: without it, the screen would show the old ones, and its next change could save an old
    /// copy over the restored one.
    func onBackupRestored(_ reload: @escaping () -> Void) -> some View {
        modifier(BackupReloadModifier(reload: reload))
    }
}
