// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import Foundation

/// How a Dolby Vision Profile 5 title plays on a TV that cannot do Dolby Vision (Settings >
/// Playback > Home Theater > Dolby Vision på HDR10 TV, tvOS only). Own Conversion (the default) lets the
/// engine reconstruct Profile 5 as HDR10 itself; Apple Dolby Vision leaves it to Apple's decoder. Per
/// device, never synced: it depends on the TV. Applies from the next title.
enum DolbyVisionProfile5Mode: String, CaseIterable {
    case ownConversion
    case apple

    static let key = "dolbyVisionProfile5Mode"

    var title: String {
        switch self {
        case .ownConversion: String(localized: "Egen konvertering")
        case .apple: String(localized: "Apple Dolby Vision")
        }
    }

    struct HostValues: Equatable {
        /// Whether the engine converts Profile 5 itself (`VideoProcessingOptions.convertsDolbyVisionProfile5`).
        var converts: Bool
    }

    func hostValues() -> HostValues {
        HostValues(converts: self == .ownConversion)
    }

    static func current(defaults: UserDefaults = .standard) -> DolbyVisionProfile5Mode {
        defaults.string(forKey: key).flatMap(DolbyVisionProfile5Mode.init(rawValue:)) ?? .ownConversion
    }
}
