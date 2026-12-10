import Foundation

/// Simulated network conditions applied to intercepted HTTP(S) requests.
public struct NetworkThrottle: Sendable, Equatable, Hashable {
    public var name: String
    /// Delay added before each request is sent.
    public var latency: TimeInterval
    /// Upload and download bandwidth; `nil` means unlimited.
    public var bytesPerSecond: Int?
    /// Fraction of requests (0...1) that fail with `URLError.networkConnectionLost`.
    public var failureRate: Double
    public var isOffline: Bool

    public init(
        name: String,
        latency: TimeInterval = 0,
        bytesPerSecond: Int? = nil,
        failureRate: Double = 0,
        isOffline: Bool = false
    ) {
        self.name = name
        self.latency = max(0, latency)
        self.bytesPerSecond = bytesPerSecond.map { max(1, $0) }
        self.failureRate = min(max(0, failureRate), 1)
        self.isOffline = isOffline
    }

    /// Extra time needed to move `bytes` at the simulated bandwidth.
    public func transferDelay(bytes: Int) -> TimeInterval {
        bytesPerSecond.map { Double(bytes) / Double($0) } ?? 0
    }

    public static let slowWiFi = NetworkThrottle(name: "Slow Wi-Fi", latency: 0.1, bytesPerSecond: 500_000)
    public static let threeG = NetworkThrottle(name: "3G", latency: 0.4, bytesPerSecond: 90000)
    public static let edge = NetworkThrottle(name: "EDGE", latency: 0.8, bytesPerSecond: 30000)
    public static let lossy = NetworkThrottle(name: "Lossy", latency: 0.2, failureRate: 0.3)
    public static let offline = NetworkThrottle(name: "Offline", isOffline: true)

    public static let presets: [NetworkThrottle] = [.slowWiFi, .threeG, .edge, .lossy, .offline]
}
