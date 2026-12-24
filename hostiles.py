"""PDF malintencionados: python hostiles.py [corpus|propios|mutar] [opciones]

corpus  Los casos y el fuzzing de hostil.py de la arena, con el binario normal y con el de comprobaciones, y los limites de
        medir/estabilidad.py: 45 s y 24 GB. Cada PDF acaba en aguanta, cierre, cuelgue o memoria. Sin --semilla, el corpus
        de siempre; con ella, el de esa ronda (--n cambia cuantos ficheros de fuzzing).
propios Lo mismo con otras bombas, hechas aqui: muchas pequenas, anidadas o apiladas.
mutar   PDF sanos (los de --de, ficheros o carpetas) con bytes, numeros o trozos cambiados, a lado 200 y con el binario de
        comprobaciones (--exe para otro). Tambien cambia por dentro los streams Flate y los vuelve a comprimir, para llegar
        a los operadores. Guarda los que fallan en salida/malos.

En Windows la memoria es el maximo de la que ha pedido el proceso (PeakPagefileUsage); fuera, la que ha ocupado.
"""
import argparse
import ctypes
import os
import random
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
import zlib
from concurrent.futures import ThreadPoolExecutor

AQUI = os.path.dirname(os.path.abspath(__file__))
ARENA = os.path.abspath(os.environ.get("ARENA68", os.environ.get("ARENA", os.path.join(AQUI, "pdf-arena"))))
SUF = ".exe" if os.name == "nt" else ""
EXE = os.path.join(AQUI, "bin", "fiuuboom" + SUF)
UB = os.path.join(AQUI, "bin", "fiuuboom_ub" + SUF)
ASAN = os.path.join(AQUI, "bin", "fiuuboom_asan" + SUF)          # si esta: ver compila.sh
INFORME = re.compile(rb"AddressSanitizer|runtime error:|SUMMARY: ")
MEMORIA = 24 << 30
MALOS = os.path.join(AQUI, "salida", "malos")

if os.name == "nt":
    class Cuentas(ctypes.Structure):
        _fields_ = [("cb", ctypes.c_uint32), ("fallos", ctypes.c_uint32)] + [
            (n, ctypes.c_size_t) for n in ("pico_ram", "ram", "a", "b", "c", "d", "pedida", "pico_pedida")]


def memoria(proc):
    """Lo maximo que ha pedido el proceso hasta ahora (tambien cuando ya ha acabado); 0 si no se sabe."""
    if os.name != "nt":
        try:
            r = subprocess.run(["ps", "-o", "rss=", "-p", str(proc.pid)], capture_output=True, text=True)
            return int(r.stdout or 0) * 1024
        except (OSError, ValueError):
            return 0
    c = Cuentas()
    c.cb = ctypes.sizeof(c)
    f = ctypes.windll.kernel32.K32GetProcessMemoryInfo
    f.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_uint32]
    return c.pico_pedida if f(int(proc._handle), ctypes.byref(c), c.cb) else 0


def ejecuta(exe, pdf, lado, limite, pag="1"):
    """(estado, segundos, MB, lo ultimo que dijo)"""
    with tempfile.TemporaryDirectory(prefix="host_", ignore_cleanup_errors=True) as d:
        t = time.perf_counter()
        proc = subprocess.Popen([exe, pdf, str(lado), os.path.join(d, "x"), pag], stdout=subprocess.PIPE,
                                stderr=subprocess.STDOUT)
        sale = []
        lee = threading.Thread(target=lambda: sale.append(proc.stdout.read()))
        lee.start()
        estado, pico = "aguanta", 0
        while proc.poll() is None:
            pico = max(pico, memoria(proc))
            if pico > MEMORIA:
                estado = "memoria"
            elif time.perf_counter() - t > limite:
                estado = "cuelgue"
            if estado != "aguanta":
                proc.kill()
                break
            try:
                proc.wait(0.05)
            except subprocess.TimeoutExpired:
                pass
        proc.wait()
        s = time.perf_counter() - t
        if os.name == "nt":
            pico = max(pico, memoria(proc))
        lee.join()
        if estado == "aguanta" and proc.returncode not in (0, 1, 2):
            estado = "cierre"
        informe = [l for l in sale[0].splitlines() if INFORME.search(l)]
        if informe and estado == "aguanta":               # el detector acaba con un 1, como un error limpio
            return "detector", s, pico / 2**20, informe[-1].decode("latin1")
        lineas = sale[0].decode("latin1").strip().splitlines()
        dice = lineas[-1] if lineas else ""
        if estado == "cierre":
            dice = "rc %x " % (proc.returncode & 0xffffffff) + dice
        return estado, s, pico / 2**20, dice


