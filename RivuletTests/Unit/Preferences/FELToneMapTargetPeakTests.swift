// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import XCTest
@testable import Rivulet

final class FELToneMapTargetPeakTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "FELToneMapTargetPeakTests")
        defaults.removePersistentDomain(forName: "FELToneMapTargetPeakTests")
    }

    func testDefaultIs1000AndWritesNothing() {
        XCTAssertEqual(FELToneMapTargetPeak.current(defaults: defaults), 1000)
        XCTAssertNil(defaults.object(forKey: FELToneMapTargetPeak.key))
    }

    func testStoredChoicesRoundTrip() {
        XCTAssertEqual(FELToneMapTargetPeak.choices, [600, 800, 1000, 1200, 1500, 2000, 4000])
        for nits in FELToneMapTargetPeak.choices {
            defaults.set(nits, forKey: FELToneMapTargetPeak.key)
            XCTAssertEqual(FELToneMapTargetPeak.current(defaults: defaults), nits)
        }
    }

    func testUnknownStoredValueSnapsToNearest() {
        defaults.set(950, forKey: FELToneMapTargetPeak.key)
        XCTAssertEqual(FELToneMapTargetPeak.current(defaults: defaults), 1000)
        defaults.set(750, forKey: FELToneMapTargetPeak.key)
        XCTAssertEqual(FELToneMapTargetPeak.current(defaults: defaults), 800)
    }

    func testLabel() {
        XCTAssertEqual(FELToneMapTargetPeak.label(1000), "1000 nits")
    }

    @MainActor func testChoiceIsNeverSynced() {
        XCTAssertFalse(SyncCatalog.exactKeys.contains(FELToneMapTargetPeak.key))
        XCTAssertFalse(SyncCatalog.isSynced(FELToneMapTargetPeak.key))
        XCTAssertTrue(SettingsUsageTelemetry.keys.contains(FELToneMapTargetPeak.key))
    }
}
