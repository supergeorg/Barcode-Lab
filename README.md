# Barcode Lab

A small iOS app for reading and creating barcodes. It runs entirely on the device: no network access, no accounts, no analytics and no scan history.

## Features

**Scan**

- Live camera scanning with VisionKit's `DataScannerViewController`.
- Reads 24 symbologies, including QR, Micro QR, Aztec, Data Matrix, PDF417, MicroPDF417, EAN-8/13, UPC-E, Code 39/93/128, ITF-14, Codabar, GS1 DataBar and MSI Plessey. Each type can be switched on or off under **Barcode types**.
- A detail sheet for every scan:
  - **Content**: the decoded text, with copy and share.
  - **Code**: the symbology, its family, whether it carries GS1 data, whether its colours are inverted, and scan confidence.
  - **Structure**: technical details where the code exposes them, such as QR version and error correction level, or Data Matrix ECC version.
  - **Supplemental**: EAN/UPC add-ons and GS1 composite data.
  - **Raw bytes**: a hex dump of the payload.
- Torch toggle for scanning in the dark.

**Languages**

- English, plus all other official EU languages: Bulgarian, Croatian, Czech, Danish, Dutch, Estonian, Finnish, French, German, Greek, Hungarian, Irish, Italian, Latvian, Lithuanian, Maltese, Polish, Portuguese (Portugal), Romanian, Slovak, Slovenian, Spanish and Swedish.
- Also Arabic, Chinese (Simplified and Traditional), Hindi, Japanese, Korean, Norwegian Bokmål, Portuguese (Brazil), Turkish and Ukrainian.
- Translations live in `Localizable.xcstrings` and `InfoPlist.xcstrings` (permission prompts). They were machine-written and haven't been reviewed by native speakers yet.

**Create**

- Generates QR, Aztec, PDF417 and Code 128 codes with Core Image.
- Per-type options, such as QR error correction.
- Copy the image, share it, or save it to Photos.

## App Store

- Name: **Barcode Lab** (a brand name, the same in every language)
- Subtitle: **Check and create barcodes** (25 of 30 characters)

The rest of the listing is in `AppStore/`; copy it into App Store Connect by hand. The Xcode project, target, scheme, folders and bundle identifier (`georgmeissner.Barcode-Scanner`) keep the old "Barcode Scanner" name; only the name shown on the Home Screen (`CFBundleDisplayName`) changed.

## Requirements

- Xcode 27 or later
- iOS / iPadOS 27 or later
- A real device for scanning. The camera scanner and Vision barcode detection don't work in the Simulator.

## Building

1. Open `Barcode Scanner.xcodeproj` in Xcode.
2. Select the **Barcode Scanner** scheme and your device.
3. Set your own development team under *Signing & Capabilities* if you aren't the original author.
4. Build and run (⌘R).

There are no dependencies to install. The app uses Apple frameworks only.

## Testing

Tests use Swift Testing and live in `Barcode ScannerTests/`.

```sh
xcodebuild test \
  -project "Barcode Scanner.xcodeproj" \
  -scheme "Barcode Scanner" \
  -destination "platform=iOS,name=<your device>"
```

The round-trip tests (generate a code, then detect it with Vision) are skipped in the Simulator. They run on a real device, or on an Apple silicon Mac:

```sh
xcodebuild test \
  -project "Barcode Scanner.xcodeproj" \
  -scheme "Barcode Scanner" \
  -destination "platform=macOS,arch=arm64,variant=Designed for iPad" \
  -only-testing:"Barcode ScannerTests"
```

UI tests live in `Barcode ScannerUITests/` and run in the Simulator, on iPhone and iPad.

## Project layout

| Path | What it holds |
| --- | --- |
| `Barcode Scanner/Barcode_ScannerApp.swift` | App entry point and the Scan / Create tab view |
| `Barcode Scanner/ScanView.swift` | Scan tab: camera, torch, permission and empty states |
| `Barcode Scanner/Scanner.swift` | `UIViewControllerRepresentable` wrapper around `DataScannerViewController` |
| `Barcode Scanner/Formatting.swift` | Locale-aware percent and byte count formatting used inside translated strings |
| `Barcode Scanner/Localizable.xcstrings` | String Catalog with every UI string and its translations |
| `Barcode Scanner/ScanResult.swift` | Model for a scanned code and its technical details |
| `Barcode Scanner/ScanDetailView.swift` | Detail sheet shown after a scan |
| `Barcode Scanner/CodeType.swift` | Supported symbologies, their names and categories, and scanner settings |
| `Barcode Scanner/SettingsView.swift` | Barcode type toggles |
| `Barcode Scanner/PrivacyPolicyView.swift` | Privacy policy, opened from About |
| `Barcode Scanner/AboutView.swift` | Name, version and privacy policy, opened from the end of the barcode types list |
| `Barcode Scanner/Torch.swift` | Torch control, off the main thread |
| `Barcode Scanner/CreateView.swift` | Create tab |
| `Barcode Scanner/BarcodeGenerator.swift` | Core Image code generation |
| `AppStore/` | Listing text and the release guide |
| `PRIVACY.md`, `SUPPORT.md` | Public pages the App Store links to |
| `Barcode Scanner/ScannerDemo.swift` | Drawn camera scene for screenshots, only in Simulator debug builds |
| `Design/AppIcon/Concepts/generate_concepts.py` | Source script for the app icon and the icon concepts |

## App icon

The icon is a Liquid Glass icon in Icon Composer format (`Barcode Scanner/AppIcon.icon`): a QR code and a PDF417 card fanned behind a Code 128 label, three of the codes the app creates, each encoding "Barcode Lab". Xcode renders the glass and the default, dark, tinted and clear appearances from it. The flattened PNGs in `AppIcon.appiconset` are a fallback. `Design/AppIcon/preview.png` shows Icon Composer's renders of all four appearances.

The icon and the other concepts in `Design/AppIcon/Concepts` are generated, so edit the script (or open the `.icon` in Icon Composer) rather than the files. The fallback PNGs are rendered with Node and the preinstalled Playwright Chromium:

```sh
python3 Design/AppIcon/Concepts/generate_concepts.py Design/AppIcon/Concepts --app-icon "Barcode Scanner/AppIcon.icon"
node Design/AppIcon/Concepts/render_previews.js Design/AppIcon/Concepts /tmp/icon-previews --fallback "Barcode Scanner/Assets.xcassets/AppIcon.appiconset"
```

See `Design/AppIcon/Concepts/README.md` for real Liquid Glass renders with Icon Composer's `ictool`.

## Privacy

- The camera is used only to read barcodes. Frames never leave the device.
- Photo library access is add-only and used only when you save a created code.
- Nothing is stored except your barcode type selection and the last open tab.
