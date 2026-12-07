#!/usr/bin/env python3
"""Builds the sky data of the renderer from two public sources.

  python3 design/stars/build.py <folder with the downloads>     (needs opencv-python and numpy)

Downloads (not kept in the repository):
  milkyway_2020_4k.exr  NASA/Goddard Space Flight Center Scientific Visualization Studio,
                        Deep Star Maps 2020, https://svs.gsfc.nasa.gov/4851/
                        (celestial coordinates, plate carree, centre 0h right ascension, r.a. grows to the left)
  bsc5.dat.gz           Yale Bright Star Catalogue, 5th revised edition (Hoffleit & Warren 1991),
                        http://tdc-www.harvard.edu/catalogs/bsc5.dat.gz

Output:
  web/textures/milkyway.jpg  the Milky Way's glow, 4096x2048, slightly smoothed and tone-mapped for display
  web/data/stars.bin         Float32 x 4 per star: right ascension (deg), declination (deg), V magnitude, B-V (J2000)
"""
import gzip, os, struct, sys
os.environ['OPENCV_IO_ENABLE_OPENEXR'] = '1'
import cv2, numpy as np

src = sys.argv[1]
root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

# --- Milky Way ---
img = cv2.imread(os.path.join(src, 'milkyway_2020_4k.exr'), cv2.IMREAD_UNCHANGED)[:, :, :3].astype(np.float32)
assert img.shape[:2] == (2048, 4096), img.shape
lum = img.mean(axis=2)
print('linear: min %.5f  median %.5f  p99 %.5f  max %.5f' % (lum.min(), np.median(lum), np.percentile(lum, 99), lum.max()))
knee = np.percentile(lum, 99)                          # above this the curve flattens, so the galactic centre keeps its detail instead of clipping
# Takes out the grain of single faint stars (the stars come from the catalogue). Wraps around in right ascension.
pad = 16
img = cv2.GaussianBlur(np.concatenate([img[:, -pad:], img, img[:, :pad]], axis=1), (0, 0), 1.8)[:, pad:-pad]
x = img / knee
out = np.clip(x / (1 + x) * 1.25, 0, 1) ** (1 / 2.2)   # soft shoulder, then display gamma
cv2.imwrite(os.path.join(root, 'web/textures/milkyway.jpg'), (out * 255 + 0.5).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 95])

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
