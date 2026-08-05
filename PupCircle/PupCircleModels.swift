import Foundation

enum PupCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case all
    case adopt
    case playdate
    case sitting

    var id: String { rawValue }
    var title: String { rawValue == "all" ? "All" : rawValue.capitalized }
}

struct PupListing: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let ownerID: String
    var dogName: String
    var breed: String
    var category: PupCategory
    var location: String
    var feeLabel: String
    var schedule: String
    var description: String
    var traits: [String]
    var imageURL: String?
    var status: String

    enum CodingKeys: String, CodingKey {
        case id
        case ownerID = "owner_id"
        case dogName = "dog_name"
        case breed, category
        case location = "public_location"
        case feeLabel = "fee_label"
        case schedule, description
        case traits = "temperament"
        case imageURL = "image_url"
        case status
    }
}

struct PupListingDraft: Sendable {
    var dogName = ""
    var breed = ""
    var category: PupCategory = .playdate
    var location = ""
    var feeLabel = "Community connection"
    var schedule = "Flexible"
    var description = ""
}

struct PupMessage: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let threadID: String
    let senderID: String
    var body: String
    var createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case threadID = "thread_id"
        case senderID = "sender_id"
        case body
        case createdAt = "created_at"
    }
}

struct PupBooking: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let listingID: String
    let requesterID: String
    let ownerID: String
    var requestType: PupCategory
    var note: String?
    var status: String

    enum CodingKeys: String, CodingKey {
        case id
        case listingID = "listing_id"
        case requesterID = "requester_id"
        case ownerID = "owner_id"
        case requestType = "request_type"
        case note, status
    }
}

struct PupNotification: Codable, Hashable, Identifiable, Sendable {
    let id: String
    var title: String
    var body: String
    var readAt: String?

    enum CodingKeys: String, CodingKey {
        case id, title, body
        case readAt = "read_at"
    }
}

struct PupMatchResponse: Codable, Sendable {
    let summary: String
    let matches: [PupMatch]
    let mode: String?
}

struct PupMatch: Codable, Hashable, Identifiable, Sendable {
    let listingID: String
    let score: Int
    let reasons: [String]
    let concerns: [String]
    let suggestedQuestions: [String]

    var id: String { listingID }

    enum CodingKeys: String, CodingKey {
        case listingID = "listing_id"
        case score, reasons, concerns
        case suggestedQuestions = "suggested_questions"
    }
}

struct PupCircleConfiguration: Sendable {
    let supabaseURL: URL
    let publishableKey: String
    let backendURL: URL
    let callbackScheme: String
    let isPreview: Bool

    static func fromBundle(_ bundle: Bundle = .main) -> PupCircleConfiguration {
        let supabaseURL = (bundle.object(forInfoDictionaryKey: "PUP_CIRCLE_SUPABASE_URL") as? String).flatMap(URL.init(string:)) ?? URL(string: "https://wszawfcqrfkflvbnxyht.supabase.co")!
        let backendURL = (bundle.object(forInfoDictionaryKey: "PUP_CIRCLE_BACKEND_URL") as? String).flatMap(URL.init(string:)) ?? URL(string: "https://puploop-dog-market.amanda414benitez.chatgpt.site")!
        return PupCircleConfiguration(
            supabaseURL: supabaseURL,
            publishableKey: (bundle.object(forInfoDictionaryKey: "PUP_CIRCLE_SUPABASE_PUBLISHABLE_KEY") as? String) ?? "preview-publishable-key",
            backendURL: backendURL,
            callbackScheme: "pupcircle",
            isPreview: (bundle.object(forInfoDictionaryKey: "CI_PREVIEW_MODE") as? String) == "YES"
        )
    }

    static let preview = PupCircleConfiguration(
        supabaseURL: URL(string: "https://wszawfcqrfkflvbnxyht.supabase.co")!,
        publishableKey: "preview-publishable-key",
        backendURL: URL(string: "https://puploop-dog-market.amanda414benitez.chatgpt.site")!,
        callbackScheme: "pupcircle",
        isPreview: true
    )
}
