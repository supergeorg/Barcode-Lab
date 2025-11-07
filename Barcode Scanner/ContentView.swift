//
//  ContentView.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 07.11.25.
//

import SwiftUI

struct ContentView: View {
    @State private var barcode: String = ""
    @State private var showSettings: Bool = false

    var body: some View {
        VStack {
            QrScannerView(qr: $barcode)
            Text(barcode)
        }
        .ignoresSafeArea()
        .toolbar {
            ToolbarItem(
                placement: .automatic,
                content: {
                    Button(
                        action: { showSettings.toggle() },
                        label: { Image(systemName: "gear") }
                    )
                }
            )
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
