# Review changes

This revision keeps the existing app structure and applies targeted reliability fixes.

- City selection closes the search overlay, invalidates pending geocoding work,
  and hides the on-screen keyboard.
- City-search callbacks ignore responses from older queries and handle network
  and JSON errors without leaving the spinner active.
- Weather callbacks are associated with city coordinates and request IDs, so a
  late response cannot update the wrong city after the saved-city list changes.
- Weather JSON parsing validates required fields and displays the existing error
  state when the response is malformed.
- Hourly forecast filtering compares Open-Meteo's local ISO wall-clock values;
  it no longer incorrectly appends `Z` and interprets them as UTC.
- Removing a city adjusts `activeIndex` so the same selected city remains active
  when a city before it is removed, and loads the replacement when the selected
  city is deleted without changing the numeric index.
- Avoids issuing a duplicate weather request when adding a new city; the active
  index change handler owns the initial fetch.

## Validation performed here

`python3 -m unittest discover -s tests -v`: **9 tests passed**.

The tests are static regression checks. They do not execute QML or prove that
Qt Quick / Lomiri components load on the device. Run the device checks in
`TESTING.md` before treating this build as release-ready.
