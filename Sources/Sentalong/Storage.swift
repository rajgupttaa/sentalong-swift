import Foundation

/// Key-value persistence used by the SDK.
///
/// The production implementation is backed by `UserDefaults`; tests inject
/// an in-memory fake so no state leaks between test cases.
public protocol SentalongStorage {
    func string(forKey key: String) -> String?
    func set(_ value: String, forKey key: String)
    func removeValue(forKey key: String)
}

/// Storage keys shared across all Sentalong SDKs.
enum StorageKey {
    static let cid = "sentalong.cid"
    static let cidExpiresAt = "sentalong.cid_expires_at"
}

/// `UserDefaults`-backed storage (the default).
public struct UserDefaultsStorage: SentalongStorage {
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func string(forKey key: String) -> String? {
        defaults.string(forKey: key)
    }

    public func set(_ value: String, forKey key: String) {
        defaults.set(value, forKey: key)
    }

    public func removeValue(forKey key: String) {
        defaults.removeObject(forKey: key)
    }
}

/// In-memory storage, useful for tests and previews.
public final class InMemoryStorage: SentalongStorage {
    private var values: [String: String] = [:]
    private let lock = NSLock()

    public init() {}

    public func string(forKey key: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return values[key]
    }

    public func set(_ value: String, forKey key: String) {
        lock.lock(); defer { lock.unlock() }
        values[key] = value
    }

    public func removeValue(forKey key: String) {
        lock.lock(); defer { lock.unlock() }
        values[key] = nil
    }
}
