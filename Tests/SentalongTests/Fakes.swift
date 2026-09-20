import Foundation
@testable import Sentalong

/// Protocol-injected fake network layer: records every request and returns a
/// canned result, so the SDK core is tested without a server.
final class FakeHTTPClient: SentalongHTTPClient {
    struct Request {
        let url: URL
        let body: [String: Any]
    }

    private let lock = NSLock()
    private var _requests: [Request] = []

    /// The result to return from the next `post` calls.
    var result: Result<Data, Error> = .success(Data("{\"ok\":false}".utf8))

    var requests: [Request] {
        lock.lock(); defer { lock.unlock() }
        return _requests
    }

    func respond(with json: String) {
        result = .success(Data(json.utf8))
    }

    func failWithNetworkError() {
        result = .failure(URLError(.notConnectedToInternet))
    }

    private func record(_ request: Request) {
        lock.lock(); defer { lock.unlock() }
        _requests.append(request)
    }

    func post(_ url: URL, jsonBody: Data) async throws -> Data {
        let body = (try? JSONSerialization.jsonObject(with: jsonBody) as? [String: Any]) ?? [:]
        record(Request(url: url, body: body))
        return try result.get()
    }
}

/// Builds a fully wired client with fake storage, fake network and a
/// controllable clock.
func makeClient(
    now: Date = Date(timeIntervalSince1970: 1_770_000_000)
) -> (client: SentalongClient, http: FakeHTTPClient, storage: InMemoryStorage) {
    let http = FakeHTTPClient()
    let storage = InMemoryStorage()
    let client = SentalongClient(storage: storage, httpClient: http, now: { now })
    client.configure(baseUrl: "https://merchant.example.com", programId: "prg_test123")
    return (client, http, storage)
}
