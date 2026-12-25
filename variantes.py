"""Los monstruos con un cambio corriente cada uno: que un atajo no se caiga porque lo mismo venga envuelto de otra manera.

    python variantes.py [opciones] [monstruo...]         p. ej.  python variantes.py malla ovillo --solo form,suave
      --corta          la tanda corta: monstruos pequenos y las variantes que mas se han caido (unos dos minutos)
      --solo A,B       solo esas variantes            --exe RUTA      otro lector con el protocolo de la arena
      --semilla S      por defecto 9101               --lado N        pixeles (1008)
      --limite S       segundos por dibujo (20)       --guarda        deja los PDF y los dibujos en salida/variantes

Cada variante se compara con el mismo monstruo sin tocar: el tiempo, y el dibujo que tiene que salir (el mismo, el mismo
girado, mezclado con blanco...). LENTA: mas de 5 veces el tiempo y mas de 0,25 s. MAL: se aleja mas de lo que cabe esperar
de volver a muestrear. ARENA, como en pruebas.py. Los monstruos se hacen a tamano reducido y se guardan en VARIANTES.
"""
import argparse
import json
import math
import os
import re
import subprocess
import sys
import zlib

import numpy as np

import pruebas as p

CARPETA = os.environ.get("VARIANTES", os.path.join(p.AQUI, "salida", "variantes"))
TAMANOS = {"abismo": ["--niveles", "8"], "gigapixel": ["--lado", "6000"], "malla": ["--rejilla", "900"],
           "ovillo": ["--agujas", "60000"], "helipuerto": ["--paso", "40"]}
TODOS = ["fractal", "abismo", "gigapixel", "malla", "babel", "oraculo", "firmamento", "enigma", "guiones", "ovillo", "cebolla",
         "helipuerto"]
# Lo que no se puede comparar con el dibujo sin tocar: el Enigma es ruido pixel a pixel, y un patron no se mueve con cm
SIN_RESPUESTA = {("enigma", "form_girado"), ("enigma", "form_medio"), ("enigma", "inclinada"), ("enigma", "todo_junto"),
                 ("babel", "inclinada")}
# Lo que se sabe que sigue siendo lento: se dice, pero no cuenta
CONOCIDAS = {("cebolla", "suave"), ("cebolla", "fusion_suelta"), ("helipuerto", "fusion_suelta")}
CORTA = ["fractal", "abismo", "oraculo", "firmamento", "guiones", "ovillo", "cebolla"]
BLANCOS = b" \t\r\n\f\0"
FIN = BLANCOS + b"()<>[]{}/%"


# --- leer y escribir PDF: lo justo para los que hace la arena (tabla de referencias corriente) --------------------

class Nombre(bytes):
    pass


class Ref(int):
    pass


def salta(b, i):
    while True:
        while b[i] in BLANCOS:
            i += 1
        if b[i] != 37:
            return i
        while b[i] not in b"\r\n":
            i += 1


def valor(b, i):
    i = salta(b, i)
    if b[i:i + 2] == b"<<":
        d, i = {}, i + 2
        while True:
            i = salta(b, i)
            if b[i:i + 2] == b">>":
                return d, i + 2
            k, i = valor(b, i)
            d[k], i = valor(b, i)
    c = b[i:i + 1]
    if c == b"[":
        v, i = [], i + 1
        while True:
            i = salta(b, i)
            if b[i:i + 1] == b"]":
                return v, i + 1
            x, i = valor(b, i)
            v.append(x)
    if c == b"(":
        j, hondo = i + 1, 1
        while hondo:
            hondo += {40: 1, 41: -1}.get(b[j], 0)
            j += 2 if b[j] == 92 else 1
        return b[i:j], j
    if c == b"<":
        j = b.index(b">", i) + 1
        return b[i:j], j
    j = i + 1
    while j < len(b) and b[j] not in FIN:
        j += 1
    t = b[i:j]
    if c == b"/":
        return Nombre(t), j
    if t.isdigit():
        k = salta(b, j)
        n = k
        while b[n:n + 1].isdigit():
            n += 1
        if n > k:
            r = salta(b, n)
            if b[r:r + 1] == b"R" and b[r + 1] in FIN:
                return Ref(int(t)), r + 1
    return t, j


