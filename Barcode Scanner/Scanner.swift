//
//  Scanner.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 07.11.25.
//

import SwiftUI
import VisionKit

@MainActor
struct QrScannerView: UIViewControllerRepresentable {
    @Binding var qr: String

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scannerViewController = DataScannerViewController(
            recognizedDataTypes: [
                .barcode(symbologies: getSavedCodeTypes())
            ],
            qualityLevel: .accurate,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )

        scannerViewController.delegate = context.coordinator

        // Start scanning immediately after creation
        try? scannerViewController.startScanning()

        return scannerViewController
    }

    func updateUIViewController(
        _ uiViewController: DataScannerViewController,
        context: Context
    ) {
        // Handle any updates if needed
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    class Coordinator: NSObject, DataScannerViewControllerDelegate {
        var parent: QrScannerView

        init(_ parent: QrScannerView) {
            self.parent = parent
        }

        func dataScanner(
            _ dataScanner: DataScannerViewController,
            didAdd addedItems: [RecognizedItem],
            allItems: [RecognizedItem]
        ) {
            for item in addedItems {
                if case .barcode(let code) = item {
                    parent.qr = code.payloadStringValue ?? ""
                }
            }
        }
    }
}
