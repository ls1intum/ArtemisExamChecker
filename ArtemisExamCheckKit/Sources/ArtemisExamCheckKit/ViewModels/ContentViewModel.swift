//
//  ContentViewModel.swift
//  Artemis Exam Check
//
//  Created by Sven Andabaka on 19.01.23.
//

import Common
import Foundation
import Observation
import UserStore

@MainActor
@Observable
class ContentViewModel {

    var isLoggedIn = UserSessionFactory.shared.isLoggedIn
    var updateRequirement: UpdateRequirement = .upToDate

    @ObservationIgnored private var recommendationDismissed = false

    /// Follows the login of the user session until the task that runs it is cancelled, and asks for the required version
    /// whenever the user logs in.
    func observeLogin() async {
        var previous: Bool?
        for await loggedIn in Observations({ UserSessionFactory.shared.isLoggedIn }) {
            isLoggedIn = loggedIn
            if loggedIn && previous != true {
                // Not awaited, so that a logout during the request still shows the login screen at once.
                Task {
                    await checkForUpdate()
                }
            }
            previous = loggedIn
        }
    }

    /// Asks the server which versions of this app it accepts. A recommended update is shown once per start of the app.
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
    func dismissRecommendation() {
        guard updateRequirement == .recommendsUpdate else {
            return
        }
        recommendationDismissed = true
        updateRequirement = .upToDate
    }
}
