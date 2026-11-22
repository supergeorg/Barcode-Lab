//
//  Barcode_ScannerTests.swift
//  Barcode ScannerTests
//
//  Created by Georg Meißner on 07.11.25.
//

import CoreGraphics
import Testing
import UIKit
import Vision

@testable import Barcode_Scanner

@MainActor
struct CodeTypeTests {
    @Test func symbologiesAreUnique() {
        let symbologies = CodeType.allCases.map(\.symbology)
        #expect(Set(symbologies).count == symbologies.count)
    }

    @Test func everyTypeBelongsToOneCategory() {
        let grouped = CodeType.Category.allCases.flatMap(\.codeTypes)
        #expect(grouped.count == CodeType.allCases.count)
        #expect(Set(grouped) == Set(CodeType.allCases))
    }

    @Test(arguments: CodeType.allCases)
    func lookupBySymbology(codeType: CodeType) {
        #expect(CodeType(symbology: codeType.symbology) == codeType)
    }

    @Test func settingsRoundTrip() {
        let disabled: Set<CodeType> = [.qr, .ean13, .msiPlessey]
        #expect(ScannerSettings.decode(ScannerSettings.encode(disabled)) == disabled)
        #expect(ScannerSettings.decode("") == [])
        #expect(ScannerSettings.decode("qr,notAType") == [.qr])
    }

    @Test func disabledTypesAreExcluded() {
        let enabled = ScannerSettings.enabledCodeTypes(disabled: [.qr])
        #expect(!enabled.contains(.qr))
        #expect(enabled.contains(.ean13))
    }
}

@MainActor
struct BarcodeGeneratorTests {
    @Test func emptyTextIsRejected() {
        #expect(throws: BarcodeGenerationError.empty) {
            try BarcodeGenerator.image(for: BarcodeRequest(type: .qr, text: ""))
        }
    }

    @Test func code128RejectsNonASCII() {
        #expect(throws: BarcodeGenerationError.unsupportedCharacters) {
            try BarcodeGenerator.image(for: BarcodeRequest(type: .code128, text: "Grüße"))
        }
    }

    @Test func oversizedQRIsRejected() {
        let text = String(repeating: "x", count: 5_000)
        #expect(throws: BarcodeGenerationError.tooLong) {
            try BarcodeGenerator.image(for: BarcodeRequest(type: .qr, text: text, qrCorrection: .high))
        }
    }

    @Test func imageIsRoughlyTargetWidth() throws {
        let image = try BarcodeGenerator.image(for: BarcodeRequest(type: .qr, text: "hello"), targetWidth: 1024)
        #expect(image.size.width <= 1024)
        #expect(image.size.width >= 512)
    }

    @Test(arguments: [
        (GeneratorType.qr, "https://example.com/über?x=1"),
        (GeneratorType.aztec, "Aztec round trip 2026"),
        (GeneratorType.pdf417, "PDF417 round trip 1234567890"),
        (GeneratorType.code128, "CODE-128 abc 42"),
    ])
    func generatedCodeScansBack(type: GeneratorType, text: String) throws {
        let image = try BarcodeGenerator.image(for: BarcodeRequest(type: type, text: text))
        let observation = try #require(try detect(in: image, symbology: type.codeType.symbology))

        let result = ScanResult(observation: observation)
        #expect(result.payload == text)
        #expect(result.codeType == type.codeType)
    }

    @Test func scannedQRReportsStructure() throws {
        let image = try BarcodeGenerator.image(for: BarcodeRequest(type: .qr, text: "structure", qrCorrection: .high))
        let observation = try #require(try detect(in: image, symbology: .qr))

        let result = ScanResult(observation: observation)
        let labels = result.structure.map(\.label)
        #expect(labels.contains(String(localized: "Version")))
        #expect(result.structure.first { $0.label == String(localized: "Error correction") }?.value.hasPrefix("H") == true)
    }

    private func detect(in image: UIImage, symbology: VNBarcodeSymbology) throws -> VNBarcodeObservation? {
        let cgImage = try #require(image.cgImage)
        let request = VNDetectBarcodesRequest()
        request.symbologies = [symbology]
        try VNImageRequestHandler(cgImage: cgImage).perform([request])
        return request.results?.first
    }
}
