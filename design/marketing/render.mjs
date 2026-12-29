// Renders the marketing images into docs/screenshots/.
//   node design/marketing/render.mjs
// Needs Playwright with Chromium. Run from the repository root.
//
// 1. Views: real renders of web/index.html at fixed dates/times (so day, night and
//    twilight are where we want them), static clouds.
// 2. Mockups: design/marketing/mockup.html frames those renders and the CI app screenshots.

import { createRequire } from 'node:module';
import { createServer } from 'node:http';
import { readFile, mkdir } from 'node:fs/promises';
import { extname, join, resolve } from 'node:path';
import { execFileSync } from 'node:child_process';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');
const root = resolve('.');
const types = { '.html': 'text/html', '.js': 'text/javascript', '.png': 'image/png', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml' };

const server = createServer(async (req, res) => {
  try {
    const path = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    const data = await readFile(join(root, path));
    res.writeHead(200, { 'content-type': types[extname(path)] || 'application/octet-stream' });
    res.end(data);
  } catch { res.writeHead(404); res.end(); }
}).listen(0);
const base = `http://localhost:${server.address().port}`;

// The views show live auroras: fetch NOAA's nowcast first and render at its "Observation Time"
// (the pictures on the site were made with the data of 2026-12-29T19:58Z, rendered at that time):
//   curl https://services.swpc.noaa.gov/json/ovation_aurora_latest.json -o web/tests/fixtures/live-tmp.json
//   OVATION_TIME=<Observation Time> node design/marketing/render.mjs   (delete live-tmp.json afterwards)
const views = [
  ['whole-earth', 'motion=fixed&lat=50&lon=-72&zoom=0.62&tilt=18&iss=0&aurora3d=0'],
  ['close-up', 'motion=fixed&lat=60&lon=20&zoom=2.2&pitch=20&y=-0.35&tilt=0&iss=0&aurora3d=1'],
  ['horizon-aurora', 'motion=fixed&lat=58&lon=5&zoom=4.2&pitch=66&heading=5&fov=50&tilt=0&iss=0&aurora3d=1'],
  ['city-lights', 'motion=fixed&lat=42&lon=10&zoom=4.2&pitch=66&heading=350&fov=50&tilt=0&iss=0&aurora3d=1'],
  // side-view and far-out show the ISS orbit as it was at that time (live orbit data from CelesTrak).
  ['side-view', 'motion=fixed&lat=62&lon=-22&zoom=1.25&tilt=20&x=0.55&iss=1&aurora3d=1'],
  ['far-out', 'motion=fixed&lat=45&lon=-60&zoom=0.3&tilt=18&iss=1&aurora3d=0'],
  ['night-sky', 'motion=fixed&lat=20&lon=60&zoom=0.45&tilt=18&x=0.45&skyLabels=1&iss=0&aurora3d=0'],
  // A name with a folder goes there instead of views/
  ['planets/aurora', 'motion=fixed&lat=52&lon=-30&zoom=3.5&pitch=62&heading=0&fov=45&iss=0&aurora3d=1'],
  // A third entry is a fixed time of its own: a summer noon for bright daylight, auroras off, no NOAA data
  ['place-day', 'motion=fixed&lat=42&lon=12&zoom=2.0&pitch=30&heading=0&fov=50&tilt=0&iss=0&fx=0', '2026-06-21T10:30:00Z'],
];
// Made by hand, not by this script:
//   planets/iss-chase.jpg  motion=iss-chase, live orbit data from CelesTrak
//   planets/iss-above.jpg  motion=iss-above, live orbit data from CelesTrak
//   planets/iss-orbit.jpg  motion=fixed&lat=10&lon=120&zoom=0.62&tilt=18&iss=1&aurora3d=0, live orbit data from CelesTrak
//   views/live-clouds.jpg  clouds=live at the moment of rendering (2026-12-10T22:50Z), no time parameter: lat=-30&lon=160&zoom=1.5&tilt=0&y=-0.2&iss=0

// Planets: desktop-sized renders and square portraits (for the line-up banner)
const planetViews = [
  ['mars', '2026-11-04T21:00:00Z', 'body=mars&motion=sun&lat=-5&zoom=1.25&tilt=20&x=0.55'],
  ['saturn', '2026-11-04T21:00:00Z', 'body=saturn&motion=sun&lat=-25&zoom=0.8&tilt=-14'],
  ['jupiter', '2026-11-04T21:00:00Z', 'body=jupiter&motion=sun&lat=-15&zoom=1.25&tilt=20&x=0.55'],
  ['moon-crescent', '2026-11-13T17:00:00Z', 'body=moon&motion=earth&zoom=0.8&tilt=0'],
  ['venus-crescent', '2026-11-04T21:00:00Z', 'body=venus&motion=earth&zoom=0.8&tilt=-20'],
  ['moon-horizon', '2026-11-04T21:00:00Z', 'body=moon&motion=sun&lat=-30&zoom=4.2&pitch=66&heading=90&fov=50&tilt=0'],
  ['neptune', '2026-11-04T21:00:00Z', 'body=neptune&motion=sun&lat=-10&zoom=0.62&tilt=18'],
  ['uranus', '2026-11-04T21:00:00Z', 'body=uranus&motion=sun&lat=20&zoom=0.62&tilt=0'],
  ['mercury', '2026-11-04T21:00:00Z', 'body=mercury&motion=sun&lat=5&zoom=0.62&tilt=18'],
  ['jupiter-aurora', '2026-11-04T21:00:00Z', 'body=jupiter&motion=sun&lat=55&zoom=0.9&tilt=0'],
  ['iss-chase', '2026-11-05T01:20:00Z', 'body=earth&motion=iss-chase'],
  ['iss-above', '2026-11-05T01:05:00Z', 'body=earth&motion=iss-above'],
  ['iss-orbit', '2026-11-05T01:05:00Z', 'body=earth&motion=fixed&lat=10&lon=80&zoom=0.62&tilt=18'],
  ['solar-eclipse', '2027-08-02T10:07:00Z', 'body=earth&motion=fixed&lat=22&lon=30&zoom=0.8&tilt=12&iss=0&fx=0'],
  ['lunar-eclipse', '2026-03-03T11:33:00Z', 'body=moon&motion=earth&zoom=0.8&tilt=0'],
  ['earth-moon', '2026-11-20T12:00:00Z', 'body=earth&motion=earth-moon&iss=0&fx=0'],
  ['sun', '2026-11-05T12:00:00Z', 'body=sun&motion=fixed&zoom=0.62&tilt=0'],
  ['sun-3d', '2026-11-05T12:00:00Z', 'body=sun&motion=fixed&zoom=0.62&tilt=0&sun3d=1'],
  ['pluto', '2026-11-04T21:00:00Z', 'body=pluto&motion=fixed&lat=20&lon=180&zoom=0.62&tilt=18'],
  // Pinned places with their local time (issue 11), four example cities
  ['pinned-places', '2026-11-04T10:00:00Z', 'body=earth&motion=fixed&lat=34&lon=22&zoom=1.6&tilt=0&iss=0&fx=0&pins='
    + encodeURIComponent('Lisbon,38.72,-9.14,Europe/Lisbon,star;Rome,41.9,12.5,Europe/Rome,home;Cairo,30.04,31.24,Africa/Cairo,heart;Dubai,25.2,55.27,Asia/Dubai,plane')],
];
const portraits = { sun: 0, mercury: 5, venus: 5, earth: 20, moon: 5, mars: 10, jupiter: 10, saturn: -25, uranus: 40, neptune: -10, pluto: 20 };

const only = (process.argv.find((a) => a.startsWith('--only=')) || '').slice(7).split(',').filter(Boolean);
const want = (name) => !only.length || only.includes(name);

// PNG to JPEG: ImageMagick where it is installed, otherwise the Mac's own sips.
const hasConvert = (() => { try { execFileSync('convert', ['-version'], { stdio: 'ignore' }); return true; } catch { return false; } })();
function toJpeg(png, quality = '88') {
  const jpg = png.replace('.png', '.jpg');
  if (hasConvert) execFileSync('convert', [png, '-strip', '-quality', quality, jpg]);
  else execFileSync('sips', ['-s', 'format', 'jpeg', '-s', 'formatOptions', quality, png, '--out', jpg], { stdio: 'ignore' });
  execFileSync('rm', [png]);
}

const browser = await chromium.launch({ args: ['--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--ignore-gpu-blocklist'] });
await mkdir('docs/screenshots/views', { recursive: true });

if (!process.argv.includes('--mockups-only')) {
  for (const [name, query, ownTime] of views) {
    if (!want(name)) continue;
    if (!ownTime && !process.env.OVATION_TIME) throw new Error('OVATION_TIME is not set, see the note above the views');
    const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 2 });
    await page.goto(ownTime
      ? `${base}/web/index.html?clouds=static&hud=0&fps=60&detail=high&time=${ownTime}&${query}`
      : `${base}/web/index.html?clouds=static&hud=0&fps=60&detail=high&ovation=tests/fixtures/live-tmp.json&time=${process.env.OVATION_TIME}&${query}`);
    await page.waitForTimeout(14000);  // camera settles, textures load
    const png = name.includes('/') ? `docs/screenshots/${name}.png` : `docs/screenshots/views/${name}.png`;
    await page.screenshot({ path: png, timeout: 180000 });
    toJpeg(png);
    await page.close();
    console.log('view', name);
  }
}

