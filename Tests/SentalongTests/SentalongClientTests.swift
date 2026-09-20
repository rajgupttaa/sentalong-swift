import XCTest
@testable import Sentalong

final class SentalongClientTests: XCTestCase {
    // MARK: - handleURL

    func testHandleURLReportsClickAndPersistsCid() async {
        let now = Date(timeIntervalSince1970: 1_770_000_000)
        let (client, http, storage) = makeClient(now: now)
        http.respond(with: #"{"ok":true,"cid":"clk_abc","cookieDays":30,"attribution":"last_click"}"#)

        let url = URL(string: "https://merchant.example.com/pricing?via=maya&sub_id=summer&gclid=g123")!
        let cid = await client.handleURL(url)

        XCTAssertEqual(cid, "clk_abc")
        XCTAssertEqual(http.requests.count, 1)
        let request = http.requests[0]
        XCTAssertEqual(request.url.absoluteString, "https://merchant.example.com/t/click")
        XCTAssertEqual(request.body["program"] as? String, "prg_test123")
        XCTAssertEqual(request.body["via"] as? String, "maya")
        XCTAssertEqual(request.body["url"] as? String, url.absoluteString)
        XCTAssertEqual(request.body["sub_id"] as? String, "summer")
        XCTAssertEqual(request.body["gclid"] as? String, "g123")
        // Strict body: no unexpected keys.
        XCTAssertEqual(
            Set(request.body.keys), ["program", "via", "url", "sub_id", "gclid"])

        // Persisted cid + expiry = now + cookieDays.
        XCTAssertEqual(storage.string(forKey: "sentalong.cid"), "clk_abc")
        let iso = storage.string(forKey: "sentalong.cid_expires_at")
        XCTAssertNotNil(iso)
        let formatter = ISO8601DateFormatter()
        let expires = formatter.date(from: iso!)
        XCTAssertEqual(expires, now.addingTimeInterval(30 * 86_400))
    }

    func testHandleURLWithCustomSchemeURL() async {
        let (client, http, _) = makeClient()
        http.respond(with: #"{"ok":true,"cid":"clk_scheme","cookieDays":7,"attribution":"first_click"}"#)

        let cid = await client.handleURL(URL(string: "myapp://open?via=maya")!)

        XCTAssertEqual(cid, "clk_scheme")
        XCTAssertEqual(http.requests[0].body["url"] as? String, "myapp://open?via=maya")
    }

    func testHandleURLWithoutViaParamDoesNothing() async {
        let (client, http, storage) = makeClient()

        let cid = await client.handleURL(URL(string: "https://merchant.example.com/docs?utm_source=x")!)

        XCTAssertNil(cid)
        XCTAssertTrue(http.requests.isEmpty)
        XCTAssertNil(storage.string(forKey: "sentalong.cid"))
    }

    func testTestValueVerifiesWithoutPersistence() async {
        let (client, http, storage) = makeClient()
        http.respond(with: #"{"ok":true,"cid":"clk_should_not_happen","cookieDays":30}"#)

        let cid = await client.handleURL(URL(string: "https://merchant.example.com/?via=test")!)

        XCTAssertNil(cid)
        XCTAssertEqual(http.requests.count, 1, "test clicks verify installation")
        XCTAssertNil(storage.string(forKey: "sentalong.cid"), "test clicks must not be persisted")
    }

    func testHandleURLNetworkErrorReturnsNil() async {
        let (client, http, storage) = makeClient()
        http.failWithNetworkError()

        let cid = await client.handleURL(URL(string: "https://merchant.example.com/?via=maya")!)

        XCTAssertNil(cid)
        XCTAssertNil(storage.string(forKey: "sentalong.cid"))
    }

    func testHandleURLServerNotOkReturnsNil() async {
        let (client, http, storage) = makeClient()
        http.respond(with: #"{"ok":false}"#)

        let cid = await client.handleURL(URL(string: "https://merchant.example.com/?via=nope")!)

        XCTAssertNil(cid)
        XCTAssertNil(storage.string(forKey: "sentalong.cid"))
    }

    func testHandleURLDefaultsCookieDaysTo30WhenMissing() async {
        let now = Date(timeIntervalSince1970: 1_770_000_000)
        let (client, http, storage) = makeClient(now: now)
        http.respond(with: #"{"ok":true,"cid":"clk_nodays"}"#)

        _ = await client.handleURL(URL(string: "https://merchant.example.com/?via=maya")!)

        let iso = storage.string(forKey: "sentalong.cid_expires_at")!
        let expires = ISO8601DateFormatter().date(from: iso)
        XCTAssertEqual(expires, now.addingTimeInterval(30 * 86_400))
    }

    func testHandleURLBeforeConfigureReturnsNil() async {
        let client = SentalongClient(
            storage: InMemoryStorage(), httpClient: FakeHTTPClient())

        let cid = await client.handleURL(URL(string: "https://x.example/?via=maya")!)

        XCTAssertNil(cid)
    }

    // MARK: - identify

    func testIdentifyWithStoredCid() async {
        let (client, http, storage) = makeClient()
        storage.set("clk_abc", forKey: "sentalong.cid")
        storage.set("2099-01-01T00:00:00Z", forKey: "sentalong.cid_expires_at")
        http.respond(with: #"{"ok":true,"referralId":"ref_42"}"#)

        let referralId = await client.identify(email: "user@example.com", externalId: "user_123")

        XCTAssertEqual(referralId, "ref_42")
        let request = http.requests[0]
        XCTAssertEqual(request.url.absoluteString, "https://merchant.example.com/t/identify")
        XCTAssertEqual(request.body["cid"] as? String, "clk_abc")
        XCTAssertEqual(request.body["email"] as? String, "user@example.com")
        XCTAssertEqual(request.body["externalId"] as? String, "user_123")
        // cid stays stored after success (repeat identifies are idempotent).
        XCTAssertEqual(storage.string(forKey: "sentalong.cid"), "clk_abc")
    }

    func testIdentifyOmitsExternalIdWhenNil() async {
        let (client, http, storage) = makeClient()
        storage.set("clk_abc", forKey: "sentalong.cid")
        storage.set("2099-01-01T00:00:00Z", forKey: "sentalong.cid_expires_at")
        http.respond(with: #"{"ok":true,"referralId":"ref_42"}"#)

        _ = await client.identify(email: "user@example.com")

        XCTAssertEqual(Set(http.requests[0].body.keys), ["cid", "email"])
    }

    func testIdentifyWithNoStoredCidReturnsNilWithoutNetwork() async {
        let (client, http, _) = makeClient()

        let referralId = await client.identify(email: "user@example.com")

        XCTAssertNil(referralId)
        XCTAssertTrue(http.requests.isEmpty)
    }

    func testIdentifyDiscardsExpiredCid() async {
        let now = Date(timeIntervalSince1970: 1_770_000_000)
        let (client, http, storage) = makeClient(now: now)
        storage.set("clk_old", forKey: "sentalong.cid")
        storage.set("2099-01-01T00:00:00Z", forKey: "sentalong.cid_expires_at")
        let formatter = ISO8601DateFormatter()
        storage.set(
            formatter.string(from: now.addingTimeInterval(-60)),
            forKey: "sentalong.cid_expires_at")

        let referralId = await client.identify(email: "user@example.com")

        XCTAssertNil(referralId)
        XCTAssertTrue(http.requests.isEmpty, "expired cid must not be sent")
        XCTAssertNil(storage.string(forKey: "sentalong.cid"), "expired cid must be cleared")
        XCTAssertNil(storage.string(forKey: "sentalong.cid_expires_at"))
    }

    func testIdentifyAcceptsCidExpiringInFuture() async {
        let now = Date(timeIntervalSince1970: 1_770_000_000)
        let (client, http, storage) = makeClient(now: now)
        storage.set("clk_live", forKey: "sentalong.cid")
        storage.set("2099-01-01T00:00:00Z", forKey: "sentalong.cid_expires_at")
        storage.set(
            ISO8601DateFormatter().string(from: now.addingTimeInterval(60)),
            forKey: "sentalong.cid_expires_at")
        http.respond(with: #"{"ok":true,"referralId":"ref_live"}"#)

        let referralId = await client.identify(email: "user@example.com")

        XCTAssertEqual(referralId, "ref_live")
    }

    func testIdentifyNetworkErrorReturnsNil() async {
        let (client, http, storage) = makeClient()
        storage.set("clk_abc", forKey: "sentalong.cid")
        storage.set("2099-01-01T00:00:00Z", forKey: "sentalong.cid_expires_at")
        http.failWithNetworkError()

        let referralId = await client.identify(email: "user@example.com")

        XCTAssertNil(referralId)
    }

    // MARK: - qualify

    func testQualifyPostsStageAndReturnsOk() async {
        let (client, http, storage) = makeClient()
        storage.set("clk_abc", forKey: "sentalong.cid")
        storage.set("2099-01-01T00:00:00Z", forKey: "sentalong.cid_expires_at")
        http.respond(with: #"{"ok":true}"#)

        let ok = await client.qualify(stage: .onboarded)

        XCTAssertTrue(ok)
        let request = http.requests[0]
        XCTAssertEqual(request.url.absoluteString, "https://merchant.example.com/t/qualify")
        XCTAssertEqual(request.body["cid"] as? String, "clk_abc")
        XCTAssertEqual(request.body["stage"] as? String, "onboarded")
    }

    func testQualifyWithNoCidReturnsFalseWithoutNetwork() async {
        let (client, http, _) = makeClient()

        let ok = await client.qualify(stage: .signup)

        XCTAssertFalse(ok)
        XCTAssertTrue(http.requests.isEmpty)
    }

    func testQualifyServerNotOkReturnsFalse() async {
        let (client, http, storage) = makeClient()
        storage.set("clk_abc", forKey: "sentalong.cid")
        storage.set("2099-01-01T00:00:00Z", forKey: "sentalong.cid_expires_at")
        http.respond(with: #"{"ok":false}"#)

        let ok = await client.qualify(stage: .demo)

        XCTAssertFalse(ok)
    }

    // MARK: - Static API

    func testStaticAPIEndToEnd() async {
        let http = FakeHTTPClient()
        let storage = InMemoryStorage()
        Sentalong.client = SentalongClient(storage: storage, httpClient: http)
        defer { Sentalong.client = SentalongClient() }

        Sentalong.configure(baseUrl: "https://merchant.example.com", programId: "prg_static")
        http.respond(with: #"{"ok":true,"cid":"clk_static","cookieDays":30}"#)
        let cid = await Sentalong.handleURL(URL(string: "https://merchant.example.com/?via=maya")!)
        XCTAssertEqual(cid, "clk_static")

        http.respond(with: #"{"ok":true,"referralId":"ref_static"}"#)
        let referralId = await Sentalong.identify(email: "user@example.com")
        XCTAssertEqual(referralId, "ref_static")

        http.respond(with: #"{"ok":true}"#)
        let ok = await Sentalong.qualify(.signup)
        XCTAssertTrue(ok)
    }
    func testFirstClickRetainsOriginalAndLastClickReplacesIt() async {
        let (client, http, storage) = makeClient()
        http.respond(with: #"{"ok":true,"cid":"first","cookieDays":7,"attribution":"first_click"}"#)
        _ = await client.handleURL(URL(string: "myapp://open?via=a")!)
        let expiry = storage.string(forKey: "sentalong.cid_expires_at")
        http.respond(with: #"{"ok":true,"cid":"second","cookieDays":30,"attribution":"first_click"}"#)
        let retained = await client.handleURL(URL(string: "myapp://open?via=b")!)
        XCTAssertEqual(retained, "first")
        XCTAssertEqual(storage.string(forKey: "sentalong.cid_expires_at"), expiry)
        http.respond(with: #"{"ok":true,"cid":"second","cookieDays":30,"attribution":"last_click"}"#)
        let replaced = await client.handleURL(URL(string: "myapp://open?via=b")!)
        XCTAssertEqual(replaced, "second")
    }

    func testInvalidOrMissingExpiryClearsAttributionWithoutSending() async {
        for expiry in [nil, "not-a-date", "2020-01-01T00:00:00Z"] as [String?] {
            let (client, http, storage) = makeClient()
            storage.set("old", forKey: "sentalong.cid")
            if let expiry = expiry { storage.set(expiry, forKey: "sentalong.cid_expires_at") }
            let result = await client.identify(email: "qa@example.test")
            XCTAssertNil(result)
            XCTAssertTrue(http.requests.isEmpty)
            XCTAssertNil(storage.string(forKey: "sentalong.cid"))
        }
    }

}