def propios(out):
    """Mas bombas, que no estan en el corpus de la arena: aqui el tope tiene que ser de todo el documento, no de cada stream"""
    sys.path.insert(0, ARENA)
    import hostil as h
    os.makedirs(out, exist_ok=True)

    def bomba(mb, medio=b"\0" * (1 << 20)):
        c = zlib.compressobj(9)
        return b"".join(c.compress(medio) for _ in range(mb)) + c.flush()

    def guarda(nombre, o):
        with open(os.path.join(out, nombre + ".pdf"), "wb") as f:
            f.write(h.ensamblar(o, 1))
    fl = b"/Filter /FlateDecode "
    o = h.pagina_simple(b"")
    o[3] = o[3].replace(b"/Contents 4 0 R", b"/Contents [" + b"4 0 R " * 200 + b"]")
    o[4] = h.flujo(bomba(200, b" " * (1 << 20)), fl)
    guarda("contenidos_bomba", o)
    im = b"/Type /XObject /Subtype /Image /Width 17000 /Height 17000 /BitsPerComponent %d /ColorSpace /%s " + fl
    o = h.pagina_simple(b" ".join(b"q 100 0 0 100 0 0 cm /I%d Do Q" % i for i in range(40)),
                        b"/XObject << " + b" ".join(b"/I%d %d 0 R" % (i, 10 + i) for i in range(40)) + b" >>")
    datos = bomba(276 * 3)
    for i in range(40):
        o[10 + i] = h.flujo(datos, im % (8, b"DeviceRGB"))
    guarda("imagenes_enormes", o)
    datos = bomba(35)
    for i in range(40):
        o[10 + i] = h.flujo(datos, im % (1, b"DeviceGray"))
    guarda("imagenes_de_un_bit", o)
    o = h.pagina_simple(b"/F0 Do", b"/XObject << /F0 10 0 R >>")
    for i in range(12):
        o[10 + i] = h.flujo(b"/F Do " * 10 if i < 11 else b"0 0 9 9 re f", b"/Type /XObject /Subtype /Form /BBox [0 0 500 500] "
                            b"/Resources << /XObject << /F %d 0 R >> >> " % (11 + i))
    guarda("formularios_a_la_doce", o)
    for i in range(12):
        o[10 + i] = h.flujo(b"/F Do " * 10 if i < 11 else b"0 0 9 9 re f", b"/Type /XObject /Subtype /Form /BBox [0 0 500 500] "
                            b"/Group << /S /Transparency >> /Resources << /XObject << /F %d 0 R >> >> " % (11 + i))
    guarda("grupos_a_la_doce", o)
    o = h.pagina_simple(b"/Pattern cs /P scn 0 0 500 500 re f", b"/Pattern << /P 10 0 R >>")
    for i in range(12):
        o[10 + i] = h.flujo(b"/Pattern cs /P scn 0 0 500 500 re f" if i < 11 else b"0 0 1 1 re f",
                            b"/Type /Pattern /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 2 2] /XStep 0.01 /YStep 0.01 "
                            b"/Resources << /Pattern << /P %d 0 R >> >> " % (11 + i))
    guarda("mosaicos_a_la_doce", o)
    o = h.pagina_simple(b"/P sh", b"/Shading << /P << /ShadingType 1 /ColorSpace /DeviceRGB /Domain [0 500 0 500] /Function 10 0 R >> >>")
    o[10] = h.flujo(b"{ " + b"sin cos atan dup mul sqrt 3 copy pop pop " * 60000 + b"0 }", b"/FunctionType 4 /Domain [0 500 0 500] "
                    b"/Range [0 1 0 1 0 1] ")
    guarda("funcion_eterna", o)
    # 60 object streams con 100 MB cada uno
    o = h.pagina_simple(b"0 0 9 9 re f")
    datos = bomba(100, b" " * (1 << 20))
    for i in range(60):
        o[10 + i] = h.flujo(datos, b"/Type /ObjStm /N 1 /First 8 " + fl)
    sin_tabla = h.ensamblar(o, 1)
    with open(os.path.join(out, "objetos_bomba.pdf"), "wb") as f:
        f.write(sin_tabla[:sin_tabla.rindex(b"xref")])     # sin tabla hay que abrirlos todos
    o = h.pagina_simple(b"".join(b"q /G gs %d 0 500 500 re W n " % (i % 7) for i in range(3000)) + b"0 0 500 500 re f",
                        b"/ExtGState << /G << /SMask << /S /Luminosity /G 10 0 R >> >> >>")
    o[10] = h.flujo(b"1 g 0 0 500 500 re f", b"/Type /XObject /Subtype /Form /BBox [0 0 500 500] /Group << /S /Transparency /CS /DeviceGray >> ")
    guarda("mascaras_apiladas", o)
    tr = b"".join(b"%d %d m %d %d %d %d %d %d c " % tuple(random.Random(i).choices(range(-10 ** 6, 10 ** 6), k=8)) for i in range(200000))
    o = h.pagina_simple(b"")
    o[4] = h.flujo(zlib.compress(b"[1 1] 0 d 0.1 w 1 J 1 j " + tr + b"S"), fl)
    guarda("curvas_a_guiones", o)


