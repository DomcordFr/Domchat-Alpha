import XCTest
@testable import DomChatContracts

@MainActor
final class DomChatContractTests: XCTestCase {
    func testColdStartPrimeDefaultsToGenerical() {
        let store = MockSettingsStore()
        let customId = UUID()
        store.selectedAssistantId = customId
        store.primeColdStartDefaultAssistant()
        XCTAssertEqual(store.selectedAssistantId, DomChatDefaults.defaultAssistantID)
    }

    func testContextBudgetTokenMath() {
        let config = ContextBudgetConfig(
            maxContextTokens: 100_000,
            maxResponseTokens: 4_000,
            characterSystemBudgetPercent: 25,
            chatHistoryBudgetPercent: 60,
            memoryLorebookBudgetPercent: 15
        )
        XCTAssertEqual(config.availableInputTokens, 96_000)
        XCTAssertEqual(config.characterSystemTokenBudget, 24_000)
        XCTAssertEqual(config.chatHistoryTokenBudget, 57_600)
        XCTAssertEqual(config.memoryLorebookTokenBudget, 14_400)
    }

    func testBundledCatalogLoadsAllPresetsAndModelFamilies() {
        let presets = DomChatCatalog.shared.allSelectableProviderPresets
        XCTAssertEqual(presets.first?.id, "nanogpt")
        XCTAssertGreaterThanOrEqual(presets.count, 64)
        XCTAssertTrue(presets.contains(where: { $0.id == "comfyui" }))
        XCTAssertEqual(DomChatCatalog.fallbackTTSPresets.count, 11)
        let resolved = DomChatCatalog.shared.resolveModelMetadata(modelId: "deepseek-reasoner")
        XCTAssertTrue(resolved.supportsReasoning)
    }

    func testDisplaySettingBackwardCompatibleDecoding() throws {
        let legacyJSON = #"{"themeId":"oled_liquid_glass","chatMessageStyle":"IMMERSIVE"}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(DisplaySetting.self, from: legacyJSON)
        XCTAssertEqual(decoded.chatMessageStyle, .messenger)
        XCTAssertTrue(decoded.enableUIHaptics)
    }
}
