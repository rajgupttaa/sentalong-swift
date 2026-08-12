import XCTest
@testable import Sentalong

final class ClickParamsTests: XCTestCase {
    func testExtractsViaFromHTTPSLink() {
        let url = URL(string: "https://merchant.example.com/pricing?via=maya&utm_source=x")!
        let params = ClickParams.extract(from: url, urlParam: "via")
        XCTAssertEqual(params.via, "maya")
        XCTAssertNil(params.subId)
        XCTAssertTrue(params.adIds.isEmpty)
    }

    func testExtractsViaFromCustomScheme() {
        let url = URL(string: "myapp://open?via=maya&sub_id=summer")!
        let params = ClickParams.extract(from: url, urlParam: "via")
        XCTAssertEqual(params.via, "maya")
        XCTAssertEqual(params.subId, "summer")
    }

    func testRespectsCustomURLParam() {
        let url = URL(string: "https://merchant.example.com/?ref=maya&via=ignored")!
        let params = ClickParams.extract(from: url, urlParam: "ref")
        XCTAssertEqual(params.via, "maya")
    }

    func testExtractsAllSixAdClickIds() {
        let url = URL(string:
            "https://x.example/?via=maya&gclid=g1&fbclid=f1&ttclid=t1&twclid=w1&li_fat_id=l1&msclkid=m1"
        )!
        let params = ClickParams.extract(from: url, urlParam: "via")
        XCTAssertEqual(params.adIds, [
            "gclid": "g1", "fbclid": "f1", "ttclid": "t1",
            "twclid": "w1", "li_fat_id": "l1", "msclkid": "m1",
        ])
    }

    func testSub1AcceptedAsAliasButSubIdWins() {
        let alias = ClickParams.extract(
            from: URL(string: "https://x.example/?via=m&sub1=alias")!, urlParam: "via")
        XCTAssertEqual(alias.subId, "alias")

        // sub_id wins even when sub1 appears first in the query string.
        let both = ClickParams.extract(
            from: URL(string: "https://x.example/?sub1=alias&sub_id=real&via=m")!, urlParam: "via")
        XCTAssertEqual(both.subId, "real")
    }

    func testClampsSubIdAndAdIdLengths() {
        let longSub = String(repeating: "s", count: 200)
        let longAd = String(repeating: "a", count: 600)
        let url = URL(string: "https://x.example/?via=m&sub_id=\(longSub)&gclid=\(longAd)")!
        let params = ClickParams.extract(from: url, urlParam: "via")
        XCTAssertEqual(params.subId?.count, 120)
        XCTAssertEqual(params.adIds["gclid"]?.count, 512)
    }

    func testMissingViaAndEmptyValues() {
        let none = ClickParams.extract(
            from: URL(string: "https://x.example/pricing?utm_source=x")!, urlParam: "via")
        XCTAssertNil(none.via)

        let empty = ClickParams.extract(
            from: URL(string: "https://x.example/?via=&sub_id=")!, urlParam: "via")
        XCTAssertNil(empty.via)
        XCTAssertNil(empty.subId)
    }

    func testPercentEncodedValuesAreDecoded() {
        let url = URL(string: "https://x.example/?via=team%20maya")!
        let params = ClickParams.extract(from: url, urlParam: "via")
        XCTAssertEqual(params.via, "team maya")
    }
}
