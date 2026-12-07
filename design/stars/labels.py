#!/usr/bin/env python3
"""Builds the sky labels of the renderer: constellation figures, their names, and deep-sky objects.

  python3 design/stars/labels.py <folder with the downloads>

Downloads (not kept in the repository), all from d3-celestial by Olaf Frohn (BSD 3-Clause),
https://github.com/ofrohn/d3-celestial/tree/master/data
  constellations.lines.json  the figures: lines from star to star (right ascension -180..180 deg, declination, J2000)
  constellations.json        the 88 constellations: names in many languages and where to write them
  messier.json               the Messier catalogue
  dsos.bright.json           bright objects outside the Messier catalogue (Magellanic Clouds, Hyades, Omega Centauri, ...)
  LICENSE                    its licence, copied into the output

Output:
  web/data/sky.json
    lines  [rank, [ra, dec, ra, dec, ...]] per line of a figure (rank 1 = best-known constellations)
    names  [ra, dec, rank, Latin name, German name, Chinese name]
    dso    [ra, dec, kind, magnitude, designation, English name, German name]
           kind: oc open cluster, gc globular cluster, gal galaxy, neb nebula, pos a place in the sky

Checks itself: every corner of a figure has to be a star of web/data/stars.bin (build.py), and the
Messier positions are compared with the second file where both list an object.
"""
import json, math, os, struct, sys

src = sys.argv[1]
root = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
load = lambda name: json.load(open(os.path.join(src, name), encoding='utf-8'))['features']

def vec(ra, dec):
    a, d = math.radians(ra), math.radians(dec)
    return (math.cos(d) * math.cos(a), math.cos(d) * math.sin(a), math.sin(d))
def sep(a, b):
    return math.degrees(math.acos(max(-1, min(1, sum(x * y for x, y in zip(a, b))))))
r3 = lambda x: round(x % 360, 3)

