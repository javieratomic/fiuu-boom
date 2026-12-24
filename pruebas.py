"""Pruebas de Fiuu-Boom: python pruebas.py semillas|funciones|bucles|forma|lectura|recortes|largos|roto|jbig2 [SEMILLA]

Necesitan numpy y un clon de https://github.com/devruso-php-caca/pdf-arena en la carpeta ARENA (variable de entorno;
por defecto, ./pdf-arena), de donde salen el generador y las respuestas calculadas.
"""
import base64
import math
import glob
import os
import re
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
    p = subprocess.Popen([exe, pdf, str(lado), pre, "1"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        sale, _ = p.communicate(timeout=limite)
    except subprocess.TimeoutExpired:
        if sys.platform == "darwin":       # donde se ha quedado parado cada hilo
            print(subprocess.run(["sample", str(p.pid), "1"], capture_output=True, text=True).stdout[:12000], flush=True)
        p.kill()
        p.communicate()
        raise
    return p.returncode, sale.decode("latin1"), ppm(pre + "_p1.ppm") if os.path.exists(pre + "_p1.ppm") else None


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
            if t == "\n":
                continue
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


def evalua_np(prog, x, y):
    """Lo mismo que evalua para todos los puntos a la vez y solo con reales. Las cuentas son las mismas, bit a bit."""
    st = [x, y]
    una = {"cvi": np.trunc, "neg": lambda a: -a, "abs": np.abs, "sqrt": lambda a: np.sqrt(np.maximum(a, 0)), "floor": np.floor, "not": lambda a: ~a,
           "sin": lambda a: np.sin(np.fmod(a, 360) * (math.pi / 180)), "cos": lambda a: np.cos(np.fmod(a, 360) * (math.pi / 180))}
    dos = {"add": np.add, "sub": np.subtract, "mul": np.multiply, "div": np.divide, "lt": np.less, "le": np.less_equal,
           "gt": np.greater, "ge": np.greater_equal, "eq": np.equal, "ne": np.not_equal, "mod": np.fmod,
           "xor": lambda a, b: (a.astype(np.int64) ^ b.astype(np.int64)).astype(float),
           "and": lambda a, b: (a.astype(np.int64) & b.astype(np.int64)).astype(float)}

    def corre(p):
        i = 0
        while i < len(p):
            t = p[i]
            i += 1
            if t == "\n":
                continue
            if isinstance(t, list):
                otra, i = ([], i + 1) if p[i] == "if" else (p[i], i + 2)
                c, antes = st.pop(), None
                antes = list(st)
                corre(t)
                si = list(st)
                st[:] = antes
                corre(otra)
                assert len(si) == len(st)
                st[:] = [a if a is b else np.where(c, a, b) for a, b in zip(si, st)]
                if not all(np.isfinite(a).all() for a in st):
                    raise Fuera
            elif isinstance(t, (int, float)):
                st.append(np.full(x.shape, float(t)))
            elif t in una:
                st.append(una[t](st.pop()))
            elif t in dos:
                b, a = st.pop(), st.pop()
                st.append(dos[t](a, b))
            elif t == "dup": st.append(st[-1])
            elif t == "exch": st[-1], st[-2] = st[-2], st[-1]
            elif t == "pop": st.pop()
            else:       # index, copy, roll: los numeros van delante y son constantes
                n = int(st.pop()[0])
                if t == "index": st.append(st[-1 - n])
                elif t == "copy": st.extend(st[len(st) - n:] if n else [])
                else:
                    j, n = n, int(st.pop()[0])
                    if n and j % n:
                        c, j = st[-n:], j % n
                        st[-n:] = c[-j:] + c[:-j]
    with np.errstate(all="ignore"):
        corre(prog)
    return st


def otra_forma(r, p):
    """El mismo paso escrito de otra manera."""
    q = []
    for t in p:
        if isinstance(t, list):
            q.append(otra_forma(r, t))
        elif t == "sub" and r.random() < .15:
            q += r.choice([["exch", "sub", "neg"], ["neg", "add"]])
        elif t in ("add", "mul") and r.random() < .1:
            q += ["exch", t]
        elif t == "lt" and r.random() < .3:
            q += r.choice([["exch", "gt"], ["ge", "not"]])
        elif t == 2 and r.random() < .1:
            q += [1, 1, "add"]
        else:
            q.append(t)
    return q


def paso_mapa(r):
    """Pila: cx cy n x y. Un mapa cuadratico o parecido, con su guarda y a veces una trampa."""
    k = r.choice([2, 2, 1.9, round(r.uniform(-2.2, 2.2), 2)])
    p = r.choice([[k, "mul"], [k, "mul", "abs"], ["abs", k, "mul"], [k, "mul", 0.01, "add"]])
    a = r.choice([[2, "copy", "mul"], [2, "copy", "abs", "mul"], [2, "copy", "abs", "exch", "abs", "mul"]])
    q = r.choice([["exch", "sub"], ["exch", "sub", "abs"], ["sub"], ["add", 0.5, "mul"]])
    dentro = a + p + [3, 1, "roll", "dup", "mul", "exch", "dup", "mul"] + q + [4, "index", "add", "exch", 3, "index", "add",
              3, -1, "roll", r.choice([1, 1, 2, -3, 0.5]), "add", 3, 1, "roll"]
    guarda = [2, "copy", "dup", "mul", "exch", "dup", "mul", "add", r.choice([4, 4, 3.5, 9])]
    f = r.randrange(4)
    if f == 0:
        paso = guarda + ["lt", dentro, "if"]
    elif f == 1:
        paso = guarda + ["le", dentro, "if"]
    elif f == 2:
        paso = guarda + ["gt", [], dentro, "ifelse"]
    else:
        paso = guarda + ["lt", dentro, [r.choice([0.25, 0.5]), "mul"], "ifelse"]       # al salirse, vuelve
    if r.random() < .4:
        g = r.randint(50, 20000)
        trampa = [2, "copy", g, "mul", "sin", "exch", g, "mul", "sin", "mul", r.choice([.85, .3, -.5]), r.choice(["gt", "lt", "ge"]),
                  ["exch", "pop", r.choice([100, 0.125]), "exch"], "if"]
        paso = paso + trampa if r.random() < .5 else trampa + paso
    return paso


def paso_libre(r):
    """Pila de cinco: cambia uno o dos huecos con cuentas al azar que no se disparan."""
    p = []
    for _ in range(r.randint(1, 2)):
        c = r.choice([round(r.uniform(-1.5, 1.5), 3), r.choice([-3, -2, -1, 1, 2, 3])])
        p += [r.randint(0, 4), "index", c, r.choice(["mul", "add", "sub"]), r.randint(0, 5), "index", r.choice(["add", "sub", "mul"])]
        p += r.choice([[], ["abs"], ["neg"], ["abs", "sqrt"], [3, "div"]])
        p += ["dup", "abs", r.choice([2, 5, 1.5]), r.choice(["gt", "ge"]), [r.choice([0.5, 0.375, -0.25]), "mul"], "if"]
        p += ["dup", "abs", 50, "gt", ["pop", 0.7], "if"]
        k = r.randint(0, 4)
        p += [k + 2, 1, "roll", k + 1, -1, "roll", "pop"]
    if r.random() < .5:
        p += [2, "index", r.randint(3, 60), "gt", ["dup", 0.5, "mul", "exch", "pop"], [r.choice(["dup", 1]), "pop"], "ifelse"]
    return p


def bucles(r):
    """Un programa con rachas de pasos repetidos: largas, cortas, alternadas y con alguno casi igual en medio."""
    p = [r.choice([0, 0, 5, 0.1]), 0, 0] if r.random() < .8 else [0, 1, "index", 3, "index"]
    for _ in range(r.randint(1, 3)):
        hace = r.choice([paso_mapa, paso_mapa, paso_libre])
        pasos = [hace(r) for _ in range(r.choice([1, 1, 1, 2, 3, 5]))]
        n = r.choice([r.randint(16, 40), r.randint(41, 300), r.randint(41, 300), r.randint(2, 15)])
        raro = r.randrange(n) if r.random() < .3 else -1
        for i in range(n):
            q = pasos[i % len(pasos)]
            if i == raro:
                q = hace(r)
            p += otra_forma(r, q) if r.random() < .3 else q
    # cx cy n x y -> tres colores: la parte fraccionaria no perdona ni un bit
    frac = ["abs", "dup", "floor", "sub"]
    return p + frac + ["exch"] + frac + ["exch", 3, -1, "roll", 0.013, "mul"] + frac + [5, -2, "roll", "pop", "pop"]


def mapas(r):
    """Un mapa cuadratico muchas vueltas, con su guarda y a veces una trampa, y una vuelta por renglon; la salida lee el
    estado entero o solo el contador. Es lo que hace ciclos.rpgle, y tambien lo que se le parece y no le vale."""
    k = r.choice([2, 2, 1.9, 2.08, round(r.uniform(0.3, 3), 2)])
    p = r.choice([[2, "copy", "mul", k, "mul"], [2, "copy", "mul", k, "mul", "abs"], [2, "copy", "abs", "mul", k, "mul"],
                  [2, "copy", "exch", "abs", "mul", k, "mul"], [2, "copy", "abs", "exch", "abs", "mul", k, "mul"]])
    q = r.choice([["exch", "sub"], ["exch", "sub", "abs"]])
    dentro = p + [3, 1, "roll", "dup", "mul", "exch", "dup", "mul"] + q + [4, "index", "add", "exch", 3, "index", "add",
                                                                          3, -1, "roll", r.choice([1, 1, 2, -1]), "add", 3, 1, "roll"]
    lim = r.choice([4, 4, 4, 9, 100, 3.2, 1])
    paso = [2, "copy", "dup", "mul", "exch", "dup", "mul", "add", lim] + r.choice([["lt", dentro, "if"], ["le", dentro, "if"],
                                                                               ["gt", [], dentro, "ifelse"]])
    g = r.randint(50, 30000)
    trampa = [2, "copy", g, "mul", "sin", "exch", r.choice([g, g // 2]), "mul", "sin", "mul"]
    trampa += r.choice([[r.choice([.85, .3]), "gt"], [-.7, "lt"]]) + [["exch", "pop", r.choice([100, 100, 0.125]), "exch"], "if"]
    prog = [0, r.choice([0, 0.1]), r.choice([0, 0, 0.2])]
    for con in r.choice([[0], [0], [0, 1], [1], [0, 2]]):
        una = [paso, paso + trampa, trampa + paso][con]
        formas = [una] + [otra_forma(r, una) for _ in range(r.choice([0, 3, 7]))]
        for _ in range(r.choice([r.randint(16, 80), r.randint(81, 500), r.randint(500, 2500)])):
            prog += r.choice(formas) + ["\n"]
    if r.random() < .5:
        frac = ["abs", "dup", "floor", "sub"]
        return prog + frac + ["exch"] + frac + ["exch", 3, -1, "roll", 0.013, "mul"] + frac + [5, -2, "roll", "pop", "pop"]
    color = [r.uniform(5, 50), "mul", "sin", 1, "add", 2, "div"]
    return prog + ["pop", "pop", 3, 1, "roll", "pop", "pop", "abs", "sqrt", "dup"] + color + ["exch", "dup"] + color + ["exch"] + color


def rondas_largas(r):
    """Rondas modulo un numero de 12 bits (casi siempre impar, a menudo primo) en rachas largas, a veces partidas por
    otro modulo, y rondas binarias detras."""
    p = ["cvi", "exch", "cvi"]
    m = r.randrange(2101, 4096, 2) if r.random() < .9 else r.randrange(2100, 4096)
    if r.random() < .7:
        m = r.choice([n for n in range(2100, 4096) if all(n % d for d in range(2, 64))])
    anula = r.random() < .05
    if anula:
        m = 2111
    for _ in range(r.randint(32, 220)):
        if r.random() < .01 and not anula:
            m = r.randrange(2101, 4096, 2)
        k = r.choice([0, 1, m - 1, r.randrange(m), r.randrange(m)])
        c = r.choice([1, 2, m - 1, r.randrange(1, m), r.randrange(1, m)])
        f = r.choice([["dup", "dup", "mul"], ["dup", "dup", "mul"], ["dup", c, "mul"], ["dup", "dup", r.randint(1, 5), "add", "mul"]
                      if r.random() < .05 else ["dup", c, "mul"]])
        if r.random() < .04:
            f = ["dup", "dup", r.randrange(1, 1000), "mul", "exch", "dup", "mul", "add"]
        p += f + [k, "add", 3, -1, "roll", "add", m, "mod"] + (["exch"] if r.random() < .06 else [])
    if anula:                   # p veces el mismo cuadrado se anula: la racha plegada tiene que cortarse
        p += ["dup", "dup", "mul", 7, "add", 3, -1, "roll", "add", m, "mod", "exch"] * r.choice([m - 1, m, m + 1])
        for _ in range(40):
            p += ["dup"] + r.choice([["dup"], [5]]) + ["mul", 1, "add", 3, -1, "roll", "add", m, "mod"]
    for _ in range(r.choice([0, 1, 2, 3, r.randint(4, 90)])):       # y detras, binarias de 12 bits
        k, c = r.choice([0, 4095, r.randrange(4096)]), r.randrange(4096)
        f = r.choice([["dup", "dup", "mul"], ["dup", c, "mul"]])
        if r.random() < .04:
            f = ["dup", "dup", r.randint(1, 9), "add", "mul"]
        p += f + [k, "add", 3, -1, "roll", r.choice(["add", "xor"])] + r.choice([[4096, "mod"], [4095, "and"]])
        p += ["exch"] if r.random() < .06 else []
    return p + ["exch", 4096, "div", "exch", 4096, "div", 0.5]


def prueba_bucles(sem):
    r = random.Random(sem)
    casos = mal = saltadas = 0
    for i in range(40):
        prog = mapas(r) if i % 4 == 1 else bucles(r)
        dom = r.choice([(-2, 1, -1.5, 1.5), (-0.8, 0.4, -0.6, 0.6), (-1.7, 0.9, 0.1, 2.3)])
        L = r.choice([40, 72, 100])
        if i % 8 == 7:
            prog, dom = rondas_largas(r), r.choice([(0, 1000, 0, 1000), (0, 3999, 0, 50), (0, 30001, 0, 2001)])
            L = 72                                       # con estos dominios, ningun punto cae cerca de un entero
        w, h = dom[1] - dom[0], dom[3] - dom[2]
        # la matriz del lector, invertida, no da exactamente x0 + (k + .5) * w / L: se redondea lejos de las fronteras
        x, y = np.meshgrid((np.arange(L) + .5) * (w / L) + dom[0], (L - np.arange(L) - .5) * (h / L) + dom[2])
        redondea = []
        if i % 8 != 7:
            x, y = np.floor(x * 1024 + 0.3717) / 1024, np.floor(y * 1024 + 0.3717) / 1024
            redondea = ["exch", 1024, "mul", 0.3717, "add", "floor", 1024, "div"] * 2
        x, y = x.ravel(), y.ravel()
        try:
            v = evalua_np(prog, x, y)
            assert len(v) == 3
            for k in r.sample(range(L * L), 3):          # y el interprete escalar da lo mismo
                e = evalua(prog, x[k], y[k])
                assert all(a == b[k] for a, b in zip(e, v)), (e, [b[k] for b in v])
        except (Fuera, OverflowError, ValueError):
            saltadas += 1
            continue
        esp = np.clip(np.stack(v, 1), 0, 1).reshape(L, L, 3) * 255
        cont = f"{40 / w!r} 0 0 {40 / h!r} {-dom[0] * 40 / w!r} {-dom[2] * 40 / h!r} cm /S sh"
        ruta = os.path.join(TMP, f"b{sem}.pdf")
        open(ruta, "wb").write(pdf(texto(redondea + prog), dom, cont=cont))
        for exe in (EXE, UB):
            rc, sal, img = dibuja(ruta, L, exe, f"b{sem}")
            casos += 1
            peor = 999 if img is None else (np.abs(img - esp) > 0.51).any(axis=2).sum()
            if peor > 0:
                mal += 1
                print(f"MAL semilla {sem} caso {i} {os.path.basename(exe)}: {peor} píxeles, rc {rc}", sal[-120:].strip())
                open(os.path.join(AQUI, "salida", f"mal_b{sem}_{i}.pdf"), "wb").write(open(ruta, "rb").read())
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


def sin_iniciar():
    """Cerrojos y avisos que se usan sin inicializar: en Windows y Linux da igual, y en macOS no cierran nada."""
    usados, puestos = set(), set()
    for f in glob.glob(os.path.join(AQUI, "rpg", "*.rpgle")):
        for m in re.finditer(r"(\w+)\(%addr\((\w+)\)(?: *: *%addr\((\w+)\))?", open(f, encoding="utf-8").read()):
            if m[1] in ("cierreInicia", "avisoInicia"):
                puestos.add(m[2].lower())
            elif m[1] in ("cierreEcha", "hiloEspera", "hiloAvisaTodos"):
                usados |= {x.lower() for x in m.groups()[1:] if x}
    return usados - puestos


def prueba_forma(_):
    """Estructura del PDF: tablas rotas, giros, sin comprimir, y cosas no soportadas que deben dar error."""
    f = "{ 40 div exch 40 div exch 0.25 }"
    n = mal = 0
    if sin_iniciar():
        print("MAL cerrojos sin iniciar:", sin_iniciar())
        mal += 1
    n += 1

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


def pdf_objetos(*objs, trailer=b"", xref=True):
    """Un PDF con esos objetos (el 1 es el catálogo; un par es un diccionario con su stream). xref=False: sin tabla."""
    out, off = b"%PDF-1.7\n", []
    for n, o in enumerate(objs, 1):
        off.append(len(out))
        if isinstance(o, tuple):
            o = b"<</Length %d%s>>stream\n" % (len(o[1]), o[0]) + o[1] + b"\nendstream"
        out += b"%d 0 obj\n" % n + o + b"\nendobj\n"
    x = len(out)
    if xref:
        out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1) + b"".join(b"%010d 00000 n \n" % i for i in off)
    return out + b"trailer<</Size %d/Root 1 0 R%s>>\nstartxref\n%d\n%%%%EOF" % (len(objs) + 1, trailer, x if xref else 0)


# AES-256, revisión 6: la contraseña del usuario es otra, y la del dueño está vacía. El contenido pinta la página de rojo
CIFRADO = {
    "U": "86ee38b424ff0d58c8276b44617d34e5507726b9c1e3428e1867d1983f0f6c9594a065685d64c4980bb8d4544a8721a9",
    "UE": "e6008bc0a054bd6dad298cf9b07998f31ca891fa843c6980ab01dedb43678164",
    "O": "849616f5faa1681ad2921141316e36050e559712c125ffcc7017a812b1bd7d159a01ad219eb59cf6a15ef6f15a1d830b",
    "OE": "21f98338576a2b8a0a130bdbac524dbd90a886e8f58b63f994d76ec310c4f794"}
CIFRADO_CONT = "b7ce09d6bbc004e7175c643c7decb0b50d699bb0b9a848dd8546adf7f946e284bc0616e35607082149792f8bd6a7bed0"
# Brotli con palabras del diccionario, transformadas, contextos y distancias directas
BROTLI = ("G2MBoIyUq+VsQWVuo1SPPkZfXioyvyseaFFlB+zbXoB5kbw9iDjhdJvQdYxVmk9NhdYegGNENKc+KIwHgJar6htdy8/vCqZTv6zice9wvRmxhcLfZBV12"
          "qWiEx7SxA2BYd7rRSYBFc8D6rGb+Xgr3DEWIBm5yaoVQz8+b59T6QgqpkhVTQE=")
BROTLI_TEXTO = (
    "The quick brown fox jumps over the lazy dog. Information about the development of the world, the Government of the United "
    "States and the University of the North. Diccionario: tiempo, porque, siempre, mundo, pero. <div class=\"content\"><a "
    "href=\"http://www.example.com/\">Home Page</a></div> THE HISTORY OF THE CHURCH, international, что это такое. ").encode()


def prueba_lectura(sem):
    """Lo que han enseñado los PDF reales: cifrado, contenidos rotos, Brotli, máscaras de imagen, CMYK y rellenos sin área."""
    n = mal = 0
    r = random.Random(sem)
    ruta = os.path.join(TMP, "lectura.pdf")
    cat = [b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Kids[3 0 R]/Count 1/MediaBox[0 0 40 40]>>"]

    def mira(nombre, datos, esp, holgura=1, aviso=False, exe=EXE):
        """esp: color de toda la página, imagen entera o None si tiene que dar error."""
        nonlocal n, mal
        n += 1
        open(ruta, "wb").write(datos)
        rc, sal, img = dibuja(ruta, 40, exe, "lectura")
        if (img is None) != (esp is None) or ('"aviso"' in sal) != aviso \
                or (esp is not None and np.abs(img - np.array(esp)).max() > holgura):
            mal += 1
            print("MAL", nombre, rc, sal[-150:], None if img is None else img[20, 20])

    def pagina(cont, *mas, rec=b"", **k):
        return pdf_objetos(*cat, b"<</Type/Page/Parent 2 0 R/Contents 4 0 R/Resources<<%s>>>>" % rec,
                           cont if isinstance(cont, tuple) else (b"", cont), *mas, **k)

    rojo, blanco = (255, 0, 0), (255, 255, 255)

    def cifrado(que, xref):
        enc = b"<</Filter/Standard/V 5/R 6/Length 256/P -4/StmF/S/StrF/S/CF<</S<</CFM/AESV3/Length 32>>>>%s>>" % b"".join(
            b"/%s<%s>" % (k.encode(), que[k].encode()) for k in que)
        return pagina(bytes.fromhex(CIFRADO_CONT), enc, trailer=b"/Encrypt 5 0 R", xref=xref)
    mira("cifrado, dueño sin contraseña", cifrado(CIFRADO, True), rojo)
    mira("cifrado, sin tabla de referencias", cifrado(CIFRADO, False), rojo)
    mira("cifrado con las dos contraseñas", cifrado({**CIFRADO, "O": "00" * 48}, True), None)
    mira("cifrado con las dos contraseñas, sin tabla", cifrado({**CIFRADO, "O": "00" * 48}, False), None)
    # un contenido que no se descomprime no dibuja nada, y se dice; un trozo roto no se lleva a los demás
    z = zlib.compress(b"1 0 0 rg 0 0 40 40 re f")
    mira("contenido entero", pagina((b"/Filter/FlateDecode", z)), rojo)
    mira("contenido roto", pagina((b"/Filter/FlateDecode", b"\xb1\x59" + z[2:])), blanco, aviso=True)
    mira("un trozo roto de dos", pagina((b"/Filter/FlateDecode", b"\xb1\x59" + z[2:]), (b"", b"1 0 0 rg 0 0 40 40 re f")).replace(
        b"/Contents 4 0 R", b"/Contents[4 0 R 5 0 R]"), rojo, aviso=True)
    mira("formulario roto", pagina(b"1 0 0 rg 0 0 40 40 re f /F Do", (b"/Subtype/Form/BBox[0 0 9 9]/Filter/FlateDecode", b"nada")
                                   , rec=b"/XObject<</F 5 0 R>>"), rojo, aviso=True)
    # la /SMask de una imagen sustituye a la del estado gráfico (aquí, una que lo tapa todo)

    def imagen(mas):
        return pagina(b"/G gs 40 0 0 40 0 0 cm /I Do", (b"/Subtype/Image/Width 1/Height 1/ColorSpace/DeviceRGB/BitsPerComponent 8"
                      + mas, b"\xff\0\0"), (b"/Subtype/Image/Width 1/Height 1/ColorSpace/DeviceGray/BitsPerComponent 8", b"\xff"),
                      (b"/Subtype/Form/BBox[0 0 40 40]/Group<</S/Transparency/CS/DeviceGray>>", b"q Q"),
                      rec=b"/XObject<</I 5 0 R>>/ExtGState<</G<</SMask<</S/Luminosity/G 7 0 R>>>>>>")
    mira("imagen con su /SMask", imagen(b"/SMask 6 0 R"), rojo)
    mira("imagen sin /SMask", imagen(b""), blanco)
    # CMYK: los tonos medios, como los dibuja PDFium (la rejilla va de cuarto en cuarto)
    for cmyk, rgb in ((".75 0 0 0", (1, 189, 242)), (".25 0 0 0", (185, 229, 250)), ("0 0 0 .75", (99, 99, 102))):
        mira("CMYK " + cmyk, pagina(cmyk.encode() + b" k 0 0 40 40 re f"), rgb, 6)
    # lo que no tiene área no se ve, también en los caminos larguísimos que se reparten entre hilos
    mira("rellenos sin área", pagina(b"5 0 0 40 re f 0 9 40 0 re f 3 3 m 30 3 l f 2 2 30 0 re 8 8 0 9 re f*"), blanco)
    mira("rellenos sin área, muchos", pagina(b"\n".join(b"%d %d 0 30 re" % (i % 40, i % 7) for i in range(60000)) + b" f"), blanco)
    # Brotli, y estropeado contra el binario con comprobaciones
    b = base64.b64decode(BROTLI)
    lado = 40

    def brotli(d, w, h):
        return pagina(b"40 0 0 %.9f 0 0 cm /I Do" % (40 * h / w), (b"/Subtype/Image/Width %d/Height %d/ColorSpace/DeviceGray"
                      b"/BitsPerComponent 8/Filter/BrotliDecode" % (w, h), d), rec=b"/XObject<</I 5 0 R>>")
    t = BROTLI_TEXTO
    k = len(t) // lado
    esp = np.full((40, 40, 3), 255)
    esp[40 - k:] = np.frombuffer(t[:k * lado], np.uint8).reshape(k, lado)[:, :, None]
    mira("Brotli", brotli(b, lado, k), esp, 0)
    mira("Brotli de contenido", pagina((b"/Filter/BrotliDecode", b"p\x01\x10" + b"1 0 0 rg 0 0 40 40 re f " + b"\x03")), rojo)
    for i in range(150):
        d = bytearray(b)
        for _ in range(r.choice((0, 1, 1, 2, 5))):
            d[r.randrange(len(d) if i % 2 else 25)] = r.randrange(256)
        d = d[:r.choice((len(d), len(d), r.randrange(len(d))))]
        open(ruta, "wb").write(brotli(bytes(d), lado, k))
        n += 1
        try:
            rc = dibuja(ruta, 40, UB, "lectura", 25)[0]
        except subprocess.TimeoutExpired:
            rc = "cuelgue"
        if rc not in (0, 1):
            mal += 1
            print("MAL Brotli estropeado", i, rc)
            open(os.path.join(AQUI, "salida", f"cae_brotli_{sem}_{i}.pdf"), "wb").write(open(ruta, "rb").read())
    return n, mal, 0


def dentro(q, L, S, par):
    """Qué muestras (S x S por píxel, página de L x L) caen dentro del polígono q (en píxeles, con y hacia arriba)."""
    c = (np.arange(L * S) + 0.5) / S
    v = np.zeros((L * S, L * S + 1), int)
    for (x0, y0), (x1, y1) in zip(q, np.roll(q, -1, 0)):
        f = np.flatnonzero((c >= min(y0, y1)) & (c < max(y0, y1)))
        if len(f):
            k = np.searchsorted(c, x0 + (c[f] - y0) * (x1 - x0) / (y1 - y0))
            np.add.at(v, (f, k), 1 if y1 > y0 else -1)
    v = np.cumsum(v, 1)[::-1, :-1]
    return v % 2 != 0 if par else v != 0


def prueba_recortes(sem):
    """Series de recortes con rellenos de página entera y otras cosas entre medias, y rellenos de miles de aristas,
    contra una cuenta aparte por muestras."""
    n = mal = 0
    L = 48
    fmt = lambda q: " ".join(f"{x:.4f} {y:.4f} {'l' if i else 'm'}" for i, (x, y) in enumerate(q)) + " h "
    for i in range(40):
        r = random.Random(f"recortes:{sem}:{i}")
        denso, serie = i % 10 == 9, i % 2 == 0       # serie: solo recortes, rellenos enteros y cosas neutras
        S = 24 if denso else 16
        im = np.ones((L * S, L * S, 3), np.float32)
        viva, pila, t = np.ones((L * S, L * S), bool), [], []

        def poligono(fuera=0.0):
            k = r.choice((3, 4, 8, 16, 60))
            a, R = r.uniform(0, 7), r.uniform(20, 40)
            m = r.choice((1, 1, 2, 3)) if k > 4 else 1     # con m > 1 se cruza a sí mismo
            c = L / 2 + np.array([r.uniform(-4, 4), r.uniform(-4, 4)]) + fuera
            return np.round([c + R * (r.uniform(0.7, 1) if j % 2 else 1) * np.array([np.cos(b), np.sin(b)])
                             for j in range(k) for b in [a + j * m * 2 * math.pi / k]], 4)

        def pinta(q, par, col):
            im[viva & dentro(q, L, S, par)] = col
        if denso:
            q = np.round([[r.uniform(-5, L + 5), r.uniform(-5, L + 5)] for _ in range(6000)], 4)
            q[:, 0] = q[:, 0] * 0.03 + np.round(q[:, 0] / 6) * 6
            par = r.random() < 0.5
            pinta(q, par, (0, 0, 0))
            t.append(fmt(q) + ("f*" if par else "f"))
        for _ in range(0 if denso else r.choice((5, 12, 30, 60))):
            x = r.random() * (0.63 if serie else 1)
            col = [r.randrange(256) / 255 for _ in range(3)]
            rg = "%.5f %.5f %.5f rg " % tuple(col)
            if x < 0.55:
                q, par = poligono(), r.random() < 0.4
                viva = viva & dentro(q, L, S, par)
                t.append(fmt(q) + ("W* n" if par else "W n"))
            if x < 0.6 or x > 0.97:
                a, b = (0, L) if r.random() < 0.7 else (-7.5, L + 9)
                pinta(np.array([[a, a], [b, a], [b, b], [a, b]], float), False, col)
                t.append(rg + r.choice((f"{a} {a} {b - a} {b - a} re f", f"{a} {b} {b - a} {a - b} re f*",
                                        f"{a} {a} m {b} {a} l {b} {b} l {a} {b} l h f")))
            elif x < 0.63 and serie:
                t.append(r.choice(("q Q", "/A BMC EMC", "1 0 0 1 0 0 cm", "/DeviceRGB cs")))
            elif x < 0.63:
                q = poligono(r.uniform(-9, 9))
                pinta(q, False, col)
                t.append(rg + fmt(q) + "f")
            elif x < 0.7:
                t.append(r.choice(("q Q", "/A BMC EMC", "1 0 0 1 0 0 cm", "/DeviceRGB cs")))
            elif x < 0.8:
                pila.append(viva)
                t.append("q")
            elif x < 0.9 and pila:
                viva = pila.pop()
                t.append("Q")
            elif x < 0.92:
                a, b, c, d = r.randint(0, 9), r.randint(0, 9), r.randint(35, L), r.randint(35, L)
                viva = viva & dentro(np.array([[a, b], [c, b], [c, d], [a, d]], float), L, S, False)
                t.append(f"{a} {b} {c - a} {d - b} re W n")
        ruta = os.path.join(TMP, f"rec{sem}_{i}.pdf")
        open(ruta, "wb").write(pdf("{0 0 0}", caja=f"0 0 {L} {L}", cont="\n".join(t)))
        im = im.reshape(L, S, L, S, 3).transpose(0, 2, 1, 3, 4).reshape(L, L, S * S, 3)
        bien = im.mean(2) * 255
        # en los bordes, componer relleno a relleno no da lo mismo que muestra a muestra: solo cuenta lo de dentro
        liso = (im.max(2) == im.min(2)).all(2) if not denso else np.ones((L, L), bool)
        for exe in (EXE, UB):
            n += 1
            rc, sal, a = dibuja(ruta, L, exe, f"rec{sem}")
            dif = 999 if a is None else np.abs(a - bien)[liso].mean()
            if dif > (6 if denso else 0.6):
                mal += 1
                print("MAL", sem, i, os.path.basename(exe), f"{dif:.2f}", hex(rc & 0xffffffff), sal[-90:].strip())
                open(os.path.join(AQUI, "salida", f"recortes_{sem}_{i}.pdf"), "wb").write(open(ruta, "rb").read())
    return n, mal, 0


def un_hilo(orden):
    """Ejecuta el lector en un solo núcleo: sin reparto entre hilos, todo va por los caminos generales."""
    if hasattr(os, "sched_setaffinity"):
        return subprocess.run(["taskset", "-c", "0", *orden], capture_output=True, timeout=300)
    if os.name != "nt":
        return None                                  # macOS no deja elegir núcleos
    return subprocess.run(["cmd", "/c", "start", "/b", "/wait", "/affinity", "1", "", *orden], capture_output=True, timeout=300)


def prueba_largos(sem):
    """Caminos y series de recortes de cientos de KB, que se leen por trozos: tienen que salir igual con un hilo. Y miles
    de agujas más finas que un píxel (raFina), contra una cuenta por muestras."""
    n = mal = 0
    L = 200
    for i in range(9):
        r = random.Random(f"largos:{sem}:{i}")
        num = lambda x: r.choice(("%.4f", "%.3f", "%.1f", "%.0f", "%+.2f", "%012.5f", "%.17f") if r.random() < 0.001 else
                                 ("%.4f", "%.3f", "%.2f")) % x
        sep = lambda: r.choice((" ", " ", " ", "\n", "  ", "\r\n", "\t"))
        junta = lambda *a: "".join(x + sep() for x in a)
        raro = r.choice((0, 0, 0.0001, 0.001))       # cosas que paran a los hilos
        t = []
        if i % 3 < 2:                                 # un camino larguísimo
            x = y = 100.0
            for _ in range(r.choice((40000, 60000))):
                v = [num(c + r.uniform(-9, 9)) for c in (x, y, x, y, x, y)]
                x, y = min(max(x + r.uniform(-9, 9), -20), 220), min(max(y + r.uniform(-9, 9), -20), 220)
                k = r.random()
                fin = [num(x), num(y)]
                t.append(junta(*(fin + ["l"] if k < 0.8 else fin + ["m"] if k < 0.85 else v[:4] + fin + ["c"] if k < 0.9 else
                                 v[:2] + fin + ["v"] if k < 0.92 else v[:2] + fin + ["y"] if k < 0.94 else ["h"] if k < 0.97 else
                                 v[:2] + [num(r.uniform(-5, 5)), num(r.uniform(-5, 5)), "re"])))
                if r.random() < raro:
                    t.append(r.choice(("% l l 3 4 l\n", "(5 5 l 6 6 l) ", "l ", "1 2 l ", "/A 3 i ", "7 8 9 l ", "h h ")))
            t = ["0.2 0.4 0.6 rg 100 100 m\n"] + t + [r.choice(("f", "f*", "h f", "W n 0 0 200 200 re f"))]
        else:                                         # recortes seguidos
            for j in range(6000):
                k, R = r.choice((3, 4, 8, 20)), 140 - j / 100 + r.uniform(0, 6)
                a, m = r.uniform(0, 7), r.choice((1, 1, 1, 3)) if j % 50 == 0 else 1
                q = [(100 + R * (1.6 if k < 8 else 1) * math.cos(a + b * m * 2 * math.pi / k),
                      100 + R * (1.6 if k < 8 else 1) * math.sin(a + b * m * 2 * math.pi / k)) for b in range(k)]
                t.append(junta(*[z for b, p in enumerate(q) for z in (num(p[0]), num(p[1]), "l" if b else "m")], "h",
                               r.choice(("W", "W*")), "n"))
                c = [num(r.random()) for _ in range(3)]
                t.append(r.choice((junta(*c, "rg"), junta(*c, "rg"), junta("/DeviceRGB", "cs", *c, r.choice(("sc", "scn"))),
                                   junta(c[0], "g"), "", "q Q ", "/Span <</Lang (e>>s)>> BDC EMC ", "/A BMC ", "EMC ")))
                t.append(r.choice(("0 0 200 200 re f\n", "-5 -5 300 300 re f*\n", "0 0 m 200 0 l 200 200 l 0 200 l h f\n", "\n")))
                if r.random() < raro:
                    t.append(r.choice(("20 20 50 50 re f ", "q 1 0 0 1 2 0 cm Q ", "% 1 0 0 rg\n", "0 1 0 0 k ", "q ", "Q ", "0 0 1 RG ",
                                       "50 50 90 0 re S ")))
        ruta = os.path.join(TMP, f"largo{sem}_{i}.pdf")
        open(ruta, "wb").write(pdf("{0 0 0}", caja=f"0 0 {L} {L}", cont="".join(t)))
        pre = os.path.join(TMP, f"uno{sem}")
        p = un_hilo([EXE, ruta, str(L), pre, "1"])
        if p is None:
            break
        uno = ppm(pre + "_p1.ppm")
        for exe in (EXE, UB):
            n += 1
            rc, sal, a = dibuja(ruta, L, exe, f"largo{sem}")
            dif = 999 if a is None else np.abs(a - uno).max()
            if dif > 1:                               # el redondeo del último bit puede cambiar
                mal += 1
                print("MAL", sem, i, os.path.basename(exe), dif, hex(rc & 0xffffffff), sal[-90:].strip())
                open(os.path.join(AQUI, "salida", f"largo_{sem}_{i}.pdf"), "wb").write(open(ruta, "rb").read())
    L, S = 48, 24
    for i in range(10):
        r = np.random.default_rng((sem, i))
        N = 20000
        a, b = r.uniform(-6, L + 6, (N, 2)), r.uniform(-6, L + 6, (N, 2))
        ancho = 10 ** r.uniform(-3.5, -2 if i < 8 else 0, N)
        if i % 5 == 4:                                # casi todas iguales
            a, b = a[:1] + np.arange(N)[:, None] * 1e-3, b[:1] + np.arange(N)[:, None] * 7e-4
        b += np.where(abs(b - a) < 0.1, 0.2, 0)       # las verticales y horizontales se ven aunque no tengan anchura
        d = b - a
        nor = np.stack([-d[:, 1], d[:, 0]], 1) / np.maximum(np.hypot(*d.T), 1e-9)[:, None] * ancho[:, None]
        q = np.stack([a - nor, b, a + nor] if i % 2 else [a - nor, b - nor, b + nor, a + nor], 1)
        if i % 4 == 3:                                # con sentidos mezclados
            q[::7] = q[::7, ::-1]
        q = np.round(q, 4)
        par = i == 6
        v = np.zeros((L * S, L * S + 1), int)
        c = (np.arange(L * S) + 0.5) / S
        for j in range(q.shape[1]):
            p0, p1 = q[:, j], q[:, (j + 1) % q.shape[1]]
            for f, y in enumerate(c):
                z = (p0[:, 1] > y) != (p1[:, 1] > y)
                x = p0[z, 0] + (y - p0[z, 1]) * (p1[z, 0] - p0[z, 0]) / (p1[z, 1] - p0[z, 1])
                np.add.at(v[f], np.searchsorted(c, x), np.where(p1[z, 1] > p0[z, 1], 1, -1))
        v = np.cumsum(v, 1)[::-1, :-1]
        v = (v % 2 != 0 if par else v != 0).reshape(L, S, L, S).mean((1, 3))
        ruta = os.path.join(TMP, f"agujas{sem}_{i}.pdf")
        open(ruta, "wb").write(pdf("{0 0 0}", caja=f"0 0 {L} {L}", cont="\n".join(
            " ".join(f"{x:.4f} {y:.4f} {'l' if j else 'm'}" for j, (x, y) in enumerate(p)) for p in q) + (" f*" if par else " f")))
        for exe in (EXE, UB):
            n += 1
            rc, sal, im = dibuja(ruta, L, exe, f"largo{sem}")
            dif = 999 if im is None else np.abs(im[..., 0] - 255 * (1 - v)).mean()
            if dif > 7 or im is not None and any((dibuja(ruta, L, exe, f"largo{sem}")[2] != im).any() for _ in range(3)):
                mal += 1
                print("MAL agujas", sem, i, os.path.basename(exe), f"{dif:.2f}", hex(rc & 0xffffffff), sal[-90:].strip())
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
    bases += [pdf(texto(bucles(r)), (-2, 1, -1.5, 1.5), cont="/S sh", flate=False) for _ in range(12)]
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


def pdf_jbig2(datos, globales=None, w=399, h=400):
    """Una pagina de w x h puntos con una sola imagen JBIG2 que la llena."""
    st = lambda d, dic=b"": b"<</Length %d%s>>stream\n%s\nendstream" % (len(d), dic, d)
    objs = [b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Kids[3 0 R]/Count 1/MediaBox[0 0 %d %d]>>" % (w, h),
            b"<</Type/Page/Parent 2 0 R/Contents 4 0 R/Resources<</XObject<</I 5 0 R>>>>>>",
            st(b"%d 0 0 %d 0 0 cm /I Do" % (w, h)),
            st(datos, b"/Subtype/Image/Width %d/Height %d/ColorSpace/DeviceGray/BitsPerComponent 1/Filter/JBIG2Decode%s"
               % (w, h, b"/DecodeParms<</JBIG2Globals 6 0 R>>" if globales is not None else b""))]
    objs += [st(globales)] if globales is not None else []
    out, off = b"%PDF-1.7\n", []
    for n, o in enumerate(objs, 1):
        off.append(len(out))
        out += b"%d 0 obj\n%s\nendobj\n" % (n, o)
    x = len(out)
    out += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1) + b"".join(b"%010d 00000 n \n" % o for o in off)
    return out + b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % (len(objs) + 1, x)


def prueba_jbig2(sem):
    """Los flujos JBIG2 de la arena, uno a uno y pixel a pixel (solo en el primer lote); y estropeados, contra el
    binario con comprobaciones: puede dar error, nunca caerse ni colgarse."""
    r = random.Random(sem)
    carpeta = os.path.join(ARENA, "jbig2")
    lee = lambda n: open(os.path.join(carpeta, n), "rb").read()
    casos = []
    for f in sorted(os.listdir(carpeta)):
        if f.endswith(".jb2") and not f.endswith(".globales.jb2"):
            g = f[:-4] + ".globales.jb2"
            casos.append((f[:-4], lee(f), lee(g) if os.path.exists(os.path.join(carpeta, g)) else None))
    n = mal = 0
    ruta = os.path.join(TMP, f"j{sem}.pdf")
    if sem % 6 == 1:
        bits = np.frombuffer(lee("imagen.pbm").split(b"\n", 2)[2], np.uint8).reshape(400, -1)
        ref = 255 * (1 - np.unpackbits(bits, axis=1)[:, :399].astype(int))
        for nombre, d, g in casos:
            open(ruta, "wb").write(pdf_jbig2(d, g))
            for exe in (EXE, UB):
                n += 1
                rc, sal, img = dibuja(ruta, 400, exe, f"j{sem}")
                if img is None or img.shape[:2] != (400, 399) or (img[:, :, 0] != ref).any():
                    mal += 1
                    print("MAL", nombre, os.path.basename(exe), hex(rc & 0xffffffff),
                          sal.split('"error":')[-1].strip()[:80] if img is None else "otro dibujo")
    chicos = [c for c in casos if len(c[1]) < 30000]
    for i in range(400):
        nombre, d, g = r.choice(chicos if r.random() < .97 else casos)
        partes = [bytearray(d), None if g is None else bytearray(g)]
        for _ in range(r.choice([1, 1, 1, 2, 4, 12])):
            d = r.choice([p for p in partes if p])
            q, k = r.randrange(len(d)), r.randrange(8)
            if r.random() < .4:             # mas a menudo en las cabeceras, que es donde hacen dano
                q = min(q, r.randrange(90))
            if k < 2: d[q] ^= 1 << r.randrange(8)
            elif k == 2: d[q] = r.choice([0, 1, 127, 128, 255, r.randrange(256)])
            elif k == 3: d[q:q + 4] = r.choice([b"\xff\xff\xff\xff", b"\x7f\xff\xff\xff", b"\0\0\xff\xff", b"\0\0\0\0", b"\x80\0\0\0"])
            elif k == 4: del d[q:q + r.randint(1, 20)]
            elif k == 5: del d[max(20, q):]
            elif k == 6: d[q:q] = d[r.randrange(len(d)):][:r.randint(1, 60)]
            else: d[q:q] = bytes(r.randrange(256) for _ in range(r.randint(1, 8)))
            if not d:
                d += b"\0"
        w, h = r.choice([(399, 400)] * 6 + [(1, 1), (64, 1000), (5000, 7)])
        datos = pdf_jbig2(bytes(partes[0]), partes[1] and bytes(partes[1]), w, h)
        open(ruta, "wb").write(datos)
        n += 1
        try:
            rc = dibuja(ruta, 64, UB, f"j{sem}", 25)[0]
        except subprocess.TimeoutExpired:
            rc = "cuelgue"
        if rc not in (0, 1):
            mal += 1
            print("MAL", nombre, sem, i, rc if isinstance(rc, str) else hex(rc & 0xffffffff))
            open(os.path.join(AQUI, "salida", f"cae_jbig2_{sem}_{i}.pdf"), "wb").write(datos)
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
    lotes = range(base, base + (6 if que in ("funciones", "bucles", "roto", "jbig2") else 1))
    with ThreadPoolExecutor(int(os.environ.get("HILOS", 6))) as ex:
        res = list(ex.map(f, lotes))
    n, mal, salt = map(sum, zip(*res))
    print(f"{que}: {n} pruebas, {mal} mal" + (f" ({salt} programas descartados por desbordar enteros o dividir por 0)" if salt else ""))
    sys.exit(mal > 0)
