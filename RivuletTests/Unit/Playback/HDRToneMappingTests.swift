// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import XCTest
@testable import Rivulet

final class HDRToneMappingTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "HDRToneMappingTests")
        defaults.removePersistentDomain(forName: "HDRToneMappingTests")
    }

    func testAbsentIsOff() {
        XCTAssertNil(HDRToneMapping.targetNits(defaults: defaults))
    }

    func testAllowedValuesAreReturnedAsNits() {
        for nits in [1000, 1500, 2000] {
            defaults.set(nits, forKey: HDRToneMapping.key)
            XCTAssertEqual(HDRToneMapping.targetNits(defaults: defaults), Double(nits))
        }
    }

    func testZeroAndUnknownValuesAreOff() {
        for nits in [0, -1, 500, 1200, 4000] {
            defaults.set(nits, forKey: HDRToneMapping.key)
            XCTAssertNil(HDRToneMapping.targetNits(defaults: defaults))
        }
    }

    func testCycleVisitsEveryTargetThenOff() {
        XCTAssertEqual(HDRToneMapping.nextNits(after: 0), 1000)
        XCTAssertEqual(HDRToneMapping.nextNits(after: 1000), 1500)
        XCTAssertEqual(HDRToneMapping.nextNits(after: 1500), 2000)
        XCTAssertEqual(HDRToneMapping.nextNits(after: 2000), 0)
        XCTAssertEqual(HDRToneMapping.nextNits(after: 777), 1000)
    }
}
