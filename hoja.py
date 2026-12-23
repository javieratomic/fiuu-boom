"""Hoja de comparacion: python hoja.py salida.png nombre... (arriba Fiuu-Boom, abajo PDFium)"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

import reales as r  # antes que pruebas: la arena tiene otro reales.py
import pruebas as p

T = 330
ns = sys.argv[2:]
hoja = Image.new("RGB", (T * len(ns), 2 * T + 14), "gray")
d = ImageDraw.Draw(hoja)
for i, n in enumerate(ns):
    img = p.dibuja(os.path.join(r.CORPUS, n + ".pdf"), r.LADO, nombre="hoja")[2]
    for k, a in enumerate((img, r.juez(n))):
        if a is not None:
            im = Image.fromarray(a.astype(np.uint8))
            im.thumbnail((T - 6, T - 6), Image.LANCZOS)
            hoja.paste(im, (i * T, 14 + k * T))
    d.text((i * T + 2, 1), n[:50], fill="white")
hoja.save(sys.argv[1])
