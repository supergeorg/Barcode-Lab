//
//  Scanner.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 07.11.25.
//

import SwiftUI
import Vision
import VisionKit

/// Live camera scanner backed by VisionKit's `DataScannerViewController`.
///
/// Reports the first code it recognises through `onScan`. Scanning runs while
/// `isScanning` is true; the parent pauses it while a result is on screen.
struct CodeScannerView: UIViewControllerRepresentable {
    var codeTypes: [CodeType]
    var isScanning: Bool
    var onScan: (ScanResult) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: codeTypes.map(\.symbology))],
            qualityLevel: .accurate,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isGuidanceEnabled: true,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {
        context.coordinator.onScan = onScan
        context.coordinator.wantsScanning = isScanning
        if isScanning, !scanner.isScanning {
            do {
                try scanner.startScanning()
            } catch {
                // Starting can fail while the view isn't in a window yet (first update).
                // Retry once on the next main-actor turn, if scanning is still wanted.
                Task { [weak scanner, coordinator = context.coordinator] in
                    guard let scanner, coordinator.wantsScanning, !scanner.isScanning else { return }
                    try? scanner.startScanning()
                }
            }
        } else if !isScanning, scanner.isScanning {
            scanner.stopScanning()
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onScan: onScan)
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onScan: (ScanResult) -> Void
        var wantsScanning = false

        init(onScan: @escaping (ScanResult) -> Void) {
            self.onScan = onScan
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let barcode) = item {
                    onScan(ScanResult(observation: barcode.observation))
                    return
                }
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            if case .barcode(let barcode) = item {
                onScan(ScanResult(observation: barcode.observation))
            }
        }
    }
}
