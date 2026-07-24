import Foundation

enum MarketWindow: String, CaseIterable, Codable, Identifiable, Sendable {
    case oneDay = "1D"
    case oneWeek = "1W"
    case oneMonth = "1M"
    case threeMonths = "3M"
    case oneYear = "1Y"
    case all = "ALL"

    var id: String { rawValue }
}

enum TaxLotMethod: String, CaseIterable, Codable, Sendable {
    case fifo = "FIFO"
    case lifo = "LIFO"
    case hifo = "HIFO"
}

enum DisplayCurrency: String, CaseIterable, Codable, Sendable {
    case usd = "USD"
    case eur = "EUR"
    case gbp = "GBP"
    case jpy = "JPY"
    case hkd = "HKD"
    case cad = "CAD"
    case aud = "AUD"
}

struct MarketPoint: Codable, Hashable, Sendable {
    let time: Int64
    let value: Double
}

struct MarketQuote: Codable, Hashable, Sendable {
    let symbol: String
    let name: String
    let exchange: String
    let currency: String
    let price: Double
    let previousClose: Double
    let dayHigh: Double?
    let dayLow: Double?
    let marketTime: Int64
    let timezone: String
    let freshness: String
    let provider: String
    let points: [MarketPoint]

    enum CodingKeys: String, CodingKey {
        case symbol, name, exchange, currency, price
        case previousClose = "previousClose"
        case dayHigh, dayLow, marketTime, timezone, freshness, provider, points
    }
}

struct SearchResult: Codable, Hashable, Identifiable, Sendable {
    let symbol: String
    let name: String
    let exchange: String
    let type: String

    var id: String { "\(symbol)-\(exchange)" }
}

struct SearchResponse: Codable, Sendable {
    let quotes: [SearchResult]
    let news: [NewsItem]
}

struct FXResponse: Codable, Sendable {
    let base: String
    let rates: [String: Double]
    let asOf: Int64
    let provider: String
}

struct NewsItem: Codable, Hashable, Identifiable, Sendable {
    let title: String
    let publisher: String
    let link: String
    let publishedAt: Int64

    var id: String { link }
}

struct Profile: Codable, Sendable {
    let userID: UUID
    var fullName: String
    var displayCurrency: String
    var benchmarkSymbol: String
    var taxLotMethod: TaxLotMethod

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case fullName = "full_name"
        case displayCurrency = "display_currency"
        case benchmarkSymbol = "benchmark_symbol"
        case taxLotMethod = "tax_lot_method"
    }
}

struct Transaction: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let symbol: String
    let company: String
    let exchange: String
    let currency: String
    let side: String
    let date: String
    let quantity: Double
    let price: Double
    let fee: Double
    var importFingerprint: String?

    enum CodingKeys: String, CodingKey {
        case id, symbol, company, exchange, currency, side
        case date = "trade_date"
        case quantity, price, fee
        case importFingerprint = "import_fingerprint"
    }

    var isBuy: Bool { side == "buy" }
}

struct WatchlistItem: Codable, Hashable, Identifiable, Sendable {
    let userID: UUID?
    let symbol: String
    var notes: String = ""
    var tags: [String] = []
    var priority: Int = 0
    var thesis: String = ""
    var sortOrder: Int = 0

    var id: String { symbol }

    enum CodingKeys: String, CodingKey {
        case userID = "user_id"
        case symbol, notes, tags, priority, thesis
        case sortOrder = "sort_order"
    }
}

struct PriceAlert: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let userID: UUID?
    let symbol: String
    var condition: String
    var target: Double
    var currency: String
    var enabled: Bool

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case symbol, condition, target, currency, enabled
    }
}

struct DividendEntry: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let userID: UUID?
    let symbol: String
    let amountPerShare: Double
    let shares: Double?
    let currency: String
    let exDate: String
    let payDate: String?
    let frequency: String
    let status: String

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case symbol
        case amountPerShare = "amount_per_share"
        case shares, currency
        case exDate = "ex_date"
        case payDate = "pay_date"
        case frequency, status
    }
}

struct EarningsEvent: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let userID: UUID?
    let symbol: String
    let eventDate: String
    let estimatedEPS: Double?
    let actualEPS: Double?
    let notes: String
    let source: String

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case symbol
        case eventDate = "event_date"
        case estimatedEPS = "estimated_eps"
        case actualEPS = "actual_eps"
        case notes, source
    }
}

