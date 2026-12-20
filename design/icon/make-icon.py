#!/usr/bin/env python3
"""Builds the Earth Now app icon from the app's own Earth textures.

  python3 design/icon/make-icon.py      (run from the repository root; needs numpy, scipy, Pillow)

Writes design/icon/png/earth-now-<n>.png (16 to 1024 px) and design/icon/favicon.ico.
Afterwards run design/icon/site-icons.py for the website icons.

What is real and what is drawn:
  - The continents sit where they are (water mask of web/textures/specular.jpg, orthographic view
    of 30 N 14 E), with the coastlines smoothed. Land is green or sand, picked from the real colours.
  - The lights are dots at the brightest clusters of the real night map (web/textures/night.jpg).
  - Day and night follow the sun of an evening in June (21 June, 18:00 UTC), so the light comes
    from the upper left.
  - The northern lights are drawn: a ring near the pole, moved towards the centre and far higher
    than in reality. With this sun the real ones would lie in daylight. The app itself always shows
    the aurora from live NOAA data.
The 16 and 32 px icons leave out lights, northern lights and stars, which would only be noise there.
"""
import math, io, struct
import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import map_coordinates, gaussian_filter, maximum_filter

Image.MAX_IMAGE_PIXELS = None
S = 2048                              # the master is rendered at 2x and scaled down to 1024
D = math.pi / 180
VIEW = (30, 14)                       # latitude, longitude in the middle of the globe
SUN = (23.43, -(18.0 - 12) * 15 + 0.4)   # subsolar point: 21 June, 18:00 UTC
AURORA_CENTRE = (86, 60)              # centre of the drawn ring
AURORA_RADIUS = 22.5                  # degrees from that centre

def texture(name, size=None):
    im = Image.open('web/textures/' + name).convert('RGB')
    if size: im = im.resize(size, Image.LANCZOS)
    return np.asarray(im, dtype=np.float32) / 255

def vec(lat, lon):
    return np.array([math.cos(lat * D) * math.sin(lon * D), math.sin(lat * D), math.cos(lat * D) * math.cos(lon * D)])

def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)

def blur3(a, r):
    return np.stack([gaussian_filter(a[..., c], r) for c in range(3)], -1)

