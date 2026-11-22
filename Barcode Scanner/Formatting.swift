//
//  Formatting.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 22.11.26.
//

import Foundation

/// Locale-aware number formatting for values shown inside translated strings.
///
/// Keeping numbers out of the string catalog keys means translators never touch
/// digits or percent signs, and each language gets its own number format
/// (for example "23 %" in German, "%23" in Turkish, "٢٣٪" in Arabic).
extension Int {
    /// The value as a whole percentage, such as "7%" or "7 %".
    nonisolated var percentText: String {
        (Double(self) / 100).formatted(.percent.precision(.fractionLength(0)))
    }

    /// An exact byte count, such as "1,024 bytes" or "1.024 Byte".
    nonisolated var byteCountText: String {
        Int64(self).formatted(.byteCount(style: .file, allowedUnits: .bytes, spellsOutZero: false))
    }
}
