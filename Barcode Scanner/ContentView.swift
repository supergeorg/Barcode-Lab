//
//  ContentView.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 07.11.25.
//

import SwiftUI
import Vision

struct ContentView: View {
    @State private var code: String = ""
    @State private var codeType: VNBarcodeSymbology? = nil
    @State private var showSettings: Bool = false
    @State private var isTorchOn: Bool = false
    @AppStorage("isFrontCamera") private var isFrontCamera: Bool = false

    var foundCodeType: CodeType? {
        if let codeType, let matchingCodeType = CodeTypes.types.first(where: { $0.type == codeType }) {
            return matchingCodeType
        } else {
            return nil
        }
    }

    var body: some View {
        VStack {
            CodeScannerView(code: $code, codeType: $codeType, isTorchOn: $isTorchOn)
            Text(code)
            Text(foundCodeType?.name ?? "")
        }
        .ignoresSafeArea()
        .toolbar {
            ToolbarItem(
                placement: .topBarLeading,
                content: {
                    Button(
                        action: { showSettings.toggle() },
                        label: { Image(systemName: "gear") }
                    )
                }
            )
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button(
                    action: {
                        isTorchOn.toggle()
                    },
                    label: {
                        Image(systemName: isTorchOn ? "bolt.circle" : "bolt.slash.circle")
                    }
                )
                .disabled(!checkForTorch() || isFrontCamera)
                if getFrontCameraAvailable() {
                    Button(
                        action: {
                            isFrontCamera.toggle()
                        },
                        label: {
                            Image(systemName: "arrow.triangle.2.circlepath.camera")
                        }
                    )
                    .disabled(isTorchOn)
                }
            }
        }
        .sheet(
            isPresented: $showSettings,
            content: {
                NavigationStack {
                    CodeTypeSelectionView()
                }
            }
        )
    }
}

#Preview {
    ContentView()
}
