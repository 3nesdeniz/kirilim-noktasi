"""Sonuç kartlarını (WhatsApp'a görsel olarak giden PNG'ler) üretir.

    python3 tool/make-cards.py        # assets/*.png yeniden yazılır

Kartlar düz renktir; üzerinde yalnızca seviye adı yazar. Açıklama görselin altında yazı olarak gelir.
Renkler uygulamayla aynı ailedendir: kırmızı yüksek risk, kehribar şüpheli, gri-mavi bilinen tehdit
bulunamadı. Yeşil kullanılmaz (AGENTS.md kural 1). Yazı tipi: Atkinson Hyperlegible Next (OFL).
"""

from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT = ROOT.parent / "mobile" / "assets" / "fonts" / "AtkinsonHyperlegibleNext.ttf"

W, H, SCALE = 1080, 420, 2  # 2 kat çizilip küçültülür: yazının kenarları yumuşak olsun

# Beyaz yazıyla en az 6:1 karşıtlık.
CARDS = {
    "yuksek-risk": ("Yüksek risk", (0x94, 0x21, 0x34)),
    "supheli": ("Şüpheli", (0x7B, 0x54, 0x05)),
    "tehdit-bulunamadi": ("Bilinen tehdit bulunamadı", (0x45, 0x5B, 0x73)),
}


def font(size: int) -> ImageFont.FreeTypeFont:
    f = ImageFont.truetype(str(FONT), size * SCALE)
    f.set_variation_by_name("Bold")
    return f


def draw_card(title: str, color) -> Image.Image:
    img = Image.new("RGB", (W * SCALE, H * SCALE), color)
    d = ImageDraw.Draw(img)
    size = 96
    f = font(size)
    # Başlık sığmazsa küçültülür.
    while d.textlength(title, font=f) > (W - 120) * SCALE and size > 40:
        size -= 4
        f = font(size)
    d.text((W * SCALE // 2, H * SCALE // 2), title, font=f, fill=(255, 255, 255), anchor="mm")
    return img.resize((W, H), Image.LANCZOS)


def main() -> None:
    out = ROOT / "assets"
    out.mkdir(exist_ok=True)
    for name, (title, color) in CARDS.items():
        draw_card(title, color).save(out / f"{name}.png", optimize=True)
        print(f"assets/{name}.png")


if __name__ == "__main__":
    main()
