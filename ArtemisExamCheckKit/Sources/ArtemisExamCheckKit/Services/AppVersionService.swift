//
//  AppVersionService.swift
//  Artemis Exam Check
//

import APIClient
import Foundation

/// Asks the server which versions of this app it accepts.
struct AppVersionService {
    private let client = APIClient()

    struct ServerVersionInfoRequest: APIRequest {
        typealias Response = ServerVersionInfo

        var method: HTTPMethod {
            .get
        }

        var resourceName: String {
            "management/info"
        }
    }

    /// Whether the installed app has to or should be updated. If the server cannot be asked, nothing is required,
    /// so that a missing connection never keeps the app from being used.
    func updateRequirement() async -> UpdateRequirement {
        let versionString = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

        switch await client.sendRequest(ServerVersionInfoRequest()) {
        case let .success((info, _)):
            return UpdateRequirement.of(currentVersion: versionString, range: info.compatibleVersions?.examAttendance)
        case .failure:
            return .upToDate
        }
    }
}
