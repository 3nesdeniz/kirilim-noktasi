"""Sonuç kartlarını (WhatsApp'a görsel olarak giden PNG'ler) üretir.

    python3 tool/make-cards.py        # assets/*.png yeniden yazılır

Kartlar düz zemin üzerinde yumuşak bir ışımadır (glow); üzerinde yazı yoktur. Seviye adı ve
"ne yapmalı" cümlesi görselin altında yazı olarak gelir. Kırmızı tehlike, kehribar dikkat, sakin
mavi bilinen tehdit bulunamadı. Yeşil kullanılmaz: bu sonuç bir güvence değildir (AGENTS.md kural 1).
"""

from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent

W, H = 1080, 420

# zemin, ışıma
CARDS = {
    "yuksek-risk": ((0x4F, 0x04, 0x12), (0xE0, 0x14, 0x2E)),
    "supheli": ((0x5C, 0x38, 0x00), (0xF2, 0xA1, 0x0C)),
    "tehdit-bulunamadi": ((0x11, 0x2B, 0x4A), (0x3F, 0x7F, 0xC8)),
}


def lighten(color, amount):
    return tuple(round(c + (255 - c) * amount) for c in color)


def blob(width, height, blur):
    """Ortada yumuşak kenarlı bir leke (0-255 maske)."""
    mask = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(mask)
    d.ellipse([(W - width) / 2, (H - height) / 2, (W + width) / 2, (H + height) / 2], fill=255)
    return mask.filter(ImageFilter.GaussianBlur(blur))


def scaled(mask, strength):
    return mask.point(lambda v: round(v * strength))


def draw_card(base, glow) -> Image.Image:
    img = Image.new("RGB", (W, H), base)
    for mask, color in [
        (scaled(blob(900, 460, 110), 0.95), glow),  # geniş ışıma
        (scaled(blob(380, 180, 65), 0.65), lighten(glow, 0.22)),  # parlak çekirdek
    ]:
        img = Image.composite(Image.new("RGB", (W, H), color), img, mask)
    # Kenarlar zeminle birleşsin: hafif koyulaşma.
    vignette = ImageChops.invert(blob(1500, 900, 220)).point(lambda v: round(v * 0.35))
    return Image.composite(Image.new("RGB", (W, H), tuple(round(c * 0.55) for c in base)), img, vignette)


def main() -> None:
    out = ROOT / "assets"
    out.mkdir(exist_ok=True)
    for name, (base, glow) in CARDS.items():
        draw_card(base, glow).save(out / f"{name}.png", optimize=True)
        print(f"assets/{name}.png")


if __name__ == "__main__":
    main()