struct CashEntry: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let userID: UUID?
    let type: String
    let amount: Double
    let currency: String
    let entryDate: String
    let symbol: String?
    let notes: String

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case type, amount, currency
        case entryDate = "entry_date"
        case symbol, notes
    }
}

struct CorporateAction: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let userID: UUID?
    let symbol: String
    let actionType: String
    let effectiveDate: String
    let ratio: Double?
    let newSymbol: String?
    let cashAmount: Double?
    let currency: String?
    let notes: String
    let status: String

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case symbol
        case actionType = "action_type"
        case effectiveDate = "effective_date"
        case ratio
        case newSymbol = "new_symbol"
        case cashAmount = "cash_amount"
        case currency, notes, status
    }
}

struct BrokerConnection: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let userID: UUID?
    let provider: String
    let displayName: String
    let status: String
    let lastSyncedAt: String?
    let environment: String? = nil
    let externalAccountID: String? = nil

    enum CodingKeys: String, CodingKey {
        case id
        case userID = "user_id"
        case provider
        case displayName = "display_name"
        case status
        case lastSyncedAt = "last_synced_at"
        case environment
        case externalAccountID = "external_account_id"
    }
}

struct PortfolioShare: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let ownerUserID: UUID?
    let collaboratorEmail: String
    let role: String
    let status: String

    enum CodingKeys: String, CodingKey {
        case id
        case ownerUserID = "owner_user_id"
        case collaboratorEmail = "collaborator_email"
        case role, status
    }
}

struct NotificationItem: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let title: String
    let body: String
    let category: String
    var readAt: String?
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, title, body, category
        case readAt = "read_at"
        case createdAt = "created_at"
    }
}

struct DataHealthIssue: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let code: String
    let severity: String
    let title: String
    let detail: String
    let status: String

    enum CodingKeys: String, CodingKey {
        case id, code, severity, title, detail, status
    }
}

struct AIThread: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let title: String
    let pinned: Bool
    let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case id, title, pinned
        case updatedAt = "updated_at"
    }
}

struct AIMessage: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let threadID: UUID
    let role: String
    let content: String
    let createdAt: String
    let citations: [String]

    enum CodingKeys: String, CodingKey {
        case id
        case threadID = "thread_id"
        case role, content, citations
        case createdAt = "created_at"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        threadID = try container.decode(UUID.self, forKey: .threadID)
        role = try container.decode(String.self, forKey: .role)
        content = try container.decode(String.self, forKey: .content)
        createdAt = try container.decode(String.self, forKey: .createdAt)
        citations = (try? container.decode([String].self, forKey: .citations)) ?? []
    }
}

struct GeneratedReport: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let name: String
    let reportType: String
    let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, name
        case reportType = "report_type"
        case createdAt = "created_at"
    }
}

struct Holding: Hashable, Identifiable, Sendable {
    let symbol: String
    let company: String
    let exchange: String
    let currency: String
    let quantity: Decimal
    let cost: Decimal
    let fees: Decimal
    let current: Decimal
    let marketValue: Decimal
    let dayChange: Decimal
    let gain: Decimal
    let realized: Decimal
    let gainPercent: Decimal

    var id: String { symbol }
    var avgCost: Decimal { quantity > 0 ? cost / quantity : 0 }
}

enum AppTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case dashboard, ledger, monitor, insights, settings

    var id: String { rawValue }
    var title: String {
        switch self {
        case .dashboard: "Dashboard"
        case .ledger: "Ledger"
        case .monitor: "Monitor"
        case .insights: "Insights"
        case .settings: "Settings"
        }
    }
    var systemImage: String {
        switch self {
        case .dashboard: "chart.xyaxis.line"
        case .ledger: "list.bullet.rectangle.portrait"
        case .monitor: "eye"
        case .insights: "sparkles"
        case .settings: "gearshape"
        }
    }
}

enum WorkspaceRoute: Hashable, Sendable {
    case overview
    case holdings
    case transactions
    case cash
    case corporate
    case watchlist
    case alerts
    case notifications
    case dataHealth
    case income
    case calendar
    case integrations
    case copilot
    case reports
    case settings
    case news
}

enum SheetDestination: Identifiable, Hashable, Sendable {
    case transaction(UUID?)
    case alert(UUID?, symbol: String)
    case order(symbol: String)

    var id: String {
        switch self {
        case .transaction: "transaction"
        case .alert: "alert"
        case .order(let symbol): "order-\(symbol)"
        }
    }
}
