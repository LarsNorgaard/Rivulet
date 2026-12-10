// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  LiveTVLayoutMigrationTests.swift
//  RivuletTests
//
//  The one-time move of existing devices onto the Now layout.
//

import XCTest
@testable import Rivulet

final class LiveTVLayoutMigrationTests: XCTestCase {
    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "LiveTVLayoutMigrationTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func test_migration_setsNowOnce() {
        defaults.set("Guide", forKey: "liveTVLayout")

        XCTAssertTrue(LiveTVLayoutMigration.run(defaults: defaults))
        XCTAssertEqual(defaults.string(forKey: "liveTVLayout"), "Now")
        XCTAssertTrue(defaults.bool(forKey: LiveTVLayoutMigration.doneKey))

        // The user picks Guide again: a second run leaves it alone.
        defaults.set("Guide", forKey: "liveTVLayout")
        XCTAssertFalse(LiveTVLayoutMigration.run(defaults: defaults))
        XCTAssertEqual(defaults.string(forKey: "liveTVLayout"), "Guide")
    }

    func test_migration_freshInstall_setsFlag() {
        XCTAssertFalse(LiveTVLayoutMigration.run(defaults: defaults))
        XCTAssertTrue(defaults.bool(forKey: LiveTVLayoutMigration.doneKey))
        // Nothing saved still resolves to Now through the fallback.
        XCTAssertNil(defaults.string(forKey: "liveTVLayout"))
        XCTAssertEqual(LiveTVLayout.fallback, .now)
    }

    func test_unknownRawValue_fallsBackToNow() {
        XCTAssertEqual(LiveTVLayout(rawValue: "Channels") ?? .fallback, .now)
        XCTAssertEqual(LiveTVLayout(rawValue: "Now"), .now)
    }
}
