"""WhatsApp için kare görsel: "Kavaid güncellendi" + özellikler + telefon mockup'ları (Türkçe).

Kullanım (proje kökünde):  python tool/make_whatsapp_image.py [çıktı klasörü]
Telefonlardaki ekranlar assets/intro/*.webp dosyalarındaki gerçek uygulama ekran görüntüleridir.
Yardımcılar (yazı tipi, iPhone çerçevesi) tool/make_store_graphics.py'den gelir.
Çıktı: <klasör>/kavaid_guncellendi_whatsapp.png (1080x1080) ve .jpg (WhatsApp için hafif).
"""
import math
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import make_store_graphics as g  # noqa: E402

OUT = sys.argv[1] if len(sys.argv) > 1 else 'store_listing/whatsapp'
S = 1080
WHITE = (255, 255, 255)
BLUE = (10, 108, 240)
SKY = (138, 204, 255)
SOFT = (214, 228, 255)
BG_TOP, BG_BOTTOM = (14, 86, 214), (6, 34, 104)

# Telefon sırası, arkadan öne: (ekran, genişlik, yatay merkez, üst kenar). Önde çekimli fiil.
PHONES = [
    ('translate', 268, 540, 354),
    ('emsile', 250, 104, 524),
    ('learn', 250, 976, 524),
    ('quran', 290, 292, 470),
    ('ai', 290, 788, 470),
    ('verb', 332, 540, 446),
]

CHIPS = [
    ['Sözlük', 'Fiil çekimleri', 'Emsile', 'Kur’an sözlüğü'],
    ['Yapay zekâ', 'Çeviri', 'Hikâye ve Kıraat', 'Kelime listeleri'],
]

# Emsile ekranındaki tanıtım kutusu ("7000'den fazla fiil") mağaza metniyle (5.500) çelişiyor; kutu
# çıkarılır, liste kaydırılmış gibi yukarı çekilir. Değerler kaynak ekranın (720 px genişlik) y aralığıdır.
EMSILE_BANNER = (214, 440)


def screen_img(name):
    img = Image.open(f'{g.INTRO}/{name}.webp').convert('RGB')
    if name != 'emsile':
        return img
    top, bottom = EMSILE_BANNER
    out = Image.new('RGB', img.size, img.getpixel((10, img.height - 4)))
    out.paste(img.crop((0, 0, img.width, top)), (0, 0))
    out.paste(img.crop((0, bottom, img.width, img.height)), (0, top))
    return out


