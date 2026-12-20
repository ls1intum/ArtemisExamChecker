//
//  XCUIElement+E2E.swift
//  ArtemisExamCheckE2ETests
//

import XCTest

/// The longest wait for the server, which is slow on its first requests after the start.
let serverTimeout: TimeInterval = 60

extension XCUIElement {
    /// Waits until the element exists and fails the test otherwise.
    @MainActor
    @discardableResult
    func assertExists(timeout: TimeInterval = serverTimeout, _ message: String? = nil,
                      file: StaticString = #filePath, line: UInt = #line) -> XCUIElement {
        XCTAssertTrue(waitForExistence(timeout: timeout), message ?? "\(self) does not exist", file: file, line: line)
        return self
    }

    /// Waits until the element exists, scrolls it into view in `container` if needed, and taps it.
    @MainActor
    func waitAndTap(timeout: TimeInterval = serverTimeout, scrollingIn container: XCUIElement? = nil,
                    file: StaticString = #filePath, line: UInt = #line) {
        assertExists(timeout: timeout, file: file, line: line)
        if let container {
            var swipes = 0
            while !isHittable && swipes < 5 {
                container.swipeUp()
                swipes += 1
            }
        }
        tap()
    }

    /// Sets a switch to on or off. A SwiftUI toggle spans its whole row, so the switch itself is tapped.
    @MainActor
    func setSwitch(_ isOn: Bool, file: StaticString = #filePath, line: UInt = #line) {
        assertExists(file: file, line: line)
        let expected = isOn ? "1" : "0"
        guard value as? String != expected else {
            return
        }
        let control = switches.firstMatch.exists ? switches.firstMatch : self
        control.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        if value as? String != expected {
            control.tap()
        }
        XCTAssertEqual(value as? String, expected, "\(self) is not switched \(isOn ? "on" : "off")", file: file, line: line)
    }

    /// Draws a zigzag line across the element, like a signature.
    @MainActor
    func drawSignature() {
        let points: [CGVector] = [
            CGVector(dx: 0.15, dy: 0.6), CGVector(dx: 0.3, dy: 0.3), CGVector(dx: 0.45, dy: 0.7),
            CGVector(dx: 0.6, dy: 0.3), CGVector(dx: 0.8, dy: 0.6)
        ]
        for (start, end) in zip(points, points.dropFirst()) {
            coordinate(withNormalizedOffset: start)
                .press(forDuration: 0.05, thenDragTo: coordinate(withNormalizedOffset: end))
        }
    }
}
