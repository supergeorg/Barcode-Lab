//
//  Torch.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 07.11.25.
//

import AVFoundation
import Observation
import os

/// Small wrapper around the back camera's torch.
///
/// Locking a capture device for configuration can block while the scanner's
/// capture session is running, so all device work happens on a private serial
/// queue instead of the main thread.
nonisolated enum Torch {
    private static let queue = DispatchQueue(label: "Barcode-Scanner.torch", qos: .userInitiated)
    private static let logger = Logger(subsystem: "Barcode-Scanner", category: "Torch")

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

    /// Reads whether the torch is lit right now. The system switches it off on its
    /// own, for example when the app goes to the background.
    static func isOn() async -> Bool {
        await withCheckedContinuation { continuation in
            queue.async {
                continuation.resume(returning: backCamera()?.torchMode == .on)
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
            logger.error("Unable to change torch: \(error.localizedDescription, privacy: .public)")
        }
        return device.torchMode == .on
    }
}

/// The torch state the Scan tab shows, kept in step with the hardware.
///
/// Requests are never dropped: if one arrives while a switch is still running,
/// the latest wish is applied as soon as that switch finishes. That way turning
/// the torch off when leaving the tab always wins, even mid-toggle.
@Observable
final class TorchController {
    /// Mirrors the hardware: only set from what `Torch` reports back.
    private(set) var isOn = false
    private(set) var isSwitching = false
    /// The most recent state anyone asked for.
    private var wanted = false

    func set(on: Bool) async {
        wanted = on
        // A switch is already running; it picks up `wanted` when it finishes.
        guard !isSwitching else { return }
        isSwitching = true
        var target: Bool
        repeat {
            target = wanted
            isOn = await Torch.set(on: target)
        } while target != wanted
        isSwitching = false
    }

    func toggle() async {
        await set(on: !isOn)
    }

    /// Re-reads the hardware, for when the system may have changed it behind our back.
    func refresh() async {
        guard !isSwitching else { return }
        let actual = await Torch.isOn()
        guard !isSwitching else { return }
        isOn = actual
        wanted = actual
    }
}
