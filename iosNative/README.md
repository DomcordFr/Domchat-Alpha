# DomChat Native iOS (`iosNative`)

Pure Swift 6 + SwiftUI + iOS 26 Liquid Glass roleplay client with 1:1 format compatibility with DomChat Android (`SillyTavern .json` presets, `Tavo .zip` regex packs, World Info Lorebooks, V2/V3 PNG Character Cards, Character Hub / DataCat, Memory RAG & Adaptive claims, Cloud/System TTS, and Android `.zip` backup import).

## Running on a Mac (Xcode 26+)

The `.xcodeproj` is generated dynamically with **XcodeGen** (not checked into git to keep merges clean):

```bash
git checkout ios-native && git pull
brew install xcodegen
cd iosNative
xcodegen generate
open DomChatIOS.xcodeproj
```

1. Select the **DomChatIOS** scheme.
2. Pick an **iPhone 16 Pro (iOS 26)** Simulator (or physical iPhone with your Apple Team selected under Signing & Capabilities).
3. Press **Cmd+R** to run or **Cmd+U** to run unit tests.

## Sideloading the CI Unsigned `.ipa`

Every push to `ios-native` builds and uploads `DomChatIOS-Unsigned.ipa` from `.github/workflows/ios-native-ci.yml`:
1. Download `DomChatIOS-Unsigned-IPA` from the GitHub Actions run summary.
2. Sign & install on your iPhone using **SideStore**, **AltStore**, or **Feather**, or archive for TestFlight from Xcode on a Mac.
