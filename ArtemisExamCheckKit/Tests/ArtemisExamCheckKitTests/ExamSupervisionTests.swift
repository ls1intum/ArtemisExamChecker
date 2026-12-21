import APIClient
import Common
import Foundation
import Synchronization
import Testing
@testable import ArtemisExamCheckKit

/// Answers with a fixed result and remembers which exams it was asked about.
private final class SpyExamSupervisionService: ExamSupervisionService {
    private let storedAccess: Mutex<ExamSupervisionAccess>
    private let requestedExamIds = Mutex<[Int]>([])

    init(access: ExamSupervisionAccess) {
        storedAccess = Mutex(access)
    }

    var requests: [Int] {
        requestedExamIds.withLock { $0 }
    }

    func answer(with access: ExamSupervisionAccess) {
        storedAccess.withLock { $0 = access }
    }

    func getSupervisionContext(for examId: Int) async -> ExamSupervisionAccess {
        requestedExamIds.withLock { $0.append(examId) }
        return storedAccess.withLock { $0 }
    }
}

private extension ExamSupervisionAccess {
    var isAllowed: Bool {
        if case .allowed = self { true } else { false }
    }

    var isForbidden: Bool {
        if case .forbidden = self { true } else { false }
    }

    var isFailed: Bool {
        if case .failed = self { true } else { false }
    }
}

@MainActor
struct ExamSupervisionViewModelTests {
    private let failure = ExamSupervisionAccess.failed(UserFacingError(title: "Offline"))

    private func makeViewModel(
        service: SpyExamSupervisionService,
        isEditor: Bool
    ) -> ExamSupervisionViewModel {
        ExamSupervisionViewModel(courseId: 7, examId: 42, service: service, isEditor: { _ in isEditor })
    }

    @Test func theRoleIsCheckedInTheCourseOfTheExam() async {
        let service = SpyExamSupervisionService(access: .allowed(ExamSupervisionContextDTO()))
        var checkedCourseIds: [Int] = []
        let viewModel = ExamSupervisionViewModel(courseId: 7, examId: 42, service: service, isEditor: {
            checkedCourseIds.append($0)
            return true
        })

        await viewModel.load()

        #expect(checkedCourseIds == [7])
    }

    @Test func anEditorWhoSupervisesTheExamSeesTheTab() async {
        let service = SpyExamSupervisionService(access: .allowed(ExamSupervisionContextDTO()))
        let viewModel = makeViewModel(service: service, isEditor: true)

        await viewModel.load()

        #expect(viewModel.showsWorkflowTab)
        #expect(service.requests == [42])
    }

    @Test func theTabIsHiddenUntilTheCheckHasRun() {
        let service = SpyExamSupervisionService(access: .allowed(ExamSupervisionContextDTO()))
        let viewModel = makeViewModel(service: service, isEditor: true)

        #expect(!viewModel.showsWorkflowTab)
        #expect(viewModel.access == nil)
    }

    @Test func aPersonWithoutTheEditorRoleNeverSeesTheTabAndTheServerIsNotAsked() async {
        let service = SpyExamSupervisionService(access: .allowed(ExamSupervisionContextDTO()))
        let viewModel = makeViewModel(service: service, isEditor: false)

        await viewModel.load()

        #expect(!viewModel.showsWorkflowTab)
        #expect(viewModel.access?.isForbidden == true)
        #expect(service.requests.isEmpty)
    }

    @Test func anEditorWhoDoesNotSuperviseTheExamDoesNotSeeTheTab() async {
        let service = SpyExamSupervisionService(access: .forbidden)
        let viewModel = makeViewModel(service: service, isEditor: true)

        await viewModel.load()

        #expect(!viewModel.showsWorkflowTab)
        #expect(viewModel.access?.isForbidden == true)
    }

    @Test func aFailedRequestHidesTheTabAndIsRetried() async {
        let service = SpyExamSupervisionService(access: failure)
        let viewModel = makeViewModel(service: service, isEditor: true)

        await viewModel.load()
        #expect(!viewModel.showsWorkflowTab)
        #expect(viewModel.access?.isFailed == true)

        service.answer(with: .allowed(ExamSupervisionContextDTO()))
        await viewModel.retryIfFailed()

        #expect(viewModel.showsWorkflowTab)
        #expect(service.requests == [42, 42])
    }

    @Test func aTabThatIsAlreadyDecidedIsNotRequestedAgain() async {
        let allowed = SpyExamSupervisionService(access: .allowed(ExamSupervisionContextDTO()))
        let allowedViewModel = makeViewModel(service: allowed, isEditor: true)
        await allowedViewModel.load()
        await allowedViewModel.retryIfFailed()
        #expect(allowed.requests == [42])

        let forbidden = SpyExamSupervisionService(access: .forbidden)
        let forbiddenViewModel = makeViewModel(service: forbidden, isEditor: true)
        await forbiddenViewModel.load()
        await forbiddenViewModel.retryIfFailed()
        #expect(forbidden.requests == [42])
    }
}

struct ExamSupervisionAccessTests {
    private func userFacingError(status: Int) -> UserFacingError {
        var error = UserFacingError(title: "Error")
        error.status = status
        return error
    }

    @Test func aForbiddenResponseWithoutReadableBodyMeansForbidden() {
        let access = ExamSupervisionAccess(error: .httpURLResponseError(statusCode: .forbidden, artemisError: nil))
        #expect(access.isForbidden)
    }

    @Test func aForbiddenErrorBodyOfArtemisMeansForbidden() {
        // Artemis sends its errors as JSON, which `APIClient` turns into a `jhipsterError` before it looks at the status.
        let access = ExamSupervisionAccess(error: .jhipsterError(error: userFacingError(status: 403)))
        #expect(access.isForbidden)
    }

    @Test func otherErrorsAreFailures() {
        #expect(ExamSupervisionAccess(error: .jhipsterError(error: userFacingError(status: 500))).isFailed)
        #expect(ExamSupervisionAccess(error: .httpURLResponseError(statusCode: .unauthorized, artemisError: nil)).isFailed)
        #expect(ExamSupervisionAccess(error: .networkError(error: URLError(.notConnectedToInternet))).isFailed)
    }

    @Test func theContextDecodesFromAnyObject() throws {
        // The fields come with the contract. Until then, fields of the server must not keep the context from decoding.
        let decoder = JSONDecoder()
        _ = try decoder.decode(ExamSupervisionContextDTO.self, from: Data("{}".utf8))
        _ = try decoder.decode(ExamSupervisionContextDTO.self, from: Data(#"{"somethingNew": 1}"#.utf8))
    }
}
