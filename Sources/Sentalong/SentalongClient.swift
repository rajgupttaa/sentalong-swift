import Foundation

/// Internal engine behind the static `Sentalong` API. Holds configuration,
/// storage and the HTTP client so all of it can be injected in tests.
final class SentalongClient {
    struct Config {
        let baseURL: URL
        let programId: String
        let urlParam: String
    }

    private let captureQueue = CaptureQueue()
    private let lock = NSLock()
    private var _config: Config?

    let storage: SentalongStorage
    let httpClient: SentalongHTTPClient
    /// Injectable clock for expiry tests.
    let now: () -> Date

    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    init(
        storage: SentalongStorage = UserDefaultsStorage(),
        httpClient: SentalongHTTPClient = URLSessionHTTPClient(),
        now: @escaping () -> Date = { Date() }
    ) {
        self.storage = storage
        self.httpClient = httpClient
        self.now = now
    }

    // MARK: - Configuration

    func configure(baseUrl: String, programId: String, urlParam: String = "via") {
        guard let url = URL(string: baseUrl), url.scheme != nil else {
            log("invalid baseUrl \"\(baseUrl)\" — configure skipped")
            return
        }
        lock.lock()
        _config = Config(baseURL: url, programId: programId, urlParam: urlParam)
        lock.unlock()
    }

    var config: Config? {
        lock.lock(); defer { lock.unlock() }
        return _config
    }

    // MARK: - Click handling

    /// Parses a deep link / universal link, reports the click and persists the
    /// returned cid. Never throws; any failure returns `nil`.
    @discardableResult
    func handleURL(_ url: URL) async -> String? {
        await captureQueue.run { await self.captureURL(url) }
    }

    private func captureURL(_ url: URL) async -> String? {
        guard let config = config else {
            log("handleURL called before configure — ignoring")
            return nil
        }

        let params = ClickParams.extract(from: url, urlParam: config.urlParam)
        guard let via = params.via else {
            return nil
        }

        var body: [String: String] = [
            "program": config.programId,
            "via": via,
            "url": String(url.absoluteString.prefix(ClickParams.maxURLLength)),
        ]
        if let subId = params.subId {
            body["sub_id"] = subId
        }
        for (key, value) in params.adIds {
            body[key] = value
        }

        guard let response = await postJSON(path: "/t/click", body: body),
              response["ok"] as? Bool == true
        else {
            return nil
        }

        if via == "test" {
            log("test click received")
            return nil
        }
        guard let cid = response["cid"] as? String, !cid.isEmpty else { return nil }
        if response["attribution"] as? String == "first_click", let original = storedCid() { return original }
        let rawDays = (response["cookieDays"] as? NSNumber)?.doubleValue ?? 30
        let cookieDays = rawDays.isFinite && rawDays > 0 ? rawDays : 30
        let expiresAt = now().addingTimeInterval(cookieDays * 86_400)
        storage.set(cid, forKey: StorageKey.cid)
        storage.set(Self.isoFormatter.string(from: expiresAt), forKey: StorageKey.cidExpiresAt)
        return cid
    }

    // MARK: - Identify / qualify

    func identify(email: String, externalId: String? = nil) async -> String? {
        guard let cid = storedCid() else { return nil }

        var body: [String: String] = ["cid": cid, "email": email]
        if let externalId = externalId {
            body["externalId"] = externalId
        }

        guard let response = await postJSON(path: "/t/identify", body: body),
              response["ok"] as? Bool == true,
              let referralId = response["referralId"] as? String
        else {
            return nil
        }
        // The cid stays stored: repeat identify calls are idempotent
        // server-side, and later qualify() calls still need it.
        return referralId
    }

    func qualify(stage: Sentalong.Stage) async -> Bool {
        guard let cid = storedCid() else { return false }

        let body = ["cid": cid, "stage": stage.rawValue]
        guard let response = await postJSON(path: "/t/qualify", body: body) else {
            return false
        }
        return response["ok"] as? Bool == true
    }

    // MARK: - Stored cid

    /// Returns the stored cid, discarding (and clearing) it when expired.
    func storedCid() -> String? {
        guard let cid = storage.string(forKey: StorageKey.cid) else { return nil }
        guard !cid.isEmpty,
              let iso = storage.string(forKey: StorageKey.cidExpiresAt),
              let expiresAt = Self.isoFormatter.date(from: iso),
              expiresAt > now() else {
            storage.removeValue(forKey: StorageKey.cid)
            storage.removeValue(forKey: StorageKey.cidExpiresAt)
            return nil
        }
        return cid
    }

    // MARK: - Helpers

    private func postJSON(path: String, body: [String: String]) async -> [String: Any]? {
        guard let config = config,
              let url = URL(string: path, relativeTo: config.baseURL),
              let data = try? JSONSerialization.data(withJSONObject: body)
        else {
            return nil
        }
        do {
            let responseData = try await httpClient.post(url.absoluteURL, jsonBody: data)
            return try JSONSerialization.jsonObject(with: responseData) as? [String: Any]
        } catch {
            log("network error on \(path): \(error.localizedDescription)")
            return nil
        }
    }

    private func log(_ message: String) {
        print("Sentalong: \(message)")
    }
}


/// Serialize complete captures, including network and persistence, without
/// holding a thread lock across suspension points.
private actor CaptureQueue {
    private var pending: Task<String?, Never>?
    func run(_ operation: @escaping () async -> String?) async -> String? {
        let previous = pending
        let task = Task { _ = await previous?.value; return await operation() }
        pending = task
        return await task.value
    }
}
