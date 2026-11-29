#!/usr/bin/env python3
"""Preview harness for Skies.

Loads qml/Main.qml in a real Qt Quick engine, with Lomiri stand-ins and a local
fake Open-Meteo server, so the app's own fetch / parse / layout code runs.
Writes one PNG per scenario and fails if QML reports any warning or error.

usage: render.py APP_DIR OUT_DIR [scenario ...]
"""
import json, os, sys, threading, tempfile, math, datetime
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlparse, parse_qs

os.environ.setdefault("QT_QPA_PLATFORM", "offscreen")
os.environ.setdefault("QT_QUICK_BACKEND", "software")
os.environ.setdefault("QT_SCALE_FACTOR", "2")

from PyQt5.QtCore import (QObject, pyqtSlot, QUrl, QTimer, QEventLoop, QMetaObject,
                          Q_ARG, Q_RETURN_ARG, QVariant, qInstallMessageHandler, QtMsgType)
from PyQt5.QtGui import QGuiApplication
from PyQt5.QtNetwork import QNetworkAccessManager, QNetworkRequest
from PyQt5.QtQml import QQmlNetworkAccessManagerFactory
from PyQt5.QtQuick import QQuickView

HERE = os.path.dirname(os.path.abspath(__file__))
GU = 8  # px per grid unit, logical (×2 scale factor in the PNG)
NOW = "2026-11-28T14:00"

# ------------------------------------------------------------ fake API
PROFILES = {
    # lat-key: (current code, is_day, temp, hum, wind, daily codes, base max)
    "52.37": (3, 1, 8.4, 81, 19.0, [3, 61, 63, 2, 3, 80, 2, 1, 3, 61], 9),
    "38.72": (0, 1, 18.6, 58, 11.0, [0, 1, 2, 0, 0, 1, 3, 61, 1, 0], 19),
    "35.68": (0, 0, 6.2, 47, 7.0, [1, 0, 2, 3, 61, 63, 2, 1, 0, 0], 12),
    "64.15": (73, 1, -2.4, 88, 31.0, [73, 71, 3, 75, 3, 2, 71, 73, 3, 2], -1),
    "40.71": (95, 1, 21.0, 90, 28.0, [95, 80, 3, 2, 1, 0, 95, 81, 3, 2], 23),
}
DELAY = {"0.00"}      # lat keys whose request never completes (loading state)
FAIL = {"1.00"}       # lat keys that get HTTP 500 (error state)

GEO = {"results": [
    {"name": "Lisbon", "country": "Portugal", "admin1": "Lisbon", "latitude": 38.7167, "longitude": -9.1333},
    {"name": "Lisboa", "country": "Brazil", "admin1": "Paraná", "latitude": -23.6, "longitude": -51.2},
    {"name": "Lisbon", "country": "United States", "admin1": "Ohio", "latitude": 40.772, "longitude": -80.768},
    {"name": "Lisbon Falls", "country": "United States", "admin1": "Maine", "latitude": 44.006, "longitude": -70.06},
]}


