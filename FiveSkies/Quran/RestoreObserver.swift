import Combine
import Foundation

/// Tells a store that stays in memory to read its saved values again after a backup was
/// restored. Without it the store would save its old list over the restored one.
enum RestoreObserver {
    /// Keep the returned value for as long as the store lives.
    static func observe(
        center: NotificationCenter = .default,
        _ reload: @escaping @MainActor () -> Void
    ) -> AnyCancellable {
        center.publisher(for: .fiveSkiesBackupRestored)
            .receive(on: DispatchQueue.main)
            .sink { _ in
                MainActor.assumeIsolated {
                    reload()
                }
            }
    }
}
