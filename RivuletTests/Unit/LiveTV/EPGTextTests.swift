// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import XCTest
@testable import Rivulet

final class EPGTextTests: XCTestCase {
    func test_typedOutNewlineBecomesLineBreak() {
        XCTAssertEqual(EPGText.description("end nogensinde f\u{F8}r.\\nDekorat\u{F8}ren Merete"),
                       "end nogensinde f\u{F8}r.\nDekorat\u{F8}ren Merete")
    }

    func test_typedOutTabBecomesSpace_andEndsAreTrimmed() {
        XCTAssertEqual(EPGText.description("\\n a\\tb \\n"), "a b")
    }

    func test_realNewlinesAndEmptyText() {
        XCTAssertEqual(EPGText.description("one\ntwo"), "one\ntwo")
        XCTAssertNil(EPGText.description("  \\n "))
        XCTAssertNil(EPGText.description(nil))
    }

    func test_tvheadendEventsDecodeTypedOutNewline() {
        let grid: [String: Any] = ["entries": [[
            "eventId": 7, "channelUuid": "c", "start": 100, "stop": 200, "title": "T",
            "description": "a.\\nb",
        ]]]
        XCTAssertEqual(TvheadendService.events(from: grid).first?.description, "a.\nb")
    }
}
