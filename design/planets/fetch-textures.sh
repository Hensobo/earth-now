#!/usr/bin/env bash
# Downloads the planet and Moon textures, and the current ISS orbit (CelesTrak), from Solar System Scope (CC BY 4.0,
# https://www.solarsystemscope.com/textures/) and stores web-sized copies in
# web/textures/planets/. Run by .github/workflows/textures.yml; works locally too.
#
# Needs curl and ImageMagick (convert).
set -euo pipefail
cd "$(dirname "$0")/../.."

OUT=web/textures/planets
BASE=https://www.solarsystemscope.com/textures/download
mkdir -p "$OUT" build/textures

# name in the app   candidates on solarsystemscope.com (best first)   largest width (never enlarged)
while read -r name candidates width; do
  got=""
  for c in ${candidates//,/ }; do
    if curl -fsSL --retry 3 -o "build/textures/$c" "$BASE/$c"; then got=$c; break; fi
    echo "  not available: $c"
  done
  [[ -n "$got" ]] || { echo "No source for $name"; exit 1; }
  if [[ "$name" == *.png ]]; then
    convert "build/textures/$got" -resize "${width}x>" -strip "$OUT/$name"
  else
    convert "build/textures/$got" -resize "${width}x>" -strip -sampling-factor 4:2:0 -quality 86 -interlace JPEG "$OUT/$name"
  fi
  echo "$name <- $got ($(identify -format '%wx%h' "$OUT/$name"), $(du -h "$OUT/$name" | cut -f1))"
done <<'EOF'
mercury.jpg  8k_mercury.jpg,2k_mercury.jpg                         8192
venus.jpg    4k_venus_atmosphere.jpg,2k_venus_atmosphere.jpg       4096
moon.jpg     8k_moon.jpg,2k_moon.jpg                               8192
mars.jpg     8k_mars.jpg,2k_mars.jpg                               8192
jupiter.jpg  8k_jupiter.jpg,2k_jupiter.jpg                         8192
saturn.jpg   8k_saturn.jpg,2k_saturn.jpg                           8192
saturn-ring.png 8k_saturn_ring_alpha.png,2k_saturn_ring_alpha.png  2048
uranus.jpg   2k_uranus.jpg                                         2048
neptune.jpg  2k_neptune.jpg                                        2048
EOF

# Pluto: NASA's global colour map from the New Horizons flyby (credit NASA/JHUAPL/SwRI),
# https://science.nasa.gov/resource/pluto-global-color-map/. The map runs from longitude 0 to 360;
# -roll puts longitude 0 in the middle like the other maps. Black areas were never photographed.
curl -fsSL --retry 3 -o build/textures/pluto.jpg \
  https://assets.science.nasa.gov/content/dam/science/psd/solar/2023/09/p/l/pluto_color_mapmosaic.jpg
convert build/textures/pluto.jpg -resize 4096x2048! -roll +2048+0 -strip -sampling-factor 4:2:0 -quality 86 -interlace JPEG "$OUT/pluto.jpg"
echo "pluto.jpg <- pluto_color_mapmosaic.jpg ($(identify -format '%wx%h' "$OUT/pluto.jpg"), $(du -h "$OUT/pluto.jpg" | cut -f1))"

rm -rf build/textures
ls -la "$OUT"

# Fallback orbit of the ISS (used when CelesTrak can't be reached). Refreshed by CI.
mkdir -p web/data
if curl -fsSL --retry 3 "https://celestrak.org/NORAD/elements/gp.php?CATNR=25544&FORMAT=TLE" -o web/data/iss.tle.tmp \
   && grep -q '^1 25544' web/data/iss.tle.tmp; then
  mv web/data/iss.tle.tmp web/data/iss.tle; cat web/data/iss.tle
else
  rm -f web/data/iss.tle.tmp; echo "Could not refresh the ISS orbit"
fi
