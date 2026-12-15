"""Generates the app icon concepts as Icon Composer documents.

Each concept is written as ``<Name>.icon`` (icon.json + one SVG per layer),
the bundle format Icon Composer and Xcode 26 open directly. The SVG layers
are flat, single-colour shapes on a 1024 pt canvas: colour comes from the
layer fills in icon.json, and the Liquid Glass material (specular, shadow,
translucency, blur) comes from the group settings, so nothing is baked in.

Concepts:
  * Magnifier   - the current icon, rebuilt on the real icon.json schema.
  * Viewfinder  - camera corner brackets, a barcode and a red scan beam.
  * CodeStack   - a QR card behind a barcode label: scan *and* create.
  * PriceTag    - a tilted price tag carrying a barcode.
  * CodeTrio    - CodeStack with an Aztec card too, in softer colours.
  * CodeFan     - QR, PDF417 and Code 128 cards fanned out, in softer colours.

The chosen concept, APP_ICON, is also the app's icon. Pass --app-icon to
write it to the app target as well.

Usage: python3 generate_concepts.py <output-dir> [--app-icon <AppIcon.icon path>]
"""

import json
import math
import os
import re
import shutil
import sys

CANVAS = 1024
C = CANVAS / 2


# --- Helpers -----------------------------------------------------------------


def srgb(hex_color, a=1.0):
    r, g, b = (int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5))
    return f"srgb:{r:.5f},{g:.5f},{b:.5f},{a:.5f}"


def vertical_gradient(top, bottom):
    return {
        "linear-gradient": [srgb(top), srgb(bottom)],
        "orientation": {"start": {"x": 0.5, "y": 0.0}, "stop": {"x": 0.5, "y": 1.0}},
    }


def background(light, dark):
    """Document fill: a vertical gradient for the light and dark appearances."""
    return [
        {"value": vertical_gradient(*light)},
        {"appearance": "dark", "value": vertical_gradient(*dark)},
    ]


def fill(light, dark=None):
    """Layer fill specialisations. Each colour is (hex, alpha)."""
    specs = [{"value": {"solid": srgb(*light)}}]
    if dark:
        specs.append({"appearance": "dark", "value": {"solid": srgb(*dark)}})
    return specs


def layer(name, light, dark=None, opacity=None):
    out = {
        "name": name,
        "image-name": f"{name}.svg",
        "glass": True,
        "fill-specializations": fill(light, dark),
    }
    if opacity is not None:
        out["opacity"] = opacity
    return out


def group(name, layers, *, shadow="neutral", shadow_opacity=0.5, translucency=None,
          blur=None, lighting="combined", specular=True):
    g = {
        "name": name,
        "layers": layers,
        "lighting": lighting,
        "specular": specular,
        "shadow": {"kind": shadow, "opacity": shadow_opacity},
    }
    if translucency is not None:
        g["translucency"] = {"enabled": True, "value": translucency}
    if blur is not None:
        g["blur-material"] = blur
    return g


def svg_doc(body, transform=None):
    inner = f'<g transform="{transform}">\n{body}\n</g>' if transform else body
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{CANVAS}" height="{CANVAS}" '
        f'viewBox="0 0 {CANVAS} {CANVAS}">\n<g fill="#FFFFFF">\n{inner}\n</g>\n</svg>\n'
    )


def rrect(x0, y0, x1, y1, r):
    return f'<rect x="{x0:g}" y="{y0:g}" width="{x1 - x0:g}" height="{y1 - y0:g}" rx="{r:g}"/>'


def circle_path(cx, cy, r, cw=True):
    s = 1 if cw else 0
    return (f"M{cx - r:g},{cy:g} A{r:g},{r:g} 0 1 {s} {cx + r:g},{cy:g} "
            f"A{r:g},{r:g} 0 1 {s} {cx - r:g},{cy:g} Z")


def rrect_path(x0, y0, x1, y1, r, cw=True):
    """A rounded rectangle as a path, so it can be combined with holes."""
    if cw:
        return (f"M{x0 + r:g},{y0:g} H{x1 - r:g} A{r:g},{r:g} 0 0 1 {x1:g},{y0 + r:g} "
                f"V{y1 - r:g} A{r:g},{r:g} 0 0 1 {x1 - r:g},{y1:g} H{x0 + r:g} "
                f"A{r:g},{r:g} 0 0 1 {x0:g},{y1 - r:g} V{y0 + r:g} A{r:g},{r:g} 0 0 1 {x0 + r:g},{y0:g} Z")
    return (f"M{x0 + r:g},{y0:g} A{r:g},{r:g} 0 0 0 {x0:g},{y0 + r:g} V{y1 - r:g} "
            f"A{r:g},{r:g} 0 0 0 {x0 + r:g},{y1:g} H{x1 - r:g} A{r:g},{r:g} 0 0 0 {x1:g},{y1 - r:g} "
            f"V{y0 + r:g} A{r:g},{r:g} 0 0 0 {x1 - r:g},{y0:g} Z")


