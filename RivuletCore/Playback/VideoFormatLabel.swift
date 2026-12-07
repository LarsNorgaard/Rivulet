// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import Foundation

/// The one line shown when a film starts, saying how the picture is being shown:
/// the source's HDR kind, how Dolby Vision reaches the screen, and whether tone mapping runs.
enum VideoFormatLabel {
    /// Per device, never synced. On by default: read it with `SettingsStore.bool(_, default: true)`.
    static let settingKey = "showVideoFormatOnStart"

    /// The picture's kind as the engine read it from the file.
    enum Source: Equatable {
        case dolbyVision, hdr10, hdr10Plus, hlg, sdr
    }

    /// `toneMapSummary` is the engine's running tone map ("4000 to 1000 nit", or "Stopped"), nil when it
    /// never ran. `toneMapSettingOn` is the user's HDR Tone Mapping setting. `convertsProfile5` is true when
    /// the engine plays Dolby Vision Profile 5 as HDR10 through its own conversion.
    static func text(source: Source, dolbyVisionPlayback: DolbyVisionPlayback?,
                     toneMapSummary: String?, toneMapSettingOn: Bool, convertsProfile5: Bool = false) -> String {
        let toneMapped = toneMapSummary != nil
        let base = convertsProfile5
            ? String(localized: "Dolby Vision Profile 5 to HDR10")
            : baseText(source: source, dolbyVisionPlayback: dolbyVisionPlayback, toneMapped: toneMapped)
        if let summary = toneMapSummary {
            if summary == String(localized: "Stopped") {
                return String(localized: "\(base), tone mapping stopped")
            }
            return String(localized: "\(base), tone mapped \(summary)")
        }
        if convertsProfile5 { return base }
        return toneMapSettingOn ? String(localized: "\(base), tone mapping not applied") : base
    }

    private static func baseText(source: Source, dolbyVisionPlayback: DolbyVisionPlayback?, toneMapped: Bool) -> String {
        switch source {
        case .hdr10: return "HDR10"
        case .hdr10Plus: return "HDR10+"
        case .hlg: return "HLG"
        case .sdr: return "SDR"
        case .dolbyVision:
            switch dolbyVisionPlayback {
            case .none, .dolbyVision?, .dolbyVisionUnconfirmed?, .sdr?:
                return dolbyVisionPlayback?.title ?? "Dolby Vision"
            case .hdr10BaseLayer?:
                return toneMapped ? String(localized: "Dolby Vision to HDR10 base layer") : String(localized: "HDR10 base layer")
            case .dualLayer?, .convertedTo81?, .convertedTo81Unconfirmed?:
                return String(localized: "Dolby Vision, \(dolbyVisionPlayback?.title ?? "")")
            }
        }
    }
}
