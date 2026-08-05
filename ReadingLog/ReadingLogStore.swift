import Foundation
import Observation

@MainActor
@Observable
final class ReadingLogStore {
    let configuration: ReadingLogConfiguration
    private let api: ReadingLogAPIClient
    private let keychain = NativeKeychain(service: "com.readinglog.mobile")
    private let oauth = NativeOAuthSession()

    var authState: NativeAuthState = .loading
    var books: [ReadingBook] = []
    var progress: [ReadingProgress] = []
    var notes: [ReadingNote] = []
    var sessions: [ReadingSession] = []
    var goal: ReadingGoal?
    var coachMessages: [ReadingCoachMessage] = [
        ReadingCoachMessage(role: "assistant", content: "Hi! I can help you understand your reading activity, add a book, log progress, or organize notes.")
    ]
    var isBusy = false
    var errorMessage = ""
    var noticeMessage = ""
    var activeBookID: String?

    private var pendingOAuthState: String?
    private var pendingOAuthVerifier: String?

    init(configuration: ReadingLogConfiguration, api: ReadingLogAPIClient? = nil) {
        self.configuration = configuration
        self.api = api ?? LiveReadingLogAPIClient(baseURL: configuration.backendURL)
    }

    var currentUser: NativeUser? {
        if case .signedIn(let user) = authState { return user }
        return nil
    }

    var readingBooks: [ReadingBook] { books.filter { $0.status == .reading } }
    var finishedBooks: [ReadingBook] { books.filter { $0.status == .finished } }
    var totalPages: Int { books.compactMap(\.pages).reduce(0, +) }
    var completedPages: Int { progress.reduce(0) { $0 + $1.pagesRead } }

    func start() async {
        if configuration.isPreview {
            if previewScreen == "auth" {
                authState = .signedOut
                return
            }
            loadPreviewFixtures()
            return
        }

        guard let token = keychain.read(account: "session") else {
            authState = .signedOut
            return
        }
        do {
            let payload = try await api.loadSession(token: token)
            guard let user = payload.user else {
                keychain.remove(account: "session")
                authState = .signedOut
                return
            }
            apply(payload, user: user)
        } catch {
            keychain.remove(account: "session")
            authState = .signedOut
            errorMessage = error.localizedDescription
        }
    }

