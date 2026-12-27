# Wetter for Omarchy and macOS

Weather from [Deutscher Wetterdienst](https://www.dwd.de) (DWD) in the [Omarchy](https://omarchy.org) bar and in the menu bar of the Mac. A click opens a card with a live rendered sky behind the numbers: sun, drifting clouds, sunset, rain on the glass, lightning, snow, fog, and a starry night with the moon in its current phase.

![The weather card, the radar map and some of the skies](preview.png)

*Wetter aus Daten des Deutschen Wetterdienstes für die Omarchy-Leiste und die Menüleiste des Mac, mit einem lebendig gezeichneten Himmel. Die Karte erscheint auf Deutsch oder Englisch, je nach Systemsprache.*

## Install

### Omarchy

```bash
omarchy plugin add https://github.com/gfilios/omarchy-wetter.git --enable
```

It needs Omarchy with the Quickshell bar, and `curl` and `jq`. The shaders come compiled.

### macOS

It needs a Mac with Apple silicon, [Homebrew](https://brew.sh) and Apple's Command Line Tools (`xcode-select --install`). The app is built on your Mac:

```bash
brew install qtbase qtdeclarative cmake
git clone https://github.com/gfilios/omarchy-wetter.git
cd omarchy-wetter
./macos/build.sh
cp -R macos/build/Wetter.app /Applications/
open /Applications/Wetter.app
```

The weather then appears in the menu bar; there is no icon in the Dock. To start it with the Mac, right click it and choose *Start at Login*. The app uses Homebrew's Qt, so a copy runs only on Macs that have it too.

## Use

The bar shows the temperature now and today's lowest and highest: `7°  2°/9°`. An Omarchy bar at the side of the screen has room for the temperature now only.

In the bar:

| | Omarchy | macOS |
|---|---|---|
| Open or close the card | Left click | Left click |
| Fetch again | Right click | Right click, *Refresh* |
| Preview the different skies | Middle click | Right click, *Preview Skies* |
| Start at login | with the bar | Right click, *Start at Login* |
| Quit | – | Right click, *Quit Wetter* |

In the card, the same on both:

| Input | What it does |
|---|---|
| Click on the place name | Choose, search for or remove places (up to 12) |
| Left / Right | Previous or next place |
| Escape | Close |
| Click on a warning | Unfold when it applies, what to expect and what to do |
| Rain radar | Open the radar map. Click the map (or `0`) to go to your place and back, scroll, pinch or `+` / `-` to zoom, drag to move. Space plays or pauses, Left / Right step ten minutes, Escape goes back |
| `dwd.de` | Open DWD's page for the region |

The first place is the one Omarchy uses for its own weather. On the Mac it is found from your IP address, and the symbol in the menu bar turns orange while there is an official warning.

On Omarchy also from a terminal or a keybinding:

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

It has no account, no key and no tracking. It talks to:

- `api.brightsky.dev` for the weather, when the shell or the app starts, every 15 minutes (every 2 minutes after a failure), and when you open the card and the data is older than 5 minutes. Coordinates are rounded to two decimals, about a kilometre, before they are sent.
- `maps.dwd.de` for the radar pictures, only while the radar map is open (about 600 KB, then every 5 minutes). It always asks for all of Germany, so your place is not sent. On Omarchy the pictures are kept in memory until you log out, on the Mac in `~/Library/Caches/gfilios.wetter`.
- `geo.omarchy.org` to find your location from your IP address, on Omarchy only if no location is set there.
- `geocoding-api.open-meteo.com`, only while you search for a place.

Your places are kept in `~/.local/state/omarchy/gfilios.wetter.json` on Omarchy and in `~/Library/Application Support/gfilios.wetter/places.json` on the Mac.

## Update on macOS

Quit the app, then in the folder `omarchy-wetter`:

```bash
git pull
./macos/build.sh
rm -rf /Applications/Wetter.app
cp -R macos/build/Wetter.app /Applications/
open /Applications/Wetter.app
```

## Remove

On Omarchy:

```bash
omarchy plugin remove gfilios.wetter
rm ~/.local/state/omarchy/gfilios.wetter.json   # your places
```

On the Mac, turn off *Start at Login* and quit the app, then:

```bash
rm -rf /Applications/Wetter.app ~/Library/Caches/gfilios.wetter
rm -rf ~/Library/Application\ Support/gfilios.wetter   # your places
```

## Development

```bash
node tests/model.test.js   # tests
./build-shaders.sh         # after changing a shader; needs qsb from qt6-shadertools
./build-map.py             # only to redraw the map
omarchy plugin validate .
```

The card, the sky, the radar map, `Model.js`, the shaders, the map and the strings are shared. Only on Omarchy: `BarWidget.qml`, `fetch` and `fetch-radar`. `macos/` holds their counterparts for the Mac and small stand-ins for the parts of Quickshell and Omarchy that the card uses. A change to the fetching or to `BarWidget.qml` has to be made in both.

To check the Mac app after a change, this saves a picture of every state:

```bash
mkdir -p /tmp/shots && macos/build/Wetter.app/Contents/MacOS/Wetter --shots /tmp/shots
```

Strings are in `i18n/`. To add a language, copy `en.json` to its language code and translate it.

## Data and license

- Weather data: [Deutscher Wetterdienst](https://www.dwd.de/copyright), served by [Bright Sky](https://brightsky.dev), rearranged and summarised for the card. This project is not affiliated with DWD.
- Radar pictures: Deutscher Wetterdienst, recolored.
- Borders, rivers, lakes and towns on the map: © [BKG](https://www.bkg.bund.de) (2026) [dl-de/by-2-0](https://www.govdata.de/dl-de/by-2-0), VG250, VG250-EW and DLM1000, simplified by `build-map.py`.
- Place search: [Open-Meteo](https://open-meteo.com) with data from [GeoNames](https://www.geonames.org), CC BY 4.0.
- Fonts in the Mac app: [JetBrains Mono](https://www.jetbrains.com/lp/mono/) (OFL 1.1) and [Symbols Nerd Font](https://www.nerdfonts.com) (MIT).
- Code: [MIT](LICENSE).

Built with the help of [Claude Code](https://claude.com/claude-code).
