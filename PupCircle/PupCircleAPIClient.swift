import Foundation

protocol PupCircleAPIClient: Sendable {
    func listings(token: String, query: String, category: PupCategory) async throws -> [PupListing]
    func setFavorite(token: String, userID: String, listingID: String, isFavorite: Bool) async throws
    func createListing(token: String, draft: PupListingDraft, ownerID: String) async throws
    func messages(token: String) async throws -> [PupMessage]
    func sendMessage(token: String, threadID: String, senderID: String, body: String) async throws
    func bookings(token: String) async throws -> [PupBooking]
    func requestBooking(token: String, listing: PupListing, requesterID: String, note: String) async throws
    func notifications(token: String, userID: String) async throws -> [PupNotification]
    func matchAdvisor(token: String, preferences: [String: String], candidates: [PupListing]) async throws -> PupMatchResponse
    func deleteAccount(token: String) async throws
}

final class LivePupCircleAPIClient: PupCircleAPIClient, @unchecked Sendable {
    private let supabaseURL: URL
    private let publishableKey: String
    private let backendURL: URL

    init(configuration: PupCircleConfiguration) {
        self.supabaseURL = configuration.supabaseURL
        self.publishableKey = configuration.publishableKey
        self.backendURL = configuration.backendURL
    }

    func listings(token: String, query: String, category: PupCategory) async throws -> [PupListing] {
        var items = [URLQueryItem(name: "select", value: "*")]
        items.append(URLQueryItem(name: "status", value: "eq.active"))
        items.append(URLQueryItem(name: "order", value: "created_at.desc"))
        if category != .all { items.append(URLQueryItem(name: "category", value: "eq.\(category.rawValue)")) }
        if !query.isEmpty {
            let escaped = query.replacingOccurrences(of: ",", with: "")
            items.append(URLQueryItem(name: "or", value: "(dog_name.ilike.*\(escaped)*,breed.ilike.*\(escaped)*,public_location.ilike.*\(escaped)*)"))
        }
        return try await supabaseRequest(path: "/rest/v1/listings", method: "GET", token: token, query: items)
    }

    func setFavorite(token: String, userID: String, listingID: String, isFavorite: Bool) async throws {
        if isFavorite {
            try await supabaseRequestVoid(path: "/rest/v1/favorites", method: "POST", token: token, body: ["user_id": userID, "listing_id": listingID])
        } else {
            var components = URLComponents(url: supabaseURL.appendingPathComponent("rest/v1/favorites"), resolvingAgainstBaseURL: false)
            components?.queryItems = [
                URLQueryItem(name: "user_id", value: "eq.\(userID)"),
                URLQueryItem(name: "listing_id", value: "eq.\(listingID)"),
            ]
            guard let url = components?.url else { throw NativeAPIError.invalidResponse }
            var request = URLRequest(url: url)
            request.httpMethod = "DELETE"
            request.setValue(publishableKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            let (data, response) = try await URLSession.shared.data(for: request)
            try validate(response, data: data)
        }
    }

    func createListing(token: String, draft: PupListingDraft, ownerID: String) async throws {
        let body = [
            "owner_id": ownerID,
            "owner_name": "PupCircle member",
            "dog_name": draft.dogName,
            "breed": draft.breed,
            "category": draft.category.rawValue,
            "public_location": draft.location,
            "private_location": draft.location,
            "fee_label": draft.feeLabel,
            "schedule": draft.schedule,
            "description": draft.description,
            "temperament": [String](),
        ] as [String: Any]
        try await supabaseRequestVoid(path: "/rest/v1/listings", method: "POST", token: token, body: body)
    }

    func messages(token: String) async throws -> [PupMessage] {
        try await supabaseRequest(path: "/rest/v1/messages", method: "GET", token: token, query: [
            URLQueryItem(name: "select", value: "*"),
            URLQueryItem(name: "order", value: "created_at.asc"),
        ])
    }

    func sendMessage(token: String, threadID: String, senderID: String, body: String) async throws {
        try await supabaseRequestVoid(path: "/rest/v1/messages", method: "POST", token: token, body: [
            "thread_id": threadID,
            "sender_id": senderID,
            "body": body,
        ])
    }

    func bookings(token: String) async throws -> [PupBooking] {
        try await supabaseRequest(path: "/rest/v1/booking_requests", method: "GET", token: token, query: [
            URLQueryItem(name: "select", value: "*"),
            URLQueryItem(name: "order", value: "created_at.desc"),
        ])
    }

    func requestBooking(token: String, listing: PupListing, requesterID: String, note: String) async throws {
        try await supabaseRequestVoid(path: "/rest/v1/booking_requests", method: "POST", token: token, body: [
            "listing_id": listing.id,
            "requester_id": requesterID,
            "owner_id": listing.ownerID,
            "request_type": listing.category.rawValue,
            "note": note,
            "status": "requested",
        ])
    }

    func notifications(token: String, userID: String) async throws -> [PupNotification] {
        try await supabaseRequest(path: "/rest/v1/notifications", method: "GET", token: token, query: [
            URLQueryItem(name: "select", value: "*"),
            URLQueryItem(name: "user_id", value: "eq.\(userID)"),
            URLQueryItem(name: "order", value: "created_at.desc"),
        ])
    }

    func matchAdvisor(token: String, preferences: [String: String], candidates: [PupListing]) async throws -> PupMatchResponse {
        let requestBody = MatchPayload(preferences: preferences, candidates: candidates)
        return try await backendRequest(path: "/api/ai/match", token: token, body: requestBody)
    }

    func deleteAccount(token: String) async throws {
        try await supabaseRequestVoid(path: "/rest/v1/rpc/delete_my_account", method: "POST", token: token, body: [:])
    }

    private func supabaseRequest<Response: Decodable>(path: String, method: String, token: String, query: [URLQueryItem] = []) async throws -> Response {
        var components = URLComponents(url: supabaseURL.appendingPathComponent(path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))), resolvingAgainstBaseURL: false)
        components?.queryItems = query
        guard let url = components?.url else { throw NativeAPIError.invalidResponse }
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue(publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response, data: data)
        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else { throw NativeAPIError.decoding }
        return decoded
    }

    private func supabaseRequestVoid(path: String, method: String, token: String, body: [String: Any]) async throws {
        var request = URLRequest(url: supabaseURL.appendingPathComponent(path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))))
        request.httpMethod = method
        request.setValue(publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response, data: data)
    }

    private func backendRequest<Response: Decodable, Body: Encodable>(path: String, token: String, body: Body) async throws -> Response {
        var request = URLRequest(url: backendURL.appendingPathComponent(path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))))
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await URLSession.shared.data(for: request)
        try validate(response, data: data)
        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else { throw NativeAPIError.decoding }
        return decoded
    }

    private func validate(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else { throw NativeAPIError.invalidResponse }
        if http.statusCode == 401 { throw NativeAPIError.unauthorized }
        guard (200..<300).contains(http.statusCode) else {
            let message = (try? JSONDecoder().decode(APIErrorEnvelope.self, from: data).error) ?? "PupCircle could not complete that request."
            throw NativeAPIError.server(message)
        }
    }
}

private struct MatchPayload: Encodable {
    let preferences: [String: String]
    let candidates: [PupListing]
}

private struct APIErrorEnvelope: Decodable { let error: String }
