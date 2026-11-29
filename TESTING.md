# Skies — validation notes

## Automated checks

Run the suite from the project root:

```bash
python3 -m unittest discover -s tests -v
```

`tests/test_project.py` holds static checks (delimiters, request guards, the
search close path, metadata, the 1.1 layout decisions).

`tests/test_ui_runtime.py` loads `qml/Main.qml` in a real Qt Quick engine with
`tools/preview`: Lomiri stand-ins plus a local fake Open-Meteo server, so the
app's own fetch, parse and layout code runs. It fails on any QML warning and
checks behaviour: the remove sheet is centred and readable, the city list does
not raise the keyboard, no hint text covers search results, every weather code
has an icon, snow has its own backdrop. It is skipped unless PyQt5 (with
QtQuick) and `xvfb-run` are installed; on Ubuntu:

```bash
sudo apt install python3-pyqt5 python3-pyqt5.qtquick qml-module-qtquick2 \
  qml-module-qtquick-controls2 qml-module-qtquick-templates2 \
  qml-module-qtquick-localstorage qml-module-qtquick-window2 libqt5svg5 xvfb fonts-ubuntu
```

To look at the screens yourself:

```bash
tools/preview/preview.sh . /tmp/shots            # all scenarios as PNGs
tools/preview/preview.sh . /tmp/shots main cities
```

The Lomiri parts are approximations (Button, TextField, ActivityIndicator,
MainView), so the preview is close to, not identical with, the device.

## Device validation still required

On the Ubuntu Touch development machine:

```bash
clickable build
clickable review
clickable install
clickable launch
```

Then verify city search/selection, weather refresh and retry, swiping between
cities, removing the active and a non-active city, and restarting the app to
check saved cities. Capture the terminal output if any step fails.

New in 1.1.0, worth checking on the phone:

- Icons render in colour (they are SVGs in `assets/icons`; the emoji were not).
- Typing in search finds cities as you type, without pressing space
  (predictive text is now off for that field).
- The list button and a tap on the city name open the city list **without**
  the keyboard; the + button opens it **with** the keyboard.
- Scroll down: a compact "City · 8° | Overcast" header appears at the top.
- The bottom bar sits above the system gesture area and nothing shows through it.

## Known environment limitation

This project imports Qt Quick Controls and Lomiri Components. The static test
suite cannot replace `qmllint`, `qmlscene`, `qmltestrunner`, or a real Ubuntu
Touch device. Those tools were not available in the review environment.


## Convergence (1.3.0)

Connect a screen, keyboard and mouse (or use a tablet in landscape):

- The city list is a sidebar on the left; the forecast is a centred column
  with the 10-day forecast beside the details.
- Resize the Skies window narrow and wide: it switches to the phone layout
  (bottom bar, list behind the list button) and back.
- Ctrl+F types into the search; results appear as you type; Esc clears.
- ← / → switch cities; F5 refreshes; Delete then Enter removes the shown city.
- Shift + mouse wheel scrolls the hourly forecast.

To preview a monitor-sized window here:

```bash
QT_SCALE_FACTOR=1 HARNESS_SIZE=1920x1050 tools/preview/preview.sh . /tmp/wide main cities search
QT_SCALE_FACTOR=1 HARNESS_SIZE=1920x1050 tools/preview/preview.sh . /tmp/wide wide-checks
```

## City removal regression check

- Open the city list (list button or tap the city name), tap Edit, tap the red
  circle on a city and confirm Remove; the city should disappear and the shown
  city should stay the same.
- Holding a city in the list, or holding the city name on its page, also offers removal.
- The final remaining city is intentionally protected from deletion (the sheet says why).
