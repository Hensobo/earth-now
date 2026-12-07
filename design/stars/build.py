#!/usr/bin/env python3
"""Builds the sky data of the renderer from two public sources.

  python3 design/stars/build.py <folder with the downloads>     (needs opencv-python and numpy)

Downloads (not kept in the repository):
  milkyway_2020_8k.exr  NASA/Goddard Space Flight Center Scientific Visualization Studio,
                        Deep Star Maps 2020, https://svs.gsfc.nasa.gov/4851/
                        (celestial coordinates, plate carree, centre 0h right ascension, r.a. grows to the left)
  bsc5.dat.gz           Yale Bright Star Catalogue, 5th revised edition (Hoffleit & Warren 1991),
                        http://tdc-www.harvard.edu/catalogs/bsc5.dat.gz

Output:
  web/textures/milkyway.jpg       the Milky Way's glow, brightness only, slightly smoothed and tone-mapped for display.
                                  Only the band that holds it: galactic longitude across (centre in the middle), galactic
                                  latitude -52 to +23.9375 deg up, 8192x1728, the same scale as the 8192x4096 map of the whole sky
  web/textures/milkyway-wide.jpg  the brightness of the whole sky, 2048x1024, for the few small objects outside the band
  web/textures/milkyway-tint.jpg  its colour, 1024x512 (the colour changes slowly across the sky, the detail is in the brightness;
                                  one fine grey map and one small colour map need a fifth of the graphics memory of one fine colour map)
  web/data/stars.bin         Float32 x 4 per star: right ascension (deg), declination (deg), V magnitude, B-V (J2000)
"""
import gzip, os, struct, sys
os.environ['OPENCV_IO_ENABLE_OPENEXR'] = '1'
import cv2, numpy as np

src = sys.argv[1]
root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# --- Milky Way ---
img = cv2.imread(os.path.join(src, 'milkyway_2020_8k.exr'), cv2.IMREAD_UNCHANGED)[:, :, :3].astype(np.float32)
assert img.shape[:2] == (4096, 8192), img.shape
lum = img.mean(axis=2)
print('linear: min %.5f  median %.5f  p99 %.5f  max %.5f' % (lum.min(), np.median(lum), np.percentile(lum, 99), lum.max()))
knee = np.percentile(lum, 99)                          # above this the curve flattens, so the galactic centre keeps its detail instead of clipping
# Takes out the grain of single faint stars (the stars come from the catalogue). Wraps around in right ascension.
pad = 32
img = cv2.GaussianBlur(np.concatenate([img[:, -pad:], img, img[:, :pad]], axis=1), (0, 0), 2.2)[:, pad:-pad]
x = img / knee
out = np.clip(x / (1 + x) * 1.25, 0, 1) ** (1 / 2.2)   # soft shoulder, then display gamma
# Brightness = the strongest channel, colour = the picture divided by it. The renderer multiplies the two again.
small = cv2.resize(out, (1024, 512), interpolation=cv2.INTER_AREA)
peak = small.max(axis=2, keepdims=True)
tint = np.where(peak > 4 / 255, small / np.maximum(peak, 1e-6), 1.0)
bright = out.max(axis=2)
cv2.imwrite(os.path.join(root, 'web/textures/milkyway-wide.jpg'), (cv2.resize(bright, (2048, 1024), interpolation=cv2.INTER_AREA) * 255 + 0.5).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 95])
# The band in galactic coordinates. Everything bright outside it is the size of a star cluster.
H, W = bright.shape
B0, BH = -52.0, 1728                                    # lowest latitude and rows; index.html has the same numbers
GAL = np.array([[-0.0548755604, -0.8734370902, -0.4838350155],     # equatorial (J2000) -> galactic
                [0.4941094279, -0.4448296300, 0.7469822445],
                [-0.8676661490, -0.1980763734, 0.4559837762]])
l = np.radians(((np.arange(W) + 0.5) / W - 0.5) * 360)[None, :]
b = np.radians(B0 + (1 - (np.arange(BH) + 0.5) / BH) * BH * 180 / H)[:, None]
g = np.stack([np.cos(b) * np.cos(l), np.cos(b) * np.sin(l), np.sin(b) * np.ones_like(l)])
e = np.tensordot(GAL.T, g, 1)
ra, dec = np.arctan2(e[1], e[0]), np.arcsin(np.clip(e[2], -1, 1))
P = 8                                                   # padding: around in right ascension, over the poles to the other side
padded = np.concatenate([np.roll(bright[:P][::-1], W // 2, axis=1), bright, np.roll(bright[-P:][::-1], W // 2, axis=1)])
padded = np.concatenate([padded[:, -P:], padded, padded[:, :P]], axis=1)
mx = (((0.5 - ra / (2 * np.pi)) % 1) * W - 0.5 + P).astype(np.float32)
my = ((0.5 - dec / np.pi) * H - 0.5 + P).astype(np.float32)
band = np.clip(cv2.remap(padded, mx, my, cv2.INTER_LANCZOS4, borderMode=cv2.BORDER_REPLICATE), 0, 1)
cv2.imwrite(os.path.join(root, 'web/textures/milkyway.jpg'), (band * 255 + 0.5).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 92])
cv2.imwrite(os.path.join(root, 'web/textures/milkyway-tint.jpg'), (tint * 255 + 0.5).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 95, cv2.IMWRITE_JPEG_SAMPLING_FACTOR, cv2.IMWRITE_JPEG_SAMPLING_FACTOR_444])

# --- Stars ---
stars = []
for line in gzip.open(os.path.join(src, 'bsc5.dat.gz'), 'rt', encoding='latin-1'):
    try:
        ra = (int(line[75:77]) + int(line[77:79]) / 60 + float(line[79:83]) / 3600) * 15
        dec = (int(line[84:86]) + int(line[86:88]) / 60 + int(line[88:90]) / 3600) * (-1 if line[83] == '-' else 1)
        mag = float(line[102:107])
    except ValueError:
        continue                                       # 14 entries are novae and clusters without a position
    try: bv = float(line[109:114])
    except ValueError: bv = 0.6
    stars.append((ra, dec, mag, bv))
stars.sort(key=lambda s: s[2])
with open(os.path.join(root, 'web/data/stars.bin'), 'wb') as f:
    for s in stars: f.write(struct.pack('<4f', *s))
print(len(stars), 'stars, brightest:', stars[:3])
