"""PDF malintencionados: python hostiles.py [corpus|propios|mutar] [opciones]

corpus  Los casos y el fuzzing de hostil.py de la arena, con el binario normal y con el de comprobaciones, y los limites de
        medir/estabilidad.py: 45 s y 24 GB. Cada PDF acaba en aguanta, cierre, cuelgue o memoria. Sin --semilla, el corpus
        de siempre; con ella, el de esa ronda (--n cambia cuantos ficheros de fuzzing).
propios Lo mismo con otras bombas, hechas aqui: muchas pequenas, anidadas o apiladas. Y, como fuzzing, unos miles de PDF de
        nada con ciclos, cuentas que no caben y numeros enormes en cada clave.
mutar   PDF sanos (los de --de, ficheros o carpetas) con bytes, numeros o trozos cambiados, a lado 200 y con el binario de
        comprobaciones (--exe para otro). Tambien cambia por dentro los streams Flate y los vuelve a comprimir, para llegar
        a los operadores. Guarda los que fallan en salida/malos.

En Windows la memoria es el maximo de la que ha pedido el proceso (PeakPagefileUsage); fuera, la que ha ocupado.
"""
import argparse
import ctypes
import json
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

    def guarda(nombre, o, sin_tabla=False):
        d = h.ensamblar(o, 1)
        with open(os.path.join(out, nombre + ".pdf"), "wb") as f:
            f.write(d[:d.rindex(b"xref\n0")] if sin_tabla else d)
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
    # JPEG de un punado de bloques con cientos de MB detras: el sitio tiene que ir con la imagen, no con lo que sobra
    for nombre, comps, cola in (("jpeg_cola_gris", 1, b"\0" * (1 << 20)), ("jpeg_cola_color", 3, b"\x5a" * (1 << 20))):
        j = h._JPEG_TABLAS + h._marco_jpeg(0xC0, 64, 64, [0x11] * comps) + h._seg_jpeg(
            0xDA, bytes([comps]) + b"".join(bytes([i + 1, 0]) for i in range(comps)) + b"\0\x3f\0")
        c = zlib.compressobj(9)
        z = c.compress(j) + b"".join(c.compress(cola) for _ in range(600)) + c.flush()
        o = h.pagina_simple(b"q 400 0 0 400 50 50 cm /I Do Q", b"/XObject << /I 5 0 R >>")
        o[5] = h.flujo(z, b"/Type /XObject /Subtype /Image /Width 64 /Height 64 /BitsPerComponent 8 /ColorSpace /Device%s /Filter [/FlateDecode /DCTDecode] "
                       % (b"Gray" if comps == 1 else b"RGB"))
        guarda(nombre, o)
    propios_topes(h, guarda, bomba, fl, out)
    propios_repetidos(h, guarda, bomba, fl)


def ttf_de_piezas(piezas, puntos):
    """Una TrueType minima: el glifo 1 (la A) son tantas veces el 2, que tiene esos puntos, todos de control"""
    from struct import pack
    simple = pack(">hhhhh", 1, 0, 0, 1000, 1000) + pack(">HH", puntos - 1, 0)
    marcas = bytearray()
    quedan = puntos
    while quedan:                                       # x e y de un byte y positivas; la marca se repite
        k = min(quedan, 256)
        marcas += bytes([0x3e, k - 1])
        quedan -= k
    simple += bytes(marcas) + bytes((i * 37) % 3 for i in range(2 * puntos))
    simple += b"\0" * (-len(simple) % 4)
    junto = pack(">hhhhh", -1, 0, 0, 1000, 1000) + b"".join(
        pack(">HHbb", 0x0002 | (0x20 if i < piezas - 1 else 0), 2, i % 50, i % 40) for i in range(piezas))
    junto += b"\0" * (-len(junto) % 4)
    tablas = {b"glyf": junto + simple, b"loca": pack(">IIII", 0, 0, len(junto), len(junto + simple)),
              b"head": pack(">IIIIHHQQhhhhHHhhh", 0x10000, 0, 0, 0x5F0F3CF5, 0, 1000, 0, 0, 0, 0, 1000, 1000, 0, 8, 2, 1, 0),
              b"hhea": pack(">IhhhHhhhhhhhhhhhH", 0x10000, 800, -200, 0, 1000, *[0] * 11, 3), b"hmtx": pack(">HhHhHh", *(1000, 0) * 3),
              b"maxp": pack(">IH", 0x10000, 3) + b"\0" * 26,
              b"cmap": pack(">HHHHI", 0, 1, 1, 0, 12) + pack(">HHH", 0, 262, 0) + bytes(65) + b"\1" + bytes(190)}
    cab, cuerpo = pack(">IHHHH", 0x10000, len(tablas), 0, 0, 0), b""
    for t in sorted(tablas):
        cab += pack(">4sIII", t, 0, 12 + 16 * len(tablas) + len(cuerpo), len(tablas[t]))
        cuerpo += tablas[t] + b"\0" * (-len(tablas[t]) % 4)
    return cab + cuerpo


def arbol_en_streams(malos=0, perdido=False, niveles=60):
    """Arbol de paginas con cada nodo en su object stream y una tabla de 30.000 entradas: el lector se pone a abrirlos todos.
    malos: ademas, tantos object streams de 32 MB de blancos que dicen llevar ocho millones de objetos (lo mas que cabe)
    o 33 (que no caben). perdido: la pagina es
    un objeto de numero altisimo que no esta en la tabla, pero si en el fichero"""
    out, filas = bytearray(b"%PDF-1.5\n"), {}
    tope = 7000000

    def stream(num, dic, datos):
        filas[num] = (1, len(out), 0)
        c = zlib.compress(datos, 9)
        out.extend(b"%d 0 obj\n<< %s /Filter /FlateDecode /Length %d >>\nstream\n" % (num, dic, len(c)) + c + b"\nendstream\nendobj\n")
    for i in range(niveles):
        num = 2 + i
        nodo = b"<< /Type /Pages /Count 1 /Kids [%d 0 R] /Resources << >> >>" % (tope if perdido and i == niveles - 1 else num + 1)
        cab = b"%d 0 " % num
        stream(1000 + i, b"/Type /ObjStm /N 1 /First %d" % len(cab), cab + nodo)
        filas[num] = (2, 1000 + i, 0)
    pagina = 2 + niveles
    filas[1] = (1, len(out), 0)
    out += b"1 0 obj\n<< /Type /Catalog /Pages 2 0 R >>\nendobj\n"
    filas[pagina] = (1, len(out), 0)
    out += b"%d 0 obj\n<< /Type /Page /Parent %d 0 R /MediaBox [0 0 99 99] >>\nendobj\n" % (pagina, pagina - 1)
    if perdido:
        out += b"%d 0 obj\n<< /Type /Page /Parent 2 0 R /MediaBox [0 0 99 99] >>\nendobj\n" % tope
    for i in range(malos):
        stream(2000 + i, b"/Type /ObjStm /N %d /First 33500000" % (33400000 if i % 2 else 8300000), b" " * 33500100)
        filas[3000 + i] = (2, 2000 + i, 0)
    x = len(out)
    filas[29999] = (1, x, 0)
    tabla = b"".join(bytes([t]) + a.to_bytes(4, "big") + bytes([b]) for t, a, b in (filas.get(k, (0, 0, 0)) for k in range(30000)))
    c = zlib.compress(tabla, 9)
    out += b"29999 0 obj\n<< /Type /XRef /Size 30000 /Root 1 0 R /W [1 4 1] /Filter /FlateDecode /Length %d >>\nstream\n" % len(c)
    return bytes(out + c + b"\nendstream\nendobj\nstartxref\n%d\n%%%%EOF" % x)


