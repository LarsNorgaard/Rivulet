// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  LiveChannelLineup.swift
//  RivuletCore
//
//  The guide's channel list and category tabs without any SwiftUI state, so
//  the Now grid shows the same groups, in the same order, as the guide.
//

import Foundation

struct LiveChannelLineup {
    /// Tab title for favourites: Rivulet's, from any source, then the source's
    /// own (Plex account favourites). Not a `groupTitle`: a favourite keeps
    /// its tuner group too, and this tab sorts by the order the user arranged
    /// rather than by channel number.
    nonisolated static let favouritesTab = String(localized: "Favorites")

    /// Tab title for the channels airing a film right now. Not "Movies": a
    /// source may already have a group by that name (Tvheadend's "Film" tag),
    /// and this tab follows the guide, not the channel's group.
    nonisolated static let moviesNowTab = String(localized: "Movies Now")

    /// Tabs that lead the bar regardless of source order, in this order. A list
    /// the user curated outranks a source's own grouping — burying "Favourites"
    /// under F is the kind of correctness that reads as a bug.
    private nonisolated static let pinnedGroups = [favouritesTab]

    /// Channels for the current source, before category filtering.
    let sourceChannels: [UnifiedChannel]

    /// Category tabs: Favorites, then each source by name (#377),
    /// then group titles in the source's own order (#568). Groups come from an M3U's
    /// `group-title` and, for Plex, the DVR's tuner name. A source wins a name
    /// it shares with a group.
    let groupTitles: [String]

    /// Source tabs, by name, for a combined guide of two or more sources.
    /// Sources that share a name share a tab.
    private let sourceTabs: [String: Set<String>]

    /// The favourites among `sourceChannels`, in the user's order.
    private let favouriteChannels: [UnifiedChannel]

    /// Channels whose current programme is a film (`channelsAiringMovies`).
    private let moviesNow: Set<String>

    init(channels: [UnifiedChannel], sources: [LiveTVDataStore.LiveTVSourceInfo], sourceIdFilter: String?,
         favorites: ([UnifiedChannel]) -> [UnifiedChannel], moviesNow: Set<String> = []) {
        let sourceChannels: [UnifiedChannel]
        if let sourceId = sourceIdFilter {
            sourceChannels = channels.filter { $0.sourceId == sourceId }
        } else {
            sourceChannels = channels
        }

        var sourceTabs: [String: Set<String>] = [:]
        if sourceIdFilter == nil {
            let present = Set(channels.map(\.sourceId))
            let tabs = sources
                .filter { present.contains($0.id) }
                .reduce(into: [String: Set<String>]()) { $0[$1.displayName, default: []].insert($1.id) }
            sourceTabs = tabs.count > 1 ? tabs : [:]
        }

        let favouriteChannels = favorites(sourceChannels)
        self.sourceChannels = sourceChannels
        self.sourceTabs = sourceTabs
        self.favouriteChannels = favouriteChannels
        let moviesNow = moviesNow.intersection(sourceChannels.map(\.id))
        self.moviesNow = moviesNow
        var titles = Self.tabTitles(
            groups: LiveGroupOrder.titles(in: sourceChannels, sourceOrder: sources.map(\.id)),
            sourceNames: sources.map(\.displayName).filter { sourceTabs[$0] != nil },
            // Offered only when there are favourites, so no empty tab.
            hasFavorites: !favouriteChannels.isEmpty)
        // Right after Favorites, and only while some channel airs a film, so no empty tab.
        titles.removeAll { $0 == Self.moviesNowTab }
        if !moviesNow.isEmpty {
            titles.insert(Self.moviesNowTab, at: titles.first == Self.favouritesTab ? 1 : 0)
        }
        self.groupTitles = titles
    }

    /// Channels whose programme at `now` is a film. A programme ending, or a
    /// film starting, changes the answer, so callers ask again each minute.
    nonisolated static func channelsAiringMovies(_ epg: [String: [UnifiedProgram]], at now: Date) -> Set<String> {
        var ids = Set<String>()
        for (channelId, programs) in epg {
            // Sorted by start: the first one still running is the one on now.
            if let current = programs.first(where: { $0.endTime > now }), current.startTime <= now,
               current.isFilm {
                ids.insert(channelId)
            }
        }
        return ids
    }

    nonisolated static func tabTitles(groups: [String], sourceNames: [String], hasFavorites: Bool) -> [String] {
        var seen: Set<String> = []
        let sources = sourceNames.filter { seen.insert($0).inserted }
        let named = Set(groups.filter { !$0.isEmpty })
        let pinned = pinnedGroups.filter { hasFavorites || named.contains($0) }
        var restSeen: Set<String> = []
        let rest = groups.filter {
            !$0.isEmpty && !sources.contains($0) && !pinned.contains($0) && restSeen.insert($0).inserted
        }
        return pinned + sources.filter { !pinned.contains($0) } + rest
    }

    /// Channels in a category tab: source-filtered, then category-filtered.
    /// nil is All Channels.
    func channels(in group: String?) -> [UnifiedChannel] {
        // A tab whose channels vanished on a refresh (favourites are best
        // effort, and a lineup can change) falls back to everything. Filtering
        // to nothing would replace the grid AND its tab bar with a spinner and
        // leave no way to pick another tab.
        guard let group, groupTitles.contains(group) else { return sourceChannels }

        // Favourites is a view over the flags, not a group match, and it keeps
        // the user's arrangement instead of the merged channel-number sort
        // every other tab inherits.
        if group == Self.favouritesTab {
            return favouriteChannels
        }
        if group == Self.moviesNowTab {
            return sourceChannels.filter { moviesNow.contains($0.id) }
        }
        if let ids = sourceTabs[group] {
            return sourceChannels.filter { ids.contains($0.sourceId) }
        }

        return sourceChannels.filter {
            $0.groupTitle?.trimmingCharacters(in: .whitespacesAndNewlines) == group
        }
    }
}

extension UnifiedProgram {
    /// A film: flagged by the source (Tvheadend's genre 0x10, Jellyfin and
    /// Emby's IsMovie) or so named by the guide's category.
    nonisolated var isFilm: Bool { isMovie || LiveGenre.from(category) == .movies }
}
