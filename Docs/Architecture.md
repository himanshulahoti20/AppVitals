# Architecture

AppVitals is intentionally modular. The package should be easy to adopt as a single umbrella import while still letting advanced teams depend on only the pieces they need.

## Dependency Boundaries

```text
AppVitals
├── AppVitalsCore
├── AppVitalsStorage -> AppVitalsCore
├── AppVitalsNetwork -> AppVitalsCore, AppVitalsStorage
├── AppVitalsPerformance -> AppVitalsCore, AppVitalsStorage
├── AppVitalsUI -> AppVitalsCore, AppVitalsStorage, AppVitalsNetwork
└── AppVitalsTestingSupport -> AppVitalsCore, AppVitalsStorage, AppVitalsNetwork
```

`AppVitalsCore` has no dependency on storage, networking, or UI. Public data contracts live there so every other target can share stable types without cycles.

## Public API

The default developer experience is deliberately tiny:

```swift
AppVitals.start()
AppVitals.trackNetwork()
AppVitals.enableShakeToDebug()
AppVitals.log("User tapped checkout")
AppVitals.screen("Checkout")
```

Advanced teams can directly instantiate `EventStore`, `NetworkTransactionStore`, `CrashContextStore`, `AppVitalsConsoleView`, or use `NetworkTracking.sessionConfiguration()`.

## Storage

`EventStore` and `NetworkTransactionStore` are actors wrapping bounded `RingBuffer` values. Reads and writes are serialized, non-blocking for callers, and safe under concurrent app and network activity.

## Networking

`AppVitalsURLProtocol` intercepts HTTP(S) URLSession traffic. It records request snapshots before forwarding the request and records response/error snapshots after completion. It marks forwarded requests with an internal property to avoid recursion.

GraphQL operations and multipart parts are derived from the stored body when needed, so nothing extra is stored. WebSocket tasks bypass `URLProtocol`; `AppVitalsWebSocket` wraps one and records into `WebSocketStore`.

Replay originals live in `NetworkTransactionStore` beside the ring buffer, are evicted with their transaction, and are never encoded. Throttling is applied by the protocol itself: latency and failures before forwarding, bandwidth delay before delivery.

Current support is URLSession-first. Alamofire support should be layered through an adapter target or extension that forwards request/response snapshots into `NetworkTransactionStore` without changing core storage contracts.

## UI

`AppVitalsConsoleView` is SwiftUI-first and backed by an Observation model. It presents:

- Logs
- Network
- Errors
- Timeline
- Memory
- Tests

The root app can attach `.appVitalsDebugOverlay(stores:)` to enable shake presentation. The modifier keeps UIKit-specific shake detection isolated behind `UIViewControllerRepresentable`.

## Test Observability

`TestRunStore` holds `TestRun` values (bounded, newest 100). A run is just a time window: `TestReport` (in `AppVitalsCore`, a pure value type) filters the event, network, and memory data to that window and derives timeline, failure diagnostics, and performance numbers. `AppVitalsStores.testReport(for:)` gathers the inputs. The facade's `beginTest`/`endTest` log start/finish events in the `.test` category and take memory samples at the boundaries. Time-window attribution keeps capture code untouched, at the cost of parallel tests sharing data.

## Crash Context

Apps should call:

```swift
AppVitals.screen("Checkout")
AppVitals.persistCrashContext()
```

The crash context store writes recent logs, recent requests, and visible screen name as JSON using atomic file writes. Future work can add signal-safe breadcrumbs and integration adapters for crash reporters.

## Naming Conventions

- Public model types use `AppVitals` or domain-specific prefixes where ambiguity is likely.
- Storage actors end in `Store`.
- Snapshot models are immutable value types and conform to `Codable`, `Equatable`, and `Sendable`.
- UI types end in `View`, `Modifier`, or `Model`.
