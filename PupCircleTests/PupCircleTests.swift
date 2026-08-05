import XCTest
@testable import PupCircle

final class PupCircleTests: XCTestCase {
    func testListingRoundTripsThroughJSON() throws {
        let listing = PupListing(id: "sunny", ownerID: "owner", dogName: "Sunny", breed: "Golden Retriever", category: .adopt, location: "Austin, TX", feeLabel: "$250 adoption fee", schedule: "Weekends", description: "Gentle and ready for a home.", traits: ["Vaccinated"], imageURL: nil, status: "active")
        let data = try JSONEncoder().encode(listing)
        let decoded = try JSONDecoder().decode(PupListing.self, from: data)
        XCTAssertEqual(decoded, listing)
    }

    func testAllNativeProvidersAreAvailable() {
        XCTAssertEqual(Set(NativeOAuthProvider.allCases), Set([.google, .apple, .facebook]))
    }

    func testPreviewConfigurationUsesPupCircleCallbackScheme() {
        XCTAssertEqual(PupCircleConfiguration.preview.callbackScheme, "pupcircle")
    }
}
