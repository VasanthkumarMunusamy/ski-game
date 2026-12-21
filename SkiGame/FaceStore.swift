import SwiftUI
import Vision
import UIKit

/// Stores the player's face photo entirely on-device.
/// The photo is cropped around the detected face (Vision framework),
/// saved as a PNG in the app's Documents folder, and never leaves the phone.
final class FaceStore: ObservableObject {
    @Published var faceImage: UIImage?

    private var fileURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("skier-face.png")
    }

    init() {
        if let data = try? Data(contentsOf: fileURL),
           let image = UIImage(data: data) {
            faceImage = image
        }
    }

    /// Process a newly picked photo: detect the face, crop around it with
    /// padding, persist locally, and publish for the game scene.
    func setPhoto(_ image: UIImage) {
        let cropped = Self.cropToFace(image) ?? Self.centerSquareCrop(image)
        faceImage = cropped
        if let data = cropped.pngData() {
            try? data.write(to: fileURL, options: .atomic)
        }
    }

    func clearPhoto() {
        faceImage = nil
        try? FileManager.default.removeItem(at: fileURL)
    }

    // MARK: - Face detection + crop

    private static func cropToFace(_ image: UIImage) -> UIImage? {
        guard let cgImage = image.cgImage else { return nil }
        let request = VNDetectFaceRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage,
                                            orientation: cgOrientation(image.imageOrientation),
                                            options: [:])
        do {
            try handler.perform([request])
        } catch {
            return nil
        }
        guard let face = request.results?.max(by: {
            $0.boundingBox.width * $0.boundingBox.height <
            $1.boundingBox.width * $1.boundingBox.height
        }) else { return nil }

        // Work in upright pixel space.
        let upright = normalized(image)
        guard let uprightCG = upright.cgImage else { return nil }
        let w = CGFloat(uprightCG.width)
        let h = CGFloat(uprightCG.height)

        // Vision bounding boxes are normalized with origin at bottom-left.
        let box = face.boundingBox
        let faceRect = CGRect(x: box.minX * w,
                              y: (1 - box.maxY) * h,
                              width: box.width * w,
                              height: box.height * h)

        // Square crop around the face with generous padding for hair/hat.
        let side = max(faceRect.width, faceRect.height) * 1.9
        var crop = CGRect(x: faceRect.midX - side / 2,
                          y: faceRect.midY - side / 2 - side * 0.08,
                          width: side, height: side)
        crop.origin.x = min(max(crop.origin.x, 0), max(w - side, 0))
        crop.origin.y = min(max(crop.origin.y, 0), max(h - side, 0))
        crop.size.width = min(side, w)
        crop.size.height = min(side, h)

        guard let croppedCG = uprightCG.cropping(to: crop) else { return nil }
        return UIImage(cgImage: croppedCG)
    }

    private static func centerSquareCrop(_ image: UIImage) -> UIImage {
        let upright = normalized(image)
        guard let cg = upright.cgImage else { return image }
        let side = min(cg.width, cg.height)
        let rect = CGRect(x: (cg.width - side) / 2,
                          y: (cg.height - side) / 2,
                          width: side, height: side)
        guard let cropped = cg.cropping(to: rect) else { return image }
        return UIImage(cgImage: cropped)
    }

    /// Redraw so EXIF orientation is baked into the pixels.
    private static func normalized(_ image: UIImage) -> UIImage {
        if image.imageOrientation == .up { return image }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: image.size, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: image.size))
        }
    }

    private static func cgOrientation(_ orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