def barcode(x_centre, y0, y1, widths, gap, radius, unit=1.0):
    """Bars laid out left to right from a list of widths, centred on x_centre."""
    widths = [w * unit for w in widths]
    gap *= unit
    total = sum(widths) + gap * (len(widths) - 1)
    x = x_centre - total / 2
    out = []
    for w in widths:
        out.append(rrect(x, y0, x + w, y1, min(radius, w / 2)))
        x += w + gap
    return "\n".join(out)


def write_bundle(out_dir, name, doc, svgs):
    path = os.path.join(out_dir, f"{name}.icon")
    if os.path.exists(path):
        shutil.rmtree(path)
    os.makedirs(os.path.join(path, "Assets"))
    with open(os.path.join(path, "icon.json"), "w") as f:
        json.dump(doc, f, indent=2)
        f.write("\n")
    for layer_name, svg in svgs.items():
        with open(os.path.join(path, "Assets", f"{layer_name}.svg"), "w") as f:
            f.write(svg)


def document(fill_specs, groups):
    return {
        "fill-specializations": fill_specs,
        "groups": groups,  # first group is frontmost
        "supported-platforms": {"squares": "shared"},
    }


WHITE = "#FFFFFF"


# --- 1. Magnifier (rebuild of the current icon) ------------------------------


def magnifier():
    # Mirror-symmetric barcode behind a magnifying glass, as in the shipped icon.
    centre_out = [44, 16, 34, 16, 44, 16, 30]
    widths = list(reversed(centre_out[1:])) + centre_out
    bars = barcode(C, 236, 788, widths, 20, 8)

    cx = cy = 456
    r_out, rim = 214, 54
    rim_d = circle_path(cx, cy, r_out) + " " + circle_path(cx, cy, r_out - rim, cw=False)
    handle_len, handle_w = 236, 88
    mid = (r_out - 16) + handle_len / 2
    hx = hy = cx + mid / math.sqrt(2)

    svgs = {
        "Rim": svg_doc(f'<path fill-rule="evenodd" d="{rim_d}"/>'),
        "Handle": svg_doc(
            f'<rect x="{hx - handle_len / 2:g}" y="{hy - handle_w / 2:g}" width="{handle_len:g}" '
            f'height="{handle_w:g}" rx="{handle_w / 2:g}" transform="rotate(45 {hx:g} {hy:g})"/>'),
        "Lens": svg_doc(f'<circle cx="{cx}" cy="{cy}" r="{r_out - rim + 2}"/>'),
        "Bars": svg_doc(bars),
    }
    accent_dark = ("#FF8A3D", 1.0)
    doc = document(
        background(("#FFB23F", "#FF5A1F"), ("#2B2522", "#0C0A09")),
        [
            group("Magnifier", [
                layer("Rim", (WHITE, 1.0), accent_dark),
                layer("Handle", (WHITE, 1.0), accent_dark),
                layer("Lens", (WHITE, 0.22), (WHITE, 0.12)),
            ], shadow="neutral", shadow_opacity=0.5, translucency=0.25),
            group("Barcode", [
                layer("Bars", (WHITE, 0.8), ("#F2E6DC", 0.85)),
            ], shadow="layer-color", shadow_opacity=0.35, translucency=0.4,
                lighting="individual", blur=0.3),
        ],
    )
    return doc, svgs


# --- 2. Viewfinder -----------------------------------------------------------


def viewfinder():
    # Corner brackets: stroked paths with round caps on a 632 pt square.
    i, arm, r, stroke = 226, 150, 64, 60
    o = CANVAS - i
    corners = [
        f"M{i},{i + arm} V{i + r} A{r},{r} 0 0 1 {i + r},{i} H{i + arm}",
        f"M{o - arm},{i} H{o - r} A{r},{r} 0 0 1 {o},{i + r} V{i + arm}",
        f"M{o},{o - arm} V{o - r} A{r},{r} 0 0 1 {o - r},{o} H{o - arm}",
        f"M{i + arm},{o} H{i + r} A{r},{r} 0 0 1 {i},{o - r} V{o - arm}",
    ]
    frame = "\n".join(
        f'<path d="{d}" fill="none" stroke="#FFFFFF" stroke-width="{stroke}" '
        f'stroke-linecap="round" stroke-linejoin="round"/>' for d in corners)

    widths = [20, 10, 30, 10, 10, 20, 30, 10, 20, 10, 30, 20, 10, 10, 30, 10, 20]
    bars = barcode(C, 336, 688, widths, 12, 5)
    beam = rrect(250, C - 18, CANVAS - 250, C + 18, 18)

    svgs = {"Beam": svg_doc(beam), "Bars": svg_doc(bars), "Frame": svg_doc(frame)}
    doc = document(
        background(("#3E8EFF", "#0B4FE0"), ("#2A2B31", "#0A0A0D")),
        [
            group("Beam", [layer("Beam", ("#FF3B30", 1.0), ("#FF453A", 1.0))],
                  shadow="layer-color", shadow_opacity=0.6),
            group("Barcode", [layer("Bars", (WHITE, 0.95), ("#64A8FF", 0.95))],
                  shadow="neutral", shadow_opacity=0.35, translucency=0.25, lighting="individual"),
            group("Frame", [layer("Frame", (WHITE, 1.0), ("#64A8FF", 1.0))],
                  shadow="neutral", shadow_opacity=0.4, lighting="individual"),
        ],
    )
    return doc, svgs


