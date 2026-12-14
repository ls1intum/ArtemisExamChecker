//
//  ExamSupervisionViewModel.swift
//  ArtemisExamCheckKit
//

import Foundation
import Observation
import SharedModels

/// Decides whether the Workflow tab of an exam is shown.
///
/// The tab is for supervisors. We have no role for them, so the team agreed to use `ROLE_EDITOR`, as the people
/// supervising an exam hall usually are editors. The server has the final say: it answers 403 to everyone who does not
/// supervise the exam.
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

    private let examId: Int
    private let service: ExamSupervisionService
    private let isEditor: () -> Bool

    init(
        examId: Int,
        service: ExamSupervisionService = ExamSupervisionServiceFactory.shared,
        isEditor: @escaping () -> Bool = { User.hasAnyAuthorityDirect(authority: .editor) }
    ) {
        self.examId = examId
        self.service = service
        self.isEditor = isEditor
    }

    func load() async {
        // Everyone else never sees the tab, so the server does not need to be asked.
        guard isEditor() else {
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
}
