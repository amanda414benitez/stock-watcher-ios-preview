import XCTest
@testable import ReadingLog

final class ReadingLogTests: XCTestCase {
    func testReadingBookStatusIsCodable() throws {
        let book = ReadingBook(id: "1", title: "The Creative Act", authors: "Rick Rubin", cover: nil, pages: 432, status: .reading, rating: 0, tags: ["practice"], description: nil)
        let data = try JSONEncoder().encode(book)
        let decoded = try JSONDecoder().decode(ReadingBook.self, from: data)
        XCTAssertEqual(decoded, book)
    }

    func testPreviewConfigurationUsesReadingLogCallbackScheme() {
        XCTAssertEqual(ReadingLogConfiguration.preview.callbackScheme, "readinglog")
    }

    func testCoachMessagePreservesConversationRoles() {
        let message = ReadingCoachMessage(role: "user", content: "How do I add a book?")
        XCTAssertEqual(message.role, "user")
        XCTAssertEqual(message.content, "How do I add a book?")
    }
}
