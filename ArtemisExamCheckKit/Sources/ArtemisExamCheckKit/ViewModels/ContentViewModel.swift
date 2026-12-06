//
//  ContentViewModel.swift
//  Artemis Exam Check
//
//  Created by Sven Andabaka on 19.01.23.
//

import Foundation
import Combine
import UserStore

class ContentViewModel: ObservableObject {

    @Published var isLoggedIn = false
    @Published var updateRequirement: UpdateRequirement = .upToDate

    private var recommendationDismissed = false

    private var cancellables: Set<AnyCancellable> = Set()

    init() {
        UserSessionFactory.shared.objectWillChange.sink {
            DispatchQueue.main.async { [weak self] in
                guard let self else {
                    return
                }
                let wasLoggedIn = self.isLoggedIn
                self.isLoggedIn = UserSessionFactory.shared.isLoggedIn
                if self.isLoggedIn && !wasLoggedIn {
                    Task {
                        await self.checkForUpdate()
                    }
                }
            }
        }.store(in: &cancellables)

        isLoggedIn = UserSessionFactory.shared.isLoggedIn
        if isLoggedIn {
            Task {
                await checkForUpdate()
            }
        }
    }

    /// Asks the server which versions of this app it accepts. A recommended update is shown once per start of the app.
    @MainActor
    func checkForUpdate() async {
        guard isLoggedIn else {
            return
        }
        let requirement = await AppVersionService().updateRequirement()
        if requirement == .recommendsUpdate && recommendationDismissed {
            return
        }
        updateRequirement = requirement
    }

    /// Only a recommended update can be dismissed, a required one stays.
    @MainActor
    func dismissRecommendation() {
        guard updateRequirement == .recommendsUpdate else {
            return
        }
        recommendationDismissed = true
        updateRequirement = .upToDate
    }
}
