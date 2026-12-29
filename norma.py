"""Grupos de transparencia al azar contra las formulas de ISO 32000-2, 11.4: python norma.py [SEMILLA] [CUANTOS] [sin]
                                                                  python norma.py reduce SEMILLA... [sin]

Cada caso es una pagina con un arbol de cosas (rellenos, B, imagenes, patrones, formularios y grupos, aislados o no y knockout o
no) con opacidad, modo de fusion, mascara suave y /AIS sorteados. Todo cae justo en cuadros de 10 puntos, asi que la respuesta se
calcula aqui, cuadro a cuadro, con las formulas de 11.4.8 tal como estan escritas: sin dibujar nada ni mirar otro lector.
sin: sin ningun /K true. reduce: quita cosas de un caso que falla mientras siga fallando. EXE: otro lector. Los que fallan se quedan en salida/norma.
"""
import os
import random
import subprocess
import sys
import threading
import zlib
from concurrent.futures import ThreadPoolExecutor

import numpy as np

import pruebas as p

SAL = os.path.join(p.AQUI, "salida", "norma")
N = 20                           # cuadros por lado, de 10 puntos
LADO = 400
MODOS = ("Normal Multiply Screen Overlay Darken Lighten ColorDodge ColorBurn HardLight SoftLight Difference Exclusion "
         "Hue Saturation Color Luminosity").split()


# ------------------------------------------------------------------ las formulas
def lum(c):
    return c @ np.array([.3, .59, .11])


def ajusta(c):                   # ClipColor
    l, n, x = lum(c)[..., None], c.min(-1, keepdims=True), c.max(-1, keepdims=True)
    with np.errstate(all="ignore"):
        c = np.where(n < 0, l + (c - l) * l / (l - n), c)
        return np.where(x > 1, l + (c - l) * (1 - l) / (x - l), c)


def pon_lum(c, l):
    return ajusta(c + (l - lum(c))[..., None])


def sat(c):
    return c.max(-1) - c.min(-1)


def pon_sat(c, s):
    n, r = c.min(-1, keepdims=True), sat(c)[..., None]
    with np.errstate(all="ignore"):
        return np.where(r > 1e-12, (c - n) * s[..., None] / r, 0)


TURNO = threading.Lock()         # PASO es de todos: los casos se calculan de uno en uno
PASO = [0.0]                     # un pelo de mas en el fondo: donde cambie la respuesta (ColorBurn con el fondo en 1), no se mira


def funde(m, b, s):
    b = b + PASO[0]
    with np.errstate(all="ignore"):
        if m == "Multiply":
            return b * s
        if m == "Screen":
            return b + s - b * s
        if m == "Overlay":
            return funde("HardLight", s - PASO[0], b)
        if m == "Darken":
            return np.minimum(b, s)
        if m == "Lighten":
            return np.maximum(b, s)
        if m == "ColorDodge":
            return np.where(b <= 0, 0, np.where(b >= 1 - s, 1, b / (1 - s)))
        if m == "ColorBurn":
            return np.where(b >= 1, 1, np.where(1 - b >= s, 0, 1 - (1 - b) / s))
        if m == "HardLight":
            return np.where(s <= .5, b * 2 * s, b + (2 * s - 1) - b * (2 * s - 1))
        if m == "SoftLight":
            d = np.where(b <= .25, ((16 * b - 12) * b + 4) * b, np.sqrt(np.maximum(b, 0)))
            return np.where(s <= .5, b - (1 - 2 * s) * b * (1 - b), b + (2 * s - 1) * (d - b))
        if m == "Difference":
            return np.abs(b - s)
        if m == "Exclusion":
            return b + s - 2 * b * s
        if m == "Hue":
            return pon_lum(pon_sat(s, sat(b)), lum(b))
        if m == "Saturation":
            return pon_lum(pon_sat(b, sat(s)), lum(b))
        if m == "Color":
            return pon_lum(s, lum(b))
        if m == "Luminosity":
            return pon_lum(b, lum(s))
    return s


def une(a, b):
    return a + b - a * b