def corpus(a):
    out = os.path.join(AQUI, "salida", "propios" if a.orden == "propios" else
                       "hostil" + ("" if a.semilla is None else str(a.semilla)))
    if a.orden == "propios":
        propios(out)
        os.makedirs(os.path.join(out, "fuzz"), exist_ok=True)
    else:                                               # siempre de nuevo: el corpus de la arena crece
        shutil.rmtree(out, ignore_errors=True)
        subprocess.run([sys.executable, os.path.join(ARENA, "hostil.py"), "todos", "--out", out, "--n", str(a.n)]
                       + ([] if a.semilla is None else ["--semilla", str(a.semilla)]), check=True, stdout=subprocess.DEVNULL)
        import json
        faltan = set(json.loads(subprocess.run([sys.executable, "-c", "import sys, json; sys.path.insert(0, sys.argv[1]); "
                                                "import hostil; print(json.dumps(list(hostil.CASOS)))", ARENA],
                                               capture_output=True, text=True, check=True).stdout)) - {f[:-4] for f in os.listdir(out)}
        assert not faltan, faltan
    casos = sorted(f for f in os.listdir(out) if f.endswith(".pdf"))
    if a.casos:
        casos = [c + ".pdf" for c in a.casos]
    fuzz = [] if a.casos else [os.path.join("fuzz", f) for f in sorted(os.listdir(os.path.join(out, "fuzz")))]
    mal = 0
    for exe in a.exe or [EXE, UB] + [ASAN] * os.path.exists(ASAN):
        print("==", os.path.basename(exe), flush=True)
        for c in casos:                                    # de uno en uno: aqui cuentan el tiempo y la memoria
            e, s, mb, dice = ejecuta(exe, os.path.join(out, c), a.lado, a.limite)
            mal += e != "aguanta"
            print(f"{'  ' if e == 'aguanta' else 'X '}{c[:-4]:<22} {e:<8} {s:6.2f} s {mb:7.0f} MB  {dice[-90:]}", flush=True)
        with ThreadPoolExecutor(a.hilos) as ex:
            rs = list(ex.map(lambda f: (f, *ejecuta(exe, os.path.join(out, f), a.lado, a.limite)), fuzz))
        for f, e, s, mb, dice in rs:
            if e != "aguanta":
                print("X ", f, e, "%.2f s %.0f MB" % (s, mb), dice, flush=True)
                mal += 1
        if rs:
            print(f"  fuzz: {sum(r[1] == 'aguanta' for r in rs)} de {len(rs)} aguantan; el peor, "
                  f"{max(r[2] for r in rs):.2f} s y {max(r[3] for r in rs):.0f} MB", flush=True)
    print(mal, "mal")
    return mal


EXTREMOS = [b"0", b"1", b"-1", b"2", b"7", b"65535", b"65536", b"2147483647", b"-2147483648", b"4294967295", b"999999999999",
            b"18446744073709551615", b"0.0", b"0.00001", b"1e308", b"-32768", b"100000"]
FLATE = re.compile(rb"/Length\s+(\d+)(?!\s+\d+\s+R)[^>]{0,400}?>>\s*stream\r?\n")


