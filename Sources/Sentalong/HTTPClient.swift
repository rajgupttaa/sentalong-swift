import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Minimal HTTP abstraction so the SDK core can be tested without a server.
protocol SentalongHTTPClient {
    /// POSTs `jsonBody` with `Content-Type: application/json` and returns the
    /// raw response body. Throws on transport errors.
    func post(_ url: URL, jsonBody: Data) async throws -> Data
}

/// `URLSession`-backed client. Uses a continuation wrapper (rather than the
/// iOS 15+ `data(for:)` API) so it works back to iOS 13 / macOS 10.15.
struct URLSessionHTTPClient: SentalongHTTPClient {
    let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func post(_ url: URL, jsonBody: Data) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = jsonBody
        request.timeoutInterval = 15

        return try await withCheckedThrowingContinuation { continuation in
            let task = session.dataTask(with: request) { data, _, error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(returning: data ?? Data())
                }
            }
            task.resume()
        }
    }
}
