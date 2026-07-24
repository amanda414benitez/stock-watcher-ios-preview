import Foundation
import SwiftUI

struct TransactionEditorSheet: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let transactionID: UUID?
    @State private var draft = TransactionDraft()

    var body: some View {
        Form {
            Section("Security") {
                TextField("Symbol", text: $draft.symbol).textInputAutocapitalization(.characters)
                TextField("Company", text: $draft.company)
                TextField("Exchange", text: $draft.exchange)
                TextField("Currency", text: $draft.currency).textInputAutocapitalization(.characters)
            }
            Section("Trade") {
                Picker("Type", selection: $draft.side) { Text("Buy").tag("buy"); Text("Sell").tag("sell") }.pickerStyle(.segmented)
                TextField("Shares", text: $draft.quantity).keyboardType(.decimalPad)
                TextField("Price", text: $draft.price).keyboardType(.decimalPad)
                TextField("Fees", text: $draft.fee).keyboardType(.decimalPad)
                TextField("Trade date", text: $draft.date).keyboardType(.numbersAndPunctuation)
            }
            if !store.errorMessage.isEmpty { ErrorBanner(message: store.errorMessage).listRowBackground(Color.clear) }
        }
        .navigationTitle(transactionID == nil ? "Add transaction" : "Edit transaction")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button(store.isSaving ? "Saving…" : "Save") {
                    Task { await store.saveTransaction(draft, id: transactionID); dismiss() }
                }
                .disabled(store.isSaving || draft.symbol.isEmpty || Double(draft.quantity) == nil || Double(draft.price) == nil)
            }
        }
        .task {
            guard let transactionID, let transaction = store.transactions.first(where: { $0.id == transactionID }) else { return }
            draft = TransactionDraft(symbol: transaction.symbol, company: transaction.company, exchange: transaction.exchange, currency: transaction.currency, side: transaction.side, date: transaction.date, quantity: String(transaction.quantity), price: String(transaction.price), fee: String(transaction.fee))
        }
    }
}

struct AlertEditorSheet: View {
    @Environment(WorkspaceStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let alertID: UUID?
    let symbol: String
    @State private var draft: AlertDraft

    init(alertID: UUID?, symbol: String) {
        self.alertID = alertID
        self.symbol = symbol
        _draft = State(initialValue: AlertDraft(symbol: symbol))
    }

    var body: some View {
        Form {
            Section("Price threshold") {
                TextField("Symbol", text: $draft.symbol).textInputAutocapitalization(.characters)
                Picker("Condition", selection: $draft.condition) { Text("Price rises above").tag("above"); Text("Price falls below").tag("below") }
                TextField("Target price", text: $draft.target).keyboardType(.decimalPad)
            }
            Text("Quotes may be current, delayed, or unavailable depending on the exchange and provider timestamp.")
                .font(.footnote).foregroundStyle(AppTheme.muted)
        }
        .navigationTitle(alertID == nil ? "Create price alert" : "Edit price alert")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { Task { await store.saveAlert(draft, id: alertID); dismiss() } }.disabled(Double(draft.target) == nil)
            }
        }
        .task {
            if let alertID, let alert = store.alerts.first(where: { $0.id == alertID }) {
                draft = AlertDraft(symbol: alert.symbol, condition: alert.condition, target: String(alert.target))
            } else if draft.target.isEmpty, let quote = store.quotes[symbol] {
                draft.target = String(format: "%.2f", quote.price * 1.05)
            }
        }
    }
}
