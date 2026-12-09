// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import XCTest
@testable import Rivulet

final class DebandingSettingTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "DebandingSettingTests")
        defaults.removePersistentDomain(forName: "DebandingSettingTests")
    }

    func testDefaultIsLowBitrate() {
        XCTAssertEqual(DebandingSetting.current(defaults: defaults), .lowBitrate)
        XCTAssertNil(defaults.string(forKey: DebandingSetting.key))
    }

    func testStoredRawValuesRoundTrip() {
        XCTAssertEqual(DebandingSetting.allCases.map(\.rawValue), ["off", "lowBitrate", "always"])
        for mode in DebandingSetting.allCases {
            defaults.set(mode.rawValue, forKey: DebandingSetting.key)
            XCTAssertEqual(DebandingSetting.current(defaults: defaults), mode)
        }
    }

    func testUnknownStoredValueFallsBackToDefault() {
        defaults.set("bogus", forKey: DebandingSetting.key)
        XCTAssertEqual(DebandingSetting.current(defaults: defaults), .lowBitrate)
    }
}
