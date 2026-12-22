# Changelog

All notable changes to Earth Now are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow
[Semantic Versioning](https://semver.org/).

## [2.0.0] - Unreleased

### Added
- The Moon, the Sun and the planets: Mercury, Venus, Mars, Jupiter, Saturn, Uranus, Neptune and Pluto
  can be chosen instead of Earth. Pluto uses the map New Horizons brought back.
- The Sun in two views: the live disc from NASA's Solar Dynamics Observatory, and a 3D view with
  loops, fans and glowing gas where the real active regions are.
- Pinned places: mark places on the globe with a name of your own, an icon and their local time.
  The main place and the markers are separate, and the menu has a switch for the markers.
- Screen saver: Earth Now can install a screen saver that shows the same view as the wallpaper.
  It is installed from the settings, a short guide shows how to choose it in System Settings, and it
  is kept up to date when the app is updated.

### Changed
- New app icon, drawn from the app's own maps of Earth.
- The ISS has the look of the pinned places: a white marker, its name on frosted glass, a trail that
  fades out behind it and fine dots for the path ahead.
- The settings window has pages with tabs below the preview instead of one long list, and every
  option is always shown.
- The menu bar menu looks like the system's own, and the desktop follows while it is open.
- Earth: the atmosphere is drawn in layers like in photos from orbit, clouds have height, twilight
  stays on the limb and the night glow is green, its real colour.
- Mercury, the Moon, Mars, Jupiter and Saturn come in 8K, Venus in 4K.
- The About window has a picture.

[2.0.0]: https://github.com/Hensobo/earth-now/compare/v1.1.2...release/2.0

## [1.1.2] - 2026-12-18

### Fixed
- Live clouds: when the cloud map arrives broken (a nearly white sheet that traces the continents),
  Earth Now no longer shows it.
- Live clouds: if the usual cloud map is broken or cannot be reached, the clouds now come straight
  from EUMETSAT's satellite images. This map is coarser, and low cloud at night can look thinner
  than it is, but it shows the real weather of the moment.
- If no live clouds can be loaded at all, the settings window and the info line say so, and the
  built-in clouds are shown until the live ones are back.
- Ultra detail: the map was rebuilt again and again when looking far north or south, which made
  the picture stutter.

### Changed
- Simplified Chinese is complete for everything that came with 1.1. Thank you, WD_MoonMoonBird.

[1.1.2]: https://github.com/Hensobo/earth-now/releases/tag/v1.1.2

## [1.1.1] - 2026-12-10

### Changed
- The settings window now shows which version is installed, at the bottom. Until now this was only
  in *About Earth Now*.
- The credits in the settings window and in *About Earth Now* name the sources of the stars, the
  Milky Way and the constellations.

### Fixed
- 3D auroras were cut off in a straight line at the bottom of the picture when the camera flew low
  with a steep tilt.

[1.1.1]: https://github.com/Hensobo/earth-now/releases/tag/v1.1.1

## [1.1.0] - 2026-12-10

The Earth, even more alive: auroras, the space station and sharper detail.

### New
- **Auroras, only when they are really there.** Northern and southern lights on Earth's night side,
  placed and brightened by NOAA's OVATION aurora nowcast. Where NOAA sees no aurora, Earth Now
  shows none.
- **3D auroras.** Switch on *3D auroras* and the lights stand up as curtains between 90 and 300 km
  altitude: a folded arc along the auroral oval with swirls, rays and soft glow bands, modelled on
  photos taken from the ISS. This uses more graphics power, so the flat style is the default.
- **The ISS, live.** The International Space Station's real position with its orbit for about the
  next 90 minutes, updated from CelesTrak twice a day and calculated every frame (SGP4). Shown with
  NASA's 3D model, solar arrays turning to the Sun like the real ones.
- **Two ISS views.** *ISS Chase* follows the station with Earth's horizon ahead. *Above the ISS*
  floats high above it as it crosses continents and oceans.
- **A real night sky.** About 9,000 stars from the Yale Bright Star Catalogue at their real
  positions, with their real brightness and colour, and the Milky Way from NASA's Deep Star Maps
  behind them. The sky turns with the Earth, and over the night side the faint stars and the Milky
  Way come out.
- **Constellations and deep-sky objects.** A new switch draws the figures of the 88 constellations
  with their names and marks the Messier objects and other bright nebulae, star clusters and
  galaxies. Off by default.
- **When to look up.** The info line shows when the ISS will next be visible from your place with
  the naked eye, and how high it will climb.
- **Texture detail.** *High* shows the night lights and clouds in 8K (sharper, uses more graphics
  memory). *Standard* stays as light as before. *Ultra* adds NASA's full-resolution maps around the
  place you look at, from a detail pack (about 33 MB) that is downloaded once in the app and can be
  removed again.
- **Simplified Chinese**, translated by [@WDMoonMoonBird](https://github.com/WDMoonMoonBird) (#12).
  The texts that are new in 1.1 are still shown in English there.
- New switches in the settings: *Show the ISS*, *Show its orbit*, *Show constellations & deep-sky
  objects*, *Show auroras* and *3D auroras*.
- The time & sun position overlay now also shows the aurora activity (Kp).
- **Support Earth Now…** in the menu opens the Ko-fi page, if you'd like to chip in.

### Notes
- New network requests, each only while the feature is on: `celestrak.org` for the ISS orbit
  (twice a day) and `services.swpc.noaa.gov` for the aurora activity and nowcast (every 30
  minutes). The ISS and the auroras are on by default and can be switched off in the settings. If
  you choose *Ultra*, the detail pack is downloaded once from `github.com`. See SECURITY.md.
- If CelesTrak can't be reached, the app uses the ISS orbit that shipped with it and tries again
  later.
- Your settings from version 1.0 are kept.
- Credits: aurora data from NOAA SWPC, ISS model from NASA, ISS orbit from CelesTrak, stars from
  the Yale Bright Star Catalogue, Milky Way from NASA's Scientific Visualization Studio,
  constellations and deep-sky objects from d3-celestial.

[1.1.0]: https://github.com/Hensobo/earth-now/releases/tag/v1.1.0

## [1.0.0] - 2026-11-04

First public release.

### Features
- A 3D Earth as your desktop background, lit by the **real position of the sun** – with twilight,
  city lights on the night side, sun glint on the oceans and a soft atmosphere.
- **Live clouds** from weather satellites, refreshed every three hours. Without internet the app
  falls back to built-in clouds and quietly tries again later.
- **Five views** – Whole Earth, Close-up, Horizon, Side View (Earth left or right) and Far Out – plus
  your own saved views.
- **Your place:** search any city or address (Apple Maps); the camera glides there.
- **Motion:** orbit the Earth, stay above your place, or follow the sun.
- **Easy on the battery:** the frame rate adapts to the actual motion; covered or sleeping screens
  pause completely.
- One window per display, on all Spaces, below your desktop icons – clicks go straight through.
- Menu bar controls, settings window with live preview, **Open at Login**.
- English and German.
- Universal app for Apple Silicon and Intel Macs, macOS 13 Ventura or later.

[1.0.0]: https://github.com/Hensobo/earth-now/releases/tag/v1.0.0
