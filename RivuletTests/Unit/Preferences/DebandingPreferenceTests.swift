// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import XCTest
@testable import Rivulet

final class DebandingPreferenceTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "DebandingPreferenceTests")
        defaults.removePersistentDomain(forName: "DebandingPreferenceTests")
    }

    func testDefaultIsOn() {
        XCTAssertTrue(DebandingPreference.isOn(defaults: defaults))
        XCTAssertNil(defaults.object(forKey: DebandingPreference.key))
        XCTAssertEqual(DebandingPreference.hostValues(defaults: defaults),
                       DebandingPreference.HostValues(sdrLowBitrate: true, hdr: true))
    }

    func testKeyIsStable() {
        XCTAssertEqual(DebandingPreference.key, "debanding.enabled")
    }

    func testOffMapsToBothFalse() {
        defaults.set(false, forKey: DebandingPreference.key)
        XCTAssertFalse(DebandingPreference.isOn(defaults: defaults))
        XCTAssertEqual(DebandingPreference.hostValues(defaults: defaults),
                       DebandingPreference.HostValues(sdrLowBitrate: false, hdr: false))
    }

    func testOnMapsToLowBitrateAndHDR() {
        defaults.set(true, forKey: DebandingPreference.key)
        XCTAssertTrue(DebandingPreference.isOn(defaults: defaults))
        XCTAssertEqual(DebandingPreference.hostValues(isOn: true),
                       DebandingPreference.HostValues(sdrLowBitrate: true, hdr: true))
    }
}
