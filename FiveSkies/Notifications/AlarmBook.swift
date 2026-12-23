import Foundation

/// The phone's alarms as one module sees them: only its own, never another module's or the test
/// alarm. AlarmKit sits behind the three closures, so the rules below run in tests on a made up
/// phone that refuses alarms.
struct AlarmBook {
    struct Entry: Equatable {
        let id: UUID
        let isRinging: Bool
    }

    let entries: @MainActor () -> [Entry]
    let cancel: @MainActor (UUID) -> Void
    /// Throws when the phone refuses the alarm, for example because it holds too many.
    let add: @MainActor (UUID) async throws -> Void
}

/// One alarm to have on the phone. `signature` is everything that makes it what it is, so an alarm
/// already set with the same one is left alone.
struct WantedAlarm: Equatable {
    let id: UUID
    let signature: String
}

/// Makes a module's alarms match a list. Shared by the prayer alarms and the night alarm.
enum AlarmKeeper {
    /// Cancels alarms that are no longer wanted or changed, keeps the ones that are right and the
    /// one ringing now, and adds the missing ones in the order given. Nothing is added after the
    /// first refusal. Returns the wanted ids the phone holds: the caller sends a notification for
    /// every other one, so nothing rings twice and nothing goes missing.
    /// The signatures are kept in `defaults` under `signaturesKey`.
    @MainActor
    static func sync(
        _ wanted: [WantedAlarm],
        in book: AlarmBook,
        defaults: UserDefaults,
        signaturesKey: String
    ) async -> Set<UUID> {
        let stored = (defaults.dictionary(forKey: signaturesKey) as? [String: String]) ?? [:]
        let signatures = Dictionary(wanted.map { ($0.id, $0.signature) }, uniquingKeysWith: { first, _ in first })
        var held: Set<UUID> = []
        for entry in book.entries() {
            if let signature = signatures[entry.id], entry.isRinging || stored[entry.id.uuidString] == signature {
                held.insert(entry.id)
            } else if !entry.isRinging {
                book.cancel(entry.id)
            }
        }
        for alarm in wanted where !held.contains(alarm.id) {
            do {
                try await book.add(alarm.id)
                held.insert(alarm.id)
            } catch {
                break
            }
        }
        defaults.set(
            Dictionary(uniqueKeysWithValues: held.map { ($0.uuidString, signatures[$0] ?? "") }),
            forKey: signaturesKey
        )
        return held
    }

    /// Cancels every alarm but the one ringing now, and forgets the signatures.
    @MainActor
    static func clear(_ book: AlarmBook, defaults: UserDefaults, signaturesKey: String) {
        for entry in book.entries() where !entry.isRinging {
            book.cancel(entry.id)
        }
        defaults.removeObject(forKey: signaturesKey)
    }
}
