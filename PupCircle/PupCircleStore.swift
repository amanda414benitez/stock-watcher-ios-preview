import Foundation
import Observation
import Supabase

@MainActor
@Observable
final class PupCircleStore {
    let configuration: PupCircleConfiguration
    let supabase: SupabaseClient
    private let api: PupCircleAPIClient
    private let oauth = NativeOAuthSession()
    @ObservationIgnored private var authListener: Task<Void, Never>?

    var authState: NativeAuthState = .loading
    var listings: [PupListing] = []
    var favoriteIDs: Set<String> = []
    var messages: [PupMessage] = []
    var activeThreadID: String?
    var bookings: [PupBooking] = []
    var notifications: [PupNotification] = []
    var matchResult: PupMatchResponse?
    var search = ""
    var category: PupCategory = .all
    var isBusy = false
    var errorMessage = ""
    var noticeMessage = ""

    init(configuration: PupCircleConfiguration, api: PupCircleAPIClient? = nil) {
        self.configuration = configuration
        self.supabase = SupabaseClient(supabaseURL: configuration.supabaseURL, supabaseKey: configuration.publishableKey)
        self.api = api ?? LivePupCircleAPIClient(configuration: configuration)
    }

    var currentUser: NativeUser? {
        if case .signedIn(let user) = authState { return user }
        return nil
    }

    func start() async {
        if configuration.isPreview {
            if previewScreen == "auth" {
                authState = .signedOut
                return
            }
            loadPreviewFixtures()
            return
        }

        if authListener == nil {
            authListener = Task { @MainActor [weak self] in
                guard let self else { return }
                for await (_, session) in await self.supabase.auth.authStateChanges {
                    guard !Task.isCancelled else { return }
                    if let session {
                        await self.applySignedInUser(id: session.user.id, email: session.user.email ?? "", name: session.user.userMetadata["full_name"].flatMap { value in
                            if case .string(let string) = value { return string }
                            return nil
                        } ?? "")
                    } else {
                        self.resetWorkspace()
                        self.authState = .signedOut
                    }
                }
            }
        }

        do {
            let session = try await supabase.auth.session
            await applySignedInUser(id: session.user.id, email: session.user.email ?? "", name: "")
        } catch {
            authState = .signedOut
        }
    }

