import AppVitalsCore
import Foundation

public actor NetworkTransactionStore {
    private var transactions: RingBuffer<NetworkTransaction>
    /// Unredacted originals for replay. Memory only: never encoded, exported, or persisted.
    private var replayRequests: [UUID: URLRequest] = [:]

    public init(limit: Int = AppVitalsLimits.production.maxNetworkTransactions) {
        transactions = RingBuffer(capacity: limit)
    }

    public func append(_ transaction: NetworkTransaction, replayRequest: URLRequest? = nil) {
        transactions.append(transaction)
        if let replayRequest {
            replayRequests[transaction.id] = replayRequest
        }
        if !replayRequests.isEmpty {
            let retained = Set(transactions.elements.map(\.id))
            replayRequests = replayRequests.filter { retained.contains($0.key) }
        }
    }

    public func replayRequest(for id: UUID) -> URLRequest? {
        replayRequests[id]
    }

    public func all() -> [NetworkTransaction] {
        transactions.elements
    }

    public func search(_ query: String) -> [NetworkTransaction] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return transactions.elements }
        return transactions.elements.filter { transaction in
            transaction.request.url.absoluteString.localizedCaseInsensitiveContains(trimmed)
                || transaction.request.method.localizedCaseInsensitiveContains(trimmed)
                || transaction.response.map { String($0.statusCode).contains(trimmed) } == true
                || transaction.errorDescription?.localizedCaseInsensitiveContains(trimmed) == true
                || transaction.request.graphQLOperations.contains { $0.displayName.localizedCaseInsensitiveContains(trimmed) }
        }
    }

    public func removeAll() {
        transactions.removeAll()
        replayRequests = [:]
    }
}
