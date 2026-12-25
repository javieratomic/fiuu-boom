"""Pruebas de las rutas por hilos: python pruebas_grandes.py contenido|malla|flate|tubo|roto [SEMILLA]

Cada PDF se dibuja dos veces, por la ruta rapida y por el camino general, y se comparan:
  contenido  contenidos de varios MB al azar (menudo.rpgle). El general se fuerza con un recorte que abarca la pagina
  malla      reticulas plegadas (mallahilos.rpgle) contra la misma con coordenadas de 32 bits
  flate      el mismo contenido con otras formas de Deflate: sin comprimir, codigos fijos, niveles, varios streams
  tubo       un stream grande detras de otros pequenos: se lee mientras se descomprime. Contra lo mismo sin comprimir
  roto       streams estropeados, contra el binario con comprobaciones: puede dar error, nunca caerse ni colgarse
"""
import math
import os
import random
import subprocess
import sys
import zlib

import numpy as np

import pruebas as p


def hace(objs):
    """PDF con esos objetos (1 es el catalogo): {numero: (diccionario, datos o None)}"""
    out, off = bytearray(b"%PDF-1.7\n"), {}
    for n, (d, s) in objs.items():
        off[n] = len(out)
        out += b"%d 0 obj\n" % n
        out += b"<<" + d.encode() + b">>" if s is None else b"<<%s/Length %d>>stream\n" % (d.encode(), len(s)) + s + b"\nendstream"
        out += b"\nendobj\n"
    x, m = len(out), max(objs)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (m + 1) + b"".join(b"%010d 00000 n \n" % off.get(i, 0) for i in range(1, m + 1))
    return bytes(out + b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % (m + 1, x))


def pagina(cont, lado=1000, comprime=lambda c: ("/Filter/FlateDecode", zlib.compress(c, 6))):
    partes = [cont] if isinstance(cont, bytes) else cont
    objs = {1: ("/Type/Catalog/Pages 2 0 R", None), 2: ("/Type/Pages/Kids[3 0 R]/Count 1", None),
            3: (f"/Type/Page/Parent 2 0 R/MediaBox[0 0 {lado} {lado}]/Contents[" + " ".join(f"{10 + i} 0 R" for i in range(len(partes)))
                + "]/Resources<</Font<</F1 4 0 R/F2 5 0 R>>>>", None),
            4: ("/Type/Font/Subtype/Type1/BaseFont/Helvetica/Encoding/WinAnsiEncoding", None),
            5: ("/Type/Font/Subtype/Type1/BaseFont/Times-Roman/Encoding/WinAnsiEncoding", None)}
    for i, c in enumerate(partes):
        objs[10 + i] = comprime(c)
    return hace(objs)


def dibuja(datos, lado=500, exe=p.EXE, limite=90):
    ruta = os.path.join(p.TMP, "g.pdf")
    open(ruta, "wb").write(datos)
    return p.dibuja(ruta, lado, exe, "g", limite)


def num(r, v):
    t = f"{v:.{r.choice((0, 1, 2, 3, 4, 7, 10))}f}"
    if "." in t and r.random() < .2:
        t = t.rstrip("0")
    if r.random() < .1:
        t = t.replace("0.", ".", 1) if t.startswith("0.") else "+" + t if t[0] != "-" else t
    return t


