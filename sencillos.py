"""PDF sencillos y validos sorteados, contra PDFium: python sencillos.py [SEMILLA] [VECES] [TEMA...]
                                                         python sencillos.py propios

Cada tema (las funciones t_*) hace VECES ficheros (8) de una pagina de 200 x 200 puntos con cuatro celdas, y en cada celda
algo de ISO 32000 que dibuja cualquier lector: texto de todas las clases, imagenes, transparencia, recortes, formularios,
anotaciones, contenido opcional, cajas y estructura del fichero. La semilla cambia las medidas, los colores y lo que se
combina. Se mira celda a celda, como en la arena: bloques de 8 x 8 que se diferencian en mas de 32 niveles.

PDFium tambien se equivoca: lo que hace a su manera esta apuntado en SABIDO, con el motivo, y no cuenta como fallo.
propios: un caso por cada fallo corregido, con la respuesta calculada aqui, sin PDFium.
Deja los PDF, los dos dibujos y las parejas malas en salida/sencillos. EXE: otro lector. GUARDA=1: guarda todas las parejas.
Necesita pypdfium2, fontTools, Pillow y cryptography, y ARENA (como en pruebas.py), de donde sale la letra.
"""
import binascii
import functools
import hashlib
import io
import math
import os
import random
import re
import statistics
import struct
import subprocess
import sys
import zlib
from concurrent.futures import ThreadPoolExecutor

os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")            # pide mucha memoria por hilo
import numpy as np

import pruebas as p

SAL = os.path.join(p.AQUI, "salida", "sencillos")
LADO = 400
UMBRAL = 0.04                    # parte de los bloques de una celda que se perdona (bordes)
IMAGENES = {"imagen", "espacios_imagen", "indexado", "mascaras", "plantilla", "en_linea", "jpeg", "jpx", "fax", "jpeg_color", "jpx_raro", "mascara_doble", "partido",
            "estructura", "estructura_rara", "cifrado", "longitud"}
SABIDO = [                       # (tema, etiqueta, por que se aparta PDFium)
    ("modos", r"^Tr ([4-7]\+|\d\+[4-7])", "si cambia Tr dentro de un BT, olvida el recorte de lo anterior"),
    ("type3", r"^form", "un formulario dentro de un glifo d1 no coge el color del texto"),
    ("sin_incrustar", r"TrueType /Encoding<<", "no mira /Differences en una TrueType sin incrustar"),
    (".*", r"cal(rgb|gray)", "las imagenes CalRGB y CalGray, sin su gamma"),
    ("espacios_imagen|imagen|indexado|mascaras|en_linea", r"\*", "el predictor 2 con menos de 8 bits"),
    ("plantilla", r" ca$", "aplica dos veces la opacidad a una mascara de estampar"),
    (".*", r"devn[23]-\w+-f0", "interpola a su manera las funciones de muestras de varias entradas"),
    ("fusion", r"ColorDodge|ColorBurn", "con el fondo en 0 o en 1, como en la norma de 2008 y no en la de 2020"),
    ("mascara_suave|mascara_doble", r" SMask-nulo", "una imagen con /SMask null no hace caso de la mascara del estado"),
    ("grupos_hondos|mascara_doble", r"sin grupo(: \[\d|$)", "toma por grupo un formulario que no lo es si hay opacidad o mascara"),
    ("cifrado", r"Crypt", "descifra tambien lo que /Crypt /Identity deja sin cifrar"),
    ("espacios_imagen", r"^lab ", "los colores Lab que no caben en sRGB, recortados de otra manera"),
    ("opcional", r"solo", "no mira /P si /OCGs no es una lista"),
    ("jpx", r"SMaskInData", "mezcla con blanco lo que se transparenta"),
    ("estructura_rara", r"^borrado$", "lo que borra una tabla clasica sigue estando, si lo trae una anterior; con las de stream, no"),
]


# ------------------------------------------------------------------ escribir PDF
def b(x):
    return x if isinstance(x, bytes) else x.encode("latin1")


def n(x):
    s = f"{x:.4f}".rstrip("0").rstrip(".")
    return "0" if s in ("-0", "") else s


def ns(*v):
    return " ".join(n(x) for x in v)


class Doc:
    """Objetos sueltos y las cuatro celdas de la pagina."""

    def __init__(self, r):
        self.r, self.objs = r, {}
        self.k = 9
        self.cont, self.rec = [], {}
        self.pag = ""              # mas claves de la pagina
        self.cat = ""              # y del catalogo
        self.media = "/MediaBox[0 0 200 200]"
        self.annots = []
        self.pasos = {}            # como se escribe el fichero
        self.etq = [""] * 4
        self.espera = {}           # celda: lo que tiene que salir, si se calcula aqui en vez de preguntar a PDFium
        self.celda = 0
        self.hecho = None          # el fichero ya escrito, si no lo hace escribe()
        self.cambia = None         # lo que se le hace al fichero despues de escribirlo

    def obj(self, x):
        self.k += 1
        self.objs[self.k] = b(x)
        return f"{self.k} 0 R"

    def flujo(self, dic, datos, comprime=None):
        datos = b(datos)
        if comprime is None:
            comprime = self.r.random() < 0.5
        if comprime and "/Filter" not in dic:
            datos = zlib.compress(datos)
            dic += "/Filter/FlateDecode"
        return self.obj(b(f"<<{dic}/Length {len(datos)}>>stream\n") + datos + b"\nendstream")

    def res(self, cat, v):
        d = self.rec.setdefault(cat, {})
        for a, w in d.items():
            if w == v:
                return a
        k = f"{cat[0]}{sum(map(len, self.rec.values()))}"
        d[k] = v
        return k

    def recursos(self, rec=None):
        rec = self.rec if rec is None else rec
        return "<<" + "".join(f"/{c}<<" + "".join(f"/{a} {v}" for a, v in d.items()) + ">>" for c, d in rec.items()) + ">>"

    def gs(self, v):
        return f"/{self.res('ExtGState', v)} gs "

    def form(self, cont, caja="0 0 90 90", mas="", rec=None, comprime=None):
        return self.flujo(f"/Type/XObject/Subtype/Form/BBox[{caja}]{mas}/Resources{self.recursos(rec or {})}", cont, comprime)

    def do(self, ref):
        return f"/{self.res('XObject', ref)} Do "

    def pon(self, c, etq=""):
        """Contenido de la celda que toca, con el origen en su esquina; mide 90 x 90."""
        i = self.celda
        self.cont.append(b(f"q 1 0 0 1 {5 + 100 * (i % 2)} {105 - 100 * (i // 2)} cm\n") + b(c) + b"\nQ\n")
        self.etq[i] = etq
        self.celda += 1

    def bytes(self):
        if self.hecho:
            return self.hecho
        z = escribe(self)
        return self.cambia(z) if self.cambia else z


def rc4(k, d):
    s, j, i = list(range(256)), 0, 0
    for a in range(256):
        j = (j + s[a] + k[a % len(k)]) & 255
        s[a], s[j] = s[j], s[a]
    j, o = 0, bytearray()
    for x in d:
        i = (i + 1) & 255
        j = (j + s[i]) & 255
        s[i], s[j] = s[j], s[i]
        o.append(x ^ s[(s[i] + s[j]) & 255])
    return bytes(o)


def aes(k, iv, d, relleno=True, modo="CBC"):
    from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes
    if relleno:
        m = 16 - len(d) % 16
        d += bytes([m]) * m
    e = Cipher(algorithms.AES(k), modes.ECB() if modo == "ECB" else modes.CBC(iv)).encryptor()
    return e.update(d) + e.finalize()


RELL = binascii.unhexlify("28BF4E5E4E758A4164004E56FFFA01082E2E00B6D0683E802F0CA9FE6453697A")


def hash_r6(c, sal, u=b""):
    k = hashlib.sha256(c + sal + u).digest()
    i = 0
    while True:
        e = aes(k[:16], k[16:32], (c + k + u) * 64, False)
        k = [hashlib.sha256, hashlib.sha384, hashlib.sha512][sum(e[:16]) % 3](e).digest()
        i += 1
        if i >= 64 and e[-1] <= i - 32:
            return k[:32]


def cifra(doc, clase, r):
    """Cifra objetos con contrasena vacia. Devuelve (diccionario /Encrypt, id)."""
    ide = r.randbytes(16)
    P = -r.choice([4, 44, 1852, 3904])
    meta = r.random() < 0.7
    if clase in ("RC4-40", "RC4-128", "RC4-96", "AESV2", "V4-RC4"):
        R = {"RC4-40": 2, "RC4-128": 3, "RC4-96": 3}.get(clase, 4)
        L = {"RC4-40": 5, "RC4-96": 12}.get(clase, 16)
        due = hashlib.md5(RELL).digest()
        for _ in range(50 if R > 2 else 0):
            due = hashlib.md5(due[:L]).digest()
        o = RELL
        for i in range(20 if R > 2 else 1):
            o = rc4(bytes(x ^ i for x in due[:L]), o)
        k = hashlib.md5(RELL + o + struct.pack("<i", P) + ide + (b"\xff" * 4 if R == 4 and not meta else b"")).digest()
        for _ in range(50 if R > 2 else 0):
            k = hashlib.md5(k[:L]).digest()
        k = k[:L]
        if R == 2:
            u = rc4(k, RELL)
        else:
            u = hashlib.md5(RELL + ide).digest()
            for i in range(20):
                u = rc4(bytes(x ^ i for x in k), u)
            u += bytes(16)
        d = f"/Filter/Standard/R {R}/P {P}/O<{o.hex()}>/U<{u.hex()}>"
        d += {2: "/V 1", 3: f"/V 2/Length {L * 8}"}.get(R, "")
        if R == 4:
            m = "AESV2" if clase == "AESV2" else "V2"
            d += f"/V 4/Length 128/CF<</StdCF<</AuthEvent/DocOpen/CFM/{m}/Length 16>>>>/StmF/StdCF/StrF/StdCF"
            d += "" if meta else "/EncryptMetadata false"

        def pone(num, x):
            kk = hashlib.md5(k + struct.pack("<I", num)[:3] + b"\0\0" + (b"sAlT" if clase == "AESV2" else b"")).digest()
            kk = kk[:min(16, L + 5)]
            if clase == "AESV2":
                iv = r.randbytes(16)
                return iv + aes(kk, iv, x)
            return rc4(kk, x)
    else:
        k = r.randbytes(32)
        f = hash_r6 if clase == "AESV3-R6" else lambda c, s, u=b"": hashlib.sha256(c + s + u).digest()
        s = [r.randbytes(8) for _ in range(4)]
        u = f(b"", s[0]) + s[0] + s[1]
        ue = aes(f(b"", s[1]), bytes(16), k, False)
        o = f(b"x", s[2], u) + s[2] + s[3]
        oe = aes(f(b"x", s[3], u), bytes(16), k, False)
        pe = aes(k, b"", struct.pack("<i", P) + b"\xff" * 4 + (b"T" if meta else b"F") + b"adb" + r.randbytes(4), False, "ECB")
        d = (f"/Filter/Standard/V 5/R {6 if clase == 'AESV3-R6' else 5}/Length 256/P {P}/O<{o.hex()}>/U<{u.hex()}>/OE<{oe.hex()}>"
             f"/UE<{ue.hex()}>/Perms<{pe.hex()}>/CF<</StdCF<</AuthEvent/DocOpen/CFM/AESV3/Length 32>>>>/StmF/StdCF/StrF/StdCF")
        d += "" if meta else "/EncryptMetadata false"

        def pone(num, x):
            iv = r.randbytes(16)
            return iv + aes(k, iv, x)
    for num, o in list(doc.objs.items()):
        if b">>stream\n" not in o:
            doc.objs[num] = re.sub(rb"@@(\w*)@@", lambda m: b"<%s>" % pone(num, bytes.fromhex(m[1].decode())).hex().encode(), o)
            continue
        cab, resto = o.split(b">>stream\n", 1)
        if b"/Crypt" in cab:
            continue
        datos = pone(num, resto[:-len(b"\nendstream")])
        i = cab.rindex(b"/Length ")
        doc.objs[num] = cab[:i] + b"/Length %d" % len(datos) + b">>stream\n" + datos + b"\nendstream"
    return f"<<{d}>>", ide.hex()


def escribe(d):
    r, q = d.r, d.pasos
    cont = d.cont
    if "conts" not in d.__dict__:
        if q.get("partido"):
            refs = [d.flujo("", c) for c in cont]
            d.conts = "[" + " ".join(refs) + "]"
        else:
            d.conts = d.flujo("", b"".join(cont))
    for i in range(len(d.annots) // 3):        # alguna que ya no esta
        d.annots.insert(r.randrange(len(d.annots)), r.choice(["null", "9999 0 R"]))
    annots = f"/Annots[{' '.join(d.annots)}]" if d.annots else ""
    rec = "/Resources" + d.recursos()
    arriba, abajo = (rec, "") if q.get("hereda") else ("", rec)
    d.objs[1] = b(f"<</Type/Catalog/Pages 2 0 R{d.cat}>>")
    d.objs[2] = b(f"<</Type/Pages/Kids[3 0 R]/Count 1{arriba}{q.get('pages', '')}>>")
    d.objs[3] = b(f"<</Type/Page/Parent 2 0 R{d.media}{abajo}{annots}/Contents {d.conts}{d.pag}>>")
    off, metidos = {}, {}
    if q.get("objstm"):                # antes de cifrar: dentro, las cadenas van sin cifrar
        van = [i for i, o in sorted(d.objs.items()) if b"stream\n" not in o]
        d.k += 1
        cab, cue = b"", b""
        for j, i in enumerate(van):
            cab += b"%d %d " % (i, len(cue))
            cue += re.sub(rb"@@(\w*)@@", rb"<\1>", d.objs.pop(i)) + b"\n"
            metidos[i] = (d.k, j)
        z = zlib.compress(cab + cue)
        d.objs[d.k] = b"<</Type/ObjStm/N %d/First %d/Filter/FlateDecode/Length %d>>stream\n" % (len(van), len(cab), len(z)) + z + b"\nendstream"
    enc = ""
    if q.get("cifra"):
        e, ide = cifra(d, q["cifra"], r)
        d.k += 1
        d.objs[d.k] = b(e)
        nenc = d.k
        enc = f"/Encrypt {d.k} 0 R/ID[<{ide}><{ide}>]"
    else:
        nenc = 0
    for num, o in d.objs.items():
        d.objs[num] = o if b"stream\n" in o else re.sub(rb"@@(\w*)@@", rb"<\1>", o)
    fin = b(q.get("eol", "\n"))
    out = b"%PDF-" + b(q.get("version", "1.7")) + fin + b"%\xe2\xe3\xcf\xd3" + fin
    out = q.get("delante", b"") + out
    base = len(q.get("delante", b"")) if q.get("resta") else 0
    objs = dict(sorted(d.objs.items()))
    if q.get("hibrida"):               # la /Font y los XObject, solo en la tabla que cuelga de /XRefStm
        van = [i for i, o in objs.items() if b"stream\n" not in o and i > 9]
        van = van or [2]
        cab, cue = b"", b""
        for i in van:
            cab += b"%d %d " % (i, len(cue))
            cue += objs.pop(i) + b"\n"
        d.k += 1
        objs[d.k] = b"<</Type/ObjStm/N %d/First %d/Length %d>>stream\n" % (len(van), len(cab), len(cab + cue)) + cab + cue + b"\nendstream"
        fil = b"".join(b"\2" + struct.pack(">HB", d.k, j) for j in range(len(van)))
        d.k += 1
        objs[d.k] = b(f"<</Type/XRef/Size {d.k + 1}/W[1 2 1]/Index[{' '.join(f'{i} 1' for i in van)}]/Length {len(fil)}>>stream\n") + fil + b"\nendstream"
    items = list(objs.items())
    if q.get("desorden"):
        r.shuffle(items)
    for i, o in items:
        off[i] = len(out) - base
        out += b"%d 0 obj" % i + fin + o + fin + b"endobj" + fin
    tam = d.k + 1
    rot = q.get("xref")
    if rot == "corrido":
        off = {i: v + 3 for i, v in off.items()}
    x = len(out) - base
    if q.get("objstm") or q.get("xrefstm"):
        tam += 1
        off[d.k + 1] = x
        w = q.get("anchos", (1, 3, 1))
        fil = b""
        for i in range(tam):
            t = (2, *metidos[i]) if i in metidos else (1, off[i], 0) if i in off else (0, 0, 0)
            fil += b"".join(v.to_bytes(a, "big") for v, a in zip(t, w))
        s = sum(w)
        dp = ""
        if q.get("pred"):
            ant, z = bytes(s), b""
            for i in range(0, len(fil), s):
                f = fil[i:i + s]
                z += b"\2" + bytes((a - c) & 255 for a, c in zip(f, ant))
                ant = f
            fil, dp = z, f"/DecodeParms<</Predictor 12/Columns {s}>>"
        z = zlib.compress(fil)
        out += b(f"{tam - 1} 0 obj\n<</Type/XRef/Size {tam}/W[{w[0]} {w[1]} {w[2]}]/Root 1 0 R{enc}{dp}/Filter/FlateDecode"
                 f"/Length {len(z)}>>stream\n") + z + b"\nendstream\nendobj\n"
    elif rot != "falta":
        out += b"xref" + fin
        if q.get("tramos"):
            i = 0
            while i < tam:
                if i and i not in off:
                    i += 1
                    continue
                j = i + 1
                while j in off:
                    j += 1
                out += b"%d %d" % (i, j - i) + fin
                out += b"".join(b"%010d 00000 n\r\n" % off[a] if a else b"0000000000 65535 f\r\n" for a in range(i, j))
                i = j
        else:
            out += b"0 %d" % tam + fin
            out += b"".join(b"%010d 00000 n\r\n" % off[a] if a in off else b"0000000000 65535 f\r\n" for a in range(tam))
        out += b"trailer" + fin + b(f"<</Size {tam}/Root 1 0 R{enc}{f'/XRefStm {off[d.k]}' if q.get('hibrida') else ''}>>") + fin
    if rot == "cero":
        x = 0
    out += b"startxref" + fin + b"%d" % x + fin + b"%%EOF" + b(q.get("cola", "\n"))
    for cambio in q.get("revisiones", ()):
        # {numero: objeto nuevo}
        y = {}
        for i, o in cambio.items():
            y[i] = len(out) - base
            out += b"%d 0 obj\n" % i + b(o) + b"\nendobj\n"
        x2 = len(out) - base
        out += b"xref\n" + b"".join(b"%d 1\n%010d 00000 n\r\n" % (i, v) for i, v in sorted(y.items()))
        out += b"trailer\n<</Size %d/Root 1 0 R/Prev %d>>\nstartxref\n%d\n%%%%EOF\n" % (tam, x, x2)
        x = x2
    return out


# ------------------------------------------------------------------ letra: NotoSans recortada, en todos los formatos
PALABRAS = ["Hola", "Boom", "RPGle", "Marte", "Fiuu", "AVal", "Zinc", "Queso", "Gato", "Kilo", "\u00f1\u00e9A", "\u00d1o\u20ac"]
LETRAS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789 .-\u00f1\u00e9\u00d1\u20ac\u2022"


@functools.lru_cache(None)
def noto():
    from fontTools import subset
    from fontTools.ttLib import TTFont
    f = TTFont(os.path.join(p.ARENA, "fuentes", "NotoSans-Regular.ttf"))
    o = subset.Options(layout_features=[], glyph_names=True, notdef_outline=True, hinting=False)
    s = subset.Subsetter(o)
    s.populate(text=LETRAS)
    s.subset(f)
    g = io.BytesIO()
    f.save(g)
    return g.getvalue()


def abre():
    from fontTools.ttLib import TTFont
    return TTFont(io.BytesIO(noto()))


@functools.lru_cache(None)
def datos():
    """(orden de glifos, avance de cada letra en milesimas, nombre de cada letra)."""
    f = abre()
    cm, em = f.getBestCmap(), f["head"].unitsPerEm
    return f.getGlyphOrder(), {chr(c): f["hmtx"][g][0] * 1000 / em for c, g in cm.items()}, {chr(c): g for c, g in cm.items()}


@functools.lru_cache(None)
def truetype(tablas, nombres=True):
    """tablas: ((plataforma, codificacion, desplazamiento o None para Unicode o 'mac'), ...)"""
    from fontTools.ttLib.tables._c_m_a_p import CmapSubtable
    f = abre()
    cm = f.getBestCmap()
    f["cmap"].tables = []
    for pl, en, de in tablas:
        t = CmapSubtable.newSubtable(0 if pl == 1 else 4)
        t.platformID, t.platEncID, t.language = pl, en, 0
        if pl == 1:
            t.cmap = {}
            for c, g in cm.items():
                try:
                    t.cmap[chr(c).encode("mac_roman")[0]] = g
                except UnicodeEncodeError:
                    pass
        else:
            t.cmap = {c if de is None else de + c: g for c, g in cm.items() if de is None or c < 256}
        f["cmap"].tables.append(t)
    if not tablas:
        del f["cmap"]
    if not nombres:
        f["post"].formatType = 3.0
    g = io.BytesIO()
    f.save(g)
    return g.getvalue()


@functools.lru_cache(None)
def cff(cid=False, propia=False, cuentas=False):
    """CFF suelta; propia: con codificacion propia (la letra k de LETRAS, en el codigo 33 + k)."""
    from fontTools.fontBuilder import FontBuilder
    from fontTools.pens.t2CharStringPen import T2CharStringPen
    from fontTools.pens.qu2cuPen import Qu2CuPen
    f = abre()
    gs, em = f.getGlyphSet(), f["head"].unitsPerEm
    orden = f.getGlyphOrder()
    from fontTools.pens.transformPen import TransformPen
    cs = {}
    for g in orden:
        pen = T2CharStringPen(round(gs[g].width * 1000 / em), gs)
        gs[g].draw(TransformPen(Qu2CuPen(pen, 0.5, all_cubic=False), (1000 / em, 0, 0, 1000 / em, 0, 0)))
        cs[g] = pen.getCharString()
        if cuentas:                    # cada numero, de otra manera: da lo mismo
            p_, k = [], 0
            for x in cs[g].program:
                if isinstance(x, (int, float)):
                    p_ += [[2 * x, 2, "div"], [x + 7, 7, "sub"], [-x, "neg"], [x - 9, 9, "add"], [x, 5, "exch", "drop", x, "exch", "drop"], [x, "dup", "drop"],
                           [x, 1, "mul"], [x, 3, 1, "index", "drop", "drop"]][k % 8]
                    k += 1
                else:
                    p_.append(x)
            cs[g].program = p_
    fb = FontBuilder(1000, isTTF=False)
    fb.setupGlyphOrder(orden)
    fb.font.recalcBBoxes = not cuentas      # fontTools no sabe hacerlas
    fb.setupCharacterMap(f.getBestCmap())
    fb.setupCFF("NotoPrueba", {"FullName": "NotoPrueba"}, cs, {})
    t = fb.font["CFF "].cff
    top = t.topDictIndex[0]
    if propia:
        e = [".notdef"] * 256
        for k, c in enumerate(LETRAS):
            e[33 + k] = datos()[2][c]
        top.Encoding = e
    if cid == "otf":
        g = io.BytesIO()
        fb.setupHorizontalMetrics({k: (round(f["hmtx"][k][0] * 1000 / em), 0) for k in orden})
        fb.setupHorizontalHeader(ascent=1069, descent=-293)
        fb.setupOS2()
        fb.setupNameTable({"familyName": "NotoPrueba", "styleName": "Regular"})
        fb.setupPost()
        fb.save(g)
        return g.getvalue()
    if cid:
        from fontTools.cffLib import FDArrayIndex, FDSelect, FontDict
        top.ROS = ("Adobe", "Identity", 0)
        top.CIDCount = len(orden)
        top.CIDFontVersion = top.CIDFontRevision = 0
        top.CIDFontType = 0
        fd = FontDict()
        fd.Private = top.Private
        fd.setCFF2(False) if hasattr(fd, "setCFF2") else None
        top.FDArray = FDArrayIndex()
        top.FDArray.append(fd)
        top.FDSelect = FDSelect()
        top.FDSelect.format = 3
        top.FDSelect.gidArray = [0] * len(orden)
        # charset al reves para que CID y glifo no coincidan
        if cid == "vuelta":
            top.charset = [".notdef"] + [f"cid{len(orden) - i:05d}" for i in range(1, len(orden))]
        else:
            top.charset = [".notdef"] + [f"cid{i:05d}" for i in range(1, len(orden))]
        ch = top.CharStrings
        viejo = dict(ch.charStrings)
        ch.charStrings = {a: viejo[g] for a, g in zip(top.charset, orden)}
        ch.fdArray, ch.fdSelect = top.FDArray, top.FDSelect
        for a in ch.charStrings.values() if not ch.charStringsAreIndexed else []:
            a.fdSelectIndex = 0
        for k in ("Private", "Encoding"):
            if k in top.rawDict:
                del top.rawDict[k]
            if hasattr(top, k):
                delattr(top, k)
    g = io.BytesIO()
    t.compile(g, fb.font)
    return g.getvalue()


def opentype():
    return cff("otf")


def _t1num(v):
    v = int(v)
    if -107 <= v <= 107:
        return bytes([v + 139])
    if 108 <= v <= 1131:
        v -= 108
        return bytes([(v >> 8) + 247, v & 255])
    if -1131 <= v <= -108:
        v = -v - 108
        return bytes([(v >> 8) + 251, v & 255])
    return b"\xff" + struct.pack(">i", v)


def _t1cif(d, k):
    s = bytearray()
    for x in d:
        c = x ^ (k >> 8)
        k = ((c + k) * 52845 + 22719) & 0xffff
        s.append(c)
    return bytes(s)


@functools.lru_cache(None)
def tipo1(propia=False, hexa=False, pfb=False):
    """Type 1 escrita aqui. propia: codificacion propia, como en cff(). Devuelve (datos, l1, l2, l3)."""
    from fontTools.pens.basePen import BasePen
    f = abre()
    gs, em = f.getGlyphSet(), f["head"].unitsPerEm

    class Pluma(BasePen):
        def __init__(self, gs):
            super().__init__(gs)
            self.s, self.x, self.y = b"", 0, 0

        def _d(self, pts, op):
            o = b""
            for x, y in pts:
                x, y = round(x * 1000 / em), round(y * 1000 / em)
                o += _t1num(x - self.x) + _t1num(y - self.y)
                self.x, self.y = x, y
            self.s += o + bytes([op])

        def _moveTo(self, a):
            self._d([a], 21)

        def _lineTo(self, a):
            self._d([a], 5)

        def _curveToOne(self, a, c, d):
            self._d([a, c, d], 8)

        def _closePath(self):
            self.s += b"\x09"

    cs = b""
    for g in f.getGlyphOrder():
        pl = Pluma(gs)
        gs[g].draw(pl)
        s = _t1num(0) + _t1num(round(gs[g].width * 1000 / em)) + b"\x0d" + pl.s + b"\x0e"
        s = _t1cif(b"\0\0\0\0" + s, 4330)
        cs += b"/%s %d RD " % (g.encode(), len(s)) + s + b" ND\n"
    priv = (b"dup /Private 8 dict dup begin\n/RD {string currentfile exch readstring pop} executeonly def\n/ND {noaccess def} executeonly def\n"
            b"/NP {noaccess put} executeonly def\n/BlueValues [] def\n/MinFeature {16 16} def\n/password 5839 def\n/lenIV 4 def\n"
            b"/Subrs 1 array\ndup 0 5 RD " + _t1cif(b"\0\0\0\0\x0b", 4330) + b" NP\nND\n"
            b"2 index /CharStrings %d dict dup begin\n" % len(f.getGlyphOrder()) + cs +
            b"end\nend\nreadonly put\nnoaccess put\ndup/FontName get exch definefont pop\nmark currentfile closefile\n")
    if propia:
        en = b"/Encoding 256 array\n0 1 255 {1 index exch /.notdef put} for\n"
        en += b"".join(b"dup %d /%s put\n" % (33 + k, datos()[2][c].encode()) for k, c in enumerate(LETRAS)) + b"readonly def\n"
    else:
        en = b"/Encoding StandardEncoding def\n"
    a = (b"%!PS-AdobeFont-1.0: NotoPrueba\n11 dict begin\n/FontInfo 2 dict dup begin /version (1) readonly def end readonly def\n"
         b"/FontName /NotoPrueba def\n/PaintType 0 def\n/FontType 1 def\n/FontMatrix [0.001 0 0 0.001 0 0] readonly def\n" + en +
         b"/FontBBox {-1000 -400 3000 1100} readonly def\ncurrentdict end\ncurrentfile eexec\n")
    e = _t1cif(b"abcd" + priv, 55665)
    if hexa:
        e = binascii.hexlify(e)
        e = b"\n".join(e[i:i + 64] for i in range(0, len(e), 64))
    c = b"\n" + (b"0" * 64 + b"\n") * 8 + b"cleartomark\n"
    if pfb:
        t = b"".join(b"\x80" + bytes([k]) + struct.pack("<I", len(z)) + z for k, z in ((1, a), (2, e), (1, c))) + b"\x80\x03"
        return t, len(a), len(e), len(c)
    return a + e + c, len(a), len(e), len(c)


def descriptor(d, banderas, clave="", datos_=None, dic=""):
    f = f"/{clave} {d.flujo(dic, datos_)}" if clave else ""
    return d.obj(f"<</Type/FontDescriptor/FontName/ABCDEF+NotoPrueba/Flags {banderas}/FontBBox[-600 -300 2600 1100]/ItalicAngle 0"
                 f"/Ascent 1069/Descent -293/CapHeight 714/StemV 80/MissingWidth 500{f}>>")


def lit(s, r=None):
    """Una cadena PDF, en cualquiera de sus formas."""
    s = b(s)
    if r and r.random() < 0.4:
        h = s.hex()
        return "<" + (h.upper() if r.random() < 0.5 else " ".join(h[i:i + 4] for i in range(0, len(h), 4))) + ">"
    o = ""
    for c in s:
        if c in b"()\\":
            o += "\\" + chr(c)
        elif c < 32 or c > 126 or (r and r.random() < 0.05):
            o += f"\\{c:03o}"
        else:
            o += chr(c)
    return "(" + o + ")"


CP = {"WinAnsiEncoding": "cp1252", "MacRomanEncoding": "mac_roman"}


def anchos(cods):
    """/FirstChar/LastChar/Widths de {codigo: letra}."""
    a, z = min(cods), max(cods)
    w = datos()[1]
    return f"/FirstChar {a}/LastChar {z}/Widths[{' '.join(n(w[cods[c]]) if c in cods else '0' for c in range(a, z + 1))}]"


def dif(cods):
    o, ant = "", None
    for c in sorted(cods):
        o += ("" if ant == c - 1 else f" {c}") + "/" + datos()[2][cods[c]]
        ant = c
    return f"/Differences[{o}]"


def fuente_simple(d, clase=None):
    """(referencia, codifica(texto) -> bytes, etiqueta)"""
    r = d.r
    clase = clase or r.choice(["t1", "tt", "cff"])
    forma = r.choice(["dif", "base", "propia"])
    cods = {i: c for i, c in enumerate(LETRAS, 40)}
    r.shuffle(ls := list(cods.values()))
    cods = dict(zip(cods, ls))
    if clase == "tt":
        forma = r.choice(["win", "mac", "simb30", "simb10", "dif", "difpost", "sincod", "f0"])
        enc, ban = "", 32
        if forma in ("win", "mac"):
            e = {"win": "WinAnsiEncoding", "mac": "MacRomanEncoding"}[forma]
            cods = {}
            for c in LETRAS:
                try:
                    if c != "\u20ac" or e[0] == "W":          # en la de Mac, ese codigo es currency
                        cods[c.encode(CP[e])[0]] = c
                except UnicodeEncodeError:
                    pass
            enc = f"/Encoding/{e}"
            t = truetype(r.choice([((3, 1, None),), ((1, 0, "mac"),), ((1, 0, "mac"), (3, 1, None))]), r.random() < 0.5)
        elif forma in ("simb30", "f0"):
            cods = {ord(c): c for c in LETRAS if ord(c) < 256}
            ban = 4
            t = truetype(((3, 0, 0xF000 if forma == "f0" else 0),), r.random() < 0.5)
        elif forma in ("simb10", "sincod"):
            cods = {c.encode("mac_roman")[0]: c for c in LETRAS}
            ban = 4
            t = truetype(((1, 0, "mac"),), r.random() < 0.5)
            if forma == "sincod":
                cods = {k: v for k, v in cods.items() if k < 127}
        else:
            base = r.choice(["", "/BaseEncoding/WinAnsiEncoding"])
            enc = f"/Encoding<<{base}{dif(cods)}>>"
            t = truetype(((3, 1, None),) if forma == "dif" else ((1, 0, "mac"),), True)
        fd = descriptor(d, ban, "FontFile2", t, f"/Length1 {len(t)}")
        sub, et = "TrueType", f"tt-{forma}"
    else:
        prop = forma == "propia"
        if forma == "dif":
            enc = f"/Encoding<<{r.choice(['', '/BaseEncoding/WinAnsiEncoding', '/Type/Encoding'])}{dif(cods)}>>"
        elif forma == "base":
            e = r.choice(list(CP))
            enc, cods = f"/Encoding/{e}", {}
            for c in LETRAS:
                try:
                    if c != "\u20ac" or e[0] == "W":          # en la de Mac, ese codigo es currency
                        cods[c.encode(CP[e])[0]] = c
                except UnicodeEncodeError:
                    pass
        else:
            enc, cods = "", dict(enumerate(LETRAS, 33))
            if r.random() < 0.3:
                enc = "/Encoding<</Differences[33/B 200/A]>>"
                cods.update({33: "B", 200: "A"})
        if clase == "t1":
            v = r.choice([{}, {"hexa": True}, {"pfb": True}])
            t, l1, l2, l3 = tipo1(prop, **v)
            fd = descriptor(d, 4 if prop else 32, "FontFile", t, f"/Length1 {l1}/Length2 {l2}/Length3 {l3}")
            et = f"t1-{forma}-{''.join(v)}"
        else:
            fd = descriptor(d, 4 if prop else 32, "FontFile3", cff(propia=prop), "/Subtype/Type1C")
            et = f"cff-{forma}"
        sub = "Type1"
    ref = d.obj(f"<</Type/Font/Subtype/{sub}/BaseFont/ABCDEF+NotoPrueba{enc}{anchos(cods)}/FontDescriptor {fd}>>")
    inv = {}
    for c, l in cods.items():
        inv.setdefault(l, c)
    return ref, lambda s: bytes(inv[c] for c in s if c in inv), et


def fuente_cid(d, vertical=False):
    r = d.r
    orden, w, nom = datos()
    gid = {c: orden.index(g) for c, g in nom.items()}
    clase = r.choice(["tt", "tt-mapa", "cff", "cff-vuelta", "cff-simple", "otf"])
    N = len(orden)
    cid = dict(gid)
    mas = ""
    if clase.startswith("tt"):
        t = truetype(((3, 1, None),))
        fd = descriptor(d, 4, "FontFile2", t, f"/Length1 {len(t)}")
        if clase == "tt-mapa":
            cid = {c: 3 + 2 * i for i, c in enumerate(gid)}
            m = bytearray(2 * (max(cid.values()) + 1))
            for c, k in cid.items():
                m[2 * k:2 * k + 2] = struct.pack(">H", gid[c])
            mas = f"/CIDToGIDMap {d.flujo('', bytes(m))}"
        elif r.random() < 0.7:
            mas = "/CIDToGIDMap/Identity"
        sub = "CIDFontType2"
    else:
        sub = "CIDFontType0"
        if clase == "cff-vuelta":
            cid = {c: N - g for c, g in gid.items()}
        fd = descriptor(d, 4, "FontFile3", cff({"cff": "igual", "cff-vuelta": "vuelta"}.get(clase, False)), "/Subtype/CIDFontType0C")
    f = r.choice(["lista", "tramo", "mezcla"])
    W = ""
    for i, (c, k) in enumerate(sorted(cid.items(), key=lambda x: x[1])):
        W += f"{k}[{n(w[c])}]" if f == "lista" or (f == "mezcla" and i % 2) else f" {k} {k} {n(w[c])} "
    if vertical:
        mas += r.choice(["", "/DW2[800 -900]", f"/W2[{min(cid.values())} {max(cid.values())} -700 300 700]"])
    cods = {c: struct.pack(">H", k) for c, k in cid.items()}
    enc = "/Identity-V" if vertical else "/Identity-H"
    et = clase
    if r.random() < 0.5:
        # CMap incrustado: los codigos de un octeto y los de dos, mezclados
        et += "-cmap"
        cods, uno, dos = {}, [], []
        for i, (c, k) in enumerate(cid.items()):
            if i % 2 or c == " ":
                cods[c] = bytes([32 if c == " " else 33 + i])
                uno.append((cods[c], k))
            else:
                cods[c] = bytes([0x81 + i // 40, 0x40 + i % 40])
                dos.append((cods[c], k))
        cm = ("/CIDInit /ProcSet findresource begin\n12 dict begin\nbegincmap\n/CIDSystemInfo 3 dict dup begin /Registry (Adobe) def "
              f"/Ordering (Prueba) def /Supplement 0 def end def\n/CMapName /Prueba def\n/CMapType 1 def\n/WMode {int(vertical)} def\n"
              "2 begincodespacerange\n<00> <80>\n<8140> <9FFC>\nendcodespacerange\n")
        for j in range(0, len(uno), 100):
            cm += f"{len(uno[j:j + 100])} begincidchar\n" + "".join(f"<{a.hex()}> {k}\n" for a, k in uno[j:j + 100]) + "endcidchar\n"
        cm += f"{len(dos)} begincidrange\n" + "".join(f"<{a.hex()}> <{a.hex()}> {k}\n" for a, k in dos) + "endcidrange\n"
        cm += "endcmap\nCMapName currentdict /CMap defineresource pop\nend\nend\n"
        enc = " " + d.flujo(f"/Type/CMap/CMapName/Prueba/CIDSystemInfo<</Registry(Adobe)/Ordering(Prueba)/Supplement 0>>/WMode {int(vertical)}", cm)
    if clase == "otf":                       # la fuente entera, con su envoltorio OpenType
        t = opentype()
        fd = descriptor(d, 4, "FontFile3", t, "/Subtype/OpenType")
    if clase == "cff-simple" or clase == "otf":
        et = "cff-sin-ros" + et[len(clase):]
    h = d.obj(f"<</Type/Font/Subtype/{sub}/BaseFont/ABCDEF+NotoPrueba/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>"
              f"/FontDescriptor {fd}/DW {r.choice([500, 1000])}/W[{W}]{mas}>>")
    ref = d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/ABCDEF+NotoPrueba/Encoding{enc}/DescendantFonts[{h}]>>")
    return ref, lambda s: b"".join(cods[c] for c in s), et


# ------------------------------------------------------------------ ayudas de dibujo
def color(r, claro=False):
    while True:
        c = [r.choice([0, .2, .4, .6, .8, 1]) for _ in range(3)]
        l = .3 * c[0] + .59 * c[1] + .11 * c[2]
        if (l > .6) == claro and max(c) < 1.1 and not (l > .85):
            return c


def rg(r, claro=False, op="rg"):
    return ns(*color(r, claro)) + f" {op} "


def franjas(r):
    """Un fondo que tapa la celda, de colores."""
    k = r.randint(4, 7)
    return "".join(f"{rg(r, i % 2)}0 {n(90 * i / k)} 90 {n(90 / k)} re f\n" for i in range(k))


def matriz(r, giro=True):
    """Una matriz que deja el cuadrado unidad dentro de la celda y grande."""
    a = r.choice([0, 0, 0, 90, 180, 270, 20, -15]) if giro else 0
    w, h = r.uniform(50, 60), r.uniform(50, 60)
    ca, sa = np.cos(np.radians(a)), np.sin(np.radians(a))
    if r.random() < 0.15:
        h = -h
    m = (w * ca, w * sa, -h * sa, h * ca)
    x, y = 45 - (m[0] + m[2]) / 2, 45 - (m[1] + m[3]) / 2
    return ns(*m, x, y)


def palabra(r, k=4):
    s = r.choice(PALABRAS)[:k]
    return s


# ------------------------------------------------------------------ temas: texto
def t_fuente_t1(d, clase="t1"):
    for _ in range(4):
        ref, co, et = fuente_simple(d, clase)
        f = d.res("Font", ref)
        a, c = palabra(d.r), palabra(d.r)
        d.pon(f"BT /{f} {d.r.randint(34, 40)} Tf {rg(d.r)}2 50 Td {lit(co(a), d.r)} Tj 0 -42 Td {lit(co(c), d.r)} Tj ET", et)


def t_fuente_tt(d):
    t_fuente_t1(d, "tt")


def t_fuente_cff(d):
    t_fuente_t1(d, "cff")


def t_fuente_cid(d):
    for _ in range(4):
        v = d.r.random() < 0.3
        ref, co, et = fuente_cid(d, v)
        f = d.res("Font", ref)
        a, c = palabra(d.r), palabra(d.r, 2) + " " + palabra(d.r, 2)
        tw = d.r.choice([0, 0, 15, -6])
        if v:
            d.pon(f"BT /{f} 28 Tf {rg(d.r)}25 86 Td {lit(co(a[:3]), d.r)} Tj 40 0 Td {lit(co(c[:3]), d.r)} Tj ET", et + "-V")
        else:
            d.pon(f"BT /{f} 30 Tf {tw} Tw {rg(d.r)}2 50 Td {lit(co(a), d.r)} Tj 0 -42 Td {lit(co(c), d.r)} Tj ET", et)


def t_espaciado(d):
    r = d.r
    for i in range(4):
        ref, co, et = fuente_cid(d) if r.random() < 0.4 else fuente_simple(d)
        f = d.res("Font", ref)
        t = f"/{f} {r.randint(20, 28)} Tf "
        e = []
        for que, ops in (("Tc", [-2, 3, 6]), ("Tw", [-4, 8, 12]), ("Tz", [60, 130, 80]), ("Ts", [-6, 8]), ("TL", [30, 24])):
            if r.random() < 0.5 or que == "TL":
                t += f"{r.choice(ops)} {que} "
                e.append(que)
        l = [co(palabra(r, 3)) for _ in range(4)] + [co(palabra(r, 2) + " " + palabra(r, 1))]
        forma = r.choice(["TJ", "'", '"', "T*", "TD", "Tm"])
        ini = f"BT {t}{rg(r)}3 62 Td "
        if forma == "TJ":
            c = f"[{lit(l[0], r)} {r.randint(-400, 300)} {lit(l[1][:2], r)}] TJ T* [{r.randint(-900, -100)} {lit(l[4], r)}] TJ"
        elif forma == "'":
            c = f"{lit(l[0], r)} Tj {lit(l[1], r)} ' {lit(l[4], r)} '"
        elif forma == '"':
            c = f"{lit(l[0], r)} Tj 5 2 {lit(l[4], r)} \" {lit(l[4], r)} '"
        elif forma == "T*":
            c = f"{lit(l[4], r)} Tj T* {lit(l[1], r)} Tj T* {lit(l[2], r)} Tj"
        elif forma == "TD":
            c = f"{lit(l[4], r)} Tj 4 -28 TD {lit(l[1], r)} Tj T* {lit(l[2], r)} Tj"
        else:
            c = f"{lit(l[0], r)} Tj .9 .3 -.3 .9 12 5 Tm {lit(l[4], r)} Tj 1 0 .4 1 10 34 Tm {lit(l[2], r)} Tj"
        if r.random() < 0.3:          # el estado de texto sale de BT y se guarda con q
            c += f" ET q 200 Tz 9 Ts Q BT 40 4 Td {lit(l[3], r)} Tj"
            forma += "-q"
        d.pon(ini + c + " ET", f"{et} {forma} {'+'.join(e)}")


def t_modos(d):
    """Tr 0 a 7; los que recortan, con franjas encima."""
    r = d.r
    for i in range(4):
        ref, co, et = fuente_cid(d) if r.random() < 0.3 else fuente_simple(d)
        f = d.res("Font", ref)
        m = r.randrange(8)
        s = f"q {rg(r)}{rg(r, op='RG')}{r.choice([1, 2, 3])} w BT /{f} 40 Tf {m} Tr 4 50 Td {lit(co(palabra(r, 3)))} Tj "
        if r.random() < 0.5:
            s += f"0 -42 Td {lit(co(palabra(r, 3)))} Tj ET "
        else:
            m2 = r.randrange(8)
            s += f"{m2} Tr 0 -42 Td {lit(co(palabra(r, 3)))} Tj ET "
            m = f"{m}+{m2}"
        d.pon(s + franjas(r) + "Q" if "4" <= str(m)[-1] <= "7" or "4" <= str(m)[0] <= "7" else s + "Q", f"Tr {m} {et}")


def t_type3(d):
    r = d.r
    for i in range(4):
        q = r.choice([1, 10, 1000])
        k = 1000 / q
        pro = {}
        dentro = {}
        forma = r.choice(["d1", "d0", "imagen", "form", "tr", "matriz"])
        u = lambda *v: ns(*(x * k / 1000 for x in v))
        tri = f"{u(50, 0)} m {u(850, 0)} l {u(450, 800)} l h f "
        cua = f"{u(50, 0, 750, 700)} re {u(250, 200, 300, 300)} re f* "
        cab = f"{u(900)} 0 {u(0, 0, 900, 900)} d1 " if forma != "d0" else f"{u(900)} 0 d0 "
        col = f"{rg(r)}" if forma == "d0" else ""
        a, z = cab + col + tri, cab + (rg(r) if forma == "d0" else "") + cua
        if forma == "imagen":
            z = cab + f"q {u(800)} 0 0 {u(800)} 0 0 cm BI /W 8 /H 8 /IM true /BPC 1 {r.choice(['', '/D[1 0]'])} ID \xf0\xf0\xf0\xf0\x0f\x0f\x0f\x0f\nEI Q"
        if forma == "form":
            x = d.flujo(f"/Type/XObject/Subtype/Form/BBox[{u(0, 0, 900, 900)}]", cua)
            dentro = {"XObject": {"X": x}}
            z = cab + "/X Do"
        if forma == "tr":
            z = cab + f"q {u(100)} w {u(100, 100)} m {u(800, 700)} l S Q {u(100, 500, 200, 200)} re f"
        fm = f"{n(1 / k) if k != 1000 else '.001'}"
        mt = f"[{fm} 0 0 {fm} 0 0]"
        if forma == "matriz":
            mt = f"[{fm} 0 {'.0003' if k == 1000 else n(.3 / k)} -{fm} 0 0]"
        rec = "" if forma not in ("form",) else f"/Resources{d.recursos(dentro)}"
        f = d.obj(f"<</Type/Font/Subtype/Type3/FontBBox[{r.choice(['0 0 0 0', u(0, 0, 900, 900)])}]/FontMatrix{mt}/CharProcs<</a {d.flujo('', a)}/b {d.flujo('', z)}>>"
                  f"/Encoding<</Type/Encoding/Differences[97/a/b]>>/FirstChar 97/LastChar 98/Widths[{u(900, 900)}]{rec}>>")
        f = d.res("Font", f)
        y0 = 45 if forma != "matriz" else 80
        ex = r.choice(["", "4 Tc ", "70 Tz ", "3 Tr ", "1 Tr "])
        d.pon(f"BT /{f} 38 Tf {ex}{rg(r)}4 {y0} Td (ab) Tj 0 -40 Td [(b) 100 (a)] TJ ET", f"{forma} {k:g} {ex}")


ESTANDAR = ["Helvetica", "Helvetica-Bold", "Helvetica-Oblique", "Times-Roman", "Times-Bold", "Times-Italic", "Courier", "Courier-Bold",
            "ArialMT", "Arial,Bold", "TimesNewRomanPSMT", "CourierNew"]


def t_sin_incrustar(d):
    r = d.r
    for i in range(4):
        b_ = r.choice(ESTANDAR)
        e = r.choice(["", "/Encoding/WinAnsiEncoding", "/Encoding/MacRomanEncoding", "/Encoding<</Differences[65/eacute/ntilde/Euro 97/A/B/C]>>"])
        st = "TrueType" if b_[0:3] in ("Ari", "Tim", "Cou") and "-" not in b_ and r.random() < .6 else "Type1"
        ex = ""
        if r.random() < .4 and b_[:4] == "Cour":
            ex = f"/FirstChar 32/LastChar 126/Widths[{' '.join(['600'] * 95)}]"
        f = d.res("Font", d.obj(f"<</Type/Font/Subtype/{st}/BaseFont/{b_}{e}{ex}>>"))
        d.pon(f"BT /{f} 30 Tf {rg(r)}2 55 Td {lit(r.choice(['ABab', 'Hola', 'Cbz', 'MiWa']))} Tj 0 -40 Td (aB.1) Tj ET", f"{b_} {st} {e[:22]} {'W' if ex else ''}")


# ------------------------------------------------------------------ temas: imagenes
def dibujo(w, h, nc, r):
    """Muestras de 0 a 1 (h, w, nc): cuadros gordos y una rampa."""
    y, x = np.mgrid[0:h, 0:w]
    q = 4
    t = np.array([[[r.choice([0, .25, .5, .75, 1]) for _ in range(nc)] for _ in range(q)] for _ in range(q)])
    a = t[y * q // h, x * q // w]
    a[:, :, 0] = np.where(y * q // h == 1, x / max(1, w - 1), a[:, :, 0])
    return a


def empaca(a, bpc):
    """(h, w, nc) de enteros a filas de bits."""
    h, w, nc = a.shape
    if bpc == 8:
        return a.astype(np.uint8).tobytes()
    if bpc == 16:
        return a.astype(">u2").tobytes()
    bits = ((a.reshape(h, w * nc, 1).astype(int) >> np.arange(bpc - 1, -1, -1)) & 1).reshape(h, -1)
    return np.packbits(bits.astype(np.uint8), axis=1).tobytes()


def lzw(d, pronto=1):
    s, acc, nb = bytearray(), 0, 0
    dic, lar = {bytes([i]): i for i in range(256)}, 9

    def pon(c):
        nonlocal acc, nb
        acc = acc << lar | c
        nb += lar
        while nb >= 8:
            s.append(acc >> (nb - 8) & 255)
            nb -= 8
            acc &= (1 << nb) - 1
    pon(256)
    w, sig = b"", 258
    for x in d:
        c = w + bytes([x])
        if c in dic:
            w = c
            continue
        pon(dic[w])
        dic[c] = sig
        sig += 1
        if sig + pronto > (1 << lar) and lar < 12:
            lar += 1
        if sig >= 4095:
            pon(256)
            dic, lar, sig = {bytes([i]): i for i in range(256)}, 9, 258
        w = bytes([x])
    if w:
        pon(dic[w])
        sig += 1
        if sig + pronto > (1 << lar) and lar < 12:
            lar += 1
    pon(257)
    if nb:
        s.append(acc << (8 - nb) & 255)
    return bytes(s)


def rle(d):
    s, i = bytearray(), 0
    while i < len(d):
        j = i
        while j < len(d) and j - i < 128 and d[j] == d[i]:
            j += 1
        if j - i > 1:
            s += bytes([257 - (j - i), d[i]])
            i = j
        else:
            j = i + 1
            while j < len(d) and j - i < 128 and (j + 1 >= len(d) or d[j] != d[j + 1]):
                j += 1
            s += bytes([j - i - 1]) + d[i:j]
            i = j
    return bytes(s) + b"\x80"


def predice(d, w, nc, bpc, cual, r):
    fila, pix = (w * nc * bpc + 7) // 8, (nc * bpc + 7) // 8
    s, ant = b"", bytes(fila)
    for i in range(0, len(d), fila):
        f = d[i:i + fila]
        if cual == 2:
            if bpc == 8:
                s += bytes((f[k] - (f[k - nc] if k >= nc else 0)) & 255 for k in range(fila))
            elif bpc == 16:
                v = np.frombuffer(f, ">u2").astype(int)
                z = v - np.concatenate([np.zeros(nc, int), v[:-nc]])
                s += (z & 65535).astype(">u2").tobytes()
            else:
                v = np.unpackbits(np.frombuffer(f, np.uint8))[:w * nc * bpc].reshape(-1, bpc) @ (1 << np.arange(bpc - 1, -1, -1))
                z = (v - np.concatenate([np.zeros(nc, int), v[:-nc]])) & ((1 << bpc) - 1)
                s += empaca(z.reshape(1, w, nc), bpc)
            continue
        t = cual - 10 if cual < 15 else r.randrange(5)
        z = bytearray()
        for k in range(fila):
            a, u, c = f[k - pix] if k >= pix else 0, ant[k], ant[k - pix] if k >= pix else 0
            q = a + u - c
            pa = min((abs(q - a), 0, a), (abs(q - u), 1, u), (abs(q - c), 2, c))[2]
            z.append((f[k] - (0, a, u, (a + u) // 2, pa)[t]) & 255)
        s += bytes([t]) + bytes(z)
        ant = f
    return s


def filtra(d, w, nc, bpc, r, corto=False):
    """(claves, datos): un filtro al azar o varios encadenados."""
    dp = ""
    base = r.choice(["FlateDecode", "LZWDecode", "RunLengthDecode", "", "FlateDecode"])
    if base in ("FlateDecode", "LZWDecode") and r.random() < .6:
        cual = r.choice([2, 10, 11, 12, 13, 14, 15])
        d = predice(d, w, nc, bpc, cual, r)
        dp = f"/Predictor {cual}/Columns {w}" + (f"/Colors {nc}" if nc != 1 or r.random() < .5 else "") + (f"/BitsPerComponent {bpc}" if bpc != 8 or r.random() < .5 else "")
    if base == "LZWDecode":
        pr = r.choice([0, 1, 1])
        d = lzw(d, pr)
        dp += "" if pr else "/EarlyChange 0"
    elif base == "FlateDecode":
        d = zlib.compress(d, r.choice([0, 1, 9]))
    elif base:
        d = rle(d)
    fs, ps = [base] if base else [], [f"<<{dp}>>" if dp else "null"] if base else []
    if r.random() < .4 or corto and not base:
        if r.random() < .5:
            import base64
            d = base64.a85encode(d, wrapcol=60) + b"~>"
            fs.insert(0, "ASCII85Decode")
        else:
            d = binascii.hexlify(d) + b">"
            fs.insert(0, "ASCIIHexDecode")
        ps.insert(0, "null")
    k = ""
    if len(fs) == 1 and r.random() < .5:
        k = f"/Filter/{fs[0]}" + (f"/DecodeParms{ps[0]}" if ps[0] != "null" else "")
    elif fs:
        k = "/Filter[" + "".join("/" + f for f in fs) + "]" + (f"/DecodeParms[{' '.join(ps)}]" if dp else "")
    return k, d, "+".join(x[:3] + x[5:6] for x in fs) + (dp and "p" + dp.split("/")[1][10:] + ("*" if "Predictor 2" in dp and bpc < 8 else ""))


def decode(nc, r, bpc=8, tope=None, lab=False):
    if r.random() < .6:
        return "", ""
    v = []
    for _ in range(nc):
        v += r.choice([[1, 0], [0, 1], [.2, .8], [0, .5]])
    return f"/Decode[{ns(*v)}]", "D"


def imagen(d, w, h, bpc, cs, cruda, mas="", nc=1):
    k, z, et = filtra(cruda, w, nc, bpc, d.r)
    for c in ("SMask", "Mask", "Decode", "Matte", "OC", "Intent"):       # null, o un objeto que no esta: como si no se pusiera
        if d.r.random() < .05 and f"/{c}" not in mas + k:
            k += f"/{c} {d.r.choice(['null', '9999 0 R'])}"
            et += f" {c}-nulo"
    return d.flujo(f"/Type/XObject/Subtype/Image/Width {w}/Height {h}/BitsPerComponent {bpc}/ColorSpace {cs}{mas}{k}", z, False), et


def tam(r):
    return r.choice([8, 13, 16, 33, 64, 100]), r.choice([8, 9, 16, 31, 64, 90])


def cuantiza(a, bpc):
    return np.round(a * ((1 << bpc) - 1)).astype(int)


def t_imagen(d):
    r = d.r
    for i in range(4):
        w, h = tam(r)
        cs, nc = r.choice([("/DeviceGray", 1), ("/DeviceRGB", 3), ("/DeviceCMYK", 4)])
        bpc = r.choice([1, 2, 4, 8, 16])
        dc, e = decode(nc, r)
        x, et = imagen(d, w, h, bpc, cs, empaca(cuantiza(dibujo(w, h, nc, r), bpc), bpc), dc + r.choice(["", "", "/Interpolate true"]), nc)
        d.pon(f"q {matriz(r)} cm {d.do(x)}Q", f"{cs[7:]} {bpc} {w}x{h} {et} {e}")


def funcion(d, k, m):
    """Funcion de k entradas a m salidas: tipo 2 (k = 1), 0 o 4. La rampa va de blanco a los colores."""
    r = d.r
    c1 = [[r.choice([0, .3, .7, 1]) for _ in range(m)] for _ in range(k)]
    t = r.choice([2, 0, 4]) if k == 1 else r.choice([0, 4])
    rng = " ".join(["0 1"] * m)
    if t == 2:
        return d.obj(f"<</FunctionType 2/Domain[0 1]/C0[{ns(*[0] * m)}]/C1[{ns(*c1[0])}]/N 1>>"), "f2"
    if t == 0:
        s = b""
        for i in range(1 << k):
            s += bytes(min(255, round(255 * sum(c1[j][q] for j in range(k) if i >> j & 1))) for q in range(m))
        return d.flujo(f"/FunctionType 0/Domain[{' '.join(['0 1'] * k)}]/Range[{rng}]/Size[{' '.join(['2'] * k)}]/BitsPerSample 8", s), "f0"
    # tipo 4: cada salida, suma de entradas por su peso
    o = ""
    for q in range(m):
        o += "0 " + "".join(f"{q + k - j} index {n(c1[j][q])} mul add " for j in range(k))
    o += f"{m + k} {m} roll " + "pop " * k
    return d.flujo(f"/FunctionType 4/Domain[{' '.join(['0 1'] * k)}]/Range[{rng}]", "{" + o + "}"), "f4"


@functools.lru_cache(None)
def perfiles():
    from PIL import ImageCms
    return ImageCms.ImageCmsProfile(ImageCms.createProfile("sRGB")).tobytes()


def icc(clase, cs, tags, pcs=None):
    """Un perfil ICC v2 (v4 si lleva mAB) con esas etiquetas."""
    def s15(*v):
        return b"".join(struct.pack(">i", round(x * 65536)) for x in v)
    cue, tab = b"", b""
    o = 128 + 4 + 12 * len(tags)
    for k, t in tags:
        t += bytes(-len(t) % 4)
        tab += k.encode() + struct.pack(">II", o + len(cue), len(t))
        cue += t
    pcs = pcs or (b"Lab " if any(k == "A2B0" for k, _ in tags) else b"XYZ ")
    v4 = any(t[:4] == b"mAB " for _, t in tags)
    cab = struct.pack(">I", o + len(cue)) + b"none" + (b"\4\x20\0\0" if v4 else b"\2\x40\0\0") + clase + cs + pcs
    cab += struct.pack(">6H", 2026, 1, 1, 0, 0, 0) + b"acsp" + bytes(28) + s15(.9642, 1, .8249)
    return cab + bytes(128 - len(cab)) + struct.pack(">I", len(tags)) + tab + cue


def xyz(*v):
    return b"XYZ \0\0\0\0" + b"".join(struct.pack(">i", round(x * 65536)) for x in v)


def curva(g):
    if isinstance(g, (list, tuple)):
        return b"curv\0\0\0\0" + struct.pack(">I", len(g)) + b"".join(struct.pack(">H", round(x * 65535)) for x in g)
    return b"curv\0\0\0\0" + struct.pack(">IH", 1, round(g * 256))


def lab(rgb):
    """sRGB lineal (n, 3) a Lab con blanco D50."""
    m = np.array([[.4361, .3851, .1431], [.2225, .7169, .0606], [.0139, .0971, .7141]])
    x = rgb @ m.T / np.array([.9642, 1, .8249])
    f = np.where(x > .008856, np.cbrt(x), 7.787 * x + 16 / 116)
    return np.stack([116 * f[:, 1] - 16, 500 * (f[:, 0] - f[:, 1]), 200 * (f[:, 1] - f[:, 2])], 1)


@functools.lru_cache(None)
def perfil(cual):
    """Perfiles inventados: de matriz con otros primarios, de grises, y de tabla (CMYK con mft2 y mft1, RGB con mAB)."""
    pri = {"adobe": ([.6097, .3111, .0195], [.2053, .6257, .0609], [.1492, .0632, .7446]),
           "vuelta": ([.1431, .0606, .7141], [.4361, .2225, .0139], [.3851, .7169, .0971])}
    w = ("wtpt", xyz(.9642, 1, .8249))
    if cual in ("adobe", "vuelta"):
        g = curva(2.2) if cual == "adobe" else curva([(i / 20) ** 1.8 for i in range(21)])
        return icc(b"mntr", b"RGB ", [w] + [(k + "XYZ", xyz(*v)) for k, v in zip("rgb", pri[cual])] + [(k + "TRC", g) for k in "rgb"])
    if cual == "tabla1":              # del negro al azul de sRGB, a XYZ
        v = b"".join(struct.pack(">H", round(x * 32768)) for x in (0, 0, 0, .1431, .0606, .7141))
        t = b"mft2" + bytes(4) + bytes([1, 3, 2, 0]) + b"".join(struct.pack(">i", x << 16) for x in (1, 0, 0, 0, 1, 0, 0, 0, 1)) + struct.pack(">HH", 2, 2)
        return icc(b"scnr", b"GRAY", [w, ("A2B0", t + struct.pack(">HH", 0, 65535) + v + struct.pack(">HH", 0, 65535) * 3)], b"XYZ ")
    if cual[:5] == "mala ":
        s16 = lambda *v: struct.pack(f">{len(v)}H", *v)
        t = lambda g, *n: b"mft2" + bytes(4) + bytes([1, 3, g, 0]) + b"".join(struct.pack(">i", x << 16) for x in (1, 0, 0, 0, 1, 0, 0, 0, 1)) + s16(*n)
        rampa = s16(0, 65535)
        if cual == "mala con la curva cortada":
            return icc(b"mntr", b"GRAY", [w, ("kTRC", curva([(i / 20) ** 3 for i in range(21)])[:-20])])
        if cual == "mala mAB cortada":
            b3, a1 = curva([0, 1]) * 3, curva([0, 1])
            m = b"mAB " + bytes(4) + b"\1\3\0\0" + struct.pack(">5I", 32, 0, 0, 32 + len(b3), 32 + len(b3) + 56)
            return icc(b"scnr", b"GRAY", [w, ("A2B0", m + b3 + bytes([9]) + bytes(15) + b"\2\0\0\0" + s16(*range(0, 54000, 3000)))])
        if cual == "mala de un punto":
            return icc(b"scnr", b"GRAY", [w, ("A2B0", t(1, 2, 2) + rampa + s16(9000, 2000, 30000) + rampa * 3)], b"XYZ ")
        return icc(b"scnr", b"GRAY", [w, ("A2B0", t(33, 2, 2) + rampa + s16(*range(0, 60000, 1000)))], b"XYZ ")
    if cual[:4] == "gris":
        return icc(b"mntr", b"GRAY", [w, ("kTRC", curva(float(cual[4:])))])
    if cual[:4] == "cmyk":
        g = 5
        q = np.stack(np.meshgrid(*[np.arange(g) / (g - 1)] * 4, indexing="ij"), -1).reshape(-1, 4)
        rgb = np.stack([(1 - .9 * q[:, 0]), (1 - .8 * q[:, 1]), (1 - .95 * q[:, 2])], 1) * (1 - .97 * q[:, 3:])
        l = lab(rgb ** 1.7)
        if cual == "cmyk2":
            v = np.round(np.stack([l[:, 0] * 652.8, (l[:, 1] + 128) * 256, (l[:, 2] + 128) * 256], 1)).astype(">u2").tobytes()
            rec = np.array([0, 65535] * 4, ">u2").tobytes(), np.array([0, 65535] * 3, ">u2").tobytes()
            t = b"mft2" + bytes(4) + bytes([4, 3, g, 0]) + b"".join(struct.pack(">i", x << 16) for x in (1, 0, 0, 0, 1, 0, 0, 0, 1)) + struct.pack(">HH", 2, 2)
        else:
            v = np.round(np.stack([l[:, 0] * 2.55, l[:, 1] + 128, l[:, 2] + 128], 1)).clip(0, 255).astype(np.uint8).tobytes()
            rec = bytes(range(256)) * 4, bytes(range(256)) * 3
            t = b"mft1" + bytes(4) + bytes([4, 3, g, 0]) + b"".join(struct.pack(">i", x << 16) for x in (1, 0, 0, 0, 1, 0, 0, 0, 1))
        return icc(b"prtr", b"CMYK", [w, ("A2B0", t + rec[0] + v + rec[1])])
    # mAB: curvas A, tabla de 9 x 9 x 9 y curvas B
    g = 9
    q = np.stack(np.meshgrid(*[np.arange(g) / (g - 1)] * 3, indexing="ij"), -1).reshape(-1, 3)
    l = lab(q[:, [1, 2, 0]] ** 2.2)
    v = np.round(np.stack([l[:, 0] / 100, (l[:, 1] + 128) / 255, (l[:, 2] + 128) / 255], 1).clip(0, 1) * 65535).astype(">u2").tobytes()
    b3 = (curva([0, 1]) + bytes(0)) * 3
    ta = bytes([g] * 3 + [0] * 13) + b"\2\0\0\0" + v
    ta += bytes(-len(ta) % 4)
    t = b"mAB " + bytes(4) + b"\3\3\0\0" + struct.pack(">5I", 32, 0, 0, 32 + len(b3), 32 + len(b3) + len(ta)) + b3 + ta + b3
    return icc(b"scnr", b"RGB ", [w, ("A2B0", t)])


def declara(p, et, tam):
    """El mismo perfil, con otro tamano declarado en esa etiqueta; los datos, los mismos."""
    j = next(j for j in range(132, 132 + 12 * struct.unpack(">I", p[128:132])[0], 12) if p[j:j + 4] == et.encode())
    return p[:j + 8] + struct.pack(">I", tam) + p[j + 12:]


def declarados():
    """Perfiles ICC con el tamano de una etiqueta mal declarado, junto a lo que tienen que pintar."""
    casos = []

    def conperfil(d, nc, p):
        return f"/{d.res('ColorSpace', f'[/ICCBased {d.flujo(chr(47) + f'N {nc}', p)}]' if p else {1: '/DeviceGray', 3: '/DeviceRGB', 4: '/DeviceCMYK'}[nc])} cs {ns(*[.3, .7, .2, .1][:nc])} scn 0 0 90 90 re f"
    w = ("wtpt", xyz(.9642, 1, .8249))
    gris = icc(b"mntr", b"GRAY", [w, ("kTRC", curva([(i / 20) ** 3 for i in range(21)]))])
    dos = icc(b"mntr", b"GRAY", [w, ("kTRC", curva(3.)), ("A2B0", perfil("tabla1")[-80:])], b"XYZ ")
    assert dos[-80:-76] == b"mft2"
    for q, nc, p, et, tam, igual in (                 # con los datos enteros, un tamano de menos no estorba; el que se sale del perfil quita la etiqueta
            ("kTRC de 8", 1, gris, "kTRC", 8, gris), ("bTRC de 28", 3, perfil("vuelta"), "bTRC", 28, perfil("vuelta")),
            ("A2B0 de grises por la mitad", 1, perfil("tabla1"), "A2B0", 40, perfil("tabla1")),
            ("A2B0 de RGB por la mitad", 3, perfil("mab"), "A2B0", 2000, perfil("mab")),
            ("A2B0 de CMYK por la mitad", 4, perfil("cmyk2"), "A2B0", 1916, perfil("cmyk2")),
            ("kTRC fuera del perfil", 1, gris, "kTRC", 5000, None), ("bTRC fuera del perfil", 3, perfil("vuelta"), "bTRC", 5000, None),
            ("A2B0 de grises fuera del perfil", 1, perfil("tabla1"), "A2B0", 5000, None),
            ("A2B0 de RGB fuera del perfil", 3, perfil("mab"), "A2B0", 1 << 20, None),
            ("A2B0 de CMYK fuera del perfil", 4, perfil("cmyk2"), "A2B0", 0xffffffff, None),
            ("A2B0 fuera del perfil, con kTRC", 1, dos, "A2B0", 5000, icc(b"mntr", b"GRAY", [w, ("kTRC", curva(3.))]))):
        casos.append((f"ICC, tamano declarado: {q}", lambda d, nc=nc, p=p, et=et, tam=tam: conperfil(d, nc, declara(p, et, tam)), lambda d, nc=nc, igual=igual: conperfil(d, nc, igual)))
    return casos


def espacio(d, cual=None):
    """(escrito, componentes, etiqueta, /Decode de fabrica)"""
    r = d.r
    cual = cual or r.choice(["icc3", "icc1", "icc4", "perfil", "perfil", "calrgb", "calgray", "lab", "sep", "devn1", "devn2", "devn3", "gray", "rgb", "cmyk"])
    if cual == "perfil":
        k = r.choice(["adobe", "vuelta", "gris1.0", "gris2.2", "gris3.0", "cmyk1", "cmyk2", "mab"])
        nc = {"g": 1, "c": 4}.get(k[0], 3)
        return f"[/ICCBased {d.flujo(f'/N {nc}', perfil(k))}]", nc, k, None
    if cual == "icc3":
        alt = r.choice(["", "/Alternate/DeviceRGB"])
        return f"[/ICCBased {d.flujo('/N 3' + alt, perfiles())}]", 3, cual, None
    if cual in ("icc1", "icc4"):        # un perfil que no se entiende: vale el espacio alternativo
        nc = int(cual[3])
        return f"[/ICCBased {d.flujo(f'/N {nc}/Alternate/Device' + {1: 'Gray', 4: 'CMYK'}[nc], b'nada')}]", nc, cual, None
    if cual == "calrgb":
        g = r.choice(["", "/Gamma[2.2 2.2 2.2]", "/Gamma[1.8 1.8 1.8]"])
        return f"[/CalRGB<</WhitePoint[.9505 1 1.089]{g}/Matrix[.4124 .2126 .0193 .3576 .7152 .1192 .1805 .0722 .9505]>>]", 3, cual + g[6:11], None
    if cual == "calgray":
        return f"[/CalGray<</WhitePoint[.9505 1 1.089]/Gamma {r.choice([1, 2.2])}>>]", 1, cual, None
    if cual == "lab":
        ra = r.choice(["", "/Range[-100 100 -100 100]", "/Range[-128 127 -128 127]"])
        v = [0, 100] + ([-100, 100, -100, 100] if not ra or "-100" in ra else [-128, 127, -128, 127])
        return f"[/Lab<</WhitePoint[.9642 1 .8249]{ra}>>]", 3, cual, v
    if cual[:3] in ("sep", "dev"):
        k = 1 if cual == "sep" else int(cual[4])
        alt, m = r.choice([("/DeviceRGB", 3), ("/DeviceCMYK", 4), ("/DeviceGray", 1)])
        f, e = funcion(d, k, m)
        if cual == "sep":
            return f"[/Separation/{r.choice(['Naranja', 'Spot#201', 'Cyan'])} {alt} {f}]", 1, f"sep-{alt[7:]}-{e}", None
        return f"[/DeviceN[{'/Uno/Dos/Tres'[:4 * k + (k > 2)]}]{alt} {f}]", k, f"{cual}-{alt[7:]}-{e}", None
    return {"gray": "/DeviceGray", "rgb": "/DeviceRGB", "cmyk": "/DeviceCMYK"}[cual], {"gray": 1, "rgb": 3, "cmyk": 4}[cual], cual, None


def t_espacios_imagen(d):
    r = d.r
    for i in range(4):
        cs, nc, e, v = espacio(d)
        if r.random() < .5:
            cs = "/" + d.res("ColorSpace", cs) if False else d.obj(cs)
        w, h = tam(r)
        bpc = r.choice([1, 2, 4, 8, 8, 16])
        dc, e2 = decode(nc, r) if v is None else ("", "")
        x, et = imagen(d, w, h, bpc, cs, empaca(cuantiza(dibujo(w, h, nc, r), bpc), bpc), dc, nc)
        d.pon(f"q {matriz(r)} cm {d.do(x)}Q", f"{e} {bpc} {et} {e2}")


def t_espacios_color(d):
    """sc, scn, SC, SCN en todos los espacios, y los colores de fabrica."""
    r = d.r
    for i in range(4):
        s, e = "", []
        for j in range(3):
            cs, nc, et, v = espacio(d)
            k = d.res("ColorSpace", cs)
            if cs[0] == "/" and r.random() < .5:
                k = cs[1:]
            if r.random() < .2:
                s += f"/{k} cs 0 {30 * j} 30 28 re f "       # el inicial de cada espacio
                et += "-ini"
            else:
                c = [r.choice([0, .3, .6, 1]) for _ in range(nc)] if v is None else [r.choice([30, 60, 80]), r.choice([-60, 0, 70]), r.choice([-60, 0, 70])]
                s += f"/{k} cs {ns(*c)} {r.choice(['scn', 'sc']) if et[:3] not in ('sep', 'dev', 'icc') else 'scn'} 0 {30 * j} 30 28 re f "
            c = [r.choice([0, .3, .6, 1]) for _ in range(nc)] if v is None else [r.choice([30, 60, 80]), r.choice([-60, 0, 70]), r.choice([-60, 0, 70])]
            s += f"/{k} CS {ns(*c)} SCN 12 w 34 {30 * j + 14} m 88 {30 * j + 14} l S "
            e.append(et)
        d.pon(s, " ".join(e))


def t_indexado(d):
    r = d.r
    for i in range(4):
        bpc = r.choice([1, 2, 4, 8])
        base, nc, e, v = espacio(d)
        hi = r.choice([(1 << bpc) - 1, min((1 << bpc) - 1, r.choice([1, 2, 5, 11, 30]))])
        tab = r.randbytes(nc * (hi + 1))
        lk = f"<{tab.hex()}>" if r.random() < .4 else lit(tab) if r.random() < .5 else d.flujo("", tab)
        cs = f"[/Indexed {base} {hi} {lk}]"
        w, h = tam(r)
        a = np.array([[r.randrange(hi + 1) for _ in range(4)] for _ in range(4)])
        y, x = np.mgrid[0:h, 0:w]
        a = a[y * 4 // h, x * 4 // w][:, :, None]
        dc = r.choice(["", "", f"/Decode[0 {(1 << bpc) - 1}]", f"/Decode[{hi} {hi - (1 << bpc) + 1}]" if hi == (1 << bpc) - 1 else ""])
        x, et = imagen(d, w, h, bpc, cs, empaca(a, bpc), dc)
        d.pon(f"q {matriz(r)} cm {d.do(x)}Q", f"idx {e} {bpc} hi{hi} {et} {dc[:8]}")


def t_mascaras(d):
    """SMask (con Matte, Decode, otro tamano), Mask por color y por imagen."""
    r = d.r
    for i in range(4):
        w, h = tam(r)
        cs, nc = r.choice([("/DeviceGray", 1), ("/DeviceRGB", 3), ("/DeviceCMYK", 4)])
        bpc = r.choice([4, 8, 8])
        a = dibujo(w, h, nc, r)
        que = r.choice(["smask", "matte", "clave", "imagen", "smask", "imagen"])
        e, fs = que, ""
        mw, mh = (w, h) if que == "matte" or r.random() < .4 else tam(r)
        if que in ("smask", "matte"):
            mb = r.choice([1, 2, 4, 8, 16]) if que == "smask" else 8
            al = dibujo(mw, mh, 1, r)
            mas = ""
            if que == "matte":
                m = [r.choice([0, 1, .5]) for _ in range(nc)]
                a = np.clip(np.array(m) + al * (a - m), 0, 1)
                mas = f"/Matte[{ns(*m)}]"
                bpc = 8
            dc = r.choice(["", "", "/Decode[1 0]"]) if que == "smask" else ""
            s, fs = imagen(d, mw, mh, mb, "/DeviceGray", empaca(cuantiza(al, mb), mb), mas + dc)
            k = f"/SMask {s}"
            e += f"{mb}{dc[7:]}"
        elif que == "clave":
            q = cuantiza(a, bpc)
            px = q[h // 2, w // 2]
            k = "/Mask[" + " ".join(f"{max(0, v - r.choice([0, 1]))} {min((1 << bpc) - 1, v + r.choice([0, 1]))}" for v in px) + "]"
        else:
            al = (dibujo(mw, mh, 1, r) > .4).astype(int)
            dc = r.choice(["", "/Decode[1 0]", "/Decode[0 1]"])
            kk, z, fs = filtra(empaca(al, 1), mw, 1, 1, r)
            s = d.flujo(f"/Type/XObject/Subtype/Image/Width {mw}/Height {mh}/ImageMask true/BitsPerComponent 1{dc}{kk}", z, False)
            k = f"/Mask {s}"
            e += dc[7:]
        x, et = imagen(d, w, h, bpc, cs, empaca(cuantiza(a, bpc), bpc), k, nc)
        ca = d.gs("<</ca .5>>") if r.random() < .2 else ""
        d.pon(f"{franjas(r)}q {ca}{matriz(r)} cm {d.do(x)}Q", f"{e} {cs[7:]} {bpc} {w}x{h} {mw}x{mh} {et} {fs}{' ca' if ca else ''}")


def t_plantilla(d):
    """ImageMask con color, Decode, escalas y giros."""
    r = d.r
    for i in range(4):
        w, h = tam(r)
        a = (dibujo(w, h, 1, r) > .4).astype(int)
        k, z, et = filtra(empaca(a, 1), w, 1, 1, r)
        dc = r.choice(["", "/Decode[1 0]", "/Decode[0 1]"])
        x = d.flujo(f"/Subtype/Image/Width {w}/Height {h}/ImageMask true{r.choice(['', '/BitsPerComponent 1'])}{dc}{r.choice(['', '/Interpolate true'])}{k}", z, False)
        cs, nc, e, v = espacio(d)
        c = [r.choice([.3, .6, 1]) for _ in range(nc)] if v is None else [50, 40, -40]
        ca = d.gs("<</ca .5>>") if r.random() < .3 else ""
        d.pon(f"{franjas(r)}q {ca}/{d.res('ColorSpace', cs)} cs {ns(*c)} scn {matriz(r)} cm {d.do(x)}Q", f"{e} {dc} {w}x{h} {et}{' ca' if ca else ''}")


def t_en_linea(d):
    r = d.r
    corto = {"FlateDecode": "Fl", "LZWDecode": "LZW", "RunLengthDecode": "RL", "ASCII85Decode": "A85", "ASCIIHexDecode": "AHx"}
    for i in range(4):
        w, h = r.choice([5, 8, 13, 16, 24]), r.choice([4, 9, 16])
        que = r.choice(["gray", "rgb", "cmyk", "idx", "mask", "recurso"])
        bpc = r.choice([1, 2, 4, 8])
        nc = {"gray": 1, "rgb": 3, "cmyk": 4, "idx": 1, "mask": 1}.get(que)
        cs = {"gray": "/G", "rgb": "/RGB", "cmyk": "/CMYK"}.get(que, "")
        if que == "recurso":
            c, nc, e, v = espacio(d, r.choice(["calrgb", "sep", "icc3", "devn2"]))
            cs = "/" + d.res("ColorSpace", c)
            que = e
        a = cuantiza(dibujo(w, h, nc, r), bpc if que != "mask" else 1)
        if que == "idx":
            hi = (1 << min(bpc, 5)) - 1
            a = np.minimum(a, hi)
            cs = f"[/I /RGB {hi} <{r.randbytes(3 * hi + 3).hex()}>]"
        if que == "mask":
            bpc = 1
        k, z, et = filtra(empaca(a, bpc), w, nc, bpc, r, True)
        largo = r.random() < .3
        for x, y in corto.items() if not largo else ():
            k = k.replace("/" + x, "/" + y)
        if not largo:
            k = k.replace("/Filter", "/F").replace("/DecodeParms", "/DP")
        s = f"/IM true {r.choice(['', '/D[1 0]'])}" if que == "mask" else f"/{'ColorSpace' if largo else 'CS'} {cs} /{'BitsPerComponent' if largo else 'BPC'} {bpc}"
        ini = f"{franjas(r) if que == 'mask' else ''}q {rg(r)}{matriz(r)} cm\nBI /{'Width' if largo else 'W'} {w} /{'Height' if largo else 'H'} {h} {s} {k}\nID "
        lon = f"/L {len(z)}" if r.random() < .2 else ""
        ini = ini.replace("\nID", f" {lon}\nID")
        d.pon(b(ini) + z + b"\nEI\nQ", f"{que} {bpc} {et} {'largo' if largo else ''}")


def jpeg(a, r, modo, **k):
    from PIL import Image
    g = io.BytesIO()
    Image.fromarray((a * 255).astype(np.uint8) if modo != "L" else (a[:, :, 0] * 255).astype(np.uint8), modo).save(g, "JPEG", quality=95, **k)
    return g.getvalue()


def t_jpeg(d):
    r = d.r
    for i in range(4):
        modo, nc, cs = r.choice([("L", 1, "/DeviceGray"), ("RGB", 3, "/DeviceRGB"), ("RGB", 3, "/DeviceRGB"), ("CMYK", 4, "/DeviceCMYK")])
        w, h = r.choice([17, 32, 64, 100]), r.choice([16, 33, 80])
        k = {"progressive": r.random() < .4, "optimize": r.random() < .3}
        if modo != "L":
            k["subsampling"] = r.choice([0, 1, 2])
        if r.random() < .3:
            k["restart_marker_blocks"] = r.choice([1, 3])
        z = jpeg(dibujo(w, h, nc, r), r, modo, **k)
        e = f"{modo} {k}"
        if r.random() < .3 and nc != 4:
            c2 = espacio(d, {1: "sep", 3: r.choice(["icc3", "calrgb", "devn3"])}[nc])
            cs, e = c2[0], e + c2[2]
        dc, e2 = decode(nc, r)
        fl = "/Filter/DCTDecode"
        if r.random() < .3:
            z, fl = zlib.compress(z), "/Filter[/FlateDecode/DCTDecode]"
        x = d.flujo(f"/Subtype/Image/Width {w}/Height {h}/BitsPerComponent 8/ColorSpace {cs}{dc}{fl}", z, False)
        d.pon(f"q {matriz(r)} cm {d.do(x)}Q", f"{e} {e2}")


def t_jpx(d):
    from PIL import Image
    r = d.r
    for i in range(4):
        modo, nc = r.choice([("L", 1), ("RGB", 3), ("RGBA", 4)])
        w, h = r.choice([17, 32, 64, 100]), r.choice([16, 33, 80])
        a = (dibujo(w, h, nc, r) * 255).astype(np.uint8)
        g = io.BytesIO()
        k = {"irreversible": r.random() < .5, "num_resolutions": r.choice([1, 3, 5]), "progression": r.choice(["LRCP", "RLCP", "RPCL", "PCRL", "CPRL"])}
        if r.random() < .3:
            k["tile_size"] = (32, 32)
        if r.random() < .3:
            k["no_jp2"] = True
        Image.fromarray(a if nc > 1 else a[:, :, 0], modo).save(g, "JPEG2000", **k)
        cs = "" if r.random() < .5 or modo == "RGBA" else {1: "/ColorSpace/DeviceGray", 3: "/ColorSpace/DeviceRGB"}[nc]
        if k.get("no_jp2") and not cs:
            cs = {1: "/ColorSpace/DeviceGray"}.get(nc, "/ColorSpace/DeviceRGB")
        sm = "/SMaskInData 1" if modo == "RGBA" and r.random() < .6 else ""
        x = d.flujo(f"/Subtype/Image/Width {w}/Height {h}{cs}{sm}/Filter/JPXDecode", g.getvalue(), False)
        d.pon(f"{franjas(r)}q {matriz(r)} cm {d.do(x)}Q", f"{modo} {k} {cs[11:]} {sm}")


def fax(a, k):
    """T.4 y T.6 con las tablas de Pillow (libtiff). a: (h, w), 1 = negro."""
    from PIL import Image
    im = Image.fromarray(((1 - a) * 255).astype(np.uint8), "L").convert("1", dither=0)
    g = io.BytesIO()
    op = {}
    if k != "g4":
        op = {"tiffinfo": {292: {"g3": 0, "g3-2d": 1, "g3-eol": 4}[k]}}
    im.save(g, "TIFF", compression="group4" if k == "g4" else "group3", strip_size=1 << 24, **op)
    t = Image.open(io.BytesIO(g.getvalue()))
    o, c = t.tag_v2[273], t.tag_v2[279]
    assert len(o) == 1 and t.tag_v2.get(266, 1) == 1
    z = g.getvalue()[o[0]:o[0] + c[0]]
    return z, t.tag_v2[262]


def t_fax(d):
    r = d.r
    for i in range(4):
        w, h = r.choice([16, 40, 64, 200, 1728]), r.choice([9, 32, 80])
        a = (dibujo(w, h, 1, r)[:, :, 0] > .4).astype(int)
        k = r.choice(["g4", "g4", "g3", "g3-2d", "g3-eol"])
        z, foto = fax(a, k)
        dp = f"/Columns {w}" + {"g4": "/K -1", "g3": "", "g3-2d": "/K 4", "g3-eol": ""}[k]
        dp += f"/Rows {h}" if r.random() < .6 else ""
        dp += {"g3": "/EndOfLine true"}.get(k, "/EndOfLine true/EncodedByteAlign false" if k != "g4" else "")
        negro = r.random() < .5
        dp += "/BlackIs1 true" if negro else ""
        if k == "g3-eol":
            dp = dp.replace("/EndOfLine true/EncodedByteAlign false", "/EndOfLine true/EncodedByteAlign true")
        q = r.choice(["cs", "masc", "idx"])
        c = {"cs": "/ColorSpace/DeviceGray", "masc": "/ImageMask true", "idx": "/ColorSpace[/Indexed/DeviceRGB 1<2040C0FFC010>]"}[q]
        x = d.flujo(f"/Subtype/Image/Width {w}/Height {h}/BitsPerComponent 1{c}/Filter/CCITTFaxDecode/DecodeParms<<{dp}>>", z, False)
        d.pon(f"q {rg(r)}{matriz(r)} cm {d.do(x)}Q", f"{k} {w}x{h} {q} {'n1' if negro else ''}")


# ------------------------------------------------------------------ temas: transparencia y recortes
MODOS = ["Normal", "Multiply", "Screen", "Overlay", "Darken", "Lighten", "ColorDodge", "ColorBurn", "HardLight", "SoftLight", "Difference",
         "Exclusion", "Hue", "Saturation", "Color", "Luminosity"]


def t_fusion(d):
    r = d.r
    if r.random() < .5:
        d.pag += "/Group<</S/Transparency/CS/DeviceRGB/I true>>"
    for i in range(4):
        k = r.choice([3, 5, 6])
        s, e = "".join(f"{rg(r, j % 2)}0 {90 * j // k} 90 {90 // k} re f\n" for j in range(k)), []
        fondo = pinta_franjas(s)
        solos = r.random() < .7        # solo modos separables, que se calculan aqui
        for j in range(3):
            m = r.choice(MODOS[:12] if solos else MODOS)
            bm = f"/{m}" if r.random() < .8 else f"[/{m}/Normal]"
            ca = r.choice(["", "/ca .6"])
            x = 5 + 28 * j
            c = rg(r, r.random() < .5) if r.random() < .8 else f"{n(r.choice([.2, .5, .8]))} g "
            if solos:
                v = [float(q) for q in c.split()[:-1]]
                z = np.s_[5:85, x:x + 24]
                fondo[z] = compone(fondo[z], 1., np.array(v * (3 // len(v))), .6 if ca else 1., m)[0]
            s += f"q {d.gs(f'<</BM{bm}{ca}>>')}{c}{x} 5 24 80 re f Q "
            e.append(m + ca[4:])
        if solos:
            d.espera[i] = fondo
        d.pon(s, " ".join(e))


def mezcla(m, f, c):
    """Modos separables (ISO 32000-1, 11.3.5.2): f, el fondo; c, lo que se pinta."""
    duro = lambda f, c: np.where(c <= .5, f * 2 * c, f + (2 * c - 1) - f * (2 * c - 1))
    if m == "ColorDodge":
        return np.where(f == 0, 0, np.where(f >= 1 - c, 1, f / np.maximum(1 - c, 1e-9)))
    if m == "ColorBurn":
        return np.where(f == 1, 1, np.where(1 - f >= c, 0, 1 - (1 - f) / np.maximum(c, 1e-9)))
    if m == "SoftLight":
        raiz = np.where(f <= .25, ((16 * f - 12) * f + 4) * f, np.sqrt(f))
        return np.where(c <= .5, f - (1 - 2 * c) * f * (1 - f), f + (2 * c - 1) * (raiz - f))
    return {"Normal": c, "Multiply": f * c, "Screen": f + c - f * c, "Overlay": duro(c, f), "Darken": np.minimum(f, c), "Lighten": np.maximum(f, c),
            "HardLight": duro(f, c), "Difference": np.abs(f - c), "Exclusion": f + c - 2 * f * c}[m]


def compone(f, af, c, a, m):
    """Color y alfa de pintar (c, a) sobre (f, af) (11.3.6)."""
    u = af + a - af * a
    k = np.where(u > 0, a / np.maximum(u, 1e-9), 0)
    return (1 - k) * f + k * ((1 - af) * c + af * mezcla(m, f, c)), u


def grupo(fondo, cosas, aislado, elimina):
    """Un grupo de rectangulos (x, y, w, h, color, alfa, modo) sobre un fondo opaco: su color y su alfa (11.4)."""
    c0, a0 = np.zeros_like(fondo) if aislado else fondo, 0. if aislado else 1.
    c, a, ag = c0.copy(), np.full(fondo.shape[:2] + (1,), a0), np.zeros(fondo.shape[:2] + (1,))
    for x, y, w, h, col, al, m in cosas:
        z = np.s_[y:y + h, x:x + w]
        if elimina:
            c[z], ag[z] = compone(c0[z], np.full_like(a[z], a0), np.array(col), np.full_like(a[z], al), m)[0], al
        else:
            c[z], _ = compone(c[z], a[z], np.array(col), np.full_like(a[z], al), m)
            ag[z] = ag[z] + al - ag[z] * al
        a[z] = a0 + ag[z] - a0 * ag[z]
    return np.where(ag > 0, c + (c - c0) * (a0 / np.maximum(ag, 1e-9) - a0), 0), ag


def pinta_franjas(s):
    """Lo que dibuja franjas(), en 90 x 90 (la fila 0, abajo)."""
    a = np.ones((90, 90, 3))
    v = [l.split() for l in s.strip().split("\n")]
    for q in v:
        a[int(round(float(q[5]) * 100)) // 100:, :] = [float(x) for x in q[:3]]
    return a


def t_grupos(d):
    r = d.r
    for i in range(4):
        ais, eli = r.random() < .5, r.random() < .35
        cs = r.choice(["", "/CS/DeviceRGB", "/CS/DeviceRGB", "/CS/DeviceGray" if False else ""])
        g = f"/Group<</S/Transparency{cs}{'/I true' if ais else ''}{'/K true' if eli else ''}>>"
        rec, sub, cosas = {}, [], []
        c = ""
        for j in range(3):
            m = r.choice(MODOS[:12] + ["Normal"] * 6)
            q = (r.randint(0, 40), r.randint(0, 40), r.randint(30, 50), r.randint(30, 50), color(r, r.random() < .5), r.choice([1, .5, .7]), m)
            rec.setdefault("ExtGState", {})[f"G{j}"] = f"<</BM/{m}/ca {q[5]}>>"
            c += f"/G{j} gs {ns(*q[4])} rg {ns(*q[:4])} re f "
            cosas.append(q)
            sub.append(m)
        x = d.form(c, "0 0 90 90", g, rec)
        m = r.choice(["Normal", "Normal", "Multiply", "Screen", "Difference", "Overlay"])
        ca = r.choice([1, 1, .6])
        k = r.choice([3, 5, 6])
        fr = "".join(f"{rg(r, j % 2)}0 {90 * j // k} 90 {90 // k} re f\n" for j in range(k))
        fondo = pinta_franjas(fr)
        cg, ag = grupo(fondo, cosas, ais, eli)
        d.espera[i] = compone(fondo, 1., cg, ag * ca, m)[0]
        d.pon(f"{fr}q {d.gs(f'<</BM/{m}/ca {ca}>>')}{d.do(x)}Q", f"{'I' if ais else '-'}{'K' if eli else '-'} {m} {ca} [{' '.join(sub)}]")


def t_mascara_suave(d):
    r = d.r
    for i in range(4):
        s = r.choice(["Luminosity", "Luminosity", "Alpha"])
        cs, bc = r.choice([("/DeviceGray", [r.choice([0, .5, 1])]), ("/DeviceRGB", [r.choice([0, .5, 1]) for _ in range(3)])])
        g = f"/Group<</S/Transparency/CS{cs}{r.choice(['', '/I true'])}>>"
        rec = {"ExtGState": {"A": "<</ca .5>>"}}
        c = "".join(f"{'/A gs ' if s == 'Alpha' and j else ''}{ns(*[r.choice([0, .3, .6, 1]) for _ in range(3)])} rg {r.randint(0, 40)} {r.randint(0, 40)} {r.randint(20, 50)} {r.randint(20, 50)} re f " for j in range(3))
        x = d.form(c, r.choice(["0 0 90 90", "10 10 80 80"]), g + r.choice(["", "/Matrix[.8 0 0 .8 9 9]"]), rec)
        b_ = f"/BC[{ns(*bc)}]" if r.random() < .5 and s != "Alpha" else ""
        tr = ""
        if r.random() < .35:
            tr = "/TR " + r.choice(["/Identity", d.obj("<</FunctionType 2/Domain[0 1]/C0[1]/C1[0]/N 1>>"), d.flujo("/FunctionType 4/Domain[0 1]/Range[0 1]", "{dup mul}")])
        gs = d.gs(f"<</SMask<</Type/Mask/S/{s}/G {x}{b_}{tr}>>>>")
        q = r.choice(["rect", "cm", "form", "none", "image"])
        if q == "rect":
            z = f"{gs}{rg(r)}0 0 90 90 re f"
        elif q == "cm":            # la mascara se queda con la matriz de cuando se puso
            z = f"q .7 0 0 .7 10 10 cm {gs}{rg(r)}-20 -20 200 200 re f Q"
        elif q == "form":
            f = d.form(franjas(r), mas="/Group<</S/Transparency>>")
            z = f"{gs}{d.do(f)}"
        elif q == "none":
            z = f"q {gs}{rg(r)}0 0 45 90 re f {d.gs('<</SMask/None>>')}{rg(r)}50 0 40 90 re f Q"
        else:
            im, et = imagen(d, 16, 16, 8, "/DeviceRGB", empaca(cuantiza(dibujo(16, 16, 3, r), 8), 8), "", 3)
            q += " " + et
            z = f"{gs}q 90 0 0 90 0 0 cm {d.do(im)}Q"
        d.pon(rg(r, True) + "0 0 90 90 re f " + z, f"{s} {cs[7:]} {b_} {tr[:12]} {q}")


def camino(r):
    k = r.randrange(4)
    if k == 0:
        return f"{r.randint(5, 30)} {r.randint(5, 30)} {r.randint(40, 55)} {r.randint(40, 55)} re "
    if k == 1:            # estrella que se cruza
        q = [(45 + 43 * np.cos(np.radians(90 + 144 * i)), 45 + 43 * np.sin(np.radians(90 + 144 * i))) for i in range(5)]
        return ns(*q[0]) + " m " + " ".join(ns(*a) + " l" for a in q[1:]) + " h "
    if k == 2:
        return "5 45 m 5 95 85 95 85 45 c 85 -5 5 -5 5 45 c h 25 25 40 40 re "
    return "10 10 70 70 re 30 30 30 30 re "


def t_recortes(d):
    r = d.r
    for i in range(4):
        s, e = "q ", []
        for j in range(r.choice([1, 2, 3])):
            w = r.choice(["W", "W*"])
            fin = r.choice(["n", "n", "f", "S", "f*"])
            s += (rg(r, True) + "2 w " if fin != "n" else "") + camino(r) + f"{w} {fin} "
            e.append(w + fin)
            if r.random() < .3:
                s += "q 0 0 10 10 re W n Q "
        t = r.random()
        if t < .4:
            ref, co, et = fuente_simple(d)
            s += f"BT /{d.res('Font', ref)} 60 Tf 7 Tr 2 25 Td {lit(co(palabra(r, 3)))} Tj ET "
            e.append("7Tr")
        elif t < .6:
            s += "q " + "1 0 0 1 200 200 cm 0 0 5 5 re Q "
        d.pon(s + franjas(r) + f"Q {rg(r)}80 80 10 10 re f", " ".join(e))


def t_formularios(d):
    r = d.r
    for i in range(4):
        im = r.random() < .5
        m = r.choice(["", "/Matrix[.7 .3 -.3 .7 20 0]", "/Matrix[0 1 -1 0 90 0]", "/Matrix[1 0 0 -1 0 90]", "/Matrix[2 0 0 .5 0 0]"])
        caja = r.choice(["0 0 90 90", "10 10 70 60", "70 60 10 10", "-20 -20 50 50"])
        hondo = d.form(f"{rg(r)}{camino(r)}f*", "0 0 90 90", r.choice(["", "/Matrix[.5 0 0 .5 20 20]"]))
        ref, co, et = fuente_simple(d)
        f = d.res("Font", ref)
        cont = f"{franjas(r)}/H Do BT /{f if im else 'F'} 40 Tf {rg(r)}5 30 Td {lit(co(palabra(r, 3)))} Tj ET 1 0 0 RG 5 w 0 0 m 90 90 l S"
        rec = {"XObject": {"H": hondo}, "Font": {"F": ref}}
        if im:                       # sin /Resources: los de la pagina (asi se escribia en PDF 1.1)
            h = d.res("XObject", hondo)
            x = d.flujo(f"/Subtype/Form/BBox[{caja}]{m}{r.choice(['', '/FormType 1'])}", cont.replace("/H Do", f"/{h} Do"))
        else:
            x = d.form(cont, caja, m, rec)
        d.pon(f"{rg(r)}{rg(r, op='RG')}q .9 0 0 .9 3 3 cm {d.do(x)}Q {rg(r)}0 0 12 12 re f 0 80 m 90 80 l S", f"{m} [{caja}] {'heredados' if im else ''}")


def t_anotaciones(d):
    r = d.r
    for i in range(4):
        X, Y = 5 + 100 * (i % 2), 105 - 100 * (i // 2)
        w, h = r.randint(40, 80), r.randint(40, 80)
        caja = r.choice(["0 0 90 90", "10 10 60 80", "-30 -30 30 30"])
        m = r.choice(["", "/Matrix[0 1 -1 0 0 0]", "/Matrix[.7 .7 -.7 .7 0 0]", "/Matrix[2 0 0 1 5 5]"])
        ap = d.form(franjas(r) + f"{rg(r)}{camino(r)}f", caja, m)
        ot = d.form("1 0 0 rg 0 0 90 90 re f", "0 0 90 90")
        q = r.choice(["N", "estado", "estado-Off", "oculta", "F4", "novista", "sinAP", "ropa", "popup"])
        sub = r.choice(["Stamp", "Square", "FreeText", "Widget", "Highlight", "Link", "Text"])
        ex, a = "", f"/AP<</N {ap}>>"
        if q == "estado":
            a, ex = f"/AP<</N<</Si {ap}/Off {ot}>>>>", "/AS/Si"
        elif q == "estado-Off":
            a, ex = f"/AP<</N<</Si {ap}>>>>", "/AS/Off"
        elif q == "oculta":
            ex = "/F 2"
        elif q == "F4":
            ex = "/F 4"
        elif q == "novista":
            ex = "/F 32"
        elif q == "sinAP":
            a = ""
            sub = "Link"
            ex = "/Border[0 0 0]"
        elif q == "ropa":
            a = f"/AP<</N {ap}/D {ot}/R {ot}>>"
        elif q == "popup":
            sub = "Popup"
        if sub == "Highlight":
            ex += f"/QuadPoints[{X} {Y + h} {X + w} {Y + h} {X} {Y} {X + w} {Y}]"
        if sub == "Widget":
            ex += "/FT/Btn/Ff 65536/T(a%d)" % i
        o = [X, Y, X + w, Y + h] if r.random() < .8 else [X + w, Y + h, X, Y]
        d.annots.append(d.obj(f"<</Type/Annot/Subtype/{sub}/Rect[{ns(*o)}]{a}{ex}>>"))
        d.pon(f"{rg(r, True)}0 0 90 90 re f", f"{sub} {q} {m} [{caja}]")
    wid = [a for a in d.annots if b"/Widget" in d.objs[int(a.split()[0])]]
    if wid:
        d.cat += f"/AcroForm<</Fields[{' '.join(wid)}]>>"


def t_opcional(d):
    r = d.r
    on = d.obj("<</Type/OCG/Name(si)>>")
    off = d.obj("<</Type/OCG/Name(no)>>")
    base = r.choice(["", "/BaseState/ON", "/BaseState/OFF"])
    con = f"/ON[{on}]" if "OFF" in base else ""
    aut = ""
    if r.random() < .3:            # al abrir para ver, manda /ViewState
        v = r.choice(["ON", "OFF"])
        on2 = d.obj(f"<</Type/OCG/Name(ver)/Usage<</View<</ViewState/{v}>>/Print<</PrintState/{'ON' if v == 'OFF' else 'OFF'}>>>>>>")
        aut = f"/AS[<</Event/View/Category[/View]/OCGs[{on2}]>><</Event/Print/Category[/Print]/OCGs[{on2}]>>]"
        base += f" AS{v}"
        on3 = on2
    else:
        on3 = ""
    d.cat += f"/OCProperties<</OCGs[{on} {off} {on3}]/D<<{base.split(' ')[0]}{con}/OFF[{off}]/Order[{on} {off}]{aut}>>>>"
    on = on3 or on
    for i in range(4):
        s, e = "", []
        for j in range(3):
            q = r.choice(["ocg", "ocmd", "ve", "form", "imagen", "anidado", "otro"])
            si = r.random() < .5
            g = on if si else off
            pinta = f"{rg(r)}0 {30 * j} 90 28 re f "
            if q == "ocmd":
                P = r.choice(["AllOn", "AnyOn", "AnyOff", "AllOff", ""])
                l = r.choice([f"[{on} {off}]", f"[{off} {off}]", f"[{on}]", on, f"[{off} null]"])
                g = d.obj(f"<</Type/OCMD/OCGs {l}{f'/P/{P}' if P else ''}>>")
                q += f"-{P}{l.count(on)}{l.count(off)}{'solo' if l[0] != '[' and P else ''}"
            elif q == "ve":
                v = r.choice([f"[/Not {on}]", f"[/And {on} {off}]", f"[/Or {on} {off}]", f"[/Or [/Not {on}] [/And {on} [/Not {off}]]]"])
                g = d.obj(f"<</Type/OCMD/VE {v}>>")
                q += v[1:5]
            k = d.res("Properties", g)
            if q == "form":
                x = d.flujo(f"/Subtype/Form/BBox[0 0 90 90]/OC {g}", pinta)
                s += d.do(x)
            elif q == "imagen":
                x, _ = imagen(d, 8, 8, 8, "/DeviceRGB", r.randbytes(192), f"/OC {g}", 3)
                s += f"q 90 0 0 28 0 {30 * j} cm {d.do(x)}Q "
            elif q == "anidado":
                s += f"/OC /{k} BDC /Span <</MCID 1>> BDC {pinta}EMC /P BMC {rg(r)}0 {30 * j} 30 28 re f EMC EMC {rg(r)}80 {30 * j} 10 28 re f "
            elif q == "otro":           # una marca que no es /OC no esconde nada
                s += f"/Span /{k} BDC {pinta}EMC "
            else:
                s += f"/OC /{k} BDC {pinta}EMC "
            e.append(q + ("+" if si else "-"))
        d.pon(s, f"{base} " + " ".join(e))


# ------------------------------------------------------------------ temas: pagina y fichero
def celdas(d, etq):
    """Cuatro celdas corrientes, para los temas del fichero entero."""
    r = d.r
    for i in range(4):
        q = r.randrange(4)
        if q == 0:
            ref, co, _ = fuente_simple(d)
            d.pon(f"BT /{d.res('Font', ref)} 40 Tf {rg(r)}4 30 Td {lit(co(palabra(r, 3)))} Tj ET", etq)
        elif q == 1:
            x, _ = imagen(d, 16, 16, 8, "/DeviceRGB", empaca(cuantiza(dibujo(16, 16, 3, r), 8), 8), "", 3)
            d.pon(f"q {matriz(r)} cm {d.do(x)}Q", etq)
        elif q == 2:
            d.pon(d.do(d.form(franjas(r))), etq)
        else:
            d.pon(f"{rg(r)}{camino(r)}f*", etq)


def t_cajas(d):
    r = d.r
    x, y = r.choice([(0, 0), (-50, 30), (100.5, 200.25), (0, 0)])
    e = f"{x},{y}"
    m = [x, y, x + 200, y + 200]
    if r.random() < .3:
        m = [m[2], m[3], m[0], m[1]]
        e += " vuelta"
    med = f"/MediaBox[{ns(*m)}]"
    if r.random() < .5:
        c = r.choice([[20, 10, 180, 150], [-50, -50, 150, 150], [0, 50, 200, 300]])
        med += f"/CropBox[{ns(x + c[0], y + c[1], x + c[2], y + c[3])}]"
        e += f" crop{c}"
    if r.random() < .3:
        med += f"/TrimBox[{ns(x + 50, y + 50, x + 100, y + 100)}]/ArtBox[{ns(x + 50, y + 50, x + 100, y + 100)}]"
    g = r.choice([0, 90, 180, 270, -90, 450])
    if g:
        med += f"/Rotate {g}"
    if r.random() < .3:
        med += "/UserUnit " + r.choice(["2", ".5", "1.5"])
        e += " UU"
    if r.random() < .4:
        d.pasos["pages"], med = med.split("/TrimBox")[0].split("/UserUnit")[0], ("/UserUnit 2" if "UU" in e else "")
        e += " hereda"
    d.media = med
    d.cont.append(b(f"1 0 0 1 {n(x)} {n(y)} cm\n"))
    celdas(d, f"{e} R{g}")


def t_estructura(d):
    r = d.r
    q = r.choice(["clasica", "corrido", "cero", "falta", "xrefstm", "objstm", "revision", "basura", "tramos", "cr", "crlf", "basura-resta", "hibrida"])
    s = d.pasos
    if q in ("corrido", "cero", "falta"):
        s["xref"] = q
    elif q == "xrefstm":
        s.update(xrefstm=1, anchos=r.choice([(1, 2, 1), (1, 4, 2), (1, 3, 0)]), pred=r.random() < .5)
    elif q == "objstm":
        s.update(objstm=1, anchos=r.choice([(1, 2, 1), (1, 4, 2), (1, 3, 1)]), pred=r.random() < .5)
    elif q == "basura":
        s["delante"] = b"HTTP/1.1 200 OK\r\n\r\n"
    elif q == "basura-resta":
        s.update(delante=b"basura delante\n", resta=1)
    elif q == "tramos":
        s["tramos"] = 1
    elif q == "hibrida":
        s["hibrida"] = 1
    elif q in ("cr", "crlf"):
        s["eol"] = {"cr": "\r", "crlf": "\r\n"}[q]
    s["desorden"] = r.random() < .4
    s["hereda"] = r.random() < .4
    s["partido"] = r.random() < .4
    celdas(d, q)
    if q == "revision":
        # la segunda version cambia el contenido; la tercera, la caja
        nuevo = b"".join(d.cont) + b(f"{rg(r)}80 80 40 40 re f ")
        d.conts = d.flujo("", b"0 0 1 rg 0 0 200 200 re f", False)
        k = int(d.conts.split()[0])
        s["revisiones"] = [{k: b"<</Length %d>>stream\n" % len(nuevo) + nuevo + b"\nendstream"}] + ([{8: "<</Nada 1>>"}] if r.random() < .5 else [])


def t_cifrado(d):
    r = d.r
    im, _ = imagen(d, 8, 8, 8, d.obj(f"[/Indexed/DeviceRGB 255 @@{r.randbytes(768).hex()}@@]"), empaca(np.repeat(np.repeat(np.array([[r.randrange(256) for _ in range(2)] for _ in range(2)]), 4, 0), 4, 1)[:, :, None], 8))
    d.cont.append(b(f"q 200 0 0 200 0 0 cm {d.do(im)}Q\n"))         # la tabla es una cadena: va cifrada
    q = r.choice(["RC4-40", "RC4-128", "RC4-96", "V4-RC4", "AESV2", "AESV3-R5", "AESV3-R6"])
    d.pasos.update(cifra=q, partido=r.random() < .4, xrefstm=r.random() < .4, objstm=r.random() < .3)
    if q[:3] != "RC4" and r.random() < .4:         # un stream sin cifrar
        d.cont.append(b(d.do(d.form(f"{rg(r)}95 0 10 200 re f", "0 0 200 200", "/Filter/Crypt" + r.choice(["", "/DecodeParms<</Name/Identity>>"])))))
        q += " Crypt"
    celdas(d, q)


def t_longitud(d):
    """/Length mal, ausente o indirecto, y finales raros de stream."""
    r = d.r
    q = r.choice(["corto", "largo", "falta", "indirecto", "cero", "crlf", "sin-eol", "indirecto-roto"])
    celdas(d, q)
    d.conts = "[" + " ".join(d.flujo("", c) for c in d.cont) + "]"
    for k, o in list(d.objs.items()):
        if b">>stream\n" not in o or r.random() < .3:
            continue
        cab, z = o.split(b">>stream\n", 1)
        i = cab.rindex(b"/Length ")
        L = int(cab[i + 8:])
        cab = cab[:i]
        v = {"corto": f"/Length {max(1, L // 2)}", "largo": f"/Length {L + r.choice([5, 60, 100000])}", "falta": "", "cero": "/Length 0"}.get(q, f"/Length {L}")
        if q == "indirecto":
            v = "/Length " + d.obj(str(L))
        if q == "indirecto-roto":
            v = "/Length 9999 0 R"
        z0 = z[:-len(b"\nendstream")]
        d.objs[k] = cab + b(v) + b">>" + (b" \r\nstream\r\n" if q == "crlf" else b"stream\n") + z0 + (b"endstream" if q == "sin-eol" else b"\r\nendstream" if q == "crlf" else b"\nendstream")


def t_sintaxis(d):
    """Numeros, nombres, cadenas, comentarios y espacios escritos de todas las formas."""
    r = d.r
    for i in range(4):
        q = r.choice(["numeros", "nombres", "cadenas", "pegado", "comentarios", "cr", "desconocidos", "operandos", "dict"])
        a, c = r.randint(5, 40), r.randint(5, 40)
        col = rg(r)
        if q == "numeros":
            s = f"{col}+{a}. {c}.0 0{a + 10} +50.00000000001 re f -.0 -0 m 90. 000090 l 4 w S .5 0. -0.0 rg 60 60 .3e1 30 re f " if False else \
                f"{col}+{a}. {c}.0 0{a + 10} +50.00000000001 re f -.0 -0 m 90. 000090 l 4 w S .5 0. -0.0 rg 60 60 30 30 re f "
        elif q == "nombres":
            x = d.form(f"{col}{camino(r)}f")
            k = f"No#6dbre{i}#20#28x#29"
            d.rec.setdefault("XObject", {})[f"Nombre{i}#20#28x#29"] = x
            s = f"/{k} Do "
        elif q == "cadenas":
            ref, co, _ = fuente_simple(d, "cff")
            t = co(palabra(r, 3))
            f = d.res("Font", ref)
            z = "".join(f"\\{x:03o}" for x in t)
            hx = " \n".join(t.hex())
            s = f"BT /{f} 35 Tf {col}3 50 Td ({z[:4]}\\\n{z[4:]}) Tj 0 -40 Td <{hx}>Tj ET "
        elif q == "pegado":
            s = f"{col}q[]0 d/{d.res('ExtGState', '<</ca .5>>')} gs {a} {c} 40 40 re f Q[]0 d 0 0 1 RG 5 w 0 0 m 80 40 l S"
        elif q == "comentarios":
            s = f"{col}% comentario (con parentesis >> \n{a} {c}% otro\r40 40 re%fin\nf\n"
        elif q == "cr":
            s = f"{col}\r{a}\t{c}\x0c40\x00 40\rre\rf\r"
        elif q == "desconocidos":
            s = f"BX /Nada 3 noexiste EX {col}{a} {c} 40 40 re f /Abs ri 1 i "
        elif q == "operandos":
            s = f"{col}7 8 9 {a} {c} 40 40 re f "
        else:
            s = f"/Artefacto<</A[1(b)<</C/D>>]/E(f\\)g)/H<41>>>BDC {col}{a} {c} 40 40 re f EMC /X/Y MP/Z<<>>DP"
        d.pon(s, q)


# ------------------------------------------------------------------ temas: fuentes con todos los operadores
T2 = {
    "A": "600 100 0 rmoveto 400 hlineto 700 vlineto -400 hlineto closepath 100 -600 rmoveto 500 vlineto 200 hlineto -500 vlineto",
    "B": "600 50 50 rmoveto 100 300 100 300 300 -600 -100 -20 -100 -20 -100 20 rlinecurve",
    "C": "600 0 700 50 hstem 100 80 vstem 300 vmoveto 300 200 200 100 hvcurveto 100 -300 -100 -300 -300 50 -100 100 rcurveline",
    "D": "600 100 100 rmoveto 50 0 50 0 100 0 100 0 50 0 50 0 50 flex 400 vlineto -400 hlineto",
    "E": "600 100 100 rmoveto 50 50 60 100 60 50 80 hflex 300 vlineto -400 hlineto",
    "F": "600 -20 40 200 40 hstemhm 100 50 100 50 hintmask:240 100 100 rmoveto 400 hlineto hintmask:160 300 vlineto -300 -100 rlineto",
    "G": "600 100 callsubr:0 300 callgsubr:0",
    "H": "600 100 200 rmoveto 100 100 100 100 hhcurveto 20 50 100 50 100 vvcurveto -100 -100 rlineto",
    "I": "600 80 20 rmoveto 40 20 60 40 60 60 80 -50 100 hflex1 260 vlineto -300 40 rlineto",
    "J": "600 80 60 rmoveto 40 10 60 20 60 -20 80 40 40 -30 50 flex1 360 vlineto -300 40 rlineto",
    "K": "600 250 200 rmoveto 100 150 100 100 hvcurveto 100 -100 100 -100 vhcurveto -100 -100 -100 -100 hvcurveto",
    "L": "600 100 700 rmoveto 50 -300 100 -250 150 -100 rrcurveto 100 0 200 100 -50 300 rrcurveto",
}


@functools.lru_cache(None)
def cff_a_mano(mas=()):
    """Una CFF con los operadores de Type 2 que no saca fontTools de una letra: flex, hintmask, subrutinas, curvas cortas."""
    from fontTools.fontBuilder import FontBuilder
    from fontTools.misc.psCharStrings import T2CharString
    import fontTools.cffLib as cl

    def prog(s):
        o = []
        for x in s.split():
            if ":" in x:
                a, v = x.split(":")
                if a == "hintmask":
                    o += [a, bytes([int(v)])]
                else:
                    o += [int(v) - 107, a]
            elif x != "closepath":
                o.append(int(x) if x.lstrip("-").isdigit() else x)
        if o[-1] != "return":
            o.append("endchar")
        return o
    T2 = {**globals()["T2"], **dict(mas)}
    nombres = [".notdef"] + list(T2)
    cs = {k: T2CharString(program=prog(T2.get(k, "600 50 0 rmoveto 400 hlineto 600 vlineto -400 hlineto"))) for k in nombres}
    fb = FontBuilder(1000, isTTF=False)
    fb.setupGlyphOrder(nombres)
    fb.setupCharacterMap({ord(k): k for k in T2 if len(k) == 1})
    fb.setupCFF("Mano", {"FullName": "Mano"}, cs, {})
    t = fb.font["CFF "].cff
    top = t.topDictIndex[0]
    top.Private.Subrs = cl.SubrsIndex()
    top.Private.Subrs.append(T2CharString(program=[100, "rmoveto", 300, "hlineto", 200, "vlineto", "return"], private=top.Private))
    t.GlobalSubrs.append(T2CharString(program=["vlineto", -300, "hlineto", "return"]))
    g = io.BytesIO()
    t.compile(g, fb.font)
    return g.getvalue()


@functools.lru_cache(None)
def tipo1_a_mano(iv=4):
    """Type 1 con seac, flex por /OtherSubrs, cambio de pistas, div, hmoveto... iv: /lenIV."""
    N = _t1num
    op = {"hstem": 1, "vstem": 3, "vmoveto": 4, "rlineto": 5, "hlineto": 6, "vlineto": 7, "rrcurveto": 8, "closepath": 9, "callsubr": 10,
          "return": 11, "hsbw": 13, "endchar": 14, "rmoveto": 21, "hmoveto": 22, "vhcurveto": 30, "hvcurveto": 31}
    ext = {"dotsection": 0, "vstem3": 1, "hstem3": 2, "seac": 6, "sbw": 7, "div": 12, "callothersubr": 16, "pop": 17, "setcurrentpoint": 33}

    def cod(s):
        o = b""
        for x in s.split():
            o += bytes([op[x]]) if x in op else bytes([12, ext[x]]) if x in ext else N(int(x))
        return o
    subrs = ["3 0 callothersubr pop pop setcurrentpoint return", "0 1 callothersubr return", "0 2 callothersubr return", "return", "1 3 callothersubr pop callsubr return",
             "300 hlineto 200 vlineto return"]
    gl = {".notdef": "0 600 hsbw endchar",
          "A": "50 600 hsbw 0 700 hstem 0 vmoveto 400 hlineto 700 vlineto -400 hlineto closepath 100 -600 rmoveto 500 vlineto 200 hlineto -500 vlineto closepath endchar",
          "B": "0 600 hsbw 100 100 rmoveto 1 callsubr 200 0 rmoveto 2 callsubr -150 0 rmoveto 2 callsubr 50 40 rmoveto 2 callsubr 100 0 rmoveto 2 callsubr 100 0 rmoveto "
               "2 callsubr 50 -40 rmoveto 2 callsubr 50 0 rmoveto 2 callsubr 50 500 100 0 callsubr 400 vlineto -400 hlineto closepath endchar",
          "C": "0 600 hsbw 200 vmoveto 100 hmoveto 5 callsubr 3 4 callsubr 200 vlineto -300 -50 rlineto closepath endchar",
          "D": "1200 2 div 600 hsbw -500 100 rmoveto 100 150 100 100 hvcurveto 100 -100 100 -100 vhcurveto closepath endchar",
          "e": "50 500 hsbw 0 vmoveto 350 hlineto 400 vlineto -350 hlineto closepath endchar",
          "acute": "100 300 hsbw 500 vmoveto 100 hlineto 60 150 rlineto -100 hlineto closepath endchar",
          "eacute": "50 500 hsbw 100 180 20 101 194 seac",
          "F": "0 0 600 0 sbw 100 100 rmoveto 0 20 100 20 200 20 hstem3 200 200 rlineto 100 -300 100 50 50 200 rrcurveto closepath endchar"}
    sella = lambda s: _t1cif(bytes(iv) + cod(s), 4330) if iv >= 0 else cod(s)
    su = b"".join(b"dup %d %d RD " % (i, len(sella(s))) + sella(s) + b" NP\n" for i, s in enumerate(subrs))
    cs = b"".join(b"/%s %d RD " % (k.encode(), len(sella(s))) + sella(s) + b" ND\n" for k, s in gl.items())
    otros = b"/OtherSubrs[{}{}{}{systemdict /internaldict known not {pop 3}{1183615869 systemdict /internaldict get exec dup /startlock known {/startlock get exec}{dup /strtlck known {/strtlck get exec}{pop 3}ifelse}ifelse}ifelse} executeonly]noaccess def\n"
    priv = (b"dup /Private 12 dict dup begin\n/RD {string currentfile exch readstring pop} executeonly def\n/ND {noaccess def} executeonly def\n"
            b"/NP {noaccess put} executeonly def\n/BlueValues [] def\n/MinFeature {16 16} def\n/password 5839 def\n/lenIV %d def\n" % iv + otros +
            b"/Subrs %d array\n" % len(subrs) + su + b"ND\n2 index /CharStrings %d dict dup begin\n" % len(gl) + cs +
            b"end\nend\nreadonly put\nnoaccess put\ndup/FontName get exch definefont pop\nmark currentfile closefile\n")
    a = (b"%!PS-AdobeFont-1.0: Mano\n11 dict begin\n/FontName /Mano def\n/PaintType 0 def\n/FontType 1 def\n/FontMatrix [0.001 0 0 0.001 0 0] readonly def\n"
         b"/Encoding StandardEncoding def\n/FontBBox {-100 -100 700 900} readonly def\ncurrentdict end\ncurrentfile eexec\n")
    e = _t1cif(b"abcd" + priv, 55665)
    c = b"\n" + (b"0" * 64 + b"\n") * 8 + b"cleartomark\n"
    return a + e + c, len(a), len(e), len(c)


def t_operadores_letra(d):
    r = d.r
    for i in range(4):
        if r.random() < .5:
            iv = r.choice([4, 4, 0, 1])
            t, a, e, c = tipo1_a_mano(iv)
            fd = descriptor(d, 32, "FontFile", t, f"/Length1 {a}/Length2 {e}/Length3 {c}")
            letras, et = "ABCDeF\u00e9", f"t1 iv{iv}"
        else:
            fd = descriptor(d, 32, "FontFile3", cff_a_mano(), "/Subtype/Type1C")
            letras, et = "ABCDEFGHIJKL", "cff"
        s = "".join(r.sample(letras, 4))
        f = d.res("Font", d.obj(f"<</Type/Font/Subtype/Type1/BaseFont/Mano/FirstChar 0/LastChar 255/Widths[{'600 ' * 256}]/Encoding/WinAnsiEncoding/FontDescriptor {fd}>>"))
        tr = r.choice([0, 0, 1])
        d.pon(f"{rg(r)}{rg(r, op='RG')}BT /{f} 60 Tf {tr} Tr 4 48 Td {lit(s[:2].encode('cp1252'))} Tj 0 -44 Td {lit(s[2:].encode('cp1252'))} Tj ET", f"{et} {s} Tr{tr}")


def t_cmap(d):
    """Tablas cmap de varios formatos y sin nombres de glifo, en TrueType simples."""
    from fontTools.ttLib.tables._c_m_a_p import CmapSubtable
    r = d.r
    for i in range(4):
        f = abre()
        cm = {c: g for c, g in f.getBestCmap().items()}
        fo = r.choice([0, 4, 6, 12])
        pl, en = r.choice([(3, 1), (3, 0), (1, 0), (0, 3)]) if fo != 12 else (3, 10)
        if pl == 1 or fo == 0:
            cm = {c: g for c, g in cm.items() if c < 127}
        if fo == 6:
            cm = {c: g for c, g in cm.items() if 48 <= c < 123}
        t = CmapSubtable.newSubtable(fo)
        t.platformID, t.platEncID, t.language, t.cmap = pl, en, 0, cm
        if fo == 12:
            t.reserved, t.length, t.nGroups = 0, 0, 0
        f["cmap"].tables = [t]
        if r.random() < .5:
            f["post"].formatType = 3.0
        g = io.BytesIO()
        f.save(g)
        ban = 4 if (pl, en) in ((3, 0), (1, 0)) else r.choice([32, 32, 4])
        enc = r.choice(["", "/Encoding/WinAnsiEncoding", "/Encoding<</Differences[65/B/A]>>"]) if ban == 32 else r.choice(["", "/Encoding/WinAnsiEncoding"])
        fd = descriptor(d, ban, "FontFile2", g.getvalue(), f"/Length1 {len(g.getvalue())}")
        w = datos()[1]
        q = d.res("Font", d.obj(f"<</Type/Font/Subtype/TrueType/BaseFont/ABCDEF+Noto{enc}/FirstChar 48/LastChar 122"
                                f"/Widths[{' '.join(n(w.get(chr(c), 0)) for c in range(48, 123))}]/FontDescriptor {fd}>>"))
        d.pon(f"BT /{q} 38 Tf {rg(r)}2 50 Td (AB{r.choice(['ab', 'Xo', 'M7'])}) Tj 0 -42 Td {lit(palabra(r).encode('latin1', 'ignore'))} Tj ET", f"fmt{fo} {pl},{en} ban{ban} {enc[10:]}")


# ------------------------------------------------------------------ temas: mas imagenes, mascaras y contenido
def t_jpeg_color(d):
    """La transformacion de color de los JPEG: marca de Adobe, /ColorTransform, RGB sin transformar, muestreos raros."""
    from PIL import Image
    r = d.r
    for i in range(4):
        w, h = r.choice([24, 48, 100]), r.choice([24, 50, 81])
        a = (dibujo(w, h, 3, r) * 255).astype(np.uint8)
        g = io.BytesIO()
        crudo = r.random() < .5
        k = {"keep_rgb": True} if crudo else {"subsampling": r.choice(["4:4:4", "4:2:2", "4:2:0"])}
        Image.fromarray(a, "RGB").save(g, "JPEG", quality=92, **k)
        z = g.getvalue()
        q = r.choice(["", "sin-jfif", "CT0", "CT1", "adobe0", "adobe1"])
        dp = {"CT0": "/DecodeParms<</ColorTransform 0>>", "CT1": "/DecodeParms<</ColorTransform 1>>"}.get(q, "")
        if z[2:4] == b"\xff\xe0":
            z = z[:2] + z[4 + struct.unpack(">H", z[4:6])[0]:] if q else z
        if q[:5] == "adobe":
            j = z.find(b"\xff\xee")
            if j >= 0:
                z = z[:j] + z[j + 2 + struct.unpack(">H", z[j + 2:j + 4])[0]:]
            z = z[:2] + b"\xff\xee\0\x0eAdobe\0d\0\0\0\0" + bytes([int(q[5])]) + z[2:]
        x = d.flujo(f"/Subtype/Image/Width {w}/Height {h}/BitsPerComponent 8/ColorSpace/DeviceRGB{dp}/Filter/DCTDecode", z, False)
        d.pon(f"q {matriz(r)} cm {d.do(x)}Q", f"{'rgb' if crudo else 'ycc'} {q} {k.get('subsampling', '')}")


def t_jpx_raro(d):
    from PIL import Image
    r = d.r
    for i in range(4):
        w, h = r.choice([17, 32, 64]), r.choice([16, 33, 80])
        q = r.choice(["16", "LA", "smask", "idx", "sinCS"])
        a = dibujo(w, h, 1 if q in ("16", "idx") else 2 if q == "LA" else 3, r)
        g = io.BytesIO()
        k = {"irreversible": False, "num_resolutions": r.choice([1, 3])}
        mas = ""
        if q == "16":
            Image.fromarray((a[:, :, 0] * 65535).astype(np.uint16)).save(g, "JPEG2000", **k)
            mas = "/ColorSpace/DeviceGray/BitsPerComponent 16"
        elif q == "LA":
            Image.fromarray((a * 255).astype(np.uint8), "LA").save(g, "JPEG2000", **k)
            mas = r.choice(["", "/ColorSpace/DeviceGray"])
        elif q == "idx":
            Image.fromarray((a[:, :, 0] * 15).astype(np.uint8), "L").save(g, "JPEG2000", **k)
            mas = f"/BitsPerComponent 8/ColorSpace[/Indexed/DeviceRGB 15 <{r.randbytes(48).hex()}>]"
        else:
            Image.fromarray((a * 255).astype(np.uint8), "RGB").save(g, "JPEG2000", **k)
        if q == "smask":
            g2 = io.BytesIO()
            Image.fromarray((dibujo(16, 16, 1, r)[:, :, 0] * 255).astype(np.uint8), "L").save(g2, "JPEG2000", **k)
            m = d.flujo(f"/Subtype/Image/Width 16/Height 16{r.choice(['', '/ColorSpace/DeviceGray/BitsPerComponent 8'])}/Filter/JPXDecode", g2.getvalue(), False)
            mas = f"/SMask {m}"
        x = d.flujo(f"/Subtype/Image/Width {w}/Height {h}{mas}/Filter/JPXDecode", g.getvalue(), False)
        d.pon(f"{franjas(r)}q {matriz(r)} cm {d.do(x)}Q", f"{q} {mas[:40]}")


def t_mascara_doble(d):
    """Mascaras suaves dentro de formularios, unas sobre otras, con texto, con otra imagen con /SMask y en CMYK."""
    r = d.r
    for i in range(4):
        def masc(cs="/DeviceGray", bc=""):
            v = {"/DeviceGray": 1, "/DeviceRGB": 3, "/DeviceCMYK": 4}[cs]
            op = {1: "g", 3: "rg", 4: "k"}[v]
            c = "".join(f"{ns(*[r.choice([0, .3, .6, 1]) for _ in range(v)])} {op} {r.randint(0, 40)} {r.randint(0, 40)} 45 45 re f " for _ in range(3))
            x = d.form(c, "0 0 90 90", f"/Group<</S/Transparency/CS{cs}/I true>>")
            return f"<</SMask<</S/Luminosity/G {x}{bc}>>>>"
        q = r.choice(["cmyk", "anidada", "imagen", "texto", "dos", "fusion", "Q"])
        fondo = rg(r, True) + "0 0 90 90 re f "
        if q == "cmyk":
            z = d.gs(masc("/DeviceCMYK", r.choice(["", "/BC[0 0 0 0]", "/BC[0 0 0 1]"]))) + rg(r) + "0 0 90 90 re f"
        elif q == "anidada":
            x = d.form(f"/M gs {franjas(r)}", "0 0 90 90", r.choice(["", "/Group<</S/Transparency>>", "/Group<</S/Transparency/I true>>"]), {"ExtGState": {"M": masc()}})
            q += " sin grupo" if b"/Group<</S/Transparency" not in d.objs[int(x.split()[0])] else ""
            z = d.gs(masc()) + d.do(x)
        elif q == "imagen":
            s, _ = imagen(d, 16, 16, 8, "/DeviceGray", empaca(cuantiza(dibujo(16, 16, 1, r), 8), 8))
            x, _ = imagen(d, 16, 16, 8, "/DeviceRGB", empaca(cuantiza(dibujo(16, 16, 3, r), 8), 8), f"/SMask {s}", 3)
            z = d.gs(masc()) + f"q 80 0 0 80 5 5 cm {d.do(x)}Q"
        elif q == "texto":
            ref, co, _ = fuente_simple(d)
            z = d.gs(masc()) + f"BT /{d.res('Font', ref)} 60 Tf {rg(r)}2 30 Td {lit(co(palabra(r, 3)))} Tj ET"
        elif q == "dos":            # la segunda sustituye a la primera
            z = d.gs(masc()) + d.gs(masc()) + rg(r) + "0 0 90 90 re f"
        elif q == "fusion":
            z = d.gs(masc()) + d.gs(f"<</BM/{r.choice(MODOS)}/ca .7>>") + rg(r) + "0 0 90 90 re f"
        else:
            z = f"q {d.gs(masc())}{rg(r)}0 0 45 90 re f Q {rg(r)}50 0 40 90 re f"
        d.pon(fondo + z, q)


def t_grupos_hondos(d):
    """Grupos dentro de grupos, girados, recortados y con mascara."""
    r = d.r
    for i in range(4):
        sin = []

        def g(k):
            c = franjas(r) if r.random() < .3 else ""
            for j in range(2):
                c += f"/E{j} gs {rg(r, r.random() < .5)}{camino(r)}f* "
            rec = {"ExtGState": {f"E{j}": f"<</ca {r.choice([1, .5, .7])}>>" for j in range(2)}}
            if k:
                rec["XObject"] = {"X": g(k - 1)}
                c += f"q .7 {r.choice(['.3 -.3', '0 0'])} .7 {r.randint(5, 25)} 5 cm /E1 gs {camino(r) + 'W* n ' if r.random() < .5 else ''}/X Do Q "
            gr = r.choice(["", "/Group<</S/Transparency>>", "/Group<</S/Transparency/I true/CS/DeviceRGB>>", "/Group<</S/Transparency/CS/DeviceRGB>>"])
            if not gr:
                sin.append(k)
            return d.form(c, r.choice(["0 0 90 90", "5 5 80 80"]), gr, rec)
        c = d.gs(f"<</ca {r.choice([1, .6])}>>") + d.do(g(r.choice([1, 2, 3])))
        d.pon(franjas(r) + c, f"sin grupo: {sin}")


def t_partido(d):
    """Contenido en muchos trozos, cortado por cualquier blanco, con filtros distintos y trozos vacios."""
    r = d.r
    celdas(d, "trozos")
    todo = b"".join(d.cont)
    if b"BI" in todo:
        return
    k = r.randint(2, 9)
    ts, a = [], 0
    for c in sorted(r.sample([i for i in range(len(todo)) if todo[i:i + 1] == b"\n"], min(k, todo.count(b"\n")))) + [len(todo)]:
        ts.append(todo[a:c])
        a = c + 1
    refs = []
    for t in ts + [b""] * r.randint(0, 2):
        f = r.choice(["", "Flate", "A85", "LZW", "RL", "dos"])
        import base64
        dic, z = {"": ("", t), "Flate": ("/Filter/FlateDecode", zlib.compress(t)), "A85": ("/Filter/ASCII85Decode", base64.a85encode(t) + b"~>"),
                  "LZW": ("/Filter/LZWDecode", lzw(t)), "RL": ("/Filter[/RunLengthDecode]", rle(t)),
                  "dos": ("/Filter[/ASCIIHexDecode/FlateDecode]", zlib.compress(t).hex().encode() + b">")}[f]
        refs.append(d.flujo(dic, z, False))
    d.conts = "[" + " ".join(refs) + "]"


def t_tintas(d):
    """Separation /All y /None, DeviceN con /None, y volver a los espacios de siempre."""
    r = d.r
    f = "<</FunctionType 2/Domain[0 1]/C0[0 0 0 0]/C1[0 .8 1 0]/N 1>>"
    f2 = d.flujo("/FunctionType 4/Domain[0 1 0 1]/Range[0 1 0 1 0 1]", "{exch pop dup 1 exch sub exch .5 mul .2}")
    for i in range(4):
        s = franjas(r)
        q = r.choice(["All", "None", "Black", "DeviceN"])
        cs = f"[/Separation/{q}/DeviceCMYK {f}]" if q != "DeviceN" else f"[/DeviceN[/None/Verde]/DeviceRGB {f2}]"
        k = d.res("ColorSpace", cs)
        t = r.choice([1, .5])
        s += f"/{k} cs {t} {'.7 ' if q == 'DeviceN' else ''}scn 5 5 40 80 re f {rg(r)}50 5 35 35 re f {n(r.random())} g 50 45 35 35 re f "
        d.pon(s, f"{q} {t}")


def t_estructura_rara(d):
    """Cosas validas del fichero que casi nadie escribe: revisiones en stream, objetos borrados, generaciones, arboles
    con herencia por niveles, nombres con # en las claves, objetos pegados. Escribe el fichero aqui, no en escribe()."""
    r = d.r
    q = r.choice(["revstream", "borrado", "gen", "arbol", "almohadilla", "pegado", "indirecto", "lineal", "xref-uno", "sin-endobj", "size", "extends"])
    celdas(d, q)
    o = {i: x for i, x in d.objs.items()}
    k = d.k + 1
    o[k] = b(d.recursos())
    cont = b"".join(d.cont)
    o[k + 1] = b"<</Length %d>>stream\n" % len(cont) + cont + b"\nendstream"
    o[1] = b"<</Type/Catalog/Pages 2 0 R>>"
    o[2] = b"<</Type/Pages/Kids[3 0 R]/Count 1>>"
    o[3] = b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Resources %d 0 R/Contents %d 0 R>>" % (k, k + 1)
    malo = b"<</Length 27>>stream\n1 0 0 rg 0 0 200 200 re f  \nendstream"
    gen = {}
    rev = {}
    if q in ("revstream", "borrado"):
        rev = {k + 1: o[k + 1]}
        o[k + 1] = malo
    elif q == "gen":
        gen = {i: r.choice([0, 1, 3, 65534]) for i in o}
        for i in o:
            if b"stream\n" in o[i]:
                c, z = o[i].split(b"stream\n", 1)
                o[i] = re.sub(rb"(\d+) 0 R", lambda m: b"%s %d R" % (m[1], gen.get(int(m[1]), 0)), c) + b"stream\n" + z
            else:
                o[i] = re.sub(rb"(\d+) 0 R", lambda m: b"%s %d R" % (m[1], gen.get(int(m[1]), 0)), o[i])
    elif q == "arbol":
        o[2] = b"<</Type/Pages/Kids[4 0 R 6 0 R]/Count 3/MediaBox[0 0 100 100]/Rotate 90>>"
        o[4] = b"<</Type/Pages/Parent 2 0 R/Kids[5 0 R]/Count 1/MediaBox[0 0 200 200]/Resources %d 0 R>>" % k
        o[5] = b"<</Type/Pages/Parent 4 0 R/Kids[3 0 R]/Count 1/Rotate 0>>"
        o[6] = b"<</Type/Page/Parent 2 0 R>>"
        o[3] = b"<</Type/Page/Parent 5 0 R/Contents %d 0 R>>" % (k + 1)
    elif q == "almohadilla":
        o[3] = o[3].replace(b"/MediaBox", b"/Med#69aBox").replace(b"/Type/Page", b"/Typ#65/P#61ge").replace(b"/Contents", b"/#43ontents")
        o[k + 1] = o[k + 1].replace(b"/Length", b"/L#65ngth", 1)
    elif q == "indirecto":
        o[k + 2] = b"[%d 0 R]" % (k + 1)
        o[k + 3] = b"[0 0 %d 0 R 200]" % (k + 4)
        o[k + 4] = b"200"
        o[k + 5] = b"%d" % len(cont)
        o[k + 1] = b"<</Length %d 0 R>>stream\r\n" % (k + 5) + cont + b"\r\nendstream"
        o[3] = b"<</Type/Page/Parent 2 0 R/MediaBox %d 0 R/Resources %d 0 R/Contents %d 0 R>>" % (k + 3, k, k + 2)
    out, off = b"%PDF-1.5\n", {}
    tam = max(o) + 1
    if q in ("lineal",):           # la parte principal de la xref, detras; el trailer, delante, como en los linealizados
        pass
    ext = {}
    if q == "extends":             # dos object streams, el segundo cuelga del primero
        ids = [i for i in o if b"stream\n" not in o[i]]
        for parte, padre in ((ids[::2], 0), (ids[1::2], 1)):
            cab, cue = b"", b""
            for j, i in enumerate(parte):
                cab += b"%d %d\n" % (i, len(cue))
                cue += o.pop(i) + b" "
                ext[i] = (tam, j)
            cab = b"% cabecera\n" * 0 + cab
            o[tam] = b"<</Type/ObjStm/N %d/First %d%s/Length %d>>stream\n" % (len(parte), len(cab), b"/Extends %d 0 R" % (tam - 1) if padre else b"", len(cab + cue)) + cab + cue + b"\nendstream"
            tam += 1
    for i, x in o.items():
        off[i] = len(out)
        g = gen.get(i, 0)
        if q == "pegado":
            out += b"%d %d obj" % (i, g) + x + b"endobj" + r.choice([b" ", b"\n", b"%nada\n"])
        else:
            out += b"%d %d obj\n" % (i, g) + x + (b"\n" if q == "sin-endobj" and b"stream\n" in x else b"\nendobj\n")

    def tabla(cuales, mas, libres=()):
        t = b"xref\n"
        for i in sorted(set(cuales) | set(libres)):
            t += b"%d 1\n" % i + (b"0000000000 %05d f \n" % (65535 if i == 0 else 1) if i in libres else b"%010d %05d n \n" % (off[i], gen.get(i, 0)))
        return t + b"trailer\n<</Size %d/Root 1 %d R%s>>\n" % (tam, gen.get(1, 0), mas)

    def xstm(num, cuales, mas):
        fil = b"".join(b"\1" + struct.pack(">IB", off[i] if i != num else len(out), 0) if i not in ext else b"\2" + struct.pack(">IB", *ext[i]) for i in sorted(cuales))
        return b"%d 0 obj\n<</Type/XRef/Size %d/W[1 4 1]/Index[%s]/Root 1 0 R%s/Length %d>>stream\n" % (
            num, num + 1, b" ".join(b"%d 1" % i for i in sorted(cuales)), mas, len(fil)) + fil + b"\nendstream\nendobj\n"
    x = len(out)
    if q in ("revstream", "extends"):
        out += xstm(tam, [*off, *ext, tam], b"")
        off[tam] = x
    elif q == "xref-uno":          # la seccion dice empezar en 1, pero la primera entrada es la 0
        out += b"xref\n1 %d\n0000000000 65535 f \n" % (tam) + b"".join(b"%010d 00000 n \n" % off[i] if i in off else b"0000000000 00000 f \n" for i in range(1, tam))
        out += b"trailer\n<</Size %d/Root 1 0 R>>\n" % tam
    else:
        out += tabla(off, b"", (0,))
        if q == "size":
            out = out.replace(b"/Size %d" % tam, b"/Size 3")
    out += b"startxref\n%d\n%%%%EOF\n" % x
    for i, y in rev.items():
        num = i
        if q == "borrado":         # el contenido viejo se borra y la pagina apunta a otro
            off[tam] = len(out)
            out += b"%d 0 obj\n" % tam + y + b"\nendobj\n"
            off[3] = len(out)
            out += b"3 0 obj\n" + o[3].replace(b"/Contents %d 0 R" % (k + 1), b"/Contents[%d 0 R %d 0 R]" % (k + 1, tam)) + b"\nendobj\n"
            tam += 1
            x2 = len(out)
            out += tabla([3, tam - 1], b"/Prev %d" % x, (0, num))
        else:
            off[num] = len(out)
            out += b"%d 0 obj\n" % num + y + b"\nendobj\n"
            x2 = len(out)
            out += xstm(tam + 1, [num, tam + 1], b"/Prev %d" % x)
        out += b"startxref\n%d\n%%%%EOF\n" % x2
    d.hecho = out


def t_anotaciones_giro(d):
    """Anotaciones en paginas giradas y recortadas; campos de formulario con sus estados."""
    r = d.r
    g = r.choice([0, 90, 180, 270])
    d.media = f"/MediaBox[0 0 200 200]/Rotate {g}" + r.choice(["", "/CropBox[0 0 200 200]"])
    campos = []
    for i in range(4):
        X, Y = 5 + 100 * (i % 2), 105 - 100 * (i // 2)
        q = r.choice(["boton", "texto", "sello", "padre", "sin-as"])
        ap = d.form(f"{rg(r)}{camino(r)}f*", "0 0 90 90", r.choice(["", "/Matrix[0 1 -1 0 90 0]"]))
        ot = d.form(f"{rg(r)}20 20 30 30 re f", "0 0 90 90")
        re_ = f"/Rect[{X} {Y} {X + 80} {Y + 60}]"
        if q == "boton":
            a = f"/Subtype/Widget/FT/Btn/T(b{i})/V/Uno/AS/{r.choice(['Uno', 'Off'])}/AP<</N<</Uno {ap}/Off {ot}>>>>/F 4"
        elif q == "texto":
            a = f"/Subtype/Widget/FT/Tx/T(t{i})/V(hola)/DA(/Helv 12 Tf 0 g)/AP<</N {ap}>>/F 4"
        elif q == "padre":
            pa = d.obj(f"<</FT/Btn/T(p{i})/V/Uno>>")
            a = f"/Subtype/Widget/Parent {pa}/AS/Uno/AP<</N<</Uno {ap}>>>>/F 4"
        elif q == "sin-as":
            a = f"/Subtype/Stamp/AP<</N {ap}/D<</Uno {ot}>>>>"
        else:
            a = f"/Subtype/Stamp/F {r.choice([4, 0, 20])}/AP<</N {ap}>>"
        x = d.obj(f"<</Type/Annot{re_}{a}>>")
        d.annots.append(x)
        if "Widget" in a:
            campos.append(x)
        d.pon(f"{rg(r, True)}0 0 90 90 re f", f"{q} R{g}")
    d.cat = f"/AcroForm<</Fields[{' '.join(campos)}]/DR<<>>>>"


TEMAS = {k[2:]: v for k, v in list(globals().items()) if k.startswith("t_")}


# ------------------------------------------------------------------ comparar
def hace(tema, semilla, i):
    d = Doc(random.Random(f"sencillos:{semilla}:{tema}:{i}"))
    TEMAS[tema](d)
    if d.r.random() < .3 and tema not in ("estructura", "estructura_rara", "cifrado", "longitud", "cajas"):
        d.pasos["objstm"] = 1
    z = d.bytes()
    f = os.path.join(SAL, f"{tema}_{semilla}_{i}.pdf")
    with open(f, "wb") as g:
        g.write(z)
    return f, d.etq, d.espera


def juez(f):
    import pypdfium2 as pdfium
    d = pdfium.PdfDocument(f)
    d.init_forms()
    w, h = d[0].get_size()
    a = d[0].render(scale=LADO / max(w, h), may_draw_forms=True).to_numpy()[:, :, :3][:, :, ::-1].astype(int)
    d.close()
    return a


def bloques(a):
    h, w = a.shape[0] // 8 * 8, a.shape[1] // 8 * 8
    return a[:h, :w].reshape(h // 8, 8, w // 8, 8, 3).mean(axis=(1, 3))


def nuestro(f, limite=60):
    exe = os.environ.get("EXE", p.EXE)
    try:
        rc, sal, a = p.dibuja(f, LADO, exe, os.path.basename(f)[:-4], limite)
    except subprocess.TimeoutExpired:
        return None, "cuelgue"
    return a, "" if a is not None else f"rc {rc}: {sal[-110:].strip()}"


def jpeg_a_mano(alto, comps, *bits):
    """JPEG de 8 pixeles de ancho y sin tablas de verdad: los codigos DC son la categoria en cuatro bits, y el unico AC, el 0, acaba el bloque."""
    s = "".join(bits)
    s += "1" * (-len(s) % 8)
    z = int(s, 2).to_bytes(len(s) // 8, "big").replace(b"\xff", b"\xff\0")
    seg = lambda m, x: b"\xff" + bytes([m]) + struct.pack(">H", len(x) + 2) + x
    c = range(1, comps + 1)
    return (b"\xff\xd8" + seg(0xDB, b"\0" + b"\1" * 64) + seg(0xC0, struct.pack(">BHHB", 8, alto, 8, comps) + b"".join(bytes([i, 0x11, 0]) for i in c))
            + seg(0xC4, bytes([0, 0, 0, 0, 12] + [0] * 12) + bytes(range(12))) + seg(0xC4, bytes([0x10, 1] + [0] * 15) + b"\0")
            + seg(0xDA, bytes([comps]) + b"".join(bytes([i, 0]) for i in c) + b"\0\x3f\0") + z + b"\xff\xd9")


def turnos(d, largo):
    """Primero, un tramo de mas de 1 MB con las fuentes 1 y 2; luego un Do, y otro de varios MB en el que la 3 sale al principio y
    detras de otro Do. Los trozos se miran a la vez: la 3 no puede salir con la 2. Sin largo, lo mismo sin nada entre medias."""
    t = truetype(((3, 1, 4),))
    fd = descriptor(d, 32, "FontFile2", t, f"/Length1 {len(t)}")
    fu = {f"F{k}": d.obj(f"<</Type/Font/Subtype/TrueType/BaseFont/X{k}/FirstChar 65/LastChar 90/Widths[{'700 ' * 26}]"
                         f"/Encoding<</BaseEncoding/WinAnsiEncoding/Differences[65/{x}]>>/FontDescriptor {fd}>>") for k, x in ((1, "A"), (2, "B"), (3, "L"))}
    nada = d.form("")
    x = lambda n: "0 0 1 rg 95 95 .5 .5 re f\n" * (n * largo)
    letra = lambda k, y: f"0 g BT /F{k} 20 Tf {5 + 25 * k} {y} Td (A) Tj ET\n"
    c = (letra(1, 5) + letra(2, 5) + x(60000) + "/N Do\n" + letra(3, 30) + x(11000) + letra(1, 30) + x(25000) + "/N Do\n" + x(3000) + letra(3, 60)
         + x(200000))
    return d.do(d.form(c, rec={"Font": fu, "XObject": {"N": nada}}))


def jpx_indices(d, dentro, jpx):
    """Rayas de cuatro colores, de 800 x 800, en JPEG 2000 o tal cual: entre dos numeros de color no hay medias."""
    from PIL import Image
    y, x = np.mgrid[:800, :800]
    a = np.where((x // 40 + y // 56) % 2, np.where(y % 80 < 40, 200, 60), np.where(x % 90 < 45, 0, 130)).astype(np.uint8)
    pal = np.zeros((256, 3), np.uint8)
    pal[:, 1] = 255                      # verde, el que no tiene que salir
    pal[[0, 60, 130, 200]] = [[255, 0, 0], [0, 0, 255], [0, 0, 0], [255, 0, 255]]
    cs = "/ColorSpace[/Indexed/DeviceRGB 255<" + pal.tobytes().hex() + ">]"
    z, k = zlib.compress(a.tobytes()), "/Filter/FlateDecode"
    if jpx:
        g = io.BytesIO()
        Image.fromarray(a).save(g, "JPEG2000", no_jp2=True)
        z, k = g.getvalue(), "/Filter/JPXDecode"
        if dentro:
            caja = lambda t, x: struct.pack(">I", len(x) + 8) + t + x
            z = (caja(b"jP  ", b"\r\n\x87\n") + caja(b"ftyp", b"jp2 \0\0\0\0jp2 ")
                 + caja(b"jp2h", caja(b"ihdr", struct.pack(">IIHBBBB", 800, 800, 1, 7, 7, 0, 0)) + caja(b"colr", b"\1\0\0" + struct.pack(">I", 16))
                        + caja(b"pclr", struct.pack(">HB", 256, 3) + b"\7\7\7" + pal.tobytes()) + caja(b"cmap", b"\0\0\1\0\0\0\1\1\0\0\1\2"))
                 + caja(b"jp2c", z))
            cs = ""
    return "q 81.337 0 0 83.119 3.1717 4.2323 cm %s Q" % d.do(d.flujo(f"/Subtype/Image/Width 800/Height 800/BitsPerComponent 8{cs}{k}", z, False))


def jpx_cinco(d, n, jpx):
    """Cinco componentes en un JPEG 2000 que trae una paleta sin cmap (no se usa), o los que pide el espacio, tal cual. Se monta con
    cinco de uno: con los paquetes por componentes (CPRL), sus datos van uno detras de otro."""
    from PIL import Image
    y, x = np.mgrid[:64, :64]
    a = [np.where(k, 210, 40).astype(np.uint8) for k in (x // 16 % 2, y // 16 % 2, (x + y) // 32 % 2, x // 32 % 2, y // 32 % 2)]
    f = "" if n == 3 else d.flujo("/FunctionType 4/Domain[0 1 0 1 0 1 0 1 0 1]/Range[0 1 0 1 0 1]", "{3 1 roll pop pop}")
    cs = "/DeviceRGB" if n == 3 else f"[/DeviceN[/A/B/C/D/E]/DeviceRGB {f}]"
    mas = f"/Subtype/Image/Width 64/Height 64/BitsPerComponent 8/ColorSpace{cs}"
    if not jpx:
        return "q 88 0 0 88 1 1 cm %s Q" % d.do(d.flujo(mas, np.dstack(a[:n]).tobytes(), False))
    datos = b""
    for c in a:
        g = io.BytesIO()
        Image.fromarray(c).save(g, "JPEG2000", no_jp2=True, irreversible=False)
        z = g.getvalue()
        t = z.index(b"\xff\x90")
        datos += z[t + 14:-2]
    siz, cod = z.index(b"\xff\x51"), z.index(b"\xff\x52")
    assert z[siz + 38:siz + 40] == b"\0\1" and z[t + 12:t + 14] == b"\xff\x93" and z[cod + 6:cod + 8] == b"\0\1"
    cab = bytearray(z[:t])
    cab[cod + 5] = 4
    cab[siz + 38:siz + 43] = b"\0\5" + z[siz + 40:siz + 43] * 5
    cab[siz + 2:siz + 4] = struct.pack(">H", 38 + 15)
    z = bytes(cab) + z[t:t + 6] + struct.pack(">I", len(datos) + 14) + z[t + 10:t + 14] + datos + b"\xff\xd9"
    caja = lambda t, x: struct.pack(">I", len(x) + 8) + t + x
    z = (caja(b"jP  ", b"\r\n\x87\n") + caja(b"ftyp", b"jp2 \0\0\0\0jp2 ")
         + caja(b"jp2h", caja(b"ihdr", struct.pack(">IIHBBBB", 64, 64, 5, 7, 7, 0, 0)) + caja(b"colr", b"\1\0\0" + struct.pack(">I", 16))
                + caja(b"pclr", struct.pack(">HB", 2, 3) + b"\7\7\7" + b"\0\0\0\xff\xff\xff")) + caja(b"jp2c", z))
    return "q 88 0 0 88 1 1 cm %s Q" % d.do(d.flujo(mas + "/Filter/JPXDecode", z, False))


def jpx_poc(d, jpx):
    """JPEG 2000 en dos trozos de tesela, cada uno con su cambio de progresion y otro en la cabecera general: valen los dos de la tesela."""
    from PIL import Image
    y, x = np.mgrid[:64, :64]
    a = ((x * 5 + y * 3) % 256 // 2 + (x // 9 + y // 7) % 2 * 100).astype(np.uint8)
    z, k = a.tobytes(), ""
    if jpx:
        g = io.BytesIO()
        Image.fromarray(a).save(g, "JPEG2000", no_jp2=True, irreversible=False, num_resolutions=3, plt=True)
        z, k = g.getvalue(), "/Filter/JPXDecode"
        i, j = z.index(b"\xff\x90\0\x0a"), z.index(b"\xff\x93")
        largos, u = [], 0
        t = z.index(b"\xff\x58", i)                 # PLT: lo que ocupa cada paquete, de siete en siete bits
        for b in z[t + 5:t + 2 + int.from_bytes(z[t + 2:t + 4], "big")]:
            u = u << 7 | b & 127
            if b < 128:
                largos.append(u)
                u = 0
        paq = z[j + 2:-2]
        assert len(largos) == 3 and sum(largos) == len(paq)
        poc = lambda r0, r1: b"\xff\x5f" + struct.pack(">HBBHBBB", 9, r0, 0, 1, r1, 1, 0)
        trozo = lambda n, c, q: b"\xff\x90" + struct.pack(">HHIBB", 10, 0, 14 + len(c) + len(q), n, 2) + c + b"\xff\x93" + q
        z = z[:i] + poc(0, 3) + trozo(0, poc(0, 1), paq[:largos[0]]) + trozo(1, poc(1, 3), paq[largos[0]:]) + b"\xff\xd9"
    return "q 88 0 0 88 1 1 cm " + d.do(d.flujo("/Subtype/Image/Width 64/Height 64/BitsPerComponent 8/ColorSpace/DeviceGray" + k, z, False)) + "Q"


def fax_bordes(d, fax):
    """CCITT con carreras que empiezan y acaban en cualquier bit, en filas que no acaban en octeto."""
    from PIL import Image
    r = np.random.default_rng(5)
    a = np.zeros((61, 61), bool)                    # negro
    for y in range(61):
        x = 0
        while x < 61:
            u, v = r.integers(0, 20, 2)
            a[y, x + u:x + u + v] = True
            x += u + v + 1
    if fax:
        g = io.BytesIO()
        Image.fromarray(~a).save(g, "TIFF", compression="group4", tiffinfo={278: 61})
        t = Image.open(g)
        z = g.getvalue()[t.tag_v2[273][0]:][:t.tag_v2[279][0]]
        k = f"/Filter/CCITTFaxDecode/DecodeParms<</K -1/Columns 61/Rows 61{'/BlackIs1 true' if t.tag_v2[262] == 1 else ''}>>"
    else:
        z, k = np.packbits(~a, 1).tobytes(), ""
    return "q 88 0 0 88 1 1 cm " + d.do(d.flujo("/Subtype/Image/Width 61/Height 61/BitsPerComponent 1/ColorSpace/DeviceGray" + k, z, False)) + "Q"


def tras_jpx(d, mas):
    """Un JPEG 2000 con opacidad que el PDF no pide, y detras una imagen que ocupa mas de 1 MB."""
    from PIL import Image
    g = io.BytesIO()
    Image.fromarray(np.dstack([np.full((64, 64, 3), 90, np.uint8), np.tile(np.arange(64, dtype=np.uint8) * 4, (64, 1))])).save(g, "JPEG2000")
    q = d.do(d.flujo("/Subtype/Image/Width 64/Height 64/BitsPerComponent 8/ColorSpace/DeviceRGB/Filter/JPXDecode", g.getvalue(), False))
    a = np.random.default_rng(5).integers(0, 190, (900, 900, 3), np.uint8)
    a[:450, :, 0] = 255
    x = d.do(d.flujo("/Subtype/Image/Width 900/Height 900/BitsPerComponent 8/ColorSpace/DeviceRGB/Filter/FlateDecode" + mas, zlib.compress(a.tobytes()), False))
    return f"q 88 0 0 88 1 1 cm {q} {x} Q"


def imagen_fuera(d, forma):
    x = d.do(d.flujo("/Subtype/Image/Width 2/Height 2/BitsPerComponent 8/ColorSpace/DeviceRGB", bytes(range(20, 212, 16)), False))
    c = f"0 .5 0 rg 5 5 60 60 re f q 40 0 0 40 20 20 cm {x} Q"
    if not forma:
        return f"q 1 0 0 1 10 10 cm {c} Q"
    f = d.do(d.form(c, caja="-9999 -9999 9999 9999", rec={"XObject": d.rec["XObject"]}))
    return f"q 1 0 0 1 3000 0 cm {f} Q q 1 0 0 1 0 3000 cm {f} Q q 1 0 0 1 10 10 cm {f} Q"


def mala(d):
    return d.obj("<</Type/Font/Subtype/Type0/BaseFont/X/Encoding/Nada-H/DescendantFonts[<</Subtype/CIDFontType2/BaseFont/X>>]>>")


def menudencias(x):
    """Mas de 2 MB de cuadritos, con x cerca del principio."""
    c = [f"{k % 7 / 7:.2f} {k % 11 / 11:.2f} .5 rg {k % 89} {k // 89 % 89} .8 .8 re f\n" for k in range(80000)]
    return "".join(c[:9000]) + x + "".join(c[9000:])


def bordes(d, que, largo):
    """Cuadros con «B» bajo Multiply o una mascara suave, solos o en medio de mas de 1 MB: relleno y borde son un solo objeto."""
    fuera = "1 0 0 rg 300 300 1 1 re f 0 0 1 rg 300 300 1 1 re f\n" * (20000 if largo else 0)
    m = "<</BM/Multiply>>"
    if que != "fusion":
        m = "<</SMask<</S/Luminosity/G " + d.form(".5 g -200 -200 600 600 re f", "-200 -200 600 600", "/Group<</S/Transparency/CS/DeviceGray>>") + ">>>>"
    return d.do(d.form("/M gs .6 .8 1 RG 8 w\n" + fuera + "1 1 0 rg\n" + "".join(f"{x} {y} 24 24 re {o}\n" for x in (10, 55) for y, o in ((10, "B"), (55, "b"))) + fuera,
                       rec={"ExtGState": {"M": m}}))


def marcas(d, largo):
    """1500 marcas abiertas al principio de mucho dibujo menudo y cerradas al final; detras, una capa apagada."""
    si, no = (d.obj("<</Type/OCG/Name(x)>>") for _ in range(2))
    d.cat = f"/OCProperties<</OCGs[{si} {no}]/D<</OFF[{no}]>>>>"
    return d.do(d.form("0 1 0 rg 0 0 90 90 re f\n" + "/P <</MCID 1>> BDC\n" * 1500 + "0 1 0 rg 9 9 1 1 re f 0 .99 0 rg 9 9 1 1 re f\n" * (400000 if largo else 9)
                       + "EMC\n" * 1500 + "/OC /C BDC 1 0 0 rg 0 0 90 90 re f EMC", rec={"Properties": {"C": no}}, comprime=True))


def bloque_dc(dif):
    """Un bloque liso que se aparta dif niveles del anterior de su componente."""
    v = 8 * dif
    k = abs(v).bit_length()
    return f"{k:04b}" + (f"{v if v > 0 else v + (1 << k) - 1:0{k}b}" if k else "") + "0"


def casos_web():
    """Lo que ha salido en los PDF corrientes de la web."""
    V = (0, 255, 0)
    verde, sello = "0 1 0 rg 0 0 90 90 re f ", "q 88 0 0 88 1 1 cm {}Q "
    f1 = "<</FunctionType 2/Domain[0 1]/C0[1 1 1]/C1[0 1 0]/N 1>>"

    def img(d, dic, z):
        return sello.format(d.do(d.flujo("/Subtype/Image" + dic, z, False)))

    def sombra(d, m):
        return f"q {m} cm /{d.res('Shading', f'<</ShadingType 2/ColorSpace/DeviceRGB/Coords[0 0 1 0]/Function {f1}>>')} sh Q {verde}"

    def tras(d, z, f):                 # el fichero, retocado
        def cambia(x):
            y = f(x)
            assert y != x
            return y
        d.cambia = cambia
        return z

    def cifrado(d):
        d.pasos["cifra"] = "RC4-40"
        return tras(d, verde, lambda x: re.sub(rb"/P (-\d+)", lambda m: b"/P %d" % (int(m[1]) + (1 << 32)), x))

    def jpx(d, dec):
        from PIL import Image
        g = io.BytesIO()
        Image.new("L", (32, 32), 0 if dec else 255).save(g, "JPEG2000")
        # Dos colores distintos del papel: una imagen omitida tampoco pasa.
        tinta = "<</FunctionType 2/Domain[0 1]/C0[1 0 0]/C1[0 1 0]/N 1>>"
        return img(d, f"/Width 32/Height 32/BitsPerComponent 8/Filter/JPXDecode/ColorSpace[/Separation/X/DeviceRGB {tinta}]{dec}", g.getvalue())

    def mueve(d, sigue=False, cuanto=b""):    # unas instrucciones que corren la letra un cuarto de eme, como las de las fuentes que se montan asi
        from fontTools.ttLib import newTable
        from fontTools.ttLib.tables.ttProgram import Program
        f = abre()
        gs, cm = f["glyf"], f.getBestCmap()
        f["fpgm"] = newTable("fpgm")
        f["fpgm"].program = Program()
        f["fpgm"].program.fromBytecode(b"\xb0\0\x2c" + b"\x18" * 12500 + b"\x2d")
        m = f["maxp"]
        m.maxFunctionDefs, m.maxStackElements, m.maxZones, m.maxSizeOfInstructions = 1, 400, 2, 600
        x = gs[cm[76]]
        x.expand(gs)
        k = len(x.coordinates)
        x.program = Program()
        if sigue:                 # SHPIX mueve solo el punto 0, y SHP[0] corre los demas lo que se haya movido rp2, que es el 0; rp1 es el 1, quieto
            x.program.fromBytecode(b"\1\x40" + bytes([k + 3, *range(1, k), k - 1, 0, 1, 0]) + bytes([0xB8, 4, 0, 0x38, 0x11, 0x12, 0x17, 0x32]))
        else:
            x.program.fromBytecode(b"\1\x40" + bytes([k, *range(k)]) + bytes([0xB0, k, 0x17, 0xB8, 4, 0, *cuanto, 0x38]))
        g = io.BytesIO()
        f.save(g)
        fd = descriptor(d, 32, "FontFile2", g.getvalue(), f"/Length1 {len(g.getvalue())}")
        q = d.obj(f"<</Type/Font/Subtype/TrueType/BaseFont/X/FirstChar 65/LastChar 90/Widths[{'700 ' * 26}]/Encoding/WinAnsiEncoding/FontDescriptor {fd}>>")
        return f"BT /{d.res('Font', q)} 40 Tf 29.4 30 Td (L) Tj ET"

    def fax_tras_jpeg(d, estampa):  # el JPEG dice 256 x 256 y el fax, que es lo que sale, una fila de 8
        from PIL import Image
        g = io.BytesIO()
        Image.new("RGB", (256, 256), (200, 0, 0)).save(g, "JPEG")
        x = "/Filter[/DCTDecode/CCITTFaxDecode]/DecodeParms[null<</K -1/Columns 8/Rows 1>>]"
        if estampa:
            return verde + img(d, "/Width 8/Height 1/BitsPerComponent 1/ImageMask true" + x, g.getvalue())
        return verde + img(d, rgb + "/SMask " + d.flujo("/Subtype/Image/Width 8/Height 1/BitsPerComponent 1/ColorSpace/DeviceGray/Decode[1 0]" + x, g.getvalue(), False), b"\xff\0\0")

    def cuentas(d, si):
        fd = descriptor(d, 32, "FontFile3", cff(cuentas=si), "/Subtype/Type1C")
        q = d.obj(f"<</Type/Font/Subtype/Type1/BaseFont/X/FirstChar 65/LastChar 90/Widths[{'700 ' * 26}]/Encoding/WinAnsiEncoding/FontDescriptor {fd}>>")
        return f"BT /{d.res('Font', q)} 40 Tf 2 30 Td (ABC) Tj ET"

    def jpx4(d):                    # uno de 8 bits hecho pasar por uno de 4: lo que se guarda es la distancia al gris medio
        from PIL import Image
        g = io.BytesIO()
        Image.new("L", (32, 32), 120 + 5).save(g, "JPEG2000", irreversible=False)
        z = bytearray(g.getvalue())
        k = z.index(b"ihdr") + 14
        assert z[k] == 7
        z[k] = 3
        k = z.index(b"\xff\x51") + 40
        assert z[k] == 7
        z[k] = 3
        return img(d, "/Width 32/Height 32/BitsPerComponent 4/Filter/JPXDecode/Decode[0 15]/ColorSpace[/Indexed/DeviceRGB 15<" + "ff0000" * 5 + "00ff00" + "0000ff" * 10 + ">]", bytes(z))

    def suave(d, mas):
        m = d.form("1 g 0 0 90 90 re f", mas="/Group<</S/Transparency/CS/DeviceGray>>")
        e = d.res("ExtGState", "<<" + mas.replace("@", f"/SMask<</S/Luminosity/G {m}").replace("#", mala(d)) + ">>")
        return f"q /{e} gs {verde}Q "

    def gira_fdef(d, n):            # fpgm: define lo mismo una y otra vez, con n instrucciones dentro, y salta al principio
        from fontTools.ttLib import TTFont, newTable
        from fontTools.ttLib.tables.ttProgram import Program
        f = TTFont(io.BytesIO(truetype(((3, 0, 0),), False)))
        z = b"\xb0\0\x2c" + b"\x18" * n + b"\x2d"
        z += b"\xb8" + struct.pack(">h", -len(z) - 3) + b"\x1c"
        f["fpgm"] = newTable("fpgm")
        f["fpgm"].program = Program()
        f["fpgm"].program.fromBytecode(z)
        f["maxp"].maxFunctionDefs, f["maxp"].maxStackElements = 1, 400
        g = io.BytesIO()
        f.save(g)
        return simb(d, "", g.getvalue())

    def enorme_girada(d):           # mas de 16 millones de pixeles, de lado, detras de una en grises
        z = zlib.compress(bytes((200, 40, 10)) * 4200 * 4200, 9)
        x = d.do(d.flujo("/Subtype/Image/Width 4200/Height 4200/BitsPerComponent 8/ColorSpace/DeviceRGB/Filter/FlateDecode", z, False))
        return img(d, "/Width 1/Height 1/BitsPerComponent 8/ColorSpace/DeviceGray", b"\x80") + f"q 0 88 -88 0 89 1 cm {x}Q "

    def simb(d, enc, t=None):
        t = t or truetype(((3, 0, 0),), False)
        fd = descriptor(d, 4, "FontFile2", t, f"/Length1 {len(t)}")
        q = d.obj(f"<</Type/Font/Subtype/TrueType/BaseFont/X/FirstChar 65/LastChar 90/Widths[{'700 ' * 26}]{enc}/FontDescriptor {fd}>>")
        return f"BT /{d.res('Font', q)} 40 Tf 2 30 Td (ABC) Tj ET"

    def gotica(d, cid):
        w = "740 580 780"
        fd = descriptor(d, 32)
        if cid:
            h = d.obj(f"<</Type/Font/Subtype/CIDFontType2/BaseFont/CenturyGothic/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/FontDescriptor {fd}/DW 1000/W[36[{w}]]>>")
            q, t = d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/CenturyGothic/Encoding/Identity-H/DescendantFonts[{h}]>>"), "<002400250026>"
        else:
            q, t = d.obj(f"<</Type/Font/Subtype/TrueType/BaseFont/CenturyGothic/Encoding/WinAnsiEncoding/FirstChar 65/LastChar 67/Widths[{w}]/FontDescriptor {fd}>>"), "(ABC)"
        return f"BT /{d.res('Font', q)} 30 Tf 2 30 Td {t} Tj ET"

    def china(d, suelta):
        if suelta:
            q = d.obj(f"<</Type/Font/Subtype/TrueType/BaseFont/#CB#CE#CC#E5/Encoding/WinAnsiEncoding/FirstChar 0/LastChar 255/Widths[{'500 ' * 256}]>>")
        else:
            h = d.obj("<</Type/Font/Subtype/CIDFontType2/BaseFont/SimSun/CIDSystemInfo<</Registry(Adobe)/Ordering(GB1)/Supplement 2>>/DW 1000/W[814 939 500 7712 7716 500]>>")
            q = d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/SimSun/Encoding/GBK-EUC-H/DescendantFonts[{h}]>>")
        return f"BT /{d.res('Font', q)} 20 Tf 2 30 Td <{'中文 a'.encode('gbk').hex()}> Tj ET"
    gris = lambda d, cs: d.flujo(f"/Subtype/Image/Width 1/Height 1/BitsPerComponent 8/ColorSpace {cs}", b"\0\0\0", False)
    rgb = "/Width 1/Height 1/BitsPerComponent 8/ColorSpace/DeviceRGB"
    casos = [
        ("sombreado sin alto", lambda d: sombra(d, "90 0 0 0 0 40"), V),
        ("sombreado sin ancho", lambda d: sombra(d, "0 0 0 90 40 0"), V),
        ("imagen que no se sabe leer: la pagina sigue", lambda d: img(d, "/Width 1/Height 1/BitsPerComponent 8/ColorSpace/Nada", b"\0") + verde, V),
        ("fuente que no se sabe leer: la pagina sigue",
         lambda d: f"BT /{d.res('Font', d.obj('<</Type/Font/Subtype/Type0/BaseFont/X/Encoding/Nada-H/DescendantFonts[<</Subtype/CIDFontType2/BaseFont/X>>]>>'))} 20 Tf <0001> Tj ET " + verde, V),
        ("patron que no esta: la pagina sigue", lambda d: "/Pattern cs /Nada scn 0 0 90 90 re f " + verde, V),
        ("/SMask /None", lambda d: img(d, rgb + "/SMask/None", b"\0\xff\0"), V),
        ("/SMask que no vale", lambda d: img(d, rgb + "/SMask " + gris(d, "/Nada"), b"\0\xff\0"), V),
        ("diccionario con una pieza suelta", lambda d: img(d, "/Name/Foto de casa" + rgb, b"\0\xff\0"), V),
        ("imagen en linea con las claves dos veces", lambda d: sello.format("BI /W 1 /Width 7 /H 1 /Height 2 /BPC 8 /BitsPerComponent 1 /CS/RGB /ColorSpace/G /F/AHx /Filter/A85 /D[0 1 0 1 0 1] /Decode[1 0 1 0 1 0] ID 00ff00> EI "), V),
        ("JPEG de dos componentes", lambda d: img(d, "/Width 8/Height 8/BitsPerComponent 8/Filter/DCTDecode/ColorSpace " + d.obj(
            "[/DeviceN[/A/B]/DeviceRGB " + d.flujo("/FunctionType 4/Domain[0 1 0 1]/Range[0 1 0 1 0 1]", "{0}", False) + "]"), jpeg_a_mano(8, 2, bloque_dc(-128), bloque_dc(127))), V),
        ("JPEG con un codigo malo: lo de detras, si", lambda d: img(d, "/Width 8/Height 24/BitsPerComponent 8/ColorSpace/DeviceGray/Filter/DCTDecode",
                                                                   jpeg_a_mano(24, 1, "1110" + "0" * 14, bloque_dc(-100), bloque_dc(0))), (28, 28, 28)),
        ("JPEG 2000 ignora /Decode en una imagen", lambda d: jpx(d, "/Decode[1 0]"), (255, 0, 0)),
        ("JPEG 2000 sin /Decode", lambda d: jpx(d, ""), V),
        ("cifrado con /P sin signo", cifrado, V),
        ("/Count sin sentido", lambda d: tras(d, verde, lambda x: x.replace(b"/Count 1", b"/Count 99999999999")), V),
        ("/Root a lo que no es", lambda d: tras(d, verde, lambda x: x.replace(b"/Root 1 0 R", b"/Root 2 0 R")), V),
        ("sin catalogo ni tabla", lambda d: tras(d, verde, lambda x: re.sub(rb"\b[12] 0 obj", b"", x[:x.rindex(b"xref", 0, x.rindex(b"startxref"))])), V),
        ("/Contents con trozos que no estan", lambda d: tras(d, verde, lambda x: re.sub(rb"/Contents (\d+ 0 R)", rb"/Contents[9999 0 R \1 null]", x)), V),
        ("texto sin su BT", lambda d: simb(d, "").replace("BT ", "").replace(" ET", ""), lambda d: simb(d, "")),
        ("un operador dentro de la lista de TJ", lambda d: simb(d, "").replace("(ABC) Tj", "[(A) 0.0 Tc 0 (B) 0 Tc (C)] TJ"), lambda d: simb(d, "")),
        ("instrucciones que montan la letra", mueve, (0, 0, 0)),         # el palo de la L, en el centro
        ("instrucciones que mueven un punto, y los demas detras", lambda d: mueve(d, True), mueve),
        ("instrucciones: el mayor de dos", lambda d: mueve(d, cuanto=b"\xb0\5\x8b"), mueve),
        ("instrucciones: el menor de dos", lambda d: mueve(d, cuanto=b"\xb8\x07\xd0\x8c"), mueve),
        ("mascara de estampar: un fax detras de un JPEG", lambda d: fax_tras_jpeg(d, True), V),
        ("/SMask: un fax detras de un JPEG", lambda d: fax_tras_jpeg(d, False), V),
        ("mascara de estampar en un JPEG sin medidas", lambda d: verde + img(d, "/Width 10/Height 10/BitsPerComponent 1/ImageMask true/Filter/DCTDecode", b"x"), V),
        ("/SMask en un JPEG sin medidas", lambda d: img(d, rgb + "/SMask " + d.flujo("/Subtype/Image/Width 10/Height 10/BitsPerComponent 8/ColorSpace/DeviceGray/Filter/DCTDecode", b"x", False), b"\0\xff\0"), V),
        ("imagen enorme girada, detras de una en grises", enorme_girada, (200, 40, 10)),
        ("JPEG 2000 de 4 bits con paleta y /Decode", jpx4, V),
        ("una letra CFF con cuentas", lambda d: cuentas(d, True), lambda d: cuentas(d, False)),
        ("mascara suave con una /TR mal escrita", lambda d: suave(d, "@/TR<</FunctionType 4/Domain[0 1]>>>>"), V),
        ("mascara suave con /BC vacio", lambda d: suave(d, "@/BC[]>>"), V),
        ("mascara suave con una /Font que no se lee", lambda d: suave(d, "/Font[# 12]@>>"), V),
        ("JBIG2 con los globales mal escritos: la pagina sigue", lambda d: img(d, "/Width 8/Height 8/BitsPerComponent 1/ColorSpace/DeviceGray/Filter/JBIG2Decode/DecodeParms<</JBIG2Globals "
                                                                               + d.flujo("/Filter/FlateDecode/DecodeParms<</Predictor 2/Columns 0>>", zlib.compress(bytes(300)), False) + ">>", bytes(40)) + verde, V),
        ("/SMask JBIG2 con un JPEG de globales", lambda d: img(d, rgb + "/SMask " + d.flujo("/Subtype/Image/Width 8/Height 8/BitsPerComponent 1/ColorSpace/DeviceGray/Filter/JBIG2Decode/DecodeParms<</JBIG2Globals "
                                                               + d.flujo("/Filter/DCTDecode/DecodeParms<</ColorTransform 0>>", jpeg_a_mano(800, 3, *map(bloque_dc, [-128, -76, -128] + [0] * 297)), False) + ">>", struct.pack(">IBBBIIIIIBH", 0, 48, 0, 1, 19, 8, 8, 0, 0, 0, 0), False), b"\0\xff\0"), V),
        ("JPEG con otro JPEG de perfil", lambda d: img(d, "/Width 8/Height 8/BitsPerComponent 8/Filter/DCTDecode/ColorSpace[/ICCBased " + d.flujo(
            "/N 3/Filter/DCTDecode", jpeg_a_mano(1600, 2, *[bloque_dc(0)] * 400), False) + "]", jpeg_a_mano(8, 1, bloque_dc(-100))), (28, 28, 28)),
        ("fuente cuyas instrucciones no acaban nunca", lambda d: gira_fdef(d, 32000), lambda d: simb(d, "")),
        ("simbolica con nombres que parecen numeros de glifo", lambda d: simb(d, "/Encoding<</BaseEncoding/WinAnsiEncoding/Differences[65/c5/c6/c7]>>"), lambda d: simb(d, "")),
    ]
    if os.name == "nt" or sys.platform == "darwin":        # con las del sistema
        casos += [("Type0 sin incrustar y sin /ToUnicode", lambda d: gotica(d, True), lambda d: gotica(d, False)),
                  ("TrueType en GBK con el nombre en chino", lambda d: china(d, True), lambda d: china(d, False))]
    return casos


def casos_grupos():
    """Grupos, y el papel que se pone al final."""
    G = "/Group<</S/Transparency/I true>>"

    def recorte_y_papel(d):       # lo que tapa la pagina, pero recortado en diagonal, no la tapa: fuera se funde con nada
        return ("q -6 -106 m 196 -106 l 196 96 l h W n 0 0 1 rg 0 0 9 9 re f 1 0 0 rg -300 -300 900 900 re f 0 1 0 rg 60 9 5 5 re f Q "
                + d.gs("<</BM/Screen>>") + ".5 .2 .1 rg 30 30 50 50 re f")

    def sin_datos(d):             # el grupo lleva dentro un formulario que no es un stream
        x = d.obj("<</Type/XObject/Subtype/Form/BBox[0 0 1 1]>>")
        return d.do(d.form("1 0 0 rg 10 10 70 70 re f /A Do", mas=G, rec={"XObject": {"A": x}}))

    def repetidos(d, celda, nada):
        """Un grupo de mas de mil formularios. Uno que se repite rellena con un patron que lleva otro dentro, o con su color."""
        otro = d.form("0 0 1 rg 0 0 10 10 re f", "0 0 10 10", G if celda == "un grupo" else "")
        m = ".05 0 0 .05 0 0" if celda == "miles de formularios" else "1 0 0 1 0 0"
        pat = d.flujo(f"/Type/Pattern/Matrix[{m}]/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 10 10]/XStep 10/YStep 10/Resources{d.recursos({'XObject': {'B': otro}})}", "/B Do")
        pinta = "0 0 1 rg" if nada else "/Pattern cs /P scn"
        hoja = d.form(f"{pinta} 0 0 40 40 re f", "0 0 40 40", rec={"Pattern": {"P": pat}})
        rec = {"XObject": {"A": hoja, "B": otro}}
        x = d.form("/A Do q 1 0 0 1 42 0 cm /B Do Q q 1 0 0 1 0 42 cm /A Do Q", "0 0 85 85", G, rec)
        for _ in range(7):
            x = d.form("/X Do q .3 0 0 .3 60 60 cm /X Do /X Do Q", "0 0 85 85", G, {"XObject": {"X": x}})
        return d.do(x)

    def girado(d, que, veces):
        """Un grupo girado que repite mucho, o el mismo sin repetir: cada nivel pone el de dentro varias veces en el mismo sitio, y como
        tapa no se nota. Las cajas, holgadas: recortar por el mismo borde muchas veces lo come."""
        caja = "-30 -30 120 120"
        gs = {"M": "<</BM/Multiply/ca .8>>", "S": "<</BM/Screen/ca .5>>"}
        x = d.form(".97 .93 .95 rg 0 0 90 90 re f .92 .95 .9 rg 20 25 50 40 re f", caja, G)
        for i in range(6):
            x = d.form("/X Do " * veces + f"q /{'MS'[i % 2]} gs .4 .1 -.1 .4 {45 - 6 * i} 40 cm /X Do Q", caja, G, rec={"XObject": {"X": x}, "ExtGState": gs})
        gira, mas, antes, rec = "q .77 .5 -.5 .77 32 -10 cm ", G, "/X Do ", {"XObject": {"X": x}, "ExtGState": gs}
        if que == "su /Matrix":
            gira, mas = "q ", G + "/Matrix[.77 .5 -.5 .77 32 -10]"
        elif que == "algo pintado":
            antes += ".9 .95 1 RG 6 w 10 5 m 80 85 l S .9 .95 .88 rg 50 10 30 20 re f "
        elif que == "una imagen debajo":
            rec["XObject"]["I"] = d.flujo("/Type/XObject/Subtype/Image/Width 1/Height 1/BitsPerComponent 8/ColorSpace/DeviceRGB", bytes((225, 240, 230)))
            antes = "q 60 0 0 60 -20 60 cm /I Do Q " + antes
        elif que == "varios grupos distintos":
            for i, c in enumerate((".95 .97 .9", ".9 .97 .95", ".95 .9 .97")):
                rec["XObject"][f"Y{i}"] = d.form(f"{c} rg 0 0 {40 + 9 * i} 90 re f", caja, G)
                antes += f"q /M gs .3 0 0 .3 {10 + 20 * i} 50 cm /Y{i} Do Q "
        elif que == "uno no aislado dentro":
            rec["XObject"]["Y"] = d.form("/M gs .95 1 .9 rg 0 0 60 40 re f", caja, "/Group<</S/Transparency>>", rec={"ExtGState": gs})
            antes += "/Y Do "
        elif que == "/K":
            mas = "/Group<</S/Transparency/I true/K true>>"
            antes += "q /M gs .5 0 0 .5 40 5 cm /X Do Q "
        elif que == "un recorte dentro":
            antes += "q /M gs 45 5 m 85 45 l 45 85 l 5 45 l h W n .9 0 0 .9 0 0 cm /X Do Q "
        elif que == "una mascara dentro":
            m = d.form("/A sh", mas="/Group<</S/Transparency/CS/DeviceGray>>", rec={"Shading": {"A": "<</ShadingType 2/ColorSpace/DeviceGray/Coords[0 0 90 0]/Extend[true true]/Function<</FunctionType 2/N 1/Domain[0 1]/C0[1]/C1[0]>>>>"}})
            rec["ExtGState"]["L"] = f"<</BM/Difference/ca .2/SMask<</S/Luminosity/G {m}>>>>"
            antes += "q /L gs .5 0 0 .5 40 5 cm /X Do Q "
        y = d.do(d.form(antes, caja, mas, rec))
        fuera = {"una fusion y opacidad": ".9 .95 .97 rg 0 0 90 90 re f " + d.gs("<</BM/Multiply/ca .6>>"), "un recorte": "45 3 m 90 45 l 45 88 l 0 45 l h W n "}.get(que, "")
        return "q 0 0 90 90 re W n " + fuera + gira + y + "Q " + (gira + ".3 0 0 .3 5 60 cm " + y + "Q " if que == "otra vez en la pagina" else "") + "Q "

    def rayas(d, giro):
        """Rayas blancas y negras menores que un pixel, y encima las mismas corridas una raya, con Difference: en cada punto sale blanco.
        Fundiendo los grises medios saldria negro."""
        d.holgura = 24                         # las orillas de las rayas van suavizadas
        r = d.form("0 g 0 0 90 90 re f 1 g " + "".join(f"{10 * i} 0 5 90 re " for i in range(9)) + "f", mas=G)
        x = d.form("/X Do /D gs 1 0 0 1 5 0 cm /X Do", "10 10 80 80", G, {"XObject": {"X": r}, "ExtGState": {"D": "<</BM/Difference>>"}})
        for _ in range(6):
            x = d.form("".join(f"q .5 0 0 .5 {i} {j} cm /X Do Q " for i in (5, 40) for j in (5, 40)), "10 10 80 80", G, {"XObject": {"X": x}})
        return "0 .6 0 rg 0 0 90 90 re f 1 g 10 10 70 70 re f q 10 10 70 70 re W n " + ("1.3 .4 -.4 1.3 4.5 -31.5" if giro else "1.1 0 0 1.1 -4.5 -4.5") + f" cm {d.do(x)} Q"

    def fondo(d, que):
        """Un grupo aislado y con un recorte de forma libre, sin capa y con ella: la pide una fusion que no se usa"""
        dentro = "1 0 0 rg 0 0 60 60 re f 0 .5 0 rg 30 30 60 60 re f .3 w 0 0 1 RG 0 0 m 90 90 l S"
        return f"q .8 1 .2 rg 0 0 90 90 re f 45 3 m 90 45 l 45 88 l 0 45 l W n {d.do(d.form(dentro, mas=G, rec=None if que else {'ExtGState': {'M': '<</BM/Multiply>>'}}))}Q"

    def al_final(d, que):         # la fusion esta en un formulario, y antes solo hay algo que va directo a los bytes de la pagina
        im = "/" + d.res("XObject", d.flujo("/Type/XObject/Subtype/Image/Width 64/Height 64/BitsPerComponent 8/ColorSpace/DeviceRGB", bytes((200, 40, 90)) * 4096)) + " Do"
        if que == "unas rayas":
            c = d.gs("<</BM/Multiply>>") + ".8 w 1 0 0 RG " + "".join(f"{5 + 3 * i} 10 m {5 + 3 * i} 80 l S " for i in range(26))
        elif que == "un patron con huecos":
            pat = d.flujo("/Type/Pattern/Matrix[.5 0 0 .5 0 0]/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 4 4]/XStep 4/YStep 4/Resources<<>>", "1 0 0 rg 2 0 2 4 re f")
            c = f"/Pattern cs /{d.res('Pattern', pat)} scn 0 0 90 90 re f "
        elif que == "el borde de una imagen":
            c = f"q 140 .001 0 180 45.25 -95 cm {im} Q "       # torcida, que derecha llega al borde del pixel
        else:
            c = f"q 50 0 0 190 -5 -100 cm {im} Q q 140 0 0 190 46 -100 cm {im} Q "
        return c + d.do(d.form("/M gs .2 .9 .4 rg 0 0 90 90 re f", rec={"ExtGState": {"M": "<</BM/Difference>>"}}))

    def cruce(d, suave):          # dos trazos del mismo color que se cruzan: en el cruce se notan los dos
        g = d.form(".5 g 0 0 90 90 re f", mas="/Group<</S/Transparency/CS/DeviceGray>>")
        gs = d.gs(f"<</SMask<</S/Luminosity/G {g}>>>>") + "0 G " if suave else d.gs("<</BM/Multiply>>") + ".5 G "
        return gs + "20 w 0 45 m 90 45 l S 45 0 m 45 90 l S"
    return [
        *((f"el papel, al final, tras {q}", lambda d, q=q: al_final(d, q), v) for q, v in (
            ("unas rayas", (51, 230, 102)), ("un patron con huecos", (51, 230, 102)), ("el borde de una imagen", (100, 209, 57)),
            ("dos imagenes casi juntas", (51, 230, 102)))),
        *((f"dos trazos que se cruzan, con {q}", lambda d, q=q: cruce(d, q == "mascara suave"), (64, 64, 64)) for q in ("Multiply", "mascara suave")),
        ("lo que un recorte no deja ver no tapa el papel", recorte_y_papel, (128, 51, 26)),
        ("un grupo con un formulario sin datos dentro", sin_datos, (255, 0, 0)),
        *((f"un patron con {q} dentro de una hoja", lambda d, q=q: repetidos(d, q, False), lambda d, q=q: repetidos(d, q, True)) for q in ("un formulario", "un grupo", "miles de formularios")),
        *((f"rayas menores que un pixel con Difference, en grupos que se repiten{', girados' if q else ''}", lambda d, q=q: rayas(d, q),
           lambda d: "0 .6 0 rg 0 0 90 90 re f 1 g 10 10 70 70 re f") for q in (False, True)),
        ("un grupo aislado con un recorte", lambda d: fondo(d, True), lambda d: fondo(d, False)),
        *((f"un grupo girado que repite mucho, con {q}", lambda d, q=q: girado(d, q, 3), lambda d, q=q: girado(d, q, 1)) for q in (
            "otros grupos y nada mas", "su /Matrix", "algo pintado", "una imagen debajo", "varios grupos distintos", "uno no aislado dentro", "/K", "un recorte dentro",
            "una mascara dentro", "una fusion y opacidad", "un recorte", "otra vez en la pagina")),
    ]


def casos_cruces():
    """Atajos que se cruzan: lo que uno deja a medias o da por hecho, y otro que viene detras."""
    eje = "/ShadingType 2/ColorSpace/DeviceRGB/Coords[20 0 70 0]/Extend[true true]/Function<</FunctionType 2/Domain[0 1]/N 1/C0[%s]/C1[%s]>>"
    luz = "/Group<</S/Transparency/CS/DeviceRGB>>"

    def otra_mascara(d, que, antes):     # la segunda, que es un degradado y se calcula sin capa, usa el sitio de la primera
        sh = d.obj("<<" + eje % ("1 1 1", ".2 .2 .2") + ">>")
        pat = d.obj(f"<</Type/Pattern/PatternType 2/Shading {sh}>>")
        c = {"sh": ("/S sh", {"Shading": {"S": sh}}), "un rectangulo": ("/Pattern cs /P scn 0 0 90 90 re f", {"Pattern": {"P": pat}})}[que]
        g = d.form(c[0], "20 20 70 70", luz, c[1])
        x = f"q {mascara(d, d.form('1 g 0 0 90 90 re f', mas=luz))}1 0 0 rg 0 0 3 3 re f Q " if antes else "1 0 0 rg 0 0 3 3 re f "
        return x + mascara(d, g) + "0 0 1 rg 0 0 90 90 re f"

    def mascara(d, g):
        return d.gs(f"<</SMask<</S/Luminosity/G {g}>>>>")

    def fuera(d, mas, antes):            # la /BBox de la primera cae fuera del recorte: ahi no se puede dejar nada escrito
        g = d.form("1 g 60 40 20 20 re f", "55 30 85 70", luz)
        x = "q 0 30 10 40 re W n " + (d.gs(f"<</SMask<</S/Luminosity/G {g}{mas}>>>>") if antes else "") + "1 0 0 rg 0 0 90 90 re f Q "
        return x + mascara(d, d.form("1 g 5 5 20 20 re f", mas=luz)) + "0 0 1 rg 0 0 90 90 re f"

    def fuera_las_dos(d, mas, con):      # y si nada de lo suyo cae dentro, vale lo de fuera en todo el recorte
        g, h = d.form("1 g 0 0 90 90 re f", "5 5 20 20", luz), d.form("1 g 0 0 90 90 re f", "10 10 30 30", luz)
        x = mascara(d, g) + d.gs(f"<</SMask<</S/Luminosity/G {h}{mas}>>>>") if con else ""
        return "50 40 20 40 re W n " + x + "0 0 1 rg 0 0 90 90 re f"

    def mal_escrita(d, con):             # no deja ver nada, aunque use el sitio de otra que lo dejaba ver todo
        x = f"q {mascara(d, d.form('1 g 0 0 90 90 re f', mas=luz))}1 0 0 rg 0 0 9 9 re f Q "
        return x + (mascara(d, d.form("1 g 0 0 90 90 re f", "0 0 /X 90", luz)) + "0 0 1 rg 0 0 90 90 re f" if con else "")

    def en_tesela(d):                    # la fusion esta en la tesela, que tiene sus medidas, y debajo no hay nada
        pat = d.flujo("/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 30 30]/XStep 30/YStep 30/Resources<</ExtGState<</M<</BM/Overlay>>>>>>", "/M gs 1 0 1 rg 0 0 30 30 re f")
        return d.do(d.form("/Pattern cs /P scn 0 0 90 90 re f", rec={"Pattern": {"P": pat}}))

    def al_final(d, que):                # y luego una fusion que solo esta en los recursos de un formulario
        psf = d.flujo("/FunctionType 4/Domain[0 90 0 90]/Range[0 1 0 1 0 1]", "{ pop 60 gt { 1 0 0 } { pop 1 0 0 } ifelse }")
        fun = f"/ShadingType 1/ColorSpace/DeviceRGB/Domain[0 90 0 90]/Function {psf}"
        rojo = "<<" + eje % ("1 0 0", "1 0 0") + ">>"
        c = {"un degradado de un color": f"/{d.res('Shading', rojo)} sh ",
             "un sombreado que falla": f"/{d.res('Shading', '<<' + fun + '>>')} sh ",
             "un patron que apenas asoma": "/Pattern cs /" + d.res("Pattern", d.flujo(
                 "/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 88 88]/XStep 88/YStep 88/Resources<<>>", "1 0 0 rg 0 0 88 88 re f")) + " scn 0 0 90 90 re f ",
             "mucho dibujo menudo": "1 0 0 rg " + "".join(f"{i % 90} {i // 90} 1.2 1.2 re f " for i in range(8100)),
             "blanco sobre nada": "1 g 0 0 90 90 re f "}[que]
        return "q 0 0 90 90 re W n " + c + "Q " + d.do(d.form("/M gs .2 .9 .4 rg 0 0 90 90 re f", rec={"ExtGState": {"M": "<</BM/Difference>>"}}))

    def estampa(d, patron, q):           # reducida, para que haya pixeles a medias
        x = d.gs({", con opacidad": "<</ca .6>>", ", con una fusion": "<</BM/Multiply>>"}[q]) if q in (", con opacidad", ", con una fusion") else ""
        pat = d.obj("<</Type/Pattern/PatternType 2/Shading<<" + eje % (".1 .3 .6", ".1 .3 .6") + ">>>>")
        x += f"/Pattern cs /{d.res('Pattern', pat)} scn " if patron else ".1 .3 .6 rg "
        cuadros = bytes(0x33 if y // 2 % 2 else 0xCC for y in range(256) for _ in range(32))
        x += "q 80 0 0 47 5 20 cm " + d.do(d.flujo("/Subtype/Image/Width 256/Height 256/BitsPerComponent 1/ImageMask true", cuadros, False)) + "Q "
        return d.do(d.form(x, mas="/Group<</S/Transparency/K true>>", rec=d.rec)) if q == ", en un knockout" else x
    return [
        *((f"una mascara suave que es un degradado, con {q}, tras otra mayor", lambda d, q=q: otra_mascara(d, q, True), lambda d, q=q: otra_mascara(d, q, False))
          for q in ("sh", "un rectangulo")),
        *((f"{n} con {q} y la /BBox fuera del recorte", lambda d, h=h, m=m: h(d, m, True), lambda d, h=h, m=m: h(d, m, False))
          for n, h in (("una mascara suave tras otra", fuera), ("dos mascaras suaves", fuera_las_dos))
          for q, m in (("/BC", "/BC[1 1 1]"), ("/TR", "/TR<</FunctionType 2/Domain[0 1]/C0[1]/C1[0]/N 1>>"))),
        ("una mascara suave mal escrita, tras otra", lambda d: mal_escrita(d, True), lambda d: mal_escrita(d, False)),
        ("una fusion en la tesela de un patron, sobre nada", en_tesela, (255, 0, 255)),
        *((f"el papel, al final, tras {q}", lambda d, q=q: al_final(d, q), v) for q, v in (
            ("un degradado de un color", (204, 230, 102)), ("un sombreado que falla", (51, 230, 102)), ("un patron que apenas asoma", (204, 230, 102)),
            ("mucho dibujo menudo", (204, 230, 102)), ("blanco sobre nada", (204, 25, 153)))),
        *((f"una mascara de estampar, reducida, con un degradado de un color{q}", lambda d, q=q: estampa(d, True, q), lambda d, q=q: estampa(d, False, q))
          for q in ("", ", con opacidad", ", con una fusion", ", en un knockout")),
    ]


def consigo(d, n):
    """n mosaicos que se rellenan cada uno con el siguiente, y el ultimo con el primero, en un recorte que cae entero dentro de la celda."""
    k = d.k
    for i in range(n):
        d.flujo("/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 200 200]/XStep 200/YStep 200/Resources<</Pattern<</P %d 0 R>>>>" % (k + 1 + (i + 1) % n),
                "/Pattern cs /P scn -50 100 m -50 300 250 300 250 100 c 250 -100 -50 -100 -50 100 c h f*")
    return f"0 1 0 rg 0 0 90 90 re f q 40 40 m 60 42 l 50 60 l h W n /Pattern cs /{d.res('Pattern', f'{k + 1} 0 R')} scn 0 0 90 90 re f Q"


def casos_halo():
    """«W f»: el mismo camino recorta y se rellena, y dentro se pinta algo mas. Si lo tapa entero, el relleno no asoma por el borde: sale lo
    mismo que rellenando el camino con lo de encima. Y lo que no va por ahi sale como si el relleno y el recorte fueran por separado."""
    cinco = "12.3 14.1 m 80.2 20.7 l 83.4 66.2 l 41.6 84.9 l 7.7 60.3 l h"
    estrella = "12 12 m 80 30 l 20 82 l 76 78 l 28 6 l h"
    curva = "45 6 m 86 6 86 82 45 84 c 4 82 4 10 45 6 c h"
    girado = "20 5.3 m 82.4 24.2 l 66.1 80.8 l 4.6 61.7 l h"
    caja = "10.3 12.6 65.45 60.7 re"
    encima = "-90 -90 400 400 re f"
    luz = "/Group<</S/Transparency/CS/DeviceGray>>"
    fondo = f".9 .8 .4 rg {encima} "

    def en(d, que, c):                   # c, dentro de otra cosa
        if que == "un formulario, sin q":
            return d.do(d.form(c, "-9 -9 99 99"))
        if que == "un grupo aislado":
            return fondo + d.gs("<</ca .6>>") + d.do(d.form("q " + c + " Q", mas="/Group<</S/Transparency/I true>>"))
        if que == "un knockout":
            return fondo + d.do(d.form("q " + c + " Q", mas="/Group<</S/Transparency/K true>>"))
        if que == "otro recorte":
            return f"q {curva} W n q {c} Q Q"
        if que == "otro recorte, en su nivel":
            return f"q {curva} W n {c} Q"
        if que == "una mascara suave":
            return fondo + "q " + d.gs(f"<</SMask<</S/Luminosity/G {d.form('1 g 0 0 50 90 re f', mas=luz)}>>>>") + c + " Q"
        if que == "un glifo":
            q = d.obj(f"<</Type/Font/Subtype/Type3/FontBBox[0 0 90 90]/FontMatrix[.01 0 0 .01 0 0]/CharProcs<</a {d.flujo('', '90 0 d0 q ' + c + ' Q')}>>"
                      "/Resources<<>>/Encoding<</Differences[97/a]>>/FirstChar 97/LastChar 97/Widths[90]>>")
            return f"BT /{d.res('Font', q)} 100 Tf (a) Tj ET"
        return f"q {c} Q"

    def tapado(d, que, x, junto, w="W", f="f"):
        return en(d, que, f"{x} 1 0 0 rg {w} {f} 0 0 1 rg {encima}" if junto else f"{x} 0 0 1 rg {f}")

    def mezcla_(d, gs, a, b_, junta, otro, junto):       # y si lo de encima no lo tapa, una sola vez la mezcla de los dos
        return fondo + "q " + d.gs(gs) + (f"{cinco} {a} rg W f {b_} rg {encima} Q" if junto else d.gs(otro) + f"{cinco} {junta} rg f Q")

    def patron(d, clase, junto):
        if clase == "un mosaico":
            q = d.flujo("/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 9 9]/XStep 9/YStep 9/Resources<<>>", "1 0 0 rg 0 0 5 9 re f 0 1 0 rg 5 0 4 9 re f")
        else:
            q = d.obj("<</PatternType 2/Shading<</ShadingType 2/ColorSpace/DeviceRGB/Coords[0 0 200 0]/Extend[true true]"
                      "/Function<</FunctionType 2/Domain[0 1]/N 1/C0[1 0 0]/C1[0 1 0]>>>>>>")
        return f"q {cinco} /Pattern cs /{d.res('Pattern', q)} scn W f 0 0 1 rg {encima} Q" if junto else f"{cinco} 0 0 1 rg f"

    def nidos(d, junto):
        return (f"q {cinco} 1 0 0 rg W f q {curva} 0 1 0 rg W f {estrella} 1 1 0 rg W* f* 0 0 1 rg {encima} Q Q" if junto else
                f"q {cinco} W n 1 0 0 rg {encima} q {curva} W n 0 1 0 rg {encima} q {estrella} W* n 0 0 1 rg {encima} Q Q Q")

    def aparte(d, x, w, f, junto, que="", dentro=f"0 0 1 rg {encima}"):      # por separado: f, y luego W n
        return fondo + en(d, que, f"1 0 0 rg 0 1 0 RG 3 w {x} {w} {f} {dentro}" if junto else f"1 0 0 rg 0 1 0 RG 3 w {x} {f} {x} {w} n {dentro}")
    casos = [(f"W f tapado: {k}", lambda d, a=a: tapado(d, "", *a[:1], True, *a[1:]), lambda d, a=a: tapado(d, "", *a[:1], False, *a[1:])) for k, a in (
        ("cinco lados", (cinco,)), ("se cruza", (estrella,)), ("se cruza, par-impar", (estrella, "W*", "f*")), ("curvas", (curva,)), ("rectangulo girado", (girado,)),
        ("se sale de la pagina", ("-300 -200 m 60 -100 l 80 300 l -100 400 l h",)))]
    casos += [(f"W f tapado, en {k}", lambda d, k=k: tapado(d, k, cinco, True), lambda d, k=k: tapado(d, k, cinco, False)) for k in (
        "un formulario, sin q", "un grupo aislado", "otro recorte", "una mascara suave", "un glifo")]
    casos += [(f"W f de {k}, tapado", lambda d, k=k: patron(d, k, True), lambda d, k=k: patron(d, k, False)) for k in ("un mosaico", "un degradado")]
    casos += [
        ("W f y encima algo, a medias", lambda d: mezcla_(d, "<</ca .5>>", "1 0 0", "0 0 1", ".3333 0 .6667", "<</ca .75>>", True),
         lambda d: mezcla_(d, "<</ca .5>>", "1 0 0", "0 0 1", ".3333 0 .6667", "<</ca .75>>", False)),
        ("W f y encima algo, con Multiply", lambda d: mezcla_(d, "<</BM/Multiply>>", ".5 1 .5", "1 .5 .5", ".5 .5 .25", "<</ca 1>>", True),
         lambda d: mezcla_(d, "<</BM/Multiply>>", ".5 1 .5", "1 .5 .5", ".5 .5 .25", "<</ca 1>>", False)),
        ("W f dentro de W f", lambda d: nidos(d, True), lambda d: nidos(d, False)),
    ]
    casos += [(f"igual que por separado: {k}", lambda d, a=a: aparte(d, *a[:3], True, *a[3:]), lambda d, a=a: aparte(d, *a[:3], False, *a[3:])) for k, a in (
        ("W f sin nada dentro", (cinco, "W", "f", "", "")), ("W* f* sin nada dentro", (estrella, "W*", "f*", "", "0 g 9 w")),
        ("W* f", (estrella, "W*", "f")), ("W f*", (estrella, "W", "f*")), ("W B", (cinco, "W", "B")), ("W* b*", (estrella, "W*", "b*")),
        ("W f de lados rectos", (caja, "W", "f")), ("W f de una raya", ("10 45 70 0 re", "W", "f")), ("W f con una raya de mas", (cinco + " 5 7.5 80 0 re", "W", "f")),
        ("W f sin area", ("10 10 m 80 80 l 45 45 l h", "W", "f")), ("W f fuera de la pagina", ("400 400 m 500 400 l 450 500 l h", "W", "f")),
        ("W f en un knockout", (cinco, "W", "f", "un knockout")))]
    casos.append(("W f sin camino no recorta", lambda d: f"q 1 0 0 rg W f 0 0 1 rg {encima} Q", (0, 0, 255)))
    en_celda = lambda h: (lambda d: "0 0 90 90 re W n " + h(d))
    return [(k, en_celda(x), en_celda(y) if callable(y) else y) for k, x, y in casos]


def casos_sin_capa():
    """Grupos que se pintan sin capa: cada uno, al lado de lo mismo por el camino largo, o de lo que tiene que salir hecho sin grupos."""
    G, I, K = ("/Group<</S/Transparency%s>>" % x for x in ("", "/I true", "/K true"))
    por, medio = "<</BM/Multiply>>", "<</ca .5/CA .3>>"
    rombo = "45.3 5.2 m 84.9 44.1 l 46.2 84.7 l 5.7 45.8 l h W n "
    dos = "1 .9 .2 rg 5.3 5.3 50 50 re f /M gs .3 .8 1 rg 30.6 30.4 50 50 re f 6 w .9 .4 .4 RG 5 80 m 80 5 l S"
    nada = "-50 -50 9 9 re f "               # un relleno de mas, que cae fuera de la /BBox: ya no es uno solo

    def estricto(d, x):                      # aqui sale lo mismo, y no algo parecido
        d.holgura = 1
        return x

    def suave(d, v):
        g = d.form(f"{v} g 0 0 90 90 re f", mas="/Group<</S/Transparency/CS/DeviceGray>>")
        return f"<</SMask<</S/Luminosity/G {g}>>>>"

    def papel(d, que, largo):                # un grupo que multiplica sobre el papel; largo: con un blanco debajo, que da lo mismo
        gr = I if que == "aislado" else K if que == "knockout" else G
        c = d.do(d.form(dos, "2.3 3.4 85.6 86.7", gr, {"ExtGState": {"M": por}}))
        c = {"con opacidad": lambda: d.gs("<</BM/Multiply/ca .6>>") + c, "con una mascara suave": lambda: d.gs(suave(d, .4)) + d.gs(por) + c,
             "con un recorte": lambda: rombo + d.gs(por) + c,
             "con un recorte a medio pixel": lambda: "10.13 10.17 60.31 60.39 re W n " + d.gs(por) + d.do(d.form("0 g 0 0 90 90 re f 1 .9 .2 rg 0 0 90 90 re f", mas=gr)), "dentro de otro": lambda: d.do(d.form("/M gs " + c, mas=G, rec={**d.rec, "ExtGState": {"M": por}})),
             "que multiplica por su cuenta": lambda: d.gs(por) + d.do(d.form("/M gs " + dos, mas=G, rec={"ExtGState": {"M": por}}))}.get(que, lambda: d.gs(por) + c)()
        return estricto(d, ("1 g 0 0 90 90 re f " if largo else "") + c)

    def debajo(d, que, hecho):               # y con algo cian debajo, el amarillo sale verde
        ama = d.do(d.form("1 1 0 rg 0 0 90 90 re f", mas=G))
        im = d.flujo("/Type/XObject/Subtype/Image/Width 64/Height 64/BitsPerComponent 8/ColorSpace/DeviceRGB", bytes((0, 255, 255)) * 4096)
        pat = d.flujo("/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 9 9]/XStep 9/YStep 9/Resources<<>>", "0 1 1 rg 0 0 9 9 re f")
        c = {"un relleno": "0 1 1 rg 30 30 40 40 re f ", "un trazo": "0 1 1 RG 40 w 30 50 m 70 50 l S ", "guiones": "0 1 1 RG 40 w [10 10] 0 d 30 50 m 70 50 l S [] 0 d ",
             "una imagen": f"q 40 0 0 40 30 30 cm {d.do(im)}Q ", "un patron": f"/Pattern cs /{d.res('Pattern', pat)} scn 30 30 40 40 re f ",
             "un grupo que multiplica": d.gs(por) + d.do(d.form("0 1 1 rg 30 30 40 40 re f", mas=G)),
             "un grupo de una sola cosa": d.gs("<</ca .5>>") + d.do(d.form("0 1 1 rg 30 30 40 40 re f", mas=I)) + d.gs("<</ca 1>>"),
             "un recorte a medias": rombo + "0 1 1 rg 0 0 90 40 re f 0 0 90 40 re f "}[que]
        if not hecho:
            return c + d.gs(por) + ama
        if que == "un recorte a medias":
            return rombo + "1 1 0 rg 0 0 90 90 re f 0 1 0 rg 0 0 90 40 re f"
        cual = "30 30 10 40 re 50 30 10 40 re" if que == "guiones" else "30 30 40 40 re"
        return f"1 1 0 rg 0 0 90 90 re f {.5 if que == 'un grupo de una sola cosa' else 0} 1 0 rg {cual} f"

    def otra_vez(d, hecho):                  # el de fuera se dibuja dos veces igual: la primera sobre el papel, y la segunda sobre cian
        x = d.do(d.form("/M gs " + d.do(d.form("1 1 0 rg 0 0 90 90 re f", "20 20 80 80", G)), rec={**d.rec, "ExtGState": {"M": por}}))
        return "0 g 2 2 5 5 re f " + ("1 1 0 rg 20 20 60 60 re f 0 1 0 rg 30 30 30 30 re f" if hecho else x + "0 1 1 rg 30 30 30 30 re f 0 g " + x)

    def papel_aparte(d, sabe, hecho):        # el papel se pone al final, y se sabe desde el principio o cuando ya se ha pintado el grupo
        if hecho:
            return ".2 .6 .6 rg 0 0 90 90 re f"
        x = d.gs(por) + d.do(d.form("1 .2 .4 rg 0 0 90 90 re f", mas=G))
        if sabe:
            return x + d.gs("<</BM/Difference>>") + ".8 .8 1 rg 0 0 90 90 re f"
        return x + d.do(d.form("/D gs .8 .8 1 rg 0 0 90 90 re f", rec={"ExtGState": {"D": "<</BM/Difference>>"}}))

    una = {"un relleno": "1 .3 0 rg 5.3 6.4 70 60 re f", "su opacidad": "/A gs 1 .3 0 rg 5.3 6.4 70 60 re f", "f*": "/A gs 1 .3 0 rg 5 5 75 75 re 20 20 30 30 re f*",
           "una estrella": "/A gs 1 .3 0 rg 45 5 m 65 80 l 5 33 l 85 33 l 25 80 l f", "un trazo": "/A gs 0 .3 1 RG 9.5 w 1 j 9 9 m 80 20 l 20 80 l 70 5 l s",
           "guiones": "/A gs 0 .3 1 RG 7 w [9 5] 2 d 9 9 m 80 20 l 20 80 l S", "un trazo recto": "/A gs 0 .3 1 RG 7 w 9 9 m 80 73 l S", "un trazo fino": "/A gs 0 .3 1 RG .2 w 9 9 m 80 73 l 80 5 l S",
           "guiones menudos": "/A gs 0 .3 1 RG 40 w [.02 .03] 0 d 5 45 m 85 45 l S", "una raya": "/A gs 0 .3 1 rg 9 30.3 70 0 re f", "muchos lados": "/A gs 1 .3 0 rg 45 45 m "
           + " ".join(f"{ns(45 + 40 * math.cos(i * 2.4), 45 + 40 * math.sin(i * 2.4))} l" for i in range(150)) + " f",
           "su opacidad en un q": "/A gs q /B gs Q 1 .3 0 rg 5.3 6.4 70 60 re f", "la opacidad del trazo sin usar": "/C gs 1 .3 0 rg 5.3 6.4 70 60 re f",
           "un recorte dentro": "q " + rombo + "/A gs 1 .3 0 rg 0 0 90 90 re f Q", "un sc": "/A gs 1 .3 0 sc 5.3 6.4 70 60 re f"}

    def sola(d, que, gr, largo, fuera=""):
        rec = {"ExtGState": {"A": medio, "B": "<</ca .9/CA .8/BM/Normal/SMask/None>>", "C": "<</CA .1>>"}}
        c = d.do(d.form(una[que] + (" " + nada if largo else ""), "3.4 2.3 82.7 85.6", gr, rec))
        return estricto(d, "0 .6 .5 rg 20.2 0 30.3 90 re f 1 .3 0 rg " + fuera + d.gs("<</ca .6/CA .2>>") + c)

    def varias(d, que, hecho):               # lo que no es una sola cosa, y lo que tiene que salir
        doble = lambda ref: f"q {d.gs('<</ca .5>>')}{d.do(ref)}Q "
        rec = {"ExtGState": {"M": por, "A": "<</ca .5>>", "S": suave(d, .5)}}
        r = lambda *c, x="20 20 50 50": f"{ns(*c)} rg {x} re f "
        x, y = {
            "dos rellenos que se pisan": (lambda: doble(d.form("1 0 0 rg 5 5 50 50 re f 0 0 1 rg 30 30 50 50 re f", mas=I)), r(1, .5, .5, x="5 5 50 50") + r(.5, .5, 1, x="30 30 50 50")),
            "relleno y trazo": (lambda: doble(d.form("1 0 0 rg 0 0 1 RG 20 w 20 20 50 50 re B", mas=G)), r(.5, .5, 1, x="10 10 70 70") + r(1, .5, .5, x="30 30 30 30")),
            "una fusion dentro": (lambda: r(0, 1, 1, x="0 0 90 90") + doble(d.form("/M gs 1 1 0 rg 20 20 50 50 re f", mas=G, rec=rec)), r(0, 1, 1, x="0 0 90 90") + r(0, 1, .5)),
            "una mascara suave dentro": (lambda: doble(d.form("/S gs 1 0 0 rg 20 20 50 50 re f", mas=G, rec=rec)), r(1, .75, .75)),
            "un grupo dentro": (lambda: doble(d.form("/A gs /X Do", mas=G, rec={**rec, "XObject": {"X": d.form("/A gs 1 0 0 rg 20 20 50 50 re f", mas=I, rec=rec)}})), r(1, .875, .875)),
            "un formulario dentro": (lambda: doble(d.form("0 0 1 rg 20 20 50 50 re f /X Do", mas=G, rec={"XObject": {"X": d.form("1 0 0 rg 40 40 50 50 re f")}})),
                                     r(.5, .5, 1) + r(1, .5, .5, x="40 40 50 50")),
            "un knockout": (lambda: doble(d.form("/A gs 1 0 0 rg 5 5 50 50 re f 0 0 1 rg 30 30 50 50 re f", mas=K, rec=rec)), r(1, .75, .75, x="5 5 50 50") + r(.75, .75, 1, x="30 30 50 50")),
            "dentro de un knockout": (lambda: d.do(d.form("1 0 0 rg 5 5 50 50 re f /A gs /X Do", mas=K, rec={**rec, "XObject": {"X": d.form("0 0 1 rg 30 30 50 50 re f", mas=G)}})),
                                      r(1, 0, 0, x="5 5 50 50") + r(.5, .5, 1, x="30 30 50 50")),
            "algo detras": (lambda: doble(d.form("/A gs 1 0 0 rg 5 5 30 30 re f", mas=G, rec=rec)) + d.gs("<</ca .5>>") + "0 0 1 rg 50 50 30 30 re f", r(1, .75, .75, x="5 5 30 30") + r(.5, .5, 1, x="50 50 30 30")),
        }[que]
        return y if hecho else x()

    def repetida(d, opaca):                  # el mismo formulario, con la opacidad del grupo y sin ella: lo guardado de uno no vale para el otro
        c = d.do(d.form("/A gs 1 0 0 rg 20 20 50 50 re f", mas=G, rec={"ExtGState": {"A": medio}}))
        a, b = (d.gs(f"<</ca {x}>>") + c for x in ((1, .5) if opaca else (.5, 1)))
        return "0 g 5 5 9 9 re f " + a + d.gs("<</ca 1>>") + "1 g 0 0 90 90 re f 0 g 5 5 9 9 re f " + b

    def con_patron(d, op, largo):            # la opacidad de dentro de la celda es cosa suya
        q = d.flujo("/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 20 20]/XStep 20/YStep 20/Resources<</ExtGState<</A<</ca .5>>>>>>",
                    "/A gs 1 0 0 rg 0 0 20 20 re f 0 0 1 rg 5 5 9 9 re f")
        c = "5 5 70 70 re f " + nada * largo
        if op:
            return estricto(d, d.gs("<</ca .6>>") + d.do(d.form(f"/Pattern cs /P {op} " + c, mas=G, rec={"Pattern": {"P": q}})))
        return estricto(d, f"/Pattern cs /{d.res('Pattern', q)} scn " + d.gs("<</ca .6>>") + d.do(d.form(c, mas=G)))

    par = lambda h, *a: (lambda d: h(d, *a, False), lambda d: h(d, *a, True))
    return [
        *((f"un grupo que multiplica sobre el papel, {q}", *par(papel, q)) for q in ("no aislado", "aislado", "knockout", "con opacidad", "con una mascara suave", "con un recorte", "con un recorte a medio pixel",
                                                                                   "dentro de otro", "que multiplica por su cuenta")),
        *((f"un grupo que multiplica sobre {q}", *par(debajo, q)) for q in ("un relleno", "un trazo", "guiones", "una imagen", "un patron", "un grupo que multiplica",
                                                                          "un grupo de una sola cosa", "un recorte a medias")),
        ("un formulario repetido con un grupo que multiplica", *par(otra_vez)),
        *((f"un grupo que multiplica con el papel al final{q}", *par(papel_aparte, s)) for q, s in (("", True), (", sin saberlo antes", False))),
        *((f"un grupo{x} de una sola cosa, {q}", *par(sola, q, gr)) for q in una for x, gr in (("", G), (" aislado", I))),
        *((f"un grupo de una sola cosa con un recorte, {q}", lambda d, q=q: sola(d, q, G, False, rombo), lambda d, q=q: sola(d, q, G, True, rombo)) for q in ("un relleno", "un recorte dentro", "guiones")),
        *((f"un grupo con opacidad y {q}", *par(varias, q)) for q in ("dos rellenos que se pisan", "relleno y trazo", "una fusion dentro", "una mascara suave dentro", "un grupo dentro",
                                                                    "un formulario dentro", "un knockout", "dentro de un knockout", "algo detras")),
        *((f"un grupo de una sola cosa, repetido {q}", lambda d, o=o: repetida(d, o), v) for q, o, v in (("con opacidad", True, (255, 191, 191)), ("sin ella", False, (255, 127, 127)))),
        *((f"un grupo de una sola cosa con un patron{q}", *par(con_patron, op)) for q, op in ((" heredado", ""), ("", "scn"), (" puesto con sc", "sc"))),
    ]


def casos_letras():
    """Fuentes raras o mal hechas."""
    def tt(d, t, texto, x=10, enc="/Encoding/WinAnsiEncoding"):
        fd = descriptor(d, 32, "FontFile2", t, f"/Length1 {len(t)}")
        q = d.obj(f"<</Type/Font/Subtype/TrueType/BaseFont/X/FirstChar 65/LastChar 90/Widths[{'700 ' * 26}]{enc}/FontDescriptor {fd}>>")
        return f"BT /{d.res('Font', q)} 40 Tf {n(x)} 30 Td ({texto}) Tj ET"

    def retoca(f_):                # la TrueType de siempre, con algo cambiado
        f = abre()
        f.recalcBBoxes = False
        f_(f, f["glyf"], datos()[2])
        g = io.BytesIO()
        f.save(g)
        return g.getvalue()

    def margen(mas):
        def c(f, gs, nom):
            for g, (a, m) in f["hmtx"].metrics.items():
                f["hmtx"].metrics[g] = a, m + mas
        return retoca(c)

    def escalado(dx, marcas):      # la H, una L a la mitad y corrida dx
        def c(f, gs, nom):
            from fontTools.ttLib.tables._g_l_y_f import Glyph, GlyphComponent
            x, k = Glyph(), GlyphComponent()
            k.glyphName, k.x, k.y, k.flags, k.transform = nom["L"], dx, dx, marcas, [[.5, 0], [0, .5]]
            x.numberOfContours, x.components = -1, [k]
            gs[nom["H"]] = x
            x.xMin, x.yMin, x.xMax, x.yMax = 0, 0, 700, 700
            f["hmtx"].metrics[nom["H"]] = 700, 0
        return retoca(c)

    def compuesto(dx, mal, de_la_l=False):    # la H pasa a ser una L corrida dx, con un margen bueno o malo, o con las medidas de la L
        def c(f, gs, nom):
            from fontTools.ttLib.tables._g_l_y_f import Glyph, GlyphComponent
            x, k = Glyph(), GlyphComponent()
            k.glyphName, k.x, k.y, k.flags = nom["L"], dx, 0, 4 | 512 * de_la_l
            x.numberOfContours, x.components = -1, [k]
            gs[nom["H"]] = x
            x.recalcBounds(gs)
            f["hmtx"].metrics[nom["H"]] = 700, x.xMin - mal
        return retoca(c)
    def acento(puntos, giro=False, fuera=False):      # la H: una A y encima un punto, puesto por distancia o casando dos puntos suyos
        def c(f, gs, nom):
            from fontTools.ttLib.tables._g_l_y_f import Glyph, GlyphComponent
            x, a, k = Glyph(), GlyphComponent(), GlyphComponent()
            pa, pk = (list(gs[nom[q]].getCoordinates(gs)[0]) for q in "AL")
            m = [[-1, 0], [0, 1]] if giro else [[1, 0], [0, 1]]
            a.glyphName, a.x, a.y, a.flags = nom["A"], 50, 0, 4
            k.glyphName, k.flags, k.transform = nom["L"], 4, m
            if puntos:
                k.firstPt, k.secondPt = 200 if fuera else 2, 1
            else:
                k.x, k.y = 50 + pa[2][0] - round(pk[1][0] * m[0][0]), pa[2][1] - round(pk[1][1] * m[1][1])
            x.numberOfContours, x.components = -1, [a, k]
            f["hmtx"].metrics[nom["H"]] = 700, 50
            gs[nom["H"]] = x
            x.xMin, x.yMin, x.xMax, x.yMax = 50, 0, 700, 900
        return retoca(c)
    def loca_corta():
        z = bytearray(danada(""))
        i = z.index(b"loca", 12)
        z[i + 12:i + 16] = struct.pack(">I", 4)
        return bytes(z)

    def danada(que):               # la H, byte a byte: una caja y lo que se estropea; la I, siempre con marcas de mas
        def simple(xy, sobran=0):  # contornos de cuatro puntos, con las coordenadas en 16 bits
            k, x, y, ant = len(xy) // 4, b"", b"", (0, 0)
            for p in xy:
                x, y, ant = x + struct.pack(">h", p[0] - ant[0]), y + struct.pack(">h", p[1] - ant[1]), p
            marcas = b"\1" * (len(xy) - 1) + (bytes((9, sobran)) if sobran else b"\1")
            return struct.pack(">5h", k, 100, 0, 500, 700) + struct.pack(f">{k}H", *range(3, 4 * k, 4)) + b"\0\0" + marcas + x + y

        def c(f, gs, nom):
            from fontTools.ttLib.tables._g_l_y_f import Glyph
            una = [(100, 0), (100, 700), (500, 700), (500, 0)]
            pieza = lambda q, marcas: struct.pack(">HHbb", marcas, f.getGlyphID(nom[q]), 0, 0)
            cab = struct.pack(">5h", -1, 100, 0, 500, 700)
            gs[nom["I"]] = Glyph(simple(una, 5))
            gs[nom["H"]] = Glyph({"": simple(una), "lejos": simple(una + [(x, y - 40000) for x, y in ((30000, 20000), (60000, 40000), (60500, 40000), (60500, 39000))]),
                                  "marcas": simple(una, 5), "pieza": cab + pieza("L", 0x22) + pieza("I", 2),
                                  "cortado": cab + pieza("L", 0x22) + pieza("L", 0x82)}[que])
            f["hmtx"].metrics[nom["H"]] = f["hmtx"].metrics[nom["I"]] = 700, 100
        return retoca(c)

    def unicode0(var):             # solo con cmap de plataforma 0, y sin nombres
        def c(f, gs, nom):
            from fontTools.ttLib.tables._c_m_a_p import CmapSubtable
            v = CmapSubtable.newSubtable(4)
            v.platformID, v.platEncID, v.language, v.cmap = 0, 3, 0, dict(f.getBestCmap())
            f["cmap"].tables, f["post"].formatType = [v], 3.0
            if var:
                v = CmapSubtable.newSubtable(14)
                v.platformID, v.platEncID, v.language, v.cmap, v.uvsDict = 0, 5, 0, {}, {0xFE00: [(65, None)]}
                f["cmap"].tables.append(v)
        return retoca(c)

    ancho_seac = {"Type 1": 500, "CFF": 570}

    def seac(d, clase, texto):     # la e con acento mide lo que dice ella, y no lo que su acento
        if clase == "CFF":
            fd = descriptor(d, 32, "FontFile3", cff_a_mano((("e", "500 50 0 rmoveto 350 hlineto 400 vlineto -350 hlineto"), ("acute", "300 100 500 rmoveto 100 hlineto 60 150 rlineto -100 hlineto"),
                                                            ("eacute", "570 130 0 101 194"))), "/Subtype/Type1C")
        else:
            t = tipo1_a_mano()
            fd = descriptor(d, 32, "FontFile", t[0], f"/Length1 {t[1]}/Length2 {t[2]}/Length3 {t[3]}")
        q = d.obj(f"<</Type/Font/Subtype/Type1/BaseFont/Mano/Encoding/WinAnsiEncoding/FontDescriptor {fd}>>")
        return f"BT /{d.res('Font', q)} 40 Tf 10 30 Td {texto} ET"

    def tipo3(d, texto):           # la b esta, pero es un diccionario sin programa
        q = d.obj(f"<</Type/Font/Subtype/Type3/FontBBox[0 0 1 1]/FontMatrix[1 0 0 1 0 0]/CharProcs<</a {d.flujo('', '1 0 0 0 1 1 d1 0 0 .8 1 re f')}/b<</Length 0>>"
                  f"/c {d.flujo('', '1 0 0 0 1 1 d1 0 0 .5 .5 re f')}>>/Encoding<</Differences[97/a/b/c]>>/FirstChar 97/LastChar 99/Widths[1 1 1]>>")
        return f"BT /{d.res('Font', q)} 14 Tf 2 30 Td {texto} ET"

    def indice(xs):
        q, o = 1, b""
        for x in [b"", *xs]:
            q += len(x)
            o += struct.pack(">I", q)
        return struct.pack(">HB", len(xs), 4) + o + b"".join(xs) if xs else b"\0\0"

    def cff_suelta(cs, ros, enc):   # charset y codificacion: los datos, o el numero de una de la norma
        num = lambda v: b"\x1d" + struct.pack(">i", v)
        cab = b"\1\0\4\4" + indice([b"X"])
        fin = indice([]) + indice([])
        pos = lambda z, x: x if isinstance(x, int) else z
        top = b""
        for _ in range(2):
            a = len(cab) + len(indice([top or bytes(18)])) + len(fin)
            c = a + (0 if isinstance(ros, int) else len(ros))
            e = c + (0 if isinstance(enc, int) else len(enc))
            top = num(pos(a, ros)) + b"\x0f" + num(pos(c, enc)) + b"\x10" + num(e) + b"\x11"
        return cab + indice([top]) + fin + b"".join(x for x in (ros, enc) if isinstance(x, bytes)) + indice(cs)

    def caja(x):                   # 100 0 rmoveto x hlineto 600 vlineto -x hlineto endchar
        return b"".join(b"\x1c" + struct.pack(">h", v) + o for v, o in ((100, b""), (0, b"\x15"), (x, b"\x06"), (600, b"\x07"), (-x, b"\x06"))) + b"\x0e"

    def una_cff(d, t, enc, texto):
        q = d.obj(f"<</Type/Font/Subtype/Type1/BaseFont/X/FirstChar 0/LastChar 255/Widths[{'600 ' * 256}]{enc}/FontDescriptor {descriptor(d, 4, 'FontFile3', t, '/Subtype/Type1C')}>>")
        return f"BT /{d.res('Font', q)} 40 Tf 10 30 Td {texto} Tj ET"

    def suplementos(d, k, veces):  # el charset, de glifo en glifo; casi todos los codigos piden uno que no esta, y la A, el 34
        ros = b"\1" + b"".join(struct.pack(">HB", 34 if i == 1 else 1000 + i % 50, 0) for i in range(1, k))
        enc = b"\x80\0" + bytes([veces]) + b"".join(struct.pack(">BH", c, 34 if c == 65 else 60000) for c in ([65] if veces == 1 else range(1, 256)))
        return una_cff(d, cff_suelta([b"\x0e", caja(300)] + [b"\x0e"] * (k - 2), ros, enc), "", "(A)")

    def experta(d, enc, texto):    # glifo i, una caja de ancho 4 i: la 16 es zerooldstyle, y en la codificacion Expert, el codigo 48
        return una_cff(d, cff_suelta([b"\x0e"] + [caja(20 * i) for i in range(1, 30)], 1, 1), enc, texto)

    def anchuras(d, veces):        # de punta a punta, y encima unos trozos y una lista
        o, w, nom = datos()
        g = [o.index(nom[c]) for c in "LAO"]
        t = margen(0)
        fd = descriptor(d, 4, "FontFile2", t, f"/Length1 {len(t)}")
        v = d.obj("[" + "0 65535 300 " * veces + f"0 65535 500 {g[0]} 700 650 {g[1]}[720] {g[2]} {g[2]} 760]")
        h = d.obj(f"<</Type/Font/Subtype/CIDFontType2/BaseFont/X/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/FontDescriptor {fd}/DW 600/W {v}/CIDToGIDMap/Identity>>")
        q = d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/X/Encoding/Identity-H/DescendantFonts[{h}]>>")
        return f"BT /{d.res('Font', q)} 40 Tf 10 30 Td <{''.join(f'{k:04x}' for k in g[:2])}> Tj ET"

    def verticales(d, veces):      # de punta a punta, por trozos, otra vez de punta a punta, y encima las letras
        o, w, nom = datos()
        g = [o.index(nom[c]) for c in "LA"]
        t = margen(0)
        fd = descriptor(d, 4, "FontFile2", t, f"/Length1 {len(t)}")
        v = d.obj("[" + ("0 65535 -300 0 0 5 600 -900 9 9 300 70000 -200 1 1 " * veces) + f"0 65535 -1000 0 900 {g[1]} {g[1]} -700 200 650]")
        h = d.obj(f"<</Type/Font/Subtype/CIDFontType2/BaseFont/X/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/FontDescriptor {fd}/DW 600/W2 {v}/CIDToGIDMap/Identity>>")
        q = d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/X/Encoding/Identity-V/DescendantFonts[{h}]>>")
        return f"BT /{d.res('Font', q)} 36 Tf 20 88 Td <{''.join(f'{k:04x}' for k in g)}> Tj ET"

    def superindices(d, enc, dentro):      # los de WinAnsi, en una fuente del sistema o en una CFF con esos nombres
        fd = ""
        if dentro:
            alto = {"twosuperior": 700, "threesuperior": 450, "onesuperior": 200}
            t = cff_a_mano(tuple((k, f"600 50 0 rmoveto 400 hlineto {v} vlineto -400 hlineto") for k, v in alto.items()))
            fd = f"/FontDescriptor {descriptor(d, 32, 'FontFile3', t, '/Subtype/Type1C')}"
        q = d.obj(f"<</Type/Font/Subtype/Type1/BaseFont/{'Mano' if dentro else 'Helvetica'}/Encoding{enc}{fd}>>")
        return f"BT /{d.res('Font', q)} 40 Tf 10 30 Td (\\262\\263\\271) Tj ET"

    def tipo0(d, enc, g, sitio, veces=1, dentro=True, mas=""):     # las letras g con la Noto por CID, en tantas fuentes iguales
        fd = descriptor(d, 4, "FontFile2" if dentro else "", margen(0) if dentro else None, f"/Length1 {len(margen(0))}")
        o = "BT "
        for _ in range(veces):
            h = d.obj(f"<</Type/Font/Subtype/CIDFontType2/BaseFont/{'X' if dentro else 'Arial'}/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/FontDescriptor {fd}/DW 600>>")
            q = d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/{'X' if dentro else 'Arial'}/Encoding {enc}{mas}/DescendantFonts[{h}]>>")
            o += f"/F{q.split()[0]} 36 Tf 1 0 0 1 {sitio} Tm <{''.join(f'{k:04x}' for k in g)}> Tj "
            d.rec.setdefault("Font", {})[f"F{q.split()[0]}"] = q
        return o + "ET"

    la = [datos()[0].index(datos()[2][c]) for c in "LA"]

    def muchos_cid(d, veces, fuentes):     # un CMap con el mismo tramo entero muchas veces, y encima el de las dos letras
        d.limite = 15
        cm = "1 begincodespacerange <0000> <ffff> endcodespacerange\n9 begincidrange\n" + "<0000><ffff>0\n" * veces + f"<0041><0050>{la[1] - 1}\n<0041><0041>{la[0]}\nendcidrange"
        return tipo0(d, d.flujo("/Type/CMap/CMapName/X", cm, True), [0x41, 0x42], "10 30", fuentes)

    def muchos_uni(d, veces):              # lo mismo, en el /ToUnicode de una sin incrustar
        d.limite = 8
        tu = d.flujo("", "1 beginbfrange\n" + "<0000><ffff><0041>\n" * veces + "endbfrange", True)
        return tipo0(d, "/Identity-H", [0, 1], "10 30", 1, False, f"/ToUnicode {tu}")

    def tipo3_faltan(d, k):                # k letras que no estan, en una fuente con otros tantos programas
        d.limite = 10
        f = d.flujo("", "1 0 0 0 1 1 d1 0 0 .5 1 re f")
        q = d.obj(f"<</Type/Font/Subtype/Type3/FontBBox[0 0 1 1]/FontMatrix[1 0 0 1 0 0]/CharProcs<<{''.join(f'/x{i} {f}' for i in range(k))}/a {f}>>"
                  "/Encoding<</Differences[65/falta 97/a]>>/FirstChar 97/LastChar 97/Widths[1]>>")
        return f"BT /{d.res('Font', q)} 40 Tf 10 30 Td ({'A' * k}a) Tj ET"

    def cff_cid(d, k, largo, g):           # el glifo i es el rectangulo del FD i % 3, que lo tiene de subrutina; antes, todos los demas, y tapados
        d.limite = 12
        num = lambda *v: b"".join(b"\x1d" + struct.pack(">i", x) for x in v)
        cab = b"\1\0\4\4" + indice([b"X"])
        medio = indice([b"Adobe", b"Identity"]) + indice([])
        ros = b"\2" + struct.pack(">HH", 1, k - 2)
        sel = b"\3" + struct.pack(">H", k) + b"".join(struct.pack(">HB", i, i % 3) for i in range(k)) + struct.pack(">H", k)
        cs = indice([b"\x20\x0a\x0e"] * k)              # 0 callsubr endchar
        top = lambda *v: indice([num(391, 392, 0) + b"\x0c\x1e" + num(v[0]) + b"\x0f" + num(v[1]) + b"\x11" + num(v[2]) + b"\x0c\x24" + num(v[3]) + b"\x0c\x25"])
        a = len(cab) + len(top(0, 0, 0, 0)) + len(medio)
        c = a + len(ros) + len(sel)
        o, fds, pr = c + len(cs), [], b""
        for x in (150, 300, 450):
            p_ = b"\x8b\x14" * largo
            p_ += num(len(p_) + 6) + b"\x13"
            fds.append(num(len(p_), o + len(pr)) + b"\x12")
            pr += p_ + indice([caja(x)[:-1] + b"\x0b"])
        t = cab + top(a, c, o + len(pr), a + len(ros)) + medio + ros + sel + cs + pr + indice(fds)
        fd = descriptor(d, 4, "FontFile3", t, "/Subtype/CIDFontType0C")
        h = d.obj(f"<</Type/Font/Subtype/CIDFontType0/BaseFont/X/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/FontDescriptor {fd}/DW 600>>")
        q = d.res("Font", d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/X/Encoding/Identity-H/DescendantFonts[{h}]>>"))
        todos = "".join(f"{i:04x}" for i in range(1, k))
        return f"BT /{q} 1 Tf .001 0 0 1 10 30 Tm <{todos}> Tj ET 1 g 0 0 90 90 re f 0 g BT /{q} 40 Tf 5 30 Td <{''.join(f'{i:04x}' for i in g)}> Tj ET"

    return [
        *((f"compuesto por puntos{', girado' * q}", lambda d, q=q: tt(d, acento(True, q), "H"), lambda d, q=q: tt(d, acento(False, q), "H")) for q in (False, True)),
        ("compuesto por puntos que no existen: sin letra", lambda d: tt(d, acento(True, fuera=True), "HL"), lambda d: tt(d, margen(0), "L", 38)),
        ("una loca que dice ser mas corta de lo que piden los glifos", lambda d: tt(d, loca_corta(), "HL"), lambda d: tt(d, danada(""), "HL")),
        ("un contorno danado que pasa de 16 bits: el resto de la letra, en su sitio", lambda d: tt(d, danada("lejos"), "HL"), lambda d: tt(d, danada(""), "HL")),
        *((f"{q}: sin letra", lambda d, k=k: tt(d, danada(k), "HL"), lambda d: tt(d, margen(0), "L", 38))
          for q, k in (("mas marcas que puntos", "marcas"), ("compuesto con una pieza rota", "pieza"), ("compuesto con la ultima pieza cortada", "cortado"))),
        ("compuesto con las distancias a escala", lambda d: tt(d, escalado(400, 0x804), "H"), lambda d: tt(d, escalado(200, 4), "H")),
        ("cmap de Unicode con la tabla de variantes detras", lambda d: tt(d, unicode0(True), "LA"), lambda d: tt(d, unicode0(False), "LA")),
        *((f"acento con seac y sin /Widths, {q}", lambda d, q=q: seac(d, q, "(\\351D) Tj"), lambda d, q=q: seac(d, q, f"(\\351) Tj {n(ancho_seac[q] * .04)} 0 Td (D) Tj")) for q in ancho_seac),
        ("Type 3 con una letra que no se lee: las demas, en su sitio", lambda d: tipo3(d, "(abc) Tj [(ab) 0 (c)] TJ"), lambda d: tipo3(d, "[(a) -1000 (c) 0 (a) -1000 (c)] TJ")),
        ("CFF con muchos glifos y suplementos que no estan", lambda d: suplementos(d, 65535, 255), lambda d: suplementos(d, 40, 1)),
        ("CFF con el charset Expert: por nombre y por codigo", lambda d: experta(d, "/Encoding<</Differences[65/zerooldstyle]>>", "(A)"), lambda d: experta(d, "", "(0)")),
        ("un /W con el mismo tramo entero muchas veces", lambda d: anchuras(d, 3000), lambda d: anchuras(d, 1)),
        ("un /W2 con el mismo tramo entero muchas veces, y trozos encima", lambda d: verticales(d, 20000), lambda d: verticales(d, 0)),
        ("margen de hmtx que no es el de la letra", lambda d: tt(d, margen(300), "LA"), lambda d: tt(d, margen(0), "LA", 22)),
        ("margen de hmtx en un compuesto", lambda d: tt(d, compuesto(200, 90), "H"), lambda d: tt(d, compuesto(110, 0), "H")),
        ("compuesto con las medidas de una pieza", lambda d: tt(d, compuesto(200, 90, True), "H"), lambda d: tt(d, compuesto(200, 0), "H")),
        *((f"superindices de WinAnsi, {'en una CFF' if q else 'sin incrustar'}", lambda d, q=q: superindices(d, "/WinAnsiEncoding", q),
           lambda d, q=q: superindices(d, "<</Differences[178/twosuperior/threesuperior 185/onesuperior]>>", q)) for q in (True, False)),
        *((f"CMap con un nombre que no existe, {q}", lambda d, q=q, z=z: tipo0(d, f"/Raro-{q}", la, z), lambda d, q=q, z=z: tipo0(d, f"/Identity-{q}", la, z))
          for q, z in (("H", "10 30"), ("V", "40 88"))),
        ("un CMap con el mismo tramo entero muchas veces, en muchas fuentes", lambda d: muchos_cid(d, 90000, 80), lambda d: tipo0(d, "/Identity-H", la, "10 30", 80)),
        ("un /ToUnicode con el mismo tramo entero muchas veces", lambda d: muchos_uni(d, 3000000), lambda d: muchos_uni(d, 1)),
        ("Type 3 con muchas letras que no estan", lambda d: tipo3_faltan(d, 25000), lambda d: "10 30 20 40 re f"),
        ("CFF por CID con muchos tramos en /FDSelect y unos /Private largos", lambda d: cff_cid(d, 60000, 49000, (30000, 30001, 30002)), lambda d: cff_cid(d, 40, 1, (3, 4, 5))),
    ]


def casos_knockout():
    """Grupos dentro de un grupo /K true (11.4.6 y 11.4.8): lo de dentro se funde con lo que habia al empezar el de fuera, y quita lo de debajo por su
    forma, no por su opacidad. Al azar y con todo mezclado, norma.py."""
    F, D, E = np.array([.9, .8, .4]), np.array([.2, .6, .8]), np.array([.6, .4, .9])          # el fondo, lo de debajo y lo de encima
    lleno = lambda c, x="0 0 90 90": f"{ns(*c)} rg {x} re f "
    est = {"H": "<</ca .5>>", "M": "<</BM/Multiply>>", "L": "<</BM/Luminosity>>", "HM": "<</ca .5/BM/Multiply>>", "C": "<</ca 0>>", "A": "<</ca .5/AIS true>>", "T": "<</ca .5/CA .5>>"}
    gr = lambda i, k: f"/Group<</S/Transparency{'/I true' * i}{'/K true' * k}>>"
    igual = lambda c: tuple(int(round(v * 255)) for v in c)
    luz = lambda c: float(c @ np.array([.3, .59, .11]))
    lumi = F + luz(E) - luz(F)
    lumi = luz(lumi) + (lumi - luz(lumi)) * min(1, (1 - luz(lumi)) / max(lumi.max() - luz(lumi), 1e-9))

    def caso(d, dentro, i, k, fuera=0, gs="", debajo=lleno(D)):          # dentro: contenido del de dentro, o quien lo hace
        c = dentro(d) if callable(dentro) else dentro
        x = c if i is None else d.form(c, mas=gr(i, k), rec={**d.rec, "ExtGState": {**d.rec.get("ExtGState", {}), **est}})
        cont = debajo + gs + (x if i is None else d.do(x))
        return lleno(F) + d.do(d.form(cont, mas=gr(fuera, 1), rec={**d.rec, "ExtGState": {**d.rec.get("ExtGState", {}), **est}}))

    def suave(d):
        g = d.form(".5 g 0 0 90 90 re f", mas="/Group<</S/Transparency/CS/DeviceGray>>")
        return d.gs(f"<</SMask<</S/Luminosity/G {g}>>>>")

    def imagen(d, mas):
        return f"q 90 0 0 90 0 0 cm {d.do(d.flujo('/Subtype/Image/Width 1/Height 1/BitsPerComponent 8/ColorSpace/DeviceRGB' + mas, bytes(igual(E)), False))}Q "
    con_suave = lambda d: imagen(d, "/SMask " + d.flujo("/Subtype/Image/Width 1/Height 1/BitsPerComponent 8/ColorSpace/DeviceGray", b"\x80", False))
    agujero = lambda d: imagen(d, "/Mask " + d.flujo("/Subtype/Image/ImageMask true/Width 1/Height 1/BitsPerComponent 1", b"\x80", False))
    estampa = lambda d: "q 90 0 0 90 0 0 cm " + d.do(d.flujo("/Subtype/Image/ImageMask true/Width 1/Height 1/BitsPerComponent 1", b"\x80", False)) + "Q "

    def patron(d, k=60, h=0, mas="", largo=0):       # celdas de k, o de k x h, con tantos operadores de sobra
        h = h or k
        q = d.flujo(f"/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 {k} {h}]/XStep {k}/YStep {h}/Resources<</ExtGState<</H<</ca .5{mas}>>>>>>",
                    "q Q " * largo + f"/H gs {ns(*E)} rg 0 0 {k} {h} re f")
        return f"/Pattern cs /{d.res('Pattern', q)} scn 0 0 90 90 re f "

    def hondo(d):                            # tres, uno dentro de otro, y el del medio tambien knockout
        x = d.form("/H gs " + lleno(E), mas=gr(0, 0), rec={"ExtGState": est})
        return lleno(D) + d.do(x)
    medio, cuarto = igual((F + E) / 2), igual(.75 * F + .25 * E)
    clase = lambda i, k: ("aislado" if i else "no aislado") + ", knockout" * k
    casos = []
    for fuera in (0, 1):
        for i in (0, 1):
            for k in (0, 1):
                q = f"un grupo {clase(i, k)} en un knockout {clase(fuera, 0)}"
                solo = i or fuera            # sin nada debajo con que fundirse
                for nom, c, v in (("opacidad", "/H gs ", (F + E) / 2), ("Multiply", "/M gs ", E if solo else F * E), ("Luminosity", "/L gs ", E if solo else lumi),
                                  ("opacidad y Multiply", "/HM gs ", (F + (E if solo else F * E)) / 2), ("opacidad 0", "/C gs ", F), ("opacidad con /AIS", "/A gs ", (D + E) / 2)):
                    casos.append((f"{q}: {nom}", lambda d, a=(c + lleno(E), i, k, fuera): caso(d, *a), igual(v)))
    casos += [(f"dentro de un knockout, {q}", lambda d, a=a: caso(d, *a), v) for q, v, a in (
        ("la opacidad del grupo por la de dentro", cuarto, ("/H gs " + lleno(E), 0, 0, 0, "/H gs ")),
        ("el grupo entero en Multiply", igual(F * E), (lleno(E), 1, 0, 0, "/M gs ")),
        ("un grupo con mascara suave dentro", medio, (lambda d: suave(d) + lleno(E), 0, 0)),
        ("tres grupos", medio, (hondo, 0, 1)),
        ("tres grupos, el del medio sin knockout", igual((D + E) / 2), (hondo, 0, 0)),
        ("un grupo con una imagen con /SMask", igual(F * (127 / 255) + E * (128 / 255)), (con_suave, 0, 0)),
        ("una imagen con /SMask", igual(F * (127 / 255) + E * (128 / 255)), (con_suave, None, 0)),
        ("una imagen que su /Mask quita", igual(D), (agujero, None, 0)),
        ("un grupo con una imagen que su /Mask quita", igual(D), (agujero, 0, 0)),
        ("una mascara de estampar que no deja pasar", igual(D), (estampa, None, 0)),
        ("un patron con opacidad en la celda", medio, (patron, None, 0)),
        ("un grupo con un patron con opacidad en la celda", medio, (patron, 0, 0)),
        *((f"un patron con opacidad en {que}", v, (lambda d, a=a: patron(d, *a), None, 0)) for que, v, a in (
            ("miles de celdas", medio, (1.6,)), ("miles de celdas en fila", medio, (90, .03)), ("miles de celdas de medio pixel", medio, (.25,)),
            ("celdas de mucho contenido", medio, (45, 0, "", 900000)), ("celdas que se funden", igual((F + F * E) / 2), (45, 0, "/BM/Multiply")),
            ("celdas de mucho contenido que se funden", igual((F + F * E) / 2), (45, 0, "/BM/Multiply", 900000)))),
        ("un grupo con un patron con opacidad en miles de celdas", medio, (lambda d: patron(d, 1.6), 0, 0)),
        ("un grupo con relleno y trazo", medio, (f"/T gs {ns(*D)} rg {ns(*E)} RG 180 w 0 0 90 90 re B ", 0, 0)),
        ("un formulario sin grupo", medio, (lambda d: d.do(d.form(lleno(D) + "/H gs " + lleno(E), rec={"ExtGState": est})), None, 0)),
        ("un formulario sin grupo, en otro grupo", igual(((F + D) / 2 + E) / 2), (lambda d: d.do(d.form("/H gs " + lleno(D) + lleno(E), rec={"ExtGState": est})), 0, 0)))]
    return casos


# ------------------------------------------------------------------ casos propios, sin PDFium
def casos_tintas():
    """/DefaultGray, /DefaultRGB y /DefaultCMYK con tintas, y mallas en las que se interpola la tinta y no el color."""
    V, L = (0, 255, 0), "0 0 90 90 re f"
    fn = lambda d, n, c: d.flujo(f"/FunctionType 4/Domain[{'0 1 ' * n}]/Range[0 1 0 1 0 1]", c)
    lejos = "".join(f".5 g {100 + k % 7} {100 + k // 7 % 9} 1 1 re f\n" for k in range(40000))     # da para los hilos

    def con(d, c, mas=None, cs=None, solo=("Gray", "RGB", "CMYK")):
        """El gris, la b o la k, de verde."""
        z = {"Gray": f"[/Separation/A/DeviceRGB {fn(d, 1, '{ 0 exch 0 }')}]", "RGB": f"[/DeviceN[/A/B/C]/DeviceRGB {fn(d, 3, '{ exch pop exch pop 0 exch 0 }')}]",
             "CMYK": f"[/DeviceN[/A/B/C/D]/DeviceRGB {fn(d, 4, '{ 4 1 roll pop pop pop 0 exch 0 }')}]"}
        return d.do(d.form(c, rec={"ColorSpace": {**{"Default" + q: z[q] for q in solo}, **(cs or {})}, **(mas or {})}))

    def circulo(d):
        f = fn(d, 3, "{ }")
        return d.do(d.form(f".2 .4 .6 rg {L}", rec={"ColorSpace": {"DefaultRGB": d.obj(f"[/DeviceN[/A/B/C]{d.k + 1} 0 R {f}]")}}))

    def imagen(d, cs, z):
        return {"XObject": {"I": d.flujo(f"/Subtype/Image/Width 1/Height 1/BitsPerComponent 8/ColorSpace {cs}", z, False)}}
    pinta, casos = "90 0 0 90 0 0 cm /I Do", []
    for q, g, x, z in (("Gray", "g", "1", "ff"), ("RGB", "rg", "1 0 1", "ff00ff"), ("CMYK", "k", "0 0 0 1", "000000ff")):
        dev, z = "/Device" + q, bytes.fromhex(z)
        eje = f"<</ShadingType 2/ColorSpace{dev}/Coords[0 0 90 0]/Function<</FunctionType 2/Domain[0 1]/C0[{x}]/C1[{x}]/N 1>>>>"
        casos += [(f"/Default{q}, {k}", (lambda d, c=c, m=m, cs=cs: con(d, c, m and m(d), cs)), V) for k, c, m, cs in (
            (g, f"{x} {g} {L}", None, None), (g.upper(), f"{x} {g.upper()} 90 w 0 45 m 90 45 l S", None, None),
            ("cs", f"{dev} cs {x} sc {L}", None, None), ("CS", f"{dev} CS {x} SC 90 w 0 45 m 90 45 l S", None, None),
            ("cs con un nombre", f"/N cs {x} sc {L}", None, {"N": dev}), ("entre mucho dibujo", f"{lejos}{x} {g} {L} {lejos}", None, None),
            ("imagen", pinta, lambda d, dev=dev, z=z: imagen(d, dev, z), None), ("paleta", pinta, lambda d, dev=dev, z=z: imagen(d, f"[/Indexed{dev} 0<{z.hex()}>]", b"\0"), None),
            ("imagen en linea", f"90 0 0 90 0 0 cm BI /W 1/H 1/BPC 8/CS /{'G' if q == 'Gray' else q}/F/AHx ID {z.hex()}> EI", None, None),
            ("sombreado", "/S sh", lambda d, e=eje: {"Shading": {"S": e}}, None),
            ("patron sin color", f"/P cs {x} /Q scn {L}", lambda d: {"Pattern": {"Q": d.flujo("/PatternType 1/PaintType 2/TilingType 1/BBox[0 0 9 9]/XStep 9/YStep 9/Resources<<>>", "0 0 9 9 re f")}},
             {"P": f"[/Pattern{dev}]"}))]
    color = "[/CalRGB<</WhitePoint[.95 1 1.09]/Gamma[3 3 3]>>]"
    casos += [
        ("el alternativo de una tinta tambien pasa por /DefaultRGB", lambda d: con(d, f"/T cs 1 scn {L}", None, {"T": f"[/Separation/T/DeviceRGB {fn(d, 1, '{ dup 0 exch }')}]"}), V),
        ("/DefaultRGB apoyado en si mismo, como sin el", circulo, (51, 102, 153)),
        ("/DefaultRGB no se sustituye a si mismo", lambda d: con(d, f"1 0 1 rg {L}", solo=("RGB",)), V),
        ("/DefaultRGB no pasa a un formulario con otros recursos", lambda d: con(d, "/F Do", {"XObject": {"F": d.form(f".2 .4 .6 rg {L}")}}), (51, 102, 153)),
        ("y al volver de el sigue valiendo", lambda d: con(d, f"/F Do 1 0 1 rg {L}", {"XObject": {"F": d.form(f".2 .4 .6 rg {L}")}}), V),
        ("/DefaultRGB CalRGB, como sin el", lambda d: d.do(d.form(f".2 .4 .6 rg {L}", rec={"ColorSpace": {"DefaultRGB": color}})), (51, 102, 153)),
        ("/DefaultRGB con otras tintas de las que hacen falta", lambda d: d.do(d.form(f".2 .4 .6 rg {L}", rec={"ColorSpace": {
            "DefaultRGB": f"[/Separation/A/DeviceRGB {fn(d, 1, '{ 0 exch 0 }')}]"}})), (51, 102, 153)),
    ]

    # de lado a lado va la primera tinta de 0 a 1, y las demas al reves: en el centro, verde, y en los bordes no. Con «rangos», los de /Decode;
    # «sube» es lo que hacen las demas
    def malla(d, tipo, n, cs, funcion=False, rangos=None, sube=False, grande=False):
        alto = 255 if cs[:9] == "[/Indexed" else 1
        cs = "/DeviceRGB" if funcion else cs
        pon = lambda x, y: bytes((255 * x, 255 * y))
        col = lambda x: bytes([255 * x] + [255 * x if sube else 255 - 255 * x] * (n - 1))
        if grande:                                       # la misma, en 230 x 230 celdas: por los hilos
            z = b"".join(struct.pack(">HH", round(x * 65535 / 230), round(y * 65535 / 230)) + bytes([round(x * 255 / 230)] + [round(255 * (x if sube else 230 - x) / 230)] * (n - 1))
                         for y in range(231) for x in range(231))
            return f"/{d.res('Shading', d.flujo(f'/ShadingType 5/ColorSpace{cs}/BitsPerCoordinate 16/BitsPerComponent 8/VerticesPerRow 231/Decode[0 90 0 90 {rangos or f'0 {alto} ' * n}]', z, False))} sh"
        if tipo < 6:
            pts = ((0, 0), (1, 0), (0, 1), (1, 0), (0, 1), (1, 1)) if tipo == 4 else ((0, 0), (1, 0), (0, 1), (1, 1))
            z = b"".join((b"\0" if tipo == 4 else b"") + pon(x, y) + col(x) for x, y in pts)
        else:
            t = [0, 1 / 3, 2 / 3, 1]
            borde = [(0, y) for y in t] + [(x, 1) for x in t[1:]] + [(1, y) for y in t[2::-1]] + [(x, 0) for x in t[2:0:-1]]
            borde += [(1 / 3, 1 / 3), (1 / 3, 2 / 3), (2 / 3, 2 / 3), (2 / 3, 1 / 3)] * (tipo == 7)
            z = b"\0" + b"".join(bytes((round(255 * x), round(255 * y))) for x, y in borde) + col(0) * 2 + col(1) * 2
        k = f"/ShadingType {tipo}/ColorSpace{cs}/BitsPerCoordinate 8/BitsPerComponent 8/BitsPerFlag 8/VerticesPerRow 2/Decode[0 90 0 90 {rangos or f'0 {alto} ' * n}]"
        k += f"/Function {fn(d, 1, escalon)}" if funcion else ""
        return f"/{d.res('Shading', d.flujo(k, z, False))} sh"
    escalon = "{ dup .3 lt { pop 1 0 0 } { .7 gt { 0 0 1 } { 0 1 0 } ifelse } ifelse }"
    for tipo in (4, 5, 6, 7):           # los indices de una paleta no se interpolan: pasan a color, y se interpola el color (8.7.4.4)
        casos.append((f"malla de tipo {tipo}, de una paleta", lambda d, t=tipo: malla(d, t, 1, "[/Indexed/DeviceRGB 255<" + "ff0000" * 80 + "00ff00" * 96 + "0000ff" * 80 + ">]", False), (128, 0, 128)))
        casos += [(f"malla de tipo {tipo}, {q}", lambda d, a=(tipo, n), c=c, f=f: malla(d, *a, c(d), f), V) for q, n, c, f in (
            ("de una tinta", 1, lambda d: f"[/Separation/T/DeviceRGB {fn(d, 1, escalon)}]", False),
            ("de una tinta en un DeviceN", 1, lambda d: f"[/DeviceN[/T]/DeviceRGB {fn(d, 1, escalon)}]", False),
            ("de dos tintas", 2, lambda d: f"[/DeviceN[/T/U]/DeviceRGB {fn(d, 2, '{ pop ' + escalon[1:])}]", False),
            ("de cinco tintas", 5, lambda d: f"[/DeviceN[/T/U/V/W/X]/DeviceRGB {fn(d, 5, '{ 1 exch sub 5 1 roll pop pop pop pop ' + escalon[1:])}]", False),
            ("con /Function", 1, lambda d: "", True))]
    # en los espacios CIE se interpola tambien en ellos: en el centro sale el color de enmedio, y en RGB saldria otro
    lab, gris = "[/Lab<</WhitePoint[.9505 1 1.089]/Range[-100 100 -100 100]>>]", (176, 176, 176)
    lineal = "[/CalRGB<</WhitePoint[.9505 1 1.089]/Matrix[.4124 .2126 .0193 .3576 .7152 .1192 .1805 .0722 .9505]>>]"
    icc = lambda d, k, n: f"[/ICCBased {d.flujo(f'/N {n}', perfil(k))}]"
    base = lambda b, x, y: f"[/Indexed{b} 255<{x * 128 + y * 128}>]"
    for tipo in (4, 5, 6, 7, 5.5):
        for q, n, cs, r, sube, c in (
                ("en Lab", 3, lambda d: lab, "72 72 -90 90 0 0", False, gris),
                ("en CalRGB", 3, lambda d: lineal, None, True, (188, 188, 188)), ("en ICCBased de grises", 1, lambda d: icc(d, "gris1.0", 1), None, True, (188, 188, 188)),
                ("de una paleta en Lab", 1, lambda d: base(lab, "b8f280", "b80d80"), None, True, gris),
                ("de una paleta en CalRGB", 1, lambda d: base(lineal, "000000", "ffffff"), None, True, (188, 188, 188)),
                ("de una paleta de tinta", 1, lambda d: base(f"[/Separation/T/DeviceRGB {fn(d, 1, escalon)}]", "00", "ff"), None, True, V),
                ("de una paleta de dos tintas", 1, lambda d: base(f"[/DeviceN[/T/U]/DeviceRGB {fn(d, 2, '{ pop ' + escalon[1:])}]", "0000", "ffff"), None, True, V)):
            if tipo == 5.5 and q.startswith("de una paleta"):
                continue
            casos.append((f"malla de tipo {tipo}, {q}", lambda d, a=(int(tipo), n), cs=cs, k=(False, r, sube, tipo == 5.5): malla(d, *a, cs(d), *k), c))
    casos.append(("malla grande de cinco tintas", lambda d: malla(d, 5, 5, f"[/DeviceN[/T/U/V/W/X]/DeviceRGB {fn(d, 5, '{ 1 exch sub 5 1 roll pop pop pop pop ' + escalon[1:])}]", grande=True), V))
    for ancho, q in ((30, "se ve el fondo donde no llega"), (90, "el fondo no la tapa")):      # el fondo, de verde o de rojo
        def patron(d, ancho=ancho):
            t = fn(d, 2, "{ pop " + escalon[1:])
            z = b"".join(bytes((0, x, y, c, 255 - c)) for x, y, c in ((0, 0, 0), (255, 0, 255), (0, 255, 0), (255, 0, 255), (0, 255, 0), (255, 255, 255)))
            k = f"/ShadingType 4/ColorSpace[/DeviceN[/T/U]/DeviceRGB {t}]/BitsPerCoordinate 8/BitsPerComponent 8/BitsPerFlag 8/Decode[0 {ancho} 0 90 0 1 0 1]"
            m = d.flujo(k + f"/Background[{'.5 0' if ancho < 90 else '0 0'}]", z, False)
            return d.do(d.form(f"/Pattern cs /P scn {L}", rec={"Pattern": {"P": f"<</PatternType 2/Shading {m}>>"}}))
        casos.append((f"malla de dos tintas en un patron: {q}", patron, V))
    for tipo, x in ((1, "/Domain[0 1 0 1]/Matrix[90 0 0 90 0 0]"), (2, "/Coords[0 0 90 0]"), (3, "/Coords[0 45 0 0 45 90]")):
        for q, n, c in (("una tinta", 1, "{ pop }"), ("dos tintas", 2, "{ pop dup 1 exch sub }")):
            def eje(d, tipo=tipo, x=x, n=n, c=c):
                dom = "0 1 0 1" if tipo == 1 else "0 1"
                c = c if tipo == 1 else c.replace("pop ", "") if n > 1 else "{ }"
                g = d.flujo(f"/FunctionType 4/Domain[{dom}]/Range[{'0 1 ' * n}]", c)
                t = fn(d, n, "{ pop " + escalon[1:] if n > 1 else escalon)
                return "/" + d.res("Shading", f"<</ShadingType {tipo}/ColorSpace[/DeviceN[{'/T/U'[:2 * n]}]/DeviceRGB {t}]{x}/Function {g}>>") + " sh"
            casos.append((f"sombreado de tipo {tipo}, de {q}", eje, V))
    return casos


def casos_cortos():
    """Los nombres cortos (/G, /RGB, /CMYK) solo son de dispositivo en las imagenes en linea; en lo demas, antes los de los recursos."""
    V = (0, 255, 0)
    mio = "[/Separation/T/DeviceRGB<</FunctionType 2/Domain[0 1]/C0[1 0 0]/C1[0 1 0]/N 1>>]"
    caja = " 0 0 90 90 re "
    largo = {"G": "Gray", "RGB": "RGB", "CMYK": "CMYK"}
    lejos = "".join(f"0 g {100 + k % 7} {100 + k // 7 % 9} 1 1 re f\n" for k in range(40000))     # fuera de la celda, y da para los hilos

    def con(d, c, mas=None, k=("G", "RGB", "CMYK"), v=mio):
        return d.do(d.form(c, rec={"ColorSpace": {q: v for q in k}, **(mas or {})}))

    def imagen(d, cs, z=b"\xff"):
        return d.flujo(f"/Type/XObject/Subtype/Image/Width 1/Height 1/BitsPerComponent 8/ColorSpace {cs}", z, False)
    en_linea = "90 0 0 90 0 0 cm BI /W 1/H 1/BPC 8/CS %s/F/AHx ID %s> EI"

    def dos(d, v):                                     # la misma imagen, con unos recursos y con otros
        im = {"XObject": {"I": imagen(d, "/RGB", b"\0\xff\0")}}
        c = "90 0 0 90 0 0 cm /I Do"
        return con(d, c, im, v="/DeviceGray") + con(d, c, im, ()) if v else con(d, c, im, ()) + con(d, c, {"XObject": {"I": imagen(d, "/RGB")}})
    casos = []
    for q in ("G", "RGB", "CMYK"):
        casos += [(f"/{q} cs con otro en los recursos", lambda d, q=q: con(d, f"/{q} cs 1 scn{caja}f"), V),
                  (f"/{q} CS con otro en los recursos", lambda d, q=q: con(d, f"/{q} CS 1 SCN 90 w 0 45 m 90 45 l S"), V),
                  (f"/{q} cs entre mucho dibujo menudo", lambda d, q=q: con(d, f"{lejos}/{q} cs 1 scn{caja}f {lejos}"), V),
                  (f"imagen en /{q}, con otro en los recursos", lambda d, q=q: con(d, "90 0 0 90 0 0 cm /I Do", {"XObject": {"I": imagen(d, "/" + q)}}), V),
                  (f"sombreado en /{q}, con otro en los recursos", lambda d, q=q: con(d, "/S sh", {"Shading": {
                      "S": f"<</ShadingType 2/ColorSpace/{q}/Coords[0 0 90 0]/Function<</FunctionType 2/Domain[0 1]/C0[1]/C1[1]/N 1>>>>"}}), V)]
    for q, x, z in (("G", ".5", "80"), ("RGB", "0 1 0", "00ff00"), ("CMYK", "0 0 1 0", "0000ff00")):
        casos += [(f"/{q} cs sin nada en los recursos", lambda d, q=q, x=x: con(d, f"/{q} cs {x} scn{caja}f", None, ()),
                   lambda d, q=q, x=x: con(d, f"/Device{largo[q]} cs {x} scn{caja}f", None, ())),
                  (f"/{q} cs que en los recursos no se entiende", lambda d, q=q, x=x: con(d, f"/{q} cs {x} scn{caja}f", v="[/ICCBased 99999 0 R]"),
                   lambda d, q=q, x=x: con(d, f"/Device{largo[q]} cs {x} scn{caja}f", None, ())),
                  (f"imagen en linea en /{q}, con otro en los recursos", lambda d, q=q, z=z: con(d, en_linea % ("/" + q, z)),
                   lambda d, q=q, z=z: con(d, en_linea % (f"/Device{largo[q]}", z), None, ())),
                  (f"imagen en linea de indices en /{q}, con otro en los recursos", lambda d, q=q, z=z: con(d, en_linea % (f"[/I/{q} 0<{z}>]", "00")),
                   lambda d, q=q, z=z: con(d, en_linea % (f"/Device{largo[q]}", z), None, ()))]
    casos += [("imagen en linea en un espacio de los recursos", lambda d: con(d, en_linea % ("/Mio", "ff"), None, ("Mio",)), V),
              ("la misma imagen en /RGB, con y sin otro en los recursos", lambda d: dos(d, True), V),
              ("dos imagenes en /RGB, y solo la segunda con otro en los recursos", lambda d: dos(d, False), V)]
    return casos


def casos_ei():
    """Imagenes en linea con un « EI » entre sus datos, o con el suyo pegado, y otras con los datos cortados: acaban donde acaba su filtro."""
    import base64
    from PIL import Image
    r = random.Random(5)
    ruido = lambda k: bytes(r.randrange(128, 256) for _ in range(k))
    trampa = b" EI Q 1 0 0 rg 0 0 90 90 re f q "              # lo que veria quien cortara ahi
    dentro = {"": ruido(20) + b" EI " + ruido(168), " y operadores detras": ruido(20) + trampa + ruido(172 - len(trampa))}
    sello = b"q 88 0 0 88 1 1 cm "

    def linea(z, k, tras=b"\nEI", w=8, h=8, cs=b"RGB"):
        # detras, una franja verde y otra imagen: quien se pase de largo se las come
        return (sello + b"BI /W %d/H %d/BPC 8/CS/%s%s ID " % (w, h, cs, k) + z + tras + b" Q 0 1 0 rg 0 0 90 9 re f\n"
                b"q 20 0 0 20 60 60 cm BI /W 1/H 1/BPC 8/CS/G ID \x80 EI Q")

    def fuera(d, z, w=8, h=8, cs="RGB", k=""):
        x = d.flujo(f"/Type/XObject/Subtype/Image/Width {w}/Height {h}/BitsPerComponent 8/ColorSpace/Device{cs}{k}", z, False)
        return sello + b(d.do(x)) + b"Q 0 1 0 rg 0 0 90 9 re f .50196 g 60 60 20 20 re f"

    def guardado(z, antes=b""):                                 # Flate sin comprimir, tras un bloque comprimido con antes
        o = zlib.compressobj(9)
        s = o.compress(antes) + o.flush(zlib.Z_FULL_FLUSH) if antes else b"\x78\x01"
        return s + b"\1" + struct.pack("<HH", len(z), 65535 - len(z)) + z + struct.pack(">I", zlib.adler32(antes + z))

    def partido85(z):                                          # con un EI de los suyos entre blancos
        s = base64.a85encode(z)
        k = s.index(b"EI")
        return s[:k] + b"\nEI " + s[k + 2:] + b"~>"

    def literales(z):                                          # LZW sin mas codigos que los de un byte, con « EI » en medio
        s = "".join(f"{x:09b}" for x in z)
        return int("100000000" + s + "100000001" + "0" * (-(len(s) + 18) % 8), 2).to_bytes((len(s) + 25) // 8, "big")
    ei = f"{int.from_bytes(b' EI ', 'big'):032b}"
    p = next(p for p in range(9) if "1" not in ei[p::9])        # los bits de esos cuatro bytes, repartidos en codigos menores de 256
    cods = "0" * ((9 - p) % 9) + ei
    cods += "0" * (-len(cods) % 9)
    medio = bytes(int(cods[i:i + 9], 2) for i in range(0, len(cods), 9))
    for k in range(8, 40):                                      # y que caigan en un byte entero
        dl = ruido(k) + medio + ruido(192 - k - len(medio))
        if b" EI " in literales(dl):
            break
    assert b" EI " in literales(dl)
    da, df = (next(z for z in (ruido(192) for _ in range(9999)) if b"EI" in base64.a85encode(filtro(z))[8:-8]) for filtro in (bytes, zlib.compress))
    casos = []

    def pon(nom, z, k, sale, tras=b"\nEI"):
        casos.append((f"imagen en linea {nom}", lambda d: linea(z, k, tras), lambda d: fuera(d, sale)))
    for q, z in dentro.items():
        rl = b"\x7f" + z[:128] + b"\x3f" + z[128:]
        pon("sin filtro, con un EI dentro" + q, z, b"", z)
        pon("RunLength, con un EI dentro" + q, rl + b"\x80", b"/F/RL", z)
        pon("RunLength sin su marca y con /L, con un EI dentro" + q, rl, b"/F/RL/L %d" % len(rl), z)
        pon("Flate sin comprimir, con un EI dentro" + q, guardado(z), b"/F/Fl", z)
        pon("Flate sin comprimir y sin su suma, con un EI dentro" + q, guardado(z)[:-4], b"/F/Fl", z)
    z = dentro[""]
    pon("Flate a medias comprimida, con un EI dentro", guardado(z[12:], z[:12]), b"/F/Fl", z)
    pon("LZW, con un EI dentro", literales(dl), b"/F/LZW", dl)
    pon("ASCII85, con un EI dentro", partido85(da), b"/F/A85", da)
    pon("ASCII85 y Flate, con un EI dentro", partido85(zlib.compress(df)), b"/F[/A85/Fl]", df)
    for nom, k, s in (("RunLength", b"/F/RL", rle(z)), ("hexadecimal", b"/F/AHx", binascii.hexlify(z) + b">"), ("ASCII85", b"/F/A85", base64.a85encode(z) + b"~>"),
                      ("Flate", b"/F/Fl", zlib.compress(z)), ("LZW", b"/F/LZW", lzw(z)), ("sin filtro", b"", z)):
        pon(f"{nom}, con el EI pegado", s, k, z, b"EI")
    pon("RunLength sin su marca", rle(z)[:-1], b"/F/RL", z)
    pon("ASCII85 sin su marca", base64.a85encode(z), b"/F/A85", z)
    pon("hexadecimal sin su marca", binascii.hexlify(z), b"/F/AHx", z)
    pon("Flate sin su suma", zlib.compress(z)[:-4], b"/F/Fl", z)
    pon("LZW sin su marca", lzw(z)[:-1], b"/F/LZW", z)
    pon("con un /L que no es", zlib.compress(z), b"/F/Fl/L 7", z)
    g = io.BytesIO()
    Image.fromarray(np.arange(0, 256, 4, np.uint8).reshape(8, 8)).save(g, "JPEG", quality=95)
    g = g.getvalue()
    z = dentro[" y operadores detras"]
    pon("Flate a medias comprimida, con un EI dentro y operadores detras", guardado(z[12:], z[:12]), b"/F/Fl", z)
    pon("Flate a medias comprimida y sin su suma, con un EI dentro y operadores detras", guardado(z[12:], z[:12])[:-4], b"/F/Fl", z)
    # una fila de fax (T.4, de una dimension) que son esos operadores: 12 blancos, 9 negros, 51 blancos...
    carreras = [12, 9, 51, 3, 27, 11, 33, 25, 158, 18, 13, 18, 1, 6, 652, 15, 20, 15, 20, 12, 26, 18, 13, 3, 1492, 7, 652, 7, 28, 3, 22, 3, 53, 10]
    w = sum(carreras)                                         # 3456
    con_ei, blanca = b" EI Q 1 0 0 rg 0 0 90 90 re f q \x40", bytes.fromhex("4da6cd40")
    fila = np.packbits(np.repeat([1 - i % 2 for i in range(len(carreras))], carreras)).tobytes()
    marca = int("000000000001" * 6, 2).to_bytes(9, "big")

    def fax_en(z, h, mas, tras):
        return (sello + b"BI /W %d/H %d/BPC 1/CS/G/F/CCF/DP<</K 0/Columns %d%s>> ID " % (w, h, w, mas) + z + tras + b" Q 0 1 0 rg 0 0 90 9 re f\n"
                b"q 20 0 0 20 60 60 cm BI /W 1/H 1/BPC 8/CS/G ID \x80 EI Q")

    def fax_fuera(d, z, h):
        x = d.flujo(f"/Type/XObject/Subtype/Image/Width {w}/Height {h}/BitsPerComponent 1/ColorSpace/DeviceGray", z, False)
        return sello + b(d.do(x)) + b"Q 0 1 0 rg 0 0 90 9 re f .50196 g 60 60 20 20 re f"
    zf, sf = (blanca + con_ei * 3 + blanca) * 2, (b"\xff" * len(fila) + fila * 3 + b"\xff" * len(fila)) * 2
    for nom, z, mas, tras in (("", zf, b"", b"\nEI"), (" y /Rows", zf, b"/Rows 10", b"\nEI"), (" y su marca", zf + marca, b"", b"\nEI"), (" y el suyo pegado", zf, b"", b"EI")):
        casos.append((f"CCITT en linea, con un EI dentro{nom}", lambda d, a=(z, 10, b"/EncodedByteAlign true" + mas, tras): fax_en(*a), lambda d: fax_fuera(d, sf, 10)))
    com = b"\xff\xfe" + struct.pack(">H", len(trampa) + 2) + trampa
    for nom, s, tras in (("con un EI en un comentario", g[:2] + com + g[2:], b"\nEI"), ("con el EI pegado", g, b"EI"), ("sin su marca", g[:-2], b"\nEI")):
        casos.append((f"JPEG en linea, {nom}", lambda d, s=s, t=tras: linea(s, b"/F/DCT", t, cs=b"G"), lambda d: fuera(d, g, cs="Gray", k="/Filter/DCTDecode")))
    casos.append(("texto con bytes altos detras de una imagen en linea", lambda d: linea(zlib.compress(z), b"/F/Fl", b" EI Q\nBT (\200\201\376) Tj ET q"), lambda d: fuera(d, z)))
    return casos


def casos_fichero():
    """Ficheros mal hechos o guardados por partes, escritos enteros aqui: la pagina tiene que salir verde."""
    V = (0, 255, 0)

    def st(dic, z):
        return b"<<%s/Length %d>>stream\n" % (dic, len(z)) + z + b"\nendstream"

    def ostm(o):
        cab = cue = b""
        for k, x in o.items():
            cab += b"%d %d " % (k, len(cue))
            cue += x + b" "
        return st(b"/Type/ObjStm/N %d/First %d" % (len(o), len(cab)), cab + cue)

    def forma(c):
        return st(b"/Type/XObject/Subtype/Form/BBox[0 0 200 200]", c + b" rg 0 0 200 200 re f")

    def pagina(rec=b"", cont=b"/F Do", mas=b""):       # sin /Resources, los del objeto 5; el 6 es rojo y el 7 verde
        return {1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: st(b"", cont), 6: forma(b"1 0 0"), 7: forma(b"0 1 0"),
                3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Contents 4 0 R%s/Resources<<%s>>>>" % (mas, rec or b"/XObject 5 0 R")}

    def junta(*o):                                     # sin tabla
        return b"%PDF-1.5\n" + b"".join(b"%d 0 obj\n" % k + x + b"\nendobj\n" for k, x in o)

    def cabeceras(antes, *cs):                         # sin tabla, y los objetos 1, 2, 3, 4, 5 y 7 con esas cabeceras
        o = {**pagina(), 5: verde}
        return b"%PDF-1.5\n" + b"".join(c + o[k] + antes for k, c in zip((1, 2, 3, 4, 5, 7), cs)) + b"\ntrailer<</Root 1 0 R>>"

    def con_tabla(o, xstm=b""):                        # el fichero y donde empieza su tabla
        z, en = b"%PDF-1.5\n", {}
        for k, x in o.items():
            en[k] = len(z)
            z += b"%d 0 obj\n" % k + x + b"\nendobj\n"
        w, x, n = len(z), len(z + xstm), max(o) + 1
        z += xstm + b"xref\n0 %d\n" % n + b"".join(b"%010d 00000 n \n" % en[k] if k in en else b"0000000000 65535 f \n" for k in range(n))
        return z + b"trailer\n<</Size %d/Root 1 0 R%s>>\nstartxref\n%d\n%%%%EOF\n" % (n, b"/XRefStm %d" % w if xstm else b"", x), x

    def xstm(num, o, n, mas=b""):                      # tabla en un stream, con todo lo que no diga o por libre
        fil = b"".join(struct.pack(">BIB", *o.get(k, (0, 0, 0))) for k in range(n))
        return b"%d 0 obj\n" % num + st(b"/Type/XRef/Size %d/W[1 4 1]/Root 1 0 R" % n + mas, fil) + b"\nendobj\n"

    def borrada(q):
        o = pagina(b"/XObject<</F 7 0 R>>", mas=b"/Annots[8 0 R]")
        o[8] = b"<</Type/Annot/Subtype/Square/Rect[0 0 200 200]/F 4/AP<</N 6 0 R>>>>"
        z, x = con_tabla(o)
        y = len(z)
        if q == "tabla clasica":
            z += b"xref\n8 1\n0000000000 00001 f \ntrailer\n<</Size 9/Root 1 0 R/Prev %d>>\n" % x
        elif q == "tabla en stream":
            z += b"9 0 obj\n" + st(b"/Type/XRef/Size 10/W[1 4 1]/Index[8 2]/Root 1 0 R/Prev %d" % x, struct.pack(">BIBBIB", 0, 0, 1, 1, y, 0)) + b"\nendobj\n"
        else:                                          # de las que no se vuelcan
            z += xstm(9, {**{k: (1, z.index(b"\n%d 0 obj" % k) + 1, 0) for k in o if k != 8}, 9: (1, y, 0)}, 25000, b"/Prev %d" % x)
        return z + b"startxref\n%d\n%%%%EOF\n" % y

    def mixta(q):                                      # el 5 esta en un object stream: lo sabe /XRefStm, y la clasica lo da por libre
        o = pagina()
        o[8] = ostm({5: verde})
        return con_tabla(o, xstm(9, {5: (2, 8, 0)}, 25000 if q == "grande" else 6))[0]

    def rota(q, buena=False):                          # las anotaciones, en un object stream que no se lee; con otra sana detras, que tapa lo rojo
        o = pagina(b"/XObject<</F %d 0 R>>" % (6 if buena else 7), mas=b"/Annots[20 0 R 5 0 R]" if buena else b"/Annots 21 0 R" if q[0] == "l" else b"/Annots[20 0 R]")
        o[5] = b"<</Type/Annot/Subtype/Square/Rect[0 0 200 200]/F 4/AP<</N 7 0 R>>>>"
        cab, dic = b"20 0 21 4 ", b"/Type/ObjStm/N 2/First 10"
        o[8] = {"sin zlib": st(dic + b"/Filter/FlateDecode", cab + b"null[20 0 R]"), "con un filtro que no existe": st(dic + b"/Filter/Nada", cab + b"null[20 0 R]"),
                "sin diccionario": st(dic, cab + b"null[20 0 R]").replace(b"<<", b"<\x1c", 1), "nulo": b"null"}[q.split(", ")[1]]
        return con_tabla(o, xstm(9, {20: (2, 8, 0), 21: (2, 8, 1)}, 22))[0]

    def no_existe():                                   # detras hay otro 7, que ninguna tabla nombra
        z, x = con_tabla(pagina(b"/ExtGState<</G 900 0 R>>/XObject<</F 7 0 R>>", b"/G gs /F Do"))
        i = z.rindex(b"startxref")
        return z[:i] + b"7 0 obj\n" + forma(b"1 0 0") + b"\nendobj\n" + z[i:]

    def perdida(q):                                    # en el arbol hay algo que la tabla no nombra, pero que esta en el fichero
        o = pagina(b"/XObject<</F 7 0 R>>")
        falta = {30: o[3]}
        kids = b"/Kids[30 0 R]/Count 1"
        if q == "un nodo":
            falta = {30: b"<</Type/Pages/Kids[3 0 R]/Count 1>>"}
        elif q == "un nodo vacio delante":
            falta, kids = {30: b"<</Type/Pages/Kids[]/Count 0>>"}, b"/Kids[30 0 R 3 0 R]/Count 1"
        elif q == "la pagina, sin /Count":
            kids = b"/Kids[30 0 R]"
        else:
            o[3] = o[3].replace(b"/F 7 0 R", b"/F 6 0 R")
        o[2] = b"<</Type/Pages" + kids + b">>"
        z, x = con_tabla(o)
        if q == "la pagina, tabla en stream grande":
            x = len(z)
            z += xstm(9, {**{k: (1, z.index(b"\n%d 0 obj" % k) + 1, 0) for k in o}, 9: (1, x, 0)}, 25000)
            falta = {30000: falta[30]}
            z = z.replace(b"/Kids[30 0 R]/Count 1", b"/Kids[30000 0 R]/Count 1")
            x = z.rindex(b"9 0 obj")
        i = len(z) if z.rfind(b"startxref") < x else z.rindex(b"startxref")
        return z[:i] + b"".join(b"%d 0 obj\n" % k + v + b"\nendobj\n" for k, v in falta.items()) + b"startxref\n%d\n%%%%EOF\n" % x

    def cadena(vueltas, xs=b"", mas=b"", cola=b">>"):      # tablas enlazadas por /Prev; si es una, consigo misma
        z, x = con_tabla(pagina(b"/XObject<</F 7 0 R>>"))
        tabla, y = z[x:z.index(b"trailer", x)], len(z)
        z += xs
        for v in range(vueltas):
            x, prev = len(z), x
            z += tabla + mas + b"trailer\n<</Size 9/Root 1 0 R/Prev %d%s\n" % (prev if vueltas > 1 else x, cola.replace(b"AQUI", b"%d" % y))
        return z + (b" " * 8000000 if b">>" not in cola else b"") + b"startxref\n%d\n%%%%EOF\n" % x

    def abiertos(n):                                   # un object stream con n diccionarios sin cerrar, y ningun catalogo a la vista
        cab = b"".join(b"%d %d " % (k + 10, 6 * k) for k in range(n))
        z = zlib.compress(cab + b"<</A( " * n)
        return sin_raiz + b"9 0 obj\n" + st(b"/Type/ObjStm/N %d/First %d/Filter/FlateDecode" % (n, len(cab)), z) + b"\nendobj\n"

    lejos = 8388600                                    # casi el ultimo objeto que cabe
    libre = b"%d 1\n0000000000 00001 f \n" % (lejos - 1)
    enorme = b"9 0 obj\n" + st(b"/Type/XRef/Filter/FlateDecode/W[1 0 0]/Size %d" % lejos, zlib.compress(bytes(lejos))) + b"\nendobj\n"
    rojo, verde = b"<</F 6 0 R>>", b"<</F 7 0 R>>"
    basta = junta(*pagina(b"/XObject<</F 7 0 R>>").items())
    sin_raiz = basta.replace(b"/Type/Catalog", b"/Nada/Catalog")
    prontos = [                                        # poco fichero y mucho que mirar, si se mira mas de una vez
        ("una tabla que se sigue a si misma, con el ultimo objeto libre", cadena(1, b"", libre, b"/XRefStm 0>>")),
        ("una tabla que se sigue a si misma, con otra enorme en un stream", cadena(1, enorme, libre, b"/XRefStm AQUI>>")),
        ("cientos de tablas con la misma, enorme, en un stream", cadena(900, enorme, libre, b"/XRefStm AQUI>>")),
        ("cientos de trailers sin cerrar", cadena(900, cola=b"/A(")),
        ("sin tabla y con miles de /XRef sin cerrar", basta + b"9 0 obj<</Type/XRef/A( " * (4000000 // 23)),
        ("sin tabla ni catalogo, con miles de objetos sin cerrar", sin_raiz + b"".join(b"%d 0 obj<</A(\n" % k for k in range(10, 300000))),
        ("sin tabla ni catalogo, con miles de objetos sin cerrar en un object stream", abiertos(300000)),
        *((f"sin tabla, con miles de comentarios y detras {nom}", basta + b"]1%" * 5164 + b"\n0" + q * 10000000) for nom, q in (("una generacion enorme", b"9"), ("blancos", b" "))),
    ]
    casos = [
        *((f"stream con blancos antes del fin de linea, {t!r}", con_tabla({**pagina(b"/XObject<</F 7 0 R>>"),
            7: st(b"/Type/XObject/Subtype/Form/BBox[0 0 200 200]/Filter/FlateDecode", zlib.compress(b"0 1 0 rg 0 0 200 200 re f")).replace(b"stream\n", b"stream" + t, 1)})[0])
          for t in (b" \r\n", b"  \n", b"\t\r")),
        # sin tabla hay que buscar los objetos, y estas tiras se leian enteras una y otra vez
        *((f"sin tabla y con una tira de {nom}", basta + q * n) for nom, q, n in (
            ("parentesis", b"1 (\n", 1 << 18), ("parentesis tras dos numeros", b"1 0 (\n", 1 << 18), ("diccionarios", b"1 0 obj<</A<<\n", 1 << 17),
            ("cadenas sin cerrar", b"1 0 obj<</A(\n", 1 << 17), ("jotas", b"j1", 1 << 21), ("un comentario", b"1 0 %", 1 << 20),
            ("comentarios", b"%1 0 \n", 1 << 20), ("comentarios y blancos", b"1 %\n 0 %\n" + b" " * 90, 1 << 16))),
        # y lo que parece una cabecera dentro de un texto o de un contenido no tapa a la de verdad
        *((f"sin tabla y con una cabecera falsa pegada a un {q.decode()}", basta + b"9 0 obj\n" + st(b"/A 1", b"a" + q + b"%d 0 obj<<>>" % k) + b"\nendobj\n") for k, q in ((3, b"]"), (4, b")"), (3, b"{"), (2, b">"))),
        # las cabeceras que leen los demas
        ("sin tabla, generaciones con signos y puntos", cabeceras(b"\nendobj\n", b"1 -1 obj\n", b"2 +0 obj\n", b"3 --1 obj\n", b"4 0-1 obj\n", b"5 - obj\n", b"7 +-1.5 obj\n")),
        ("sin tabla, numeros con signos, puntos y ceros", cabeceras(b"\nendobj\n", b"+1 0 obj\n", b"2.0 0 obj\n", b"3-1 0 obj\n", b"4. 0 obj\n", b"5.7 0 obj\n", b"0" * 40 + b"7 0 obj\n")),
        ("sin tabla, comentarios en las cabeceras", cabeceras(b"\nendobj\n", b"1 %a\n0 obj", b"2%a\r0 obj%a\n", b"3 0%9 0 obj\nobj", b"4 %\n%\n 0 %\n\n%a\n obj", b"5 0 %" + b"a" * 5000 + b"\nobj",
                                                              b"7 %(\n0 obj")),
        ("sin tabla, cabeceras muy separadas", cabeceras(b"\nendobj\n", *(b"%d" % k + b" " * a + b"0" * c + b"\n" * d + b"obj" for k, a, c, d in (
            (1, 60, 1, 1), (2, 5000, 1, 1), (3, 1, 60, 1), (4, 1, 1, 60), (5, 1, 1, 5000), (7, 60, 60, 60))))),
        ("sin tabla, cabeceras pegadas a un endobj", cabeceras(b"\nendobj", *(b"%d 0 obj" % k for k in (1, 2, 3, 4, 5, 7)))),
        ("sin tabla, cabeceras pegadas a un diccionario", cabeceras(b"<<>>", *(b"%d 0 obj" % k for k in (1, 2, 3, 4, 5, 7)))),
        ("sin tabla y con un objeto pegado al de antes", junta(*pagina().items())[:-1] + b"5 0 obj" + verde + b"endobj"),
        # sin tabla manda lo ultimo que se escribio, vaya suelto o en un object stream
        ("sin tabla, cambiado en otro object stream", junta(*pagina().items(), (10, ostm({5: rojo})), (11, ostm({5: verde})))),
        ("sin tabla, cambiado de suelto a object stream", junta(*pagina().items(), (5, rojo), (11, ostm({5: verde})))),
        ("sin tabla, cambiado de object stream a suelto", junta(*pagina().items(), (11, ostm({5: rojo})), (5, verde))),
        ("sin tabla, catalogo nuevo en un object stream", junta(
            (1, b"<</Type/Catalog/Pages 20 0 R>>"), *list(pagina().items())[1:], (5, verde), (20, b"<</Type/Pages/Kids[21 0 R]/Count 1>>"),
            (21, pagina(b"/XObject" + rojo)[3]), (11, ostm({1: pagina()[1]})))),
        # un object stream que no se lee no estropea lo demas
        ("sin tabla, object stream ilegible", junta(*pagina().items(), (5, verde), (12, st(b"/Type/ObjStm/N 1/First 4/Filter/FlateDecode", b"esto no es zlib")))),
        ("sin tabla ni catalogo, object stream ilegible", junta(
            *list(pagina().items())[1:], (5, verde), (12, st(b"/Type/ObjStm/N 1/First 4/Filter/FlateDecode", b"esto no es zlib")))),
        ("sin tabla, numero de object stream usado luego para otra cosa", junta(*pagina().items(), (12, ostm({30: rojo})), (5, verde), (12, b"<</Nada 1>>"))),
        ("cortado en un object stream", junta(*pagina().items(), (5, verde)) + b"12 0 obj\n<</Type/ObjStm/N 1/First 4/Length 900>>"),
        # lo que la ultima tabla da por borrado no vuelve, y pedir lo que no existe no hace buscar los objetos otra vez
        *((f"anotacion borrada, {q}", borrada(q)) for q in ("tabla clasica", "tabla en stream", "tabla en stream grande")),
        *((f"tabla mixta, {q}", mixta(q)) for q in ("chica", "grande")),
        ("se pide un objeto que no existe", no_existe()),
        *((f"anotaciones ilegibles, {q}", rota(q)) for q in (f"{x}, {y}" for x in ("la lista", "una suelta") for y in ("sin zlib", "con un filtro que no existe", "sin diccionario", "nulo"))),
        ("una anotacion ilegible y otra sana", rota("una suelta, sin zlib", True)),
        # pero si lo que falta es la pagina, o algo por el camino, se busca una vez
        *((f"no esta en la tabla {q}", perdida(q)) for q in (
            "la pagina", "la pagina, sin /Count", "la pagina, tabla en stream grande", "un nodo", "un nodo vacio delante")),
    ]

    def pone(z, limite):
        def x(d):
            d.hecho, d.limite = z, limite
            return ""
        return x
    return [(f"fichero: {nom}", pone(z, s), V) for g, s in ((casos, 60), (prontos, 10)) for nom, z in g]


def casos_sombras():
    """Funciones PostScript de sombreados de tipo 1, como los casos de propios()."""
    V = (0, 255, 0)

    def sh(d, prog):
        fn = d.flujo("/FunctionType 4/Domain[0 1 0 1]/Range[0 1 0 1 0 1]", "{ " + prog + " }")
        x = f"<</ShadingType 1/ColorSpace/DeviceRGB/Matrix[90 0 0 90 0 0]/Function {fn}>>"
        return f"0 1 0 rg 0 0 90 90 re f 0 0 90 90 re W n /{d.res('Shading', x)} sh"
    # x, y, una marca y una cuenta; la marca se pone dentro de un bucle, y detras se le da la vuelta
    marca = lambda pon: ("false" if pon == "true" else "0 1 eq") + " 0 " + ("dup .3 gt { exch pop " + pon + " exch } if dup 100 lt { .01 add } if\n") * 64 + "pop not { 1 0 0 } { 0 1 0 } ifelse"
    pasos = "dup 100 lt { .01 add } if\n" * 64
    return [
        # no dan color en ningun punto: se ve lo de debajo, y no lo que hubiera en la memoria
        ("dos ramas y un if", lambda d: sh(d, "pop .5 gt { .9 .2 .3 } { .1 .4 .8 } if"), V),
        ("una rama y un ifelse", lambda d: sh(d, "pop .5 gt { .9 .2 .3 } ifelse"), V),
        *((f"un {q} delante de un bucle", lambda d, q=q: sh(d, f"0 {q} {{ }} {{ .2 add }} ifelse " + pasos + "pop pop pop 0 1 0"), V) for q in ("true", "false")),
        *((f"una marca puesta con {q} en un bucle", lambda d, q=q: sh(d, marca(q)), V) for q in ("true", "dup 0 ge")),
    ]


def casos_ovalos():
    """Las curvas grandes de un camino con cientos de miles de puntos salen igual de redondas que solas."""
    def zigzag(n, x):                       # sin superficie: no pinta nada
        return f"{x} 2 m " + f"{x} 2.5 l {x} 2.125 l " * n + "h "
    ovalos = "".join(f"{4 + k * 9} 45 m {4 + k * 9} {88 - k * 9} {86 - k * 9} {88 - k * 9} {86 - k * 9} 45 c {86 - k * 9} {8 + k * 9} {4 + k * 9} {8 + k * 9} {4 + k * 9} 45 c h " for k in range(3))
    return [("ovalos en un camino larguisimo", lambda d: "1 0 0 rg " + zigzag(200000, 2) + ovalos + zigzag(1500000, 80) + "f*",
             lambda d: "1 0 0 rg " + zigzag(50, 2) + ovalos + zigzag(50, 80) + "f*")]


def casos_repetidos():
    """La tinta /None donde no hay camino, los patrones sin elegir, y lo que se hace una vez y vale para las demas."""
    V, lisa = (0, 255, 0), "<</FunctionType 2/Domain[0 1]/C0[1 1 1]/C1[1 0 0]/N 1>>"
    verde, todo, sello = "0 1 0 rg 0 0 90 90 re f ", "0 0 90 90 re f ", "q 90 0 0 90 0 0 cm {}Q "
    nada = f"[/Separation/None/DeviceRGB {lisa}]"

    def imagen_nada(d, cs, n_):
        return verde + sello.format(d.do(d.flujo(f"/Type/XObject/Subtype/Image/Width 4/Height 4/BitsPerComponent 8/ColorSpace {cs}", b"\xff" * 16 * n_)))

    def tesela(d, tipo):
        return d.res("Pattern", d.flujo(f"/PatternType 1/PaintType {tipo}/TilingType 1/BBox[0 0 9 9]/XStep 9/YStep 9/Resources<<>>", ("" if tipo == 2 else "0 0 1 rg ") + "0 0 9 9 re f"))

    def patron(d, debajo, cont, tipo=2):
        return verde + "1 0 0 rg " + f"/{d.res('ColorSpace', f'[/Pattern {debajo}]')} cs " + cont.replace("@", "/" + tesela(d, tipo))

    def suave(d, alto, mas=""):
        x = d.form(f"1 g 0 0 90 {alto} re f", mas="/Group<</S/Transparency/CS/DeviceGray>>")
        return d.gs(f"<</SMask<</S/Luminosity/G {x}{mas}>>>>")

    def alterna(d, veces):
        a, b_ = suave(d, 30), suave(d, 60)
        return (f"q {a}Q q {b_}Q " * veces + f"{a}{b_}" * veces + f"{b_}1 0 0 rg {todo}{a}{a}0 0 1 rg {todo}q 1 0 0 1 0 30 cm {a}0 1 0 rg 0 -30 90 90 re f Q "
                f"q 0 0 45 90 re W n {b_}0 g {todo}Q ")

    def ciclo(d, mismos):                    # una mascara con un formulario que la lleva: cortada dentro de el, no vale para fuera
        def par():
            m = f"{d.k + 3} 0 R"
            fo = d.flujo(f"/Type/XObject/Subtype/Form/BBox[0 0 90 90]/Resources<</ExtGState<</A<</SMask {m}>>>>>>", f"/A gs 1 0 0 rg {todo}")
            g = d.form(f".4 g {todo}/F Do 1 g 60 0 9 90 re f", mas="/Group<</S/Transparency/CS/DeviceGray>>", rec={"XObject": {"F": fo}})
            return fo, d.obj(f"<</S/Luminosity/G {g}>>")
        c, uno_ = "", par()
        for k in range(6):
            fo, m = uno_ if mismos else par()
            c += f"q {d.gs(f'<</SMask {m}>>')}0 0 1 rg 0 {15 * k} 90 15 re f Q " if k % 2 else f"q 0 {15 * k} 90 15 re W n {d.do(fo)}Q "
        return c

    def honda(d, k):                         # una expresion de capas de k niveles
        no = d.obj("<</Type/OCG/Name(no)>>")
        d.cat += f"/OCProperties<</OCGs[{no}]/D<</OFF[{no}]>>>>"
        v = no
        for i in range(k):
            v = f"[/Not {v}]" if i % 2 else f"[/Or [/Not {v}] {no}]"
        return verde + f"/OC /{d.res('Properties', d.obj(f'<</Type/OCMD/VE {v}>>'))} BDC 1 0 0 rg {todo}EMC "

    def muchos(d, k):                        # k estados que no hacen nada, y entre ellos dos con el mismo nombre: vale el primero
        x = "".join(f"/Z{i} <</LW 1>>" for i in range(k))
        r_ = f"<</ExtGState<<{x}/Me#64io <</ca .5>>/Medio <</ca .1>>/Nulo null{x}>>>>"
        c = "0 0 1 rg " + "".join(f"/Z{i} gs " for i in range(0, k, 7)) + "/Nulo gs /Falta gs /Medio gs 0 0 45 90 re f /Me#64#69o gs 45 0 45 90 re f"
        return d.do(d.flujo(f"/Type/XObject/Subtype/Form/BBox[0 0 90 90]/Resources{r_}", c))

    def mallas(d, juntas):                   # la misma, pequena, en nueve sitios; o las nueve en una
        def tri(x, y):
            return b"".join(b"\0" + struct.pack(">HH", round((x + i) * 700), round((y + j) * 700)) + bytes(c_)
                            for i, j, c_ in ((0, 0, (255, 0, 0)), (20, 2, (0, 0, 255)), (5, 22, (0, 200, 0))))
        sitios = [(3 + 29 * i, 3 + 29 * j) for i in range(3) for j in range(3)]
        def sh(z):
            return d.res("Shading", d.flujo("/ShadingType 4/ColorSpace/DeviceRGB/BitsPerFlag 8/BitsPerCoordinate 16/BitsPerComponent 8"
                                            f"/Decode[0 {ns(65535 / 700)} 0 {ns(65535 / 700)} 0 1 0 1 0 1]", z))
        medio = d.gs("<</ca .5>>")
        if juntas:
            return medio + f"/{sh(b''.join(tri(*q) for q in sitios))} sh "
        return medio + "".join(f"q 1 0 0 1 {x} {y} cm /{sh(tri(0, 0))} sh Q " for x, y in sitios)

    def lab(d, bits):                        # a 16 bits va por el camino de los colores sueltos
        d.holgura = 24                       # los bordes de los cuadros no caen igual en las dos celdas
        z = np.stack([np.tile(np.arange(0, 256, 17), (16, 1)), np.repeat(np.arange(0, 256, 17), 16).reshape(16, 16), np.full((16, 16), 90)], 2)
        z = z.astype(np.uint8).tobytes() if bits == 8 else (z * 257).astype(">u2").tobytes()
        return sello.format(d.do(d.flujo("/Type/XObject/Subtype/Image/Width 16/Height 16/ColorSpace[/Lab<</WhitePoint[.95 1 1.09]/Range[-90 90 -60 70]>>]"
                                         f"/BitsPerComponent {bits}", z)))
    eje = "<</ShadingType 2/ColorSpace %s/Coords[0 0 90 0]/Extend[true true]/Function<</FunctionType 2/Domain[0 1]/C0[1]/C1[1]/N 1>>>>" % nada
    return [
        ("/None, imagen", lambda d: imagen_nada(d, nada, 1), V),
        ("/None, imagen de dos tintas", lambda d: imagen_nada(d, f"[/DeviceN[/None/None]/DeviceRGB {d.flujo('/FunctionType 4/Domain[0 1 0 1]/Range[0 1 0 1 0 1]', '{0}')}]", 2), V),
        ("/None, sombreado", lambda d: verde + f"/{d.res('Shading', eje)} sh", V),
        ("/None, patron de sombreado", lambda d: verde + f"/Pattern cs /{d.res('Pattern', f'<</PatternType 2/Shading {eje}>>')} scn {todo}", V),
        ("/None, patron sin color", lambda d: patron(d, nada, f"1 @ scn {todo}1 @ scn {todo}"), V),
        ("/None debajo de un patron con color", lambda d: patron(d, nada, f"1 @ scn {todo}", 1), (0, 0, 255)),
        ("patron sin color, sin elegirlo", lambda d: patron(d, "/DeviceRGB", todo), V),
        ("patron sin color, tras uno que no esta", lambda d: patron(d, "/DeviceRGB", f"1 0 0 /Falta scn {todo}0 0 1 @ scn {todo}"), (0, 0, 255)),
        ("mascaras que vuelven", lambda d: alterna(d, 9), lambda d: alterna(d, 0)),
        ("una mascara con un ciclo, que vuelve", lambda d: ciclo(d, True), lambda d: ciclo(d, False)),
        ("capas, una expresion de 92 niveles", lambda d: honda(d, 92), V),
        ("muchos recursos", lambda d: muchos(d, 700), lambda d: muchos(d, 5)),
        ("mallas pequenas", lambda d: mallas(d, False), lambda d: mallas(d, True)),
        ("Lab de 8 bits", lambda d: lab(d, 8), lambda d: lab(d, 16)),
    ]


def pequenas(que):
    """Cuantas veces mas se tarda en rellenar muchas formas menudas con un sombreado que con un color, o, con «bucle», una pagina con una
    funcion que lleva un true delante de sus bucles que con la misma sin el."""
    def hace(k):
        eje = "/ShadingType 2/Coords[0 0 400 0]/Extend[true true]"
        fn = b"<</FunctionType 2/Domain[0 1]/C0[1 0 0]/C1[0 0 1]/N 1>>"
        cont = "/Pattern cs /P scn " if k else ".2 .3 .4 rg "
        if que == "barras":
            cont += "".join(f"{x / 2} 0 m {x / 2} 400 l {x / 2 + 3} 400 l h f\n" for x in range(780))
        elif que == "cuadros":
            eje = "/ShadingType 1/Matrix[400 0 0 400 0 0]"
            z = bytes(range(256)) * 3
            fn = b"<</FunctionType 0/Domain[0 1 0 1]/Range[0 1 0 1 0 1]/Size[16 16]/BitsPerSample 8/Length 768>>stream\n%s\nendstream" % z
            cont += "".join(f"{x * 8} {y * 8} 6 6 re f\n" for x in range(48) for y in range(48))
        else:
            eje = "/ShadingType 1/Matrix[400 0 0 400 0 0]"
            z = b"{ 0 0 0 0 " + b"true { } if " * k + b"dup 100 lt { .01 add } if\n" * 1000 + b" 6 -2 roll pop pop 4 -1 roll pop }"
            fn = b"<</FunctionType 4/Domain[0 1 0 1]/Range[0 1 0 1 0 1]/Length %d>>stream\n%s\nendstream" % (len(z), z)
            cont = "/Pattern cs /P scn 0 0 400 400 re f"
        return graba({1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>",
                      3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 400 400]/Contents 4 0 R/Resources<</Pattern<</P 5 0 R>>>>>>",
                      4: b"<</Length %d>>stream\n%s\nendstream" % (len(cont), cont.encode()),
                      5: b"<</PatternType 2/Shading<</ColorSpace/DeviceRGB%s/Function 6 0 R>>>>" % eje.encode(), 6: fn}, f"pequenas{k}")
    casos, t = [hace(1), hace(0)], [[], []]
    for _ in range(7):
        for k, (f, pre) in enumerate(casos):
            t[k].append(segundos(f, pre, 60, 1000))
    return min(t[0]) / min(t[1])


def graba(objs, nombre):
    """Un PDF con esos objetos, del 1 en adelante: (fichero, prefijo de los dibujos)."""
    o, off = b"%PDF-1.7\n", []
    for k in range(1, len(objs) + 1):
        off.append(len(o))
        o += b"%d 0 obj\n%s\nendobj\n" % (k, objs[k])
    x = len(o)
    o += b"xref\n0 %d\n0000000000 65535 f \n" % (len(objs) + 1) + b"".join(b"%010d 00000 n \n" % k for k in off)
    o += b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % (len(objs) + 1, x)
    f = os.path.join(SAL, nombre + ".pdf")
    with open(f, "wb") as g:
        g.write(o)
    return f, os.path.join(SAL, nombre)


class SinPagina(Exception):
    """Una pagina de la que habia que mirar el tiempo no sale: con ese tiempo no se puede comparar nada."""


def segundos(f, pre, limite=200, lado=300, pags="1"):
    """Lo que dice el lector que tarda en dibujar, a ese lado, la ultima de esas paginas. Si no sale, SinPagina."""
    ult = pags[-1]
    if os.path.exists(f"{pre}_p{ult}.ppm"):
        os.remove(f"{pre}_p{ult}.ppm")
    try:
        x = subprocess.run([os.environ.get("EXE", p.EXE), f, str(lado), pre, *pags], capture_output=True, timeout=limite)
    except subprocess.TimeoutExpired:
        raise SinPagina(f"{os.path.basename(f)}: cuelgue") from None
    sal = x.stdout.decode("latin1")
    m = re.search(rf'"n":{ult},"s":([\d.]+)', sal)
    if x.returncode or not m or not os.path.exists(f"{pre}_p{ult}.ppm"):
        raise SinPagina(f"{os.path.basename(f)}: rc {x.returncode} {sal[-110:].strip()}")
    return float(m[1])


def tarda(objs, nombre):
    return segundos(*graba(objs, nombre))


PRESTADA = 4 if os.environ.get("GITHUB_ACTIONS") else 1


def cuantas(prueba, *a):
    """Lo que devuelve esa prueba de tiempos, o infinito, que siempre es malo, si alguna pagina no sale. Las maquinas de GitHub son
    compartidas y tienen tres o cuatro nucleos: ahi los tiempos bailan, y se admite cuatro veces mas."""
    try:
        return prueba(*a) / (PRESTADA if prueba is not apaisada else 1)
    except SinPagina as e:
        print("No sale la pagina:", e)
        return math.inf


def cociente_breve(prueba, tope, *a):
    """Solo para pares de medidas cortas y reproducibles. En CI se confirma una razon cerca del tope.
    Una pagina perdida o incorrecta en cualquier pasada es un fallo, no una muestra de tiempo."""
    k = cuantas(prueba, *a)
    if not math.isfinite(k):
        return math.inf
    if PRESTADA == 1 or k < 0.8 * tope:
        return k
    medidas = [k]
    for _ in range(2):
        k = cuantas(prueba, *a)
        medidas.append(k)
        if not math.isfinite(k):
            print("Fallo al confirmar", prueba.__name__, *a, medidas)
            return math.inf
    k = statistics.median(medidas)
    print("Cocientes en CI", prueba.__name__, *a, medidas, "mediana", k, "tope", tope)
    return k


def gastadora():
    """Una fuente en la que montar la L cuesta casi un millon de instrucciones, y la O es una L y 1900 piezas vacias."""
    from fontTools.ttLib import newTable
    from fontTools.ttLib.tables._g_l_y_f import Glyph, GlyphComponent
    from fontTools.ttLib.tables.ttProgram import Program
    f = abre()
    gs = f["glyf"]
    cm = f.getBestCmap()
    x = gs[cm[76]]
    x.expand(gs)
    k = len(x.coordinates)
    o = Glyph()
    o.numberOfContours, o.components = -1, []
    for i in range(1900):
        z = GlyphComponent()
        z.glyphName, z.x, z.y, z.flags = cm[32] if i else cm[72], 0, 0, 2
        o.components.append(z)
    gs[cm[79]] = o
    f["fpgm"] = newTable("fpgm")
    f["fpgm"].program, x.program = Program(), Program()
    f["fpgm"].program.fromBytecode(b"\xb0\0\x2c" + b"\x18" * 12500 + b"\x2d")
    m = f["maxp"]
    m.maxFunctionDefs, m.maxStackElements, m.maxZones, m.maxSizeOfInstructions = 1, 400, 2, 600
    vueltas = b"\xb8\x7f\xff" + b"\xb0\1\x61\x20\xb8\xff\xf8\x23\x78" + b"\x21"          # de 32767 a 0, restando
    x.program.fromBytecode(vueltas * 4 + b"\1\x40" + bytes([k, *range(k)]) + bytes([0xB0, k, 0x17, 0xB8, 4, 0, 0x38]))
    g = io.BytesIO()
    f.save(g)
    return g.getvalue()


def con_gastadora(*pags):
    """Los objetos de un PDF con esa fuente y dos paginas, con esos contenidos."""
    flujo = lambda z: b"<</Length %d>>stream\n%s\nendstream" % (len(z), z)
    pag = b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Resources<</Font<</F 7 0 R>>>>/Contents %d 0 R>>"
    return {1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R 5 0 R]/Count 2>>", 3: pag % 4, 5: pag % 6,
            4: flujo(pags[0]), 6: flujo(pags[1]),
            7: b"<</Type/Font/Subtype/TrueType/BaseFont/X/FirstChar 76/LastChar 79/Widths[0 0 0 0]/Encoding/WinAnsiEncoding/FontDescriptor 8 0 R>>",
            8: b"<</Type/FontDescriptor/FontName/X/Flags 32/FontBBox[0 0 999 999]/ItalicAngle 0/Ascent 999/Descent 0/CapHeight 700/StemV 80/FontFile2 9 0 R>>", 9: flujo(gastadora())}


MUCHAS = b"BT 5 5 Td " + b"".join(b"/F %.2f Tf (L) Tj " % (5 + i / 20) for i in range(150)) + b"ET "


def gasta(mas=b""):
    """Una letra que montan sus instrucciones, tras una pagina que ha gastado muchisimas: sale como si esa no estuviera. 0 si es asi."""
    f, pre = graba(con_gastadora(MUCHAS + mas, b"BT /F 80 Tf 60 50 Td (L) Tj ET"), "gasta")
    sola, tras = (p.ultima(os.environ.get("EXE", p.EXE), f, 400, pre, *ks) for ks in ("2", "12"))
    return int(sola is None or tras is None or sola.min() == 255 or (tras != sola).any())


def repetidas():
    """Una letra cara y repetida se monta una vez, aunque la pagina ya no tenga instrucciones. Veces mas que tardan 100000 que una."""
    t = lambda n: tarda(con_gastadora(MUCHAS + b"BT /F 30 Tf 50 50 Td (" + b"O" * n + b") Tj ET", b""), "repetidas")
    return min(t(100000) / t(1) for _ in range(3))


def jpx_vacio(w, h, tw, th, n, niv, nombre):
    """Lo que tarda un JPEG 2000 de w x h en teselas de tw x th, con n componentes y todos los paquetes vacios: cuentan las tablas y las
    muestras, no lo que haya que decodificar."""
    n2, n4 = (lambda n: n.to_bytes(2, "big")), (lambda n: n.to_bytes(4, "big"))
    flujo = lambda z, d=b"": b"<<%s/Length %d>>stream\n%s\nendstream" % (d, len(z), z)
    paq = b"\0" * (n * (niv + 1) if tw > 1 else 1)
    z = b"\xff\x4f\xff\x51" + n2(38 + 3 * n) + n2(0) + n4(w) + n4(h) + n4(0) * 2 + n4(tw) + n4(th) + n4(0) * 2 + n2(n) + b"\7\1\1" * n
    z += b"\xff\x52" + n2(12) + bytes([0, 0, 0, 1, 0, niv, 4, 4, 0, 1]) + b"\xff\x5c" + n2(4 + 3 * niv) + b"\x40" + b"\x40" * (3 * niv + 1)
    z += b"".join(b"\xff\x90" + n2(10) + n2(k) + n4(14 + len(paq)) + b"\0\1\xff\x93" + paq for k in range(-(-w // tw) * -(-h // th))) + b"\xff\xd9"
    return tarda({1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: flujo(b"300 0 0 300 0 0 cm /I Do"),
                  3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 300]/Resources<</XObject<</I 5 0 R>>>>/Contents 4 0 R>>",
                  5: flujo(z, b"/Type/XObject/Subtype/Image/Width %d/Height %d/BitsPerComponent 8/ColorSpace/DeviceRGB/Filter/JPXDecode" % (w, h))}, nombre)


def teselas_jpx():
    """JPEG 2000 de 64 componentes con teselas de un pixel: seis veces mas teselas de una resolucion tardan menos que las de 33."""
    return min(jpx_vacio(300, 200, 1, 1, 64, 0, "teselas_jpx") / jpx_vacio(100, 100, 1, 1, 64, 32, "teselas_jpx") for _ in range(3))


def canales_jpx(lado, n):
    """JPEG 2000 de n componentes en una sola tesela: cuantas veces lo que las mismas muestras en teselas de 250. Los hilos que sacan las
    muestras no se tienen que pisar, ni lo que viene a cero ponerse a cero otra vez."""
    t = [[jpx_vacio(lado, lado, k, k, n, 1, "canales_jpx") for k in (lado, 250)] for _ in range(4)]
    return min(a for a, _ in t) / min(b for _, b in t)


def jpx_hueco():
    """JPEG 2000 de 2 x 2 con 64 cambios de progresion de 65535 capas, 33 resoluciones y 64 componentes, sin nada en tres de sus cuatro
    teselas. Lo que tarda en rendirse."""
    flujo = lambda z, d=b"": b"<<%s/Length %d>>stream\n%s\nendstream" % (d, len(z), z)
    z = b"\xff\x4f\xff\x51" + struct.pack(">HH8IH", 38 + 3 * 64, 0, 2, 2, 0, 0, 1, 1, 0, 0, 64) + b"\7\xff\xff" * 64
    z += b"\xff\x52" + struct.pack(">HBBHB", 12, 0, 0, 65535, 0) + bytes([32, 4, 4, 0, 1]) + b"\xff\x5c" + struct.pack(">HB", 4 + 3 * 32, 64) + b"\x40" * 97
    z += b"\xff\x5f" + struct.pack(">H", 2 + 7 * 64) + struct.pack(">BBHBBB", 0, 0, 65535, 33, 64, 0) * 64
    z += b"".join(b"\xff\x90" + struct.pack(">HHIBB", 10, k, 15, 0, 1) + b"\xff\x93\0" for k in range(4)) + b"\xff\xd9"
    return tarda({1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: flujo(b"300 0 0 300 0 0 cm /I Do"),
                  3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 300]/Resources<</XObject<</I 5 0 R>>>>/Contents 4 0 R>>",
                  5: flujo(z, b"/Type/XObject/Subtype/Image/Width 2/Height 2/BitsPerComponent 8/ColorSpace/DeviceGray/Filter/JPXDecode")}, "jpx_hueco")


def muchas_en_linea():
    """Un JPEG grande en dos paginas y, encima, muchas imagenes en linea: no lo echan de lo guardado. Veces mas que tarda la segunda
    pagina con 300 que con 200."""
    from PIL import Image
    flujo = lambda z, d=b"": b"<<%s/Length %d>>stream\n%s\nendstream" % (d, len(z), z)
    y, x = np.mgrid[:2400, :2400]
    g = io.BytesIO()
    Image.fromarray(np.dstack([x ^ y, x + y * 3, x * 2 + y]).astype(np.uint8)).save(g, "JPEG", quality=90)
    pag = b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 300]/Resources<</XObject<</I 5 0 R>>>>/Contents 4 0 R>>"

    def la2(k):
        c = b"q 300 0 0 300 0 0 cm /I Do Q\n" + b"".join(b"q 4 0 0 4 %d %d cm BI /W 4/H 4/BPC 8/CS/G ID %s EI Q\n" % (i % 60 * 5, i // 60 * 5, bytes([65 + i % 50] * 16))
                                                        for i in range(k))
        f, pre = graba({1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R 6 0 R]/Count 2>>", 3: pag, 4: flujo(c), 6: pag,
                        5: flujo(g.getvalue(), b"/Subtype/Image/Width 2400/Height 2400/BitsPerComponent 8/ColorSpace/DeviceRGB/Filter/DCTDecode")}, "muchas_en_linea")
        return segundos(f, pre, 60, 1000, "12")
    t = [(la2(300), la2(200)) for _ in range(8)]
    return min(a for a, _ in t) / min(b for _, b in t)


GRUPO = "/Type/XObject/Subtype/Form/BBox[0 0 200 200]/Group<</S/Transparency/I true/CS/DeviceRGB>>"
MODOS_G = "/ExtGState<</D<</BM/Difference/ca .8>>/L<</BM/Luminosity/ca .9>>/N<</BM/Normal/ca 1>>/P<</BM/Difference/ca .7/CA .7>>>>"


def muchos_grupos(flujo, objs, hoja, niveles=5):
    """Anade a objs grupos aislados dentro de grupos, cinco copias por nivel, y dice el numero del ultimo. hoja: el del formulario de dentro"""
    sitios = ".5 0 0 .5 0 0", ".5 .05 -.05 .5 100 0", ".5 0 0 .5 0 100", ".5 -.05 .05 .5 100 100", ".34 .34 -.34 .34 100 30"
    for k in range(niveles):
        c = " ".join(f"q /{'DLN'[(i + k) % 3]} gs {m} cm /F Do Q" for i, m in enumerate(sitios))
        objs[len(objs) + 1] = flujo(c.encode(), f"{GRUPO}/Resources<<{MODOS_G}/XObject<</F {hoja} 0 R>>>>".encode())
        hoja = len(objs)
    return hoja


def grupos_de_grupos(que):
    """Un grupo de grupos de grupos, que lleva 300 recortes unos dentro de otros («recortes»), o 300 mascaras suaves («mascaras»), y en cada uno
    los mismos grupos: MB que se piden. Con 1700 copias diminutas en cada una de 300 («copias menudas»), o 60 distintos que no se pueden fundir punto a
    punto («que no se pueden»): segundos. Con «un nucleo», lo que cambia el dibujo de una pagina larga si solo hay uno. O cosas que hay que fundir
    en su sitio, contra lo mismo escrito de otra manera: lo que se aparta."""
    import hostiles
    flujo = lambda z, d=b"": b"<<%s/Length %d>>stream\n%s\nendstream" % (d, len(z), z)
    rombo, curva = "100 5 m 195 100 l 100 195 l 5 100 l h W n ", "60 20 m 200 60 180 150 90 190 c 20 150 l h W n "

    def hace(cont, lado, mas="", extra=lambda o: ""):
        o = {1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: flujo(b"/F Do"),
             5: flujo(b"1 0 0 rg 20 30 90 60 re f 0 .6 .2 rg 60 60 m 180 80 l 90 190 l h f", b"/Type/XObject/Subtype/Form/BBox[0 0 200 200]"),
             6: flujo(b"0 .3 .8 rg 40 20 120 150 re f", GRUPO.encode())}
        o[3] = b""
        f = muchos_grupos(flujo, o, 5)
        gs = extra(o)
        n = len(o)                           # lo que solo usan algunas: una letra y un patron que se funden con lo de debajo
        o[n + 1] = flujo(b"1000 0 d0 /P gs .9 .7 .1 rg 0 0 1000 1000 re f")
        o[n + 2] = (f"<</Type/Font/Subtype/Type3/FontBBox[0 0 1000 1000]/FontMatrix[.001 0 0 .001 0 0]/CharProcs<</a {n + 1} 0 R>>/Encoding<</Differences[97/a]>>"
                    f"/FirstChar 97/LastChar 97/Widths[1000]/Resources<<{MODOS_G}>>>>").encode()
        o[n + 3] = flujo(b"/P gs .9 .7 .1 rg 0 0 200 200 re f", f"/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 200 200]/XStep 200/YStep 200/Resources<<{MODOS_G}>>".encode())
        o[n + 4] = flujo(b"0 .3 .8 rg .9 .2 .1 RG 20 w 50 40 100 120 re B", GRUPO.encode())
        o[n + 5] = flujo(" ".join(f"q /D gs .002 0 0 .002 {i * 37 % 199} {i * 53 % 197} cm /F Do Q" for i in range(1700)).encode(),
                         f"{GRUPO}/Resources<<{MODOS_G}/XObject<</F {f} 0 R>>>>".encode())
        o[n + 6] = b"<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>"
        o[n + 7] = flujo(b"/Pattern cs /M scn 70 70 60 60 re f", f"/Type/XObject/Subtype/Form/BBox[0 0 200 200]/Resources<</Pattern<</M {n + 3} 0 R>>>>".encode())
        comun = f"/Font<</T {n + 2} 0 R/H {n + 6} 0 R>>/Pattern<</M {n + 3} 0 R>>/XObject<</F {f} 0 R/C 6 0 R/B {n + 4} 0 R/U {n + 5} 0 R/Y {n + 7} 0 R"
        cont, *otros = cont if isinstance(cont, list) else [cont]
        for i, c in enumerate(otros):
            o[len(o) + 1] = flujo(c.encode(), f"{GRUPO}/Resources<<{MODOS_G}{comun}>>>>".encode())
            comun += f"/G{i} {len(o)} 0 R"
        if otros:
            o[4] = flujo(cont.encode())
        o[len(o) + 1] = flujo(b"/F Do" if otros else cont.encode(), f"{GRUPO}/Resources<<{MODOS_G.replace('/D<', gs + '/D<')}{comun}>>>>".encode())
        if otros:
            o[3] = f"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Contents 4 0 R/Resources<<{MODOS_G}{comun}>>>>>>".encode()
            return graba(o, "grupos_de_grupos" + mas)
        o[3] = b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Contents 4 0 R/Resources<</XObject<</F %d 0 R>>>>>>" % len(o)
        return graba(o, "grupos_de_grupos" + mas)
    if que in ("recortes", "mascaras"):
        def suaves(o):
            if que == "recortes":
                return ""
            n0 = len(o)
            for i in range(300):
                o[n0 + 1 + i] = flujo(b"%.3f g 0 0 200 %d re f" % (i / 300, 100 + i % 100), b"/Type/XObject/Subtype/Form/BBox[0 0 200 200]/Group<</S/Transparency/CS/DeviceGray>>")
            return "".join(f"/M{i}<</BM/Difference/SMask<</S/Luminosity/G {n0 + 1 + i} 0 R>>>>" for i in range(300))
        c = "".join(f"q {rombo + '/D gs' if que == 'recortes' else f'/M{i} gs'} .5 0 0 .5 {i % 90} {i % 70} cm /F Do 2 0 0 2 {-2 * (i % 90)} {-2 * (i % 70)} cm "
                    for i in range(300)) + "Q " * 300
        f, _ = hace(c, 1000, extra=suaves)
        estado, _, mb, dice = hostiles.ejecuta(os.environ.get("EXE", p.EXE), f, 1000, 60)
        return mb if estado == "aguanta" and '"error"' not in dice else math.inf
    copias = lambda i: " ".join(f"q /{'DLN'[k % 3]} gs .5 0 0 .5 {k % 2 * 95 + i % 7} {k // 2 * 95} cm /F Do Q" for k in range(4))
    if que == "copias menudas":
        c = " ".join(f"q /D gs .3 0 0 .3 {i * 41 % 139} {i * 59 % 137} cm /U Do Q" for i in range(300))
        return segundos(*hace(c, 1000), 100, 1000)
    if que == "que no se pueden":            # dos letras con un modo de fusion: son dos objetos
        c = [f"{copias(i)} /D gs {i / 60:.2f} g BT /H 40 Tf 20 {20 + i} Td (ab) Tj ET" for i in range(60)]
        return segundos(*hace([" ".join(f"q /D gs .9 0 0 .9 {i % 20} {i % 17} cm /G{i} Do Q" for i in range(60)), *c], 1000), 100, 1000)
    if que == "un nucleo":
        c = [f"{i / 9:.2f} .4 .7 rg {i * 9} 20 90 90 re f {copias(i)}" for i in range(9)]
        f, pre = hace([" ".join(f"q /D gs .95 0 0 .95 {i} {9 - i} cm /G{i} Do Q" for i in range(9)), *c], 1000)
        saca = lambda uno: p.ultima(os.environ.get("EXE", p.EXE), f, 600, pre, "1", un_hilo=uno, limite=150)
        x, y = (next((z for z in (saca(uno) for _ in range(3)) if z is not None), None) for uno in (False, True))    # con el equipo ocupado, puede no acabar a tiempo
        return math.inf if x is None or y is None else np.abs(x.astype(int) - y).max()
    esquina = "q /D gs .3 0 0 .3 {0} {0} cm /F Do Q "
    en_medio = lambda c: "0 .4 .9 rg 0 0 200 200 re f " + esquina.format(0) + c + esquina.format(140)
    directo = en_medio("q /P gs .9 .7 .1 rg 70 70 60 60 re f Q ")
    adorno = " ".join(f"q /P gs .5 0 0 .5 {k % 2 * 100} {k // 2 * 100} cm /F Do Q" for k in range(4)) + " "
    letras = "/N gs 0 g BT /H 5 Tf 12 180 Td 6 TL " + " ".join(f"(Linea {i}: el veloz murcielago hindu comia feliz) Tj T*" for i in range(28)) + " ET"
    a, b_ = {
        # lo que se funde desde una letra Type3 o desde la celda de un patron ve lo que el grupo tiene debajo
        "una letra que se funde": (en_medio("BT /T 60 Tf 70 70 Td (a) Tj ET "), directo),
        "un patron que se funde": (en_medio("q /Pattern cs /M scn 70 70 60 60 re f Q "), directo),
        "un formulario con un patron que se funde": (en_medio("/Y Do "), directo),
        "relleno y trazo": ("/F Do /P gs 0 .3 .8 rg .9 .2 .1 RG 20 w 50 40 100 120 re B /N gs .5 0 0 .5 9 9 cm /F Do", "/F Do /P gs /B Do /N gs .5 0 0 .5 9 9 cm /F Do"),
        # el texto de un grupo grande, tan nitido como en la pagina
        "texto": (adorno + letras, ["/G0 Do /G1 Do", adorno, letras]),
        # el segundo recorte no puede cambiar lo que ya se ha colocado con el primero
        "recortes en un nivel": (rombo + "/F Do " + curva + "/D gs /F Do", f"q {rombo}/F Do Q q {rombo}{curva}/D gs /F Do Q"),
        # lo que pinta el, como si lo pintara otro grupo
        "algo que pinta": ("0 .3 .8 rg /F Do /P gs 40 20 120 150 re f /N gs .5 0 0 .5 9 9 cm /F Do", "/F Do /P gs /C Do /N gs .5 0 0 .5 9 9 cm /F Do")}[que]
    lado = 1000 if que == "texto" else 300
    x, y = (p.ultima(os.environ.get("EXE", p.EXE), *(lambda f, pre: (f, lado, pre))(*hace(c, lado, m)), "1") for c, m in ((a, "_a"), (b_, "_b")))
    if x is None or y is None or x.min() == 255:
        return math.inf
    d = np.abs(x.astype(int) - y)
    return d.mean() if que == "texto" else d[110:190, 110:190].max() if "que se funde" in que else d.max()


def tras_en_linea(que):
    """Dos paginas: la primera gasta todo lo que se puede gastar en buscar donde acaban las imagenes en linea («vistas», «ocultas», «en una
    letra»), o todas las fuentes que caben a la vez («fuentes»; la de la segunda, a veces, dentro de grupos de grupos, o con los
    recursos de la primera y la ultima letra que se puso en ella). La segunda sale como
    si fuera sola? 0 si es asi."""
    flujo = lambda z, d=b"": b"<<%s/Length %d>>stream\n%s\nendstream" % (d, len(z), z)
    dentro = b"\x80" * 12 + b" EI Q 1 0 0 rg 0 0 1 1 re f q " + b"\x90" * 149       # sin comprimir, con un EI dentro
    z = b"\x78\x01\1" + struct.pack("<HH", len(dentro), 65535 - len(dentro)) + dentro + struct.pack(">I", zlib.adler32(dentro))
    trampa = b"BI /W 8/H 8/BPC 8/CS/RGB/F/Fl ID " + z + b"\nEI"
    ceros = zlib.compress(bytes(60 << 20), 9)
    gordas = b"".join(b"q 1 0 0 1 %d 0 cm BI /W 1/H 1/BPC 8/CS/G/F/Fl ID %s\nEI Q %%\xff\xff\n" % (k, ceros) for k in range(6))
    glifo = b"1000 0 d0 1000 0 0 1000 0 0 cm " + trampa
    pinta = b"q 150 0 0 150 20 20 cm " + trampa + b" Q"
    una, dos = {"vistas": (gordas, pinta), "ocultas": (b"/OC /O BDC " + gordas + b" EMC", pinta),
                "en una letra": (b"/OC /O BDC " + gordas + b" EMC BT /F 150 Tf 20 20 Td (a) Tj ET", b"BT /F 150 Tf 20 20 Td (a) Tj ET"),
                "fuentes": (b"BT " + b"".join(b"/F%d 1 Tf (a) Tj " % k for k in range(8200)) + b"ET", b"BT /F 150 Tf 20 20 Td (b) Tj ET"),
                "fuentes y grupos": (b"BT " + b"".join(b"/F%d 1 Tf (a) Tj " % k for k in range(8200)) + b"ET", b"/G Do"),
                "fuentes y los mismos recursos": (b"BT " + b"".join(b"/F%d 1 Tf (a) Tj " % k for k in range(8200)) + b"/F5 1 Tf (a) Tj ET",
                                                  b"BT /F5 150 Tf 20 20 Td (b) Tj ET")}[que]
    letra = b"<</Type/Font/Subtype/Type3/FontBBox[0 0 1000 1000]/FontMatrix[.001 0 0 .001 0 0]/CharProcs<</a 7 0 R/b 10 0 R>>/Encoding<</Differences[97/a/b]>>/FirstChar 97/LastChar 98/Widths[1000 1000]/Resources<<>>>>"
    pag = b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Resources<</Properties<</O 9 0 R>>/Font<</F 8 0 R %s>>>>/Contents %d 0 R>>"
    muchas = range(8200) if "fuentes" in que else ()
    objs = {1: b"<</Type/Catalog/Pages 2 0 R/OCProperties<</OCGs[9 0 R]/D<</OFF[9 0 R]>>>>>>", 2: b"<</Type/Pages/Kids[3 0 R 5 0 R]/Count 2>>",
            3: pag % (b"".join(b"/F%d %d 0 R" % (k, 11 + k) for k in muchas), 4), 4: flujo(una), 5: pag % (b"", 6), 6: flujo(dos), 7: flujo(glifo), 8: letra,
            9: b"<</Type/OCG/Name(o)>>", 10: flujo(b"1000 0 d0 0 0 1000 1000 re f"), **{11 + k: letra for k in muchas}}
    if que == "fuentes y los mismos recursos":
        a, b_ = objs[3].index(b"<</Prop"), objs[3].index(b"/Contents")
        objs[len(objs) + 1] = objs[3][a:b_]
        objs[3] = objs[3][:a] + b" %d 0 R" % len(objs) + objs[3][b_:]
        objs[5] = objs[3].replace(b"/Contents 4 ", b"/Contents 6 ")
    if que == "fuentes y grupos":
        objs[len(objs) + 1] = flujo(b"BT /F 150 Tf 20 20 Td (b) Tj ET", b"/Type/XObject/Subtype/Form/BBox[0 0 200 200]/Resources<</Font<</F 8 0 R>>>>")
        objs[5] = objs[5].replace(b"/Font", b"/XObject<</G %d 0 R>>/Font" % muchos_grupos(flujo, objs, len(objs)))
    f, pre = graba(objs, "tras_en_linea")
    sola, tras = (p.ultima(os.environ.get("EXE", p.EXE), f, 300, pre, *ks) for ks in ("2", "12"))
    return int(sola is None or tras is None or sola.min() == 255 or (tras != sola).any())


def sin_ei(ei, dic=b"/F/RL"):
    """Miles de imagenes en linea sin su EI, o con el pegado a los datos: no se busca con cada una hasta el final. Veces lo que tardan bien."""
    def con(ei):
        c = b"\n".join(b"q 2 0 0 2 %d %d cm BI /W 4/H 4/BPC 8/CS/G%s ID %s%s Q" % (i % 150 * 2, i // 150 * 2, dic, b"\0\x99" * 8, ei) for i in range(10000))
        return tarda({1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: b"<</Length %d>>stream\n%s\nendstream" % (len(c), c),
                      3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 300 300]/Resources<<>>/Contents 4 0 R>>"}, "sin_ei")
    return min(con(ei) / con(b" EI") for _ in range(2))


def huecos_jpx():
    """Dos JPEG 2000 sin perdida, grandes y casi vacios, uno detras de otro: salen como tal cual, tambien donde no traen nada."""
    from PIL import Image
    flujo = lambda z, d=b"": b"<<%s/Length %d>>stream\n%s\nendstream" % (d, len(z), z)
    y, x = np.mgrid[:1700, :1700]
    a = [np.where(((x + 300 * k) // 150 % 5 + y // 170 % 4 == 3)[..., None], np.dstack([x * 7 + y, x ^ y, x + y * 3]) & 255, 128 + 60 * k).astype(np.uint8) for k in (0, 1)]
    v = []
    for jpx in (True, False):
        z = []
        for b in a:
            g = io.BytesIO()
            Image.fromarray(b).save(g, "JPEG2000", no_jp2=True, irreversible=False)
            z.append(flujo(g.getvalue() if jpx else zlib.compress(b.tobytes(), 1), b"/Type/XObject/Subtype/Image/Width 1700/Height 1700/BitsPerComponent 8"
                           b"/ColorSpace/DeviceRGB/Filter/" + (b"JPXDecode" if jpx else b"FlateDecode")))
        f, pre = graba({1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>",
                        3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 340 170]/Resources<</XObject<</I 5 0 R/J 6 0 R>>>>/Contents 4 0 R>>",
                        4: flujo(b"q 170 0 0 170 0 0 cm /I Do Q q 170 0 0 170 170 0 cm /J Do Q"), 5: z[0], 6: z[1]}, "huecos_jpx")
        v.append(p.ultima(os.environ.get("EXE", p.EXE), f, 3400, pre, "1"))
    return v[0] is None or v[1] is None or v[1].min() == v[1].max() or bool((v[0] != v[1]).any())


def tramos_w():
    """Un /W con muchisimos tramos cuesta lo que ocupa, y no lo que abarcan. Devuelve cuantas veces mas tardan los que van de punta
    a punta que los cortos; con hasta 3 intentos, que el PC puede estar a otra cosa."""
    g = io.BytesIO()
    abre().save(g)
    t = g.getvalue()
    flujo = lambda z: b"<</Length %d>>stream\n%s\nendstream" % (len(z), z)

    def con(q):
        return tarda({1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: flujo(b"BT /F 40 Tf 9 9 Td <0005> Tj ET"),
                3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Resources<</Font<</F 5 0 R>>>>/Contents 4 0 R>>",
                5: b"<</Type/Font/Subtype/Type0/BaseFont/X/Encoding/Identity-H/DescendantFonts[6 0 R]>>",
                6: b"<</Type/Font/Subtype/CIDFontType2/BaseFont/X/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/FontDescriptor 7 0 R"
                   b"/W 9 0 R/CIDToGIDMap/Identity>>",
                7: b"<</Type/FontDescriptor/FontName/X/Flags 4/FontBBox[0 0 999 999]/ItalicAngle 0/Ascent 999/Descent 0/CapHeight 700/StemV 80/FontFile2 8 0 R>>",
                8: flujo(t), 9: b"[" + q * 200000 + b"]"}, "tramos_w")
    return min(con(b"0 65535 300 ") / con(b"0 00015 300 ") for _ in range(3))


def tramos_cmap():
    """Lo mismo, con los tramos de un CMap incrustado."""
    g = io.BytesIO()
    abre().save(g)
    t = g.getvalue()
    flujo = lambda z: b"<</Length %d>>stream\n%s\nendstream" % (len(z), z)

    def con(q):
        return tarda({1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: flujo(b"BT /F 40 Tf 9 9 Td <0005> Tj ET"),
                3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Resources<</Font<</F 5 0 R>>>>/Contents 4 0 R>>",
                5: b"<</Type/Font/Subtype/Type0/BaseFont/X/Encoding 9 0 R/DescendantFonts[6 0 R]>>",
                6: b"<</Type/Font/Subtype/CIDFontType2/BaseFont/X/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/FontDescriptor 7 0 R>>",
                7: b"<</Type/FontDescriptor/FontName/X/Flags 4/FontBBox[0 0 999 999]/ItalicAngle 0/Ascent 999/Descent 0/CapHeight 700/StemV 80/FontFile2 8 0 R>>",
                8: flujo(t), 9: flujo(b"1 begincodespacerange <0000> <ffff> endcodespacerange\n9 begincidrange\n" + q * 20000 + b"endcidrange")}, "tramos_cmap")
    return min(con(b"<0000><ffff>0\n") / con(b"<0000><000f>0\n") for _ in range(3))


def tras_otra(nom, pags, veces, cajas=(None, None)):
    """Dos paginas (ancho, alto, recursos, contenido), cada una con un formulario de esa caja, en un proceso: la segunda sale como si fuera sola. Devuelve cuantas veces no."""
    objs = {1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R 5 0 R]/Count 2>>"}
    for k, (w, h, rec, c), caja in zip((3, 5), pags, cajas):
        objs[k] = f"<</Type/Page/Parent 2 0 R/MediaBox[0 0 {w} {h}]/Resources<<{rec}>>/Contents {k + 1} 0 R>>".encode()
        objs[k + 1] = b"<</Length %d>>stream\n%s\nendstream" % (len(c), b(c))
        objs[k + 4] = b(f"<</Type/XObject/Subtype/Form/BBox[{caja or f'0 0 {w} {h}'}]/Group<</S/Transparency/CS/DeviceGray>>/Length 27>>stream\n1 g 10 10 150 200 re f      \nendstream")
    o, off = b"%PDF-1.7\n", {}
    for k in sorted(objs):
        off[k] = len(o)
        o += b"%d 0 obj\n%s\nendobj\n" % (k, objs[k])
    x = len(o)
    o += b"xref\n0 10\n0000000000 65535 f \n" + b"".join(b"%010d 00000 n \n" % off.get(k, 0) for k in range(1, 10)) + b"trailer<</Size 10/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % x
    pre = os.path.join(SAL, nom)
    with open(pre + ".pdf", "wb") as g:
        g.write(o)

    def la2(*ks):
        return p.ultima(os.environ.get("EXE", p.EXE), pre + ".pdf", 500, pre, *ks)
    sola = la2("2")
    if sola is None:
        return veces
    return sum(a is None or bool((a != sola).any()) for a in (la2("1", "2") for _ in range(veces)))


def rendida():
    """Una funcion con tantos ifelse, uno dentro de otro, que no cabe en una tanda y va punto a punto: cuantas veces lo que tarda otra
    igual de honda que si cabe. Intentar la tanda dos veces era pagarlo casi todo doble."""
    def hace(k):
        f = "{ " + "dup " * 90 + "".join(f"91 index 7919 mul cvi 151 mod {i + 1} lt {{ pop .{i:03d} }} {{ " for i in range(k))
        f += "pop 1 " + "} ifelse " * k + "0 0 3 1 roll }"
        return graba({1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>",
                      3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Contents 4 0 R/Resources<</Shading<</S 5 0 R>>>>>>",
                      4: b"<</Length 5>>stream\n/S sh\nendstream",
                      5: b"<</ShadingType 1/ColorSpace/DeviceRGB/Matrix[200 0 0 200 0 0]/Function 6 0 R>>",
                      6: b"<</FunctionType 4/Domain[0 1 0 1]/Range[0 1 0 1 0 1]/Length %d>>stream\n%s\nendstream" % (len(f), f.encode())}, f"rendida{k}")
    casos, t = [hace(150), hace(30)], [[], []]
    for _ in range(5):
        for k, (f, pre) in enumerate(casos):
            t[k].append(segundos(f, pre, 60))
    return min(t[0]) / min(t[1])


def seguidas():
    """Paginas casi del mismo ancho."""
    r = random.Random(3)
    def cont(n):
        return "".join(f"{r.random():.2f} {r.random():.2f} .5 rg {r.uniform(0, 380):.1f} {r.uniform(0, 550):.1f} {r.uniform(1, 90):.1f} {r.uniform(1, 90):.1f} re f\n" for _ in range(n))
    return tras_otra("seguidas", [(461.5, 637.3, "", cont(3000)), (419.5, 595.3, "", cont(3000))], 6)


def giradas():
    """Una pagina de pie y otra apaisada, con los mismos pixeles y las dos con mascara suave."""
    return tras_otra("giradas", [(w, h, f"/ExtGState<</G<</SMask<</S/Luminosity/G {k} 0 R>>>>>>", f"/G gs 1 0 0 rg 0 0 {w} {h} re f")
                                 for w, h, k in ((300, 400, 7), (400, 300, 9))], 3)


def arrastra():
    """Una mascara suave con la /BBox fuera del recorte, y otra en la pagina siguiente."""
    return tras_otra("arrastra", [(300, 300, f"/ExtGState<</G<</SMask<</S/Luminosity/G {k} 0 R{mas}>>>>>>", c + "/G gs 1 0 0 rg 0 0 300 300 re f")
                                  for k, mas, c in ((7, "/BC[1]", "0 90 30 120 re W n "), (9, "", ""))], 3, ("200 100 280 200", None))


def asoman():
    """Un patron de tesela mayor que el paso, en muchas cajas pequenas: la tesela se dibuja una vez, y no una por caja. Cuantas veces
    lo que tarda con una caja."""
    r = random.Random(4)
    t = " ".join(f"{r.uniform(0, 68):.1f} {r.uniform(0, 68):.1f} m {r.uniform(0, 68):.1f} {r.uniform(0, 68):.1f} l S" for _ in range(6000)).encode()

    def con(n):
        c = b"/Pattern cs /P scn " + b" ".join(b"%d %d 1 1 re f" % (i % 40 * 5, i // 40 * 5) for i in range(n))
        return tarda({1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: b"<</Length %d>>stream\n%s\nendstream" % (len(c), c),
                      3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Resources<</Pattern<</P 5 0 R>>>>/Contents 4 0 R>>",
                      5: b"<</PatternType 1/PaintType 1/TilingType 1/BBox[0 0 70 70]/XStep 40/YStep 40/Resources<<>>/Length %d>>stream\n%s\nendstream" % (len(t), t)}, "asoman")
    return min(con(400) / con(1) for _ in range(3))


def en_circulo():
    """Muchos grupos aislados cuyos recursos llevan a otros que se nombran en circulo: esos se miran una vez, y no una por grupo.
    Cuantas veces lo que tarda con uno."""
    def con(n):
        c = b" ".join(b"/F%d Do" % i for i in range(n))
        o = {1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: b"<</Length %d>>stream\n%s\nendstream" % (len(c), c),
             3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Contents 4 0 R/Resources<</XObject<<%s>>>>>>" % b"".join(b"/F%d %d 0 R" % (i, i + 7) for i in range(n)),
             5: b"<</Type/XObject/Subtype/Form/BBox[0 0 9 9]/Resources 6 0 R/Length 1>>stream\n \nendstream",
             6: b"<</XObject<<%s>>>>" % b"".join(b"/x%d 5 0 R" % i for i in range(20000))}
        for i in range(n):
            c = b"0 0 1 rg %d 5 20 20 re f" % (i % 90)
            o[i + 7] = b"<</Type/XObject/Subtype/Form/BBox[0 0 200 200]/Group<</S/Transparency/I true>>/Resources<</XObject<</X 5 0 R>>/N%d 1>>/Length %d>>stream\n%s\nendstream" % (i, len(c), c)
        return tarda(o, "en_circulo")
    return min(con(100) / con(1) for _ in range(3))


def de_piezas():
    """Muchas letras Type3 de dos rellenos que se transparentan, del mismo tamano en pixeles en una pagina pequena y en otra grande: cada
    una se hace en su caja, y no en una capa como la pagina. Cuantas veces lo que tardan en la pequena."""
    flujo = lambda x: b"<</Length %d>>stream\n%s\nendstream" % (len(x), x)

    def con(lado):
        t = " ".join(f"1 0 0 1 {i * 37 % 1900 / 10} {i * 91 % 1900 / 10} Tm (a) Tj" for i in range(20000))
        o = {1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: flujo(f"/A gs BT /T {2000 / lado} Tf {t} ET".encode()),
             3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Contents 4 0 R/Resources<</Font<</T 5 0 R>>/ExtGState<</A<</ca .5>>>>>>>>",
             5: b"<</Type/Font/Subtype/Type3/FontBBox[0 0 1 1]/FontMatrix[1 0 0 1 0 0]/CharProcs<</a 6 0 R>>/Encoding<</Differences[97/a]>>/FirstChar 97/LastChar 97/Widths[1]>>",
             6: flujo(b"1 0 d0 1 0 0 rg 0 0 .6 .6 re f 0 0 1 rg .3 .3 .6 .6 re f")}
        return segundos(*graba(o, "de_piezas"), 60, lado)
    chica, grande = zip(*((con(200), con(4000)) for _ in range(4)))
    return min(grande) / min(chica)


def sin_cerrar():
    """Un grupo aislado con muchos nombres que llevan a un objeto que no se cierra, con un mega detras: buscar en cada uno llega hasta el
    final del fichero, y tiene que contar. Cuantas veces lo que tarda con un nombre."""
    def con(n):
        c = b"0 0 1 rg 5 5 20 20 re f"
        return tarda({1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: b"<</Length 5>>stream\n/F Do\nendstream",
                      3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Contents 4 0 R/Resources<</XObject<</F 5 0 R>>>>>>",
                      5: b"<</Type/XObject/Subtype/Form/BBox[0 0 200 200]/Group<</S/Transparency/I true>>/Resources<</XObject<<%s>>>>/Length %d>>stream\n%s\nendstream"
                         % (b"".join(b"/x%d 6 0 R" % i for i in range(n)), len(c), c),
                      6: b"<</Type/XObject/A[", 7: b"[" + b"<</A 1/B 2/C(hola)>>\n" * 50000 + b"]"}, "sin_cerrar")
    return min(con(600) / con(1) for _ in range(3))


def tras_tope():
    """Muchos sombreados que no fallan, con recortes que no son rectangulos, detras de uno que falla y gasta el tope de la pagina: ni
    cuestan mas ni cambian. Cuantas veces lo que tardan sin el, mas lo que tarda el solo."""
    r = random.Random(1)
    n = 400 if re.search(r"_(ub|asan)\b", os.path.basename(os.environ.get("EXE", p.EXE))) else 1500
    tri = " ".join(f"q {r.random() * 150:.1f} {r.random() * 150:.1f} m 5 5 l 9 3 l h W n /B sh Q" for _ in range(n))
    fun = lambda z: b"<</FunctionType 4/Domain[0 200 0 200]/Range[0 1 0 1 0 1]/Length %d>>stream\n%s\nendstream" % (len(z), z.encode())
    som = b"<</ShadingType 1/ColorSpace/DeviceRGB/Domain[0 200 0 200]/Function %d 0 R>>"

    def con(c, nom):
        f, pre = graba({1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: b"<</Length %d>>stream\n%s\nendstream" % (len(c), c.encode()),
                        3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Contents 4 0 R/Resources<</Shading<</A 5 0 R/B 6 0 R>>>>>>",
                        5: som % 7, 6: som % 8,
                        7: fun("{ add 400 div dup .5 gt { pop } if " + "dup sin exch cos add 360 mul " * 300 + "pop .5 dup dup }"),
                        8: fun("{ exch pop 200 div dup .5 gt { dup 1 } { .3 1 } ifelse index pop dup pop .5 exch }")}, nom)
        t = min(segundos(f, pre, 60, 1500) for _ in range(3))
        with open(pre + "_p1.ppm", "rb") as g:
            return t, g.read()
    (a, solo), (b, sin), (c, los_dos) = con("/A sh", "tope_a"), con(tri, "tope_b"), con("/A sh " + tri, "tope_c")
    return c / (a + b) if los_dos == sin and sin != solo else math.inf


def tarda_a(lado, nombre, cont, rec, caja, cat, *mas):
    """Lo que tarda en dibujar, a ese lado, una pagina con ese contenido y esos recursos; mas: los objetos del 5 en adelante."""
    o = {1: b"<</Type/Catalog/Pages 2 0 R%s>>" % cat, 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>", 4: b"<</Length %d>>stream\n%s\nendstream" % (len(cont), cont),
         3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 %d %d]/Resources<<%s>>/Contents 4 0 R>>" % (caja, caja, rec)}
    o.update({5 + i: x for i, x in enumerate(mas)})
    return segundos(*graba(o, nombre), lado=lado)


def mosaico(lado, c, rec=b""):
    return b"<</PatternType 1/PaintType 1/TilingType 1/BBox[0 0 %d %d]/XStep %d/YStep %d/Resources<<%s>>/Length %d>>stream\n%s\nendstream" % (
        lado, lado, lado, lado, rec, len(c), c)


def rayado():
    """Un rayado muy fino en una celda grande, con otro patron en sus recursos: no se mira punto a punto. Cuantas veces lo que tarda sin
    ese otro, que no se usa."""
    c = b" ".join(b"%.3f 0 m %.3f 0 l %.3f 100 l %.3f 100 l h" % (x, x + .33, x + 8.33, x + 8) for x in (i * 100 / 150 for i in range(150))) + b" f"
    t = lambda rec: tarda_a(1000, "rayado", b"/Pattern cs /P scn 5 5 600 600 re f", b"/Pattern<</P 5 0 R>>", 610, b"", mosaico(100, c, rec), mosaico(30, b"0 0 9 9 re f"))
    return t(b"/Pattern<</Q 6 0 R>>") / min(t(b"") for _ in range(3))


def trama():
    """Una trama de topos en celdas pequenas y giradas: salen de su textura, y los muchos lados no obligan a ir tesela a tesela. Cuantas
    veces lo que tarda con un solo topo en cada celda."""
    r = random.Random(4)

    def topo():
        x, y = r.uniform(.4, 6), r.uniform(.4, 6)
        return b"%.3f %.3f m %.3f %.3f %.3f %.3f %.3f %.3f c %.3f %.3f %.3f %.3f %.3f %.3f c h" % (
            x - .3, y, x - .3, y + .4, x + .3, y + .4, x + .3, y, x + .3, y - .4, x - .3, y - .4, x - .3, y)

    def t(n):
        c = b".2 .4 .8 rg " + b" ".join(topo() for _ in range(n)) + b" f"
        celda = b"<</PatternType 1/PaintType 1/TilingType 1/BBox[0 0 6.4 6.4]/XStep 6.8/YStep 6.8/Matrix[.955 .296 -.296 .955 0 0]/Resources<<>>/Length %d>>stream\n%s\nendstream" % (len(c), c)
        return min(tarda_a(1500, "trama", b"/Pattern cs /P scn 0 0 600 600 re f", b"/Pattern<</P 5 0 R>>", 600, b"", celda) for _ in range(3))
    return t(200) / t(1)


def recortes_rellenos():
    """Miles de caminos pequenos que recortan y se rellenan, con algo dentro. Cuantas veces lo que tarda con el relleno por un lado y el
    recorte por otro."""
    r = random.Random(3)
    v = [(r.uniform(5, 190), r.uniform(5, 190)) for _ in range(20000)]
    x = lambda a, z: b"%.2f %.2f m %.2f %.2f l %.2f %.2f l h" % (a - 2, z - 2, a + 2, z - 1, a, z + 2)

    def t(junto):
        c = b"\n".join(b"q 1 0 0 rg " + (x(a, z) + b" W f" if junto else x(a, z) + b" f " + x(a, z) + b" W n") + b" 0 0 1 rg %.1f %.1f 2 4 re f Q" % (a - 2, z - 2) for a, z in v)
        return tarda_a(1000, "recortes_rellenos", c, b"", 200, b"")
    return min(t(True) for _ in range(3)) / min(t(False) for _ in range(3))


def letras_fuera():
    """Muchisimas letras translucidas en pocos objetos de texto, casi todas fuera de la pagina: no se miran todas con todas. Cuantas veces lo
    que tardan opacas."""
    c = b"/G gs " + (b"BT /F 1 Tf 30 Tc 1 40 Td (" + b"x" * 16000 + b") Tj ET\n") * 12
    t = lambda ca: min(tarda_a(1000, "letras_fuera", c, b"/ExtGState<</G<</ca %s>>>>/Font<</F<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>>>" % ca, 90, b"") for _ in range(3))
    return t(b".5") / t(b"1")


def letras_de_piezas():
    """Una pagina de letras Type 3 translucidas de dos piezas, cada una por su capa. Cuantas veces lo que tardan opacas."""
    c = b"/G gs BT /F 1.5 Tf 1.5 TL 1 85 Td " + (b"(" + b"a" * 55 + b") Tj T* ") * 50 + b"ET"
    z = b"1 0 0 0 1 1 d1 0 0 .6 .6 re f .3 .3 .6 .6 re f"
    f = (b"<</Type/Font/Subtype/Type3/FontBBox[0 0 1 1]/FontMatrix[1 0 0 1 0 0]/CharProcs<</a 6 0 R>>/Encoding<</Differences[97/a]>>/FirstChar 97/LastChar 97/Widths[1]>>")
    t = lambda ca: min(tarda_a(1000, "letras_de_piezas", c, b"/ExtGState<</G<</ca %s>>>>/Font<</F 5 0 R>>" % ca, 90, b"", f, b"<</Length %d>>stream\n%s\nendstream" % (len(z), z)) for _ in range(3))
    return t(b".5") / t(b"1")


def capas_marcadas():
    """Muchas marcas de contenido opcional: si se ve una capa se decide una vez. Cuantas veces lo que tarda sin marcas."""
    n = 30
    o = [b"<</Type/OCG/Name(%d)/Usage<</View<</ViewState/ON>>>>>>" % i for i in range(n)]
    todas = b" ".join(b"%d 0 R" % (5 + i) for i in range(n))
    cat = b"/OCProperties<</OCGs[%s]/D<</Order[%s]/ON[%s]/AS[<</Event/View/Category[/View]/OCGs[%s]>>]>>>>" % (todas, todas, todas, todas)
    rec = b"/Properties<<%s>>" % b"".join(b"/M%d %d 0 R" % (i, 5 + i) for i in range(n))

    def t(marca):
        c = b" ".join((b"/OC /M%d BDC " % (i % n) if marca else b"") + b"0 0 %.2f rg %d %d 3 3 re f" % (i % 7 / 7, i % 190, i * 7 % 190)
                      + (b" EMC" if marca else b"") for i in range(20000))
        return tarda_a(1000, "capas_marcadas", c, rec, 200, cat, *o)
    return min(t(True) for _ in range(3)) / min(t(False) for _ in range(3))


def capas_en_grupos(ve):
    """Muchos grupos de muchas capas, escondidas todas menos la primera: cada capa se mira una vez. Cuantas veces lo que tarda con
    pocas en cada grupo, o infinito si se ven otros grupos que los que la llevan. ve: con expresiones."""
    n = 1500
    cat = b"/OCProperties<</OCGs[%s]/D<</OFF[%s]>>>>" % ((b" ".join(b"%d 0 R" % (5 + i) for i in range(n)),) * 2)
    cat = cat.replace(b"/OFF[5 0 R", b"/OFF[")
    rec = b"/Properties<<%s>>" % b"".join(b"/M%d %d 0 R" % (i, 5 + n + i) for i in range(n))
    c = b"0 .5 0 rg 0 0 200 200 re f 0 0 1 rg " + b" ".join(b"/OC /M%d BDC %d %d 4 4 re f EMC" % (i, i % 40 * 5, i // 40 * 5) for i in range(n))

    def t(k):
        gs = [[(7 * j + 13 * i) % n for i in range(k)] for j in range(n)]
        refs = [b" ".join(b"%d 0 R" % (5 + i) for i in g) for g in gs]
        s = tarda_a(400, "capas_en_grupos", c, rec, 200, cat, *[b"<</Type/OCG/Name(%d)>>" % i for i in range(n)],
                    *((b"<</Type/OCMD/VE[/Or %s]>>" if ve else b"<</Type/OCMD/OCGs[%s]>>") % x for x in refs))
        a = p.ppm(os.path.join(SAL, "capas_en_grupos_p1.ppm"))
        se_ven = [a[395 - i // 40 * 10, i % 40 * 10 + 4, 2] == 255 for i in range(n)]
        # Si falla la imagen de control, dividir por infinito daria un cero que pasaria la prueba.
        if se_ven != [0 in g for g in gs] or not math.isfinite(s):
            raise SinPagina(f"capas_en_grupos({ve}), {k} capas por grupo: dibujo o tiempo incorrecto")
        return s
    return t(150) / max(t(3), 0.05)          # con pocas ya no cuesta nada: contra eso, cualquier cosa seria mucho


def muchos_patrones():
    """Cien patrones en una pagina: sus teselas se guardan igual que si fueran sesenta. Cuantas veces lo que tarda con esos."""
    raya = b" ".join(b"%d 0 m %d 16 l S" % (j % 16, j * 7 % 16) for j in range(200))

    def t(n):
        c = b"/Pattern cs " + b" ".join(b"/P%d scn %d %d 40 40 re f" % (i % n, i % 20 * 10, i // 20 * 10) for i in range(400))
        return tarda_a(1000, "muchos_patrones", c, b"/Pattern<<%s>>" % b"".join(b"/P%d %d 0 R" % (i, 5 + i) for i in range(n)), 200, b"",
                       *(mosaico(16, b"0 0 %.2f RG " % (i / n) + raya) for i in range(n)))
    return min(t(100) for _ in range(2)) / min(t(60) for _ in range(2))


def escaneo():
    """Una imagen de mas de 16,8 millones de pixeles que se ve casi a su tamano: cuantas veces lo que tarda otra que no llega."""
    def t(n):
        a = np.full((n, n), 255, np.uint8)
        a[(np.arange(n) // 20 % 2 == 0)[:, None] & (np.arange(n) * 7 // 90 % 3 == 0)[None, :]] = 20
        z = zlib.compress(a.tobytes(), 4)
        im = b"<</Subtype/Image/Width %d/Height %d/BitsPerComponent 8/ColorSpace/DeviceGray/Filter/FlateDecode/Length %d>>stream\n%s\nendstream" % (n, n, len(z), z)
        return min(tarda_a(4000, "escaneo", b"200 0 0 200 0 0 cm /I Do", b"/XObject<</I 5 0 R>>", 200, b"", im) for _ in range(4))
    return t(4110) / t(4080)


def apaisada():
    """Una imagen de mas de 16,8 millones de pixeles, anchisima y casi sin reducir a lo alto: lo que se aparta de la media de cada pixel."""
    f = np.arange(60000) // 37 * 11 % 256
    z = zlib.compress(np.tile(f.astype(np.uint8), (300, 1)).tobytes(), 4)
    im = b"<</Subtype/Image/Width 60000/Height 300/BitsPerComponent 8/ColorSpace/DeviceGray/Filter/FlateDecode/Length %d>>stream\n%s\nendstream" % (len(z), z)
    tarda_a(200, "apaisada", b"200 0 0 200 0 0 cm /I Do", b"/XObject<</I 5 0 R>>", 200, b"", im)
    a = p.ppm(os.path.join(SAL, "apaisada_p1.ppm")).astype(float)
    return np.abs(a - f.reshape(200, 300).mean(1)[None, :, None]).max()


def estreno():
    """Una pagina muy grande con un patron: lo que no se pinta queda en blanco aunque la pagina se blanquee mientras se dibuja la
    tesela, que tiene otras medidas. Devuelve cuantas veces no."""
    r = random.Random(5)
    v = lambda: f"{r.uniform(0, 13):.2f}"
    d = Doc(r)
    t = d.flujo("/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 13 13]/XStep 13/YStep 13/Resources<<>>",
                "".join(f"{r.random():.2f} g {v()} {v()} m {v()} {v()} {v()} {v()} {v()} {v()} c f\n" for _ in range(500)))
    d.pon("/Pattern cs /" + d.res("Pattern", t) + " scn 0 0 40 40 re f")
    f = os.path.join(SAL, "estreno.pdf")
    with open(f, "wb") as g:
        g.write(d.bytes())
    mal = 0
    for _ in range(6):
        a = p.dibuja(f, 4000, os.environ.get("EXE", p.EXE), "estreno", 60)[2]
        mal += a is None or a[:, 2000:].min() < 255 or a[2000:].min() < 255 or a[:2000, :2000].min() == 255
    return mal


def crecen(n):
    """Un PDF de n paginas vacias, cada una mayor que la anterior."""
    objs = [b"<</Type/Catalog/Pages 2 0 R>>", b"<</Type/Pages/Count %d/Kids[%s]>>" % (n, b" ".join(b"%d 0 R" % (3 + i) for i in range(n)))]
    objs += [b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 1000 %d]/Resources<<>>>>" % (500 + 10 * i) for i in range(n)]
    o, off = b"%PDF-1.7\n", []
    for i, x in enumerate(objs):
        off.append(len(o))
        o += b"%d 0 obj\n%s\nendobj\n" % (i + 1, x)
    x = len(o)
    o += b"xref\n0 %d\n0000000000 65535 f \n" % (n + 3) + b"".join(b"%010d 00000 n \n" % k for k in off)
    o += b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % (n + 3, x)
    f = os.path.join(SAL, "crecen.pdf")
    with open(f, "wb") as g:
        g.write(o)
    return f


def sueltos():
    """Paginas cada vez mayores en un proceso: cada una estrena memoria y crea sus hilos, y Windows no los suelta si no se recogen.
    Devuelve cuantos recursos del sistema (handles) ha ido dejando, o 0 en otros sistemas, donde no se cuentan asi."""
    if os.name != "nt":
        return 0
    import ctypes
    n = 40
    f = crecen(n)
    q = subprocess.Popen([os.environ.get("EXE", p.EXE), f, "2500", os.path.join(SAL, "sueltos"), *(str(i + 1) for i in range(n))], stdout=subprocess.PIPE)
    k, v, hay = ctypes.c_ulong(), [], 0
    for x in q.stdout:                     # una linea por pagina
        hay += b'"paso":"pagina"' in x
        if ctypes.windll.kernel32.GetProcessHandleCount(ctypes.c_void_p(int(q._handle)), ctypes.byref(k)) and k.value:
            v.append(k.value)
    q.wait()
    for i in range(n):
        s = os.path.join(SAL, f"sueltos_p{i + 1}.ppm")
        if os.path.exists(s):
            os.remove(s)
    if hay != n or q.returncode or len(v) < 5:
        raise SinPagina(f"crecen.pdf: rc {q.returncode}, {hay} paginas de {n}, contadas {len(v)}")
    return v[-1] - v[4]                    # en las primeras se crean los hilos que se quedan


def motas():
    """Cien trazos, o rellenos, que se cruzan con cada modo de fusion sobre un fondo opaco. Los canales que se miran se tienen que quedar
    en 0 o en 1, o el gris en gris: el redondeo no puede crecer de uno a otro. Devuelve los que no."""
    rojo, gris = ".47 0 0", ".47 .47 .47"
    modos = [("Overlay", rojo, "1 1 .7"), ("ColorDodge", rojo, "1 1 .7"), ("ColorDodge", rojo, ".9 .8 .7"), ("ColorBurn", ".47 1 1", ".1 .2 .3"),
             ("SoftLight", rojo, "1 1 .7"), ("HardLight", rojo, "1 0 0"), ("Difference", rojo, "1 0 0"), ("Exclusion", rojo, "1 0 0"),
             ("Lighten", rojo, "1 0 0"), ("Darken", rojo, "1 1 .7"), ("Saturation", gris, "1 .2 .7"), ("Hue", gris, "1 .2 .7"), ("Luminosity", gris, "1 .2 .7")]
    mal = []
    for bm, b, c in modos:
        for trazos in (True, False):
            d = Doc(random.Random(1))
            x = f"{c} RG {c} rg 8 w " + d.gs(f"<</BM/{bm}>>")
            for i in range(100):
                u, v = math.cos(math.pi * i / 100), math.sin(math.pi * i / 100)
                q = ((-1, 0), (1, 0)) if trazos else ((-1, 1), (1, 1), (1, -1), (-1, -1))
                q = [ns(45 + s * 40 * u - t * 4 * v, 45 + s * 40 * v + t * 4 * u) for s, t in q]
                x += q[0] + " m " + "".join(k + " l " for k in q[1:]) + ("S " if trazos else "f ")
            f = f"{b} rg 0 0 90 90 re f "
            capas = d.gs("<</ca .9>>") + f * 7 + d.gs("<</ca 1>>")       # opaco, pero no del todo: 1 - 1e-7
            aisla = "/Group<</S/Transparency/I true>>"
            d.pon(f + x)
            d.pon(f + d.do(d.form(x, mas="/Group<</S/Transparency>>", rec=d.rec)))
            d.pon(d.do(d.form(f + x, mas=aisla, rec=d.rec)))
            d.pon(d.do(d.form(capas + x, mas=aisla, rec=d.rec)))
            nom = os.path.join(SAL, "motas.pdf")
            with open(nom, "wb") as g:
                g.write(d.bytes())
            a, m = nuestro(nom)
            for i, donde in enumerate(("la pagina", "un grupo", "un grupo aislado", "siete capas")):
                if a is not None:
                    z = a[12 + 200 * (i // 2):188 + 200 * (i // 2), 12 + 200 * (i % 2):188 + 200 * (i % 2)].astype(int)
                    k = np.ptp(z, axis=2) if b == gris else np.abs(z[..., 1:] - (255 if bm == "ColorBurn" else 0)).max(2)
                    m = f"{(k > 1).sum()} pixeles" if k.max() > 1 else ""
                if m:
                    mal.append(f"{'trazos' if trazos else 'rellenos'} con {bm} en {donde}: {m}")
    return mal


def esperas():
    """Esas paginas, con mas procesos a la vez que nucleos, para que el sistema pare a los hilos en cualquier sitio: ninguno se puede
    quedar esperando a un hilo que no llego a empezar. Devuelve cuantos procesos se quedan parados."""
    n = 30
    f = crecen(n)

    def una(_):                            # sin sitio donde escribir: aqui el dibujo da igual, y el disco lo frena todo
        q = subprocess.Popen([os.environ.get("EXE", p.EXE), f, "2500", os.path.join(SAL, "no_esta", "x"), *(str(i + 1) for i in range(n))], stdout=subprocess.PIPE)
        try:
            return q.communicate(timeout=60)[0].count(b'"paso":"pagina"') != n
        except subprocess.TimeoutExpired:
            q.kill()
            q.communicate()
            return True
    k = os.cpu_count() + 8
    with ThreadPoolExecutor(k) as ex:
        return sum(ex.map(una, range(4 * k)))


def reservadas():
    """Una imagen en dos paginas, en un proceso: lo guardado de la primera no puede cambiar la segunda. Devuelve las que fallan."""
    from PIL import Image
    y, x = np.mgrid[:1600, :1600]
    def jp2(a, **k):
        g = io.BytesIO()
        Image.fromarray(a.astype(np.uint8)).save(g, "JPEG2000", **k)
        return g.getvalue()
    grande = np.zeros((5000, 5000, 3), np.uint8)
    grande[:, ::16] = grande[::16] = 255
    for k in range(1, 8):
        grande[:, k::16] = grande[:, ::16]
        grande[k::16] = grande[::16]
    raya = np.where((x // 8 + y // 8) % 2, 255, 0)[:, :, None].repeat(3, 2)
    im = lambda w, z, mas: b"<</Subtype/Image/Width %d/Height %d/BitsPerComponent 8%s/Length %d>>stream\n%s\nendstream" % (w, w, mas, len(z), z)
    gris, rgb, zl = b"/ColorSpace/DeviceGray", b"/ColorSpace/DeviceRGB", b"/Filter/FlateDecode"
    casos = [
        ("enorme y girada", [im(5000, zlib.compress(grande.tobytes(), 1), rgb + zl)], b"", b"", (120, 860)),
        ("/SMask JPEG 2000 en color", [im(8, zlib.compress(bytes(192)), rgb + zl + b"/SMask 9 0 R"), im(1600, jp2(raya), rgb + b"/Filter/JPXDecode")], b"", b"", (60, 500)),
        # la mascara, pintada suelta antes, sale entera de lo guardado; y la imagen se lee reducida
        *((f"/SMask en color ya guardada, {q}", [im(1600, jp2(raya), cs + b"/Filter/JPXDecode/SMask 9 0 R"), im(64, b"\xff" * 12288, rgb + mas)], b"", b"", (60, 500), b"/M Do") for q, cs, mas in (
            ("con la imagen reducida", rgb, b""), ("con /Matte", b"/ColorSpace[/Lab<</WhitePoint[.95 1 1.09]>>]", b"/Matte[0 0 0]"))),
        ("cada pagina con su espacio de color", [im(16, bytes(range(0, 256)), b"/ColorSpace/C")], b"/C/DeviceGray", b"/C[/Indexed/DeviceRGB 255<%s>]" % (b"FF0000" * 128 + b"0000FF" * 128), (300, 300)),
        ("un espacio de color que solo entiende la segunda", [im(16, bytes(range(0, 256)), b"/ColorSpace[/C]")], b"/C/DeviceGray", b"/C[/Separation/X/DeviceRGB<</FunctionType 2/Domain[0 1]/C0[1 1 1]/C1[0 1 0]/N 1>>]", (300, 300)),
    ]
    rec = b"<</XObject<</X 8 0 R/M 9 0 R>>/ColorSpace<<%s>>>>"
    mal = []
    for nom, objs, c1, c2, lados, *antes in casos:
        o = {1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R 5 0 R]/Count 2>>"}
        for k, lado, cs in ((3, lados[0], c1), (5, lados[1], c2)):
            c = b"q .8 .6 -.6 .8 350 80 cm %d 0 0 %d 0 0 cm %s /X Do Q" % (lado, lado, antes[0] if antes and k == 3 else b"")
            o[k] = b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 800 800]/Resources %s/Contents %d 0 R>>" % (rec % cs if cs else b"7 0 R", k + 1)
            o[k + 1] = b"<</Length %d>>stream\n%s\nendstream" % (len(c), c)
        o[7] = rec % b""                 # las dos con los mismos
        o.update(enumerate(objs, 8))
        z, off = b"%PDF-1.7\n", {}
        for k in sorted(o):
            off[k] = len(z)
            z += b"%d 0 obj\n%s\nendobj\n" % (k, o[k])
        q = len(z)
        z += b"xref\n0 1\n0000000000 65535 f \n" + b"".join(b"%d 1\n%010d 00000 n \n" % (k, off[k]) for k in off) + b"trailer<</Size 10/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % q
        f, pre = os.path.join(SAL, "reservada.pdf"), os.path.join(SAL, "reservada")
        with open(f, "wb") as g:
            g.write(z)
        r = [p.ultima(os.environ.get("EXE", p.EXE), f, 800, pre, *ks, limite=120) for ks in ("12", "2")]
        if r[0] is None or r[1] is None:
            mal.append(f"{nom} (no sale)")
        elif np.abs(r[0] - r[1]).max() > 6 or r[1].min() == 255:
            mal.append(f"{nom} ({np.abs(r[0] - r[1]).max()})")
    return mal


def fallan():
    """Sombreados cuya funcion falla en unos puntos: en esos se ve el fondo, y en los demas sale lo que tiene que salir, vayan
    como vayan los hilos; o sea, lo mismo que si ahi diera el color del fondo. Y sin tardar mucho mas. Devuelve lo que esta mal."""
    r = random.Random(5)
    lejos = "2 copy 500 sub dup mul exch 500 sub dup mul add 90000 gt 3 1 roll "
    calcula = " ".join(["dup mul 1.0001 mul .3 add sin"] * 330)
    vueltas = lambda n: "0 0 4 2 roll " + "\n".join(["4 copy pop pop dup mul exch dup mul add 9 lt { 4 2 roll 1 index .001 mul add exch .7 mul exch 4 2 roll } if"] * n) + " pop pop exch pop .3 "
    ronda = " ".join(f"dup dup mul {r.randrange(4096)} add 3 -1 roll add 3331 mod" for _ in range(40))
    # la funcion, con @ en lo que se hace donde falla: con lo que hay en la pila, o dejando el fondo
    casos = [("en una rama", "{ " + lejos + "add .0005 mul .2 .3 4 -1 roll { @ } if }", "pop pop pop pop", "pop pop pop 0 0 1"),
             ("detras de las ramas", "{ " + lejos + "add .0005 mul .2 .3 4 -1 roll { @ } if }", "pop pop pop", "pop pop pop 0 0 1"),
             ("en casi todo", "{ 2 copy add 400 gt 3 1 roll add .001 mul .2 .3 4 -1 roll { @ } if }", "pop", "pop pop pop 0 0 1"),
             ("en el centro", "{ 500 sub dup mul exch 500 sub dup mul add 90000 lt { @ } { 0 1 0 } ifelse }", "1", "0 0 1"),
             ("con un index", "{ exch pop 250 div cvi dup 2 gt { @ } { 0 1 0 4 -1 roll index 1 exch 0 } ifelse }", "3 index", "pop 0 0 1"),
             ("con un copy de cuantos sean", "{ " + lejos + "add cvi 4 mod 1 .2 .7 4 -1 roll 4 index { @ } if copy }", "100 add", "pop 0 0 1 0"),
             *((nom, "{ " + lejos + ".001 mul exch .001 mul exch " + vueltas(n) + ".6 4 -1 roll { @ } if }", "pop pop pop", "pop pop pop 0 0 1") for nom, n in (("detras de un bucle", 60), ("detras de un bucle larguisimo", 9000))),
             ("detras de unas rondas", "{ cvi exch cvi " + ronda + " 2 copy add 2 mod 0 eq 3 1 roll 4096 div exch 4096 div .5 4 -1 roll { @ } if }", "pop", "pop pop pop 0 0 1"),
             ("y es larga", "{ " + lejos + "add " + calcula + " .2 .3 4 -1 roll { @ } if }", "pop pop pop", "pop pop pop 0 0 1")]
    f = os.path.join(SAL, "falla.pdf")
    mal = 0
    for nom, prog, falla, fondo in casos:
        for lado in (150, 900) + (1500,) * (nom == "y es larga"):
            v, seg = [], []
            for que in (falla, fondo):
                with open(f, "wb") as g:
                    g.write(p.pdf(prog.replace("@", que), (0, 1000, 0, 1000), caja="0 0 200 200", cont="0 0 1 rg 0 0 200 200 re f /S sh", sh="/Matrix[.24 0 0 .24 -20 -20]"))
                try:
                    rc, sal, a = p.dibuja(f, lado, os.environ.get("EXE", p.EXE), "falla", 60)
                except subprocess.TimeoutExpired:
                    rc, sal, a = 0, "cuelgue", None
                v.append(a)
                seg += [float(x) for x in re.findall(r'"paso":"pagina".*?"s":([0-9.]+)', sal)] or [99]
            m = ("sin dibujo" if v[0] is None or v[1] is None else "la prueba no pinta nada" if (v[1] == v[1][0, 0]).all() else
                 f"{(np.abs(v[0] - v[1]).max(2) > 1).mean():.1%} de los puntos mal" if np.abs(v[0] - v[1]).max() > 1 else
                 f"tarda {seg[0]:.2f} s, y sin fallar {seg[1]:.2f}" if seg[0] > 4 * PRESTADA * seg[1] + .3 else "")
            if m:
                print(f"MAL funcion que falla {nom}, a {lado}: {m}")
                mal += 1
    return mal


def agotan():
    """Muchos sombreados cuya funcion falla en una parte, y es de las caras: la pagina tiene que salir, y uno que no falla y va detras
    se tiene que ver. Pintar lo que vale de todos los que fallan llevaria mas de lo que se espera a una pagina. Devuelve lo que esta mal."""
    r = random.Random(3)
    fluye = lambda z, dic="": b"<<%s/Length %d>>stream\n%s\nendstream" % (dic.encode(), len(z), z.encode())
    k4 = lambda dom: f"/FunctionType 4/Domain[{dom}]/Range[0 1 0 1 0 1]"
    # doce alturas de pila segun el punto; con menos de una docena de dup, al final faltan valores
    cara = " ".join(f"dup {k / 12:.4f} gt {{ dup }} if" for k in range(12)) + " dup sin exch cos add 360 mul" * 200 + " pop pop dup dup dup }"
    media = "dup .5 gt { pop pop pop pop } if dup" + " dup sin exch cos add 360 mul" * 300 + " pop dup dup }"       # falla en media pagina
    caja = lambda: f"{r.random() * 190:.1f} {r.random() * 190:.1f} 9 9 re"
    eje = "<</ShadingType 2/ColorSpace/DeviceRGB/Coords[0 %.2f 200 9]/Function 5 0 R>>"
    uno = "<</ShadingType 1/ColorSpace/DeviceRGB/Domain[0 200 0 200]/Function 5 0 R>>"
    # los de comprobar (_ub y _asan) van varias veces mas despacio y a ratos no llegaban a tiempo: ahi, la cuarta parte de cada cosa. Si el
    # tope de lo que se gasta funciona se mira con el normal; con estos, que no haya errores y que se vea el que no falla
    exe = os.environ.get("EXE", p.EXE)
    n = 4 if re.search(r"_(ub|asan)\b", os.path.basename(exe)) else 1
    casos = [("a lo largo de un eje", 200, "{ " + cara, "0 1", [eje % (i / 20) for i in range(2500 // n)], [f"/S{i} sh" for i in range(2500 // n)]),
             ("de la pagina entera", 1500, "{ add 400 div " + cara, "0 200 0 200", [uno], ["q 1 0 0 1 9 9 cm /S0 sh Q"] * (300 // n)),
             ("pequenos", 1500, "{ add 400 div " + media, "0 200 0 200", [uno], [f"q {caja()} W n /S0 sh Q" for _ in range(3000 // n)]),
             ("de patron en cajas", 1500, "{ add 400 div " + media, "0 200 0 200", [uno], ["/Pattern cs"] + [f"/P scn {caja()} f" for _ in range(800 // n)])]
    mal = 0
    for nom, lado, prog, dom, ss, cont in casos:
        cont = " ".join(cont) + " q 80 80 40 40 re W n /V sh Q"
        objs = {1: b"<</Type/Catalog/Pages 2 0 R>>", 2: b"<</Type/Pages/Kids[3 0 R]/Count 1>>",
                3: b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Contents 4 0 R/Resources<</Shading<<%s/V 6 0 R>>/Pattern<</P 8 0 R>>>>>>"
                   % " ".join(f"/S{i} {9 + i} 0 R" for i in range(len(ss))).encode(),
                4: fluye(cont), 5: fluye(prog, k4(dom)),
                6: b"<</ShadingType 1/ColorSpace/DeviceRGB/Domain[0 200 0 200]/Function 7 0 R>>",
                7: fluye("{ gt { 0 1 0 } { 7 0 1 0 } ifelse }", k4("0 200 0 200")),
                8: b"<</PatternType 2/Shading 9 0 R>>"}
        objs.update({9 + i: x.encode() for i, x in enumerate(ss)})
        f, _ = graba(objs, "agotan")
        try:
            _, sal, a = p.dibuja(f, lado, exe, "agotan", 60)
        except subprocess.TimeoutExpired:
            a, sal = None, "cuelgue"
        m = f"la pagina no sale: {sal[-90:].strip()}" if a is None else "" if tuple(a[lado // 2, lado // 2]) == (0, 255, 0) else "no se ve el que no falla"
        if m:
            print(f"MAL muchos sombreados que fallan, {nom}: {m}")
            mal += 1
    return mal


def casos_nombres():
    """Fuentes hechas aqui, de cajas: Type 1 con sus rarezas, glifos por su nombre, y CMaps propios. Cada una, contra las cajas."""
    P = lambda f, *a: struct.pack(">" + f, *a)
    cajas = {".notdef": (0, 0, 0, 0), "A": (100, 0, 400, 700), "B": (100, 0, 800, 300), "C": (300, 200, 300, 500), "acute": (200, 750, 200, 150)}
    dx = lambda *l: "0 g " + "".join(f"{n(5 + 32 * x + .032 * a)} {n(30 + .032 * (y + b_))} {n(.032 * w)} {n(.032 * h)} re " for g, x, y in l for a, b_, w, h in (cajas[g],)) + "f"
    COD = {"rmoveto": b"\x15", "hlineto": b"\6", "vlineto": b"\7", "closepath": b"\t", "callsubr": b"\n", "return": b"\x0b", "hsbw": b"\r", "endchar": b"\x0e",
           "seac": b"\x0c\6", "sbw": b"\x0c\7", "callothersubr": b"\x0c\x10", "pop": b"\x0c\x11"}
    cs = lambda t: b"".join(COD.get(w) or _t1num(int(w)) for w in t.split())

    def caja(g, sb=0, cab=None):
        x, y, w, h = cajas[g]
        return f"{cab or f'{sb} 1000 hsbw'} {x - sb} {y} rmoveto {w} hlineto {h} vlineto {-w} hlineto closepath endchar"

    def t1(d, enc="", fm="0.001 0 0 0.001 0 0", claro="", subrs=("return",) * 4, detras=False, **otros):
        gs = {**{g: caja(g) for g in cajas}, **otros}
        sella = lambda t: _t1cif(b"\0\0\0\0" + cs(t), 4330)
        pri = [b"/Subrs %d array\n" % len(subrs) + b"".join(b"dup %d %d RD " % (i, len(sella(x))) + sella(x) + b" NP\n" for i, x in enumerate(subrs)) + b"ND\n",
               b"2 index /CharStrings %d dict dup begin\n" % len(gs) + b"".join(f"/{g} {len(sella(x))} RD ".encode() + sella(x) + b" ND\n" for g, x in gs.items()) + b"end\n"]
        pri = b"dup /Private 9 dict dup begin /lenIV 4 def\n" + b"".join(pri[::-1] if detras else pri) + b"end\n"
        cab = f"%!PS-AdobeFont-1.0: X\n{claro}/FontMatrix [{fm}] def\n/Encoding StandardEncoding def\ncurrentfile eexec\n".encode()
        z = _t1cif(b"abcd" + pri, 55665)
        fd = descriptor(d, 4, "FontFile", cab + z, f"/Length1 {len(cab)}/Length2 {len(z)}/Length3 0")
        return d.res("Font", d.obj(f"<</Type/Font/Subtype/Type1/BaseFont/X/FirstChar 65/LastChar 67/Widths[1000 1000 1000]{enc}/FontDescriptor {fd}>>"))

    def tt(cmaps, post):
        gl = [b""]
        for x, y, w, h in list(cajas.values())[1:4]:
            gl.append(P("5h", 1, x, y, x + w, y + h) + P("HH", 3, 0) + b"\1" * 4 + P("4h", x, w, 0, -w) + P("4h", y, 0, h, 0))
        gl = [g + b"\0" * (-len(g) % 4) for g in gl]
        cm, z = P("HH", 0, len(cmaps)), b""
        for (p_, e), t in cmaps:
            cm += P("HHI", p_, e, 4 + 8 * len(cmaps) + len(z))
            z += t
        t = {"head": P("IIIIHHqqhhhhHHhhh", 65536, 65536, 0, 0x5F0F3CF5, 11, 1000, 0, 0, 0, 0, 1000, 900, 0, 8, 2, 1, 0), "maxp": P("I14H", 65536, 4, 4, 1, 4, 1, 1, *[0] * 8),
             "hhea": P("IhhhHhhhhhhhhhhhH", 65536, 900, 0, 0, 1000, *[0] * 11, 4), "hmtx": P("Hh", 1000, 0) + P("Hh", 1000, 100) * 2 + P("Hh", 1000, 300),
             "glyf": b"".join(gl), "loca": P("5I", *(sum(map(len, gl[:i])) for i in range(5))), "post": post}
        if cmaps:
            t["cmap"] = cm + z
        o, z = P("I4H", 65536, len(t), 0, 0, 0), b""
        for k in sorted(t):
            o += k.encode() + P("III", 0, 12 + 16 * len(t) + len(z), len(t[k]))
            z += t[k] + b"\0" * (-len(t[k]) % 4)
        return o + z
    c0 = P("3H", 0, 262, 0) + bytes([0] * 65 + [1, 2, 3] + [0] * 188)
    c2 = P("3H", 2, 532, 0) + b"\0" * 512 + P("HHhH", 65, 3, 0, 2) + P("3H", 1, 2, 3)
    c10 = P("HHIIII", 10, 0, 26, 0, 65, 3) + P("3H", 1, 2, 3)
    c13 = P("HHIII", 13, 0, 40, 0, 2) + P("6I", 65, 66, 1, 67, 67, 3)
    p3, p1 = P("IIhhIIIII", 0x30000, *[0] * 8), P("IIhhIIIII", 0x10000, *[0] * 8)

    def p2(*l):
        return P("IIhhIIIII", 0x20000, *[0] * 8) + P("5H", 4, 0, 258, 259, 260) + b"".join(bytes([len(x)]) + x.encode() for x in l)

    def simple(d, prog, *nombres):
        enc = f"/Encoding<</BaseEncoding/WinAnsiEncoding/Differences[65{''.join('/' + x for x in nombres)}]>>"
        fd = descriptor(d, 32, "FontFile2", prog, f"/Length1 {len(prog)}")
        return d.res("Font", d.obj(f"<</Type/Font/Subtype/TrueType/BaseFont/X/FirstChar 65/LastChar 67/Widths[1000 1000 1000]{enc}/FontDescriptor {fd}>>"))

    def cid(d, cmap, dic=""):
        prog = tt([], p3)
        fd = descriptor(d, 4, "FontFile2", prog, f"/Length1 {len(prog)}")
        h = d.obj(f"<</Type/Font/Subtype/CIDFontType2/BaseFont/X/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/FontDescriptor {fd}/DW 1000/CIDToGIDMap/Identity>>")
        return d.res("Font", d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/X/Encoding {d.flujo('/Type/CMap/CMapName/X' + dic, cmap)}/DescendantFonts[{h}]>>"))

    def adobe(d, nombre, col, *cids):          # un CMap de los de Adobe: los CID que salen, a las cajas
        prog, m = tt([], p3), bytearray(2 * max(cids) + 2)
        for i, c in enumerate(cids):
            m[2 * c:2 * c + 2] = P("H", i + 1)
        fd = descriptor(d, 4, "FontFile2", prog, f"/Length1 {len(prog)}")
        h = d.obj(f"<</Type/Font/Subtype/CIDFontType2/BaseFont/X/CIDSystemInfo<</Registry(Adobe)/Ordering({col})/Supplement 6>>/FontDescriptor {fd}/DW 1000/CIDToGIDMap {d.flujo('', bytes(m))}>>")
        return d.res("Font", d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/X/Encoding/{nombre}/DescendantFonts[{h}]>>"))
    pon = lambda f, t="(AB)": f"0 g BT /{f} 32 Tf 5 30 Td {t} Tj ET"
    abc, aac = dx(("A", 0, 0), ("B", 1, 0)), dx(("C", 0, 0), ("B", 1, 0))
    acento = "/Encoding<</Differences[65/Aacute/B]>>"
    esp2 = "2 begincodespacerange <00> <7F> <8140> <9FFC> endcodespacerange 2 begincidchar <41> 1 <42> 2 endcidchar\n"
    largo = "40 begincidchar\n" + "".join(f"<82{i:02X}> 3\n" for i in range(0x40, 0x68)) + "endcidchar\n"
    casos = [
        ("Type 1 con /FontMatrix con exponente", lambda d: pon(t1(d, fm="5E-4 0 0 5.0e-04 0 0")).replace("32 Tf", "64 Tf").replace("(AB)", "(A)"), lambda d: dx(("A", 0, 0))),
        ("Type 1 con eexec en un comentario", lambda d: pon(t1(d, claro="% sin eexec\n")), lambda d: abc),
        ("Type 1 que cambia de pistas con la subrutina 3 ocupada", lambda d: pon(t1(d, subrs=("return",) * 3 + ("500 hlineto return", "return"), A=caja("A").replace("700 vlineto", "700 vlineto 4 1 3 callothersubr pop callsubr"))), lambda d: abc),
        ("Type 1: acento montado en una letra con sbw", lambda d: pon(t1(d, acento, Aacute="0 300 1000 0 sbw 0 100 50 65 194 seac")), lambda d: dx(("A", 0, 0), ("B", 1, 0)) + dx(("acute", .1, 50))),
        ("Type 1 con /Subrs detras de /CharStrings", lambda d: pon(t1(d, detras=True, subrs=("return",) * 4 + (caja("A")[12:],), A="0 1000 hsbw 4 callsubr")), lambda d: abc),
        ("Type 1 de varios disenos, con sus pesos", lambda d: pon(t1(d, claro="/WeightVector [.25 .75] def\n", A="0 1000 hsbw 25 -75 100 100 4 15 callothersubr pop pop rmoveto"
                                                                    + " 400 hlineto 700 vlineto -400 hlineto closepath endchar")), lambda d: abc),
        ("Type 1: la misma letra con otro nombre", lambda d: pon(t1(d, "/Encoding<</Differences[65/uni0041/u0042]>>")), lambda d: abc),
        ("Type 1: y al reves", lambda d: pon(t1(d, "/Encoding<</Differences[65/fi/B]>>", uniFB01=caja("C"))), lambda d: aac),
        *((f"cmap de formato {q}", lambda d, e=e, c=c: pon(simple(d, tt([(e, c)], p3), "A", "B")), lambda d, q=q: abc if q != 13 else dx(("A", 0, 0), ("A", 1, 0)))
          for q, e, c in ((2, (3, 1), c2), (10, (3, 10), c10), (13, (3, 10), c13))),
        ("tabla post de formato 1", lambda d: pon(simple(d, tt([], p1), ".notdef", ".null", "nonmarkingreturn"), "(CB)"), lambda d: dx(("B", 0, 0), ("A", 1, 0))),
        *((f"el nombre {q} no es la A", lambda d, q=q: pon(simple(d, tt([((3, 1), P("5H", 6, 16, 0, 65, 3) + P("3H", 1, 2, 3))], p2("A", "B", q)), q, "B")), lambda d: aac) for q in ("A.sc", "uni00410301")),
        ("ligadura con el nombre de sus letras", lambda d: pon(simple(d, tt([((3, 10), P("HHIIII", 10, 0, 22, 0, 0xFB03, 1) + P("H", 3)), ((1, 0), c0)], p3), "f_f_i", "B")), lambda d: aac),
        ("mu con la letra griega", lambda d: pon(simple(d, tt([((3, 10), P("HHIIII", 10, 0, 22, 0, 0x3BC, 1) + P("H", 3)), ((1, 0), c0)], p3), "mu", "B")), lambda d: aac),
        *((f"codigo que no esta en ningun espacio{q}", lambda d, m=m: pon(cid(d, "begincmap " + esp2 + m), "<4181208242>"), lambda d: dx(("A", 0, 0), ("C", 2, 0))) for q, m in ((" y pocos tramos", "1 begincidchar <8242> 3 endcidchar\n"), (" y muchos", largo))),
        *((f"notdefrange{q}", lambda d, m=m: pon(cid(d, "begincmap " + esp2 + m + "1 beginnotdefrange <40> <50> 3 endnotdefrange\n"), "<4445>"), lambda d: dx(("C", 0, 0), ("C", 1, 0))) for q, m in (("", ""), (" y muchos tramos", largo))),
        ("codigos de cuatro bytes de UniJIS-UTF16-H", lambda d: pon(adobe(d, "UniJIS-UTF16-H", "Japan1", 13706, 1352), "<D842DFB75BB6>"), lambda d: abc),
        ("codigos de cuatro bytes de CNS-EUC-H", lambda d: pon(adobe(d, "CNS-EUC-H", "CNS1", 603, 1077), "<8EA1A7A98EA1C9AD>"), lambda d: abc),
        ("/WMode 0 en un CMap que usa otro vertical", lambda d: pon(cid(d, "begincmap " + esp2, "/WMode 0/UseCMap/Identity-V")), lambda d: abc),
    ]
    return casos


def casos_del_sistema():
    """Fuentes que no vienen en el PDF: letras que no estan en Arial ni en Times, la serifa y la negrita. Al lado, la del sistema, incrustada."""
    if os.name != "nt":
        return []
    from fontTools.ttLib import TTFont
    W = "C:/Windows/Fonts/"
    primera = lambda *fs: next((f for f in fs if os.path.exists(W + f)), None)
    ID = "/CIDSystemInfo<</Registry(Adobe)/Ordering({})/Supplement {}>>"

    def dentro(d, fich, txt, antes=""):          # con el fichero del sistema dentro
        f = TTFont(W + fich, fontNumber=0) if fich.endswith("ttc") else TTFont(W + fich)
        g = io.BytesIO()
        f.save(g)
        cm, u = f.getBestCmap(), 1000 / f["head"].unitsPerEm
        gid = [f.getGlyphID(cm[ord(c)]) for c in txt]
        an = [f["hmtx"][cm[ord(c)]][0] * u for c in txt]
        fd = descriptor(d, 4, "FontFile2", g.getvalue(), f"/Length1 {len(g.getvalue())}")
        w = "".join(f"{i}[{n(a)}]" for i, a in zip(gid, an))
        h = d.obj(f"<</Type/Font/Subtype/CIDFontType2/BaseFont/X{ID.format('Identity', 0)}/FontDescriptor {fd}/W[{w}]/CIDToGIDMap/Identity>>")
        q = d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/X/Encoding/Identity-H/DescendantFonts[{h}]>>")
        return f"BT {antes} /{d.res('Font', q)} 40 Tf 4 30 Td <{''.join(f'{i:04x}' for i in gid)}> Tj ET", an

    def fuera(d, fich, nom, txt, simple):        # y sin el: los codigos son los que quiera el PDF, y las letras salen de /ToUnicode o de los nombres
        an = dentro(Doc(random.Random(1)), fich, txt)[1]
        fd = descriptor(d, 32)
        if simple:
            q = d.obj(f"<</Type/Font/Subtype/TrueType/BaseFont/{nom}/FirstChar 65/LastChar {64 + len(txt)}/Widths[{' '.join(map(n, an))}]/FontDescriptor {fd}"
                      f"/Encoding<</Differences[65{''.join(f'/uni{ord(c):04X}' for c in txt)}]>>>>")
            return f"BT /{d.res('Font', q)} 40 Tf 4 30 Td ({''.join(chr(65 + i) for i in range(len(txt)))}) Tj ET"
        tu = d.flujo("", f"begincmap 1 begincodespacerange <0000> <FFFF> endcodespacerange {len(txt)} beginbfchar\n"
                     + "".join(f"<{i + 500:04x}> <{ord(c):04x}>\n" for i, c in enumerate(txt)) + "endbfchar endcmap")
        h = d.obj(f"<</Type/Font/Subtype/CIDFontType2/BaseFont/{nom}{ID.format('Identity', 0)}/FontDescriptor {fd}/W[500[{' '.join(map(n, an))}]]>>")
        q = d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/{nom}/Encoding/Identity-H/DescendantFonts[{h}]/ToUnicode {tu}>>")
        return f"BT /{d.res('Font', q)} 40 Tf 4 30 Td <{''.join(f'{i + 500:04x}' for i in range(len(txt)))}> Tj ET"

    def koz(d, nom, txt, holgura=6):
        d.holgura = holgura
        h = d.obj(f"<</Type/Font/Subtype/CIDFontType0/BaseFont/{nom}{ID.format('Japan1', 4)}/FontDescriptor {descriptor(d, 6)}/DW 1000>>")
        q = d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/{nom}/Encoding/UniJIS-UCS2-H/DescendantFonts[{h}]>>")
        return f"BT /{d.res('Font', q)} 40 Tf 4 30 Td <{txt.encode('utf-16-be').hex()}> Tj ET"
    casos = []
    for que, fich, nom, txt in (("devanagari", primera("Nirmala.ttc", "Nirmala.ttf"), "Mangal", "\u0915\u092e\u0932"), ("georgiano", primera("sylfaen.ttf"), "AcadNusx", "\u10d0\u10db\u10e1"),
                                ("tailandes", primera("LeelawUI.ttf"), "AngsanaNew", "\u0e01\u0e21\u0e2a")):
        if fich:
            casos += [(f"{que} sin incrustar, {'con nombres' if s else 'con /ToUnicode'}", lambda d, a=(fich, nom, txt, s): fuera(d, *a), lambda d, a=(fich, txt): dentro(d, *a)[0]) for s in (False, True)]
    min_ = primera("msmincho.ttc", "yumin.ttf", "BIZ-UDMinchoM.ttc", "simsun.ttc")
    if min_:
        casos.append(("japonesa con serifa, sin incrustar", lambda d: koz(d, "KozMinPro-Regular-Acro", "\u6c38\u56fd"), lambda d: dentro(d, min_, "\u6c38\u56fd")[0]))
        if not primera("yumindb.ttf"):           # engordada como un trazo de tres centesimas de em
            casos.append(("y su negrita, que el sistema no tiene", lambda d: koz(d, "KozMinPro-Regular-Acro,Bold", "\u53e3\u65e5", 60),
                          lambda d: "1.2 w 0 j 10 M " + dentro(d, min_, "\u53e3\u65e5", "2 Tr")[0]))

    # por una letra que no tenga la del sistema, las demas no cambian de fuente
    def latina(d, que, dif="", txt="(Rag)", base="/BaseEncoding/WinAnsiEncoding"):
        q = d.obj(f"<</Type/Font/Subtype/Type1/BaseFont/{que}/Encoding<</Type/Encoding{base}/Differences[{dif}]>>>>")
        return f"BT /{d.res('Font', q)} 40 Tf 4 30 Td {txt} Tj ET"

    def type0(d, tramos, txt):
        tu = d.flujo("", f"begincmap 1 begincodespacerange <0000> <FFFF> endcodespacerange {tramos.count(chr(10)) + 1} beginbfrange\n{tramos}\nendbfrange endcmap")
        h = d.obj(f"<</Type/Font/Subtype/CIDFontType2/BaseFont/ArialUnicodeMS{ID.format('Identity', 0)}/FontDescriptor {descriptor(d, 32)}/DW 700>>")
        q = d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/ArialUnicodeMS/Encoding/Identity-H/DescendantFonts[{h}]/ToUnicode {tu}>>")
        return f"BT /{d.res('Font', q)} 40 Tf 4 30 Td <{txt}> Tj ET"
    todas = "/".join(["65", *map(chr, range(65, 91))]) + " " + "/".join(["97", *map(chr, range(97, 123))])
    for que in ("Times-Roman", "Arial,Bold"):
        for dif, x in (("200/uni0E3F", "una suelta"), (todas + " 200/uni0E3F", "una suelta tras todas las latinas"), (todas + " 200/uni30A2/uni0915/uni10D0", "tres sueltas")):
            casos.append((f"{que} con {x} que no tiene", lambda d, a=(que, dif): latina(d, *a), lambda d, q=que: latina(d, q)))
    # lo que no tiene letra no se pinta, ni con la que lleve en ese numero la fuente del sistema, ni con su cuadrito: avanza como un espacio
    casos += [(f"codigos sin letra: {q}", lambda d, a=a: latina(d, "Helvetica", *a), lambda d, b=b: latina(d, "Helvetica", *b)) for q, a, b in (
        (".notdef", ("160/.notdef 194/.notdef", "(\\302\\240Rag)"), ("", "(  Rag)")), ("sin nombre", ("", "(\\200\\220Rag)", ""), ("", "(  Rag)")))]
    casos.append(("un tabulador avanza como un espacio", lambda d: latina(d, "Helvetica", "", "(\\011R\\011a)"), lambda d: latina(d, "Helvetica", "", "( R a)")))
    casos.append(("Monotype no es de paso fijo", lambda d: latina(d, "MonotypeCorsiva"), lambda d: latina(d, "Arial")))
    ascii_ = "<0003> <0061> <0020>"
    casos.append(("Type0 cuyo /ToUnicode explica la fuente entera, y solo latinas", lambda d: type0(d, ascii_ + "\n<1000> <5000> <4E00>\n<6000> <6050> <3041>", "003500440047"),
                  lambda d: type0(d, ascii_, "003500440047")))
    thai = primera("LeelawUI.ttf")
    if thai:
        an = dentro(Doc(random.Random(1)), thai, "\u0e01")[1][0]
        ra = 40 * (1479 + 1139) / 2048           # lo que mide Ra en Arial
        casos.append(("latinas y una tailandesa en la misma cadena, cada una de su fuente", lambda d: latina(d, "Helvetica", "200/uni0E01", "(Ra\\310g)"),
                      lambda d: latina(d, "Helvetica", "", f"[(Ra) {n(-an)} (g)]").replace("Tj", "TJ") + f" q 1 0 0 1 {n(ra)} 0 cm {dentro(d, thai, chr(0xe01))[0]} Q"))
        casos.append(("lo mismo en una Type0", lambda d: type0(d, ascii_ + "\n<0200> <0200> <0E01>", "003502000047"),
                      lambda d: type0(d, ascii_, "003500030047") + " " + type0(d, "<0200> <0200> <0E01>", "0200").replace("4 30 Td", "32 30 Td")))
    return casos


def casos_objeto_texto():
    """Un objeto de texto que se transparenta es una sola cosa (/TK true, ISO 32000-2, 9.3.8): sale como un grupo aislado con las mismas
    letras opacas, compuesto de una vez. Con /TK false, como cada letra en su BT."""
    fondo = ".9 .8 .4 rg 0 0 90 90 re f 0 .5 .6 rg 0 40 90 12 re f "
    aislado = "/Group<</S/Transparency/I true>>"

    def tt(d):
        t = truetype(((3, 1, None),))
        cods = {ord(c): c for c in LETRAS if ord(c) < 128}
        fd = descriptor(d, 32, "FontFile2", t, f"/Length1 {len(t)}")
        return "/" + d.res("Font", d.obj(f"<</Type/Font/Subtype/TrueType/BaseFont/X/Encoding/WinAnsiEncoding{anchos(cods)}/FontDescriptor {fd}>>"))

    def t3(d):
        return "/" + d.res("Font", d.obj(
            f"<</Type/Font/Subtype/Type3/FontBBox[0 0 1 1]/FontMatrix[1 0 0 1 0 0]/CharProcs<</a {d.flujo('', '1 0 0 0 1 1 d1 0 0 .8 .8 re f')}>>"
            "/Encoding<</Differences[97/a]>>/FirstChar 97/LastChar 97/Widths[1]>>"))

    def suave(d):
        return f"<</SMask<</S/Luminosity/G {d.form('.6 g 0 0 90 90 re f 1 g 0 0 90 45 re f', mas='/Group<</S/Transparency/CS/DeviceGray>>')}>>>>"
    textos = {
        "en una cadena": lambda d: f".8 0 .2 rg BT {tt(d)} 50 Tf -14 Tc 5 28 Td (BOBA) Tj ET",
        "entre cadenas": lambda d: f".8 0 .2 rg BT {tt(d)} 50 Tf 5 28 Td (BO) Tj 30 8 Td (BA) Tj ET",
        "de dos colores": lambda d: f".8 0 .2 rg BT {tt(d)} 50 Tf 5 28 Td (BO) Tj 0 0 1 rg 30 8 Td (BA) Tj ET",
        "en espejo": lambda d: f".8 0 .2 rg BT {tt(d)} 60 Tf -1 0 0 1 80 20 Tm (B) Tj 1 0 0 1 20 25 Tm (R) Tj ET",
        "con borde": lambda d: f".8 0 .2 rg 0 0 1 RG 4 w BT 2 Tr {tt(d)} 50 Tf -14 Tc 5 28 Td (BOBA) Tj ET",
        "de Type 3": lambda d: f".8 0 .2 rg BT {t3(d)} 40 Tf -20 Tc 5 20 Td (aaa) Tj 0 0 1 rg 0 20 Td (a) Tj ET",
    }

    def grupo(d, g, x):                  # las letras, opacas, en un grupo
        c = x(d)
        d.holgura = 30                   # en los bordes, dos letras que se tocan no se suman igual juntas que una sobre otra
        return fondo + d.gs(g) + d.do(d.form(c, mas=aislado, rec={"Font": d.rec["Font"]}))

    def cambia(d, junto):                # la opacidad cambia a mitad del objeto: donde se pisan no queda nada de la primera letra
        f, a, b_ = t3(d), "<</ca 1>>", "<</ca .3>>"
        if junto:
            return fondo + f"1 0 0 rg BT {f} 60 Tf 20 20 Td {d.gs(a)}(a) Tj {d.gs(b_)} 0 0 1 rg {f} 90 Tf -10 -10 Td (a) Tj ET"
        return fondo + d.gs(b_) + f"0 0 1 rg BT {f} 90 Tf 10 10 Td (a) Tj ET"

    def sueltas(d, junto):
        f = tt(d)
        c = fondo + d.gs("<</ca .5/TK true>>") + f"0 .6 0 rg BT {f} 30 Tf 5 5 Td (H) Tj 0 0 Td (H) Tj ET " if junto else fondo + d.gs("<</ca .5>>") + f"0 .6 0 rg BT {f} 30 Tf 5 5 Td (H) Tj ET "
        c += d.gs("<</ca .5/TK false>>") + ".8 0 .2 rg "
        return c + (f"BT {f} 40 Tf 5 40 Td (B) Tj 15 0 Td (O) Tj ET" if junto else f"BT {f} 40 Tf 5 40 Td (B) Tj ET BT {f} 40 Tf 20 40 Td (O) Tj ET")
    casos = [(f"letras montadas {k}, {q}", lambda d, x=x, g=g: fondo + d.gs(g(d)) + x(d), lambda d, x=x, g=g: grupo(d, g(d), x))
             for k, x in textos.items() for q, g in (("con /ca", lambda d: "<</ca .5/CA .5>>"), ("con Multiply", lambda d: "<</BM/Multiply>>"), ("con una mascara suave", suave))]

    def ais(d, junto):                   # con /AIS la opacidad es forma: de la letra de debajo queda la mitad, como en un grupo knockout
        g, c = "<</ca .5/AIS true>>", textos["entre cadenas"](d)
        return fondo + (d.gs(g) + c if junto else d.do(d.form("/A gs " + c, mas="/Group<</S/Transparency/K true>>", rec={"Font": d.rec["Font"], "ExtGState": {"A": g}})))
    casos += [("letras montadas con /AIS", lambda d: ais(d, True), lambda d: ais(d, False)),
              ("un objeto de texto que cambia de opacidad", lambda d: cambia(d, True), lambda d: cambia(d, False)),
              ("/TK true y /TK false", lambda d: sueltas(d, True), lambda d: sueltas(d, False))]

    def giradas(d, *gira):               # dos cajas que se pisan, cada una dibujada hacia un lado
        def caja(al_reves):
            v = [(0, 600), (500, 0), (0, -600)] if al_reves else [(500, 0), (0, 600), (-500, 0)]
            return b"".join(b"\x1c" + struct.pack(">h", x) for x in (100, 0)) + b"\x15" + b"".join(b"\x1c" + struct.pack(">h", a) + b"\x1c" + struct.pack(">h", b_) + b"\5" for a, b_ in v) + b"\x0e"
        fd = descriptor(d, 4, "FontFile3", cff_mano([caja(x) for x in gira]))
        h = d.obj(f"<</Type/Font/Subtype/CIDFontType0/BaseFont/X/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/FontDescriptor {fd}/DW 700>>")
        f = d.res("Font", d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/X/Encoding/Identity-H/DescendantFonts[{h}]>>"))
        return fondo + d.gs("<</ca .5>>") + f".8 0 .2 rg BT /{f} 60 Tf -20 Tc 5 20 Td <00010002> Tj ET"
    casos += [(f"dos letras montadas, y {q} dibujada al reves", lambda d, g=g: giradas(d, *g), lambda d: giradas(d, False, False)) for q, g in (("la primera", (True, False)), ("la segunda", (False, True)))]

    def piezas(d, gs, dentro, junto):    # una letra Type 3 de dos cosas es lo mismo que esas cosas dibujadas en la pagina; y la de encima la tapa
        c = f"1 0 0 rg 0 0 .6 .6 re f {'/G gs ' if dentro else ''}0 0 1 rg .3 .3 .6 .6 re f"
        d.rec.setdefault("ExtGState", {})["G"] = dentro or "<<>>"
        if not junto:
            return fondo + d.gs(gs) + f"q 60 0 0 60 10 20 cm {c} Q"
        f = d.res("Font", d.obj(f"<</Type/Font/Subtype/Type3/FontBBox[0 0 1 1]/FontMatrix[1 0 0 1 0 0]/Resources<</ExtGState<</G {dentro or '<<>>'}>>>>/CharProcs<</a {d.flujo('', '1 0 d0 ' + c)}>>"
                                "/Encoding<</Differences[97/a]>>/FirstChar 97/LastChar 97/Widths[1]>>"))
        return fondo + d.gs(gs) + f"BT /{f} 60 Tf 10 20 Td (a) Tj 0 0 Td (a) Tj ET"
    casos += [(f"Type 3 de dos piezas, {q}", lambda d, a=a, b_=b_: piezas(d, a, b_, True), lambda d, a=a, b_=b_: piezas(d, a, b_, False)) for q, a, b_ in (
        ("con /ca", "<</ca .5>>", ""), ("la segunda con otro /ca", "<</ca .99>>", "<</ca .5>>"), ("la segunda con Multiply", "<</ca .5>>", "<</BM/Multiply>>"),
        ("con Multiply", "<</BM/Multiply>>", ""))]

    def dos(d, prog="1 0 0 rg 0 0 .6 .6 re f 0 0 1 rg .3 .3 .6 .6 re f"):
        return d.obj(f"<</Type/Font/Subtype/Type3/FontBBox[0 0 1 1]/FontMatrix[1 0 0 1 0 0]/CharProcs<</a {d.flujo('', '1 0 d0 ' + prog)}>>/Encoding<</Differences[97/a]>>/FirstChar 97/LastChar 97/Widths[1]>>")

    def con_textura(d, junto):           # entre dos letras de dos piezas, una con un patron de grupos repetidos, que se dibujan a otras medidas y llevan letras iguales
        f = dos(d)
        x = d.form("/G gs BT /T 60 Tf 0 0 Td (aa) Tj 5 5 Td (a) Tj ET", "0 0 200 200", aislado, {"Font": {"T": f}, "ExtGState": {"G": "<</ca .5>>"}})
        for _ in range(4):
            x = d.form("/G gs " + "/X Do 1 0 0 1 1 1 cm " * 10, "0 0 200 200", aislado, {"XObject": {"X": x}, "ExtGState": {"G": "<</ca .5>>"}})
        p = d.res("Pattern", d.flujo(f"/Type/Pattern/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 200 200]/XStep 200/YStep 200/Resources<</XObject<</X {x}>>>>", "/X Do"))
        q, f = " " if junto else " ET BT ", d.res("Font", f)
        return fondo + d.gs("<</ca .5>>") + f"BT /{f} 28 Tf 1 0 0 1 2 5 Tm (a) Tj{q}/Pattern cs /{p} scn {tt(d)} 60 Tf 1 0 0 1 32 5 Tm (H) Tj{q}/{f} 28 Tf 1 0 0 1 2 55 Tm (a) Tj ET"

    def honda(d, junto):                 # una letra de dos piezas dentro de veinte grupos que se funden, uno dentro de otro: de tantas capas no se sabe lo tocado
        g, f = {"M": "<</BM/Multiply>>", "N": "<</ca .5>>"}, {"T": dos(d)}
        t = "/N gs BT /T 60 Tf 10 20 Td (a) Tj ET" if junto else "/N gs q 60 0 0 60 10 20 cm 1 0 0 rg 0 0 .6 .6 re f 0 0 1 rg .3 .3 .6 .6 re f Q"
        x = d.form(t, mas="/Group<</S/Transparency>>", rec={"ExtGState": g, "Font": f})
        for _ in range(20):
            x = d.form("/M gs 0 1 1 rg 0 0 5 5 re f /X Do", mas="/Group<</S/Transparency>>", rec={"ExtGState": g, "XObject": {"X": x}})
        return fondo + d.do(x)

    def en_linea(d, junto, gs, tras):    # una letra Type 3 que son dos imagenes en linea. Cada una, un pixel
        im = lambda c, t: b"BI/W 1/H 1/BPC 8/CS/RGB ID " + c + t + b"EI "
        c = b"q .6 0 0 .6 0 0 cm " + im(b"\xff\0\0", tras) + b"Q q .6 0 0 .6 .3 .3 cm " + im(b"\0\0\xff", tras) + b"Q"
        if not junto:
            return b(fondo + d.gs(gs) + "q 60 0 0 60 10 20 cm ") + c + b" Q"
        g = d.obj(f"<</Type/Font/Subtype/Type3/FontBBox[0 0 1 1]/FontMatrix[1 0 0 1 0 0]/CharProcs<</a {d.flujo('', b'1 0 d0 ' + c)}>>/Encoding<</Differences[97/a]>>/FirstChar 97/LastChar 97/Widths[1]>>")
        return fondo + d.gs(gs) + f"BT /{d.res('Font', g)} 60 Tf 10 20 Td (a) Tj ET"

    def con_et(d, x):                    # una letra opaca, algo que parece un ET, un BT o un BI, y otra translucida encima: es todo un objeto
        f, g = t3(d), "<</ca .3>>"
        if x is None:
            return fondo + d.gs(g) + f"0 0 1 rg BT {f} 90 Tf 10 10 Td (a) Tj ET"
        return fondo + f"1 0 0 rg BT {f} 60 Tf 20 20 Td (a) Tj {x} {d.gs(g)} 0 0 1 rg {f} 90 Tf -10 -10 Td (a) Tj ET"
    casos += [("letras de dos piezas antes y despues de un patron con otras en una textura", lambda d: con_textura(d, True), lambda d: con_textura(d, False)),
              ("una letra de dos piezas muy adentro", lambda d: honda(d, True), lambda d: honda(d, False))]
    casos += [(f"Type 3 de dos imagenes en linea{q}, {k}", lambda d, g=g, t=t: en_linea(d, True, g, t), lambda d, g=g, t=t: en_linea(d, False, g, t))
              for k, g in (("con /ca", "<</ca .5>>"), ("con Multiply", "<</BM/Multiply>>")) for q, t in (("", b"\n"), (" sin blanco delante de EI", b""))]
    casos += [(f"un objeto de texto con {q}", lambda d, x=x: con_et(d, x), lambda d: con_et(d, None)) for q, x in (
        ("ET en una cadena", "( ET ) Tj"), ("(BT) en una cadena", "[(BT)] TJ"), ("ET en una cadena con parentesis", r"(\) ( ) ET ) Tj"), ("ET en un comentario", "% ET \n"),
        ("ET en un nombre", "/ET BMC EMC"))]
    return casos + [(f"7 Tr {k} no recorta", lambda d, c=c: f"BT {tt(d)} 30 Tf 7 Tr 5 50 Td {c} ET 0 1 0 rg 0 0 90 90 re f", (0, 255, 0)) for k, c in (("con solo espacios", "(  ) Tj"), ("sin letras", "() Tj"))]


def casos_cuentas():
    """Cuentas muy largas: vueltas de un camino, q seguidos y formularios uno dentro de otro."""
    def dentro(d, n, cont="0 1 0 rg 0 0 90 90 re f", vuelve=False):       # n formularios, uno dentro de otro; vuelve: el ultimo usa el primero
        x = d.form(cont + (" /F Do" if vuelve else ""), rec={"XObject": {"F": f"{d.k + n} 0 R"}} if vuelve else None)
        for _ in range(n - 1):
            x = d.form("/F Do", rec={"XObject": {"F": x}})
        return x

    def hondos(d, n, donde):
        x = dentro(d, n, "1 g 0 0 90 90 re f" if donde == "una mascara" else "0 1 0 rg 0 0 90 90 re f", donde == "un circulo")
        rec, verde = {"XObject": {"F": x}}, "0 1 0 rg 0 0 90 90 re f"
        if donde == "un grupo":
            return "1 0 0 rg 0 0 90 90 re f " + d.do(d.form("/F Do", mas="/Group<</S/Transparency/K true>>", rec=rec))
        if donde == "una mascara":
            return d.gs(f"<</SMask<</S/Luminosity/G {d.form('/F Do', mas='/Group<</S/Transparency/CS/DeviceGray>>', rec=rec)}>>>>") + verde
        if donde == "un mosaico":
            return "/Pattern cs /" + d.res("Pattern", d.flujo(
                f"/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 90 90]/XStep 90/YStep 90/Resources{d.recursos(rec)}", "/F Do")) + " scn 0 0 90 90 re f"
        return d.do(x)

    return [
        # 65536 vueltas son vueltas, y no ninguna, en los dos sentidos y en todo lo que se rellena
        *((f"65536 vueltas, {q}", lambda d, c=c: d.do(d.form("1 0 0 rg 0 0 90 90 re f " + c, comprime=True)), (0, 255, 0)) for q, c in (
            ("un rectangulo", "0 1 0 rg " + "0 0 90 90 re " * 65536 + "f"), ("del reves", "0 1 0 rg " + "90 0 -90 90 re " * 65536 + "f"),
            ("cada una en su sitio", "0 1 0 rg " + "".join(f"{-k % 256 / 99:.2f} {-(k // 256) / 99:.2f} 95 95 re " for k in range(65536)) + "f"),
            ("mas las que se anulan", "0 1 0 rg " + "0 0 90 90 re " * 70000 + "90 0 -90 90 re " * 4464 + "f"),
            ("un recorte", "0 0 90 90 re " * 65536 + "W n 0 1 0 rg 0 0 90 90 re f"), ("un trazo", "0 1 0 RG 90 w " + "0 45 m 90 45 l " * 65536 + "S"))),
        ("65536 vueltas y otras tantas del reves", lambda d: d.do(d.form("0 1 0 rg 0 0 90 90 re f 1 0 0 rg " + "0 0 90 90 re " * 65536 + "90 0 -90 90 re " * 65536 + "f",
                                                                         comprime=True)), (0, 255, 0)),
        *((f"70000 q seguidos, {q}", lambda d, c=c: d.do(d.form("0 1 0 rg " + c, comprime=True)), (0, 255, 0)) for q, c in (
            ("y un Q", "q " * 70000 + "1 0 0 rg Q 0 0 90 90 re f"), ("y sus Q", "q " * 70000 + "1 0 0 rg " + "Q " * 70000 + "0 0 90 90 re f"),
            ("con algo en medio", "q " * 35000 + "1 0 0 rg 9 0 0 9 0 0 cm " + "q " * 35000 + "0 0 1 rg " + "Q " * 70000 + "0 0 90 90 re f"),
            ("con un recorte dentro", "q " * 70000 + "0 0 m 9 0 l 0 9 l h W n q q 0 0 5 5 re W n Q Q Q 0 0 90 90 re f"),
            ("con otro color cada uno", "".join(f"q {k / 70000:.5f} 0 0 rg " for k in range(70000)) + "Q " * 70000 + "0 0 90 90 re f"),
            ("cinco millones", "q " * 5000000 + "1 0 0 rg Q 0 0 90 90 re f"))),
        *((f"{k} formularios dentro de {q}", lambda d, q=q, k=k: hondos(d, k, q), (0, 255, 0)) for q, k in (
            ("otro", 300), ("otro", 900), ("un grupo", 300), ("una mascara", 300), ("un mosaico", 300), ("un circulo", 300))),
        # demasiados: no se dibujan, y lo demas si
        ("veinte mil formularios, uno dentro de otro", lambda d: d.do(dentro(d, 20000, "1 0 0 rg 0 0 90 90 re f")) + "0 1 0 rg 0 0 90 90 re f", (0, 255, 0)),
    ]


def cff_mano(gl, subs=(), fds=None, sids=None):
    """CFF escrita byte a byte. gl: programas de los glifos, sin contar .notdef; fds: por cada FD, su /FontMatrix (el glifo k lleva el FD k % 2)."""
    def ix(v):
        o = [1]
        for x in v:
            o.append(o[-1] + len(x))
        return struct.pack(">HB", len(v), 2) + b"".join(struct.pack(">H", x) for x in o) + b"".join(v) if v else b"\0\0"

    def en(*v):
        return b"".join(b"\x1d" + struct.pack(">i", x) for x in v)
    gl = [b"\x8b\x16\x0e", *gl]
    m = len(gl)
    chs = b"\0" + b"".join(struct.pack(">H", x) for x in sids or range(1, m))
    pr = en(6) + b"\x13" if subs else b""
    a = [0] * 5
    for _ in range(2):
        top = (en(391, 392, 0) + b"\x0c\x1e" if fds else b"") + en(a[0]) + b"\x0f" + en(a[1]) + b"\x11"
        top += en(a[2]) + b"\x0c\x24" + en(a[3]) + b"\x0c\x25" if fds else en(len(pr), a[4]) + b"\x12"
        o = b"\1\0\4\2" + ix([b"X"]) + ix([top]) + ix([b"Adobe", b"Identity"]) + ix([])
        fd = [b"".join(b"\x1e" + bytes.fromhex((x + "f").ljust(len(x) // 2 * 2 + 2, "f")) for x in f) + b"\x0c\x07" + en(0, 0) + b"\x12" for f in fds or ()]
        for k, x in enumerate((chs, ix(gl), ix(fd), b"\0" + bytes(i % 2 for i in range(m)), pr + (ix(subs) if subs else b""))):
            a[k] = len(o)
            o += x
    return o


def tabla(t, nom, hace):
    """La fuente t, con esa tabla cambiada."""
    k = struct.unpack(">H", t[4:6])[0]
    ts = {t[12 + 16 * i:16 + 16 * i].decode(): struct.unpack(">II", t[20 + 16 * i:28 + 16 * i]) for i in range(k)}
    ts = {c: t[a:a + l] for c, (a, l) in ts.items()}
    ts[nom] = hace(ts[nom])
    o, z = b"", b""
    for c in ts:
        o += struct.pack(">4sIII", c.encode(), 0, 12 + 16 * k + len(z), len(ts[c]))
        z += ts[c] + b"\0" * (-len(ts[c]) % 4)
    return t[:12] + o + z


def casos_mienten():
    """Fuentes incrustadas con rarezas, o que mienten sobre si mismas: la rara y la sencilla."""
    def nu(*v):
        return b"".join(b"\x1c" + struct.pack(">h", x) if isinstance(x, int) else x for x in v)

    def pone(prog, clase, clave="FontFile3", cid=True, st="", cods=None, enc=""):
        def x(d):
            fd = descriptor(d, 4, clave, prog, st)
            if cid:
                h = d.obj(f"<</Type/Font/Subtype/{clase}/BaseFont/X/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/FontDescriptor {fd}/DW 700>>")
                ft = f"<</Type/Font/Subtype/Type0/BaseFont/X/Encoding/Identity-H/DescendantFonts[{h}]>>"
            else:
                ft = f"<</Type/Font/Subtype/{clase}/BaseFont/X/FontDescriptor {fd}/FirstChar 0/LastChar 255/Widths[{'700 ' * 256}]{enc}>>"
            return f"BT /{d.res('Font', d.obj(ft))} 40 Tf 5 30 Td <{cods}> Tj ET"
        return x

    def ele(k=1, num=lambda x: nu(x)):                   # una ele de 600 de alto
        q = [(100, 0, 21), (400, 0, 5), (0, 150, 5), (-250, 0, 5), (0, 450, 5), (-150, 0, 5)]
        return b"".join(num(a * k) + num(c * k) + bytes([op]) for a, c, op in q)
    o9 = b"\x0e"
    bien = pone(cff_mano([ele() + o9] * 2), "CIDFontType0", cods="00010002")
    r = [("cada FD con su /FontMatrix", pone(cff_mano([ele(2) + o9, ele() + o9], fds=[["a001", "0", "0", "a001", "0", "0"], ["a0005", "0", "0", "a0005", "0", "0"]]), "CIDFontType0", cods="00010002"), bien)]
    cu = [lambda x: nu(x, 5, b"\x0c\x14", 5, b"\x0c\x15"), lambda x: nu(7, 9, x, 3, 1, b"\x0c\x1e\x0c\x12\x0c\x12"), lambda x: nu(x, 9, 3, 8, b"\x0c\x16"),
          lambda x: nu(x, 4, 4, b"\x0c\x0f\x0c\x18"), lambda x: nu(x, 0, b"\x0c\x05\x0c\x18"), lambda x: nu(x, 2, 3, b"\x0c\x03\x0c\x18"), lambda x: nu(x, 0, 3, b"\x0c\x04\x0c\x18")]
    r += [(f"cuentas en un glifo, {k}", pone(cff_mano([ele(1, c) + o9] * 2), "CIDFontType0", cods="00010002"), bien) for k, c in enumerate(cu)]
    r.append(("el numero de una subrutina, con una division que no es exacta", pone(cff_mano([nu(-107, 13, b"\x0c\x0c", 13, b"\x0c\x18\x0a\x0e")] * 2, [ele() + b"\x0b", b"\x0b"]), "CIDFontType0", cods="00010002"), bien))
    # con acento (endchar de cuatro numeros), y las piezas al fondo de ocho subrutinas
    ac = nu(200, 650, b"\x15", 100, 0, b"\5", 0, 100, b"\5", -100, 0, b"\5")
    su = [ele() + b"\x0b", ac + b"\x0b"] + [nu(k - 107, b"\x0a\x0b") for k in range(14)]
    ju = nu(150, 60, 65, 194) + o9
    r.append(("letra con acento, y sus piezas en subrutinas hondas", pone(cff_mano([ju, nu(14 - 107) + b"\x0a\x0e", nu(15 - 107) + b"\x0a\x0e"], su, sids=[1, 34, 125]), "CIDFontType0", cods="0001"),
              pone(cff_mano([ju, ele() + o9, ac + o9], sids=[1, 34, 125]), "CIDFontType0", cods="0001")))
    # OpenType de 2000 unidades sin /FontMatrix
    z = cff_mano([ele(2) + o9] * 2)
    he = struct.pack(">IIIIHH", 65536, 0, 0, 0x5f0f3cf5, 0, 2000) + b"\0" * 32
    ot = b"OTTO\0\2" + b"\0" * 6 + struct.pack(">4sIII", b"CFF ", 0, 44, len(z)) + struct.pack(">4sIII", b"head", 0, 44 + len(z), len(he)) + z + he
    r.append(("OpenType sin /FontMatrix", pone(ot, "CIDFontType0", cods="00010002", st="/Subtype/OpenType"), bien))
    t = truetype(((3, 1, None),))
    orden, _, nom = datos()
    g = {ord(c): orden.index(x) for c, x in nom.items() if ord(c) < 256}
    hola = "".join(f"{g[ord(c)]:04X}" for c in "Hg")
    tt = {"clase": "CIDFontType2", "clave": "FontFile2", "cods": hola}
    si = {"clase": "TrueType", "clave": "FontFile2", "cods": "4867", "cid": False}

    def lo(l, larga):                                    # la de prueba es corta
        return b"".join(struct.pack(">I" if larga else ">H", x * (2 if larga else 1)) for x, in struct.iter_unpack(">H", l))

    def head(k):
        return lambda x: x[:50] + struct.pack(">H", k) + x[52:]
    f = tabla(t, "loca", lambda x: lo(x, True))
    r += [("loca larga, y head dice corta", pone(tabla(f, "head", head(0)), **tt), pone(t, **tt)),
          ("loca corta, y head dice larga", pone(tabla(t, "head", head(1)), **tt), pone(t, **tt)),
          ("maxp con menos glifos", pone(tabla(t, "maxp", lambda x: x[:4] + b"\0\2" + x[6:]), **tt), pone(t, **tt)),
          ("otra version de sfnt", pone(b"typ1" + t[4:], **tt), pone(t, **tt)), ("blancos delante de la fuente", pone(b"\r\n" + t, **tt), pone(t, **tt))]

    def cm(b_, pl=1, en=0):
        return pone(tabla(t, "cmap", lambda x: struct.pack(">HHHHI", 0, 1, pl, en, 12) + b_), **si)
    a, w = min(g), max(g)
    fila = b"".join(struct.pack(">H", g.get(c, 0)) for c in range(a, w + 1))
    tr = struct.pack(">I", len(g)) + b"".join(struct.pack(">III", c, c, g[c]) for c in sorted(g))
    sen = cm(struct.pack(">HHH", 0, 262, 0) + bytes(g.get(c, 0) for c in range(256)))
    r += [("cmap de formato 2", cm(struct.pack(">HHH", 2, 0, 0) + b"\0" * 512 + struct.pack(">HHHH", a, w - a + 1, 0, 2) + fila), sen),
          ("cmap de formato 8", cm(struct.pack(">HHII", 8, 0, 0, 0) + b"\0" * 8192 + tr), sen),
          ("cmap de formato 10", cm(struct.pack(">HHIIII", 10, 0, 0, 0, a, w - a + 1) + fila), sen),
          ("cmap de formato 13", cm(struct.pack(">HHII", 13, 0, 0, 0) + tr), sen),
          ("cmap de otra plataforma", cm(struct.pack(">HHH", 0, 262, 0) + bytes(g.get(c, 0) for c in range(256)), 7), sen)]
    # un contorno sin puntos entre otros dos: en el sitio de la H, dos cuadros escritos a mano
    v = []
    tabla(t, "loca", lambda x: (v.append(x), x)[1])
    a = 2 * struct.unpack(">H", v[0][2 * g[72]:2 * g[72] + 2])[0]

    def cuadros(*fin):
        y = struct.pack(">5h", len(fin), 0, 0, 650, 200) + struct.pack(f">{len(fin)}H", *fin) + b"\0\0" + bytes([0x37, 0x37, 0x37, 0x27] * 2)
        y += bytes([0, 200, 0, 200, 250, 200, 0, 200]) + bytes([0, 0, 200, 0, 200, 0, 200, 0])
        return pone(tabla(t, "glyf", lambda x: x[:a] + y + x[a + len(y):]), **tt)
    r.append(("un contorno sin puntos", cuadros(3, 3, 7), cuadros(3, 7)))
    return r


def propios():
    """Un caso por cada fallo corregido: (nombre, celda, celda que tiene que salir igual o color del centro de la celda)."""
    r = random.Random(7)
    A = (dibujo(16, 16, 3, r) * .8 + .1)
    al = np.clip(dibujo(16, 16, 1, r), .25, 1)
    casos = []
    sello = "q 88 0 0 88 1 1 cm {}Q"

    def img(d, w, h, bpc, cs, z, mas="", k=""):
        return sello.format(d.do(d.flujo(f"/Subtype/Image/Width {w}/Height {h}/BitsPerComponent {bpc}/ColorSpace {cs}{mas}{k}", z, False)))
    for bpc in (1, 2, 4, 16):
        for cual in (2, 14):
            m = empaca(cuantiza(A, bpc), bpc)
            k = f"/Filter/FlateDecode/DecodeParms<</Predictor {cual}/Colors 3/Columns 16/BitsPerComponent {bpc}>>"
            casos.append((f"predictor {cual} de {bpc} bits", lambda d, m=m, k=k, b_=bpc, c=cual: img(d, 16, 16, b_, "/DeviceRGB", zlib.compress(predice(m, 16, 3, b_, c, r)), "", k),
                          lambda d, m=m, b_=bpc: img(d, 16, 16, b_, "/DeviceRGB", m)))

    def matte(d, nc, cs, quita):
        a = np.concatenate([A, A[:, :, :1]], 2)[:, :, :nc]
        t = np.array([.2, .6, .4, .1][:nc])
        z = empaca(cuantiza(a if quita else t + al * (a - t), 16), 16)
        s = d.flujo(f"/Subtype/Image/Width 16/Height 16/BitsPerComponent 16/ColorSpace/DeviceGray{'' if quita else f'/Matte[{ns(*t)}]'}", empaca(cuantiza(al, 16), 16))
        return img(d, 16, 16, 16, cs, z, f"/SMask {s}")
    for nc, cs in ((3, "/DeviceRGB"), (4, "/DeviceCMYK")):
        casos.append((f"/Matte de {nc}", lambda d, x=(nc, cs): matte(d, *x, False), lambda d, x=(nc, cs): matte(d, *x, True)))

    def cid(d, mas="", v=False, largos=0):
        o, w, nom = datos()
        t = truetype(((3, 1, None),))
        g = [o.index(nom[c]) for c in "HOLA"]
        cm = "begincmap\n%s1 begincodespacerange\n<00> <FF>\nendcodespacerange\n4 begincidchar\n" % ("/WMode 1 def\n" if v else "")
        cm += "".join(f"<{c}> {k}\n" for c, k in zip(("20", "41", "42", "43"), g)) + "endcidchar\nendcmap\n"
        if largos:                                          # tantos codigos de tres octetos, cada uno con su espacio, revueltos
            t3 = random.Random(largos).sample(range(largos), largos)
            cm = "".join(f"1 begincodespacerange <81{k:04X}> <81{k:04X}> endcodespacerange\n" for k in t3)
            cm += f"{largos} begincidchar\n" + "".join(f"<81{k:04X}> {g[k % 4]}\n" for k in t3) + "endcidchar\n"
        fd = descriptor(d, 4, "FontFile2", t, f"/Length1 {len(t)}")
        h = d.obj(f"<</Type/Font/Subtype/CIDFontType2/BaseFont/X/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/FontDescriptor {fd}/DW 600{mas}/CIDToGIDMap/Identity>>")
        return d.res("Font", d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/X/Encoding {d.flujo('/Type/CMap/CMapName/X', cm)}/DescendantFonts[{h}]>>")), g
    casos.append(("Tw con codigos de un octeto", lambda d: f"BT /{cid(d)[0]} 30 Tf 15 Tw 2 30 Td <20414243> Tj ET", lambda d: f"BT /{cid(d)[0]} 30 Tf 2 30 Td [<20> -500 <414243>] TJ ET"))

    casos.append(("CMap de miles de codigos largos", lambda d: f"BT /{cid(d, largos=5000)[0]} 30 Tf 2 30 Td <810005811002811387> Tj ET",
                  lambda d: f"BT /{cid(d)[0]} 30 Tf 2 30 Td <414243> Tj ET"))

    def w2(d, lista):
        k = datos()
        g = [k[0].index(k[2][c]) for c in "HOLA"]
        m = "".join(f" {x}[-700 200 650]" if lista else f" {x} {x} -700 200 650" for x in g)
        return f"BT /{cid(d, f'/DW2[880 -1000]/W2[{m}]', True)[0]} 28 Tf 30 84 Td <414243> Tj ET"
    casos += [("/W2 con listas y con tramos", lambda d: w2(d, True), lambda d: w2(d, False)),
              ("/W2 y /DW2", lambda d: w2(d, True), lambda d: f"BT /{cid(d, '/DW2[650 -700]', True)[0]} 28 Tf {n(30 - 5.6 + 8.4)} 84 Td <414243> Tj ET")]

    def ko(d):
        x = d.form("/A gs 1 0 0 rg 0 0 90 90 re f /B gs 0 .4 1 rg 0 0 90 90 re f", mas="/Group<</S/Transparency/K true>>",
                   rec={"ExtGState": {"A": "<</ca 1>>", "B": "<</BM/Multiply/ca .5>>"}})
        return ".5 .5 .5 rg 0 0 90 90 re f " + d.do(x)
    # solo cuenta el ultimo: medio multiplicado (0 .2 .5) y medio fondo (.5 .5 .5)
    casos.append(("knockout con fusion", ko, (64, 89, 128)))
    f1 = "<</FunctionType 2/Domain[0 1]/C0[0 0 0 0]/C1[0 1 1 0]/N 1>>"
    gs0 = lambda d: d.gs(f"<</SMask<</S/Luminosity/G {d.form('0 g 0 0 90 90 re f', mas='/Group<</S/Transparency/CS/DeviceGray>>')}>>>>")

    def t3(d):
        q = d.obj(f"<</Type/Font/Subtype/Type3/FontBBox[0 0 1 1]/FontMatrix[1 0 0 1 0 0]/CharProcs<</a {d.flujo('', '1 0 0 0 1 1 d1 1 w 0 .5 m 1 .5 l S')}>>"
                  "/Encoding<</Differences[97/a]>>/FirstChar 97/LastChar 97/Widths[1]>>")
        return f"BT /{d.res('Font', q)} 90 Tf 0 1 0 rg (a) Tj ET"
    fila = lambda d, x: d.do(d.flujo("/Subtype/Image/Width 1/Height 1/BitsPerComponent 8/ColorSpace/DeviceRGB" + x, b"\x00\xff\x00", False))
    casos += [
        ("trazo en un glifo d1", t3, (0, 255, 0)),
        ("ICC de 4: empieza sin tinta", lambda d: f"/{d.res('ColorSpace', espacio(d, 'icc4')[0])} cs 0 0 90 90 re f", (255, 255, 255)),
        ("tinta /None", lambda d: f"/{d.res('ColorSpace', f'[/Separation/None/DeviceCMYK {f1}]')} cs 1 scn 0 0 90 90 re f", (255, 255, 255)),
        ("claves con null", lambda d: sello.format(fila(d, "/SMask null/Mask 9999 0 R/Decode null")), (0, 255, 0)),
        ("la /SMask de la imagen manda", lambda d: gs0(d) + sello.format(fila(d, "/SMask " + d.flujo("/Subtype/Image/Width 1/Height 1/BitsPerComponent 8/ColorSpace/DeviceGray", b"\xff", False))), (0, 255, 0)),
    ]

    def fax_alineado(d, alinea):
        # tres filas de 16: blancas, 8 blancos y 8 negros; con EOL acabado en octeto o sin EOL
        fila_ = "10011" + "000101" + "00110101" * 0
        eol, s = "000000000001", ""
        for _ in range(8):
            if alinea:
                s += "0" * (-(len(s) + 12) % 8) + eol
            s += fila_
        s += "0" * (-len(s) % 8)
        z = int(s, 2).to_bytes(len(s) // 8, "big")
        return img(d, 16, 8, 1, "/DeviceGray", z, "", f"/Filter/CCITTFaxDecode/DecodeParms<</K 0/Columns 16/Rows 8{'/EndOfLine true/EncodedByteAlign true' if alinea else ''}>>")

    def fax_relleno(d, k):
        # filas que empiezan en octeto, sin EOL: el relleno y los ceros del primer codigo no son uno
        if k == 0:                           # 1800 blancos (1792 + 8) y 5 negros
            w, b_, filas = 1805, ("00000001000" + "10011" + "0011" + "0000") * 8, [[0] * 1800 + [1] * 5] * 8
        else:                                # en blanco; los negros del final empiezan tres antes que en la de arriba, o donde ella
            w = 16
            b_ = "1" + "0" * 7 + ("00000101" + "11000000") * 3 + "00000101"
            filas = [[0] * w] + [[0] * (w - 3 * n) + [1] * (3 * n) for n in (1, 1, 2, 2, 3, 3, 4)]
        z = int(b_, 2).to_bytes(len(b_) // 8, "big")
        return img(d, w, 8, 1, "/DeviceGray", z, "", f"/Filter/CCITTFaxDecode/DecodeParms<</K {k}/Columns {w}/Rows 8/EncodedByteAlign true>>"), w, filas

    def fax_tal(d, k):
        _, w, filas = fax_relleno(d, k)
        return img(d, w, 8, 1, "/DeviceGray", np.packbits(1 - np.array(filas), axis=1).tobytes())
    for k in (0, -1):
        casos.append((f"fax con filas en octeto y sin EOL, /K {k}", lambda d, k=k: fax_relleno(d, k)[0], lambda d, k=k: fax_tal(d, k)))
    casos.append(("fax con EOL alineado", lambda d: fax_alineado(d, True), lambda d: fax_alineado(d, False)))

    def capa(d, dic):
        on, off, ver = d.obj("<</Type/OCG/Name(a)>>"), d.obj("<</Type/OCG/Name(b)>>"), d.obj("<</Type/OCG/Name(c)/Usage<</View<</ViewState/OFF>>>>>>")
        d.cat = f"/OCProperties<</OCGs[{on} {off} {ver}]/D<</OFF[{off}]/AS[<</Event/View/Category[/View]/OCGs[{ver}]>>]>>>>"
        return f"0 0 1 rg 0 0 90 90 re f /OC /{d.res('Properties', d.obj(dic.format(on=on, off=off, ver=ver)))} BDC 1 0 0 rg 0 0 90 90 re f EMC"
    casos += [("OCMD con null", lambda d: capa(d, "<</Type/OCMD/OCGs[{off} null]>>"), (0, 0, 255)),
              ("OCMD y /AS", lambda d: capa(d, "<</Type/OCMD/OCGs[{ver}]>>"), (0, 0, 255)),
              ("OCMD con una que no esta", lambda d: capa(d, "<</Type/OCMD/OCGs[9999 0 R {on}]>>"), (255, 0, 0))]
    # primarios girados (el rojo del perfil es el azul de sRGB) y curva 1.8: .5 da .5 ** 1.8 lineal
    v = .5 ** 1.8
    v = round(255 * (1.055 * v ** (1 / 2.4) - .055))
    for k in ("cs", "imagen"):
        casos.append((f"ICC de matriz, {k}", lambda d, k=k: f"/{d.res('ColorSpace', '[/ICCBased ' + d.flujo('/N 3', perfil('vuelta')) + ']')} cs .5 0 0 scn 0 0 90 90 re f" if k == "cs" else
                      img(d, 1, 1, 8, "[/ICCBased " + d.flujo("/N 3", perfil("vuelta")) + "]", b"\x80\0\0"), (0, 0, v)))
    casos.append(("ICC de grises", lambda d: f"/{d.res('ColorSpace', '[/ICCBased ' + d.flujo('/N 1', perfil('gris1.0')) + ']')} cs .5 scn 0 0 90 90 re f", (188, 188, 188)))
    def comillas(d, cmap):           # U+2018, 2019, 201C y 201D: en UniJIS-UCS2-H son otros CID que en UTF-16
        q = d.obj("<</Type/Font/Subtype/CIDFontType0/BaseFont/KozMinPro-Regular/CIDSystemInfo<</Registry(Adobe)/Ordering(Japan1)/Supplement 4>>/DW 1000/FontDescriptor "
                  + d.obj("<</Type/FontDescriptor/FontName/KozMinPro-Regular/Flags 6/Ascent 880/Descent -120/CapHeight 740/StemV 86/ItalicAngle 0/FontBBox[0 0 1000 1000]>>") + ">>")
        q = d.obj(f"<</Type/Font/Subtype/Type0/BaseFont/KozMinPro-Regular/Encoding/{cmap}/DescendantFonts[{q}]>>")
        return f"0 g BT /{d.res('Font', q)} 40 Tf 5 5 Td <20182019> Tj 0 40 Td <201C201D> Tj ET 75 5 9 9 re f"
    casos.append(("comillas japonesas sin fuente", lambda d: comillas(d, "UniJIS-UCS2-H"), lambda d: comillas(d, "UniJIS-UTF16-H")))
    for q in ("cortada", "de un punto", "con la curva cortada", "mAB cortada"):    # no valen: DeviceGray
        casos.append((f"ICC de grises, tabla {q}" if q[0] != "c" or q == "cortada" else "ICC de grises " + q,
                      lambda d, q=q: f"/{d.res('ColorSpace', '[/ICCBased ' + d.flujo('/N 1', perfil('mala ' + q)) + ']')} cs .5 scn 0 0 90 90 re f", (128, 128, 128)))
    casos += declarados()
    casos.append(("ICC de grises con tabla", lambda d: f"/{d.res('ColorSpace', '[/ICCBased ' + d.flujo('/N 1', perfil('tabla1')) + ']')} cs 1 scn 0 0 90 90 re f", (0, 0, 255)))

    def cm(d, tablas):
        t = truetype(tablas, False)
        fd = descriptor(d, 4, "FontFile2", t, f"/Length1 {len(t)}")
        q = d.obj(f"<</Type/Font/Subtype/TrueType/BaseFont/X/FirstChar 65/LastChar 90/Widths[{'700 ' * 26}]/FontDescriptor {fd}>>")
        return f"BT /{d.res('Font', q)} 40 Tf 2 30 Td (ABZ) Tj ET"
    casos.append(("simbolica con cmap 0,3 y nada mas", lambda d: cm(d, ((0, 3, None),)), lambda d: cm(d, ((3, 0, 0),))))
    for nc, k in ((4, "cmyk2"), (3, "mab")):       # la imagen, por la rejilla; el color suelto, por la tabla entera
        c = [.3, .7, .2, .1][:nc]
        casos.append((f"ICC de tabla, {k}", lambda d, nc=nc, k=k, c=c: img(d, 40, 40, 8, f"[/ICCBased {d.flujo(f'/N {nc}', perfil(k))}]", bytes(round(x * 255) for x in c) * 1600),
                      lambda d, nc=nc, k=k, c=c: f"/{d.res('ColorSpace', f'[/ICCBased {d.flujo(chr(47) + f'N {nc}', perfil(k))}]')} cs {ns(*c)} scn 1 1 88 88 re f"))

    def derecha(d, marcas):
        d.media = "/MediaBox[0 0 200 200]/Rotate 180"
        x = d.form("0 0 1 rg 0 0 10 10 re f", "0 0 10 10")
        d.annots = ["9999 0 R", d.obj(f"<</Type/Annot/Subtype/Stamp/Rect[195 -85 285 5]/F {marcas}/AP<</N {x}>>>>")]
        return ""
    # a 180 grados, su esquina de arriba (195, 5) sale en (5, 5) y ella queda debajo, a la derecha: en la primera celda
    casos.append(("anotacion NoRotate, detras de una que no esta", lambda d: derecha(d, 20), (0, 0, 255)))

    # un patron va con la matriz del contenido donde se elige, aunque lo pinte un formulario o una letra
    def franjas_p(d, paso=20):
        m = paso / 2
        return d.flujo(f"/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 {n(paso)} {n(paso)}]/XStep {n(paso)}/YStep {n(paso)}/Resources<<>>",
                       f"1 0 0 rg 0 0 {n(m)} {n(paso)} re f 0 0 1 rg {n(m)} 0 {n(m)} {n(paso)} re f")

    def elige(d, paso=20):
        return f"/Pattern cs /{d.res('Pattern', franjas_p(d, paso))} scn "
    hereda = "/Matrix[1 0 0 1 7 3]"

    def control(d):
        q = d.obj(f"<</Type/Font/Subtype/Type1/BaseFont/Mano/FirstChar 13/LastChar 13/Widths[600]/Encoding/MacRomanEncoding"
                  f"/FontDescriptor {descriptor(d, 32, 'FontFile3', cff_a_mano(), '/Subtype/Type1C')}>>")
        return f"0 g BT /{d.res('Font', q)} 60 Tf 4 8 Td <0D> Tj ET 60 60 9 9 re f"

    def notdef(d, nombre):
        q = d.obj(f"<</Type/Font/Subtype/Type1/BaseFont/Mano/FirstChar 65/LastChar 65/Widths[600]/Encoding<</Differences[65/{nombre}]>>"
                  f"/FontDescriptor {descriptor(d, 32, 'FontFile3', cff_a_mano(), '/Subtype/Type1C')}>>")
        return f"0 g BT /{d.res('Font', q)} 60 Tf 4 8 Td (A) Tj ET"

    def rayas(como, cero, grueso=0):
        """Rellenos sin ancho o sin alto, o de menos de un pixel: a 2 pixeles por punto, cada uno tapa el pixel entero por el que pasa."""
        s = "0 .3 .6 rg "
        cajas = [(5, y + .1, 80, 0) for y in range(4, 86, 6)] + [(x + .1, 5, 0, 80) for x in range(6, 86, 8)]
        if como in ("sueltas", "f*"):
            cajas = cajas[::5]
        for k in range(300 if como == "menudas" else 3 if como == "en masa" else 1):
            for x, y, w, h in cajas:
                if not cero:             # el pixel, escrito a mano
                    x, y, w, h = (x, y - .1, w, .5) if h == 0 else (x - .1, y, .5, h)
                elif grueso:
                    w, h = w or grueso, h or grueso
                s += f"{ns(x, y, w, h)} re " + ("" if como in ("juntas", "f*") else "f " if como != "menudas" else f"f {ns(0, .3, .6)} rg ")
        return s + ("f" if como == "juntas" else ("f*" if cero else "f") if como == "f*" else "")

    def liso(d):
        return d.flujo("/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 200 200]/XStep 200/YStep 200/Resources<<>>", "0 .3 .6 rg 0 0 200 200 re f")

    def orilla(d, donde, finas):
        """Una raya centrada en cada lado de una caja de 10 a 80, o de un pelo mas."""
        z = 80.05 if donde[-5:] == "pixel" else 80
        s = "0 .3 .6 rg " + (f"9.8 0 .4 90 re f 0 9.8 90 .4 re f {z - .2} 0 .4 90 re f 0 {z - .2} 90 .4 re f" if finas else
                             "10 0 .5 90 re f 0 10 90 .5 re f 79.5 0 .5 90 re f 0 79.5 90 .5 re f")
        if z > 80 and not finas:              # la caja deja pasar entero el pixel que toca
            s = "0 .3 .6 rg 10 0 .5 90 re f 0 10 90 .5 re f 80 0 1 90 re f 0 80 90 1 re f"
        return f"q 10 10 70 70 re W n {s} Q" if donde == "recorte" else d.do(d.form(s, f"10 10 {z} {z}"))

    def parches(d):
        """Dos parches verdes con un lado curvo en comun, uno estrecho y otro muy ancho: no asoma nada entre los dos."""
        t = [i / 3 for i in range(4)]
        lado = [(45, 0), (80, 30), (5, 60), (45, 90)]                         # de abajo arriba
        def parche(a, z):                                                      # a, z: los lados de la izquierda y de la derecha
            arriba = [(a[3][0] + (z[3][0] - a[3][0]) * k, 90) for k in t]
            abajo = [(a[0][0] + (z[0][0] - a[0][0]) * k, 0) for k in t]
            return a + arriba[1:] + z[::-1][1:] + abajo[::-1][1:3]
        recto = lambda x: [(x, 90 * k) for k in t]
        b = b"".join(b"\0" + b"".join(int((v + 100) * 64).to_bytes(2, "big") for q in p for v in q) + b"\0\xff\0" * 4
                     for p in (parche(recto(0), lado), parche(lado, recto(800))))
        return "/" + d.res("Shading", d.flujo("/ShadingType 6/ColorSpace/DeviceRGB/BitsPerCoordinate 16/BitsPerComponent 8/BitsPerFlag 8"
                                              "/Decode[-100 923.984375 -100 923.984375 0 1 0 1 0 1]", b)) + " sh"

    def multiplica(d, donde):
        """Un grupo no aislado con amarillo multiplicado, sobre cian: verde."""
        bm = {"ExtGState": {"G": "<</BM/Multiply>>"}}
        s = "/G gs 1 1 0 rg 0 0 90 90 re f"
        gr = "/Group<</S/Transparency>>"
        if donde == "con recursos heredados":
            x = d.flujo(f"/Type/XObject/Subtype/Form/BBox[0 0 90 90]{gr}", s.replace("/G gs ", d.gs("<</BM/Multiply>>")))
        elif donde == "en un mosaico":
            q = d.flujo(f"/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 200 200]/XStep 200/YStep 200/Resources{d.recursos(bm)}", s.replace("90 90", "200 200"))
            x = d.form("/Pattern cs /Q scn 0 0 90 90 re f", mas=gr, rec={"Pattern": {"Q": q}})
        else:
            x = d.form("/X59 Do", mas=gr, rec={"XObject": {f"X{i}": d.form(s, rec=bm) if i == 59 else d.form(f"{i} w") for i in range(60)}})
        return "0 1 1 rg 0 0 90 90 re f " + d.gs("<</ca .998>>") + d.do(x)

    def huecos(d, sobre, dentro):
        celda = "/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 {0} {1}]/XStep {1}/YStep {1}/Resources<<{2}>>"
        claros = d.flujo(celda.format(10, 20, ""), "1 0 0 rg 0 0 10 20 re f")
        s = {"un color": "0 1 0 rg 0 0 {0} {0} re f ", "otro mosaico": "/Pattern cs /F scn 0 0 {0} {0} re f ", "nada": ""}
        fondo = s.get(sobre, s["un color"])
        rec = f"/Pattern<</F {franjas_p(d, 50)}/Q {claros}>>"
        encima = "/Pattern cs /Q scn 0 0 {0} {0} re f"
        if not dentro:
            return (fondo + encima).format(90).replace("/F ", f"/{d.res('Pattern', franjas_p(d, 50))} ").replace("/Q ", f"/{d.res('Pattern', claros)} ")
        if sobre == "un color de mas afuera":
            medio = d.flujo(celda.format(200, 200, rec), encima.format(200))
            rec = f"/Pattern<</Q {medio}>>"
        return "/Pattern cs /" + d.res("Pattern", d.flujo(celda.format(200, 200, rec), (fondo + encima).format(200))) + " scn 0 0 90 90 re f"


    def repetido(d, que, dos):
        algo = {"una imagen": "q 48 0 0 48 20 20 cm " + d.do(d.flujo("/Subtype/Image/Width 16/Height 16/BitsPerComponent 8/ColorSpace/DeviceRGB", empaca(cuantiza(A, 8), 8), False)) + "Q",
                "un recorte": "q 45 5 m 85 45 l 45 85 l 5 45 l h W n 0 0 1 rg 0 0 90 90 re f Q",
                "una fusion": "q /" + d.res("ExtGState", d.obj("<</BM/Multiply>>")) + " gs 0 1 1 rg 10 10 70 70 re f Q"}[que]
        f = d.do(d.form(f"1 .8 0 rg 0 0 90 90 re f {algo} 0 .4 0 rg 40 40 9 9 re f", rec=d.rec))
        return "0 g 5 5 9 9 re f " + (f + "1 g 0 0 90 90 re f 0 g " if dos else "") + f

    def comparten(d, dos):
        """Dos mosaicos que se llenan con el mismo de dentro, o el segundo con una copia."""
        k = lambda paso, s, rec="": d.flujo(f"/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 {paso} {paso}]/XStep {paso}/YStep {paso}/Resources<<{rec}>>", s)
        dentro = [k(12.5, "1 0 0 rg 0 0 12.5 12.5 re f 0 0 1 rg 0 0 6.25 6.25 re f 0 1 0 rg 6.25 6.25 6.25 6.25 re f") for _ in range(2)]
        medio = [k(paso, f"1 g 0 0 {paso} {paso} re f /Pattern cs /C scn 1.3 2.6 {paso - 4} {paso - 5} re f", f"/Pattern<</C {c}>>") for paso, c in ((20, dentro[0]), (25, dentro[dos]))]
        q = k(100, "/Pattern cs /A scn 0 0 100 45 re f /B scn 0 45 100 55 re f", f"/Pattern<</A {medio[0]}/B {medio[1]}>>")
        return f"/Pattern cs /{d.res('Pattern', q)} scn 0 0 90 90 re f"

    def malla(d, dec):
        k = "/ShadingType 4/ColorSpace/DeviceRGB/BitsPerCoordinate 8/BitsPerComponent 8/BitsPerFlag 8/Decode[0 90 0 90 " + dec + "]"
        return "/" + d.res("Shading", d.flujo(k, bytes(v for x, y in ((0, 0), (255, 0), (0, 255), (255, 0), (0, 255), (255, 255)) for v in (0, x, y, 255, 0, 255)), False)) + " sh "

    def falla_arriba(d, grupo):        # la funcion se queda sin pila en lo alto del dominio
        fn = d.flujo("/FunctionType 4/Domain[0 1 0 1]/Range[0 1 0 1 0 1]", "{ dup .8 gt { pop pop pop pop } if pop pop 0 1 0 }")
        x = f"<</ShadingType 1/ColorSpace/DeviceRGB/Matrix[86 0 0 86 2 2]/Function {fn}>>"
        if grupo:
            return "/" + d.res("ExtGState", "<</ca .999>>") + " gs " + d.do(d.form("/S sh", mas="/Group<</S/Transparency/I true>>", rec={"Shading": {"S": x}}))
        return f"/{d.res('Shading', x)} sh"

    def velo(d, lleno, celda=False):   # la opacidad es un degradado: con un rectangulo lleno de el, o con sh; y en una celda justa, o suelto
        f = "<</FunctionType 2/Domain[0 1]/C0[.1]/C1[.9]/N 1>>"
        s = f"<</ShadingType 3/ColorSpace/DeviceGray/Coords[30 40 5 45 45 60]/Extend[true true]/Function {f}>>"
        caja = "2 2 80 82 re"
        m = (d.form(f"/Pattern CS /Pattern cs /P SCN /P scn {caja} f*", mas="/Group<</S/Transparency/CS/DeviceGray>>", rec={"Pattern": {"P": f"<</PatternType 2/Shading {s}>>"}}) if lleno else
             d.form(f"{caja} W n /P sh", mas="/Group<</S/Transparency/CS/DeviceGray>>", rec={"Shading": {"P": s}}))
        g = f"<</SMask<</S/Luminosity/G {m}>>>>"
        if not celda:
            return f"/{d.res('ExtGState', g)} gs 0 .2 .6 rg 2 2 80 82 re f"
        q = d.flujo(f"/PatternType 1/PaintType 1/TilingType 1/BBox[2 2 82 84]/XStep 80/YStep 82/Matrix[1 0 0 1 {5 + 100 * d.celda} 105]/Resources<</ExtGState<</G {g}>>>>", "/G gs 0 .2 .6 rg 2 2 80 82 re f")
        return f"/Pattern cs /{d.res('Pattern', q)} scn 2 2 80 82 re f"

    def letra(d, prog, rec):
        q = d.obj(f"<</Type/Font/Subtype/Type3/FontBBox[0 0 1 1]/FontMatrix[1 0 0 1 0 0]/CharProcs<</a {d.flujo('', prog)}>>/Resources<<{rec}>>"
                  "/Encoding<</Differences[97/a]>>/FirstChar 97/LastChar 97/Widths[1]>>")
        return f"BT /{d.res('Font', q)} 60 Tf 7 3 Td (a) Tj ET"

    def tiras(d, q, junta=False):
        n, g, an = {"de colores": (960, .0625, 80), "sueltas": (3, .2, 80)}.get(q, (601, .0999, 80.3))        # cuantas, su grueso y su largo
        d.holgura = 9 if q == "de colores" else 6      # en la fila del borde no caben tantas de uno como de otro
        fondo = "0 0 1 rg 0 0 90 90 re f "
        col = "0 1 0 rg " if q != "translucidas" else f"/{d.res('ExtGState', '<</ca .5>>')} gs 0 1 0 rg "
        if junta:
            caja = f"{ns(5.1, 5.1, n * g, an)} re f" if q in ("de pie", "giradas") else f"{ns(5.1, 5.1, an, n * g)} re f"
            if q == "sueltas":               # separadas, cada una da solo lo que tapa. En un camino solo, que de una en una son rayas de un pixel
                return fondo + col + " ".join(f"5.1 {5.1 + i * 20} {an} {g} re" for i in range(n)) + " f"
            return fondo + ("0 .5 .5 rg " if q == "de colores" else col) + caja
        if q == "de estampar":
            x = d.res("XObject", d.flujo("/Subtype/Image/Width 8/Height 1/ImageMask true/BitsPerComponent 1", b"\0", False))
        else:
            x = d.res("XObject", d.flujo("/Subtype/Image/Width 2/Height 2/BitsPerComponent 8/ColorSpace/DeviceRGB", bytes([0, 255, 0]) * 4, False))
        y = d.res("XObject", d.flujo("/Subtype/Image/Width 2/Height 2/BitsPerComponent 8/ColorSpace/DeviceRGB", bytes([0, 0, 255]) * 4, False)) if q == "de colores" else x
        s = fondo + col
        for i in range(n)[::-1 if q == "de arriba abajo" else 1]:
            z = 5.1 + i * (20 if q == "sueltas" else g)
            m = {"de pie": f"{g} 0 0 {an} {z:.4f} 5.1", "giradas": f"0 {an} {-g} 0 {z + g:.4f} 5.1"}.get(q, f"{an} 0 0 {g} 5.1 {z:.4f}")
            s += f"q {m} cm /{(x, y)[i % 2]} Do Q "
        return s

    def trozos(d, q, n):
        k = "/Subtype/Image/Width 1/Height 1/BitsPerComponent "
        if q == "de estampar":
            im = d.do(d.flujo(k + "1/ImageMask true", b"\0", False))
        elif q == "con mascara":
            im = d.do(d.flujo(k + "8/ColorSpace/DeviceRGB/SMask " + d.flujo(k + "8/ColorSpace/DeviceGray", b"\xff", False), bytes((200, 30, 60)), False))
        else:
            im = d.do(d.flujo(k + "8/ColorSpace/DeviceRGB", bytes((200, 30, 60)), False))
        lado, c = 79.3 / n, "0 .5 .2 rg "
        for i in range(n * n):
            x, y = 5.3 + lado * (i % n), 5.3 + lado * (i // n)
            caja = f"{x:.4f} {y:.4f} {lado:.4f} {lado:.4f}"
            c += f"q {caja} re W n {2 * lado:.4f} 0 0 {2 * lado:.4f} {x - .3 * lado:.4f} {y - .3 * lado:.4f} cm {im}Q " if "caja" in q else f"q {lado:.4f} 0 0 {lado:.4f} {x:.4f} {y:.4f} cm {im}Q "
        return c

    def mal_dicho(d, dec=""):
        from PIL import Image
        g = io.BytesIO()
        Image.new("CMYK", (16, 16), (255, 0, 0, 0)).save(g, "JPEG", quality=100)
        return f"90 0 0 90 0 0 cm {d.do(d.flujo('/Subtype/Image/Width 16/Height 16/BitsPerComponent 8/ColorSpace/DeviceRGB/Filter/DCTDecode' + dec, g.getvalue(), False))}"

    def enorme(d, q):
        """Una imagen lisa de mas de 16 millones de muestras: suelta, partida en dos o pintada en dos veces, cada una con su caja."""
        im = lambda v=0: d.do(d.flujo(f"/Subtype/Image/Width 4200/Height 4200/BitsPerComponent 8/ColorSpace/DeviceGray/Filter/FlateDecode{'/Decode[0 1]' * v}", zlib.compress(b"\x3c" * 4200 * 4200, 1), False))
        if q == "suelta":
            return f"q 79.3 0 0 79.4 5.3 5.2 cm {im()}Q "
        if q == "en dos trozos":
            return "".join(f"q 79.3 0 0 39.7 5.3 {y} cm {im(v)}Q " for v, y in enumerate((5.2, 44.9)))
        return "".join(f"q 5.3 {y} 79.3 39.7 re W n 79.3 0 0 79.4 5.3 5.2 cm {im()}Q " for y in (5.2, 44.9))

    def lisa(d):
        return f"q 79.3 0 0 79.4 5.3 5.2 cm {d.do(d.flujo('/Subtype/Image/Width 1/Height 1/BitsPerComponent 8/ColorSpace/DeviceGray', bytes([60]), False))}Q "

    def rampa(d, q, foto):
        m = "1.2 .4 -.4 1.2 40 5" if q == "girada" else "1.75 0 0 1.75 1.25 1.25"
        # sin la media muestra de cada lado, que es lisa, ni el borde; y si va recta, el recorte en pixeles enteros
        marco = f"q {m} cm 3.2 1 43.6 48 re W n " if q == "girada" else f"q 7 4 76 83 re W n {m} cm "
        if foto:
            x = np.broadcast_to((np.arange(8) * 25 + 20).astype(np.uint8), (8, 8)).tobytes()
            k = "/Subtype/Image/Width 8/Height 8/BitsPerComponent 8/ColorSpace/DeviceGray/Interpolate true"
            if q == "con opacidad":
                s = d.flujo(k, x, False)
                return marco + f"50 0 0 50 0 0 cm {d.do(d.flujo(k + '/SMask ' + s, bytes(64), False))}Q"
            return marco + f"50 0 0 50 0 0 cm {d.do(d.flujo(k, x, False))}Q"
        c0, c1 = 7.5 / 255, 207.5 / 255
        if q == "con opacidad":
            c0, c1 = 1 - c0, 1 - c1
        f = f"<</FunctionType 2/Domain[0 1]/C0[{c0:.5f}]/C1[{c1:.5f}]/N 1>>"
        return marco + f"0 0 50 50 re W n /{d.res('Shading', f'<</ShadingType 2/ColorSpace/DeviceGray/Coords[0 0 50 0]/Extend[true true]/Function {f}>>')} sh Q"

    def debit(d, antes):
        x = "/" + d.res("XObject", d.flujo("/Subtype/Image/Width 64/Height 64/BitsPerComponent 1/ColorSpace/DeviceGray", random.Random(3).randbytes(512), False))
        return (f"q 9 9 -9 9 40 40 cm {x} Do Q 1 g 20 20 50 50 re f " if antes else "") + f"q 88 0 0 88 1 1 cm {x} Do Q"

    def basta(d):                      # 64 x 64 muestras verdes, y una opacidad de 4 x 4 a cuadros
        m = d.flujo("/Subtype/Image/Width 4/Height 4/BitsPerComponent 8/ColorSpace/DeviceGray", bytes([255, 0, 0, 255, 0, 255, 255, 0] * 2), False)
        return img(d, 64, 64, 8, "/DeviceRGB", bytes([0, 255, 0]) * 4096, f"/SMask {m}")
    derecho = lambda d: elige(d) + "7 3 60 60 re f"
    recortes12 = lambda q: "0 0 1 rg 0 0 90 90 re f " + "".join(
        f"45.3 5.2 m 84.9 44.1 l 46.2 84.7 l 5.7 45.8 l h W n {k % 2} {1 - k % 3 / 2} {k / 20} rg -9 -9 120 120 re f " for k in q)
    casos += [
        ("patron heredado por un formulario", lambda d: elige(d) + d.do(d.form("0 0 60 60 re f", mas=hereda)), derecho),
        ("patron heredado por un grupo", lambda d: elige(d) + d.do(d.form("0 0 60 60 re f", mas=hereda + "/Group<</S/Transparency/I true>>")), derecho),
        ("patron de trazo heredado", lambda d: elige(d).replace("cs", "CS").replace("scn", "SCN") + d.do(d.form("60 w 0 30 m 60 30 l S", mas=hereda)), derecho),
        ("patron del texto en un glifo d1", lambda d: elige(d) + letra(d, "1 0 0 0 1 1 d1 0 0 1 1 re f", f"/Pattern<</Q {franjas_p(d, .5)}>>"), derecho),
        # amarillo multiplicado por el cian de debajo: verde. Una celda sola, y cuatro a la vista
        *((f"fusion en una celda de {q}", lambda d, q=q: "0 1 1 rg 0 0 90 90 re f /Pattern cs /" + d.res("Pattern", d.flujo(
            f"/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 {q} {q}]/XStep {q}/YStep {q}/Resources<</ExtGState<</G<</BM/Multiply>>>>>>",
            f"/G gs 1 1 0 rg 0 0 {q} {q} re f")) + " scn 0 0 90 90 re f", (0, 255, 0)) for q in (200, 60)),
        # guiones que no se distinguen, en tramos que no llegan a acabar el primero: el trazo entero, y no su media
        ("tramos mas cortos que un guion", lambda d: "0 1 0 RG 90 w [.02 .01] 0 d " + "".join(f"{i * .015:.3f} 45 m {(i + 1) * .015:.3f} 45 l " for i in range(6000)) + "S", (0, 255, 0)),
        # 40 ifelse, uno dentro de otro, con mucha pila: cada pixel sale por el suyo, y todos dan verde
        ("muchos ifelse con la pila casi llena", lambda d: "/" + d.res("Shading", d.obj(
            "<</ShadingType 1/ColorSpace/DeviceRGB/Domain[0 200 0 200]/Function " + d.flujo(
                "/FunctionType 4/Domain[0 200 0 200]/Range[0 1 0 1 0 1]",
                "{ " + "dup " * 90 + "".join(f"91 index 7 mul cvi 41 mod {i + 1} lt {{ pop 1 }} {{ " for i in range(40)) + "pop 1 " + "} ifelse " * 40 + "0 exch 0 }") + ">>")) + " sh", (0, 255, 0)),
        *((f"grupo que multiplica, {q}", lambda d, q=q: multiplica(d, q), (0, 255, 0)) for q in ("con recursos heredados", "en el XObject 60", "en un mosaico")),
        *((f"rayas sin ancho, {q}", lambda d, q=q: rayas(q, True), lambda d, q=q: rayas(q, False)) for q in ("sueltas", "en masa", "menudas", "juntas", "f*")),
        *((f"rayas de menos de un pixel, {q}", lambda d, q=q: rayas(q, True, .2), lambda d, q=q: rayas(q, False)) for q in ("sueltas", "en masa", "menudas")),
        ("raya de menos de un pixel, con puntos de mas", lambda d: "0 .3 .6 rg 5 45.1 m 45 45.1 l 85 45.1 l 85 45.3 l 45 45.3 l 5 45.3 l h f", lambda d: "0 .3 .6 rg 5 45 80 .5 re f"),
        ("raya de menos de un pixel, translucida", lambda d: d.gs("<</ca .5>>") + "5 45.1 80 .2 re f 60 60 9 9 re f", lambda d: d.gs("<</ca .5>>") + "60 60 9 9 re f " + d.gs("<</ca .2>>") + "5 45 80 .5 re f"),
        # un patron podria no tener nada justo en la fila elegida: se queda en lo que tapa. En una Type 3, tambien
        ("raya de menos de un pixel, con un patron", lambda d: f"/Pattern cs /{d.res('Pattern', liso(d))} scn 5 45.1 80 .25 re f 0 g 60 60 9 9 re f",
         lambda d: "0 g 60 60 9 9 re f " + d.gs("<</ca .5>>") + "0 .3 .6 rg 5 45 80 .5 re f"),
        ("raya de menos de un pixel, en una Type3", lambda d: "0 .3 .6 rg " + letra(d, "1 0 0 0 1 1 d1 0 .5 1 .005 re f", ""),
         lambda d: d.gs("<</ca .6>>") + "0 .3 .6 rg 7 33 60 .5 re f"),
        # a caballo del borde de un recorte o de un formulario: la fila o la columna que se ve
        *((f"rayas de menos de un pixel en el borde de un {q}", lambda d, q=q: orilla(d, q, True), lambda d, q=q: orilla(d, q, False)) for q in ("recorte", "formulario", "formulario que no acaba en un pixel")),
        # dos recortes que se juntan a medio pixel: entre ellos no asoma el papel
        *((f"dos recortes que se juntan en {x}", lambda d, x=x: f"q 0 0 {x} 90 re W n 0 1 0 rg 0 0 90 90 re f Q q {x} 0 60 90 re W n 0 1 0 rg 0 0 90 90 re f Q", lambda d: "0 1 0 rg 0 0 90 90 re f") for x in (45.2, 45.5, 45.8)),
        ("dos parches con un lado curvo en comun", parches, lambda d: "0 1 0 rg 0 0 90 90 re f"),
        # con numeros enteros, en masa van por un molde. De cada cien, 99 caen fuera: las que se repiten en el sitio taparian el fallo
        ("rayas de menos de un pixel, cientos y con numeros enteros", *(lambda d, w=w: "0 .3 .6 rg .1 0 0 .1 0 0 cm " + "".join(
            f"{9 * (i % 100 != 50)}050 {10 + i // 100 * 10}{w} re f\n" for i in range(800)) for w in ("1 800 2", "0 800 5"))),
        # una blanca pegada a otra de color, en el mismo pixel: no la borra
        ("raya de menos de un pixel, con una blanca al lado", lambda d: "0 .3 .6 rg 5 45.05 80 .2 re f 1 g 5 45.25 80 .2 re f", lambda d: "0 .3 .6 rg 5 45 80 .5 re f " + d.gs("<</ca .4>>") + "1 g 5 45 80 .5 re f"),
        ("rayas de menos de un pixel entre dos", lambda d: "0 .3 .6 rg 5 44.9 80 .2 re f 44.8 50 .4 30 re f", lambda d: "0 .3 .6 rg 5 45 80 .5 re f 44.5 50 .5 30 re f"),
        # la celda pinta algo y encima un mosaico con huecos: por ellos se ve lo de la celda, y no la pagina
        *((f"mosaico con huecos en una celda, sobre {q}", lambda d, q=q: huecos(d, q, True), lambda d, q=q: huecos(d, q, False))
          for q in ("un color", "otro mosaico", "un color de mas afuera", "nada")),
        # dentro de otro con cuerpo no hacen un hueco, y una letra no las lleva
        # el mismo recorte una docena de veces, cada una con la pagina de otro color encima: por el borde solo asoma el ultimo
        ("recortes seguidos sobre un fondo", lambda d: recortes12(range(12)), lambda d: recortes12([11])),
        ("raya dentro de una caja", lambda d: "0 .5 0 rg 5 5 80 80 re 10 45.1 70 0 re f", lambda d: "0 .5 0 rg 5 5 80 80 re f"),
        ("nombre que no esta en la fuente", lambda d: notdef(d, "noesta"), lambda d: "0 g 7 8 24 36 re f"),      # la caja de su .notdef
        # el modo del texto no cuenta en una Type3: se ve igual en todos menos en el 3, y no recorta.
        *((f"Type3 con {t} Tr", lambda d, t=t: "0 .5 0 rg " + letra(d, "1 0 0 0 1 1 d1 0 0 1 1 re f", "").replace("BT", f"BT {t} Tr") + " 0 0 1 rg 70 70 15 15 re f",
           lambda d: "0 .5 0 rg 7 3 60 60 re f 0 0 1 rg 70 70 15 15 re f") for t in (0, 1, 2, 4, 5, 6, 7)),
        ("texto que no se ve, en una Type3", lambda d: "0 1 0 rg 0 0 90 90 re f 0 g " + letra(d, "1 0 0 0 1 1 d1 0 0 1 1 re f", "").replace("BT ", "BT 3 Tr "), (0, 255, 0)),
        # las celdas vecinas de un mosaico translucido no se pisan en el pixel que comparten
        ("celdas translucidas pegadas, a medio pixel", lambda d: "/Pattern cs /" + d.res("Pattern", d.flujo(
            "/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 33.3 33.3]/XStep 33.3/YStep 33.3/Resources<</ExtGState<</A<</ca .5>>>>>>", "/A gs 0 0 1 rg -9 -9 60 60 re f")) + " scn 0 0 90 90 re f",
         lambda d: d.gs("<</ca .5>>") + "0 0 1 rg 0 0 90 90 re f"),
        ("texto que no se ve, en una fuente corriente", lambda d: f"0 1 0 rg 0 0 90 90 re f 0 g BT 3 Tr /{d.res('Font', d.obj('<</Type/Font/Subtype/Type1/BaseFont/Helvetica>>'))} 60 Tf 20 20 Td (HOLA) Tj ET", (0, 255, 0)),
        # imagenes de menos de un pixel, una pegada a otra: entre ellas no asoma el fondo, ni engordan por fuera
        *((f"imagenes finas {q}", lambda d, q=q: tiras(d, q), lambda d, q=q: tiras(d, q, True)) for q in ("tumbadas", "de pie", "de arriba abajo", "giradas", "translucidas", "de estampar", "de colores", "sueltas")),
        # una imagen partida en trozos que no caen en pixeles: por las juntas no asoma el fondo
        *((f"trozos de imagen {q}", lambda d, q=q: trozos(d, q, 7), lambda d, q=q: trozos(d, q, 1)) for q in ("recortados por su caja", "de estampar", "con mascara")),
        # una enorme que va suelta tapa en el borde su parte del pixel, como un rectangulo; por las juntas de una partida no asoma el fondo
        ("imagen enorme suelta", lambda d: enorme(d, "suelta"), lambda d: f"{60 / 255:.5f} g 5.3 5.2 79.3 79.4 re f"),
        *((f"imagen enorme {q}", lambda d, q=q: enorme(d, q), lisa) for q in ("en dos trozos", "cortada por dos cajas")),
        ("un JPEG CMYK de Adobe, al reves, que el PDF dice que es RGB", mal_dicho, lambda d: "1 0 0 0 k 0 0 90 90 re f"),
        ("y con el /Decode de siempre", lambda d: mal_dicho(d, "/Decode[0 1 0 1 0 1]"), lambda d: "1 0 0 0 k 0 0 90 90 re f"),
        # una rampa de 8 muestras con /Interpolate: como el degradado, sin escalones
        *((f"imagen que se suaviza, {q}", lambda d, q=q: rampa(d, q, True), lambda d, q=q: rampa(d, q, False)) for q in ("recta", "girada", "con opacidad")),
        # la misma imagen de un bit, ya convertida por haberse pintado antes girada, y recien leida
        ("imagen de un bit pintada antes girada", lambda d: debit(d, True), lambda d: debit(d, False)),
        ("opacidad basta en una imagen fina", basta, lambda d: "0 1 0 rg " + "".join(
            f"{1 + 22 * x} {1 + 22 * y} 22 22 re " for y in range(4) for x in range(4) if (x in (0, 3)) == (y % 2 == 1)) + "f"),
        ("espacio que no esta en la fuente", lambda d: notdef(d, "space") + " 0 g 60 60 9 9 re f", lambda d: "0 g 60 60 9 9 re f"),
        ("codigo de control en MacRoman", control, lambda d: "0 g 60 60 9 9 re f"),
        ("patron de un glifo d0", lambda d: letra(d, "1 0 d0 /Pattern cs /Q scn 0 0 1 1 re f", f"/Pattern<</Q {franjas_p(d, .5)}>>"),
         lambda d: d.do(d.form("/Pattern cs /Q scn 0 0 1 1 re f", "0 0 1 1", "/Matrix[60 0 0 60 7 3]", {"Pattern": {"Q": franjas_p(d, .5)}}))),
        # la segunda vez sale de lo guardado, si todo eran rellenos; con algo mas, no se puede guardar
        *((f"formulario repetido con {q}", lambda d, q=q: repetido(d, q, True), lambda d, q=q: repetido(d, q, False)) for q in ("una imagen", "un recorte", "una fusion")),
        ("dos mosaicos que comparten el de dentro", lambda d: comparten(d, 0), lambda d: comparten(d, 1)),
        ("malla con /Decode corto, detras de otra", lambda d: "q .01 0 0 .01 0 0 cm " + malla(d, "0 1 0 1 0 1") + "Q 0 1 0 rg 0 0 90 90 re f " + malla(d, "0 1"), (0, 255, 0)),
        *((f"sombreado cuya funcion falla en una parte{', en un grupo' * q}", lambda d, q=q: falla_arriba(d, q), (0, 255, 0)) for q in (0, 1)),
        ("mascara suave que es un rectangulo lleno de un degradado", lambda d: velo(d, True), lambda d: velo(d, False)),
        ("y esa mascara en la celda de un mosaico", lambda d: velo(d, True, True), lambda d: velo(d, False)),
        ("un recorte dentro de otro que no deja nada", lambda d: "0 1 0 rg 0 0 90 90 re f q 300.3 5.3 9.4 70.4 re W n 20.3 20.3 40.4 40.4 re W n 1 0 0 rg 0 0 90 90 re f Q q 9.3 9.3 .4 .4 re W n Q", (0, 255, 0)),
    ]
    blancos = " " * 6000000
    ceros = b"\0" * (1500 * 3 * 700) + b"\0\xff\0" * (1500 * 800)
    rects = ("1 0 0 rg 0 0 90 90 re f 0 1 0 rg 10 10 70 70 re f " + "1 0 0 rg 0 0 90 90 re f " * 3 + "0 0 1 rg 20.25 20.25 50 50 re f " * 2
             + "/A gs 0 .5 0 rg 5.25 5.25 60 60 re f /B gs " + "0 .5 .5 rg 30.75 30.75 40 40 re f " * 3)
    alfas = {"ExtGState": {"A": "<</ca 1>>", "B": "<</CA 1>>"}}
    casos += [
        ("miles de veces la misma linea, a guiones", lambda d: d.do(d.form("0 0 1 RG 400 w [.016 .016] 0 d " + "0 45 m 90 45 l\n" * 12000 + "S")), (127, 127, 255)),
        ("millones de blancos", lambda d: d.do(d.form("0 1 0 rg" + blancos + "0 0 90 90" + blancos + "re f", comprime=True)), (0, 255, 0)),
        ("millones de ceros en una imagen en linea", lambda d: d.do(d.form(b"90 0 0 90 0 0 cm BI /W 1500 /H 1500 /BPC 8 /CS /RGB ID " + ceros + b" EI", comprime=True)), (0, 255, 0)),
        ("millones de blancos en una cadena", lambda d: d.do(d.form(letra(d, "1 0 0 0 1 1 d1 0 0 .5 1 re f", "").replace("(a)", f".000005 Tw ({blancos}) Tj 0 Tw (a)"), rec={"Font": d.rec["Font"]}, comprime=True)),
         lambda d: "37 3 30 60 re f"),
        ("JPEG 2000 muy reducido, con la paleta en el PDF", lambda d: jpx_indices(d, False, True), lambda d: jpx_indices(d, False, False)),
        ("JPEG 2000 muy reducido, con su paleta", lambda d: jpx_indices(d, True, True), lambda d: jpx_indices(d, True, False)),
        *((f"JPEG 2000 de cinco componentes y una paleta que no se usa, en un espacio de {k}", lambda d, k=k: jpx_cinco(d, k, True), lambda d, k=k: jpx_cinco(d, k, False)) for k in (3, 5)),
        ("JPEG 2000 con cambios de progresion en la cabecera y en dos trozos", lambda d: jpx_poc(d, True), lambda d: jpx_poc(d, False)),
        ("CCITT con carreras que acaban en cualquier bit", lambda d: fax_bordes(d, True), lambda d: fax_bordes(d, False)),
        ("la opacidad de un JPEG 2000 no pasa a la imagen que sigue", lambda d: tras_jpx(d, "/SMaskInData 1"), lambda d: tras_jpx(d, "")),
        ("formulario repetido con la imagen fuera la primera vez", lambda d: imagen_fuera(d, True), lambda d: imagen_fuera(d, False)),
        ("una caja grande repetida entre cosas menudas", lambda d: d.do(d.form("1.25 w\n" * 200000 + rects, rec=alfas)), lambda d: d.do(d.form(rects, rec=alfas))),
        ("mucho dibujo menudo y dos fuentes que se turnan", lambda d: turnos(d, 1), lambda d: turnos(d, 0)),
        ("mucho dibujo menudo y una fuente que no se lee", lambda d: d.do(d.form(menudencias(f"BT /{d.res('Font', mala(d))} 9 Tf 9 9 Td <0001> Tj ET\n"), rec={"Font": d.rec["Font"]})),
         lambda d: d.do(d.form(menudencias("")))),
        *((f"cuadros con borde y {q} entre mucho dibujo", lambda d, q=q: bordes(d, q, True), lambda d, q=q: bordes(d, q, False)) for q in ("fusion", "mascara suave")),
        # la caja empieza a medias de un pixel: por ahi no se ve el negro que tapa el blanco del propio patron
        ("borde de una caja con un patron de tesela grande", lambda d: "/Pattern cs /" + d.res("Pattern", d.flujo(
            "/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 200 200]/XStep 200/YStep 200/Resources<<>>", "0 g 0 0 200 200 re f 1 g 0 0 200 200 re f"))
         + " scn 45.2 -105 160 200 re f", (255, 255, 255)),
        ("mas de mil marcas entre mucho dibujo menudo", lambda d: marcas(d, True), (0, 255, 0)),
        *((f"un mosaico {q} dentro de un recorte pequeno", lambda d, k=k: consigo(d, k), (0, 255, 0)) for q, k in (("que se rellena consigo mismo", 1), ("que se rellena con otro, y ese con el", 2))),
        *((f"de un recorte {q} no se sale nada", lambda d, x=x: f"0 0 1 rg 0 0 90 90 re f q {x} W n 1 0 0 rg -5 -5 100 100 re f Q", lambda d, x=x: f"0 0 1 rg 0 0 90 90 re f 1 0 0 rg {x} f") for q, x in (
            ("curvo", "45 0 m 105 0 105 90 45 90 c -15 90 -15 0 45 0 c h"), ("triangular", "0 0 m 90 0 l 45 90 l h"))),
    ] + casos_web() + casos_grupos() + casos_letras() + casos_halo() + casos_cortos() + casos_tintas() + casos_ei() + casos_fichero() + casos_cruces() + casos_sin_capa() + casos_knockout()
    casos += casos_sombras() + casos_repetidos() + casos_ovalos() + casos_cuentas() + casos_mienten() + casos_nombres() + casos_objeto_texto() + casos_del_sistema()
    os.makedirs(SAL, exist_ok=True)
    mal = 0
    for i, (nom, x, y) in enumerate(casos):
        d = Doc(random.Random(i))
        d.pon(x(d))
        if callable(y):
            d.pon(y(d))
        f = os.path.join(SAL, f"propio_{i}.pdf")
        with open(f, "wb") as g:
            g.write(d.bytes())
        a, m = nuestro(f, getattr(d, "limite", 60))
        if a is not None:
            u = a[12:188, 12:188]
            if callable(y):
                k = np.abs(u - a[12:188, 212:388]).max()
                m = f"se aparta {k}" if k > getattr(d, "holgura", 6) else "nada pintado" if u.min() == 255 else ""
            else:
                m = f"sale {tuple(int(q) for q in u[88, 88])}, no {y}" if np.abs(u[88, 88] - np.array(y)).max() > 3 else ""
        if m:
            print("MAL", i, nom, m)
            mal += 1
    k = seguidas()
    if k:
        print("MAL paginas seguidas de ancho parecido:", k, "de 6 veces")
        mal += 1
    k = giradas()
    if k:
        print("MAL mascaras suaves en paginas de pie y apaisadas:", k, "de 3 veces")
        mal += 1
    k = arrastra()
    if k:
        print("MAL lo que deja una mascara suave para la de otra pagina:", k, "de 3 veces")
        mal += 1
    k = estreno()
    if k:
        print("MAL pagina muy grande con un patron:", k, "de 6 veces")
        mal += 1
    k = cuantas(sueltos)
    if k > 20:
        print("MAL hilos sin soltar: quedan", k, "handles")
        mal += 1
    k = esperas()
    if k:
        print("MAL paginas grandes que se blanquean con hilos:", k, "procesos se quedan parados")
        mal += 1
    k = motas()
    for m in k:
        print("MAL motas de redondeo:", m)
    mal += bool(k)
    for k in reservadas():
        print("MAL una imagen en dos paginas:", k)
        mal += 1
    mal += fallan()
    mal += agotan()
    if gasta():
        print("MAL una letra montada por sus instrucciones, tras una pagina que gasta muchas")
        mal += 1
    if gasta(b"BT /F 80 Tf 60 50 Td (LLL) Tj ET"):
        print("MAL una letra montada por sus instrucciones, tras una pagina en la que ya no se pudo montar")
        mal += 1
    for que in ("vistas", "ocultas", "en una letra", "fuentes", "fuentes y grupos", "fuentes y los mismos recursos"):
        if tras_en_linea(que):
            print(f"MAL una pagina tras otra que lo gasta todo: {que}")
            mal += 1
    sanea = re.search("_(asan|ub)", os.environ.get("EXE", ""))        # lo suyo tambien ocupa, y va mucho mas despacio
    for que, tope in (("recortes", 900), ("mascaras", 1600), ("recortes en un nivel", 6), ("algo que pinta", 6), ("relleno y trazo", 12),
                      ("una letra que se funde", 6), ("un patron que se funde", 6), ("un formulario con un patron que se funde", 6), ("texto", .4)):
        k = grupos_de_grupos(que)
        if tope > 100 and sanea and sanea[1] == "asan":
            tope += 800
        if k > tope:
            print(f"MAL un grupo de grupos con {que}: {k:.1f}, y no {tope}")
            mal += 1
    if not sanea:
        for que, tope in (("copias menudas", 4), ("que no se pueden", 6)):
            k = cuantas(grupos_de_grupos, que)
            if k > tope:
                print(f"MAL grupos de grupos, {que}: {k:.1f} s, y no {tope}")
                mal += 1
        if p.FIJA and grupos_de_grupos("un nucleo"):
            print("MAL grupos de grupos: con un solo nucleo sale otro dibujo")
            mal += 1
    k = cuantas(repetidas)
    if k > 2:
        print(f"MAL una letra cara y repetida, en una pagina sin instrucciones que gastar: {k:.1f} veces lo que una sola")
        mal += 1
    k = cuantas(teselas_jpx)
    if k > 1.5:
        print(f"MAL muchas teselas de una resolucion y 64 componentes: {k:.1f} veces lo que menos teselas de 33")
        mal += 1
    for lado, cuantos in ((3000, 64), (5000, 3)):
        k = cuantas(canales_jpx, lado, cuantos)
        if k > 1.35:
            print(f"MAL un JPEG 2000 de {cuantos} componentes y una tesela: {k:.1f} veces lo que en teselas de 250")
            mal += 1
    k = cuantas(jpx_hueco)
    if k > 12:
        print(f"MAL un JPEG 2000 con millones de vueltas y sin paquetes: {k:.1f} s")
        mal += 1
    k = cuantas(muchas_en_linea)
    if k > 2:
        print(f"MAL una imagen repetida entre muchas en linea: {k:.1f} veces lo que con menos")
        mal += 1
    for que, x in (("sin EI", (b"",)), ("sin filtro y sin EI", (b"", b"")), ("con el EI pegado", (b"EI",))):
        k = cuantas(sin_ei, *x)
        if k > 4:
            print(f"MAL miles de imagenes en linea {que}: {k:.1f} veces lo que bien escritas")
            mal += 1
    if huecos_jpx():
        print("MAL dos JPEG 2000 grandes y casi vacios")
        mal += 1
    k = cuantas(tramos_w)
    if k > 6:
        print(f"MAL un /W con tramos de punta a punta: {k:.1f} veces lo que con tramos cortos")
        mal += 1
    k = cuantas(tramos_cmap)
    if k > 3:
        print(f"MAL un CMap con tramos de punta a punta: {k:.1f} veces lo que con tramos cortos")
        mal += 1
    k = cuantas(asoman)
    if k > 6:
        print(f"MAL un patron que apenas asoma en muchas cajas: {k:.1f} veces lo que en una")
        mal += 1
    k = cuantas(en_circulo)
    if k > 6:
        print(f"MAL muchos grupos con recursos en circulo: {k:.1f} veces lo que uno")
        mal += 1
    k = cuantas(de_piezas)
    if k > 4:
        print(f"MAL letras Type3 de dos piezas en una pagina grande: {k:.1f} veces lo que en una pequena")
        mal += 1
    k = cuantas(sin_cerrar)
    if k > 40:
        print(f"MAL un grupo con muchos nombres de un objeto sin cerrar: {k:.1f} veces lo que con uno")
        mal += 1
    k = cuantas(tras_tope)
    if k > 2:
        print(f"MAL muchos sombreados que no fallan, detras de uno que gasta el tope: {k:.1f} veces lo que por separado")
        mal += 1
    k = cuantas(rayado)
    if k > 20:
        print(f"MAL un rayado fino con otro patron en sus recursos: {k:.1f} veces lo que sin el")
        mal += 1
    k = cuantas(trama)
    if k > 40:
        print(f"MAL una trama de muchos topos en celdas pequenas: {k:.1f} veces lo que con uno")
        mal += 1
    k = cuantas(recortes_rellenos)
    if k > 2:
        print(f"MAL miles de caminos que recortan y se rellenan: {k:.1f} veces lo que por separado")
        mal += 1
    k = cuantas(letras_fuera)
    if k > 40:
        print(f"MAL muchisimas letras translucidas fuera de la pagina: {k:.1f} veces lo que opacas")
        mal += 1
    k = cuantas(letras_de_piezas)
    if k > 40:
        print(f"MAL letras Type 3 translucidas de dos piezas: {k:.1f} veces lo que opacas")
        mal += 1
    k = cuantas(capas_marcadas)
    if k > 5:
        print(f"MAL muchas marcas de contenido opcional: {k:.1f} veces lo que sin marcas")
        mal += 1
    tope = 3
    for ve in (False, True):
        k = cociente_breve(capas_en_grupos, tope, ve)
        if k > tope:
            print(f"MAL muchos grupos de muchas capas{', con /VE' if ve else ''}: {k:.1f} veces lo que con pocas")
            mal += 1
    k = cuantas(muchos_patrones)
    if k > 5:
        print(f"MAL cien patrones en una pagina: {k:.1f} veces lo que sesenta")
        mal += 1
    k = cuantas(escaneo)
    if k > 3:
        print(f"MAL una imagen muy grande casi a su tamano: {k:.1f} veces lo que otra algo menor")
        mal += 1
    k = cuantas(apaisada)
    if k > 3:
        print(f"MAL una imagen muy grande, anchisima y baja: {k:.0f} niveles de lo que toca")
        mal += 1
    k = cuantas(rendida)
    if k > 1.35:
        print(f"MAL una funcion que no cabe en una tanda: {k:.2f} veces lo que otra que si")
        mal += 1
    for que, tope in (("barras", .95), ("cuadros", 35), ("bucle", 4)):
        k = cuantas(pequenas, que)
        if k > tope:
            print(f"MAL un sombreado, {que}: {k:.2f} veces lo que lo mismo sin el, o sin true")
            mal += 1
    print(f"propios: {len(casos) + 80} pruebas, {mal} mal")
    return mal


def main():
    ar = sys.argv[1:]
    if ar == ["propios"]:
        return propios()
    semilla = int(ar.pop(0)) if ar and ar[0].isdigit() else 1
    veces = int(ar.pop(0)) if ar and ar[0].isdigit() else 8
    temas = ar or list(TEMAS)
    from PIL import Image
    os.makedirs(SAL, exist_ok=True)
    casos = [(t, i, *hace(t, semilla, i)) for t in temas for i in range(veces)]
    with ThreadPoolExecutor(3) as ex:
        res = list(ex.map(lambda c: nuestro(c[2]), casos))
    mal = sabidos = 0
    for (t, i, f, etq, esp), (a, m) in zip(casos, res):
        try:
            j = juez(f)
        except Exception as e:  # noqa: BLE001
            print("SIN JUEZ", t, i, str(e)[:80], "| nosotros:", m or "dibuja")
            continue
        if a is None or a.shape != j.shape:
            print("MAL", t, i, "ENTERA", m or f"tamano {a.shape} y {j.shape}", etq)
            mal += 1
            continue
        for c, x in esp.items():
            x0, y0 = 10 + 200 * (c % 2), 10 + 200 * (c // 2)
            j[y0:y0 + 180, x0:x0 + 180] = np.round(x[::-1].repeat(2, 0).repeat(2, 1) * 255)
        ve = np.abs(bloques(a) - bloques(j)).max(2)
        h, w = ve.shape
        partes = []
        for c in range(4) if t != "cajas" else [0]:
            z = ve if t == "cajas" else ve[(c // 2) * h // 2:(c // 2 + 1) * h // 2, (c % 2) * w // 2:(c % 2 + 1) * w // 2]
            z = z > 32
            if t in IMAGENES:              # PDFium suaviza al ampliar: solo cuenta lo que ocupa mas de un bloque de ancho
                z = z[1:, 1:] & z[:-1, 1:] & z[1:, :-1] & z[:-1, :-1]
            k = z.mean()
            if k > UMBRAL:
                if c not in esp and any(re.search(x, t) and re.search(y, etq[c]) for x, y, _ in SABIDO):
                    sabidos += 1
                else:
                    partes.append((c, k, etq[c]))
        for c, k, e in partes:
            print("MAL", t, i, "celda", c, f"{100 * k:.0f} %", e)
            mal += 1
        if partes or os.environ.get("GUARDA"):
            x = np.concatenate([a, np.zeros((a.shape[0], 8, 3), int), j], 1).astype(np.uint8)
            Image.fromarray(x).save(f[:-4] + ".png")
    print(f"sencillos: {len(casos)} ficheros de {len(temas)} temas, semilla {semilla}: {mal} discrepancias; {sabidos} de PDFium, sabidas")
    return mal


if __name__ == "__main__":
    sys.exit(bool(main()))
