import Foundation
import XCTest
@testable import ArtemisExamCheckKit

/// Proves that the String Catalog of the package is found at runtime and that its generated symbols resolve to the English texts.
/// Without the catalog (or without its resources in the package bundle) a symbol resolves to its key, for example `alreadyCheckedIn`.
final class StringCatalogTests: XCTestCase {
    func testSymbolsResolveToTheEnglishTexts() {
        XCTAssertEqual(String(localized: .alreadyCheckedIn), "Already checked in")
        XCTAssertEqual(String(localized: .updateAvailable), "Update Available")
        XCTAssertEqual(String(localized: .signatureLoadFailed), "The signature could not be loaded :(")
    }

    func testSymbolsWithArgumentsFillInTheValues() {
        XCTAssertEqual(String(localized: .roomAndSeat("Room 1", "A5")), "Room: Room 1 – Seat: A5")
        XCTAssertEqual(String(localized: .progressCount(3, 20)), "Progress: 3 / 20")
        XCTAssertEqual(String(localized: .examTitleWithCourse("Final", "Algorithms")), "Final – Algorithms")
        XCTAssertEqual(
            String(localized: .versionNoLongerSupported("3.0.0", "3.2.0")),
            "Your version 3.0.0 is no longer supported by this server. The oldest supported version is 3.2.0."
        )
    }
}
