import Foundation

struct AppConfiguration: Sendable {
    let supabaseURL: URL
    let supabasePublishableKey: String
    let backendBaseURL: URL

    var oauthRedirectURL: URL { URL(string: "stockwatcher://auth-callback")! }
    var passwordResetRedirectURL: URL { URL(string: "stockwatcher://auth-callback/reset-password")! }

    static func fromBundle(_ bundle: Bundle = .main) -> AppConfiguration? {
        guard
            let supabaseURLString = bundle.object(forInfoDictionaryKey: "SUPABASE_URL") as? String,
            let supabaseURL = URL(string: supabaseURLString),
            let publishableKey = bundle.object(forInfoDictionaryKey: "SUPABASE_PUBLISHABLE_KEY") as? String,
            !publishableKey.isEmpty,
            let backendString = bundle.object(forInfoDictionaryKey: "BACKEND_BASE_URL") as? String,
            let backendURL = URL(string: backendString)
        else { return nil }

        return AppConfiguration(
            supabaseURL: supabaseURL,
            supabasePublishableKey: publishableKey,
            backendBaseURL: backendURL
        )
    }

    static let preview = AppConfiguration(
        supabaseURL: URL(string: "https://zgxufwtldpxflteecjzl.supabase.co")!,
        supabasePublishableKey: "preview-publishable-key",
        backendBaseURL: URL(string: "https://preview.stockwatcher.example")!
    )
}

struct BrokerHandoff: Sendable {
    let providerID: String
    let displayName: String
    let quoteURLTemplate: String
    let buyURLTemplate: String
    let supportsPrefilledSymbol: Bool

    static let `default` = BrokerHandoff(
        providerID: "custom",
        displayName: "Your brokerage",
        quoteURLTemplate: "https://finance.yahoo.com/quote/{symbol}",
        buyURLTemplate: "",
        supportsPrefilledSymbol: true
    )

    static func url(template: String, symbol: String) -> URL? {
        let value = symbol.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !value.isEmpty, template.contains("{symbol}"), let url = URL(string: template.replacingOccurrences(of: "{symbol}", with: value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value)), url.scheme == "https" else { return nil }
        return url
    }
}

enum AppConfigurationError: LocalizedError {
    case missingConfiguration

    var errorDescription: String? {
        "Stock Watcher is missing its Supabase or backend configuration."
    }
}
