// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

import XCTest
@testable import Rivulet

final class VideoFormatLabelTests: XCTestCase {
    private func text(_ source: VideoFormatLabel.Source, dv: DolbyVisionPlayback? = nil,
                      toneMap: String? = nil, on: Bool = false, p5: Bool = false) -> String {
        VideoFormatLabel.text(source: source, dolbyVisionPlayback: dv, toneMapSummary: toneMap, toneMapSettingOn: on,
                              convertsProfile5: p5)
    }

    func testPlainFormats() {
        XCTAssertEqual(text(.hdr10), "HDR10")
        XCTAssertEqual(text(.hdr10Plus), "HDR10+")
        XCTAssertEqual(text(.hlg), "HLG")
        XCTAssertEqual(text(.sdr), "SDR")
    }

    func testDolbyVisionRoutes() {
        XCTAssertEqual(text(.dolbyVision), "Dolby Vision")
        XCTAssertEqual(text(.dolbyVision, dv: .dolbyVision), "Dolby Vision")
        XCTAssertEqual(text(.dolbyVision, dv: .dualLayer), "Dolby Vision, Dual Layer (FEL)")
        XCTAssertEqual(text(.dolbyVision, dv: .convertedTo81), "Dolby Vision, Profile 8.1 (converted)")
    }

    func testDolbyVisionShownAsHDR10() {
        XCTAssertEqual(text(.dolbyVision, dv: .hdr10BaseLayer), "HDR10 base layer")
        XCTAssertEqual(text(.dolbyVision, dv: .hdr10BaseLayer, toneMap: "4000 to 1000 nit", on: true),
                       "Dolby Vision to HDR10 base layer, tone mapped 4000 to 1000 nit")
    }

    func testToneMapped() {
        XCTAssertEqual(text(.hdr10, toneMap: "4000 to 1000 nit", on: true), "HDR10, tone mapped 4000 to 1000 nit")
    }

    func testToneMapStopped() {
        XCTAssertEqual(text(.hdr10, toneMap: String(localized: "Stopped"), on: true), "HDR10, tone mapping stopped")
    }

    func testProfile5ConvertedAndToneMapped() {
        XCTAssertEqual(text(.dolbyVision, toneMap: "4000 to 1000 nit", on: true, p5: true),
                       "Dolby Vision Profile 5 to HDR10, tone mapped 4000 to 1000 nit")
    }

    func testProfile5ConvertedWithoutToneMap() {
        XCTAssertEqual(text(.dolbyVision, on: true, p5: true), "Dolby Vision Profile 5 to HDR10")
    }

    func testProfile5ToneMapStopped() {
        XCTAssertEqual(text(.dolbyVision, toneMap: String(localized: "Stopped"), on: true, p5: true),
                       "Dolby Vision Profile 5 to HDR10, tone mapping stopped")
    }

    func testSettingOnButNotRunning() {
        XCTAssertEqual(text(.hdr10, on: true), "HDR10, tone mapping not applied")
        XCTAssertEqual(text(.hlg, on: false), "HLG")
    }
}
