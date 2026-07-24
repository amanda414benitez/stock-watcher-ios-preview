import XCTest
@testable import StockWatcher

final class ImportExportTests: XCTestCase {
    func testCSVPreviewSeparatesDuplicatesAndInvalidRows() {
        let existing = Transaction(id: UUID(), symbol: "NVDA", company: "NVIDIA", exchange: "NASDAQ", currency: "USD", side: "buy", date: "2026-01-01", quantity: 10, price: 100, fee: 0, importFingerprint: nil)
        let csv = "symbol,company,exchange,currency,side,trade_date,quantity,price,fee\nNVDA,NVIDIA,NASDAQ,USD,buy,2026-01-01,10,100,0\nAAPL,Apple,NASDAQ,USD,buy,2026-01-02,2,200,1\nBAD,Apple,NASDAQ,USD,unknown,2026-01-03,2,200,0"

        let result = CSVTransactionImporter.parse(Data(csv.utf8), existing: [existing])

        XCTAssertEqual(result.valid.count, 1)
        XCTAssertEqual(result.duplicates.count, 1)
        XCTAssertEqual(result.errors.count, 1)
    }
}
