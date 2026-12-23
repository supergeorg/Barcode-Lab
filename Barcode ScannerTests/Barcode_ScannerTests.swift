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

    @Test(
        .enabled(if: !TestEnvironment.isSimulator, "Vision can't detect barcodes in the Simulator"),
        arguments: [
            (GeneratorType.qr, "https://example.com/über?x=1"),
            (GeneratorType.aztec, "Aztec round trip 2026"),
            (GeneratorType.pdf417, "PDF417 round trip 1234567890"),
            (GeneratorType.code128, "CODE-128 abc 42"),
        ]
    )
    func generatedCodeScansBack(type: GeneratorType, text: String) throws {
        let image = try BarcodeGenerator.image(for: BarcodeRequest(type: type, text: text))
        let observation = try #require(try detect(in: image, symbology: type.codeType.symbology))

        let result = ScanResult(observation: observation)
        #expect(result.payload == text)
        #expect(result.codeType == type.codeType)
    }

    @Test(.enabled(if: !TestEnvironment.isSimulator, "Vision can't detect barcodes in the Simulator"))
    func scannedQRReportsStructure() throws {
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

@MainActor
struct ScanResultTests {
    @Test func hexDumpWrapsEvery16Bytes() {
        let data = Data((0..<20).map { UInt8($0) })
        #expect(
            ScanResult.hexDump(of: data)
                == "00 01 02 03 04 05 06 07 08 09 0A 0B 0C 0D 0E 0F\n10 11 12 13"
        )
    }

    @Test func hexDumpOfNothingIsNil() {
        #expect(ScanResult.hexDump(of: Data()) == nil)
    }

    @Test func unknownDescriptorHasNoStructure() {
        #expect(ScanResult.structure(of: nil).isEmpty)
    }
}

@MainActor
struct CodeCreatorTests {
    @Test func emptyTextShowsNothingAndNoSpinner() async {
        let creator = CodeCreator()
        await creator.render()
        #expect(creator.image == nil)
        #expect(creator.error == .empty)
        #expect(!creator.isRendering)
    }

    @Test func textRendersAnImage() async {
        let creator = CodeCreator()
        creator.request.text = "hello"
        await creator.render()
        #expect(creator.image != nil)
        #expect(creator.png != nil)
        #expect(creator.error == nil)
        #expect(!creator.isRendering)
    }

    /// Clearing the text while a render is in flight must not leave the spinner up.
    @Test func clearingDuringRenderClearsSpinner() async {
        let creator = CodeCreator()
        creator.request.text = String(repeating: "slow render ", count: 100)
        let inFlight = Task { await creator.render() }
        await Task.yield()
        creator.request.text = ""
        inFlight.cancel()
        await creator.render()
        await inFlight.value
        #expect(creator.image == nil)
        #expect(creator.error == .empty)
        #expect(!creator.isRendering)
    }

    @Test func renderErrorsAreShown() async {
        let creator = CodeCreator()
        creator.request.type = .code128
        creator.request.text = "Grüße"
        await creator.render()
        #expect(creator.image == nil)
        #expect(creator.error == .unsupportedCharacters)
        #expect(!creator.isRendering)
    }
}

struct AppNameTests {
    /// A string catalog entry without a value shows its key as the app's name.
    @Test func appNameIsTheSameInEveryLanguage() throws {
        for language in Bundle.main.localizations {
            guard let path = Bundle.main.path(forResource: "InfoPlist", ofType: "strings", inDirectory: nil, forLocalization: language) else { continue }
            let strings = try #require(NSDictionary(contentsOfFile: path))
            let name = strings["CFBundleDisplayName"] as? String
            #expect(name == "Barcode Lab", "\(language)")
        }
    }
}

/// Where the tests run, for skipping the ones that need real hardware.
nonisolated enum TestEnvironment {
    static var isSimulator: Bool {
        #if targetEnvironment(simulator)
            return true
        #else
            return false
        #endif
    }
}
