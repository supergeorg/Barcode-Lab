//
//  ScannerDemo.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 23.12.26.
//

#if DEBUG && targetEnvironment(simulator)
    import SwiftUI
    import Vision

    /// A stand-in for the camera, for App Store screenshots: the Simulator has none.
    ///
    /// Only in debug builds for the Simulator, and only with the `-ScannerDemo`
    /// launch argument, so it can't reach a build that ships.
    enum ScannerDemo {
        static let isActive = ProcessInfo.processInfo.arguments.contains("-ScannerDemo")
        static let qrText = "https://example.com/parcel/2026-0042"

        /// What Vision reports for the QR code in the scene (recorded on a Mac).
        static var result: ScanResult {
            let hex = "41A68747470733A2F2F6578616D706C652E636F6D2F70617263656C2057910044DC000B600EC11EC11EC11EC"
            let digits = Array(hex)
            let bytes = stride(from: 0, to: digits.count, by: 2).compactMap { UInt8(String(digits[$0..<$0 + 2]), radix: 16) }
            return ScanResult(
                payload: qrText,
                payloadData: Data(bytes),
                symbology: .qr,
                confidence: 1,
                isGS1: false,
                isColorInverted: false,
                structure: [
                    .init(label: String(localized: "Version"), value: 3.formatted()),
                    .init(label: String(localized: "Size in modules"), value: "\(29.formatted()) × \(29.formatted())"),
                    .init(label: String(localized: "Error correction"), value: String(localized: "M (≈\(15.percentText) recoverable)")),
                    .init(label: String(localized: "Mask pattern"), value: 4.formatted()),
                    .init(label: String(localized: "Encoded bytes"), value: 44.formatted()),
                ]
            )
        }

        static func code(_ type: GeneratorType, _ text: String) -> UIImage {
            (try? BarcodeGenerator.image(for: BarcodeRequest(type: type, text: text))) ?? UIImage()
        }
    }

    /// A drawn parcel on a desk, with the QR code highlighted. Tap the code to "scan" it.
    struct DemoCameraView: View {
        var onScan: () -> Void
        @Environment(\.horizontalSizeClass) private var sizeClass

        var body: some View {
            ZStack {
                LinearGradient(colors: [Color(red: 0.36, green: 0.27, blue: 0.20), Color(red: 0.17, green: 0.12, blue: 0.09)], startPoint: .topLeading, endPoint: .bottomTrailing)
                parcel
                    .rotationEffect(.degrees(-4))
                    .scaleEffect(sizeClass == .regular ? 1.7 : 1)
            }
            .ignoresSafeArea()
        }

        private var parcel: some View {
            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(LinearGradient(colors: [Color(red: 0.80, green: 0.64, blue: 0.45), Color(red: 0.68, green: 0.52, blue: 0.35)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: .black.opacity(0.5), radius: 24, y: 16)
                // Packing tape.
                Rectangle()
                    .fill(.white.opacity(0.18))
                    .frame(width: 64)
                label
            }
            .frame(width: 350, height: 560)
        }

        private var label: some View {
            VStack(spacing: 14) {
                HStack {
                    Text(verbatim: "PARCEL").font(.system(size: 22, weight: .heavy))
                    Spacer()
                    Text(verbatim: "2026-0042").font(.system(size: 15, design: .monospaced))
                }
                Rectangle().frame(height: 2)
                Button(action: onScan) {
                    Image(uiImage: ScannerDemo.code(.qr, ScannerDemo.qrText))
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 190)
                        .overlay {
                            RoundedRectangle(cornerRadius: 10).stroke(.yellow, lineWidth: 4)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("demoCode")
                Rectangle().frame(height: 2)
                Image(uiImage: ScannerDemo.code(.code128, "PARCEL-2026-0042"))
                    .interpolation(.none)
                    .resizable()
                    .frame(height: 64)
                Text(verbatim: "PARCEL-2026-0042").font(.system(size: 13, design: .monospaced))
            }
            .foregroundStyle(.black)
            .padding(18)
            .frame(width: 290)
            .background(.white, in: RoundedRectangle(cornerRadius: 4))
            .compositingGroup()
            .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
        }
    }
#endif
