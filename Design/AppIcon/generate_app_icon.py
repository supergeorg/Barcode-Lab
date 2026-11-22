"""Generates the Liquid Glass app icon.

Outputs:
  * ``AppIcon.icon`` — an Icon Composer document (icon.json + SVG layers).
    Xcode renders the real Liquid Glass material from it, including the
    default, dark and tinted (mono) appearances.
  * Flattened 1024 px PNGs for the asset catalog fallback and previews.
    These approximate the glass look (refraction, rim light, shadow) so the
    icon can be reviewed without Xcode.

Concept: a 1D barcode with a QR "finder eye" lens sitting on top of it.
The lens magnifies the bars beneath it, which reads as "look closer at a
code" (scan + detail), and the pairing of a 1D and a 2D code says the app
handles both and can make them too.

Usage: python3 generate_app_icon.py <icon-bundle-dir> <png-out-dir>
"""

import json
import os
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

CANVAS = 1024

# --- Geometry (in 1024 pt canvas coordinates) -------------------------------

# Barcode bars: (x, width). Tops/bottoms rounded.
BAR_TOP, BAR_BOTTOM = 214, 700
BARS = [
    (170, 34), (226, 16), (264, 50), (336, 16), (374, 34),
    (430, 16), (468, 50), (540, 34), (596, 16), (634, 50),
    (706, 16),
]
BAR_RADIUS = 8

# QR finder eye ("lens"): outer ring + inner dot, centred right of middle.
EYE_CX, EYE_CY = 652, 636
EYE_OUTER = 372        # side length of outer square
EYE_RING = 60          # ring thickness
EYE_OUTER_R = 104      # outer corner radius
EYE_DOT = 136          # inner dot side length
EYE_DOT_R = 40


def eye_rects():
    h = EYE_OUTER / 2
    outer = (EYE_CX - h, EYE_CY - h, EYE_CX + h, EYE_CY + h, EYE_OUTER_R)
    ih = h - EYE_RING
    inner = (EYE_CX - ih, EYE_CY - ih, EYE_CX + ih, EYE_CY + ih, EYE_OUTER_R - EYE_RING * 0.7)
    d = EYE_DOT / 2
    dot = (EYE_CX - d, EYE_CY - d, EYE_CX + d, EYE_CY + d, EYE_DOT_R)
    return outer, inner, dot


def bar_rects():
    return [(x, BAR_TOP, x + w, BAR_BOTTOM, min(BAR_RADIUS, w / 2)) for x, w in BARS]


# --- SVG layers --------------------------------------------------------------


def svg_rrect(x0, y0, x1, y1, r):
    return f'<rect x="{x0:g}" y="{y0:g}" width="{x1 - x0:g}" height="{y1 - y0:g}" rx="{r:g}"/>'


def svg_doc(body):
    return (
        f'<svg xmlns="http://www.w3.org/2000/svg" width="{CANVAS}" height="{CANVAS}" '
        f'viewBox="0 0 {CANVAS} {CANVAS}">\n<g fill="#FFFFFF">\n{body}\n</g>\n</svg>\n'
    )


def bars_svg():
    return svg_doc("\n".join(svg_rrect(*r) for r in bar_rects()))


def eye_ring_svg():
    outer, inner, _ = eye_rects()
    ox0, oy0, ox1, oy1, orr = outer
    ix0, iy0, ix1, iy1, ir = inner

    def path(x0, y0, x1, y1, r, cw=True):
        if cw:
            return (f"M{x0 + r:g},{y0:g} H{x1 - r:g} A{r:g},{r:g} 0 0 1 {x1:g},{y0 + r:g} "
                    f"V{y1 - r:g} A{r:g},{r:g} 0 0 1 {x1 - r:g},{y1:g} H{x0 + r:g} "
                    f"A{r:g},{r:g} 0 0 1 {x0:g},{y1 - r:g} V{y0 + r:g} A{r:g},{r:g} 0 0 1 {x0 + r:g},{y0:g} Z")
        return (f"M{x0 + r:g},{y0:g} A{r:g},{r:g} 0 0 0 {x0:g},{y0 + r:g} V{y1 - r:g} "
                f"A{r:g},{r:g} 0 0 0 {x0 + r:g},{y1:g} H{x1 - r:g} A{r:g},{r:g} 0 0 0 {x1:g},{y1 - r:g} "
                f"V{y0 + r:g} A{r:g},{r:g} 0 0 0 {x1 - r:g},{y0:g} Z")

    d = path(ox0, oy0, ox1, oy1, orr) + " " + path(ix0, iy0, ix1, iy1, ir, cw=False)
    return svg_doc(f'<path fill-rule="evenodd" d="{d}"/>')


