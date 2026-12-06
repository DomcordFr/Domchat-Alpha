import SwiftUI
import DomChatContracts
import DomChatDesignSystem

public struct DomChatRootPlaceholderView: View {
    public init() {}

    public var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 12) {
                Text("DomChat")
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                Text("Native iOS 26 Liquid Glass Scaffold")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.65))
            }
        }
        .preferredColorScheme(.dark)
    }
}
