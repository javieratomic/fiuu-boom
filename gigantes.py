"""Imágenes enormes y streams Flate en paralelo: python gigantes.py [SEMILLA | repetidas]

Escribe PDF con una imagen de 20 a 30 millones de píxeles, de formas muy distintas (colocación, filtros PNG, gris o RGB,
lisa o con ruido, streams raros o rotos) y los compara con la media por área, calculada aquí. Los que no valen para la
ruta rápida (gigante.rpgle) tienen que salir por la general. Necesita lo mismo que pruebas.py y unos 2 GB.
Con «repetidas» solo comprueba las imágenes de filas repetidas, sin guardar la imagen grande en memoria.
"""
import os
import random
import sys
import zlib

import numpy as np

import pruebas as p

LADO = 200


def predice(x, n, filtros):
    """Filas con predictor PNG; filtros: el de cada fila."""
    h, w = x.shape[:2]
    x = x.reshape(h, w * n)
    s = np.empty((h, w * n + 1), np.uint8)
    s[:, 0] = filtros
    ant = np.zeros((1, w * n), np.uint8)
    for y in range(0, h, 500):
        a = x[y:y + 500]
        up = np.concatenate([ant, a[:-1]])
        iz = np.pad(a, ((0, 0), (n, 0)))[:, :-n]
        ui = np.pad(up, ((0, 0), (n, 0)))[:, :-n].astype(np.int16)
        A, B = iz.astype(np.int16), up.astype(np.int16)
        pa, pb, pc = abs(B - ui), abs(A - ui), abs(A + B - 2 * ui)
        paeth = np.where((pa <= pb) & (pa <= pc), A, np.where(pb <= pc, B, ui))
        f = filtros[y:y + 500, None]
        s[y:y + 500, 1:] = a - np.select([f == 0, f == 1, f == 2, f == 3], [0, A, B, (A + B) >> 1], paeth).astype(np.uint8)
        ant = a[-1:]
    return s.tobytes()


def media(x, M, dec):
    """La página de LADO x LADO (blanca) con la imagen en la matriz M = (a, d, e, f) del PDF (sin giro), por áreas."""
    h, w, n = x.shape
    a, d, e, f = M
    j = np.arange(LADO + 1.0)
    u = np.clip((j - e) / a, 0, 1) * w
    v = np.clip(1 - (LADO - j - f) / d, 0, 1) * h

    def cubre(t, m):
        i = np.floor(t).astype(int).clip(0, m - 1)
        return i, t - i
    iu, fu = cubre(u, w)
    iv, fv = cubre(v, h)
    filas = np.zeros((h, LADO + 1, n))
    for y in range(0, h, 500):
        c = np.zeros((len(x[y:y + 500]), w + 1, n))
        np.cumsum(x[y:y + 500], axis=1, out=c[:, 1:])
        filas[y:y + 500] = c[:, iu] + fu[:, None] * x[y:y + 500][:, iu]
    c = np.zeros((h + 1, LADO + 1, n))
    np.cumsum(filas, axis=0, out=c[1:])
    I = c[iv] + fv[:, None, None] * filas[iv]
    s = np.abs(np.diff(np.diff(I, axis=0), axis=1))
    area = np.abs(np.diff(u))[None, :] * np.abs(np.diff(v))[:, None]
    cub = area / (w * h) * abs(a * d)
    with np.errstate(all="ignore"):
        col = np.nan_to_num(s / area[..., None]) / 255
    col = dec[0] + col * (dec[1] - dec[0])
    return (np.broadcast_to(col, (LADO, LADO, 3)) * cub[..., None] + 1 - cub[..., None]) * 255, cub


def escribe(ruta, datos, w, h, n, cm, extra="", parms=True):
    if isinstance(cm, str):
        cm = [cm]
    cont = " ".join(f"q {m} cm /I Do Q" for m in cm).encode()
    pr = f"/DecodeParms<</Predictor 15/Colors {n}/Columns {w}>>" if parms else ""
    objs = [b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Kids[3 0 R]/Count 1/MediaBox[0 0 %d %d]>>" % (LADO, LADO),
            b"<</Type/Page/Parent 2 0 R/Contents 4 0 R/Resources<</XObject<</I 5 0 R>>>>>>",
            b"<</Length %d>>stream\n%s\nendstream" % (len(cont), cont),
            f"<</Subtype/Image/Width {w}/Height {h}/BitsPerComponent 8/ColorSpace/Device{'RGB' if n == 3 else 'Gray'}"
            f"/Filter/FlateDecode{pr}/Length {len(datos)}{extra}>>stream\n".encode() + datos + b"\nendstream"]
    out, off = b"%PDF-1.7\n", []
    for i, o in enumerate(objs, 1):
        off.append(len(out))
        out += b"%d 0 obj\n" % i + o + b"\nendobj\n"
    x = len(out)
    out += b"xref\n0 6\n0000000000 65535 f \n" + b"".join(b"%010d 00000 n \n" % o for o in off)
    out += b"trailer<</Size 6/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % x
    open(ruta, "wb").write(out)