def escribe(v):
    if isinstance(v, dict):
        return b"<<" + b" ".join(k + b" " + escribe(x) for k, x in v.items()) + b">>"
    if isinstance(v, (list, tuple)):
        return b"[" + b" ".join(escribe(x) for x in v) + b"]"
    if isinstance(v, Ref):
        return b"%d 0 R" % v
    if isinstance(v, bytes):
        return v
    return v.encode() if isinstance(v, str) else b"%.10g" % v


class Doc:
    def __init__(self, ruta):
        self.b = b = open(ruta, "rb").read()
        self.x = int(re.findall(rb"startxref\s+(\d+)", b[-200:])[-1])
        m = re.compile(rb"xref\s+0 (\d+)\s*\n").match(b, self.x)
        self.n, self.tabla = int(m[1]), m.end()
        self.nuevos = {}
        self.cola = valor(b, b.index(b"trailer", self.x) + 7)[0]
        self.num = self.obj(self.obj(self.cola[b"/Root"])[b"/Pages"])[b"/Kids"][0]
        self.pag = dict(self.obj(self.num))
        self.pag[b"/Resources"] = {k: dict(self.obj(v)) for k, v in self.obj(self.pag[b"/Resources"]).items()}
        self.rec = self.pag[b"/Resources"]
        c = self.pag[b"/Contents"]
        self.cont = b"\n".join(self.stream(r) for r in (c if isinstance(c, list) else [c]))
        self.caja = [float(v) for v in self.pag[b"/MediaBox"]]

    def sitio(self, n):
        return int(self.b[self.tabla + 20 * n:][:10])

    def obj(self, v):
        if not isinstance(v, Ref):
            return v
        return valor(self.b, re.compile(rb"\s*\d+\s+\d+\s+obj").match(self.b, self.sitio(v)).end())[0]

    def stream(self, n):
        d, i = valor(self.b, re.compile(rb"\s*\d+\s+\d+\s+obj").match(self.b, self.sitio(n)).end())
        i = salta(self.b, i) + 6
        i += 2 if self.b[i:i + 2] == b"\r\n" else 1
        s = self.b[i:i + int(self.obj(d[b"/Length"]))]
        if b"/Filter" in d:
            f = d[b"/Filter"]
            assert f == b"/FlateDecode" or f == [b"/FlateDecode"], f
            s = zlib.decompress(s)
        return s

    def alta(self, v, datos=None):
        n = Ref(self.n)
        self.n += 1
        self.nuevos[n] = (dict(v, **{}) if datos is not None else v, datos)
        return n

    def recurso(self, cat, nombre, v):
        self.rec.setdefault(cat, {})[nombre] = v

    def form(self, cont, matriz=None, grupo=None, recursos=None):
        d = {b"/Type": b"/XObject", b"/Subtype": b"/Form", b"/BBox": self.caja,
             b"/Resources": {k: dict(v) if isinstance(v, dict) else v for k, v in (recursos or self.rec).items()}}
        if matriz:
            d[b"/Matrix"] = list(matriz)
        if grupo is not None:
            d[b"/Group"] = {b"/S": b"/Transparency", b"/CS": b"/DeviceRGB", **grupo}
        return self.alta(d, cont)

    def guarda(self, ruta, trozos):
        self.pag[b"/Contents"] = [self.alta({}, t) for t in trozos]
        self.nuevos[self.num] = (self.pag, None)
        out, sitios, n = [], {}, len(self.b)
        for k, (v, datos) in self.nuevos.items():
            sitios[k] = n
            if datos is None:
                t = escribe(v)
            else:
                z = zlib.compress(datos, 1)
                t = escribe({**v, b"/Filter": b"/FlateDecode", b"/Length": len(z)}) + b"stream\n" + z + b"\nendstream"
            t = b"%d 0 obj\n" % k + t + b"\nendobj\n"
            out.append(t)
            n += len(t)
        x = b"xref\n" + b"".join(b"%d 1\n%010d 00000 n \n" % (k, s) for k, s in sorted(sitios.items()))
        x += b"trailer\n" + escribe({**self.cola, b"/Size": self.n, b"/Prev": self.x}) + b"\nstartxref\n%d\n%%%%EOF\n" % n
        with open(ruta, "wb") as f:
            f.write(self.b)
            f.writelines(out)
            f.write(x)


