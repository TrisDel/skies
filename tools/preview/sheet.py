#!/usr/bin/env python3
"""sheet.py OUT.png img1.png img2.png ... -> side-by-side contact sheet at half size"""
import os, sys
os.environ["QT_QPA_PLATFORM"] = "offscreen"
from PyQt5.QtGui import QImage, QPainter, QGuiApplication, QColor
app = QGuiApplication(sys.argv)
imgs = [QImage(p) for p in sys.argv[2:]]
s = [i.scaledToWidth(i.width() // 2, 1) for i in imgs]
w = sum(i.width() for i in s) + 16 * (len(s) + 1); h = max(i.height() for i in s) + 32
out = QImage(w, h, QImage.Format_RGB32); out.fill(QColor("#e9e9ee"))
p = QPainter(out); x = 16
for i in s:
    p.drawImage(x, 16, i); x += i.width() + 16
p.end(); out.save(sys.argv[1])