# --- 3. Code stack (scan + create) -------------------------------------------


def finder(x, y, s):
    """A QR finder pattern: ring plus centre square, top-left at (x, y), size s."""
    ring = s * 0.2
    outer = rrect_path(x, y, x + s, y + s, s * 0.26)
    hole = rrect_path(x + ring, y + ring, x + s - ring, y + s - ring, s * 0.12, cw=False)
    dot_in = s * 0.34
    dot = rrect(x + dot_in, y + dot_in, x + s - dot_in, y + s - dot_in, s * 0.08)
    return f'<path fill-rule="evenodd" d="{outer} {hole}"/>\n{dot}'


def code_stack():
    # Back: a square QR card, rotated -10 degrees, up and to the left.
    bcx, bcy, bs = 424, 418, 400
    bx0, by0 = bcx - bs / 2, bcy - bs / 2
    back_t = f"rotate(-10 {bcx} {bcy})"
    back_card = rrect(bx0, by0, bx0 + bs, by0 + bs, 76)
    pad, fs = 52, 112
    qr = [finder(bx0 + pad, by0 + pad, fs),
          finder(bx0 + bs - pad - fs, by0 + pad, fs),
          finder(bx0 + pad, by0 + bs - pad - fs, fs)]
    m = 34  # data modules in the remaining quarter
    mods = [(0, 0), (1, 1), (0, 2), (2, 0), (2, 2), (1, 3), (3, 1), (3, 3), (0, 3)]
    mx0, my0 = bx0 + bs - pad - 4 * m - 3 * 4, by0 + bs - pad - 4 * m - 3 * 4
    for cxm, cym in mods:
        x, y = mx0 + cxm * (m + 4), my0 + cym * (m + 4)
        qr.append(rrect(x, y, x + m, y + m, 9))
    # A few more data modules between the finders.
    for x, y in [(bcx - m / 2, by0 + pad + 10), (bcx - m / 2, by0 + pad + 62),
                 (bx0 + pad + 10, bcy - m / 2), (bx0 + pad + 62, bcy - m / 2)]:
        qr.append(rrect(x, y, x + m, y + m, 9))

    # Front: a landscape barcode label, down and to the right.
    fx0, fy0, fx1, fy1 = 378, 470, 818, 792
    front_card = rrect(fx0, fy0, fx1, fy1, 64)
    widths = [20, 10, 30, 10, 20, 30, 10, 20, 10, 30, 20, 10, 20]
    bars = barcode((fx0 + fx1) / 2, fy0 + 64, fy1 - 64, widths, 12, 5)

    svgs = {
        "Bars": svg_doc(bars), "Label": svg_doc(front_card),
        "QR": svg_doc("\n".join(qr), back_t), "Card": svg_doc(back_card, back_t),
    }
    ink, ink_dark = ("#3A1FB8", 1.0), ("#B3A3FF", 1.0)
    doc = document(
        background(("#8F72FF", "#4A1FD6"), ("#26232F", "#0B0A10")),
        [
            group("Label", [
                layer("Bars", ink, ink_dark),
                layer("Label", (WHITE, 1.0), ("#3A3646", 1.0)),
            ], shadow="neutral", shadow_opacity=0.55, lighting="combined"),
            group("QR Card", [
                layer("QR", ink, ink_dark),
                layer("Card", (WHITE, 0.6), ("#3A3646", 0.7)),
            ], shadow="neutral", shadow_opacity=0.35, translucency=0.35, blur=0.5),
        ],
    )
    return doc, svgs


# --- 4. Price tag ------------------------------------------------------------


def price_tag():
    t = f"rotate(-14 {C} {C}) translate(0 -8)"
    x0, x1, yb, ys = 322, 702, 838, 392  # body sides, bottom, shoulder
    apex = 186
    rb = 60
    tag = (f"M{x0},{ys} L{C - 62:g},{apex + 54} Q{C:g},{apex - 6} {C + 62:g},{apex + 54} "
           f"L{x1},{ys} V{yb - rb} A{rb},{rb} 0 0 1 {x1 - rb},{yb} H{x0 + rb} "
           f"A{rb},{rb} 0 0 1 {x0},{yb - rb} Z")
    hole = circle_path(C, 322, 34, cw=False)
    widths = [18, 9, 27, 9, 18, 27, 9, 18, 9, 27, 18]
    bars = barcode(C, 452, 764, widths, 12, 5)

    svgs = {
        "Bars": svg_doc(bars, t),
        "Tag": svg_doc(f'<path fill-rule="evenodd" d="{tag} {hole}"/>', t),
    }
    doc = document(
        background(("#3BD58A", "#06905B"), ("#212A26", "#090C0B")),
        [
            group("Barcode", [layer("Bars", ("#0B5A3C", 1.0), ("#45E3A0", 1.0))],
                  shadow="layer-color", shadow_opacity=0.3, lighting="individual"),
            group("Tag", [layer("Tag", (WHITE, 1.0), ("#36403B", 1.0))],
                  shadow="neutral", shadow_opacity=0.55, translucency=0.15),
        ],
    )
    return doc, svgs


