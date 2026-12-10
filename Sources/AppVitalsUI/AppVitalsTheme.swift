import AppVitalsCore
import SwiftUI

/// Console colors. Pass a custom one to `appVitalsDebugOverlay(theme:)` or `AppVitalsConsoleView(theme:)`.
public struct AppVitalsTheme: Identifiable, Equatable, Sendable {
    public var name: String
    public var accent: Color
    public var info: Color
    public var success: Color
    public var warning: Color
    public var failure: Color
    /// Forces light or dark appearance; `nil` follows the system.
    public var colorScheme: ColorScheme?

    public var id: String {
        name
    }

    public init(
        name: String,
        accent: Color = .accentColor,
        info: Color = .blue,
        success: Color = .green,
        warning: Color = .orange,
        failure: Color = .red,
        colorScheme: ColorScheme? = nil
    ) {
        self.name = name
        self.accent = accent
        self.info = info
        self.success = success
        self.warning = warning
        self.failure = failure
        self.colorScheme = colorScheme
    }

    public static let system = AppVitalsTheme(name: "System")
    public static let midnight = AppVitalsTheme(name: "Midnight", accent: .indigo, info: .cyan, success: .mint, colorScheme: .dark)
    public static let ocean = AppVitalsTheme(name: "Ocean", accent: .teal, info: .teal)
    /// Okabe–Ito colors, distinguishable with the common forms of color blindness.
    public static let colorBlindSafe = AppVitalsTheme(
        name: "Color-blind Safe",
        info: Color(red: 0, green: 0.45, blue: 0.70),
        success: Color(red: 0, green: 0.62, blue: 0.45),
        warning: Color(red: 0.90, green: 0.62, blue: 0),
        failure: Color(red: 0.84, green: 0.37, blue: 0)
    )

    public static let builtIn: [AppVitalsTheme] = [.system, .midnight, .ocean, .colorBlindSafe]

    func color(for level: AppVitalsLogLevel) -> Color {
        switch level {
        case .debug: .secondary
        case .info: info
        case .warning: warning
        case .error: failure
        }
    }

    func color(forStatus code: Int?) -> Color {
        guard let code else { return .secondary }
        switch code {
        case 200 ..< 300: return success
        case 300 ..< 400: return info
        case 400 ..< 500: return warning
        default: return failure
        }
    }
}

extension EnvironmentValues {
    @Entry var appVitalsTheme = AppVitalsTheme.system
    @Entry var appVitalsCompact = false
}

/// Animates inspector content changes, unless Reduce Motion is on.
private struct InspectorAnimation<Value: Equatable>: ViewModifier {
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : .snappy, value: value)
    }
}

extension View {
    func inspectorAnimation(_ value: some Equatable) -> some View {
        modifier(InspectorAnimation(value: value))
    }
}
