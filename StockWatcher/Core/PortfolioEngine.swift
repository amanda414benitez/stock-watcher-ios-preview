import Foundation

enum PortfolioEngine {
    private struct Lot {
        var quantity: Decimal
        let unitCost: Decimal
        let id: UUID
    }

    private struct Position {
        let symbol: String
        let company: String
        let exchange: String
        let currency: String
        var lots: [Lot]
        var fees: Decimal = 0
        var realized: Decimal = 0
    }

    static func calculate(
        transactions: [Transaction],
        quotes: [String: MarketQuote],
        method: TaxLotMethod
    ) -> [Holding] {
        var positions: [String: Position] = [:]
        let ordered = transactions.sorted { lhs, rhs in
            lhs.date == rhs.date ? lhs.id.uuidString < rhs.id.uuidString : lhs.date < rhs.date
        }

        for transaction in ordered {
            var position = positions[transaction.symbol] ?? Position(
                symbol: transaction.symbol,
                company: transaction.company,
                exchange: transaction.exchange,
                currency: transaction.currency,
                lots: []
            )
            position.fees += decimal(transaction.fee)

            if transaction.isBuy {
                position.lots.append(Lot(
                    quantity: decimal(transaction.quantity),
                    unitCost: decimal(transaction.price),
                    id: transaction.id
                ))
            } else {
                var remaining = decimal(transaction.quantity)
                while remaining > 0, !position.lots.isEmpty {
                    let lotIndex: Int
                    switch method {
                    case .fifo: lotIndex = 0
                    case .lifo: lotIndex = position.lots.count - 1
                    case .hifo:
                        lotIndex = position.lots.indices.max { lhs, rhs in
                            position.lots[lhs].unitCost < position.lots[rhs].unitCost
                        } ?? 0
                    }

                    let lot = position.lots[lotIndex]
                    let used = min(remaining, lot.quantity)
                    position.realized += used * (decimal(transaction.price) - lot.unitCost)
                    position.lots[lotIndex].quantity -= used
                    remaining -= used
                    if position.lots[lotIndex].quantity <= decimal(0.0000000001) {
                        position.lots.remove(at: lotIndex)
                    }
                }
            }
            positions[transaction.symbol] = position
        }

        let holdings: [Holding] = positions.values.compactMap { (position: Position) -> Holding? in
            let quantity = position.lots.reduce(0) { $0 + $1.quantity }
            guard quantity > decimal(0.0000000001) else { return nil }
            let cost = position.lots.reduce(0) { $0 + ($1.quantity * $1.unitCost) }
            let quote = quotes[position.symbol]
            let current = quote.map { decimal($0.price) } ?? (quantity > 0 ? cost / quantity : 0)
            let marketValue = current * quantity
            let unrealized = marketValue - cost
            let dayChange = quote.map { decimal($0.price - $0.previousClose) * quantity } ?? 0
            let gain = unrealized - position.fees
            let denominator = cost + position.fees
            let gainPercent = denominator > 0 ? (gain / denominator) * 100 : 0

            return Holding(
                symbol: position.symbol,
                company: position.company,
                exchange: position.exchange,
                currency: position.currency,
                quantity: quantity,
                cost: cost,
                fees: position.fees,
                current: current,
                marketValue: marketValue,
                dayChange: dayChange,
                gain: gain,
                realized: position.realized,
                gainPercent: gainPercent
            )
        }
        return holdings.sorted { $0.marketValue > $1.marketValue }
    }

    static func timeWeightedReturn(periods: [(startValue: Decimal, endValue: Decimal, netFlow: Decimal)]) -> Decimal {
        periods.reduce(Decimal(1)) { growth, period in
            guard period.startValue > 0 else { return growth }
            return growth * ((period.endValue - period.netFlow) / period.startValue)
        } - 1
    }

    static func normalizeBenchmark(_ points: [MarketPoint]) -> [MarketPoint] {
        guard let first = points.first(where: { $0.value > 0 })?.value, first > 0 else { return [] }
        return points.map { MarketPoint(time: $0.time, value: (($0.value / first) - 1) * 100) }
    }

    private static func decimal(_ value: Double) -> Decimal {
        Decimal(string: String(format: "%.12f", value), locale: Locale(identifier: "en_US_POSIX")) ?? 0
    }
}