# --- 5. Code trio (QR, Aztec and a barcode) ---------------------------------


def aztec(cx, cy, s):
    """An Aztec bullseye: two square rings and a centre square, size s."""
    out = []
    for size, r in ((s, s * 0.16), (s * 0.58, s * 0.1)):
        w = s * 0.12
        h = size / 2
        outer = rrect_path(cx - h, cy - h, cx + h, cy + h, r)
        hole = rrect_path(cx - h + w, cy - h + w, cx + h - w, cy + h - w, max(r - w, 2), cw=False)
        out.append(f'<path fill-rule="evenodd" d="{outer} {hole}"/>')
    c = s * 0.1
    out.append(rrect(cx - c, cy - c, cx + c, cy + c, c * 0.35))
    return "\n".join(out)


def code_trio():
    cs, cr, m = 300, 64, 30  # card size, corner radius, module size

    def card(cx, cy):
        return rrect(cx - cs / 2, cy - cs / 2, cx + cs / 2, cy + cs / 2, cr)

    # Back left: QR card tilted left.
    qcx, qcy, qt = 356, 420, "rotate(-12 356 420)"
    x0, y0, pad, fs = qcx - cs / 2, qcy - cs / 2, 40, 88
    qr = [finder(x0 + pad, y0 + pad, fs), finder(x0 + cs - pad - fs, y0 + pad, fs),
          finder(x0 + pad, y0 + cs - pad - fs, fs)]
    for dx, dy in [(0, 0), (1, 1), (0, 2), (2, 0), (2, 2)]:
        x, y = x0 + cs - pad - 3 * m - 8 + dx * (m + 4), y0 + cs - pad - 3 * m - 8 + dy * (m + 4)
        qr.append(rrect(x, y, x + m, y + m, 8))
    qr.append(rrect(qcx - m / 2, y0 + pad + 6, qcx + m / 2, y0 + pad + 6 + m, 8))

    # Back right: Aztec card tilted right.
    acx, acy, at = 668, 420, "rotate(12 668 420)"
    az = [aztec(acx, acy, 176)]
    ax0, ay0 = acx - cs / 2, acy - cs / 2
    for x, y in [(ax0 + 30, ay0 + 30), (ax0 + cs - 30 - m, ay0 + 30), (ax0 + 30, ay0 + cs - 30 - m),
                 (ax0 + cs - 30 - m, ay0 + cs - 30 - m), (acx - m / 2, ay0 + 30), (ax0 + 30, acy - m / 2)]:
        az.append(rrect(x, y, x + m, y + m, 8))

    # Front: barcode label, centred below.
    fx0, fy0, fx1, fy1 = 272, 520, 752, 820
    widths = [20, 10, 30, 10, 20, 30, 10, 20, 10, 30, 20, 10, 20]
    bars = barcode(C, fy0 + 62, fy1 - 62, widths, 12, 5)

    svgs = {
        "Bars": svg_doc(bars), "Label": svg_doc(rrect(fx0, fy0, fx1, fy1, 64)),
        "QR": svg_doc("\n".join(qr), qt), "QRCard": svg_doc(card(qcx, qcy), qt),
        "Aztec": svg_doc("\n".join(az), at), "AztecCard": svg_doc(card(acx, acy), at),
    }
    ink, ink_dark = ("#3B2DB0", 1.0), ("#B9B2FF", 1.0)
    card_dark = ("#3B3A52", 0.75)
    doc = document(
        # A gentle analogous blend, periwinkle to violet, instead of a strong ramp.
        background(("#86A8FF", "#7354F2"), ("#2A2940", "#0F0E1A")),
        [
            group("Label", [
                layer("Bars", ink, ink_dark),
                layer("Label", (WHITE, 1.0), ("#3B3A52", 1.0)),
            ], shadow="neutral", shadow_opacity=0.5),
            group("Aztec Card", [
                layer("Aztec", ink, ink_dark),
                layer("AztecCard", (WHITE, 0.62), card_dark),
            ], shadow="neutral", shadow_opacity=0.3, translucency=0.35, blur=0.5),
            group("QR Card", [
                layer("QR", ink, ink_dark),
                layer("QRCard", (WHITE, 0.62), card_dark),
            ], shadow="neutral", shadow_opacity=0.3, translucency=0.35, blur=0.5),
        ],
    )
    return doc, svgs


# --- 6. Code fan (QR, PDF417 and Code 128) -----------------------------------

# Real codes, so every card scans as what it shows. Generated once with the
# qrcode, pdf417gen and python-barcode packages and stored here, so this
# script needs only the standard library.

