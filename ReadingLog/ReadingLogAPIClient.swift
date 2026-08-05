import Foundation

protocol ReadingLogAPIClient: Sendable {
    func loadSession(token: String?) async throws -> ReadingSessionPayload
    func signIn(email: String, password: String) async throws -> NativeSessionResponse
    func signUp(name: String, email: String, password: String) async throws -> NativeSessionResponse
    func sendPasswordReset(email: String) async throws
    func beginOAuth(provider: NativeOAuthProvider, state: String, challenge: String, redirectURI: URL) throws -> URL
    func exchangeOAuth(code: String, state: String, verifier: String, redirectURI: URL) async throws -> NativeSessionResponse
    func createBook(token: String, title: String, authors: String) async throws -> [ReadingBook]
    func recordProgress(token: String, bookID: String, progress: String, note: String?) async throws -> [ReadingBook]
    func saveGoal(token: String, goal: ReadingGoal) async throws -> ReadingGoal
    func askCoach(token: String, question: String, history: [ReadingCoachMessage], view: String) async throws -> ReadingCoachResponse
    func deleteAccount(token: String) async throws
}

struct NativeSessionResponse: Codable, Sendable {
    let token: String
    let expiresAt: String?
    let user: NativeUser
}

struct ReadingCoachMessage: Codable, Hashable, Sendable {
    let role: String
    let content: String
}

final class LiveReadingLogAPIClient: ReadingLogAPIClient, @unchecked Sendable {
    private let baseURL: URL

    init(baseURL: URL) { self.baseURL = baseURL }

    func loadSession(token: String?) async throws -> ReadingSessionPayload {
        try await request(path: "/api/session", method: "GET", token: token)
    }

    func signIn(email: String, password: String) async throws -> NativeSessionResponse {
        try await request(path: "/api/auth/mobile/login", method: "POST", body: ["email": email, "password": password])
    }

    func signUp(name: String, email: String, password: String) async throws -> NativeSessionResponse {
        try await request(path: "/api/auth/mobile/signup", method: "POST", body: ["name": name, "email": email, "password": password])
    }

    func sendPasswordReset(email: String) async throws {
        let _: EmptyResponse = try await request(path: "/api/auth/mobile/forgot-password", method: "POST", body: ["email": email])
    }

    func beginOAuth(provider: NativeOAuthProvider, state: String, challenge: String, redirectURI: URL) throws -> URL {
        var components = URLComponents(url: baseURL.appendingPathComponent("api/auth/oauth/\(provider.rawValue)"), resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "client", value: "ios"),
            URLQueryItem(name: "state", value: state),
            URLQueryItem(name: "code_challenge", value: challenge),
            URLQueryItem(name: "code_challenge_method", value: "S256"),
            URLQueryItem(name: "redirect_uri", value: redirectURI.absoluteString),
        ]
        guard let url = components?.url else { throw NativeAPIError.configuration("The sign-in provider URL is not configured.") }
        return url
    }

    func exchangeOAuth(code: String, state: String, verifier: String, redirectURI: URL) async throws -> NativeSessionResponse {
        try await request(path: "/api/auth/mobile/exchange", method: "POST", body: [
            "code": code,
            "state": state,
            "code_verifier": verifier,
            "redirect_uri": redirectURI.absoluteString,
        ])
    }

    func createBook(token: String, title: String, authors: String) async throws -> [ReadingBook] {
        try await request(path: "/api/books", method: "POST", token: token, body: ["title": title, "authors": authors])
    }

    func recordProgress(token: String, bookID: String, progress: String, note: String?) async throws -> [ReadingBook] {
        var body: [String: String] = ["book_id": bookID, "progress": progress]
        if let note, !note.isEmpty { body["note"] = note }
        return try await request(path: "/api/progress", method: "POST", token: token, body: body)
    }

    func saveGoal(token: String, goal: ReadingGoal) async throws -> ReadingGoal {
        try await request(path: "/api/goals", method: "PUT", token: token, body: [
            "target_books": String(goal.targetBooks),
            "target_pages": String(goal.targetPages),
            "weekly_minutes": String(goal.weeklyMinutes),
        ])
    }

    func askCoach(token: String, question: String, history: [ReadingCoachMessage], view: String) async throws -> ReadingCoachResponse {
        let payload = CoachPayload(message: question, history: history, view: view)
        return try await request(path: "/api/assistant", method: "POST", token: token, encodableBody: payload)
    }

    func deleteAccount(token: String) async throws {
        let _: EmptyResponse = try await request(path: "/api/account", method: "DELETE", token: token)
    }

    private func request<Response: Decodable>(path: String, method: String, token: String? = nil, body: [String: String]? = nil) async throws -> Response {
        try await request(path: path, method: method, token: token, encodableBody: body)
    }

    private func request<Response: Decodable, Body: Encodable>(path: String, method: String, token: String? = nil, encodableBody: Body? = nil) async throws -> Response {
        var request = URLRequest(url: baseURL.appendingPathComponent(path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))))
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if encodableBody != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        if let encodableBody { request.httpBody = try JSONEncoder().encode(encodableBody) }

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw NativeAPIError.invalidResponse }
        if http.statusCode == 401 { throw NativeAPIError.unauthorized }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode(APIErrorEnvelope.self, from: data).error) ?? "The Reading Log service could not complete that request."
            throw NativeAPIError.server(message)
        }
        if data.isEmpty {
            guard Response.self == EmptyResponse.self else { throw NativeAPIError.decoding }
            return EmptyResponse() as! Response
        }
        guard let result = try? JSONDecoder().decode(Response.self, from: data) else { throw NativeAPIError.decoding }
        return result
    }
}

private struct CoachPayload: Encodable {
    let message: String
    let history: [ReadingCoachMessage]
    let view: String
}

private struct APIErrorEnvelope: Decodable { let error: String }
private struct EmptyResponse: Codable { }
