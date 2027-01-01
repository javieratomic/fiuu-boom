"""Espacios sin glifo, juntas de color en letras y parches que atraviesan varias tiras."""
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


def prueba_espacios(pinta):
    # Dos letras iguales. La fuente del sistema decide cuánto mide un espacio
    # cuando el PDF no lo dice, incluso si /Differences le quita el glifo.
    for fuente in ("Times-Roman", "Helvetica"):
        def linea(texto, glifo, ancho=None):
            metrica = "" if ancho is None else f"/FirstChar 32/LastChar 65/Widths[{ancho} {'0 ' * 32}750]"
            pdf = pagina(128, "/Font<</F 5 0 R>>", f"BT /F 32 Tf 8 50 Td {texto} ET", {
                5: (f"/Type/Font/Subtype/Type1/BaseFont/{fuente}/Encoding 6 0 R{metrica}", None),
                6: (f"/Type/Encoding/Differences[32 /{glifo}]", None)})
            return pinta(pdf, 128)

        normal = linea("(A   A) Tj", "space")
        juntas = linea("(AA) Tj", "space")
        if not (normal[:, :30] < 128).any() or not (normal[:, 45:] < 128).any() or np.array_equal(normal, juntas):
            raise AssertionError(f"{fuente} sin las dos letras o sin separación")
        np.testing.assert_array_equal(linea("(A   A) Tj", ".notdef"), normal, err_msg=fuente)

        # TJ desplaza la segunda A en milésimas de em, sin usar el ancho del espacio.
        control = []
        for ancho in (0, 500):
            esperado = linea(f"[(A) {-3 * ancho} (A)] TJ", ".notdef", ancho)
            control.append(esperado)
            np.testing.assert_array_equal(linea("(A   A) Tj", ".notdef", ancho), esperado,
                                          err_msg=f"{fuente}, espacio explícito {ancho}")
        if np.array_equal(*control) or any(not (im < 128).any() for im in control):
            raise AssertionError(f"{fuente} sin desplazamiento de la segunda letra en el control")
    print("Espacios sin glifo en Times y Helvetica, con y sin anchuras explícitas", flush=True)


def prueba_cmyk(pinta):
    # La misma imagen a 8 y 16 bits. A 16 se usa la conversión general.
    # K nulo, K con tinta y transiciones en los dos lados de cada tanda de 64.
    lado = 129
    y, x = np.indices((lado, lado))
    tintas = np.stack((2*x, 2*y, (x + 3*y), np.where((x % 64 < 2) | (y % 3 == 0), x+y, 0)), axis=2)
    tintas = (tintas % 256).astype(np.uint8)
    tintas[:, 64] = tintas[:, 63]

    def imagen(bits, inversa):
        datos = 255 - tintas if inversa else tintas
        if bits == 16:
            datos = np.repeat(datos, 2, axis=2)  # v * 257 / 65535 == v / 255
        dec = "/Decode[1 0 1 0 1 0 1 0]" if inversa else ""
        dic = (f"/Type/XObject/Subtype/Image/Width {lado}/Height {lado}/ColorSpace/DeviceCMYK"
               f"/BitsPerComponent {bits}{dec}")
        return pinta(pagina(lado, "/XObject<</I 5 0 R>>", f"{lado} 0 0 {lado} 0 0 cm /I Do",
                            {5: (dic, datos.tobytes())}), lado)

    referencia = imagen(16, False)
    if np.ptp(referencia) < 150:
        raise AssertionError("Falta el gradiente de tintas")
    for inversa in (False, True):
        np.testing.assert_allclose(imagen(8, inversa), referencia, atol=1)
    print("CMYK con y sin negro, orden normal e invertido frente a 16 bits", flush=True)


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


def malla(tipo, repeticiones, alterna=False):
    # La misma superficie con distinto color. En las zonas solapadas manda el último parche.
    puntos = [(0, 0), (1, 0), (2, 0), (3, 0), (3, 1), (3, 2), (3, 3), (2, 3),
              (1, 3), (0, 3), (0, 2), (0, 1)]
    if tipo == 7:
        puntos.extend([(1, 1), (2, 1), (2, 2), (1, 2)])
    posiciones = b"".join(struct.pack(">HH", x * 21845, y * 21845) for x, y in puntos)
    primera = b"\x00" + posiciones + bytes((255, 0, 0)) * 4
    # Mover un control del borde horizontal sin cambiar sus extremos ni la zona cubierta.
    otra = primera[:5] + struct.pack(">H", 21846) + primera[7:]
    anteriores = b"".join(otra if alterna and i % 2 == 0 else primera for i in range(repeticiones - 1))
    ultima = b"\x00" + posiciones + bytes((0, 10, 80, 0, 230, 80, 0, 230, 200, 0, 10, 200))
    return pagina(400, "/Shading<</M 5 0 R>>", "/M sh", {
        5: (f"/ShadingType {tipo}/ColorSpace/DeviceRGB/BitsPerFlag 8/BitsPerCoordinate 16"
            "/BitsPerComponent 8/Decode[0 400 0 400 0 1 0 1 0 1]", anteriores + ultima)})


def pruebas(exe):
    ruta = Path(p.TMP) / "juntas.pdf"

    def pinta(pdf, lado):
        ruta.write_bytes(pdf)
        rc, sal, im = p.dibuja(str(ruta), lado, exe, "junta")
        if rc or im is None or '"aviso"' in sal or im.shape != (lado, lado, 3):
            raise RuntimeError(sal)
        return im

    prueba_espacios(pinta)
    prueba_cmyk(pinta)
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
            # Si coinciden todos los puntos basta con los colores del último.
            np.testing.assert_array_equal(pinta(malla(tipo, 56), lado), referencia)
            # Con los controles alternados se conservan los 56 parches. A 180 px
            # comparten retículas entre tiras y a 400 px no caben todas.
            im = pinta(malla(tipo, 56, alterna=True), lado)
            np.testing.assert_array_equal(im, referencia)
        if hasattr(os, "sched_getaffinity"):
            cmd = ["taskset", "-c", str(min(os.sched_getaffinity(0))), exe, str(ruta), "400", str(ruta), "1"]
            subprocess.run(cmd, check=True, capture_output=True, timeout=60)
            np.testing.assert_array_equal(im, p.ppm(str(ruta) + "_p1.ppm"))
        print(f"Malla {tipo}: parches solapados y orden de dibujo correctos", flush=True)


if __name__ == "__main__":
    for binario in sys.argv[1:] or [p.EXE, p.UB]:
        pruebas(binario)
