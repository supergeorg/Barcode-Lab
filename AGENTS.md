# AGENTS.md

Guidance for AI coding agents (and humans) working on this repository. Read this before changing code.

## What this is

Barcode Lab, a SwiftUI iOS app with two tabs. The name users see is set by `INFOPLIST_KEY_CFBundleDisplayName`; the project, target, scheme, folders and bundle identifier still say "Barcode Scanner", so keep using those paths. "Barcode Lab" is a brand name: don't translate it.

The tabs:

- **Scan**: live barcode scanning with VisionKit's `DataScannerViewController`, plus a detail sheet showing content, code type and technical structure.
- **Create**: QR, Aztec, PDF417 and Code 128 generation with Core Image, with copy, share and save to Photos.

It is for personal use today and may go to the App Store later, so keep it review-ready: no private APIs, accurate usage descriptions, nothing that would need a privacy label beyond "Data Not Collected".

## Hard rules

These are product decisions by the owner. Don't break them, and don't propose changes that would, without asking first.

1. **Fully offline.** No network calls of any kind: no `URLSession`, no web views loading remote content, no remote config, no crash reporting or analytics services.
2. **No scan history.** Scanned content is shown and then forgotten. Don't persist payloads to disk, `UserDefaults`, SwiftData, iCloud, the pasteboard (except when the user taps Copy) or logs.
3. **No third-party libraries.** No Swift packages, CocoaPods or vendored code. Apple frameworks only (SwiftUI, VisionKit, Vision, Core Image, AVFoundation, Photos, UIKit where SwiftUI falls short).
4. **Minimal stored state.** The only persisted setting today is the set of disabled barcode types (`ScannerSettings`, via `@AppStorage`) and the selected tab (`@SceneStorage`). Ask before adding more.

## Toolchain and settings

- Xcode 27, iOS / iPadOS 27 deployment target, iPhone and iPad.
- Swift 6 language mode with strict concurrency.
- `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` and approachable concurrency are on. Types are main-actor by default; mark pure value types and helpers that run off the main thread `nonisolated` (see `BarcodeGenerator.swift`).
- The project uses file-system synchronized groups: new files in `Barcode Scanner/` join the target automatically. You don't need to edit `project.pbxproj` to add a file.
- Don't commit changes under `xcuserdata/` or signing changes (`DEVELOPMENT_TEAM`).

## Code conventions

- Format with the repo's `.swift-format` (4-space indentation, ordered imports, `private` for file-scoped declarations, trailing commas in multi-line collections). Run `swift format -i -r "Barcode Scanner" "Barcode ScannerTests"` if available.
- Prefer SwiftUI and modern APIs for iOS 27: `Tab` in `TabView`, `Button(role: .close)`, `ShareLink`, `LabeledContent`, `ContentUnavailableView`, Observation over `ObservableObject`.
- Keep heavy work off the main thread. Code rendering runs in `BarcodeGenerator.render(_:)` (async, off the main actor); torch changes run off the main thread in `Torch.swift`.
- Use typed throws with a small error enum for user-facing errors, and give each case a readable `errorDescription` (see `BarcodeGenerationError`).
- Doc comments use `///` and start with a one-line summary. Comment the *why*, not the *what*.
- `CodeType` raw values are persisted keys. Never rename or reorder in a way that changes a raw value.
- User-facing text: sentence case, plain language, no jargon in primary labels. Technical detail belongs in the detail sheet's Structure section.
- Localization: every user-facing string must be translatable and translated. SwiftUI literals (`Text("…")`, `Button("…")`) are localized automatically; strings built in models or returned as `String` must use `String(localized:)`. Watch for ternaries passed as a `value:` or into a `String` parameter, which are not localized.
  - Add each new string to `Barcode Scanner/Localizable.xcstrings` (permission prompts go in `InfoPlist.xcstrings`) with a translation for every language listed in `knownRegions`. Russian is deliberately not supported; don't add it.
  - Keep numbers out of keys: interpolate `percentText` / `byteCountText` from `Formatting.swift` (or another `FormatStyle`) so each locale formats them, and use positional specifiers (`%1$@`, `%2$@`) in translations that reorder arguments.
  - Symbology names (QR, EAN-13, Code 128, …) stay untranslated.
  - The catalog generates Swift symbols (`STRING_CATALOG_GENERATE_SYMBOLS`), so a key must not be a Swift keyword such as `Type`, `Default` or `Self`. Use a descriptive key with `String(localized: "…", defaultValue: "…")` instead.
