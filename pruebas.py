"""Pruebas de Fiuu-Boom: python pruebas.py semillas|funciones|bucles|forma|estado|lectura|recortes|patrones|largos|envueltos|papel|roto|jbig2 [SEMILLA]

Necesitan numpy y un clon de https://github.com/devruso-php-caca/pdf-arena en la carpeta ARENA (variable de entorno;
por defecto, ./pdf-arena), de donde salen el generador y las respuestas calculadas.
"""
import atexit
import base64
import math
import glob
import hashlib
import json
import os
import re
import random
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import zlib
from concurrent.futures import ProcessPoolExecutor, ThreadPoolExecutor

import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
ARENA = os.path.abspath(os.environ.get("ARENA", os.path.join(AQUI, "pdf-arena")))
sys.path[:0] = [ARENA, os.path.join(ARENA, "medir")]
SUF = ".exe" if os.name == "nt" else ""

EXE = os.path.join(AQUI, "bin", "fiuuboom" + SUF)
UB = os.path.join(AQUI, "bin", "fiuuboom_ub" + SUF)
TMP = tempfile.mkdtemp(prefix="fiuu_")
atexit.register(shutil.rmtree, TMP, ignore_errors=True)          # cada pasada deja cientos de MB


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
    """Escribe el Enigma de la arena con esa semilla y devuelve su ruta. Cuesta mucho mas que dibujarlo: se guardan, y se rehacen
    si cambia el generador."""
    h = hashlib.sha1()
    for f in sorted(glob.glob(os.path.join(ARENA, "*.py"))):
        h.update(open(f, "rb").read())
    casa = os.path.join(os.environ.get("ENIGMAS", os.path.join(AQUI, "salida")), "enigmas_" + h.hexdigest()[:12])
    fijo = os.path.join(casa, f"{semilla}_{rondas}.pdf")
    if not os.path.exists(fijo):
        os.makedirs(casa, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=casa) as out:
            subprocess.run([sys.executable, os.path.join(ARENA, "generar.py"), "enigma", "--rondas", str(rondas), "--semilla",
                            str(semilla), "--out", out], capture_output=True, check=True)
            os.replace(os.path.join(out, "singularidad_enigma.pdf"), fijo)
    return fijo


