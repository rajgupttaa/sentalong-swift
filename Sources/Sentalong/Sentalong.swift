import Foundation

/// Sentalong referral-tracking SDK.
///
/// A thin client over Sentalong's public tracking API. Call
/// ``configure(baseUrl:programId:urlParam:)`` once at launch, feed every
/// incoming deep link / universal link to ``handleURL(_:)``, then call
/// ``identify(email:externalId:)`` when the user signs up and
/// ``qualify(_:)`` as they hit milestones.
///
/// The SDK never generates PII — it sends only what the host app passes in.
/// No analytics, no fingerprinting, no device identifiers.
public enum Sentalong {
    /// Qualification stages accepted by the server.
    public enum Stage: String {
        case signup
        case onboarded
        case demo
    }

    /// Shared engine. Replaceable from tests (via `@testable import`) so the
    /// static API can be exercised with fake storage and networking.
    static var client = SentalongClient()

    /// Stores the SDK configuration.
    ///
    /// - Parameters:
    ///   - baseUrl: The merchant's Sentalong origin, e.g. `"https://sentalong.com"`.
    ///   - programId: Your program id (`"prg_…"`).
    ///   - urlParam: The query parameter carrying the partner handle.
    ///     Defaults to `"via"`.
    public static func configure(baseUrl: String, programId: String, urlParam: String = "via") {
        client.configure(baseUrl: baseUrl, programId: programId, urlParam: urlParam)
    }

    /// Parses a deep link / universal link / custom-scheme URL.
    ///
    /// If the attribution parameter (default `via`) is present, the click is
    /// reported to `/t/click` together with `sub_id` (or its `sub1` alias) and
    /// any of the recognized ad-click ids (`gclid`, `fbclid`, `ttclid`,
    /// `twclid`, `li_fat_id`, `msclkid`) found in the query string. On success
    /// the returned click id is persisted until the program's cookie window
    /// (`cookieDays`) elapses.
    ///
    /// A literal `test` value short-circuits: nothing is sent or persisted.
    ///
    /// - Returns: The click id (`clk_…`) or `nil`. Never throws — network
    ///   errors return `nil`.
    @discardableResult
    public static func handleURL(_ url: URL) async -> String? {
        await client.handleURL(url)
    }

    /// Converts the stored click into a referral, typically at signup.
    ///
    /// Reads the stored click id (discarding it if expired) and POSTs
    /// `/t/identify`. The click id stays stored after success — repeat
    /// identify calls are idempotent server-side.
    ///
    /// - Returns: The referral id (`ref_…`) or `nil` when there is no valid
    ///   stored click or the request fails.
    @discardableResult
    public static func identify(email: String, externalId: String? = nil) async -> String? {
        await client.identify(email: email, externalId: externalId)
    }

    /// Marks a qualification stage for the stored click via `/t/qualify`.
    ///
    /// - Returns: `true` when the server accepted the stage, otherwise
    ///   `false` (including when no valid click id is stored).
    @discardableResult
    public static func qualify(_ stage: Stage) async -> Bool {
        await client.qualify(stage: stage)
    }
}
