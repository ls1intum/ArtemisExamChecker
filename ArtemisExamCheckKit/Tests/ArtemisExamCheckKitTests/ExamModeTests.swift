import XCTest
@testable import ArtemisExamCheckKit

final class ExamModeTests: XCTestCase {
    private struct Payload: Codable {
        var examMode: ExamMode?
    }

    private func decode(_ json: String) throws -> Payload {
        try JSONDecoder().decode(Payload.self, from: Data(json.utf8))
    }

    func testCurrentNamesOfTheServerAreDecoded() throws {
        XCTAssertEqual(try decode(#"{"examMode": "REAL"}"#).examMode, .real)
        XCTAssertEqual(try decode(#"{"examMode": "PRACTICE"}"#).examMode, .practice)
        XCTAssertEqual(try decode(#"{"examMode": "PRACTICE_WITH_SUPERVISED_SESSION"}"#).examMode, .practiceSupervisedSession)
    }

    func testNamesOfOlderServersAreDecoded() throws {
        XCTAssertEqual(try decode(#"{"examMode": "TEST"}"#).examMode, .practice)
        XCTAssertEqual(try decode(#"{"examMode": "TEST_WITH_SUPERVISED_SESSION"}"#).examMode, .practiceSupervisedSession)
    }

    func testAnUnknownModeDoesNotFailTheDecoding() throws {
        // One exam with a mode this app does not know must not keep the whole exam list from loading.
        let payloads = try JSONDecoder().decode([Payload].self, from: Data(#"[{"examMode": "REAL"}, {"examMode": "SOMETHING_NEW"}, {"examMode": "PRACTICE"}]"#.utf8))
        XCTAssertEqual(payloads.map(\.examMode), [.real, .unknown, .practice])
    }

    func testAMissingModeIsNil() throws {
        XCTAssertNil(try decode("{}").examMode)
    }
}
