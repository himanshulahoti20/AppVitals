import AppVitals
import SwiftUI

@main
struct AppVitalsDemoApp: App {
    init() {
        AppVitals.start(.debug)
    }

    var body: some Scene {
        WindowGroup {
            DemoRootView()
                .appVitalsDebugOverlay(stores: AppVitals.stores, showFloatingBubble: true)
        }
    }
}

struct DemoRootView: View {
    @State private var products: [String] = []
    @State private var isLoadingProducts = false
    @State private var isLoadingSlowRequest = false

    var body: some View {
        NavigationStack {
            List {
                Section("AppVitals") {
                    Label("Debug preset enables network, shake, FPS, and slow request tracking.", systemImage: "checkmark.seal")
                    Label(
                        "Open the console to inspect Logs, Network, Errors, Timeline, Memory, and Tests.",
                        systemImage: "clock.arrow.circlepath"
                    )
                }

                Section("Generate Activity") {
                    Button {
                        Task { await loadProducts() }
                    } label: {
                        Label(isLoadingProducts ? "Loading Products..." : "Load Products", systemImage: "arrow.down.circle")
                    }
                    .disabled(isLoadingProducts)

                    Button {
                        Task { await loadSlowRequest() }
                    } label: {
                        Label(isLoadingSlowRequest ? "Running Slow Request..." : "Run Slow Request", systemImage: "tortoise")
                    }
                    .disabled(isLoadingSlowRequest)

                    Button {
                        Task { await sendGraphQLQuery() }
                    } label: {
                        Label("GraphQL Query", systemImage: "point.3.connected.trianglepath.dotted")
                    }

                    Button {
                        Task { await uploadMultipart() }
                    } label: {
                        Label("Multipart Upload", systemImage: "arrow.up.doc")
                    }

                    Button {
                        Task { await echoOverWebSocket() }
                    } label: {
                        Label("WebSocket Echo", systemImage: "arrow.left.arrow.right")
                    }

                    Button {
                        Task { await runSampleTest() }
                    } label: {
                        Label("Run Sample Test", systemImage: "checklist")
                    }

                    Button {
                        simulateFrameDrop()
                    } label: {
                        Label("Simulate Frame Drop", systemImage: "speedometer")
                    }
                }

                if !products.isEmpty {
                    Section("Products") {
                        ForEach(products, id: \.self) { product in
                            Text(product)
                        }
                    }
                }
            }
            .navigationTitle("AppVitals Demo")
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button {
                        AppVitals.openConsole()
                    } label: {
                        Label("Debug Console", systemImage: "ladybug")
                    }
                }
            }
            .onAppear {
                AppVitals.screen("Products")
                AppVitals.log("Products appeared", category: .navigation)
            }
            .task {
                AppVitals.markStartupComplete()
            }
        }
    }

    private func loadProducts() async {
        guard !isLoadingProducts else { return }
        isLoadingProducts = true
        defer { isLoadingProducts = false }

        AppVitals.log("Loading products")
        guard let url = URL(string: "https://jsonplaceholder.typicode.com/posts") else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            products = try JSONDecoder().decode([Post].self, from: data).prefix(10).map(\.title)
            AppVitals.log("Loaded \(products.count) products", category: .network)
        } catch {
            AppVitals.log(error.localizedDescription, category: .error, level: .error)
        }
    }

    private func loadSlowRequest() async {
        guard !isLoadingSlowRequest else { return }
        isLoadingSlowRequest = true
        defer { isLoadingSlowRequest = false }

        AppVitals.log("Starting slow request demo", category: .performance)
        guard let url = URL(string: "https://httpbin.org/delay/4") else { return }
        do {
            _ = try await URLSession.shared.data(from: url)
            AppVitals.log("Slow request demo completed", category: .network)
        } catch {
            AppVitals.log(error.localizedDescription, category: .error, level: .error)
        }
    }

    private func sendGraphQLQuery() async {
        guard let url = URL(string: "https://countries.trevorblades.com/") else { return }
        let query = "query Country($code: ID!) { country(code: $code) { name capital } }"
        let body: [String: Any] = ["query": query, "variables": ["code": "IN"]]
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)
        await send(request)
    }

    private func uploadMultipart() async {
        guard let url = URL(string: "https://httpbin.org/post") else { return }
        let boundary = "AppVitalsDemoBoundary"
        let body = [
            "--\(boundary)",
            "Content-Disposition: form-data; name=\"title\"",
            "",
            "Holiday photo",
            "--\(boundary)",
            "Content-Disposition: form-data; name=\"file\"; filename=\"notes.txt\"",
            "Content-Type: text/plain",
            "",
            "Taken in Goa.",
            "--\(boundary)--",
            "",
        ].joined(separator: "\r\n")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(body.utf8)
        await send(request)
    }

    private func send(_ request: URLRequest) async {
        do {
            _ = try await URLSession.shared.data(for: request)
        } catch {
            AppVitals.log(error.localizedDescription, category: .error, level: .error)
        }
    }

    private func echoOverWebSocket() async {
        guard let url = URL(string: "wss://echo.websocket.org") else { return }
        let socket = AppVitals.webSocket(with: url)
        await socket.resume()
        do {
            try await socket.send(.string(#"{"message":"hello from AppVitals"}"#))
            try await socket.receive()
            try await socket.receive()
        } catch {
            AppVitals.log(error.localizedDescription, category: .error, level: .error)
        }
        await socket.close()
    }

    private func runSampleTest() async {
        let id = await AppVitals.beginTest(named: "Load products", kind: .integration)
        await AppVitals.testLog("Requesting products")
        await loadProducts()
        await AppVitals.endTest(id, failure: products.isEmpty ? "No products loaded" : nil)
    }

    private func simulateFrameDrop() {
        AppVitals.log("Simulating frame drop", category: .performance, level: .warning)
        let end = Date().addingTimeInterval(0.35)
        while Date() < end {
            _ = UUID().uuidString.hashValue
        }
    }
}

private struct Post: Decodable {
    let title: String
}
