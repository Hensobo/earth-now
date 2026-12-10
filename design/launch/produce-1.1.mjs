// Earth Now 1.1 video (script: launch-campaign/VIDEO-1.1-SCRIPT.md, local only). Run from the repository root:
//   NODE_PATH=... LAUNCH_GPU=1 node design/launch/produce-1.1.mjs [landscape] [story] [--preview] [--recomposite]
//     --moment=2026-12-07T08:48:00Z   the recorded moment (Sun, aurora, clouds all from it)
//     --ovation=build/launch/data/ovation.json   NOAA OVATION nowcast of that moment
//     --clouds=build/launch/data/clouds-8k.png   live cloud map (clouds.matteason.co.uk) of that moment
//     --shots=a.png,b.png,...         settings screenshots (docs/screenshots/app), one per switch state
//     --music=build/launch/data/music.mp3   optional soundtrack, faded in and out
// Output: design/launch/out/earth-now-1.1-*.mp4, frames in build/launch/v11-*/.
//
// Honesty rules of this video: every Earth image is a real frame of web/index.html at the one recorded
// moment (time advances in real time only), with the real NOAA data and the real cloud map of that
// moment, no amplification (no ovscale). Settings images are real screenshots of the app.

import { mkdir } from 'node:fs/promises';
import { existsSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { openRenderer, getBrowser, baseUrl, done, smoothSample } from './capture.mjs';

const args = process.argv.slice(2);
const opt = (k, d) => (args.find((a) => a.startsWith(`--${k}=`)) || '').split('=').slice(1).join('=') || d;
const formats = ['landscape', 'story'].filter((f) => args.includes(f));
if (!formats.length) formats.push('landscape');
const preview = args.includes('--preview');
const FPS = 30, DUR = 41;
const OUT = 'design/launch/out', B = 'build/launch';
const MOMENT = Date.parse(opt('moment', '2026-12-07T08:48:00Z'));
const OVATION = opt('ovation', 'design/launch/fixtures/ovation-test.json');
const CLOUDS = opt('clouds', '');
// CI run 47792518188 (branch video/settings-shots): default, ISS off, default again, 3D auroras on, Ultra
const SHOTS = opt('shots', ['en-bottom', 'video-iss-off', 'en-bottom', 'video-3d-on', 'video-ultra'].map((n) => `assets/v11/settings-${n}.png`).join(','));
const MUSIC = opt('music', '');
const MUSIC_START = opt('musicstart', '185');   // Henning: "ab 3:05"   // seconds into the recording
await mkdir(OUT, { recursive: true });

const iso = (ms) => new Date(ms).toISOString();
const V = (v) => ({ pitch: 0, heading: 0, tilt: 0, fov: 30, x: 0, y: 0, ...v });
const ULTRA = { detail: 'ultra', ultraBase: '../build/launch/ultra/' };   // link to the installed Ultra pack
// In capture mode "detail" in the URL is a texture folder: the 8K night lights and clouds of the launch set
const HIGH = 'detail=../design/launch/textures/';

// --- Segments: each one is a camera path, rendered only for its time window --------------------------
// fade: [in start, in end, out start, out end]; the later segment is drawn over the earlier one.
const SEG = {
  landscape: [
    // one continuous flight: in to the aurora over Alaska, then up and across to the Side View on the desktop
    { name: 'main', fade: [0, 0, 22.1, 22.9], query: `ovation=../${OVATION}&fx=1&aurora3d=1&${HIGH}`, keys: [
      { t: 0, view: V({ lat: 47, lon: -143, zoom: 1.6, pitch: 24, fov: 40, y: 0.05 }) },
      { t: 4.6, view: V({ lat: 56, lon: -142, zoom: 4.2, pitch: 62, heading: 0, fov: 50, y: 0.05 }), ease: 'sine' },
      { t: 8.6, view: V({ lat: 57, lon: -131, zoom: 4.2, pitch: 62, heading: -5, fov: 50, y: 0.05 }), ease: 'linear' },
      { t: 10.8, view: V({ lat: 46, lon: -88, zoom: 0.9, pitch: 8, heading: 0, tilt: 10, fov: 34, x: 0.25, y: 0 }), ease: 'inOut' },
      { t: 13.0, view: V({ lat: 30, lon: -16, zoom: 1.25, pitch: 0, tilt: 20, fov: 30, x: 0.55 }), ease: 'inOut' },
      { t: 22.9, view: V({ lat: 30, lon: -10, zoom: 1.25, tilt: 20, x: 0.55 }), ease: 'linear' }] },
    // ISS Chase after the click in the menu; stays the wallpaper behind the settings window
    { name: 'iss', fade: [21.9, 22.7, 30.0, 31.2], skip: !args.includes('--iss'), query: `fx=1&iss=1&issPath=1&${HIGH}`, keys: [
      { t: 21.9, view: V({ motion: 'iss-chase' }) }, { t: 31.2, view: V({ motion: 'iss-chase' }) }] },
    // after the click on Ultra: from a horizon like the ISS view down to the coast, then out to the closing frame
    { name: 'ultra', fade: [30.0, 31.2, 99, 100], query: `ovation=../${OVATION}&fx=1&aurora3d=1`, view: ULTRA, warm: 8000, settle: 350, keys: [
      { t: 30.0, view: V({ lat: 37, lon: 0, zoom: 4.0, pitch: 66, heading: 60, fov: 50 }) },   // Henning: Europe, not the Middle East
      { t: 33.4, view: V({ lat: 41.0, lon: 10.0, zoom: 5.0, pitch: 30, heading: 20, fov: 40 }), ease: 'sine' },
      { t: 34.6, view: V({ lat: 41.2, lon: 10.6, zoom: 4.8, pitch: 30, heading: 20, fov: 40 }), ease: 'linear' },
      { t: 37.6, view: V({ lat: 26, lon: 2, zoom: 0.85, pitch: 0, heading: 0, tilt: 16, fov: 30, x: 0.42 }), ease: 'inOut' },
      { t: DUR, view: V({ lat: 26, lon: 4, zoom: 0.83, tilt: 16, fov: 30, x: 0.42 }), ease: 'linear' }] },
  ],
  // 9:16: text above and below a 16:10 screen (y 560 to 1235); no text in the top 250 or bottom 300 px
  story: [
    // aurora below the headline, then the same Side View inside the screen (wide lens: the screen strip
    // of the tall frame sees the same angle as the landscape frame)
    { name: 'main', fade: [0, 0, 22.1, 22.9], query: `ovation=../${OVATION}&fx=1&aurora3d=1&${HIGH}`, keys: [
      { t: 0, view: V({ lat: 47, lon: -143, zoom: 0.62, pitch: 10, fov: 40, y: -0.22 }) },
      { t: 4.6, view: V({ lat: 56, lon: -142, zoom: 2.8, pitch: 62, heading: 0, fov: 70, y: -0.12 }), ease: 'sine' },
      { t: 8.6, view: V({ lat: 57, lon: -131, zoom: 2.8, pitch: 62, heading: -5, fov: 70, y: -0.12 }), ease: 'linear' },
      { t: 10.8, view: V({ lat: 46, lon: -88, zoom: 0.5, pitch: 8, heading: 0, tilt: 10, fov: 60, x: 0.25, y: 0.03 }), ease: 'inOut' },
      { t: 13.0, view: V({ lat: 30, lon: -16, zoom: 0.44, pitch: 0, tilt: 20, fov: 74.6, x: 0.55, y: 0.066 }), ease: 'inOut' },
      { t: 22.9, view: V({ lat: 30, lon: -10, zoom: 0.44, tilt: 20, fov: 74.6, x: 0.55, y: 0.066 }), ease: 'linear' }] },
    // the app's ISS Chase camera is fixed: render it at the screen's own size and place it into the screen
    { name: 'iss', fade: [21.9, 22.7, 30.0, 31.2], skip: !args.includes('--iss'), size: [1080, 675], rect: [0, 560, 1080, 675],
      query: `fx=1&iss=1&issPath=1&${HIGH}`, keys: [
      { t: 21.9, view: V({ motion: 'iss-chase' }) }, { t: 31.2, view: V({ motion: 'iss-chase' }) }] },
    { name: 'ultra', fade: [30.0, 31.2, 99, 100], query: `ovation=../${OVATION}&fx=1&aurora3d=1`, view: ULTRA, warm: 8000, settle: 350, keys: [
      { t: 30.0, view: V({ lat: 37, lon: 0, zoom: 2.66, pitch: 66, heading: 60, fov: 70, y: -0.05 }) },
      { t: 33.4, view: V({ lat: 41.0, lon: 10.0, zoom: 3.15, pitch: 40, heading: 20, fov: 60, y: -0.3 }), ease: 'sine' },
      { t: 34.6, view: V({ lat: 41.2, lon: 10.6, zoom: 3.05, pitch: 40, heading: 20, fov: 60, y: -0.3 }), ease: 'linear' },
      // closing frame (Henning: Earth bigger and filling, northern lights at the top, text split: name above, line below)
      { t: 37.6, view: V({ lat: 35, lon: -32, zoom: 0.56, pitch: 0, heading: 0, tilt: 0, fov: 30, y: 0 }), ease: 'inOut' },
      { t: DUR, view: V({ lat: 35, lon: -30, zoom: 0.56, fov: 30, y: 0 }), ease: 'linear' }] },
  ],
};

const win = (t, [a, b, c, d]) => (b > a ? Math.min(1, Math.max(0, (t - a) / (b - a))) : t >= a ? 1 : 0)
  * (1 - (d > c ? Math.min(1, Math.max(0, (t - c) / (d - c))) : 0));
const smooth = (x) => x * x * (3 - 2 * x);

async function renderSegment(format, s, w, h, scale) {
  const dir = `${B}/v11-${format}${preview ? '-prev' : ''}/${s.name}`;
  await mkdir(dir, { recursive: true });
  const i0 = Math.floor(s.fade[0] * FPS), i1 = Math.min(Math.ceil(s.fade[3] * FPS), Math.round(DUR * FPS));
  const todo = [];
  for (let i = i0; i < i1; i++) if (!existsSync(`${dir}/${String(i).padStart(4, '0')}.png`)) todo.push(i);
  if (!todo.length) return;
  const r = await openRenderer({ width: w, height: h, scale, query: s.query, cloudFile: CLOUDS });
  const view = (t) => ({ ...smoothSample(s.keys, t), ...(s.view || {}), ...(s.keys[0].view.motion ? { motion: s.keys[0].view.motion } : {}) });
  if (s.warm) {   // Ultra tiles load around the view: draw once and wait before the first real frame
    await r.frame(iso(MOMENT + todo[0] / FPS * 1000), todo[0] / FPS, view(todo[0] / FPS), `${dir}/warm.png`);
    await r.page.waitForTimeout(s.warm);
  }
  const t0 = Date.now();
  for (const [n, i] of todo.entries()) {
    const t = i / FPS;
    const v = view(t);
    if (s.settle && v.zoom > 1.8) { await r.frame(iso(MOMENT + t * 1000), t, v, `${dir}/settle.png`); await r.page.waitForTimeout(s.settle); }
    await r.frame(iso(MOMENT + t * 1000), t, v, `${dir}/${String(i).padStart(4, '0')}.png`);
    if (n % 90 === 0) console.log(format, s.name, n, '/', todo.length, `${((Date.now() - t0) / 1000).toFixed(0)} s`);
  }
  await r.close();
}

// Menu bar clock: Berlin time of the moment, as macOS shows it ("Mon 7 Dec  09:48")
function clock(ms) {
  const d = new Date(ms), f = (o) => new Intl.DateTimeFormat('en-GB', { timeZone: 'Europe/Berlin', ...o }).format(d);
  return `${f({ weekday: 'short' })} ${f({ day: 'numeric' })} ${f({ month: 'short' })}  ${f({ hour: '2-digit', minute: '2-digit', hour12: false })}`;
}
function srcLine(ms) {
  const d = new Date(ms);
  const date = new Intl.DateTimeFormat('en-GB', { timeZone: 'UTC', day: 'numeric', month: 'short', year: 'numeric' }).format(d);
  const time = new Intl.DateTimeFormat('en-GB', { timeZone: 'UTC', hour: '2-digit', minute: '2-digit', hour12: false }).format(d);
  return `Aurora: NOAA SWPC OVATION · ${date}, ${time} UTC`;
}

async function composite(format, segs, w, h) {
  const name = `v11-${format}${preview ? '-prev' : ''}`;
  const dir = `${B}/${name}/final`;
  await mkdir(dir, { recursive: true });
  const browser = await getBrowser();
  const page = await browser.newPage({ viewport: { width: w, height: h }, deviceScaleFactor: 1 });
  const q = new URLSearchParams({ src: srcLine(MOMENT), clock: clock(MOMENT), shots: SHOTS });
  await page.goto(`${baseUrl()}/design/launch/overlay-1.1.html?${q}`);
  await page.evaluate(() => document.fonts.ready);
  for (let i = 0; i < Math.round(DUR * FPS); i++) {
    const path = `${dir}/${String(i).padStart(4, '0')}.png`;
    if (existsSync(path) && !args.includes('--recomposite')) continue;
    const t = i / FPS;
    const act = segs.filter((s) => !s.skip && win(t, s.fade) > 0).slice(-2);
    const layers = act.map((s, k) => ({ src: `${baseUrl()}/${B}/${name}/${s.name}/${String(i).padStart(4, '0')}.png`,
      a: k === 0 && act.length === 2 ? 1 : smooth(win(t, s.fade)), rect: s.rect }));
    await page.evaluate((a) => window.setFrame(a), { t, layers, format });
    await page.screenshot({ path });
  }
  await page.close();
}

function encode(format) {
  const name = `v11-${format}${preview ? '-prev' : ''}`;
  const out = preview ? `${B}/${name}.mp4` : `${OUT}/earth-now-1.1-${format}.mp4`;
  const a = ['-y', '-loglevel', 'error', '-framerate', String(FPS), '-i', `${B}/${name}/final/%04d.png`];
  if (MUSIC) a.push('-ss', MUSIC_START, '-i', MUSIC, '-filter_complex', `[1:a]afade=t=in:d=1.5,afade=t=out:st=${DUR - 2.5}:d=2.5,loudnorm=I=-16:TP=-1.5:LRA=11[m]`, '-map', '0:v', '-map', '[m]', '-c:a', 'aac', '-b:a', '192k', '-shortest');
  a.push('-c:v', 'libx264', '-profile:v', 'high', '-preset', preview ? 'veryfast' : 'slow', '-crf', preview ? '22' : '16',
    '-pix_fmt', 'yuv420p', '-r', String(FPS), '-movflags', '+faststart');
  if (!MUSIC) a.push('-an');
  a.push(out);
  execFileSync('ffmpeg', a, { stdio: 'inherit' });
  console.log('wrote', out);
}

for (const format of formats) {
  const segs = SEG[format];
  if (!segs) { console.log('no segments yet for', format); continue; }
  const [w, h] = format === 'story' ? [1080, 1920] : [1920, 1080];
  const [rw, rh, sc] = preview ? [w / 2, h / 2, 1] : [w, h, 1.5];
  for (const s of segs) if (!s.skip) await renderSegment(format, s, ...(s.size ? s.size.map((v) => preview ? Math.round(v / 2) : v) : [rw, rh]), sc);
  await composite(format, segs, w, h);
  encode(format);
}
await done();
