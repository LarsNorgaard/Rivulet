// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  LiveNowGuideTests.swift
//  RivuletTests
//
//  Now/next per channel and the guide search behind the Live TV Now grid.
//

import XCTest
@testable import Rivulet

final class LiveNowGuideTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ day: Int = 10, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private func channel(_ id: String) -> UnifiedChannel {
        UnifiedChannel(id: id, sourceType: .genericM3U, sourceId: "s", name: "Channel \(id)")
    }

    private func program(_ id: String, _ title: String, from start: Date, to end: Date,
                         channel: String = "c1", subtitle: String? = nil) -> UnifiedProgram {
        UnifiedProgram(id: id, channelId: channel, title: title, subtitle: subtitle, startTime: start, endTime: end)
    }

    // MARK: Now and next

    func test_entry_picksCurrentAndNext() {
        let first = program("a", "News", from: date(14, 30), to: date(15, 0))
        let second = program("b", "Film", from: date(15, 0), to: date(15, 50))
        let entry = LiveNowGuide.entry(for: channel("c1"), programs: [second, first], now: date(14, 45))
        XCTAssertEqual(entry.current, first)
        XCTAssertEqual(entry.next, second)
        XCTAssertEqual(entry.progress ?? -1, 0.5, accuracy: 0.0001)
    }

    func test_entry_inGap_hasNextOnly() {
        let before = program("a", "News", from: date(14, 0), to: date(14, 30))
        let after = program("b", "Film", from: date(15, 0), to: date(16, 0))
        let entry = LiveNowGuide.entry(for: channel("c1"), programs: [before, after], now: date(14, 45))
        XCTAssertNil(entry.current)
        XCTAssertEqual(entry.next, after)
        XCTAssertNil(entry.progress)
    }

    func test_entry_withoutPrograms_hasNoCurrentOrNext() {
        let entry = LiveNowGuide.entry(for: channel("c1"), programs: [], now: date(14, 45))
        XCTAssertNil(entry.current)
        XCTAssertNil(entry.next)
        XCTAssertNil(entry.progress)
    }

    func test_entry_ignoresEmptySlots() {
        let empty = program("a", "No game scheduled", from: date(14, 0), to: date(15, 0))
        let real = program("b", "Film", from: date(15, 0), to: date(16, 0))
        let entry = LiveNowGuide.entry(for: channel("c1"), programs: [empty, real], now: date(14, 30))
        XCTAssertNil(entry.current)
        XCTAssertEqual(entry.next, real)
    }

    // MARK: Search

    func test_search_isCaseInsensitive_andMatchesDanishLetters() {
        let channels = [channel("c1")]
        let epg = ["c1": [
            program("a", "Ludvig & Julemanden", from: date(18, 0), to: date(18, 30)),
            program("b", "Grønne hjerter", from: date(19, 0), to: date(19, 30))
        ]]
        let now = date(17, 0)
        XCTAssertEqual(LiveGuideSearch.hits(for: "JULEMAND", channels: channels, epg: epg, now: now).map(\.program.id), ["a"])
        XCTAssertEqual(LiveGuideSearch.hits(for: "ø", channels: channels, epg: epg, now: now).map(\.program.id), ["b"])
        XCTAssertEqual(LiveGuideSearch.hits(for: "GRØNNE", channels: channels, epg: epg, now: now).map(\.program.id), ["b"])
    }

    func test_search_skipsEndedProgrammes_andSortsByStart() {
        let channels = [channel("c1"), channel("c2")]
        let epg = [
            "c1": [
                program("ended", "Nyhederne", from: date(16, 0), to: date(16, 30)),
                program("late", "Nyhederne", from: date(20, 0), to: date(20, 30))
            ],
            "c2": [program("early", "Nyhederne", from: date(18, 0), to: date(18, 30), channel: "c2")]
        ]
        let hits = LiveGuideSearch.hits(for: "nyhed", channels: channels, epg: epg, now: date(17, 0))
        XCTAssertEqual(hits.map(\.program.id), ["early", "late"])
    }

    func test_search_sameStart_keepsChannelOrder() {
        let channels = [channel("c2"), channel("c1")]
        let epg = [
            "c1": [program("one", "Quiz", from: date(18, 0), to: date(19, 0))],
            "c2": [program("two", "Quiz", from: date(18, 0), to: date(19, 0), channel: "c2")]
        ]
        let hits = LiveGuideSearch.hits(for: "quiz", channels: channels, epg: epg, now: date(17, 0))
        XCTAssertEqual(hits.map(\.program.id), ["two", "one"])
    }

    func test_search_matchesSubtitle() {
        let channels = [channel("c1")]
        let epg = ["c1": [program("a", "Krøniken", from: date(18, 0), to: date(19, 0), subtitle: "Julefrokosten")]]
        XCTAssertEqual(LiveGuideSearch.hits(for: "julefrost", channels: channels, epg: epg, now: date(17, 0)).count, 0)
        XCTAssertEqual(LiveGuideSearch.hits(for: "julefrok", channels: channels, epg: epg, now: date(17, 0)).count, 1)
    }

    func test_search_shortQuery_returnsNothing() {
        let channels = [channel("c1")]
        let epg = ["c1": [program("a", "Jul", from: date(18, 0), to: date(19, 0))]]
        XCTAssertTrue(LiveGuideSearch.hits(for: "j", channels: channels, epg: epg, now: date(17, 0)).isEmpty)
        XCTAssertTrue(LiveGuideSearch.hits(for: "  j ", channels: channels, epg: epg, now: date(17, 0)).isEmpty)
    }

    func test_search_marksOnNow() {
        let channels = [channel("c1")]
        let epg = ["c1": [
            program("now", "Quiz", from: date(16, 30), to: date(17, 30)),
            program("later", "Quiz", from: date(18, 0), to: date(19, 0))
        ]]
        let hits = LiveGuideSearch.hits(for: "quiz", channels: channels, epg: epg, now: date(17, 0))
        XCTAssertEqual(hits.map(\.isOnNow), [true, false])
    }

    func test_search_respectsLimit() {
        let channels = [channel("c1")]
        let programs = (0..<5).map { program("p\($0)", "Quiz", from: date(18 + $0, 0), to: date(18 + $0, 30)) }
        let hits = LiveGuideSearch.hits(for: "quiz", channels: channels, epg: ["c1": programs], now: date(17, 0), limit: 3)
        XCTAssertEqual(hits.count, 3)
    }

    // MARK: Day label

    func test_dayLabel_todayTomorrowAndLater() {
        let now = date(10, 12, 0)
        let locale = Locale(identifier: "da_DK")
        XCTAssertEqual(LiveGuideSearch.dayLabel(for: date(10, 23, 0), now: now, calendar: calendar, locale: locale),
                       String(localized: "Today"))
        XCTAssertEqual(LiveGuideSearch.dayLabel(for: date(11, 8, 0), now: now, calendar: calendar, locale: locale),
                       String(localized: "Tomorrow"))
        let later = LiveGuideSearch.dayLabel(for: date(14, 8, 0), now: now, calendar: calendar, locale: locale)
        XCTAssertTrue(later.contains("14"), later)
    }
}
