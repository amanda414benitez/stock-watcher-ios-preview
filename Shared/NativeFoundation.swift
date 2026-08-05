import AuthenticationServices
import CryptoKit
import Foundation
import Security
import SwiftUI
import UIKit

enum NativeOAuthProvider: String, CaseIterable, Identifiable, Hashable, Sendable {
    case google
    case apple
    case facebook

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

struct NativePKCE: Sendable {
    let verifier: String
    let challenge: String

    init() {
        let bytes = (0..<32).map { _ in UInt8.random(in: 0...255) }
        verifier = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let digest = SHA256.hash(data: Data(verifier.utf8))
        challenge = Data(digest).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

enum NativeAuthState: Equatable, Sendable {
    case loading
    case signedOut
    case signedIn(NativeUser)
}

struct NativeUser: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    let email: String
    var name: String
}

enum NativeAPIError: LocalizedError, Sendable {
    case invalidResponse
    case unauthorized
    case configuration(String)
    case server(String)
    case decoding

    var errorDescription: String? {
        switch self {
        case .invalidResponse: "The service returned an invalid response."
        case .unauthorized: "Your session expired. Please sign in again."
        case .configuration(let message): message
        case .server(let message): message
        case .decoding: "The service returned data the app could not read."
        }
    }
}

@MainActor
final class NativeOAuthSession: NSObject, ASWebAuthenticationPresentationContextProviding {
    private var session: ASWebAuthenticationSession?

    func authenticate(url: URL, callbackScheme: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            let authSession = ASWebAuthenticationSession(url: url, callbackURLScheme: callbackScheme) { [weak self] callback, error in
                self?.session = nil
                if let error {
                    continuation.resume(throwing: error)
                } else if let callback {
                    continuation.resume(returning: callback)
                } else {
                    continuation.resume(throwing: NativeAPIError.server("The provider did not return an authentication callback."))
                }
            }
            authSession.presentationContextProvider = self
            authSession.prefersEphemeralWebBrowserSession = false
            session = authSession
            if !authSession.start() {
                self.session = nil
                continuation.resume(throwing: NativeAPIError.server("The secure sign-in window could not open."))
            }
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow) ?? UIWindow(frame: .zero)
    }
}

final class NativeKeychain {
    private let service: String

    init(service: String) { self.service = service }

    func save(_ value: String, account: String) throws {
        let data = Data(value.utf8)
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(base as CFDictionary)
        var item = base
        item[kSecValueData as String] = data
        let status = SecItemAdd(item as CFDictionary, nil)
        guard status == errSecSuccess else { throw NativeAPIError.server("Secure session storage is unavailable.") }
    }

    func read(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    func remove(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

struct NativeCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(16)
            .background(NativeTheme.paper)
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(NativeTheme.line, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
}

enum NativeTheme {
    static let forest = Color(red: 0.027, green: 0.239, blue: 0.208)
    static let deepForest = Color(red: 0.012, green: 0.176, blue: 0.157)
    static let bone = Color(red: 0.969, green: 0.965, blue: 0.945)
    static let paper = Color(red: 1.0, green: 0.996, blue: 0.980)
    static let ink = Color(red: 0.078, green: 0.125, blue: 0.114)
    static let muted = Color(red: 0.408, green: 0.451, blue: 0.435)
    static let line = Color(red: 0.851, green: 0.867, blue: 0.847)
    static let teal = Color(red: 0.055, green: 0.482, blue: 0.388)
    static let copper = Color(red: 0.702, green: 0.420, blue: 0.239)
    static let red = Color(red: 0.851, green: 0.310, blue: 0.278)
    static let amber = Color(red: 0.843, green: 0.580, blue: 0.180)
}

extension View {
    func nativeCard() -> some View { modifier(NativeCardModifier()) }
}

struct NativeLoadingView: View {
    let message: String

    var body: some View {
        VStack(spacing: 12) {
            ProgressView().tint(NativeTheme.teal)
            Text(message).font(.subheadline).foregroundStyle(NativeTheme.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 180)
    }
}

struct NativeEmptyView: View {
    let icon: String
    let title: String
    let message: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.largeTitle).foregroundStyle(NativeTheme.teal)
            Text(title).font(.headline)
            Text(message).font(.subheadline).foregroundStyle(NativeTheme.muted).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .nativeCard()
    }
}

struct NativeErrorView: View {
    let message: String
    var retry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(NativeTheme.red)
                .font(.subheadline)
            if let retry {
                Button("Try again", action: retry)
                    .buttonStyle(.bordered)
                    .tint(NativeTheme.forest)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .nativeCard()
    }
}

struct NativeMetricCard: View {
    let label: String
    let value: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label.uppercased()).font(.caption.weight(.bold)).tracking(1).foregroundStyle(NativeTheme.muted)
            Text(value).font(.title2.weight(.bold).monospacedDigit()).foregroundStyle(NativeTheme.forest)
            if let detail { Text(detail).font(.caption).foregroundStyle(NativeTheme.muted) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .nativeCard()
    }
}

struct NativeSectionHeader: View {
    let title: String
    let subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.weight(.bold)).foregroundStyle(NativeTheme.ink)
            if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(NativeTheme.muted) }
        }
    }
}
