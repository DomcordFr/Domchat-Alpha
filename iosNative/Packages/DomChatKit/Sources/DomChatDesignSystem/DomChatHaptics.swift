import UIKit
import DomChatContracts

@MainActor
public final class DomChatHaptics: HapticPerforming {
    private let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private let heavyGenerator = UIImpactFeedbackGenerator(style: .heavy)
    private let selectionGenerator = UISelectionFeedbackGenerator()
    private let notificationGenerator = UINotificationFeedbackGenerator()
    private var lastTriggerTime: TimeInterval = 0

    public init() {
        selectionGenerator.prepare()
        lightGenerator.prepare()
        mediumGenerator.prepare()
    }

    public func perform(_ pattern: HapticPattern, enabled: Bool) {
        guard enabled else { return }
        let now = ProcessInfo.processInfo.systemUptime
        // Enforce 65ms debounce matching Android PremiumHaptics unless completion/error event
        if pattern == .tick || pattern == .pop {
            guard now - lastTriggerTime >= 0.065 else { return }
        }
        lastTriggerTime = now

        switch pattern {
        case .tick:
            selectionGenerator.selectionChanged()
            selectionGenerator.prepare()
        case .pop:
            mediumGenerator.impactOccurred(intensity: 0.72)
            mediumGenerator.prepare()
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
