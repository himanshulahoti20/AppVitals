import AppVitalsCore
import AppVitalsStorage
import SwiftUI

public extension View {
    func appVitalsDebugOverlay(
        stores: AppVitalsStores,
        isEnabled: Bool = true,
        showFloatingBubble: Bool = false,
        theme: AppVitalsTheme? = nil
    ) -> some View {
        modifier(AppVitalsDebugOverlayModifier(
            stores: stores,
            isEnabled: isEnabled,
            showFloatingBubble: showFloatingBubble,
            theme: theme
        ))
    }
}

private struct AppVitalsDebugOverlayModifier: ViewModifier {
    let stores: AppVitalsStores
    let isEnabled: Bool
    let showFloatingBubble: Bool
    let theme: AppVitalsTheme?
    @State private var isSheetPresented = false
    @State private var isFullScreenPresented = false
    #if os(iOS)
        @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    /// Tablets get the whole screen so the console can show its three-column layout.
    private func open() {
        #if os(iOS)
            guard !isSheetPresented, !isFullScreenPresented else { return }
            if horizontalSizeClass == .regular {
                isFullScreenPresented = true
                return
            }
        #endif
        isSheetPresented = true
    }

    func body(content: Content) -> some View {
        let shakeEnabled = isEnabled && stores.sharedState.isShakeToDebugEnabled
        content
            .background(ShakeDetector {
                guard shakeEnabled else { return }
                open()
            })
            .overlay {
                if isEnabled, showFloatingBubble {
                    FloatingDebugBubble(color: theme?.accent ?? .accentColor, action: open)
                }
            }
            .sheet(isPresented: $isSheetPresented) {
                AppVitalsConsoleView(stores: stores, theme: theme)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        #if os(iOS)
            .fullScreenCover(isPresented: $isFullScreenPresented) {
                AppVitalsConsoleView(stores: stores, theme: theme)
            }
        #endif
            .onReceive(NotificationCenter.default.publisher(for: AppVitalsNotification.openConsole)) { _ in
                guard isEnabled else { return }
                open()
            }
    }
}

private struct FloatingDebugBubble: View {
    let color: Color
    let action: () -> Void
    @State private var position: CGSize = .zero
    @State private var dragStart: CGSize = .zero

    var body: some View {
        Button(action: action) {
            Image(systemName: "ladybug.fill")
                .font(.title2)
                .foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(color, in: Circle())
                .shadow(color: .black.opacity(0.3), radius: 6, y: 3)
        }
        .accessibilityLabel("Open AppVitals console")
        .offset(position)
        .gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { value in
                    position = CGSize(
                        width: dragStart.width + value.translation.width,
                        height: dragStart.height + value.translation.height
                    )
                }
                .onEnded { _ in
                    dragStart = position
                }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
        .padding(24)
    }
}

#if canImport(UIKit)
    import UIKit

    private struct ShakeDetector: UIViewControllerRepresentable {
        let onShake: () -> Void

        func makeUIViewController(context: Context) -> ShakeViewController {
            let controller = ShakeViewController()
            controller.onShake = onShake
            return controller
        }

        func updateUIViewController(_ uiViewController: ShakeViewController, context: Context) {
            uiViewController.onShake = onShake
        }
    }

    private final class ShakeViewController: UIViewController {
        var onShake: (() -> Void)?

        override var canBecomeFirstResponder: Bool {
            true
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            becomeFirstResponder()
        }

        override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
            guard motion == .motionShake else { return }
            onShake?()
        }
    }
#else
    private struct ShakeDetector: View {
        let onShake: () -> Void

        var body: some View {
            Color.clear
        }
    }
#endif
