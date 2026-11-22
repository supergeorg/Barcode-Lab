//
//  Barcode_ScannerApp.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 07.11.25.
//

import SwiftUI

@main
struct Barcode_ScannerApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

/// The two top-level areas of the app: reading codes and creating codes.
struct RootView: View {
    @SceneStorage("selectedTab") private var selectedTab: AppTab = .scan

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Scan", systemImage: "barcode.viewfinder", value: AppTab.scan) {
                ScanView()
                    .tint(.accentColor)
            }
            Tab("Create", systemImage: "qrcode", value: AppTab.create) {
                CreateView()
                    .tint(.accentColor)
            }
        }
        // A neutral, high-contrast selected tab: the bar floats over the live camera,
        // where a coloured tint is hard to read. Tab content keeps the accent colour.
        .tint(.primary)
        // Prepare Core Image in the background so the Create tab never stalls on first use.
        .task { await BarcodeGenerator.warmUp() }
    }
}

enum AppTab: String, Hashable {
    case scan
    case create
}

#Preview {
    RootView()
}
