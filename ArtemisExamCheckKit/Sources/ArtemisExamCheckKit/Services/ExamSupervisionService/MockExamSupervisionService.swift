//
//  MockExamSupervisionService.swift
//  ArtemisExamCheckKit
//

#if DEBUG
/// Stands in for the server until the supervision endpoint exists. Debug builds only.
struct MockExamSupervisionService: ExamSupervisionService {
    let access: ExamSupervisionAccess

    func getSupervisionContext(for examId: Int) async -> ExamSupervisionAccess {
        access
    }
}
#endif
