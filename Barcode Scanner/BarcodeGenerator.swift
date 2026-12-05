//
//  BarcodeGenerator.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 22.11.26.
//

import CoreGraphics
import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import UIKit

/// The code types Core Image can generate natively.
nonisolated enum GeneratorType: String, CaseIterable, Identifiable, Hashable, Sendable {
    case qr
    case aztec
    case pdf417
    case code128

    var id: String { rawValue }

    var name: String {
        switch self {
        case .qr: "QR"
        case .aztec: "Aztec"
        case .pdf417: "PDF417"
        case .code128: "Code 128"
        }
    }

    /// The matching scanner type, used to read generated codes back.
    var codeType: CodeType {
        switch self {
        case .qr: .qr
        case .aztec: .aztec
        case .pdf417: .pdf417
        case .code128: .code128
        }
    }

    var hint: String {
        switch self {
        case .qr: String(localized: "Any text, up to about 2,900 bytes at the lowest error correction.")
        case .aztec: String(localized: "Any text, up to about 3,000 bytes. Popular for tickets and boarding passes.")
        case .pdf417: String(localized: "Any text, up to about 1,800 bytes. Used on ID cards and shipping labels.")
        case .code128: String(localized: "ASCII characters only. Keep it short so it fits on a label.")
        }
    }
}

/// QR error correction levels, as Core Image names them.
nonisolated enum QRCorrectionLevel: String, CaseIterable, Identifiable, Sendable {
    case low = "L"
    case medium = "M"
    case quartile = "Q"
    case high = "H"

    var id: String { rawValue }

    var name: String {
        switch self {
        case .low: String(localized: "Low (\(7.percentText))")
        case .medium: String(localized: "Medium (\(15.percentText))")
        case .quartile: String(localized: "Quartile (\(25.percentText))")
        case .high: String(localized: "High (\(30.percentText))")
        }
    }
}

/// Everything needed to render one code. Equatable so the UI can re-render only on change.
nonisolated struct BarcodeRequest: Hashable, Sendable {
    var type: GeneratorType = .qr
    var text: String = ""
    var qrCorrection: QRCorrectionLevel = .medium
    /// Aztec error correction in percent (5–95).
    var aztecCorrection: Double = 23
    /// PDF417 error correction level (0–8).
    var pdf417Correction: Double = 2
    var pdf417Compact: Bool = false
    /// Quiet zone on each side of a Code 128 barcode, in modules.
    var code128QuietSpace: Double = 10
    /// Code 128 bar height relative to the module width.
    var code128Height: Double = 40
}

nonisolated enum BarcodeGenerationError: LocalizedError, Equatable {
    case empty
    case unsupportedCharacters
    case tooLong
    case renderFailed
    /// A newer request replaced this one. Never shown to the user.
    case cancelled

    var errorDescription: String? {
        switch self {
        case .empty: String(localized: "Enter some text to create a code.")
        case .unsupportedCharacters: String(localized: "Code 128 only supports ASCII characters. Remove accents, emoji and other special characters.")
        case .tooLong: String(localized: "This text is too long for the selected code type and settings.")
        case .renderFailed: String(localized: "The code could not be drawn.")
        case .cancelled: nil
        }
    }
}

/// A rendered code together with its PNG encoding, ready to show, share or save.
nonisolated struct RenderedBarcode: Sendable {
    let image: UIImage
    let png: Data
}

/// Rendering is nonisolated so it can run off the main actor: Core Image and
/// `UIGraphicsImageRenderer` are thread-safe, and the first render also has to
/// set up the Metal-backed `CIContext`, which can take a noticeable moment.
nonisolated enum BarcodeGenerator {
    /// Renders and PNG-encodes the code on a background thread.
    ///
    /// Stops early with `.cancelled` when the calling task is cancelled, so a
    /// request that was superseded by more typing doesn't also pay for PNG encoding.
    @concurrent
    static func render(_ request: BarcodeRequest, targetWidth: CGFloat = 1024) async throws(BarcodeGenerationError) -> RenderedBarcode {
        guard !Task.isCancelled else { throw .cancelled }
        let image = try image(for: request, targetWidth: targetWidth)
        guard !Task.isCancelled else { throw .cancelled }
        guard let png = image.pngData() else { throw .renderFailed }
        return RenderedBarcode(image: image, png: png)
    }

    /// Creates the Core Image context and loads the generator filters ahead of time,
    /// so the first code the user asks for appears without a pause.
    @concurrent
    static func warmUp() async {
        _ = try? image(for: BarcodeRequest(type: .qr, text: "warm-up"), targetWidth: 64)
    }

    /// Creates the code as a crisp image with a white quiet zone, at roughly `targetWidth` pixels wide.
    static func image(for request: BarcodeRequest, targetWidth: CGFloat = 1024) throws(BarcodeGenerationError) -> UIImage {
        let symbol = try ciImage(for: request)
        let extent = symbol.extent.integral
        guard extent.width > 0, extent.height > 0 else { throw .renderFailed }

        // 1D codes already include their quiet zone; 2D codes get a 4-module margin.
        let margin: CGFloat = request.type == .code128 ? 0 : 4
        let moduleScale = max(1, floor(targetWidth / (extent.width + 2 * margin)))
        let scaled = symbol.samplingNearest().transformed(by: CGAffineTransform(scaleX: moduleScale, y: moduleScale))

        guard let cgImage = context.createCGImage(scaled, from: scaled.extent.integral) else { throw .renderFailed }

        let padding = margin * moduleScale
        let size = CGSize(width: CGFloat(cgImage.width) + 2 * padding, height: CGFloat(cgImage.height) + 2 * padding)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { rendererContext in
            UIColor.white.setFill()
            rendererContext.fill(CGRect(origin: .zero, size: size))
            rendererContext.cgContext.interpolationQuality = .none
            UIImage(cgImage: cgImage).draw(in: CGRect(x: padding, y: padding, width: CGFloat(cgImage.width), height: CGFloat(cgImage.height)))
        }
    }

    /// The raw generator output: one pixel per module.
    static func ciImage(for request: BarcodeRequest) throws(BarcodeGenerationError) -> CIImage {
        guard !request.text.isEmpty else { throw .empty }

        let output: CIImage?
        switch request.type {
        case .qr:
            let filter = CIFilter.qrCodeGenerator()
            filter.message = Data(request.text.utf8)
            filter.correctionLevel = request.qrCorrection.rawValue
            output = filter.outputImage
        case .aztec:
            let filter = CIFilter.aztecCodeGenerator()
            filter.message = Data(request.text.utf8)
            filter.correctionLevel = Float(request.aztecCorrection)
            output = filter.outputImage
        case .pdf417:
            let filter = CIFilter.pdf417BarcodeGenerator()
            filter.message = Data(request.text.utf8)
            filter.correctionLevel = Float(request.pdf417Correction)
            filter.compactStyle = request.pdf417Compact ? 1 : 0
            output = filter.outputImage
        case .code128:
            guard let data = request.text.data(using: .ascii), request.text.allSatisfy(\.isASCII) else {
                throw .unsupportedCharacters
            }
            let filter = CIFilter.code128BarcodeGenerator()
            filter.message = data
            filter.quietSpace = Float(request.code128QuietSpace)
            filter.barcodeHeight = Float(request.code128Height)
            output = filter.outputImage
        }

        // Core Image returns nil when the message doesn't fit the symbology.
        guard let output else { throw .tooLong }
        return output
    }

    private static let context = CIContext(options: [.useSoftwareRenderer: false])
}
