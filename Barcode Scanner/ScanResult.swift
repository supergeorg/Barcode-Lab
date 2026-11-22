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
    var hexDump: String? {
        guard let payloadData, !payloadData.isEmpty else { return nil }
        let bytes = Array(payloadData)
        return stride(from: 0, to: bytes.count, by: 16).map { start in
            bytes[start..<min(start + 16, bytes.count)].map { String(format: "%02X", $0) }.joined(separator: " ")
        }.joined(separator: "\n")
    }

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

    static func structure(of descriptor: CIBarcodeDescriptor?) -> [Detail] {
        switch descriptor {
        case let qr as CIQRCodeDescriptor:
            return [
                Detail(label: "Version", value: "\(qr.symbolVersion) (\(17 + 4 * qr.symbolVersion) × \(17 + 4 * qr.symbolVersion) modules)"),
                Detail(label: "Error correction", value: describe(qr.errorCorrectionLevel)),
                Detail(label: "Mask pattern", value: "\(qr.maskPattern)"),
                Detail(label: "Encoded bytes", value: "\(qr.errorCorrectedPayload.count)"),
            ]
        case let aztec as CIAztecCodeDescriptor:
            return [
                Detail(label: "Format", value: aztec.isCompact ? "Compact" : "Full-range"),
                Detail(label: "Layers", value: "\(aztec.layerCount)"),
                Detail(label: "Data codewords", value: "\(aztec.dataCodewordCount)"),
                Detail(label: "Encoded bytes", value: "\(aztec.errorCorrectedPayload.count)"),
            ]
        case let pdf as CIPDF417CodeDescriptor:
            return [
                Detail(label: "Format", value: pdf.isCompact ? "Compact (truncated)" : "Standard"),
                Detail(label: "Rows", value: "\(pdf.rowCount)"),
                Detail(label: "Data columns", value: "\(pdf.columnCount)"),
                Detail(label: "Encoded bytes", value: "\(pdf.errorCorrectedPayload.count)"),
            ]
        case let matrix as CIDataMatrixCodeDescriptor:
            return [
                Detail(label: "Size", value: "\(matrix.rowCount) × \(matrix.columnCount) modules"),
                Detail(label: "Error correction", value: describe(matrix.eccVersion)),
                Detail(label: "Encoded bytes", value: "\(matrix.errorCorrectedPayload.count)"),
            ]
        default:
            return []
        }
    }

    private static func describe(_ level: CIQRCodeDescriptor.ErrorCorrectionLevel) -> String {
        switch level {
        case .levelL: "L (≈7 % recoverable)"
        case .levelM: "M (≈15 % recoverable)"
        case .levelQ: "Q (≈25 % recoverable)"
        case .levelH: "H (≈30 % recoverable)"
        @unknown default: "Unknown"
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
        @unknown default: "Unknown"
        }
    }

    private static func describe(_ type: VNBarcodeCompositeType) -> String? {
        switch type {
        case .none: nil
        case .linked: "Linked"
        case .gs1TypeA: "GS1 Composite A"
        case .gs1TypeB: "GS1 Composite B"
        case .gs1TypeC: "GS1 Composite C"
        @unknown default: "Unknown"
        }
    }
}
