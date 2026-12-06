//
//  AppVersion.swift
//  Artemis Exam Check
//

import Foundation

/// A version such as `3.2.2`. Missing or non-numeric parts count as 0, a suffix such as `-beta` is ignored.
struct AppVersion: Comparable {
    let major: Int
    let minor: Int
    let bugfix: Int

    init(_ versionString: String) {
        let components = versionString.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
        major = components.first ?? 0
        minor = components.count > 1 ? components[1] : 0
        bugfix = components.count > 2 ? components[2] : 0
    }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        (lhs.major, lhs.minor, lhs.bugfix) < (rhs.major, rhs.minor, rhs.bugfix)
    }
}

/// The versions of this app the server accepts, sent as `compatibleVersions.examAttendance` by `management/info`.
struct AppVersionRange: Decodable, Equatable {
    var min: String?
    var recommended: String?
}

enum UpdateRequirement: Equatable {
    case upToDate
    case recommendsUpdate
    case requiresUpdate(current: String, min: String)

    /// The update the server asks for. A server that sends no range, or an empty one, asks for nothing.
    static func of(currentVersion: String, range: AppVersionRange?) -> UpdateRequirement {
        let current = AppVersion(currentVersion)
        if let min = range?.min, !min.isEmpty, current < AppVersion(min) {
            return .requiresUpdate(current: currentVersion, min: min)
        }
        if let recommended = range?.recommended, !recommended.isEmpty, current < AppVersion(recommended) {
            return .recommendsUpdate
        }
        return .upToDate
    }
}

/// The part of `management/info` this app reads.
struct ServerVersionInfo: Decodable {
    var compatibleVersions: CompatibleVersions?

    struct CompatibleVersions: Decodable {
        var examAttendance: AppVersionRange?
    }
}
