// Skies (formerly Delsol Weather) — an Apple Weather–style app for Ubuntu Touch
// Single-file QML app (plus a few small components in this folder) that runs
// with Lomiri UI components.
//
// Features:
//  - Live weather from Open-Meteo (https://open-meteo.com), no API key
//  - City search (Open-Meteo geocoding, also free)
//  - Saved cities, persisted on device, swipe horizontally between them
//  - City list (tap the city name or the list button) to switch, add and
//    remove cities; long-pressing the city name also offers removal
//
// Data source: Open-Meteo — free, no API key needed.

import QtQuick 2.12
import QtQuick.Controls 2.12
import QtQuick.LocalStorage 2.12
import Lomiri.Components 1.3
import Lomiri.Components.Themes 1.3

MainView {
    id: root
    applicationName: "delsol-weather.tristan"
    automaticOrientation: true
    width: units.gu(50)
    height: units.gu(95)

    // ---------------------------------------------------------------- state
    property var cities: []       // [{ name, lat, lon }]
    property int activeIndex: 0
    property var cityData: []     // per city: { loading, hasError, current, hourly, daily }

    // search state
    property bool showSearch: false
    // Wide window (convergence: external screen, tablet landscape, a large
    // desktop window): the city list becomes a sidebar and the forecast keeps
    // a readable width instead of stretching across the screen.
    readonly property bool wide: width >= units.gu(90)
    // True only when the user asked to type (the + button or a tap on the
    // field). Opening the city list must not pop the keyboard.
    property bool searchKeyboard: false
    property bool editingCities: false
    property bool searching: false
    property var searchResults: []
    // Ignore stale geocoding responses when the user types quickly.
    property int searchRequestId: 0
    // Track the newest weather request by city coordinates, not list index.
    property int weatherRequestSerial: 0
    property var weatherRequestIds: ({})

    // Backdrop colours, animated between conditions.
    property color bgTop: "#2f7bd0"
    property color bgBottom: "#79b3ea"
    Behavior on bgTop { ColorAnimation { duration: 600 } }
    Behavior on bgBottom { ColorAnimation { duration: 600 } }

    Component.onCompleted: {
        // Restore saved cities and keep the keyboard hidden at startup.
        loadCities()
        Qt.inputMethod.hide()
    }

    // convenience bindings for the active city
    property var active: cities.length ? cities[activeIndex] : null
    property var activeData: cityData[activeIndex] || null
    property string placeName: active ? active.name : ""
    property bool loading: activeData ? activeData.loading : false
    property bool hasError: activeData ? activeData.hasError : false
    property var current: activeData ? activeData.current : null
    property var hourly: activeData ? activeData.hourly : []
    property var daily: activeData ? activeData.daily : []

    // ------------------------------------------------------------ code maps
    function wmoText(code) {
        var map = {
            0: "Clear", 1: "Mostly clear", 2: "Partly cloudy", 3: "Overcast",
            45: "Fog", 48: "Freezing fog",
            51: "Light drizzle", 53: "Drizzle", 55: "Heavy drizzle",
            56: "Freezing drizzle", 57: "Freezing drizzle",
            61: "Light rain", 63: "Rain", 65: "Heavy rain",
            66: "Freezing rain", 67: "Freezing rain",
            71: "Light snow", 73: "Snow", 75: "Heavy snow", 77: "Snow grains",
            80: "Rain showers", 81: "Rain showers", 82: "Violent showers",
            85: "Snow showers", 86: "Snow showers",
            95: "Thunderstorm", 96: "Storm, hail", 99: "Storm, hail"
        }
        return map[code] || "—"
    }
    function isSnow(code) { return (code >= 71 && code <= 77) || code === 85 || code === 86 }
    function isWet(code) { return (code >= 51 && code <= 67) || (code >= 80 && code <= 82) || code >= 95 }

    // Icon file for a WMO weather code (assets/icons, drawn for this app;
    // emoji rendered as small monochrome glyphs on the device).
    function wmoIcon(code, isDay) {
        var name
        if (code === 0) name = isDay ? "clear-day" : "clear-night"
        else if (code === 1 || code === 2) name = isDay ? "partly-day" : "partly-night"
        else if (code === 3) name = "cloudy"
        else if (code === 45 || code === 48) name = "fog"
        else if (code >= 51 && code <= 55) name = "drizzle"
        else if (code === 56 || code === 57 || code === 66 || code === 67) name = "freezing"
        else if (code === 61 || code === 63) name = "rain"
        else if (code === 65 || code === 82) name = "heavy-rain"
        else if (code === 80 || code === 81) name = isDay ? "showers-day" : "showers-night"
        else if (isSnow(code)) name = "snow"
        else if (code >= 95) name = "thunder"
        else name = "cloudy"
        return Qt.resolvedUrl("../assets/icons/" + name + ".svg")
    }
    function uiIcon(name) { return Qt.resolvedUrl("../assets/icons/ui-" + name + ".svg") }

    // Background gradient per condition. Most specific ranges first: snow
    // codes (71+) used to fall into the rain branch (51+).
    function bgStops(code, isDay) {
        if (code >= 95) return isDay ? ["#2b2d48", "#5a5175"] : ["#15162a", "#35304c"]
        if (isSnow(code)) return isDay ? ["#6f86a3", "#b8c8da"] : ["#1f2b3d", "#4a5a70"]
        if (isWet(code)) return isDay ? ["#3d5066", "#71849a"] : ["#141d2b", "#2e3c50"]
        if (code === 45 || code === 48) return isDay ? ["#6e7b89", "#a9b4bf"] : ["#232a33", "#47515c"]
        if (code === 3) return isDay ? ["#4f6680", "#8b9db2"] : ["#1b2230", "#3a4558"]
        if (code === 1 || code === 2) return isDay ? ["#2f6fbf", "#86b4e0"] : ["#0e1a36", "#2c3d66"]
        return isDay ? ["#2f7bd0", "#79b3ea"] : ["#0a1430", "#253663"]
    }

    // Colour along a cold → hot scale, for the 10-day temperature bars.
    function tempColor(t) {
        var stops = [[-10, [94, 92, 230]], [0, [100, 210, 255]], [10, [99, 230, 190]],
                     [18, [255, 214, 10]], [26, [255, 159, 10]], [34, [255, 69, 58]]]
        if (t <= stops[0][0]) t = stops[0][0]
        if (t >= stops[stops.length - 1][0]) t = stops[stops.length - 1][0]
        for (var i = 1; i < stops.length; i++) {
            if (t <= stops[i][0]) {
                var a = stops[i - 1], b = stops[i]
                var f = (t - a[0]) / (b[0] - a[0])
                return Qt.rgba((a[1][0] + (b[1][0] - a[1][0]) * f) / 255,
                               (a[1][1] + (b[1][1] - a[1][1]) * f) / 255,
                               (a[1][2] + (b[1][2] - a[1][2]) * f) / 255, 1)
            }
        }
        return "white"
    }

    function deg(v) { return (v === null || v === undefined) ? "—" : Math.round(v) + "°" }
    function hourLabel(iso) { return iso.substring(11, 13) + ":00" }
    function clockLabel(iso) { return iso ? String(iso).substring(11, 16) : "—" }
    function dayLabel(iso, idx) {
        if (idx === 0) return "Today"
        var names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        var d = new Date(iso + "T12:00:00")
        return names[d.getDay()]
    }
    function compass(degrees) {
        if (degrees === null || degrees === undefined) return ""
        var names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        return names[Math.round(((degrees % 360) + 360) % 360 / 45) % 8]
    }
    function uvLevel(uv) {
        if (uv === null || uv === undefined) return ""
        if (uv < 3) return "Low"
        if (uv < 6) return "Moderate"
        if (uv < 8) return "High"
        if (uv < 11) return "Very high"
        return "Extreme"
    }
    function feelsNote(cur) {
        if (!cur || cur.feels === null) return ""
        var diff = cur.feels - cur.temp
        if (Math.abs(diff) < 2) return "Similar to the actual temperature."
        if (diff < 0) return cur.wind >= 15 ? "Wind is making it feel colder."
                                            : "Feels colder than the actual temperature."
        return cur.humidity >= 60 ? "Humidity is making it feel warmer."
                                  : "Feels warmer than the actual temperature."
    }
    // One plain sentence about the next hours, as Apple Weather does.
    function hourlySummary(hrs, cur) {
        if (!cur || !hrs || !hrs.length) return ""
        var nowWet = isWet(cur.code) || isSnow(cur.code)
        for (var i = 1; i < Math.min(hrs.length, 12); i++) {
            var c = hrs[i].code
            var wet = isWet(c) || isSnow(c)
            if (!nowWet && wet)
                return (isSnow(c) ? "Snow" : "Rain") + " expected around " + hourLabel(hrs[i].time) + "."
            if (nowWet && !wet)
                return wmoText(cur.code) + " easing around " + hourLabel(hrs[i].time) + "."
        }
        var s = wmoText(cur.code) + " conditions for the next few hours."
        if (cur.gusts && cur.gusts >= 40) s += " Gusts up to " + Math.round(cur.gusts) + " km/h."
        return s
    }
    function pick(arr, i) { return (arr && arr[i] !== undefined) ? arr[i] : null }

    // ------------------------------------------------------------- fetching
    function loadFor(i) {
        if (i < 0 || i >= cities.length || !cities[i]) return
        var city = cities[i]
        var key = String(city.lat) + "," + String(city.lon)
        var requestId = ++weatherRequestSerial
        var requestIds = {}
        for (var existingKey in weatherRequestIds)
            requestIds[existingKey] = weatherRequestIds[existingKey]
        requestIds[key] = requestId
        weatherRequestIds = requestIds

        setData(i, { loading: true, hasError: false, current: null, hourly: [], daily: [] })
        var url = "https://api.open-meteo.com/v1/forecast" +
            "?latitude=" + city.lat + "&longitude=" + city.lon +
            "&current=temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m,is_day" +
            ",apparent_temperature,wind_direction_10m,wind_gusts_10m,dew_point_2m" +
            "&hourly=temperature_2m,weather_code,is_day,precipitation_probability" +
            "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max" +
            ",uv_index_max,sunrise,sunset" +
            "&timezone=auto&forecast_days=10"
        var xhr = new XMLHttpRequest()
        xhr.open("GET", url)
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            if (root.weatherRequestIds[key] !== requestId) return

            // The city array can change while a request is in flight.
            var targetIndex = -1
            for (var n = 0; n < root.cities.length; n++) {
                if (String(root.cities[n].lat) + "," + String(root.cities[n].lon) === key) {
                    targetIndex = n
                    break
                }
            }
            if (targetIndex < 0) return
            if (xhr.status !== 200) {
                root.setData(targetIndex, { loading: false, hasError: true })
                return
            }

            try {
                var d = JSON.parse(xhr.responseText)
                if (!d.current || !d.hourly || !d.daily ||
                        !d.hourly.time || !d.daily.time ||
                        !d.daily.temperature_2m_max || !d.daily.temperature_2m_min)
                    throw new Error("Weather response is missing forecast fields")

                var c = d.current
                // Fields beyond the original set are optional: a missing one
                // hides its detail rather than failing the whole city.
                var cur = {
                    temp: c.temperature_2m, code: c.weather_code,
                    humidity: c.relative_humidity_2m, wind: c.wind_speed_10m,
                    isDay: c.is_day === 1,
                    max: d.daily.temperature_2m_max[0],
                    min: d.daily.temperature_2m_min[0],
                    time: c.time || "",
                    feels: c.apparent_temperature !== undefined ? c.apparent_temperature : null,
                    windDir: c.wind_direction_10m !== undefined ? c.wind_direction_10m : null,
                    gusts: c.wind_gusts_10m !== undefined ? c.wind_gusts_10m : null,
                    dew: c.dew_point_2m !== undefined ? c.dew_point_2m : null,
                    precip: root.pick(d.daily.precipitation_probability_max, 0),
                    uv: root.pick(d.daily.uv_index_max, 0),
                    sunrise: root.pick(d.daily.sunrise, 0),
                    sunset: root.pick(d.daily.sunset, 0),
                    nextSunrise: root.pick(d.daily.sunrise, 1)
                }
                var hrs = []
                // timezone=auto returns local wall-clock values; don't parse them as UTC.
                var currentHour = String(c.time || "").substring(0, 13)
                for (var j = 0; j < d.hourly.time.length; j++) {
                    if (currentHour && String(d.hourly.time[j]).substring(0, 13) < currentHour) continue
                    if (hrs.length >= 24) break
                    hrs.push({ time: d.hourly.time[j], temp: d.hourly.temperature_2m[j],
                               code: d.hourly.weather_code[j], isDay: d.hourly.is_day[j] === 1,
                               precip: root.pick(d.hourly.precipitation_probability, j) })
                }
                var dly = []
                for (j = 0; j < d.daily.time.length; j++)
                    dly.push({ date: d.daily.time[j], code: d.daily.weather_code[j],
                               max: d.daily.temperature_2m_max[j], min: d.daily.temperature_2m_min[j],
                               precip: d.daily.precipitation_probability_max
                                   ? d.daily.precipitation_probability_max[j] : null })
                root.setData(targetIndex, {
                    loading: false, hasError: false, current: cur, hourly: hrs, daily: dly
                })
            } catch (e) {
                console.log("Weather response could not be parsed for " + city.name + ": " + e)
                root.setData(targetIndex, { loading: false, hasError: true })
            }
        }
        xhr.onerror = function () {
            if (root.weatherRequestIds[key] !== requestId) return
            for (var n = 0; n < root.cities.length; n++) {
                if (String(root.cities[n].lat) + "," + String(root.cities[n].lon) === key) {
                    root.setData(n, { loading: false, hasError: true })
                    break
                }
            }
        }
        xhr.send()
    }

    // Immutable-style array update so QML property change notices fire
    function setData(i, patch) {
        var base = cityData[i] || { loading: false, hasError: false, current: null, hourly: [], daily: [] }
        var merged = {}
        for (var k in base) merged[k] = base[k]
        for (k in patch) merged[k] = patch[k]
        var arr = cityData.slice()
        arr[i] = merged
        cityData = arr
    }

    // ------------------------------------------------- persistence (cities)
    function openDb() {
        return LocalStorage.openDatabaseSync("sunny-cities", "1.0", "Saved cities", 10000)
    }
    function loadCities() {
        var list = []
        try {
            openDb().readTransaction(function (tx) {
                var rs = tx.executeSql("SELECT name, lat, lon, idx FROM cities ORDER BY idx")
                for (var i = 0; i < rs.rows.length; i++)
                    list.push({ name: rs.rows[i].name, lat: rs.rows[i].lat, lon: rs.rows[i].lon })
            })
        } catch (e) {}
        if (list.length === 0) list = [{ name: "Amsterdam", lat: 52.3676, lon: 4.9041 }]
        cities = list
        var blanks = []
        for (var i = 0; i < list.length; i++) blanks.push(null)
        cityData = blanks
        loadFor(0)
    }
    function saveCities() {
        try {
            openDb().transaction(function (tx) {
                tx.executeSql("DROP TABLE IF EXISTS cities")
                tx.executeSql("CREATE TABLE IF NOT EXISTS cities (name TEXT, lat REAL, lon REAL, idx INTEGER)")
                for (var i = 0; i < cities.length; i++)
                    tx.executeSql("INSERT INTO cities VALUES (?, ?, ?, ?)",
                                  [cities[i].name, cities[i].lat, cities[i].lon, i])
            })
        } catch (e) {}
    }

    // -------------------------------------------------- adding / removing
    function openCity(r) {
        // Close the search overlay before switching to the selected city.
        root.closeSearch()
        root.searchRequestId++
        root.searching = false
        // already saved? just switch to it
        for (var i = 0; i < cities.length; i++) {
            if (Math.abs(cities[i].lat - r.lat) < 0.01 && Math.abs(cities[i].lon - r.lon) < 0.01) {
                activeIndex = i
                if (!cityData[i]) loadFor(i)
                return
            }
        }
        var list = cities.concat([{ name: r.name, lat: r.lat, lon: r.lon }])
        var blanks = cityData.slice()
        blanks.push(null)
        cities = list
        cityData = blanks
        activeIndex = list.length - 1
        saveCities()
    }

    // Switch to a saved city from the city list.
    function showCity(i) {
        root.closeSearch()
        if (i >= 0 && i < cities.length) {
            activeIndex = i
            if (!cityData[i]) loadFor(i)
        }
    }

    function removeCity(i) {
        if (cities.length <= 1 || i < 0 || i >= cities.length) return
        var oldActiveIndex = activeIndex
        var list = cities.slice()
        list.splice(i, 1)
        var data = cityData.slice()
        data.splice(i, 1)

        cities = list
        cityData = data

        // Preserve the same active city when an earlier item is removed.
        if (i < oldActiveIndex)
            activeIndex = oldActiveIndex - 1
        else if (i === oldActiveIndex)
            activeIndex = Math.min(i, list.length - 1)
        else
            activeIndex = oldActiveIndex

        // If the removed city was active and the index did not change,
        // the active-index handler will not run; load the replacement explicitly.
        if (swipe.currentIndex !== activeIndex)
            swipe.currentIndex = activeIndex
        if (!cityData[activeIndex])
            loadFor(activeIndex)
        if (cities.length <= 1)
            editingCities = false
        refreshBackdrop()
        saveCities()
    }

    // Open search only after an explicit user action. The search field must
    // never acquire focus while the hidden overlay is being constructed.
    // withKeyboard === false opens the city list without the keyboard.
    function openSearch(withKeyboard) {
        searchResults = []
        searchField.text = ""
        editingCities = false
        searchKeyboard = withKeyboard !== false
        showSearch = true
        // Fill in the list's temperatures for cities not yet visited.
        for (var i = 0; i < cities.length; i++)
            if (!cityData[i]) loadFor(i)
    }

    function closeSearch() {
        // In the sidebar the field stays on screen: clear what was typed.
        if (wide) searchField.text = ""
        showSearch = false
        searchKeyboard = false
        editingCities = false
        Qt.inputMethod.hide()
    }

    // City search via the Open-Meteo geocoding API (also free, no key).
    function searchCities(query) {
        var trimmed = String(query || "").trim()
        var requestId = ++searchRequestId
        if (trimmed.length < 2) {
            searching = false
            searchResults = []
            return
        }

        searching = true
        var xhr = new XMLHttpRequest()
        xhr.open("GET", "https://geocoding-api.open-meteo.com/v1/search?name=" +
                 encodeURIComponent(trimmed) + "&count=15&language=en&format=json")
        xhr.onreadystatechange = function () {
            if (xhr.readyState !== XMLHttpRequest.DONE) return
            if (requestId !== root.searchRequestId) return
            searching = false
            if (xhr.status !== 200) {
                searchResults = []
                return
            }
            try {
                var d = JSON.parse(xhr.responseText)
                var list = []
                if (d.results) for (var i = 0; i < d.results.length; i++) {
                    var r = d.results[i]
                    list.push({ name: r.name, country: r.country || "",
                                admin: r.admin1 || "", lat: r.latitude, lon: r.longitude })
                }
                searchResults = list
            } catch (e) {
                console.log("City search response could not be parsed: " + e)
                searchResults = []
            }
        }
        xhr.onerror = function () {
            if (requestId !== root.searchRequestId) return
            searching = false
            searchResults = []
        }
        xhr.send()
    }

    onShowSearchChanged: {
        if (!showSearch) Qt.inputMethod.hide()
    }

    // ------------------------------------------------- keyboard (convergence)
    // Shortcuts for use with a keyboard. Arrow keys and Delete are left to the
    // search field while it has focus.
    function focusSearch() {
        if (!wide) openSearch(true)
        searchKeyboard = true
        searchField.forceActiveFocus()
    }
    Shortcut {
        sequences: [StandardKey.Find, StandardKey.New]
        onActivated: root.focusSearch()
    }
    Shortcut {
        sequences: [StandardKey.Refresh, "Ctrl+R"]
        onActivated: root.loadFor(root.activeIndex)
    }
    Shortcut {
        sequence: "Right"
        enabled: !searchField.activeFocus && !removeConfirm.shown && !root.showSearch
        onActivated: if (root.activeIndex < root.cities.length - 1) root.activeIndex++
    }
    Shortcut {
        sequence: "Left"
        enabled: !searchField.activeFocus && !removeConfirm.shown && !root.showSearch
        onActivated: if (root.activeIndex > 0) root.activeIndex--
    }
    Shortcut {
        sequences: [StandardKey.Delete]
        enabled: !searchField.activeFocus && !removeConfirm.shown && !root.showSearch
        onActivated: removeConfirm.openFor(root.activeIndex)
    }
    Shortcut {
        sequence: "Escape"
        enabled: !removeConfirm.shown
        onActivated: {
            if (searchField.text.length) searchField.text = ""
            else if (root.showSearch) root.closeSearch()
            else root.searchKeyboard = false
        }
    }

    // --------------------------------------------------------- main surface
    Rectangle {
        id: backdrop
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { id: gradTop; position: 0; color: root.bgTop }
            GradientStop { id: gradBottom; position: 1; color: root.bgBottom }
        }
    }

    function refreshBackdrop() {
        var cur = activeData ? activeData.current : null
        var stops = cur ? bgStops(cur.code, cur.isDay) : ["#2f7bd0", "#79b3ea"]
        bgTop = stops[0]
        bgBottom = stops[1]
    }
    onActiveDataChanged: refreshBackdrop()
    onActiveIndexChanged: {
        refreshBackdrop()

        // Keep the visible SwipeView page in sync with the selected city.
        if (swipe.currentIndex !== activeIndex)
            swipe.currentIndex = activeIndex

        // Lazily fetch weather for a city the first time it is selected.
        if (activeIndex >= 0 && activeIndex < cities.length && !cityData[activeIndex])
            loadFor(activeIndex)
    }

    // Horizontal pager, one page per city. A plain snapping ListView rather
    // than SwipeView + Repeater: when the city list was replaced (on start-up
    // with saved cities) SwipeView left some pages at x = 0, stacked on the
    // first page, so their city names were drawn over each other.
    ListView {
        id: swipe
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.right: parent.right
        anchors.left: root.wide ? searchPage.right : parent.left
        orientation: ListView.Horizontal
        snapMode: ListView.SnapOneItem
        highlightRangeMode: ListView.StrictlyEnforceRange
        highlightMoveDuration: 250
        boundsBehavior: Flickable.StopAtBounds
        interactive: true
        clip: true
        model: root.cities
        // Keep neighbouring pages alive so swiping is smooth.
        cacheBuffer: width * 2

        // Keep the selected city updated when the user swipes manually.
        onCurrentIndexChanged: {
            if (root.activeIndex !== currentIndex)
                root.activeIndex = currentIndex
        }
        // A new model resets currentIndex to 0; restore the selected city.
        onCountChanged: if (count > 0 && currentIndex !== root.activeIndex)
                            currentIndex = Math.min(root.activeIndex, count - 1)

        // One swipeable weather page per saved city
        delegate: Item {
            id: page
            property int idx: index
            readonly property var cityWeather: root.cityData[idx] || null
            readonly property var current: cityWeather ? cityWeather.current : null
            readonly property var hourly: cityWeather ? cityWeather.hourly : []
            readonly property var daily: cityWeather ? cityWeather.daily : []
            readonly property bool loading: cityWeather ? cityWeather.loading : false
            readonly property bool hasError: cityWeather ? cityWeather.hasError : false
            readonly property string cityName: root.cities[idx] ? root.cities[idx].name : ""
            // 0 at the top, 1 once the big header has scrolled away.
            readonly property real collapse: Math.max(0, Math.min(1,
                (flick.contentY - units.gu(16)) / units.gu(8)))
            // Card width: the page less its margins, capped so lines stay
            // readable on a monitor; two columns below the hourly card when
            // there is room (10-day beside the details).
            readonly property real contentWidth: Math.min(width - units.gu(3.2), units.gu(130))
            readonly property bool twoColumns: contentWidth >= units.gu(88)
            width: swipe.width
            height: swipe.height

            Flickable {
                id: flick
                objectName: "cityFlick"
                anchors.fill: parent
                contentWidth: width
                // Room at the bottom so the last card clears the toolbar.
                contentHeight: body.height + (root.wide ? units.gu(4) : units.gu(10))
                clip: true
                maximumFlickVelocity: 6000
                boundsBehavior: Flickable.DragAndOvershootBounds

                Column {
                    id: body
                    width: page.width
                    spacing: units.gu(1.2)

                    // --------------------------------------------------- header
                    Column {
                        id: header
                        width: parent.width
                        topPadding: units.gu(7)
                        bottomPadding: units.gu(3)
                        spacing: units.gu(0.4)
                        opacity: 1 - page.collapse

                        // City name; tap for the city list, long-press to remove.
                        Item {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.min(nameRow.width, page.width - units.gu(4))
                            height: nameRow.height
                            Row {
                                id: nameRow
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: units.gu(0.5)
                                Text {
                                    id: cityTitle
                                    text: page.cityName
                                    width: Math.min(implicitWidth, page.width - units.gu(9))
                                    color: "white"
                                    font.pixelSize: units.gu(3.4)
                                    font.weight: Font.Medium
                                    elide: Text.ElideRight
                                }
                                Image {
                                    // The list is always on screen when wide.
                                    visible: !root.wide
                                    anchors.verticalCenter: cityTitle.verticalCenter
                                    source: root.uiIcon("chevron-down")
                                    width: units.gu(2.2); height: width
                                    sourceSize.width: width * 2; sourceSize.height: height * 2
                                    opacity: 0.8
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -units.gu(1)
                                onClicked: root.openSearch(false)
                                onPressAndHold: removeConfirm.openFor(idx)
                            }
                        }

                        // Current conditions
                        Image {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: !!page.current
                            source: page.current ? root.wmoIcon(page.current.code, page.current.isDay) : ""
                            width: units.gu(7); height: width
                            sourceSize.width: width * 2; sourceSize.height: height * 2
                        }
                        // Temperature, centred on the digits: the degree
                        // sign hangs off to the right as in Apple Weather.
                        Item {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: !!page.current
                            width: tempNumber.implicitWidth
                            height: tempNumber.implicitHeight * 0.86
                            Text {
                                id: tempNumber
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.verticalCenter: parent.verticalCenter
                                text: page.current ? Math.round(page.current.temp) : ""
                                color: "white"
                                font.pixelSize: units.gu(12)
                                font.weight: Font.Light
                            }
                            Text {
                                anchors.left: tempNumber.right
                                anchors.top: tempNumber.top
                                text: "°"
                                color: "white"
                                font.pixelSize: units.gu(12)
                                font.weight: Font.Light
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: !!page.current
                            text: page.current ? wmoText(page.current.code) : ""
                            color: Qt.rgba(1, 1, 1, 0.92)
                            font.pixelSize: units.gu(2.3)
                            font.weight: Font.Medium
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: !!page.current
                            text: page.current
                                  ? "H:" + deg(page.current.max) + "   L:" + deg(page.current.min) : ""
                            color: Qt.rgba(1, 1, 1, 0.92)
                            font.pixelSize: units.gu(2.1)
                            font.weight: Font.Medium
                        }

                        // Loading
                        Item { width: 1; height: units.gu(6); visible: page.loading }
                        ActivityIndicator {
                            anchors.horizontalCenter: parent.horizontalCenter
                            running: page.loading
                            visible: page.loading
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: page.loading
                            text: "Loading weather…"
                            color: Qt.rgba(1, 1, 1, 0.8)
                            font.pixelSize: units.gu(1.8)
                            topPadding: units.gu(1)
                        }
                    }

                    // ----------------------------------------------- error card
                    GlassCard {
                        width: page.contentWidth
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: page.hasError
                        height: visible ? implicitHeight : 0
                        contentHeight: errorColumn.height
                        Column {
                            id: errorColumn
                            width: parent.width
                            spacing: units.gu(1)
                            Image {
                                anchors.horizontalCenter: parent.horizontalCenter
                                source: root.uiIcon("alert")
                                width: units.gu(3.4); height: width
                                sourceSize.width: width * 2; sourceSize.height: height * 2
                                opacity: 0.9
                            }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: "Couldn’t load the weather"
                                color: "white"
                                font.pixelSize: units.gu(2.1)
                                font.weight: Font.DemiBold
                            }
                            Text {
                                width: parent.width
                                horizontalAlignment: Text.AlignHCenter
                                text: "Check your connection and try again."
                                color: Qt.rgba(1, 1, 1, 0.75)
                                font.pixelSize: units.gu(1.7)
                                wrapMode: Text.Wrap
                            }
                            Item { width: 1; height: units.gu(0.4) }
                            AbstractButton {
                                id: retryButton
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: retryRow.width + units.gu(4)
                                height: units.gu(4.6)
                                onClicked: loadFor(idx)
                                Rectangle {
                                    anchors.fill: parent
                                    radius: height / 2
                                    color: Qt.rgba(1, 1, 1, retryButton.pressed ? 0.32 : 0.2)
                                }
                                Row {
                                    id: retryRow
                                    anchors.centerIn: parent
                                    spacing: units.gu(0.8)
                                    Image {
                                        anchors.verticalCenter: parent.verticalCenter
                                        source: root.uiIcon("refresh")
                                        width: units.gu(2); height: width
                                        sourceSize.width: width * 2; sourceSize.height: height * 2
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "Retry"; color: "white"
                                        font.pixelSize: units.gu(1.9); font.weight: Font.Medium
                                    }
                                }
                            }
                            Item { width: 1; height: units.gu(0.4) }
                        }
                    }

                    // ---------------------------------------------- hourly card
                    GlassCard {
                        id: hourlyCard
                        width: page.contentWidth
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: !!page.current
                        height: visible ? implicitHeight : 0
                        title: ""
                        contentHeight: hourlySummaryText.height + units.gu(1.6) + hourlyList.height

                        Text {
                            id: hourlySummaryText
                            width: parent.width
                            text: root.hourlySummary(page.hourly, page.current)
                            color: "white"
                            font.pixelSize: units.gu(1.8)
                            wrapMode: Text.Wrap
                            lineHeight: 1.1
                        }
                        Rectangle {
                            id: hourlyDivider
                            anchors.top: hourlySummaryText.bottom
                            anchors.topMargin: units.gu(0.8)
                            width: parent.width
                            height: 1
                            color: Qt.rgba(1, 1, 1, 0.16)
                        }
                        ListView {
                            id: hourlyList
                            anchors.top: hourlyDivider.bottom
                            anchors.topMargin: units.gu(0.8)
                            width: parent.width
                            height: units.gu(11.5)
                            orientation: ListView.Horizontal
                            clip: true
                            spacing: units.gu(0.4)
                            boundsBehavior: Flickable.StopAtBounds
                            model: page.hourly

                            // Mouse and touchpad: a horizontal swipe, or Shift + wheel,
                            // scrolls the hours; a plain wheel still scrolls the page.
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.NoButton
                                onWheel: {
                                    var dx = wheel.angleDelta.x
                                    if (dx === 0 && (wheel.modifiers & Qt.ShiftModifier))
                                        dx = wheel.angleDelta.y
                                    if (dx === 0) { wheel.accepted = false; return }
                                    var maxX = Math.max(0, hourlyList.contentWidth - hourlyList.width)
                                    hourlyList.contentX = Math.max(0, Math.min(maxX, hourlyList.contentX - dx))
                                }
                            }
                            delegate: Column {
                                width: units.gu(5.6)
                                spacing: units.gu(0.5)
                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    text: index === 0 ? "Now" : hourLabel(modelData.time)
                                    color: "white"
                                    font.pixelSize: units.gu(1.7)
                                    font.weight: index === 0 ? Font.DemiBold : Font.Medium
                                }
                                Item {
                                    width: parent.width
                                    height: units.gu(5)
                                    Image {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        y: modelData.precip >= 30 ? 0 : units.gu(0.6)
                                        source: root.wmoIcon(modelData.code, modelData.isDay)
                                        width: units.gu(3.6); height: width
                                        sourceSize.width: width * 2; sourceSize.height: height * 2
                                    }
                                    Text {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        visible: modelData.precip >= 30
                                        text: modelData.precip + "%"
                                        color: "#7fd3ff"
                                        font.pixelSize: units.gu(1.35)
                                        font.weight: Font.DemiBold
                                    }
                                }
                                Text {
                                    width: parent.width
                                    horizontalAlignment: Text.AlignHCenter
                                    text: deg(modelData.temp)
                                    color: "white"
                                    font.pixelSize: units.gu(2)
                                    font.weight: Font.Medium
                                }
                            }
                        }
                    }

                    // 10-day and details: stacked on a phone, side by side when wide.
                    Grid {
                        id: lowerSection
                        anchors.horizontalCenter: parent.horizontalCenter
                        columns: page.twoColumns ? 2 : 1
                        spacing: units.gu(1.2)
                        readonly property real dailyWidth: page.twoColumns
                            ? Math.round((page.contentWidth - spacing) * 0.48) : page.contentWidth

                    // ----------------------------------------------- daily card
                    GlassCard {
                        id: dailyCard
                        width: lowerSection.dailyWidth
                        title: dailyCard.daily.length + "-day forecast"
                        iconSource: root.uiIcon("list")
                        visible: !!page.current
                        height: visible ? implicitHeight : 0
                        readonly property var daily: page.daily
                        readonly property real rowHeight: units.gu(5.6)
                        readonly property real lo: {
                            var m = 1e9
                            for (var i = 0; i < daily.length; i++) m = Math.min(m, daily[i].min)
                            return m
                        }
                        readonly property real hi: {
                            var m = -1e9
                            for (var i = 0; i < daily.length; i++) m = Math.max(m, daily[i].max)
                            return m
                        }
                        contentHeight: Math.max(1, daily.length) * rowHeight

                        Column {
                            width: parent.width
                            Repeater {
                                model: dailyCard.daily
                                delegate: Item {
                                    width: parent.width
                                    height: dailyCard.rowHeight

                                    Rectangle {
                                        visible: index > 0
                                        width: parent.width; height: 1
                                        color: Qt.rgba(1, 1, 1, 0.12)
                                    }
                                    Row {
                                        anchors.fill: parent
                                        Text {
                                            width: parent.width * 0.2
                                            height: parent.height; verticalAlignment: Text.AlignVCenter
                                            text: dayLabel(modelData.date, index)
                                            color: "white"
                                            font.pixelSize: units.gu(2)
                                            font.weight: index === 0 ? Font.DemiBold : Font.Medium
                                        }
                                        Item {
                                            width: parent.width * 0.14; height: parent.height
                                            Column {
                                                anchors.centerIn: parent
                                                Image {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    source: root.wmoIcon(modelData.code, true)
                                                    width: units.gu(3.2); height: width
                                                    sourceSize.width: width * 2; sourceSize.height: height * 2
                                                }
                                                Text {
                                                    anchors.horizontalCenter: parent.horizontalCenter
                                                    visible: modelData.precip !== null && modelData.precip >= 30
                                                    text: modelData.precip + "%"
                                                    color: "#7fd3ff"
                                                    font.pixelSize: units.gu(1.3)
                                                    font.weight: Font.DemiBold
                                                }
                                            }
                                        }
                                        Text {
                                            width: parent.width * 0.13; height: parent.height
                                            verticalAlignment: Text.AlignVCenter
                                            horizontalAlignment: Text.AlignRight
                                            text: deg(modelData.min)
                                            color: Qt.rgba(1, 1, 1, 0.62)
                                            font.pixelSize: units.gu(2)
                                            font.weight: Font.Medium
                                        }
                                        Item { width: parent.width * 0.04; height: 1 }
                                        // Range bar on a shared scale for all ten days,
                                        // coloured by temperature; today marks "now".
                                        Item {
                                            width: parent.width * 0.35; height: parent.height
                                            readonly property real span: (dailyCard.hi - dailyCard.lo) || 1
                                            Rectangle {
                                                id: track
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width; height: units.gu(0.6)
                                                radius: height / 2
                                                color: Qt.rgba(0, 0, 0, 0.22)
                                            }
                                            Rectangle {
                                                anchors.verticalCenter: parent.verticalCenter
                                                height: track.height; radius: height / 2
                                                x: parent.width * (modelData.min - dailyCard.lo) / parent.span
                                                width: Math.max(height, parent.width * (modelData.max - modelData.min) / parent.span)
                                                gradient: Gradient {
                                                    orientation: Gradient.Horizontal
                                                    GradientStop { position: 0; color: root.tempColor(modelData.min) }
                                                    GradientStop { position: 1; color: root.tempColor(modelData.max) }
                                                }
                                            }
                                            Rectangle {
                                                visible: index === 0 && !!page.current
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: units.gu(1.1); height: width; radius: width / 2
                                                color: "white"
                                                border.width: units.gu(0.25)
                                                border.color: Qt.rgba(0, 0, 0, 0.25)
                                                x: page.current
                                                   ? Math.max(0, Math.min(parent.width - width,
                                                        parent.width * (page.current.temp - dailyCard.lo) / parent.span - width / 2))
                                                   : 0
                                            }
                                        }
                                        Item { width: parent.width * 0.03; height: 1 }
                                        Text {
                                            width: parent.width * 0.11; height: parent.height
                                            verticalAlignment: Text.AlignVCenter
                                            horizontalAlignment: Text.AlignRight
                                            text: deg(modelData.max)
                                            color: "white"
                                            font.pixelSize: units.gu(2)
                                            font.weight: Font.Medium
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // --------------------------------------------- details grid
                    Grid {
                        id: detailsGrid
                        width: page.twoColumns ? page.contentWidth - lowerSection.spacing - lowerSection.dailyWidth
                                               : page.contentWidth
                        columns: 2
                        spacing: units.gu(1.2)
                        visible: !!page.current
                        readonly property real tileWidth: (width - spacing) / 2
                        readonly property var cur: page.current

                        DetailTile {
                            width: detailsGrid.tileWidth
                            label: "Feels like"
                            icon: root.uiIcon("thermometer")
                            value: detailsGrid.cur ? deg(detailsGrid.cur.feels !== null
                                                          ? detailsGrid.cur.feels : detailsGrid.cur.temp) : ""
                            note: root.feelsNote(detailsGrid.cur)
                        }
                        DetailTile {
                            width: detailsGrid.tileWidth
                            label: "Humidity"
                            icon: root.uiIcon("drop")
                            value: detailsGrid.cur ? detailsGrid.cur.humidity + "%" : ""
                            note: detailsGrid.cur && detailsGrid.cur.dew !== null
                                  ? "The dew point is " + deg(detailsGrid.cur.dew) + " right now." : ""
                        }
                        DetailTile {
                            width: detailsGrid.tileWidth
                            label: "Wind"
                            icon: root.uiIcon("wind")
                            value: detailsGrid.cur ? Math.round(detailsGrid.cur.wind) + " km/h" : ""
                            note: !detailsGrid.cur ? ""
                                  : (detailsGrid.cur.gusts !== null ? "Gusts up to " + Math.round(detailsGrid.cur.gusts) + " km/h" : "")
                                    + (detailsGrid.cur.windDir !== null ? (detailsGrid.cur.gusts !== null ? ", from the " : "From the ")
                                                                           + root.compass(detailsGrid.cur.windDir) + "." : "")
                        }
                        DetailTile {
                            width: detailsGrid.tileWidth
                            label: "Precipitation"
                            icon: root.uiIcon("umbrella")
                            value: detailsGrid.cur && detailsGrid.cur.precip !== null ? detailsGrid.cur.precip + "%" : "—"
                            note: page.daily.length && root.isSnow(page.daily[0].code)
                                  ? "Chance of snow today." : "Chance of rain today."
                        }
                        DetailTile {
                            width: detailsGrid.tileWidth
                            label: "UV index"
                            icon: root.uiIcon("alert")
                            value: detailsGrid.cur && detailsGrid.cur.uv !== null
                                   ? Math.round(detailsGrid.cur.uv) + "  " + root.uvLevel(detailsGrid.cur.uv) : "—"
                            note: detailsGrid.cur && detailsGrid.cur.uv !== null && detailsGrid.cur.uv >= 3
                                  ? "Use sun protection around midday." : "Low for the rest of the day."
                            accessory: Item {
                                width: parent.width; height: units.gu(0.6)
                                visible: !!detailsGrid.cur && detailsGrid.cur.uv !== null
                                Rectangle {
                                    anchors.fill: parent; radius: height / 2
                                    gradient: Gradient {
                                        orientation: Gradient.Horizontal
                                        GradientStop { position: 0; color: "#4cd964" }
                                        GradientStop { position: 0.3; color: "#ffd60a" }
                                        GradientStop { position: 0.6; color: "#ff9f0a" }
                                        GradientStop { position: 0.85; color: "#ff453a" }
                                        GradientStop { position: 1; color: "#bf5af2" }
                                    }
                                }
                                Rectangle {
                                    width: units.gu(1); height: width; radius: width / 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    color: "white"
                                    border.width: units.gu(0.2); border.color: Qt.rgba(0, 0, 0, 0.3)
                                    x: detailsGrid.cur && detailsGrid.cur.uv !== null
                                       ? Math.min(1, detailsGrid.cur.uv / 11) * (parent.width - width) : 0
                                }
                            }
                        }
                        DetailTile {
                            readonly property bool beforeSunset: detailsGrid.cur && detailsGrid.cur.sunset
                                ? detailsGrid.cur.time < detailsGrid.cur.sunset : true
                            width: detailsGrid.tileWidth
                            label: beforeSunset ? "Sunset" : "Sunrise"
                            icon: root.wmoIcon(0, beforeSunset)
                            value: !detailsGrid.cur ? ""
                                   : beforeSunset ? root.clockLabel(detailsGrid.cur.sunset)
                                                  : root.clockLabel(detailsGrid.cur.nextSunrise)
                            note: !detailsGrid.cur ? ""
                                  : beforeSunset ? "Sunrise was at " + root.clockLabel(detailsGrid.cur.sunrise) + "."
                                                 : "Sunset was at " + root.clockLabel(detailsGrid.cur.sunset) + "."
                        }
                    }
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        visible: !!page.current
                        text: "Weather data by Open-Meteo.com"
                        color: Qt.rgba(1, 1, 1, 0.55)
                        font.pixelSize: units.gu(1.4)
                        topPadding: units.gu(1)
                    }
                }
            }

            // Compact header that fades in once the big one scrolls away.
            Rectangle {
                width: parent.width
                height: units.gu(9.5)
                color: root.bgTop
                opacity: page.collapse
                visible: opacity > 0
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: units.gu(1.4)
                    spacing: units.gu(0.2)
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: page.cityName
                        color: "white"
                        font.pixelSize: units.gu(2.6)
                        font.weight: Font.Medium
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: page.current ? deg(page.current.temp) + "  |  " + wmoText(page.current.code) : ""
                        color: Qt.rgba(1, 1, 1, 0.8)
                        font.pixelSize: units.gu(1.8)
                    }
                }
            }
        }
    }

    // ------------------------------------------------------- bottom toolbar
    Rectangle {
        id: toolbar
        // The sidebar replaces it on wide screens.
        visible: !root.wide
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: units.gu(7)
        // Nearly opaque, tinted to the backdrop: content scrolls underneath
        // and must not show through the buttons (there is no blur here).
        color: Qt.darker(root.bgBottom, 1.18)

        Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.14) }

        IconButton {
            anchors.left: parent.left
            anchors.leftMargin: units.gu(1.2)
            anchors.verticalCenter: parent.verticalCenter
            iconSource: root.uiIcon("list")
            onClicked: root.openSearch(false)
        }

        // page dots
        PageIndicator {
            id: dots
            anchors.centerIn: parent
            count: root.cities.length
            visible: count > 1
            currentIndex: swipe.currentIndex
            interactive: true
            spacing: units.gu(0.9)
            onCurrentIndexChanged: if (swipe.currentIndex !== currentIndex) swipe.currentIndex = currentIndex
            delegate: Rectangle {
                width: units.gu(0.9); height: units.gu(0.9)
                radius: height / 2
                color: index === dots.currentIndex ? "white" : Qt.rgba(1, 1, 1, 0.38)
            }
        }

        // "add city"
        IconButton {
            anchors.right: parent.right
            anchors.rightMargin: units.gu(1.2)
            anchors.verticalCenter: parent.verticalCenter
            iconSource: root.uiIcon("plus")
            onClicked: root.openSearch()
        }
    }

    // ------------------------------------------------- city list and search
    Rectangle {
        id: searchPage
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.wide ? units.gu(40) : parent.width
        z: 20
        // Hide the overlay immediately when a result is selected.
        // Keeping it visible during the slide-out animation left it covering
        // the weather page on some Ubuntu Touch Qt/Lomiri combinations.
        visible: root.showSearch || root.wide
        x: 0
        gradient: Gradient {
            GradientStop { position: 0; color: "#0d1422" }
            GradientStop { position: 1; color: "#1b2638" }
        }
        // Block taps from reaching the weather page underneath.
        MouseArea { anchors.fill: parent }

        // Edge between sidebar and forecast.
        Rectangle {
            visible: root.wide
            anchors.right: parent.right
            width: 1; height: parent.height
            color: Qt.rgba(1, 1, 1, 0.1)
        }

        readonly property bool typing: searchField.text.trim().length >= 2

        Item {
            id: searchHeader
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: units.gu(3)
            anchors.leftMargin: units.gu(2)
            anchors.rightMargin: units.gu(1)
            height: units.gu(6)

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Skies"
                color: "white"
                font.pixelSize: units.gu(3.8)
                font.weight: Font.Bold
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: units.gu(0.5)

                AbstractButton {
                    id: editButton
                    visible: root.cities.length > 1 && !searchPage.typing
                    width: editLabel.implicitWidth + units.gu(3)
                    height: units.gu(5)
                    onClicked: root.editingCities = !root.editingCities
                    Text {
                        id: editLabel
                        anchors.centerIn: parent
                        text: root.editingCities ? "Done" : "Edit"
                        color: editButton.pressed ? Qt.rgba(1, 1, 1, 0.6) : "white"
                        font.pixelSize: units.gu(2)
                        font.weight: Font.Medium
                    }
                }
                IconButton {
                    width: units.gu(5); height: units.gu(5)
                    iconSize: units.gu(2.2)
                    iconSource: root.uiIcon("close")
                    tint: Qt.rgba(1, 1, 1, 0.12)
                    visible: !root.wide
                    onClicked: root.closeSearch()
                }
            }
        }

        Rectangle {
            id: searchBox
            anchors.top: searchHeader.bottom
            anchors.topMargin: units.gu(1)
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: units.gu(2)
            anchors.rightMargin: units.gu(2)
            height: units.gu(5)
            radius: units.gu(1.3)
            color: Qt.rgba(1, 1, 1, searchField.activeFocus ? 0.16 : 0.11)

            Image {
                id: searchIcon
                anchors.left: parent.left
                anchors.leftMargin: units.gu(1.3)
                anchors.verticalCenter: parent.verticalCenter
                source: root.uiIcon("search")
                width: units.gu(2.2); height: width
                sourceSize.width: width * 2; sourceSize.height: height * 2
                opacity: 0.6
            }
            // Tapping anywhere on the box starts typing.
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    root.searchKeyboard = true
                    searchField.forceActiveFocus()
                    Qt.inputMethod.show()
                }
            }
            TextInput {
                id: searchField
                property string placeholderText: "Search for a city"
                anchors.left: searchIcon.right
                anchors.leftMargin: units.gu(1)
                anchors.right: clearButton.left
                anchors.verticalCenter: parent.verticalCenter
                color: "white"
                selectionColor: "#3b82f6"
                selectedTextColor: "white"
                font.pixelSize: units.gu(2)
                clip: true
                // No predictive text: with it the on-screen keyboard keeps
                // words in pre-edit and the search would only run after a space.
                inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhNoPredictiveText
                // Focus is acquired only when the user explicitly opens search.
                focus: (root.showSearch || root.wide) && root.searchKeyboard
                onTextChanged: {
                    if (root.showSearch || root.wide) searchTimer.restart()
                }
                onAccepted: searchCities(text)

                Text {
                    anchors.fill: parent
                    verticalAlignment: Text.AlignVCenter
                    text: searchField.placeholderText
                    color: Qt.rgba(1, 1, 1, 0.45)
                    font: searchField.font
                    visible: !searchField.text.length && !searchField.inputMethodComposing
                }
            }
            IconButton {
                id: clearButton
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: units.gu(4.5); height: units.gu(4.5)
                iconSize: units.gu(1.6)
                iconSource: root.uiIcon("close")
                visible: searchField.text.length > 0
                onClicked: searchField.text = ""
            }
            Timer {
                id: searchTimer
                interval: 350; repeat: false
                onTriggered: searchCities(searchField.text)
            }
        }

        // Status line: only when it says something about the results.
        Text {
            id: searchStatus
            anchors.top: searchBox.bottom
            anchors.topMargin: units.gu(2)
            anchors.left: searchBox.left
            text: searching ? "Searching…" : "No cities found"
            color: Qt.rgba(1, 1, 1, 0.6)
            font.pixelSize: units.gu(1.9)
            visible: searchPage.typing && (searching || searchResults.length === 0)
        }

        // Saved cities (when not searching)
        ListView {
            id: savedList
            anchors.top: searchBox.bottom
            anchors.topMargin: units.gu(2)
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: units.gu(2)
            anchors.rightMargin: units.gu(2)
            clip: true
            spacing: units.gu(1.2)
            visible: !searchPage.typing
            model: root.cities
            delegate: Item {
                id: savedRow
                width: savedList.width
                height: units.gu(11)
                readonly property var info: root.cityData[index] ? root.cityData[index].current : null
                readonly property var stops: info ? root.bgStops(info.code, info.isDay) : ["#2f7bd0", "#79b3ea"]
                readonly property bool canRemove: root.editingCities && root.cities.length > 1

                AbstractButton {
                    id: removeDot
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: savedRow.canRemove ? units.gu(5) : 0
                    height: units.gu(5)
                    visible: savedRow.canRemove
                    clip: true
                    onClicked: removeConfirm.openFor(index)
                    Rectangle {
                        anchors.centerIn: parent
                        width: units.gu(2.8); height: width; radius: width / 2
                        color: "#e5484d"
                        Rectangle { anchors.centerIn: parent; width: parent.width * 0.5; height: units.gu(0.35); color: "white"; radius: height / 2 }
                    }
                }

                AbstractButton {
                    id: savedCard
                    anchors.left: removeDot.right
                    anchors.leftMargin: savedRow.canRemove ? units.gu(0.6) : 0
                    anchors.right: parent.right
                    height: parent.height
                    onClicked: root.editingCities ? removeConfirm.openFor(index) : root.showCity(index)
                    onPressAndHold: removeConfirm.openFor(index)

                    Rectangle {
                        anchors.fill: parent
                        radius: units.gu(2)
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0; color: savedRow.stops[0] }
                            GradientStop { position: 1; color: savedRow.stops[1] }
                        }
                        border.width: index === root.activeIndex ? units.gu(0.25) : 0
                        border.color: Qt.rgba(1, 1, 1, 0.75)
                        opacity: savedCard.pressed ? 0.85 : 1
                    }
                    Column {
                        anchors.left: parent.left
                        anchors.leftMargin: units.gu(2)
                        anchors.right: savedTemp.left
                        anchors.rightMargin: units.gu(1)
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: units.gu(0.4)
                        Row {
                            spacing: units.gu(0.6)
                            width: parent.width
                            Image {
                                visible: index === root.activeIndex
                                anchors.verticalCenter: parent.verticalCenter
                                source: root.uiIcon("pin")
                                width: units.gu(1.8); height: width
                                sourceSize.width: width * 2; sourceSize.height: height * 2
                            }
                            Text {
                                width: parent.width - (index === root.activeIndex ? units.gu(2.4) : 0)
                                text: modelData.name
                                color: "white"
                                font.pixelSize: units.gu(2.4)
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }
                        }
                        Text {
                            width: parent.width
                            text: savedRow.info ? wmoText(savedRow.info.code)
                                  : (root.cityData[index] && root.cityData[index].hasError ? "Unavailable" : "Loading…")
                            color: Qt.rgba(1, 1, 1, 0.85)
                            font.pixelSize: units.gu(1.7)
                            elide: Text.ElideRight
                        }
                    }
                    Column {
                        id: savedTemp
                        anchors.right: parent.right
                        anchors.rightMargin: units.gu(2)
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            anchors.right: parent.right
                            text: savedRow.info ? deg(savedRow.info.temp) : ""
                            color: "white"
                            font.pixelSize: units.gu(4.4)
                            font.weight: Font.Light
                        }
                        Text {
                            anchors.right: parent.right
                            text: savedRow.info ? "H:" + deg(savedRow.info.max) + "  L:" + deg(savedRow.info.min) : ""
                            color: Qt.rgba(1, 1, 1, 0.85)
                            font.pixelSize: units.gu(1.6)
                        }
                    }
                }
            }
            footer: Text {
                width: savedList.width
                horizontalAlignment: Text.AlignHCenter
                topPadding: units.gu(2)
                text: root.cities.length > 1
                      ? "Tap a city to show it. Hold or use Edit to remove one."
                      : "Search above to add more cities."
                color: Qt.rgba(1, 1, 1, 0.45)
                font.pixelSize: units.gu(1.5)
                wrapMode: Text.Wrap
            }
        }

        // Search results
        ListView {
            id: citySearchList
            anchors.top: searchBox.bottom
            anchors.topMargin: units.gu(1.5)
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: units.gu(2)
            anchors.rightMargin: units.gu(2)
            clip: true
            visible: searchPage.typing
            model: root.searchResults
            delegate: MouseArea {
                id: cityResultTap
                width: citySearchList.width
                height: units.gu(7.5)
                enabled: modelData !== undefined && modelData !== null
                hoverEnabled: false
                onClicked: {
                    var selected = root.searchResults[index]
                    if (!selected) {
                        console.log("City result tap: no result at index", index)
                        return
                    }
                    root.openCity(selected)
                }

                Rectangle {
                    anchors.fill: parent
                    radius: units.gu(1.2)
                    color: cityResultTap.pressed ? Qt.rgba(1, 1, 1, 0.1) : "transparent"
                }
                Rectangle {
                    visible: index > 0
                    x: units.gu(5.5)
                    width: parent.width - x
                    height: 1
                    color: Qt.rgba(1, 1, 1, 0.1)
                }
                Image {
                    id: pinIcon
                    x: units.gu(1.2)
                    anchors.verticalCenter: parent.verticalCenter
                    source: root.uiIcon("pin")
                    width: units.gu(2.4); height: width
                    sourceSize.width: width * 2; sourceSize.height: height * 2
                    opacity: 0.7
                }
                Column {
                    anchors.left: pinIcon.right
                    anchors.leftMargin: units.gu(1.9)
                    anchors.right: chevron.left
                    anchors.rightMargin: units.gu(1)
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: units.gu(0.3)
                    Text {
                        width: parent.width
                        text: modelData.name
                        color: "white"
                        font.pixelSize: units.gu(2.2)
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                    }
                    Text {
                        width: parent.width
                        text: [modelData.admin, modelData.country].filter(Boolean).join(", ")
                        color: Qt.rgba(1, 1, 1, 0.6)
                        font.pixelSize: units.gu(1.7)
                        visible: text.length > 0
                        elide: Text.ElideRight
                    }
                }
                Image {
                    id: chevron
                    anchors.right: parent.right
                    anchors.rightMargin: units.gu(0.6)
                    anchors.verticalCenter: parent.verticalCenter
                    source: root.uiIcon("chevron-right")
                    width: units.gu(2); height: width
                    sourceSize.width: width * 2; sourceSize.height: height * 2
                    opacity: 0.4
                }
            }
        }

        ActivityIndicator {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: searchStatus.bottom
            anchors.topMargin: units.gu(3)
            running: searching
            visible: searching
        }
    }

    // remove-city confirmation
    ConfirmSheet {
        id: removeConfirm
        z: 30
        property int targetIdx: -1
        readonly property string targetName: root.cities[targetIdx] ? root.cities[targetIdx].name : ""

        title: root.cities.length > 1 ? "Remove " + targetName + "?" : "Can’t remove " + targetName
        message: root.cities.length > 1
                 ? targetName + " will no longer appear in your cities."
                 : "It’s your only city. Add another city first."
        confirmText: root.cities.length > 1 ? "Remove" : "OK"
        destructive: root.cities.length > 1

        onConfirmed: {
            root.removeCity(removeConfirm.targetIdx)
            removeConfirm.close()
        }

        function openFor(i) {
            targetIdx = i
            open()
        }
    }
}
