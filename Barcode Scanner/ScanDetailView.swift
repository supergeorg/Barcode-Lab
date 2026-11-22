//
//  ScanDetailView.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 22.11.26.
//

import SwiftUI
import UIKit

/// Shows everything known about a scanned code. Content is display-only:
/// nothing is opened or looked up, so the app never touches the network.
struct ScanDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let result: ScanResult
    @State private var didCopy = false

    var body: some View {
        List {
            Section("Content") {
                if let payload = result.payload, !payload.isEmpty {
                    Text(payload)
                        .font(.body.monospaced())
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack {
                        Button(didCopy ? "Copied" : "Copy", systemImage: didCopy ? "checkmark" : "doc.on.doc") {
                            UIPasteboard.general.string = payload
                            didCopy = true
                        }
                        .sensoryFeedback(.success, trigger: didCopy) { _, new in new }
                        Spacer()
                        ShareLink(item: payload)
                    }
                    .buttonStyle(.borderless)
                    LabeledContent("Characters", value: "\(payload.count)")
                } else {
                    Text("The code has no text content. Its raw bytes are shown below.")
                        .foregroundStyle(.secondary)
                }
            }

            Section("Code") {
                LabeledContent("Type", value: result.typeName)
                if let category = result.codeType?.category {
                    LabeledContent("Family", value: category.title)
                }
                LabeledContent("GS1 data", value: result.isGS1 ? "Yes" : "No")
                LabeledContent("Colours inverted", value: result.isColorInverted ? "Yes" : "No")
                LabeledContent("Scan confidence", value: result.confidence.formatted(.percent.precision(.fractionLength(0))))
            }

            if !result.structure.isEmpty {
                Section("Structure") {
                    ForEach(result.structure) { detail in
                        LabeledContent(detail.label, value: detail.value)
                    }
                }
            }

            if result.supplementalPayload != nil || result.supplementalCompositeType != nil {
                Section("Supplemental") {
                    if let composite = result.supplementalCompositeType {
                        LabeledContent("Composite type", value: composite)
                    }
                    if let supplemental = result.supplementalPayload {
                        LabeledContent("Add-on", value: supplemental)
                            .textSelection(.enabled)
                    }
                }
            }

            if let hex = result.hexDump, let count = result.payloadData?.count {
                Section {
                    Text(hex)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                } header: {
                    Text("Raw bytes")
                } footer: {
                    Text("\(count) bytes")
                }
            }
        }
        .navigationTitle(result.typeName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Scan again", systemImage: "barcode.viewfinder") { dismiss() }
            }
        }
    }
}
