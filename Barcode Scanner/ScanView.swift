//
//  ScanView.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 22.11.26.
//

import AVFoundation
import SwiftUI
import VisionKit

/// The Scan tab: live camera, torch and settings, and the detail sheet for a result.
struct ScanView: View {
    @AppStorage(ScannerSettings.disabledCodeTypesKey) private var disabledStorage: String = ""
    @State private var result: ScanResult?
    @State private var showSettings = false
    /// Mirrors the hardware: only set from what `Torch.set` reports back.
    @State private var isTorchOn = false
    @State private var isSwitchingTorch = false
    /// False while another tab is showing, so the camera isn't left running off-screen.
    @State private var isVisible = false
    @State private var cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)

    private var enabledCodeTypes: [CodeType] {
        ScannerSettings.enabledCodeTypes(disabled: ScannerSettings.decode(disabledStorage))
    }

    /// The torch only helps when the live scanner is on screen.
    private var canUseTorch: Bool {
        Torch.isAvailable && cameraAccess == .authorized && DataScannerViewController.isSupported
    }

    var body: some View {
        NavigationStack {
            // No title: it sits on top of the camera feed, where it's hard to read,
            // and the selected tab already says where you are.
            content
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Barcode types", systemImage: "slider.horizontal.3") { showSettings = true }
                    }
                    if canUseTorch {
                        ToolbarItem(placement: .topBarTrailing) {
                            torchButton
                        }
                    }
                }
                .sheet(isPresented: $showSettings) {
                    NavigationStack { SettingsView() }
                }
                .sheet(item: $result) { result in
                    NavigationStack { ScanDetailView(result: result) }
                        .presentationDetents([.medium, .large])
                        .presentationDragIndicator(.visible)
                }
                .sensoryFeedback(.success, trigger: result?.id) { _, new in new != nil }
                .sensoryFeedback(.selection, trigger: isTorchOn)
                // Pausing the scanner for a result can switch the torch off; restore it on resume.
                .onChange(of: result == nil) { _, resumed in
                    if resumed, isTorchOn { Task { await setTorch(on: true) } }
                }
                .task {
                    // Don't ask for the camera on devices that can't scan anyway.
                    if DataScannerViewController.isSupported, cameraAccess == .notDetermined {
                        _ = await AVCaptureDevice.requestAccess(for: .video)
                        cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)
                    }
                }
                .onAppear { isVisible = true }
                .onDisappear {
                    isVisible = false
                    if isTorchOn { Task { await setTorch(on: false) } }
                }
        }
    }

    /// Clearly shows the torch state: a filled yellow button while it's on.
    @ViewBuilder
    private var torchButton: some View {
        let button = Button {
            Task { await setTorch(on: !isTorchOn) }
        } label: {
            Label("Torch", systemImage: isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
        }
        .disabled(isSwitchingTorch)
        .accessibilityValue(isTorchOn ? Text("On") : Text("Off"))
        .accessibilityHint(isTorchOn ? Text("Turns the torch off") : Text("Turns the torch on"))

        if isTorchOn {
            button
                .buttonStyle(.glassProminent)
                .tint(.yellow)
                .foregroundStyle(.black)
        } else {
            button
        }
    }

    private func setTorch(on: Bool) async {
        guard !isSwitchingTorch else { return }
        isSwitchingTorch = true
        isTorchOn = await Torch.set(on: on)
        isSwitchingTorch = false
    }

    @ViewBuilder
    private var content: some View {
        if !DataScannerViewController.isSupported {
            ContentUnavailableView(
                "Scanning not supported",
                systemImage: "camera.badge.ellipsis",
                description: Text("This device can't scan barcodes with the camera.")
            )
        } else if cameraAccess == .notDetermined {
            ProgressView()
        } else if cameraAccess != .authorized {
            ContentUnavailableView {
                Label("Camera access needed", systemImage: "camera")
            } description: {
                Text("Allow camera access in Settings to scan barcodes.")
            } actions: {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
        } else if enabledCodeTypes.isEmpty {
            ContentUnavailableView {
                Label("No barcode types enabled", systemImage: "barcode")
            } description: {
                Text("Turn on at least one barcode type to start scanning.")
            } actions: {
                Button("Choose types") { showSettings = true }
            }
        } else {
            CodeScannerView(codeTypes: enabledCodeTypes, isScanning: isVisible && result == nil && !showSettings) { scanned in
                if result == nil { result = scanned }
            }
            // Recreate the scanner when the set of enabled types changes.
            .id(enabledCodeTypes)
            .ignoresSafeArea()
        }
    }
}

#Preview {
    ScanView()
}
