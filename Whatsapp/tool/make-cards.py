"""Sonuç kartlarını (WhatsApp'a görsel olarak giden PNG'ler) üretir.

    python3 tool/make-cards.py        # assets/*.png yeniden yazılır

Kartlarda yalnızca seviye adı ve simge vardır; açıklama görselin altında yazı olarak gelir.
Renkler uygulamayla aynı: kırmızı yüksek risk, kehribar şüpheli, gri-mavi bilinen tehdit
bulunamadı. Yeşil kullanılmaz (AGENTS.md kural 1). Yazı tipi: Atkinson Hyperlegible Next (OFL).
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT = ROOT.parent / "mobile" / "assets" / "fonts" / "AtkinsonHyperlegibleNext.ttf"

W, H, SCALE = 1080, 540, 2  # 2 kat çizilip küçültülür: kenarlar yumuşak olsun

CARDS = {
    "yuksek-risk": ("Yüksek risk", (0xB4, 0x29, 0x3F), (0x74, 0x1A, 0x2A), "warning"),
    "supheli": ("Şüpheli", (0x95, 0x66, 0x07), (0x62, 0x42, 0x04), "alert"),
    "tehdit-bulunamadi": ("Bilinen tehdit bulunamadı", (0x52, 0x65, 0x7B), (0x38, 0x51, 0x6C), "info"),
}


def font(size: int, weight: str) -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(str(FONT), size * SCALE)
    f.set_variation_by_name(weight)
    return f


def lerp(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def draw_card(title: str, top, bottom, icon: str) -> Image.Image:
    w, h = W * SCALE, H * SCALE
    img = Image.new("RGB", (w, h))
    px = ImageDraw.Draw(img)
    for y in range(h):
        px.line([(0, y), (w, y)], fill=lerp(top, bottom, y / (h - 1)))

    overlay = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    s = SCALE

    def circle(cx, cy, r, alpha):
        d.ellipse([(cx - r) * s, (cy - r) * s, (cx + r) * s, (cy + r) * s], fill=(255, 255, 255, alpha))

    # Köşelerde yumuşak daireler: düz zemine derinlik verir.
    circle(-40, -30, 230, 22)
    circle(W + 40, H + 30, 260, 20)

    cx, cy = W // 2, 190
    circle(cx, cy, 128, 28)  # dış hale
    circle(cx, cy, 96, 46)  # iç hale
    glyph = lerp(top, bottom, cy / H)  # simgenin içi, zeminle aynı renk: oyuk gibi görünür

    white = (255, 255, 255, 255)
    cut = (*glyph, 255)
    if icon == "warning":
        pts = [(cx, cy - 52), (cx + 58, cy + 44), (cx - 58, cy + 44)]
        d.polygon([(x * s, y * s) for x, y in pts], fill=white)
        # Köşeler yumuşak olsun: kenarlar kalın çizgi, köşeler daire (kapalı çizgi tepede çentik açar).
        for (x1, y1), (x2, y2) in zip(pts, pts[1:] + pts[:1]):
            d.line([(x1 * s, y1 * s), (x2 * s, y2 * s)], fill=white, width=14 * s)
        for x, y in pts:
            d.ellipse([(x - 7) * s, (y - 7) * s, (x + 7) * s, (y + 7) * s], fill=white)
        d.rounded_rectangle([(cx - 6) * s, (cy - 18) * s, (cx + 6) * s, (cy + 12) * s], radius=6 * s, fill=cut)
        d.ellipse([(cx - 7) * s, (cy + 20) * s, (cx + 7) * s, (cy + 34) * s], fill=cut)
    else:
        circle(cx, cy, 52, 255)
        if icon == "alert":
            d.rounded_rectangle([(cx - 6) * s, (cy - 30) * s, (cx + 6) * s, (cy + 8) * s], radius=6 * s, fill=cut)
            d.ellipse([(cx - 7) * s, (cy + 17) * s, (cx + 7) * s, (cy + 31) * s], fill=cut)
        else:  # info
            d.ellipse([(cx - 7) * s, (cy - 31) * s, (cx + 7) * s, (cy - 17) * s], fill=cut)
            d.rounded_rectangle([(cx - 6) * s, (cy - 8) * s, (cx + 6) * s, (cy + 30) * s], radius=6 * s, fill=cut)

    img = Image.alpha_composite(img.convert("RGBA"), overlay)
    t = ImageDraw.Draw(img)
    big = font(78, "Bold")
    # Başlık sığmazsa küçültülür.
    size = 78
    while t.textlength(title, font=big) > (W - 120) * s and size > 40:
        size -= 4
        big = font(size, "Bold")
    t.text((w // 2, 392 * s), title, font=big, fill=white, anchor="mm")
    t.text((w // 2, 486 * s), "Dolandırıcılık Kalkanı", font=font(28, "Medium"), fill=(255, 255, 255, 190), anchor="mm")
    return img.convert("RGB").resize((W, H), Image.LANCZOS)


def main() -> None:
    out = ROOT / "assets"
    out.mkdir(exist_ok=True)
    for name, (title, top, bottom, icon) in CARDS.items():
        draw_card(title, top, bottom, icon).save(out / f"{name}.png", optimize=True)
        print(f"assets/{name}.png")


if __name__ == "__main__":
    main()