def eye_dot_svg():
    _, _, dot = eye_rects()
    return svg_doc(svg_rrect(*dot))


# --- Icon Composer document --------------------------------------------------


def srgb(hex_color, a=1.0):
    r, g, b = (int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5))
    return f"srgb:{r:.5f},{g:.5f},{b:.5f},{a:.5f}"


# Palette
ORANGE_TOP = "#FFB23F"
ORANGE_BOTTOM = "#FF5A1F"
DARK_TOP = "#2B2522"
DARK_BOTTOM = "#0C0A09"
ACCENT_DARK = "#FF8A3D"


def icon_json():
    def solid(default, dark=None, tinted=None):
        specs = [{"value": {"solid": default}}]
        if dark:
            specs.append({"appearance": "dark", "value": {"solid": dark}})
        if tinted:
            specs.append({"appearance": "tinted", "value": {"solid": tinted}})
        return specs

    return {
        "fill-specializations": [
            {"value": {"linear-gradient": [srgb(ORANGE_TOP), srgb(ORANGE_BOTTOM)],
                       "orientation": {"start": {"x": 0.5, "y": 0.0}, "stop": {"x": 0.5, "y": 1.0}}}},
            {"appearance": "dark",
             "value": {"linear-gradient": [srgb(DARK_TOP), srgb(DARK_BOTTOM)],
                       "orientation": {"start": {"x": 0.5, "y": 0.0}, "stop": {"x": 0.5, "y": 1.0}}}},
        ],
        # Groups are listed front to back.
        "groups": [
            {
                "name": "Lens",
                "layers": [
                    {"name": "Dot", "image-name": "EyeDot.svg", "glass": True,
                     "fill-specializations": solid(srgb("#FFFFFF"), srgb(ACCENT_DARK))},
                    {"name": "Ring", "image-name": "EyeRing.svg", "glass": True,
                     "fill-specializations": solid(srgb("#FFFFFF", 0.92), srgb(ACCENT_DARK))},
                ],
                "lighting": "combined",
                "specular": True,
                "translucency": {"enabled": True, "value": 0.35},
                "shadow": {"kind": "neutral", "opacity": 0.5},
            },
            {
                "name": "Barcode",
                "layers": [
                    {"name": "Bars", "image-name": "Bars.svg", "glass": True,
                     "opacity": 0.9,
                     "fill-specializations": solid(srgb("#FFFFFF", 0.78), srgb("#F2E6DC", 0.85))},
                ],
                "lighting": "individual",
                "specular": True,
                "translucency": {"enabled": True, "value": 0.5},
                "shadow": {"kind": "layer-color", "opacity": 0.35},
            },
        ],
        "supported-platforms": {"squares": "shared"},
    }


def write_icon_bundle(path):
    assets = os.path.join(path, "Assets")
    os.makedirs(assets, exist_ok=True)
    for name, content in [("Bars.svg", bars_svg()), ("EyeRing.svg", eye_ring_svg()),
                          ("EyeDot.svg", eye_dot_svg())]:
        with open(os.path.join(assets, name), "w") as f:
            f.write(content)
    with open(os.path.join(path, "icon.json"), "w") as f:
        json.dump(icon_json(), f, indent=2)
        f.write("\n")


# --- Flattened preview / fallback renderer ----------------------------------

SS = 2
N = CANVAS * SS


def px(v):
    return v * SS


def mask_from(rects, holes=()):
    m = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(m)
    for x0, y0, x1, y1, r in rects:
        d.rounded_rectangle([px(x0), px(y0), px(x1), px(y1)], radius=px(r), fill=255)
    for x0, y0, x1, y1, r in holes:
        d.rounded_rectangle([px(x0), px(y0), px(x1), px(y1)], radius=px(r), fill=0)
    return m


def hex_rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], dtype=np.float32)


def gradient(top, bottom):
    t = np.linspace(0, 1, N, dtype=np.float32)[:, None, None]
    g = hex_rgb(top) * (1 - t) + hex_rgb(bottom) * t
    return np.repeat(g, N, axis=1)


def f(mask):
    return np.asarray(mask, dtype=np.float32)[..., None] / 255


def blur(mask, r):
    return mask.filter(ImageFilter.GaussianBlur(px(r)))


def shifted(mask, dx, dy):
    return ImageChops.offset(mask, px(dx), px(dy))