# QR code, version 1, error correction H (survives the card overlap): "QR Code".
FAN_QR = [
    "111111100010001111111",
    "100000100000101000001",
    "101110100100001011101",
    "101110100011101011101",
    "101110101011001011101",
    "100000100010101000001",
    "111111101010101111111",
    "000000001111000000000",
    "001100111011011010000",
    "101011000110101100110",
    "111011100111111001111",
    "001100010010111110000",
    "011110110000000000000",
    "000000001001101011011",
    "111111101000010110000",
    "100000100111010101111",
    "101110100100011101011",
    "101110101110010000010",
    "101110101011001001000",
    "100000100001001110001",
    "111111100111111100100",
]

# PDF417, 1 data column, security level 1, 9 rows: "PDF417".
FAN_PDF417 = [
    "11111111010101000111110101011111001111101010011111011101010111000000111111101000101001",
    "11111111010101000111101010001000001101100000111101011110101001000000111111101000101001",
    "11111111010101000110101011111000001011010000011100010101000111100000111111101000101001",
    "11111111010101000110101111001111101010000110000011011010111101111100111111101000101001",
    "11111111010101000111101011100011101111001011100111011110101110011100111111101000101001",
    "11111111010101000111110101110000101011100000100110011110101111000100111111101000101001",
    "11111111010101000111010011101111101101100001000100010100111011100000111111101000101001",
    "11111111010101000101011111100011101100010000011101010101111110111000111111101000101001",
    "11111111010101000101001101111100001001110000001011011111101001100010111111101000101001",
]

# Code 128 (set B) with check character: "Code 128".
FAN_CODE128 = "110100100001000100011010001111010100001001101011001000011011001100100111001101100111001011101001100101000011001100011101011"

# The same codes, encoding the app name "Barcode Lab" instead of each code's name.
# QR code, version 2, error correction H.
LAB_QR = [
    "1111111001101110001111111",
    "1000001001000100001000001",
    "1011101001100010101011101",
    "1011101001000101101011101",
    "1011101011000110001011101",
    "1000001001101010101000001",
    "1111111010101010101111111",
    "0000000011101101100000000",
    "0011001110001011111010000",
    "0011110011010100100101010",
    "1011101111100110110010100",
    "1110000001010111010011110",
    "0110101111111100011001101",
    "0111110100101110111110011",
    "0101101001101101100101010",
    "1010110111001110100000000",
    "0001111100111101111110110",
    "0000000010100001100011000",
    "1111111010111111101010111",
    "1000001000010100100011001",
    "1011101001100100111110001",
    "1011101011100110001010001",
    "1011101011111100010010010",
    "1000001000010000111001100",
    "1111111001100000100101111",
]

# PDF417, 1 data column, security level 1.
LAB_PDF417 = [
    "11111111010101000111101010011110001010100000100000011101010111000000111111101000101001",
    "11111111010101000111110101001100001010111110011000011111101010011100111111101000101001",
    "11111111010101000110101011111000001111110101100010011010100111110000111111101000101001",
    "11111111010101000111110101111110101101000100110000011010111101111100111111101000101001",
    "11111111010101000110101110001000001110100111001100011101011100011000111111101000101001",
    "11111111010101000111110101110000101100111110110110011110101111001000111111101000101001",
    "11111111010101000110100111001111001110001110110110010100111011100000111111101000101001",
    "11111111010101000110101111110111101100000101110010010101111110011100111111101000101001",
    "11111111010101000101001101111100001111110100110100010100110011111000111111101000101001",
    "11111111010101000101000111011100001011101111101110010100011000110000111111101000101001",
    "11111111010101000110100111001000001111000111011101011101001110011000111111101000101001",
    "11111111010101000110100010011111001100111100101100010100010000111100111111101000101001",
    "11111111010101000101000001010000001011000111000011010100001100001100111111101000101001",
]

# Code 128 (set B) with check character.
LAB_CODE128 = "110100100001000101100010010110000100100111101000010110010001111010100001001101011001000011011001100100011011101001011000010010000110111001100101100011101011"


def fan_gradient(top_left, bottom_right):
    return {
        "linear-gradient": [srgb(top_left), srgb(bottom_right)],
        "orientation": {"start": {"x": 0.15, "y": 0.0}, "stop": {"x": 0.85, "y": 1.0}},
    }


def fan_square(x, y, s):
    """A square subpath, so neighbouring modules union into one shape without seams."""
    return f"M{x:g},{y:g} h{s:g} v{s:g} h{-s:g} Z"


def fan_qr(x0, y0, size, matrix=FAN_QR):
    """The QR matrix as one path, size pt wide, top-left at (x0, y0)."""
    n = len(matrix)
    m = size / n
    bleed = 0.4  # overlap so the union has no hairline gaps
    parts = [fan_square(x0 + c * m - bleed / 2, y0 + r * m - bleed / 2, m + bleed)
             for r, row in enumerate(matrix) for c, bit in enumerate(row) if bit == "1"]
    return f'<path d="{" ".join(parts)}"/>'