FICHA = re.compile(rb"%[^\r\n]*|\((?:[^()\\]|\\.)*\)|<<|>>|<[^<>]*>|/[^\s()<>\[\]{}/%]*|[\[\]]|[^\s()<>\[\]{}/%]+", re.S)


def cortes(c, donde):
    """Sitios entre dos operadores de pintar, uno por cada parte del contenido que se pide, fuera de textos y caminos."""
    res = []
    for q in donde:
        ini = int(len(c) * q)
        if ini > 200000:                       # desde un principio de linea, sin leer lo de antes
            ini = c.rfind(b"\n", 0, ini) + 1
            desde = ini
        else:
            desde, ini = 0, ini
        en_texto = False
        for m in FICHA.finditer(c, desde):
            t = m[0]
            en_texto = t == b"BT" or en_texto and t != b"ET"
            if m.end() >= ini and not en_texto and t in (b"f", b"f*", b"S", b"sh", b"Do", b"Q", b"B"):
                res.append(m.end())
                break
    return sorted(set(res))


# --- las variantes: cada una devuelve los trozos del contenido y como tiene que salir ------------------------------

def por(a, b):
    """Primero a y luego b, como en PDF."""
    return (a[0] * b[0] + a[1] * b[2], a[0] * b[1] + a[1] * b[3], a[2] * b[0] + a[3] * b[2], a[2] * b[1] + a[3] * b[3],
            a[4] * b[0] + a[5] * b[2] + b[4], a[4] * b[1] + a[5] * b[3] + b[5])


def centrada(d, m):
    cx, cy = (d.caja[0] + d.caja[2]) / 2, (d.caja[1] + d.caja[3]) / 2
    return por(por((1, 0, 0, 1, -cx, -cy), m), (1, 0, 0, 1, cx, cy))


def giro(g, e=1.0):
    c, s = math.cos(math.radians(g)) * e, math.sin(math.radians(g)) * e
    return c, s, -s, c, 0, 0


def en_form(d, matriz=None, grupo=None, antes=b"", cont=None):
    d.recurso(b"/XObject", b"/VaF", d.form(d.cont if cont is None else cont, matriz, grupo))
    return [b"q " + antes + b" /VaF Do Q"]


def ext(d, v):
    d.recurso(b"/ExtGState", b"/VaG", v)
    return b"/VaG gs"


def todo(d):
    x0, y0, x1, y1 = d.caja
    return b"%.10g %.10g %.10g %.10g re" % (x0, y0, x1 - x0, y1 - y0)


def igual(b, b2):
    return b, None


def movida(m, d):
    """El dibujo de la pagina llevado por m, de uno al doble de tamano, y donde se puede comparar."""
    def f(b, b2):
        h, w = b.shape[:2]
        x0, y0, x1, y1 = d.caja
        s = max(w, h) / max(x1 - x0, y1 - y0)
        det = m[0] * m[3] - m[1] * m[2]
        inv = (m[3] / det, -m[1] / det, -m[2] / det, m[0] / det)
        n, tot = 4, np.zeros((h, w, 3))
        fijo = np.ones((h, w), bool)
        for a in range(n):
            for c in range(n):
                X, Y = np.meshgrid(np.arange(w) + (a + .5) / n, np.arange(h) + (c + .5) / n)
                X, Y = X / s + x0 - m[4], y1 - Y / s - m[5]
                u = ((X * inv[0] + Y * inv[2]) - x0) * s * 2
                v = (y1 - (X * inv[1] + Y * inv[3])) * s * 2
                fuera = (u < 0) | (v < 0) | (u >= 2 * w) | (v >= 2 * h)
                i, j = np.clip(v, 0, 2 * h - 1).astype(int), np.clip(u, 0, 2 * w - 1).astype(int)
                t = b2[i, j].astype(float)
                t[fuera] = 255
                tot += t
        return tot / n / n, fijo
    return f


def v_form(d):
    return en_form(d), igual


def v_form_girado(d):
    m = centrada(d, giro(17, 0.8))
    return en_form(d, m), movida(m, d)


def v_form_medio(d):
    m = centrada(d, (0.5, 0, 0, 0.5, 0, 0))
    return en_form(d, m), movida(m, d)


