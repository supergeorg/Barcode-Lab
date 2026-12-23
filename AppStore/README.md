# App Store release

Everything App Store Connect asks for, ready to copy. None of this is part of the app.

| File | Use |
| --- | --- |
| `listing-en.md`, `listing-de.md` | Name, subtitle, keywords and description |

The two required links point to files in this public repository. They work once the files are on `main`, and the repository has to stay public:

- **Privacy Policy URL:** https://github.com/supergeorg/Barcode-Scanner/blob/main/PRIVACY.md
- **Support URL:** https://github.com/supergeorg/Barcode-Scanner/blob/main/SUPPORT.md

## Answers for App Store Connect

- **Bundle ID:** `georgmeissner.Barcode-Scanner`. It can't be changed after the app record is created.
- **Version:** 1.0, build 1. Raise `CURRENT_PROJECT_VERSION` for every further upload.
- **Category:** Utilities. Secondary: Productivity.
- **Copyright:** 2026 Georg Meißner
- **App privacy:** Data Not Collected.
- **Age rating:** answer No or None to everything. The app opens no web pages and has no user content, chat, ads or purchases.
- **Export compliance:** already declared in the build (`ITSAppUsesNonExemptEncryption` is No).
- **Content rights:** no third-party content.
- **EU trader status (DSA):** a personal declaration only the account holder can make.
- **Mac and Apple Vision Pro availability:** consider turning both off. Live scanning needs an iPhone or iPad camera; elsewhere only Create works.
- **Accessibility labels:** Dark Interface has been looked at in the Simulator. Try VoiceOver and Larger Text on a device through both tabs before claiming them.

**Notes for App Review:**

> No account or internet connection is needed. To try the Scan tab, point the camera at any barcode, or create a code in the Create tab on one device and scan it with another. The Scan tab needs a real iPhone or iPad with a camera. The privacy policy is in the app under Scan > Barcode types (top left) > About > Privacy policy.

## Screenshots

Apple needs one set for iPhone and one for the 13-inch iPad. This captures the Scan tab, a scan result, the Create tab and the barcode types in the Simulator:

```sh
TEST_RUNNER_APP_STORE_SCREENSHOTS=1 xcodebuild test \
  -project "Barcode Scanner.xcodeproj" -scheme "Barcode Scanner" \
  -destination "platform=iOS Simulator,name=iPhone Air" \
  -destination "platform=iOS Simulator,name=iPad Air 13-inch (M4)" \
  -only-testing:"Barcode ScannerUITests/AppStoreScreenshotTests" \
  -resultBundlePath screenshots.xcresult
xcrun xcresulttool export attachments --path screenshots.xcresult --output-path screenshots
```

For another language, add `TEST_RUNNER_APP_STORE_LANGUAGE=de-DE` in front.

The Simulator has no camera, so the Scan tab shows a drawn parcel from `ScannerDemo.swift` instead. That code is only compiled into debug builds for the Simulator. The result on screen is what Vision reports for the same code.

## Before uploading

1. Run the tests, including the round-trip tests on the Mac or a device (see `AGENTS.md`).
2. On an iPhone and an iPad, try: first launch and the camera prompt, denying the camera, a scan, the torch, switching apps while scanning, saving to Photos.
3. In Xcode, choose Product > Archive, then Distribute App > App Store Connect.
