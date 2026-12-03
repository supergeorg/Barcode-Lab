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
                    LabeledContent("Characters", value: payload.count.formatted())
                } else {
                    Text("The code has no text content. Its raw bytes are shown below.")
                        .foregroundStyle(.secondary)
                }
            }

            if let payload = result.payload, !payload.isEmpty {
                // One action per row, the standard form layout for actions on the content above.
                Section {
                    Button(didCopy ? LocalizedStringKey("Copied") : "Copy Text", systemImage: didCopy ? "checkmark" : "doc.on.doc") {
                        UIPasteboard.general.string = payload
                        didCopy = true
                    }
                    .sensoryFeedback(.success, trigger: didCopy) { _, new in new }
                    // Go back to "Copy Text" after a moment, so copying again is clearly possible.
                    .task(id: didCopy) {
                        guard didCopy else { return }
                        try? await Task.sleep(for: .seconds(2))
                        if !Task.isCancelled { didCopy = false }
                    }
                    ShareLink(item: payload)
                }
            }

            Section("Code") {
                LabeledContent(String(localized: "Symbology type", defaultValue: "Type"), value: result.typeName)
                if let category = result.codeType?.category {
                    LabeledContent("Family", value: category.title)
                }
                LabeledContent("GS1 data", value: result.isGS1 ? String(localized: "Yes") : String(localized: "No"))
                LabeledContent("Colours inverted", value: result.isColorInverted ? String(localized: "Yes") : String(localized: "No"))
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
                    Text(count.byteCountText)
                }
            }
        }
        .navigationTitle(result.typeName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            // A view-only sheet has nothing to confirm, so it gets the system close button.
            ToolbarItem(placement: .cancellationAction) {
                Button(role: .close) { dismiss() }
            }
        }
    }
}
