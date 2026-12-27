import SwiftUI
import UIKit
import DomChatContracts

/// Physics-based swipe-to-delete row matching Android `PhysicsSwipeToDelete.kt`:
/// - `0.6x` drag friction (`0.15x` when delete is locked, springing back with `.thud`)
/// - `35pt` magnetic unlock detent with haptic feedback & `132pt` reveal distance
/// - Smooth corner-radius morphing (`10pt -> 20pt` on unlock)
/// - Revealed OLED `Close` + `#FF3B30` `Delete` circular action buttons
public struct DomChatPhysicsSwipeToDelete<Content: View>: View {
    private let deleteEnabled: Bool
    private let baseCornerRadius: CGFloat
    private let onDelete: () -> Void
    private let content: () -> Content

    @State private var offsetX: CGFloat = 0
    @State private var dragStartOffset: CGFloat = 0
    @State private var isUnlocked = false
    @State private var crossedThreshold = false
    @Environment(\.domChatHapticsEnabled) private var hapticsEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let revealDistance: CGFloat = 128
    private let unlockThreshold: CGFloat = 35

    public init(
        deleteEnabled: Bool = true,
        baseCornerRadius: CGFloat = 14,
        onDelete: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.deleteEnabled = deleteEnabled
        self.baseCornerRadius = baseCornerRadius
        self.onDelete = onDelete
        self.content = content
    }

    public var body: some View {
        let progress = min(1.0, max(0.0, abs(offsetX) / unlockThreshold))
        let morphedRadius = baseCornerRadius + (20 - baseCornerRadius) * progress

        ZStack(alignment: .trailing) {
            if deleteEnabled && abs(offsetX) > 2 {
                HStack(spacing: 10) {
                    Button {
                        if hapticsEnabled { UISelectionFeedbackGenerator().selectionChanged() }
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.62)) {
                            offsetX = 0
                            isUnlocked = false
                            crossedThreshold = false
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(Color.black, in: Circle())
                            .overlay(Circle().strokeBorder(DomChatTokens.specularBorderSubtle, lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)

                    Button {
                        if hapticsEnabled { UINotificationFeedbackGenerator().notificationOccurred(.error) }
                        withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                            offsetX = 0
                            isUnlocked = false
                            crossedThreshold = false
                        }
                        onDelete()
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Color(rgbHex: 0xFF3B30))
                            .frame(width: 44, height: 44)
                            .background(Color.black, in: Circle())
                            .overlay(Circle().strokeBorder(Color(rgbHex: 0xFF3B30).opacity(0.45), lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.trailing, 10)
                .opacity(Double(progress))
                .scaleEffect(0.86 + 0.14 * progress)
            }

            content()
                .clipShape(RoundedRectangle(cornerRadius: morphedRadius, style: .continuous))
                .offset(x: offsetX)
                .simultaneousGesture(
                    DragGesture(minimumDistance: 14, coordinateSpace: .local)
                        .onChanged { value in
                            guard abs(value.translation.width) > abs(value.translation.height) * 1.15 else { return }
                            let friction: CGFloat = deleteEnabled ? 0.60 : 0.15
                            let proposed = dragStartOffset + value.translation.width * friction
                            offsetX = min(0, max(-revealDistance - 18, proposed))

                            let nowOver = abs(offsetX) >= unlockThreshold
                            if deleteEnabled && nowOver != crossedThreshold {
                                crossedThreshold = nowOver
                                if hapticsEnabled {
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred(intensity: nowOver ? 0.72 : 0.40)
                                }
                            }
                        }
                        .onEnded { value in
                            guard abs(value.translation.width) > 6 || isUnlocked else { return }
                            if !deleteEnabled {
                                if abs(offsetX) > 10 && hapticsEnabled {
                                    UIImpactFeedbackGenerator(style: .heavy).impactOccurred(intensity: 0.80)
                                }
                                withAnimation(.spring(response: 0.34, dampingFraction: 0.56)) {
                                    offsetX = 0
                                }
                                dragStartOffset = 0
                                return
                            }

                            let shouldUnlock = abs(offsetX) >= unlockThreshold && value.predictedEndTranslation.width < 20
                            withAnimation(reduceMotion ? .linear(duration: 0.01) : .spring(response: 0.32, dampingFraction: 0.62)) {
                                if shouldUnlock {
                                    offsetX = -revealDistance
                                    isUnlocked = true
                                    dragStartOffset = -revealDistance
                                    crossedThreshold = true
                                } else {
                                    offsetX = 0
                                    isUnlocked = false
                                    dragStartOffset = 0
                                    crossedThreshold = false
                                }
                            }
                        }
                )
        }
    }
}
