// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  LiveChannelLineupTests.swift
//  RivuletTests
//
//  The channel list and category tabs the guide and the Now grid share.
//

import XCTest
@testable import Rivulet

@MainActor
final class LiveChannelLineupTests: XCTestCase {
    private func channel(_ id: String, source: String = "s1", group: String? = nil) -> UnifiedChannel {
        UnifiedChannel(id: id, sourceType: .genericM3U, sourceId: source, name: id, groupTitle: group)
    }

    private func source(_ id: String, _ name: String) -> LiveTVDataStore.LiveTVSourceInfo {
        LiveTVDataStore.LiveTVSourceInfo(
            id: id, sourceType: .genericM3U, displayName: name, channelCount: 1, isConnected: true, lastSync: nil)
    }

    private func lineup(_ channels: [UnifiedChannel], sources: [LiveTVDataStore.LiveTVSourceInfo] = [],
                        filter: String? = nil, favourites: [UnifiedChannel] = []) -> LiveChannelLineup {
        LiveChannelLineup(channels: channels, sources: sources, sourceIdFilter: filter,
                          favorites: { available in favourites.filter { available.contains($0) } })
    }

    func test_channels_nilGroup_isSourceChannels() {
        let all = [channel("a", group: "News"), channel("b", group: "Sports")]
        let lineup = lineup(all)
        XCTAssertEqual(lineup.sourceChannels, all)
        XCTAssertEqual(lineup.channels(in: nil), all)
        XCTAssertEqual(lineup.groupTitles, ["News", "Sports"])
        XCTAssertEqual(lineup.channels(in: "Sports").map(\.id), ["b"])
    }

    func test_channels_favourites_keepsUserOrder() {
        let a = channel("a", group: "News")
        let b = channel("b", group: "News")
        let c = channel("c", group: "News")
        let lineup = lineup([a, b, c], favourites: [c, a])
        XCTAssertEqual(lineup.groupTitles.first, LiveChannelLineup.favouritesTab)
        XCTAssertEqual(lineup.channels(in: LiveChannelLineup.favouritesTab).map(\.id), ["c", "a"])
    }

    func test_channels_unknownGroup_fallsBackToAll() {
        let all = [channel("a", group: "News"), channel("b", group: "Sports")]
        let lineup = lineup(all)
        XCTAssertEqual(lineup.channels(in: "Gone"), all)
        // Favourites with none left is no tab either.
        XCTAssertEqual(lineup.channels(in: LiveChannelLineup.favouritesTab), all)
    }

    func test_sourceFilter_limitsChannels() {
        let all = [channel("a", source: "s1"), channel("b", source: "s2")]
        let sources = [source("s1", "One"), source("s2", "Two")]
        XCTAssertEqual(lineup(all, sources: sources, filter: "s2").channels(in: nil).map(\.id), ["b"])
        // Unfiltered with two sources: a tab per source, which selects its channels.
        let combined = lineup(all, sources: sources)
        XCTAssertEqual(combined.groupTitles, ["One", "Two"])
        XCTAssertEqual(combined.channels(in: "Two").map(\.id), ["b"])
        // A filtered lineup has no source tabs.
        XCTAssertEqual(lineup(all, sources: sources, filter: "s1").groupTitles, [])
    }

    private func program(_ channel: String, _ start: TimeInterval, _ end: TimeInterval,
                         movie: Bool = false, category: String? = nil) -> UnifiedProgram {
        UnifiedProgram(id: "\(channel):\(start)", channelId: channel, title: "t",
                       startTime: Date(timeIntervalSince1970: start), endTime: Date(timeIntervalSince1970: end),
                       category: category, isMovie: movie)
    }

    func test_moviesNow_followsTheProgrammeOnNow() {
        let epg = [
            "a": [program("a", 0, 100, movie: true), program("a", 100, 200)],
            "b": [program("b", 0, 100), program("b", 100, 200, movie: true)],
            "c": [program("c", 0, 200, category: "Movie")],
            "d": [program("d", 0, 200)],
        ]
        XCTAssertEqual(LiveChannelLineup.channelsAiringMovies(epg, at: Date(timeIntervalSince1970: 50)), ["a", "c"])
        XCTAssertEqual(LiveChannelLineup.channelsAiringMovies(epg, at: Date(timeIntervalSince1970: 150)), ["b", "c"])
        XCTAssertEqual(LiveChannelLineup.channelsAiringMovies(epg, at: Date(timeIntervalSince1970: 300)), [])
    }

    func test_moviesNowTab_afterFavourites_onlyWhenSomethingAirs() {
        let a = channel("a", group: "Film")
        let b = channel("b", group: "News")
        let withMovie = LiveChannelLineup(channels: [a, b], sources: [], sourceIdFilter: nil,
                                          favorites: { _ in [b] }, moviesNow: ["b"])
        XCTAssertEqual(withMovie.groupTitles,
                       [LiveChannelLineup.favouritesTab, LiveChannelLineup.moviesNowTab, "Film", "News"])
        XCTAssertEqual(withMovie.channels(in: LiveChannelLineup.moviesNowTab).map(\.id), ["b"])
        // The source's own "Film" group stays its own tab.
        XCTAssertEqual(withMovie.channels(in: "Film").map(\.id), ["a"])
        // A film on a channel outside the source filter is no tab.
        let none = LiveChannelLineup(channels: [a, b], sources: [], sourceIdFilter: nil,
                                     favorites: { _ in [] }, moviesNow: ["gone"])
        XCTAssertEqual(none.groupTitles, ["Film", "News"])
    }
}
