"""Pruebas de Fiuu-Boom: python pruebas.py semillas|funciones|forma|roto [SEMILLA]

Necesitan numpy y un clon de https://github.com/devruso-php-caca/pdf-arena en la carpeta ARENA (variable de entorno;
por defecto, ./pdf-arena), de donde salen el generador y las respuestas calculadas.
"""
import math
import os
import random
import subprocess
import sys
import tempfile
import zlib
from concurrent.futures import ThreadPoolExecutor

import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
ARENA = os.path.abspath(os.environ.get("ARENA", os.path.join(AQUI, "pdf-arena")))
sys.path[:0] = [ARENA, os.path.join(ARENA, "medir")]
SUF = ".exe" if os.name == "nt" else ""

EXE = os.path.join(AQUI, "bin", "fiuuboom" + SUF)
UB = os.path.join(AQUI, "bin", "fiuuboom_ub" + SUF)
TMP = tempfile.mkdtemp(prefix="fiuu_")


def ppm(ruta):
    d = open(ruta, "rb").read()
    campos, i = [], 0
    while len(campos) < 4:
        while d[i:i + 1].isspace():
            i += 1
        j = i
        while not d[j:j + 1].isspace():
            j += 1
        campos.append(d[i:j])
        i = j
    w, h = int(campos[1]), int(campos[2])
    return np.frombuffer(d, np.uint8, w * h * 3, i + 1).reshape(h, w, 3).astype(int)


def genera(semilla, rondas):
    """Escribe el Enigma de la arena con esa semilla y devuelve su ruta."""
    out = os.path.join(TMP, str(semilla))
    subprocess.run([sys.executable, os.path.join(ARENA, "generar.py"), "enigma", "--rondas", str(rondas), "--semilla",
                    str(semilla), "--out", out], capture_output=True, check=True)
    return os.path.join(out, "singularidad_enigma.pdf")


def dibuja(pdf, lado, exe=EXE, nombre="x", limite=60):
    pre = os.path.join(TMP, nombre)
    if os.path.exists(pre + "_p1.ppm"):
        os.remove(pre + "_p1.ppm")
    p = subprocess.run([exe, pdf, str(lado), pre, "1"], capture_output=True, timeout=limite)
    return p.returncode, p.stdout.decode("latin1"), ppm(pre + "_p1.ppm") if os.path.exists(pre + "_p1.ppm") else None


def pdf(fn, dom=(0, 40, 0, 40), rango="0 1 0 1 0 1", caja="0 0 40 40", extra="", cont="/S sh", color="/DeviceRGB",
        flate=True, roto=None, **k):
    objs = {1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1/MediaBox[%s]>>" % caja.encode(),
            3: b"<</Type/Page/Parent 2 0 R/Contents 4 0 R/Resources<</Shading<</S 5 0 R>>>>%s>>" % extra.encode(),
            4: b"<</Length %d>>stream\n%s\nendstream" % (len(cont), cont.encode()),
            5: b"<</ShadingType 1/ColorSpace %s/Domain[%.9g %.9g %.9g %.9g]/Function 6 0 R%s>>"
               % (color.encode(), *dom, k.get("sh", "").encode())}
    d = zlib.compress(fn.encode(), k.get("nivel", 6)) if flate else fn.encode()
    objs[6] = (b"<</FunctionType 4/Domain[%.9g %.9g %.9g %.9g]/Range[%s]/Length %d%s>>stream\n"
               % (*k.get("fdom", dom), rango.encode(), len(d), b"/Filter/FlateDecode" if flate else b"")
               + d + b"\nendstream")
    out, off = b"%PDF-1.7\n", {}
    for n, o in objs.items():
        off[n] = len(out) + (7 if roto == "offsets" else 0)
        out += b"%d 0 obj\n" % n + o + b"\nendobj\n"
    x = len(out)
    out += b"xref\n0 7\n0000000000 65535 f \n" + b"".join(b"%010d 00000 n \n" % off[i] for i in range(1, 7))
    out += b"trailer<</Size 7/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % (0 if roto == "startxref" else x)
    return out


class Fuera(Exception):
    pass


