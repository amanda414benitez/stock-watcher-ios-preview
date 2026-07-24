import Foundation

struct CSVImportResult: Sendable {
    let valid: [Transaction]
    let duplicates: [Transaction]
    let errors: [String]
}

enum CSVTransactionImporter {
    static func parse(_ data: Data, existing: [Transaction]) -> CSVImportResult {
        guard let text = String(data: data, encoding: .utf8) else { return CSVImportResult(valid: [], duplicates: [], errors: ["The file is not valid UTF-8."]) }
        let rows = text.split(whereSeparator: { $0.isNewline }).map { parseRow(String($0)) }
        guard let header = rows.first else { return CSVImportResult(valid: [], duplicates: [], errors: ["The CSV file is empty."]) }
        let columns = Dictionary(uniqueKeysWithValues: header.enumerated().map { (String($0.element).lowercased().trimmingCharacters(in: .whitespaces), $0.offset) })
        let required = ["symbol", "side", "trade_date", "quantity", "price"]
        let missing = required.filter { columns[$0] == nil }
        guard missing.isEmpty else { return CSVImportResult(valid: [], duplicates: [], errors: ["Missing columns: \(missing.joined(separator: ", "))"])}

        var valid: [Transaction] = []
        var duplicates: [Transaction] = []
        var errors: [String] = []
        let existingFingerprints = Set(existing.map(fingerprint))
        for (offset, row) in rows.dropFirst().enumerated() {
            func value(_ key: String) -> String { columns[key].flatMap { $0 < row.count ? row[$0] : nil }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
            let symbol = value("symbol").uppercased()
            let side = value("side").lowercased()
            let date = value("trade_date").isEmpty ? value("date") : value("trade_date")
            guard !symbol.isEmpty, side == "buy" || side == "sell", let quantity = Double(value("quantity")), quantity > 0, let price = Double(value("price")), price > 0, !date.isEmpty else {
                errors.append("Row \(offset + 2): symbol, side, date, quantity, and price are required.")
                continue
            }
            let transaction = Transaction(id: UUID(), symbol: symbol, company: value("company").isEmpty ? symbol : value("company"), exchange: value("exchange").isEmpty ? "Market" : value("exchange"), currency: value("currency").isEmpty ? "USD" : value("currency").uppercased(), side: side, date: date, quantity: quantity, price: price, fee: Double(value("fee")) ?? 0, importFingerprint: nil)
            if existingFingerprints.contains(fingerprint(transaction)) || valid.contains(where: { fingerprint($0) == fingerprint(transaction) }) { duplicates.append(transaction) } else { valid.append(transaction) }
        }
        return CSVImportResult(valid: valid, duplicates: duplicates, errors: errors)
    }

    private static func parseRow(_ row: String) -> [String] {
        var values: [String] = []; var current = ""; var quoted = false
        for character in row {
            if character == "\"" { quoted.toggle() }
            else if character == "," && !quoted { values.append(current); current = "" }
            else { current.append(character) }
        }
        values.append(current)
        return values
    }

    private static func fingerprint(_ transaction: Transaction) -> String { [transaction.symbol, transaction.side, transaction.date, String(transaction.quantity), String(transaction.price), String(transaction.fee)].joined(separator: "|") }
}

@MainActor
enum AccountExporter {
    static func json(store: WorkspaceStore) -> String {
        let export = ExportPayload(profile: store.profile, transactions: store.transactions, watchlist: store.watchlist, alerts: store.alerts, dividends: store.dividends, earnings: store.earnings, cash: store.cashEntries, corporateActions: store.corporateActions)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(export), let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    static func csv(store: WorkspaceStore) -> String {
        let header = "symbol,company,exchange,currency,side,trade_date,quantity,price,fee"
        let rows = store.transactions.map { ["\($0.symbol)", "\($0.company)", "\($0.exchange)", "\($0.currency)", "\($0.side)", "\($0.date)", "\($0.quantity)", "\($0.price)", "\($0.fee)"].map { escape($0) }.joined(separator: ",") }
        return ([header] + rows).joined(separator: "\n")
    }

    private static func escape(_ value: String) -> String { value.contains(",") || value.contains("\"") ? "\"\(value.replacingOccurrences(of: "\"", with: "\"\""))\"" : value }
}

private struct ExportPayload: Encodable {
    let profile: Profile?
    let transactions: [Transaction]
    let watchlist: [WatchlistItem]
    let alerts: [PriceAlert]
    let dividends: [DividendEntry]
    let earnings: [EarningsEvent]
    let cash: [CashEntry]
    let corporateActions: [CorporateAction]
}
