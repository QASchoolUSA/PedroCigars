import SwiftUI
import UIKit
import Vision

struct BandPhotoCaptureResult {
    var texts: [String]
    var image: UIImage?
}

struct BandPhotoCaptureView: View {
    var onCapture: (BandPhotoCaptureResult) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var isProcessing = false
    @State private var showSourcePicker = false
    @State private var showLibraryPicker = false
    @State private var showCameraPicker = false
    @State private var errorMessage: String?
    @State private var alignScale: CGFloat = 1
    @State private var alignOffset: CGSize = .zero
    @State private var previewSize: CGSize = CGSize(width: 1, height: 300)

    private let previewHeight: CGFloat = 300

    var body: some View {
        NavigationStack {
            ZStack {
                CHCTheme.bg.ignoresSafeArea()
                VStack(spacing: 16) {
                    Text("Photograph the ring")
                        .font(HumidorFont.display(.title2, weight: .medium))
                        .foregroundStyle(CHCTheme.text)
                    Text(image == nil
                         ? "Center the ring in the guide. A plain, contrasting surface helps lift the stick from the background — all processing stays on this phone."
                         : "Pinch and drag so the band sits in the guide, then identify.")
                        .font(HumidorFont.body(.subheadline))
                        .foregroundStyle(CHCTheme.muted)
                        .multilineTextAlignment(.center)

                    ZStack {
                        RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                            .fill(CHCTheme.panel)
                            .frame(height: previewHeight)
                            .overlay(
                                RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous)
                                    .stroke(CHCTheme.line, lineWidth: 1)
                            )

                        if let image {
                            AlignableBandImage(
                                image: image,
                                scale: $alignScale,
                                offset: $alignOffset
                            )
                            .frame(height: previewHeight)
                        } else {
                            VStack(spacing: 10) {
                                Image(systemName: "camera.viewfinder")
                                    .font(.system(size: 36, weight: .light))
                                    .foregroundStyle(CHCTheme.muted)
                                Text("Ring facing the lens, good light")
                                    .font(HumidorFont.body(.subheadline))
                                    .foregroundStyle(CHCTheme.muted)
                            }
                        }

                        BandCropGuide()
                            .allowsHitTesting(false)
                    }
                    .frame(height: previewHeight)
                    .clipShape(RoundedRectangle(cornerRadius: HumidorTheme.panelRadius, style: .continuous))
                    .background(
                        GeometryReader { geo in
                            Color.clear
                                .onAppear { previewSize = geo.size }
                                .onChange(of: geo.size) { _, size in previewSize = size }
                        }
                    )

                    HStack(spacing: 12) {
                        Button(image == nil ? "Take / choose photo" : "Retake") {
                            showSourcePicker = true
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        Button(isProcessing ? "Reading…" : "Identify") {
                            Task { await process() }
                        }
                        .buttonStyle(BrassButtonStyle())
                        .disabled(image == nil || isProcessing)
                    }

                    if image != nil {
                        Button("Reset alignment") {
                            withAnimation(.easeOut(duration: 0.2)) {
                                alignScale = 1
                                alignOffset = .zero
                            }
                        }
                        .font(HumidorFont.body(.subheadline, weight: .medium))
                        .foregroundStyle(HumidorTheme.mist)
                        .frame(minHeight: 44)
                    }

                    #if DEBUG
                    Button("Use sample band text") {
                        onCapture(BandPhotoCaptureResult(
                            texts: ["Padron", "1964 Anniversary", "Diplomatico"],
                            image: alignedImageForResult()
                        ))
                    }
                    .font(HumidorFont.body(.subheadline, weight: .medium))
                    .foregroundStyle(HumidorTheme.mist)
                    .frame(minHeight: 44)
                    #else
                    if AppConfig.shared.isDemoMode {
                        Button("Use sample band text") {
                            onCapture(BandPhotoCaptureResult(
                                texts: ["Padron", "1964 Anniversary", "Diplomatico"],
                                image: alignedImageForResult()
                            ))
                        }
                        .font(HumidorFont.body(.subheadline, weight: .medium))
                        .foregroundStyle(HumidorTheme.mist)
                        .frame(minHeight: 44)
                    }
                    #endif

                    if let errorMessage {
                        Text(errorMessage)
                            .font(HumidorFont.body(.subheadline))
                            .foregroundStyle(HumidorTheme.warning)
                    }
                }
                .padding(HumidorTheme.pagePadding)
            }
            .navigationTitle("Cigar ring")
            .navigationBarTitleDisplayMode(.inline)
            .chcNavigationChrome()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .confirmationDialog("Cigar ring photo", isPresented: $showSourcePicker, titleVisibility: .visible) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("Take photo") {
                        showCameraPicker = true
                    }
                }
                Button("Choose from library") {
                    showLibraryPicker = true
                }
                Button("Cancel", role: .cancel) {}
            }
            .sheet(isPresented: $showLibraryPicker) {
                ImagePicker(image: $image, sourceType: .photoLibrary)
            }
            .fullScreenCover(isPresented: $showCameraPicker) {
                ImagePicker(image: $image, sourceType: .camera)
                    .ignoresSafeArea()
            }
            .onChange(of: image) { _, newImage in
                guard newImage != nil else { return }
                if newImage?.imageOrientation != .up, let normalized = newImage?.normalizedUpOrientation() {
                    image = normalized
                    return
                }
                alignScale = 1
                alignOffset = .zero
            }
        }
    }

    @MainActor
    private func process() async {
        guard image != nil else { return }
        isProcessing = true
        defer { isProcessing = false }

        let aligned = alignedImageForResult()
        guard let aligned, let cgImage = aligned.cgImage else { return }

        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = true

        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
            let texts = (request.results ?? [])
                .compactMap { $0.topCandidates(1).first?.string }
                .filter { $0.count >= 2 }

            // Visual path can still run with empty OCR; confirm step handles empty candidates.
            if texts.isEmpty {
                errorMessage = "Couldn’t read text — trying visual match only."
            } else {
                errorMessage = nil
            }
            onCapture(BandPhotoCaptureResult(texts: texts, image: aligned))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Crops the live preview to the band guide window using the user’s pan/zoom.
    private func alignedImageForResult() -> UIImage? {
        guard let image else { return nil }
        return BandAlignCropper.crop(
            image: image,
            containerSize: previewSize,
            scale: alignScale,
            offset: alignOffset
        ) ?? image
    }
}

