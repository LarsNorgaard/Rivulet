// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  LiveTVContainerView.swift
//  Rivulet
//
//  Container view that switches between the Guide, What's On and Now layouts
//  based on user settings
//

import SwiftUI

// MARK: - Live TV Layout Option

/// Raw values are what `liveTVLayout` stores, so they never change; a saved
/// "Channels" (a retired layout) falls back to the default.
enum LiveTVLayout: String, CaseIterable, CustomStringConvertible {
    case guide = "Guide"
    /// Shelves of live cards, after the Apple TV app (UIKit).
    case browse = "Browse"
    /// A grid of every channel with what is on now, after the Guide and Search tabs (UIKit).
    case now = "Now"

    var description: String {
        switch self {
        case .guide: return String(localized: "Guide")
        case .browse: return String(localized: "What's On")
        case .now: return String(localized: "live.layout.now", defaultValue: "Now")
        }
    }

    /// With nothing saved, or a saved layout that no longer exists.
    static let fallback: LiveTVLayout = .now
}

// MARK: - Migration

/// Moves a device that already chose a layout onto the Now grid, once. After
/// that the choice is the user's again. The flag is device-local on purpose
/// (not in `SyncCatalog`): every Apple TV migrates on its own first launch.
enum LiveTVLayoutMigration {
    static let doneKey = "liveTVLayoutNowMigrated"
    private static let layoutKey = "liveTVLayout"

    /// Sets liveTVLayout to "Now" once per device; returns whether it changed anything.
    @discardableResult
    static func run(defaults: UserDefaults) -> Bool {
        guard !defaults.bool(forKey: doneKey) else { return false }
        defaults.set(true, forKey: doneKey)
        // Nothing saved: the default is already Now.
        guard let saved = defaults.string(forKey: layoutKey), saved != LiveTVLayout.now.rawValue else { return false }
        defaults.set(LiveTVLayout.now.rawValue, forKey: layoutKey)
        return true
    }
}

// MARK: - Live TV Container View

struct LiveTVContainerView: View {
    /// Optional source ID to filter channels. nil = show all sources.
    var sourceIdFilter: String?

    @AppStorage("liveTVLayout") private var liveTVLayoutRaw = LiveTVLayout.fallback.rawValue
    @StateObject private var dataStore = LiveTVDataStore.shared

    private var layout: LiveTVLayout {
        LiveTVLayout(rawValue: liveTVLayoutRaw) ?? .fallback
    }

    var body: some View {
        Group {
            switch layout {
            case .guide:
                GuideLayoutView(sourceIdFilter: sourceIdFilter)
            case .browse:
                LiveBrowseBridge(sourceIdFilter: sourceIdFilter)
                    .ignoresSafeArea()
                    .id(sourceIdFilter ?? "all")
            case .now:
                LiveNowBridge(sourceIdFilter: sourceIdFilter)
                    .ignoresSafeArea()
                    .id(sourceIdFilter ?? "all")
            }
        }
        .task {
            // Elevate EPG loading priority when user visits Live TV
            await dataStore.elevatePreloadPriority()
            // ...and re-fetch when what we already have has gone stale (older
            // than 30 minutes, or a window that no longer covers now). Both
            // layouts below only load when their data is EMPTY, so without
            // this a returning visit keeps showing an outdated — or
            // entirely past-dated, hence blank — grid.
            await dataStore.refreshIfStale()
        }
    }
}

/// Hosts the UIKit Browse layout. `.id` on the source rebuilds it when the
/// sidebar switches Live TV sources.
private struct LiveBrowseBridge: UIViewControllerRepresentable {
    let sourceIdFilter: String?

    func makeUIViewController(context: Context) -> LiveBrowseViewController {
        LiveBrowseViewController(sourceIdFilter: sourceIdFilter)
    }

    func updateUIViewController(_ uiViewController: LiveBrowseViewController, context: Context) {}
}

/// Hosts the UIKit Now layout. The guide tab is the SwiftUI guide, built here
/// so the UIKit container needs no SwiftUI import.
private struct LiveNowBridge: UIViewControllerRepresentable {
    let sourceIdFilter: String?

    func makeUIViewController(context: Context) -> LiveNowContainerViewController {
        let filter = sourceIdFilter
        return LiveNowContainerViewController(sourceIdFilter: filter) {
            UIHostingController(rootView: GuideLayoutView(sourceIdFilter: filter))
        }
    }

    func updateUIViewController(_ uiViewController: LiveNowContainerViewController, context: Context) {}
}

#Preview {
    LiveTVContainerView()
}