def toca(m, r, veces=None):
    """Unos cuantos cambios en los bytes de m"""
    for _ in range(veces or r.choice((1, 1, 2, 4, 16))):
        if not m:
            return m
        modo, i = r.random(), r.randrange(len(m))
        if modo < 0.3:
            m[i] ^= 1 << r.randrange(8)
        elif modo < 0.4:
            m[i] = r.randrange(256)
        elif modo < 0.75:                                  # un numero cercano por otro extremo o parecido
            g = re.compile(rb"-?\d+(?:\.\d+)?").search(m, i, i + 4000)
            if g:
                v = r.choice(EXTREMOS) if r.random() < 0.6 else str(int(float(g.group()[:12]) * r.choice((-1, 0.5, 2, 10)))
                                                                    + r.randrange(-2, 3)).encode()
                m[g.start():g.end()] = v
        elif modo < 0.82:
            m[i:i] = bytes(r.randrange(256) for _ in range(r.randrange(1, 60)))
        elif modo < 0.9:
            del m[i:i + r.choice((1, 3, 50, 2000))]
        elif modo < 0.98:                                  # un trozo copiado a otro sitio
            j = r.randrange(len(m))
            m[i:i] = m[j:j + r.choice((5, 40, 400))]
        else:
            del m[i:]
    return m


def muta(datos, r):
    """Un PDF cambiado. A menudo, por dentro de un stream Flate, que se vuelve a comprimir (con su /Length bien)."""
    m = bytearray(datos)
    if r.random() < 0.6:
        sitios = list(FLATE.finditer(datos)) if len(datos) < 30_000_000 else []
        r.shuffle(sitios)
        for g in sitios[:8]:
            n, i = int(g.group(1)), g.end()
            cab = datos[max(0, g.start() - 300):i]
            if b"FlateDecode" not in cab or n > 4_000_000:
                continue
            try:
                plano = zlib.decompressobj().decompress(datos[i:i + n], 16_000_000)
            except zlib.error:
                continue
            nuevo = zlib.compress(bytes(toca(bytearray(plano), r)), r.choice((1, 6)))
            if len(nuevo) <= n:                            # del mismo largo: la tabla de referencias sigue valiendo
                m[i:i + n] = nuevo + b"\0" * (n - len(nuevo))
            else:
                m[i:i + n] = nuevo
                m[g.start(1):g.end(1)] = b"%d" % len(nuevo)
            return bytes(m)
    return bytes(toca(m, r))


def mutar(a):
    os.makedirs(MALOS, exist_ok=True)
    fs = []
    for d in a.de:
        fs += [os.path.join(d, f) for f in sorted(os.listdir(d)) if f.lower().endswith(".pdf")] if os.path.isdir(d) else [d]
    fs = [f for f in fs if os.path.getsize(f) <= a.tope * 1_000_000]
    exe = (a.exe or [UB])[0]
    cuenta, mal, cierre = {}, 0, threading.Lock()

    def uno(i):
        nonlocal mal
        r = random.Random((a.semilla or 1) * 1_000_003 + i)
        f = fs[i % len(fs)]
        sal = os.path.join(MALOS, f"{os.getpid()}_{i}.pdf")
        with open(f, "rb") as g:
            datos = muta(g.read(), r)
        with open(sal, "wb") as g:
            g.write(datos)
        e, s, mb, dice = ejecuta(exe, sal, a.lado, a.limite, str(r.choice((1, 1, 1, 2))))
        with cierre:
            cuenta[e] = cuenta.get(e, 0) + 1
            if e != "aguanta" or s > a.limite / 3 or mb > 8000:
                mal += e != "aguanta"
                print("X " if e != "aguanta" else "  ", os.path.basename(f), i, e, "%.1f s %.0f MB" % (s, mb), dice[:100], flush=True)
        if e == "aguanta":
            os.remove(sal)

    with ThreadPoolExecutor(a.hilos) as ex:
        list(ex.map(uno, range(a.desde, a.desde + a.n)))
    print(len(fs), "PDF sanos;", cuenta, "-", mal, "mal")
    return mal


if __name__ == "__main__":
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("orden", nargs="?", choices=("corpus", "propios", "mutar"), default="corpus")
    a.add_argument("--semilla", type=int)
    a.add_argument("--n", type=int, default=150)
    a.add_argument("--desde", type=int, default=0)
    a.add_argument("--casos", nargs="+")
    a.add_argument("--de", nargs="+", default=[])
    a.add_argument("--exe", nargs="+")
    a.add_argument("--lado", type=int)
    a.add_argument("--limite", type=float, default=45)
    a.add_argument("--hilos", type=int, default=3)
    a.add_argument("--tope", type=float, default=5, help="MB del PDF sano mas grande que se muta")
    a = a.parse_args()
    a.lado = a.lado or (200 if a.orden == "mutar" else 1000)
    sys.exit(1 if (mutar if a.orden == "mutar" else corpus)(a) else 0)
