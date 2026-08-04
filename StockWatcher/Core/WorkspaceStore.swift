import Foundation
import Observation
import Supabase
import AuthenticationServices
import UIKit

struct SessionUser: Identifiable, Hashable, Sendable {
    let id: UUID
    let email: String
    let name: String
}

enum AuthState: Sendable {
    case loading
    case signedOut
    case signedIn(SessionUser)
}

struct TransactionDraft: Sendable {
    var symbol = ""
    var company = ""
    var exchange = ""
    var currency = "USD"
    var side = "buy"
    var date = ISO8601DateFormatter().string(from: Date()).prefix(10).description
    var quantity = "10"
    var price = ""
    var fee = "0"
}

struct AlertDraft: Sendable {
    var symbol: String
    var condition = "above"
    var target = ""
}

enum OAuthProvider: String, CaseIterable, Identifiable, Hashable, Sendable {
    case google, apple, facebook

    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var systemImage: String {
        switch self {
        case .google: "globe"
        case .apple: "apple.logo"
        case .facebook: "person.2.fill"
        }
    }
}

@MainActor
private final class OAuthCoordinator: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let supabase: SupabaseClient
    private var webSession: ASWebAuthenticationSession?

    init(supabase: SupabaseClient) {
        self.supabase = supabase
    }

    func signIn(provider: OAuthProvider, redirectTo: URL) async throws {
        let url: URL
        switch provider {
        case .google:
            url = try await supabase.auth.getOAuthSignInURL(provider: .google, redirectTo: redirectTo)
        case .apple:
            url = try await supabase.auth.getOAuthSignInURL(provider: .apple, redirectTo: redirectTo)
        case .facebook:
            url = try await supabase.auth.getOAuthSignInURL(provider: .facebook, redirectTo: redirectTo)
        }

        let callbackURL: URL = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(url: url, callbackURLScheme: "stockwatcher") { [weak self] callbackURL, error in
                self?.webSession = nil
                if let error {
                    continuation.resume(throwing: error)
                } else if let callbackURL {
                    continuation.resume(returning: callbackURL)
                } else {
                    continuation.resume(throwing: OAuthFlowError.missingCallback)
                }
            }
            session.presentationContextProvider = self
            session.prefersEphemeralWebBrowserSession = false
            webSession = session
            session.start()
        }

        _ = try await supabase.auth.session(from: callbackURL)
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
        return window ?? UIWindow(frame: .zero)
    }
}

private enum OAuthFlowError: LocalizedError {
    case missingCallback

    var errorDescription: String? { "The provider did not return an authentication callback." }
}

@MainActor
@Observable
final class WorkspaceStore {
    let configuration: AppConfiguration
    let supabase: SupabaseClient
    let marketClient: LiveMarketAPIClient
    @ObservationIgnored private var authListener: Task<Void, Never>? = nil
    @ObservationIgnored private var oauthCoordinator: OAuthCoordinator

    var authState: AuthState = .loading
    var isLoading = false
    var isSaving = false
    var isOAuthLoading = false
    var oauthProvider: OAuthProvider?
    var errorMessage = ""
    var noticeMessage = ""
    var selectedSymbol = "NVDA"
    var selectedWindow: MarketWindow = .oneDay
    var displayCurrency: DisplayCurrency = .usd
    var benchmarkSymbol = "SPY"
    var taxLotMethod: TaxLotMethod = .fifo
    var profile: Profile?
    var transactions: [Transaction] = []
    var watchlist: [WatchlistItem] = []
    var alerts: [PriceAlert] = []
    var dividends: [DividendEntry] = []
    var earnings: [EarningsEvent] = []
    var cashEntries: [CashEntry] = []
    var corporateActions: [CorporateAction] = []
    var brokerConnections: [BrokerConnection] = []
    var portfolioShares: [PortfolioShare] = []
    var notifications: [NotificationItem] = []
    var healthIssues: [DataHealthIssue] = []
    var threads: [AIThread] = []
    var messages: [AIMessage] = []
    var reports: [GeneratedReport] = []
    var quotes: [String: MarketQuote] = [:]
    var searchResults: [SearchResult] = []
    var news: [NewsItem] = []
    var fxRates: [String: Double] = ["USD": 1]
    var fxUpdatedAt: Int64?
    var isAppVisible = true

