"""Cobertura de tramas densas y mosaicos anidados: python prueba_muestreo.py [LECTOR ...]"""

import os
import sys

import numpy as np

import pruebas as p


def franjas(exes):
    # Ocho tiras negras disjuntas por píxel. Las movemos una fracción de punto
    # entre columnas, pero todas cubren exactamente la misma área de papel.
    lado, ancho = 80, 67 / 1024
    tiras = [f"{x + i / 8 + 1 / 64 + (x % 8) / 4096:.12f} 0 {ancho:.12f} {lado} re"
             for x in range(lado) for i in range(8)]
    esperado = 255 * (1 - 8 * ancho)
    ruta = os.path.join(p.TMP, "franjas.pdf")
    mal = 0
    for giro in ("", f"-1 0 0 1 {lado} 0 cm "):
        with open(ruta, "wb") as f:
            f.write(p.pdf_libre(giro + " ".join(tiras) + " f", L=lado))
        for exe in exes:
            rc, salida, img = p.dibuja(ruta, lado, exe)
            dif = 255 if img is None or img.shape != (lado, lado, 3) else np.abs(img - esperado).max()
            bien = rc == 0 and dif <= 1
            print("bien" if bien else "MAL", os.path.basename(exe), "reflejada" if giro else "derecha",
                  f"diferencia máxima {dif:.3f}", "" if bien else salida[-200:])
            mal += not bien
    return mal


def mosaico(exes):
    # Cada celda exterior contiene seis franjas separadas 1,5 px. En cada grupo
    # de tres columnas las dos primeras reciben 3/8 de negro y la tercera nada.
    patron = "/PatternType 1/PaintType 1/TilingType 1"
    pdf = p.varios({
        5: (patron + "/BBox[0 0 9 9]/XStep 9/YStep 9/Resources<</Pattern<</H 6 0 R>>>>",
            "/Pattern cs /H scn 0 0 9 9 re f"),
        6: (patron + "/BBox[0 0 1.5 1.5]/XStep 1.5/YStep 1.5/Resources<<>>",
            "1 g 0 0 1.5 1.5 re f 0 g 0 0 0.375 1.5 re f")},
        "/Pattern cs /P scn 0 0 36 36 re f", "/Pattern<</P 5 0 R>>", "0 0 36 36")
    ruta = os.path.join(p.TMP, "mosaico.pdf")
    with open(ruta, "wb") as f:
        f.write(pdf)
    esperado = 255 * np.tile([5 / 8, 5 / 8, 1], 12)[:, None]
    for exe in exes:
        rc, salida, img = p.dibuja(ruta, 36, exe)
        if rc or img is None or img.shape != (36, 36, 3) or '"aviso"' in salida:
            raise RuntimeError(salida)
        np.testing.assert_allclose(img, np.broadcast_to(esperado, img.shape), atol=1, err_msg=exe)
        print("bien", os.path.basename(exe), "mosaico anidado de franjas de 3/8 de píxel")


if __name__ == "__main__":
    lectores = sys.argv[1:] or [p.EXE, p.UB]
    mosaico(lectores)
    sys.exit(franjas(lectores) > 0)
