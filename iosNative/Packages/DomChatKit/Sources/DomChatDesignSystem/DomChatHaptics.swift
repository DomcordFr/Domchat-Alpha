import UIKit
import CoreHaptics
import DomChatContracts

@MainActor
public final class DomChatHaptics: HapticPerforming {
    private let lightGenerator = UIImpactFeedbackGenerator(style: .light)
    private let softGenerator = UIImpactFeedbackGenerator(style: .soft)
    private let mediumGenerator = UIImpactFeedbackGenerator(style: .medium)
    private let heavyGenerator = UIImpactFeedbackGenerator(style: .heavy)
    private let selectionGenerator = UISelectionFeedbackGenerator()
    private let notificationGenerator = UINotificationFeedbackGenerator()
    private var engine: CHHapticEngine?
    private let supportsCoreHaptics: Bool
    private var lastTriggerTime: TimeInterval = 0

    public init() {
        supportsCoreHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics
        selectionGenerator.prepare()
        lightGenerator.prepare()
        softGenerator.prepare()
        mediumGenerator.prepare()
        heavyGenerator.prepare()
        if supportsCoreHaptics {
            engine = try? CHHapticEngine()
            engine?.isAutoShutdownEnabled = true
            try? engine?.start()
        }
    }

    public func perform(_ pattern: HapticPattern, enabled: Bool) {
        guard enabled else { return }
        let now = ProcessInfo.processInfo.systemUptime
        // Enforce 65ms global debounce matching Android PremiumHaptics
        guard now - lastTriggerTime >= 0.065 else { return }
        lastTriggerTime = now

        switch pattern {
        case .tick, .selection:
            selectionGenerator.selectionChanged()
            selectionGenerator.prepare()
        case .scrollEdge:
            lightGenerator.impactOccurred(intensity: 0.55)
            lightGenerator.prepare()
        case .dragStart:
            selectionGenerator.selectionChanged()
            selectionGenerator.prepare()
        case .dragEnd:
            // Matches Android EFFECT_HEAVY_CLICK settling feel
            heavyGenerator.impactOccurred(intensity: 0.85)
            heavyGenerator.prepare()
        case .pop:
            mediumGenerator.impactOccurred(intensity: 0.72)
            mediumGenerator.prepare()
        case .send:
            if !playSendWaveform() {
                mediumGenerator.impactOccurred(intensity: 0.80)
                mediumGenerator.prepare()
            }
        case .buildup:
            // Matches Android rising waveform [0,20,30,40] / [0,80,150,255]
            if !playBuildupWaveform() {
                softGenerator.impactOccurred(intensity: 0.55)
                softGenerator.prepare()
            }
        case .cancel:
            lightGenerator.impactOccurred(intensity: 0.60)
            lightGenerator.prepare()
        case .thud:
            heavyGenerator.impactOccurred(intensity: 0.90)
            heavyGenerator.prepare()
        case .success:
            // Matches Android EFFECT_DOUBLE_CLICK crisp confirmation
            if !playDoubleTap(firstIntensity: 0.62, secondIntensity: 0.95, gap: 0.08) {
                notificationGenerator.notificationOccurred(.success)
                notificationGenerator.prepare()
            }
        case .error:
            // Matches Android sharp double buzz [0,30,50,30] / [0,200,0,200]
            if !playDoubleTap(firstIntensity: 0.82, secondIntensity: 0.82, gap: 0.08, sharpness: 0.85) {
                notificationGenerator.notificationOccurred(.error)
                notificationGenerator.prepare()
            }
        }
    }

    private func playBuildupWaveform() -> Bool {
        guard supportsCoreHaptics, let engine else { return false }
        let e1 = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.32),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.35),
            ],
            relativeTime: 0,
            duration: 0.025
        )
        let e2 = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.95),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.72),
            ],
            relativeTime: 0.055,
            duration: 0.045
        )
        return playEvents([e1, e2], on: engine)
    }

    private func playSendWaveform() -> Bool {
        guard supportsCoreHaptics, let engine else { return false }
        let e1 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.78),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.65),
            ],
            relativeTime: 0
        )
        let e2 = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: 0.38),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.25),
            ],
            relativeTime: 0.025,
            duration: 0.055
        )
        return playEvents([e1, e2], on: engine)
    }

    private func playDoubleTap(firstIntensity: Float, secondIntensity: Float, gap: TimeInterval, sharpness: Float = 0.55) -> Bool {
        guard supportsCoreHaptics, let engine else { return false }
        let e1 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: firstIntensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: 0
        )
        let e2 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: secondIntensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: gap
        )
        return playEvents([e1, e2], on: engine)
    }

    private func playEvents(_ events: [CHHapticEvent], on engine: CHHapticEngine) -> Bool {
        do {
            try engine.start()
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
            return true
        } catch {
            return false
        }
    }
}