    func signIn(email: String, password: String) async {
        await perform("We could not sign you in.") {
            if self.configuration.isPreview {
                self.authState = .signedIn(NativeUser(id: UUID(), email: email, name: email.split(separator: "@").first.map(String.init) ?? "Reader"))
                self.noticeMessage = "Preview account loaded."
                return
            }
            let response = try await self.api.signIn(email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            try self.keychain.save(response.token, account: "session")
            self.authState = .signedIn(response.user)
            await self.loadWorkspace(token: response.token)
        }
    }

    func signUp(name: String, email: String, password: String) async {
        await perform("We could not create your account.") {
            if self.configuration.isPreview {
                self.authState = .signedIn(NativeUser(id: UUID(), email: email, name: name.isEmpty ? "Reader" : name))
                self.noticeMessage = "Preview account created."
                return
            }
            let response = try await self.api.signUp(name: name, email: email.trimmingCharacters(in: .whitespacesAndNewlines), password: password)
            try self.keychain.save(response.token, account: "session")
            self.authState = .signedIn(response.user)
            await self.loadWorkspace(token: response.token)
        }
    }

    func sendPasswordReset(email: String) async {
        await perform("We could not send the reset email.") {
            if !self.configuration.isPreview { try await self.api.sendPasswordReset(email: email) }
            self.noticeMessage = "If an account uses that email, a secure reset link is on its way."
        }
    }

    func signIn(provider: NativeOAuthProvider) async {
        guard !isBusy else { return }
        if configuration.isPreview {
            authState = .signedIn(NativeUser(id: UUID(), email: "preview@readinglog.app", name: "Preview Reader"))
            noticeMessage = "Preview sign-in completed with \(provider.title)."
            return
        }

        isBusy = true
        errorMessage = ""
        defer { isBusy = false }
        do {
            let pkce = NativePKCE()
            let state = UUID().uuidString
            let redirectURI = URL(string: "\(configuration.callbackScheme)://auth-callback")!
            pendingOAuthState = state
            pendingOAuthVerifier = pkce.verifier
            let url = try api.beginOAuth(provider: provider, state: state, challenge: pkce.challenge, redirectURI: redirectURI)
            let callback = try await oauth.authenticate(url: url, callbackScheme: configuration.callbackScheme)
            let values = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
            let code = values.first(where: { $0.name == "code" })?.value
            let returnedState = values.first(where: { $0.name == "state" })?.value
            guard let code, returnedState == pendingOAuthState, let verifier = pendingOAuthVerifier else {
                throw NativeAPIError.server("The provider callback could not be verified. Please try again.")
            }
            let response = try await api.exchangeOAuth(code: code, state: returnedState ?? "", verifier: verifier, redirectURI: redirectURI)
            try keychain.save(response.token, account: "session")
            authState = .signedIn(response.user)
            await loadWorkspace(token: response.token)
        } catch is CancellationError {
            errorMessage = "Sign-in was cancelled. You can try again or use email and password."
        } catch {
            errorMessage = error.localizedDescription
        }
        pendingOAuthState = nil
        pendingOAuthVerifier = nil
    }

    func handleDeepLink(_ url: URL) {
        guard url.scheme == configuration.callbackScheme else { return }
        noticeMessage = "The sign-in callback was received. Return to the app to finish signing in."
    }

    func signOut() async {
        keychain.remove(account: "session")
        authState = .signedOut
        books = []
        progress = []
        notes = []
        sessions = []
        goal = nil
        noticeMessage = "You have been signed out."
    }

    func addBook(title: String, authors: String) async {
        guard let token = keychain.read(account: "session") else { errorMessage = "Sign in to add a book."; return }
        await perform("The book could not be added.") {
            if self.configuration.isPreview {
                self.books.insert(ReadingBook(id: UUID().uuidString, title: title, authors: authors, cover: nil, pages: 300, status: .want, rating: 0, tags: [], description: nil), at: 0)
            } else {
                self.books = try await self.api.createBook(token: token, title: title, authors: authors)
            }
            self.noticeMessage = "Book added to your library."
        }
    }

    func recordProgress(bookID: String, value: String, note: String?) async {
        guard let token = keychain.read(account: "session") else { errorMessage = "Sign in to log progress."; return }
        await perform("Progress could not be saved.") {
            if self.configuration.isPreview {
                self.progress.append(ReadingProgress(id: UUID().uuidString, bookID: bookID, progress: value, note: note, percent: 42, pagesRead: 128, createdAt: ISO8601DateFormatter().string(from: Date())))
            } else {
                self.books = try await self.api.recordProgress(token: token, bookID: bookID, progress: value, note: note)
            }
            self.noticeMessage = "Progress saved."
        }
    }

    func saveGoal(books: Int, pages: Int, weeklyMinutes: Int) async {
        guard let token = keychain.read(account: "session") else { errorMessage = "Sign in to save a goal."; return }
        let next = ReadingGoal(targetBooks: books, targetPages: pages, weeklyMinutes: weeklyMinutes)
        await perform("Goal could not be saved.") {
            self.goal = self.configuration.isPreview ? next : try await self.api.saveGoal(token: token, goal: next)
            self.noticeMessage = "Goal saved."
        }
    }

    func askCoach(question: String, view: String) async {
        guard let token = keychain.read(account: "session") else { errorMessage = "Sign in to use Reading Coach."; return }
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        coachMessages.append(ReadingCoachMessage(role: "user", content: trimmed))
        await perform("Reading Coach is temporarily unavailable.") {
            let response: ReadingCoachResponse
            if self.configuration.isPreview {
                response = ReadingCoachResponse(answer: "Your preview library has \(self.books.count) books. Try Library to add a title or Goals to set a weekly rhythm.", mode: "guide")
            } else {
                response = try await self.api.askCoach(token: token, question: trimmed, history: self.coachMessages.suffix(6).map { $0 }, view: view)
            }
            self.coachMessages.append(ReadingCoachMessage(role: "assistant", content: response.answer))
        }
    }

    func deleteAccount() async {
        guard let token = keychain.read(account: "session") else { return }
        await perform("Your account could not be deleted. Nothing was changed.") {
            if !self.configuration.isPreview { try await self.api.deleteAccount(token: token) }
            await self.signOut()
            self.noticeMessage = "Your Reading Log account was deleted."
        }
    }

    private func loadWorkspace(token: String) async {
        do {
            let payload = try await api.loadSession(token: token)
            guard let user = payload.user else { throw NativeAPIError.unauthorized }
            apply(payload, user: user)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func apply(_ payload: ReadingSessionPayload, user: NativeUser) {
        authState = .signedIn(user)
        books = payload.books
        progress = payload.progress
        notes = payload.notes
        sessions = payload.sessions
        goal = payload.goal
    }

    private func perform(_ fallback: String, operation: @escaping () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        errorMessage = ""
        defer { isBusy = false }
        do { try await operation() } catch { errorMessage = error.localizedDescription.isEmpty ? fallback : error.localizedDescription }
    }

    private func loadPreviewFixtures() {
        let first = ReadingBook(id: "book-1", title: "The Creative Act", authors: "Rick Rubin", cover: nil, pages: 432, status: .reading, rating: 0, tags: ["practice"], description: "A field guide to creativity.")
        let second = ReadingBook(id: "book-2", title: "The Singularity Is Nearer", authors: "Ray Kurzweil", cover: nil, pages: 352, status: .finished, rating: 5, tags: ["future"], description: nil)
        books = [first, second]
        progress = [ReadingProgress(id: "progress-1", bookID: first.id, progress: "Page 128", note: "AI timelines feel closer than expected.", percent: 42, pagesRead: 128, createdAt: "2026-08-04T08:42:00Z")]
        notes = [ReadingNote(id: "note-1", bookID: first.id, body: "Make space for the first imperfect draft.", noteType: "Thought", locator: "Chapter 4", createdAt: "2026-08-03T19:15:00Z")]
        sessions = [ReadingSession(id: "session-1", bookID: first.id, minutes: 28, pagesRead: 16, reflection: "A focused morning.", createdAt: "2026-08-04T08:42:00Z")]
        goal = ReadingGoal(targetBooks: 24, targetPages: 6000, weeklyMinutes: 180)
        authState = .signedIn(NativeUser(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!, email: "preview@readinglog.app", name: "Preview Reader"))
    }

    private var previewScreen: String? {
        guard let index = ProcessInfo.processInfo.arguments.firstIndex(of: "-preview-screen"), ProcessInfo.processInfo.arguments.indices.contains(index + 1) else { return nil }
        return ProcessInfo.processInfo.arguments[index + 1]
    }
}
