# Sentalong Swift SDK

Referral and affiliate tracking for iOS/macOS apps — a thin client over
Sentalong's public tracking API. Version **0.1.1**, MIT licensed.

Zero dependencies: `URLSession` for HTTP, `UserDefaults` for storage. The SDK
never generates PII — it sends only what your app passes in. No analytics, no
fingerprinting, no device identifiers.

## Installation (Swift Package Manager)

In Xcode: **File → Add Package Dependencies…** and enter your repository URL,
or add it to `Package.swift`:

```swift
dependencies: [
    .package(url: "https://github.com/rajgupttaa/sentalong-swift", from: "0.1.1")
]
```

Then add `"Sentalong"` to your target's dependencies. Requires iOS 13+ /
macOS 10.15+.

## Quickstart

### 1. Configure at launch

```swift
import Sentalong

Sentalong.configure(
    baseUrl: "https://sentalong.com",   // your Sentalong origin
    programId: "prg_XXXXXXXX"
    // urlParam: "via" is the default; override if your program uses e.g. "ref"
)
```

### 2. Feed incoming links to `handleURL`

When a user opens your app from a partner link like
`https://yourapp.com/pricing?via=maya&sub_id=summer` (universal link) or
`yourapp://open?via=maya` (custom scheme), pass the URL to the SDK. It
extracts the `via` value, the optional `sub_id` (or `sub1`) campaign tag, and
any ad-click ids (`gclid`, `fbclid`, `ttclid`, `twclid`, `li_fat_id`,
`msclkid`), reports the click, and stores the returned click id until the
program's attribution window expires.

`handleURL` never throws. If the link has no `via` parameter, the network is
down, or the server declines the click, it simply returns `nil`. A literal
`via=test` value is a dry run: the server receives a verification ping and no attribution is stored.

**SwiftUI**

```swift
@main
struct MyApp: App {
    init() {
        Sentalong.configure(baseUrl: "https://sentalong.com", programId: "prg_XXXXXXXX")
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Fires for BOTH universal links and custom schemes.
                .onOpenURL { url in
                    Task { await Sentalong.handleURL(url) }
                }
        }
    }
}
```

**UIKit (AppDelegate / SceneDelegate)**

```swift
// AppDelegate — custom scheme (yourapp://…)
func application(_ app: UIApplication, open url: URL,
                 options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
    Task { await Sentalong.handleURL(url) }
    return true
}

// AppDelegate — universal links (https://…)
func application(_ application: UIApplication,
                 continue userActivity: NSUserActivity,
                 restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void) -> Bool {
    if userActivity.activityType == NSUserActivityTypeBrowsingWeb,
       let url = userActivity.webpageURL {
        Task { await Sentalong.handleURL(url) }
    }
    return true
}

// If your app uses scenes, wire the SceneDelegate equivalents too:
func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {
    if let url = URLContexts.first?.url {
        Task { await Sentalong.handleURL(url) }
    }
}

func scene(_ scene: UIScene, continue userActivity: NSUserActivity) {
    if userActivity.activityType == NSUserActivityTypeBrowsingWeb,
       let url = userActivity.webpageURL {
        Task { await Sentalong.handleURL(url) }
    }
}
```

Universal links additionally require an Associated Domains entitlement
(`applinks:yourapp.com`) and an `apple-app-site-association` file on that
domain; custom schemes require a `CFBundleURLTypes` entry in `Info.plist`.

### 3. Identify at signup

Once the user creates an account, convert the stored click into a referral:

```swift
func didCompleteSignup(email: String, userId: String) async {
    let referralId = await Sentalong.identify(email: email, externalId: userId)
    // referralId is "ref_…" on success, nil if there was no attributed click.
}
```

`identify` reads the stored click id (discarding it if the attribution window
has expired), so it is safe to call unconditionally — it no-ops and returns
`nil` when the user did not arrive through a partner link. Calling it more
than once is fine; the server is idempotent.

### 4. Qualify milestones (optional)

```swift
await Sentalong.qualify(.signup)     // also: .onboarded, .demo
```

Returns `true` when the server accepted the stage.

## Attribution limits on iOS (please read)

Be honest with yourself about what mobile attribution can and cannot do:

- **There is no install referrer on iOS.** Unlike Android's Play Install
  Referrer API, the App Store passes no campaign parameters through an
  install. If a user taps a partner link, installs your app from the App
  Store, and opens it later, the `via` parameter is gone — this SDK cannot
  recover it, and neither can any policy-compliant SDK.
- **What works:** attribution when the app is *already installed* — universal
  links and custom-scheme deep links open the app directly with the query
  string intact, and `handleURL` captures it.
- **For install flows,** route partner links through your website first. The
  Sentalong web snippet (`t.js`) records the click and sets the attribution
  cookie there; when the user later signs up on the web — or in-app via a
  link that carries the parameters — attribution still resolves server-side
  within the program's cookie window.
- **Deliberately not included:** device fingerprinting, IDFA, pasteboard
  sniffing, or any probabilistic install matching. These are App Store policy
  hazards and privacy anti-patterns; the SDK sends only the fields your app
  explicitly passes in.

## Testing

The core (URL parsing, expiry handling, request building) is separated from
HTTP and storage behind protocols, so the test suite runs with an in-memory
store and a fake network layer — no server needed:

```sh
swift test
```

## License

MIT — see [LICENSE](LICENSE).