def repetidas(ruta, prueba):
    # Cada píxel de la referencia ocupa 512 x 32 en el PDF. La media por área es la misma.
    colores = np.array([[10, 70, 220], [235, 25, 50], [60, 200, 125], [215, 15, 170],
                        [45, 80, 10], [200, 245, 220], [20, 120, 210], [145, 210, 30]], np.uint8)
    # Entre las dos primeras cambia medio píxel la fase de las franjas. La tercera se refleja y se recorta.
    sitios = [(60, 160, 1.25, 20.75), (60, 160, 68.75, 20.75), (-60, 160, 195.25, 19.75)]
    for nombre, n, cambia, png in (("RGB", 3, False, False), ("RGB con banda final", 3, True, False),
                                   ("gris PNG Up y Decode", 1, False, True),
                                   ("gris PNG Up y Decode con banda final", 1, True, True)):
        matrices = ["%g 0 0 %g %g %g" % m for m in sitios]
        matrices[2] = "140 0 50 200 re W n " + matrices[2]
        x = np.tile(colores[:, :n], (128, 1, 1))
        if cambia:
            # La primera colocación esconde la banda distinta. La segunda tiene que recuperarla.
            x[-1] = 255 - x[-1]
            matrices[0] = "0 25 200 175 re W n " + matrices[0]
        z = zlib.compressobj(1)
        datos = bytearray()
        for banda in x:
            fila = np.repeat(banda, 512, axis=0).tobytes()
            bloque = b"\x00" + fila + (b"\x02" + bytes(len(fila))) * 31 if png else fila * 32
            datos.extend(z.compress(bloque))
        datos.extend(z.flush())
        escribe(ruta, bytes(datos), 4096, 4096, n, matrices, "/Decode[1 0]" if png else "", parms=png)
        esperado = np.full((LADO, LADO, 3), 255.0)
        cobertura = np.zeros((LADO, LADO))
        for i, m in enumerate(sitios):
            e, cub = media(x, m, (1, 0) if png else (0, 1))
            if i == 0 and cambia:
                cub[LADO - 25:] = 0
            elif i == 2:
                cub[:, :140] = cub[:, 190:] = 0
            toca = cub > 0
            esperado[toca] = e[toca]
            cobertura[toca] = cub[toca]
        prueba("repetidas " + nombre, (esperado, cobertura), (p.EXE, p.UB))

    # Dos streams distintos con filas del tamaño máximo que se guarda. Al alternarlos
    # se sustituye la entrada, y al repetir el segundo se vuelve a usar.
    def gris(tono):
        fila = bytes([tono]) * 65536
        z = zlib.compressobj(1)
        datos = b"".join(z.compress(fila) for _ in range(256)) + z.flush()
        return p.flujo("/Subtype/Image/Width 65536/Height 256/BitsPerComponent 8"
                       "/ColorSpace/DeviceGray/Filter/FlateDecode", datos.decode("latin1"))

    cont = " ".join(f"q 50 0 0 200 {50 * i} 0 cm /{nombre} Do Q" for i, nombre in enumerate("ABBA"))
    with open(ruta, "wb") as pdf:
        pdf.write(p.pdf_libre(cont, "/XObject<</A 5 0 R/B 6 0 R>>", [gris(48), gris(207)], LADO))
    esperado = np.full((LADO, LADO, 3), 48.0)
    esperado[:, 50:150] = 207
    prueba("repetidas dos imágenes de igual tamaño", (esperado, np.ones((LADO, LADO))), (p.EXE, p.UB))


