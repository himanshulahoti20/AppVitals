import AppVitalsCore
import AppVitalsStorage
import Foundation
import os

public enum NetworkTracking {
    private static let activeThrottle = OSAllocatedUnfairLock<NetworkThrottle?>(initialState: nil)

    /// Simulated network conditions for intercepted requests; `nil` turns simulation off.
    /// Has no effect unless network tracking is enabled.
    public static var throttle: NetworkThrottle? {
        get { activeThrottle.withLock { $0 } }
        set { activeThrottle.withLock { $0 = newValue } }
    }

    public static func installGlobalURLProtocol(
        store: NetworkTransactionStore,
        eventStore: EventStore? = nil,
        configuration: AppVitalsConfiguration
    ) {
        AppVitalsURLProtocol.configure(store: store, eventStore: eventStore, configuration: configuration)
        URLProtocol.registerClass(AppVitalsURLProtocol.self)
    }

    public static func sessionConfiguration(from base: URLSessionConfiguration = .default) -> URLSessionConfiguration {
        let configuration = base
        var protocolClasses = configuration.protocolClasses ?? []
        if !protocolClasses.contains(where: { $0 == AppVitalsURLProtocol.self }) {
            protocolClasses.insert(AppVitalsURLProtocol.self, at: 0)
        }
        configuration.protocolClasses = protocolClasses
        return configuration
    }

    /// Re-sends a captured request; the result is recorded as a new transaction.
    /// Returns `false` when the original is no longer retained or replay is disabled.
    @discardableResult
    public static func replay(_ id: UUID, from store: NetworkTransactionStore) async -> Bool {
        guard let original = await store.replayRequest(for: id),
              let request = (original as NSURLRequest).mutableCopy() as? NSMutableURLRequest
        else { return false }
        URLProtocol.setProperty(id.uuidString, forKey: AppVitalsURLProtocol.replayKey, in: request)
        let outgoing = request as URLRequest
        let session = URLSession(configuration: sessionConfiguration())
        defer { session.finishTasksAndInvalidate() }
        _ = try? await session.data(for: outgoing) // failures are recorded by the protocol
        return true
    }
}