def v_forms(d):                                 # tres formularios, uno dentro de otro
    for k in range(2):
        n = d.form(d.cont if k == 0 else b"q /VaH Do Q")
        d.rec[b"/XObject"] = {**d.rec.get(b"/XObject", {}), b"/VaH": n}
    return [b"/VaH Do"], igual


def v_grupo(d):
    return en_form(d, None, {}), igual


def v_grupo_aislado(d):
    return en_form(d, None, {b"/I": b"true"}), igual


def v_grupo_knockout(d):
    m = b"q " + d.cont + b" Q"
    d.recurso(b"/XObject", b"/VaK", d.form(m, None, {}))
    return en_form(d, None, {b"/K": b"true"}, cont=b"/VaK Do"), igual


def v_grupo_alfa(d):
    return en_form(d, None, {b"/I": b"true"}, ext(d, {b"/ca": 0.9})), lambda b, b2: (255 - 0.9 * (255 - b), None)


def v_grupo_fusion(d):
    t = np.array((0.8, 0.95, 1.0))
    return ([b"q 0.8 0.95 1 rg " + todo(d) + b" f Q"] + en_form(d, None, {b"/I": b"true"}, ext(d, {b"/BM": b"/Multiply"})),
            lambda b, b2: (b * t, None))


def luz(d, cont):
    """Una mascara suave de luminosidad con ese contenido."""
    m = d.form(cont, None, {b"/CS": b"/DeviceGray"}, {b"/Font": {}})
    return ext(d, {b"/SMask": {b"/S": b"/Luminosity", b"/G": m}})


def banda(d):
    """Blanca, salvo una banda gris a la izquierda."""
    x0, y0, x1, y1 = d.caja
    return b"1 g " + todo(d) + b" f 0.5 g %.10g %.10g %.10g %.10g re f" % (x0, y0, (x1 - x0) / 8, y1 - y0)


