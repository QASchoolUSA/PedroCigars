import SwiftUI
import UIKit

enum CigarPhotoStore {
    /// JPEG downscale for opaque photos — keeps inventory light.
    static func data(from image: UIImage, maxDimension: CGFloat = 1200, quality: CGFloat = 0.72) -> Data? {
        let scaled = scaledImage(image, maxDimension: maxDimension)
        return scaled.jpegData(compressionQuality: quality)
    }

    /// PNG for cutouts (preserves alpha).
    static func pngData(from image: UIImage, maxDimension: CGFloat = 1200) -> Data? {
        let scaled = scaledImage(image, maxDimension: maxDimension)
        return scaled.pngData()
    }

    /// Prefers PNG when the image has transparency; otherwise JPEG.
    static func storageData(from image: UIImage, maxDimension: CGFloat = 1200) -> Data? {
        if hasTransparency(image) {
            return pngData(from: image, maxDimension: maxDimension)
        }
        return data(from: image, maxDimension: maxDimension)
    }

    /// On-device subject lift, then encode for SwiftData. Falls back to original JPEG if cutout fails.
    static func preparedStorageData(from image: UIImage) async -> Data? {
        let prepared = await CigarCutoutService.prepareDisplayPhoto(from: image)
        return storageData(from: prepared)
    }

    static func image(from data: Data?) -> UIImage? {
        guard let data else { return nil }
        return UIImage(data: data)
    }

    static func hasTransparency(_ image: UIImage) -> Bool {
        guard let cgImage = image.cgImage else { return false }
        switch cgImage.alphaInfo {
        case .first, .last, .premultipliedFirst, .premultipliedLast, .alphaOnly:
            return true
        default:
            return false
        }
    }

    static func hasTransparency(data: Data?) -> Bool {
        guard let image = image(from: data) else { return false }
        return hasTransparency(image)
    }

    private static func scaledImage(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.opaque = !hasTransparency(image)
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: target, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
    }
}

/// Band / stick photo with monogram fallback. Cutouts sit on smoke and scale to fit.
struct CigarThumbnail: View {
    let brand: String
    var photoData: Data?
    var size: CGFloat = 44
    var cornerRadius: CGFloat = 8

    private var cutout: Bool {
        CigarPhotoStore.hasTransparency(data: photoData)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(HumidorTheme.smoke)

            if let image = CigarPhotoStore.image(from: photoData) {
                if cutout {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.08)
                        .shadow(color: Color.black.opacity(0.35), radius: 3, y: 1)
                } else {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                }
            } else {
                Text(String(brand.prefix(1)).uppercased())
                    .font(HumidorFont.display(size > 56 ? .title2 : .headline, weight: .medium))
                    .foregroundStyle(HumidorTheme.brass)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(HumidorTheme.hairline, lineWidth: 1)
        )
        .accessibilityHidden(true)
    }
}

struct CigarHeroPhoto: View {
    let brand: String
    var photoData: Data?
    var isProcessing: Bool = false
    var onAddPhoto: () -> Void

    private var cutout: Bool {
        CigarPhotoStore.hasTransparency(data: photoData)
    }

    var body: some View {
        Button(action: onAddPhoto) {
            ZStack {
                RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                    .fill(heroFill)

                if isProcessing {
                    ProgressView()
                        .tint(HumidorTheme.brass)
                } else if let image = CigarPhotoStore.image(from: photoData) {
                    if cutout {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .padding(20)
                            .shadow(color: Color.black.opacity(0.45), radius: 10, y: 4)
                    } else {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                    }
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "camera.fill")
                            .font(.system(size: 28, weight: .light))
                            .foregroundStyle(HumidorTheme.brass)
                        Text("Add stick photo")
                            .font(HumidorFont.body(.subheadline, weight: .medium))
                            .foregroundStyle(HumidorTheme.mist)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 200)
            .clipShape(RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                    .stroke(HumidorTheme.hairline, lineWidth: 1)
            )
            .overlay(alignment: .bottomTrailing) {
                if photoData != nil && !isProcessing {
                    Text("Change")
                        .font(HumidorFont.body(.caption, weight: .medium))
                        .foregroundStyle(HumidorTheme.ash)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(HumidorTheme.ink.opacity(0.72))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .padding(12)
                }
            }
        }
        .buttonStyle(HumidorPressStyle())
        .disabled(isProcessing)
        .accessibilityLabel(photoData == nil ? "Add stick photo" : "Change stick photo")
    }

    private var heroFill: some ShapeStyle {
        LinearGradient(
            colors: [
                HumidorTheme.smoke,
                HumidorTheme.walnut,
                HumidorTheme.smoke.opacity(0.92)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}
