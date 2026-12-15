# App icon concepts

The app icon concepts, each an Icon Composer document (`<Name>.icon`: `icon.json` plus one flat SVG per layer). Open any of them in Icon Composer, or drop one into Xcode in place of `Barcode Scanner/AppIcon.icon`.

| Concept | Idea | Groups (front to back) |
|---|---|---|
| Magnifier | The current icon, rebuilt on the real icon.json schema | Magnifier (rim, handle, lens), Barcode |
| Viewfinder | Camera corner brackets, a barcode and a red scan beam | Beam, Barcode, Frame |
| CodeStack | A QR card behind a barcode label: scan and create | Label (bars, card), QR Card (modules, card) |
| PriceTag | A tilted price tag carrying a barcode | Barcode, Tag |
| CodeFan | Three of the codes the app creates: a real QR code (it scans as "Barcode Scanner") and a PDF417 card fanned behind a Code 128 label, on a soft sky-to-periwinkle gradient with navy ink | Code 128 label, PDF417 card, QR card |
| CodeSet | CodeFan with a real QR code (21 x 21 modules) and a PDF417 card, so all three codes are ones the app creates | Barcode label, PDF417 card, QR card |
| CodeFanLab | CodeFan with every code encoding the app name, "Barcode Lab" | Code 128 label, PDF417 card, QR card |
| CodeTrio | CodeStack with an Aztec card too, in a softer periwinkle-to-violet blend | Label, Aztec Card, QR Card |
| LabFlask | For the name "Barcode Lab": a lab flask whose liquid is a barcode, with bubbles rising, on a mint-to-teal gradient. No lettering, since iOS shows the name under the icon | Bubbles, Liquid (bars, liquid), Flask |

Following Apple's Liquid Glass icon guidance, the layers are solid single-colour shapes. Colour lives in the layer fills (with dark-appearance specialisations) and the glass effects (specular, shadow, translucency, blur) are group settings, so nothing is baked into the artwork. Tinted and clear appearances are derived by the system.

## Regenerate

```sh
python3 Design/AppIcon/Concepts/generate_concepts.py Design/AppIcon/Concepts
```

## Previews

Real Liquid Glass renders come from Icon Composer's `ictool` (macOS):

```sh
ICTOOL="/Applications/Xcode.app/Contents/Applications/Icon Composer.app/Contents/Executables/ictool"
"$ICTOOL" Design/AppIcon/Concepts/Viewfinder.icon --export-image --output-file Viewfinder-Default.png \
  --platform iOS --rendition Default --width 1024 --height 1024 --scale 1
```

Renditions: `Default`, `Dark`, `TintedLight`, `TintedDark`, `ClearLight`, `ClearDark`.

`render_previews.js` makes rough flat previews with Chromium (no Mac needed): `node render_previews.js <concepts-dir> <out-dir>`. They approximate the glass and are only for quick review.
