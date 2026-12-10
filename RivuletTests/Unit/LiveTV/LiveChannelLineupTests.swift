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
}
