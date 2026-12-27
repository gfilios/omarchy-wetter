# Wetter for Omarchy

Weather from [Deutscher Wetterdienst](https://www.dwd.de) (DWD) in the [Omarchy](https://omarchy.org) bar. A click opens a card with a live rendered sky behind the numbers: sun, drifting clouds, sunset, rain on the glass, lightning, snow, fog, and a starry night with the moon in its current phase.

![The weather card, the radar map and some of the skies](preview.png)

*Wetter aus Daten des Deutschen Wetterdienstes für die Omarchy-Leiste, mit einem lebendig gezeichneten Himmel. Die Karte erscheint auf Deutsch oder Englisch, je nach Systemsprache.*

## Install

```bash
omarchy plugin add https://github.com/gfilios/omarchy-wetter.git --enable
```

It needs Omarchy with the Quickshell bar, and `curl` and `jq`. The shaders come compiled.

## Use

| Input | What it does |
|---|---|
| Left click | Open or close the card |
| Right click | Fetch again |
| Middle click | Preview the different skies |
| Click on the place name | Choose, search for or remove places (up to 12) |
| Left / Right | Previous or next place |
| Escape | Close |
| Click on a warning | Unfold when it applies, what to expect and what to do |
| Rain radar | Open the radar map. Click the map (or `0`) to go to your place and back, scroll, pinch or `+` / `-` to zoom, drag to move. Space plays or pauses, Left / Right step ten minutes, Escape goes back |
| `dwd.de` | Open DWD's page for the region |

The first place is the one Omarchy uses for its own weather.

From a terminal or a keybinding:

```bash
omarchy-shell gfilios.wetter toggle      # open or close the card
omarchy-shell gfilios.wetter refresh     # fetch again
omarchy-shell gfilios.wetter places      # open the list of places
omarchy-shell gfilios.wetter radar       # open the radar map
omarchy-shell gfilios.wetter demo storm  # clear, clouds, overcast, sunset, rain, storm, snow, fog, night
omarchy-shell gfilios.wetter demo off    # back to the real weather
```

## Rain and warnings

- **Rain in the next two hours**, in steps of five minutes from DWD's radar, for the few square kilometres around the place. It appears only when some is coming.
- **Radar map** of Germany as a film: the last hour as measured and DWD's forecast for the next two, every ten minutes. Zoom in for rivers and some 2900 towns.
- **Official warnings** in the color of their level, with the full text a click away.

## Coverage

DWD measures in Germany. For places abroad the card uses DWD's forecast for the current hour where there is one, and says so. The radar reaches Germany and a little beyond. Official warnings exist for Germany only, in German or English.

## Network access and privacy

The plugin has no account, no key and no tracking. It talks to:

- `api.brightsky.dev` for the weather, when the shell starts, every 15 minutes (every 2 minutes after a failure), and when you open the card and the data is older than 5 minutes. Coordinates are rounded to two decimals, about a kilometre, before they are sent.
- `maps.dwd.de` for the radar pictures, only while the radar map is open (about 600 KB, then every 5 minutes). It always asks for all of Germany, so your place is not sent. The pictures are kept in memory until you log out.
- `geo.omarchy.org` to find your location from your IP address, only if no location is set in Omarchy.
- `geocoding-api.open-meteo.com`, only while you search for a place.

Your places are kept in `~/.local/state/omarchy/gfilios.wetter.json`.

## Remove

```bash
omarchy plugin remove gfilios.wetter
rm ~/.local/state/omarchy/gfilios.wetter.json   # your places
```

## Development

```bash
node tests/model.test.js   # tests
./build-shaders.sh         # after changing a shader; needs qsb from qt6-shadertools
./build-map.py             # only to redraw the map
omarchy plugin validate .
```

Strings are in `i18n/`. To add a language, copy `en.json` to its language code and translate it.

## Data and license

- Weather data: [Deutscher Wetterdienst](https://www.dwd.de/copyright), served by [Bright Sky](https://brightsky.dev), rearranged and summarised for the card. This project is not affiliated with DWD.
- Radar pictures: Deutscher Wetterdienst, recolored.
- Borders, rivers, lakes and towns on the map: © [BKG](https://www.bkg.bund.de) (2026) [dl-de/by-2-0](https://www.govdata.de/dl-de/by-2-0), VG250, VG250-EW and DLM1000, simplified by `build-map.py`.
- Place search: [Open-Meteo](https://open-meteo.com) with data from [GeoNames](https://www.geonames.org), CC BY 4.0.
- Code: [MIT](LICENSE).

Built with the help of [Claude Code](https://claude.com/claude-code).
