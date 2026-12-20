//
//  ExamCheckE2ETests.swift
//  ArtemisExamCheckE2ETests
//

import XCTest

/// End-to-end tests against a real Artemis server with the data of `e2e/setup-test-data.py`.
///
/// `scripts/e2e-test.sh` runs them on a new simulator, so the first test starts logged out. XCTest runs the tests in
/// the order of their names, and the later ones log in again only if the app shows the login screen. Each check-in
/// changes the server, so the tests need a server with fresh data on every run.
@MainActor
final class ExamCheckE2ETests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        // The app is used in landscape. In portrait, the student list covers the details of the selected student.
        XCUIDevice.shared.orientation = .landscapeLeft
        app = XCUIApplication()
        app.launch()
    }

    // MARK: - Tests

    func test1LoginWithCustomInstance() {
        XCTAssertTrue(loginScreenIsShown(), "The test needs a new simulator, on which the app starts logged out.")
        login()
        examListTitle.assertExists()
    }

    func test2ExamListShowsTestExam() {
        loginIfNeeded()
        app.staticTexts[E2EConfiguration.examTitle].assertExists(timeout: serverTimeout, "The test exam is not in the exam list.")
        app.staticTexts["\(E2EConfiguration.courseTitle): "].assertExists(timeout: 5, "The course of the test exam is not shown.")
    }

    func test3OpenExamShowsStudentsWithSeats() {
        openExam()
        // In the list, the progress shows how many students of the selected rooms signed.
        app.staticTexts["Progress: 0 / \(E2EConfiguration.numberOfStudents)"].assertExists()
        for student in [E2EConfiguration.correctStudent, E2EConfiguration.incorrectStudent] {
            app.staticTexts[student.displayName].firstMatch.assertExists(timeout: 5)
        }
        // Every student has a seat from the seat distribution.
        let seats = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Room: ' AND NOT (label ENDSWITH 'Seat: ')"))
        XCTAssertEqual(seats.count, E2EConfiguration.numberOfStudents, "Not every student has a room and a seat.")
    }

    func test4CheckInStudentWithCorrectDetails() async throws {
        openExam()
        let student = E2EConfiguration.correctStudent
        selectStudent(student)

        app.buttons["Verify Artemis Session"].waitAndTap()
        app.buttons["Proceed to Signature"].waitAndTap()
        signAndSave(for: student)

        counter("correctCheckIns").assertExists()
        XCTAssertEqual(counter("correctCheckIns").label, "1")
        XCTAssertEqual(counter("signaturesCollected").label, "1")

        let examUser = try await ArtemisServer.examUser(login: student.login)
        XCTAssertTrue(examUser.didCheckImage ?? false)
        XCTAssertTrue(examUser.didCheckName ?? false)
        XCTAssertTrue(examUser.didCheckLogin ?? false)
        XCTAssertTrue(examUser.didCheckRegistrationNumber ?? false)
        XCTAssertNotNil(examUser.signingImagePath, "The server did not store the signature.")
    }

    func test5CheckInStudentWithIncorrectDetails() async throws {
        openExam()
        let student = E2EConfiguration.incorrectStudent
        selectStudent(student)

        app.buttons["Verify Artemis Session"].waitAndTap()
        app.buttons["Incorrect Details"].waitAndTap()
        app.switches["Name correct:"].setSwitch(false)
        app.buttons["Proceed to Signature"].waitAndTap()
        signAndSave(for: student)

        counter("checkInsWithIncorrectDetails").assertExists()
        XCTAssertEqual(counter("checkInsWithIncorrectDetails").label, "1")
        XCTAssertEqual(counter("signaturesCollected").label, "2")

        let examUser = try await ArtemisServer.examUser(login: student.login)
        XCTAssertFalse(examUser.didCheckName ?? true)
        XCTAssertTrue(examUser.didCheckImage ?? false)
        XCTAssertTrue(examUser.didCheckLogin ?? false)
        XCTAssertTrue(examUser.didCheckRegistrationNumber ?? false)
        XCTAssertNotNil(examUser.signingImagePath, "The server did not store the signature.")
    }

    // MARK: - Steps

    private var examListTitle: XCUIElement {
        app.navigationBars["Exams"]
    }

    private var selectUniversityButton: XCUIElement {
        app.buttons["Select university"]
    }

    private func loginScreenIsShown() -> Bool {
        selectUniversityButton.waitForExistence(timeout: 15)
    }

    /// Logs in if the app starts with the login screen. Without "Remember me", it does so after every launch.
    private func loginIfNeeded() {
        let loginOrExamList = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier == 'Exams' OR label == 'Select university'")).firstMatch
        loginOrExamList.assertExists(timeout: 15, "Neither the login screen nor the exam list is shown.")
        if selectUniversityButton.exists {
            login()
        }
        examListTitle.assertExists()
    }

    /// Selects the test server as custom instance and logs in as the instructor of the test course.
    private func login() {
        selectUniversityButton.waitAndTap()

        let urlField = app.textFields["Your custom Artemis instance URL"]
        urlField.waitAndTap(timeout: 10, scrollingIn: app.collectionViews.firstMatch)
        urlField.typeText(E2EConfiguration.serverURL)
        app.buttons["Select"].waitAndTap()
        // The sheet closes once the server answered with its profile info.
        XCTAssertTrue(urlField.waitForNonExistence(timeout: serverTimeout), "The server was not accepted as custom instance.")

        let username = app.textFields["Your Username"]
        username.waitAndTap()
        username.typeText(E2EConfiguration.instructorUsername)
        app.buttons["Continue"].waitAndTap()

        let password = app.secureTextFields["Your Password"]
        password.waitAndTap()
        password.typeText(E2EConfiguration.instructorPassword)
        app.buttons["Sign in"].waitAndTap()
    }

    private func openExam() {
        loginIfNeeded()
        app.staticTexts[E2EConfiguration.examTitle].waitAndTap()
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Progress: '")).firstMatch.assertExists()
    }

    private func selectStudent(_ student: E2EConfiguration.Student) {
        app.staticTexts[student.displayName].firstMatch.waitAndTap()
        app.buttons["Verify Artemis Session"].assertExists(timeout: 10)
    }

    private func signAndSave(for student: E2EConfiguration.Student) {
        let sheet = app.navigationBars["Signature: \(student.displayName)"]
        sheet.assertExists(timeout: 10)
        app.descendants(matching: .any)["signatureCanvas"].assertExists(timeout: 5).drawSignature()
        sheet.buttons["Save"].waitAndTap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10), "The signature sheet did not close.")
    }

    /// The number of a counter of the exam overview, which is shown when no student is selected.
    private func counter(_ key: String) -> XCUIElement {
        app.staticTexts["counter-\(key)"]
    }
}

