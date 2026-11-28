# UI and keyboard refresh

Changes in this revision:

- Removed startup auto-focus from the hidden city-search TextField.
- Search TextField focus now follows `root.showSearch`, so it is focused only
  while the user has explicitly opened the search overlay.
- Closing search clears focus through the binding and hides the virtual keyboard.
- Increased top spacing above the city title to keep it clear of the screen edge.
- Added a larger current-condition weather glyph above the temperature.
- Refined city title, temperature, condition, hourly labels, and forecast typography.

Validation:
- 11 project static tests pass (`python -m unittest discover -s tests -v`).
- QML runtime/device behavior still needs confirmation on the Ubuntu Touch device;
  this environment does not provide the Lomiri/Qt runtime.
