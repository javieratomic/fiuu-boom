"""Juntas entre colores en glifos y parches que atraviesan varias tiras."""
from pathlib import Path
import os
import struct
import subprocess
import sys

import numpy as np

import pruebas as p
from pruebas_grandes import hace


def pagina(lado, recursos, contenido, objetos):
    return hace({1: ("/Type/Catalog/Pages 2 0 R", None),
                 2: ("/Type/Pages/Count 1/Kids[3 0 R]", None),
                 3: (f"/Type/Page/Parent 2 0 R/MediaBox[0 0 {lado} {lado}]/Contents 4 0 R/Resources<<{recursos}>>", None),
                 4: ("", contenido.encode()), **objetos})


def letra(horizontal, al_reves, corte, origen=8, vacia=False):
    a = f"0 0 16 {corte}" if horizontal else f"0 0 {corte} 16"
    b = f"0 {corte} 16 {16-corte}" if horizontal else f"{corte} 0 {16-corte} 16"
    partes = [f"q {a} re W n 1 0 0 rg -2 -2 20 20 re f Q", f"q {b} re W n 0 0 1 rg -2 -2 20 20 re f Q"]
    if vacia:
        partes[0] = f"q {a} re W n Q"
    if al_reves:
        partes.reverse()
    programa = "16 0 d0 " + " ".join(partes)
    return pagina(32, "/Font<</F 5 0 R>>", f"BT /F 1 Tf {origen} {origen} Td (a) Tj ET", {
        5: ("/Type/Font/Subtype/Type3/FontBBox[0 0 16 16]/FontMatrix[1 0 0 1 0 0]"
            "/FirstChar 97/LastChar 97/Widths[16]/Encoding<</Differences[97 /a]>>"
            "/CharProcs<</a 6 0 R>>/Resources<<>>", None), 6: ("", programa.encode())})


def malla(tipo, repeticiones):
    # La misma superficie con distinto color. En las zonas solapadas manda el último parche.
    puntos = [(0, 0), (1, 0), (2, 0), (3, 0), (3, 1), (3, 2), (3, 3), (2, 3),
              (1, 3), (0, 3), (0, 2), (0, 1)]
    if tipo == 7:
        puntos.extend([(1, 1), (2, 1), (2, 2), (1, 2)])
    posiciones = b"".join(struct.pack(">HH", x * 21845, y * 21845) for x, y in puntos)
    primera = b"\x00" + posiciones + bytes((255, 0, 0)) * 4
    ultima = b"\x00" + posiciones + bytes((0, 10, 80, 0, 230, 80, 0, 230, 200, 0, 10, 200))
    return pagina(400, "/Shading<</M 5 0 R>>", "/M sh", {
        5: (f"/ShadingType {tipo}/ColorSpace/DeviceRGB/BitsPerFlag 8/BitsPerCoordinate 16"
            "/BitsPerComponent 8/Decode[0 400 0 400 0 1 0 1 0 1]", primera * (repeticiones - 1) + ultima)})


def pruebas(exe):
    ruta = Path(p.TMP) / "juntas.pdf"

    def pinta(pdf, lado):
        ruta.write_bytes(pdf)
        rc, sal, im = p.dibuja(str(ruta), lado, exe, "junta")
        if rc or im is None or '"aviso"' in sal or im.shape != (lado, lado, 3):
            raise RuntimeError(sal)
        return im

    for horizontal in (False, True):
        for al_reves in (False, True):
            # Cuatro posiciones y las quince fracciones de las sublíneas del rasterizador.
            for paso in range(6 * 16 + 1, 10 * 16):
                if paso % 16 == 0:
                    continue
                corte = paso / 16
                im = pinta(letra(horizontal, al_reves, corte), 32)
                rojo = np.clip(corte - np.arange(16), 0, 1) * 255
                esperado = np.stack((rojo, np.zeros(16), 255 - rojo), axis=1)
                fila = im[8:24, 16][::-1] if horizontal else im[16, 8:24]
                np.testing.assert_allclose(fila, esperado, atol=1, err_msg=f"junta {horizontal} {al_reves} {corte}")
        # La junta no debe cambiar la cobertura de los tres bordes exteriores.
        a = pinta(letra(horizontal, False, 7.25, 8.25), 32)
        b = pinta(letra(horizontal, True, 7.25, 8.25), 32)
        np.testing.assert_allclose(a, b, atol=1)
    vacia = pinta(letra(False, False, 7.5, vacia=True), 32)
    np.testing.assert_array_equal(vacia[16, 15], [0, 0, 255])
    print("Type 3: 240 juntas, ambos órdenes y ejes, bordes desplazados y recorte vacío", flush=True)

    for tipo in (6, 7):
        for lado in (180, 400):
            referencia = pinta(malla(tipo, 1), lado)
            if referencia[:, :, 0].max() != 0 or np.ptp(referencia[:, :, 1]) < 200:
                raise AssertionError(f"malla {tipo} sin gradiente o con huecos")
            # A 180 px el parche suelto va en una única tira y los 56 comparten
            # retículas entre tiras. A 400 px la reserva no alcanza para todos.
            im = pinta(malla(tipo, 56), lado)
            np.testing.assert_array_equal(im, referencia)
        if hasattr(os, "sched_getaffinity"):
            cmd = ["taskset", "-c", str(min(os.sched_getaffinity(0))), exe, str(ruta), "400", str(ruta), "1"]
            subprocess.run(cmd, check=True, capture_output=True, timeout=60)
            np.testing.assert_array_equal(im, p.ppm(str(ruta) + "_p1.ppm"))
        print(f"Malla {tipo}: parches solapados y orden de dibujo correctos", flush=True)


if __name__ == "__main__":
    for binario in sys.argv[1:] or [p.EXE, p.UB]:
        pruebas(binario)
