# AppVitals

[![CI](https://github.com/himanshulahoti20/AppVitals/actions/workflows/ci.yml/badge.svg)](https://github.com/himanshulahoti20/AppVitals/actions/workflows/ci.yml)
[![Latest Release](https://img.shields.io/github/v/release/himanshulahoti20/AppVitals?sort=semver)](https://github.com/himanshulahoti20/AppVitals/releases)
[![License](https://img.shields.io/github/license/himanshulahoti20/AppVitals)](LICENSE)
[![Swift Package Manager](https://img.shields.io/badge/SwiftPM-compatible-brightgreen.svg)](https://swift.org/package-manager/)
[![Swift Compatibility](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fhimanshulahoti20%2FAppVitals%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/himanshulahoti20/AppVitals)
[![Platform Compatibility](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2Fhimanshulahoti20%2FAppVitals%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/himanshulahoti20/AppVitals)


Production debugging toolkit for modern iOS apps.

AppVitals is a lightweight Swift package that gives teams an in-app diagnostics console for logs, network requests, errors, and recent crash context without pulling in an enterprise observability stack.

![AppVitals Debug Console](Demo/Assets/appvitals-demo.gif)

```swift
import AppVitals

@main
struct ExampleApp: App {
    init() {
        AppVitals.start()
        AppVitals.trackNetwork()
        AppVitals.enableShakeToDebug()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .appVitalsDebugOverlay(stores: AppVitals.stores)
        }
    }
}
```

## Features

- URLSession inspection through `URLProtocol`
- request method, URL, headers, request body, response body, status, duration, and error capture
- GraphQL operations and errors, multipart part viewer, and WebSocket logs
- request replay and network throttling (slow, lossy, offline)
- cURL and HAR export, pretty JSON formatting
- themes, compact mode, and a three-column tablet layout
- actor-backed event, network, and memory stores
- app, navigation, warning, error, network, performance, and custom timeline events
- SwiftUI debug console with Logs, Network, Errors, Timeline, Memory, and Tests tabs
- memory usage chart, object lifecycle tracking, stream/listener monitoring, and view rebuild analysis
- shake-to-debug view modifier and floating debug bubble
- test observability: widget/integration test logging, per-test timelines, API logs, failure diagnostics, and exportable reports
- crash context persistence for recent logs, requests, and visible screen name
- Swift 6, SwiftUI, Observation, async/await, and Swift Testing

## Install

Add this repository in Xcode:

```text
File > Add Package Dependencies...
```

Then import the umbrella module:

```swift
import AppVitals
```

## Quick Start

```swift
AppVitals.start()
AppVitals.trackNetwork()
AppVitals.log("User tapped checkout")
AppVitals.screen("Checkout")
```

Attach the console to your root view:

```swift
RootView()
    .appVitalsDebugOverlay(stores: AppVitals.stores)
```

For explicit URLSession configurations:

```swift
let configuration = NetworkTracking.sessionConfiguration()
let session = URLSession(configuration: configuration)
```

## Advanced Networking

GraphQL and multipart requests are recognised automatically. WebSockets bypass `URLProtocol`, so open them through AppVitals to log them:

```swift
let socket = AppVitals.webSocket(with: url)
await socket.resume()
try await socket.send(.string("hello"))
let reply = try await socket.receive()
await socket.close()
```

Simulate bad networks from the console's **More** menu or from code. Only intercepted HTTP(S) requests are affected:

```swift
AppVitals.setNetworkThrottle(.threeG)   // also .slowWiFi, .edge, .lossy, .offline
AppVitals.setNetworkThrottle(nil)
```

Replay a captured request from its detail screen, or with `await AppVitals.replay(transaction.id)`.

Request bodies are read into memory so they can be recorded, which matters for very large uploads.

## Themes

Pick a built-in theme from the console, or supply your own:

```swift
RootView()
    .appVitalsDebugOverlay(
        stores: AppVitals.stores,
        theme: AppVitalsTheme(name: "Brand", accent: .purple)
    )
```

## Memory Monitoring

Enable memory insights in debug builds:

```swift
// Enabled automatically with the .debug preset:
AppVitals.start(.debug)
```

Track object lifetimes — leaks show as non-zero "alive" counts in the Memory tab:

```swift
class ProductViewModel: ObservableObject {
    private let _lifetime = AppVitals.trackLifetime(named: "ProductViewModel")
}
```

Track active subscriptions or async streams:

```swift
class FeedViewModel {
    private var _feedToken: StreamToken?

    func subscribe() {
        _feedToken = AppVitals.trackStream(named: "FeedStream")
    }
    func unsubscribe() { _feedToken = nil }
}
```

Count SwiftUI view rebuilds automatically:

```swift
ProductListView()
    .trackRebuilds("ProductListView", store: AppVitals.stores.memory)
```

## Test Observability

Wrap a test in `AppVitals.test` to capture everything that happens while it runs — logs, API traffic, memory, frame drops:

```swift
@Test func checkoutFlow() async throws {
    AppVitals.start(.debug)

    try await AppVitals.test(named: "Checkout flow", kind: .integration) {
        await AppVitals.testLog("Tapped Pay")
        try await api.checkout(cart)   // thrown errors mark the test failed and are rethrown
    }
}
```

Swift Testing / XCTest assertion failures don't throw, so for those drive the run yourself and export the report:

```swift
let id = await AppVitals.beginTest(named: "Login", kind: .widget)
// ... exercise the view, assert ...
let report = await AppVitals.endTest(id, failure: didPass ? nil : "Login button missing")

print(report?.plainText() ?? "")                       // timeline, performance, failure diagnostics
try report?.write(to: FileManager.default.temporaryDirectory) // .txt + .json, ready to attach in CI
```

Reports include the test timeline (logs and API calls in order), failed requests, error/warning logs, request/slow-request counts, frame drops, and memory peak/delta. Runs also appear in the console's **Tests** tab, where each report can be shared. Data is attributed to a test by time window, so tests running in parallel within one process share each other's data — run suites serially when you need clean reports.

## Modules

- `AppVitalsCore`: models, configuration, redaction policy, ring buffer, crash context contracts, memory snapshot types, test run and report models
- `AppVitalsStorage`: actor-backed event, network, crash context, memory, and test run stores
- `AppVitalsNetwork`: URLProtocol capture, redaction, body formatting, cURL export
- `AppVitalsPerformance`: FPS monitor, memory monitor, lifecycle and stream tokens
- `AppVitalsUI`: SwiftUI console, search, filters, memory tab, shake overlay modifier
- `AppVitalsTestingSupport`: mock URL protocol and test factories
- `AppVitals`: umbrella API for simple app integration

## Production Safety

AppVitals defaults to bounded in-memory storage and redacts sensitive headers, query items, and body fields such as authorization tokens, cookies, API keys, and passwords. Body capture is byte-limited by configuration. Redaction matches field names, so a secret written inline in a GraphQL query or a free-text body is not hidden.

Request replay keeps unredacted copies of captured requests in memory (never exported or written to disk). It is off by default and on in `.debug`.

## Documentation

See [Docs/Architecture.md](Docs/Architecture.md), [Docs/Testing.md](Docs/Testing.md), [Docs/Release.md](Docs/Release.md), [Docs/AlamofireIntegration.md](Docs/AlamofireIntegration.md), and [Docs/CrashReporterIntegration.md](Docs/CrashReporterIntegration.md).

## Sponsorship

AppVitals is free and open source. If it saves you time or helps your team ship better iOS apps, consider [sponsoring development](https://github.com/sponsors/himanshulahoti20).
