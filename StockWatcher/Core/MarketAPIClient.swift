import Foundation
import Supabase

@MainActor
protocol MarketAPIClient {
    func quote(symbol: String, window: MarketWindow) async throws -> MarketQuote
    func search(query: String) async throws -> SearchResponse
    func rates(to: String, from: [String]) async throws -> FXResponse
    func copilot(question: String, threadID: UUID?, selectedSymbol: String?) async throws -> CopilotResponse
    func brokerAuthorizationURL(environment: String) async throws -> URL
    func brokerStatus() async throws -> BrokerStatus
    func disconnectBroker(environment: String) async throws
    func placeOrder(environment: String, symbol: String, side: String, quantity: Double, orderType: String, limitPrice: Double?, confirm: Bool) async throws -> BrokerOrderResponse
}

struct CopilotResponse: Codable, Sendable {
    let threadID: UUID
    let text: String
    let citations: [String]
    let generatedAt: String?
    let context: CopilotContext?

    enum CodingKeys: String, CodingKey {
        case threadID = "threadId"
        case text
        case citations
        case generatedAt
        case context
    }
}

struct CopilotContext: Codable, Sendable {
    let sources: [String]
    let freshness: String
}

struct BrokerStatus: Codable, Sendable {
    let connected: Bool
    let configured: Bool
    let provider: String?
    let environment: String?
    let account: BrokerAccount?
    let error: String?
}

struct BrokerAccount: Codable, Sendable {
    let status: String?
    let buyingPower: String?
    let cash: String?
    let portfolioValue: String?

    enum CodingKeys: String, CodingKey {
        case status
        case buyingPower
        case cash
        case portfolioValue
    }
}

struct BrokerOrderResponse: Codable, Sendable {
    let provider: String
    let environment: String
    let order: BrokerOrder
}

struct BrokerOrder: Codable, Sendable {
    let id: String?
    let status: String?
    let symbol: String?
    let side: String?
    let quantity: String?
    let type: String?
    let timeInForce: String?
    let limitPrice: String?
    let submittedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, status, symbol, side
        case quantity = "quantity"
        case type
        case timeInForce
        case limitPrice
        case submittedAt
    }
}

@MainActor
final class LiveMarketAPIClient: MarketAPIClient {
    private let baseURL: URL
    private let supabase: SupabaseClient

    init(baseURL: URL, supabase: SupabaseClient) {
        self.baseURL = baseURL
        self.supabase = supabase
    }

    func quote(symbol: String, window: MarketWindow) async throws -> MarketQuote {
        try await request(path: "/api/market", query: [
            URLQueryItem(name: "symbol", value: symbol),
            URLQueryItem(name: "window", value: window.rawValue),
        ])
    }

    func search(query: String) async throws -> SearchResponse {
        try await request(path: "/api/search", query: [URLQueryItem(name: "q", value: query)])
    }

    func rates(to: String, from: [String]) async throws -> FXResponse {
        try await request(path: "/api/fx", query: [
            URLQueryItem(name: "to", value: to),
            URLQueryItem(name: "from", value: from.joined(separator: ",")),
        ])
    }

    func copilot(question: String, threadID: UUID?, selectedSymbol: String?) async throws -> CopilotResponse {
        var request = try makeRequest(path: "/api/ai/respond", method: "POST")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let body = CopilotRequest(question: question, threadID: threadID, selectedSymbol: selectedSymbol)
        request.httpBody = try JSONEncoder().encode(body)
        return try await execute(request)
    }

    func brokerAuthorizationURL(environment: String) async throws -> URL {
        let response: BrokerAuthorizationResponse = try await request(path: "/api/broker/alpaca/oauth/start", query: [
            URLQueryItem(name: "environment", value: environment),
            URLQueryItem(name: "platform", value: "ios"),
        ])
        guard let url = URL(string: response.authorizationURL) else { throw APIError.server("The broker returned an invalid authorization URL.") }
        return url
    }

    func brokerStatus() async throws -> BrokerStatus {
        try await request(path: "/api/broker/alpaca/status", query: [])
    }

    func disconnectBroker(environment: String) async throws {
        var request = try makeRequest(path: "/api/broker/alpaca/status", method: "DELETE")
        request.url = request.url.flatMap { URL(string: $0.absoluteString + "?environment=" + environment) }
        let _: BrokerDisconnectResponse = try await execute(request)
    }

    func placeOrder(environment: String, symbol: String, side: String, quantity: Double, orderType: String, limitPrice: Double?, confirm: Bool) async throws -> BrokerOrderResponse {
        var request = try makeRequest(path: "/api/broker/alpaca/orders", method: "POST")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(BrokerOrderRequest(environment: environment, symbol: symbol, side: side, quantity: quantity, orderType: orderType, limitPrice: limitPrice, timeInForce: "day", confirm: confirm))
        return try await execute(request)
    }

    private func request<Response: Decodable>(path: String, query: [URLQueryItem]) async throws -> Response {
        var request = try makeRequest(path: path, method: "GET")
        request.url = request.url.flatMap { URL(string: $0.absoluteString + "?" + query.percentEncodedQuery) }
        return try await execute(request)
    }

    private func makeRequest(path: String, method: String) throws -> URLRequest {
        let url = baseURL.appendingPathComponent(path.trimmingCharacters(in: CharacterSet(charactersIn: "/")))
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    private func execute<Response: Decodable>(_ request: URLRequest) async throws -> Response {
        var request = request
        if request.value(forHTTPHeaderField: "Authorization") == nil,
           let session = try? await supabase.auth.session {
            request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        if http.statusCode == 401 { throw APIError.unauthorized }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode(APIErrorEnvelope.self, from: data).error) ?? "Request failed."
            throw APIError.server(message)
        }
        return try JSONDecoder.stockWatcher.decode(Response.self, from: data)
    }
}

private struct CopilotRequest: Encodable {
    let question: String
    let threadID: UUID?
    let selectedSymbol: String?

    enum CodingKeys: String, CodingKey {
        case question
        case threadID = "threadId"
        case selectedSymbol
    }
}

private struct BrokerAuthorizationResponse: Decodable {
    let authorizationURL: String
}

private struct BrokerDisconnectResponse: Decodable {
    let disconnected: Bool
}

private struct BrokerOrderRequest: Encodable {
    let environment: String
    let symbol: String
    let side: String
    let quantity: Double
    let orderType: String
    let limitPrice: Double?
    let timeInForce: String
    let confirm: Bool
}

private struct APIErrorEnvelope: Decodable { let error: String }

enum APIError: LocalizedError {
    case invalidResponse
    case unauthorized
    case server(String)

    var errorDescription: String? {
        switch self {
        case .invalidResponse: "The service returned an invalid response."
        case .unauthorized: "Your session has expired. Please sign in again."
        case .server(let message): message
        }
    }
}

private extension JSONDecoder {
    static let stockWatcher: JSONDecoder = {
        let decoder = JSONDecoder()
        return decoder
    }()
}

private extension Array where Element == URLQueryItem {
    var percentEncodedQuery: String {
        var components = URLComponents()
        components.queryItems = self
        return components.percentEncodedQuery ?? ""
    }
}