def contenido(r, tam, raro):
    """Dibujos menudos y no tanto, de los que sabe la ruta rapida, y (con `raro`) otros que no."""
    N = lambda v: num(r, v)
    col = lambda o: f"{r.random():.3f} {r.random():.2f} {r.random():.3f} {o}\n"
    out, n = [], 0
    giro = r.uniform(-.5, .5)
    out.append(f"q {math.cos(giro):.6f} {math.sin(giro):.6f} {-math.sin(giro):.6f} {math.cos(giro):.6f} {150 * math.sin(giro) + 40:.3f} 20 cm\n")
    while n < tam:
        k = r.random()
        x, y = r.uniform(-50, 1000), r.uniform(-50, 1000)
        t = ""
        if k < .18:                                       # rectangulos ordenados en un solo camino, con trazo o relleno
            c, f, s, g = r.randint(1, 60), r.randint(1, 60), r.choice((1, 3, 8, 14)), r.choice((.02, .2, .6, .5))
            m = s * r.choice((.05, .1, .3))
            esq = r.random() < .5
            for i in range(f):
                for j in range(c):
                    a, b = x + j * s, y + i * s
                    if esq:
                        q = [(a, b), (a + s - 2 * m - g, b), (a + s - 2 * m - g, b + s - 2 * m - g), (a, b + s - 2 * m - g)]
                        q = q[::r.choice((1, -1))]
                        t += " ".join(f"{u:.4f} {v:.4f} {'l' if z else 'm'}" for z, (u, v) in enumerate(q)) + " h\n"
                    else:
                        t += f"{a:.4f} {b:.4f} {s - 2 * m - g:.4f} {s - 2 * m - g:.4f} re\n"
            t = col("rg") + col("RG") + f"{g} w {r.randint(0, 2)} j\n" + t + r.choice(("S", "f", "f*", "n", "S", "B" if c * f < 400 else "S")) + "\n"
        elif k < .6:                                      # poligonos: casi todos redondos, alguno cruzado
            q, rad = r.randint(3, 10), r.choice((.3, .8, 2, 6, 25))
            a = sorted(r.uniform(0, 6.283) for _ in range(q)) if r.random() < .9 else [r.uniform(0, 6.283) for _ in range(q)]
            t = col("rg")
            for z, w in enumerate(a):
                u, v = x + rad * math.cos(w), y + rad * math.sin(w)
                if z and r.random() < .15:
                    t += f"{N(u)} {N(v)} {N(x)} {N(y)} {u:.4f} {v:.4f} c\n"
                else:
                    t += f"{u:.4f} {v:.4f} {'l' if z else 'm'} "
            t += r.choice(("h f", "f", "f*")) + "\n"
        elif k < .9:                                      # texto
            cu = r.choice((.1, .5, 1, 2, 4, 9, 20))
            s = "".join(r.choice("ABCdefg 0123-.%") for _ in range(r.randint(1, 14)))
            t = r.choice((f"BT /F{r.randint(1, 2)} {cu} Tf {N(x)} {N(y)} Td ({s}) Tj ET\n",
                          f"BT /F1 1 Tf {cu} 0 0 {cu} {x:.3f} {y:.3f} Tm [({s}) {r.randint(-300, 300)} (x)] TJ T* ({s})Tj ET\n",
                          f"BT {r.uniform(0, cu / 5):.3f} Tc {r.randint(60, 130)} Tz {cu} TL /F2 {cu} Tf {N(x)} {N(y)} Td ({s}) ' 0 Tc 100 Tz ET\n"))
        elif k < .97:
            t = r.choice(("q\n", "Q\n", "q 0.9 0.1 0 1.1 3 2 cm\n", "Q\n", "1 J 2 M 0 i\n", "/DeviceGray cs .4 sc /DeviceRGB CS 0 .5 1 SC\n",
                          "% nada ( [\n", ".3 g .6 G\n", "[] 0 d\n"))
        elif raro and r.random() < .05:
            t = r.choice((f"q {x:.2f} {y:.2f} 80 70 re W n {col('rg')} {x:.1f} {y:.1f} 300 40 re f Q\n",
                          f"[3 2] 1 d 1 w {x:.1f} {y:.1f} 90 80 re S [] 0 d\n", f"2 w {x:.1f} {y:.1f} m 900 {y:.1f} l S\n",
                          f"BT /F1 9 Tf {x:.1f} {y:.1f} Td (a\\(b\\)\\101) Tj <414243> Tj ET\n", f".1 .7 .2 0 k {x:.1f} {y:.1f} 9 9 re f\n",
                          f"1 Tr BT /F1 30 Tf {x:.1f} {y:.1f} Td (Hueco) Tj ET 0 Tr\n"))
        out.append(t)
        n += len(t)
    return "".join(out).encode()


TAPA = b"-90000 -90000 m 190000 -90000 l 500 190000 l h W n\n"   # un recorte que no quita nada


def compara(nombre, a, b, media, peor, cuantos=1e-4):
    """Diferencia entre los dos dibujos; True si vale."""
    if a[2] is None or b[2] is None:
        print("MAL", nombre, a[1][-200:], b[1][-200:])
        return False
    d = np.abs(a[2] - b[2])
    bien = d.mean() <= media and (d.max(2) > peor).mean() < cuantos
    print("bien" if bien else "MAL ", nombre, "media %.3f, mayor %d, sobre %d: %d px" % (d.mean(), d.max(), peor, (d.max(2) > peor).sum()))
    return bien


def tiempo(res):
    return float(res[1].split('"s":')[-1].split(",")[0])


def prueba_contenido(s):
    r = random.Random(s)
    c = contenido(r, 6_000_000, s % 2 == 0)
    a, b = dibuja(pagina(c)), dibuja(pagina(TAPA + c))
    # las rayas mas finas que la separacion entre las 16 lineas de muestreo salen algo distintas (aqui, exactas)
    bien = compara(f"contenido {s}", a, b, 2, 32, .005)
    if a[2] is not None and b[2] is not None:
        print("     %.2f s y %.2f s" % (tiempo(a), tiempo(b)))
        if not bien:
            np.save(os.path.join(p.AQUI, "salida", f"contenido_{s}.npy"), np.stack([a[2], b[2]]))
    return bien