def compone(cosas, c0, a0, aislado, ko):
    """11.4.8: color, forma y opacidad de un grupo sobre el fondo c0, a0."""
    if aislado:
        a0 = np.zeros_like(a0)
    c, a, fg, ag = c0, a0, np.zeros_like(a0), np.zeros_like(a0)
    for x in cosas:
        cb, ab, agb = (c0, a0, 0) if ko else (c, a, ag)
        cs, fj, aj = x["da"](cb, ab)
        fs, as_ = fj, aj
        for v in (x["ca"], x["mascara"]):
            as_ = as_ * v
            if x["ais"]:
                fs = fs * v
        fg = une(fg, fs)
        ag = (1 - fs) * ag + (fs - as_) * agb + as_
        an = une(a0, ag)
        k = lambda v: v[..., None]
        n = k((1 - fs) * a) * c + k((fs - as_) * ab) * cb + k(as_) * (k(1 - ab) * cs + k(ab) * funde(x["bm"], cb, cs))
        with np.errstate(all="ignore"):
            c = np.where(k(an) > 0, n / k(an), 0)
        a = an
    with np.errstate(all="ignore"):
        r = np.where(ag[..., None] > 0, c + (c - c0) * (a0 / ag - a0)[..., None], 0)
    return r, fg, ag


