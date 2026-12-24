"""Compara Fiuu-Boom con PDFium en los PDF reales de pdf.js que juzga la arena.

    python reales.py [texto del nombre...]     (ARENA, como en pruebas.py; necesita pypdfium2 y el corpus bajado con
                                                 python medir/reales.py bajar)

Mismo criterio que la arena: bloques de 8x8 pixeles que difieren en mas de 32 niveles, menos del 1 %. Aqui juzga solo
PDFium (la arena usa cuatro jueces), asi que el numero es orientativo. Escribe salida/reales.json.
"""
import collections
import json
import os
import subprocess
import sys
import time
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import pruebas as p

LADO, LIMITE = 800, 25
CORPUS = os.path.join(p.ARENA, "out", "reales", "pdfjs", "test", "pdfs")
JUEZ = os.path.join(p.AQUI, "salida", "juez")


def juez(n):
    """La pagina segun PDFium; se guarda, que tarda."""
    f = os.path.join(JUEZ, n + ".npy")
    if os.path.exists(f):
        return np.load(f)
    import pypdfium2 as pdfium
    d = pdfium.PdfDocument(os.path.join(CORPUS, n + ".pdf"))
    d.init_forms()
    pg = d[0]
    w, h = pg.get_size()
    a = pg.render(scale=LADO / max(w, h), may_draw_forms=True).to_numpy()[:, :, :3][:, :, ::-1]
    np.save(f, a)
    return a


def bloques(a):
    h, w = a.shape[0] // 8 * 8, a.shape[1] // 8 * 8
    return a[:h, :w].reshape(h // 8, 8, w // 8, 8, 3).mean(axis=(1, 3))


def una(n):
    t = time.time()
    try:
        rc, sal, img = p.dibuja(os.path.join(CORPUS, n + ".pdf"), LADO, nombre=f"re{os.getpid()}", limite=LIMITE)
    except subprocess.TimeoutExpired:
        return n, "cuelgue", "", LIMITE
    except (ValueError, IndexError):
        return n, "error", "ppm roto", 0
    t = time.time() - t
    if img is None:
        if rc not in (0, 1):
            return n, "cierre", hex(rc & 0xffffffff), t
        return n, "error", sal.split('"error":"')[-1].split('"')[0], t
    try:
        b = juez(n)
    except Exception as e:  # noqa: BLE001
        return n, "sin juez", str(e)[:80], t
    h, w = min(img.shape[0], b.shape[0]), min(img.shape[1], b.shape[1])
    if abs(img.shape[0] - b.shape[0]) > 2 or abs(img.shape[1] - b.shape[1]) > 2:
        return n, "mal", f"tamaño {img.shape} y {b.shape}", t
    x, y = bloques(img[:h, :w]), bloques(b[:h, :w].astype(int))
    d = (np.abs(x - y).max(axis=2) > 32).mean()
    if d < 0.01:
        return n, "bien", "", t
    return n, "blanco" if img.min() == 255 else "mal", f"{d:.3f}", t


if __name__ == "__main__":
    os.makedirs(JUEZ, exist_ok=True)
    nombres = json.load(open(os.path.join(p.ARENA, "medir", "reales_corpus.json"), encoding="utf-8"))["paginas"]
    nombres = [n for n in nombres if not sys.argv[1:] or any(a in n for a in sys.argv[1:])]
    with ProcessPoolExecutor(int(os.environ.get("HILOS", "12"))) as ex:
        res = list(ex.map(una, nombres, chunksize=4))
    json.dump(res, open(os.path.join(p.AQUI, "salida", "reales.json"), "w"))
    c = collections.Counter(r[1] for r in res)
    print(dict(c), "de", len(res))
    for k, v in collections.Counter(r[2] for r in res if r[1] == "error").most_common(40):
        print(f"{v:5}  {k}   p. ej. {next(r[0] for r in res if r[2] == k)}")
    for que in ("cierre", "cuelgue"):
        print(que, [r[0] for r in res if r[1] == que][:40])
    print("mal", [(r[0], r[2]) for r in sorted(res, key=lambda r: r[2], reverse=True) if r[1] in ("mal", "blanco")][:60])