def evalua(prog, x, y):
    """Intérprete de referencia, escalar, escrito aparte del RPG."""
    st = [float(x), float(y)]

    def cabe(v):
        if isinstance(v, int) and not isinstance(v, bool) and not -2**31 <= v < 2**31:
            raise Fuera
        return v

    def corre(p):
        i = 0
        while i < len(p):
            t = p[i]
            i += 1
            if isinstance(t, list):
                if p[i] == "if":
                    i += 1
                    if st.pop():
                        corre(t)
                else:
                    otra = p[i]
                    i += 2
                    corre(t if st.pop() else otra)
                continue
            if isinstance(t, (int, float)):
                st.append(t)
                continue
            if t in ("dup", "exch", "pop", "index", "copy", "roll"):
                if t == "dup": st.append(st[-1])
                elif t == "exch": st[-1], st[-2] = st[-2], st[-1]
                elif t == "pop": st.pop()
                elif t == "index": st.append(st[-1 - st.pop()] if False else st[-2 - st[-1]]); del st[-2]
                elif t == "copy":
                    n = st.pop()
                    st.extend(st[len(st) - n:])
                else:
                    j, n = st.pop(), st.pop()
                    if n:
                        c = st[-n:]
                        j %= n
                        st[-n:] = c[-j:] + c[:-j] if j else c
                continue
            if t in UNA:
                st.append(cabe(UNA[t](st.pop())))
                continue
            b, a = st.pop(), st.pop()
            st.append(cabe(DOS[t](a, b)))
    corre(prog)
    return st


ent = lambda f: lambda v: v if isinstance(v, int) else float(f(v))
UNA = {"neg": lambda v: -v, "abs": abs, "cvi": lambda v: int(v), "cvr": float, "sqrt": lambda v: math.sqrt(max(v, 0)),
       "sin": lambda v: math.sin(math.radians(math.fmod(v, 360))), "cos": lambda v: math.cos(math.radians(math.fmod(v, 360))),
       "floor": ent(math.floor), "ceiling": ent(math.ceil), "truncate": ent(math.trunc),
       "round": ent(lambda v: math.floor(v + .5)), "not": lambda v: not v if isinstance(v, bool) else ~v}


def _mod(a, b):
    if b == 0:
        raise Fuera
    return int(math.fmod(a, b))


def _div(a, b):
    if b == 0:
        raise Fuera
    return a / b


def _shift(a, n):
    r = (a & 0xffffffff) << n if n >= 0 else (a & 0xffffffff) >> -n
    r &= 0xffffffff
    return r - 2**32 if r >= 2**31 else r


DOS = {"add": lambda a, b: a + b, "sub": lambda a, b: a - b, "mul": lambda a, b: a * b, "div": _div, "mod": _mod,
       "idiv": lambda a, b: int(_div(a, b)), "and": lambda a, b: a & b, "or": lambda a, b: a | b,
       "xor": lambda a, b: a ^ b, "lt": lambda a, b: a < b, "le": lambda a, b: a <= b, "gt": lambda a, b: a > b,
       "ge": lambda a, b: a >= b, "eq": lambda a, b: a == b, "ne": lambda a, b: a != b, "bitshift": _shift,
       "atan": lambda a, b: math.degrees(math.atan2(a, b)) % 360}


def texto(p):
    return "{ " + " ".join(texto(t) if isinstance(t, list) else str(t) for t in p) + " }"


