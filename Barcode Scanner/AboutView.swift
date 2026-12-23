//
//  AboutView.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 23.12.26.
//

import SwiftUI

/// The app's name and version, and the way to the privacy policy.
struct AboutView: View {
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: Self.info("CFBundleDisplayName"))
                        .font(.title2.bold())
                    Text("Read and create barcodes, entirely on your device.")
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                LabeledContent("Version", value: "\(Self.info("CFBundleShortVersionString")) (\(Self.info("CFBundleVersion")))")
            } footer: {
                Text(verbatim: "© 2026 Georg Meißner")
            }
            Section {
                NavigationLink("Privacy policy") { PrivacyPolicyView() }
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// A text value from the app's Info.plist.
    private static func info(_ key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    }
}

#Preview {
    NavigationStack {
        AboutView()
    }
}
