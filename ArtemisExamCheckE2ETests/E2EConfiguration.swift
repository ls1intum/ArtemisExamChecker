//
//  E2EConfiguration.swift
//  ArtemisExamCheckE2ETests
//

import Foundation

/// The server and the test data that `e2e/setup-test-data.py` creates.
///
/// Every value can be overridden by an environment variable of the test runner. `xcodebuild` passes a variable
/// `TEST_RUNNER_<NAME>` of its own environment as `<NAME>` to the tests, for example `TEST_RUNNER_E2E_SERVER_URL`.
enum E2EConfiguration {
    static let serverURL = value("E2E_SERVER_URL", default: "http://localhost:8080")

    static let adminUsername = value("E2E_ADMIN_USERNAME", default: "artemis_admin")
    static let adminPassword = value("E2E_ADMIN_PASSWORD", default: "artemis_admin")

    /// The instructor of the test course, who logs in to the app.
    static let instructorUsername = value("E2E_INSTRUCTOR_USERNAME", default: "e2e_instructor")
    static let instructorPassword = value("E2E_INSTRUCTOR_PASSWORD", default: "e2e_instructor_password")

    static let courseTitle = value("E2E_COURSE_TITLE", default: "E2E Course")
    static let examTitle = value("E2E_EXAM_TITLE", default: "E2E Exam")

    /// The student that is checked in with all details correct.
    static let correctStudent = Student(login: "e2e_student1", displayName: "Student One")
    /// The student that is checked in with an incorrect name.
    static let incorrectStudent = Student(login: "e2e_student2", displayName: "Student Two")
    /// The number of students registered for the exam.
    static let numberOfStudents = 3

    struct Student {
        let login: String
        let displayName: String
    }

    private static func value(_ name: String, default defaultValue: String) -> String {
        guard let value = ProcessInfo.processInfo.environment[name], !value.isEmpty else {
            return defaultValue
        }
        return value
    }
}