/// Interactive pan + pinch so the band can sit in the dashed guide.
private struct AlignableBandImage: View {
    let image: UIImage
    @Binding var scale: CGFloat
    @Binding var offset: CGSize

    @State private var dragStart: CGSize = .zero
    @State private var pinchStart: CGFloat = 1

    private let minScale: CGFloat = 1
    private let maxScale: CGFloat = 4

    var body: some View {
        GeometryReader { geo in
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: geo.size.width, height: geo.size.height)
                .scaleEffect(scale)
                .offset(offset)
                .clipped()
                .contentShape(Rectangle())
                .gesture(
                    SimultaneousGesture(
                        DragGesture()
                            .onChanged { value in
                                offset = CGSize(
                                    width: dragStart.width + value.translation.width,
                                    height: dragStart.height + value.translation.height
                                )
                            }
                            .onEnded { _ in
                                dragStart = offset
                                clampOffset(in: geo.size)
                            },
                        MagnificationGesture()
                            .onChanged { value in
                                let next = min(max(pinchStart * value, minScale), maxScale)
                                scale = next
                            }
                            .onEnded { _ in
                                pinchStart = scale
                                clampOffset(in: geo.size)
                            }
                    )
                )
                .onAppear {
                    dragStart = offset
                    pinchStart = scale
                }
        }
    }

    private func clampOffset(in size: CGSize) {
        let maxX = size.width * 0.45 * scale
        let maxY = size.height * 0.45 * scale
        let clamped = CGSize(
            width: min(max(offset.width, -maxX), maxX),
            height: min(max(offset.height, -maxY), maxY)
        )
        offset = clamped
        dragStart = clamped
    }
}

