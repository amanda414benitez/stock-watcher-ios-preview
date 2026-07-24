import SwiftUI

private enum AuthMode: String, CaseIterable, Hashable {
    case signIn, register, forgot

    var title: String {
        switch self {
        case .signIn: "Welcome back."
        case .register: "Create your account."
        case .forgot: "Reset your password."
        }
    }

    var detail: String {
        switch self {
        case .signIn: "Open your private portfolio workspace."
        case .register: "Start with a clean record of every position."
        case .forgot: "We’ll send a secure recovery link to your email."
        }
    }
}

struct AuthView: View {
    @Environment(WorkspaceStore.self) private var store
    @State private var mode: AuthMode = .signIn
    @State private var name = ""
    @State private var email = ""
    @State private var password = ""
    @State private var confirmation = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    VStack(alignment: .leading, spacing: 10) {
                        Label("Stock Watcher", systemImage: "globe.americas.fill")
                            .font(.headline.weight(.bold))
                            .foregroundStyle(AppTheme.copper)
                        Text("Clarity across every market.")
                            .font(.system(size: 38, weight: .bold, design: .rounded))
                            .foregroundStyle(.white)
                        Text("Keep transactions, live quotes, currencies, and portfolio performance in one focused workspace.")
                            .foregroundStyle(.white.opacity(0.76))
                    }

                    VStack(alignment: .leading, spacing: 18) {
                        Picker("Account action", selection: $mode) {
                            Text("Sign in").tag(AuthMode.signIn)
                            Text("Create account").tag(AuthMode.register)
                        }
                        .pickerStyle(.segmented)

                         VStack(alignment: .leading, spacing: 5) {
                             Text(mode.title).font(.title2.weight(.bold))
                             Text(mode.detail).font(.subheadline).foregroundStyle(AppTheme.muted)
                         }

                         if mode != .forgot {
                             VStack(spacing: 10) {
                                 Text("or continue with").font(.caption).foregroundStyle(AppTheme.muted)
                                 ForEach(OAuthProvider.allCases) { provider in
                                     Button {
                                         Task { await store.signIn(provider: provider) }
                                     } label: {
                                         Label {
                                             Text(store.oauthProvider == provider ? "Connecting to \(provider.title)…" : "Continue with \(provider.title)")
                                         } icon: {
                                             Image(systemName: provider.systemImage)
                                         }
                                         .frame(maxWidth: .infinity, minHeight: 44)
                                     }
                                     .buttonStyle(.bordered)
                                     .tint(AppTheme.forest)
                                     .disabled(store.isSaving || store.isOAuthLoading)
                                     .accessibilityHint("Opens a secure Supabase sign-in page.")
                                 }
                             }
                         }

                        if mode == .register { TextField("Full name", text: $name).textContentType(.name) }
                        if mode != .forgot {
                            TextField("Email address", text: $email).textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                            SecureField(mode == .signIn ? "Password" : "Password · 12+ characters", text: $password).textContentType(mode == .signIn ? .password : .newPassword)
                        } else {
                            TextField("Email address", text: $email).textContentType(.emailAddress).keyboardType(.emailAddress).textInputAutocapitalization(.never)
                        }
                        if mode == .register { SecureField("Confirm password", text: $confirmation).textContentType(.newPassword) }

                        if !store.errorMessage.isEmpty { ErrorBanner(message: store.errorMessage) }
                        if !store.noticeMessage.isEmpty {
                            Label(store.noticeMessage, systemImage: "checkmark.circle.fill").font(.subheadline).foregroundStyle(AppTheme.green)
                        }

                         Button(actionTitle) { submit() }
                             .buttonStyle(.borderedProminent)
                             .tint(AppTheme.forest)
                             .frame(maxWidth: .infinity)
                             .disabled(store.isSaving || store.isOAuthLoading)

                        if mode == .signIn {
                            Button("Forgot password?") { mode = .forgot }
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        } else if mode == .forgot {
                            Button("Return to sign in") { mode = .signIn }
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(22)
                    .background(AppTheme.paper)
                    .clipShape(RoundedRectangle(cornerRadius: 22))
                }
                .padding(20)
            }
            .background(AppTheme.forestDeep.ignoresSafeArea())
            .scrollDismissesKeyboard(.interactively)
            .navigationBarHidden(true)
        }
    }

    private var actionTitle: String {
        switch mode {
        case .signIn: "Sign in"
        case .register: "Create account"
        case .forgot: "Send reset link"
        }
    }

    private func submit() {
        Task {
            switch mode {
            case .signIn: await store.signIn(email: email, password: password)
            case .register:
                guard password == confirmation else {
                    store.errorMessage = "The passwords do not match."
                    return
                }
                await store.signUp(name: name, email: email, password: password)
            case .forgot: await store.sendPasswordReset(email: email)
            }
        }
    }
}

#Preview("Authentication") {
    AuthView().environment(WorkspaceStore(configuration: .preview))
}