def propios_topes(h, guarda, bomba, fl, out):
    """Lo que se multiplica: guiones de un trazo gordisimo, puntos de un camino, funciones, canales, piezas de un glifo..."""
    dos = b"/Filter [/FlateDecode /FlateDecode] "
    for i, r in enumerate((b"0 J", b"1 J", b"2 J")):
        for j, (g, w) in enumerate(((b"[3 2]", b"1000000"), (b"[3 2 1]", b"300"), (b"[.01 400 0 1]", b"100000000"))):
            guarda("guiones_gordos%d%d" % (i, j), h.pagina_simple(b"%s 0 d %s %s w 0 0 m 1000000 500000 l S" % (g, r, w)))
    lista = lambda a: b"[" + b"%s 1 " % a * 10000 + b"]"
    guarda("guiones_por_turno", h.pagina_simple(b"/A gs /B gs " * 2000 + b"0 0 m 500 500 l S", b"/ExtGState << /A << /D [%s 0] >> "
                                                b"/B << /D [%s 0] >> >>" % (lista(b"1"), lista(b"1.0001"))))
    curvas = b"0 0 900 -900 -900 900 5 5 c " * 37449                        # 1 MB
    for i, (fin, veces) in enumerate(((b"f", 40), (b"S", 40), (b"W n", 200))):
        o = h.pagina_simple(b"")
        o[3] = o[3].replace(b"/Contents 4 0 R", b"/Contents [4 0 R 5 0 R 6 0 R]")
        o[4], o[5], o[6] = h.flujo(b"9 0 0 9 0 0 cm 0 0 m "), h.flujo(bomba(veces, curvas), fl), h.flujo(b" " + fin)
        guarda("camino_de_curvas%d" % i, o)
    o = h.pagina_simple(b"", b"/Font << /F << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> >>")
    o[4] = h.flujo(zlib.compress(b"BT 7 Tr /F 9 Tf 9 9 Td " + (b"(" + b"g&@8" * 250000 + b") Tj ") * 60 + b"ET 0 0 500 500 re f"), fl)
    guarda("recorte_de_texto", o)
    # 40 tintas: cada una, una funcion de 100 MB de texto, o una tabla de 50 millones de muestras de un bit y 4 salidas
    tipo4 = zlib.compress(b"{ " + b"pop .5 " * 14000000 + b"dup dup }", 9)
    un_bit = zlib.compress(b"\x55" * 25000000, 9)
    for nombre, tintas, alt, fun, n in (("funciones_de_texto", b"/Separation /A", b"/DeviceRGB", h.flujo(
            zlib.compress(tipo4), b"/FunctionType 4 /Domain [0 1] /Range [0 1 0 1 0 1] " + dos), 1), (
            "funciones_de_un_bit", b"/DeviceN [/A /B]", b"/DeviceCMYK", h.flujo(zlib.compress(un_bit), b"/FunctionType 0 /Domain [0 1 0 1] "
            b"/Range [0 1 0 1 0 1 0 1] /Size [7071 7071] /BitsPerSample 1 " + dos), 2)):
        o = h.pagina_simple(b"".join(b"/C%d cs %s scn %d 0 9 9 re f " % (i, b".3 " * n, 9 * i) for i in range(40)),
                            b"/ColorSpace << " + b" ".join(b"/C%d [%s %s %d 0 R]" % (i, tintas, alt, 10 + i) for i in range(40)) + b" >>")
        for i in range(40):
            o[10 + i] = fun
        guarda(nombre, o)
    from struct import pack
    for lado, n in ((17000, 64), (17000, 6), (4000, 64)):
        seg = lambda marca, datos: marca + pack(">H", len(datos) + 2) + datos
        jpx = (b"\xff\x4f" + seg(b"\xff\x51", pack(">H8IH", 0, lado, lado, 0, 0, lado, lado, 0, 0, n) + bytes([7, 1, 1]) * n)
               + seg(b"\xff\x52", bytes([0, 0, 0, 1, 0, 1, 4, 4, 0, 1])) + seg(b"\xff\x5c", bytes([0x40, 0x40, 0x48, 0x48, 0x50]))
               + seg(b"\xff\x90", pack(">HIBB", 0, 14 + 2 * n, 0, 1)) + b"\xff\x93" + b"\0" * 2 * n + b"\xff\xd9")
        o = h.pagina_simple(b"q 500 0 0 500 0 0 cm /I Do Q", b"/XObject << /I 5 0 R >>")
        o[5] = h.flujo(jpx, b"/Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace /DeviceRGB /BitsPerComponent 8 "
                       b"/Filter /JPXDecode " % (lado, lado))
        guarda("jpx_canales_%d_%d" % (lado, n), o)
    for piezas, puntos in ((1900, 20000), (3000, 63), (1, 20000)):
        o = h.pagina_simple(b"BT /F 300 Tf 9 9 Td (A) Tj ET", b"/Font << /F 5 0 R >>")
        o[5] = (b"<< /Type /Font /Subtype /TrueType /BaseFont /A /FirstChar 65 /LastChar 65 /Widths [1000] /FontDescriptor << "
                b"/Type /FontDescriptor /FontName /A /Flags 4 /FontFile2 6 0 R >> >>")
        o[6] = h.flujo(zlib.compress(ttf_de_piezas(piezas, puntos)), fl)
        guarda("glifo_de_piezas_%d_%d" % (piezas, puntos), o)
    # una imagen en linea de 2,4 GB: el largo no cabe en 32 bits
    o = h.pagina_simple(b"")
    o[3] = o[3].replace(b"/Contents 4 0 R", b"/Contents [4 0 R 5 0 R 5 0 R 5 0 R 6 0 R]")
    o[4], o[6] = h.flujo(b"q 99 0 0 99 0 0 cm BI /W 1 /H 1 /BPC 8 /CS /G /F /AHx ID "), h.flujo(b" EI Q")
    o[5] = h.flujo(bomba(800, b"A" * (1 << 20)), fl)
    guarda("en_linea_enorme", o)
    # recursos por niveles: de cada uno se llega al siguiente por 400 nombres
    o = h.pagina_simple(b"/Pattern cs /P scn 0 0 500 500 re f", b"/Pattern << /P 9 0 R >>")
    o[9] = h.flujo(b"0 0 60 60 re f", b"/PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 70 70] /XStep 80 /YStep 80 /Resources 10 0 R ")
    for i in range(5):
        o[10 + i] = b"<< /XObject << " + b" ".join(b"/F%d %d 0 R" % (k, 20 + i) for k in range(400)) + b" >> >>" if i < 4 else b"<< >>"
        o[20 + i] = h.flujo(b"0 0 5 5 re f", b"/Type /XObject /Subtype /Form /BBox [0 0 9 9] /Resources %d 0 R " % (11 + i))
    guarda("recursos_por_niveles", o)
    # un contador que pasa por treinta if seguidos, dentro de otro que se repite
    dentro = b" ".join(b"2 index .%d gt { 1 add } { 2 add } ifelse" % (100 + 7 * i) for i in range(30))
    o = h.pagina_simple(b"/S sh", b"/Shading << /S << /ShadingType 1 /ColorSpace /DeviceRGB /Matrix [500 0 0 500 0 0] /Function 5 0 R >> >>")
    o[5] = h.flujo(b"{ 0 " + (b"1 index .2 gt { " + dentro + b" } if ") * 40 + b"2400 div 3 1 roll }",
                   b"/FunctionType 4 /Domain [0 1 0 1] /Range [0 1 0 1 0 1] ")
    guarda("contador_por_ramas", o)
    # 150 ifelse, uno dentro de otro, y cada pixel sale por uno distinto; con la pila casi llena
    o = h.pagina_simple(b"/S sh", b"/Shading << /S << /ShadingType 1 /ColorSpace /DeviceRGB /Matrix [500 0 0 500 0 0] /Function 5 0 R >> >>")
    o[5] = h.flujo(b"{ " + b"dup " * 90 + b"".join(b"91 index 7919 mul cvi 151 mod %d lt { pop .%03d } { " % (i + 1, i) for i in range(150)) + b"pop 1 "
                   + b"} ifelse " * 150 + b"0 0 3 1 roll }", b"/FunctionType 4 /Domain [0 1 0 1] /Range [0 1 0 1 0 1] ")
    guarda("ramas_anidadas", o)
    # doce mosaicos de celda pequena, uno dentro de otro
    o = h.pagina_simple(b"/Pattern cs /P scn 0 0 500 500 re f", b"/Pattern << /P 9 0 R >>")
    for i in range(12):
        o[9 + i] = h.flujo(b"/Pattern cs /P scn 0 0 7 250 re f" if i < 11 else b"1 0 0 rg 0 0 3 250 re f",
                           b"/PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 7 250] /XStep 7.%02d /YStep 251 /Matrix [.9 0 0 .9 0 0] "
                           b"/Resources << /Pattern << /P %d 0 R >> >> " % (i + 1, 10 + i))
    guarda("celdillas_anidadas", o)
    # recursos en circulo y por niveles, dentro de un grupo que obliga a mirar si hay fusion
    o = h.pagina_simple(b"/A gs /X Do " * 50, b"/ExtGState << /A << /ca .5 >> >> /XObject << /X 20 0 R >>")
    for i in range(6):
        o[10 + i] = b"<< /XObject << " + b" ".join(b"/F%d %d 0 R" % (k, 20 + k % 6) for k in range(3000)) + b" >> >>"
        o[20 + i] = h.flujo(b"0 0 5 5 re f", b"/Type /XObject /Subtype /Form /BBox [0 0 9 9] /Group << /S /Transparency >> /Resources %d 0 R " % (10 + (i + 1) % 6))
    guarda("fusion_en_circulo", o)
    o = h.pagina_simple(b"BT /F 40 Tf 20 200 Td (AB) Tj ET", b"/Font << /F 5 0 R >>")
    o[5] = b"<< /Type /Font /Subtype /TrueType /BaseFont /Arial /Encoding << /Differences [" + b"65/B" * 2000000 + b" 66 /A] >> >>"
    guarda("diferencias_repetidas", o)
    for nombre, args in (("arbol_streams_huecos", dict(malos=24)), ("arbol_streams_perdido", dict(perdido=True)), ("arbol_streams", {})):
        with open(os.path.join(out, nombre + ".pdf"), "wb") as f:
            f.write(arbol_en_streams(**args))


