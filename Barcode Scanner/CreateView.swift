//
//  CreateView.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 22.11.26.
//

import CoreTransferable
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The Create tab: type some text, pick a code type, and share or save the result.
struct CreateView: View {
    @State private var creator = CodeCreator()
    @FocusState private var isEditing: Bool
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Code type", selection: $creator.request.type) {
                        ForEach(GeneratorType.allCases) { type in
                            Text(type.name).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                Section {
                    TextField("Text to encode", text: $creator.request.text, axis: .vertical)
                        .lineLimit(2...8)
                        .font(.body.monospaced())
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .focused($isEditing)
                        .accessibilityIdentifier("createText")
                } header: {
                    Text("Content")
                } footer: {
                    // Side by side, the largest text sizes leave only a word per line.
                    let layout =
                        dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(alignment: .leading))
                        : AnyLayout(HStackLayout(alignment: .top))
                    layout {
                        Text(creator.request.type.hint)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(creator.request.text.utf8.count.byteCountText)
                            .monospacedDigit()
                    }
                }

                Section("Preview") {
                    preview
                    if let image = creator.image, let png = creator.png {
                        actionRows(for: image, png: png)
                    }
                    if let status = creator.status {
                        statusRow(status)
                    }
                }

                optionsSection
            }
            .navigationTitle("Create")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                // In the navigation bar because a keyboard toolbar sometimes doesn't
                // appear the first time the field gets focus.
                if isEditing {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { isEditing = false }
                            .accessibilityIdentifier("createDone")
                    }
                }
            }
            .task(id: creator.request) {
                await creator.requestChanged()
            }
        }
    }

    // MARK: - Preview

    @ViewBuilder
    private var preview: some View {
        if let image = creator.image {
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: 320)
                .padding(.vertical, 8)
                .opacity(creator.isRendering ? 0.4 : 1)
                .overlay {
                    if creator.isRendering { ProgressView() }
                }
                .animation(.default, value: creator.isRendering)
                // Name the code type; read the content as the value, shortened so a
                // long text doesn't turn into a minutes-long announcement.
                .accessibilityLabel("\(creator.request.type.name) code")
                .accessibilityValue(Text(verbatim: Self.spokenPreview(of: creator.request.text)))
        } else if creator.isRendering {
            ProgressView("Creating code…")
                .frame(maxWidth: .infinity, minHeight: 200)
        } else {
            let isEmpty = creator.error == .empty
            ContentUnavailableView {
                Label(isEmpty ? LocalizedStringKey("Nothing to show yet") : "Can't create this code", systemImage: isEmpty ? "qrcode" : "exclamationmark.triangle")
            } description: {
                Text(creator.error?.errorDescription ?? "")
            }
        }
    }

    /// The first 80 characters of the encoded text, for VoiceOver.
    private static func spokenPreview(of text: String) -> String {
        text.count > 80 ? String(text.prefix(80)) + "…" : text
    }

    /// One action per row, the standard form layout for actions on the item above.
    @ViewBuilder
    private func actionRows(for image: UIImage, png: Data) -> some View {
        Button("Copy Image", systemImage: "doc.on.doc") {
            creator.copyImage()
        }
        .sensoryFeedback(trigger: creator.status) { _, new in
            guard let new else { return nil }
            return new.isError ? .error : .success
        }
        ShareLink(
            item: BarcodeImageFile(png: png),
            preview: SharePreview("\(creator.request.type.name) code", image: Image(uiImage: image))
        )
        Button("Save to Photos", systemImage: "square.and.arrow.down") {
            Task { await creator.saveToPhotos() }
        }
    }

    @ViewBuilder
    private func statusRow(_ status: CodeCreator.Status) -> some View {
        Text(status.message)
            .font(.footnote)
            .foregroundStyle(status.isError ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
        if status.offersSettings {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    openURL(url)
                }
            }
        }
    }

    // MARK: - Options

    @ViewBuilder
    private var optionsSection: some View {
        switch creator.request.type {
        case .qr:
            Section {
                Picker("Error correction", selection: $creator.request.qrCorrection) {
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
                let percent = Int(creator.request.aztecCorrection).percentText
                LabeledContent("Error correction", value: percent)
                    .accessibilityHidden(true)
                // VoiceOver would otherwise read the slider's position in its range,
                // not the value, so give it the same label and value as the row above.
                Slider(value: $creator.request.aztecCorrection, in: 5...95, step: 1) {
                    Text("Error correction")
                }
                .accessibilityValue(percent)
            } header: {
                Text("Options")
            } footer: {
                Text("\(23.percentText) is the recommended default.")
            }
        case .pdf417:
            Section("Options") {
                let level = Int(creator.request.pdf417Correction).formatted()
                LabeledContent("Error correction level", value: level)
                    .accessibilityHidden(true)
                Slider(value: $creator.request.pdf417Correction, in: 0...8, step: 1) {
                    Text("Error correction level")
                }
                .accessibilityValue(level)
                Toggle("Compact", isOn: $creator.request.pdf417Compact)
            }
        case .code128:
            Section("Options") {
                let quietZone = Int(creator.request.code128QuietSpace).formatted()
                LabeledContent("Quiet zone in modules", value: quietZone)
                    .accessibilityHidden(true)
                Slider(value: $creator.request.code128QuietSpace, in: 0...30, step: 1) {
                    Text("Quiet zone in modules")
                }
                .accessibilityValue(quietZone)
                let height = Int(creator.request.code128Height).formatted()
                LabeledContent("Bar height", value: height)
                    .accessibilityHidden(true)
                Slider(value: $creator.request.code128Height, in: 10...150, step: 5) {
                    Text("Bar height")
                }
                .accessibilityValue(height)
            }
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
