import XCTest

@MainActor
final class DomChatScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = true
    }

    func testCaptureCoreScreens() {
        let app = XCUIApplication()
        app.launchArguments = ["--skip-onboarding"]
        app.launch()

        // 1. Chat Home Screen
        let drawerButton = app.buttons["domchat_drawer_button"]
        _ = drawerButton.waitForExistence(timeout: 12)
        sleep(1)
        capture(name: "01_chat_home")

        // 2. Side Drawer
        if drawerButton.exists && drawerButton.isHittable {
            drawerButton.tap()
            sleep(1)
            capture(name: "02_side_drawer")

            // 3. Character Hub
            let charactersButton = app.buttons["Characters"].firstMatch
            if charactersButton.waitForExistence(timeout: 4) && charactersButton.isHittable {
                charactersButton.tap()
                sleep(2)
                capture(name: "03_character_hub")
                let backButton = app.buttons.firstMatch
                if backButton.exists && backButton.isHittable {
                    backButton.tap()
                    sleep(1)
                }
            }

            // 4. Settings Hub (reopen drawer if needed)
            if !app.buttons["domchat_settings_button"].exists && drawerButton.exists && drawerButton.isHittable {
                drawerButton.tap()
                sleep(1)
            }
            let settingsButton = app.buttons["domchat_settings_button"]
            if settingsButton.waitForExistence(timeout: 4) && settingsButton.isHittable {
                settingsButton.tap()
                sleep(2)
                capture(name: "04_settings_hub")
            }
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
