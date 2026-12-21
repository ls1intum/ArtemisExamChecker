//
//  ExamSupervisionViewModel.swift
//  ArtemisExamCheckKit
//

import Foundation
import Observation
import SharedModels

/// Decides whether the Workflow tab of an exam is shown.
///
/// The tab is for supervisors. We have no role for them, so the team agreed to use the editor role, as the people
/// supervising an exam hall usually are editors. The role is the one the person has in the course of the exam, not a
/// global one. The server has the final say: it answers 403 to everyone who does not supervise the exam.
@MainActor
@Observable
final class ExamSupervisionViewModel {

    /// `nil` until the check has run.
    private(set) var access: ExamSupervisionAccess?

    var showsWorkflowTab: Bool {
        if case .allowed = access {
            true
        } else {
            false
        }
    }

    private let courseId: Int
    private let examId: Int
    private let service: ExamSupervisionService
    private let isEditor: (Int) -> Bool

    init(
        courseId: Int,
        examId: Int,
        service: ExamSupervisionService = ExamSupervisionServiceFactory.shared,
        isEditor: @escaping (Int) -> Bool = ExamSupervisionViewModel.isAtLeastEditor(inCourse:)
    ) {
        self.courseId = courseId
        self.examId = examId
        self.service = service
        self.isEditor = isEditor
    }

    func load() async {
        // Everyone else never sees the tab, so the server does not need to be asked.
        guard isEditor(courseId) else {
            access = .forbidden
            return
        }
        access = await service.getSupervisionContext(for: examId)
    }

    /// A supervisor who was offline when the exam opened gets the tab as soon as the request works again.
    func retryIfFailed() async {
        if case .failed = access {
            await load()
        }
    }

    /// Whether the logged-in person is at least editor in the course, by the same rule the core modules use for it.
    ///
    /// The roles of a course are not readable outside of the core modules, but `CourseForOverviewDTO` evaluates them.
    /// Instructors and admins pass as well, which is never stricter than the server.
    nonisolated static func isAtLeastEditor(inCourse courseId: Int) -> Bool {
        let json = Data(#"{"id": \#(courseId)}"#.utf8)
        guard let course = try? JSONDecoder().decode(CourseForOverviewDTO.self, from: json) else {
            return false
        }
        return course.isAtLeastEditorInCourse
    }
}