    init(configuration: AppConfiguration) {
        self.configuration = configuration
        let client = SupabaseClient(supabaseURL: configuration.supabaseURL, supabaseKey: configuration.supabasePublishableKey)
        self.supabase = client
        self.marketClient = LiveMarketAPIClient(baseURL: configuration.backendBaseURL, supabase: client)
        self.oauthCoordinator = OAuthCoordinator(supabase: client)
    }

    var currentUser: SessionUser? {
        if case .signedIn(let user) = authState { return user }
        return nil
    }

    var holdings: [Holding] {
        PortfolioEngine.calculate(transactions: transactions, quotes: quotes, method: taxLotMethod)
    }

    var invested: Decimal { holdings.reduce(0) { $0 + display($1.cost + $1.fees, currency: $1.currency) } }
    var portfolioValue: Decimal { holdings.reduce(0) { $0 + display($1.marketValue, currency: $1.currency) } }
    var totalGain: Decimal { portfolioValue - invested }
    var dayGain: Decimal { holdings.reduce(0) { $0 + display($1.dayChange, currency: $1.currency) } }

    func start() async {
        if let previewScreen = ciPreviewScreen {
            loadCIPreview(screen: previewScreen)
            return
        }

        if authListener == nil {
            authListener = Task { @MainActor [weak self] in
                guard let self else { return }
                for await (_, session) in await self.supabase.auth.authStateChanges {
                    guard !Task.isCancelled else { return }
                    if let session {
                        await self.applySignedInUser(session.user)
                    } else {
                        self.resetWorkspace()
                        self.authState = .signedOut
                    }
                }
            }
        }

        do {
            let session = try await supabase.auth.session
            await applySignedInUser(session.user)
        } catch {
            authState = .signedOut
        }
    }

    private func applySignedInUser(_ user: User) async {
        let name = user.userMetadata["full_name"].flatMap { value -> String? in
            if case .string(let stringValue) = value { return stringValue }
            return nil
        } ?? ""
        authState = .signedIn(SessionUser(id: user.id, email: user.email ?? "", name: name.isEmpty ? user.email?.split(separator: "@").first.map(String.init) ?? "Investor" : name))
        await loadWorkspace()
    }