    func signIn(email: String, password: String) async {
        await perform("We could not sign you in.") {
            if self.configuration.isPreview {
                self.authState = .signedIn(NativeUser(id: UUID(), email: email, name: email.split(separator: "@").first.map(String.init) ?? "Member"))
                self.noticeMessage = "Preview account loaded."
                return
            }
            let response = try await self.supabase.auth.signIn(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            await self.applySignedInUser(id: response.user.id, email: response.user.email ?? email, name: "")
        }
    }

    func signUp(name: String, email: String, password: String) async {
        await perform("We could not create your account.") {
            if self.configuration.isPreview {
                self.authState = .signedIn(NativeUser(id: UUID(), email: email, name: name.isEmpty ? "Member" : name))
                self.noticeMessage = "Preview account created."
                return
            }
            let response = try await self.supabase.auth.signUp(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            await self.applySignedInUser(id: response.user.id, email: response.user.email ?? email, name: name)
            self.noticeMessage = "Check your email to confirm your PupCircle account if verification is enabled."
        }
    }

    func sendPasswordReset(email: String) async {
        await perform("We could not send the reset email.") {
            if !self.configuration.isPreview {
                try await self.supabase.auth.resetPasswordForEmail(email, redirectTo: URL(string: "pupcircle://auth-callback/reset-password"))
            }
            self.noticeMessage = "If an account uses that email, a secure reset link is on its way."
        }
    }

    func signIn(provider: NativeOAuthProvider) async {
        guard !isBusy else { return }
        if configuration.isPreview {
            authState = .signedIn(NativeUser(id: UUID(), email: "preview@pupcircle.app", name: "Preview Member"))
            noticeMessage = "Preview sign-in completed with \(provider.title)."
            return
        }

        isBusy = true
        errorMessage = ""
        defer { isBusy = false }
        do {
            let redirect = URL(string: "\(configuration.callbackScheme)://auth-callback")!
            let url: URL
            switch provider {
            case .google: url = try await supabase.auth.getOAuthSignInURL(provider: .google, redirectTo: redirect)
            case .apple: url = try await supabase.auth.getOAuthSignInURL(provider: .apple, redirectTo: redirect)
            case .facebook: url = try await supabase.auth.getOAuthSignInURL(provider: .facebook, redirectTo: redirect)
            }
            let callback = try await oauth.authenticate(url: url, callbackScheme: configuration.callbackScheme)
            let session = try await supabase.auth.session(from: callback)
            await applySignedInUser(id: session.user.id, email: session.user.email ?? "", name: "")
        } catch is CancellationError {
            errorMessage = "Sign-in was cancelled. You can try again or use email and password."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func handleDeepLink(_ url: URL) {
        guard url.scheme == configuration.callbackScheme else { return }
        supabase.auth.handle(url)
        if url.path == "/reset-password" {
            noticeMessage = "Your secure password-reset link was received. You can now set a new password."
        } else {
            noticeMessage = "The sign-in callback was received."
        }
    }

    func signOut() async {
        if !configuration.isPreview { try? await supabase.auth.signOut() }
        resetWorkspace()
        authState = .signedOut
        noticeMessage = "You have been signed out."
    }

    func reloadListings() async {
        if configuration.isPreview { return }
        guard let token = await accessToken() else { errorMessage = "Sign in to browse the live marketplace."; return }
        await perform("Listings could not be loaded.") {
            self.listings = try await self.api.listings(token: token, query: self.search, category: self.category)
        }
    }

    func setFavorite(_ listing: PupListing) async {
        guard let user = currentUser, let token = await accessToken() else { errorMessage = "Sign in to save listings."; return }
        let next = !favoriteIDs.contains(listing.id)
        await perform("Your saved listing could not be updated.") {
            if !self.configuration.isPreview { try await self.api.setFavorite(token: token, userID: user.id.uuidString, listingID: listing.id, isFavorite: next) }
            if next { self.favoriteIDs.insert(listing.id) } else { self.favoriteIDs.remove(listing.id) }
        }
    }

    func createListing(_ draft: PupListingDraft) async {
        guard let user = currentUser, let token = await accessToken() else { errorMessage = "Sign in to create a listing."; return }
        await perform("Your listing could not be published.") {
            if self.configuration.isPreview {
                self.listings.insert(PupListing(id: UUID().uuidString, ownerID: user.id.uuidString, dogName: draft.dogName, breed: draft.breed, category: draft.category, location: draft.location, feeLabel: draft.feeLabel, schedule: draft.schedule, description: draft.description, traits: [], imageURL: nil, status: "active"), at: 0)
            } else {
                try await self.api.createListing(token: token, draft: draft, ownerID: user.id.uuidString)
                self.listings = try await self.api.listings(token: token, query: self.search, category: self.category)
            }
            self.noticeMessage = "Your listing is live."
        }
    }

    func requestBooking(for listing: PupListing, note: String) async {
        guard let user = currentUser, let token = await accessToken() else { errorMessage = "Sign in to send a request."; return }
        await perform("That request could not be sent.") {
            if !self.configuration.isPreview { try await self.api.requestBooking(token: token, listing: listing, requesterID: user.id.uuidString, note: note) }
            self.noticeMessage = "Request sent. The owner will see it in their workspace."
        }
    }

    func refreshWorkspace() async {
        guard let user = currentUser, let token = await accessToken() else { return }
        await perform("Your workspace could not be refreshed.") {
            if self.configuration.isPreview { return }
            async let nextMessages = self.api.messages(token: token)
            async let nextBookings = self.api.bookings(token: token)
            async let nextNotifications = self.api.notifications(token: token, userID: user.id.uuidString)
            self.messages = try await nextMessages
            self.activeThreadID = self.messages.first?.threadID
            self.bookings = try await nextBookings
            self.notifications = try await nextNotifications
        }
    }

    func sendMessage(_ body: String) async -> Bool {
        guard let user = currentUser, let token = await accessToken() else {
            errorMessage = "Sign in to send messages."
            return false
        }
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        guard let threadID = activeThreadID ?? messages.first?.threadID else {
            errorMessage = "Open a conversation from a request before sending a message."
            return false
        }

        var succeeded = false
        await perform("Your message could not be sent.") {
            if self.configuration.isPreview {
                self.messages.append(PupMessage(id: UUID().uuidString, threadID: threadID, senderID: user.id.uuidString, body: trimmed, createdAt: ISO8601DateFormatter().string(from: Date())))
            } else {
                try await self.api.sendMessage(token: token, threadID: threadID, senderID: user.id.uuidString, body: trimmed)
                self.messages = try await self.api.messages(token: token)
            }
            succeeded = true
        }
        return succeeded
    }

    func runMatchAdvisor() async {
        guard let token = await accessToken() else { errorMessage = "Sign in to use Match Advisor."; return }
        await perform("Match Advisor is temporarily unavailable.") {
            if self.configuration.isPreview {
                self.matchResult = PupMatchResponse(summary: "Best available matches based on your preferences", matches: self.listings.prefix(2).map { PupMatch(listingID: $0.id, score: 88, reasons: ["The connection type matches your selection.", "The listing has enough detail to start a conversation."], concerns: ["Confirm availability and exact details directly with the owner."], suggestedQuestions: ["What does a typical day look like?"]) }, mode: "preview")
            } else {
                self.matchResult = try await self.api.matchAdvisor(token: token, preferences: ["category": self.category.rawValue, "query": self.search], candidates: Array(self.listings.prefix(20)))
            }
        }
    }

    func deleteAccount() async {
        guard let token = await accessToken() else { return }
        await perform("Your account could not be deleted. Nothing was changed.") {
            if !self.configuration.isPreview { try await self.api.deleteAccount(token: token) }
            await self.signOut()
            self.noticeMessage = "Your PupCircle account was deleted."
        }
    }

    private func accessToken() async -> String? {
        if configuration.isPreview { return "preview-token" }
        return try? await supabase.auth.session.accessToken
    }

    private func applySignedInUser(id: UUID, email: String, name: String) async {
        let displayName = name.isEmpty ? email.split(separator: "@").first.map(String.init) ?? "Member" : name
        authState = .signedIn(NativeUser(id: id, email: email, name: displayName))
        await reloadListings()
        await refreshWorkspace()
    }

    private func resetWorkspace() {
        listings = []
        favoriteIDs = []
        messages = []
        activeThreadID = nil
        bookings = []
        notifications = []
        matchResult = nil
    }

    private func perform(_ fallback: String, operation: @escaping () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = ""
        defer { isBusy = false }
        do { try await operation() } catch { errorMessage = error.localizedDescription.isEmpty ? fallback : error.localizedDescription }
    }

    private func loadPreviewFixtures() {
        listings = [
            PupListing(id: "sunny", ownerID: "rescue", dogName: "Sunny", breed: "Golden Retriever", category: .adopt, location: "Austin, TX", feeLabel: "$250 adoption fee", schedule: "Meet-and-greets Sat-Sun", description: "Gentle, crate trained, and ready for a home with space for fetch.", traits: ["Vaccinated", "Good with kids"], imageURL: nil, status: "active"),
            PupListing(id: "bean", ownerID: "member-1", dogName: "Bean", breed: "Mixed breed", category: .playdate, location: "Austin, TX", feeLabel: "Free community playdate", schedule: "Weekday evenings", description: "A social pup looking for a calm friend and a shared walk.", traits: ["Friendly", "Balanced energy"], imageURL: nil, status: "active"),
            PupListing(id: "scout", ownerID: "member-2", dogName: "Scout", breed: "Border Collie", category: .sitting, location: "Round Rock, TX", feeLabel: "$35/night", schedule: "August availability", description: "An active, clever dog with a well-documented routine.", traits: ["High energy", "Routine trained"], imageURL: nil, status: "active"),
        ]
        authState = .signedIn(NativeUser(id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!, email: "preview@pupcircle.app", name: "Preview Member"))
    }

    private var previewScreen: String? {
        guard let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-preview-screen"), ProcessInfo.processInfo.arguments.indices.contains(index + 1) else { return nil }
        return ProcessInfo.processInfo.arguments[index + 1]
    }
}