def forecast(lat):
    key = "%.2f" % lat
    code, day, temp, hum, wind, dcodes, base = PROFILES.get(key, PROFILES["52.37"])
    t0 = datetime.datetime(2026, 11, 28)
    htime, htemp, hcode, hday = [], [], [], []
    for h in range(72):
        t = t0 + datetime.timedelta(hours=h)
        htime.append(t.strftime("%Y-%m-%dT%H:%M"))
        htemp.append(round(temp - 4 + 5 * math.sin((h % 24 - 8) / 24 * 2 * math.pi), 1))
        isday = 1 if 8 <= h % 24 < 17 else 0
        if key == "35.68":
            isday = 1 if 7 <= (h + 9) % 24 < 17 else 0
        hday.append(isday)
        hcode.append(dcodes[h // 24] if h % 5 else code)
    days = [(t0 + datetime.timedelta(days=d)).strftime("%Y-%m-%d") for d in range(10)]
    mx = [base + (d * 7 % 5) - 2 for d in range(10)]
    mn = [m - 5 - (d % 3) for d, m in enumerate(mx)]
    return {
        "current": {"time": NOW, "temperature_2m": temp, "relative_humidity_2m": hum,
                    "weather_code": code, "wind_speed_10m": wind, "is_day": day,
                    "apparent_temperature": round(temp - wind / 6, 1), "wind_direction_10m": 250,
                    "wind_gusts_10m": round(wind * 1.7, 1), "dew_point_2m": round(temp - (100 - hum) / 5, 1)},
        "hourly": {"time": htime, "temperature_2m": htemp, "weather_code": hcode, "is_day": hday,
                   "precipitation_probability": [70 if (c >= 51 and c not in (71, 73, 75, 77, 85, 86)) else (60 if c >= 71 else 5) for c in hcode]},
        "daily": {"time": days, "weather_code": dcodes, "temperature_2m_max": mx,
                  "temperature_2m_min": mn,
                  "uv_index_max": [2.4 if key in ("52.37", "64.15") else 4.6 for _ in days],
                  "sunrise": [d + "T08:21" for d in days], "sunset": [d + "T16:34" for d in days],
                  "precipitation_probability_max": [80 if c >= 51 else (10 if c >= 2 else 0) for c in dcodes]},
    }


class Api(BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_GET(self):
        u = urlparse(self.path)
        q = parse_qs(u.query)
        if u.path.endswith("/search"):
            body = GEO if q.get("name", [""])[0].lower().startswith("lis") else {"generationtime_ms": 0.1}
        else:
            lat = float(q["latitude"][0])
            key = "%.2f" % lat
            if key in DELAY:
                threading.Event().wait(30)
                return
            if key in FAIL:
                self.send_response(500); self.end_headers(); return
            body = forecast(lat)
        data = json.dumps(body).encode()
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)


server = ThreadingHTTPServer(("127.0.0.1", 0), Api)
server.daemon_threads = True
threading.Thread(target=server.serve_forever, daemon=True).start()
PORT = server.server_address[1]


class RewritingNam(QNetworkAccessManager):
    def createRequest(self, op, req, data=None):
        url = req.url()
        if url.host().endswith("open-meteo.com"):
            url.setScheme("http"); url.setHost("127.0.0.1"); url.setPort(PORT)
            req = QNetworkRequest(req)
            req.setUrl(url)
        return super().createRequest(op, req, data)


class NamFactory(QQmlNetworkAccessManagerFactory):
    def create(self, parent):
        return RewritingNam(parent)


class Units(QObject):
    @pyqtSlot(float, result=float)
    def gu(self, n):
        return n * GU

    @pyqtSlot(float, result=float)
    def dp(self, n):
        return n * GU / 8


# ------------------------------------------------------------ driver
problems = []


def on_message(kind, ctx, msg):
    if kind in (QtMsgType.QtWarningMsg, QtMsgType.QtCriticalMsg, QtMsgType.QtFatalMsg):
        if "file://" in msg or "qml" in msg.lower() or "ReferenceError" in msg or "TypeError" in msg:
            problems.append(msg)
    if os.environ.get("HARNESS_VERBOSE"):
        sys.stderr.write("[qt] %s\n" % msg)


def wait(ms):
    loop = QEventLoop()
    QTimer.singleShot(ms, loop.quit)
    loop.exec_()


def call(obj, name, *args):
    ret = QMetaObject.invokeMethod(obj, name, Q_RETURN_ARG(QVariant),
                                   *[Q_ARG(QVariant, a) for a in args])
    return plain(ret)


def plain(v):
    """QJSValue / QVariant -> Python value."""
    if hasattr(v, "toVariant"):
        v = v.toVariant()
    return v


def visual_items(item):
    """All items in the visual tree (Repeater delegates have no QObject parent)."""
    out = [item]
    for c in item.childItems():
        out.extend(visual_items(c))
    return out


def flicks(view):
    named = [i for i in visual_items(view.contentItem()) if i.objectName() == "cityFlick"]
    if named:
        return named
    # Older versions: any vertical Flickable taller than the screen.
    return [i for i in visual_items(view.contentItem())
            if i.metaObject().indexOfProperty("contentY") >= 0 and i.property("visible")
            and i.property("contentHeight") > view.height() + 10]


def objects_with(root, prop):
    out = []
    for o in root.findChildren(QObject):
        if o.metaObject().indexOfProperty(prop) >= 0:
            out.append(o)
    return out


def text_items(view):
    return [i for i in visual_items(view.contentItem()) if i.metaObject().indexOfProperty("text") >= 0
            and i.metaObject().className().startswith("QQuickText")]


def shown(item):
    while item is not None:
        if not item.property("visible") or item.property("opacity") == 0:
            return False
        item = item.parentItem()
    return True


def luminance(c):
    def ch(v):
        v = v / 255.0
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    return 0.2126 * ch(c.red()) + 0.7152 * ch(c.green()) + 0.0722 * ch(c.blue())


def contrast(a, b):
    la, lb = sorted((luminance(a), luminance(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def check(cond, what):
    if not cond:
        problems.append("CHECK FAILED: " + what)
    else:
        print("ok   " + what)


def check_pages(view, root):
    """After a restart with saved cities, every page sits in its own place."""
    from PyQt5.QtCore import QPointF
    names = [c["name"] for c in plain(root.property("cities"))]
    xs = {}
    pager = None
    for it in visual_items(view.contentItem()):
        if it.metaObject().className().startswith("QQuickText") and it.property("text") in names \
                and it.property("font").pixelSize() >= 3 * GU:   # the big page titles only
            xs.setdefault(it.property("text"), []).append(round(it.mapToScene(QPointF(0, 0)).x()
                                                                + (pager_offset(it))))
    check(len(names) == 3, "three saved cities were restored")
    starts = sorted(v[0] // int(50 * GU) for v in xs.values())
    check(starts == list(range(len(names))), "each city's page has its own place (pages %s)" % starts)
    root.setProperty("activeIndex", 2)
    wait(700)
    title_x = [x for x in xs.get(names[2], [0])]
    visible = [it for it in visual_items(view.contentItem())
               if it.metaObject().className().startswith("QQuickText") and it.property("text") == names[2]
               and it.property("font").pixelSize() >= 3 * GU
               and 0 <= it.mapToScene(QPointF(0, 0)).x() < view.width()]
    check(len(visible) == 1, "choosing the third city scrolls its page into view")
    root.setProperty("activeIndex", 0)
    wait(500)


def pager_offset(item):
    """Add back the pager's scroll so positions are in page coordinates."""
    q = item
    while q is not None:
        if q.objectName() == "pager" or q.metaObject().className().startswith(("QQuickListView", "QQuickSwipeView")) \
                and q.property("orientation") == 1:
            return q.property("contentX") or 0
        q = q.parentItem()
    return 0


def run_wide_checks(view, root):
    """Convergence: monitor-sized window with a keyboard (needs HARNESS_SIZE)."""
    from PyQt5.QtTest import QTest
    from PyQt5.QtCore import Qt as K
    check(bool(root.property("wide")), "a %dx%d window uses the wide layout" % (view.width(), view.height()))
    side = [i for i in visual_items(view.contentItem()) if i.metaObject().indexOfProperty("typing") >= 0][0]
    pager = [i for i in visual_items(view.contentItem()) if i.metaObject().className().startswith("QQuickListView")
             and i.property("orientation") == 1 and i.property("model") is not None
             and i.width() > view.width() / 2][0]
    check(side.isVisible() and side.width() < view.width() / 3, "the city list is a sidebar")
    check(abs(pager.x() - side.width()) < 1, "the forecast sits to the right of the sidebar")
    cards = [i for i in visual_items(view.contentItem()) if i.metaObject().indexOfProperty("headerHeight") >= 0
             and i.isVisible() and i.width() > 0]
    widest = max(c.width() for c in cards)
    check(widest <= 130 * GU + 1, "cards keep a readable width (widest %.0f px)" % widest)
    tool = [i for i in visual_items(view.contentItem()) if i.metaObject().indexOfProperty("color") >= 0
            and abs(i.height() - 7 * GU) < 1 and abs(i.width() - view.width()) < 1]
    check(all(not t.isVisible() for t in tool), "the phone toolbar is hidden")

    for name, lat, lon in (("Lisbon", 38.7167, -9.1333), ("Tokyo", 35.6762, 139.6503)):
        call(root, "openCity", {"name": name, "lat": lat, "lon": lon}); wait(400)
    root.setProperty("activeIndex", 0); wait(400)
    view.requestActivate(); wait(300)
    field = [i for i in visual_items(view.contentItem()) if i.metaObject().indexOfProperty("placeholderText") >= 0][0]

    QTest.keyClick(view, K.Key_Right); wait(400)
    check(root.property("activeIndex") == 1, "Right arrow shows the next city")
    QTest.keyClick(view, K.Key_Left); wait(400)
    check(root.property("activeIndex") == 0, "Left arrow shows the previous city")
    serial = root.property("weatherRequestSerial")
    QTest.keyClick(view, K.Key_F5); wait(200)
    check(root.property("weatherRequestSerial") == serial + 1, "F5 refreshes the shown city")
    QTest.keyClick(view, K.Key_F, K.ControlModifier); wait(200)
    check(bool(field.property("activeFocus")), "Ctrl+F puts the cursor in the search field")
    for ch in "Lis":   # keyClicks only takes widgets; type into the window key by key
        QTest.keyClick(view, ch)
    wait(900)
    typed = field.property("text")
    check(typed.lower() == "lis" and len(plain(root.property("searchResults"))) > 0,
          "typing searches from the sidebar (typed %r)" % typed)
    QTest.keyClick(view, K.Key_Right); wait(200)
    check(root.property("activeIndex") == 0, "arrow keys stay in the field while typing")
    QTest.keyClick(view, K.Key_Escape); wait(200)
    check(field.property("text") == "", "Escape clears the search")
    QTest.keyClick(view, K.Key_Escape); wait(200)
    check(not field.property("activeFocus"), "a second Escape leaves the field")
    sheet = objects_with(root, "targetIdx")[0]
    QTest.keyClick(view, K.Key_Delete); wait(300)
    check(bool(sheet.property("shown")), "Delete asks to remove the shown city")
    QTest.keyClick(view, K.Key_Escape); wait(300)
    check(not sheet.property("shown") and len(plain(root.property("cities"))) == 3, "Escape cancels it")
    root.setProperty("activeIndex", 2); wait(400)
    QTest.keyClick(view, K.Key_Delete); wait(300)
    QTest.keyClick(view, K.Key_Return); wait(400)
    names = [c["name"] for c in plain(root.property("cities"))]
    check(names == ["Amsterdam", "Lisbon"], "Enter confirms the removal")


def run_checks(view, root):
    from PyQt5.QtGui import QColor
    # 1. Snow, rain, fog and storm each get their own backdrop.
    seen = {}
    for code in (63, 73, 45, 95, 3, 0):
        seen[code] = tuple(call(root, "bgStops", code, True))
    check(seen[73] != seen[63], "snow has its own backdrop, not rain's")
    check(len(set(seen.values())) == len(seen), "each condition family has a distinct backdrop")

    # 2. Every WMO code maps to an icon file that exists.
    missing = []
    for code in (0, 1, 2, 3, 45, 48, 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 71, 73, 75, 77,
                 80, 81, 82, 85, 86, 95, 96, 99):
        for day in (True, False):
            url = call(root, "wmoIcon", code, day)
            path = (url if isinstance(url, QUrl) else QUrl(str(url))).toLocalFile()
            if not os.path.isfile(path):
                missing.append("%s/%s -> %s" % (code, day, path))
    check(not missing, "every weather code has an icon file " + ("" if not missing else str(missing[:3])))

    # 3. The remove confirmation is centred and its message is readable.
    call(root, "openCity", {"name": "Lisbon", "lat": 38.7167, "lon": -9.1333})
    wait(600)
    sheet = objects_with(root, "targetIdx")[0]
    QMetaObject.invokeMethod(sheet, "openFor", Q_ARG(QVariant, 1))
    wait(400)
    msgs = [t for t in text_items(view) if "no longer appear" in (t.property("text") or "") and shown(t)]
    check(len(msgs) == 1, "the remove confirmation shows its message")
    if msgs:
        t = msgs[0]
        panel = t.parentItem().parentItem()
        bg = QColor(panel.property("color")); fg = QColor(t.property("color"))
        a = fg.alphaF()  # blend the text's transparency over the panel
        fg = QColor(int(fg.red() * a + bg.red() * (1 - a)), int(fg.green() * a + bg.green() * (1 - a)),
                    int(fg.blue() * a + bg.blue() * (1 - a)))
        check(contrast(fg, bg) >= 4.5, "the message has readable contrast (%.1f:1)" % contrast(fg, bg))
        from PyQt5.QtCore import QPointF
        c = panel.mapToScene(QPointF(panel.width() / 2, panel.height() / 2))
        w, h = view.width(), view.height()
        check(abs(c.x() - w / 2) < 2 and abs(c.y() - h / 2) < 2, "the confirmation is centred on screen")
    QMetaObject.invokeMethod(sheet, "close")
    wait(300)

    # 4. The city list opens without the keyboard; + opens with it.
    call(root, "openSearch", False)
    wait(200)
    field = [i for i in visual_items(view.contentItem()) if i.metaObject().indexOfProperty("placeholderText") >= 0][0]
    # "focus" is what the app controls; activeFocus also needs a focused window.
    check(not field.property("focus"), "the city list opens without focusing the search field")
    call(root, "closeSearch")
    call(root, "openSearch", True)
    wait(200)
    check(bool(field.property("focus")), "the + button focuses the search field")

    # 5. With results on screen, no hint or status text sits over them.
    field.setProperty("text", "Lis")
    wait(1000)
    status = [t for t in text_items(view) if shown(t) and t.property("text") in
              ("Searching…", "No cities found", "Start typing to find your city")]
    check(len(plain(root.property("searchResults"))) > 0, "the search returned results")
    check(not status, "no status text is shown over the results")
    field.setProperty("text", "zzzz")
    wait(1000)
    status = [t for t in text_items(view) if shown(t) and t.property("text") == "No cities found"]
    check(len(status) == 1, "'No cities found' is shown when nothing matches")
    call(root, "closeSearch")

    # 6. Removing a city from the list works and keeps the active city.
    before = [c["name"] for c in plain(root.property("cities"))]
    call(root, "removeCity", 0)
    wait(300)
    after = plain(root.property("cities"))
    check([c["name"] for c in after] == before[1:], "removing the first city leaves the others in order")
    check(root.property("activeIndex") == 0 and after[0]["name"] == "Lisbon", "the shown city stays selected")


def main():
    app_dir, out_dir = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
    scenarios = sys.argv[3:] or ["main", "scrolled", "sunny", "night", "snow", "storm", "cities", "restart-saved",
                                 "search-empty", "search", "remove", "error", "loading"]
    os.makedirs(out_dir, exist_ok=True)
    if len(scenarios) > 1:
        # One process per scenario: Qt shares a LocalStorage connection per
        # database name across engines, so saved cities would leak between them.
        import subprocess
        failed = False
        for sc in scenarios:
            r = subprocess.run([sys.executable, os.path.abspath(__file__), app_dir, out_dir, sc],
                               capture_output=True, text=True)
            sys.stdout.write("".join(l + "\n" for l in r.stdout.splitlines()
                                     if not l.strip() in ("{", "}") and not l.startswith(' "')))
            sys.stderr.write(r.stderr)
            failed = failed or r.returncode != 0
        server.shutdown()
        sys.exit(1 if failed else 0)
    qInstallMessageHandler(on_message)
    app = QGuiApplication(sys.argv)
    app.setApplicationName("delsol-weather-preview")
    from PyQt5.QtGui import QFont
    app.setFont(QFont("Ubuntu"))  # the device's UI font
    results = {}

    store = tempfile.mkdtemp(prefix="dw-store-")
    for sc in scenarios:
        if sc == "restart-saved":
            # Save three cities in one run, then start again from that storage,
            # as when the app is reopened on the phone.
            v0 = QQuickView(); e0 = v0.engine()
            e0.setNetworkAccessManagerFactory(NamFactory()); e0.addImportPath(os.path.join(HERE, "stubs"))
            e0.setOfflineStoragePath(store); u0 = Units(); e0.rootContext().setContextProperty("units", u0)
            v0.resize(int(50 * GU), int(95 * GU))
            v0.setSource(QUrl.fromLocalFile(os.path.join(app_dir, "qml", "Main.qml"))); v0.show(); wait(500)
            for name, lat, lon in (("Düsseldorf", 51.2277, 6.7735), ("Delft", 52.0116, 4.3571)):
                call(v0.rootObject(), "openCity", {"name": name, "lat": lat, "lon": lon}); wait(300)
            v0.close(); v0.deleteLater(); wait(100)
        view = QQuickView()
        eng = view.engine()
        eng.setNetworkAccessManagerFactory(NamFactory())
        eng.addImportPath(os.path.join(HERE, "stubs"))
        eng.setOfflineStoragePath(store if sc == "restart-saved" else tempfile.mkdtemp(prefix="dw-store-"))
        units = Units()
        eng.rootContext().setContextProperty("units", units)
        view.setResizeMode(QQuickView.SizeRootObjectToView)
        size = os.environ.get("HARNESS_SIZE")  # e.g. 1920x1050 (logical px) for a monitor
        if size:
            w, h = (int(v) for v in size.split("x"))
            view.resize(w, h)
        else:
            view.resize(int(50 * GU), int(95 * GU))
        view.setSource(QUrl.fromLocalFile(os.path.join(app_dir, "qml", "Main.qml")))
        if view.status() != QQuickView.Ready:
            for e in view.errors():
                problems.append(e.toString())
            break
        view.show()
        root = view.rootObject()
        wait(600)

        extra = {"snow": (64.1466, -21.9426, "Reykjavík"), "storm": (40.7128, -74.006, "New York"),
                 "sunny": (38.7167, -9.1333, "Lisbon"), "night": (35.6762, 139.6503, "Tokyo"),
                 "error": (1.0, 1.0, "Nowhere"), "loading": (0.0, 0.0, "Null Island")}
        if sc in extra:
            lat, lon, name = extra[sc]
            call(root, "openCity", {"name": name, "lat": lat, "lon": lon})
            wait(900)
        if sc == "scrolled-mid":
            fl = [f for f in flicks(view)]
            if not fl:
                problems.append("scrolled-mid: no cityFlick found")
            for f in fl:
                f.setProperty("contentY", 520)
            wait(300)
        if sc == "scrolled":
            for f in flicks(view):
                if f.property("contentHeight") > f.property("height") + 10 and f.property("visible"):
                    f.setProperty("contentY", f.property("contentHeight") - f.property("height"))
            wait(300)
        if sc == "cities":
            for name, lat, lon in (("Lisbon", 38.7167, -9.1333), ("Tokyo", 35.6762, 139.6503),
                                   ("New York", 40.7128, -74.006)):
                call(root, "openCity", {"name": name, "lat": lat, "lon": lon})
                wait(500)
            call(root, "openSearch", False)
            wait(900)
        if sc in ("search", "search-empty"):
            call(root, "openSearch", True)
            if sc == "search":
                for f in objects_with(root, "placeholderText"):
                    f.setProperty("text", "Lis")
                wait(900)
            wait(300)
        if sc == "remove":
            call(root, "openCity", {"name": "Lisbon", "lat": 38.7167, "lon": -9.1333})
            wait(700)
            dialogs = [o for o in objects_with(root, "targetIdx")]
            if dialogs:
                QMetaObject.invokeMethod(dialogs[0], "openFor", Q_ARG(QVariant, 1))
            wait(600)

        if sc == "restart-saved":
            check_pages(view, root)
        if sc == "wide-checks":
            run_wide_checks(view, root)
            view.close(); view.deleteLater(); wait(50)
            continue
        if sc == "checks":
            run_checks(view, root)
            view.close(); view.deleteLater(); wait(50)
            continue
        img = view.grabWindow()
        path = os.path.join(out_dir, sc + ".png")
        if img.isNull() or not img.save(path):
            problems.append("could not capture %s (null=%s)" % (sc, img.isNull()))
        results[sc] = path
        view.close()
        view.deleteLater()
        wait(50)

    for p in problems:
        print("QML PROBLEM:", p)
    print(json.dumps(results, indent=1))
    server.shutdown()
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()