# ------------------------------------------------------------------ los casos
class Caso:
    def __init__(self, semilla, con_ko=True, hondo=4, quita=()):
        self.r, self.objs, self.con_ko, self.hondo = random.Random(semilla), [b""] * 3, con_ko, hondo
        self.ko = self.dentro = self.num = 0
        self.quita = quita
        cosas = [self.lisa(caja=(0, 0, 20, 14))] + [self.cosa(0) for _ in range(self.r.randint(2, 4))]
        rec, cont = self.escribe(cosas)
        self.cosas = cosas
        self.objs[0] = b"<</Type/Catalog/Pages 2 0 R>>"
        self.objs[1] = b"<</Type/Pages/Kids[3 0 R]/Count 1>>"
        self.objs[2] = b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]/Resources%s/Contents %s>>" % (rec, self.flujo(b"", cont))
        r = []
        for PASO[0] in (1e-5, -1e-5, 0.0):
            c, _, a = compone(cosas, np.zeros((N, N, 3)), np.zeros((N, N)), True, False)
            r.append(np.clip(c * a[..., None] + 1 - a[..., None], 0, 1)[::-1] * 255)
        self.debe = r[2]
        self.vale = np.ptp(r, 0).max(-1) < 1

    def obj(self, x):
        self.objs.append(x)
        return b"%d 0 R" % len(self.objs)

    def flujo(self, dic, datos):
        z = zlib.compress(datos)
        return self.obj(b"<<%s/Filter/FlateDecode/Length %d>>stream\n%s\nendstream" % (dic, len(z), z))

    def pdf(self):
        o, sitio = b"%PDF-2.0\n", []
        for i, x in enumerate(self.objs):
            sitio.append(len(o))
            o += b"%d 0 obj\n%s\nendobj\n" % (i + 1, x)
        n = len(sitio) + 1
        return (o + b"xref\n0 %d\n0000000000 65535 f \n" % n + b"".join(b"%010d 00000 n \n" % s for s in sitio)
                + b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % (n, len(o)))

    def caja(self, t=N):
        r = self.r
        x, y = r.randrange(t - 1), r.randrange(t - 1)
        return x, y, r.randint(x + 1, t) - x, r.randint(y + 1, t) - y

    @staticmethod
    def zona(c, t=N):
        z = np.zeros((t, t))
        z[c[1]:c[1] + c[3], c[0]:c[0] + c[2]] = 1
        return z

    @staticmethod
    def re(c):
        return b"%d %d %d %d re " % tuple(10 * v for v in c)

    def color(self):
        return [self.r.choice((0, 1, self.r.randint(1, 99) / 100, self.r.randint(1, 99) / 100)) for _ in range(3)]

    def estado(self, x, normal=False):
        r = self.r
        self.num += 1
        x.update(num=self.num, ca=1.0, bm="Normal", mascara=np.ones((N, N)), ais=False, gs=b"")
        if normal:
            return x
        if r.random() < .5:
            x["ca"] = r.choice((0, .25, .5, .8, r.random()))
        if r.random() < .4:
            x["bm"] = r.choice(MODOS)
        sm = b""
        if r.random() < .15 and not self.dentro:
            c, v = self.caja(), r.randint(1, 10) / 10
            x["mascara"] = self.zona(c) * v
            g = self.flujo(b"/Type/XObject/Subtype/Form/BBox[0 0 200 200]/Group<</S/Transparency/CS/DeviceGray>>", b"%g g %sf" % (v, self.re(c)))
            sm = b"/SMask<</S/Luminosity/G %s>>" % g
        x["ais"] = r.random() < .12
        sm += b"/AIS " + str(x["ais"]).lower().encode()
        x["gs"] = b"/ca %.6f/CA %.6f/BM/%s%s" % (x["ca"], x["ca"], x["bm"].encode(), sm)
        x["ca"] = round(x["ca"], 6)
        return x

    def lisa(self, caja=None, t=N):
        c, col = caja or self.caja(t), self.color()
        z = self.zona(c, t)
        x = dict(que="relleno", pinta=lambda rec: b"%g %g %g rg %sf" % (*col, self.re(c)),
                 da=lambda cb, ab: (np.zeros((t, t, 3)) + col, z, z))
        return self.estado(x, caja is not None)

    def imagen(self):
        c, col, r = self.caja(), self.color(), self.r
        z, op = self.zona(c), 1
        cual = r.choice(("SMask", "Mask", "estampar"))
        col = [round(255 * v) / 255 for v in col]
        gris = b"/Type/XObject/Subtype/Image/Width 1/Height 1/BitsPerComponent 8/ColorSpace/Device"
        media = z.copy()                     # la /Mask y la de estampar, solo la mitad de la izquierda
        c = (c[0], c[1], max(2, c[2] // 2 * 2), c[3])
        if c[0] + c[2] > N:
            c = (N - c[2], *c[1:])
        z = self.zona(c)
        media = self.zona((c[0], c[1], c[2] // 2, c[3]))
        est = b"/Type/XObject/Subtype/Image/ImageMask true/Width 2/Height 1/BitsPerComponent 1"
        if cual == "estampar":
            im, z = self.flujo(est, b"\x40"), media
        else:
            if cual == "SMask":
                op = r.randint(0, 255) / 255
                mas = b"/SMask " + self.flujo(gris + b"Gray", bytes([round(op * 255)]))
            else:
                mas, z = b"/Mask " + self.flujo(est, b"\x40"), media
            im = self.flujo(gris + b"RGB" + mas, bytes(round(v * 255) for v in col))
        x = self.estado(dict(que="imagen con " + cual))
        # la /SMask de la imagen quita la del estado, y con /AIS tambien es forma
        if cual == "SMask":
            x["mascara"] = np.ones((N, N))
        x["da"] = lambda cb, ab: (np.zeros((N, N, 3)) + col, z * (op if x["ais"] else 1), z * op)
        x["pinta"] = lambda rec: b"%.6f %.6f %.6f rg %d 0 0 %d %d %d cm %s Do" % (*col, 10 * c[2], 10 * c[3], 10 * c[0], 10 * c[1], self.nombra(rec, b"XObject", im))
        return x

    def ambos(self):                         # relleno y trazo: un grupo knockout no aislado (11.7.4.4)
        r = self.r
        x0, y0 = r.randint(1, 10), r.randint(1, 10)
        c = (x0, y0, r.randint(3, N - 1 - x0), r.randint(3, N - 1 - y0))
        cr, ct = self.color(), self.color()
        ar, at = r.choice((1, .5, .3)), r.choice((1, .6, .2))
        fuera, hueco = self.zona((c[0] - 1, c[1] - 1, c[2] + 2, c[3] + 2)), self.zona((c[0] + 1, c[1] + 1, c[2] - 2, c[3] - 2))
        x = self.estado(dict(que="relleno y trazo"))
        x["ca"] = 1                          # /ca y /CA son cosa de dentro, y ahi siempre opacidad; la mascara, del conjunto
        sm = x["gs"][x["gs"].index(b"/SMask" if b"/SMask" in x["gs"] else b"/AIS"):]
        x["gs"] = b"/ca %g/CA %g/BM/%s%s" % (ar, at, x["bm"].encode(), sm)
        uno = np.ones((N, N))
        par = [dict(da=lambda cb, ab, k=k, z=z: (np.zeros((N, N, 3)) + k, z, z), ca=a, mascara=uno, ais=False, bm="Normal")
               for k, z, a in ((cr, self.zona(c), ar), (ct, fuera - hueco, at))]
        x["da"] = lambda cb, ab: compone(par, cb, ab, False, True)
        x["pinta"] = lambda rec: b"20 w %g %g %g rg %g %g %g RG %sB" % (*cr, *ct, self.re(c))
        return x

    def grupo(self, hondo):
        r = self.r
        aisl, ko = r.random() < .4, self.con_ko and r.random() < .55
        self.ko += ko
        cosas = [self.cosa(hondo + 1) for _ in range(r.randint(1, 4))]
        rec, cont = self.escribe(cosas)
        f = self.flujo(b"/Type/XObject/Subtype/Form/BBox[0 0 200 200]/Group<</S/Transparency/I %s/K %s>>/Resources%s"
                       % (b"true" if aisl else b"false", b"true" if ko else b"false", rec), cont)
        x = dict(que="grupo" + " aislado" * aisl + " knockout" * ko, cosas=cosas, da=lambda cb, ab: compone(cosas, cb, ab, aisl, ko),
                 pinta=lambda rec: self.nombra(rec, b"XObject", f) + b" Do")
        return self.estado(x)

    def patron(self):                        # la celda, un grupo no aislado y sin knockout (11.6.7)
        r, t = self.r, r_t(self.r)
        self.dentro += 1
        cosas = [self.lisa(t=t) for _ in range(r.randint(1, 3))]
        if t < 10 and any(x["bm"] != "Normal" for x in cosas):
            t = 10                           # las celdas pequenas van por su media, sin mirar lo que hay debajo: no es lo que se prueba
            cosas = [self.lisa(t=t) for _ in range(2)]
        self.dentro -= 1
        for x in cosas:
            x["mascara"] = np.ones((N, N))
            v = x["da"](None, None)
            rep = [np.tile(u, (N // t, N // t) + (1,) * (u.ndim - 2)) for u in v]
            x["da"] = lambda cb, ab, rep=rep: rep
        rec, cont = self.escribe(cosas)
        q = self.flujo(b"/PatternType 1/PaintType 1/TilingType 1/BBox[0 0 %d %d]/XStep %d/YStep %d/Resources%s" % (*(t * 10,) * 4, rec), cont)
        c = self.caja()
        z = self.zona(c)

        def da(cb, ab):
            k, f, a = compone(cosas, cb, ab, False, False)
            return k, f * z, a * z
        return self.estado(dict(que="patron", cosas=cosas, da=da, pinta=lambda rec: b"/Pattern cs %s scn %sf" % (self.nombra(rec, b"Pattern", q), self.re(c))))

    def suelto(self, hondo):                 # un formulario sin /Group: sus cosas son del grupo de fuera
        cosas = [self.cosa(hondo + 1) for _ in range(self.r.randint(1, 3))]
        rec, cont = self.escribe(cosas)
        f = self.flujo(b"/Type/XObject/Subtype/Form/BBox[0 0 200 200]/Resources" + rec, cont)
        return dict(que="formulario", suelto=cosas, cosas=cosas, gs=b"", pinta=lambda rec: self.nombra(rec, b"XObject", f) + b" Do")

    def cosa(self, hondo):
        v = self.r.random()
        if hondo < self.hondo and v < .5 - .08 * hondo:
            return self.grupo(hondo)
        if hondo < self.hondo and v < .58 - .08 * hondo:
            return self.suelto(hondo)
        return self.imagen() if v > .92 else self.ambos() if v > .85 else self.patron() if v > .79 else self.lisa()

    def nombra(self, rec, cat, v):
        d = rec.setdefault(cat, {})
        return d.setdefault(v, b"/%s%d" % (cat[:1], len(d)))

    def escribe(self, cosas):
        rec, o = {}, []
        cosas[:] = [x for x in cosas if x.get("num") not in self.quita]
        for x in cosas:
            g = self.nombra(rec, b"ExtGState", b"<<%s>>" % x["gs"]) + b" gs " if x["gs"] else b""
            o.append(b"q " + g + x["pinta"](rec) + b" Q")
        cosas[:] = [y for x in cosas for y in (x["suelto"] if "suelto" in x else [x])]
        return b"<<" + b"".join(b"/%s<<%s>>" % (c, b"".join(b"%s %s" % (n, v) for v, n in d.items())) for c, d in rec.items()) + b">>", b"\n".join(o)


def r_t(r):
    return r.choice((2, 4, 5, 10))


def cuenta(cosas, h=0):
    return "\n".join(" " * h + f"{x['que']} ca {x['ca']:.3g} {x['bm']}{' mascara' * int(x['mascara'].min() < 1)}{' ais' * x['ais']}"
                     + ("\n" + cuenta(x["cosas"], h + 2) if "cosas" in x else "") for x in cosas)


def mira(exe, semilla, con_ko, quita=()):
    with TURNO:
        c = Caso(semilla, con_ko, quita=quita)
    f = os.path.join(SAL, f"{'n' if con_ko else 's'}{semilla}.pdf")
    with open(f, "wb") as h:
        h.write(c.pdf())
    pre = f[:-4] + "_" + str(os.getpid())
    s = pre + "_p1.ppm"
    e = subprocess.run([exe, f, str(LADO), pre, "1"], capture_output=True, timeout=60)
    if not os.path.exists(s):
        return semilla, c, 999, e.stderr.decode(errors="replace")[-200:]
    a = p.ppm(s).astype(float)
    os.remove(s)
    m = LADO // N
    dif = np.abs(a[m // 2::m, m // 2::m] - c.debe).max(-1)[c.vale].max(initial=0)
    if dif <= 1.6:
        os.remove(f)
    return semilla, c, dif, ""


def reduce(exe, semilla, con_ko):            # quita cosas mientras siga fallando
    quita, n = set(), Caso(semilla, con_ko).num
    otra = True
    while otra:
        otra = False
        for i in range(n, 0, -1):
            if i not in quita and mira(exe, semilla, con_ko, quita | {i})[2] > 1.6:
                quita.add(i)
                otra = True
    _, c, dif, _ = mira(exe, semilla, con_ko, quita)
    print(f"{semilla}: {dif:.0f} niveles\n{cuenta(c.cosas, 4)}")
    return c


def main():
    ar = [x for x in sys.argv[1:] if x != "sin"]
    con_ko = "sin" not in sys.argv
    exe = os.environ.get("EXE") or p.EXE
    os.makedirs(SAL, exist_ok=True)
    if ar and ar[0] == "reduce":
        for x in ar[1:]:
            reduce(exe, int(x), con_ko)
        return 0
    ini, n = int(ar[0]) if ar else 1, int(ar[1]) if len(ar) > 1 else 300
    with ThreadPoolExecutor(4) as ex:
        res = list(ex.map(lambda i: mira(exe, i, con_ko), range(ini, ini + n)))
    mal = [r for r in res if r[2] > 1.6]
    print(f"norma: {n} casos, {sum(r[1].ko > 0 for r in res)} con knockout, {len(mal)} mal; el peor de los buenos, a {max([r[2] for r in res if r[2] <= 1.6] or [0]):.2f} niveles")
    for r in sorted(mal, key=lambda r: len(r[1].objs))[:int(os.environ.get('VER', 5))]:
        print(f"MAL {r[0]}: {r[2]:.0f} niveles {r[3]}\n{cuenta(r[1].cosas, 4)}")
    return len(mal)


if __name__ == "__main__":
    sys.exit(min(main(), 1))
