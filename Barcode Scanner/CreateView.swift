//
//  CreateView.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 22.11.26.
//

import CoreTransferable
import Photos
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The Create tab: type some text, pick a code type, and share or save the result.
struct CreateView: View {
    @State private var request = BarcodeRequest()
    @State private var image: UIImage?
    @State private var error: BarcodeGenerationError?
    @State private var status: String?
    @FocusState private var isEditing: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Code type", selection: $request.type) {
                        ForEach(GeneratorType.allCases) { type in
                            Text(type.name).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    TextField("Text to encode", text: $request.text, axis: .vertical)
                        .lineLimit(2...8)
                        .font(.body.monospaced())
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($isEditing)
                } header: {
                    Text("Content")
                } footer: {
                    HStack(alignment: .top) {
                        Text(request.type.hint)
                        Spacer()
                        Text("\(request.text.utf8.count) bytes")
                            .monospacedDigit()
                    }
                }

                Section("Preview") {
                    preview
                    if let image {
                        actions(for: image)
                    }
                    if let status {
                        Text(status)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                optionsSection
            }
            .navigationTitle("Create")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") { isEditing = false }
                }
            }
            .task(id: request) { render() }
        }
    }

    // MARK: - Preview

    @ViewBuilder
    private var preview: some View {
        if let image {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: 320)
                .padding(.vertical, 8)
                .accessibilityLabel("\(request.type.name) code for \(request.text)")
        } else {
            ContentUnavailableView {
                Label(error == .empty ? "Nothing to show yet" : "Can't create this code", systemImage: error == .empty ? "qrcode" : "exclamationmark.triangle")
            } description: {
                Text(error?.errorDescription ?? "")
            }
        }
    }

    private func actions(for image: UIImage) -> some View {
        HStack {
            if let png = image.pngData() {
                ShareLink(
                    item: BarcodeImageFile(png: png),
                    preview: SharePreview("\(request.type.name) code", image: Image(uiImage: image))
                )
            }
            Spacer()
            Button("Copy", systemImage: "doc.on.doc") {
                UIPasteboard.general.image = image
                status = "Copied"
            }
            Spacer()
            Button("Save", systemImage: "square.and.arrow.down") {
                Task { await save(image) }
            }
        }
        .buttonStyle(.borderless)
        .labelStyle(.titleAndIcon)
        .sensoryFeedback(.success, trigger: status) { _, new in new != nil }
    }

    // MARK: - Options

    @ViewBuilder
    private var optionsSection: some View {
        switch request.type {
        case .qr:
            Section {
                Picker("Error correction", selection: $request.qrCorrection) {
                    ForEach(QRCorrectionLevel.allCases) { level in
                        Text(level.name).tag(level)
                    }
                }
            } header: {
                Text("Options")
            } footer: {
                Text("Higher correction survives more damage but makes the code denser.")
            }
        case .aztec:
            Section {
                LabeledContent("Error correction", value: "\(Int(request.aztecCorrection)) %")
                Slider(value: $request.aztecCorrection, in: 5...95, step: 1)
            } header: {
                Text("Options")
            } footer: {
                Text("23 % is the recommended default.")
            }
        case .pdf417:
            Section("Options") {
                LabeledContent("Error correction level", value: "\(Int(request.pdf417Correction))")
                Slider(value: $request.pdf417Correction, in: 0...8, step: 1)
                Toggle("Compact", isOn: $request.pdf417Compact)
            }
        case .code128:
            Section("Options") {
                LabeledContent("Quiet zone", value: "\(Int(request.code128QuietSpace)) modules")
                Slider(value: $request.code128QuietSpace, in: 0...30, step: 1)
                LabeledContent("Bar height", value: "\(Int(request.code128Height))")
                Slider(value: $request.code128Height, in: 10...150, step: 5)
            }
        }
    }

    // MARK: - Actions

    private func render() {
        status = nil
        do {
            image = try BarcodeGenerator.image(for: request)
            error = nil
        } catch {
            image = nil
            self.error = error
        }
    }

    private func save(_ image: UIImage) async {
        guard let png = image.pngData() else { return }
        let access = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard access == .authorized || access == .limited else {
            status = "Allow adding photos in Settings to save codes."
            return
        }
        do {
            try await Self.addToPhotoLibrary(png)
            status = "Saved to Photos"
        } catch {
            status = "Couldn't save: \(error.localizedDescription)"
        }
    }

    /// Photos runs the change block on its own queue, so keep it off the main actor.
    nonisolated private static func addToPhotoLibrary(_ png: Data) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.forAsset().addResource(with: .photo, data: png, options: nil)
        }
    }
}

/// A generated code as a PNG file for the share sheet.
struct BarcodeImageFile: Transferable {
    let png: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { $0.png }
    }
}

#Preview {
    CreateView()
}
