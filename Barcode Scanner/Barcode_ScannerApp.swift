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
            }
            Tab("Create", systemImage: "qrcode", value: AppTab.create) {
                CreateView()
            }
        }
    }
}

enum AppTab: String, Hashable {
    case scan
    case create
}

#Preview {
    RootView()
}
