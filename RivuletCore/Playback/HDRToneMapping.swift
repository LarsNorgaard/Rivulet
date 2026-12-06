// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import Foundation

/// HDR tone mapping to a chosen peak brightness. Per device, never synced: it depends on the TV.
/// Applies from the next title. The stored value is the target in nits; absent or 0 is off.
enum HDRToneMapping {
    static let key = "hdrToneMapTargetNits"

    /// The peak brightnesses the setting offers, in nits.
    static let allowedNits = [1000, 1500, 2000]

    /// The saved target in nits, or nil when off. A stored value that isn't offered counts as off.
    static func targetNits(defaults: UserDefaults = .standard) -> Double? {
        let stored = defaults.integer(forKey: key)
        return allowedNits.contains(stored) ? Double(stored) : nil
    }

    /// The label for a stored value.
    static func title(nits: Int) -> String {
        allowedNits.contains(nits) ? String(localized: "\(nits) nit") : String(localized: "Off")
    }

    /// The value after `nits` when the row cycles: Off, then each target, then Off again.
    static func nextNits(after nits: Int) -> Int {
        guard let i = allowedNits.firstIndex(of: nits) else { return allowedNits[0] }
        return i + 1 < allowedNits.count ? allowedNits[i + 1] : 0
    }
}
