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
/// If the camera can't start, `onUnavailable` is called so the parent can say so
/// instead of showing a frozen preview.
struct CodeScannerView: UIViewControllerRepresentable {
    var codeTypes: [CodeType]
    var isScanning: Bool
    var onScan: (ScanResult) -> Void
    var onUnavailable: () -> Void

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
        let coordinator = context.coordinator
        coordinator.onScan = onScan
        coordinator.onUnavailable = onUnavailable
        coordinator.wantsScanning = isScanning
        if isScanning, !scanner.isScanning {
            coordinator.start(scanner)
        } else if !isScanning, scanner.isScanning {
            scanner.stopScanning()
        }
    }

    static func dismantleUIViewController(_ scanner: DataScannerViewController, coordinator: Coordinator) {
        coordinator.wantsScanning = false
        scanner.stopScanning()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onScan: onScan, onUnavailable: onUnavailable)
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var onScan: (ScanResult) -> Void
        var onUnavailable: () -> Void
        var wantsScanning = false
        /// The code that was reported last. Restarting the scanner forgets what it
        /// has seen, so without this the same code, still in frame, would reopen
        /// the result as soon as it was closed. It is ignored until it leaves the
        /// frame; tapping its highlight still opens it again.
        private var lastReported: CodeIdentity?
        private var startTask: Task<Void, Never>?

        init(onScan: @escaping (ScanResult) -> Void, onUnavailable: @escaping () -> Void) {
            self.onScan = onScan
            self.onUnavailable = onUnavailable
        }

        /// Starts scanning. Starting can fail while the view isn't in a window yet
        /// (first update), so it retries briefly before reporting the camera as unavailable.
        func start(_ scanner: DataScannerViewController) {
            guard startTask == nil else { return }
            do {
                try scanner.startScanning()
            } catch {
                startTask = Task { [weak self, weak scanner] in
                    var started = false
                    for _ in 0..<3 where !started {
                        try? await Task.sleep(for: .milliseconds(300))
                        guard let scanner, self?.wantsScanning == true else { break }
                        started = scanner.isScanning || (try? scanner.startScanning()) != nil
                    }
                    guard let self else { return }
                    self.startTask = nil
                    if !started, self.wantsScanning { self.onUnavailable() }
                }
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            for item in addedItems {
                guard case .barcode(let barcode) = item else { continue }
                let identity = CodeIdentity(barcode)
                if identity == lastReported { continue }
                report(barcode, as: identity)
                return
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            if case .barcode(let barcode) = item {
                report(barcode, as: CodeIdentity(barcode))
            }
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didRemove removedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            // Items also disappear when scanning pauses for a result; only a code
            // that leaves the frame during live scanning counts as gone.
            guard wantsScanning, let lastReported else { return }
            let stillVisible = allItems.contains { item in
                if case .barcode(let barcode) = item { return CodeIdentity(barcode) == lastReported }
                return false
            }
            if !stillVisible { self.lastReported = nil }
        }

        func dataScanner(_ dataScanner: DataScannerViewController, becameUnavailableWithError error: DataScannerViewController.ScanningUnavailable) {
            onUnavailable()
        }

        private func report(_ barcode: RecognizedItem.Barcode, as identity: CodeIdentity) {
            lastReported = identity
            onScan(ScanResult(observation: barcode.observation))
        }
    }

    /// What makes two sightings "the same code": its type and content.
    struct CodeIdentity: Equatable {
        var symbology: VNBarcodeSymbology
        var payload: String?
        var payloadData: Data?

        init(_ barcode: RecognizedItem.Barcode) {
            symbology = barcode.observation.symbology
            payload = barcode.payloadStringValue
            payloadData = barcode.observation.payloadData
        }
    }
}
