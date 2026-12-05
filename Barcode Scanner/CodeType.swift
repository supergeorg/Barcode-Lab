//
//  CodeType.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 07.11.25.
//

import Foundation
import Vision

/// Every barcode symbology the scanner can be configured to read.
///
/// The raw value is the stable key used for persisting the user's selection,
/// so it must not change once shipped.
nonisolated enum CodeType: String, CaseIterable, Identifiable, Hashable, Sendable {
    case aztec
    case codabar
    case code39
    case code39Checksum
    case code39FullASCII
    case code39FullASCIIChecksum
    case code93
    case code93i
    case code128
    case dataMatrix
    case ean8
    case ean13
    case gs1DataBar
    case gs1DataBarExpanded
    case gs1DataBarLimited
    case i2of5
    case i2of5Checksum
    case itf14
    case microPDF417
    case microQR
    case msiPlessey
    case pdf417
    case qr
    case upce

    var id: String { rawValue }

    var name: String {
        switch self {
        case .aztec: "Aztec Code"
        case .codabar: "Codabar"
        case .code39: "Code 39"
        case .code39Checksum: "Code 39 Checksum"
        case .code39FullASCII: "Code 39 Full ASCII"
        case .code39FullASCIIChecksum: "Code 39 Full ASCII Checksum"
        case .code93: "Code 93"
        case .code93i: "Code 93i"
        case .code128: "Code 128"
        case .dataMatrix: "Data Matrix"
        case .ean8: "EAN-8"
        case .ean13: "EAN-13"
        case .gs1DataBar: "GS1 DataBar"
        case .gs1DataBarExpanded: "GS1 DataBar Expanded"
        case .gs1DataBarLimited: "GS1 DataBar Limited"
        case .i2of5: "Interleaved 2 of 5"
        case .i2of5Checksum: "Interleaved 2 of 5 Checksum"
        case .itf14: "ITF-14"
        case .microPDF417: "MicroPDF417"
        case .microQR: "Micro QR"
        case .msiPlessey: "Modified Plessey"
        case .pdf417: "PDF417"
        case .qr: "QR Code"
        case .upce: "UPC-E"
        }
    }

    var symbology: VNBarcodeSymbology {
        switch self {
        case .aztec: .aztec
        case .codabar: .codabar
        case .code39: .code39
        case .code39Checksum: .code39Checksum
        case .code39FullASCII: .code39FullASCII
        case .code39FullASCIIChecksum: .code39FullASCIIChecksum
        case .code93: .code93
        case .code93i: .code93i
        case .code128: .code128
        case .dataMatrix: .dataMatrix
        case .ean8: .ean8
        case .ean13: .ean13
        case .gs1DataBar: .gs1DataBar
        case .gs1DataBarExpanded: .gs1DataBarExpanded
        case .gs1DataBarLimited: .gs1DataBarLimited
        case .i2of5: .i2of5
        case .i2of5Checksum: .i2of5Checksum
        case .itf14: .itf14
        case .microPDF417: .microPDF417
        case .microQR: .microQR
        case .msiPlessey: .msiPlessey
        case .pdf417: .pdf417
        case .qr: .qr
        case .upce: .upce
        }
    }

    var category: Category {
        switch self {
        case .ean13, .ean8, .upce, .code128: .retail
        case .code39, .code39Checksum, .code39FullASCII, .code39FullASCIIChecksum, .code93, .code93i, .codabar: .code39Family
        case .qr, .microQR, .aztec, .dataMatrix, .pdf417, .microPDF417: .twoDimensional
        case .gs1DataBar, .gs1DataBarExpanded, .gs1DataBarLimited: .gs1
        case .i2of5, .i2of5Checksum, .itf14, .msiPlessey: .industrial
        }
    }

    var isTwoDimensional: Bool { category == .twoDimensional }

    init?(symbology: VNBarcodeSymbology) {
        guard let match = CodeType.allCases.first(where: { $0.symbology == symbology }) else { return nil }
        self = match
    }

    nonisolated enum Category: String, CaseIterable, Identifiable, Sendable {
        case retail
        case code39Family
        case twoDimensional
        case gs1
        case industrial

        var id: String { rawValue }

        var title: String {
            switch self {
            case .retail: String(localized: "Retail barcodes")
            case .code39Family: String(localized: "Code 39 / Code 93 / Codabar family")
            case .twoDimensional: String(localized: "2D codes")
            case .gs1: String(localized: "GS1 family")
            case .industrial: String(localized: "Industrial codes")
            }
        }

        var codeTypes: [CodeType] { CodeType.allCases.filter { $0.category == self } }
    }
}

/// Persists which code types the scanner looks for.
///
/// Only the *disabled* types are stored, so any symbology added in a future
/// version is enabled by default.
nonisolated enum ScannerSettings {
    static let disabledCodeTypesKey = "disabledCodeTypes"

    static func decode(_ stored: String) -> Set<CodeType> {
        Set(stored.split(separator: ",").compactMap { CodeType(rawValue: String($0)) })
    }

    static func encode(_ codeTypes: Set<CodeType>) -> String {
        codeTypes.map(\.rawValue).sorted().joined(separator: ",")
    }

    /// The enabled code types, limited to the ones Vision supports on this device.
    static func enabledCodeTypes(disabled: Set<CodeType>) -> [CodeType] {
        let supported = supportedSymbologies
        return CodeType.allCases.filter { !disabled.contains($0) && supported.contains($0.symbology) }
    }

    static let supportedSymbologies: Set<VNBarcodeSymbology> = {
        let request = VNDetectBarcodesRequest()
        return Set((try? request.supportedSymbologies()) ?? CodeType.allCases.map(\.symbology))
    }()

    /// Looks up the device's capabilities in the background, so the Scan tab's
    /// first appearance doesn't wait on Vision or AVFoundation.
    @concurrent
    static func warmUp() async {
        _ = supportedSymbologies
        _ = Torch.isAvailable
    }
}