def rondas(r):
    """Cadenas de rondas: unas que la ruta rápida acepta y otras que se le parecen y no debe tocar."""
    p = ["cvi", "exch", "cvi"] + r.choice([[], ["exch"], [2, -1, "roll"]])
    primo = r.choice([r.randint(2100, 4096), r.randint(2, 9000), 3331, 4096])
    masc = r.choice([4096, 4096, 1024, 65536, 256])
    n, corte = r.randint(8, 40), r.randint(0, 40)
    rara = r.randint(0, n * 2)
    for i in range(n):
        bina = i >= corte
        m = masc if bina else primo
        k, c, c2 = r.randrange(m), r.randrange(2, 5000), r.randrange(1, 9)
        f = r.choice([["dup", "dup", "mul", k, "add"], ["dup", c % m + 1, "mul", k, "add"],
                      ["dup", "dup", c2, "add", "mul", k, "add"], ["dup", 0, "index", "mul", k, "exch", "add"],
                      ["dup", "dup", "add", k, "add"], ["dup", "dup", c2, "mul", "exch", "dup", "mul", "add", k, "add"]])
        fin = r.choice([[m, "mod"], [m - 1, "and"], [m - 1, "exch", "and"]]) if bina and m & (m - 1) == 0 else [m, "mod"]
        op = r.choice(["add", "xor"]) if bina else "add"
        if i == rara:
            f, fin, op = r.choice([(["dup", 3, "mul", k, "sub"], fin, op), (f, [m + 17, "mod"], op), (f, fin, "xor"),
                                   (["dup", 7, "idiv", k, "add"], fin, op), (["dup", "dup", "mul", 3, "mul"], fin, op),
                                   (["dup", 1000, "gt", ["dup", 5, "mul"], [1, "index"], "ifelse"], fin, op)])
        p += f + r.choice([[3, -1, "roll"], [3, 2, "roll"]]) + [op] + fin
    return p + ["exch", 9000, "div", "exch", 9000, "div", 1, 2, "index", "sub"]


def azar(r, prof=0, pila=2):
    """Programa cualquiera; `pila` lleva la cuenta de lo que hay (solo reales y enteros)."""
    p, n = [], pila
    for _ in range(r.randint(3, 25)):
        o = r.choice(["num", "num", "dup", "exch", "index", "roll", "una", "dos", "dos", "if", "bits", "copy"])
        if o == "num":
            p.append(r.choice([r.randint(-20, 50), round(r.uniform(-3, 60), 3)]))
            n += 1
        elif n >= 1 and o == "dup":
            p.append("dup")
            n += 1
        elif n >= 1 and o == "index":
            p += [r.randrange(n), "index"]
            n += 1
        elif n >= 1 and o == "copy":
            k = r.randint(0, min(n, 3))
            p += [k, "copy"]
            n += k
        elif n >= 1 and o == "una":
            p.append(r.choice(["neg", "abs", "cvi", "cvr", "sqrt", "sin", "cos", "floor", "ceiling", "round", "truncate"]))
        elif n >= 2 and o == "exch":
            p.append("exch")
        elif n >= 2 and o == "roll":
            p += [r.randint(0, n), r.randint(-5, 5), "roll"]
        elif n >= 2 and o == "dos":
            p.append(r.choice(["add", "sub", "mul", "div", "atan"]))
            n -= 1
        elif n >= 2 and o == "bits":
            p += ["cvi", "exch", "cvi", "exch"] + r.choice([["and"], ["or"], ["xor"], ["mod"], ["idiv"],
                                                            [31, "and", "bitshift"]])
            n -= 1
        elif n >= 2 and prof < 3 and o == "if":
            a, na = azar(r, prof + 1, n - 1)
            b, nb = azar(r, prof + 1, n - 1)
            fin = min(na, nb)
            a += ["pop"] * (na - fin)
            b += ["pop"] * (nb - fin)
            p += [r.randint(0, 30), r.choice(["lt", "le", "gt", "ge", "eq", "ne"]), a, b, "ifelse"]
            n = fin
    return p, n


def ultimo_bit(prog, dom, L, j, k, color):
    """¿Sale ese color moviendo la coordenada 1 o 2 bits? Entonces el programa es así de sensible, no hay error."""
    x0 = dom[0] + (k + .5) * (dom[1] - dom[0]) / L
    y0 = dom[2] + (L - 1 - j + .5) * (dom[3] - dom[2]) / L
    for a in range(-2, 3):
        for b in range(-2, 3):
            try:
                v = evalua(prog, x0 + a * math.ulp(x0), y0 + b * math.ulp(y0))
            except (Fuera, OverflowError, ValueError):
                continue
            if all(abs(min(max(float(c), 0), 1) * 255 - d) <= 0.51 for c, d in zip(v, color)):
                return True
    return False


