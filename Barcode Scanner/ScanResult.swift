//
//  ScanResult.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 22.11.26.
//

import CoreImage
import Foundation
import Vision

/// Everything the device can tell about a scanned barcode, without any network access.
struct ScanResult: Identifiable, Sendable {
    struct Detail: Identifiable, Hashable, Sendable {
        var label: String
        var value: String
        var id: String { label }
    }

    let id = UUID()
    var payload: String?
    var payloadData: Data?
    var symbology: VNBarcodeSymbology
    var confidence: Float
    var isGS1: Bool
    var isColorInverted: Bool
    var supplementalPayload: String?
    var supplementalCompositeType: String?
    /// Structural information read from the symbol itself (QR version, Aztec layers, …).
    var structure: [Detail]

    var codeType: CodeType? { CodeType(symbology: symbology) }
    var typeName: String { codeType?.name ?? symbology.rawValue }

    /// The payload bytes formatted as hex, 16 bytes per line.
    var hexDump: String? { payloadData.flatMap(Self.hexDump(of:)) }

    /// Formats bytes as uppercase hex pairs, 16 per line, or nil when there are none.
    static func hexDump(of data: Data) -> String? {
        guard !data.isEmpty else { return nil }
        let bytes = Array(data)
        return stride(from: 0, to: bytes.count, by: 16).map { start in
            bytes[start..<min(start + 16, bytes.count)].map { String(format: "%02X", $0) }.joined(separator: " ")
        }.joined(separator: "\n")
    }

    static func structure(of descriptor: CIBarcodeDescriptor?) -> [Detail] {
        switch descriptor {
        case let qr as CIQRCodeDescriptor:
            return [
                Detail(label: String(localized: "Version"), value: qr.symbolVersion.formatted()),
                Detail(label: String(localized: "Size in modules"), value: moduleSize(rows: 17 + 4 * qr.symbolVersion, columns: 17 + 4 * qr.symbolVersion)),
                Detail(label: String(localized: "Error correction"), value: describe(qr.errorCorrectionLevel)),
                Detail(label: String(localized: "Mask pattern"), value: qr.maskPattern.formatted()),
                Detail(label: String(localized: "Encoded bytes"), value: qr.errorCorrectedPayload.count.formatted()),
            ]
        case let aztec as CIAztecCodeDescriptor:
            return [
                Detail(label: String(localized: "Format"), value: aztec.isCompact ? String(localized: "Compact") : String(localized: "Full-range")),
                Detail(label: String(localized: "Layers"), value: aztec.layerCount.formatted()),
                Detail(label: String(localized: "Data codewords"), value: aztec.dataCodewordCount.formatted()),
                Detail(label: String(localized: "Encoded bytes"), value: aztec.errorCorrectedPayload.count.formatted()),
            ]
        case let pdf as CIPDF417CodeDescriptor:
            return [
                Detail(label: String(localized: "Format"), value: pdf.isCompact ? String(localized: "Compact (truncated)") : String(localized: "Standard")),
                Detail(label: String(localized: "Rows"), value: pdf.rowCount.formatted()),
                Detail(label: String(localized: "Data columns"), value: pdf.columnCount.formatted()),
                Detail(label: String(localized: "Encoded bytes"), value: pdf.errorCorrectedPayload.count.formatted()),
            ]
        case let matrix as CIDataMatrixCodeDescriptor:
            return [
                Detail(label: String(localized: "Size in modules"), value: moduleSize(rows: matrix.rowCount, columns: matrix.columnCount)),
                Detail(label: String(localized: "Error correction"), value: describe(matrix.eccVersion)),
                Detail(label: String(localized: "Encoded bytes"), value: matrix.errorCorrectedPayload.count.formatted()),
            ]
        default:
            return []
        }
    }

    /// A symbol size such as "25 × 25", with each number in the user's format.
    private static func moduleSize(rows: Int, columns: Int) -> String {
        "\(rows.formatted()) × \(columns.formatted())"
    }

    private static func describe(_ level: CIQRCodeDescriptor.ErrorCorrectionLevel) -> String {
        switch level {
        case .levelL: String(localized: "L (≈\(7.percentText) recoverable)")
        case .levelM: String(localized: "M (≈\(15.percentText) recoverable)")
        case .levelQ: String(localized: "Q (≈\(25.percentText) recoverable)")
        case .levelH: String(localized: "H (≈\(30.percentText) recoverable)")
        @unknown default: String(localized: "Unknown")
        }
    }

    private static func describe(_ version: CIDataMatrixCodeDescriptor.ECCVersion) -> String {
        switch version {
        case .v200: "ECC 200"
        case .v000: "ECC 000"
        case .v050: "ECC 050"
        case .v080: "ECC 080"
        case .v100: "ECC 100"
        case .v140: "ECC 140"
        @unknown default: String(localized: "Unknown")
        }
    }

    fileprivate static func describe(_ type: VNBarcodeCompositeType) -> String? {
        switch type {
        case .none: nil
        case .linked: String(localized: "Linked")
        case .gs1TypeA: "GS1 Composite A"
        case .gs1TypeB: "GS1 Composite B"
        case .gs1TypeC: "GS1 Composite C"
        @unknown default: String(localized: "Unknown")
        }
    }
}

// In an extension, so the struct keeps its memberwise initializer.
extension ScanResult {
    init(observation: VNBarcodeObservation) {
        payload = observation.payloadStringValue
        payloadData = observation.payloadData
        symbology = observation.symbology
        confidence = observation.confidence
        isGS1 = observation.isGS1DataCarrier
        isColorInverted = observation.isColorInverted
        supplementalPayload = observation.supplementalPayloadString
        supplementalCompositeType = Self.describe(observation.supplementalCompositeType)
        structure = Self.structure(of: observation.barcodeDescriptor)
    }
}