// MARK: - Server

/// Reads what the app saved directly from the server, as the instructor that the app logs in with.
private enum ArtemisServer {
    struct ExamUser: Decodable {
        let login: String?
        let didCheckImage: Bool?
        let didCheckName: Bool?
        let didCheckLogin: Bool?
        let didCheckRegistrationNumber: Bool?
        let signingImagePath: String?
    }

    private struct Exam: Decodable {
        let id: Int
        let title: String
        let course: Course
    }

    private struct Course: Decodable {
        let id: Int
    }

    private struct ExamInformation: Decodable {
        let examUsersWithExamRoomAndSeat: [ExamUser]
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    static func examUser(login: String) async throws -> ExamUser {
        let token = try await authenticate()
        let exams: [Exam] = try await get("api/exam/exams/active", token: token)
        guard let exam = exams.first(where: { $0.title == E2EConfiguration.examTitle }) else {
            throw Failure(description: "The server lists no active exam \(E2EConfiguration.examTitle).")
        }
        let information: ExamInformation = try await get(
            "api/exam/courses/\(exam.course.id)/exams/\(exam.id)/attendance-checker-information", token: token)
        guard let examUser = information.examUsersWithExamRoomAndSeat.first(where: { $0.login == login }) else {
            throw Failure(description: "\(login) is not registered for the exam.")
        }
        return examUser
    }

    private static func url(_ path: String) throws -> URL {
        guard let url = URL(string: path, relativeTo: URL(string: E2EConfiguration.serverURL + "/")) else {
            throw Failure(description: "Invalid URL for \(path)")
        }
        return url
    }

    /// Logs in and returns the JWT, which Artemis sends only as cookie.
    private static func authenticate() async throws -> String {
        var request = URLRequest(url: try url("api/core/public/authenticate"))
        request.httpMethod = "POST"
        request.httpShouldHandleCookies = false
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode([
            "username": E2EConfiguration.instructorUsername,
            "password": E2EConfiguration.instructorPassword
        ])
        let (_, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode),
              let cookies = response.value(forHTTPHeaderField: "Set-Cookie"),
              let token = cookies.firstMatch(of: /jwt=([^;,\s]+)/)?.1 else {
            throw Failure(description: "The instructor could not log in to the server.")
        }
        return String(token)
    }

    private static func get<Response: Decodable>(_ path: String, token: String) async throws -> Response {
        var request = URLRequest(url: try url(path))
        request.httpShouldHandleCookies = false
        request.setValue("jwt=\(token)", forHTTPHeaderField: "Cookie")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
            throw Failure(description: "GET \(path) failed: \(String(bytes: data, encoding: .utf8) ?? "")")
        }
        return try JSONDecoder().decode(Response.self, from: data)
    }
}