def malla(G, bits, xy, col, kb, funcion, matriz):
    dt = np.dtype([("x", ">u2" if bits == 16 else ">u4"), ("y", ">u2" if bits == 16 else ">u4"), ("c", ">u1" if kb == 8 else ">u2", (col.shape[2],))])
    a = np.empty(xy.shape[1:], dt)
    k = 1 if bits == 16 else 65537
    a["x"], a["y"], a["c"] = xy[0].astype(np.int64) * k, xy[1].astype(np.int64) * k, col
    dec = "0 1 " * col.shape[2]
    esp = "/DeviceGray" if col.shape[2] == 1 and not funcion else "/DeviceRGB"
    fn = "/Function<</FunctionType 2/Domain[0 1]/N 1.7/C0[1 .1 0]/C1[0 .3 1]>>" if funcion else ""
    return hace({1: ("/Type/Catalog/Pages 2 0 R", None), 2: ("/Type/Pages/Kids[3 0 R]/Count 1", None),
                 3: ("/Type/Page/Parent 2 0 R/MediaBox[0 0 1000 1000]/Contents 4 0 R/Resources<</Shading<</S 5 0 R>>>>", None),
                 4: ("", matriz.encode() + b" cm /S sh"),
                 5: (f"/ShadingType 5/ColorSpace {esp}{fn}/BitsPerCoordinate {bits}/BitsPerComponent {kb}/VerticesPerRow {G}"
                     f"/Decode[-100 1100 -100 1100 {dec}]/Filter/FlateDecode", zlib.compress(a.tobytes(), 1))})


def prueba_malla(s):
    r = random.Random(s)
    G, F = r.randint(150, 900), r.randint(400, 900)
    v, u = np.mgrid[0:1:F * 1j, 0:1:G * 1j]
    x = 32000 + 27000 * (u * 2 - 1) + 9000 * np.sin(v * r.randint(5, 40) + u * 7)
    y = 32000 + 27000 * (v * 2 - 1) + 9000 * np.cos(u * r.randint(5, 40) - v * 5)
    funcion, kb = s % 3 == 2, r.choice((8, 16))
    nc = 1 if funcion or s % 3 == 1 else 3
    col = np.stack([(.5 + .5 * np.sin(u * r.randint(3, 40) + v * r.randint(3, 40))) * (2 ** kb - 1) for _ in range(nc)], 2)
    xy = np.clip(np.stack([x, y]), 0, 65535).astype(np.uint16)
    m = r.choice(("1 0 0 1 0 0", ".8 .3 -.3 .8 200 10", "2 0 0 2 -500 -400", "-1 .1 0 1 900 0"))
    a, b = (dibuja(malla(G, bits, xy, col, kb, funcion, m)) for bits in (16, 32))
    return compara(f"malla {s} ({G}x{F}, {nc} de {kb} bits)", a, b, .02, 2)


def flates(c):
    co = lambda nivel, est=zlib.Z_DEFAULT_STRATEGY, mem=8: (lambda z: z.compress(c) + z.flush())(zlib.compressobj(nivel, 8, 15, mem, est))
    z = zlib.compressobj(6)
    trozos = b"".join(z.compress(c[i:i + 70000]) + z.flush(zlib.Z_FULL_FLUSH if i % 3 else zlib.Z_SYNC_FLUSH) for i in range(0, len(c), 70000)) + z.flush()
    return {"nivel 0": co(0), "nivel 1": co(1), "nivel 9": co(9), "codigos fijos": co(6, zlib.Z_FIXED), "solo Huffman": co(6, zlib.Z_HUFFMAN_ONLY),
            "bloques pequenos": co(6, mem=1), "con vaciados": trozos, "con basura detras": co(6) + b"basura" * 30}


