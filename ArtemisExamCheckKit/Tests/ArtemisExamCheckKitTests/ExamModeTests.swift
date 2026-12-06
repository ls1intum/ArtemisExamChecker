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

    func testAnExamOfTheActiveExamListWithAPracticeModeIsDecoded() throws {
        // GET api/exam/exams/active: the whole list is one response, so one practice exam must not fail it.
        let json = """
        [
          {"id": 1, "title": "Final", "startDate": "2026-12-06T10:00:00Z", "endDate": "2026-12-06T12:00:00Z",
           "course": {"id": 7, "title": "Course"}, "examMode": "REAL"},
          {"id": 2, "title": "Practice", "startDate": "2026-12-06T10:00:00Z", "endDate": "2026-12-06T12:00:00Z",
           "course": {"id": 7, "title": "Course"}, "examMode": "PRACTICE_WITH_SUPERVISED_SESSION"}
        ]
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let exams = try decoder.decode([Exam].self, from: Data(json.utf8))
        XCTAssertEqual(exams.map(\.examMode), [.real, .practiceSupervisedSession])
    }

    func testTheAttendanceCheckerInformationOfAPracticeExamIsDecoded() throws {
        let json = """
        {"examId": 2, "examTitle": "Practice", "startDate": "2026-12-06T10:00:00Z", "endDate": "2026-12-06T12:00:00Z",
         "examMode": "PRACTICE", "courseId": 7, "courseTitle": "Course", "examUsersWithExamRoomAndSeat": []}
        """
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let information = try decoder.decode(AttendanceCheckerAppExamInformationDTO.self, from: Data(json.utf8))
        XCTAssertEqual(information.examMode, .practice)
    }
}
