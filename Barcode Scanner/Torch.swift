//
//  Torch.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 07.11.25.
//

import AVFoundation

/// Small wrapper around the back camera's torch.
///
/// Locking a capture device for configuration can block while the scanner's
/// capture session is running, so all device work happens on a private serial
/// queue instead of the main thread.
nonisolated enum Torch {
    private static let queue = DispatchQueue(label: "Barcode-Scanner.torch", qos: .userInitiated)

    /// The back camera the scanner is most likely running on. Multi-camera phones
    /// expose a virtual device; configuring that one avoids fighting the session
    /// over one of its constituent cameras.
    private static func backCamera() -> AVCaptureDevice? {
        AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera],
            mediaType: .video,
            position: .back
        ).devices.first
    }

    /// Looked up once: the hardware doesn't change while the app runs.
    static let isAvailable: Bool = backCamera()?.hasTorch ?? false

    /// Switches the torch off the main thread and reports whether it is actually on afterwards.
    static func set(on: Bool) async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: apply(on: on))
            }
        }
    }

    private static func apply(on: Bool) -> Bool {
        guard let device = backCamera(), device.hasTorch else { return false }
        // The torch is unavailable while the device overheats or the camera isn't running.
        guard !on || device.isTorchAvailable else { return false }
        do {
            try device.lockForConfiguration()
            defer { device.unlockForConfiguration() }
            if on {
                try device.setTorchModeOn(level: AVCaptureDevice.maxAvailableTorchLevel)
            } else {
                device.torchMode = .off
            }
        } catch {
            print("Unable to change torch: \(error)")
        }
        return device.torchMode == .on
    }
}
