// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import XCTest
@testable import Rivulet

final class DolbyVisionProfile5ModeTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "DolbyVisionProfile5ModeTests")
        defaults.removePersistentDomain(forName: "DolbyVisionProfile5ModeTests")
    }

    func testDefaultIsOwnConversionAndWritesNothing() {
        XCTAssertEqual(DolbyVisionProfile5Mode.current(defaults: defaults), .ownConversion)
        XCTAssertNil(defaults.object(forKey: DolbyVisionProfile5Mode.key))
    }

    func testStoredChoicesRoundTrip() {
        for mode in DolbyVisionProfile5Mode.allCases {
            defaults.set(mode.rawValue, forKey: DolbyVisionProfile5Mode.key)
            XCTAssertEqual(DolbyVisionProfile5Mode.current(defaults: defaults), mode)
        }
    }

    func testUnknownStoredValueFallsBackToOwnConversion() {
        defaults.set("studio", forKey: DolbyVisionProfile5Mode.key)
        XCTAssertEqual(DolbyVisionProfile5Mode.current(defaults: defaults), .ownConversion)
    }

    func testHostValues() {
        XCTAssertEqual(DolbyVisionProfile5Mode.ownConversion.hostValues(), .init(converts: true))
        XCTAssertEqual(DolbyVisionProfile5Mode.apple.hostValues(), .init(converts: false))
    }

    @MainActor func testChoiceIsNeverSynced() {
        XCTAssertFalse(SyncCatalog.exactKeys.contains(DolbyVisionProfile5Mode.key))
        XCTAssertFalse(SyncCatalog.isSynced(DolbyVisionProfile5Mode.key))
        XCTAssertTrue(SettingsUsageTelemetry.keys.contains(DolbyVisionProfile5Mode.key))
    }
}
