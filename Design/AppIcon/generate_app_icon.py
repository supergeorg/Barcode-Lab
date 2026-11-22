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

# Barcode bars, mirror-symmetric around the vertical centre line. Widths are
# listed from the centre bar outwards; every gap is BAR_GAP.
BAR_TOP, BAR_BOTTOM = 236, 788
BAR_WIDTHS_FROM_CENTRE = [44, 16, 34, 16, 44, 16, 30]
BAR_GAP = 20
BAR_RADIUS = 8

# QR finder eye ("lens"): outer ring + inner dot, centred on the canvas.
EYE_CX, EYE_CY = 512, 512
EYE_OUTER = 404        # side length of outer square
EYE_RING = 68          # ring thickness
EYE_OUTER_R = 116      # outer corner radius
EYE_DOT = 148          # inner dot side length
EYE_DOT_R = 44


def eye_rects():
    h = EYE_OUTER / 2
    outer = (EYE_CX - h, EYE_CY - h, EYE_CX + h, EYE_CY + h, EYE_OUTER_R)
    ih = h - EYE_RING
    inner = (EYE_CX - ih, EYE_CY - ih, EYE_CX + ih, EYE_CY + ih, EYE_OUTER_R - EYE_RING * 0.7)
    d = EYE_DOT / 2
    dot = (EYE_CX - d, EYE_CY - d, EYE_CX + d, EYE_CY + d, EYE_DOT_R)
    return outer, inner, dot


def bar_rects():
    centre = CANVAS / 2
    w0 = BAR_WIDTHS_FROM_CENTRE[0]
    spans = [(centre - w0 / 2, centre + w0 / 2)]
    right = centre + w0 / 2
    for w in BAR_WIDTHS_FROM_CENTRE[1:]:
        x0 = right + BAR_GAP
        spans.append((x0, x0 + w))
        spans.append((2 * centre - x0 - w, 2 * centre - x0))
        right = x0 + w
    return [(x0, BAR_TOP, x1, BAR_BOTTOM, min(BAR_RADIUS, (x1 - x0) / 2))
            for x0, x1 in sorted(spans)]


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
        "features": ["refractivity"],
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
                "blur-material": 0.6,
                "refractivity": {"enabled": True, "strength": 0.7, "depth": 0.6},
                "translucency": {"enabled": True, "value": 0.3},
                "shadow": {"kind": "neutral", "opacity": 0.5},
            },
            {
                "name": "Barcode",
                "layers": [
                    {"name": "Bars", "image-name": "Bars.svg", "glass": True,
                                          "fill-specializations": solid(srgb("#FFFFFF", 0.78), srgb("#F2E6DC", 0.85))},
                ],
                "lighting": "individual",
                "specular": True,
                "blur-material": 0.4,
                "translucency": {"enabled": True, "value": 0.45},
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


def erode(mask, r):
    # Blur-and-threshold is a fast approximation of a morphological erosion.
    return mask.filter(ImageFilter.BoxBlur(px(r))).point(lambda v: 255 if v >= 254 else 0)


def glass(img, mask, tint, tint_alpha, frost=6.0, refract_scale=1.0, centre=(512, 512)):
    """Composites a Liquid Glass shape over ``img``.

    The body shows the (optionally magnified) background through a frosted,
    tinted pane. Light comes from the top: the top-left rim gets a bright
    specular edge, the bottom-right rim a softer one (light passing through
    the glass), and the body has a soft vertical sheen.
    """
    m = f(mask)
    back = img if refract_scale == 1.0 else magnify(img, centre[0], centre[1], refract_scale)
    back_im = Image.fromarray(np.clip(back, 0, 255).astype(np.uint8))
    back = np.asarray(back_im.filter(ImageFilter.GaussianBlur(px(frost))), dtype=np.float32)
    body = back * (1 - tint_alpha) + hex_rgb(tint) * tint_alpha

    # Vertical sheen: lighter towards the top of the canvas.
    t = np.linspace(1, 0, N, dtype=np.float32)[:, None, None]
    sheen = 0.16 * t
    body = body * (1 - sheen) + 255 * sheen

    # Directional rims from the band between the mask and its erosion.
    band = ImageChops.subtract(mask, erode(mask, 5))
    tl = ImageChops.multiply(band, ImageChops.subtract(mask, shifted(mask, 4, 6)))
    br = ImageChops.multiply(band, ImageChops.subtract(mask, shifted(mask, -4, -6)))
    tl = f(blur(tl, 1.2)) * 0.95
    br = f(blur(br, 1.6)) * 0.55
    # Thin inner darkening just inside the rim gives the pane thickness.
    inner = f(blur(ImageChops.subtract(erode(mask, 4), erode(mask, 12)), 4)) * 0.10
    body = body * (1 - inner)
    body = body * (1 - tl) + 255 * tl
    body = body * (1 - br) + 255 * br
    return img * (1 - m) + body * m


def magnify(img, cx, cy, scale):
    """Scales the image about (cx, cy), used for lens refraction."""
    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))
    w = N / scale
    x0 = px(cx) - px(cx) / scale
    y0 = px(cy) - px(cy) / scale
    crop = im.crop((int(x0), int(y0), int(x0 + w), int(y0 + w))).resize((N, N), Image.BICUBIC)
    return np.asarray(crop, dtype=np.float32)


APPEARANCES = {
    # background top/bottom, bar tint + alpha, lens tint + alpha, shadow colour
    "light": (ORANGE_TOP, ORANGE_BOTTOM, "#FFFFFF", 0.55, "#FFFFFF", 0.78, (140, 40, 0)),
    "dark": (DARK_TOP, DARK_BOTTOM, "#F2E6DC", 0.55, ACCENT_DARK, 0.72, (0, 0, 0)),
    # Tinted (mono): grey on black; the system applies the user's tint.
    "tinted": ("#1C1C1E", "#000000", "#8E8E93", 0.75, "#F2F2F7", 0.72, (0, 0, 0)),
}


def render(appearance):
    top, bottom, bar_tint, bar_a, lens_tint, lens_a, shadow_col = APPEARANCES[appearance]
    outer, inner, dot = eye_rects()
    bars = mask_from(bar_rects())
    ring = mask_from([outer], [inner])
    dotm = mask_from([dot])
    lens_area = mask_from([outer])
    window = mask_from([inner])

    img = gradient(top, bottom)

    # Back group: barcode.
    img = drop_shadow(img, bars, 0.30, 12, 12, shadow_col)
    img = glass(img, bars, bar_tint, bar_a, frost=3)

    # Front group: the lens. Shadow under the whole lens, a clear window that
    # magnifies the bars, then the glass ring and dot.
    img = drop_shadow(img, lens_area, 0.38, 26, 22, shadow_col)
    mag = magnify(img, EYE_CX, EYE_CY, 1.35)
    w = f(window)
    img = img * (1 - w) + (mag * 0.92 + 255 * 0.08) * w
    img = glass(img, ring, lens_tint, lens_a, frost=10, refract_scale=1.12)
    img = drop_shadow(img, dotm, 0.30, 10, 8, shadow_col)
    img = glass(img, dotm, lens_tint, lens_a, frost=10, refract_scale=1.2)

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
