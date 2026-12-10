// SPDX-License-Identifier: PolyForm-Noncommercial-1.0.0
// Copyright (C) 2025-2026 Bain Gurley

//
//  EPGText.swift
//  Rivulet
//
//  Guide text as feeds really send it.
//

import Foundation

nonisolated enum EPGText {
    /// A programme description with a typed-out `\n` (a backslash and an n, as
    /// some XMLTV feeds write it) turned into a line break, a typed-out `\t`
    /// into a space, and the ends trimmed. nil when nothing is left.
    static func description(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let cleaned = raw
            .replacingOccurrences(of: "\\r\\n", with: "\n")
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\t", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.isEmpty ? nil : cleaned
    }
}
