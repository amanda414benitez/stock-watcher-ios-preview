import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(WorkspaceStore.self) private var store
    @State private var name = ""
    @State private var showingCSVImporter = false
    @State private var importResult: CSVImportResult?
    @State private var showingDeleteConfirmation = false
    @State private var newPassword = ""
    @State private var confirmPassword = ""

    var body: some View {
        Form {
            if !store.errorMessage.isEmpty {
                Section { ErrorBanner(message: store.errorMessage) }
            }
            if !store.noticeMessage.isEmpty {
                Section { Label(store.noticeMessage, systemImage: "checkmark.circle.fill").foregroundStyle(AppTheme.green) }
            }

            Section("Profile & methodology") {
                TextField("Name", text: $name)
                if let user = store.currentUser { LabeledContent("Email", value: user.email) }
                Picker("Display currency", selection: Binding(get: { store.displayCurrency }, set: { store.displayCurrency = $0 })) { ForEach(DisplayCurrency.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                Picker("Benchmark", selection: Binding(get: { store.benchmarkSymbol }, set: { store.benchmarkSymbol = $0 })) { Text("S&P 500 · SPY").tag("SPY"); Text("Nasdaq 100 · QQQ").tag("QQQ") }
                Picker("Tax-lot method", selection: Binding(get: { store.taxLotMethod }, set: { store.taxLotMethod = $0 })) { ForEach(TaxLotMethod.allCases, id: \.self) { Text($0.rawValue).tag($0) } }
                Button(store.isSaving ? "Saving…" : "Save preferences") { Task { await store.saveProfile(name: name) } }.disabled(store.isSaving)
            }

            Section("Data portability") {
                ShareLink(item: AccountExporter.json(store: store), subject: Text("Stock Watcher account export"), preview: SharePreview("Stock Watcher JSON export")) { Label("Export all account data", systemImage: "square.and.arrow.up") }
                ShareLink(item: AccountExporter.csv(store: store), subject: Text("Stock Watcher transaction ledger"), preview: SharePreview("Transaction CSV export")) { Label("Export transaction CSV", systemImage: "tablecells") }
                Button { showingCSVImporter = true } label: { Label("Import validated CSV", systemImage: "square.and.arrow.down") }
                if let result = importResult {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("Import preview").font(.subheadline.weight(.semibold))
                        Text("\(result.valid.count) valid · \(result.duplicates.count) duplicates · \(result.errors.count) errors").font(.caption).foregroundStyle(AppTheme.muted)
                        if !result.valid.isEmpty { Button("Import valid rows") { Task { await store.importTransactions(result.valid); importResult = nil } } }
                        if let error = result.errors.first { Text(error).font(.caption).foregroundStyle(AppTheme.red) }
                    }
                }
            }

            Section("Security") {
                SecureField("New password", text: $newPassword)
                SecureField("Confirm new password", text: $confirmPassword)
                Button(store.isSaving ? "Updating…" : "Update password") {
                    guard newPassword == confirmPassword, newPassword.count >= 8 else {
                        store.errorMessage = "Passwords must match and contain at least 8 characters."
                        return
                    }
                    Task {
                        await store.updatePassword(newPassword)
                        newPassword = ""
                        confirmPassword = ""
                    }
                }
                .disabled(store.isSaving || newPassword.isEmpty || confirmPassword.isEmpty)
                Button("Sign out", role: .destructive) { Task { await store.signOut() } }
                Button("Permanently delete account", role: .destructive) { showingDeleteConfirmation = true }
            }

            Section("Connected sign-in methods") {
                Text("Link a provider so you can return with the same Supabase account. Manual identity linking must be enabled by the project owner in Supabase Auth.")
                    .font(.footnote).foregroundStyle(AppTheme.muted)
                ForEach(OAuthProvider.allCases) { provider in
                    Button {
                        Task { await store.linkIdentity(provider) }
                    } label: {
                        Label("Connect \(provider.title)", systemImage: provider.systemImage)
                    }
                    .disabled(store.isSaving || store.isOAuthLoading)
                }
            }

            Section {
                Text("Stock Watcher is informational portfolio tracking. It does not execute trades or provide investment advice. Quotes and FX rates may be delayed or unavailable.")
                    .font(.footnote).foregroundStyle(AppTheme.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppTheme.bone)
        .navigationTitle("Settings")
        .onAppear { name = store.profile?.fullName ?? store.currentUser?.name ?? "" }
        .fileImporter(isPresented: $showingCSVImporter, allowedContentTypes: [.commaSeparatedText, .text], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            guard url.startAccessingSecurityScopedResource() else { return }
            defer { url.stopAccessingSecurityScopedResource() }
            if let data = try? Data(contentsOf: url) { importResult = CSVTransactionImporter.parse(data, existing: store.transactions) }
        }
        .confirmationDialog("Delete your account and every portfolio record? This cannot be undone.", isPresented: $showingDeleteConfirmation, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { Task { await store.deleteAccount() } }
            Button("Cancel", role: .cancel) {}
        }
    }
}