def prueba_funciones(sem):
    r = random.Random(sem)
    casos = mal = saltadas = 0
    for i in range(130):
        if i % 2:
            prog = rondas(r)
            dom = r.choice([(0, 1000, 0, 1000), (0, 4000, 0, 40), (0, 40, 0, 40), (0, 70000, 0, 9), (-5, 40, 0, 40)])
        else:
            prog, n = azar(r)
            prog += [0.5] * max(0, 3 - n) + ["pop"] * max(0, n - 3) + ["sin", "abs", 3, 1, "roll"] * 3
            # descuadrado: si x + y cae justo en un entero, el último bit del float decide el redondeo
            dom = (0.137, 40.219, 0.291, 40.533)
        L = 24
        w, h = dom[1] - dom[0], dom[3] - dom[2]
        cont = f"{40 / w!r} 0 0 {40 / h!r} {-dom[0] * 40 / w!r} {-dom[2] * 40 / h!r} cm /S sh"
        try:
            esp = np.zeros((L, L, 3))
            for j in range(L):
                for k in range(L):
                    v = evalua(prog, dom[0] + (k + .5) * w / L, dom[2] + (L - 1 - j + .5) * h / L)
                    assert len(v) == 3
                    esp[j, k] = [min(max(float(c), 0), 1) * 255 for c in v]
        except (Fuera, OverflowError, ValueError):
            saltadas += 1
            continue
        ruta = os.path.join(TMP, f"f{sem}.pdf")
        open(ruta, "wb").write(pdf(texto(prog), dom, cont=cont))
        for exe in (EXE, UB):
            rc, sal, img = dibuja(ruta, L, exe, f"f{sem}")
            casos += 1
            # 0,51: redondeo al byte
            peor = 999 if img is None else (np.abs(img - esp) > 0.51).any(axis=2).sum()
            if 0 < peor <= 6 and all(ultimo_bit(prog, dom, L, j, k, img[j, k])
                                     for j, k in zip(*np.where((np.abs(img - esp) > 0.51).any(axis=2)))):
                peor = 0
            if peor > 0:
                mal += 1
                print(f"MAL semilla {sem} caso {i} {os.path.basename(exe)}: {peor} píxeles, rc {rc}", sal[-120:].strip())
                open(os.path.join(AQUI, "salida", f"mal_{sem}_{i}.pdf"), "wb").write(open(ruta, "rb").read())
    return casos, mal, saltadas


def prueba_semillas(_):
    import generar as g
    import referencia as ref
    mal = n = 0
    trabajos = []
    for s in range(7001, 7041):
        rr = [40, 300, 2000][s % 3]
        trabajos.append((s, rr, genera(s, rr)))
    vistos = set()
    for s, rr, ruta in trabajos:
        prm = g.enigma_params(s, rr)
        vistos.add((prm["giro"], prm["espejo"]))
        esp = np.concatenate([ref.enigma_filas((0, 40, rr, s, 1008)), ref.enigma_filas((968, 1008, rr, s, 1008))])
        rc, sal, img = dibuja(ruta, 1008, nombre="s")
        n += 1
        if img is None or np.abs(np.concatenate([img[:40], img[968:]]) - esp * 255).max() > 0.51:
            mal += 1
            print("MAL semilla", s, rr, sal[-150:])
    print("orientaciones vistas:", len(vistos), "de 8")
    return n, mal, 0