def dibuja(pdf, lado, exe=EXE, nombre="x", limite=60, pags=("1",)):
    pre = os.path.join(TMP, nombre)
    f = f"{pre}_p{pags[-1]}.ppm"
    if os.path.exists(f):
        os.remove(f)
    p = subprocess.Popen([exe, pdf, str(lado), pre, *pags], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
    try:
        sale, _ = p.communicate(timeout=limite)
    except subprocess.TimeoutExpired:
        if sys.platform == "darwin":       # donde se ha quedado parado cada hilo
            print(subprocess.run(["sample", str(p.pid), "1"], capture_output=True, text=True).stdout[:12000], flush=True)
        p.kill()
        p.communicate()
        raise
    return p.returncode, sale.decode("latin1"), ppm(f) if os.path.exists(f) else None


FIJA = os.name == "nt" or hasattr(os, "sched_setaffinity")       # macOS no deja elegir nucleos


def en_un_nucleo(orden):
    """La orden que ejecuta esa en un solo nucleo: sin reparto entre hilos, todo va por los caminos generales."""
    if os.name != "nt":
        return ["taskset", "-c", "0", *orden]
    fija = "import ctypes as c, subprocess, sys; c.windll.kernel32.SetProcessAffinityMask(c.c_void_p(-1), c.c_size_t(1)) or sys.exit(9); "
    return [sys.executable, "-c", fija + "sys.exit(subprocess.call(sys.argv[1:]))", *orden]


def ultima(exe, ruta, lado, pre, *pags, un_hilo=False, limite=60):
    """Dibuja esas paginas en un proceso y devuelve la ultima, o None si no sale o el lector acaba mal. Borra antes la que hubiera:
    si el lector se cae, no se puede tomar por buena la de otra orden."""
    f = f"{pre}_p{pags[-1]}.ppm"
    if os.path.exists(f):
        os.remove(f)
    orden = [exe, ruta, str(lado), pre, *pags]
    try:
        rc = subprocess.run(en_un_nucleo(orden) if un_hilo else orden, capture_output=True, timeout=limite).returncode
    except subprocess.TimeoutExpired:
        return None
    return ppm(f) if rc == 0 and os.path.exists(f) else None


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


def azar(r, prof=0, pila=2, vario=False):
    """Programa cualquiera; `pila` lleva la cuenta de lo que hay (solo reales y enteros). Con `vario`, además index, roll y
    copy con un número que sale del punto, y ramas que dejan pilas distintas: `pila` es lo que hay como mínimo."""
    p, n = [], pila
    for _ in range(r.randint(3, 25)):
        o = r.choice(["num", "num", "dup", "exch", "index", "roll", "una", "dos", "dos", "if", "bits", "copy"]
                     + ["vindex", "vroll", "vcopy"] * vario)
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
        elif n >= 1 and o == "vindex":
            p += ["dup", "abs", "cvi", n, "mod", "index"]
            n += 1
        elif n >= 1 and o == "vroll":
            p += ["dup", 3, "mul", "abs", "cvi", n + 1, "mod", 1, "index", 7, "mul", "cvi", 50, "mod", "roll"]
        elif n >= 1 and o == "vcopy" and r.random() < 0.4:
            p += ["dup", "abs", "cvi", min(n, 3) + 1, "mod", "copy"]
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
            a, na = azar(r, prof + 1, n - 1, vario)
            b, nb = azar(r, prof + 1, n - 1, vario)
            fin = min(na, nb)
            if not vario or r.random() < 0.7:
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
            if all(abs(min(max(float(c), 0), 1) * 255 - d) <= 0.51 for c, d in zip(v[-3:], color)):
                return True
    return False


def prueba_funciones(sem):
    r = random.Random(sem)
    casos = mal = saltadas = 0
    for i in range(190):
        if i >= 130:                    # cada punto, a su manera
            prog, n = azar(r, vario=True)
            prog += [0.5] * max(0, 3 - n) + ["sin", "abs", 3, 1, "roll"] * 3
            dom = (0.137, 40.219, 0.291, 40.533)
        elif i % 2:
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
                    assert len(v) == 3 or i >= 130 and 3 < len(v)
                    v = v[-3:]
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
    # una función que dobla el error en cada vuelta: el punto tiene que ser el mismo hasta el último bit
    for i in range(8):
        giro, L = i % 4 * 90, r.choice((40, 124, 126))
        x0, y0, w, h = r.randint(-90, 90) / 4, r.randint(-90, 90) / 4, *r.choice(((40, 40), (300, 210), (595, 842)))
        m = [round(r.uniform(-3, 3) * w, 10) for _ in range(4)]
        e, f = round(r.uniform(-9, 9) * w, 10), round(r.uniform(-9, 9) * w, 10)
        cruz = r.random() < 0.5             # derecha o echada, que se invierte sin sumas
        mat = (0, m[0], m[1], 0, e, f) if cruz else (m[0], 0, 0, m[1], e, f)
        prog = ["add", "sin", "abs"] + ["dup", 1, "exch", "sub", "mul", 3.99, "mul"] * 70 + ["dup", "dup"]
        ruta = os.path.join(TMP, f"f{sem}.pdf")
        open(ruta, "wb").write(pdf(texto(prog), (-1000, 1000, -1000, 1000), caja=f"{x0} {y0} {x0 + w} {y0 + h}", extra=f"/Rotate {giro}",
                                   sh="/Matrix[%s]" % " ".join(f"{v:.10f}" for v in mat)))
        for exe in (EXE, UB):
            rc, sal, img = dibuja(ruta, L, exe, f"f{sem}")
            casos += 1
            if img is None:
                mal += 1
                print(f"MAL semilla {sem} punto {i}: rc {rc}", sal[-120:].strip())
                continue
            v, u = (np.arange(n) + .5 for n in img.shape[:2])
            a, b = np.meshgrid(u * max(w, h) / L, v * max(w, h) / L)
            x, y = {0: (x0 + a, y0 + h - b), 90: (x0 + b, y0 + a), 180: (x0 + w - a, y0 + b), 270: (x0 + w - b, y0 + h - a)}[giro]
            x, y = (1 / m[0] * (y - f), 1 / m[1] * (x - e)) if cruz else (1 / m[0] * (x - e), 1 / m[1] * (y - f))
            z = np.abs(np.sin(np.radians(x + y)))
            for _ in range(70):
                z = z * (1 - z) * 3.99
            peor = (np.abs(img - z[..., None] * 255) > 0.51).any(axis=2).sum()
            if peor > img[..., 0].size // 10:       # el seno de cada biblioteca no siempre redondea igual
                mal += 1
                print(f"MAL semilla {sem} punto {i} {os.path.basename(exe)}: giro {giro}, {peor} píxeles de {img[..., 0].size}")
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


def cajas_de(t):
    """Donde caen las figuras sueltas de esa semilla. Colocarlas lleva segundos: se guardan al lado del Enigma."""
    import figuras
    s, ruta = t
    fijo = ruta[:-4] + ".json"
    if not os.path.exists(fijo):
        cajas = [[float(v) for v in f.caja()[:3]] for f in figuras.todas(s, "enigma", 1, None, 1008)] if figuras.con_figuras(s) else []
        with open(fijo + str(os.getpid()), "w") as f:
            json.dump(cajas, f)
        os.replace(fijo + str(os.getpid()), fijo)
    with open(fijo) as f:
        return json.load(f)


def prueba_semillas(_):
    import generar as g
    import referencia as ref
    mal = n = 0
    trabajos = [(s, [40, 300, 2000][s % 3]) for s in range(7001, 7041)]
    k = int(os.environ.get("HILOS", 6))
    with ThreadPoolExecutor(k) as ex, ProcessPoolExecutor(k) as pr:
        rutas = list(ex.map(lambda t: genera(*t), trabajos))         # antes que nada: generar.py apunta como es cada semilla, y la respuesta lo mira
        filas = list(pr.map(ref.enigma_filas, [(y, y + 40, rr, s, 1008) for s, rr in trabajos for y in (0, 968)]))
        cajas = list(pr.map(cajas_de, [(s, ruta) for (s, _), ruta in zip(trabajos, rutas)]))
    vistos = set()
    for i, (s, rr) in enumerate(trabajos):
        ruta = rutas[i]
        prm = g.enigma_params(s, rr)
        vistos.add((prm["giro"], prm["espejo"]))
        esp = np.concatenate(filas[2 * i:2 * i + 2])
        rc, sal, img = dibuja(ruta, 1008, nombre="s")
        n += 1
        if img is not None:                      # sin las figuras sueltas, que esta respuesta no lleva
            dif = np.abs(np.concatenate([img[:40], img[968:]]) - esp * 255)
            for caja in cajas[i]:
                x, y, q = (max(0, int(v)) for v in caja)
                for f0, f1, de in ((0, 40, 0), (968, 1008, 40)):
                    a, b = max(f0, y), min(f1, y + q)
                    if a < b:
                        dif[a - f0 + de:b - f0 + de, x:x + q] = 0
        if img is None or dif.max() > 0.51:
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

    def da_error(nombre, datos, blanco=True):
        nonlocal n, mal
        n += 1
        ruta = os.path.join(TMP, "forma.pdf")
        open(ruta, "wb").write(datos)
        rc, sal, img = dibuja(ruta, 40, nombre="forma")
        if not (rc == 1 and '"error"' in sal or rc == 0 and '"aviso"' in sal and img is not None and (img.min() == 255 or not blanco)):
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
        # (con triángulos al principio, ninguna cuenta como zona de puntos, que es lo que se prueba después)
        ops = ["100 100 m 400 500 l 100 500 l f"] * 60 + sum(filas, [])
        cab += " .2 .6 .9 rg .2 .6 .9 RG "
        ims = [parecida(cab + s.join(ops)) for s in ("\n", " %\n")]
        n += 1
        if len("\n".join(ops)) < 530000 or ims[0] is None or ims[1] is None or np.abs(ims[0] - ims[1]).max() > 1:
            mal += 1
            print("MAL: en masa y con moldes no sale lo mismo", cab)
    # zonas sembradas de puntos que se pisan, contra la unión exacta de los puntos; de un solo hilo y repartidas
    for k, (x0, y0, nx, ny) in enumerate(((103, 84, 240, 216), (55, 61, 200, 7), (55, 61, 12, 200))):
        for forma in ("{x} {y} m {x} {y} l S", "{x} {y} m {u} {y} l S", "{l} {b} 24 24 re f"):
            filas = [[forma.format(x=8 * i, y=8 * j, u=8 * i + 1, l=8 * i - 12, b=8 * j - 12) for i in range(x0, x0 + nx)]
                     for j in range(y0, y0 + ny)]
            r.shuffle(filas)
            ops = sum(filas, [])
            img = parecida("1 J 24 w .01 0 0 .01 0 0 cm 0 g 0 G " + "\n".join(ops))
            m = (np.arange(40 * 24) + .5) / 24 * 100        # muestras, en unidades
            dx = m - np.clip(np.round(m / 8), x0, x0 + nx - 1) * 8
            dy = m - np.clip(np.round(m / 8), y0, y0 + ny - 1) * 8
            if "re" in forma:
                tapa = (np.abs(dx) <= 12)[None] & (np.abs(dy) <= 12)[:, None]
            else:
                tapa = dx[None] ** 2 + dy[:, None] ** 2 <= 144
            esp = 255 * (1 - tapa.reshape(40, 24, 40, 24).mean((1, 3)))[::-1]
            n += 1
            e = None if img is None else np.abs(img[..., 0] - esp)
            # los primeros puntos van por el camino general, y tocan algún píxel del borde
            if e is None or (e > 16).sum() > 8 or e.mean() > 1:
                mal += 1
                print("MAL: zona de puntos", k, forma, None if e is None else ((e > 16).sum(), e.max(), e.mean()))
    # miles de grupos de puntos, cada uno de su color y repartido por toda la página: que no cueste una página cada uno
    ops = ["1 J .5 w"]
    for k in range(3000):
        ops.append("%.2f %.2f %.2f RG" % (r.random(), r.random(), r.random()))
        for i in range(40):
            x, y = r.randrange(5, 590), i * 15 + r.randrange(10)
            ops += [f"{x + .05 * j:.2f} {y} m {x + .05 * j:.2f} {y} l S" for j in range(8)]
    ruta = os.path.join(TMP, "grupos_puntos.pdf")
    open(ruta, "wb").write(varios({}, "\n".join(ops), "", "0 0 600 600"))
    n += 1
    try:
        img = dibuja(ruta, 1008, limite=9)[2]            # medio segundo; componiendo la página cada vez, más de doce
    except subprocess.TimeoutExpired:
        img = None
    if img is None:
        mal += 1
        print("MAL: grupos de puntos de muchos colores")
    # una curva partida en rectas no encoge
    for radio in (3, 9, 18):
        c = 0.5522847498 * radio
        img = parecida(f"0 g 1 0 0 1 20 20 cm {radio} 0 m {radio} {c} {c} {radio} 0 {radio} c {-c} {radio} {-radio} {c} {-radio} 0 c "
                       f"{-radio} {-c} {-c} {-radio} 0 {-radio} c {c} {-radio} {radio} {-c} {radio} 0 c f")
        n += 1
        area = None if img is None else (255 - img[..., 0]).sum() / 255
        if area is None or abs(area / (np.pi * radio * radio) - 1) > 0.02 / radio:
            mal += 1
            print("MAL: el área de un círculo de radio", radio, area)
    # un dominio echado cuyo borde pasa justo por centros de píxeles: son todos de dentro
    ruta = os.path.join(TMP, "forma_borde.pdf")
    open(ruta, "wb").write(pdf("{ pop pop 0 0 0 }", (0, 1, 0, 1), caja="0 0 612 792", sh="/Matrix[85 85 -85 85 515 382]"))
    img = dibuja(ruta, 1008, nombre="forma")[2]
    x, y = np.meshgrid((np.arange(779) * 2 + 1) * 11 - 515 * 28, 792 * 28 - (np.arange(1008) * 2 + 1) * 11 - 382 * 28)      # a 28 por punto
    u, v = x + y, y - x
    n += 1
    if img is None or ((img[..., 0] == 0) != ((u >= 0) & (u <= 170 * 28) & (v >= 0) & (v <= 170 * 28))).any():
        mal += 1
        print("MAL: el borde de un dominio por centros de píxeles")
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
        # la máscara se aplaza en unos y en otros no (depende de cuánto hay ya pintado): sin aplazar, cada trazo pasa por ella y en
        # el borde queda (1 - m)^n de lo de debajo en vez de 1 - m, que con tres trazos son 98 niveles
        tope = 120 if any("W n" in o for o in uno) else 24
        if ims[0] is None or ims[1] is None or np.abs(ims[0] - ims[1]).max() > tope or np.abs(ims[0] - ims[1]).mean() > 1:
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
    n2, mal2 = hondos(da_error)
    n3, mal3 = puntos()
    return n + n2 + n3, mal + mal2 + mal3, 0


# Lo que se admite: con colores medios salen 0,82, 0,66, 0,97, 0,45 y 0,95; punto a punto, 0,39, 0,31, 0,39, 0,26 y 0,41
PUNTOS_TOPE = {"Multiply": .62, "Difference": .5, "Luminosity": .7, "Overlay": .36, "Exclusion": .47}


def puntos():
    """Grupos aislados dentro de grupos, muchos niveles, con modos que no son lineales: la media de lo fundido en cada punto (ISO 32000,
    11.3.6), que se calcula aquí siguiendo cada punto por las copias, y no lo fundido con colores medios."""
    lum = lambda c: c @ np.array([.3, .59, .11])

    def luminosidad(b, s):
        c = b + (lum(s) - lum(b))[:, None]
        l, mn, mx = lum(c)[:, None], c.min(1, keepdims=True), c.max(1, keepdims=True)
        with np.errstate(all="ignore"):
            c = np.where(mn < 0, l + (c - l) * l / (l - mn), c)
            return np.where(mx > 1, l + (c - l) * (1 - l) / (mx - l), c)
    B = {"Normal": lambda b, s: s, "Multiply": lambda b, s: b * s, "Difference": lambda b, s: np.abs(b - s), "Luminosity": luminosidad,
         "Overlay": lambda b, s: np.where(b <= .5, 2 * b * s, 1 - 2 * (1 - b) * (1 - s))}
    B["Exclusion"] = lambda b, s: b + s - 2 * b * s
    n = mal = 0
    for modo in list(B)[1:]:
        masc = modo in ("Difference", "Overlay")
        pinta = modo == "Exclusion"            # cada grupo pone ademas una caja suya, entre sus copias
        caja, tinta = (30, 35, 50, 20), (.9, .5, .1)
        r = random.Random(f"puntos:{modo}:{masc}")
        hoja = [([round(r.random(), 2) for _ in range(3)], [r.randint(0, 40), r.randint(0, 40), r.randint(30, 60), r.randint(30, 60)]) for _ in range(2)]
        niveles = []
        for _ in range(5):
            copias = []
            for k in range(4):
                e, a = r.uniform(.45, .6), math.radians(r.uniform(-40, 40))
                c, s_ = round(e * math.cos(a), 5), round(e * math.sin(a), 5)
                cx, cy = (25, 75)[k % 2] + r.uniform(-5, 5), (25, 75)[k // 2] + r.uniform(-5, 5)
                copias.append((k, (c, s_, -s_, c, round(cx - (c - s_) * 50, 4), round(cy - (s_ + c) * 50, 4))))
            niveles.append(copias)
        estados = [("Normal", 1, 1), (modo, .8, 1), (modo, 1, .6 if masc else 1), (modo, .9, 1)]

        def grupo(k, x, y):
            """Color (sin multiplicar) y opacidad del grupo de nivel k en esos puntos"""
            col, alfa = np.zeros((len(x), 3)), np.zeros(len(x))

            def pone(i, c, a, m):
                b, ab = col[i], alfa[i]
                ar = ab + a - ab * a
                t = np.divide(a, ar, out=np.zeros_like(ar), where=ar > 0)[:, None]
                col[i] = (1 - t) * b + t * ((1 - ab)[:, None] * c + ab[:, None] * B[m](b, c))
                alfa[i] = ar
            for q, (a, b, c, d, e, f) in niveles[k - 1]:
                if pinta and q == 2:
                    j = np.flatnonzero((x >= caja[0]) & (x < caja[0] + caja[2]) & (y >= caja[1]) & (y < caja[1] + caja[3]))
                    pone(j, np.tile(np.array(tinta), (len(j), 1)), np.full(len(j), .7), modo)
                m, op, su = estados[q]
                det = a * d - b * c
                u, v = (d * (x - e) - c * (y - f)) / det, (a * (y - f) - b * (x - e)) / det
                i = np.flatnonzero((u >= 0) & (u < 100) & (v >= 0) & (v < 100))
                u, v = u[i], v[i]
                if k > 1:
                    if len(i):
                        co, al = grupo(k - 1, u, v)
                        pone(i, co, al * op * su, m)
                    continue
                for co, (X, Y, w, h) in hoja:
                    j = np.flatnonzero((u >= X) & (u < X + w) & (v >= Y) & (v < Y + h))
                    pone(i[j], np.tile(np.array(co), (len(j), 1)), np.full(len(j), op * su), m)
            return col, alfa
        objs = [flujo("/Type/XObject/Subtype/Form/BBox[0 0 100 100]", " ".join("%g %g %g rg %d %d %d %d re f" % (*c, *q) for c, q in hoja)),
                flujo("/Type/XObject/Subtype/Form/BBox[0 0 100 100]/Group<</S/Transparency/CS/DeviceGray>>", ".6 g 0 0 100 100 re f")]
        gs = "".join(f"/G{q}<</BM/{m}/ca {op}{'/SMask<</S/Luminosity/G 6 0 R>>' if su < 1 else '/SMask/None'}>>" for q, (m, op, su) in enumerate(estados + [(modo, .7, 1)]))
        propia = ("q /G4 gs %g %g %g rg %g %g %g %g re f Q " % (*tinta, *caja)) if pinta else ""
        for k, copias in enumerate(niveles):
            objs.append(flujo(f"/Type/XObject/Subtype/Form/BBox[0 0 100 100]/Group<</S/Transparency/I true/CS/DeviceRGB>>/Resources<</ExtGState<<{gs}>>/XObject<</F {5 if k == 0 else 6 + k} 0 R>>>>",
                              " ".join(propia * (q == 2) + f"q /G{q} gs " + "%g %g %g %g %g %g cm /F Do Q" % m for q, m in copias)))
        ruta, L, S = os.path.join(TMP, "puntos.pdf"), 40, 24
        open(ruta, "wb").write(pdf_libre("q .4 0 0 .4 0 0 cm /F Do Q", f"/XObject<</F {6 + len(niveles)} 0 R>>", objs, L))
        rc, sal, img = dibuja(ruta, L, nombre="puntos")
        c = (np.arange(L * S) + .5) / S / .4
        x, y = np.meshgrid(c, c[::-1])
        col, alfa = grupo(len(niveles), x.ravel(), y.ravel())
        esp = (col * alfa[:, None] + 1 - alfa[:, None]).reshape(L, S, L, S, 3).mean((1, 3)) * 255
        n += 1
        d = 999 if img is None else np.abs(img - esp).mean()
        if os.environ.get("VER"):
            print(f"{modo} {'con mascara' if masc else ''} {d:.3f}")
        if d > PUNTOS_TOPE[modo]:
            mal += 1
            print(f"MAL: grupos dentro de grupos con {modo}{', con mascara' if masc else ''}: {d:.2f} de diferencia media", sal[-150:])
    return n, mal


def hondos(da_error):
    """Cosas que se contienen, o que pasan de lo que cabe: las que valen salen bien, y las demás dan error"""
    sys.path.insert(0, ARENA)
    import hostil as h
    from hostiles import objstm_encadenados
    n = mal = 0

    def comprueba(nombre, datos, esp, tol=1):
        nonlocal n, mal
        n += 1
        ruta = os.path.join(TMP, "forma.pdf")
        open(ruta, "wb").write(datos)
        rc, sal, img = dibuja(ruta, 40, nombre="forma")
        if img is None or img.shape != esp.shape or np.abs(img - esp).max() > tol:
            mal += 1
            print("MAL", nombre, sal[-150:])
    c = (np.arange(40) + .5) / 40
    x, y = np.tile(c, (40, 1)), np.tile(c[::-1, None], (1, 40))
    for k in (1, 64, 150, 199):                      # if e ifelse dentro de otros, que dependen del píxel
        pasa = sum(x > .8 * i / k for i in range(1, k + 1))
        v = y * .99 ** pasa * np.where(pasa < k, .5, 1)
        prog = ("{ 40 div exch 40 div exch " + "".join("1 index %.9f gt { .99 mul " % (.8 * i / k) for i in range(1, k + 1))
                + "} { .5 mul } ifelse " * k + "dup }")
        comprueba(f"{k} if anidados", pdf(prog), np.stack([x, v, v], 2) * 255)
    da_error("demasiadas llaves", pdf("{ " + "dup 9 gt { " * 300 + "} if " * 300 + "dup }"))
    # CCITT: delante de los tramos de verdad, muchos de largo cero, que no cambian nada
    bl, ne = {0: "00110101", 3: "1000", 8: "10011"}, {0: "0000110111", 5: "0011"}
    for ceros in (0, 1, 3, 4, 5, 500):
        for k in (0, -1):
            bits = ((bl[0] + ne[0]) * ceros + bl[3] + ne[5] + bl[8] if k == 0 else
                    ("001" + bl[0] + ne[0]) * ceros + "001" + bl[3] + ne[5] + "0001" + "1")
            bits += "0" * (-len(bits) % 8)
            o = h.pagina_simple(b"40 0 0 40 0 0 cm /I Do", b"/XObject << /I 5 0 R >>")
            o[3] = o[3].replace(b"500 500", b"40 40")
            o[5] = h.flujo(int(bits, 2).to_bytes(len(bits) // 8, "big"), b"/Subtype /Image /Width 8 /Height 2 /BitsPerComponent 1 "
                           b"/ColorSpace /DeviceGray /Filter /CCITTFaxDecode /DecodeParms << /K %d /Columns 8 /Rows 2 >> " % k)
            esp = np.full((40, 40, 3), 255.0)
            esp[:20, 15:] = 0
            comprueba(f"CCITT con {ceros} tramos vacíos, /K {k}", h.ensamblar(o, 1), esp)
    comprueba("/N de un object stream, dentro de otro", objstm_encadenados(5), np.full((40, 40, 3), 255.0))
    da_error("/N de un object stream, dentro de él", objstm_encadenados(1, True))
    f1 = b"<< /FunctionType 2 /Domain [0 1] /C0 [0] /C1 [1] /N 1 >> "
    lista = lambda f: h.ensamblar({**h.pagina_simple(b"/S sh", b"/Shading << /S << /ShadingType 2 /ColorSpace /DeviceRGB "
                                                     b"/Coords [0 0 40 0] /Function [" + f + b"] >> >>"),
                                   2: b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>"}, 1).replace(b"500 500]", b"40 40]  ")
    comprueba("lista de tres funciones", lista(f1 * 3), np.stack([x] * 3, 2) * 255)
    da_error("lista de funciones con una de 32 salidas", lista(f1 * 31 + f1.replace(b"[0] ", b"[" + b"0 " * 32 + b"]")
                                                               .replace(b"[1] ", b"[" + b"1 " * 32 + b"]")))
    for e in (b"[6 0 R]", b"[/Indexed 6 0 R 1 <00>]", b"[" * 5000 + b"/DeviceRGB" + b"]" * 5000):
        o = h.pagina_simple(b"/C cs 1 scn 0 0 9 9 re f", b"/ColorSpace << /C 6 0 R >>")
        o[6] = e
        da_error("espacio de color que no acaba", h.ensamblar(o, 1), False)        # se queda con el color que tenia
    # 40 componentes sin espacio: bastan los tres primeros
    datos = h.jpx_componentes(40)
    comprueba("JPEG 2000 de 40 componentes", datos, np.full((40, 40, 3), 128.0), 1)
    return n, mal


def pdf_libre(cont, rec="", objs=(), L=200):
    """Una página de L x L con ese contenido y esos recursos; `objs`, los objetos del 5 en adelante."""
    todos = ["<</Type/Catalog/Pages 2 0 R>>", f"<</Type/Pages/Kids[3 0 R]/Count 1/MediaBox[0 0 {L} {L}]>>",
             f"<</Type/Page/Parent 2 0 R/Contents 4 0 R/Resources<<{rec}>>>>", flujo("", cont), *objs]
    out, off = b"%PDF-1.7\n", []
    for n, o in enumerate(todos, 1):
        off.append(len(out))
        out += f"{n} 0 obj\n{o}\nendobj\n".encode("latin1")
    x = len(out)
    out += f"xref\n0 {len(off) + 1}\n0000000000 65535 f \n".encode() + b"".join(b"%010d 00000 n \n" % i for i in off)
    return out + f"trailer<</Size {len(off) + 1}/Root 1 0 R>>\nstartxref\n{x}\n%%EOF".encode()


def flujo(dic, cont):
    return f"<<{dic}/Length {len(cont)}>>stream\n{cont}\nendstream"


def prueba_estado(sem):
    """Guiones, ExtGState, alfa en los grupos y q anidados: cada página, contra otra que tiene que verse igual."""
    r = random.Random(sem)
    n = mal = 0

    def iguales(nombre, a, b, tope=40, media=0.4):
        nonlocal n, mal
        for exe in (EXE, UB):
            n += 1
            ims = []
            for k, x in enumerate((a, b)):
                ruta = os.path.join(TMP, f"estado{k}.pdf")
                open(ruta, "wb").write(pdf_libre(*x))
                ims.append(dibuja(ruta, 200, exe, f"estado{k}"))
            (_, sa, u), (_, sb, v) = ims
            if u is None or v is None or np.abs(u - v).max() > tope or np.abs(u - v).mean() > media or (v == 255).all():
                mal += 1
                print("MAL", os.path.basename(exe), nombre, (sa if u is None else sb if v is None else "")[-100:].strip(),
                      "" if u is None or v is None else (np.abs(u - v).max(), round(np.abs(u - v).mean(), 2)))

    # guiones, contra sus trozos escritos uno a uno
    def trozos(guion, fase, largo):
        """Los [de, a] con tinta de una recta; los de longitud cero, también."""
        g = guion * (1 + len(guion) % 2)
        x, i, sale = -(fase % sum(g)), 0, []
        while x <= largo:
            if i % 2 == 0 and (x + g[i] > 0 or x == 0 == g[i]) and (x < largo or g[i] == 0):
                sale.append((max(x, 0), min(x + g[i], largo)))
            x += g[i]
            i = (i + 1) % len(g)
        return sale

    def recta(guion, fase, J, L=180):
        t = []
        for a, b in trozos(guion, fase, L):
            if b > a:
                t.append(f"{10 + a} 100 m {10 + b} 100 l")
            elif J == 1:
                t.append(f"{10 + a} 100 m {10 + a} 100 l")
            elif J == 2:                        # con la dirección de la línea, el cuadrado se ve
                t.append(f"{10 + a - 4} 104 8 -8 re")
        cuad = [x for x in t if x.endswith("re")]
        return f"8 w {J} J " + " ".join(x for x in t if not x.endswith("re")) + " S " + " ".join(cuad) + (" f" if cuad else "")
    for k in (3, 15, 16, 17, 18, 24, 39, 40, 41, 100, 1000):
        guion, J = [r.randint(1, 60) / 4 for _ in range(k)], r.choice((0, 2))
        fase = r.randint(0, 40) / 4
        d = f"[{' '.join(map(str, guion))}] {fase}"
        otra = (recta(guion, fase, J),)
        iguales(f"{k} guiones", (f"8 w {J} J {d} d 10 100 m 190 100 l S",), otra)
        iguales(f"{k} guiones en un gs", ("/G gs 10 100 m 190 100 l S", f"/ExtGState<</G<</D[{d}]/LW 8/LC {J}>>>>"), otra)
        cero = [0 if i % 2 == 0 and i % len(guion) and r.random() < 0.3 else g for i, g in enumerate(guion)] if k % 2 == 0 else guion
        fase, J = r.randint(0, int(8 * sum(cero))) / 4, r.choice((1, 2))
        iguales(f"{k} guiones con ceros, fase {fase}", (f"8 w {J} J [{' '.join(map(str, cero))}] {fase} d 10 100 m 190 100 l S",), (recta(cero, fase, J),), 70)
        J, fase = 0, 0
        otra = (recta(guion, fase, J),)
        d = f"[{' '.join(map(str, guion))}] {fase}"
        iguales(f"{k} guiones dentro de q", (f"8 w {J} J {d} d q [{'2 ' * 30}] 0 d 0 0 m 0 1 l S Q q 10 100 m 190 100 l S Q",),
                (otra[0] + f" {J} J [2] 0 d 0 0 m 0 1 l S",))
    for J in (1, 2):
        for guion, fase in (([0, 20], 0), ([0, 20], 5), ([20, 15, 0, 15], 0), ([20, 15, 0, 15], 35), ([0, 200], 0), ([0, 20], 20)):
            iguales(f"punto {guion} {fase} J{J}", (f"8 w {J} J [{' '.join(map(str, guion))}] {fase} d 10 100 m 190 100 l S",), (recta(guion, fase, J),))
    iguales("un guion que empieza en una esquina", ("10 w 1 J [50 50] 0 d 20 20 m 120 20 l 120 170 l S",),
            ("10 w 1 J 20 20 m 70 20 l S 120 20 m 120 70 l S 120 120 m 120 170 l S",))
    iguales("un m suelto no pinta", ("30 w 1 J 50 50 m S 90 90 m 0 0 m 120 120 l S",), ("30 w 1 J 0 0 m 120 120 l S",))

    # estado gráfico
    letra = "<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>"
    fu = "/Font<</F 5 0 R>>"
    iguales("/Font en un gs", ("/G gs BT 20 80 Td (Hola) Tj ET", "/ExtGState<</G<</Font[5 0 R 60]>>>>", (letra,)),
            ("/F 60 Tf BT 20 80 Td (Hola) Tj ET", fu, (letra,)))
    iguales("/Font en un gs, y Q", ("/F 30 Tf q /G gs Q BT 20 80 Td (Hola) Tj ET", fu + "/ExtGState<</G<</Font[5 0 R 60]>>>>", (letra,)),
            ("/F 30 Tf BT 20 80 Td (Hola) Tj ET", fu, (letra,)))
    linea = " 60 40 m 160 50 l 60 160 l S"
    iguales("líneas en un gs", ("[3] 0 d /G gs" + linea, "/ExtGState<</G<</LW 20/LC 2/LJ 1/ML 3/D[[30 40] 7]>>>>"),
            ("20 w 2 J 1 j 3 M [30 40] 7 d" + linea,))
    iguales("un gs con null", ("20 w [30 40] 7 d /G gs" + linea, "/ExtGState<</G<</LW null/D null/CA null>>>>"), ("20 w [30 40] 7 d" + linea,))
    fondo = ".2 .9 .5 rg 0 0 200 100 re f "
    iguales("lista de /BM", (fondo + "/G gs 1 .5 0 rg 50 50 90 90 re f", "/ExtGState<</G<</BM[/Nada/Multiply]>>>>"),
            (fondo + "/G gs 1 .5 0 rg 50 50 90 90 re f", "/ExtGState<</G<</BM/Multiply>>>>"))

    # el alfa, dentro de un grupo, vuelve a 1; en un formulario corriente se hereda
    dib = " .9 .2 .1 rg .1 .3 .9 RG 24 w 40 40 90 90 re f 60 150 m 170 60 l S"
    for alfas, otras in (("/CA .3", ""), ("/CA .3/ca .5", "/ca .5"), ("/CA .3/BM/Multiply", "/BM/Multiply")):
        for gr in ("", "/I true", "/K true"):
            xo = lambda g: (flujo("/Type/XObject/Subtype/Form/BBox[0 0 200 200]" + g, dib),)
            gr1 = f"/Group<</S/Transparency{gr}>>"
            iguales(f"grupo {gr} con {alfas}", (fondo + "/G gs /X Do", f"/ExtGState<</G<<{alfas}>>>>/XObject<</X 5 0 R>>", xo(gr1)),
                    (fondo + "/G gs /X Do", f"/ExtGState<</G<<{otras}>>>>/XObject<</X 5 0 R>>", xo(gr1)))
        iguales(f"tras el grupo, {alfas}", ("/G gs /X Do 20 w 0 0 m 200 200 l S", f"/ExtGState<</G<<{alfas}>>>>/XObject<</X 5 0 R>>",
                                            (flujo("/Type/XObject/Subtype/Form/BBox[0 0 200 200]/Group<</S/Transparency>>", "1 w"),)),
                ("/G gs 20 w 0 0 m 200 200 l S", f"/ExtGState<</G<<{alfas}>>>>"))
        iguales(f"formulario con {alfas}", (fondo + "/G gs /X Do", f"/ExtGState<</G<<{alfas}>>>>/XObject<</X 5 0 R>>", xo("")),
                (fondo + "/G gs" + dib, f"/ExtGState<</G<<{alfas}>>>>"))

    # grupos que se repiten mucho (van por texturas de otro tamaño), detrás de un relleno que aún no se ha pintado; en la
    # otra página ese relleno lleva Multiply, que sobre blanco da lo mismo y se pinta en el acto
    ais = "/Type/XObject/Subtype/Form/BBox[0 0 200 200]/Group<</S/Transparency/I true>>"
    nido = [flujo(ais + f"/Resources<</XObject<</X {k} 0 R>>>>", "/X Do " * 11) for k in (6, 7, 8)] + [flujo(ais, ".9 .2 .1 rg 60 60 80 80 re f")]
    for lado in (200, 20):               # la textura, mayor que la página o menor
        mat = f"q {lado / 200} 0 0 {lado / 200} 90 90 cm " if lado < 200 else "q "
        xob = "/XObject<</X 5 0 R>>/ExtGState<</M<</BM/Multiply>>/N<</BM/Normal>>>>"
        iguales(f"relleno y grupos repetidos de {lado}", (fondo + mat + "/X Do Q", xob, nido), ("/M gs " + fondo + "/N gs " + mat + "/X Do Q", xob, nido))

    # grupos dentro de grupos hasta menos de un píxel, con fusiones: contra las mismas cuentas en 6 x 6 puntos de cada píxel
    copias = ((95, 0, 0, 1, 0), (95, 101, 3, .8, 1), (95, 4, 102, .9, 2), (95, 99, 98, 1, 0), (90, 55, 55, .85, 1))   # lado, x, y, ca, modo
    def nidada(n, x, y):
        c = np.zeros(x.shape + (4,))                  # r g b alfa, multiplicados por alfa
        if n == 0:
            c[(x >= 0) & (x < 120) & (y >= 0) & (y < 200)] = (.9, .2, .1, 1)
            c[(x >= 60) & (x < 200) & (y >= 70) & (y < 150)] = (.1, .5, .9, 1)
            return c
        for lado, x0, y0, ca, modo in copias:
            u, v = (x - x0) * 200 / lado, (y - y0) * 200 / lado
            i = np.nonzero((u >= 0) & (u < 200) & (v >= 0) & (v < 200))
            s, d = nidada(n - 1, u[i], v[i]) * ca, c[i]
            sa, da = s[..., 3:], d[..., 3:]
            f = d[..., :3] * s[..., :3] if modo == 1 else d[..., :3] * sa + s[..., :3] * da - d[..., :3] * s[..., :3] if modo == 2 else s[..., :3] * da
            c[i] = np.concatenate([s[..., :3] * (1 - da) + d[..., :3] * (1 - sa) + f, sa + da - sa * da], -1)
        return c
    usa = " ".join(f"q /G{k} gs {c[0] / 200} 0 0 {c[0] / 200} {c[1]} {c[2]} cm /X Do Q" for k, c in enumerate(copias))
    egs = "".join(f"/G{k}<</ca {c[3]}/BM/{('Normal', 'Multiply', 'Screen')[c[4]]}>>" for k, c in enumerate(copias))
    niveles = 6
    nido = [flujo(ais + f"/Resources<</ExtGState<<{egs}>>/XObject<</X {6 + k} 0 R>>>>", usa) for k in range(niveles)]
    nido.append(flujo(ais, ".9 .2 .1 rg 0 0 120 200 re f .1 .5 .9 rg 60 70 140 80 re f"))
    x, y = np.meshgrid((np.arange(1200) + .5) / 6, 200 - (np.arange(1200) + .5) / 6)
    b = nidada(niveles, x, y)
    b = (b[..., :3] + 1 - b[..., 3:]).reshape(200, 6, 200, 6, 3).mean((1, 3)) * 255
    ruta = os.path.join(TMP, "nidada.pdf")
    open(ruta, "wb").write(pdf_libre("/X Do", "/XObject<</X 5 0 R>>", nido))
    for exe in (EXE, UB):
        n += 1
        _, sale, a = dibuja(ruta, 200, exe, "nidada")
        lejos = 255 if a is None else np.abs(a - b).mean()
        if lejos > 5:                                 # la 0.2.0, 6,4; ahora, 4,1
            mal += 1
            print("MAL", os.path.basename(exe), "grupos dentro de grupos con fusiones", round(lejos, 2), sale[-100:].strip())

    # en una celda de mosaico, una letra Type3 que se rellena con un patrón suyo: va en el espacio de la letra. El recorte, que
    # no quita nada, obliga a dibujarla tesela a tesela
    def celda(antes):
        t3 = ("<</Type/Font/Subtype/Type3/FontBBox[0 0 1000 1000]/FontMatrix[.001 0 0 .001 0 0]/CharProcs<</a 7 0 R>>/FirstChar 97/LastChar 97"
              "/Widths[1000]/Encoding<</Type/Encoding/Differences[97/a]>>/Resources<</Pattern<</Q 8 0 R>>>>>>")
        mos = "/Type/Pattern/PatternType 1/PaintType 1/TilingType 1"
        return "/Pattern cs /P scn 0 0 200 200 re f", "/Pattern<</P 5 0 R>>", (
            flujo(mos + "/BBox[0 0 40 40]/XStep 40/YStep 40/Resources<</Font<</F 6 0 R>>/Pattern<</Q 8 0 R>>>>", antes + "BT /F 20 Tf 10 10 Td (a) Tj ET"),
            t3, flujo("", "1000 0 d0 /Pattern cs /Q scn 0 0 1000 1000 re f"),
            flujo(mos + "/BBox[0 0 400 1000]/XStep 400/YStep 1000/Resources<<>>", "1 0 0 rg 0 0 200 1000 re f 0 0 1 rg 200 0 200 1000 re f"))
    iguales("patrón de una letra Type3 en una celda", celda(""), celda("0 0 40 40 re W n "))

    # una letra Type3 sin color propio (d1), en un texto pintado con un patrón: va en el espacio de la página, tenga o no
    # patrones entre los recursos de la fuente (sin /Resources, valen los de la página)
    def letra_d1(rec):
        t3 = ("<</Type/Font/Subtype/Type3/FontBBox[0 0 1000 1000]/FontMatrix[.001 0 0 .001 0 0]/CharProcs<</a 7 0 R>>/FirstChar 97/LastChar 97"
              f"/Widths[1000]/Encoding<</Type/Encoding/Differences[97/a]>>{rec}>>")
        return "/Pattern cs /P scn BT /F 100 Tf 20 20 Td (a) Tj ET", "/Font<</F 6 0 R>>/Pattern<</P 5 0 R>>", (
            flujo("/Type/Pattern/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 40 40]/XStep 40/YStep 40/Resources<<>>",
                  "1 0 0 rg 0 0 20 40 re f 0 0 1 rg 20 0 20 40 re f"),
            t3, flujo("", "1000 0 0 0 1000 1000 d1 0 0 1000 1000 re f"))
    for rec in ("/Resources<</Pattern<</P 5 0 R>>>>", ""):
        iguales(f"texto Type3 d1 con patrón, fuente con «{rec}»", letra_d1(rec), letra_d1("/Resources<<>>"))

    # una máscara de luminosidad puesta dentro de un mosaico sin color: sus colores sí cuentan
    def sin_color(tipo, antes, dentro):
        return antes + " /P scn 0 0 200 200 re f", "/ColorSpace<</C[/Pattern/DeviceRGB]>>/Pattern<</P 5 0 R>>", (
            flujo(f"/Type/Pattern/PatternType 1/PaintType {tipo}/TilingType 1/BBox[0 0 100 100]/XStep 100/YStep 100"
                  "/Resources<</ExtGState<</M<</SMask<</S/Luminosity/G 6 0 R>>>>>>>>", dentro + "/M gs 0 0 100 100 re f"),
            flujo("/Type/XObject/Subtype/Form/BBox[0 0 100 100]/Group<</S/Transparency/CS/DeviceGray>>", "1 g 20 20 40 60 re f"))
    iguales("máscara en un mosaico sin color", sin_color(2, "/C cs .9 .2 .1", ""), sin_color(1, "/Pattern cs", ".9 .2 .1 rg "))

    # muchos q
    for k in (511, 512, 3000, 60000):
        iguales(f"{k} q", ("20 w " + "q " * k + "1 0 0 RG 5 w 20 20 m 180 180 l S " + "Q " * k + "20 180 m 180 20 l S",),
                ("1 0 0 RG 5 w 20 20 m 180 180 l S 0 G 20 w 20 180 m 180 20 l S",))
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
    # lo que no tiene ancho o alto tapa los píxeles que toca, también en los caminos larguísimos que se reparten entre hilos
    raya = np.full((40, 40, 3), 255.)
    raya[:, 5] = raya[31] = raya[37, 3:30] = raya[38, 2:32] = raya[23:32, 8] = 0
    mira("rellenos sin área", pagina(b"5 0 0 40 re f 0 9 40 0 re f 3 3 m 30 3 l f 2 2 30 0 re 8 8 0 9 re f*"), raya)
    raya = np.full((40, 40, 3), 255.)
    raya[4:] = 0
    mira("rellenos sin área, muchos", pagina(b"\n".join(b"%d %d 0 30 re" % (i % 40, i % 7) for i in range(60000)) + b" f"), raya)
    # lo que no se sabe dibujar no deja rastro, ni en lo de debajo, ni en lo que viene detras, ni en la memoria
    def fn(prog, nin=2):
        return b"/FunctionType 4/Domain[%s]/Range[0 1 0 1 0 1]" % b" ".join([b"0 1"] * nin), prog
    sh = b"<</ShadingType 1/ColorSpace/DeviceRGB/Matrix[40 0 0 40 0 0]/Function 5 0 R>>"
    for corta in (b"", b"5 5 20 20 re W n ", b"5 5 m 35 9 l 20 38 l h W n "):
        mira("sombreado que falla, sobre un fondo", pagina(b"1 0 0 rg 0 0 40 40 re f q " + corta + b"/S sh Q", fn(b"{pop pop pop}"), sh,
                                                           rec=b"/Shading<</S 6 0 R>>"), rojo, aviso=True)
    open(ruta, "wb").write(pagina(b"1 0 0 rg 0 0 40 40 re f q 5 5 m 35 9 l 20 38 l h W n /S sh Q", fn(b"{pop dup 0.5 gt {pop pop pop} if dup dup}"),
                                  sh, rec=b"/Shading<</S 6 0 R>>"))
    ims = [dibuja(ruta, 1000, EXE, "lectura")[2] for _ in range(8)]
    n += 1
    if any(i is None or (i != ims[0]).any() for i in ims):
        mal += 1
        print("MAL, un sombreado que falla en unos puntos sale distinto cada vez")
    mos = (b"/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 9 9]/XStep 9/YStep 9/Resources<<>>/Filter/NoHay", b"0 0 9 9 re f")
    grande = b"1 0 0 rg 0 0 40 40 re f /Pattern cs " + b"/P scn 0 0 40 40 re f " * 30000
    mira("30000 mosaicos que no se leen", pagina(grande, mos, rec=b"/Pattern<</P 5 0 R>>"),
         rojo, aviso=True)
    f0 = b"<</Type/Font/Subtype/Type0/BaseFont/X/Encoding/No-Hay-H/DescendantFonts[<</Subtype/CIDFontType2/BaseFont/X>>]>>"
    mira("9000 veces una fuente que no se lee", pagina(b"1 0 0 rg 0 0 40 40 re f BT " + b"/F 9 Tf /G 9 Tf (A) Tj " * 9000 + b"ET", f0, f0,
                                                      rec=b"/Font<</F 5 0 R/G 6 0 R>>"), rojo, aviso=True)
    hojas = [b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 40 40]/Contents 3 0 R>>"] * 9000
    t0 = time.time()
    mira("9000 paginas sin /Count", pdf_objetos(cat[0], b"<</Type/Pages/Kids[%s]>>" % b" ".join(b"%d 0 R" % (i + 4) for i in range(9000)),
                                                (b"", b"1 0 0 rg 0 0 40 40 re f"), *hojas), rojo)
    d = pagina(b"1 0 0 rg 0 0 40 40 re f " + b"/E gs " * 9000, rec=b"/ExtGState 5 0 R") + b"\n5 0 obj\n<<" + b" 1 2 (x) z" * 100000
    mira("diccionario que no se cierra", d, rojo)
    n += 1
    if time.time() - t0 > 20:
        mal += 1
        print("MAL, se eterniza", time.time() - t0)
    # una pagina detras de otra un poco mas ancha: cada hilo tiene que encontrar limpio su sitio de trabajo
    cosas = b"".join(b"%.2f g %.1f %.1f m %.1f %.1f l %.1f %.1f l %.1f %.1f l %.1f %.1f l %.1f %.1f l f " % (
        r.random(), x, y, x + 9, y + 2, x + 8, y + 5, x + 6, y + 9, x + 3, y + 8, x + 1, y + 6)
                     for x, y in ((r.uniform(0, 580), r.uniform(0, 780)) for _ in range(3000)))
    hoja = b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 %d 842]/Contents 5 0 R>>"
    open(ruta, "wb").write(pdf_objetos(cat[0], b"<</Type/Pages/Kids[3 0 R 4 0 R]/Count 2>>", hoja % 650, hoja % 595, (b"", cosas)))
    ims = []
    for paginas in (("2",), *[("1", "2")] * 6):
        ims.append(ultima(EXE, ruta, 400, os.path.join(TMP, "anchos"), *paginas))
    n += 1
    if any(i is None or (i != ims[0]).any() for i in ims):
        mal += 1
        print("MAL, la segunda pagina cambia segun la primera", [None if i is None or ims[0] is None else int((i != ims[0]).sum()) for i in ims])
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
    c, m = cajas_a_medias(sem)
    d, k = fondos(sem)
    e, l = aplazados(sem)
    f, o = aplazados_en_serie(sem)
    h, q = aplazados_caros()
    u, v = tapado(sem)
    return n + c + d + e + f + h + u, mal + m + k + l + o + q + v, 0


def prueba_papel(sem):
    """La página es un grupo aislado y el papel se pone al final: con cualquier modo de fusión sale igual que metiendo el
    contenido en un formulario que ya es un grupo aislado, pinte o no su fondo."""
    n = mal = 0
    modos = ("Multiply", "Screen", "Overlay", "Darken", "Lighten", "ColorDodge", "ColorBurn", "HardLight", "SoftLight",
             "Difference", "Exclusion", "Hue", "Saturation", "Color", "Luminosity")
    for i in range(45):
        r = random.Random(f"papel:{sem}:{i}")
        c = lambda: "%.3f %.3f %.3f" % tuple(r.random() for _ in range(3))
        p = lambda: f"{r.uniform(-10, 50):.2f} {r.uniform(-10, 50):.2f}"
        tri = lambda: f"{c()} rg {p()} m {p()} l {p()} l f"
        fondo = r.choice(("", "", f"{c()} rg 0 0 40 40 re f", f"{c()} rg 40 0 m 40 41 l -1 40 l 0 0 l f", "1 g 0 0 40 40 re f",
                          f"{c()} rg 0 0 40 39 re f", f"/A gs {c()} rg 0 0 40 40 re f /N gs", f"{c()} rg 0 0 m 40 40 l 40 0 l 0 40 l f"))
        dentro = r.choice((f"/M gs {tri()} {tri()} /N gs", "/M gs /F Do /N gs", "/G Do", "/M gs /G Do /N gs", "/M gs /I Do /N gs",
                           f"q 20 0 m 40 20 l 20 40 l 0 20 l h W n /M gs {tri()} {tri()} {tri()} Q",
                           f"/M gs {c()} RG 6 w {p()} m {p()} l S /N gs", f"/M gs /Pattern cs /P scn 3 3 30 34 re f /N gs"))
        t = f"{fondo} {tri()} {dentro} {tri()} /M gs {tri()} /N gs"
        if i % 15 == 14:
            t += "\n" + "0.5 g 1 1 .1 .1 re f\n" * 60000 + f"/M gs {tri()}"
        gs = f"/ExtGState<</M<</BM/{modos[i % 15]}>>/N<</BM/Normal/ca 1>>/A<</ca .5>>>>"
        caja = "/Type/XObject/Subtype/Form/BBox[0 0 40 40]"
        otros = {5: (f"{caja}/Resources<<{gs}>>", f"{tri()} {tri()}"),
                 6: (f"{caja}/Group<</S/Transparency>>/Resources<<{gs}>>", f"{tri()} /M gs {tri()} {tri()}"),
                 7: (f"{caja}/Group<</S/Transparency/I true>>/Resources<<{gs}>>", f"{tri()} /M gs {tri()} {tri()}"),
                 8: (f"/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 9 9]/XStep 9/YStep 9/Resources<<{gs}>>",
                     f"{c()} rg 1 1 5 5 re f /M gs {c()} rg 3 3 5 5 re f")}
        rec = f"{gs}/XObject<</F 5 0 R/G 6 0 R/I 7 0 R>>/Pattern<</P 8 0 R>>"
        fuera = {**otros, 9: (f"{caja}/Group<</S/Transparency/I true>>/Resources<<{rec}>>", t)}
        for exe in (EXE, UB):
            n += 1
            ims = []
            for k, x in enumerate((varios(otros, t, rec), varios(fuera, "/Z Do", "/XObject<</Z 9 0 R>>"))):
                ruta = os.path.join(TMP, f"papel{k}.pdf")
                open(ruta, "wb").write(x)
                ims.append(dibuja(ruta, 200, exe, f"papel{k}"))
            (_, sa, u), (_, sb, v) = ims
            dif = None if u is None or v is None else np.abs(u.astype(int) - v)
            if dif is None or dif.max() > 24 or dif.mean() > 0.3:
                mal += 1
                print("MAL: papel", sem, i, os.path.basename(exe), modos[i % 15], fondo[:40], "|", dentro[:40],
                      (sa + sb)[-200:] if dif is None else (int(dif.max()), round(float(dif.mean()), 3)))
    return n, mal, 0


def aplazados_en_serie(sem):
    """Páginas de varios tamaños con recortes curvos, algunas con un error de los que paran la página: seguidas en el mismo proceso, y al
    revés, salen igual que cada una por su cuenta."""
    ruta, n, mal = os.path.join(TMP, f"serie{sem}.pdf"), 0, 0
    for i in range(4):
        r = random.Random(f"serie:{sem}:{i}")
        c = lambda: "%.3f %.3f %.3f" % tuple(r.random() for _ in range(3))
        p = lambda: f"{r.uniform(-10, 210):.2f} {r.uniform(-10, 210):.2f}"

        def dentro(hondo):
            t = [f"{p()} m {p()} {p()} {p()} c {p()} l h {r.choice(('W', 'W*'))} n"]
            for _ in range(r.choice((3, 12, 30))):
                x = r.random()
                t.append(f"{c()} rg {p()} m {p()} l {p()} l f" if x < 0.6 else f"{c()} RG 2 w {p()} m {p()} l S" if x < 0.8 else
                         "/F Do" if x < 0.9 or hondo > 3 else f"q {dentro(hondo + 1)} Q")
            return " ".join(t)

        malas = [r.random() < 0.3 for _ in range(6)]
        objs, hijos = {}, []
        for k, m in enumerate(malas):
            t = f"{c()} rg 0 0 300 300 re f q {dentro(0)} " + ("/Z19 Do " if m else "") + dentro(2)
            objs[5 + 2 * k] = ("", t + (" Q" if r.random() < 0.7 else ""))
            objs[6 + 2 * k] = (f"<</Type/Page/Parent 2 0 R/MediaBox[0 0 {r.randint(60, 200)} {r.randint(60, 200)}]/Contents {5 + 2 * k} 0 R"
                               "/Resources<</XObject<</F 17 0 R/Z19 19 0 R>>/Shading<</Mal<</ShadingType 1/ColorSpace/DeviceRGB/Function 18 0 R>>>>>>>>")
            hijos.append(f"{6 + 2 * k} 0 R")
        objs[17] = ("/Type/XObject/Subtype/Form/BBox[0 0 200 200]/Group<</S/Transparency/I true>>",
                    "30 30 m 90 190 l 180 60 l h W n " + " ".join(f"{c()} rg {x * 9} 0 14 200 re f" for x in range(20)))
        # 120 formularios, uno dentro de otro, y mil veces: eso para la pagina
        for z in range(19, 140):
            objs[z] = ("/Type/XObject/Subtype/Form/BBox[0 0 200 200]" + (f"/Resources<</XObject<</Z{z + 1} {z + 1} 0 R>>>>" if z < 139 else ""),
                       f"1 0 0 1 .01 0 cm /Z{z + 1} Do " * (1100 if z == 30 else 1) if z < 139 else "0 0 1 1 re f")
        objs[18] = ("/FunctionType 4/Domain[0 1 0 1]/Range[0 1 0 1 0 1]", "{ esto no existe }")
        objs[2] = f"<</Type/Pages/Kids[{' '.join(hijos)}]/Count 6>>"
        open(ruta, "wb").write(varios(objs, "", ""))
        for exe in (EXE, UB):
            res = []
            for orden in ([str(k)] for k in range(1, 7)), (map(str, range(1, 7)),), (map(str, range(6, 0, -1)),):
                que = {}
                for o in orden:
                    pre = tempfile.mkdtemp(dir=TMP)
                    v = subprocess.run([exe, ruta, "160", os.path.join(pre, "s"), *o], capture_output=True, timeout=120)
                    que.setdefault("cae", v.returncode in (0, 1))
                    que["cae"] &= v.returncode in (0, 1)
                    for x in os.listdir(pre):
                        que[x] = open(os.path.join(pre, x), "rb").read()
                res.append(que)
            n += 1
            if not res[0]["cae"] or res[1] != res[0] or res[2] != res[0] or len(res[0]) != 1 + malas.count(False):
                mal += 1
                print("MAL: aplazados en serie", sem, i, os.path.basename(exe), malas, [sorted(q) for q in res])
    return n, mal


def aplazados_caros():
    """Guardar lo de debajo de un recorte no puede costar mucho más que un sombreado sencillo."""
    vuelta = "300 10 m 460 10 590 140 590 300 c 590 460 460 590 300 590 c 140 590 10 460 10 300 c 10 140 140 10 300 10 c h W n"
    rec = "/Shading << /Z << /ShadingType 1 /ColorSpace /DeviceRGB /Domain [0 600 0 600] /Function 5 0 R >> >>"
    fun = {5: ("/FunctionType 4 /Domain [0 600 0 600] /Range [0 1 0 1 0 1]", "{ 600 div exch 600 div dup 2 index mul }")}
    t = []
    for corte in ("", vuelta, "9.5 9.5 580 580 re W n"):
        ruta = os.path.join(TMP, "caros.pdf")
        open(ruta, "wb").write(varios(fun, f"q {corte} /Z sh Q\n" * 100, rec, "0 0 600 600"))
        t.append(min(float(re.search(r'"n":1,"s":([\d.]+)', dibuja(ruta, 1000, EXE, "caros")[1])[1]) for _ in range(3)))
    mal = max(t) > 8 * t[0] + 0.8                  # con holgura: mide tiempos, y el PC puede estar cargado
    if mal:
        print("MAL: aplazados caros", t)
    return 1, int(mal)


def aplazados(sem, cuales=range(70)):
    """Lo de dentro de un recorte de forma libre: donde deja pasar todo, igual que sin él; donde no, lo de antes; y en el
    borde, algo entre lo uno y lo otro. Con pocas cosas, con muchas y con un contenido de más de un MB."""
    n = mal = 0
    L = 120
    ruta = os.path.join(TMP, f"apla{sem}.pdf")
    rec = ("/ExtGState << /A << /ca 0.5 /CA 0.4 >> /N << /ca 1 /CA 1 /BM /Normal >> /D << /BM /Difference >> /M << /BM /Multiply /ca 0.7 >> "
           "/S << /SMask << /S /Luminosity /G 6 0 R >> >> /T << /SMask /None >> >> /XObject << /F 7 0 R /G 8 0 R /K 9 0 R /H 10 0 R >> "
           "/Shading << /Z << /ShadingType 1 /ColorSpace /DeviceRGB /Domain [0 120 0 120] /Function 11 0 R >> >> "
           "/Pattern << /P 12 0 R >>")
    nada = "/Type /XObject /Subtype /Form /BBox [0 0 120 120] /Resources << >>"
    fig = "0.9 0.3 0.1 rg 20 20 50 60 re f 0.1 0.6 0.9 rg 40 40 m 100 50 l 60 110 l f"
    otros = [(nada + " /Group << /S /Transparency /CS /DeviceGray >>", "1 g 0 0 120 120 re f 0.3 g 30 0 40 120 re f"),
             (nada, fig), (nada + " /Group << /S /Transparency /I true >>", fig), (nada + " /Group << /S /Transparency /K true >>", fig),
             (nada.replace("<< >>", "<< /ExtGState << /D << /BM /Difference >> >> >>") + " /Group << /S /Transparency >>", "/D gs " + fig),
             ("/FunctionType 4 /Domain [0 120 0 120] /Range [0 1 0 1 0 1]", "{ 120 div exch 120 div dup 2 index mul }"),
             ("/PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 9 9] /XStep 9 /YStep 9 /Resources << >>", "0.2 0.7 0.3 rg 1 1 5 6 re f")]
    otros = {5: "null", **dict(enumerate(otros, 6))}
    for i in cuales:
        r = random.Random(f"aplazados:{sem}:{i}")
        c = lambda: "%.3f %.3f %.3f" % tuple(r.random() for _ in range(3))
        p = lambda: f"{r.uniform(-10, 130):.2f} {r.uniform(-10, 130):.2f}"

        def forma(k):
            return f"{p()} m " + " ".join(f"{p()} l" for _ in range(k)) + f" {p()} {p()} {p()} c h"

        def cosa(hondo=0):
            x = r.random()
            if x < 0.35:
                return f"{c()} rg {forma(r.randint(1, 5))} {r.choice(('f', 'f*'))}"
            if x < 0.55:
                return f"{c()} RG {r.uniform(0.2, 6):.2f} w {p()} m {p()} l S"
            if x < 0.62:
                return f"{c()} rg {c()} RG /A gs {forma(2)} B /N gs"
            if x < 0.68:
                return f"{r.choice(('/D', '/M'))} gs {c()} rg {forma(3)} f /N gs"
            if x < 0.73:
                return f"q /S gs {c()} rg {forma(3)} f Q"
            if x < 0.76:
                return "/Pattern cs /P scn 20 20 70 80 re f"
            if x < 0.78:
                return "/Z sh"
            if x < 0.90 or hondo > 2:
                return f"q {r.uniform(0.3, 1.2):.2f} 0 0 {r.uniform(0.3, 1.2):.2f} {r.randint(-9, 40)} {r.randint(-9, 40)} cm /{r.choice('FGKH')} Do Q"
            dentro = " ".join(cosa(hondo + 1) for _ in range(r.choice((1, 4, 12))))
            return f"q {forma(3)} {r.choice(('W', 'W*'))} n {dentro} Q"

        fondo = f"{c()} rg 0 0 120 120 re f {c()} rg {forma(3)} f"
        corte = forma(r.randint(2, 6)) + (" 0 0 120 120 re" if r.random() < 0.5 else "")
        grande = i % 14 == 13
        cuerpo = [cosa() for _ in range(r.choice((2, 9, 40)))]
        if grande:                              # lo reparte menudo(), y no puede pasarse del Q
            menudas = [f"{c()} rg {(x := r.randint(0, 460) / 4):.2f} {(y := r.randint(0, 460) / 4):.2f} m {x + 3:.2f} {y:.2f} l {x:.2f} {y + 3:.2f} l f"
                       for _ in range(400)]
            cuerpo = cuerpo[:3] + menudas * (70 if i % 28 == 13 else 14)
        cuerpo = "\n".join(cuerpo)
        detras = f"{c()} rg 90 90 25 25 re f" + ("\n" + "\n".join(menudas) * 50 if grande else "")
        ims = {}
        for k, t in (("viejo", fondo), ("mascara", f"0 g 0 0 120 120 re f 1 g {corte} f*"), ("sin", f"{fondo} q {cuerpo} Q"),
                     ("con", f"{fondo} q {corte} W* n {cuerpo} Q"), ("sigue", f"{fondo} q {corte} W* n {cuerpo}\nQ\n{detras}"),
                     ("puesto", detras)):
            for exe in (EXE, UB) if k in ("con", "sigue") else (EXE,):
                open(ruta, "wb").write(varios(otros, t, rec, "0 0 120 120"))
                ims[k, exe] = dibuja(ruta, L, exe, f"apla{sem}")[2]
        n += 1
        if any(a is None for a in ims.values()):
            mal += 1
            print("MAL: aplazados", sem, i, [k for k, a in ims.items() if a is None])
            continue
        v, s, m = ims["viejo", EXE], ims["sin", EXE], ims["mascara", EXE]
        q = []
        for exe in (EXE, UB):
            a = ims["con", exe]
            d = np.abs(a - s)[m == 255]
            # los recortes de dentro se aplazan mientras quede sitio, y el de fuera también gasta: en algún borde se nota
            d = [0 if (d > 8).sum() <= 240 else d.max(initial=0), np.abs(a - v)[m == 0].max(initial=0)]
            borde = (m > 0) & (m < 255)
            d.append(round(float(np.abs(a - (v + (s - v) * m / 255))[borde].mean()), 1) if borde.any() else 0)
            q.append(d)
            z = ims["sigue", exe]
            q.append([np.abs(z - a)[(ims["puesto", EXE] == 255).all(2)].max(initial=0)])
        if any(d[0] > (12 if grande else 8) or max(d[1:2], default=0) > 2 or max(d[2:3], default=0) > 30 for d in q):
            mal += 1
            print("MAL: aplazados", sem, i, q)
            for t, k in ((f"{fondo} q {corte} W* n {cuerpo} Q", ""), (f"{fondo} q {corte} W* n {cuerpo}\nQ\n{detras}", "s")):
                open(os.path.join(AQUI, "salida", f"aplazados_{sem}_{i}{k}.pdf"), "wb").write(varios(otros, t, rec, "0 0 120 120"))
    return n, mal


def tapado(sem):
    """Varias cosas que tapan toda la página, una sobre otra, dentro de un recorte de forma libre: en el borde solo se ve lo
    de antes y la última, por la parte que le toca. Vale también con dos, y con el recorte de otro nivel."""
    n = mal = 0
    L = 120
    ruta = os.path.join(TMP, f"tapado{sem}.pdf")
    rec = ("/XObject << /F 5 0 R >> /Shading << /Z << /ShadingType 2 /ColorSpace /DeviceRGB /Coords [0 0 120 120] "
           "/Extend [true true] /Function << /FunctionType 2 /Domain [0 1] /N 1 /C0 [1 0 0] /C1 [0 1 0.5] >> >> >>")
    otros = {5: ("/Type /XObject /Subtype /Form /BBox [0 0 120 120] /Resources << >>", "0.2 0.9 0.1 rg 0 0 120 120 re f")}
    for i in range(40):
        r = random.Random(f"tapado:{sem}:{i}")
        c = lambda: "%.3f %.3f %.3f" % tuple(r.random() for _ in range(3))
        p = lambda: f"{r.uniform(-10, 130):.2f} {r.uniform(-10, 130):.2f}"
        corte = f"{p()} m " + " ".join(f"{p()} l" for _ in range(r.randint(2, 5))) + " h" + (" 0 0 120 120 re" if i % 2 else "")
        cosas = [r.choice((f"{c()} rg 0 0 120 120 re f", "/Z sh", "/F Do", f"q {c()} rg -9 -9 200 200 re f Q",
                           f"{c()} RG 300 w 0 60 m 120 60 l S")) for _ in range(r.randint(1, 6))]
        fin = c()
        cosas.append(f"{fin} rg 0 0 120 120 re f")
        cuerpo = "\n".join(cosas)
        if i % 4 > 1:
            cuerpo = f"q {cuerpo} Q"
        fondo = f"{c()} rg 0 0 120 120 re f {c()} rg 10 10 60 70 re f"
        ims = []
        for t, exe in ((fondo, EXE), (f"0 g 0 0 120 120 re f 1 g {corte} f*", EXE), (f"{fin} rg 0 0 120 120 re f", EXE),
                       (f"{fondo} q {corte} W* n {cuerpo} Q", EXE), (f"{fondo} q {corte} W* n {cuerpo} Q", UB)):
            open(ruta, "wb").write(varios(otros, t, rec, "0 0 120 120"))
            ims.append(dibuja(ruta, L, exe, f"tapado{sem}")[2])
        n += 1
        d = None
        if not any(a is None for a in ims):
            v, m, s = ims[:3]
            d = max(np.abs(a - (v + (s - v) * m / 255)).max() for a in ims[3:])
        if d is None or d > 3:
            mal += 1
            print("MAL: tapado", sem, i, d)
    return n, mal


def cajas_a_medias(sem):
    """Recortes rectangulares que no caen en píxeles, uno dentro de otro: igual que con un vértice de más, que obliga a ir
    por la máscara. Y un formulario con una /BBox así, que en la segunda página sale de lo guardado de la primera."""
    n = mal = 0
    ruta = os.path.join(TMP, f"cajas{sem}.pdf")
    for i in range(40):
        r = random.Random(f"cajas:{sem}:{i}")
        t, hondo, borde, pinta = ([], []), 0, np.zeros((40, 40), bool), 0
        for _ in range(r.choice((3, 7, 7, 12, 60))):
            x = r.random()
            if x < 0.35 and hondo < 5:
                u, v = r.uniform(-3, 20), r.uniform(-3, 20)
                w, h = r.choice((r.uniform(5, 45), r.uniform(0.05, 2.5))), r.uniform(5, 45)
                if r.random() < 0.3:
                    u, w = round(u), round(w)
                hondo += 1
                for z in (u, u + w):
                    borde[:, max(0, int(z - 0.01)):max(0, int(z + 0.01) + 1)] = True
                for z in (v, v + h):
                    borde[max(0, 39 - int(z + 0.01)):max(0, 40 - int(z - 0.01))] = True
                t[0].append(f"q {u:.3f} {v:.3f} {w:.3f} {h:.3f} re W n")
                t[1].append(f"q {u:.3f} {v:.3f} m {u + w:.3f} {v:.3f} l {u + w:.3f} {v + h / 2:.3f} l {u + w:.3f} {v + h:.3f} l "
                            f"{u:.3f} {v + h:.3f} l h W n")
                continue
            if x < 0.5 and hondo:
                hondo -= 1
                o = "Q"
            else:
                p = [f"{r.uniform(-5, 45):.3f} {r.uniform(-5, 45):.3f}" for _ in range(r.choice((3, 4, 9)))]
                o = "%.3f %.3f %.3f rg " % tuple(r.random() for _ in range(3)) + p[0] + " m " + " l ".join(p[1:]) + " l f"
                pinta += 1
            t[0].append(o)
            t[1].append(o)
        ims = []
        for exe, o in ((EXE, t[0]), (UB, t[0]), (EXE, t[1])):
            open(ruta, "wb").write(pdf("{0 0 0}", cont="\n".join(o)))
            ims.append(dibuja(ruta, 40, exe, f"cajas{sem}")[2])
        n += 1
        # con más de una cosa dentro, la máscara se aplaza (aplaza.rpgle) y en los bordes ya no sale lo mismo, sino mejor
        mira = ~borde if pinta > 1 else np.ones((40, 40), bool)
        if any(a is None for a in ims) or np.abs(ims[0] - ims[1]).max() > 2 or np.abs(ims[0] - ims[2])[mira].max(initial=0) > 2:
            mal += 1
            print("MAL: cajas a medias", sem, i, [a if a is None else np.abs(a - ims[2]).max() for a in ims])
        flor = "\n".join("%.2f .4 .7 rg %.2f %.2f m " % (r.random(), r.uniform(0, 40), r.uniform(0, 40)) + " ".join(
            " ".join(f"{r.uniform(-9, 49):.2f}" for _ in range(6)) + " c" for _ in range(5)) + " f" for _ in range(9))
        caja = [r.uniform(-3, 9), r.uniform(-3, 9), r.uniform(20, 43), r.uniform(20, 43)]
        d = pdf("{0 0 0}")
        d = d[:d.index(b"xref\n0 7")]
        d = d.replace(b"/Kids[3 0 R]/Count 1", b"/Kids[7 0 R 8 0 R]/Count 2")
        for k in (7, 8):
            d += b"%d 0 obj<</Type/Page/Parent 2 0 R/Contents %d 0 R/Resources<</XObject<</F 11 0 R>>>>>>endobj\n" % (k, k + 2)
            c = b"%f 1 .8 rg 0 0 40 40 re f /F Do 0 %d 20 5 re f" % (k / 9, k)
            d += b"%d 0 obj<</Length %d>>stream\n%s\nendstream endobj\n" % (k + 2, len(c), c)
        d += b"11 0 obj<</Type/XObject/Subtype/Form/BBox[%f %f %f %f]/Length %d>>stream\n%s\nendstream endobj\n" % (
            *caja, len(flor), flor.encode())
        open(ruta, "wb").write(d + b"trailer<</Size 12/Root 1 0 R>>\n%%EOF")
        ims = []
        for exe, pags in ((EXE, "12"), (UB, "12"), (EXE, "2")):
            ims.append(ultima(exe, ruta, 40, os.path.join(TMP, f"cajasf{sem}"), *pags))
        n += 1
        if any(a is None for a in ims) or max(np.abs(a - ims[2]).max() for a in ims[:2]) > 1 or ims[2].std() < 5:
            mal += 1
            print("MAL: formulario repetido", sem, i, [None if a is None or ims[2] is None else np.abs(a - ims[2]).max() for a in ims])
    return n, mal


def fondos(sem):
    """Rectángulos que tapan la página entera, o casi: igual que con un vértice de más en los lados verticales, que obliga
    a rasterizarlos. Los primeros quedan debajo de otros, algunos se transparentan, y la última banda no siempre se llena."""
    n = mal = 0
    ruta = os.path.join(TMP, f"fondos{sem}.pdf")
    rec = "/ExtGState<</A<</ca .5>>/B<</ca 1>>>>"
    for i in range(60):
        r = random.Random(f"fondos:{sem}:{i}")
        W, H = r.choice(((40, 40), (40, 37.3), (33.7, 40), (40, 3), (1, 40)))
        t = [], []
        for _ in range(r.choice((1, 2, 6))):
            x, y = r.choice((0, 0, 0, -5, 0.01, 0.4)), r.choice((0, 0, 0, -5, 0.01, 0.4))
            w = r.choice((W, W, W + 9, W - 0.02, W / 2)) - min(x, 0)
            h = r.choice((H, H, H + 9, H - 0.02, H / 2)) - min(y, 0)
            pre = "q " + r.choice(("", "", "", "/A gs ", "/B gs ", f"0 0 {W} {H / 2:.3f} re W n ", f"0.3 0 {W} {H} re W n "))
            pre += "%.3f %.3f %.3f rg " % (tuple(r.random() for _ in range(3)) if r.random() < 0.8 else (1, 1, 1))
            op = r.choice((" f Q", " f* Q"))
            a, b, c, d = x, y, x + w, y + h
            if r.random() < 0.4:                      # en el otro sentido
                a, c = c, a
            t[0].append(pre + f"{a:.4f} {b:.4f} m {c:.4f} {b:.4f} l {c:.4f} {d:.4f} l {a:.4f} {d:.4f} l h" + op)
            t[1].append(pre + f"{a:.4f} {b:.4f} m {c:.4f} {b:.4f} l {c:.4f} {(b + d) / 2:.4f} l {c:.4f} {d:.4f} l {a:.4f} {d:.4f} l "
                              f"{a:.4f} {(b + d) / 2:.4f} l h" + op)
            for _ in range(r.choice((0, 1, 4))):
                p = [f"{r.uniform(-5, W + 5):.3f} {r.uniform(-5, H + 5):.3f}" for _ in range(3)]
                o = "%.3f %.3f %.3f rg " % tuple(r.random() for _ in range(3)) + p[0] + " m " + " l ".join(p[1:]) + " l f"
                t[0].append(o)
                t[1].append(o)
        lado, ims = r.choice((40, 100, 333)), []
        for exe, o in ((EXE, t[0]), (UB, t[0]), (EXE, t[1])):
            open(ruta, "wb").write(varios({}, "\n".join(o), rec, f"0 0 {W} {H}"))
            ims.append(dibuja(ruta, lado, exe, f"fondos{sem}")[2])
        n += 1
        if any(a is None for a in ims) or max(np.abs(a - ims[2]).max() for a in ims[:2]) > 1:
            mal += 1
            print("MAL: fondos", sem, i, [None if a is None or ims[2] is None else np.abs(a - ims[2]).max() for a in ims])
    return n, mal


def menudos(sem):
    """Contenidos de más de 1 MB de rectángulos trazados, polígonos y letras diminutos. Con y sin miles de blancos seguidos,
    y en uno o en dos streams, tienen que salir casi igual (los trozos se cortan en otro
    sitio); y, de media, parecido a como los pinta un solo hilo, que junta los bordes a su manera (se aparta 7 niveles)."""
    n = mal = 0
    L = 100
    ruta, pre = os.path.join(TMP, f"menudos{sem}.pdf"), os.path.join(TMP, f"menudos_uno{sem}")
    rec, caja = "/Font<</F<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>>>", "0 0 100 100"
    for i in range(6):
        r = random.Random(f"menudos:{sem}:{i}")
        t = ["1 J 1 j 0.05 w 0.96 0.95 0.9 rg 0 0 100 100 re f"]
        for k in range(20000):
            x, y = k % 200 / 2, k // 200 + 0.1
            a = [(x + 0.2 + 0.15 * math.cos(z), y + 0.2 + 0.15 * math.sin(z)) for z in np.arange(8) * math.pi / 4]
            if r.random() < 0.5:
                a.reverse()
            t.append("%.3f %.3f %.3f rg " % tuple(r.random() for _ in range(3)) + " ".join(
                f"{u:.4f} {v:.4f} {'l' if j else 'm'}" for j, (u, v) in enumerate(a)) + " h f")
            z = r.random()                            # vértices repetidos, en mitad de un lado y cerrado dos veces
            t.append(f"{x:.4f} {y:.4f} .4 .4 re S" if z < 0.4 else
                     f"{x:.4f} {y:.4f} m {x + .4:.4f} {y:.4f} l {x + .4:.4f} {y + .4:.4f} l {x:.4f} {y + .4:.4f} l h S" if z < 0.6 else
                     f"{x + .2:.4f} {y:.4f} m {x + .4:.4f} {y:.4f} l {x + .4:.4f} {y + .4:.4f} l {x:.4f} {y + .4:.4f} l "
                     f"{x:.4f} {y:.4f} l {x + .2:.4f} {y:.4f} l h S" if z < 0.8 else
                     f"{x:.4f} {y:.4f} m {x:.4f} {y + .1:.4f} l {x:.4f} {y + .4:.4f} l {x + .4:.4f} {y + .4:.4f} l "
                     f"{x + .4:.4f} {y:.4f} l {x + .4:.4f} {y:.4f} l h S")
            t.append(f"BT /F .1 Tf {r.choice((0, .02))} Tc {r.choice((0, .3))} Tw {x:.4f} {y:.4f} Td (Z{k}-a b) Tj [(uno) -200 (dos)] TJ ET")
        largo = "\n".join(z + (r.choice((" ", "\n", "\r\n", "\0", " \n")) * r.choice((7, 8, 9, 15, 16, 17, 5000))
                               if r.random() < 0.02 else "") for z in t)
        t = "\n".join(t)
        q = t.index("\n", len(t) * 2 // 3)
        # el segundo stream, pequeño o grande: el primero se queda en su sitio y se le añade
        ims = []
        for exe, d in ((EXE, varios({}, t, rec, caja)), (EXE, varios({}, largo, rec, caja)), (UB, varios({}, largo, rec, caja)),
                       (EXE, varios({3: f"<</Type/Page/Parent 2 0 R/Contents[5 0 R 6 0 R 7 0 R]/Resources<<{rec}>>>>",
                                     5: ("", t[:q]), 6: ("", t[q:]), 7: ("", " ")}, "", rec, caja))):
            open(ruta, "wb").write(d)
            ims.append(dibuja(ruta, L, exe, f"menudos{sem}", 120)[2])
        uno = ultima(EXE, ruta, L, pre, "1", un_hilo=True, limite=300) if FIJA else ims[0]
        n += 1
        if uno is None or any(a is None for a in ims) or max(np.abs(a - ims[0]).max() for a in ims) > 12 or np.abs(ims[0] - uno).mean() > 9:
            mal += 1
            print("MAL: menudos", sem, i, [None if any(b is None for b in (a, ims[0], uno)) else
                                           (np.abs(a - ims[0]).max(), np.abs(a - uno).mean()) for a in ims])
    return n, mal


def varios(objs, cont, recursos, caja="0 0 40 40"):
    """Un PDF de una página con esos objetos además de los de siempre (del 5 en adelante; con flujo, (diccionario, datos))."""
    o = {1: "<</Type/Catalog/Pages 2 0 R>>", 2: f"<</Type/Pages/Kids[3 0 R]/Count 1/MediaBox[{caja}]>>",
         3: f"<</Type/Page/Parent 2 0 R/Contents 4 0 R/Resources<<{recursos}>>>>", 4: ("", cont), **objs}
    out, off = b"%PDF-1.7\n", {}
    for n, v in sorted(o.items()):
        off[n] = len(out)
        if isinstance(v, tuple):
            d = v[1] if isinstance(v[1], bytes) else v[1].encode()
            v = b"<<%s/Length %d>>stream\n" % (v[0].encode(), len(d)) + d + b"\nendstream"
        out += b"%d 0 obj\n" % n + (v if isinstance(v, bytes) else v.encode()) + b"\nendobj\n"
    x, m = len(out), max(o) + 1
    out += b"xref\n0 %d\n0000000000 65535 f \n" % m + b"".join(b"%010d 00000 n \n" % off[i] for i in range(1, m))
    return out + b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % (m, x)


def mosaico_azar(r):
    """Un mosaico de rectángulos y su respuesta en un punto cualquiera: celdas de todos los tamaños, con huecos o que pisan a
    las vecinas, giradas o no, con pasos negativos, y fundidas con el fondo o translúcidas."""
    lado = 10 ** r.uniform(-1.3, 1.2)
    paso = [round(lado * r.uniform(0.6, 1.6), 5) for _ in range(2)]
    if r.random() < 0.15:
        paso[r.randrange(2)] = round(r.choice([1, 1, 200]) * r.uniform(20, 60), 3)
    x0, y0 = (round(r.uniform(-1, 1) * p, 5) for p in paso)
    k = r.choice([1, 1, 1, r.uniform(0.4, 1), r.uniform(1, 2.6)])
    caja = [x0, y0, round(x0 + k * paso[0], 5), round(y0 + k * paso[1], 5)]
    g, e = r.choice([0, 0, math.pi / 2, r.uniform(0, 6)]), r.choice([1, 1, -1, 0.7])
    m = [round(v, 5) for v in (math.cos(g), math.sin(g), -e * math.sin(g), e * math.cos(g), r.uniform(-9, 9), r.uniform(-9, 9))]
    figs = []
    for _ in range(r.randint(1, 4)):
        u, v = r.uniform(-0.3, 0.9), r.uniform(-0.3, 0.9)
        x, y = x0 + u * k * paso[0], y0 + v * k * paso[1]
        figs.append(([round(q, 5) for q in (x, y, r.uniform(0.2, 1) * k * paso[0], r.uniform(0.2, 1) * k * paso[1])],
                     [round(r.random(), 2) for _ in range(3)]))
    # Darken, solo si las celdas se ven: el mínimo de las medias no es la media de los mínimos
    modo, alfa = r.choice(["Normal", "Normal", "Multiply", "Screen", "Darken" if min(paso) > 1 else "Normal"]), r.choice([1, 1, 0.4])
    fondo = [round(r.random(), 2) for _ in range(3)]
    sin = r.random() < 0.3
    if sin:
        figs = [(f, figs[0][1]) for f, _ in figs]
    cont = " ".join(("" if sin else "%g %g %g rg " % tuple(c)) + "%.5f %.5f %.5f %.5f re f" % tuple(f) for f, c in figs)
    s = [r.choice([1, 1, -1]) for _ in range(2)]
    dic = (f"/PatternType 1/PaintType {2 if sin else 1}/TilingType 1/BBox[{' '.join('%.5f' % v for v in caja)}]/XStep {s[0] * paso[0]:.5f}"
           f"/YStep {s[1] * paso[1]:.5f}/Matrix[{' '.join('%.5f' % v for v in m)}]/Resources<<>>")
    pon = "/C cs %g %g %g /P scn" % tuple(figs[0][1]) if sin else "/Pattern cs /P scn"
    d = varios({5: (dic, cont)}, "%g %g %g rg 0 0 40 40 re f /G gs %s 0 0 40 40 re f" % (*fondo, pon),
               f"/Pattern<</P 5 0 R>>/ColorSpace<</C[/Pattern/DeviceRGB]>>/ExtGState<</G<</BM/{modo}/ca {alfa}>>>>")

    def color(x, y):
        det = m[0] * m[3] - m[1] * m[2]
        u = ((x - m[4]) * m[3] - (y - m[5]) * m[2]) / det
        v = (-(x - m[4]) * m[1] + (y - m[5]) * m[0]) / det
        u, v = (u - x0) % paso[0] + x0, (v - y0) % paso[1] + y0
        c, a = np.zeros(u.shape + (3,)), np.zeros(u.shape, bool)
        for j in range(math.floor(k), -1, -1):          # las de la izquierda y abajo se pintan antes
            for i in range(math.floor(k), -1, -1):
                p, q = u + i * paso[0], v + j * paso[1]
                en = (p <= caja[2]) & (q <= caja[3])
                for (fx, fy, fw, fh), co in figs:
                    z = en & (p >= fx) & (p < fx + fw) & (q >= fy) & (q < fy + fh)
                    c[z], a[z] = co, True
        b = np.array(fondo)
        f = {"Normal": c, "Multiply": c * b, "Screen": b + c - b * c, "Darken": np.minimum(b, c)}[modo]
        return np.where(a[..., None], b + alfa * (f - b), b)
    return d, color, (paso, k, m, modo, alfa, sin)


def sombreado_azar(r):
    """Un sombreado cualquiera (con `sh` o de patrón, con /BBox, /Background, /Extend, /Domain, matriz y alfa) y su respuesta."""
    tipo, patron = r.choice([1, 2, 2, 3, 3, 4, 5]), r.random() < 0.5
    g, e = r.choice([0, r.uniform(0, 6)]), r.uniform(0.7, 1.3)
    m = [round(v, 5) for v in (e * math.cos(g), e * math.sin(g), -e * math.sin(g), e * math.cos(g),
                               20 - 20 * e * (math.cos(g) - math.sin(g)), 20 - 20 * e * (math.sin(g) + math.cos(g)))]
    dic, alfa = f"/ShadingType {tipo}/ColorSpace/DeviceRGB", r.choice([1, 1, 0.5])
    c0, c1, fo, fondo = ([round(r.random(), 2) for _ in range(3)] for _ in range(4))
    j = lambda q: " ".join("%g" % v for v in q)
    caja = [r.randint(2, 15), r.randint(2, 15), r.randint(20, 38), r.randint(20, 38)] if r.random() < 0.5 else None
    if caja:
        dic += f"/BBox[{j(caja)}]"
    hay_fondo = r.random() < 0.4
    if hay_fondo:
        dic += f"/Background[{j(fo)}]"
    datos, otros = b"", {}
    if tipo == 1:
        lista = [[round(r.random(), 2) for _ in range(5)] for _ in range(3)]
        sel = r.choice(["%s %d index cvi index 6 1 roll pop pop pop pop pop", "%s 5 %d index cvi roll 5 1 roll pop pop pop pop"])
        prog = "add 4.99 mul 2 div " + " ".join(sel % (j(l), 5 + k + ("roll" in sel[:22])) for k, l in enumerate(lista)) + " 4 -1 roll pop"
        a, b = sorted((r.uniform(0, 0.45), r.uniform(0.55, 1)))
        dom = [round(a, 2), round(b, 2), 0.1, 1]
        dic += f"/Domain[{j(dom)}]/Matrix[40 0 0 40 0 0]/Function 7 0 R"
        otros[7] = ("/FunctionType 4/Domain[0 1 0 1]/Range[0 1 0 1 0 1]", "{" + prog + "}")

        def color(u, v):
            u, v = u / 40, v / 40
            k = np.trunc(np.clip((u + v) * 4.99 / 2, 0, 4)).astype(int)
            cs = np.stack([np.array(l[::-1] if "index cvi index" in sel else l[::-1])[k] for l in lista], -1)
            return cs, (u >= dom[0]) & (u <= dom[1]) & (v >= dom[2]) & (v <= dom[3])
    elif tipo < 4:
        ext, d0, d1 = [r.random() < 0.5 for _ in range(2)], round(r.uniform(0, 1), 2), round(r.uniform(1, 2), 2)
        p = [round(r.uniform(5, 35), 1) for _ in range(6)]
        if tipo == 2:
            p = r.choice([p[:4], p[:4], p[:2] * 2])
        else:
            p[2], p[5] = round(r.uniform(0, 15), 1), round(r.uniform(0, 15), 1)
            if r.random() < 0.3:
                p[5] = p[2]
        dic += (f"/Coords[{j(p)}]/Domain[{d0} {d1}]/Extend[{' '.join(str(v).lower() for v in ext)}]"
                f"/Function<</FunctionType 2/Domain[0 2]/N 1/C0[{j(c0)}]/C1[{j(c1)}]>>")

        def color(u, v):
            with np.errstate(all="ignore"):
                if tipo == 2:
                    dx, dy = p[2] - p[0], p[3] - p[1]
                    ss = [((u - p[0]) * dx + (v - p[1]) * dy) / (dx * dx + dy * dy)] if dx or dy else []
                    rad = lambda t: 1
                else:
                    dx, dy, dr = p[3] - p[0], p[4] - p[1], p[5] - p[2]
                    a, b, c = dx * dx + dy * dy - dr * dr, (u - p[0]) * dx + (v - p[1]) * dy + p[2] * dr, (u - p[0]) ** 2 + (v - p[1]) ** 2 - p[2] ** 2
                    q = np.sqrt(b * b - a * c)
                    ss = [np.minimum((b - q) / a, (b + q) / a), np.maximum((b - q) / a, (b + q) / a)] if a else [c / (2 * b)]
                    rad = lambda t: p[2] + t * dr
                cs, hay = np.zeros(u.shape + (3,)), np.zeros(u.shape, bool)
                for t in ss:
                    si = np.isfinite(t) & (rad(t) >= 0) & ((t >= 0) | ext[0]) & ((t <= 1) | ext[1])
                    w = d0 + np.clip(np.where(si, t, 0), 0, 1) * (d1 - d0)
                    cs[si] = np.clip(np.array(c0) + w[..., None] * (np.array(c1) - np.array(c0)), 0, 1)[si]
                    hay |= si
                return cs, hay
    else:
        pt = np.array([[4, 5], [36, 9], [8, 35], [33, 31]], float) + [[r.uniform(-3, 3) for _ in "xy"] for _ in range(4)]
        q = np.round(pt / 40 * 65535).astype(int)
        pt, col = q * 40 / 65535, np.array([c0, c1, fo, fondo])[:, ::-1]
        col = np.round(col * 255) / 255
        b = [struct.pack(">HH3B", *q[i], *np.round(col[i] * 255).astype(int)) for i in range(4)]
        dic += "/BitsPerCoordinate 16/BitsPerComponent 8/Decode[0 40 0 40 0 1 0 1 0 1]"
        dic += "/VerticesPerRow 2" if tipo == 5 else "/BitsPerFlag 8"
        datos = b"".join(b) if tipo == 5 else b"\0" + b"\0".join(b[:3]) + b"\1" + b[3]

        def color(u, v):
            cs, hay = np.zeros(u.shape + (3,)), np.zeros(u.shape, bool)
            for t in ((0, 1, 2), (1, 2, 3)):
                (ax, ay), (bx, by), (cx, cy) = pt[list(t)]
                d = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
                a, b = ((by - cy) * (u - cx) + (cx - bx) * (v - cy)) / d, ((cy - ay) * (u - cx) + (ax - cx) * (v - cy)) / d
                si = (a >= 0) & (b >= 0) & (a + b <= 1)
                cs[si], hay = (np.stack([a, b, 1 - a - b], -1) @ col[list(t)])[si], hay | si
            return cs, hay
    pinta = "/Pattern cs /P scn 3 3 34 34 re f" if patron else f"{j(m)} cm /S sh"
    d = varios({5: (dic, datos) if tipo > 3 else f"<<{dic}>>", 6: f"<</PatternType 2/Shading 5 0 R/Matrix[{j(m)}]>>", **otros},
               f"{j(fondo)} rg 0 0 40 40 re f /G gs {pinta}", f"/Shading<</S 5 0 R>>/Pattern<</P 6 0 R>>/ExtGState<</G<</ca {alfa}>>>>")

    def todo(x, y):
        det = m[0] * m[3] - m[1] * m[2]
        u = ((x - m[4]) * m[3] - (y - m[5]) * m[2]) / det
        v = (-(x - m[4]) * m[1] + (y - m[5]) * m[0]) / det
        cs, hay = color(u, v)
        if caja:
            hay = hay & (u >= caja[0]) & (u <= caja[2]) & (v >= caja[1]) & (v <= caja[3])
        if patron:
            if hay_fondo:
                cs, hay = np.where(hay[..., None], cs, np.array(fo)), np.ones(u.shape, bool)
            hay = hay & (x >= 3) & (x <= 37) & (y >= 3) & (y <= 37)
        b = np.array(fondo)
        return np.where(hay[..., None], b + alfa * (cs - b), b)
    return d, todo, (tipo, "patrón" if patron else "sh", caja, hay_fondo, alfa)


def prueba_patrones(sem):
    """Mosaicos al azar contra la cuenta punto a punto, y sombreados con /BBox, /Background y sin largo."""
    r = random.Random(sem)
    casos = mal = 0
    L, S = 120, 8
    e = (np.arange(L * S) + 0.5) * 40 / (L * S)
    x, y = np.meshgrid(e, 40 - e)
    x, y = (q + (np.random.default_rng(k).random(q.shape) - 0.5) * 40 / (L * S) for k, q in enumerate((x, y)))     # celdas menores que el paso

    def mira(nombre, d, esp, tope, corre=False):
        """Con corre, vale tambien lo que saldria con los bordes corridos medio pixel: los de las celdas de un mosaico van al mas cercano."""
        nonlocal casos, mal
        ruta = os.path.join(TMP, f"p{sem}.pdf")
        open(ruta, "wb").write(d)
        ancha = np.pad(esp, ((S // 2, S // 2), (S // 2, S // 2), (0, 0)), mode="edge")
        media = lambda e: e.reshape(L, S, L, S, 3).mean((1, 3)).reshape(L // 4, 4, L // 4, 4, 3).mean((1, 3)) * 255
        corridos = [media(ancha[i:i + L * S, j:j + L * S]) for i in (0, S // 2, S) for j in (0, S // 2, S)] if corre else []
        esp = esp.reshape(L, S, L, S, 3).mean((1, 3)) * 255
        for exe in (EXE, UB):
            rc, sal, img = dibuja(ruta, L, exe, f"p{sem}")
            casos += 1
            b = lambda a: a.reshape(L // 4, 4, L // 4, 4, 3).mean((1, 3))      # de cuatro en cuatro píxeles
            peor = 999 if img is None else np.abs(b(img) - b(esp)).max()
            if tope < peor < 999 and corre and max((b(img) - np.max(corridos, 0)).max(), (np.min(corridos, 0) - b(img)).max()) <= 8:
                continue
            if peor > tope:
                mal += 1
                print(f"MAL semilla {sem} {nombre} {os.path.basename(exe)}: {peor:.1f}", sal[-120:].strip() if img is None else "")
                open(os.path.join(AQUI, "salida", f"mal_{sem}_{casos}.pdf"), "wb").write(d)
    for i in range(40):
        d, color, que = mosaico_azar(r)
        mira(f"mosaico {i} {que}", d, color(x, y), 32 if que[3] == "Darken" else 16, True)
    for i in range(60):
        d, color, que = sombreado_azar(r)
        mira(f"sombreado {i} {que}", d, color(x, y), 40)           # los bordes van por el centro del píxel
    # un trazo dentro de la celda no descoloca lo que esperaba fuera, y una línea sin grueso se ve aunque la celda sea pequeña
    for lado in (3, 9):
        d = varios({5: (f"/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 {lado} {lado}]/XStep {lado}/YStep {lado}/Resources<<>>",
                        f"0 1 0 RG 0 w 0 1.5 m {lado} 1.5 l S")},
                   "1 0 0 rg 4 4 7 7 re f 0 0 1 rg 30 2 6 30 re f /Pattern cs /P scn 13 4 12 30 re f", "/Pattern<</P 5 0 R>>")
        esp = np.ones(x.shape + (3,))
        esp[(x > 4) & (x < 11) & (y > 4) & (y < 11)] = 1, 0, 0
        esp[(x > 30) & (x < 36) & (y > 2) & (y < 32)] = 0, 0, 1
        esp[(x > 13) & (x < 25) & (y > 4) & (y < 34) & (abs(y % lado - 1.5) < 1 / 6)] = 0, 1, 0
        mira(f"trazo en una celda de {lado}", d, esp, 24)
    return casos, mal, 0


def prueba_largos(sem):
    """Caminos y series de recortes de cientos de KB, que se leen por trozos: tienen que salir igual con un hilo. Y miles
    de agujas más finas que un píxel (raFina), contra una cuenta por muestras: las amontonadas (4, 8 y 9),
    casi exactas, y con más margen las que van por raDensa (3, 6 y 7)."""
    n = mal = 0
    L = 200
    if not FIJA:
        print("largos: aqui no se puede fijar un nucleo. Se saltan los 9 caminos y recortes larguisimos, y lo menudo no se compara con un solo hilo")
    for i in range(9 if FIJA else 0):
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
        uno = ultima(EXE, ruta, L, os.path.join(TMP, f"uno{sem}"), "1", un_hilo=True, limite=300)
        for exe in (EXE, UB):
            n += 1
            rc, sal, a = dibuja(ruta, L, exe, f"largo{sem}")
            dif = 999 if a is None or uno is None else np.abs(a - uno).max()
            if dif > 1:                               # el redondeo del último bit puede cambiar
                mal += 1
                print("MAL", sem, i, os.path.basename(exe), dif, hex(rc & 0xffffffff), sal[-90:].strip())
                open(os.path.join(AQUI, "salida", f"largo_{sem}_{i}.pdf"), "wb").write(open(ruta, "rb").read())
    # un trozo que se queda a medias en un BMC sin cerrar no cuenta el recorte vacío que viene después
    ruta = os.path.join(TMP, f"largo{sem}_vacio.pdf")
    cor = "".join(f"{100 - j} 0 m 300 {100 - j} l 100 300 l -100 {100 + j} l h W n 0.{j} 0.2 0.3 rg 0 0 200 200 re f\n" for j in range(1, 10))
    cont = cor + "/A BMC 0 0 200 200 re W n 0 0.4 0.8 rg 0 0 200 200 re f\n-43 280 m -42 280 l -43 281 l h W n 1 0 0 rg 0 0 200 200 re f\n"
    open(ruta, "wb").write(pdf("{0 0 0}", caja=f"0 0 {L} {L}", cont=cont + "0 0 200 200 re W n\n" * 32000 + "EMC"))
    for exe in (EXE, UB):
        n += 1
        rc, sal, a = dibuja(ruta, L, exe, f"largo{sem}")
        if a is None or np.abs(a[100, 100].astype(int) - (0, 102, 204)).max() > 1:
            mal += 1
            print("MAL", sem, "vacio", os.path.basename(exe), None if a is None else a[100, 100], hex(rc & 0xffffffff), sal[-90:].strip())
    L, S = 48, 24
    for i in range(12):                              # las dos últimas, con cuadros enganchados por un tramo de ida y vuelta
        r = np.random.default_rng((sem, i))
        N = 20000
        a, b = r.uniform(-6, L + 6, (N, 2)), r.uniform(-6, L + 6, (N, 2))
        ancho = 10 ** r.uniform(-3.5, -2 if i < 8 else 0 if i < 10 else -2.5, N)
        if i % 5 == 4:                                # casi todas iguales
            a, b = a[:1] + np.arange(N)[:, None] * 1e-3, b[:1] + np.arange(N)[:, None] * 7e-4
        b += np.where(abs(b - a) < 0.1, 0.2, 0)       # las verticales y horizontales se ven aunque no tengan anchura
        d = b - a
        nor = np.stack([-d[:, 1], d[:, 0]], 1) / np.maximum(np.hypot(*d.T), 1e-9)[:, None] * ancho[:, None]
        cuadros = []
        if i > 9:                                     # de dos en dos, casi iguales
            a[1::2], b[1::2], nor[1::2] = a[::2] + 0.02, b[::2] + 0.02, nor[::2]
            cu = r.uniform(4, L - 12, (6, 1, 2)).round(2) + np.array([(0, 0), (8, 0), (8, 8), (0, 8)])
            cuadros = [(cu[:, j], cu[:, (j + 1) % 4]) for j in range(4)]
        q = np.stack([a - nor, b, a + nor] if i % 2 else [a - nor, b - nor, b + nor, a + nor], 1)
        if i % 4 == 3 and i < 10:                                # con sentidos mezclados
            q[::7] = q[::7, ::-1]
        q = np.round(q, 4)
        par = i == 6
        v = np.zeros((L * S, L * S + 1), int)
        c = (np.arange(L * S) + 0.5) / S
        for p0, p1 in [(q[:, j], q[:, (j + 1) % q.shape[1]]) for j in range(q.shape[1])] + cuadros:
            for f, y in enumerate(c):
                z = (p0[:, 1] > y) != (p1[:, 1] > y)
                x = p0[z, 0] + (y - p0[z, 1]) * (p1[z, 0] - p0[z, 0]) / (p1[z, 1] - p0[z, 1])
                np.add.at(v[f], np.searchsorted(c, x), np.where(p1[z, 1] > p0[z, 1], 1, -1))
        v = np.cumsum(v, 1)[::-1, :-1]
        v = (v % 2 != 0 if par else v != 0).reshape(L, S, L, S).mean((1, 3))
        ruta = os.path.join(TMP, f"agujas{sem}_{i}.pdf")
        trazos = [" ".join(f"{x:.4f} {y:.4f} {'l' if j else 'm'}" for j, (x, y) in enumerate(p)) for p in q]
        for j in range(6 if cuadros else 0):          # aguja, cuadro, aguja de al lado, y vuelta por los mismos puntos
            p, o = q[j * 600], q[j * 600 + 1]
            trazos[j * 600] = " ".join(f"{x:.4f} {y:.4f} {'l' if k else 'm'}" for k, (x, y) in enumerate(
                [*p, p[0], *cu[j], cu[j][0], *o, o[0], cu[j][0], p[0]])) + " h"
            trazos[j * 600 + 1] = ""
        open(ruta, "wb").write(pdf("{0 0 0}", caja=f"0 0 {L} {L}", cont="\n".join(trazos) + (" f*" if par else " f")))
        for exe in (EXE, UB):
            n += 1
            rc, sal, im = dibuja(ruta, L, exe, f"largo{sem}")
            dif = 999 if im is None else np.abs(im[..., 0] - 255 * (1 - v)).mean()
            if dif > (1 if i in (4, 8, 9) else 7 if i in (3, 6, 7) else 5) or im is not None and any((dibuja(ruta, L, exe, f"largo{sem}")[2] != im).any() for _ in range(3)):
                mal += 1
                print("MAL agujas", sem, i, os.path.basename(exe), f"{dif:.2f}", hex(rc & 0xffffffff), sal[-90:].strip())
    c, m = menudos(sem)
    return n + c, mal + m, 0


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
    peor = (0, -1, "")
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
        inicio = time.perf_counter()
        try:
            rc = dibuja(ruta, 64, UB, f"r{sem}", 25)[0]
        except subprocess.TimeoutExpired:
            rc = "cuelgue"
        except (ValueError, IndexError):
            rc = "ppm roto"
        segundos = time.perf_counter() - inicio
        if segundos > peor[0]:
            peor = (segundos, i, hashlib.sha256(d).hexdigest())
        if rc not in (0, 1):
            mal += 1
            print("MAL", sem, i, rc if isinstance(rc, str) else hex(rc & 0xffffffff),
                  f"{segundos:.3f} s", hashlib.sha256(d).hexdigest(), flush=True)
            open(os.path.join(AQUI, "salida", f"cae_{sem}_{i}.pdf"), "wb").write(d)
    print(f"roto semilla {sem}, más lento {peor[1]} en {peor[0]:.3f} s, sha256 {peor[2]}", flush=True)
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


def prueba_envueltos(sem):
    """Las vías rápidas con algo puesto encima (opacidad, fusión, máscara suave, la página girada...), contra lo mismo escrito
    de forma que vaya por el camino general: con el recorte partido en franjas, o con un gs que no existe entre medias."""
    n = mal = 0
    L = 200
    ruta = os.path.join(TMP, f"env{sem}.pdf")
    nulos = {k: "null" for k in range(5, 24)}

    def mira(que, objs, rec, a, b, tope, media):
        """a y b, dibujados, difieren como mucho en `tope` en el 98 % de los píxeles y en `media` de media."""
        nonlocal n, mal
        n += 1
        im = []
        for exe, t in ((EXE, a), (UB, a), (EXE, b)):
            open(ruta, "wb").write(varios({**nulos, **objs}, t, rec, f"0 0 {L} {L}"))
            im.append(dibuja(ruta, L, exe, f"env{sem}")[2])
        if any(x is None for x in im):
            mal += 1
            print("MAL: envueltos", sem, que, [x is None for x in im])
        else:
            for x in im[:2]:
                d = np.abs(x - im[2]).max(2)
                if np.percentile(d, 98) > tope or d.mean() > media:
                    mal += 1
                    print("MAL: envueltos", sem, que, np.percentile(d, 98), d.max(), round(float(d.mean()), 3))
                    open(os.path.join(AQUI, "salida", f"envuelto_{sem}_{n}.pdf"), "wb").write(varios({**nulos, **objs}, a, rec, f"0 0 {L} {L}"))
                    break

    suave = {20: ("/Type /XObject /Subtype /Form /BBox [0 0 200 200] /Resources << /Shading << /E << /ShadingType 2 /ColorSpace "
                  "/DeviceGray /Coords [20 0 170 60] /Extend [true true] /Function << /FunctionType 2 /N 1 /Domain [0 1] /C0 [0] "
                  "/C1 [1] >> >> >> >> /Group << /S /Transparency /CS /DeviceGray >>", "/E sh")}
    gs = ("/ExtGState << /A << /ca 0.6 /CA 0.6 >> /M << /BM /Multiply >> /P << /BM /Screen >> /D << /BM /Difference >> "
          "/B << /BM /Multiply /ca 0.7 /CA 0.7 >> /S << /SMask << /S /Luminosity /G 20 0 R >> >> "
          "/T << /BM /Screen /SMask << /S /Luminosity /G 20 0 R >> >> >>")
    tinte = "0.7 0.9 0.4 rg 0 0 200 200 re f 0.2 0.5 0.9 rg 0 0 90 200 re f "
    num = lambda *v: " ".join("%.4f" % x for x in v)
    for i in range(36):                                 # sombreados con una función PostScript
        r = random.Random(f"envueltos:{sem}:{i}")
        k = "%.3f %.3f" % (r.uniform(0.2, 3), r.uniform(0.2, 3))
        base = ["{ 2 copy mul 3 1 roll %s 3 -1 roll mul exch pop sin abs exch 1 index mul }" % k,
                "{ 2 copy mul %s mul mul 57 mul sin abs 3 1 roll 2 copy sub abs 3 1 roll add 2 div }" % k,
                "{ 2 copy add 2 div 3 1 roll }"][i % 3]
        esp, comp, f1 = r.choice([("/DeviceRGB", 3, None), ("/DeviceRGB", 3, "lista"), ("/DeviceCMYK", 4, None), ("/DeviceGray", 1, None),
                                  ("[/CalRGB << /WhitePoint [0.95 1 1.09] /Gamma [1.8 1.8 1.8] >>]", 3, None)])
        fn = base[:-1] + {3: "}", 4: " 0.1 }", 1: " pop pop }"}[comp]
        d = "/FunctionType 4 /Domain [0 1 0 1] /Range [%s]"
        objs = dict(suave)
        objs[21] = (d % " ".join(["0 1"] * comp), fn)
        cual = "21 0 R"
        if f1:
            for q, t in enumerate((" pop pop }", " pop exch pop }", " exch pop exch pop }")):
                objs[22 + q] = (d % "0 1", base[:-1] + t)
            cual = "[22 0 R 23 0 R 24 0 R]"
        m = num(r.uniform(120, 260), r.uniform(-60, 60), r.uniform(-60, 60), r.uniform(120, 260), r.uniform(-30, 40), r.uniform(-30, 40))
        caja = "/BBox [15 25 180 170]" if i % 4 == 1 else ""
        fondo = "/Background [%s]" % " ".join("0.3" for _ in range(comp)) if i % 2 else ""
        rec = (f"{gs} /Shading << /Z << /ShadingType 1 /ColorSpace {esp} /Domain [0 1 0 1] /Matrix [{m}] /Function {cual} {caja} {fondo} >> >> "
               f"/Pattern << /Q << /PatternType 2 /Shading << /ShadingType 1 /ColorSpace {esp} /Domain [0 1 0 1] /Matrix [{m}] /Function {cual} {fondo} >> >> >>")
        pone = "/%s gs " % r.choice("AMPDBST")
        if i % 3 == 2:                                  # como patrón, en un camino cualquiera
            pts = [num(r.uniform(-10, 210), r.uniform(-10, 210)) for _ in range(r.randint(4, 7))]
            que = "/Pattern cs /Q scn " + pts[0] + " m " + " ".join(p + " l" for p in pts[1:]) + r.choice((" f", " f*"))
        else:
            que = "/Z sh"
        franjas = " ".join(f"q 0 {y} 200 40 re W n {que} Q" for y in range(0, 200, 40))
        mira(f"sombreado {i} {esp} {f1} {pone}", objs, rec, f"{tinte} q {pone} {que} Q", f"{tinte} q {pone} {franjas} Q", 2, 0.3)

    for i in range(8):                                  # contenidos de varios MB con marcas y capas, contra lo mismo sin ellas
        r = random.Random(f"envueltos:marcas:{sem}:{i}")
        puntos = i % 2                                  # millones de puntos del mismo color (masa), o cosas menudas (menudo)
        frase = lambda: (f"{r.randint(100, 1900)} {r.randint(100, 1900)} m {r.randint(100, 1900)} {r.randint(100, 1900)} l S\n" if puntos else
                         f"q {r.random():.2f} .4 .6 rg {num(*(r.uniform(5, 180) for _ in range(2)))} {r.randint(1, 9)} 3 re f Q\n")
        nada = ("/P <</MCID 7 /ActualText (a \\) >> Tj) /A [<</B<41>>>]>> BDC", "/Span BMC", "/X MP", "/Y <</Z 1>> DP", "EMC", "/OC /Ve BDC", "EMC")
        con, sin, abiertas = [], [], []
        for j in range(60000):
            t = frase()
            if r.random() < 0.002:
                m = r.choice(nada + ("/OC /NoVe BDC",) * (i > 3))
                con.append(m + "\n")
                if m == "EMC":
                    abiertas and abiertas.pop()
                elif m[-1] == "C":
                    abiertas.append("NoVe" in m)
            con.append(t)
            if not any(abiertas):
                sin.append(t)
        pre = "0.1 0 0 0.1 0 0 cm 1 J 6 w 0.8 0.2 0.1 RG\n" if puntos else ""
        capas = "/Properties << /Ve 22 0 R /NoVe 23 0 R >>"
        objs = {1: "<</Type/Catalog/Pages 2 0 R/OCProperties<</OCGs[22 0 R 23 0 R]/D<</OFF[23 0 R]>>>>>>", 22: "<</Type/OCG/Name(a)>>", 23: "<</Type/OCG/Name(b)>>"}
        mira(f"marcas {i}", objs, capas, pre + "".join(con), pre + "".join(sin), *((1, 0.3) if puntos else (8, 0.8)))    # el redondeo, según cómo se repartan

    for i in range(18):                                 # recortes seguidos, con la página girada o sin girar
        r = random.Random(f"envueltos:recortes:{sem}:{i}")
        g = math.radians(r.choice((0, 7, 30, 45, 100)))
        c, z = math.cos(g) * 0.8, math.sin(g) * 0.8
        cm = num(c, z, -z, c, 100 - 100 * c + 100 * z, 100 - 100 * z - 100 * c)
        pone = ("", "/A gs ", "/M gs ", "/P gs ", "/B gs ", "/D gs ")[i % 6]
        t = []
        for j in range(40):
            a, R = r.uniform(0, 7), 130 - 2.4 * j
            q = [(100 + R * math.cos(a + b * 2 * math.pi / 9), 100 + R * math.sin(a + b * 2 * math.pi / 9)) for b in range(9)]
            t.append(" ".join(num(*p) + (" l" if b else " m") for b, p in enumerate(q)) + " h W n")
            pag = r.choice(("0 0 200 200 re f", "0 0 m 200 0 l 200 200 l 0 200 l h f", "-9 -5 230 220 re f", "-90 100 m 100 290 l 290 100 l 100 -90 l f*"))
            t.append(num(*(r.random() for _ in range(3))) + " rg " + pag)
            if j % 13 == 12 and i % 2:
                t.append("0.9 0.2 0.1 rg 90 90 7 7 re f")
        mira(f"recortes {i} {pone}", suave, gs, f"{tinte} q {cm} cm 0 0 200 200 re W n {pone}" + "\n".join(t) + " Q",
             f"{tinte} q {cm} cm 0 0 200 200 re W n {pone}" + "\nBT ET\n".join(t) + " Q", 40, 2)      # paso a paso, los bordes dejan ver los de debajo

    for i in range(12):                                 # contenidos de más de un MB, y muchos puntos de un color
        r = random.Random(f"envueltos:largo:{sem}:{i}")
        pone = "/%s gs " % "SMPTBA"[i % 6]
        t = []
        puntos = i >= 6
        for j in range(26000 if not puntos else 45000):
            x, y = r.uniform(0, 198), r.uniform(0, 198)
            if puntos:
                t.append(f"{x:.3f} {y:.3f} m {x + 1:.3f} {y + r.random():.3f} l S")
            else:
                t.append(f"{r.random():.3f} {r.random():.3f} {r.random():.3f} rg {x:.3f} {y:.3f} m {x + 6:.3f} {y + 1:.3f} l {x + 2:.3f} {y + 5:.3f} l f")
        ini = f"{tinte} q {pone} 0.8 0.3 0.6 RG 0.7 w 1 J "
        b = "\n".join(v + ("\n/Nada gs" if j % 12 == 11 else "") for j, v in enumerate(t))
        mira(f"largo {i} {pone}", suave, gs, ini + "\n".join(t) + " Q", ini + b + " Q", 6, 2)

    for i in range(12):                                 # trazos paralelos que no se pisan: la máscara y la fusión, por fuera
        r = random.Random(f"envueltos:trazos:{sem}:{i}")
        g, w = r.uniform(0, 3), r.uniform(1.5, 5)
        ux, uy = math.cos(g), math.sin(g)
        t = "0 J " + " ".join(f"{num(*(r.random() for _ in range(3)))} RG {w:.3f} w {num(100 + j * (w + 2) * -uy - 200 * ux, 100 + j * (w + 2) * ux - 200 * uy)} m "
                              f"{num(100 + j * (w + 2) * -uy + 200 * ux, 100 + j * (w + 2) * ux + 200 * uy)} l S" for j in range(-90, 90))
        pone = ("/S gs ", "/M gs ", "/P gs ")[i % 3]
        objs = {**suave, 21: ("/Type /XObject /Subtype /Form /BBox [0 0 200 200] /Resources << >> /Group << /S /Transparency /I true >>", t)}
        mira(f"trazos {i} {pone}", objs, gs + " /XObject << /G 21 0 R >>", f"{tinte} q {pone} {t} Q", f"{tinte} q {pone} /G Do Q", 8, 3)

    for i in range(4):                                  # una imagen enorme que no va derecha, y la misma ya reducida
        r = random.Random(f"envueltos:imagen:{sem}:{i}")
        x = np.linspace(0, r.uniform(9, 30), 4200)
        a = (127 + 80 * np.sin(x)[None] * np.cos(x * r.uniform(0.3, 1))[:, None]
             + 40 * ((np.arange(4200) // 350) % 2)[None] * ((np.arange(4200) // 420) % 2)[:, None]).astype(np.uint8)
        im = lambda t: ("/Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace /DeviceGray /BitsPerComponent 8 /Filter /FlateDecode"
                        % t.shape[::-1], zlib.compress(t.tobytes(), 1))
        g = math.radians(r.choice((90, 180, r.uniform(1, 89), r.uniform(100, 350))))
        c, z = 130 * math.cos(g), 130 * math.sin(g)
        pone = f"{tinte} q {num(c, z, -z, c, 100 - c / 2 + z / 2, 100 - z / 2 - c / 2)} cm "
        objs = {**suave, 21: im(a), 22: im(a.reshape(700, 6, 700, 6).mean((1, 3)).round().astype(np.uint8))}
        mira(f"imagen {i}", objs, gs + " /XObject << /G 21 0 R /P 22 0 R >>", pone + "/G Do Q", pone + "/P Do Q", 5, 1)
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
    lotes = range(base, base + (6 if que in ("funciones", "bucles", "roto", "jbig2", "patrones") else 1))
    with ThreadPoolExecutor(int(os.environ.get("HILOS", 6))) as ex:
        res = list(ex.map(f, lotes))
    n, mal, salt = map(sum, zip(*res))
    print(f"{que}: {n} pruebas, {mal} mal" + (f" ({salt} programas descartados por desbordar enteros o dividir por 0)" if salt else ""))
    sys.exit(mal > 0)
