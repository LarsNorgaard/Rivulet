// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import Foundation

/// The display peak Dual Layer tone maps Profile 7 FEL to on an HDR10-only TV (FEL-to-HDR10):
/// the engine's `VideoProcessingOptions.targetPeakNits` for that load. Per device, never synced:
/// it depends on the TV. Applies from the next title.
enum FELToneMapTargetPeak {
    static let key = "felToneMapTargetPeakNits"
    /// A 1000-nit target leaves masters at or below it untouched (they take the no-curve handoff).
    static let defaultNits = 1000
    static let choices = [600, 800, 1000, 1200, 1500, 2000, 4000]

    /// The saved choice, snapped to the nearest listed peak.
    static func current(defaults: UserDefaults = .standard) -> Int {
        let stored = defaults.object(forKey: key) as? Int ?? defaultNits
        return choices.min(by: { abs($0 - stored) < abs($1 - stored) }) ?? defaultNits
    }

    static func label(_ nits: Int) -> String { "\(nits) nits" }
}
