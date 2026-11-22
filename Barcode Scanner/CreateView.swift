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
    /// PNG of `image`, encoded once per render rather than on every body pass.
    @State private var png: Data?
    @State private var error: BarcodeGenerationError?
    @State private var status: Status?
    @State private var isRendering = false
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
                        Text(request.text.utf8.count.byteCountText)
                            .monospacedDigit()
                    }
                }

                Section("Preview") {
                    preview
                    if let image, let png {
                        actionRows(for: image, png: png)
                    }
                    if let status {
                        Text(status.message)
                            .font(.footnote)
                            .foregroundStyle(status.isError ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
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
            .task(id: request) {
                // Coalesce fast typing: only render once input pauses briefly.
                if image != nil, !request.text.isEmpty {
                    try? await Task.sleep(for: .milliseconds(150))
                }
                guard !Task.isCancelled else { return }
                await render()
            }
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
                .opacity(isRendering ? 0.4 : 1)
                .overlay {
                    if isRendering { ProgressView() }
                }
                .animation(.default, value: isRendering)
                .accessibilityLabel("\(request.type.name) code for \(request.text)")
        } else if isRendering {
            ProgressView("Creating code…")
                .frame(maxWidth: .infinity, minHeight: 200)
        } else {
            ContentUnavailableView {
                Label(error == .empty ? LocalizedStringKey("Nothing to show yet") : "Can't create this code", systemImage: error == .empty ? "qrcode" : "exclamationmark.triangle")
            } description: {
                Text(error?.errorDescription ?? "")
            }
        }
    }

    /// One action per row, the standard form layout for actions on the item above.
    @ViewBuilder
    private func actionRows(for image: UIImage, png: Data) -> some View {
        Button("Copy Image", systemImage: "doc.on.doc") {
            UIPasteboard.general.image = image
            status = Status(String(localized: "Copied"))
        }
        .sensoryFeedback(trigger: status) { _, new in
            guard let new else { return nil }
            return new.isError ? .error : .success
        }
        ShareLink(
            item: BarcodeImageFile(png: png),
            preview: SharePreview("\(request.type.name) code", image: Image(uiImage: image))
        )
        Button("Save to Photos", systemImage: "square.and.arrow.down") {
            Task { await save(png) }
        }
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
                LabeledContent("Error correction", value: Int(request.aztecCorrection).percentText)
                Slider(value: $request.aztecCorrection, in: 5...95, step: 1)
            } header: {
                Text("Options")
            } footer: {
                Text("\(23.percentText) is the recommended default.")
            }
        case .pdf417:
            Section("Options") {
                LabeledContent("Error correction level", value: "\(Int(request.pdf417Correction))")
                Slider(value: $request.pdf417Correction, in: 0...8, step: 1)
                Toggle("Compact", isOn: $request.pdf417Compact)
            }
        case .code128:
            Section("Options") {
                LabeledContent("Quiet zone in modules", value: "\(Int(request.code128QuietSpace))")
                Slider(value: $request.code128QuietSpace, in: 0...30, step: 1)
                LabeledContent("Bar height", value: "\(Int(request.code128Height))")
                Slider(value: $request.code128Height, in: 10...150, step: 5)
            }
        }
    }

    // MARK: - Actions

    /// Renders off the main actor; results from a superseded request are dropped.
    private func render() async {
        status = nil
        guard !request.text.isEmpty else {
            image = nil
            png = nil
            error = .empty
            return
        }
        isRendering = true
        do {
            let rendered = try await BarcodeGenerator.render(request)
            guard !Task.isCancelled else { return }
            image = rendered.image
            png = rendered.png
            error = nil
        } catch {
            guard !Task.isCancelled else { return }
            image = nil
            png = nil
            self.error = error
        }
        isRendering = false
    }

    private func save(_ png: Data) async {
        let access = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard access == .authorized || access == .limited else {
            status = Status(String(localized: "Allow adding photos in Settings to save codes."), isError: true)
            return
        }
        do {
            // Photos runs this block on its own serial queue. `@Sendable` keeps it from
            // inheriting main-actor isolation, which would trap at runtime.
            try await PHPhotoLibrary.shared().performChanges { @Sendable in
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: png, options: nil)
            }
            status = Status(String(localized: "Saved to Photos"))
        } catch {
            status = Status(String(localized: "Couldn't save: \(error.localizedDescription)"), isError: true)
        }
    }

    /// Feedback shown under the preview after Copy or Save.
    private struct Status: Equatable {
        let id = UUID()
        var message: String
        var isError = false

        init(_ message: String, isError: Bool = false) {
            self.message = message
            self.isError = isError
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
