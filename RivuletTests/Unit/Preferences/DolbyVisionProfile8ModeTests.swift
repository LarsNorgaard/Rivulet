// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import XCTest
@testable import Rivulet

final class DolbyVisionProfile8ModeTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "DolbyVisionProfile8ModeTests")
        defaults.removePersistentDomain(forName: "DolbyVisionProfile8ModeTests")
    }

    func testDefaultIsOwnConversionAndWritesNothing() {
        XCTAssertEqual(DolbyVisionProfile8Mode.current(defaults: defaults), .ownConversion)
        XCTAssertNil(defaults.object(forKey: DolbyVisionProfile8Mode.key))
    }

    func testStoredChoicesRoundTrip() {
        for mode in DolbyVisionProfile8Mode.allCases {
            defaults.set(mode.rawValue, forKey: DolbyVisionProfile8Mode.key)
            XCTAssertEqual(DolbyVisionProfile8Mode.current(defaults: defaults), mode)
        }
    }

    func testUnknownStoredValueFallsBackToOwnConversion() {
        defaults.set("studio", forKey: DolbyVisionProfile8Mode.key)
        XCTAssertEqual(DolbyVisionProfile8Mode.current(defaults: defaults), .ownConversion)
    }

    func testHostValues() {
        XCTAssertEqual(DolbyVisionProfile8Mode.ownConversion.hostValues(), .init(converts: true))
        XCTAssertEqual(DolbyVisionProfile8Mode.apple.hostValues(), .init(converts: false))
    }

    @MainActor func testChoiceIsNeverSynced() {
        XCTAssertFalse(SyncCatalog.exactKeys.contains(DolbyVisionProfile8Mode.key))
        XCTAssertFalse(SyncCatalog.isSynced(DolbyVisionProfile8Mode.key))
        XCTAssertTrue(SettingsUsageTelemetry.keys.contains(DolbyVisionProfile8Mode.key))
    }
}