def sin_banda(b, b2):
    z = np.ones(b.shape[:2], bool)
    z[:, :b.shape[1] // 8 + 2] = False
    return b, z


def v_suave(d):                                 # cada cosa, con la mascara puesta
    return [b"q " + luz(d, banda(d)), d.cont, b"Q"], sin_banda


def v_suave_grupo(d):
    def f(b, b2):
        r = b.copy().astype(float)
        n = b.shape[1] / 8
        a = np.clip(np.arange(b.shape[1]) + 1 - n, 0, 1) * 0.5 + 0.5
        return 255 - (255 - r) * a[None, :, None], None
    return en_form(d, None, {b"/I": b"true"}, luz(d, banda(d))), f


def v_ca_suelta(d):
    return [b"q " + ext(d, {b"/ca": 0.9, b"/CA": 0.9}), d.cont, b"Q"], None


def v_fusion_suelta(d):                         # sobre blanco y con todo opaco no es facil de saber: solo el tiempo
    return [b"q " + ext(d, {b"/BM": b"/Multiply"}), d.cont, b"Q"], None


def v_dos_recortes(d):
    x0, y0, x1, y1 = d.caja
    w, h, cx, cy = x1 - x0, y1 - y0, (x0 + x1) / 2, (y0 + y1) / 2
    k = 0.5523 * 0.48
    pt = lambda *v: b" ".join(b"%.10g" % (cx + t * w if i % 2 == 0 else cy + t * h) for i, t in enumerate(v))
    r = 0.48
    curvo = (pt(r, 0) + b" m " + pt(r, k, k, r, 0, r) + b" c " + pt(-k, r, -r, k, -r, 0) + b" c " + pt(-r, -k, -k, -r, 0, -r)
             + b" c " + pt(k, -r, r, -k, r, 0) + b" c h W n ")
    c, s = math.cos(0.3), math.sin(0.3)
    q = [(a * c - b_ * s, a * s + b_ * c) for a, b_ in ((-.4, -.45), (.4, -.45), (.4, .45), (-.4, .45))]
    girado = pt(*q[0]) + b" m " + b" ".join(pt(*v) + b" l" for v in q[1:]) + b" h W n "

    def f(b, b2):
        h_, w_ = b.shape[:2]
        X, Y = np.meshgrid((np.arange(w_) + .5) / w_ - .5, .5 - (np.arange(h_) + .5) / h_)
        e = 2 / w_
        U, V = X * c + Y * s, -X * s + Y * c
        dentro = (np.hypot(X, Y) < r - e) & (abs(U) < .4 - e) & (abs(V) < .45 - e)
        fuera = (np.hypot(X, Y) > r + e) | (abs(U) > .4 + e) | (abs(V) > .45 + e)
        a = b.copy()
        a[fuera] = 255
        return a, dentro | fuera
    return [b"q " + curvo + girado, d.cont, b"Q"], f


def meter(d, que, donde=(0.5,)):
    t, j = [], 0
    for i in cortes(d.cont, donde):
        t += [d.cont[j:i], que]
        j = i
    return b"\n".join(t + [d.cont[j:]])


def poco(b, b2):                                # donde caiga no se sabe: que casi todo salga igual
    return b, "poco"


def v_figura_medio(d):
    return [meter(d, b"q 0.9 0.1 0.2 rg 3 0 0 3 400 400 cm 0 0 m 9 1 l 7 8 l 2 6 0 5 0 3 c h f Q")], poco


def v_texto_medio(d):
    d.recurso(b"/Font", b"/VaT", {b"/Type": b"/Font", b"/Subtype": b"/Type1", b"/BaseFont": b"/Helvetica"})
    return [meter(d, b"q 0 0.3 0.8 rg BT /VaT 12 Tf 300 500 Td (Hola) Tj ET Q")], poco


def v_inclinada(d):
    m = centrada(d, (0.8, 0.1, 0.25, 0.7, 0, 0))
    return [b"q %.10g %.10g %.10g %.10g %.10g %.10g cm" % m, d.cont, b"Q"], movida(m, d)


def v_rota(d):
    d.pag[b"/Rotate"] = 90
    return [d.cont], lambda b, b2: (np.rot90(b, -1), None)


def v_fondo(d):
    return [b"q 0.2 0.5 0.3 rg " + todo(d) + b" f Q q", d.cont, b"Q"], igual


def v_partido(d):
    t, j = [], 0
    for i in cortes(d.cont, [k / 12 for k in range(1, 12)]):
        t.append(d.cont[j:i])
        j = i
    return t + [d.cont[j:]], igual


def v_marcas(d):
    return [b"/Artifact BMC /P <</MCID 0>> BDC", meter(d, b"/Span <</MCID 1>> BDC /X MP EMC", [k / 40 for k in range(1, 40)]),
            b"EMC EMC"], igual


def v_color(d):                                 # los mismos colores, puestos con cs y sc
    n = rb"(?<![^\s])([-+.\d]+\s+[-+.\d]+\s+[-+.\d]+)\s+"
    c = re.sub(n + rb"rg(?=\s)", rb"/DeviceRGB cs \1 sc", d.cont)
    return [re.sub(n + rb"RG(?=\s)", rb"/DeviceRGB CS \1 SC", c)], igual


def v_perfil(d):                                # y con un perfil para los colores del dispositivo
    d.recurso(b"/ColorSpace", b"/DefaultRGB", [b"/CalRGB", {b"/WhitePoint": [0.9505, 1, 1.089]}])
    return [d.cont], None


def v_al_lado(d):
    x0, y0, x1, y1 = d.caja
    u = (x1 - x0) / 1000
    tes = d.alta({b"/Type": b"/Pattern", b"/PatternType": 1, b"/PaintType": 1, b"/TilingType": 1, b"/BBox": [0, 0, 6, 6],
                  b"/XStep": 6, b"/YStep": 6, b"/Resources": {}, b"/Matrix": [u, 0, 0, u, 0, 0]}, b"1 0 0 rg 0 0 3 3 re f")
    d.recurso(b"/Pattern", b"/VaP", tes)
    d.recurso(b"/Shading", b"/VaS", {b"/ShadingType": 2, b"/ColorSpace": b"/DeviceRGB", b"/Coords": [0, 0, 60, 0],
                                     b"/Function": {b"/FunctionType": 2, b"/N": 1, b"/Domain": [0, 1], b"/C0": [1, 0, 0],
                                                    b"/C1": [0, 0, 1]}})
    extra = (b"q %.10g 0 0 %.10g %.10g %.10g cm q 0 0 60 40 re W n /VaS sh Q /Pattern cs /VaP scn 70 0 50 40 re f Q"
             % (u, u, x0 + 5 * u, y0 + 5 * u))

    def f(b, b2):
        z = np.ones(b.shape[:2], bool)
        z[-int(b.shape[0] * .05):, :int(b.shape[1] * .13)] = False
        return b, z
    return [b"q", d.cont, b"Q", extra], f


def cuerpos(d):
    """(nombre, diccionario) del sombreado de tipo 1 que el contenido de la pagina pinta con sh, o nada."""
    for k, v in d.rec.get(b"/Shading", {}).items():
        v = d.obj(v)
        if v[b"/ShadingType"] == b"1" and re.search(re.escape(k) + rb"\s+sh\s", d.cont):
            return k, dict(v)
    return None, None


def v_sombra_patron(d):                         # rellenar la pagina con el sombreado como patron
    k, sh = cuerpos(d)
    if not k:
        return None
    d.recurso(b"/Pattern", b"/VaP", {b"/Type": b"/Pattern", b"/PatternType": 2, b"/Shading": sh})
    return [re.sub(re.escape(k) + rb"\s+sh(?=\s)", lambda m: b"/Pattern cs /VaP scn " + todo(d) + b" f", d.cont)], igual


def v_sombra_rara(d):                           # con /BBox, una funcion por color y otro espacio
    k, sh = cuerpos(d)
    if not k:
        return None
    x0, y0, x1, y1 = d.caja
    f = d.stream(sh[b"/Function"])
    fd = d.obj(sh[b"/Function"])
    c, q = f[f.index(b"{") + 1:f.rindex(b"}")], lambda t: d.alta(
        {b"/FunctionType": 4, b"/Domain": fd[b"/Domain"], b"/Range": [0, 1]}, b"{" + c + t + b"}")
    sh[b"/Function"] = [q(b" pop pop"), q(b" pop exch pop"), q(b" exch pop exch pop")]
    sh[b"/BBox"] = [x0, y0, x1, y1]
    d.rec[b"/Shading"] = {**d.rec[b"/Shading"], k: sh}
    return [d.cont], igual


def v_sombra_cmyk(d):
    k, sh = cuerpos(d)
    if not k:
        return None
    f = d.stream(sh[b"/Function"])
    sh[b"/Function"] = d.alta({b"/FunctionType": 4, b"/Domain": d.obj(sh[b"/Function"])[b"/Domain"], b"/Range": [0, 1] * 4},
                              b"{" + f[f.index(b"{") + 1:f.rindex(b"}")] + b" 0}")
    sh[b"/ColorSpace"] = b"/DeviceCMYK"
    d.rec[b"/Shading"] = {**d.rec[b"/Shading"], k: sh}
    return [d.cont], None


def v_todo_junto(d):                            # recorte, grupo aislado, formulario girado y marcas
    m = centrada(d, giro(-8, 0.85))
    x0, y0, x1, y1 = d.caja
    t = en_form(d, m, {b"/I": b"true"}, cont=b"/Artifact BMC q " + d.cont + b" Q EMC")[0]
    k = (x1 - x0) / 30
    rec = b"%.10g %.10g m %.10g %.10g l %.10g %.10g l %.10g %.10g l h W* n " % (x0 + k, y0, x1, y0 + k, x1 - k, y1, x0, y1 - k)
    g = movida(m, d)

    def f(b, b2):
        a, _ = g(b, b2)
        z = np.ones(b.shape[:2], bool)
        n = b.shape[0] // 28
        z[:n] = z[-n:] = False
        z[:, :n] = z[:, -n:] = False
        return a, z
    return [b"q " + rec + t + b" Q"], f


VARIANTES = {k[2:]: v for k, v in list(globals().items()) if k.startswith("v_")}
CORTAS = ["form_girado", "suave", "ca_suelta", "fusion_suelta", "dos_recortes", "inclinada", "sombra_patron", "todo_junto"]


# --- medir ----------------------------------------------------------------------------------------------------

def dibuja(exe, pdf, lado, pre, limite):
    sal = pre + "_p1.ppm"
    if os.path.exists(sal):
        os.remove(sal)
    try:
        r = subprocess.run([exe, pdf, str(lado), pre, "1"], capture_output=True, timeout=limite)
    except subprocess.TimeoutExpired:
        return None, f"no acaba en {limite} s"
    s, err = None, f"rc {r.returncode & 0xffffffff:x}"
    for l in r.stdout.decode("latin1").splitlines():
        try:
            d = json.loads(l)
        except ValueError:
            continue
        s = d.get("s", s) if d.get("paso") == "pagina" else s
        err = d.get("error", err)
    return (s, p.ppm(sal)) if os.path.exists(sal) and s is not None else (None, err)


def monstruo(m, s, carpeta):
    f = os.path.join(carpeta, f"{m}_{s}.pdf")
    if not os.path.exists(f):
        d = os.path.join(carpeta, f"hace_{m}_{s}")
        for _ in range(4):                      # dos a la vez se pisan los apuntes de la arena
            if subprocess.run([sys.executable, os.path.join(p.ARENA, "generar.py"), m, "--semilla", str(s), "--out", d,
                               *TAMANOS.get(m, [])], capture_output=True).returncode == 0:
                break
        os.replace(os.path.join(d, f"singularidad_{m}.pdf"), f)
        os.rmdir(d)
    return f


def compara(img, espera, base, base2, tope):
    """(texto, si esta mal)"""
    if espera is None:
        return "     -", False
    ref, zona = espera(base, base2)
    if img.shape != ref.shape:
        return f"tamano {img.shape}", True
    d = np.abs(img - ref).max(2)
    if isinstance(zona, str):
        v = 100 * (d > 8).mean()
        return f"{v:5.1f}%", v > 3
    v = d[zona].mean() if zona is not None else d.mean()
    return f"{v:6.2f}", v > tope


if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("monstruos", nargs="*")
    a.add_argument("--corta", action="store_true")
    a.add_argument("--solo", default="")
    a.add_argument("--exe", default=p.EXE)
    a.add_argument("--semilla", type=int, default=9101)
    a.add_argument("--lado", type=int, default=1008)
    a.add_argument("--limite", type=float, default=20)
    a.add_argument("--guarda", action="store_true")
    a = a.parse_args()
    os.makedirs(CARPETA, exist_ok=True)
    tmp = CARPETA if a.guarda else p.TMP
    cuales = a.solo.split(",") if a.solo else CORTAS if a.corta else list(VARIANTES)
    total = mal = lentas = 0
    for m in a.monstruos or (CORTA if a.corta else TODOS):
        f = monstruo(m, a.semilla, CARPETA)
        veces = [dibuja(a.exe, f, a.lado, os.path.join(tmp, "base"), a.limite) for _ in range(3)]
        base = veces[0][1]
        if veces[0][0] is None:
            print(f"{m:<11} sin cambios: {base}", flush=True)
            mal += 1
            continue
        t0 = min(v[0] for v in veces if v[0] is not None)
        _, base2 = dibuja(a.exe, f, 2 * a.lado, os.path.join(tmp, "base2"), 4 * a.limite)
        print(f"{m:<11} sin cambios {t0:.3f} s", flush=True)
        for v in cuales:
            d = Doc(f)
            r = VARIANTES[v](d)
            if r is None:                       # en ese monstruo no hay donde hacerlo
                continue
            trozos, espera = r
            if (m, v) in SIN_RESPUESTA:
                espera = None
            g = os.path.join(tmp, f"{m}_{v}.pdf" if a.guarda else "v.pdf")
            d.guarda(g, trozos)
            pre = g[:-4]
            t, img = dibuja(a.exe, g, a.lado, pre, a.limite)
            if t is not None and t > max(5 * t0, 0.25):           # el ordenador puede estar ocupado: se repite
                t = min(t, dibuja(a.exe, g, a.lado, pre, a.limite)[0] or t)
            total += 1
            if t is None:
                mal += (m, v) not in CONOCIDAS
                print(f"   {v:<16} {'SE SABE' if (m, v) in CONOCIDAS else 'MAL'}: {img}", flush=True)
                continue
            txt, malo = compara(img, espera, base, base2, 6 if "movida" in getattr(espera, "__qualname__", "") or v == "todo_junto"
                                else 1)
            lenta = t > max(5 * t0, 0.25)
            mal += malo
            lentas += lenta and (m, v) not in CONOCIDAS
            print(f"   {v:<16} {t:7.3f} s  x{t / t0:5.1f}  dif {txt}{'  LENTA' if lenta else ''}{'  MAL' if malo else ''}",
                  flush=True)
    print(f"variantes: {total} dibujos, {mal} mal, {lentas} lentas", flush=True)
    sys.exit(bool(mal + lentas > 0))
