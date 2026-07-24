import Foundation
import SwiftUI
import Charts

struct AppShellView: View {
    @Environment(WorkspaceStore.self) private var store
    @State private var selectedTab: AppTab = .dashboard
    @State private var dashboardPath: [WorkspaceRoute] = []
    @State private var ledgerPath: [WorkspaceRoute] = []
    @State private var monitorPath: [WorkspaceRoute] = []
    @State private var insightsPath: [WorkspaceRoute] = []
    @State private var settingsPath: [WorkspaceRoute] = []
    @State private var sheet: SheetDestination?

    var body: some View {
        TabView(selection: $selectedTab) {
            NavigationStack(path: $dashboardPath) {
                DashboardHomeView(openSheet: { sheet = $0 })
                    .navigationDestination(for: WorkspaceRoute.self, destination: destination)
            }
            .tabItem { Label(AppTab.dashboard.title, systemImage: AppTab.dashboard.systemImage) }
            .tag(AppTab.dashboard)

            NavigationStack(path: $ledgerPath) {
                LedgerHomeView(openSheet: { sheet = $0 })
                    .navigationDestination(for: WorkspaceRoute.self, destination: destination)
            }
            .tabItem { Label(AppTab.ledger.title, systemImage: AppTab.ledger.systemImage) }
            .tag(AppTab.ledger)

            NavigationStack(path: $monitorPath) {
                MonitorHomeView()
                    .navigationDestination(for: WorkspaceRoute.self, destination: destination)
            }
            .tabItem { Label(AppTab.monitor.title, systemImage: AppTab.monitor.systemImage) }
            .tag(AppTab.monitor)

            NavigationStack(path: $insightsPath) {
                InsightsHomeView()
                    .navigationDestination(for: WorkspaceRoute.self, destination: destination)
            }
            .tabItem { Label(AppTab.insights.title, systemImage: AppTab.insights.systemImage) }
            .tag(AppTab.insights)

            NavigationStack(path: $settingsPath) {
                SettingsView()
                    .navigationDestination(for: WorkspaceRoute.self, destination: destination)
            }
            .tabItem { Label(AppTab.settings.title, systemImage: AppTab.settings.systemImage) }
            .tag(AppTab.settings)
        }
        .background(AppTheme.bone.ignoresSafeArea())
        .sheet(item: $sheet) { destination in
            NavigationStack {
                switch destination {
                case .transaction(let id): TransactionEditorSheet(transactionID: id)
                case .alert(let id, let symbol): AlertEditorSheet(alertID: id, symbol: symbol)
                case .order(let symbol): TradeOrderSheet(symbol: symbol)
                }
            }
            .presentationDetents([.medium, .large])
        }
        .onChange(of: store.currentUser) { _, newValue in
            if newValue == nil {
                dashboardPath = []
                ledgerPath = []
                monitorPath = []
                insightsPath = []
                settingsPath = []
            }
        }
    }

    @ViewBuilder
    private func destination(_ route: WorkspaceRoute) -> some View {
        switch route {
        case .overview: DashboardHomeView(openSheet: { sheet = $0 })
        case .holdings: HoldingsView(openOrder: { symbol in sheet = .order(symbol: symbol) })
        case .transactions: TransactionsView(openSheet: { sheet = $0 })
        case .cash, .corporate, .notifications, .dataHealth, .income, .calendar, .integrations, .copilot, .reports:
            ProfessionalModuleView(route: route)
        case .watchlist: WatchlistView()
        case .alerts: AlertsView(openSheet: { sheet = $0 })
        case .settings: SettingsView()
        case .news: NewsView()
        }
    }
}

