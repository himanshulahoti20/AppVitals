import Foundation

public struct AppVitalsConfiguration: Sendable, Equatable {
    public var isEnabled: Bool
    public var isNetworkTrackingEnabled: Bool
    public var isShakeToDebugEnabled: Bool
    public var redactionPolicy: RedactionPolicy
    public var limits: AppVitalsLimits
    public var slowRequestThreshold: TimeInterval
    public var isFPSMonitoringEnabled: Bool
    public var fpsDropThreshold: Double
    public var isMemoryMonitoringEnabled: Bool
    public var memorySpikeThresholdMB: Double
    /// Keeps unredacted copies of captured requests in memory so they can be re-sent. Debug builds only.
    public var isRequestReplayEnabled: Bool

    public init(
        isEnabled: Bool = true,
        isNetworkTrackingEnabled: Bool = false,
        isShakeToDebugEnabled: Bool = false,
        redactionPolicy: RedactionPolicy = .productionSafe,
        limits: AppVitalsLimits = .production,
        slowRequestThreshold: TimeInterval = 0,
        isFPSMonitoringEnabled: Bool = false,
        fpsDropThreshold: Double = 50.0,
        isMemoryMonitoringEnabled: Bool = false,
        memorySpikeThresholdMB: Double = 50.0,
        isRequestReplayEnabled: Bool = false
    ) {
        self.isEnabled = isEnabled
        self.isNetworkTrackingEnabled = isNetworkTrackingEnabled
        self.isShakeToDebugEnabled = isShakeToDebugEnabled
        self.redactionPolicy = redactionPolicy
        self.limits = limits
        self.slowRequestThreshold = slowRequestThreshold
        self.isFPSMonitoringEnabled = isFPSMonitoringEnabled
        self.fpsDropThreshold = fpsDropThreshold
        self.isMemoryMonitoringEnabled = isMemoryMonitoringEnabled
        self.memorySpikeThresholdMB = memorySpikeThresholdMB
        self.isRequestReplayEnabled = isRequestReplayEnabled
    }

    public static let production = AppVitalsConfiguration()

    public static let debug = AppVitalsConfiguration(
        isEnabled: true,
        isNetworkTrackingEnabled: true,
        isShakeToDebugEnabled: true,
        slowRequestThreshold: 3.0,
        isFPSMonitoringEnabled: true,
        isMemoryMonitoringEnabled: true,
        isRequestReplayEnabled: true
    )

    public static var current: AppVitalsConfiguration {
        #if DEBUG
            return .debug
        #else
            return .production
        #endif
    }
}

public struct AppVitalsLimits: Sendable, Equatable {
    public var maxEvents: Int
    public var maxNetworkTransactions: Int
    public var maxBodyBytes: Int

    public init(maxEvents: Int = 500, maxNetworkTransactions: Int = 150, maxBodyBytes: Int = 256_000) {
        self.maxEvents = max(1, maxEvents)
        self.maxNetworkTransactions = max(1, maxNetworkTransactions)
        self.maxBodyBytes = max(0, maxBodyBytes)
    }

    public static let production = AppVitalsLimits()
}

public struct RedactionPolicy: Sendable, Equatable {
    public var redactedHeaderNames: Set<String>
    public var redactedQueryItemNames: Set<String>
    /// Field names hidden in JSON, form-encoded, multipart, and WebSocket payloads.
    public var redactedBodyFieldNames: Set<String>

    public init(
        redactedHeaderNames: Set<String>,
        redactedQueryItemNames: Set<String>,
        redactedBodyFieldNames: Set<String> = RedactionPolicy.defaultBodyFieldNames
    ) {
        self.redactedHeaderNames = Set(redactedHeaderNames.map { $0.lowercased() })
        self.redactedQueryItemNames = Set(redactedQueryItemNames.map { $0.lowercased() })
        self.redactedBodyFieldNames = Set(redactedBodyFieldNames.map { $0.lowercased() })
    }

    public static let defaultBodyFieldNames: Set<String> = [
        "password", "token", "access_token", "accesstoken", "refresh_token", "refreshtoken",
        "api_key", "apikey", "client_secret", "secret",
    ]

    public static let productionSafe = RedactionPolicy(
        redactedHeaderNames: ["authorization", "cookie", "set-cookie", "x-api-key"],
        redactedQueryItemNames: ["token", "access_token", "api_key", "password"]
    )
}