def propios_repetidos(h, guarda, bomba, fl):
    """Lo mismo usado miles de veces, o cosas que ocupan mucho mas de lo que dicen. Estos, ademas de aguantar, se tienen que
    dibujar, y sin pasar de REPETIDOS megas"""
    def repite(*trozos):
        c = zlib.compressobj(9)
        return b"".join(c.compress(d * 1000) for d, n in trozos for _ in range(n // 1000)) + c.flush()
    form = b"/Type /XObject /Subtype /Form /BBox [0 0 500 500] "
    o = h.pagina_simple(b"")
    o[3] = o[3].replace(b"/Contents 4 0 R", b"/Contents [4 0 R 5 0 R 6 0 R]")
    o[4], o[6] = h.flujo(b"9 0 0 9 0 0 cm 0 0 m "), h.flujo(b" 9 9 l f")
    o[5] = h.flujo(repite((b"900 9000 -900 8000 5 5000 c 800 9000 900 7000 3 6000 c ", 100000)), fl)
    guarda("repite_curvas", o)
    o = h.pagina_simple(b"0 0 9 9 re f /I Do", b"/XObject << /I 50 0 R >>")
    o[6] = h.flujo(zlib.compress(bomba(300, b"1 0 " * (1 << 18)), 9), b"/Type /ObjStm /N 2000000000 /First 314572800 /Filter [/FlateDecode /FlateDecode] ")
    guarda("repite_objstm", o, True)
    n = 400
    o = h.pagina_simple(b"BT " + b" ".join(b"/F%d 9 Tf 1 1 Td (A) Tj" % i for i in range(n)) + b" ET",
                        b"/Font << " + b" ".join(b"/F%d %d 0 R" % (i, 100 + i) for i in range(n)) + b" >>")
    o[6] = h.flujo(zlib.compress(ttf_de_piezas(3, 9) + b"\0" * 10000000, 9), fl)
    for i in range(n):
        o[100 + i] = (b"<< /Type /Font /Subtype /TrueType /BaseFont /A%d /FirstChar 65 /LastChar 65 /Widths [1000] /FontDescriptor << "
                      b"/Type /FontDescriptor /FontName /A /Flags 4 /FontFile2 6 0 R >> >>" % i)
    guarda("repite_fuentes", o)
    from struct import pack
    tabla = (b"mft2\0\0\0\0" + bytes([3, 3, 2, 0]) + pack(">9I", *(65536, 0, 0, 0) * 2, 65536) + pack(">HH", 2, 2)
             + pack(">6H", *(0, 65535) * 3) + b"\x20\x40" * 24 + pack(">6H", *(0, 65535) * 3))
    perfil = ((pack(">I4sI", 0, b"none", 0x2100000) + b"mntrRGB XYZ ").ljust(36, b"\0") + b"acsp").ljust(128, b"\0")
    perfil = zlib.compress((perfil + pack(">I4sII", 1, b"A2B0", 144, len(tabla)) + tabla).ljust(33000000, b"\0"), 9)
    n = 60
    o = h.pagina_simple(b" ".join(b"/C%d cs .1 .5 .9 sc %d 0 9 9 re f" % (i, i) for i in range(n)),
                        b"/ColorSpace << " + b" ".join(b"/C%d [/ICCBased %d 0 R]" % (i, 10 + i) for i in range(n)) + b" >>")
    for i in range(n):
        o[10 + i] = h.flujo(perfil, b"/N 3 /Alternate /DeviceRGB " + fl)
    guarda("repite_perfiles", o)
    n = 30000
    o = h.pagina_simple(b"", b"/Properties << " + b" ".join(b"/P%d %d 0 R" % (i, 10 + i) for i in range(n)) + b" >>")
    o[4] = h.flujo(b"".join(b"/OC /P%d BDC %d %d 3 3 re f EMC " % (i, i % 500, i // 500) for i in range(n)))
    for i in range(n):
        o[10 + i] = b"<< /Type /OCG /Name (%d) >>" % i
    o[1] = (b"<< /Type /Catalog /Pages 2 0 R /OCProperties << /OCGs [] /D << /OFF [" + b" ".join(b"%d 0 R" % (10 + i) for i in range(n))
            + b"] >> >> >>")
    guarda("repite_capas", o)
    o = h.pagina_simple(b"", b"/ExtGState << /A << /SMask << /S /Luminosity /G 10 0 R >> >> /B << /SMask << /S /Alpha /G 10 0 R >> >> >>")
    o[4] = h.flujo(b"/A gs 9 9 5 5 re f /B gs 19 9 5 5 re f " * 10000)
    o[10] = h.flujo(b"1 g 0 0 400 400 re f", form + b"/Group << /S /Transparency /CS /DeviceGray >> ")
    guarda("repite_mascara", o)
    o = h.pagina_simple(b"", b"/XObject << /I 5 0 R >>")
    o[4] = h.flujo(b"1 0 0 1 .01 0 cm /I Do " * 20000)
    o[5] = h.flujo(b"0 0 9 9 re f", b"/Subtype /Form /Basura (" + b"a" * 1000000 + b") /BBox [0 0 500 500] ")
    guarda("repite_diccionario", o)
    n = 20001                                # cada nombre, tres veces y de tres maneras: vale la primera
    noms = [(b"/A#62c%d", b"/Abc%d", b"/#41bc%d")[i % 3] % (i // 3) for i in range(n)]
    o = h.pagina_simple(b"", b"/ExtGState << " + b"".join(x + b" << /ca .5 >> " for x in noms) + b" >>")
    o[4] = h.flujo(b"".join(x + b" gs 0 0 9 9 re f " for x in noms))
    guarda("repite_nombres", o)


REPETIDOS = 3000
GRANDES = [b"1000000000000000", b"-1000000000000000", b"2147483648", b"-2147483649", b"4294967297", b"1099511627776",
           b"0", b"-1", b"0.0000001", b"65536", b"1" + b"0" * 400]
GLIFO_CFF = b"\x8b\x8b\x15\xf7\x5c\x06\xf7\x5c\x07\x0e"


def cff(top=b"", glifo=GLIFO_CFF, locales=(), globales=(), privado=b""):
    """Una fuente CFF de dos glifos; top, mas operadores para su DICT (con los numeros que se quiera)"""
    def indice(xs):
        if not xs:
            return b"\0\0"
        o, r = 1, b"\1"
        for x in xs:
            o += len(x)
            r += bytes([o]) if o < 256 else b""
        if o < 256:
            return len(xs).to_bytes(2, "big") + b"\1" + r + b"".join(xs)
        o, r = 1, (1).to_bytes(4, "big")
        for x in xs:
            o += len(x)
            r += o.to_bytes(4, "big")
        return len(xs).to_bytes(2, "big") + b"\4" + r + b"".join(xs)
    ent = lambda v: b"\x1d" + v.to_bytes(4, "big", signed=True)
    cab, nom, cad, glo = b"\1\0\4\1", indice([b"F"]), indice([]), indice(globales)
    sub = indice(locales) if locales else b""
    priv = privado + (ent(len(privado) + 6) + b"\x13" if locales else b"")
    chs = indice([b"\x0e", glifo])
    largo = len(indice([b"\0" * (len(top) + 17 + 6)]))
    base = len(cab + nom) + largo + len(cad + glo)
    dic = ent(base) + b"\x0f" + ent(base + 3) + b"\x11" + ent(len(priv)) + ent(base + 3 + len(chs)) + b"\x12" + top
    dic += b"\x8b\x0c\x03" * ((len(top) + 23 - len(dic)) // 3)
    dic += b"\x8b" * (len(top) + 23 - len(dic))
    return cab + nom + indice([dic]) + cad + glo + b"\0\0\x22" + chs + priv + sub


def pequenos():
    """Muchos PDF de nada: cosas que se contienen a si mismas, cuentas que pasan de cualquier sitio fijo y numeros enormes.
    Pares (nombre, objetos)"""
    import hostil as h
    fj, sale = h.flujo, []

    def pon(nombre, cont, rec=b"", pag=b"", **otros):
        o = h.pagina_simple(cont, rec, pag)
        o.update({int(k[1:]): v for k, v in otros.items()})
        sale.append((nombre, o))
    todo = b"0 0 500 500 re f "
    imagen = b"q 500 0 0 500 0 0 cm /I Do Q "
    xi = b"/XObject << /I 5 0 R >>"
    im = b"/Type /XObject /Subtype /Image /Width 8 /Height 8 "
    fn2 = b"<< /FunctionType 2 /Domain [0 1] /C0 [0 0 0] /C1 [1 1 1] /N 1 >>"
    form = b"/Type /XObject /Subtype /Form /BBox [0 0 500 500] "
    # --- espacios de color
    for i, (e, mas) in enumerate((
            (b"[6 0 R]", {}), (b"[[[6 0 R]]]", {}), (b"[/Indexed 6 0 R 255 <00>]", {}), (b"[/Pattern 6 0 R]", {}),
            (b"[/Separation /A 6 0 R 7 0 R]", {}), (b"[/DeviceN [/A /B] 6 0 R 7 0 R]", {}), (b"[/ICCBased 6 0 R]", {}),
            (b"[/ICCBased 5 0 R]", {}), (b"[/Lab 6 0 R]", {}), (b"[/CalRGB 6 0 R]", {}), (b"/CS", {}), (b"[/CS]", {}),
            (b"[" * 200000 + b"/DeviceRGB" + b"]" * 200000, {}), (b"[" * 200000, {}), (b"6 0 R", {}), (b"7 0 R", {"o7": b"6 0 R"}),
            (b"[/Indexed [/Indexed 6 0 R 255 <00>] 255 <00>]", {}),
            *((b"[/DeviceN [" + b"/A " * n + b"] /DeviceRGB 7 0 R]", {}) for n in (32, 33, 60, 5000)),
            *((b"[/DeviceN [" + b"/A " * n + b"] /DeviceRGB << /FunctionType 4 /Length 9 >> stream\n{ pop 0 0 }\nendstream", {})
              for n in (2, 32, 33)))):
        mas = {"o7": fn2, **mas, "o6": e}
        pon(f"espacio{i}_imagen", imagen, xi, o5=fj(b"\x80" * 6000, im + b"/BitsPerComponent 8 /ColorSpace 6 0 R "), **mas)
        pon(f"espacio{i}_color", b"/CS cs /CS CS " + b".5 " * 40 + b"sc 1 0 0 SC " + todo + b"1 0 0 0 scn 0 0 m 9 9 l S",
            b"/ColorSpace << /CS 6 0 R >>", o5=b"0", **mas)
        pon(f"espacio{i}_sombra", b"/S sh /P cs /Q scn " + todo, b"/Shading << /S 5 0 R >> /ColorSpace << /P [/Pattern 6 0 R] >> "
            b"/Pattern << /Q << /PatternType 2 /Shading 5 0 R >> >>",
            o5=b"<< /ShadingType 2 /ColorSpace 6 0 R /Background [1 1 1] /Coords [0 0 500 0] /Function 7 0 R >>", **mas)
        pon(f"espacio{i}_grupo", b"/G gs " + todo + b"/F Do", b"/ExtGState << /G << /SMask << /S /Luminosity /BC [1 0 0] /G 5 0 R >> >> >> "
            b"/XObject << /F 5 0 R >>", o5=fj(todo, form + b"/Group << /S /Transparency /CS 6 0 R /I true >> "), **mas)
    # --- funciones, en cada sitio donde se usan
    ps = lambda t, d=b"[0 1]", r=b"[0 1 0 1 0 1]": fj(t, b"/FunctionType 4 /Domain " + d + b" /Range " + r + b" ")
    ramas = lambda n: b"{ " + b"dup .5 gt { .01 sub " * n + b"} { .01 add } ifelse " * n + b"dup dup }"
    f2 = lambda n: b"<< /FunctionType 2 /Domain [0 1] /C0 [" + b"0 " * n + b"] /C1 [" + b"1 " * n + b"] /N 1 >>"
    f3 = b"<< /FunctionType 3 /Domain [0 1] /Bounds [%s] /Encode [%s] /Functions [%s] >>"
    f0 = lambda n, sal, mas=b"": fj(b"\x55" * 5000, b"/FunctionType 0 /Domain [" + b"0 1 " * n + b"] /Range [" + b"0 1 " * sal
                                    + b"] /Size [" + b"2 " * n + b"] /BitsPerSample 8 " + mas)
    fs = [b"7 0 R", b"[7 0 R]", b"[" + b"[7 0 R] " * 3 + b"]", f3 % (b"", b"0 1", b"7 0 R"), f3 % (b".5", b"0 1 0 1", b"7 0 R 7 0 R"),
          f3 % (b".01 " * 61, b"0 1 " * 62, fn2 * 62), f3 % (b".01 " * 62, b"0 1 " * 63, fn2 * 63), f3 % (b".01 " * 200, b"0 1 " * 201, fn2),
          f3 % (b".5", b"0 1 0 1", f2(1) + f2(32)), f3 % (b".5", b"0 1 0 1", f2(32) + f2(33)),
          *(b"[" + f2(1) * a + f2(b) + b"]" for a, b in ((31, 32), (32, 1), (40, 1), (0, 33), (31, 1), (1, 40), (31, 500))),
          *(f2(n) for n in (0, 1, 2, 3, 31, 32, 33, 500)), b"<< /FunctionType 2 /Domain [0 1] /C0 [0 0 0] /C1 [1] /N -9 >>",
          *(f0(n, m) for n, m in ((1, 3), (1, 32), (1, 33), (1, 100), (6, 3), (7, 3), (32, 3), (33, 3), (2, 32))),
          b"[" + f0(1, 32) + b"]",
          *(ps(ramas(n)) for n in (1, 20, 64, 199, 200, 500)), ps(b"{ " + b"{ " * 100000), ps(b"{ " + b"1 " * 98 + b"}"),
          ps(b"{ " + b"dup " * 200 + b"}"), ps(b"{ 1e15 cvi 1000000000000 1000000000000 roll }"), ps(b"{ 0 div dup dup }"),
          ps(b"{ 0 div cvi dup 5 bitshift exch 99999999999 bitshift 0 }"), ps(b"{ 1e30 mul dup mul dup mul dup cvi exch dup }"),
          ps(b"{ -1 ln dup dup }"), ps(b"{ 0 0 atan copy }"), ps(b"{ 0 div index }"), ps(b"{ 0 div 0 roll }"),
          ps(b"{ dup dup }", r=b"[" + b"0 1 " * 32 + b"]"), ps(b"{ " + b"dup " * 32 + b"}", r=b"[" + b"0 1 " * 33 + b"]"),
          ps(b"{ " + b"dup " * 99 + b"}", r=b"[" + b"0 1 " * 100 + b"]"),
          # el grafo de bucle.rpgle, lleno justo al restar una constante que ya estaba
          *(ps(b"{ .5 pop " + b"".join(b"%d.25 pop " % k for k in range(n)) + b".5 sub dup .3 gt { .1 add } if dup dup }")
            for n in range(590, 602))]
    for i, f in enumerate(fs):
        f = f if f.endswith(b"stream") else f
        d2 = f.replace(b"/Domain [0 1]", b"/Domain [0 1 0 1]")
        pon(f"funcion{i}_ejes", b"/S sh /T sh", b"/Shading << /S 5 0 R /T 6 0 R >>", o7=f,
            o5=b"<< /ShadingType 2 /ColorSpace /DeviceRGB /Coords [0 0 500 0] /Function 7 0 R >>",
            o6=b"<< /ShadingType 3 /ColorSpace /DeviceRGB /Coords [9 9 0 99 99 500] /Extend [true true] /Function 7 0 R >>")
        pon(f"funcion{i}_plano", b"/S sh", b"/Shading << /S << /ShadingType 1 /Domain [0 1 0 1] /Matrix [500 0 0 500 0 0] "
            b"/ColorSpace /DeviceRGB /Function 7 0 R >> >>", o7=d2.replace(b"{ ", b"{ pop ", 1))
        pon(f"funcion{i}_tinta", b"/C cs .3 scn " + todo + imagen, xi + b" /ColorSpace << /C 6 0 R >>", o7=f,
            o6=b"[/Separation /A /DeviceRGB 7 0 R]", o5=fj(b"\x80" * 64, im + b"/BitsPerComponent 8 /ColorSpace 6 0 R "))
        pon(f"funcion{i}_transfer", b"/G gs " + todo, b"/ExtGState << /G << /SMask << /S /Luminosity /TR 7 0 R /G 5 0 R >> >> >>", o7=f,
            o5=fj(b".5 g " + todo, form + b"/Group << /S /Transparency /CS /DeviceGray >> "))
        pon(f"funcion{i}_malla", b"/S sh", b"/Shading << /S 5 0 R >>", o7=f, o5=fj(bytes(range(256)) * 9, b"/ShadingType 4 "
            b"/ColorSpace /DeviceRGB /BitsPerCoordinate 16 /BitsPerComponent 8 /BitsPerFlag 8 /Decode [0 500 0 500 0 1] /Function 7 0 R "))
    # --- cosas que se contienen a si mismas
    grupo = b"/Group << /S /Transparency /I true >> "
    yo = b"/Resources << /XObject << /I 5 0 R >> /Pattern << /P 6 0 R >> /ExtGState << /G 7 0 R >> /Font << /F 8 0 R >> >> "
    rec = yo[11:-4]
    dentro = [b"/I Do ", b"/Pattern cs /P scn " + todo, b"/G gs " + todo, b"BT /F 90 Tf 9 9 Td (AAA) Tj ET ",
              b"/Pattern cs /P scn BT /F 90 Tf (A) Tj ET ", b"/Pattern CS /P SCN 0 0 m 99 99 l S ",
              b"/Pattern cs /P scn 99 0 0 99 0 0 cm BI /W 8 /H 8 /IM true ID 12345678 EI "]
    for i, a in enumerate(dentro):
        for j, b in enumerate(dentro):
            pon(f"yo{i}_{j}", a + b, rec, o5=fj(a + b, form + yo + grupo * (j % 2)),
                o6=fj(b + a, b"/PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 90 90] /XStep 80 /YStep 90 " + yo),
                o7=b"<< /SMask << /S /Luminosity /G 5 0 R >> /Font [8 0 R 9] >>",
                o8=b"<< /Type /Font /Subtype /Type3 /FontBBox [0 0 1 1] /FontMatrix [1 0 0 1 0 0] /FirstChar 65 /LastChar 65 /Widths [1] "
                   b"/Encoding << /Differences [65 /A] >> /CharProcs << /A 9 0 R >> " + yo + b">>",
                o9=fj(b"1 0 d0 " + a.replace(b"500 500", b"1 1") + b))
    for i, (r5, r6) in enumerate((
            (b"/SMask 5 0 R", b"0"), (b"/Mask 5 0 R", b"0"), (b"/SMask 6 0 R", fj(b"\x80" * 64, im + b"/BitsPerComponent 8 "
             b"/ColorSpace /DeviceGray /SMask 5 0 R ")), (b"/Filter 6 0 R", b"[6 0 R 6 0 R]"), (b"/Filter [/JBIG2Decode] /DecodeParms "
             b"[<< /JBIG2Globals 5 0 R >>]", b"0"), (b"/OC 6 0 R", b"<< /Type /OCMD /OCGs 6 0 R >>"), (b"/OC 6 0 R", b"<< /Type /OCMD "
             b"/OCGs [6 0 R 6 0 R] >>"), (b"/OC 6 0 R", b"<< /Type /OCMD /VE [/Not 6 0 R] >>"), (b"/OC << /Type /OCMD /VE 6 0 R >>",
             b"[/Not 6 0 R]"), (b"/Decode 6 0 R", b"[6 0 R 6 0 R]"), (b"/Width 6 0 R", b"6 0 R"), (b"/Matte 6 0 R", b"[6 0 R]"))):
        pon(f"imagen{i}_ciclo", imagen, xi, o5=fj(b"\x80" * 192, im + b"/BitsPerComponent 8 /ColorSpace /DeviceRGB " + r5 + b" "), o6=r6)
    texto = b"BT /F 40 Tf 20 200 Td (ABAB) Tj <00010002> Tj ET"
    cero = b"<< /Type /Font /Subtype /Type0 /BaseFont /A /Encoding %s /DescendantFonts [%s] /ToUnicode 5 0 R >>"
    cid = b"<< /Type /Font /Subtype /CIDFontType2 /BaseFont /A /CIDSystemInfo << /Registry (Adobe) /Ordering (Identity) /Supplement 0 >> %s >>"
    cmap = b"begincmap 1 begincodespacerange <0000> <ffff> endcodespacerange %s endcmap"
    for i, (f5, f6) in enumerate((
            (cero % (b"/Identity-H", b"5 0 R"), b"0"), (cero % (b"6 0 R", cid % b""), fj(cmap % b"", b"/Type /CMap /UseCMap 6 0 R ")),
            (cero % (b"6 0 R", cid % b"/W 6 0 R /DW2 6 0 R /W2 6 0 R /CIDToGIDMap 6 0 R"), b"[6 0 R 6 0 R 6 0 R]"),
            (b"<< /Type /Font /Subtype /Type1 /BaseFont /A /Encoding 6 0 R /Widths 6 0 R /FirstChar 0 /LastChar 255 >>", b"[6 0 R]"),
            (b"<< /Type /Font /Subtype /TrueType /BaseFont /A /Encoding << /BaseEncoding 6 0 R /Differences 6 0 R >> >>", b"[0 /A 6 0 R]"))):
        pon(f"fuente{i}_ciclo", texto, b"/Font << /F 5 0 R >>", o5=f5, o6=f6)
    # --- fuentes con subrutinas que se llaman, y numeros imposibles en el DICT
    real = lambda t: b"\x1e" + bytes.fromhex((t + "f" * (2 - len(t) % 2)))
    ops = {17: b"\x11", 15: b"\x0f", 16: b"\x10", 18: b"\x12", 1236: b"\x0c\x24", 1237: b"\x0c\x25", 1207: b"\x0c\x07"}
    cffs = [cff(), cff(glifo=b"\x20\x0a", locales=[b"\x20\x0a"]), cff(glifo=b"\x20\x1d", globales=[b"\x20\x1d"]),
            cff(glifo=b"\x20\x0a", locales=[b"\x20\x1d"], globales=[b"\x20\x0a\x20\x0a"]),
            cff(glifo=b"\x8b" * 300 + b"\x08\x0e"), cff(glifo=(b"\xff\x7f\xff\xff\xff" * 48 + b"\x08") * 50 + b"\x0e"),
            cff(glifo=b"\x8b\x8b\xcc\xcc\x0e"), cff(glifo=b"\x8b" * 40 + b"\x12" + b"\x8b" * 40 + b"\x13")]
    cffs += [cff(top=real(t) * v + op) for op in ops.values() for v in (1, 2, 6) for t in ("1b300", "e1b300", "1c300", "9" * 400, "")]
    cffs += [cff(privado=real(t) + op) for op in (b"\x13", b"\x14", b"\x15") for t in ("1b300", "e1b300")]
    for i, c in enumerate(cffs):
        pon(f"cff{i}", texto, b"/Font << /F 5 0 R >>", o5=b"<< /Type /Font /Subtype /Type1 /BaseFont /A /FirstChar 65 /LastChar 66 "
            b"/Widths [500 500] /FontDescriptor << /Type /FontDescriptor /FontName /A /Flags 4 /FontFile3 6 0 R >> >>",
            o6=fj(c, b"/Subtype /Type1C "))
    # --- numeros enormes en las claves
    claves = [(n, im + e, d) for n, e, d in (
        ("ancho", b"/Width @ /BitsPerComponent 8 /ColorSpace /DeviceRGB ", b""), ("alto", b"/Height @ /BitsPerComponent 8 /ColorSpace /DeviceRGB ", b""),
        ("bits", b"/BitsPerComponent @ /ColorSpace /DeviceRGB ", b""), ("mascara_bits", b"/BitsPerComponent 8 /ColorSpace /DeviceRGB "
         b"/SMask 7 0 R ", b"/BitsPerComponent @ /ColorSpace /DeviceGray "), ("decode", b"/BitsPerComponent 8 /ColorSpace /DeviceRGB "
         b"/Decode [@ @ 0 @ 1 @] ", b""), ("decode_gris", b"/BitsPerComponent 1 /ColorSpace /DeviceGray /Decode [@ 0] ", b""),
        ("clave", b"/BitsPerComponent 8 /ColorSpace /DeviceRGB /Mask [@ @ 0 1 0 @] ", b""),
        ("matte", b"/BitsPerComponent 8 /ColorSpace /DeviceRGB /SMask 7 0 R ", b"/BitsPerComponent 8 /ColorSpace /DeviceGray /Matte [@ @ 1] "),
        ("indice", b"/BitsPerComponent 8 /ColorSpace [/Indexed /DeviceRGB @ <00112233>] ", b""),
        ("icc", b"/BitsPerComponent 8 /ColorSpace [/ICCBased << /N @ >>] ", b""),
        ("lab", b"/BitsPerComponent 8 /ColorSpace [/Lab << /WhitePoint [@ 1 @] /Range [@ @ -100 @] >>] ", b""),
        ("calrgb", b"/BitsPerComponent 8 /ColorSpace [/CalRGB << /WhitePoint [@ 1 @] /Gamma [@ @ 1] /Matrix [@ 0 0 0 @ 0 0 1 @] >>] ", b""),
        ("predictor", b"/BitsPerComponent 8 /ColorSpace /DeviceRGB /Filter /FlateDecode /DecodeParms << /Predictor @ /Columns 8 >> ", b""),
        ("columnas", b"/BitsPerComponent 8 /ColorSpace /DeviceRGB /Filter /FlateDecode /DecodeParms << /Predictor 15 /Columns @ >> ", b""),
        ("colores", b"/BitsPerComponent 8 /ColorSpace /DeviceRGB /Filter /FlateDecode /DecodeParms << /Predictor 2 /Colors @ >> ", b""),
        ("predictor_bits", b"/BitsPerComponent 8 /ColorSpace /DeviceRGB /Filter /FlateDecode /DecodeParms << /Predictor 12 /BitsPerComponent @ >> ", b""),
        ("lzw", b"/BitsPerComponent 8 /ColorSpace /DeviceRGB /Filter /LZWDecode /DecodeParms << /EarlyChange @ >> ", b""),
        ("fax", b"/BitsPerComponent 1 /ColorSpace /DeviceGray /Filter /CCITTFaxDecode /DecodeParms << /K @ /Columns @ /Rows @ >> ", b""),
        ("fax_k", b"/BitsPerComponent 1 /ColorSpace /DeviceGray /Filter /CCITTFaxDecode /DecodeParms << /K @ /Columns 8 >> ", b""),
        ("dct", b"/BitsPerComponent 8 /ColorSpace /DeviceRGB /Filter /DCTDecode /DecodeParms << /ColorTransform @ >> ", b""),
        ("alfa", b"/BitsPerComponent 8 /ColorSpace /DeviceRGB /SMaskInData @ ", b""))]
    for n, e, d in claves:
        for k, v in enumerate(GRANDES):
            datos = b"\x35\x92\x01" * 700
            pon(f"num_{n}{k}", imagen, xi, o5=fj(zlib.compress(datos) if b"Flate" in e else datos, e.replace(b"@", v)),
                o7=fj(datos, im + (d or b"/BitsPerComponent 8 /ColorSpace /DeviceGray ").replace(b"@", v)))
    sombras = [b"/ShadingType @ /Coords [0 0 500 500] /Function 7 0 R", b"/ShadingType 2 /Coords [0 0 @ @] /Function 7 0 R",
               b"/ShadingType 2 /Coords [@ 0 0 @] /Domain [@ 1] /Extend [true true] /Function 7 0 R",
               b"/ShadingType 3 /Coords [0 0 @ @ 0 9] /Extend [true true] /Function 7 0 R",
               b"/ShadingType 3 /Coords [0 0 9 0 0 @] /Domain [0 @] /BBox [@ 0 0 @] /Function 7 0 R",
               b"/ShadingType 1 /Domain [0 @ @ 1] /Matrix [@ 0 0 1 0 @] /Function 8 0 R",
               b"/ShadingType 1 /Domain [0 1 0 1] /Matrix [@ 0 0 @ @ 0] /Function 8 0 R"]
    for i, e in enumerate(sombras):
        for k, v in enumerate(GRANDES):
            pon(f"num_sombra{i}_{k}", b"/S sh /Pattern cs /P scn " + todo, b"/Shading << /S 5 0 R >> /Pattern << /P << /PatternType 2 "
                b"/Shading 5 0 R /Matrix [%s 0 0 1 0 %s] >> >>" % (v, v), o5=b"<< /ColorSpace /DeviceRGB " + e.replace(b"@", v) + b" >>", o7=fn2,
                o8=ps(b"{ 3 mul cvi 2 mod exch 7 mul cvi exch dup }", b"[0 1 0 1]"))
    for t in (4, 5, 6, 7):
        for c, e in enumerate((b"/BitsPerCoordinate @", b"/BitsPerComponent @", b"/BitsPerFlag @", b"/VerticesPerRow @", b"/Decode [@ 1 0 @ 0 1 0 1 0 1]",
                               b"/Decode [0 @ 0 @ @ @ 0 @ 0 1]", b"/Decode [0 500 0 500 @ @] /Function 7 0 R", b"")):
            for k, v in enumerate(GRANDES if e else (b"0",)):
                for n in (70, 40000):
                    pon(f"num_malla{t}_{c}_{k}_{n}", b"/S sh", b"/Shading << /S 5 0 R >>", o7=fn2, o5=fj((bytes(range(251)) * 200)[:n],
                        e.replace(b"@", v) + b" /ShadingType %d /ColorSpace /DeviceRGB /BitsPerCoordinate 16 /BitsPerComponent 8 /BitsPerFlag 8 "
                        b"/VerticesPerRow 9 /Decode [0 500 0 500 0 1 0 1 0 1] " % t))
    # --- y en el contenido: matrices que llegan a infinito o a cero, puntos sin sitio
    cosas = [todo, b"0 0 m 100 100 200 @ 300 50 c 9 w S ", b"[3 @] 1 d 0 0 m 99 99 l 9 w S [] 0 d ", b"@ w 0 0 m 50 50 l @ J @ j @ M S ",
             b"@ @ m 5 5 l 9 @ l f ", b"0 0 @ @ re W n " + todo, b"@ 0 0 @ 0 0 cm " + todo, b"0 @ m @ 0 l 3 w 1 J 1 j S ",
             b"BT /F @ Tf @ Tc @ Tw @ Tz @ Ts (Hola) Tj @ TL T* (a) ' ET ", b"BT /F 20 Tf 1 0 0 1 @ @ Tm (Hola) Tj [(a) @ (b)] TJ ET ",
             b"BT 1 Tr /F 9 Tf @ 0 0 @ 0 0 Tm (Hola) Tj ET ", b"q @ 0 0 @ 0 0 cm /I Do Q ", b"q 9 @ @ 9 0 0 cm /M Do Q ", b"q 1 0 0 1 @ @ cm /X Do Q ",
             b"q @ 0 0 @ 0 0 cm /X Do Q ", b"/Pattern cs /P scn " + todo, b"1 0 0 1 @ @ cm /Pattern cs /P scn " + todo, b"/S sh ",
             b"@ @ @ rg @ @ @ @ K " + todo, b"0 0 m 9 9 l 50 @ l h B ", b"1 J @ w 9 9 m 9 9 l S ", b"0 0 9 9 re 0 0 @ 1 re f* ",
             b"99 0 0 99 0 0 cm BI /W @ /H @ /BPC @ /CS /G ID 123 EI ",
             b"/Pattern CS /P SCN 0 w 0 0 m @ 99 l S ", b"/Pattern CS /P SCN @ w @ M 0 0 m 99 0 l 9 9 l S ",
             b"/G gs /Pattern CS /P SCN 0 0 m @ 99 l S "]
    rec = (b"/Font << /F << /Type /Font /Subtype /Type1 /BaseFont /Helvetica >> >> /XObject << /I 5 0 R /M 6 0 R /X 7 0 R >> /Pattern << /P 8 0 R >> "
           b"/Shading << /S << /ShadingType 2 /ColorSpace /DeviceRGB /Coords [0 0 500 500] /Function 9 0 R >> >> /ExtGState << /G << /LW -9 >> >>")
    base = dict(o5=fj(b"\x80\x20\x55" * 64, im + b"/BitsPerComponent 8 /ColorSpace /DeviceRGB "), o6=fj(b"\x55" * 8, im + b"/ImageMask true "),
                o7=fj(todo, form + grupo), o8=fj(b"0 0 5 5 re f", b"/PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 9 9] /XStep 9 /YStep 9 "
                      b"/Resources << >> "), o9=fn2)
    sube = [b"", b"1000000000000000 0 0 1000000000000000 0 0 cm " * 25, b"1 0 0 1 1000000000000000 1000000000000000 cm "
            b"1000000000000000 0 0 1000000000000000 0 0 cm " * 24, b".000000001 0 0 .000000001 0 0 cm " * 40,
            b"1000000000000000 0 0 .000000000000001 0 0 cm " * 21]
    for i, c in enumerate(cosas):
        mil = 1500 if i < 8 or i > 17 else 150
        for k, v in enumerate(GRANDES[:-1]):
            pon(f"cont{i}_{k}", c.replace(b"@", v), rec, **base)
            pon(f"cont{i}_{k}_mil", (b"q " + c.replace(b"@", v) + b"Q ") * mil, rec, **base)
        for k, s in enumerate(sube):
            pon(f"cont{i}_matriz{k}", s + c.replace(b"@", b"3"), rec, **base)
            pon(f"cont{i}_matriz{k}_mil", s + (b"q " + c.replace(b"@", b"3") + b"Q ") * mil, rec, **base)
    for k, v in enumerate(GRANDES):
        for i, p in enumerate((b"/MediaBox [0 0 @ 500]", b"/MediaBox [@ 0 500 @]", b"/Rotate @", b"/UserUnit @", b"/CropBox [@ @ 9 9]")):
            pon(f"num_pagina{i}_{k}", todo + cosas[1].replace(b"@", v), rec, p.replace(b"@", v) + b" ", **base)
        for i, m in enumerate((b"/Matrix [@ 0 0 @ 0 0]", b"/BBox [0 0 @ @]", b"/BBox [@ @ 0 0]", b"/Matrix [1 0 0 1 @ @]")):
            pon(f"num_form{i}_{k}", b"/I Do /I Do /G gs /I Do", xi + b" /ExtGState << /G << /SMask << /S /Alpha /G 5 0 R >> >> >>",
                o5=fj(todo, m.replace(b"@", v) + b" " + form + grupo))
        for i, m in enumerate((b"/XStep @", b"/YStep @ /XStep @", b"/BBox [0 0 @ @]", b"/Matrix [@ 0 0 @ 0 0]", b"/Matrix [1 0 0 1 @ @]",
                               b"/PaintType @", b"/PatternType @")):
            pon(f"num_patron{i}_{k}", b"/Pattern cs /P scn " + todo, b"/Pattern << /P 5 0 R >>", o5=fj(b"1 0 0 rg 0 0 5 5 re f", m.replace(b"@", v)
                + b" /PatternType 1 /PaintType 1 /TilingType 1 /BBox [0 0 9 9] /XStep 9 /YStep 9 /Resources << >> "))
        for i, m in enumerate((b"/FirstChar @ /Widths [@ 5 @]", b"/FirstChar 60 /Widths [@ @ @ @ @ @ @ @ @]", b"/Encoding << /Differences [@ /A /B] >>",
                               b"/FontDescriptor << /MissingWidth @ /Flags @ /ItalicAngle @ /StemV @ >>")):
            pon(f"num_fuente{i}_{k}", texto, b"/Font << /F 5 0 R >>", o5=b"<< /Type /Font /Subtype /TrueType /BaseFont /Arial "
                + m.replace(b"@", v) + b" >>")
        for i, m in enumerate((b"/DW @", b"/W [@ [@ 5] 1 @ @]", b"/W [0 65535 @ @ @ @]", b"/DW2 [@ @] /W2 [@ @ @ @ @ 1 [@ @ @]]")):
            for j, enc in enumerate((b"/Identity-V", b"6 0 R")):
                pon(f"num_cid{i}_{j}_{k}", texto, b"/Font << /F 5 0 R >>", o5=cero % (enc, cid % m.replace(b"@", v)),
                    o6=fj(cmap % (b"2 begincidrange <0000> <ffff> %s <0001> <0002> %s endcidrange" % (v, v)), b"/WMode 1 "))
        for i, m in enumerate((b"/LW @ /LC @ /LJ @ /ML @", b"/D [[@ @] @]", b"/ca @ /CA @", b"/Font [5 0 R @]")):
            pon(f"num_gs{i}_{k}", b"/G gs 0 0 m 9 99 l 200 200 l S " * 3000 + todo, b"/ExtGState << /G << %s >> >>" % m.replace(b"@", v), o5=b"0")
        pon(f"num_cifrado_{k}", todo)
        sale[-1] = (sale[-1][0], sale[-1][1], b"/ID [<00> <00>] /Encrypt << /Filter /Standard /V %s /R %s /Length %s /P %s /O <%s> /U <%s> >> "
                    % (v, v, v, v, b"00" * 32, b"00" * 32))
    # tiras de millones de pixeles por linea, cuyos lados solo coinciden en una: a lado 1000, una unidad es un pixel
    y, e = 1000 - 1701.5 / 16, 6e-11
    pon("tiras_tumbadas", b"0.5 0 0 0.5 0 0 cm " + b"".join(b"%d 0 m %d 1000 l %d 1000 l %d 0 l h " % (x, x, x + 20, x + 20)
                                                           for x in range(100, 750, 50))
        + b"".join(b"%.2f %.12f m %.2f %.12f l %.2f %.12f l %.2f %.12f l h " % (
            i / 100 - 4e6, y + 1 / 16 + e, i / 100 + 4e6, y - 1 / 16 + e, i / 100 + 4e6, y - 1 / 16 - e, i / 100 - 4e6, y + 1 / 16 - e)
            for i in range(50000, 56000)) + b"f")
    return [(s + (b"",))[:3] for s in sale]


def objstm_encadenados(n, propio=False):
    """n object streams: el /N de cada uno esta guardado en el siguiente (o en el primero, al final)"""
    out, filas = bytearray(b"%PDF-1.5\n"), {}
    for i in range(n):
        dentro = [(1000 + i, b"5")] + ([(1, b"<< /Type /Catalog /Pages 2 0 R >>"), (2, b"<< /Type /Pages /Kids [3 0 R] /Count 1 >>"),
                                        (3, b"<< /Type /Page /Parent 2 0 R /MediaBox [0 0 9 9] >>")] if i == 0 else [])
        cab = cuerpo = b""
        for k, (num, o) in enumerate(dentro):
            cab += b"%d %d " % (num, len(cuerpo))
            cuerpo += o + b" "
            filas[num] = (2, 10000 + i, k)
        filas[10000 + i] = (1, len(out), 0)
        sig = b"%d 0 R" % (1000 + (i + 1) % n) if i < n - 1 or propio else b"1"
        out += b"%d 0 obj\n<< /Type /ObjStm /N %s /First %d /Length %d >>\nstream\n%s\nendstream\nendobj\n" % (
            10000 + i, sig, len(cab), len(cab + cuerpo), cab + cuerpo)
    x = len(out)
    filas[9999] = (1, x, 0)
    tabla = b"".join(bytes([t]) + a.to_bytes(4, "big") + bytes([b]) for _, (t, a, b) in sorted(filas.items()))
    idx = b" ".join(b"%d 1" % k for k in sorted(filas))
    out += b"9999 0 obj\n<< /Type /XRef /Size 99999 /Root 1 0 R /W [1 4 1] /Index [%s] /Length %d >>\nstream\n%s\nendstream\nendobj\n" % (
        idx, len(tabla), tabla)
    return bytes(out + b"startxref\n%d\n%%%%EOF" % x)


def libre():
    """La memoria sin usar, en bytes; si no se sabe, 8 GB"""
    try:
        if os.name == "nt":
            x = (ctypes.c_uint64 * 8)()
            ctypes.cast(x, ctypes.POINTER(ctypes.c_uint32))[0] = 64
            return x[2] if ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(x)) else 8 << 30
        with open("/proc/meminfo") as f:
            return next(int(l.split()[1]) for l in f if l.startswith("MemAvailable")) * 1024
    except (OSError, StopIteration):
        return 8 << 30


def juntos(trabajos, out, a):
    """{(exe, fichero): lo que da ejecuta}. Varios a la vez, sin pasar de la memoria libre: lo que pide cada uno se sabe de la
    vez anterior (salida/pesos.json), y uno nuevo de los gordos va como si pidiera 8 GB. Lo que falla acompañado se repite
    solo, y eso es lo que cuenta: con el ordenador lleno, un tiempo no dice nada."""
    apuntes = os.path.join(AQUI, "salida", "pesos.json")
    try:
        with open(apuntes) as f:
            pesos = json.load(f)
    except (OSError, ValueError):
        pesos = {}
    clave = lambda t: os.path.basename(out) + "/" + t[1]
    pide = {t: 1.3 * pesos.get(clave(t), [200 if t[1].startswith("fuzz") else 8000])[0] + 100 for t in trabajos}
    tarda = lambda t: pesos.get(clave(t), [0, 0 if t[1].startswith("fuzz") else 36])[-1]
    tope = max(8 << 30, libre() * 0.7) / 2**20
    cond, gasto, res = threading.Condition(), [0, 0], {}
    cola = sorted(trabajos, key=tarda, reverse=True)       # los largos, primero

    def obrero():
        while True:
            with cond:
                while True:
                    if not cola:
                        return
                    t = next((t for t in cola if not gasto[1] or gasto[0] + pide[t] <= tope), None)
                    if t:
                        break
                    cond.wait()
                cola.remove(t)
                gasto[0] += pide[t]
                gasto[1] += 1
            try:
                r = ejecuta(t[0], os.path.join(out, t[1]), a.lado, a.limite)
            finally:
                with cond:
                    gasto[0] -= pide[t]
                    gasto[1] -= 1
                    cond.notify_all()
            res[t] = r

    with ThreadPoolExecutor(a.hilos) as ex:
        for f in [ex.submit(obrero) for _ in range(a.hilos)]:
            f.result()
    for t in trabajos:
        if res[t][0] != "aguanta" and a.hilos > 1:
            antes, res[t] = res[t], ejecuta(t[0], os.path.join(out, t[1]), a.lado, a.limite)
            print("  repetido solo:", os.path.basename(t[0]), t[1], "%s en %.1f s; solo, %s en %.1f s" % (*antes[:2], *res[t][:2]), flush=True)
    for t in trabajos:                                     # lo mas que ha pedido con cualquiera de los ejecutables
        if res[t][2] > 400 or res[t][1] > 3 or not t[1].startswith("fuzz"):
            v = pesos.get(clave(t), [0, 0])
            pesos[clave(t)] = [max(v[0], round(res[t][2])), max(v[1], round(res[t][1], 1))]
    with open(apuntes + str(os.getpid()), "w") as f:
        json.dump(pesos, f)
    os.replace(apuntes + str(os.getpid()), apuntes)
    return res


def corpus(a):
    out = os.path.join(AQUI, "salida", "propios" if a.orden == "propios" else
                       "hostil" + ("" if a.semilla is None else str(a.semilla)))
    if a.orden == "propios":
        propios(out)
        shutil.rmtree(os.path.join(out, "fuzz"), ignore_errors=True)
        os.makedirs(os.path.join(out, "fuzz"))
        import hostil as h
        for nombre, o, extra in pequenos():
            with open(os.path.join(out, "fuzz", nombre + ".pdf"), "wb") as f:
                f.write(h.ensamblar(o, 1, extra))
        for n in (1, 2, 5, 40, 3000):
            for propio in (False, True):
                with open(os.path.join(out, "fuzz", f"objstm{n}_{propio}.pdf"), "wb") as f:
                    f.write(objstm_encadenados(n, propio))
    else:                                               # siempre de nuevo: el corpus de la arena crece
        shutil.rmtree(out, ignore_errors=True)
        subprocess.run([sys.executable, os.path.join(ARENA, "hostil.py"), "todos", "--out", out, "--n", str(a.n)]
                       + ([] if a.semilla is None else ["--semilla", str(a.semilla)]), check=True, stdout=subprocess.DEVNULL)
        faltan = set(json.loads(subprocess.run([sys.executable, "-c", "import sys, json; sys.path.insert(0, sys.argv[1]); "
                                                "import hostil; print(json.dumps(list(hostil.CASOS)))", ARENA],
                                               capture_output=True, text=True, check=True).stdout)) - {f[:-4] for f in os.listdir(out)}
        assert not faltan, faltan
    casos = sorted(f for f in os.listdir(out) if f.endswith(".pdf"))
    if a.casos:
        casos = [c + ".pdf" for c in a.casos]
    fuzz = [] if a.casos else [os.path.join("fuzz", f) for f in sorted(os.listdir(os.path.join(out, "fuzz")))]
    mal = 0
    exes = a.exe or [EXE, UB] + [ASAN] * os.path.exists(ASAN)
    res = juntos([(exe, f) for exe in exes for f in casos + fuzz], out, a)
    for exe in exes:
        print("==", os.path.basename(exe), flush=True)
        for c in casos:
            e, s, mb, dice = res[exe, c]
            if c.startswith("repite_") and e == "aguanta" and ('"error"' in dice or mb > REPETIDOS and exe != ASAN):
                e = "pierde"
            mal += e != "aguanta"
            print(f"{'  ' if e == 'aguanta' else 'X '}{c[:-4]:<22} {e:<8} {s:6.2f} s {mb:7.0f} MB  {dice[-90:]}", flush=True)
        rs = [(f, *res[exe, f]) for f in fuzz]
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
        elif modo < 0.47:                                  # una referencia, a otro objeto: salen ciclos y cosas de otro tipo
            g = re.compile(rb"(?<!\d)(\d{1,6}) 0 R").search(m, i, i + 4000)
            otros = re.compile(rb"(?<!\d)(\d{1,6}) 0 (?:R|obj)").search(m, r.randrange(len(m)))
            if g and otros:
                m[g.start(1):g.end(1)] = otros.group(1).rjust(len(g.group(1)), b"0")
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
    a.add_argument("--hilos", type=int, default=6)
    a.add_argument("--tope", type=float, default=5, help="MB del PDF sano mas grande que se muta")
    a = a.parse_args()
    a.lado = a.lado or (200 if a.orden == "mutar" else 1000)
    sys.exit(1 if (mutar if a.orden == "mutar" else corpus)(a) else 0)
