//
//  CodeCreator.swift
//  Barcode Scanner
//
//  Created by Georg Meißner on 03.12.26.
//

import Foundation
import Observation
import Photos
import UIKit

/// The state behind the Create tab: what to encode, and the rendered result.
///
/// Kept out of the view so the render state machine (debounce, cancellation,
/// errors) can be unit-tested.
@Observable
final class CodeCreator {
    var request = BarcodeRequest()
    private(set) var image: UIImage?
    /// PNG of `image`, encoded once per render rather than on every body pass.
    private(set) var png: Data?
    private(set) var error: BarcodeGenerationError?
    private(set) var isRendering = false
    var status: Status?

    /// Counts renders, so only the newest one may clear `isRendering`.
    private var generation = 0

    /// Call whenever `request` changes. Coalesces fast typing: once a code is on
    /// screen, it only re-renders after input pauses briefly.
    func requestChanged() async {
        if image != nil, !request.text.isEmpty {
            try? await Task.sleep(for: .milliseconds(150))
        }
        guard !Task.isCancelled else { return }
        await render()
    }

    /// Renders off the main actor; results from a superseded request are dropped.
    func render() async {
        generation += 1
        let current = generation
        // Every exit clears the spinner unless a newer render has taken over,
        // including the cancelled and empty-text paths.
        defer {
            if generation == current { isRendering = false }
        }

        status = nil
        let request = self.request
        guard !request.text.isEmpty else {
            image = nil
            png = nil
            error = .empty
            return
        }
        isRendering = true
        do {
            let rendered = try await BarcodeGenerator.render(request)
            guard !Task.isCancelled, generation == current else { return }
            image = rendered.image
            png = rendered.png
            error = nil
        } catch {
            guard !Task.isCancelled, generation == current, error != .cancelled else { return }
            image = nil
            png = nil
            self.error = error
        }
    }

    func copyImage() {
        guard let image else { return }
        UIPasteboard.general.image = image
        status = Status(String(localized: "Copied"))
    }

    func saveToPhotos() async {
        guard let png else { return }
        let access = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard access == .authorized || access == .limited else {
            status = Status(String(localized: "Allow adding photos in Settings to save codes."), isError: true, offersSettings: true)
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
    struct Status: Equatable {
        let id = UUID()
        var message: String
        var isError = false
        /// Whether the fix is in Settings, so the row offers a way there.
        var offersSettings = false

        init(_ message: String, isError: Bool = false, offersSettings: Bool = false) {
            self.message = message
            self.isError = isError
            self.offersSettings = offersSettings
        }
    }
}
