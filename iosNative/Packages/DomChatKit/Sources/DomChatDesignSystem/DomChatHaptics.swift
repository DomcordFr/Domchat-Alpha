import UIKit
import DomChatContracts

@MainActor
public final class DomChatHaptics: HapticPerforming {
    private let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private let heavyGenerator = UIImpactFeedbackGenerator(style: .heavy)
    private let selectionGenerator = UISelectionFeedbackGenerator()
    private let notificationGenerator = UINotificationFeedbackGenerator()

    public init() {
        selectionGenerator.prepare()
        lightGenerator.prepare()
    }

    public func perform(_ pattern: HapticPattern, enabled: Bool) {
        guard enabled else { return }
        switch pattern {
        case .tick:
            selectionGenerator.selectionChanged()
            selectionGenerator.prepare()
        case .pop:
            lightGenerator.impactOccurred(intensity: 0.72)
            lightGenerator.prepare()
        case .thud:
            heavyGenerator.impactOccurred(intensity: 0.85)
            heavyGenerator.prepare()
        case .success:
            notificationGenerator.notificationOccurred(.success)
            notificationGenerator.prepare()
        case .error:
            notificationGenerator.notificationOccurred(.error)
            notificationGenerator.prepare()
        }
    }
}