if (!process.argv.includes('--mockups-only')) {
  await mkdir('docs/screenshots/planets', { recursive: true });
  for (const [name, time, query] of planetViews) {
    if (!want(name)) continue;
    const page = await browser.newPage({ viewport: { width: 1440, height: 900 }, deviceScaleFactor: 2 });
    await page.goto(`${base}/web/index.html?clouds=static&time=${time}&${query}`);
    await page.waitForTimeout(12000);
    const png = `docs/screenshots/planets/${name}.png`;
    await page.screenshot({ path: png, timeout: 180000 });
    toJpeg(png);
    await page.close();
    console.log('planet', name);
  }
  for (const [id, lat] of Object.entries(portraits)) {
    if (!want('portrait-' + id)) continue;
    const page = await browser.newPage({ viewport: { width: 600, height: 600 }, deviceScaleFactor: 1 });
    // Pluto is shown with Sputnik Planitia, its bright heart, in front (it is in daylight at this time)
    const look = id === 'pluto' ? `motion=fixed&lat=${lat}&lon=180` : `motion=sun&lat=${lat}`;
    await page.goto(`${base}/web/index.html?body=${id}&${look}&zoom=${id === 'saturn' ? 0.82 : 0.86}&tilt=0&clouds=static&time=2026-11-04T21:00:00Z`);
    await page.waitForTimeout(9000);
    const png = `docs/screenshots/planets/portrait-${id}.png`;
    await page.screenshot({ path: png, timeout: 180000 });
    // The small pictures for the app's planet row (only with ImageMagick, so a run without it leaves them alone)
    if (hasConvert) execFileSync('convert', [png, '-resize', '128x128', '-strip', '-quality', '90', `web/thumbs/${id}.jpg`]);
    await page.close();
    console.log('portrait', id);
  }
}

const mockups = [
  ['desktop-menu', 'scene=menu', 1440, 900],
  ['desktop-settings', 'scene=settings&shot=settings-en-dark.png&wall=views/close-up.jpg', 1440, 900],
  ['desktop-settings-display', 'scene=settings&shot=settings-en-bottom.png&wall=views/side-view.jpg', 1440, 900],
  ['desktop-planets', 'scene=settings&shot=settings-saturn-dark.png&wall=planets/saturn.jpg', 1440, 900],
  ['planets-lineup', 'scene=lineup', 1440, 520],
  ['social-preview', 'scene=social', 1280, 640],
];
for (const [name, query, w, h] of mockups) {
  if (!want(name)) continue;
  const page = await browser.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: name === 'social-preview' ? 1 : 2 });
  await page.goto(`${base}/design/marketing/mockup.html?${query}`);
  await page.waitForLoadState('networkidle');
  const png = `docs/screenshots/${name}.png`;
  await page.screenshot({ path: png, timeout: 180000 });
  if (name !== 'social-preview') {
    toJpeg(png);
  }
  await page.close();
  console.log('mockup', name);
}

await browser.close();
server.close();
