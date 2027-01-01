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


def cruzadas(exes):
    # Dos familias periódicas, 8x y 8x + 16y. Cada una cubre 1/4 de cada píxel.
    # En cada columna, la oblicua barre 16 periodos durante la altura de un
    # píxel. El área que queda blanca es por tanto (3/4)².
    lado = 48
    tiras = []
    for pendiente in (0, 2):
        for i in range((1 + pendiente) * lado * 8):
            x0 = i / 8
            x1 = x0 - pendiente * lado
            tiras.append(f"{x0} 0 m {x0 + 1/32} 0 l {x1 + 1/32} {lado} l {x1} {lado} l h")
    ruta = os.path.join(p.TMP, "cruzadas.pdf")
    with open(ruta, "wb") as f:
        f.write(p.pdf_libre(" ".join(tiras) + " f", L=lado))
    for exe in exes:
        rc, salida, img = p.dibuja(ruta, lado, exe)
        if rc or img is None or img.shape != (lado, lado, 3) or '"aviso"' in salida:
            raise RuntimeError(salida)
        np.testing.assert_allclose(img, 255 * (3/4)**2, atol=1, err_msg=exe)
        print("bien", os.path.basename(exe), "tramas cruzadas con cobertura conocida")


def recortes_profundos(exes):
    # Tres rombos concéntricos. Los rectángulos que pintamos al salir de cada
    # nivel tienen que obedecer el recorte restaurado, también tras 560 q.
    def rombo(r):
        return f"q {100-r} 100 m 100 {100+r} l {100+r} 100 l 100 {100-r} l h W n "

    cont = (rombo(86) * 560 + rombo(54) * 2 + rombo(26)
            + "0 0 1 rg 0 0 200 200 re f Q 1 0 0 rg 129 90 60 20 re f Q Q "
            + "0 1 0 rg 40 95 120 10 re f " + "Q " * 560
            + "1 0 1 rg 0 0 6 6 re f")
    ruta = os.path.join(p.TMP, "recortes_profundos.pdf")
    with open(ruta, "wb") as f:
        f.write(p.pdf_libre(cont))
    for exe in exes:
        rc, salida, img = p.dibuja(ruta, 200, exe)
        if rc or img is None or '"aviso"' in salida:
            raise RuntimeError(salida)
        for x, y, color in [(100, 120, [0, 0, 255]), (135, 108, [255, 0, 0]),
                            (156, 101, [0, 255, 0]), (180, 130, [255, 255, 255]),
                            (2, 2, [255, 0, 255])]:
            np.testing.assert_array_equal(img[199-y, x], color, err_msg=exe)
        print("bien", os.path.basename(exe), "recortes restaurados tras 563 niveles")


def grupo_grande(exes):
    # 32 bandas de 32 piezas hacen un grupo aislado de 320 × 32 píxeles.
    # A 32 muestras por píxel, la franja azul empieza justo en el texel 8192.
    ruta = os.path.join(p.TMP, "grupo_grande.pdf")
    for vertical in (False, True):
        def xy(x, y):
            return f"{y} {x}" if vertical else f"{x} {y}"

        def grupo(w, h, recurso, contenido):
            return (f"/Type/XObject/Subtype/Form/BBox[0 0 {xy(w, h)}]"
                    f"/Group<</S/Transparency/I true/CS/DeviceRGB>>/Resources<<{recurso}>>", contenido)

        def repite(dx, dy):
            return " ".join(f"q 1 0 0 1 {xy(i * dx, i * dy)} cm /H Do Q" for i in range(32))

        objetos = {
            5: grupo(320, 32, "/XObject<</H 6 0 R>>/ExtGState<</D<</BM/Difference>>>>",
                     repite(10, 0) + f" /D gs 0 0 1 rg {xy(256, 0)} {xy(64, 32)} re f"),
            6: grupo(10, 32, "/XObject<</H 7 0 R>>", repite(0, 1)),
            7: (f"/Type/XObject/Subtype/Form/BBox[0 0 {xy(10, 1)}]/Resources<<>>",
                f"1 0 0 rg 0 0 {xy(10, 1)} re f")}
        with open(ruta, "wb") as f:
            f.write(p.varios(objetos, "/G Do", "/XObject<</G 5 0 R>>", f"0 0 {xy(320, 32)}"))
        esperado = np.zeros((32, 320, 3), dtype=np.uint8)
        esperado[:, :, 0] = 255
        esperado[:, 256:, 2] = 255
        if vertical:
            esperado = esperado.transpose(1, 0, 2)[::-1]
        for exe in exes:
            rc, salida, img = p.dibuja(ruta, 320, exe)
            if rc or img is None or '"aviso"' in salida:
                raise RuntimeError(salida)
            np.testing.assert_array_equal(img, esperado, err_msg=exe)
            print("bien", os.path.basename(exe), "textura de grupo", xy(320, 32))