struct DashboardHomeView: View {
    @Environment(WorkspaceStore.self) private var store
    let openSheet: (SheetDestination) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("PORTFOLIO WORKSPACE").font(.caption.weight(.bold)).tracking(2).foregroundStyle(AppTheme.copper)
                    Text("See every position.\nUnderstand every move.").font(.system(size: 34, weight: .bold, design: .rounded)).foregroundStyle(AppTheme.forest)
                    Text("A calm, global view of what you own, what it cost, and how it is performing—with optional user-confirmed Alpaca orders.").font(.subheadline).foregroundStyle(AppTheme.muted)
                }

                if !store.errorMessage.isEmpty { ErrorBanner(message: store.errorMessage) }
                if store.isLoading { LoadingState() }

                VStack(alignment: .leading, spacing: 12) {
                    SectionHeading(title: store.selectedSymbol, detail: store.quotes[store.selectedSymbol]?.name ?? "Selected company", actionTitle: "Set alert") {
                        openSheet(.alert(nil, symbol: store.selectedSymbol))
                    }
                    QuoteCard()
                    BrokerLinksView(symbol: store.selectedSymbol) { openSheet(.order(symbol: store.selectedSymbol)) }
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    MetricCard(title: "Current value", value: store.portfolioValue.formatted(.currency(code: store.displayCurrency.rawValue)), detail: "Across open positions")
                    MetricCard(title: "Invested", value: store.invested.formatted(.currency(code: store.displayCurrency.rawValue)), detail: "Cost plus fees")
                    MetricCard(title: "Unrealized P&L", value: store.totalGain.formatted(.currency(code: store.displayCurrency.rawValue)), detail: "Current market value", tint: store.totalGain >= 0 ? AppTheme.green : AppTheme.red)
                    MetricCard(title: "Today", value: store.dayGain.formatted(.currency(code: store.displayCurrency.rawValue)), detail: "Latest quote change", tint: store.dayGain >= 0 ? AppTheme.green : AppTheme.red)
                }

                SectionHeading(title: "Next actions", detail: "Keep the record complete")
                VStack(spacing: 10) {
                    NavigationLink(value: WorkspaceRoute.transactions) { ActionRow(icon: "plus.circle", title: "Record a transaction", detail: "Holdings and performance are derived from your ledger.") }
                    NavigationLink(value: WorkspaceRoute.holdings) { ActionRow(icon: "chart.bar.xaxis", title: "Review holdings", detail: "Inspect open positions, gains, fees, and concentration.") }
                    NavigationLink(value: WorkspaceRoute.watchlist) { ActionRow(icon: "star", title: "Maintain your watchlist", detail: "Monitor companies without recording a purchase.") }
                }
            }
            .padding(20)
        }
        .background(AppTheme.bone)
        .navigationTitle("Overview")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Display currency", selection: Binding(get: { store.displayCurrency }, set: { store.displayCurrency = $0; Task { await store.refreshQuotes() } })) {
                        ForEach(DisplayCurrency.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Chart window", selection: Binding(get: { store.selectedWindow }, set: { store.selectedWindow = $0; Task { await store.refreshQuotes() } })) {
                        ForEach(MarketWindow.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: { Image(systemName: "slider.horizontal.3") }
            }
        }
    }
}

private struct QuoteCard: View {
    @Environment(WorkspaceStore.self) private var store

    var body: some View {
        let quote = store.quotes[store.selectedSymbol]
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(quote?.price.formatted(.currency(code: quote?.currency ?? "USD")) ?? "—").font(.system(size: 36, weight: .bold, design: .rounded)).monospacedDigit()
                Spacer()
                if let quote {
                    let change = quote.price - quote.previousClose
                    Text("\(change >= 0 ? "+" : "")\(change.formatted(.currency(code: quote.currency))) · \(quote.freshness)")
                        .font(.caption.weight(.semibold)).foregroundStyle(change >= 0 ? AppTheme.green : AppTheme.red)
                }
            }
            if let quote, !quote.points.isEmpty {
                Chart(quote.points, id: \.time) { point in
                    LineMark(x: .value("Time", Date(timeIntervalSince1970: TimeInterval(point.time) / 1000)), y: .value("Price", point.value))
                        .foregroundStyle(AppTheme.teal)
                }
                .chartXAxis(.hidden)
                .chartYAxis(.hidden)
                .frame(height: 140)
                .accessibilityLabel("Interactive \(quote.symbol) price chart")
            } else {
                Text("Live feed reconnecting").font(.caption).foregroundStyle(AppTheme.muted).frame(height: 140, alignment: .center)
            }
            Text(quote?.provider ?? "Market feed unavailable").font(.caption2).foregroundStyle(AppTheme.muted)
        }
        .stockWatcherCard()
    }
}

private struct BrokerLinksView: View {
    @AppStorage("stockwatcher.brokerBuyURLTemplate") private var brokerBuyURLTemplate = ""
    let symbol: String
    let openOrder: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            if let url = BrokerHandoff.url(template: BrokerHandoff.default.quoteURLTemplate, symbol: symbol) {
                Link("Research", destination: url)
            }
            Button("Buy or sell with Alpaca", action: openOrder)
                .buttonStyle(.borderedProminent)
                .tint(AppTheme.forest)
            if brokerBuyURLTemplate.isEmpty { Text("Connect Alpaca in Settings, or configure another broker for research-only handoff.").font(.caption).foregroundStyle(AppTheme.muted) }
        }
        .font(.subheadline.weight(.semibold))
        .accessibilityElement(children: .combine)
    }
}

private struct ActionRow: View {
    let icon: String
    let title: String
    let detail: String
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.title3).foregroundStyle(AppTheme.teal).frame(width: 30)
            VStack(alignment: .leading, spacing: 3) { Text(title).font(.subheadline.weight(.semibold)); Text(detail).font(.caption).foregroundStyle(AppTheme.muted) }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(AppTheme.muted)
        }
        .padding(14).background(AppTheme.paper).clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
