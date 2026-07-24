import SwiftUI

struct TradeOrderSheet: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let symbol: String
    @State private var side = "buy"
    @State private var quantity = ""
    @State private var orderType = "market"
    @State private var limitPrice = ""
    @State private var environment = "paper"
    @State private var confirmed = false
    @State private var submitted = false

    var quote: MarketQuote? { store.quotes[symbol] }
    var brokerConnected: Bool { store.brokerConnections.contains { $0.provider.lowercased() == "alpaca" && $0.status == "connected" && ($0.environment ?? "paper") == environment } }

    var body: some View {
        Form {
            Section("Connected account") {
                Picker("Environment", selection: $environment) { Text("Paper trading").tag("paper"); Text("Live trading").tag("live") }
                if !brokerConnected {
                    Text("Connect this Alpaca account in Settings before sending an order.").font(.footnote).foregroundStyle(AppTheme.muted)
                    Button("Open Settings") { dismiss(); store.noticeMessage = "Use Settings → Broker trading to connect Alpaca." }
                } else {
                    Label("Alpaca connected", systemImage: "checkmark.shield.fill").foregroundStyle(AppTheme.green)
                }
            }
            Section("Order for \(symbol)") {
                Picker("Action", selection: $side) { Text("Buy").tag("buy"); Text("Sell").tag("sell") }.pickerStyle(.segmented)
                TextField("Shares", text: $quantity).keyboardType(.decimalPad)
                Picker("Order type", selection: $orderType) { Text("Market").tag("market"); Text("Limit").tag("limit") }
                if orderType == "limit" { TextField("Limit price", text: $limitPrice).keyboardType(.decimalPad) }
                if let quote { Text("Reference quote: \(quote.price.formatted(.currency(code: quote.currency))) · \(quote.freshness)").font(.footnote).foregroundStyle(AppTheme.muted) }
            }
            Section {
                Toggle("I reviewed this order and want to send it", isOn: $confirmed)
                if environment == "live" { Text("Live orders use real money and can lose money. Review the symbol, side, quantity, and order type carefully.").font(.footnote).foregroundStyle(AppTheme.red) }
                if !store.errorMessage.isEmpty { ErrorBanner(message: store.errorMessage).listRowBackground(Color.clear) }
                if submitted { Label("Order submitted. It may fill later; record the transaction only after Alpaca confirms execution.", systemImage: "checkmark.circle.fill").foregroundStyle(AppTheme.green) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppTheme.bone)
        .navigationTitle("Trade \(symbol)")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(store.isSaving ? "Sending…" : "Send order") {
                    guard let amount = Double(quantity), amount > 0 else { store.errorMessage = "Enter a share quantity greater than zero."; return }
                    let limit = orderType == "limit" ? Double(limitPrice) : nil
                    guard orderType != "limit" || (limit ?? 0) > 0 else { store.errorMessage = "Enter a valid limit price."; return }
                    Task {
                        if await store.placeAlpacaOrder(environment: environment, symbol: symbol, side: side, quantity: amount, orderType: orderType, limitPrice: limit, confirm: confirmed) != nil { submitted = true; confirmed = false }
                    }
                }
                .disabled(store.isSaving || !confirmed || !brokerConnected)
            }
        }
        .task {
            if limitPrice.isEmpty, let price = quote?.price { limitPrice = String(format: "%.2f", price) }
        }
    }
}
