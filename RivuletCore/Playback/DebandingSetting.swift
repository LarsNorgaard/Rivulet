// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import Foundation

/// Settings > Playback > Debanding: which SDR video the engine smooths. Stored as the raw value under
/// `key`; the player maps it to the engine's `DebandMode`.
enum DebandingSetting: String, CaseIterable {
    case off
    /// Only files whose bitrate is low for their codec. The default.
    case lowBitrate
    case always

    static let key = "debanding"

    var title: String {
        switch self {
        case .off: String(localized: "Off")
        case .lowBitrate: String(localized: "Automatic (Low Bitrate)")
        case .always: String(localized: "Always")
        }
    }

    /// The saved choice; `.lowBitrate` when unset or unreadable.
    static func current(defaults: UserDefaults = .standard) -> DebandingSetting {
        defaults.string(forKey: key).flatMap(DebandingSetting.init(rawValue:)) ?? .lowBitrate
    }
}
