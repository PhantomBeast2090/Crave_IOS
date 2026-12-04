import Foundation

// =============================================================================
// RecentSearchStore
// Lightweight, privacy-conscious local persistence for user search history.
// Stores deduplicated queries most-recent-first, capped at 10 entries, clearable.
// =============================================================================

@MainActor
final class RecentSearchStore {
    private let defaults: UserDefaults
    private let storageKey: String
    private let maxEntries: Int

    init(
        defaults: UserDefaults = .standard,
        storageKey: String = "crave.recent_searches.v1",
        maxEntries: Int = 10
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
        self.maxEntries = maxEntries
    }

    func load() -> [String] {
        defaults.stringArray(forKey: storageKey) ?? []
    }

    @discardableResult
    func record(_ rawQuery: String) -> [String] {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else { return load() }

        var existing = load()
        existing.removeAll { $0.caseInsensitiveCompare(trimmed) == .orderedSame }
        existing.insert(trimmed, at: 0)
        if existing.count > maxEntries {
            existing = Array(existing.prefix(maxEntries))
        }
        defaults.set(existing, forKey: storageKey)
        return existing
    }

    @discardableResult
    func remove(_ query: String) -> [String] {
        var existing = load()
        existing.removeAll { $0.caseInsensitiveCompare(query) == .orderedSame }
        defaults.set(existing, forKey: storageKey)
        return existing
    }

    func clearAll() {
        defaults.removeObject(forKey: storageKey)
    }
}