def drop_shadow(img, mask, opacity, radius, dy, color=(0, 0, 0)):
    sh = f(blur(shifted(mask, 0, dy), radius)) * opacity
    return img * (1 - sh) + np.array(color, dtype=np.float32) * sh


def glass(img, mask, tint, tint_alpha, rim=0.9, refract=None):
    """Composites a glass shape: tinted body, rim light on the upper edge,
    soft inner shade on the lower edge."""
    m = f(mask)
    body = img
    if refract is not None:
        body = refract
    body = body * (1 - tint_alpha) + hex_rgb(tint) * tint_alpha
    # Rim light: mask minus itself shifted down-right, blurred slightly.
    edge_hi = ImageChops.subtract(mask, shifted(mask, 3, 5))
    edge_hi = f(blur(edge_hi, 1.6)) * rim
    edge_lo = ImageChops.subtract(mask, shifted(mask, -2, -4))
    edge_lo = f(blur(edge_lo, 3)) * 0.18
    body = body * (1 - edge_hi) + 255 * edge_hi
    body = body * (1 - edge_lo)
    return img * (1 - m) + body * m


def magnify(img, cx, cy, scale):
    """Scales the image about (cx, cy) — used for the lens refraction."""
    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    w = N / scale
    x0 = px(cx) - px(cx) / scale
    y0 = px(cy) - px(cy) / scale
    crop = im.crop((int(x0), int(y0), int(x0 + w), int(y0 + w))).resize((N, N), Image.BICUBIC)
    return np.asarray(crop, dtype=np.float32)


def render(appearance):
    outer, inner, dot = eye_rects()
    bars = mask_from(bar_rects())
    ring = mask_from([outer], [inner])
    dotm = mask_from([dot])
    lens_area = mask_from([outer])

    if appearance == "light":
        img = gradient(ORANGE_TOP, ORANGE_BOTTOM)
        bar_tint, bar_a = "#FFFFFF", 0.78
        ring_tint, ring_a = "#FFFFFF", 0.9
        lens_fill_a = 0.10
        shadow_col = (150, 40, 0)
    elif appearance == "dark":
        img = gradient(DARK_TOP, DARK_BOTTOM)
        bar_tint, bar_a = "#F2E6DC", 0.82
        ring_tint, ring_a = ACCENT_DARK, 0.95
        lens_fill_a = 0.06
        shadow_col = (0, 0, 0)
    else:  # tinted / mono: rendered grey on black, the system applies the tint
        img = gradient("#1C1C1E", "#000000")
        bar_tint, bar_a = "#8E8E93", 0.9
        ring_tint, ring_a = "#F2F2F7", 0.95
        lens_fill_a = 0.06
        shadow_col = (0, 0, 0)

    # Barcode layer.
    img = drop_shadow(img, bars, 0.28, 10, 10, shadow_col)
    img = glass(img, bars, bar_tint, bar_a, rim=0.55)

    # Lens: shadow, then a faint glass pane inside the ring that magnifies the
    # bars beneath it, then the ring and dot.
    img = drop_shadow(img, lens_area, 0.32, 22, 18, shadow_col)
    mag = magnify(img, EYE_CX, EYE_CY, 1.4)
    pane = f(lens_area)
    frosted = mag * (1 - lens_fill_a) + 255 * lens_fill_a
    img = img * (1 - pane) + frosted * pane
    # Specular sheen across the lens' upper-left.
    sheen = Image.new("L", (N, N), 0)
    ImageDraw.Draw(sheen).ellipse(
        [px(EYE_CX - 330), px(EYE_CY - 360), px(EYE_CX + 120), px(EYE_CY - 20)], fill=255)
    sheen = ImageChops.multiply(blur(sheen, 40), lens_area)
    s = f(sheen) * 0.16
    img = img * (1 - s) + 255 * s

    img = glass(img, ring, ring_tint, ring_a, rim=1.0)
    img = drop_shadow(img, dotm, 0.25, 8, 6, shadow_col)
    img = glass(img, dotm, ring_tint, ring_a, rim=1.0)

    out = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    return out.resize((CANVAS, CANVAS), Image.LANCZOS)


def main():
    bundle, png_dir = sys.argv[1], sys.argv[2]
    write_icon_bundle(bundle)
    os.makedirs(png_dir, exist_ok=True)
    for appearance, name in [("light", "AppIcon-Light.png"), ("dark", "AppIcon-Dark.png"),
                             ("tinted", "AppIcon-Tinted.png")]:
        render(appearance).save(os.path.join(png_dir, name))


if __name__ == "__main__":
    main()
