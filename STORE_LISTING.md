# OpenStore listing — Skies

Paste these into the app's page on open-store.io after uploading the click.

**App name (ID):** delsol-weather.tristan
**Title:** Skies
**Category:** Utilities (or Lifestyle, if you prefer)
**License:** GPL-3.0
**Keywords:** weather, forecast, temperature, rain, open-meteo, clouds

## Tagline

Beautiful weather, at a glance

## Description

Skies brings a clean, Apple Weather–style forecast to Ubuntu Touch.

- Current conditions with a large, easy-to-read temperature
- A short summary of the next hours, like "Rain expected around 17:00"
- Hourly forecast for the next 24 hours, with chance of rain
- 10-day forecast with colour-coded temperature ranges
- Feels like, humidity, wind and gusts, precipitation, UV index, sunrise and sunset
- Backgrounds that follow the weather and time of day
- Save as many cities as you like and swipe between them
- Works on an external screen with keyboard and mouse (convergence)
- Search any city in the world

No account, no API key, no ads, no tracking. Weather data comes from
Open-Meteo.com, and your saved cities stay on your phone.

Skies was designed and written with AI assistance (Claude, by Anthropic),
directed by the developer and tested on a real Ubuntu Touch phone.
It is free software under the GPL v3.

## Changelog (1.3.0)

- Convergence: on an external screen or in a large window, the city list
  becomes a sidebar and the forecast a centred column, with the 10-day
  forecast beside the details.
- Keyboard shortcuts: Ctrl+F search, F5 refresh, arrow keys to switch
  cities, Delete to remove, Esc to close.
- Shift + mouse wheel scrolls the hourly forecast.

## Changelog (1.2.0)

- New name: Skies (formerly Delsol Weather). Your saved cities carry over.
- New look inspired by Apple Weather: new icons, cards, 10-day temperature
  bars and a details grid.
- New city list: switch, add and remove cities from one place.
- New app icon.
- Fixed city names overlapping when several cities were saved.
- Fixed the remove-city prompt, which was unreadable.

## Screenshots

Use the images in `design/store-screenshots` (in this order):
1. 1-weather.png — main weather page
2. 2-details.png — 10-day forecast and details
3. 3-cities.png — city list
4. 4-night.png — clear night
5. 5-storm.png — thunderstorm

## Banner

Upload `design/openstore-banner.svg` (1200×600, text converted to outlines).
It is only shown if the app is featured on the Discover page. Regenerate with
`tools/preview/make_banner.py` (needs fontTools and the Ubuntu font).

## Links (fill in)

- Source: https://github.com/TrisDel/skies
- Support / issues: https://github.com/TrisDel/skies/issues
- Maintainer: Tristan Delsol <tristan@delsol.me>
