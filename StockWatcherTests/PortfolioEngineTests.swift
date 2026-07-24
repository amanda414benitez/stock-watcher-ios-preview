import XCTest
@testable import StockWatcher

final class PortfolioEngineTests: XCTestCase {
    func testFIFORealizedAndUnrealizedValues() {
        let first = Transaction(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, symbol: "NVDA", company: "NVIDIA", exchange: "NASDAQ", currency: "USD", side: "buy", date: "2026-01-01", quantity: 10, price: 100, fee: 1, importFingerprint: nil)
        let second = Transaction(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, symbol: "NVDA", company: "NVIDIA", exchange: "NASDAQ", currency: "USD", side: "buy", date: "2026-01-02", quantity: 10, price: 120, fee: 1, importFingerprint: nil)
        let sale = Transaction(id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!, symbol: "NVDA", company: "NVIDIA", exchange: "NASDAQ", currency: "USD", side: "sell", date: "2026-01-03", quantity: 5, price: 130, fee: 1, importFingerprint: nil)
        let quote = MarketQuote(symbol: "NVDA", name: "NVIDIA", exchange: "NASDAQ", currency: "USD", price: 140, previousClose: 135, dayHigh: nil, dayLow: nil, marketTime: 0, timezone: "America/New_York", freshness: "Live", provider: "Test", points: [])

        let holdings = PortfolioEngine.calculate(transactions: [first, second, sale], quotes: ["NVDA": quote], method: .fifo)

        XCTAssertEqual(holdings.count, 1)
        XCTAssertEqual(holdings[0].quantity, Decimal(15))
        XCTAssertEqual(holdings[0].realized, Decimal(150))
        XCTAssertEqual(holdings[0].marketValue, Decimal(2100))
    }

    func testHIFOUsesHighestCostLotFirst() {
        let low = Transaction(id: UUID(), symbol: "AAPL", company: "Apple", exchange: "NASDAQ", currency: "USD", side: "buy", date: "2026-01-01", quantity: 1, price: 100, fee: 0, importFingerprint: nil)
        let high = Transaction(id: UUID(), symbol: "AAPL", company: "Apple", exchange: "NASDAQ", currency: "USD", side: "buy", date: "2026-01-02", quantity: 1, price: 200, fee: 0, importFingerprint: nil)
        let sale = Transaction(id: UUID(), symbol: "AAPL", company: "Apple", exchange: "NASDAQ", currency: "USD", side: "sell", date: "2026-01-03", quantity: 1, price: 250, fee: 0, importFingerprint: nil)

        let holding = PortfolioEngine.calculate(transactions: [low, high, sale], quotes: [:], method: .hifo)[0]
        XCTAssertEqual(holding.realized, Decimal(50))
        XCTAssertEqual(holding.quantity, Decimal(1))
        XCTAssertEqual(holding.avgCost, Decimal(100))
    }

    func testTimeWeightedReturnSubtractsNetFlows() {
        let result = PortfolioEngine.timeWeightedReturn(periods: [
            (startValue: 100, endValue: 120, netFlow: 10),
            (startValue: 110, endValue: 121, netFlow: 0),
        ])
        XCTAssertEqual(NSDecimalNumber(decimal: result).doubleValue, 0.21, accuracy: 0.0001)
    }
}
