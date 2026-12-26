import SwiftUI
import UIKit

/// Interactive pan/pinch image cropper matching Android `CropImageScreen` (portrait `0.68`)
/// and `SquareCropImageScreen` (`1:1`).
public struct DomChatImageCropperView: View {
    public enum AspectPreset: Sendable {
        case portrait // 0.68 (character card)
        case square   // 1.0 (avatar / provider icon)
        case custom(CGFloat)

        var ratio: CGFloat {
            switch self {
            case .portrait: 0.68
            case .square: 1.0
            case .custom(let r): r
            }
        }
    }

    private let sourceImage: UIImage
    private let aspect: AspectPreset
    private let title: String
    private let onCancel: () -> Void
    private let onCrop: (UIImage) -> Void

    @Environment(\.domChatPalette) private var palette
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    public init(
        image: UIImage,
        aspect: AspectPreset = .portrait,
        title: String = "Crop Image",
        onCancel: @escaping () -> Void,
        onCrop: @escaping (UIImage) -> Void
    ) {
        self.sourceImage = image
        self.aspect = aspect
        self.title = title
        self.onCancel = onCancel
        self.onCrop = onCrop
    }

    public var body: some View {
        GeometryReader { geo in
            let cropW = min(geo.size.width - 48, (geo.size.height - 200) * aspect.ratio)
            let cropH = cropW / aspect.ratio

            ZStack {
                Color.black.ignoresSafeArea()

                VStack(spacing: 0) {
                    HStack {
                        Button("Cancel", action: onCancel)
                            .foregroundStyle(.white.opacity(0.85))
                        Spacer()
                        Text(title)
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.white)
                        Spacer()
                        Button("Apply") {
                            onCrop(renderCropped(cropSize: CGSize(width: cropW, height: cropH)))
                        }
                        .fontWeight(.bold)
                        .foregroundStyle(palette.primary)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 14)

                    Spacer()

                    ZStack {
                        Image(uiImage: sourceImage)
                            .resizable()
                            .scaledToFill()
                            .frame(width: cropW, height: cropH)
                            .scaleEffect(scale)
                            .offset(offset)
                            .gesture(
                                SimultaneousGesture(
                                    MagnificationGesture()
                                        .onChanged { v in scale = max(1.0, min(5.0, lastScale * v)) }
                                        .onEnded { _ in lastScale = scale },
                                    DragGesture()
                                        .onChanged { v in
                                            offset = CGSize(
                                                width: lastOffset.width + v.translation.width,
                                                height: lastOffset.height + v.translation.height
                                            )
                                        }
                                        .onEnded { _ in lastOffset = offset }
                                )
                            )
                    }
                    .frame(width: cropW, height: cropH)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.72), lineWidth: 1.5)
                    )

                    Spacer()

                    Text("Pinch to zoom · Drag to position")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.60))
                        .padding(.bottom, 18)

                    Button("Reset Position") {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                            scale = 1.0
                            lastScale = 1.0
                            offset = .zero
                            lastOffset = .zero
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color.white.opacity(0.14), in: Capsule())
                    .padding(.bottom, 24)
                }
            }
        }
    }

    private func renderCropped(cropSize: CGSize) -> UIImage {
        let outScale: CGFloat = 2.0
        let targetSize = CGSize(width: cropSize.width * outScale, height: cropSize.height * outScale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        return renderer.image { ctx in
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: targetSize))

            let imgSize = sourceImage.size
            let baseScale = max(cropSize.width / max(1, imgSize.width), cropSize.height / max(1, imgSize.height))
            let totalScale = baseScale * scale * outScale
            let drawW = imgSize.width * totalScale
            let drawH = imgSize.height * totalScale
            let originX = (targetSize.width - drawW) / 2.0 + offset.width * outScale
            let originY = (targetSize.height - drawH) / 2.0 + offset.height * outScale
            sourceImage.draw(in: CGRect(x: originX, y: originY, width: drawW, height: drawH))
        }
    }
}