def prueba_flate(s):
    r = random.Random(s)
    c = contenido(r, 9_000_000, False)
    ref, bien = dibuja(pagina(c, comprime=lambda x: ("", x))), True
    for k, z in flates(c).items():
        bien &= compara("flate " + k, dibuja(pagina(c, comprime=lambda x: ("/Filter/FlateDecode", z))), ref, 1, 32)     # los trozos de
        # menudo.rpgle salen de lo que ocupa comprimido, y de donde caigan depende que caminos van por el general
    i, j = sorted((c.index(b"\n", r.randrange(len(c) // 2)), c.index(b"\n", r.randrange(len(c) - 1000))))
    return bien & compara("flate en tres streams", dibuja(pagina([c[:i], c[i:j], c[j:]])), ref, 1, 32)


def prueba_tubo(s):
    r, bien = random.Random(s), True
    c = b"".join(contenido(r, 4_000_000, False) for _ in range(2)) * 4       # con la ventana de 32 KB, no se nota que se repite
    cruda = lambda x: ("", x)
    casos = {"normal": [contenido(r, 90_000, False), c],
             "tres delante": [contenido(r, 9_000, True), b"q 1 0 0 1 3 3 cm ", contenido(r, 300_000, False), c],
             "delante no cabe": [b" " * 60_000_000 + b"1 0 0 rg 10 10 50 50 re f", c],
             "piezas muy largas": [b"0 0 1 rg", c[:len(c) // 2] + b"\nBT /F1 2 Tf 5 5 Td (" + b"abc " * 100_000 + b") Tj ET\n%" + b"x" * 700_000 + b"\n" + c[len(c) // 2:]],
             "algo raro en medio": [b"0 g ", c[:len(c) // 3] + b"\nq 100 100 700 600 re W n\n" + contenido(r, 90_000, True) + b"\nQ\n" + c[len(c) // 3:]]}
    for k, partes in casos.items():
        bien &= compara(f"tubo {s} {k}", dibuja(pagina(partes)), dibuja(pagina(b"\n".join(partes), comprime=cruda)), 2, 32, .005)   # como contenido: segun donde se parta, va por una ruta o por la otra
    # cortado: vale lo que se pudo leer
    z = zlib.compress(c, 6)[:-3_000_000]
    n = 0
    def media(x):
        nonlocal n
        n += 1
        return ("/Filter/FlateDecode", zlib.compress(x) if n == 1 else z)
    a = dibuja(pagina([b"0 g ", c], comprime=media))
    b = dibuja(pagina(b"0 g \n" + zlib.decompressobj().decompress(z), comprime=cruda))
    return bien & compara(f"tubo {s} cortado", a, b, .01, 2)


def prueba_roto(s):
    r = random.Random(s)
    c = contenido(r, 2_500_000, r.random() < .5)
    bien = True
    v, u = np.mgrid[0:300, 0:300]
    m = malla(300, 16, np.stack([u, v]) * 200, np.stack([u, v, u], 2) % 256, 8, False, "1 0 0 1 0 0")
    m = zlib.decompressobj().decompress(m[m.index(b"stream\n", m.index(b"/ShadingType")) + 7:])
    for i in range(12):
        que = i % 3
        d = bytearray(zlib.compress(c, 6) if que == 0 else c if que == 1 else m)
        for _ in range(r.choice((1, 3, 30))):
            q = r.randrange(len(d) - 50)
            k = r.randrange(5)
            if k == 0: d[q] = r.randrange(256)
            elif k == 1: del d[q:q + r.randint(1, 40)]
            elif k == 2: d[q:q] = r.choice((b"(", b"[", b" 9e9 ", b"<", b" 99999999999999999999 ", b" ET ", b" BT ", b" S ", b" q ", b" l ", b"%", b" -1e", b"\\"))
            elif k == 3 and r.random() < .1: del d[q:]
            elif k == 3: d[q:q] = b" 1000000000 0 0 -99999999999 0 123456789012345678 cm "
            else: d[q:q + 200] = d[q // 2:q // 2 + 200]
            if len(d) < 100:
                break
        if que == 2:
            datos = hace({1: ("/Type/Catalog/Pages 2 0 R", None), 2: ("/Type/Pages/Kids[3 0 R]/Count 1", None),
                          3: ("/Type/Page/Parent 2 0 R/MediaBox[0 0 1000 1000]/Contents 4 0 R/Resources<</Shading<</S 5 0 R>>>>", None),
                          4: ("", b"/S sh"), 5: (f"/ShadingType 5/ColorSpace /DeviceRGB/BitsPerCoordinate 16/BitsPerComponent 8/VerticesPerRow "
                                                 f"{r.choice((300, 7, 2, 299, 80000))}/Decode[{r.choice(('-100 1100', '0 1e30', '5 5'))} 0 900 0 1 0 1 0 1]", bytes(d))})
        else:
            datos = pagina(c, comprime=lambda x: ("/Filter/FlateDecode" if que == 0 else "", bytes(d)))
        try:
            rc = dibuja(datos, 200, p.UB, 60)[0]
        except subprocess.TimeoutExpired:
            rc = -999
        except (ValueError, IndexError):
            rc = -998
        if rc not in (0, 1):
            bien = False
            f = os.path.join(p.AQUI, "salida", f"cae_g{s}_{i}.pdf")
            open(f, "wb").write(datos)
            print("MAL roto", s, i, hex(rc & 0xffffffff), f)
    print("roto", s, "bien" if bien else "MAL")
    return bien


if __name__ == "__main__":
    que, base = sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 1
    res = [globals()["prueba_" + que](s) for s in range(base, base + ({"flate": 1, "tubo": 2}.get(que, 6)))]
    print(f"{que}: {len(res)} pruebas, {res.count(False)} mal")
    sys.exit(False in res)
