import SwiftUI
import UIKit
import NukeUI
import DomChatContracts

/// Renders an `AvatarSource` cleanly across app assets (`GenericalAvatar`), local disk images,
/// remote URLs via NukeUI, emoji badges, or specular initial fallback.
public struct DomChatAvatarView: View {
    private let source: AvatarSource
    private let fallbackName: String
    private let size: CGFloat
    private let tint: Color

    public init(
        source: AvatarSource,
        fallbackName: String,
        size: CGFloat = 36,
        tint: Color = .accentColor
    ) {
        self.source = source
        self.fallbackName = fallbackName
        self.size = size
        self.tint = tint
    }

    public var body: some View {
        ZStack {
            switch source {
            case .asset(let assetName):
                if UIImage(named: assetName, in: .main, compatibleWith: nil) != nil {
                    Image(assetName, bundle: .main)
                        .resizable()
                        .scaledToFill()
                } else {
                    monogramView
                }

            case .file(let path):
                if path.hasPrefix("http://") || path.hasPrefix("https://"), let url = URL(string: path) {
                    LazyImage(url: url) { state in
                        if let image = state.image {
                            image.resizable().scaledToFill()
                        } else {
                            monogramView
                        }
                    }
                } else if let uiImage = UIImage(contentsOfFile: path) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    monogramView
                }

            case .emoji(let emoji) where !emoji.isEmpty:
                Circle()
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
        .clipShape(Circle())
        .overlay(
            Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.5)
        )
    }

    private var monogramView: some View {
        Circle()
            .fill(tint.opacity(0.22))
            .overlay {
                Text(String(fallbackName.prefix(1)).uppercased())
                    .font(.system(size: max(10, size * 0.42), weight: .bold))
                    .foregroundStyle(.primary)
            }
    }
}