/// Maps the on-screen band guide + transform back into image pixels.
enum BandAlignCropper {
    static func crop(
        image: UIImage,
        containerSize: CGSize,
        scale: CGFloat,
        offset: CGSize
    ) -> UIImage? {
        guard containerSize.width > 1, containerSize.height > 1 else { return image }
        guard let cgImage = image.cgImage else { return image }

        let imageSize = CGSize(width: cgImage.width, height: cgImage.height)
        let fill = max(containerSize.width / imageSize.width, containerSize.height / imageSize.height)
        let drawn = CGSize(width: imageSize.width * fill * scale, height: imageSize.height * fill * scale)

        let originX = (containerSize.width - drawn.width) / 2 + offset.width
        let originY = (containerSize.height - drawn.height) / 2 + offset.height

        let band = BandCropGuide.bandRect(in: containerSize)
        // Slightly taller than the dashed window so OCR still sees context.
        let padY = band.height * 0.35
        let padX = band.width * 0.04
        let viewCrop = CGRect(
            x: band.minX - padX,
            y: band.minY - padY,
            width: band.width + padX * 2,
            height: band.height + padY * 2
        ).intersection(CGRect(origin: .zero, size: containerSize))

        let imageCrop = CGRect(
            x: (viewCrop.minX - originX) / (fill * scale),
            y: (viewCrop.minY - originY) / (fill * scale),
            width: viewCrop.width / (fill * scale),
            height: viewCrop.height / (fill * scale)
        ).integral

        let clamped = imageCrop.intersection(CGRect(origin: .zero, size: imageSize))
        guard clamped.width > 8, clamped.height > 8,
              let cropped = cgImage.cropping(to: clamped)
        else { return image }

        return UIImage(cgImage: cropped, scale: image.scale, orientation: .up)
    }
}

/// Horizontal band frame to guide framing the cigar ring.
struct BandCropGuide: View {
    var body: some View {
        GeometryReader { geo in
            let band = Self.bandRect(in: geo.size)

            ZStack {
                // Dim outside the band window
                Rectangle()
                    .fill(Color.black.opacity(0.35))
                    .mask(
                        ZStack {
                            Rectangle().fill(Color.white)
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .frame(width: band.width, height: band.height)
                                .blendMode(.destinationOut)
                        }
                        .compositingGroup()
                    )

                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(HumidorTheme.brass, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .frame(width: band.width, height: band.height)

                Text("Align ring here")
                    .font(HumidorFont.body(11, weight: .medium))
                    .foregroundStyle(HumidorTheme.ash)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(HumidorTheme.ink.opacity(0.7))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .offset(y: band.height * 0.5 + 18)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    static func bandRect(in size: CGSize) -> CGRect {
        let bandHeight = min(88, size.height * 0.28)
        let bandWidth = size.width * 0.82
        return CGRect(
            x: (size.width - bandWidth) / 2,
            y: (size.height - bandHeight) / 2,
            width: bandWidth,
            height: bandHeight
        )
    }
}

struct ImagePicker: UIViewControllerRepresentable {
    @Binding var image: UIImage?
    var sourceType: UIImagePickerController.SourceType = .photoLibrary
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        let resolved: UIImagePickerController.SourceType = {
            if UIImagePickerController.isSourceTypeAvailable(sourceType) {
                return sourceType
            }
            return .photoLibrary
        }()
        picker.sourceType = resolved
        picker.allowsEditing = false
        if resolved == .camera {
            picker.cameraCaptureMode = .photo
            picker.modalPresentationStyle = .fullScreen
        }
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let parent: ImagePicker
        init(parent: ImagePicker) { self.parent = parent }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let raw = info[.originalImage] as? UIImage
            parent.image = raw?.normalizedUpOrientation() ?? raw
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

private extension UIImage {
    /// Renders the bitmap upright so crop/align math matches on-screen layout.
    func normalizedUpOrientation() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
