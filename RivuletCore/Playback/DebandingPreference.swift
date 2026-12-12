// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import Foundation

/// Settings > Playback > Debanding: one on/off switch, on by default. Stored as a Bool under `key`; the
/// players map it to the engine's load fields through `hostValues`. The in-session rail button is separate.
enum DebandingPreference {
    static let key = "debanding.enabled"

    /// The engine's load fields as plain values, so the mapping tests without the engine.
    struct HostValues: Equatable {
        /// Smooth SDR video, but only files whose bitrate is low for their codec (the engine's `.lowBitrate`).
        var sdrLowBitrate: Bool
        /// Smooth every HDR source the engine can (the engine's `debandsHDR`).
        var hdr: Bool
    }

    /// The saved choice; on when unset.
    static func isOn(defaults: UserDefaults = .standard) -> Bool {
        defaults.object(forKey: key) as? Bool ?? true
    }

    static func hostValues(isOn: Bool) -> HostValues {
        HostValues(sdrLowBitrate: isOn, hdr: isOn)
    }

    static func hostValues(defaults: UserDefaults = .standard) -> HostValues {
        hostValues(isOn: isOn(defaults: defaults))
    }
}
