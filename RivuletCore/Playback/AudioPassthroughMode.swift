// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import Foundation

/// Whether the soundtrack goes to the receiver undecoded (bitstream passthrough), so the
/// receiver decodes it and shows the real format. Per device, never synced: it depends on what
/// sits behind the Apple TV's HDMI port. Applies from the next title. tvOS only: the engine's
/// passthrough exists only there.
enum AudioPassthroughMode: String, CaseIterable {
    /// The Apple TV decodes every track, as before. The default.
    case off
    /// Dolby Digital, Dolby Digital Plus (Atmos included) and DTS (as its core) go undecoded.
    case standard
    /// Adds Dolby TrueHD (Atmos included) and DTS-HD MA / DTS:X whole, for an AV receiver on
    /// the Apple TV's own HDMI output.
    case lossless

    static let key = "audioPassthroughMode"

    var title: String {
        switch self {
        case .off: String(localized: "Off")
        case .standard: String(localized: "Dolby Digital and DTS")
        case .lossless: String(localized: "All Formats")
        }
    }

    /// The engine's load fields as plain values, so the mapping tests without the engine.
    struct HostValues: Equatable {
        var passthrough: Bool
        var lossless: Bool
    }

    /// A live load always decodes in the engine; it is kept off here too so the log stays plain.
    func hostValues(isLive: Bool) -> HostValues {
        guard !isLive else { return HostValues(passthrough: false, lossless: false) }
        switch self {
        case .off: return HostValues(passthrough: false, lossless: false)
        case .standard: return HostValues(passthrough: true, lossless: false)
        case .lossless: return HostValues(passthrough: true, lossless: true)
        }
    }

    static func current(defaults: UserDefaults = .standard) -> AudioPassthroughMode {
        defaults.string(forKey: key).flatMap(AudioPassthroughMode.init(rawValue:)) ?? .off
    }
}
