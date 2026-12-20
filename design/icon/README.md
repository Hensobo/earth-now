# App icon

| File | Purpose |
|---|---|
| `make-icon.py` | Builds the icon from the app's own Earth textures and writes all PNGs and `favicon.ico` |
| `png/earth-now-<n>.png` | Exports at 16, 32, 48, 64, 128, 180, 256, 512 and 1024 px (macOS grid: 824 px tile, 100 px margin at 1024) |
| `favicon.ico` | 16/32/48 px |
| `site-icons.py` | Website icons (header mark, favicon, apple-touch-icon) from the real app icon |

```bash
python3 design/icon/make-icon.py
python3 design/icon/site-icons.py
```

Needs Python with numpy, scipy and Pillow. Run both from the repository root.
`build.sh` turns the PNGs into `AppIcon.icns` with `iconutil`.

The continents and the lights sit where they really are: the coastlines come from the water mask in
`web/textures`, the lights are dots at the brightest clusters of the night map. The northern lights
are drawn and placed for the look of the icon, see the notes at the top of `make-icon.py`.
The 16 and 32 px sizes use a simplified version without lights, northern lights and stars.
