//
//  ExamOverviewListViewModel.swift
//  Artemis Exam Check
//
//  Created by Sven Andabaka on 16.01.23.
//

import APIClient
import Common
import Foundation
import UserStore

@MainActor
@Observable
class ExamListViewModel {

    var exams: DataState<[Exam]> = .loading

    var error: UserFacingError? {
        didSet {
            showError = error != nil
        }
    }
    var showError = false

    init() {
        Task {
            await getExams()
        }
    }

    func getExams(showLoadingIndicator: Bool = true) async {
        if showLoadingIndicator {
            exams = .loading
        }
        exams = await ExamServiceFactory.shared.getActiveExams()
    }
}