def place(canvas, sprite, xy, blur=26, offset=(0, 18), opacity=80):
    """Sprite'ı gölgesiyle yerleştirir; tuval dışına taşan kısım kesilir."""
    shadow = Image.new('RGBA', canvas.size, (0, 0, 0, 0))
    dark = Image.new('RGBA', sprite.size, (12, 30, 70, 255))
    dark.putalpha(sprite.split()[3].point(lambda v: v * opacity // 255))
    shadow.paste(dark, (xy[0] + offset[0], xy[1] + offset[1]), dark)
    shadow = shadow.filter(ImageFilter.GaussianBlur(blur))
    layer = Image.new('RGBA', canvas.size, (0, 0, 0, 0))
    layer.paste(sprite, xy, sprite)
    base = canvas.convert('RGBA')
    base.alpha_composite(shadow)
    base.alpha_composite(layer)
    return base.convert('RGB')


def background():
    img = g.gradient(S, S, BG_TOP, BG_BOTTOM).convert('RGBA')
    # Çok silik sekiz köşeli yıldız örgüsü (beyaz)
    layer = Image.new('RGBA', img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cell = 170
    for row in range(-1, S // cell + 2):
        for col in range(-1, S // cell + 2):
            cx, cy = col * cell, row * cell
            pts = []
            for i in range(16):
                rr = cell * 0.40 * (1 if i % 2 == 0 else 0.72)
                a = math.pi / 8 + i * math.pi / 8
                pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
            d.line(pts + [pts[0]], fill=(255, 255, 255, 22), width=2, joint='curve')
    img.alpha_composite(layer)
    # Telefonların arkasında yumuşak açık mavi ışık
    glow = Image.new('RGBA', img.size, (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((40, 440, S - 40, 1160), fill=(70, 160, 255, 150))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(110)))
    return img.convert('RGB')


def chip(d, x, y, text, f):
    tw = d.textlength(text, font=f)
    w, h = tw + 76, 50
    d.rounded_rectangle((x, y, x + w, y + h), h // 2, fill=(255, 255, 255, 38), outline=(255, 255, 255, 120), width=2)
    cx, cy, r = x + 26, y + h / 2, 11
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=WHITE + (255,))
    d.line([(cx - r * 0.45, cy + r * 0.02), (cx - r * 0.1, cy + r * 0.38), (cx + r * 0.5, cy - r * 0.32)],
           fill=BLUE + (255,), width=3, joint='curve')
    d.text((x + 48, cy), text, font=f, fill=WHITE + (255,), anchor='lm')
    return w


def main():
    os.makedirs(OUT, exist_ok=True)
    img = background()

    # --- Telefonlar: simetrik dizi, önde çekimli fiil (alttan taşar) --------------
    for name, width, cx, top in PHONES:
        sprite = g.iphone(screen_img(name), width)
        img = place(img, sprite, (cx - sprite.width // 2, top), opacity=95 if name == 'verb' else 70)

    # Alt kısım zemine doğru erir; altına indirme satırı gelir
    fade = Image.new('RGBA', img.size, (0, 0, 0, 0))
    fd = ImageDraw.Draw(fade)
    for y in range(900, S):
        a = 255 if y >= 985 else int(255 * ((y - 900) / 85) ** 1.4)
        fd.line([(0, y), (S, y)], fill=BG_BOTTOM + (a,))
    base = img.convert('RGBA')
    base.alpha_composite(fade)
    img = base.convert('RGB')
    d = ImageDraw.Draw(img)

    # --- Başlık: simge + "Kavaid güncellendi!" ------------------------------------
    tf = g.font(68, 800)
    t1, t2 = 'Kavaid ', 'güncellendi!'
    icon_s = 92
    total = icon_s + 22 + d.textlength(t1, font=tf) + d.textlength(t2, font=tf)
    x = (S - total) / 2
    icon = Image.open('assets/images/app_icon.png').convert('RGBA').resize((icon_s, icon_s), Image.LANCZOS)
    icon_bg = Image.new('RGBA', icon.size, (0, 0, 0, 0))
    icon_bg.paste(icon, (0, 0), g.rounded_mask(icon.size, 22))
    img = place(img, icon_bg, (round(x), 44), blur=10, offset=(0, 6), opacity=60)
    d = ImageDraw.Draw(img)
    tx = x + icon_s + 22
    d.text((tx, 90), t1, font=tf, fill=WHITE, anchor='lm')
    d.text((tx + d.textlength(t1, font=tf), 90), t2, font=tf, fill=SKY, anchor='lm')
    sub = 'Arapça Türkçe Sözlük  ·  Sürüm 5.0  ·  Artık 12 dilde'
    sf = g.font(30, 600)
    d.text(((S - d.textlength(sub, font=sf)) / 2, 158), sub, font=sf, fill=SOFT)

    # --- Özellik etiketleri (iki satır, ortalı) -----------------------------------
    cf = g.font(25, 700)
    layer = Image.new('RGBA', img.size, (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    for row_i, row in enumerate(CHIPS):
        widths = [d.textlength(t, font=cf) + 76 for t in row]
        gap = 12
        x = (S - (sum(widths) + gap * (len(row) - 1))) / 2
        y = 222 + row_i * 62
        for t, w in zip(row, widths):
            chip(ld, round(x), y, t, cf)
            x += w + gap
    base = img.convert('RGBA')
    base.alpha_composite(layer)
    img = base.convert('RGB')
    d = ImageDraw.Draw(img)

    # --- İndirme satırı -----------------------------------------------------------
    pf = g.font(30, 800)
    label = 'Ücretsiz indir'
    rest = 'Google Play ve App Store’da “Kavaid” arayın'
    rf = g.font(28, 600)
    pw = d.textlength(label, font=pf) + 56
    total = pw + 20 + d.textlength(rest, font=rf)
    x = (S - total) / 2
    d.rounded_rectangle((x, 1004, x + pw, 1058), 27, fill=WHITE)
    d.text((x + 28, 1031), label, font=pf, fill=BLUE, anchor='lm')
    d.text((x + pw + 20, 1031), rest, font=rf, fill=WHITE, anchor='lm')

    png = f'{OUT}/kavaid_guncellendi_whatsapp.png'
    img.save(png, 'PNG', optimize=True)
    img.save(png.replace('.png', '.jpg'), 'JPEG', quality=92, optimize=True)
    print('tamam:', png, img.size)


if __name__ == '__main__':
    main()
