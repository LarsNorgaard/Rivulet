// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import XCTest
@testable import Rivulet

final class DolbyVisionHDR10TVModeTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "DolbyVisionHDR10TVModeTests")
        defaults.removePersistentDomain(forName: "DolbyVisionHDR10TVModeTests")
    }

    func testDefaultIsOwnConversion() {
        XCTAssertEqual(DolbyVisionHDR10TVMode.current(defaults: defaults), .ownConversion)
        XCTAssertNil(defaults.string(forKey: DolbyVisionHDR10TVMode.key))
    }

    func testStoredRawValuesAreEnglishAndRoundTrip() {
        XCTAssertEqual(DolbyVisionHDR10TVMode.allCases.map(\.rawValue), ["ownConversion", "apple", "appleHDR10PlusFirst"])
        for mode in DolbyVisionHDR10TVMode.allCases {
            defaults.set(mode.rawValue, forKey: DolbyVisionHDR10TVMode.key)
            XCTAssertEqual(DolbyVisionHDR10TVMode.current(defaults: defaults), mode)
        }
    }

    func testUnknownStoredValueFallsBackToDefault() {
        defaults.set("bogus", forKey: DolbyVisionHDR10TVMode.key)
        XCTAssertEqual(DolbyVisionHDR10TVMode.current(defaults: defaults), .ownConversion)
    }

    func testHostValues() {
        typealias V = DolbyVisionHDR10TVMode.HostValues
        XCTAssertEqual(DolbyVisionHDR10TVMode.ownConversion.hostValues,
                       V(forcesAppleDolbyVision: false, prefersHDR10Plus: false, convertsProfile5: true))
        XCTAssertEqual(DolbyVisionHDR10TVMode.apple.hostValues,
                       V(forcesAppleDolbyVision: true, prefersHDR10Plus: false, convertsProfile5: false))
        XCTAssertEqual(DolbyVisionHDR10TVMode.appleHDR10PlusFirst.hostValues,
                       V(forcesAppleDolbyVision: true, prefersHDR10Plus: true, convertsProfile5: false))
    }

    func testCycleVisitsEveryModeAndWraps() {
        XCTAssertEqual(DolbyVisionHDR10TVMode.ownConversion.next, .apple)
        XCTAssertEqual(DolbyVisionHDR10TVMode.apple.next, .appleHDR10PlusFirst)
        XCTAssertEqual(DolbyVisionHDR10TVMode.appleHDR10PlusFirst.next, .ownConversion)
    }

    func testTitles() {
        XCTAssertEqual(DolbyVisionHDR10TVMode.allCases.map(\.title), ["Own Conversion", "Apple Dolby Vision", "Apple, HDR10+ First"])
    }
}
