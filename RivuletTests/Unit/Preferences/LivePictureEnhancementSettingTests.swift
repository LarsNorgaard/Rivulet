// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import XCTest
@testable import Rivulet

@MainActor
final class LivePictureEnhancementSettingTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "LivePictureEnhancementSettingTests")
        defaults.removePersistentDomain(forName: "LivePictureEnhancementSettingTests")
    }

    func test_defaultsToOnWhenUnset() {
        XCTAssertNil(defaults.object(forKey: AetherPlayer.livePictureEnhancementKey))
        XCTAssertTrue(AetherPlayer.livePictureEnhancementIsOn(defaults: defaults))
    }

    func test_followsTheStoredValue() {
        defaults.set(false, forKey: AetherPlayer.livePictureEnhancementKey)
        XCTAssertFalse(AetherPlayer.livePictureEnhancementIsOn(defaults: defaults))
        defaults.set(true, forKey: AetherPlayer.livePictureEnhancementKey)
        XCTAssertTrue(AetherPlayer.livePictureEnhancementIsOn(defaults: defaults))
    }

    func test_keysMatchTheBrief() {
        XCTAssertEqual(AetherPlayer.livePictureEnhancementKey, "livePictureEnhancement")
        XCTAssertEqual(AetherPlayer.upscaleFullHDKey, "upscaleFullHD")
    }
}
