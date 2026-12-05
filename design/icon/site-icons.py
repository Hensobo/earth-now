#!/usr/bin/env python3
"""Website icons from the real app icon (design/icon/png/earth-now-1024.png).

  python3 design/icon/site-icons.py      (run from the repository root, needs Pillow)

The app icon follows the macOS grid (824 px tile, 100 px margin). The website shows the
tile without the margin: header mark, favicon (PNG and .ico) and apple-touch-icon.
"""
import io, struct
from PIL import Image

tile = Image.open('design/icon/png/earth-now-1024.png').convert('RGBA').crop((100, 100, 924, 924))
def png(n, path): tile.resize((n, n), Image.LANCZOS).save(path, optimize=True)
png(128, 'site/assets/icon/app-icon-128.png')
png(64, 'site/assets/icon/favicon-64.png')
png(180, 'site/assets/icon/apple-touch-icon.png')

entries = []
for n in (16, 32, 48):
    b = io.BytesIO(); tile.resize((n, n), Image.LANCZOS).save(b, 'PNG', optimize=True); entries.append((n, b.getvalue()))
head = struct.pack('<HHH', 0, 1, len(entries)); off = 6 + 16 * len(entries); dirs = data = b''
for n, d in entries:
    dirs += struct.pack('<BBBBHHII', n, n, 0, 0, 1, 32, len(d), off); off += len(d); data += d
open('site/favicon.ico', 'wb').write(head + dirs + data)
print('site icons written')
