import XCTest

@MainActor
final class DomChatScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    func testCapturePhase0VisualQASuite() {
        let scenarios: [(name: String, args: [String], waitSec: UInt32)] = [
            ("01_chat_empty", ["--skip-onboarding"], 2),
            ("02_chat_populated_oled", ["--skip-onboarding", "--seed-demo", "--surface-mode=oled", "--color-scheme=dark"], 2),
            ("03_chat_populated_frosted", ["--skip-onboarding", "--seed-demo", "--surface-mode=frosted", "--color-scheme=dark"], 2),
            ("04_chat_populated_liquid", ["--skip-onboarding", "--seed-demo", "--surface-mode=liquid", "--color-scheme=dark"], 2),
            ("05_chat_populated_light", ["--skip-onboarding", "--seed-demo", "--surface-mode=liquid", "--color-scheme=light"], 2),
            ("06_side_drawer", ["--skip-onboarding", "--seed-demo", "--open-route=drawer"], 2),
            ("07_character_hub", ["--skip-onboarding", "--seed-demo", "--open-route=characterHub"], 2),
            ("08_settings_hub", ["--skip-onboarding", "--seed-demo", "--open-route=settings"], 2),
            ("09_all_chats", ["--skip-onboarding", "--seed-demo", "--open-route=allChats"], 2),
            ("10_display_settings", ["--skip-onboarding", "--seed-demo", "--open-route=display"], 2),
            ("11_providers_settings", ["--skip-onboarding", "--seed-demo", "--open-route=providers"], 2),
            ("12_presets_settings", ["--skip-onboarding", "--seed-demo", "--open-route=presets"], 2),
            ("13_stats_screen", ["--skip-onboarding", "--seed-demo", "--open-route=stats"], 2),
            ("14_about_screen", ["--skip-onboarding", "--seed-demo", "--open-route=about"], 2),
        ]

        let app = XCUIApplication()
        for scenario in scenarios {
            app.terminate()
            app.launchArguments = scenario.args
            app.launch()
            sleep(scenario.waitSec)
            capture(name: scenario.name)
        }
    }

    private func capture(name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
