//
//  Helper.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 07.11.25.
//

import AVFoundation

func checkForTorch() -> Bool {
    guard let device = AVCaptureDevice.default(for: .video) else { return false }
    return device.hasTorch
}

func getFrontCameraAvailable() -> Bool {
    let devices = AVCaptureDevice.DiscoverySession.init(deviceTypes: [.builtInWideAngleCamera, .builtInDualCamera], mediaType: AVMediaType.video, position: .front).devices
    return devices.count > 0
}
