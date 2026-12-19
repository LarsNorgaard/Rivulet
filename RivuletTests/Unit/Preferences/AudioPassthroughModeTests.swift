// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import XCTest
@testable import Rivulet

final class AudioPassthroughModeTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "AudioPassthroughModeTests")
        defaults.removePersistentDomain(forName: "AudioPassthroughModeTests")
    }

    func testDefaultIsOffAndWritesNothing() {
        XCTAssertEqual(AudioPassthroughMode.current(defaults: defaults), .off)
        XCTAssertNil(defaults.object(forKey: AudioPassthroughMode.key))
    }

    func testStoredChoicesRoundTrip() {
        for mode in AudioPassthroughMode.allCases {
            defaults.set(mode.rawValue, forKey: AudioPassthroughMode.key)
            XCTAssertEqual(AudioPassthroughMode.current(defaults: defaults), mode)
        }
    }

    func testUnknownStoredValueIsOff() {
        defaults.set("bogus", forKey: AudioPassthroughMode.key)
        XCTAssertEqual(AudioPassthroughMode.current(defaults: defaults), .off)
    }

    func testHostValuesForVOD() {
        XCTAssertEqual(AudioPassthroughMode.off.hostValues(isLive: false),
                       .init(passthrough: false, lossless: false))
        XCTAssertEqual(AudioPassthroughMode.standard.hostValues(isLive: false),
                       .init(passthrough: true, lossless: false))
        XCTAssertEqual(AudioPassthroughMode.lossless.hostValues(isLive: false),
                       .init(passthrough: true, lossless: true))
    }

    func testLiveAlwaysDecodes() {
        for mode in AudioPassthroughMode.allCases {
            XCTAssertEqual(mode.hostValues(isLive: true), .init(passthrough: false, lossless: false))
        }
    }

    @MainActor func testChoiceIsNeverSynced() {
        XCTAssertFalse(SyncCatalog.exactKeys.contains(AudioPassthroughMode.key))
        XCTAssertFalse(SyncCatalog.isSynced(AudioPassthroughMode.key))
        XCTAssertTrue(SettingsUsageTelemetry.keys.contains(AudioPassthroughMode.key))
    }
}
