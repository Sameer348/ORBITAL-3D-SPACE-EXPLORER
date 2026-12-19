"""Builds captioned store screenshots and the Play feature graphic from raw simulator captures.

Usage: python3 tool/make_store_art.py   (run from the project root)
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, ImageFilter

RAW = Path('store/raw')
OUT = Path('store')
FONT = '/System/Library/Fonts/HelveticaNeue.ttc'  # index 0 regular, 1 bold, 7 light

CAPTIONS = {
    '01_home': ('Your pocket universe', 'A live 3D solar system, right on your home screen'),
    '02_explore': ('Real orbits, live', "Planets sit where they really are today"),
    '03_earth': ('Every world up close', 'Clouds, oceans, city lights and atmosphere'),
    '04_saturn': ('Rings that cast shadows', 'Detailed rings, moons and real lighting'),
    '05_sandbox': ('Play with gravity', 'True N-body physics: orbits, collisions, chaos'),
    '06_creator': ('Build your own system', 'Design stars, planets and moons, then watch them move'),
    '07_lesson': ('Learn in 3D', '9 interactive lessons, from gravity to black holes'),
    '08_journey': ('Cinematic journeys', 'Fly past Saturn, Jupiter, a galaxy and a black hole'),
    '02_earth': ('Every world up close', 'Clouds, oceans, city lights and atmosphere'),
    '03_saturn': ('Rings that cast shadows', 'Detailed rings, moons and real lighting'),
    '04_blackhole': ('Learn in 3D', '9 interactive lessons, from gravity to black holes'),
}


def font(size, idx=0):
    return ImageFont.truetype(FONT, size, index=idx)


def backdrop(w, h):
    """Deep-space vertical gradient with a soft ion glow behind the caption."""
    bg = Image.new('RGB', (w, h))
    px = bg.load()
    for y in range(h):
        t = y / h
        c = (int(10 + 6 * (1 - t)), int(14 + 8 * (1 - t)), int(34 + 20 * (1 - t)))
        for x in range(w):
            px[x, y] = c
    glow = Image.new('RGB', (w, h), (0, 0, 0))
    ImageDraw.Draw(glow).ellipse([-w * 0.2, -h * 0.25, w * 1.2, h * 0.3], fill=(40, 70, 120))
    return Image.blend(bg, glow.filter(ImageFilter.GaussianBlur(w // 6)), 0.35)


def rounded(img, r):
    mask = Image.new('L', img.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, *img.size], r, fill=255)
    out = Image.new('RGBA', img.size)
    out.paste(img, (0, 0), mask)
    return out


def frame(shot, size, title, sub, crop_status=0):
    """Caption on top, rounded screenshot below, on a backdrop of exactly `size`."""
    w, h = size
    shot = shot.convert('RGB')
    if crop_status:
        shot = shot.crop((0, crop_status, shot.width, shot.height))
    canvas = backdrop(w, h)
    d = ImageDraw.Draw(canvas)
    tf, sf = font(int(w * 0.068), 1), font(int(w * 0.034), 0)
    top = int(h * 0.045)
    d.text((w / 2, top), title, font=tf, fill=(240, 245, 255), anchor='ma')
    d.text((w / 2, top + int(w * 0.095)), sub, font=sf, fill=(160, 205, 235), anchor='ma')
    area_top = top + int(w * 0.17)
    max_w, max_h = int(w * 0.86), h - area_top - int(h * 0.03)
    s = min(max_w / shot.width, max_h / shot.height)
    shot = shot.resize((int(shot.width * s), int(shot.height * s)), Image.LANCZOS)
    r = int(shot.width * 0.07)
    shadow = Image.new('RGBA', (shot.width + 80, shot.height + 80), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).rounded_rectangle([40, 40, shot.width + 40, shot.height + 40], r, fill=(0, 0, 0, 170))
    x = (w - shot.width) // 2
    canvas.paste(shadow.filter(ImageFilter.GaussianBlur(28)), (x - 40, area_top - 26), shadow.filter(ImageFilter.GaussianBlur(28)))
    rs = rounded(shot, r)
    canvas.paste(rs, (x, area_top), rs)
    ImageDraw.Draw(canvas).rounded_rectangle([x, area_top, x + shot.width, area_top + shot.height], r, outline=(70, 90, 130), width=3)
    return canvas


def build():
    targets = [
        # (raw folder, out folder, canvas size, status-bar crop px)
        ('iphone', 'ios/iphone-6.9', (1320, 2868), 0),
        ('ipad', 'ios/ipad-13', (2064, 2752), 0),
        ('iphone', 'android/phone', (1080, 1920), 150),   # 9:16; iOS status bar removed
        ('ipad', 'android/tablet', (1600, 2560), 80),     # 10" portrait
    ]
    for src, dst, size, crop in targets:
        (OUT / dst).mkdir(parents=True, exist_ok=True)
        for f in sorted((RAW / src).glob('*.png')):
            title, sub = CAPTIONS[f.stem]
            frame(Image.open(f), size, title, sub, crop).save(OUT / dst / f.name, optimize=True)
    feature()


def feature():
    """1024x500 Play feature graphic: Saturn on the right, wordmark on the left."""
    w, h = 1024, 500
    sat = Image.open(RAW / 'ipad/03_saturn.png').convert('RGB')
    sat = sat.crop((0, 600, sat.width, 600 + int(sat.width * h / w)))  # drop the header text
    canvas = sat.resize((w, h), Image.LANCZOS)
    shade = Image.new('L', (w, 1))
    for x in range(w):
        shade.putpixel((x, 0), int(245 * max(0.0, 1 - x / (w * 0.62)) ** 0.8))
    dark = Image.new('RGB', (w, h), (4, 6, 16))
    canvas = Image.composite(dark, canvas, shade.resize((w, h)))
    icon = Image.open('assets/icon/icon.png').convert('RGB').resize((96, 96), Image.LANCZOS)
    ic = rounded(icon, 22)
    canvas.paste(ic, (64, 120), ic)
    d = ImageDraw.Draw(canvas)
    d.text((64, 236), 'O R B I T A L', font=font(64, 7), fill=(240, 245, 255))
    d.text((66, 318), '3D SPACE EXPLORER', font=font(22, 1), fill=(127, 227, 255))
    d.text((66, 356), 'Explore · Learn · Create', font=font(24, 0), fill=(190, 200, 225))
    canvas.save(OUT / 'feature-graphic.png', optimize=True)


if __name__ == '__main__':
    build()
    print('done')
