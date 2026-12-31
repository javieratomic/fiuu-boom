"""Cobertura de tramas verticales muy densas: python prueba_muestreo.py [LECTOR ...]"""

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


if __name__ == "__main__":
    sys.exit(franjas(sys.argv[1:] or [p.EXE, p.UB]) > 0)