def module_runs(bits, x0, unit, y0, y1, bleed=0.3):
    """Bars for one row of modules ("1" = bar), merging neighbouring bars."""
    out = []
    for m in re.finditer("1+", bits):
        x = x0 + m.start() * unit
        w = (m.end() - m.start()) * unit
        out.append(f'<rect x="{x - bleed / 2:g}" y="{y0:g}" width="{w + bleed:g}" height="{y1 - y0:g}"/>')
    return out


def fan_pdf417(x0, y0, x1, y1, rows=FAN_PDF417):
    """The PDF417 symbol, stretched to fill the box. Rows touch, as in print."""
    unit = (x1 - x0) / len(rows[0])
    rh = (y1 - y0) / len(rows)
    out = []
    for i, bits in enumerate(rows):
        # A little overlap between rows so the start and stop columns are seamless.
        out += module_runs(bits, x0, unit, y0 + i * rh - 0.2, y0 + (i + 1) * rh + 0.2)
    return "\n".join(out)


def fan_code128(x0, y0, x1, y1, bits=FAN_CODE128):
    return "\n".join(module_runs(bits, x0, (x1 - x0) / len(bits), y0, y1))


def code_fan(qr_matrix=FAN_QR, pdf_rows=FAN_PDF417, code128=FAN_CODE128):
    # Back left: a QR card. Middle right: a PDF417 card. Front: a Code 128 label.
    # These are three of the four codes the app's Create tab makes.
    qcx, qcy, qs = 336, 412, 336
    q_t = f"rotate(-11 {qcx} {qcy})"
    qx0, qy0 = qcx - qs / 2, qcy - qs / 2
    qpad = 42
    qr = fan_qr(qx0 + qpad, qy0 + qpad, qs - 2 * qpad, qr_matrix)

    pcx, pcy, pw, ph = 668, 440, 404, 268
    p_t = f"rotate(6 {pcx} {pcy})"
    px0, py0 = pcx - pw / 2, pcy - ph / 2
    pdf = fan_pdf417(px0 + 26, py0 + 40, px0 + pw - 26, py0 + ph - 40, pdf_rows)

    fx0, fy0, fx1, fy1 = 272, 566, 752, 820
    bars = fan_code128(fx0 + 30, fy0 + 48, fx1 - 30, fy1 - 48, code128)

    svgs = {
        "Bars": svg_doc(bars), "Label": svg_doc(rrect(fx0, fy0, fx1, fy1, 60)),
        "PDF417": svg_doc(pdf, p_t), "PDFCard": svg_doc(rrect(px0, py0, px0 + pw, py0 + ph, 56), p_t),
        "QR": svg_doc(qr, q_t), "QRCard": svg_doc(rrect(qx0, qy0, qx0 + qs, qy0 + qs, 60), q_t),
    }
    ink, ink_dark = ("#1F2F6B", 1.0), ("#AFC4FF", 1.0)
    card_dark = "#323849"
    doc = document(
        [
            {"value": fan_gradient("#8CC8FF", "#6B63F2")},
            {"appearance": "dark", "value": fan_gradient("#232838", "#0B0C14")},
        ],
        [
            group("Code 128 label", [
                layer("Bars", ink, ink_dark),
                layer("Label", (WHITE, 1.0), (card_dark, 1.0)),
            ], shadow="neutral", shadow_opacity=0.5),
            group("PDF417 card", [
                layer("PDF417", ink, ink_dark),
                layer("PDFCard", (WHITE, 0.85), (card_dark, 0.85)),
            ], shadow="neutral", shadow_opacity=0.4, translucency=0.2, blur=0.4),
            group("QR card", [
                layer("QR", ink, ink_dark),
                layer("QRCard", (WHITE, 0.85), (card_dark, 0.8)),
            ], shadow="neutral", shadow_opacity=0.3, translucency=0.25, blur=0.5),
        ],
    )
    return doc, svgs

# --- 7. Code set (QR, PDF417 and a barcode) ---------------------------------

# A real version 1 QR code (21 x 21 modules, error correction L) for "SCAN",
# so the card reads as a genuine QR code rather than a QR-like doodle.
QR_SCAN = [
    "#######..#.##.#######",
    "#.....#..###..#.....#",
    "#.###.#.##.##.#.###.#",
    "#.###.#..#.#..#.###.#",
    "#.###.#...#.#.#.###.#",
    "#.....#.....#.#.....#",
    "#######.#.#.#.#######",
    "........##.##........",
    "###.########.##...#..",
    "######..#.....#..#.#.",
    "#.#...##.#..#...##...",
    "#..###.####...#..##.#",
    "#....##.#.#.#.#.##.#.",
    "........#.##.#.#.#.#.",
    "#######.####.###...##",
    "#.....#.#..###.###.##",
    "#.###.#.#.##.###..#.#",
    "#.###.#...#...#...##.",
    "#.###.#.#.#.#...#...#",
    "#.....#.##....#...###",
    "#######.##..#.#.#.#.#",
]


