#!/usr/bin/env python3
"""logo_preview.py SCREENSHOT OUT_PREFIX logo1.svg logo2.svg ...
Big previews in the launcher's rounded shape, plus each logo placed over the
Skies tile in the user's own launcher screenshot."""
import os, sys
os.environ["QT_QPA_PLATFORM"] = "offscreen"
from PyQt5.QtGui import QImage, QPainter, QGuiApplication, QColor, QPainterPath, QFont
from PyQt5.QtSvg import QSvgRenderer
from PyQt5.QtCore import QRectF, Qt, QRect
app = QGuiApplication(sys.argv)
shot, prefix, logos = sys.argv[1], sys.argv[2], sys.argv[3:]

def draw(p, svg, rect):
    path = QPainterPath(); path.addRoundedRect(rect, rect.width() * 0.2, rect.width() * 0.2)
    p.save(); p.setClipPath(path); QSvgRenderer(svg).render(p, rect); p.restore()

# 1. big sheet, three sizes each (launcher, dock, small)
S = 300; pad = 40
img = QImage(len(logos) * (S + pad) + pad, S + 2 * pad + 120, QImage.Format_RGB32)
img.fill(QColor("#2a0f1d"))
p = QPainter(img); p.setRenderHint(QPainter.Antialiasing); p.setRenderHint(QPainter.SmoothPixmapTransform)
for i, l in enumerate(logos):
    x = pad + i * (S + pad)
    draw(p, l, QRectF(x, pad, S, S))
    draw(p, l, QRectF(x, pad + S + 20, 96, 96))
    draw(p, l, QRectF(x + 116, pad + S + 44, 48, 48))
    p.setPen(QColor("#ffffff")); p.setFont(QFont("Ubuntu", 22))
    p.drawText(QRect(x + 180, pad + S + 44, S - 180, 48), Qt.AlignVCenter, chr(65 + i))
p.end(); img.save(prefix + "-sheet.png")

# 2. in context: replace the Delsol tile in the screenshot (tile at ~260,778, 143 px)
base = QImage(shot)
tile = QRectF(260, 778, 143, 134)
crop = QRect(0, 500, 1080, 820)
out = QImage(len(logos) * crop.width() // 2 + (len(logos) + 1) * 16, crop.height() // 2 + 32, QImage.Format_RGB32)
out.fill(QColor("#e9e9ee"))
q = QPainter(out); q.setRenderHint(QPainter.Antialiasing); q.setRenderHint(QPainter.SmoothPixmapTransform)
for i, l in enumerate(logos):
    im = base.copy()
    pp = QPainter(im); pp.setRenderHint(QPainter.Antialiasing); pp.setRenderHint(QPainter.SmoothPixmapTransform)
    pp.fillRect(QRectF(255, 772, 153, 146), QColor(im.pixel(250, 770)))
    draw(pp, l, QRectF(261, 776, 142, 136))
    pp.end()
    part = im.copy(crop).scaledToWidth(crop.width() // 2, Qt.SmoothTransformation)
    q.drawImage(16 + i * (part.width() + 16), 16, part)
q.end(); out.save(prefix + "-in-launcher.png")
print("ok")