def build(day, night, spec, small=False):
    """Returns the icon as a 1024 px RGBA image. small: the simplified version for 16 and 32 px."""
    CX, CY, R = S / 2, S / 2 + 8, (640.0 if small else 592.0)
    # camera frame: z towards the viewer through VIEW, y north
    zc = vec(*VIEW); xc = np.cross([0, 1, 0], zc); xc /= np.linalg.norm(xc); yc = np.cross(zc, xc)
    yy, xx = np.mgrid[0:S, 0:S].astype(np.float32)
    px, py = (xx - CX) / R, -(yy - CY) / R
    r2 = px * px + py * py
    rad = np.sqrt(r2)
    inside = r2 < 1
    n = px[..., None] * xc + py[..., None] * yc + np.sqrt(np.clip(1 - r2, 0, None))[..., None] * zc
    lat = np.arcsin(np.clip(n[..., 1], -1, 1)); lon = np.arctan2(n[..., 0], n[..., 2])

    def sample(tex):
        h, w = tex.shape[:2]
        u = (lon / (2 * math.pi) + 0.5) * w - 0.5; v = (0.5 - lat / math.pi) * h - 0.5
        if tex.ndim == 2: return map_coordinates(tex, [v, u], order=1, mode='wrap')
        return np.stack([map_coordinates(tex[..., c], [v, u], order=1, mode='wrap') for c in range(3)], -1)

    sun = vec(*SUN)
    sd = n @ sun
    dayf = smooth(-0.10, 0.22, sd)[..., None]
    lit = np.clip(sd, 0, 1)[..., None]

    # land and sea: smoothed coastlines, two calm land tones, a clean blue that brightens towards the sun
    water = smooth(0.44, 0.56, gaussian_filter(sample(spec[..., 0]), 12.0 if small else 7.0))[..., None]
    dcol = blur3(sample(day), 26)
    warm = smooth(0.0, 0.10, dcol[..., 0] - dcol[..., 1])[..., None]
    land = np.array([0.38, 0.66, 0.36]) * (1 - warm) + np.array([0.86, 0.74, 0.50]) * warm
    ocean = np.array([0.03, 0.20, 0.56]) * (1 - lit) + np.array([0.10, 0.50, 0.95]) * lit ** 1.1
    surf = (land * (1 - water) + ocean * water) * (0.72 + 0.28 * lit ** 0.8)
    glint = np.clip((2 * sd[..., None] * n - sun) @ zc, 0, 1) ** 14      # soft sun glint on the sea
    surf += glint[..., None] * 0.10 * water

    # night side: deep blue-black, land a touch lighter
    nbase = np.array([0.012, 0.028, 0.070]) * water + np.array([0.060, 0.082, 0.145]) * (1 - water)
    lights = np.zeros((S, S, 3), np.float32)
    if not small:
        # lights: dots at the brightest clusters of the real night map. Only warm pixels count,
        # the map's land is bluish and would glow as a whole otherwise.
        nt = sample(night)
        nl = np.clip((np.minimum(nt[..., 0], nt[..., 1]) - 0.30) / 0.50, 0, 1) ** 0.8
        dens = gaussian_filter(nl * inside, 9)
        peaks = (dens == maximum_filter(dens, size=75)) & (dens > 0.012) & (sd < -0.02) & (rad < 0.95)
        ys, xs = np.nonzero(peaks)
        core = np.zeros((S, S), np.float32)
        for i in np.argsort(-dens[ys, xs])[:26]:
            rr = 3.5 + 8.0 * min(1.0, dens[ys[i], xs[i]] / 0.10) ** 0.7
            core = np.maximum(core, np.clip(rr + 0.5 - np.sqrt((xx - xs[i]) ** 2 + (yy - ys[i]) ** 2), 0, 1))
        bloom = gaussian_filter(core, 9) * 1.8 + gaussian_filter(core, 26) * 1.6
        lights = core[..., None] * np.array([1.0, 0.84, 0.56]) * 1.1 + bloom[..., None] * np.array([1.0, 0.70, 0.36])
    nightf = 1 - smooth(-0.16, 0.06, sd)[..., None]
    globe = surf * dayf + nbase * (1 - dayf) + lights * nightf
    # warm dusk along the day/night line
    globe += np.exp(-((sd + 0.02) / 0.09) ** 2)[..., None] * np.array([0.30, 0.13, 0.04]) * 0.25 * (1 - water * 0.5)
    # limb: darker towards the edge at night, a bright blue rim by day
    mu = np.sqrt(np.clip(1 - r2, 0, 1))[..., None]
    globe = globe * (1 - 0.35 * (1 - mu) ** 2 * (1 - dayf)) + (1 - mu) ** 3.2 * np.array([0.55, 0.82, 1.0]) * (0.25 + 0.75 * dayf) * 0.85
    # gentle sheen from the upper left
    globe += np.exp(-(((px + 0.42) / 0.55) ** 2 + ((py - 0.50) / 0.42) ** 2))[..., None] * 0.07

    # tile: deep blue, a few stars, the glow of the atmosphere on the sunny side
    t = (yy / S)[..., None]
    bg = np.array([0.070, 0.105, 0.225]) * (1 - t) ** 1.3 + np.array([0.012, 0.020, 0.050]) * (1 - (1 - t) ** 1.3)
    bg += np.exp(-((rad * R / 592 / 1.75) ** 2))[..., None] * np.array([0.03, 0.06, 0.13])
    if not small:
        rng = np.random.default_rng(7)
        stars = np.zeros((S, S), np.float32)
        for _ in range(20):
            x, y = rng.uniform(220, S - 220, 2)
            if math.hypot(x - CX, y - CY) < R * 1.22: continue
            stars[int(y), int(x)] = rng.uniform(0.35, 1.0)
        stars = gaussian_filter(stars, 1.7) * 26 + gaussian_filter(stars, 5) * 40
        bg += stars[..., None] * np.array([0.9, 0.95, 1.0])
    dout = np.clip(rad - 1, 0, None)
    side = smooth(-0.55, 0.45, (px * (sun @ xc) + py * (sun @ yc)) / np.maximum(rad, 1e-6))
    halo = (np.exp(-dout / 0.016) * 0.85 + np.exp(-dout / 0.09) * 0.30) * (0.10 + 0.90 * side) * (rad >= 1)
    bg += halo[..., None] * np.array([0.36, 0.70, 1.0])

    edge = np.clip((1 - rad) * R + 0.5, 0, 1)[..., None]      # antialiased limb
    img = bg * (1 - edge) + globe * edge

    if not small:
        # northern lights: a curtain standing on a ring, bright at its lower edge and fading upwards
        # from green to violet; brighter towards the night side
        mp = vec(*AURORA_CENTRE)
        e1 = np.cross(mp, [1.0, 0, 0]); e1 /= np.linalg.norm(e1); e2 = np.cross(e1, mp)
        def curtain(radius, back):
            ins = r2 < radius * radius
            pz = np.sqrt(np.clip(radius * radius - r2, 0, None)) * (-1 if back else 1)
            nn = (px[..., None] * xc + py[..., None] * yc + pz[..., None] * zc) / radius
            col = np.arccos(np.clip(nn @ mp, -1, 1)) / D
            az = np.arctan2(nn @ e1, nn @ e2)
            centre = AURORA_RADIUS + 1.0 * np.sin(az * 2 + 0.6) + 0.5 * np.sin(az * 5 + 1.9)
            rays = 0.72 + 0.20 * np.sin(az * 13 + 0.7) * np.sin(az * 5 + 2.0) + 0.08 * np.sin(az * 29 + 1.1)
            band = np.exp(-((col - centre) / 0.9) ** 2) * np.clip(rays, 0.3, 1) * (0.75 + 0.25 * np.sin(az * 3 + 2.4))
            vis = (ins & (r2 > 1.0)) if back else ins          # the far side only shows above the limb
            return band * vis * (0.55 + 0.45 * (1 - smooth(-0.25, 0.25, nn @ sun)))
        HMAX, STEPS = 0.14, 18
        low, mid, high = np.array([0.30, 1.00, 0.48]), np.array([0.10, 0.90, 0.55]), np.array([0.62, 0.36, 0.95])
        aur = np.zeros((S, S, 3), np.float32)
        for k in range(STEPS):
            h = HMAX * k / (STEPS - 1); u = h / HMAX
            colr = low * (1 - u / 0.5) + mid * (u / 0.5) if u < 0.5 else mid * (1 - (u - 0.5) / 0.5) + high * ((u - 0.5) / 0.5)
            layer = curtain(1.0 + h, False) + curtain(1.0 + h, True) * 0.8
            aur += layer[..., None] * colr * (math.exp(-h / 0.055) * 0.50)
        core = blur3(aur, 2.2) + blur3(aur, 8) * 0.6
        # the curtain covers what is behind it (so it stays green over the blue sea), plus a soft glow
        peak = core.max(-1, keepdims=True)
        aa = np.clip(peak * 1.15, 0, 0.92)
        img = img * (1 - aa) + core / np.maximum(peak, 1e-4) * aa * 1.02 + blur3(aur, 26) * 0.55
    img = np.clip(img, 0, 1)

    # macOS grid: 824 px tile with 100 px margin (at 1024), and a light edge along the top
    T0, T1, RR, SS = 200, S - 200, 370, 2
    def tile(inset):
        m = Image.new('L', (S * SS, S * SS), 0)
        ImageDraw.Draw(m).rounded_rectangle([(T0 + inset) * SS, (T0 + inset) * SS, (T1 - inset) * SS - 1, (T1 - inset) * SS - 1], (RR - inset) * SS, fill=255)
        return np.asarray(m.resize((S, S), Image.LANCZOS), np.float32) / 255
    mask = tile(0)
    ring = np.clip(mask - tile(3), 0, 1) * np.clip(1 - (yy - T0) / 620, 0, 1) ** 2 * 0.30
    arr = np.zeros((S, S, 4), np.float32)
    arr[..., :3] = img * (1 - ring[..., None]) + ring[..., None]
    arr[..., 3] = mask
    return Image.fromarray((arr * 255 + 0.5).astype(np.uint8)).resize((1024, 1024), Image.LANCZOS)

if __name__ == '__main__':
    day, night, spec = texture('day.jpg', (4096, 2048)), texture('night.jpg'), texture('specular.jpg')
    full, small = build(day, night, spec), build(day, night, spec, small=True)
    ico = []
    for size in (16, 32, 48, 64, 128, 180, 256, 512, 1024):
        im = (small if size <= 32 else full).resize((size, size), Image.LANCZOS)
        im.save(f'design/icon/png/earth-now-{size}.png', optimize=True)
        if size <= 48:
            b = io.BytesIO(); im.save(b, 'PNG', optimize=True); ico.append((size, b.getvalue()))
        print('png', size)
    head = struct.pack('<HHH', 0, 1, len(ico)); off = 6 + 16 * len(ico); dirs = data = b''
    for size, d in ico:
        dirs += struct.pack('<BBBBHHII', size, size, 0, 0, 1, 32, len(d), off); off += len(d); data += d
    open('design/icon/favicon.ico', 'wb').write(head + dirs + data)
    full.resize((512, 512), Image.LANCZOS).save('site/assets/icon/earth-now-512.png', optimize=True)
    print('favicon.ico written; website icons: python3 design/icon/site-icons.py')
