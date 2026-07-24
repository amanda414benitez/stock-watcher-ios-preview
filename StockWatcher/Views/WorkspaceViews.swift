import Foundation
import SwiftUI

struct HoldingsView: View {
    @Environment(WorkspaceStore.self) private var store
    let openOrder: (String) -> Void

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if store.holdings.isEmpty {
                    EmptyState(icon: "chart.bar.xaxis", title: "No holdings yet", message: "Add a buy transaction to calculate your first position.")
                } else {
                    ForEach(store.holdings) { holding in
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(holding.symbol).font(.headline.weight(.bold))
                                    Text("\(holding.company) · \(holding.exchange)").font(.caption).foregroundStyle(AppTheme.muted)
                                }
                                Spacer()
                                Text(store.display(holding.marketValue, currency: holding.currency).formatted(.currency(code: store.displayCurrency.rawValue))).font(.headline.monospacedDigit())
                            }
                            HStack {
                                Label("\(holding.quantity.description) shares", systemImage: "number")
                                Spacer()
                                Text("Avg \(holding.avgCost.formatted(.currency(code: holding.currency)))").font(.caption).foregroundStyle(AppTheme.muted)
                            }
                            HStack {
                                Text("P&L")
                                Spacer()
                                PositiveNegativeText(value: store.display(holding.gain, currency: holding.currency), currency: store.displayCurrency.rawValue)
                                Text("\(holding.gainPercent.formatted(.number.precision(.fractionLength(2))))%").font(.caption).foregroundStyle(holding.gain >= 0 ? AppTheme.green : AppTheme.red)
                            }
                            ProgressView(value: holding.marketValue > 0 ? NSDecimalNumber(decimal: holding.marketValue).doubleValue / max(NSDecimalNumber(decimal: store.portfolioValue).doubleValue, 1) : 0)
                                .tint(AppTheme.teal)
                            HStack {
                                if let url = BrokerHandoff.url(template: BrokerHandoff.default.quoteURLTemplate, symbol: holding.symbol) { Link("Research", destination: url) }
                                Button("Buy or sell with Alpaca") { openOrder(holding.symbol) }.buttonStyle(.borderedProminent).tint(AppTheme.forest)
                            }
                            .font(.caption.weight(.semibold))
                        }
                        .stockWatcherCard()
                    }
                }
            }
            .padding(20)
        }
        .background(AppTheme.bone)
        .navigationTitle("Holdings")
    }
}

struct LedgerHomeView: View {
    let openSheet: (SheetDestination) -> Void
    var body: some View {
        List {
            Section("Core record") {
                NavigationLink(value: WorkspaceRoute.transactions) { Label("Transactions", systemImage: "list.bullet.rectangle") }
                NavigationLink(value: WorkspaceRoute.holdings) { Label("Holdings", systemImage: "chart.bar.xaxis") }
            }
            Section("Professional records") {
                NavigationLink(value: WorkspaceRoute.cash) { Label("Cash & contributions", systemImage: "banknote") }
                NavigationLink(value: WorkspaceRoute.income) { Label("Income", systemImage: "coins") }
                NavigationLink(value: WorkspaceRoute.corporate) { Label("Stock splits & changes", systemImage: "arrow.triangle.2.circlepath") }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppTheme.bone)
        .navigationTitle("Ledger")
    }
}

struct TransactionsView: View {
    @Environment(WorkspaceStore.self) private var store
    @State private var filter = ""
    let openSheet: (SheetDestination) -> Void

    var filtered: [Transaction] {
        guard !filter.isEmpty else { return store.transactions }
        return store.transactions.filter { "\($0.symbol) \($0.company)".localizedCaseInsensitiveContains(filter) }
    }

    var body: some View {
        List {
            if filtered.isEmpty {
                EmptyState(icon: "list.bullet.rectangle", title: "No transactions yet", message: "Add a transaction or import a validated CSV ledger.")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                ForEach(filtered) { transaction in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(transaction.symbol).font(.headline.weight(.bold))
                            Text("\(transaction.side.capitalized) · \(transaction.date)").font(.caption).foregroundStyle(AppTheme.muted)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 4) {
                            Text("\(transaction.quantity.formatted()) × \(transaction.price.formatted(.currency(code: transaction.currency)))").font(.subheadline.monospacedDigit())
                            Text("Fee \(transaction.fee.formatted(.currency(code: transaction.currency)))").font(.caption).foregroundStyle(AppTheme.muted)
                        }
                    }
                    .swipeActions {
                        Button(role: .destructive) { Task { await store.deleteTransaction(transaction.id) } } label: { Label("Delete", systemImage: "trash") }
                        Button { openSheet(.transaction(transaction.id)) } label: { Label("Edit", systemImage: "pencil") }.tint(AppTheme.copper)
                    }
                }
            }
        }
        .searchable(text: $filter, prompt: "Filter symbol or company")
        .scrollContentBackground(.hidden)
        .background(AppTheme.bone)
        .navigationTitle("Transactions")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button { openSheet(.transaction(nil)) } label: { Image(systemName: "plus") } }
        }
    }
}

