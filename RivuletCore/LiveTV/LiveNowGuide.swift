// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  LiveNowGuide.swift
//  RivuletCore
//
//  What is on now and next per channel, and a search over the loaded guide.
//  Pure functions over `UnifiedChannel` / `UnifiedProgram`; no UI, no store.
//

import Foundation

/// One channel's row in the Now grid.
nonisolated struct LiveNowEntry: Equatable, Sendable {
    let channel: UnifiedChannel
    let current: UnifiedProgram?
    let next: UnifiedProgram?
    /// 0...1 through `current`, nil without one.
    let progress: Double?
}

nonisolated enum LiveNowGuide {
    /// The programme on air at `now` and the one after it. `programs` may come
    /// in any order and may be empty; `isEmptySlot` placeholders are ignored.
    /// Between two airings there is no current programme, only a next one.
    static func entry(for channel: UnifiedChannel, programs: [UnifiedProgram], now: Date) -> LiveNowEntry {
        let sorted = programs
            .filter { !$0.isEmptySlot }
            .sorted { $0.startTime < $1.startTime }
        let current = sorted.first { $0.startTime <= now && $0.endTime > now }
        let after = current?.endTime ?? now
        let next = sorted.first { $0.startTime >= after }

        var progress: Double?
        if let current {
            let total = current.endTime.timeIntervalSince(current.startTime)
            if total > 0 {
                progress = min(1, max(0, now.timeIntervalSince(current.startTime) / total))
            }
        }
        return LiveNowEntry(channel: channel, current: current, next: next, progress: progress)
    }
}

/// A programme the search found, with the channel it airs on.
nonisolated struct LiveGuideSearchHit: Equatable, Sendable {
    let channel: UnifiedChannel
    let program: UnifiedProgram
    let isOnNow: Bool
}

nonisolated enum LiveGuideSearch {
    /// Case-insensitive substring match on `displayTitle` and `subtitle`; the
    /// query is trimmed and anything under 2 characters finds nothing. Only
    /// programmes that have not ended. Sorted by start time, then by the
    /// channel's place in `channels`; at most `limit` hits.
    static func hits(for query: String, channels: [UnifiedChannel], epg: [String: [UnifiedProgram]],
                     now: Date, limit: Int = 200) -> [LiveGuideSearchHit] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard needle.count >= 2 else { return [] }

        var found: [(order: Int, hit: LiveGuideSearchHit)] = []
        for (order, channel) in channels.enumerated() {
            for program in epg[channel.id] ?? [] {
                guard program.endTime > now, !program.isEmptySlot else { continue }
                let inTitle = program.displayTitle.range(of: needle, options: [.caseInsensitive]) != nil
                let inSubtitle = program.subtitle?.range(of: needle, options: [.caseInsensitive]) != nil
                guard inTitle || inSubtitle else { continue }
                let hit = LiveGuideSearchHit(channel: channel, program: program, isOnNow: program.startTime <= now)
                found.append((order, hit))
            }
        }
        found.sort { a, b in
            if a.hit.program.startTime != b.hit.program.startTime {
                return a.hit.program.startTime < b.hit.program.startTime
            }
            return a.order < b.order
        }
        return found.prefix(limit).map(\.hit)
    }

    /// "Today" / "Tomorrow" (localized) or a short weekday, day and month in `locale`.
    static func dayLabel(for date: Date, now: Date, calendar: Calendar, locale: Locale) -> String {
        if calendar.isDate(date, inSameDayAs: now) {
            return String(localized: "Today")
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return String(localized: "Tomorrow")
        }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEEdMMM")
        return formatter.string(from: date)
    }
}
