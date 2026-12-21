// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import Foundation

/// How a Dolby Vision Profile 8.x title plays on a TV that cannot do Dolby Vision (Settings >
/// Playback > Home Theater > Dolby Vision Profile 8 on HDR10 TV, tvOS only). Own Conversion (the default)
/// lets the engine tone map the HDR10-compatible base layer to the target peak itself; Apple Dolby Vision
/// leaves it to Apple's decoder. Per device, never synced: it depends on the TV. Applies from the next title.
enum DolbyVisionProfile8Mode: String, CaseIterable {
    case ownConversion
    case apple

    static let key = "dolbyVisionProfile8Mode"

    var title: String {
        switch self {
        case .ownConversion: String(localized: "Own Conversion")
        case .apple: String(localized: "Apple Dolby Vision")
        }
    }

    struct HostValues: Equatable {
        /// Whether the engine handles Profile 8.x itself (`VideoProcessingOptions.convertsDolbyVisionProfile8`).
        var converts: Bool
    }

    func hostValues() -> HostValues {
        HostValues(converts: self == .ownConversion)
    }

    static func current(defaults: UserDefaults = .standard) -> DolbyVisionProfile8Mode {
        defaults.string(forKey: key).flatMap(DolbyVisionProfile8Mode.init(rawValue:)) ?? .ownConversion
    }
}
