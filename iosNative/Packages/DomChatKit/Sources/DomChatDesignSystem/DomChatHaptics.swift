import UIKit
import DomChatContracts

@MainActor
public final class DomChatHaptics: HapticPerforming {
    private let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private let softGenerator = UIImpactFeedbackGenerator(style: .soft)
    private let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private let heavyGenerator = UIImpactFeedbackGenerator(style: .heavy)
    private let selectionGenerator = UISelectionFeedbackGenerator()
    private let notificationGenerator = UINotificationFeedbackGenerator()
    private var lastTriggerTime: TimeInterval = 0

    public init() {
        selectionGenerator.prepare()
        lightGenerator.prepare()
        softGenerator.prepare()
        mediumGenerator.prepare()
    }

    public func perform(_ pattern: HapticPattern, enabled: Bool) {
        guard enabled else { return }
        let now = ProcessInfo.processInfo.systemUptime
        // Enforce 65ms debounce matching Android PremiumHaptics across high-frequency patterns
        if pattern == .tick || pattern == .selection || pattern == .scrollEdge || pattern == .pop || pattern == .dragStart {
            guard now - lastTriggerTime >= 0.065 else { return }
        }
        lastTriggerTime = now

        switch pattern {
        case .tick, .selection:
            selectionGenerator.selectionChanged()
            selectionGenerator.prepare()
        case .scrollEdge:
            lightGenerator.impactOccurred(intensity: 0.55)
            lightGenerator.prepare()
        case .dragStart:
            softGenerator.impactOccurred(intensity: 0.65)
            softGenerator.prepare()
        case .dragEnd:
            lightGenerator.impactOccurred(intensity: 0.45)
            lightGenerator.prepare()
        case .pop:
            mediumGenerator.impactOccurred(intensity: 0.72)
            mediumGenerator.prepare()
        case .send:
            mediumGenerator.impactOccurred(intensity: 0.80)
            mediumGenerator.prepare()
        case .buildup:
            softGenerator.impactOccurred(intensity: 0.48)
            softGenerator.prepare()
        case .cancel:
            lightGenerator.impactOccurred(intensity: 0.60)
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
