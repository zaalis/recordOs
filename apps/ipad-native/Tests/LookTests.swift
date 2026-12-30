import XCTest
@testable import VisionPro

final class LookTests: XCTestCase {
    func testAutomaticFollowsTheSystem() {
        XCTAssertEqual(IconStyle.auto.resolved(systemDark: true), .dark)
        XCTAssertEqual(IconStyle.auto.resolved(systemDark: false), .color)
        XCTAssertEqual(IconStyle.clear.resolved(systemDark: true), .clear)
    }

    /// The agent only takes a plain `#rrggbb`.
    func testMessage() {
        let message = Look.message(.tint, 0x00a156)
        XCTAssertEqual(message["t"] as? String, "look.save")
        XCTAssertEqual(message["icons"] as? String, "tint")
        XCTAssertEqual(message["tint"] as? String, "#00a156")
    }
}
