"""Renders ORBITAL's icon set: full iOS icon, Android adaptive foreground/background."""
import math, random, sys
from PIL import Image, ImageDraw, ImageFilter, ImageChops

out = sys.argv[1]
S = 2048  # supersampled; downscaled to 1024
C = S / 2


def radial(size, stops, center=None, radius=None):
    """RGBA radial gradient from (t, (r,g,b,a)) stops."""
    cx, cy = center or (size / 2, size / 2)
    rad = radius or size / 2
    img = Image.new('RGBA', (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = min(1.0, math.hypot(x - cx, y - cy) / rad)
            for i in range(len(stops) - 1):
                t0, c0 = stops[i]
                t1, c1 = stops[i + 1]
                if t <= t1:
                    k = (t - t0) / (t1 - t0) if t1 > t0 else 0
                    px[x, y] = tuple(int(c0[j] + (c1[j] - c0[j]) * k) for j in range(4))
                    break
    return img


def background(size):
    bg = radial(size // 4, [(0, (22, 30, 74, 255)), (0.55, (8, 11, 32, 255)), (1, (2, 3, 8, 255))],
                center=(size // 4 * 0.42, size // 4 * 0.36), radius=size // 4 * 0.95).resize((size, size), Image.BICUBIC)
    d = ImageDraw.Draw(bg)
    rnd = random.Random(7)
    for _ in range(140):
        x, y = rnd.uniform(0, size), rnd.uniform(0, size)
        r = rnd.choice([1.5, 2, 2.5, 3.5])
        a = rnd.randint(70, 200)
        d.ellipse([x - r, y - r, x + r, y + r], fill=(220, 230, 255, a))
    return bg


def mark(size, scale=1.0):
    """Sun, tilted orbit and planet on a transparent layer."""
    m = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    c = size / 2
    u = size / 2048 * scale

    # Sun glow then core
    glow = radial(size // 4, [(0, (255, 214, 140, 235)), (0.3, (255, 150, 60, 95)), (0.65, (255, 110, 40, 22)), (1, (255, 100, 40, 0))],
                  radius=size // 4 * 0.36 * scale).resize((size, size), Image.BICUBIC)
    m = Image.alpha_composite(m, glow)
    core = radial(size // 4, [(0, (255, 253, 240, 255)), (0.6, (255, 218, 125, 255)), (0.9, (252, 160, 60, 255)), (1, (250, 140, 40, 0))],
                  radius=size // 4 * 0.105 * scale).resize((size, size), Image.BICUBIC)
    m = Image.alpha_composite(m, core)

    # Orbit: an ellipse tilted -22deg, gradient ion cyan -> violet, drawn behind/in front of the sun
    orbit = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    od = ImageDraw.Draw(orbit)
    a, b, w = 780 * u, 300 * u, 15 * u
    tilt = math.radians(-22)
    pts = []
    for i in range(721):
        t = i / 720 * 2 * math.pi
        x, y = a * math.cos(t), b * math.sin(t)
        pts.append((c + x * math.cos(tilt) - y * math.sin(tilt), c + x * math.sin(tilt) + y * math.cos(tilt), t))
    for i in range(720):
        x0, y0, t = pts[i]
        x1, y1, _ = pts[i + 1]
        k = (math.cos(t) + 1) / 2
        col = (int(127 + (163 - 127) * (1 - k)), int(227 + (145 - 227) * (1 - k)), 255)
        front = math.sin(t) > 0  # lower half passes in front of the sun
        alpha = 255 if front else 150
        od.line([(x0, y0), (x1, y1)], fill=col + (alpha,), width=int(w))
    orbit_glow = orbit.filter(ImageFilter.GaussianBlur(14 * u))
    m = Image.alpha_composite(m, orbit_glow)
    m = Image.alpha_composite(m, orbit)

    # Planet on the orbit (upper right), lit from the sun side
    pt = math.radians(-35)
    x, y = a * math.cos(pt), b * math.sin(pt)
    px, py = c + x * math.cos(tilt) - y * math.sin(tilt), c + x * math.sin(tilt) + y * math.cos(tilt)
    pr = 118 * u
    halo = Image.new('RGBA', (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(halo).ellipse([px - pr * 1.6, py - pr * 1.6, px + pr * 1.6, py + pr * 1.6], fill=(127, 227, 255, 110))
    m = Image.alpha_composite(m, halo.filter(ImageFilter.GaussianBlur(40 * u)))
    planet = radial(size // 4, [(0, (190, 240, 255, 255)), (0.45, (70, 150, 230, 255)), (0.8, (24, 52, 120, 255)), (1, (10, 20, 50, 255))],
                    center=((px - pr * 0.45) / 4, (py + pr * 0.35) / 4), radius=pr * 1.5 / 4).resize((size, size), Image.BICUBIC)
    maskp = Image.new('L', (size, size), 0)
    ImageDraw.Draw(maskp).ellipse([px - pr, py - pr, px + pr, py + pr], fill=255)
    m.paste(planet, (0, 0), maskp)
    return m


bg = background(S)
full = Image.alpha_composite(bg, mark(S)).resize((1024, 1024), Image.LANCZOS).convert('RGB')
full.save(f'{out}/icon.png')
bg.resize((1024, 1024), Image.LANCZOS).convert('RGB').save(f'{out}/icon_bg.png')
# Adaptive foreground must sit inside the 66% safe zone
mark(S, scale=0.62).resize((1024, 1024), Image.LANCZOS).save(f'{out}/icon_fg.png')
print('ok')
