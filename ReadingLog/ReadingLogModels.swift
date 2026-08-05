import Foundation

enum ReadingBookStatus: String, Codable, CaseIterable, Identifiable, Sendable {
    case want
    case reading
    case paused
    case finished

    var id: String { rawValue }

    var title: String { rawValue.capitalized }
}

struct ReadingBook: Codable, Hashable, Identifiable, Sendable {
    let id: String
    var title: String
    var authors: String
    var cover: String?
    var pages: Int?
    var status: ReadingBookStatus
    var rating: Int
    var tags: [String]
    var description: String?

    enum CodingKeys: String, CodingKey {
        case id, title, authors, cover, pages, status, rating, tags, description
    }
}

struct ReadingProgress: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let bookID: String
    var progress: String
    var note: String?
    var percent: Int
    var pagesRead: Int
    var createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case bookID = "book_id"
        case progress, note, percent
        case pagesRead = "pages_read"
        case createdAt = "created_at"
    }
}

struct ReadingNote: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let bookID: String
    var body: String
    var noteType: String
    var locator: String?
    var createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case bookID = "book_id"
        case body
        case noteType = "note_type"
        case locator
        case createdAt = "created_at"
    }
}

struct ReadingGoal: Codable, Hashable, Sendable {
    var targetBooks: Int
    var targetPages: Int
    var weeklyMinutes: Int

    enum CodingKeys: String, CodingKey {
        case targetBooks = "target_books"
        case targetPages = "target_pages"
        case weeklyMinutes = "weekly_minutes"
    }
}

struct ReadingSession: Codable, Hashable, Identifiable, Sendable {
    let id: String
    let bookID: String
    var minutes: Int
    var pagesRead: Int
    var reflection: String?
    var createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case bookID = "book_id"
        case minutes
        case pagesRead = "pages_read"
        case reflection
        case createdAt = "created_at"
    }
}

struct ReadingSummary: Codable, Hashable, Sendable {
    var booksRead: Int
    var pagesRead: Int
    var minutesRead: Int
    var streak: Int

    enum CodingKeys: String, CodingKey {
        case booksRead = "books_read"
        case pagesRead = "pages_read"
        case minutesRead = "minutes_read"
        case streak
    }

    static let empty = ReadingSummary(booksRead: 0, pagesRead: 0, minutesRead: 0, streak: 0)
}

struct ReadingCoachResponse: Codable, Sendable {
    let answer: String
    let mode: String
}

struct ReadingSessionPayload: Codable, Sendable {
    let user: NativeUser?
    let books: [ReadingBook]
    let progress: [ReadingProgress]
    let notes: [ReadingNote]
    let sessions: [ReadingSession]
    let goal: ReadingGoal?

    enum CodingKeys: String, CodingKey {
        case user, books, progress, notes, sessions, goal
    }
}

struct ReadingLogConfiguration: Sendable {
    let backendURL: URL
    let callbackScheme: String
    let isPreview: Bool

    static func fromBundle(_ bundle: Bundle = .main) -> ReadingLogConfiguration {
        let value = (bundle.object(forInfoDictionaryKey: "READING_LOG_BACKEND_URL") as? String).flatMap(URL.init(string:))
        return ReadingLogConfiguration(
            backendURL: value ?? URL(string: "https://reading-log-backend.example")!,
            callbackScheme: "readinglog",
            isPreview: (bundle.object(forInfoDictionaryKey: "CI_PREVIEW_MODE") as? String) == "YES"
        )
    }

    static let preview = ReadingLogConfiguration(
        backendURL: URL(string: "https://reading-log-backend.example")!,
        callbackScheme: "readinglog",
        isPreview: true
    )
}