def main(sem):
    ruta = os.path.join(p.TMP, "g.pdf")
    n = mal = 0

    def prueba(nombre, esp, exes=(p.EXE,), tol=1.01, error=False):
        nonlocal n, mal
        for exe in exes:
            n += 1
            rc, sal, img = p.dibuja(ruta, LADO, exe, "g", 120)
            if error:
                bien = rc in (0, 1)
                dif = 0
            elif rc != 0 or img is None or img.shape != esp[0].shape:
                bien = False
                dif = 999
            else:
                # en los bordes, el rasterizador cuenta la cobertura en dieciseisavos; y si la imagen es opaca, llena el pixel
                e, cub = esp
                toca = cub[..., None] > 1e-6
                lleno = np.where(toca, (e - 255 * (1 - cub[..., None])) / np.where(toca, cub[..., None], 1), e)
                d = np.minimum(np.abs(img - e), np.abs(img - lleno))
                dif = d[(cub == 0) | (cub > 0.9999)].max()
                bien = dif <= tol and d.max() < 10
            print(f"{'bien' if bien else 'MAL '} {nombre} {os.path.basename(exe)} dif {dif:.2f} rc {rc & 0xffffffff:x}",
                  "" if bien else sal[-200:], flush=True)
            mal += not bien

    repetidas(ruta, prueba)
    if sem == "repetidas":
        print(f"gigantes: {n} pruebas, {mal} mal")
        return mal
    r = random.Random(sem)
    az = np.random.default_rng(sem)

    def imagen(w, h, n, tipo):
        if tipo == "lisa":
            return np.full((h, w, n), 77, np.uint8)
        X, Y = np.arange(w)[None, :, None], np.arange(h)[:, None, None]
        k = np.arange(n) + 1
        return (100 + 60 * np.sin(X * k / 700 + Y / 900) + az.integers(0, 6 if tipo == "suave" else 95, (h, w, n))).astype(np.uint8)

    normal, vuelta = (170.3, 151.7, 13.21, 20.9), (-240.0, -170.0, 210.5, 190.25)
    casos = [("RGB", 3, "suave", normal, 1, None, (0, 1)), ("RGB del reves y cortada", 3, "suave", vuelta, 6, None, (0, 1)),
             ("gris", 1, "ruido", normal, 1, None, (0, 1)), ("RGB negativo", 3, "ruido", normal, 1, None, (1, 0)),
             ("todo Paeth", 3, "suave", normal, 1, 4, (0, 1)), ("lisa", 3, "lisa", normal, 1, None, (0, 1)),
             ("sin comprimir", 3, "suave", normal, 0, None, (0, 1)), ("sin predictor", 3, "suave", normal, 1, -1, (0, 1)),
             ("Huffman fijo", 1, "suave", normal, "fijo", None, (0, 1))]
    for nombre, c, tipo, M, nivel, filtro, dec in casos:
        w, h = r.randint(4500, 5300), r.randint(4000, 4600)
        x = imagen(w, h, c, tipo)
        if filtro == -1:
            crudo = x.tobytes()
        else:
            crudo = predice(x, c, az.integers(0, 5, h) if filtro is None else np.full(h, filtro))
        z = zlib.compressobj(6 if nivel == "fijo" else nivel, zlib.DEFLATED, 15, 8,
                             zlib.Z_FIXED if nivel == "fijo" else zlib.Z_DEFAULT_STRATEGY)
        d = z.compress(crudo) + z.flush()
        esp = media(x, M, dec)
        escribe(ruta, d, w, h, c, "%g 0 0 %g %g %g" % M, "/Decode[%s]" % " ".join(["%g %g" % dec] * c), filtro != -1)
        prueba(f"{nombre} {w}x{h} {len(d) / 1e6:.0f} MB", esp, (p.EXE, p.UB) if nombre in ("RGB", "lisa") else (p.EXE,))
        if nombre != "RGB":
            continue
        # por la ruta general (una /Mask de color que no quita nada): prueba el Flate en paralelo de verdad
        escribe(ruta, d, w, h, c, "%g 0 0 %g %g %g" % M, "/Mask[0 0 0 0 0 0]")
        prueba("con /Mask, por la general", esp, (p.EXE, p.UB), 6)
        for giro in ("0 170 -170 0 185 15", "120 40 -40 120 60 20"):
            escribe(ruta, d, w, h, c, giro + "")
            prueba("girada " + giro, None, error=True)
        for k in range(8):
            m = bytearray(d)
            if k < 5:
                for _ in range(r.choice([1, 3, 30])):
                    m[r.randrange(len(m))] ^= 1 << r.randrange(8)
            elif k < 7:
                m = m[:r.randrange(len(m))]
            else:
                q = r.randrange(len(m))
                m[q:q + 100000] = os.urandom(100000)
            for ex in ("", "/Mask[0 0 0 0 0 0]"):
                escribe(ruta, bytes(m), w, h, c, "%g 0 0 %g %g %g" % M, ex)
                prueba(f"rota {k} {ex}", None, (p.UB,), error=True)
    print(f"gigantes: {n} pruebas, {mal} mal")
    return mal


if __name__ == "__main__":
    arg = sys.argv[1] if len(sys.argv) > 1 else "1"
    sys.exit(main(arg if arg == "repetidas" else int(arg)) > 0)
