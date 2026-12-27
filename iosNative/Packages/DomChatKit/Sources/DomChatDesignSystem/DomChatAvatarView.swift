import SwiftUI
import UIKit
import ImageIO
import NukeUI
import Nuke
import DomChatContracts

/// Off-main-thread thumbnail decoder and LRU memory cache to keep scrolling at 120fps.
@MainActor
public final class DomChatImageCache {
    public static let shared = DomChatImageCache()

    private let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 180
        c.totalCostLimit = 96 * 1024 * 1024
        return c
    }()

    private init() {}

    public func cachedImage(forKey key: String) -> UIImage? {
        cache.object(forKey: key as NSString)
    }

    public func loadLocalImage(path: String, maxPixelDimension: CGFloat) async -> UIImage? {
        let roundedMax = max(64, Int(ceil(maxPixelDimension)))
        let key = "\(path)#\(roundedMax)"
        if let hit = cache.object(forKey: key as NSString) {
            return hit
        }
        let cgImage: CGImage? = await Task.detached(priority: .userInitiated) {
            let resolvedURL: URL = {
                let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
                if trimmed.hasPrefix("/") {
                    if FileManager.default.fileExists(atPath: trimmed) {
                        return URL(fileURLWithPath: trimmed)
                    }
                    let parts = trimmed.split(separator: "/")
                    if parts.count >= 2,
                       let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false) {
                        return support.appendingPathComponent("DomChat/\(parts[parts.count - 2])/\(parts[parts.count - 1])")
                    }
                    return URL(fileURLWithPath: trimmed)
                }
                if let support = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false) {
                    return support.appendingPathComponent("DomChat").appendingPathComponent(trimmed)
                }
                return URL(fileURLWithPath: trimmed)
            }()
            guard let source = CGImageSourceCreateWithURL(resolvedURL as CFURL, nil) else {
                return nil
            }
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: roundedMax,
            ]
            return CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary)
        }.value

        guard let cgImage else { return nil }
        let uiImage = UIImage(cgImage: cgImage)
        let cost = cgImage.bytesPerRow * cgImage.height
        cache.setObject(uiImage, forKey: key as NSString, cost: cost)
        return uiImage
    }
}

/// Async off-main-thread image loader for local paths and remote URLs (never calls `UIImage(contentsOfFile:)` in `View.body`).
public struct DomChatLocalImageView: View {
    private let pathOrURL: String
    private let maxPixelDimension: CGFloat
    private let contentMode: ContentMode
    private let fallbackSystemName: String?

    @State private var loadedImage: UIImage?
    @Environment(\.displayScale) private var displayScale

    public init(
        pathOrURL: String,
        maxPixelDimension: CGFloat = 520,
        contentMode: ContentMode = .fill,
        fallbackSystemName: String? = nil
    ) {
        self.pathOrURL = pathOrURL
        self.maxPixelDimension = maxPixelDimension
        self.contentMode = contentMode
        self.fallbackSystemName = fallbackSystemName
    }

    private var isRemoteURL: Bool {
        pathOrURL.hasPrefix("http://") || pathOrURL.hasPrefix("https://")
    }

    public var body: some View {
        Group {
            if isRemoteURL, let url = URL(string: pathOrURL) {
                LazyImage(url: url) { state in
                    if let image = state.image {
                        image
                            .resizable()
                            .aspectRatio(contentMode: contentMode)
                    } else {
                        placeholderView
                    }
                }
                .processors([
                    ImageProcessors.Resize(
                        size: CGSize(width: maxPixelDimension / max(1, displayScale), height: maxPixelDimension / max(1, displayScale)),
                        contentMode: contentMode == .fill ? .aspectFill : .aspectFit
                    )
                ])
            } else if let loadedImage {
                Image(uiImage: loadedImage)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                placeholderView
                    .task(id: "\(pathOrURL)#\(Int(maxPixelDimension))") {
                        let px = max(maxPixelDimension, maxPixelDimension * displayScale * 0.5)
                        let key = "\(pathOrURL)#\(max(64, Int(ceil(px))))"
                        if let cached = DomChatImageCache.shared.cachedImage(forKey: key) {
                            loadedImage = cached
                        } else {
                            loadedImage = await DomChatImageCache.shared.loadLocalImage(path: pathOrURL, maxPixelDimension: px)
                        }
                    }
            }
        }
    }

    @ViewBuilder
    private var placeholderView: some View {
        if let fallbackSystemName {
            Image(systemName: fallbackSystemName)
                .foregroundStyle(.secondary)
        } else {
            Color.clear
        }
    }
}

/// Renders an `AvatarSource` asynchronously at 120fps across app assets, local disk files,
/// remote URLs via NukeUI, emoji badges, or specular initial fallback.
public struct DomChatAvatarView: View {
    private let source: AvatarSource
    private let fallbackName: String
    private let size: CGFloat
    private let tint: Color
    private let cornerRadius: CGFloat?

    @State private var localUIImage: UIImage?
    @Environment(\.displayScale) private var displayScale
    @Environment(\.domChatPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme

    public init(
        source: AvatarSource,
        fallbackName: String,
        size: CGFloat = 32,
        tint: Color = .accentColor,
        cornerRadius: CGFloat? = nil
    ) {
        self.source = source
        self.fallbackName = fallbackName
        self.size = size
        self.tint = tint
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        let targetPixels = max(96, size * displayScale)
        let clipShape = RoundedRectangle(cornerRadius: cornerRadius ?? (size / 2.0), style: .continuous)
        ZStack {
            switch source {
            case .asset(let assetName):
                Image(assetName, bundle: .main)
                    .resizable()
                    .scaledToFill()

            case .file(let path):
                if path.hasPrefix("http://") || path.hasPrefix("https://"), let url = URL(string: path) {
                    LazyImage(url: url) { state in
                        if let image = state.image {
                            image.resizable().scaledToFill()
                        } else {
                            monogramView
                        }
                    }
                    .processors([ImageProcessors.Resize(size: CGSize(width: size, height: size), contentMode: .aspectFill)])
                } else if let cached = DomChatImageCache.shared.cachedImage(forKey: "\(path)#\(max(64, Int(ceil(targetPixels))))") {
                    Image(uiImage: cached)
                        .resizable()
                        .scaledToFill()
                } else if let localUIImage {
                    Image(uiImage: localUIImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    monogramView
                        .task(id: "\(path)#\(Int(targetPixels))") {
                            localUIImage = await DomChatImageCache.shared.loadLocalImage(
                                path: path,
                                maxPixelDimension: targetPixels
                            )
                        }
                }

            case .emoji(let emoji) where !emoji.isEmpty:
                Rectangle()
                    .fill(tint.opacity(0.20))
                    .overlay {
                        Text(emoji)
                            .font(.system(size: size * 0.52))
                    }

            default:
                monogramView
            }
        }
        .frame(width: size, height: size)
        .clipShape(clipShape)
        .overlay(
            clipShape.strokeBorder(
                colorScheme == .dark ? DomChatTokens.specularBorderSubtle : DomChatTokens.lightSpecularBorder,
                lineWidth: 0.5
            )
        )
    }

    private var monogramView: some View {
        let initial = fallbackName.trimmingCharacters(in: .whitespacesAndNewlines).first.map { String($0).uppercased() } ?? "A"
        return Rectangle()
            .fill(colorScheme == .dark ? Color.black : palette.surfaceContainerHigh)
            .overlay {
                Text(initial)
                    .font(.system(size: max(10, size * 0.42), weight: .bold))
                    .foregroundStyle(palette.onSurface)
            }
    }
}