def mitades(exes):
    # Cada nivel pinta las dos mitades de una celda con el mismo patrón
    # a menor escala. El verde de la última celda tiene que llenar la página.
    objetos = {}
    for i in range(5, 27):
        escala = "1" if i == 5 else ".25"
        recursos = f"/Pattern<</H {i+1} 0 R>>"
        contenido = "/Pattern cs /H scn 0 0 16 32 re f 16 0 16 32 re f"
        if i == 26:
            recursos, contenido = "", "0 1 0 rg 0 0 32 32 re f"
        dic = ("/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 32 32]/XStep 32/YStep 32"
               f"/Resources<<{recursos}>>/Matrix[{escala} 0 0 {escala} 0 0]")
        objetos[i] = dic, contenido
    ruta = os.path.join(p.TMP, "mitades.pdf")
    with open(ruta, "wb") as f:
        f.write(p.varios(objetos, "/Pattern cs /P scn 0 0 32 32 re f", "/Pattern<</P 5 0 R>>", "0 0 32 32"))
    for exe in exes:
        rc, salida, img = p.dibuja(ruta, 32, exe)
        if rc or img is None or '"aviso"' in salida:
            raise RuntimeError(salida)
        np.testing.assert_array_equal(img, np.broadcast_to([0, 255, 0], (32, 32, 3)), err_msg=exe)
        print("bien", os.path.basename(exe), "mismo patrón en dos mitades a 22 niveles")


def celdas_lisas(exes):
    # Cuatro franjas. Solo la primera y la última cubren toda la celda.
    # Las centrales dejan el mismo hueco, una por su paso y otra por su dibujo.
    objetos = {}
    recursos = []
    ordenes = []
    for i, (ancho, paso, relleno) in enumerate((
            (2, 2, "0 0 2 2 re f"), (1, 2, "0 0 1 2 re f"),
            (2, 2, "0 0 1 2 re f"), (2, 2, "2 2 -2 -2 re f*"))):
        dic = (f"/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 {ancho} 2]"
               f"/XStep {paso}/YStep 2/Resources<<>>")
        objetos[i + 5] = dic, "1 0 0 rg " + relleno
        recursos.append(f"/P{i} {i + 5} 0 R")
        ordenes.append(f"/P{i} scn 0 {i * 50} 200 50 re f")
    ruta = os.path.join(p.TMP, "celdas.pdf")
    with open(ruta, "wb") as f:
        f.write(p.varios(objetos, "/Pattern cs " + " ".join(ordenes),
                         "/Pattern<<" + " ".join(recursos) + ">>", "0 0 200 200"))
    for exe in exes:
        rc, salida, img = p.dibuja(ruta, 800, exe)
        if rc or img is None or '"aviso"' in salida:
            raise RuntimeError(salida)
        # Centros de las medias celdas, lejos de los bordes suavizados.
        np.testing.assert_array_equal(img[4::8, 2::8], np.broadcast_to([255, 0, 0], (100, 100, 3)))
        esperado = np.full((100, 100, 3), 255)
        esperado[:25, :, 1:] = 0
        esperado[75:, :, 1:] = 0
        np.testing.assert_array_equal(img[4::8, 6::8], esperado)
        print("bien", os.path.basename(exe), "celdas lisas y huecos en la caja o en el paso")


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
    recortes_profundos(lectores)
    grupo_grande(lectores)
    cruzadas(lectores)
    mitades(lectores)
    celdas_lisas(lectores)
    mosaico(lectores)
    sys.exit(franjas(lectores) > 0)
