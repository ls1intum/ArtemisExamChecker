//
//  ExamCheckE2ETests.swift
//  ArtemisExamCheckE2ETests
//

import XCTest

/// End-to-end tests against a real Artemis server with the data of `e2e/setup-test-data.py`.
///
/// After a check-in, the tests start the app again and open the exam, which loads it from the server, so the counters
/// show what the server stored.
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

    func test4CheckInStudentWithCorrectDetails() {
        openExam()
        let student = E2EConfiguration.correctStudent
        selectStudent(student)

        app.buttons["Verify Artemis Session"].waitAndTap()
        app.buttons["Proceed to Signature"].waitAndTap()
        signAndSave(for: student)
        assertCounters(correct: 1, incorrect: 0, signatures: 1)

        reopenExam()
        assertCounters(correct: 1, incorrect: 0, signatures: 1)
    }

    func test5CheckInStudentWithIncorrectDetails() {
        openExam()
        let student = E2EConfiguration.incorrectStudent
        selectStudent(student)

        app.buttons["Verify Artemis Session"].waitAndTap()
        app.buttons["Incorrect Details"].waitAndTap()
        app.switches["Name correct:"].setSwitch(false)
        app.buttons["Proceed to Signature"].waitAndTap()
        signAndSave(for: student)
        assertCounters(correct: 1, incorrect: 1, signatures: 2)

        reopenExam()
        assertCounters(correct: 1, incorrect: 1, signatures: 2)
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

    /// Checks the counters of the exam overview, which is shown when no student is selected.
    private func assertCounters(correct: Int, incorrect: Int, signatures: Int,
                                file: StaticString = #filePath, line: UInt = #line) {
        counter("signaturesCollected").assertExists(timeout: 10, file: file, line: line)
        XCTAssertEqual(counter("correctCheckIns").label, "\(correct)", "correct check-ins", file: file, line: line)
        XCTAssertEqual(counter("checkInsWithIncorrectDetails").label, "\(incorrect)", "check-ins with incorrect details",
                       file: file, line: line)
        XCTAssertEqual(counter("signaturesCollected").label, "\(signatures)", "signatures", file: file, line: line)
    }

    /// Starts the app again and opens the exam, so that it shows what the server stored and not what the app kept.
    private func reopenExam() {
        app.terminate()
        app.launch()
        openExam()
    }
}