def prueba_forma(_):
    """Estructura del PDF: tablas rotas, giros, sin comprimir, y cosas no soportadas que deben dar error."""
    f = "{ 40 div exch 40 div exch 0.25 }"
    n = mal = 0

    def igual(nombre, datos, giro=0):
        nonlocal n, mal
        n += 1
        ruta = os.path.join(TMP, "forma.pdf")
        open(ruta, "wb").write(datos)
        rc, sal, img = dibuja(ruta, 40, nombre="forma")
        c = (np.arange(40) + .5) / 40
        esp = np.stack([np.tile(c, (40, 1)), np.tile(c[::-1, None], (1, 40)), np.full((40, 40), .25)], 2) * 255
        esp = np.rot90(esp, -giro // 90)
        if img is None or np.abs(img - esp).max() > 0.51:
            mal += 1
            print("MAL", nombre, sal[-150:])

    def da_error(nombre, datos):
        nonlocal n, mal
        n += 1
        ruta = os.path.join(TMP, "forma.pdf")
        open(ruta, "wb").write(datos)
        rc, sal, img = dibuja(ruta, 40, nombre="forma")
        if rc != 1 or '"error"' not in sal:
            mal += 1
            print("MAL, debía dar error:", nombre, rc, sal[-150:])
    def parecida(cont):
        ruta = os.path.join(TMP, "forma.pdf")
        open(ruta, "wb").write(pdf(f, cont=cont))
        return dibuja(ruta, 40, nombre="forma")[2]
    igual("normal", pdf(f))
    igual("sin comprimir", pdf(f, flate=False))
    igual("flate sin comprimir", pdf(f, nivel=0))
    igual("offsets corridos", pdf(f, roto="offsets"))
    igual("startxref 0", pdf(f, roto="startxref"))
    igual("xref cortada", pdf(f)[:-150])
    igual("/Length falso", pdf(f).replace(b"/Range", b"/Length 3/Range"))
    igual("nombre con #", pdf(f).replace(b"/S 5 0 R", b"/#53 5 0 R"))
    igual("caja al revés", pdf(f, caja="40 40 0 0"))
    for g in (90, 180, 270, -90):
        igual(f"giro {g}", pdf(f, extra=f"/Rotate {g}"), g % 360)
    igual("q Q y neutros", pdf(f, cont="q 2 0 0 2 0 0 cm Q /Perceptual ri /X BMC /S sh EMC"))
    igual("comentarios", pdf("{ % hola } \n 40 div exch 40 div exch 0.25 }"))
    igual("operador desconocido", pdf(f, cont="zz /S sh 1 2 yy"))
    da_error("pila vacía", pdf("{ pop pop pop }"))
    da_error("dos salidas", pdf("{ }"))
    da_error("CMYK con 3 salidas", pdf(f, color="/DeviceCMYK"))
    igual("caja del sombreado", pdf(f, sh="/BBox[0 0 40 40]"))
    igual("alfa 1 por capas", pdf(f, cont="1 0 0 rg 0 0 40 40 re f /S sh"))
    da_error("operador PS falso", pdf("{ hola }"))
    da_error("llave sin cerrar", pdf("{ dup { 1 "))
    da_error("Flate roto", pdf(f).replace(b"x\x9c", b"x\x9d"))
    da_error("pila enorme", pdf("{" + " 1" * 300 + "}"))
    # pinturas en masa: un comentario tras cada una obliga a ir por el camino general, y tiene que salir lo mismo
    r = random.Random(7)
    for k, cab in enumerate(("1 J 1.7 w", "1 J 9 w 0 1 -1 0 40 0 cm", "2 J .8 w .8 .6 -.6 .8 9 -9 cm", "0 J 3 w 5 5 m 38 9 l 20 38 l h W n")):
        ops = []
        for _ in range((300, 12000)[k % 2]):
            x, y, u, v = (round(r.uniform(-4, 44), 3) for _ in range(4))
            c, d = round(x + r.uniform(-1, 1), 3), round(y + r.uniform(-1, 1), 3)
            ops.append(r.choice((f"{x} {y} m {x} {y} l S", f"{x} {y} m {c} {d} l S", f"{x} {y} .7 -.6 re f",
                                 f"{x} {y} m {c} {y} l {c} {d} l {x} {u / 40 + y} l h f") + (f"{x} {y} m {u} {v} l S",) * (k == 0)))
        cab += " .2 .6 .9 rg .2 .6 .9 RG "
        ims = [parecida(cab + s.join(ops)) for s in ("\n", " %\n")]
        n += 1
        # sin remate redondo, el general mide el área exacta (franjas) y en masa se muestrea a 16 líneas: hasta medio paso
        if ims[0] is None or ims[1] is None or np.abs(ims[0] - ims[1]).max() > (8 if k > 1 else 1):
            mal += 1
            print("MAL: en masa no sale lo mismo", cab)
    # lo mismo con miles de pinturas escritas igual (moldes), y bastantes para repartirlas entre hilos
    for cab in ("1 J 450 w .001 0 0 .001 0 0 cm", "1 J 38 w .006 0 0 .006 -3 2 cm 0 0 6000 6300 re W n",
                "2 J 90 w .002 .001 -.001 .002 9 -9 cm"):
        ops, filas = [], []
        for _ in range(500):
            x, y, d, e = r.randint(-900, 9000), r.randint(-900, 9000), r.choice((1, -1, 0)), r.choice((1, 900))
            f = r.choice(("{x} {y} m {x} {y} l S", "{x}. {y} m\n{x}.0 {y} l\nS", "{x} {y} m {u} {v} l S",
                          "{x} {y} 340 270 re f", "{x} {y} m {x} {v}.00 l {u} {v} l {u} {y} l h f", "{x} {y} m {u} {v} l {x} {v} l f"))
            filas.append([f.format(x=x + 12 * i, y=y, u=x + 12 * i + d * e, v=y + e) for i in range(r.choice((3, 40, 90)))])
        ops = sum(filas, [])
        cab += " .2 .6 .9 rg .2 .6 .9 RG "
        ims = [parecida(cab + s.join(ops)) for s in ("\n", " %\n")]
        n += 1
        if len("\n".join(ops)) < 530000 or ims[0] is None or ims[1] is None or np.abs(ims[0] - ims[1]).max() > 1:
            mal += 1
            print("MAL: en masa y con moldes no sale lo mismo", cab)
    # trazos de un tramo, guardados y pintados juntos, contra los mismos partidos en dos, que van por el camino general
    for k in range(12):
        uno, dos = [], []
        for _ in range((1, 40, 600)[k % 3]):
            if r.random() < 0.2:
                uno.append(r.choice(("q", "Q", "0 0 1 RG", ".9 .4 0 RG", "0 w", ".3 w", "2 w", "9 w", "0 J", "2 J", "[] 0 d",
                                     "[.0000001 .0000003] 0 d", ".9 .3 -.2 1.1 3 2 cm", "5 5 30 30 re W n", "9 9 5 5 re f",
                                     "0 0 m 20 20 l 30 0 l h W n")))
                dos.append(uno[-1])
                continue
            x, y, u, v = (r.uniform(-9, 49) for _ in range(4))
            u, v = r.choice(((u, v), (x, v), (u, y)))
            uno.append(f"{x:.5f} {y:.5f} m {u:.5f} {v:.5f} l S")
            dos.append(f"{x:.5f} {y:.5f} m {(x + u) / 2:.5f} {(y + v) / 2:.5f} l {u:.5f} {v:.5f} l S")
        ims = [parecida("\n".join(o)) for o in (uno, dos)]
        n += 1
        if ims[0] is None or ims[1] is None or np.abs(ims[0] - ims[1]).max() > 24 or np.abs(ims[0] - ims[1]).mean() > 1:
            mal += 1
            print("MAL: trazos juntos y sueltos", k)
    # dos trazos del mismo color que se tocan en mitad de un píxel lo tapan entero; si se pisan, cada uno lo suyo
    for nombre, ops, esp in (("se tocan", "0 G 3 w 0 10 m 40 10 l S 0 13 m 40 13 l S", 0),
                             ("se pisan", "0 G 3 w 0 10 m 40 10 l S 0 12.75 m 40 12.75 l S", 32),
                             ("otro color", "1 0 0 RG 3 w 0 10 m 40 10 l S 0 0 1 RG 0 13 m 40 13 l S", 64)):
        img = parecida(ops)
        n += 1
        if img is None or abs(int(img[28, 20, 1]) - esp) > 1:
            mal += 1
            print("MAL: trazos que", nombre, None if img is None else img[28, 20])
    for nombre, cont, esp in (
            ("guiones finísimos", "[1e-6 3e-6] 0 d 40 w 0 20 m 40 20 l S".replace("1e-6 3e-6", ".000001 .000003"), 191.25),
            ("con remate", "2 J [.000001 .000003] 0 d 40 w 0 20 m 40 20 l S", 0),
            ("patrón impar", "[.000001 .000003 .000002] .5 d 40 w 0 20 m 40 20 l S", 127.5)):
        img = parecida(cont)
        n += 1
        if img is None or np.abs(img - esp).max() > 1:
            mal += 1
            print("MAL:", nombre)
    img = parecida("[3 2] 1 d 40 w -1000000005 20 m 40 20 l S")      # casi todos los guiones, fuera de la página
    n += 1
    if img is None or np.abs(img[20, :, 0] - [0 if (x + 1) % 5 < 3 else 255 for x in range(40)]).max() > 1:
        mal += 1
        print("MAL: guiones que vienen de fuera")
    da_error("vacío", b"")
    da_error("no es PDF", b"hola" * 500)
    return n, mal, 0


def sin_comprimir(d):
    """El mismo PDF con los streams Flate abiertos. Los offsets quedan mal: el lector rehace la tabla."""
    import re
    out, i = b"", 0
    for m in re.finditer(rb"/Filter\s*/FlateDecode((?:(?!endobj).){0,400}?stream\r?\n)", d, re.S):
        if m.start() < i or b"Predictor" in m.group(1) or b"/ObjStm" in d[max(0, m.start() - 200):m.end()]:
            continue
        try:
            x = zlib.decompressobj().decompress(d[m.end():])
        except zlib.error:
            continue
        out += d[i:m.start()] + m.group(1) + x + b"\n"
        i = d.index(b"endstream", m.end())
    return out + d[i:]


def prueba_roto(sem):
    """Mutaciones al azar contra el binario con comprobaciones: puede dar error, nunca caerse ni colgarse."""
    r = random.Random(sem)
    bases = list(ENIGMAS) * 4 + CONFORMES
    bases += [pdf(texto(rondas(r)), (0, 1000, 0, 1000), flate=False) for _ in range(3)]
    bases += [pdf(texto(rondas(r)), (0, 1000, 0, 1000), cont="/S sh") for _ in range(2)]
    n = mal = 0
    for i in range(110):
        d = bytearray(r.choice(bases))
        for _ in range(r.choice([1, 1, 2, 5, 20])):
            k, q = r.randrange(6), r.randrange(max(1, len(d)))
            if len(d) < 50:
                break
            if k == 0: d[q] ^= 1 << r.randrange(8)
            elif k == 1: d[q] = r.randrange(256)
            elif k == 2: del d[q:q + r.randint(1, 40)]
            elif k == 3: d[q:q] = r.choice([b"99999999999999999999", b"-1", b"<<", b"[", b"(", b"}", b"{", b" 1 0 R", b"/Kids[2 0 R]"])
            elif k == 4: d = d[:max(20, q)]
            else:
                a = r.randrange(len(d))
                d[q:q + 30] = d[a:a + 30]
        ruta = os.path.join(TMP, f"r{sem}.pdf")
        open(ruta, "wb").write(d)
        n += 1
        try:
            rc = dibuja(ruta, 64, UB, f"r{sem}", 25)[0]
        except subprocess.TimeoutExpired:
            rc = "cuelgue"
        except (ValueError, IndexError):
            rc = "ppm roto"
        if rc not in (0, 1):
            mal += 1
            print("MAL", sem, i, rc if isinstance(rc, str) else hex(rc & 0xffffffff))
            open(os.path.join(AQUI, "salida", f"cae_{sem}_{i}.pdf"), "wb").write(d)
    return n, mal, 0


if __name__ == "__main__":
    que = sys.argv[1]
    base = int(sys.argv[2]) if len(sys.argv) > 2 else 1
    f = globals()["prueba_" + que]
    if que == "roto":
        ENIGMAS = [open(genera(s, 40), "rb").read() for s in (11, 22, 33)]
        out = os.path.join(TMP, "conf")
        subprocess.run([sys.executable, os.path.join(ARENA, "conforme.py"), "todos", "--semilla", "9", "--out", out],
                       capture_output=True, check=True)
        CONFORMES = [open(os.path.join(out, f), "rb").read() for f in sorted(os.listdir(out)) if f.endswith(".pdf")]
        # fuentes de verdad y sin comprimir, para que las mutaciones lleguen adentro
        reales = os.path.join(ARENA, "out", "reales", "pdfjs", "test", "pdfs")
        for r in ("issue3566", "bug1027533", "endchar", "text_clip_cff_cid", "issue11131_reduced", "issue4668"):
            if os.path.exists(os.path.join(reales, r + ".pdf")):
                CONFORMES += [sin_comprimir(open(os.path.join(reales, r + ".pdf"), "rb").read())] * 8
    lotes = range(base, base + (6 if que in ("funciones", "roto") else 1))
    with ThreadPoolExecutor(6) as ex:
        res = list(ex.map(f, lotes))
    n, mal, salt = map(sum, zip(*res))
    print(f"{que}: {n} pruebas, {mal} mal" + (f" ({salt} programas descartados por desbordar enteros o dividir por 0)" if salt else ""))
    sys.exit(mal > 0)
