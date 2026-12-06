import XCTest
@testable import ArtemisExamCheckKit

final class UpdateRequirementTests: XCTestCase {
    func testVersionsAreComparedByNumberNotByText() {
        XCTAssertLessThan(AppVersion("3.2.1"), AppVersion("3.2.2"))
        XCTAssertLessThan(AppVersion("3.9.0"), AppVersion("3.10.0"))
        XCTAssertLessThan(AppVersion("3.2.9"), AppVersion("4.0"))
        XCTAssertEqual(AppVersion("3.2"), AppVersion("3.2.0"))
        XCTAssertGreaterThan(AppVersion("3.2.2-beta"), AppVersion("3.2.1"))
        XCTAssertEqual(AppVersion(""), AppVersion("0.0.0"))
    }

    func testAnOlderVersionThanTheMinimumHasToUpdate() {
        let range = AppVersionRange(min: "3.2.2", recommended: "3.2.2")
        XCTAssertEqual(UpdateRequirement.of(currentVersion: "3.2.1", range: range), .requiresUpdate(current: "3.2.1", min: "3.2.2"))
    }

    func testTheMinimumItselfIsAccepted() {
        let range = AppVersionRange(min: "3.2.2", recommended: "3.2.2")
        XCTAssertEqual(UpdateRequirement.of(currentVersion: "3.2.2", range: range), .upToDate)
        XCTAssertEqual(UpdateRequirement.of(currentVersion: "3.3.0", range: range), .upToDate)
    }

    func testAVersionBetweenMinimumAndRecommendedIsOnlyRecommendedToUpdate() {
        let range = AppVersionRange(min: "3.2.0", recommended: "3.2.2")
        XCTAssertEqual(UpdateRequirement.of(currentVersion: "3.2.1", range: range), .recommendsUpdate)
    }

    func testAServerWithoutARangeAsksForNothing() {
        XCTAssertEqual(UpdateRequirement.of(currentVersion: "1.0.0", range: nil), .upToDate)
        XCTAssertEqual(UpdateRequirement.of(currentVersion: "1.0.0", range: AppVersionRange(min: nil, recommended: nil)), .upToDate)
        XCTAssertEqual(UpdateRequirement.of(currentVersion: "1.0.0", range: AppVersionRange(min: "", recommended: "")), .upToDate)
    }

    func testTheRangeIsReadFromTheInfoOfTheServer() throws {
        let json = """
        {"activeProfiles": ["core"], "compatibleVersions": {
            "android": {"min": "3.0.0", "recommended": "3.0.0"},
            "ios": {"min": "3.0.0", "recommended": "3.0.0"},
            "examAttendance": {"min": "3.2.2", "recommended": "3.3.0"}}}
        """
        let info = try JSONDecoder().decode(ServerVersionInfo.self, from: Data(json.utf8))
        XCTAssertEqual(info.compatibleVersions?.examAttendance, AppVersionRange(min: "3.2.2", recommended: "3.3.0"))
    }

    func testAnInfoOfAnOlderServerWithoutTheRangeIsDecoded() throws {
        let withoutRange = #"{"compatibleVersions": {"ios": {"min": "3.0.0", "recommended": "3.0.0"}}}"#
        XCTAssertNil(try JSONDecoder().decode(ServerVersionInfo.self, from: Data(withoutRange.utf8)).compatibleVersions?.examAttendance)

        let withoutVersions = #"{"activeProfiles": []}"#
        XCTAssertNil(try JSONDecoder().decode(ServerVersionInfo.self, from: Data(withoutVersions.utf8)).compatibleVersions)
    }
}