# --- Figures ---
raw = open(os.path.join(root, 'web/data/stars.bin'), 'rb').read()
stars = [vec(*struct.unpack_from('<2f', raw, i * 16)) for i in range(len(raw) // 16)]
lines, corners = [], set()
for f in load('constellations.lines.json'):
    for line in f['geometry']['coordinates']:
        corners.update(map(tuple, line))
        lines.append([int(f['properties']['rank']), [x for ra, dec in line for x in (r3(ra), round(dec, 3))]])
for c in corners:
    v = vec(*c)
    assert max(sum(x * y for x, y in zip(v, s)) for s in stars) > math.cos(math.radians(0.1)), ('no star at', c)
print(len(lines), 'lines,', len(corners), 'corners, each one a star of the catalogue')

# --- Names of the constellations ---
names = []
for f in load('constellations.json'):
    p, (ra, dec) = f['properties'], f['geometry']['coordinates']
    clean = lambda s: s.replace(' ', ' ').strip()
    names.append([r3(ra), round(dec, 3), int(p['rank']), clean(p['name']), clean(p['de']), clean(p['zh'])])
assert len(names) == 89                                   # 88 constellations, the Serpent in two parts

# --- Deep-sky objects ---
KIND = {'oc': 'oc', 'gc': 'gc', 's': 'gal', 'e': 'gal', 'i': 'gal', 'sd': 'gal',
        'sfr': 'neb', 'en': 'neb', 'rn': 'neb', 'snr': 'neb', 'pn': 'neb', 'pos': 'pos'}
# Common names, English and German. Objects without an entry are labelled with their designation only.
NAMES = {
    'M1': ('Crab Nebula', 'Krebsnebel'), 'M6': ('Butterfly Cluster', 'Schmetterlingshaufen'), 'M7': ('Ptolemy Cluster', 'Ptolemäus-Sternhaufen'),
    'M8': ('Lagoon Nebula', 'Lagunennebel'), 'M11': ('Wild Duck Cluster', 'Wildentenhaufen'), 'M13': ('Hercules Cluster', 'Herkuleshaufen'),
    'M16': ('Eagle Nebula', 'Adlernebel'), 'M17': ('Omega Nebula', 'Omeganebel'), 'M20': ('Trifid Nebula', 'Trifidnebel'),
    'M24': ('Small Sagittarius Star Cloud', 'Kleine Sagittarius-Sternwolke'), 'M27': ('Dumbbell Nebula', 'Hantelnebel'),
    'M31': ('Andromeda Galaxy', 'Andromedagalaxie'), 'M33': ('Triangulum Galaxy', 'Dreiecksgalaxie'), 'M42': ('Orion Nebula', 'Orionnebel'),
    'M44': ('Beehive Cluster', 'Praesepe'), 'M45': ('Pleiades', 'Plejaden'), 'M51': ('Whirlpool Galaxy', 'Whirlpool-Galaxie'),
    'M57': ('Ring Nebula', 'Ringnebel'), 'M63': ('Sunflower Galaxy', 'Sonnenblumengalaxie'), 'M64': ('Black Eye Galaxy', 'Blackeye-Galaxie'),
    'M76': ('Little Dumbbell Nebula', 'Kleiner Hantelnebel'), 'M77': ('Cetus A', 'Cetus A'), 'M81': ("Bode's Galaxy", 'Bodes Galaxie'),
    'M82': ('Cigar Galaxy', 'Zigarrengalaxie'), 'M83': ('Southern Pinwheel Galaxy', 'Südliche Feuerradgalaxie'), 'M87': ('Virgo A', 'Virgo A'),
    'M97': ('Owl Nebula', 'Eulennebel'), 'M101': ('Pinwheel Galaxy', 'Feuerradgalaxie'), 'M102': ('Spindle Galaxy', 'Spindelgalaxie'),
    'M104': ('Sombrero Galaxy', 'Sombrerogalaxie'),
    'LMC': ('Large Magellanic Cloud', 'Große Magellansche Wolke'), 'SMC': ('Small Magellanic Cloud', 'Kleine Magellansche Wolke'),
    '47 Tuc': ('47 Tucanae', '47 Tucanae'), 'ω Cen': ('Omega Centauri', 'Omega Centauri'), 'η Car': ('Carina Nebula', 'Carinanebel'),
    'h Per': ('Double Cluster', 'Doppelsternhaufen h und χ Persei'), 'χ Per': ('', ''),
    'Mel 25': ('Hyades', 'Hyaden'), 'Mel 20': ('Alpha Persei Cluster', 'Alpha-Persei-Haufen'), 'Mel 111': ('Coma Star Cluster', 'Coma-Sternhaufen'),
    'Cr 399': ('Coathanger', 'Kleiderbügel'), 'IC 2602': ('Southern Pleiades', 'Südliche Plejaden'),
    'NGC 2264': ('Christmas Tree Cluster', 'Weihnachtsbaum-Sternhaufen'), 'GalCtr': ('Galactic Centre', 'Galaktisches Zentrum'),
}
OWN = {'LMC', 'SMC', '47 Tuc', 'ω Cen', 'η Car', 'h Per', 'χ Per', 'Mel 25', 'Mel 20', 'Mel 111', 'Cr 399', 'GalCtr'}   # the name says it all: no designation in the label
messier = {f['id']: f for f in load('messier.json')}
dso = []
for k, f in messier.items():
    if k in ('M40', 'M73'): continue                      # a double star and four stars, not deep-sky objects
    p, (ra, dec) = f['properties'], f['geometry']['coordinates']
    dso.append([r3(ra), round(dec, 3), KIND[p['type']], float(p['mag']), k, *NAMES.get(k, ('', ''))])
for f in load('dsos.bright.json'):
    p, (ra, dec) = f['properties'], f['geometry']['coordinates']
    d = p['desig']
    if d.startswith('M '):
        # Listed in both files: the positions have to agree. M 4 does not (this file repeats the
        # right ascension of M 42 for it), the Messier file has it where it is, in Scorpius.
        m = messier['M' + d[2:]]['geometry']['coordinates']
        off = sep(vec(*m), vec(ra, dec))
        assert off < 0.5 or d == 'M 4', (d, off)
        continue
    en, de = NAMES.get(d, ('', ''))
    dso.append([r3(ra), round(dec, 3), KIND[p['type']], float(p['mag']), '' if d in OWN else d, en, de])
assert all(d[4] or d[5] or d[2] == 'oc' for d in dso)
dso.sort(key=lambda d: d[3])
print(len(names), 'names,', len(dso), 'deep-sky objects')

out = os.path.join(root, 'web/data/sky.json')
licence = open(os.path.join(src, 'LICENSE'), encoding='utf-8').read()   # BSD 3-Clause: the notice travels with the data
json.dump({'source': 'Figures, names and deep-sky objects from d3-celestial, https://github.com/ofrohn/d3-celestial', 'licence': licence, 'lines': lines, 'names': names, 'dso': dso}, open(out, 'w', encoding='utf-8'), ensure_ascii=False, separators=(',', ':'))
print(out, os.path.getsize(out), 'bytes')
