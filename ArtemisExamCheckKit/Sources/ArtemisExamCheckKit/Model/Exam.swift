//
//  Exam.swift
//  Artemis Exam Check
//
//  Created by Sven Andabaka on 16.01.23.
//

import Foundation

struct Exam: Identifiable, Codable {
    var id: Int
    var title: String
    var startDate: Date
    var endDate: Date
    var course: Course
    var examMode: ExamMode?
}

/// The mode of an exam as sent by the Artemis server.
///
/// Servers before Artemis 11 send `TEST` and `TEST_WITH_SUPERVISED_SESSION`, which the server renamed to
/// `PRACTICE` and `PRACTICE_WITH_SUPERVISED_SESSION`. Both spellings are accepted. A mode this app does not know
/// decodes as `unknown` instead of failing, because one unreadable exam would otherwise keep the whole exam list
/// from loading.
enum ExamMode: Codable, Equatable {
    case real
    case practice
    case practiceSupervisedSession
    case unknown

    init(from decoder: Decoder) throws {
        let value = try decoder.singleValueContainer().decode(String.self)
        switch value {
        case "REAL":
            self = .real
        case "PRACTICE", "TEST":
            self = .practice
        case "PRACTICE_WITH_SUPERVISED_SESSION", "TEST_WITH_SUPERVISED_SESSION":
            self = .practiceSupervisedSession
        default:
            self = .unknown
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .real:
            try container.encode("REAL")
        case .practice:
            try container.encode("PRACTICE")
        case .practiceSupervisedSession:
            try container.encode("PRACTICE_WITH_SUPERVISED_SESSION")
        case .unknown:
            try container.encodeNil()
        }
    }
}

struct AttendanceCheckerAppExamInformationDTO: Codable {
    var examId: Int
    var examTitle: String
    var startDate: Date
    var endDate: Date
    var examMode: ExamMode?
    var courseId: Int
    var courseTitle: String
    var examRoomsUsedInExam: [ExamRoomForAttendanceCheckerDTO]?
    var examUsersWithExamRoomAndSeat: [ExamUser]
}

struct Course: Identifiable, Codable {
    var id: Int
    var title: String
}

extension Exam: Hashable {
    static func == (lhs: Exam, rhs: Exam) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}
