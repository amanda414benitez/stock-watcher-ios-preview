import Foundation
import SwiftUI

struct ProfessionalModuleView: View {
    @Environment(WorkspaceStore.self) private var store
    let route: WorkspaceRoute
    @State private var textValue = ""
    @State private var secondaryValue = ""
    @State private var amount = ""
    @State private var date = String(ISO8601DateFormatter().string(from: Date()).prefix(10))
    @State private var type = "deposit"
    @State private var question = ""
    @State private var answer = ""
    @State private var citations: [String] = []
    @State private var activeThreadID: UUID?
    @State private var provider = "CSV / manual"
    @State private var role = "viewer"
    @State private var busy = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !store.errorMessage.isEmpty { ErrorBanner(message: store.errorMessage) }
                switch route {
                case .cash: cashView
                case .corporate: corporateView
                case .notifications: notificationsView
                case .dataHealth: healthView
                case .income: incomeView
                case .calendar: calendarView
                case .integrations: integrationsView
                case .copilot: copilotChatView
                case .reports: reportsView
                default: EmptyState(icon: "questionmark", title: "Unavailable module", message: "This workspace module is not configured.")
                }
            }
            .padding(20)
        }
        .background(AppTheme.bone)
        .navigationTitle(title)
    }

    private var title: String {
        switch route {
        case .cash: "Cash & contributions"
        case .corporate: "Stock splits & changes"
        case .notifications: "Notifications"
        case .dataHealth: "Data Health"
        case .income: "Income"
        case .calendar: "Calendar"
        case .integrations: "Data & Sharing"
        case .copilot: "Portfolio Copilot"
        case .reports: "Reports"
        default: "Workspace"
        }
    }

    private var cashView: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Optional cash ledger", detail: "Deposits, withdrawals, dividends, fees, and uninvested cash.")
            VStack(spacing: 12) {
                Picker("Movement", selection: $type) {
                    Text("Deposit").tag("deposit"); Text("Withdrawal").tag("withdrawal"); Text("Dividend").tag("dividend"); Text("Interest").tag("interest"); Text("Fee").tag("fee"); Text("Tax").tag("tax"); Text("Adjustment").tag("adjustment")
                }
                TextField("Amount", text: $amount).keyboardType(.decimalPad)
                TextField("Currency", text: $secondaryValue).textInputAutocapitalization(.characters).onAppear { if secondaryValue.isEmpty { secondaryValue = store.displayCurrency.rawValue } }
                TextField("Date", text: $date)
                TextField("Optional note", text: $textValue)
                Button("Save money movement") {
                    guard let value = Double(amount) else { return }
                    Task { await store.addCashEntry(type: type, amount: value, currency: secondaryValue, date: date, notes: textValue); amount = ""; textValue = "" }
                }.buttonStyle(.borderedProminent).tint(AppTheme.forest)
            }.stockWatcherCard()
            SectionHeading(title: "History", detail: "\(store.cashEntries.count) saved records")
            ForEach(store.cashEntries) { entry in
                RecordRow(title: entry.type.capitalized, detail: "\(entry.amount.formatted(.currency(code: entry.currency))) · \(entry.entryDate) · \(entry.notes)") {
                    Task { await store.deleteRecord(table: "cash_entries", id: entry.id) }
                }
            }
        }
    }

    private var corporateView: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Company-driven changes", detail: "Record splits, ticker changes, mergers, and spinoffs without rewriting original trades.")
            VStack(spacing: 12) {
                TextField("Stock symbol", text: $textValue).textInputAutocapitalization(.characters)
                Picker("Change", selection: $provider) { Text("Stock split").tag("split"); Text("Reverse split").tag("reverse_split"); Text("Ticker change").tag("symbol_change"); Text("Merger").tag("merger"); Text("Spinoff").tag("spinoff"); Text("Delisting").tag("delisting") }
                TextField("Effective date", text: $date)
                TextField("Ratio, if applicable", text: $amount).keyboardType(.decimalPad)
                TextField("What happened?", text: $secondaryValue)
                Button("Save for review") {
                    Task { await store.addCorporateAction(symbol: textValue, type: provider, date: date, ratio: Double(amount), notes: secondaryValue); textValue = ""; secondaryValue = ""; amount = "" }
                }.buttonStyle(.borderedProminent).tint(AppTheme.forest)
            }.stockWatcherCard()
            SectionHeading(title: "Saved company changes", detail: "Draft records do not automatically alter holdings.")
            ForEach(store.corporateActions) { action in
                RecordRow(title: "\(action.symbol) · \(action.actionType)", detail: "\(action.effectiveDate) · \(action.status) · \(action.notes)") {
                    Task { await store.deleteRecord(table: "corporate_actions", id: action.id) }
                }
            }
        }
    }

    private var notificationsView: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: "Notification center", detail: "Alerts, security events, imports, earnings, and collaboration.")
            if store.notifications.isEmpty { EmptyState(icon: "bell", title: "No notifications yet", message: "Updates generated by the service will appear here.") }
            ForEach(store.notifications) { item in
                Button { Task { await store.markNotificationRead(item) } } label: {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: item.readAt == nil ? "bell.badge.fill" : "bell").foregroundStyle(item.readAt == nil ? AppTheme.teal : AppTheme.muted)
                        VStack(alignment: .leading, spacing: 4) { Text(item.title).font(.subheadline.weight(.semibold)); Text(item.body).font(.caption).foregroundStyle(AppTheme.muted) }
                        Spacer()
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .stockWatcherCard()
                .contextMenu { Button(role: .destructive) { Task { await store.deleteRecord(table: "notifications", id: item.id) } } label: { Label("Delete", systemImage: "trash") } }
            }
        }
    }

    private var healthView: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Portfolio confidence", detail: "Objective checks protect the credibility of calculations.")
            let score = max(0, 100 - store.healthIssues.count * 15)
            VStack(spacing: 6) { Text("\(score)%").font(.system(size: 52, weight: .bold, design: .rounded)).foregroundStyle(score > 80 ? AppTheme.green : AppTheme.amber); Text("portfolio confidence").font(.subheadline).foregroundStyle(AppTheme.muted) }.frame(maxWidth: .infinity).stockWatcherCard()
            if store.healthIssues.isEmpty { EmptyState(icon: "checkmark.shield", title: "No material consistency issues detected", message: "Keep the transaction ledger and company events current.") }
            ForEach(store.healthIssues) { issue in RecordRow(title: issue.title, detail: "\(issue.severity.capitalized) · \(issue.detail)") {} }
        }
    }

    private var incomeView: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Dividend forecast", detail: "Forecast, declared, and paid income records.")
            VStack(spacing: 12) {
                TextField("Symbol", text: $textValue).textInputAutocapitalization(.characters)
                TextField("Amount per share", text: $amount).keyboardType(.decimalPad)
                TextField("Currency", text: $secondaryValue).textInputAutocapitalization(.characters)
                TextField("Ex-dividend date", text: $date)
                Button("Add dividend") { if let value = Double(amount) { Task { await store.addDividend(symbol: textValue, amountPerShare: value, shares: nil, currency: secondaryValue.isEmpty ? "USD" : secondaryValue, exDate: date, frequency: "quarterly", status: "forecast"); amount = "" } } }.buttonStyle(.borderedProminent).tint(AppTheme.forest)
            }.stockWatcherCard()
            ForEach(store.dividends) { item in RecordRow(title: "\(item.symbol) · \(item.amountPerShare.formatted(.currency(code: item.currency))) per share", detail: "\(item.status.capitalized) · ex \(item.exDate)") { Task { await store.deleteRecord(table: "dividend_entries", id: item.id) } } }
        }
    }

    private var calendarView: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Earnings calendar", detail: "Upcoming events appear first.")
            VStack(spacing: 12) {
                TextField("Symbol", text: $textValue).textInputAutocapitalization(.characters)
                TextField("Date and time", text: $date)
                TextField("Estimated EPS", text: $amount).keyboardType(.decimalPad)
                TextField("Notes", text: $secondaryValue)
                Button("Add event") { Task { await store.addEarnings(symbol: textValue, date: date, estimatedEPS: Double(amount), actualEPS: nil, notes: secondaryValue); textValue = ""; secondaryValue = "" } }.buttonStyle(.borderedProminent).tint(AppTheme.forest)
            }.stockWatcherCard()
            ForEach(store.earnings) { item in RecordRow(title: "\(item.symbol) · \(item.eventDate)", detail: "Estimate \(item.estimatedEPS.map { String($0) } ?? "—") · \(item.notes)") { Task { await store.deleteRecord(table: "earnings_events", id: item.id) } } }
        }
    }

    private var integrationsView: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Broker data sources", detail: "Connection records never store brokerage credentials. CSV remains the active import route.")
            VStack(spacing: 12) {
                Picker("Provider", selection: $provider) { Text("CSV / manual").tag("CSV / manual"); Text("Alpaca").tag("Alpaca"); Text("Plaid Investments").tag("Plaid Investments"); Text("SnapTrade").tag("SnapTrade") }
                TextField("Connection name", text: $textValue)
                Button("Add source") { Task { await store.addBrokerConnection(provider: provider, displayName: textValue.isEmpty ? "Primary brokerage" : textValue); textValue = "" } }.buttonStyle(.borderedProminent).tint(AppTheme.forest)
            }.stockWatcherCard()
            ForEach(store.brokerConnections) { item in RecordRow(title: item.displayName, detail: "\(item.provider) · \(item.status)") { Task { await store.deleteRecord(table: "broker_connections", id: item.id) } } }
            SectionHeading(title: "Portfolio collaboration", detail: "Invite a viewer or editor; invitations activate when that email signs in and accepts.")
            VStack(spacing: 12) {
                TextField("Collaborator email", text: $secondaryValue).textInputAutocapitalization(.never).keyboardType(.emailAddress)
                Picker("Role", selection: $role) { Text("Viewer").tag("viewer"); Text("Editor").tag("editor") }.pickerStyle(.segmented)
                Button("Create invitation") { Task { await store.addPortfolioShare(email: secondaryValue, role: role); secondaryValue = "" } }.buttonStyle(.borderedProminent).tint(AppTheme.forest)
            }.stockWatcherCard()
            ForEach(store.portfolioShares) { item in RecordRow(title: item.collaboratorEmail, detail: "\(item.role) · \(item.status)") { Task { await store.deleteRecord(table: "portfolio_shares", id: item.id) } } }
        }
    }

    private var copilotView: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Portfolio Copilot", detail: "Powered by an external AI model using your Stock Watcher context. Informational only; no trades are executed.")
            TextEditor(text: $question).frame(minHeight: 120).overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line)).padding(1)
            Button(busy ? "Analyzing…" : "Ask Copilot") {
                busy = true
                Task { let result = await store.askCopilot(question); if let result { answer = result.text; citations = result.citations; activeThreadID = result.threadID; question = "" }; busy = false }
            }.buttonStyle(.borderedProminent).tint(AppTheme.forest).disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy)
            if !answer.isEmpty { VStack(alignment: .leading, spacing: 8) { Text("AI-generated interpretation").font(.caption.weight(.bold)).foregroundStyle(AppTheme.copper); Text(answer).font(.body); Text("Sources: \(citations.isEmpty ? "Stock Watcher portfolio context" : citations.joined(separator: " · ")).").font(.caption).foregroundStyle(AppTheme.muted) }.stockWatcherCard() }
            SectionHeading(title: "Conversation history", detail: "Saved privately to your account")
            ForEach(store.threads) { thread in RecordRow(title: thread.title, detail: "\(store.messages.filter { $0.threadID == thread.id }.count) messages") { Task { await store.deleteRecord(table: "ai_threads", id: thread.id) } } }
        }
    }

    private var copilotChatView: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Portfolio Copilot", detail: "Powered by an external AI model using your Stock Watcher context. Informational only; no trades are executed.")

            if !conversationMessages.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(conversationMessages) { message in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(message.role == "user" ? "You" : "Copilot")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(message.role == "user" ? AppTheme.teal : AppTheme.copper)
                            Text(message.content)
                                .font(.body)
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(message.role == "user" ? AppTheme.bone : AppTheme.paper)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
            } else if !answer.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Generated interpretation").font(.caption.weight(.bold)).foregroundStyle(AppTheme.copper)
                    Text(answer).font(.body).textSelection(.enabled)
                }.stockWatcherCard()
            }

            if !citations.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Context used").font(.caption.weight(.bold)).foregroundStyle(AppTheme.copper)
                    Text(citations.joined(separator: " · ")).font(.caption).foregroundStyle(AppTheme.muted)
                }
            }

            TextEditor(text: $question)
                .frame(minHeight: 120)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(AppTheme.line))
                .padding(1)
                .accessibilityLabel("Portfolio Copilot question")

            Button {
                let prompt = question.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !prompt.isEmpty else { return }
                busy = true
                Task {
                    let result = await store.askCopilot(prompt, threadID: activeThreadID)
                    if let result {
                        answer = result.text
                        citations = result.citations
                        activeThreadID = result.threadID
                    }
                    busy = false
                    question = ""
                }
            } label: {
                HStack {
                    if busy { ProgressView().tint(.white) }
                    Text(busy ? "Analyzing…" : "Ask Copilot")
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(AppTheme.forest)
            .disabled(question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy)

            SectionHeading(title: "Conversation history", detail: "Saved privately to your account")
            ForEach(store.threads) { thread in
                Button {
                    activeThreadID = thread.id
                    let history = store.messages.filter { $0.threadID == thread.id }
                    answer = history.last(where: { $0.role == "assistant" })?.content ?? ""
                    citations = history.last(where: { $0.role == "assistant" })?.citations ?? []
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: activeThreadID == thread.id ? "bubble.left.and.bubble.right.fill" : "bubble.left.and.bubble.right")
                            .foregroundStyle(AppTheme.teal)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(thread.title).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                            Text("\(store.messages.filter { $0.threadID == thread.id }.count) messages")
                                .font(.caption).foregroundStyle(AppTheme.muted)
                        }
                        Spacer()
                    }
                }
                .buttonStyle(.plain)
                .stockWatcherCard()
                .contextMenu {
                    Button(role: .destructive) {
                        Task { await store.deleteRecord(table: "ai_threads", id: thread.id) }
                    } label: {
                        Label("Delete conversation", systemImage: "trash")
                    }
                }
            }
        }
    }

    private var conversationMessages: [AIMessage] {
        guard let activeThreadID else { return [] }
        return store.messages.filter { $0.threadID == activeThreadID }
    }

    private var reportsView: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Reports", detail: "Save reproducible portfolio and data-health report definitions.")
            Button("Generate portfolio report") { Task { await store.createReport() } }.buttonStyle(.borderedProminent).tint(AppTheme.forest)
            ForEach(store.reports) { report in RecordRow(title: report.name, detail: report.reportType) { Task { await store.deleteRecord(table: "generated_reports", id: report.id) } } }
        }
    }
}

private struct RecordRow: View {
    let title: String
    let detail: String
    let delete: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "doc.text").foregroundStyle(AppTheme.teal)
            VStack(alignment: .leading, spacing: 3) { Text(title).font(.subheadline.weight(.semibold)); Text(detail).font(.caption).foregroundStyle(AppTheme.muted) }
            Spacer()
            if !detail.isEmpty { Button(role: .destructive, action: delete) { Image(systemName: "trash") }.buttonStyle(.borderless) }
        }
        .padding(12).background(AppTheme.paper).clipShape(RoundedRectangle(cornerRadius: 14))
    }
}