def qr_modules(x0, y0, size, matrix=QR_SCAN):
    """Draws a QR matrix: finder patterns as rings, data as merged runs."""
    n = len(matrix)
    m = size / n
    out = []
    finders = [(0, 0), (0, n - 7), (n - 7, 0)]
    for r, c in finders:
        fx, fy = x0 + c * m, y0 + r * m
        outer = rrect_path(fx, fy, fx + 7 * m, fy + 7 * m, m * 1.2)
        hole = rrect_path(fx + m, fy + m, fx + 6 * m, fy + 6 * m, m * 0.5, cw=False)
        out.append(f'<path fill-rule="evenodd" d="{outer} {hole}"/>')
        out.append(rrect(fx + 2 * m, fy + 2 * m, fx + 5 * m, fy + 5 * m, m * 0.6))

    def in_finder(r, c):
        return any(fr <= r < fr + 8 and fc - 1 <= c < fc + 8 for fr, fc in finders) or \
            any(fr - 1 <= r < fr + 8 and fc <= c < fc + 8 for fr, fc in finders)

    for r, row in enumerate(matrix):
        c = 0
        while c < n:
            if row[c] == "#" and not in_finder(r, c):
                start = c
                while c < n and row[c] == "#" and not in_finder(r, c):
                    c += 1
                out.append(rrect(x0 + start * m, y0 + r * m, x0 + c * m, y0 + (r + 1) * m, m * 0.3))
            else:
                c += 1
    return "\n".join(out)


def pdf417(x0, y0, x1, y1, rows=7):
    """A stylised PDF417 symbol: start and stop columns that run through
    every row, with varied data bars in between."""
    unit = (x1 - x0) / 64
    row_gap = unit * 0.9
    row_h = ((y1 - y0) - row_gap * (rows - 1)) / rows
    start = [8, 1, 1, 1, 1, 1, 1, 3]       # PDF417 start pattern (bar, space, ...)
    stop = [7, 1, 1, 3, 1, 1, 1, 2, 1]     # PDF417 stop pattern
    seed = 7
    out = []
    for r in range(rows):
        y = y0 + r * (row_h + row_gap)
        # Data: alternating bars and spaces, widths 1-4 units, filling the middle.
        data = []
        total = 64 - sum(start) - sum(stop) - 2
        while total > 0:
            seed = (seed * 1103515245 + 12345) % 2 ** 31
            w = min(1 + seed % 4, total)
            data.append(w)
            total -= w
        if len(data) % 2:  # an even count keeps the stop pattern starting on a bar
            data.append(0)
        pattern = start + [1] + data + [1] + stop
        x, bar = x0, True
        for w in pattern:
            if bar and w:
                out.append(rrect(x, y, x + w * unit, y + row_h, min(unit * 0.35, row_h / 2)))
            x += w * unit
            bar = not bar
    return "\n".join(out)


def code_set():
    # Back left: QR card. Back right: PDF417 card. Front: Code 128 label.
    cs = 300
    qcx, qcy, pcx, pcy = 360, 400, 664, 400
    q_t, p_t = f"rotate(-10 {qcx} {qcy})", f"rotate(10 {pcx} {pcy})"
    qx0, qy0 = qcx - cs / 2, qcy - cs / 2
    px0, py0 = pcx - cs / 2, pcy - cs / 2
    pad = 40

    qr = qr_modules(qx0 + pad, qy0 + pad, cs - 2 * pad)
    pdf = pdf417(px0 + pad - 8, py0 + pad + 18, px0 + cs - pad + 8, py0 + cs - pad - 18, rows=5)

    fx0, fy0, fx1, fy1 = 292, 548, 732, 812
    widths = [18, 9, 27, 9, 18, 27, 9, 18, 9, 27, 18, 9, 18]
    bars = barcode(C, fy0 + 56, fy1 - 56, widths, 11, 5)

    svgs = {
        "Bars": svg_doc(bars), "Label": svg_doc(rrect(fx0, fy0, fx1, fy1, 60)),
        "PDF417": svg_doc(pdf, p_t), "PDF417Card": svg_doc(rrect(px0, py0, px0 + cs, py0 + cs, 62), p_t),
        "QR": svg_doc(qr, q_t), "QRCard": svg_doc(rrect(qx0, qy0, qx0 + cs, qy0 + cs, 62), q_t),
    }
    ink, ink_dark = ("#1F2F6B", 1.0), ("#AFC4FF", 1.0)
    card_dark = "#323849"
    doc = document(
        [
            {"value": fan_gradient("#8CC8FF", "#6B63F2")},
            {"appearance": "dark", "value": fan_gradient("#232838", "#0B0C14")},
        ],
        [
            group("Barcode label", [
                layer("Bars", ink, ink_dark),
                layer("Label", (WHITE, 1.0), (card_dark, 1.0)),
            ], shadow="neutral", shadow_opacity=0.5),
            group("PDF417 card", [
                layer("PDF417", ink, ink_dark),
                layer("PDF417Card", (WHITE, 0.8), (card_dark, 0.85)),
            ], shadow="neutral", shadow_opacity=0.4, translucency=0.2, blur=0.4),
            group("QR card", [
                layer("QR", ink, ink_dark),
                layer("QRCard", (WHITE, 0.8), (card_dark, 0.85)),
            ], shadow="neutral", shadow_opacity=0.3, translucency=0.2, blur=0.4),
        ],
    )
    return doc, svgs


