//
//  Torch.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 07.11.25.
//

import AVFoundation

/// Small wrapper around the back camera's torch.
enum Torch {
    private static var device: AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
    }

    /// Looked up once: the hardware doesn't change while the app runs.
    static let isAvailable: Bool = device?.hasTorch ?? false

    static func set(on: Bool) {
        guard let device, device.hasTorch else { return }
        do {
            try device.lockForConfiguration()
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
        } catch {
            print("Unable to change torch: \(error)")
        }
    }
}