- Accessibility: every image and icon-only button needs a label; support Dynamic Type and dark mode; keep controls readable over the live camera.

## Design

The owner uses the Axiom skill on their Mac for iOS design guidance (Human Interface Guidelines, SwiftUI patterns, Liquid Glass). When working on UI, follow its recommendations and Apple's HIG. If you can run Axiom, use it to review UI changes.

## Build and test

```sh
# Build
xcodebuild build \
  -project "Barcode Scanner.xcodeproj" \
  -scheme "Barcode Scanner" \
  -destination "generic/platform=iOS"

# Test (real device required for the Vision round-trip tests)
xcodebuild test \
  -project "Barcode Scanner.xcodeproj" \
  -scheme "Barcode Scanner" \
  -destination "platform=iOS,name=<device name>"
```

- Tests use **Swift Testing** (`import Testing`, `@Test`, `#expect`), not XCTest. Unit tests live in `Barcode ScannerTests/`, UI tests in `Barcode ScannerUITests/`.
- Vision and `DataScannerViewController` don't work in the Simulator, so `generatedCodeScansBack` and `scannedQRReportsStructure` are skipped there. Before merging changes to `BarcodeGenerator` or `ScanResult`, run them on a device or on an Apple silicon Mac with `-destination "platform=macOS,arch=arm64,variant=Designed for iPad" -only-testing:"Barcode ScannerTests"`.
- In UI tests, find tabs with `app.buttons["scanTab"]` and `app.buttons["createTab"]`. The iPad's floating tab bar isn't a `tabBars` element.
- Building needs macOS and Xcode. In a Linux or cloud environment you can't compile or run tests; say so in your PR instead of claiming the change was tested.
- When you add a generator type or a symbology, add it to the round-trip test arguments and to `CodeTypeTests` expectations.

## App icon

The app icon is an Icon Composer document, `Barcode Scanner/AppIcon.icon` (icon.json + SVG layers), which Xcode uses for the Liquid Glass icon. It is the CodeFanLab concept from `Design/AppIcon/Concepts`. The PNGs in `Assets.xcassets/AppIcon.appiconset` are flattened fallbacks. Both are generated. Edit `Design/AppIcon/Concepts/generate_concepts.py` and regenerate:

```sh
python3 Design/AppIcon/Concepts/generate_concepts.py Design/AppIcon/Concepts --app-icon "Barcode Scanner/AppIcon.icon"
node Design/AppIcon/Concepts/render_previews.js Design/AppIcon/Concepts /tmp/icon-previews --fallback "Barcode Scanner/Assets.xcassets/AppIcon.appiconset"
```

- Use only keys Icon Composer understands in `icon.json` (check by opening the bundle in Icon Composer or exporting it with `ictool`; unknown keys are silently ignored).
- Keep layers flat single-colour shapes. Colour goes in layer fills, glass effects in group settings; don't bake in shadows, highlights or blur.
- The scripts are design tools, not part of the app, so they are the one place outside Apple frameworks. The Python script needs only the standard library; the preview script needs Playwright.
- Verify icon changes with Icon Composer renders (Default, Dark, TintedDark, ClearLight) on a Mac before merging.

## App Store

`AppStore/` holds the listing text and the release guide. `PRIVACY.md` and `SUPPORT.md` are the public pages the App Store links to, so don't move or rename them. When behaviour or stored data changes, update the listing, `PRIVACY.md` and `PrivacyPolicyView.swift` together: App Review compares them.

## Pull requests

- Keep PRs focused, one feature or fix each.
- Describe what changed for the user, and state how it was tested (device, Simulator, or not built).
- Update `README.md` when features change, and this file when conventions or constraints change.
