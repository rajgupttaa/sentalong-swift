import Foundation

/// Pure URL-parsing logic: extracts the attribution parameter, the optional
/// sub id (`sub_id`, with `sub1` accepted as an alias) and any of the six
/// recognized ad-click ids from a deep link / universal link.
///
/// Works for both `https://` links and custom schemes (`myapp://…`) because
/// it goes through `URLComponents`.
struct ClickParams: Equatable {
    /// The six ad-click id query parameters the server accepts.
    static let adClickIdKeys = ["gclid", "fbclid", "ttclid", "twclid", "li_fat_id", "msclkid"]

    /// Server-enforced maximum lengths; the SDK clamps client-side so a long
    /// value never causes the whole click to be rejected.
    static let maxURLLength = 2048
    static let maxSubIdLength = 120
    static let maxAdIdLength = 512

    var via: String?
    var subId: String?
    /// Ad-click ids keyed by their query-parameter name (e.g. `"gclid"`).
    var adIds: [String: String] = [:]

    static func extract(from url: URL, urlParam: String) -> ClickParams {
        var params = ClickParams()
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems
        else {
            return params
        }

        var sub1: String?
        for item in items {
            guard let value = item.value, !value.isEmpty else { continue }
            if item.name == urlParam, params.via == nil {
                params.via = value
            } else if item.name == "sub_id", params.subId == nil {
                params.subId = String(value.prefix(maxSubIdLength))
            } else if item.name == "sub1", sub1 == nil {
                sub1 = String(value.prefix(maxSubIdLength))
            } else if adClickIdKeys.contains(item.name), params.adIds[item.name] == nil {
                params.adIds[item.name] = String(value.prefix(maxAdIdLength))
            }
        }
        // `sub1` is accepted as an alias, but an explicit `sub_id` wins
        // regardless of parameter order.
        if params.subId == nil {
            params.subId = sub1
        }

        return params
    }
}
