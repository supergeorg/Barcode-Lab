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
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @State private var result: ScanResult?
    @State private var showSettings = false
    /// Lets the Barcode types sheet grow out of its toolbar button and shrink back into it.
    @Namespace private var settingsTransition
    @State private var torch = TorchController()
    /// False while another tab is showing, so the camera isn't left running off-screen.
    @State private var isVisible = false
    @State private var cameraAccess = AVCaptureDevice.authorizationStatus(for: .video)
    /// Set when the camera couldn't start, for example because another app is using it.
    @State private var isCameraUnavailable = false
    /// Changing this recreates the scanner, for "Try again".
    @State private var scannerGeneration = 0

    private var enabledCodeTypes: [CodeType] {
        ScannerSettings.enabledCodeTypes(disabled: ScannerSettings.decode(disabledStorage))
    }

    /// The torch only helps when the live scanner is on screen.
    private var canUseTorch: Bool {
        #if DEBUG && targetEnvironment(simulator)
            if ScannerDemo.isActive { return true }
        #endif
        return Torch.isAvailable && cameraAccess == .authorized && DataScannerViewController.isSupported && !isCameraUnavailable
    }

    var body: some View {
        NavigationStack {
            // No title: it sits on top of the camera feed, where it's hard to read,
            // and the selected tab already says where you are.
            content
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Barcode types", systemImage: "slider.horizontal.3") { showSettings = true }
                            .matchedTransitionSource(id: "settings", in: settingsTransition)
                            .accessibilityIdentifier("barcodeTypes")
                    }
                    if canUseTorch {
                        ToolbarItem(placement: .topBarTrailing) {
                            torchButton
                        }
                    }
                }
                .sheet(isPresented: $showSettings) {
                    NavigationStack { SettingsView() }
                        .navigationTransition(.zoom(sourceID: "settings", in: settingsTransition))
                }
                .sheet(item: $result) { result in
                    NavigationStack { ScanDetailView(result: result) }
                        .presentationDetents([.medium, .large])
                        .presentationDragIndicator(.visible)
                }
                .sensoryFeedback(.success, trigger: result?.id) { _, new in new != nil }
                .sensoryFeedback(.selection, trigger: torch.isOn)
                // Pausing the scanner for a result can switch the torch off; restore it on resume.
                .onChange(of: result == nil) { _, resumed in
                    if resumed, torch.isOn { Task { await torch.set(on: true) } }
                }
                // The system turns the torch off in the background; show what's really lit on return.
                .onChange(of: scenePhase) { _, phase in
                    guard phase == .active else { return }
                    // Whatever took the camera, such as a call, may be over by now.
                    if isCameraUnavailable { restartScanner() }
                    Task { await torch.refresh() }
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
                    if torch.isOn || torch.isSwitching { Task { await torch.set(on: false) } }
                }
        }
    }

    /// Builds a fresh scanner after the camera was unavailable.
    private func restartScanner() {
        isCameraUnavailable = false
        scannerGeneration += 1
    }

    /// Clearly shows the torch state: a filled yellow button while it's on.
    ///
    /// The two branches are deliberate: SwiftUI can only change a button's style by
    /// returning a different view. The symbol transition keeps the swap smooth.
    @ViewBuilder
    private var torchButton: some View {
        let button = Button {
            Task { await torch.toggle() }
        } label: {
            Label("Torch", systemImage: torch.isOn ? "flashlight.on.fill" : "flashlight.off.fill")
                .contentTransition(.symbolEffect(.replace))
        }
        .disabled(torch.isSwitching)
        .accessibilityValue(torch.isOn ? Text("On") : Text("Off"))
        .accessibilityHint(torch.isOn ? Text("Turns the torch off") : Text("Turns the torch on"))

        if torch.isOn {
            button
                .buttonStyle(.glassProminent)
                .tint(.yellow)
                .foregroundStyle(.black)
        } else {
            button
        }
    }

    @ViewBuilder
    private var content: some View {
        #if DEBUG && targetEnvironment(simulator)
            if ScannerDemo.isActive {
                DemoCameraView { result = ScannerDemo.result }
            } else {
                liveContent
            }
        #else
            liveContent
        #endif
    }

    @ViewBuilder
    private var liveContent: some View {
        if !DataScannerViewController.isSupported {
            ContentUnavailableView(
                "Scanning not supported",
                systemImage: "camera.badge.ellipsis",
                description: Text("This device can't scan barcodes with the camera.")
            )
        } else if cameraAccess == .notDetermined {
            ProgressView()
        } else if cameraAccess == .restricted {
            // Screen Time or device management blocks the camera; Settings can't fix it.
            ContentUnavailableView(
                "Camera access is restricted",
                systemImage: "camera",
                description: Text("Screen Time or a device management profile blocks the camera, so this app can't scan.")
            )
        } else if cameraAccess != .authorized {
            ContentUnavailableView {
                Label("Camera access needed", systemImage: "camera")
            } description: {
                Text("Allow camera access in Settings to scan barcodes.")
            } actions: {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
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
        } else if isCameraUnavailable {
            ContentUnavailableView {
                Label("Camera unavailable", systemImage: "video.slash")
            } description: {
                Text("The camera couldn't start. Close other apps that use the camera, then try again.")
            } actions: {
                Button("Try again") { restartScanner() }
            }
        } else {
            CodeScannerView(
                codeTypes: enabledCodeTypes,
                isScanning: isVisible && result == nil && !showSettings,
                onScan: { scanned in
                    if result == nil { result = scanned }
                },
                onUnavailable: { isCameraUnavailable = true }
            )
            // Recreate the scanner when the set of enabled types changes, or on "Try again".
            .id(ScannerIdentity(codeTypes: enabledCodeTypes, generation: scannerGeneration))
            // The camera preview fills the screen; the only controls on it are the
            // scanner's own highlights, and the toolbar stays in the safe area.
            .ignoresSafeArea()
        }
    }
}

/// Identity of the live scanner: a new value builds a fresh `DataScannerViewController`.
private struct ScannerIdentity: Hashable {
    var codeTypes: [CodeType]
    var generation: Int
}

#Preview {
    ScanView()
}
