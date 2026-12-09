// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import Foundation

/// How Dolby Vision titles reach a TV that takes HDR10 but not Dolby Vision. Per device, never synced:
/// it depends on the TV. Applies from the next title. tvOS only.
enum DolbyVisionHDR10TVMode: String, CaseIterable {
    /// This app converts Profile 5 and plays the HDR10 base layer of Profile 7 and 8.1. The default.
    case ownConversion
    /// Apple's Dolby Vision composer for every profile.
    case apple
    /// As `apple`, but a source with HDR10+ keeps its base layer and HDR10+.
    case appleHDR10PlusFirst

    static let key = "dolbyVisionHDR10TVMode"

    var title: String {
        switch self {
        case .ownConversion: String(localized: "Own Conversion")
        case .apple: String(localized: "Apple Dolby Vision")
        case .appleHDR10PlusFirst: String(localized: "Apple, HDR10+ First")
        }
    }

    /// The engine's load fields as plain values, so the mapping tests without the engine.
    struct HostValues: Equatable {
        var forcesAppleDolbyVision: Bool
        var prefersHDR10Plus: Bool
        var convertsProfile5: Bool
    }

    var hostValues: HostValues {
        switch self {
        case .ownConversion: HostValues(forcesAppleDolbyVision: false, prefersHDR10Plus: false, convertsProfile5: true)
        case .apple: HostValues(forcesAppleDolbyVision: true, prefersHDR10Plus: false, convertsProfile5: false)
        case .appleHDR10PlusFirst: HostValues(forcesAppleDolbyVision: true, prefersHDR10Plus: true, convertsProfile5: false)
        }
    }

    /// The next mode in the settings cycle.
    var next: DolbyVisionHDR10TVMode {
        let all = Self.allCases
        return all[(all.firstIndex(of: self)! + 1) % all.count]
    }

    static func current(defaults: UserDefaults = .standard) -> DolbyVisionHDR10TVMode {
        defaults.string(forKey: key).flatMap(DolbyVisionHDR10TVMode.init(rawValue:)) ?? .ownConversion
    }
}
