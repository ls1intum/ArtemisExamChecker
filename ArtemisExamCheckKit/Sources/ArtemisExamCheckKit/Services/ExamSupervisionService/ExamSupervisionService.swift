//
//  ExamSupervisionService.swift
//  ArtemisExamCheckKit
//

import Foundation
import APIClient
import Common

/// The answer of the server to the request for the supervision context of an exam.
enum ExamSupervisionAccess: Sendable {
    case allowed(ExamSupervisionContextDTO)
    /// The person does not supervise the exam or the feature is switched off (HTTP 403).
    case forbidden
    case failed(UserFacingError)

    init(error: APIClientError) {
        switch error {
        case .httpURLResponseError(statusCode: .forbidden, artemisError: _):
            self = .forbidden
        case let .jhipsterError(userFacingError) where userFacingError.status == HTTPStatusCode.forbidden.rawValue:
            // Artemis sends its errors as a JSON body, which `APIClient` decodes before it looks at the status code.
            self = .forbidden
        default:
            self = .failed(UserFacingError(error: error))
        }
    }
}

protocol ExamSupervisionService: Sendable {
    func getSupervisionContext(for examId: Int) async -> ExamSupervisionAccess
}

enum ExamSupervisionServiceFactory {

    #if DEBUG
    // The endpoint does not exist yet (contract: Artemis #14916), so debug builds use canned data.
    // Return `.forbidden` or `.failed` here to see the app as a person who does not supervise the exam.
    static let shared: ExamSupervisionService = MockExamSupervisionService(access: .allowed(ExamSupervisionContextDTO()))
    #else
    // A release build must never show the tab on canned data, so the feature stays off until the real service exists.
    static let shared: ExamSupervisionService = UnavailableExamSupervisionService()
    #endif
}

#if !DEBUG
private struct UnavailableExamSupervisionService: ExamSupervisionService {
    func getSupervisionContext(for examId: Int) async -> ExamSupervisionAccess {
        .forbidden
    }
}
#endif