    func signIn(email: String, password: String) async {
        await performAuth {
            let response = try await self.supabase.auth.signIn(email: email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), password: password)
            let user = response.user
            self.authState = .signedIn(SessionUser(id: user.id, email: user.email ?? email, name: user.email?.split(separator: "@").first.map(String.init) ?? "Investor"))
            await self.loadWorkspace()
        }
    }

    func signIn(provider: OAuthProvider) async {
        errorMessage = ""
        noticeMessage = ""
        isOAuthLoading = true
        oauthProvider = provider
        defer {
            isOAuthLoading = false
            oauthProvider = nil
        }

        do {
            try await oauthCoordinator.signIn(provider: provider, redirectTo: configuration.oauthRedirectURL)
            let session = try await supabase.auth.session
            await applySignedInUser(session.user)
        } catch {
            let message = error.localizedDescription
            errorMessage = message.localizedCaseInsensitiveContains("cancel")
                ? "Sign-in was cancelled. You can try again whenever you are ready."
                : message
        }
    }

    func linkIdentity(_ provider: OAuthProvider) async {
        guard currentUser != nil else { return }
        await performAuth {
            switch provider {
            case .google: try await self.supabase.auth.linkIdentity(provider: .google)
            case .apple: try await self.supabase.auth.linkIdentity(provider: .apple)
            case .facebook: try await self.supabase.auth.linkIdentity(provider: .facebook)
            }
            self.noticeMessage = "\(provider.title) is now connected to this account."
        }
    }

    func signUp(name: String, email: String, password: String) async {
        await performAuth {
            let response = try await self.supabase.auth.signUp(
                email: email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                password: password,
                data: ["full_name": .string(name)],
                redirectTo: self.configuration.oauthRedirectURL
            )
            if let session = response.session {
                self.authState = .signedIn(SessionUser(id: session.user.id, email: session.user.email ?? email, name: name))
                await self.loadWorkspace()
            } else {
                self.noticeMessage = "Check your email to confirm your account, then return to sign in."
            }
        }
    }

    func sendPasswordReset(email: String) async {
        await performAuth {
            try await self.supabase.auth.resetPasswordForEmail(email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), redirectTo: self.configuration.passwordResetRedirectURL)
            self.noticeMessage = "Password reset instructions were sent if that email belongs to an account."
        }
    }

    func updatePassword(_ password: String) async {
        isSaving = true
        defer { isSaving = false }
        await performAuth {
            try await self.supabase.auth.update(user: UserAttributes(password: password))
            self.noticeMessage = "Your password has been updated."
        }
    }

    func signOut() async {
        try? await supabase.auth.signOut()
        resetWorkspace()
        authState = .signedOut
    }

    func deleteAccount() async {
        isSaving = true
        errorMessage = ""
        noticeMessage = "Deleting your account and portfolio records…"
        defer { isSaving = false }
        do {
            try await supabase.rpc("delete_own_account").execute()
            try? await supabase.auth.signOut()
            resetWorkspace()
            authState = .signedOut
        } catch {
            errorMessage = "Account deletion failed and your account is still active: \(error.localizedDescription)"
            noticeMessage = ""
        }
    }

    func handleDeepLink(_ url: URL) {
        if url.host == "broker-callback" {
            let status = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "broker" })?.value
            if status == "connected" {
                noticeMessage = "Alpaca is connected. Orders still require your review and confirmation."
                Task { await loadWorkspace() }
            } else {
                errorMessage = "The Alpaca connection was not completed. You can try again from Settings."
            }
            return
        }
        supabase.auth.handle(url)
    }

    func loadWorkspace() async {
        guard let user = currentUser else { return }
        isLoading = true
        errorMessage = ""
        do {
            let profiles: [Profile] = try await supabase.from("profiles").select().eq("user_id", value: user.id.uuidString).limit(1).execute().value
            profile = profiles.first
            if let profile {
                displayCurrency = DisplayCurrency(rawValue: profile.displayCurrency) ?? .usd
                benchmarkSymbol = profile.benchmarkSymbol
                taxLotMethod = profile.taxLotMethod
            }

            transactions = try await supabase.from("transactions").select().order("trade_date", ascending: true).execute().value
            watchlist = try await supabase.from("watchlist_items").select().order("sort_order", ascending: true).execute().value
            alerts = try await supabase.from("alerts").select().eq("enabled", value: true).order("created_at", ascending: false).execute().value
            dividends = (try? await supabase.from("dividend_entries").select().order("ex_date", ascending: true).execute().value) ?? []
            earnings = (try? await supabase.from("earnings_events").select().order("event_date", ascending: true).execute().value) ?? []
            cashEntries = (try? await supabase.from("cash_entries").select().is("deleted_at", value: nil).order("entry_date", ascending: false).execute().value) ?? []
            corporateActions = (try? await supabase.from("corporate_actions").select().is("deleted_at", value: nil).order("effective_date", ascending: false).execute().value) ?? []
            brokerConnections = (try? await supabase.from("broker_connections").select().order("created_at", ascending: false).execute().value) ?? []
            portfolioShares = (try? await supabase.from("portfolio_shares").select().order("created_at", ascending: false).execute().value) ?? []
            notifications = (try? await supabase.from("notifications").select().is("deleted_at", value: nil).order("created_at", ascending: false).execute().value) ?? []
            healthIssues = (try? await supabase.from("data_health_issues").select().order("created_at", ascending: false).execute().value) ?? []
            threads = (try? await supabase.from("ai_threads").select().is("deleted_at", value: nil).order("updated_at", ascending: false).execute().value) ?? []
            messages = (try? await supabase.from("ai_messages").select().order("created_at", ascending: true).execute().value) ?? []
            reports = (try? await supabase.from("generated_reports").select().is("deleted_at", value: nil).order("created_at", ascending: false).execute().value) ?? []
            isLoading = false
            await refreshQuotes()
        } catch {
            isLoading = false
            errorMessage = error.localizedDescription
        }
    }

    func refreshQuotes() async {
        guard currentUser != nil, ciPreviewScreen == nil else { return }
        let symbols = Array(Set(([selectedSymbol] + watchlist.map(\.symbol) + transactions.map(\.symbol)).prefix(10)))
        for symbol in symbols {
            guard !Task.isCancelled else { return }
            if let quote = try? await marketClient.quote(symbol: symbol, window: selectedWindow) {
                quotes[symbol] = quote
            }
        }
        await searchMarket(selectedSymbol)
        let currencies = Array(Set([displayCurrency.rawValue] + transactions.map(\.currency) + quotes.values.map(\.currency)))
        if let rates = try? await marketClient.rates(to: displayCurrency.rawValue, from: currencies) {
            fxRates = rates.rates
            fxUpdatedAt = rates.asOf
        }
    }

    func searchMarket(_ query: String) async {
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            searchResults = []
            return
        }
        if let response = try? await marketClient.search(query: value) {
            searchResults = response.quotes
            news = response.news
        }
    }

    func refreshLoop() async {
        guard ciPreviewScreen == nil else { return }
        while !Task.isCancelled {
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            if isAppVisible { await refreshQuotes() }
        }
    }

    func saveProfile(name: String) async {
        guard let user = currentUser else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            try await supabase.from("profiles").upsert(ProfilePayload(userID: user.id, fullName: name, displayCurrency: displayCurrency.rawValue, benchmarkSymbol: benchmarkSymbol, taxLotMethod: taxLotMethod.rawValue), onConflict: "user_id").execute()
            profile = Profile(userID: user.id, fullName: name, displayCurrency: displayCurrency.rawValue, benchmarkSymbol: benchmarkSymbol, taxLotMethod: taxLotMethod)
            noticeMessage = "Preferences saved."
        } catch { errorMessage = error.localizedDescription }
    }

    func saveTransaction(_ draft: TransactionDraft, id: UUID? = nil) async {
        guard let user = currentUser, let quantity = Double(draft.quantity), let price = Double(draft.price), let fee = Double(draft.fee), !draft.symbol.isEmpty else { return }
        isSaving = true
        let transaction = Transaction(id: id ?? UUID(), symbol: draft.symbol.uppercased(), company: draft.company.isEmpty ? draft.symbol.uppercased() : draft.company, exchange: draft.exchange.isEmpty ? "Market" : draft.exchange, currency: draft.currency.uppercased(), side: draft.side, date: draft.date, quantity: quantity, price: price, fee: fee, importFingerprint: nil)
        do {
            try await supabase.from("transactions").upsert(TransactionPayload(userID: user.id, transaction: transaction), onConflict: "id").execute()
            transactions = transactions.filter { $0.id != transaction.id } + [transaction]
            transactions.sort { $0.date < $1.date }
            noticeMessage = "Transaction saved."
        } catch { errorMessage = error.localizedDescription }
        isSaving = false
    }

    func importTransactions(_ imported: [Transaction]) async {
        guard let user = currentUser else { return }
        let existing = Set(transactions.map { fingerprint($0) })
        let newRows = imported.filter { !existing.contains(fingerprint($0)) }
        guard !newRows.isEmpty else { noticeMessage = "No new transactions were found."; return }
        do {
            let payloads = newRows.map { TransactionPayload(userID: user.id, transaction: $0) }
            try await supabase.from("transactions").upsert(payloads, onConflict: "id").execute()
            transactions.append(contentsOf: newRows)
            transactions.sort { $0.date < $1.date }
            noticeMessage = "Imported \(newRows.count) validated transactions."
        } catch { errorMessage = error.localizedDescription }
    }

    func deleteTransaction(_ id: UUID) async {
        do {
            try await supabase.from("transactions").delete().eq("id", value: id.uuidString).execute()
            transactions.removeAll { $0.id == id }
        } catch { errorMessage = error.localizedDescription }
    }

    func toggleWatchlist(symbol: String) async {
        guard let user = currentUser else { return }
        if watchlist.contains(where: { $0.symbol == symbol }) {
            do {
                try await supabase.from("watchlist_items").delete().eq("symbol", value: symbol).execute()
                watchlist.removeAll { $0.symbol == symbol }
            } catch { errorMessage = error.localizedDescription }
        } else {
            do {
                try await supabase.from("watchlist_items").upsert(WatchlistPayload(userID: user.id, symbol: symbol), onConflict: "user_id,symbol").execute()
                watchlist.append(WatchlistItem(userID: user.id, symbol: symbol))
            } catch { errorMessage = error.localizedDescription }
        }
    }

    func saveAlert(_ draft: AlertDraft, id: UUID? = nil) async {
        guard let user = currentUser, let target = Double(draft.target), target > 0 else { return }
        let alert = PriceAlert(id: id ?? UUID(), userID: user.id, symbol: draft.symbol.uppercased(), condition: draft.condition, target: target, currency: quotes[draft.symbol]?.currency ?? "USD", enabled: true)
        do {
            try await supabase.from("alerts").upsert(AlertPayload(userID: user.id, alert: alert), onConflict: "id").execute()
            alerts = alerts.filter { $0.id != alert.id } + [alert]
        } catch { errorMessage = error.localizedDescription }
    }

    func deleteAlert(_ id: UUID) async {
        do {
            try await supabase.from("alerts").delete().eq("id", value: id.uuidString).execute()
            alerts.removeAll { $0.id == id }
        } catch { errorMessage = error.localizedDescription }
    }

    func deleteRecord(table: String, id: UUID) async {
        do {
            try await supabase.from(table).delete().eq("id", value: id.uuidString).execute()
            switch table {
            case "cash_entries": cashEntries.removeAll { $0.id == id }
            case "corporate_actions": corporateActions.removeAll { $0.id == id }
            case "dividend_entries": dividends.removeAll { $0.id == id }
            case "earnings_events": earnings.removeAll { $0.id == id }
            case "broker_connections": brokerConnections.removeAll { $0.id == id }
            case "portfolio_shares": portfolioShares.removeAll { $0.id == id }
            case "notifications": notifications.removeAll { $0.id == id }
            case "generated_reports": reports.removeAll { $0.id == id }
            case "ai_threads": threads.removeAll { $0.id == id }
            default: break
            }
        } catch { errorMessage = error.localizedDescription }
    }

    func askCopilot(_ question: String, threadID: UUID? = nil) async -> CopilotResponse? {
        do {
            let response = try await marketClient.copilot(question: question, threadID: threadID, selectedSymbol: selectedSymbol)
            await reloadProfessionalRecords()
            return response
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func startBrokerConnection(environment: String) async -> URL? {
        errorMessage = ""
        do {
            return try await marketClient.brokerAuthorizationURL(environment: environment)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func placeAlpacaOrder(environment: String, symbol: String, side: String, quantity: Double, orderType: String, limitPrice: Double?, confirm: Bool) async -> BrokerOrderResponse? {
        isSaving = true
        errorMessage = ""
        defer { isSaving = false }
        do {
            let response = try await marketClient.placeOrder(environment: environment, symbol: symbol, side: side, quantity: quantity, orderType: orderType, limitPrice: limitPrice, confirm: confirm)
            let orderStatus = response.order.status ?? "accepted"
            noticeMessage = "Order submitted to Alpaca with status \(orderStatus). Check Alpaca for final execution, then record the filled trade in Transactions."
            return response
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }

    func disconnectAlpaca(environment: String) async {
        do {
            try await marketClient.disconnectBroker(environment: environment)
            brokerConnections.removeAll { $0.provider.lowercased() == "alpaca" && ($0.environment ?? "paper") == environment }
            noticeMessage = "Alpaca \(environment) connection disconnected."
        } catch { errorMessage = error.localizedDescription }
    }

    func addCashEntry(type: String, amount: Double, currency: String, date: String, notes: String) async {
        guard let user = currentUser else { return }
        let id = UUID()
        do {
            try await supabase.from("cash_entries").insert(CashPayload(id: id, userID: user.id, type: type, amount: amount, currency: currency.uppercased(), entryDate: date, notes: notes)).execute()
            cashEntries.insert(CashEntry(id: id, userID: user.id, type: type, amount: amount, currency: currency.uppercased(), entryDate: date, symbol: nil, notes: notes), at: 0)
        } catch { errorMessage = error.localizedDescription }
    }

    func addCorporateAction(symbol: String, type: String, date: String, ratio: Double?, notes: String) async {
        guard let user = currentUser else { return }
        let id = UUID()
        do {
            try await supabase.from("corporate_actions").insert(CorporatePayload(id: id, userID: user.id, symbol: symbol.uppercased(), actionType: type, effectiveDate: date, ratio: ratio, notes: notes)).execute()
            corporateActions.insert(CorporateAction(id: id, userID: user.id, symbol: symbol.uppercased(), actionType: type, effectiveDate: date, ratio: ratio, newSymbol: nil, cashAmount: nil, currency: "USD", notes: notes, status: "draft"), at: 0)
        } catch { errorMessage = error.localizedDescription }
    }

    func addDividend(symbol: String, amountPerShare: Double, shares: Double?, currency: String, exDate: String, frequency: String, status: String) async {
        guard let user = currentUser else { return }
        let id = UUID()
        do {
            try await supabase.from("dividend_entries").insert(DividendPayload(id: id, userID: user.id, symbol: symbol.uppercased(), amountPerShare: amountPerShare, shares: shares, currency: currency.uppercased(), exDate: exDate, frequency: frequency, status: status)).execute()
            dividends.append(DividendEntry(id: id, userID: user.id, symbol: symbol.uppercased(), amountPerShare: amountPerShare, shares: shares, currency: currency.uppercased(), exDate: exDate, payDate: nil, frequency: frequency, status: status))
        } catch { errorMessage = error.localizedDescription }
    }

    func addEarnings(symbol: String, date: String, estimatedEPS: Double?, actualEPS: Double?, notes: String) async {
        guard let user = currentUser else { return }
        let id = UUID()
        do {
            try await supabase.from("earnings_events").insert(EarningsPayload(id: id, userID: user.id, symbol: symbol.uppercased(), eventDate: date, estimatedEPS: estimatedEPS, actualEPS: actualEPS, notes: notes)).execute()
            earnings.append(EarningsEvent(id: id, userID: user.id, symbol: symbol.uppercased(), eventDate: date, estimatedEPS: estimatedEPS, actualEPS: actualEPS, notes: notes, source: "manual"))
        } catch { errorMessage = error.localizedDescription }
    }

    func addBrokerConnection(provider: String, displayName: String) async {
        guard let user = currentUser else { return }
        let id = UUID()
        do {
            try await supabase.from("broker_connections").insert(BrokerPayload(id: id, userID: user.id, provider: provider, displayName: displayName)).execute()
            brokerConnections.append(BrokerConnection(id: id, userID: user.id, provider: provider, displayName: displayName, status: "manual", lastSyncedAt: nil))
        } catch { errorMessage = error.localizedDescription }
    }

    func addPortfolioShare(email: String, role: String) async {
        guard let user = currentUser else { return }
        let id = UUID()
        let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        do {
            try await supabase.from("portfolio_shares").upsert(SharePayload(id: id, ownerUserID: user.id, collaboratorEmail: normalizedEmail, role: role), onConflict: "owner_user_id,collaborator_email").execute()
            portfolioShares.removeAll { $0.collaboratorEmail.lowercased() == normalizedEmail }
            if let stored: [PortfolioShare] = try? await supabase.from("portfolio_shares").select().eq("collaborator_email", value: normalizedEmail).limit(1).execute().value, let share = stored.first {
                portfolioShares.append(share)
            } else {
                portfolioShares.append(PortfolioShare(id: id, ownerUserID: user.id, collaboratorEmail: normalizedEmail, role: role, status: "pending"))
            }
        } catch { errorMessage = error.localizedDescription }
    }

    func createReport() async {
        guard let user = currentUser else { return }
        let id = UUID()
        do {
            try await supabase.from("generated_reports").insert(ReportPayload(id: id, userID: user.id, name: "Portfolio review \(Date.now.formatted(date: .abbreviated, time: .omitted))", reportType: "portfolio_summary")).execute()
            reports.insert(GeneratedReport(id: id, name: "Portfolio review \(Date.now.formatted(date: .abbreviated, time: .omitted))", reportType: "portfolio_summary", createdAt: ISO8601DateFormatter().string(from: Date())), at: 0)
        } catch { errorMessage = error.localizedDescription }
    }

    func markNotificationRead(_ notification: NotificationItem) async {
        do {
            let value = notification.readAt == nil ? ISO8601DateFormatter().string(from: Date()) : nil
            try await supabase.from("notifications").update(NotificationReadPayload(readAt: value)).eq("id", value: notification.id.uuidString).execute()
            if let index = notifications.firstIndex(where: { $0.id == notification.id }) { notifications[index].readAt = value }
        } catch { errorMessage = error.localizedDescription }
    }

    func reloadProfessionalRecords() async {
        guard let user = currentUser else { return }
        _ = user
        notifications = (try? await supabase.from("notifications").select().is("deleted_at", value: nil).order("created_at", ascending: false).execute().value) ?? notifications
        threads = (try? await supabase.from("ai_threads").select().is("deleted_at", value: nil).order("updated_at", ascending: false).execute().value) ?? threads
        messages = (try? await supabase.from("ai_messages").select().order("created_at", ascending: true).execute().value) ?? messages
    }

    func resetWorkspace() {
        profile = nil
        transactions = []
        watchlist = []
        alerts = []
        quotes = [:]
        searchResults = []
        dividends = []
        earnings = []
        cashEntries = []
        corporateActions = []
        brokerConnections = []
        portfolioShares = []
        notifications = []
        healthIssues = []
        threads = []
        messages = []
        reports = []
        news = []
    }

    func display(_ amount: Decimal, currency: String) -> Decimal {
        amount * Decimal(fxRates[currency] ?? 1)
    }

    private func fingerprint(_ transaction: Transaction) -> String {
        [transaction.symbol, transaction.side, transaction.date, String(transaction.quantity), String(transaction.price), String(transaction.fee)].joined(separator: "|")
    }

    private func performAuth(_ operation: @escaping () async throws -> Void) async {
        errorMessage = ""
        noticeMessage = ""
        do { try await operation() }
        catch {
            let message = error.localizedDescription
            errorMessage = message.localizedCaseInsensitiveContains("cancel")
                ? "The authentication flow was cancelled."
                : message
        }
    }

    private var ciPreviewScreen: String? {
        guard Bundle.main.object(forInfoDictionaryKey: "CI_PREVIEW_MODE") as? String == "YES" else { return nil }
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: "-preview-screen"), arguments.indices.contains(index + 1) else { return "auth" }
        return arguments[index + 1]
    }

    private func loadCIPreview(screen: String) {
        resetWorkspace()
        isLoading = false
        errorMessage = ""
        noticeMessage = ""
        displayCurrency = .usd
        benchmarkSymbol = "SPY"
        taxLotMethod = .fifo

        guard screen == "dashboard" else {
            authState = .signedOut
            return
        }

        let userID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let previewUser = SessionUser(id: userID, email: "preview@stockwatcher.app", name: "Preview Investor")
        authState = .signedIn(previewUser)
        profile = Profile(userID: userID, fullName: previewUser.name, displayCurrency: "USD", benchmarkSymbol: "SPY", taxLotMethod: .fifo)

        transactions = [
            Transaction(id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!, symbol: "NVDA", company: "NVIDIA Corporation", exchange: "NASDAQ", currency: "USD", side: "buy", date: "2026-01-10", quantity: 10, price: 150, fee: 1, importFingerprint: nil),
            Transaction(id: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!, symbol: "AAPL", company: "Apple Inc.", exchange: "NASDAQ", currency: "USD", side: "buy", date: "2026-02-03", quantity: 5, price: 190, fee: 1, importFingerprint: nil)
        ]
        watchlist = [
            WatchlistItem(userID: userID, symbol: "MSFT", notes: "Cloud and AI watch", tags: ["quality"], priority: 1, thesis: "", sortOrder: 0),
            WatchlistItem(userID: userID, symbol: "AMZN", notes: "", tags: ["growth"], priority: 0, thesis: "", sortOrder: 1)
        ]

        let now = Int64(Date().timeIntervalSince1970 * 1000)
        quotes = [
            "NVDA": MarketQuote(
                symbol: "NVDA", name: "NVIDIA Corporation", exchange: "NASDAQ", currency: "USD",
                price: 182.64, previousClose: 178.92, dayHigh: 184.10, dayLow: 177.48,
                marketTime: now, timezone: "America/New_York", freshness: "Live", provider: "Preview feed",
                points: [
                    MarketPoint(time: now - 300_000, value: 179.10), MarketPoint(time: now - 240_000, value: 180.35),
                    MarketPoint(time: now - 180_000, value: 179.82), MarketPoint(time: now - 120_000, value: 181.64),
                    MarketPoint(time: now - 60_000, value: 181.22), MarketPoint(time: now, value: 182.64)
                ]
            ),
            "AAPL": MarketQuote(
                symbol: "AAPL", name: "Apple Inc.", exchange: "NASDAQ", currency: "USD",
                price: 212.35, previousClose: 209.75, dayHigh: 213.02, dayLow: 208.90,
                marketTime: now, timezone: "America/New_York", freshness: "Live", provider: "Preview feed",
                points: [
                    MarketPoint(time: now - 300_000, value: 210.10), MarketPoint(time: now - 240_000, value: 210.42),
                    MarketPoint(time: now - 180_000, value: 211.30), MarketPoint(time: now - 120_000, value: 211.05),
                    MarketPoint(time: now - 60_000, value: 212.02), MarketPoint(time: now, value: 212.35)
                ]
            )
        ]
        fxRates = ["USD": 1]
    }
}

private struct ProfilePayload: Encodable {
    let userID: UUID
    let fullName: String
    let displayCurrency: String
    let benchmarkSymbol: String
    let taxLotMethod: String
    enum CodingKeys: String, CodingKey { case userID = "user_id"; case fullName = "full_name"; case displayCurrency = "display_currency"; case benchmarkSymbol = "benchmark_symbol"; case taxLotMethod = "tax_lot_method" }
}

private struct TransactionPayload: Encodable {
    let userID: UUID
    let transaction: Transaction
    enum CodingKeys: String, CodingKey { case id; case userID = "user_id"; case symbol, company, exchange, currency, side, tradeDate = "trade_date", quantity, price, fee, importFingerprint = "import_fingerprint" }
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(transaction.id, forKey: .id)
        try container.encode(userID, forKey: .userID)
        try container.encode(transaction.symbol, forKey: .symbol)
        try container.encode(transaction.company, forKey: .company)
        try container.encode(transaction.exchange, forKey: .exchange)
        try container.encode(transaction.currency, forKey: .currency)
        try container.encode(transaction.side, forKey: .side)
        try container.encode(transaction.date, forKey: .tradeDate)
        try container.encode(transaction.quantity, forKey: .quantity)
        try container.encode(transaction.price, forKey: .price)
        try container.encode(transaction.fee, forKey: .fee)
        try container.encode(transaction.importFingerprint, forKey: .importFingerprint)
    }
}

private struct WatchlistPayload: Encodable {
    let userID: UUID
    let symbol: String
    enum CodingKeys: String, CodingKey { case userID = "user_id"; case symbol }
}

private struct AlertPayload: Encodable {
    let userID: UUID
    let alert: PriceAlert
    enum CodingKeys: String, CodingKey { case id; case userID = "user_id"; case symbol, condition, target, currency, enabled }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(alert.id, forKey: .id)
        try container.encode(userID, forKey: .userID)
        try container.encode(alert.symbol, forKey: .symbol)
        try container.encode(alert.condition, forKey: .condition)
        try container.encode(alert.target, forKey: .target)
        try container.encode(alert.currency, forKey: .currency)
        try container.encode(alert.enabled, forKey: .enabled)
    }
}
private struct NotificationReadPayload: Encodable { let readAt: String?; enum CodingKeys: String, CodingKey { case readAt = "read_at" } }

private struct CashPayload: Encodable {
    let id: UUID; let userID: UUID; let type: String; let amount: Double; let currency: String; let entryDate: String; let notes: String
    enum CodingKeys: String, CodingKey { case id; case userID = "user_id"; case type, amount, currency; case entryDate = "entry_date"; case notes }
}

private struct CorporatePayload: Encodable {
    let id: UUID; let userID: UUID; let symbol: String; let actionType: String; let effectiveDate: String; let ratio: Double?; let notes: String
    enum CodingKeys: String, CodingKey { case id; case userID = "user_id"; case symbol; case actionType = "action_type"; case effectiveDate = "effective_date"; case ratio, notes }
}

private struct DividendPayload: Encodable {
    let id: UUID; let userID: UUID; let symbol: String; let amountPerShare: Double; let shares: Double?; let currency: String; let exDate: String; let frequency: String; let status: String
    enum CodingKeys: String, CodingKey { case id; case userID = "user_id"; case symbol; case amountPerShare = "amount_per_share"; case shares, currency; case exDate = "ex_date"; case frequency, status }
}

private struct EarningsPayload: Encodable {
    let id: UUID; let userID: UUID; let symbol: String; let eventDate: String; let estimatedEPS: Double?; let actualEPS: Double?; let notes: String
    enum CodingKeys: String, CodingKey { case id; case userID = "user_id"; case symbol; case eventDate = "event_date"; case estimatedEPS = "estimated_eps"; case actualEPS = "actual_eps"; case notes; }
}

private struct BrokerPayload: Encodable {
    let id: UUID; let userID: UUID; let provider: String; let displayName: String
    enum CodingKeys: String, CodingKey { case id; case userID = "user_id"; case provider; case displayName = "display_name" }
}

private struct SharePayload: Encodable {
    let id: UUID; let ownerUserID: UUID; let collaboratorEmail: String; let role: String
    enum CodingKeys: String, CodingKey { case id; case ownerUserID = "owner_user_id"; case collaboratorEmail = "collaborator_email"; case role }
}

private struct ReportPayload: Encodable {
    let id: UUID; let userID: UUID; let name: String; let reportType: String
    enum CodingKeys: String, CodingKey { case id; case userID = "user_id"; case name; case reportType = "report_type" }
}
