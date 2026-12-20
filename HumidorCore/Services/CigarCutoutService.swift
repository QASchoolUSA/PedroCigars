import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import UIKit
import Vision

/// On-device subject lift for stick / band photos (iOS 17+ Vision).
/// Produces a transparent cutout when a foreground subject is found; callers fall back to the original.
public enum CigarCutoutService {
    public enum CutoutError: Error, Sendable {
        case invalidImage
        case noSubject
        case maskFailed
        case renderFailed
    }

    /// Soft edge radius on the scaled mask (keeps band edges from looking chewed).
    private static let maskFeather: Float = 0.9

    /// Shared CIContext — creating one per call is expensive.
    private static let ciContext = CIContext(options: [.useSoftwareRenderer: false])

    /// Tries subject lift; returns the cutout on success, otherwise the original image.
    public static func prepareDisplayPhoto(from image: UIImage) async -> UIImage {
        do {
            return try await cutout(from: image)
        } catch {
            return image
        }
    }

    /// Lifts the foreground subject onto a transparent background. Throws when Vision finds nothing usable.
    public static func cutout(from image: UIImage) async throws -> UIImage {
        try await Task.detached(priority: .userInitiated) {
            try extractSubject(from: image)
        }.value
    }

    // MARK: - Pipeline

    private static func extractSubject(from image: UIImage) throws -> UIImage {
        let oriented = try orientedCIImage(from: image)
        let handler = VNImageRequestHandler(ciImage: oriented, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()

        do {
            try handler.perform([request])
        } catch {
            // Simulator / Neural Engine gaps — treat as no cutout.
            throw CutoutError.maskFailed
        }

        guard let observation = request.results?.first,
              !observation.allInstances.isEmpty
        else {
            throw CutoutError.noSubject
        }

        let maskBuffer: CVPixelBuffer
        do {
            maskBuffer = try observation.generateScaledMaskForImage(
                forInstances: observation.allInstances,
                from: handler
            )
        } catch {
            throw CutoutError.maskFailed
        }

        var mask = CIImage(cvPixelBuffer: maskBuffer)
        if maskFeather > 0 {
            mask = mask
                .clampedToExtent()
                .applyingFilter(
                    "CIGaussianBlur",
                    parameters: [kCIInputRadiusKey: maskFeather]
                )
                .cropped(to: mask.extent)
        }

        let blend = CIFilter.blendWithMask()
        blend.inputImage = oriented
        blend.maskImage = mask
        blend.backgroundImage = CIImage.empty()

        guard let output = blend.outputImage else {
            throw CutoutError.maskFailed
        }

        let cropped = tightCrop(output, mask: mask) ?? output

        guard let cgImage = ciContext.createCGImage(cropped, from: cropped.extent) else {
            throw CutoutError.renderFailed
        }
        return UIImage(cgImage: cgImage, scale: image.scale, orientation: .up)
    }

    private static func orientedCIImage(from image: UIImage) throws -> CIImage {
        guard let cgImage = image.cgImage else {
            // UIImage backed by CIImage (rare) — best effort.
            if let ci = CIImage(image: image) { return ci }
            throw CutoutError.invalidImage
        }
        return CIImage(cgImage: cgImage).oriented(cgImageOrientation(image.imageOrientation))
    }

    /// Crops to the opaque region of the soft mask (with a small pad).
    private static func tightCrop(_ image: CIImage, mask: CIImage) -> CIImage? {
        let extent = mask.extent.integral
        guard extent.width > 2, extent.height > 2 else { return nil }

        let maxSide: CGFloat = 256
        let scale = min(1, maxSide / max(extent.width, extent.height))
        let sampleW = max(1, Int((extent.width * scale).rounded(.down)))
        let sampleH = max(1, Int((extent.height * scale).rounded(.down)))

        var bitmap = [UInt8](repeating: 0, count: sampleW * sampleH)
        let colorSpace = CGColorSpaceCreateDeviceGray()

        let normalized = mask.transformed(
            by: CGAffineTransform(translationX: -extent.origin.x, y: -extent.origin.y)
                .scaledBy(x: scale, y: scale)
        )

        bitmap.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress else { return }
            ciContext.render(
                normalized,
                toBitmap: base,
                rowBytes: sampleW,
                bounds: CGRect(x: 0, y: 0, width: sampleW, height: sampleH),
                format: .L8,
                colorSpace: colorSpace
            )
        }

        var minX = sampleW
        var minY = sampleH
        var maxX = 0
        var maxY = 0
        let threshold: UInt8 = 12
        for y in 0..<sampleH {
            let row = y * sampleW
            for x in 0..<sampleW {
                if bitmap[row + x] > threshold {
                    minX = min(minX, x)
                    minY = min(minY, y)
                    maxX = max(maxX, x)
                    maxY = max(maxY, y)
                }
            }
        }
        guard maxX >= minX, maxY >= minY else { return nil }

        let inv = 1 / scale
        let pad: CGFloat = 8
        var crop = CGRect(
            x: extent.origin.x + CGFloat(minX) * inv - pad,
            y: extent.origin.y + CGFloat(minY) * inv - pad,
            width: CGFloat(maxX - minX + 1) * inv + pad * 2,
            height: CGFloat(maxY - minY + 1) * inv + pad * 2
        )
        crop = crop.intersection(image.extent)
        guard crop.width > 2, crop.height > 2 else { return nil }
        return image.cropped(to: crop)
    }

    private static func cgImageOrientation(_ orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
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
