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

enum AppConfigurationError: LocalizedError {
    case missingConfiguration

    var errorDescription: String? {
        "Stock Watcher is missing its Supabase or backend configuration."
    }
}