# --- 8. Lab flask ("Barcode Lab") ---------------------------------------------


def lab_flask():
    # An Erlenmeyer flask whose liquid is a barcode, with bubbles rising: the
    # app as a lab for codes. No lettering: iOS shows the name under the icon.
    neck_l, neck_r, lip_top, shoulder = 448, 576, 186, 420
    base_l, base_r, base_y, foot = 262, 762, 760, 806
    flask = (f"M{neck_l},{lip_top + 40} V{shoulder} L{base_l},{base_y} "
             f"Q{base_l - 20},{foot} {base_l + 44},{foot} H{base_r - 44} "
             f"Q{base_r + 20},{foot} {base_r},{base_y} L{neck_r},{shoulder} V{lip_top + 40} Z")
    lip = rrect(neck_l - 30, lip_top, neck_r + 30, lip_top + 52, 26)

    # Liquid: the lower part of the flask, inset from the glass.
    inset, surface = 34, 548
    slope = (base_l - neck_l) / (base_y - shoulder)  # x change per y on the left wall

    def inner_left(y):
        return neck_l + slope * (y - shoulder) + inset

    il_s, il_b = inner_left(surface), inner_left(base_y - 6)
    ir_s, ir_b = 2 * C - il_s, 2 * C - il_b
    bottom = foot - inset + 6
    liquid = (f"M{il_s:g},{surface} H{ir_s:g} L{ir_b:g},{base_y - 6} "
              f"Q{ir_b + 12:g},{bottom} {ir_b - 40:g},{bottom} H{il_b + 40:g} "
              f"Q{il_b - 12:g},{bottom} {il_b:g},{base_y - 6} Z")

    # Bars: a mirror-symmetric barcode that fits inside the liquid at its top edge.
    y_top, y_bot = surface + 64, bottom - 30
    room = 2 * (C - inner_left(y_top)) - 2 * 22
    half = [10, 20, 10, 30, 10, 20]
    widths = list(reversed(half)) + [30] + half
    unit = room / (sum(widths) + 12 * (len(widths) - 1))
    bars = [barcode(C, y_top, y_bot, widths, 12, 5, unit=unit)]

    bubbles = "\n".join([
        '<circle cx="490" cy="500" r="24"/>',
        '<circle cx="550" cy="440" r="16"/>',
        '<circle cx="516" cy="352" r="11"/>',
    ])

    svgs = {
        "Bubbles": svg_doc(bubbles),
        "Bars": svg_doc("\n".join(bars)),
        "Liquid": svg_doc(f'<path d="{liquid}"/>'),
        "Flask": svg_doc(f'<path d="{flask}"/>\n{lip}'),
    }
    ink, ink_dark = ("#0E4F5C", 1.0), ("#7FE8D2", 1.0)
    doc = document(
        [
            {"value": fan_gradient("#7FE3C9", "#2C8FB0")},
            {"appearance": "dark", "value": fan_gradient("#1D2E30", "#081112")},
        ],
        [
            group("Bubbles", [layer("Bubbles", (WHITE, 0.9), ("#7FE8D2", 0.9))],
                  shadow="layer-color", shadow_opacity=0.3, translucency=0.3),
            group("Liquid", [
                layer("Bars", ink, ink_dark),
                layer("Liquid", (WHITE, 1.0), ("#2B4446", 1.0)),
            ], shadow="neutral", shadow_opacity=0.35),
            group("Flask", [layer("Flask", (WHITE, 0.45), (WHITE, 0.16))],
                  shadow="neutral", shadow_opacity=0.45, translucency=0.5, blur=0.6),
        ],
    )
    return doc, svgs


CONCEPTS = {
    "Magnifier": magnifier,
    "Viewfinder": viewfinder,
    "CodeStack": code_stack,
    "PriceTag": price_tag,
    "CodeTrio": code_trio,
    "CodeFan": code_fan,
    "CodeFanLab": lambda: code_fan(LAB_QR, LAB_PDF417, LAB_CODE128),
    "CodeSet": code_set,
    "LabFlask": lab_flask,
}


# The concept the app ships with.
APP_ICON = "CodeFan"


def main():
    args = sys.argv[1:]
    app_icon = None
    if "--app-icon" in args:
        i = args.index("--app-icon")
        app_icon = args[i + 1]
        del args[i:i + 2]
    out_dir = args[0] if args else os.path.dirname(os.path.abspath(__file__))
    os.makedirs(out_dir, exist_ok=True)
    for name, build in CONCEPTS.items():
        doc, svgs = build()
        write_bundle(out_dir, name, doc, svgs)
        print(f"wrote {name}.icon")
    if app_icon:
        parent, bundle = os.path.split(os.path.abspath(app_icon))
        doc, svgs = CONCEPTS[APP_ICON]()
        write_bundle(parent, os.path.splitext(bundle)[0], doc, svgs)
        print(f"wrote {APP_ICON} to {app_icon}")


if __name__ == "__main__":
    main()