struct WatchlistView: View {
    @Environment(WorkspaceStore.self) private var store
    @State private var symbol = ""

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Add symbol", text: $symbol).textInputAutocapitalization(.characters)
                    Button("Add") {
                        let value = symbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                        guard !value.isEmpty else { return }
                        Task { await store.toggleWatchlist(symbol: value); symbol = "" }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AppTheme.forest)
                }
            }
            Section("Companies to monitor") {
                if store.watchlist.isEmpty {
                    EmptyState(icon: "star", title: "No watchlist items", message: "Add companies you want to monitor without recording a purchase.")
                } else {
                    ForEach(store.watchlist) { item in
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.symbol).font(.headline.weight(.bold))
                                Text(store.quotes[item.symbol]?.name ?? "Loading company").font(.caption).foregroundStyle(AppTheme.muted)
                            }
                            Spacer()
                            if let quote = store.quotes[item.symbol] {
                                Text(quote.price.formatted(.currency(code: quote.currency))).monospacedDigit()
                            }
                        }
                        .swipeActions { Button(role: .destructive) { Task { await store.toggleWatchlist(symbol: item.symbol) } } label: { Label("Remove", systemImage: "trash") } }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppTheme.bone)
        .navigationTitle("Watchlist")
    }
}

struct AlertsView: View {
    @Environment(WorkspaceStore.self) private var store
    let openSheet: (SheetDestination) -> Void

    var body: some View {
        List {
            if store.alerts.isEmpty {
                EmptyState(icon: "bell", title: "No alerts yet", message: "Open a company from Overview and create a price threshold.")
                    .listRowBackground(Color.clear)
            } else {
                ForEach(store.alerts) { alert in
                    let current = store.quotes[alert.symbol]?.price
                    let triggered = current.map { alert.condition == "above" ? $0 >= alert.target : $0 <= alert.target } ?? false
                    HStack(spacing: 12) {
                        Image(systemName: triggered ? "bell.badge.fill" : "bell.fill").foregroundStyle(triggered ? AppTheme.green : AppTheme.teal)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(alert.symbol) \(alert.condition) \(alert.target.formatted(.currency(code: alert.currency)))").font(.subheadline.weight(.semibold))
                            Text(triggered ? "Triggered now" : current.map { "Current \($0.formatted(.currency(code: alert.currency)))" } ?? "Waiting for quote").font(.caption).foregroundStyle(AppTheme.muted)
                        }
                        Spacer()
                    }
                    .swipeActions {
                        Button(role: .destructive) { Task { await store.deleteAlert(alert.id) } } label: { Label("Delete", systemImage: "trash") }
                        Button { openSheet(.alert(alert.id, symbol: alert.symbol)) } label: { Label("Edit", systemImage: "pencil") }.tint(AppTheme.copper)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppTheme.bone)
        .navigationTitle("Price alerts")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { openSheet(.alert(nil, symbol: store.selectedSymbol)) } label: { Image(systemName: "plus") } } }
    }
}

struct MonitorHomeView: View {
    @Environment(WorkspaceStore.self) private var store
    @State private var query = ""
    @AppStorage("stockwatcher.brokerName") private var brokerName = "Your brokerage"
    @AppStorage("stockwatcher.brokerBuyURLTemplate") private var brokerBuyURLTemplate = ""

    var body: some View {
        List {
            Section("Find a company") {
                TextField("Search symbol or company", text: $query)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                ForEach(store.searchResults) { result in
                    Button {
                        store.selectedSymbol = result.symbol
                        query = result.symbol
                        Task { await store.refreshQuotes() }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(result.symbol).font(.headline.weight(.bold))
                                Text("\(result.name) · \(result.exchange)").font(.caption).foregroundStyle(AppTheme.muted)
                            }
                            Spacer()
                            Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(AppTheme.teal)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Section("Monitor") {
                NavigationLink(value: WorkspaceRoute.watchlist) { Label("Watchlist", systemImage: "star") }
                NavigationLink(value: WorkspaceRoute.alerts) { Label("Alerts", systemImage: "bell") }
                NavigationLink(value: WorkspaceRoute.notifications) { Label("Notifications", systemImage: "bell.badge") }
                NavigationLink(value: WorkspaceRoute.news) { Label("News & earnings", systemImage: "newspaper") }
                NavigationLink(value: WorkspaceRoute.calendar) { Label("Calendar", systemImage: "calendar") }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppTheme.bone)
        .navigationTitle("Monitor")
        .task(id: query) {
            guard !query.isEmpty else {
                store.searchResults = []
                return
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            await store.searchMarket(query)
        }
    }
}

struct InsightsHomeView: View {
    var body: some View {
        List {
            Section("Understand the record") {
                NavigationLink(value: WorkspaceRoute.dataHealth) { Label("Data Health", systemImage: "checkmark.shield") }
                NavigationLink(value: WorkspaceRoute.copilot) { Label("Portfolio Copilot", systemImage: "sparkles") }
                NavigationLink(value: WorkspaceRoute.reports) { Label("Reports", systemImage: "doc.text") }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppTheme.bone)
        .navigationTitle("Insights")
    }
}

struct NewsView: View {
    @Environment(WorkspaceStore.self) private var store
    var body: some View {
        List {
            if store.news.isEmpty { EmptyState(icon: "newspaper", title: "No current coverage", message: "News will appear when the market provider returns headlines.") }
            ForEach(store.news) { item in
                Link(destination: URL(string: item.link)!) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.title).font(.subheadline.weight(.semibold)).foregroundStyle(AppTheme.ink)
                        Text("\(item.publisher) · \(Date(timeIntervalSince1970: TimeInterval(item.publishedAt) / 1000).formatted(date: .abbreviated, time: .shortened))").font(.caption).foregroundStyle(AppTheme.muted)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppTheme.bone)
        .navigationTitle("News & earnings")
    }
}
