"""Lo que otros lectores dibujan mal, segun LECTORES.md e HISTORIAL.md de la arena: python ajenos.py [parte del nombre...]

Cada caso es una pagina de 200 x 200 puntos y se mira de dos maneras: contra la misma pagina escrita de otra forma que no
pasa por lo que se prueba ("igual"), o contra PDFium. Bloques de 8 x 8 a 600 px que se apartan mas de 24 niveles; tope: que parte se perdona.
Los dibujos, en salida/ajenos. EXE: otro lector. Necesita pypdfium2 y Pillow, y ARENA como en pruebas.py.
"""
import math
import os
import random
import subprocess
import sys
import zlib

import numpy as np

import pruebas as p

SAL = os.path.join(p.AQUI, "salida", "ajenos")
LADO = 600
CASOS = []


def pdf(cont, rec="", objs=None, pag="", flate=True, trozos=None):
    """cont: el contenido, o una lista de streams. objs: {n >= 10: texto, o (diccionario, datos)}"""
    partes = cont if isinstance(cont, list) else [cont]
    o = {1: "<</Type/Catalog/Pages 2 0 R>>", 2: "<</Type/Pages/Kids[3 0 R]/Count 1>>",
         4: "<</Type/Font/Subtype/Type1/BaseFont/Helvetica/Encoding/WinAnsiEncoding>>", **(objs or {})}
    base = max(o) + 1
    rec += "" if "/Font" in rec else "/Font<</F 4 0 R>>"
    o[3] = f"<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]{pag}/Resources<<{rec}>>/Contents[" + " ".join(
        f"{base + i} 0 R" for i in range(len(partes))) + "]>>"
    for i, c in enumerate(partes):
        o[base + i] = ("", c)
    s, pos = bytearray(b"%PDF-1.7\n"), {}
    for n, v in sorted(o.items()):
        pos[n] = len(s)
        if isinstance(v, tuple):
            d, c = v
            c = c if isinstance(c, bytes) else c.encode("latin1")
            if "/Filter" not in d and flate:
                d, c = d + "/Filter/FlateDecode", zlib.compress(c)
            v = f"<<{d}/Length {len(c)}>>stream\n".encode("latin1") + c + b"\nendstream"
        else:
            v = v.encode("latin1")
        s += b"%d 0 obj\n" % n + v + b"\nendobj\n"
    x, m = len(s), max(o)
    s += b"xref\n0 %d\n0000000000 65535 f \n" % (m + 1) + b"".join(b"%010d 00000 n \n" % pos.get(i, 0) for i in range(1, m + 1))
    return bytes(s) + b"trailer<</Size %d/Root 1 0 R>>\nstartxref\n%d\n%%%%EOF" % (m + 1, x)


def caso(nombre, d, igual=None, tope=0.01, nota=""):
    CASOS.append((nombre, d, igual, tope, nota))


def azar(s):
    return random.Random(s)


def forma(caja, mas=""):
    return f"/Type/XObject/Subtype/Form/BBox[{caja}]{mas}"


def baldosa(caja, dx, dy, mas="", tipo=1):
    return f"/PatternType 1/PaintType {tipo}/TilingType 1/BBox[{caja}]/XStep {dx}/YStep {dy}{mas or '/Resources<<>>'}"


FONDO = ".9 .85 .3 rg 0 0 200 200 re f "
TODA = "0 0 200 200 re f "


# ------------------------------------------------------------------ mezcla
for nom, bm, mal in (("BM lista Normal Multiply", "[/Normal/Multiply]", "/Normal"), ("BM lista rara y Multiply", "[/NoExiste/Multiply]", "/Multiply"),
                     ("BM lista Screen", "[/Screen]", "/Screen")):
    caso(nom, pdf(FONDO + "/G gs .2 .5 .9 rg 40 40 120 120 re f", f"/ExtGState<</G<</BM{bm}>>>>"),
         pdf(FONDO + "/G gs .2 .5 .9 rg 40 40 120 120 re f", f"/ExtGState<</G<</BM{mal}>>>>"))
mascara = {10: (forma("0 0 200 200", "/Group<</S/Transparency/CS/DeviceGray>>/Resources<</Shading<</S<</ShadingType 2/ColorSpace/DeviceGray/Coords[0 0 200 0]"
                      "/Function<</FunctionType 2/Domain[0 1]/C0[0]/C1[1]/N 1>>>>>>>>"), "/S sh")}
SM = "/SMask<</S/Luminosity/G 10 0 R>>"
for a in ("/BM/Multiply" + SM + "/ca .8", "/ca .8" + SM + "/BM/Multiply"):
    caso("orden de claves " + a[:6], pdf(FONDO + "/G gs .2 .5 .9 rg " + TODA, f"/ExtGState<</G<<{a}>>>>", mascara),
         pdf(FONDO + "/B gs /A gs .2 .5 .9 rg " + TODA, f"/ExtGState<</A<</ca .8/BM/Multiply>>/B<<{SM}>>>>", mascara))
caso("misma linea dos veces a medias", pdf("/G gs 0 G 20 w 20 100 m 180 100 l S 20 100 m 180 100 l S", "/ExtGState<</G<</CA .5>>>>"),
     pdf(".25 g 20 90 160 20 re f"))
caso("bajo una mascara, dos del mismo color", pdf("/G gs /A gs 0 0 1 rg 20 20 120 120 re f 60 60 120 120 re f", f"/ExtGState<</G<<{SM}>>/A<</ca .5>>>>", mascara))
caso("dos textos iguales con alfa", pdf("/A gs 0 0 1 rg " + "BT /F 90 Tf 20 60 Td (Aa) Tj ET " * 2, "/ExtGState<</A<</ca .5>>>>"),
     pdf("/A gs 0 0 1 rg BT /F 90 Tf 20 60 Td (Aa) Tj ET", "/ExtGState<</A<</ca .75>>>>"))
motas = "1 J 1 j 1 w " + "".join(f"{x} {y} m {x} {y} l S " for y in range(20, 180, 4) for x in range(20, 180, 4))
caso("motas repetidas en su sitio", pdf(".7 .2 .1 RG " + motas * 3), pdf(".7 .2 .1 RG " + motas))
menudas = "/A gs 1 J 1 j .1 w " + "".join(f"{x / 4:.2f} {y / 4:.2f} m {x / 4:.2f} {y / 4:.2f} l " for y in range(80, 700, 1) for x in range(80, 700, 3)) + "S"
caso("motas menudas", pdf(".7 .2 .1 RG " + menudas, "/ExtGState<</A<</CA 1>>>>"))
for n in (30, 9000):
    r = azar(n)
    pts = [(100 + (60 + 25 * math.sin(i * 7 * math.tau / n)) * math.cos(i * math.tau / n), 100 + (60 + 25 * math.sin(i * 7 * math.tau / n)) * math.sin(i * math.tau / n)) for i in range(n * 4)]
    cam = " ".join(f"{x:.4f} {y:.4f} {'l' if i else 'm'}" for i, (x, y) in enumerate(pts[:n])) + " h "
    caso(f"B con CA y ca, {n} puntos", pdf(FONDO + "/A gs .1 .3 .8 rg .8 .1 .1 RG 16 w 1 j " + cam + "B", "/ExtGState<</A<</ca .5/CA .5>>>>"), tope=0.02)
caso("fusion dentro de un Form sin grupo", pdf(FONDO + "/X Do", "/XObject<</X 10 0 R>>", {10: (forma("0 0 200 200", "/Resources<</ExtGState<</G<</BM/Multiply>>>>>>"), "/G gs 0 .8 .8 rg 30 30 140 140 re f")}),
     pdf(FONDO + "/G gs 0 .8 .8 rg 30 30 140 140 re f", "/ExtGState<</G<</BM/Multiply>>>>"))

# ------------------------------------------------------------------ Forms repetidos
for n in (24, 63, 66, 130, 520, 2100, 21000):
    lado = math.ceil(math.sqrt(n))
    q = 190 / lado
    for nom, dentro, dic in (("simple", "1 0 0 rg 0 0 10 10 re f 0 0 1 rg 5 5 m 25 5 l 5 25 l f", ""),
                             ("Multiply", "/G gs 1 0 0 rg 0 0 6 6 re f 0 1 1 rg 3 3 6 6 re f", ""),
                             ("alfa y grupo", "/A gs 1 0 0 rg 0 0 6 6 re f 0 0 1 rg 3 3 6 6 re f", "/Group<</S/Transparency>>"),
                             ("aislado", "/G gs 1 0 0 rg 0 0 6 6 re f 0 1 1 rg 3 3 6 6 re f", "/Group<</S/Transparency/I true>>"),
                             ("tinta", "/S sh", ""), ("0 w", "0 w 1 1 m 9 9 l S 1 9 m 9 1 l S", "/Group<</S/Transparency>>"), ("color de fuera", "1 1 8 8 re f", "")):
        rec = ("/Resources<</ExtGState<</G<</BM/Multiply>>/A<</ca .5>>>>/Shading<</S<</ShadingType 2/ColorSpace[/Separation/T/DeviceRGB<</FunctionType 2/Domain[0 1]"
               "/C0[1 1 1]/C1[.1 .6 .2]/N 1>>]/Coords[0 0 10 0]/Function<</FunctionType 2/Domain[0 1]/C0[0]/C1[1]/N 1>>>>>>>>")
        sitios = [(5 + (i % lado) * q, 5 + (i // lado) * q) for i in range(n)]
        usa = "".join(f"q {q / 10:.5f} 0 0 {q / 10:.5f} {x:.4f} {y:.4f} cm {i % 7 / 7:.2f} .3 .5 rg /X Do Q\n" for i, (x, y) in enumerate(sitios))
        if n > 3000 and nom not in ("simple", "Multiply"):
            continue
        suelto = "".join(f"q {q / 10:.5f} 0 0 {q / 10:.5f} {x:.4f} {y:.4f} cm {i % 7 / 7:.2f} .3 .5 rg 0 0 10 10 re W n {dentro} Q\n" for i, (x, y) in enumerate(sitios))
        caso(f"{n} Forms, {nom}", pdf(FONDO + usa, "/XObject<</X 10 0 R>>", {10: (forma("0 0 10 10", dic + rec), dentro)}),
             pdf(FONDO + suelto, rec[12:-2]) if nom in ("simple", "Multiply", "tinta", "color de fuera", "0 w") else None, tope=0.03 if nom != "0 w" else 0.1)
caso("cientos de Forms con la caja de la pagina", pdf("".join(f"q {i % 10 / 10:.1f} .4 {i % 7 / 7:.2f} rg 1 0 0 1 {i % 20 * 10} {i // 20 * 8} cm /X Do Q\n" for i in range(500)),
     "/XObject<</X 10 0 R>>", {10: (forma("0 0 200 200"), "0 0 9 7 re f")}))

# ------------------------------------------------------------------ cajas y recortes
r = azar(5)
for n in (300, 5000, 40000):
    e = math.sqrt(30000 / n)
    cajas = "".join(f"{r.uniform(10, 180):.3f} {r.uniform(10, 180):.3f} {r.uniform(.3, 1) * e:.3f} {r.uniform(.3, 1) * e:.3f} re " for _ in range(n))
    caso(f"{n} cajas con alfa", pdf(FONDO + "/A gs .1 .2 .7 rg " + cajas + "f", "/ExtGState<</A<</ca .5>>>>"), tope=0.02)
    caso(f"{n} cajas f*", pdf(FONDO + ".1 .2 .7 rg " + cajas + "f*"), tope=0.02)
    caso(f"{n} cajas con trazo redondo", pdf(FONDO + f"/A gs .7 .2 .1 RG {e / 5:.3f} w 1 j " + cajas + "S", "/ExtGState<</A<</CA .5>>>>"), tope=0.02)
    caso(f"{n} cajas en Difference", pdf(FONDO + "/A gs .1 .2 .7 rg " + cajas + "f", "/ExtGState<</A<</BM/Difference>>>>"), tope=0.02)
rejilla = "".join(f"{x} {y} {2 if (x + y) % 4 else -2} 2 re " for x in range(20, 180, 2) for y in range(20, 180, 2))
caso("rejilla de cajas de sentidos alternos", pdf(".1 .5 .2 rg " + rejilla + "f"), tope=0.02)
cade = "q " + "".join(f"q {10 + i} {10 + i} {180 - 2 * i} {180 - 2 * i} re W n {i / 40:.2f} .5 .2 rg {TODA}" for i in range(40))
grad = "/Shading<</S<</ShadingType 2/ColorSpace/DeviceRGB/Coords[0 0 200 0]/Function<</FunctionType 2/Domain[0 1]/C0[1 0 0]/C1[0 0 1]/N 1>>>>>>"
caso("recortes encadenados y un degradado", pdf(cade + "/S sh " + "Q " * 41 + "/S sh 0 g 0 0 100 200 re f", grad), pdf("/S sh 0 g 0 0 100 200 re f", grad))
caso("recortes encadenados y un degradado dentro", pdf(cade + "/S sh " + "Q " * 41, grad))
caso("recorte que se cierra y lo de detras", pdf("".join(f"q {20 + 4 * i} 20 3 160 re W n {i / 40:.2f} .3 .3 rg {TODA}Q " for i in range(40)) + "0 0 1 rg 0 0 10 200 re f"),
     pdf("".join(f"{i / 40:.2f} .3 .3 rg {20 + 4 * i} 20 3 160 re f " for i in range(40)) + "0 0 1 rg 0 0 10 200 re f"))
caso("triangulo recortado por un cuadrado", pdf("20 20 160 160 re W n 1 0 0 rg 20 20 m 180 20 l 20 180 l f"), pdf("1 0 0 rg 20 20 m 180 20 l 20 180 l f"))
caso("triangulo de recorte", pdf("20 20 m 180 20 l 20 180 l h W n 1 0 0 rg " + TODA), pdf("1 0 0 rg 20 20 m 180 20 l 20 180 l f"))
estrella = " ".join(f"{100 + 80 * math.sin(i * 4 * math.pi / 5):.3f} {100 + 80 * math.cos(i * 4 * math.pi / 5):.3f} {'l' if i else 'm'}" for i in range(5)) + " h "
for cir in ("100 10 m 150 10 190 50 190 100 c 190 150 150 190 100 190 c 50 190 10 150 10 100 c 10 50 50 10 100 10 c h ", "15 15 170 170 re "):
    caso("estrella f* en un recorte " + cir[:3], pdf(cir + "W n 1 0 0 rg " + estrella + "f*"))
    caso("recorte W* en estrella " + cir[:3], pdf(cir + "W n " + estrella + "W* n 1 0 0 rg " + TODA))
caso("recorte de texto y un degradado", pdf("BT 7 Tr /F 120 Tf 5 60 Td (AB) Tj ET /S sh", grad), tope=0.02)
# la norma no lo deja; todos usan la ultima matriz para todo el camino
caso("cm a mitad del camino", pdf("1 0 0 rg 20 20 m 2 0 0 2 0 0 cm 90 10 l 1 0 0 1 -20 0 cm 110 90 l 30 90 l f"), pdf("1 0 0 rg 0 40 m 140 20 l 180 180 l 20 180 l f"))
caso("paralelogramo con cm enorme", pdf("1 0 0 rg 200000 0 0 200000 0 0 cm .0001 .0001 m .0007 .0002 l .0009 .0009 l .0003 .0008 l f"), pdf("1 0 0 rg 20 20 m 140 40 l 180 180 l 60 160 l f"))
r = azar(8)
rects = "".join(f"{r.uniform(10, 185):.3f} {r.uniform(10, 185):.3f} {r.uniform(3, 9):.2f} .03 re " for _ in range(20000))
caso("tiras finas en un camino", pdf(".1 .1 .5 rg " + rects + "f"), tope=0.02)
agujas = "".join(f"10 {y} m 190 {y + .4 + i * .01:.3f} l 190 {y + .1:.3f} l h " for y in range(20, 180, 5) for i in range(40))
caso("agujas casi horizontales", pdf("0 g " + agujas + "f"), tope=0.03)

# ------------------------------------------------------------------ trazos
for m, nom in (("3 0 0 .5 0 0", "anisotropa"), ("1 .3 1.2 1 -60 -20", "inclinada")):
    caso(f"trazo {nom}", pdf(f"{m} cm 0 .3 .7 RG 8 w 20 60 m 50 90 l 55 160 l S"), tope=0.02)
    caso(f"guiones {nom}", pdf(f"{m} cm 0 .3 .7 RG 6 w [9 5] 0 d 20 60 m 50 90 l 55 160 l S"), tope=0.02)
    caso(f"puntos {nom}", pdf(f"{m} cm 0 .3 .7 RG 12 w 1 J 25 70 m 25 70 l S 50 130 m 50 130 l S"), tope=0.02)
    caso(f"cajas {nom}", pdf(f"{m} cm 0 .3 .7 RG 3 w " + "".join(f"{x} {y} 5 12 re S " for x in range(10, 60, 9) for y in range(20, 190, 20))), tope=0.02)
    ond = " ".join(f"{10 + i * .009:.4f} {100 + 60 * math.sin(i / 300):.4f} {'l' if i else 'm'}" for i in range(6000))
    caso(f"trazo de 6000 puntos {nom}", pdf(f"{m} cm 0 .3 .7 RG 5 w {ond} S"), tope=0.02)
caso("puntos de guion sin longitud", pdf("0 .4 .2 RG 10 w 1 J [0 25] 0 d 20 100 m 180 100 l S 20 40 m 30 40 l S"),
     pdf("0 .4 .2 RG 10 w 1 J " + "".join(f"{20 + 25 * i} 100 m {20 + 25 * i} 100 l S " for i in range(7)) + "20 40 m 20 40 l S"))
caso("guion que acaba lejisimos", pdf("0 .4 .2 RG 10 w [120 10] 0 d 10 100 m 10000 100 l S 10 50 m 190 90000 l S"),
     pdf("0 .4 .2 RG 10 w 10 100 m 130 100 l S 140 100 m 260 100 l S [120 10] 0 d 10 50 m 190 90000 l S"))
caso("fase de cada subcamino", pdf("0 g 1 w [6 5] 3 d " + "".join(f"{10 + i % 9 * 20} {5 + i * .19:.2f} m {28 + i % 9 * 20} {5 + i * .19:.2f} l " for i in range(1000)) + "S"),
     pdf("0 g 1 w [6 5] 3 d " + "".join(f"{10 + i % 9 * 20} {5 + i * .19:.2f} m {28 + i % 9 * 20} {5 + i * .19:.2f} l S " for i in range(1000))))
caso("guiones impares", pdf("0 g 8 w [10] 0 d 10 50 m 190 50 l S [12 4 7] 5 d 10 100 m 190 100 l S [10 5 3] 20 d 10 150 m 190 150 l S"),
     pdf("0 g 8 w [10 10] 0 d 10 50 m 190 50 l S [12 4 7 12 4 7] 5 d 10 100 m 190 100 l S [10 5 3 10 5 3] 2 d [5 3 10 5 3 10] 10 d 10 150 m 190 150 l S".replace("[10 5 3 10 5 3] 2 d [5 3 10 5 3 10] 10 d", "[10 5 3 10 5 3] 20 d")))
caso("microguiones impares", pdf("0 g 60 w [.02] 0 d 10 100 m 190 100 l S"), pdf(".5 g 10 70 180 60 re f"))
for rem, nom in ((0, "a tope"), (1, "redondos")):
    ps = "".join(f"{20 + i % 40 * 4} {20 + i // 40 * 4} m {20 + i % 40 * 4} {20 + i // 40 * 4} l " for i in range(1600))
    caso(f"puntos {nom} con union redonda", pdf(f"0 g 3 w {rem} J 1 j " + ps + "S"),
         pdf("1 g 0 0 1 1 re f" if rem == 0 else "0 g 3 w 1 J " + ps.replace("l ", "l S ")))
caso("cerrada de dos puntos, union redonda", pdf("0 g 30 w 1 j 50 100 m 150 100 l h S"), pdf("0 g 30 w 1 J 50 100 m 150 100 l S"))
caso("bisel muy ancho", pdf("0 g 90 w 2 j 60 60 m 140 60 l 100 120 l h S"), tope=0.03)
caso("0 w en grupo y en patron", pdf("0 G 0 w 10 10 m 190 60 l S /X Do /Pattern cs /P scn 0 130 200 70 re f", "/XObject<</X 10 0 R>>/Pattern<</P 11 0 R>>",
     {10: (forma("0 0 200 200", "/Group<</S/Transparency>>"), "0 w 10 60 m 190 110 l S"), 11: (baldosa("0 0 20 20", 20, 20), "0 w 0 0 m 20 20 l S")}), tope=0.05)
caso("mas de un millon de guiones", pdf("0 g .2 w [.05 .05] 0 d " + "".join(f"0 {i * .33:.2f} m 200 {i * .33:.2f} l " for i in range(600)) + "S"), pdf("0 g .1 w " + "".join(f"0 {i * .33:.2f} m 200 {i * .33:.2f} l " for i in range(600)) + "S"))

# ------------------------------------------------------------------ mosaicos
usaP = FONDO + "/Pattern cs /P scn 10 10 180 180 re f"
mos = lambda c, dx, dy, dentro, mas="", rec="/Pattern<</P 10 0 R>>", usa=usaP, tipo=1: pdf(usa, rec, {10: (baldosa(c, dx, dy, mas, tipo), dentro)})
for k in (2, 6, 9, 70):
    a = 20 * k
    # una caja en la otra punta de la celda: vuelve a caer en todas
    des = 20 * (k - 1)
    caso(f"celda de {k} pasos", mos(f"0 0 {a} 20", 20, 20, f"1 0 0 rg {des + 2} 2 8 8 re f 0 0 1 rg {des + 10} 10 8 8 re f"),
         mos("0 0 20 20", 20, 20, "1 0 0 rg 2 2 8 8 re f 0 0 1 rg 10 10 8 8 re f"))
    caso(f"celda de {k} pasos en los dos ejes", mos(f"{-des} {-des} 20 20", 20, 20, f"1 0 0 rg {2 - des} {2 - des} 8 8 re f 0 0 1 rg {10 - des} 10 8 8 re f"),
         mos("0 0 20 20", 20, 20, "1 0 0 rg 2 2 8 8 re f 0 0 1 rg 10 10 8 8 re f"))
caso("celda ancha translucida", mos("0 0 60 20", 20, 20, "/A gs 1 0 0 rg 0 0 60 10 re f", "/Resources<</ExtGState<</A<</ca .5>>>>>>"),
     mos("0 0 20 20", 20, 20, "/A gs 1 0 0 rg 0 0 20 10 re f", "/Resources<</ExtGState<</A<</ca .875>>>>>>"))
for alto in (3000, 200000):
    caso(f"celda de {alto} de alto", mos(f"0 0 10 {alto}", 10, alto, f"1 0 0 rg 0 0 5 {alto} re f 0 0 1 rg 5 0 5 100 re f 0 1 0 rg 5 {alto - 50} 5 50 re f"),
         pdf(FONDO + "10 10 180 180 re W n " + "".join(f"1 0 0 rg {x} 0 5 200 re f 0 0 1 rg {x + 5} 0 5 100 re f " for x in range(0, 200, 10))))
caso("celda de paso minimo y muy alta", mos("0 0 1 100000", .01, 100000, "1 0 0 rg 0 0 1 90 re f"), pdf(FONDO + "1 0 0 rg 10 10 180 80 re f"))
caso("celda transparente sobre oscuro", mos("0 0 .1 .1", .1, .1, "1 0 0 rg 0 0 .05 .1 re f", usa="0 0 .4 rg " + TODA + "/Pattern cs /P scn 10 10 180 180 re f"), tope=0.02)
caso("celda con partes transparentes", mos("0 0 1 1", 1, 1, "/A gs 1 0 0 rg 0 0 1 1 re f", "/Resources<</ExtGState<</A<</ca .5>>>>>>", usa="/Pattern cs /P scn 10 10 180 180 re f"),
     pdf("1 .5 .5 rg 10 10 180 180 re f"))
caso("sin color", mos("0 0 12 12", 12, 12, "0 0 6 6 re f 3 w 6 9 m 12 9 l S", tipo=2, rec="/Pattern<</P 10 0 R>>/ColorSpace<</C[/Pattern/DeviceRGB]>>",
     usa=FONDO + "/C cs 1 0 0 /P scn 10 10 90 180 re f 0 0 1 /P scn 100 10 90 180 re f"),
     mos("0 0 12 12", 12, 12, "1 0 0 rg 1 0 0 RG 0 0 6 6 re f 3 w 6 9 m 12 9 l S", rec="/Pattern<</P 10 0 R/Q 11 0 R>>",
         usa=FONDO + "/Pattern cs /P scn 10 10 90 180 re f 100 0 100 200 re W n 0 0 1 rg /Pattern cs /P scn 1 1 1 1 re f").replace(b"/Q 11 0 R", b"          ")
     if False else pdf(FONDO + "/Pattern cs /P scn 10 10 90 180 re f /Q scn 100 10 90 180 re f", "/Pattern<</P 10 0 R/Q 11 0 R>>",
                       {10: (baldosa("0 0 12 12", 12, 12), "1 0 0 rg 1 0 0 RG 0 0 6 6 re f 3 w 6 9 m 12 9 l S"),
                        11: (baldosa("0 0 12 12", 12, 12), "0 0 1 rg 0 0 1 RG 0 0 6 6 re f 3 w 6 9 m 12 9 l S")}))
caso("matriz lejana", mos("0 0 10 10", 10, 10, "1 0 0 rg 0 0 5 5 re f", "/Resources<<>>/Matrix[1 0 0 1 1000000 -3000000]"), mos("0 0 10 10", 10, 10, "1 0 0 rg 0 0 5 5 re f"))
caso("matriz enorme", mos("0 0 .000005 .000005", ".000005", ".000005", "0 0 1 RG .000001 w 0 .0000025 m .000005 .0000025 l S 1 0 0 rg 0 0 .000002 .000002 re f", "/Resources<<>>/Matrix[4000000 0 0 4000000 0 0]"),
     mos("0 0 20 20", 20, 20, "0 0 1 RG 4 w 0 10 m 20 10 l S 1 0 0 rg 0 0 8 8 re f"))
caso("celda de 1 x 1 con un circulo", mos("0 0 1 1", 1, 1, "1 0 0 rg 1 .5 m 1 .776 .776 1 .5 1 c .224 1 0 .776 0 .5 c 0 .224 .224 0 .5 0 c .776 0 1 .224 1 .5 c f", "/Resources<<>>/Matrix[60 0 0 60 10 10]"),
     mos("0 0 60 60", 60, 60, "1 0 0 rg 60 30 m 60 46.56 46.56 60 30 60 c 13.44 60 0 46.56 0 30 c 0 13.44 13.44 0 30 0 c 46.56 0 60 13.44 60 30 c f", "/Resources<<>>/Matrix[1 0 0 1 10 10]"))
for nom, dentro, mas in (("texto", "BT /F 14 Tf 1 3 Td (a) Tj ET", "/Font<</F 4 0 R>>"), ("un degradado", "/S sh", grad.replace("200 0]", "12 0]")),
                         ("un recorte", "0 0 m 12 0 l 0 12 l h W n 0 0 1 rg 0 0 12 12 re f", ""), ("f*", "0 .4 0 rg 1 1 10 10 re 4 4 4 4 re f*", ""),
                         ("cm", "q .7 .7 -.7 .7 6 0 cm 1 0 0 rg 0 0 6 6 re f Q", "")):
    for esc in (1, .2):
        for giro in ((1, 0, 0, 1), (.8, .6, -.6, .8)):
            m = [v * esc for v in giro]
            k = range(-int(20 / esc) - 2, int(20 / esc) + 3)
            sueltas = "".join(f"q 1 0 0 1 {13 * a} {14 * b} cm 0 0 12 12 re W n {dentro} Q\n" for b in k for a in k
                              if -20 < m[0] * 13 * a + m[2] * 14 * b < 205 and -20 < m[1] * 13 * a + m[3] * 14 * b < 205)
            caso(f"celda con {nom}, a {esc}{' y girada' if giro[1] else ''}",
                 mos("0 0 12 12", 13, 14, dentro, f"/Resources<<{mas}>>/Matrix[{' '.join('%.4f' % v for v in m)} 3 3]"),
                 pdf(FONDO + f"10 10 180 180 re W n {' '.join('%.4f' % v for v in m)} 3 3 cm 0 g " + sueltas, mas.replace("/Font<</F 4 0 R>>", "")), tope=0.03)
caso("mosaico girado casi opaco con agujero", pdf(FONDO + "/A gs /Pattern cs /P scn 10 10 180 180 re f", "/Pattern<</P 10 0 R>>/ExtGState<</A<</ca .97>>>>",
     {10: (baldosa("0 0 40 40", 40, 40, "/Resources<<>>/Matrix[.9 .3 -.3 .9 0 0]"), "1 0 0 rg 0 0 40 40 re 10 10 20 20 re f*")}))
caso("Form que usa el patron con su matriz", pdf(FONDO + "q .5 0 0 .5 30 30 cm /X Do Q", "/XObject<</X 11 0 R>>",
     {10: (baldosa("0 0 40 40", 40, 40), "1 0 0 rg 0 0 20 20 re f"), 11: (forma("0 0 200 200", "/Matrix[1 0 0 1 30 10]/Resources<</Pattern<</P 10 0 R>>>>"), "/Pattern cs /P scn 0 0 200 200 re f")}))

# ------------------------------------------------------------------ imagenes
def imagen(w, h, a, cs="/DeviceRGB", bpc=8, mas=""):
    return (f"/Type/XObject/Subtype/Image/Width {w}/Height {h}/ColorSpace{cs}/BitsPerComponent {bpc}{mas}", a.tobytes() if hasattr(a, "tobytes") else a)


y, x = np.mgrid[0:300, 0:300]
foto = np.stack([x * 255 // 299, y * 255 // 299, (x // 30 + y // 30) % 2 * 200], -1).astype(np.uint8)
aro = (((x - 150) ** 2 + (y - 150) ** 2 < 140 ** 2) * 255).astype(np.uint8)
dos = {10: imagen(300, 300, foto, mas="/SMask 11 0 R"), 11: imagen(300, 300, aro, "/DeviceGray")}
caso("la misma imagen, diminuta y grande", pdf(FONDO + "q 4 0 0 4 2 2 cm /I Do Q q 180 0 0 180 10 10 cm /I Do Q", "/XObject<</I 10 0 R>>", dos),
     pdf(FONDO + "q 4 0 0 4 2 2 cm /J Do Q q 180 0 0 180 10 10 cm /I Do Q", "/XObject<</I 10 0 R/J 12 0 R>>", {**dos, 12: imagen(300, 300, foto, mas="/SMask 11 0 R")}))
caso("linea sobre una imagen", pdf("q 180 0 0 180 10 10 cm /I Do Q 0 G 5 w 0 0 m 200 200 l S", "/XObject<</I 10 0 R>>", {10: imagen(300, 300, foto)}), tope=0.02)
caso("imagen de 100000 de ancho", pdf("q 180 0 0 180 10 10 cm /I Do Q", "/XObject<</I 10 0 R>>", {10: imagen(100000, 8, np.tile((np.arange(100000) // 10000 * 28).astype(np.uint8), 8), "/DeviceGray")}),
     pdf("".join(f"{i * 28 / 255:.4f} g {10 + 18 * i} 10 18 180 re f " for i in range(10))))
g = np.indices((5000, 5000)).sum(0)
caso("Indexed grande de rojo y azul", pdf(FONDO + "q 150 0 0 150 10 40 cm /I Do Q", "/XObject<</I 10 0 R>>", {10: imagen(5000, 5000, (g % 2 * 2).astype(np.uint8), "[/Indexed/DeviceRGB 2<ff000000ff000000ff>]")}),
     pdf(FONDO + ".5 0 .5 rg 10 40 150 150 re f"))
caso("un bit, con tinta", pdf(FONDO + "q 150 0 0 150 10 40 cm /I Do Q", "/XObject<</I 10 0 R>>", {10: imagen(4096, 4096, np.packbits((np.indices((4096, 4096)) // 512).sum(0) % 2, 1), "[/Indexed/DeviceRGB 1<ff00000000ff>]", 1)}),
     pdf(FONDO + "q 150 0 0 150 10 40 cm .125 0 0 .125 0 0 cm " + "".join(f"{'1 0 0' if (i + 7 - j) % 2 == 0 else '0 0 1'} rg {i} {j} 1 1 re f " for i in range(8) for j in range(8)) + "Q"))
for bpc in (4, 16):
    ma = (np.indices((64, 64)).sum(0) * 15 // 126).astype(np.uint8)
    dat = (ma[:, ::2] << 4 | ma[:, 1::2]).tobytes() if bpc == 4 else (ma.astype(">u2") * 4369).tobytes()
    caso(f"SMask de {bpc} bits", pdf(FONDO + "q 180 0 0 180 10 10 cm /I Do Q", "/XObject<</I 10 0 R>>", {10: imagen(1, 1, b"\x20\x40\xc0", mas="/SMask 11 0 R"), 11: imagen(64, 64, dat, "/DeviceGray", bpc)}),
         pdf(FONDO + "q 180 0 0 180 10 10 cm /I Do Q", "/XObject<</I 10 0 R>>", {10: imagen(1, 1, b"\x20\x40\xc0", mas="/SMask 11 0 R"), 11: imagen(64, 64, ma * 17, "/DeviceGray")}))
# mas de 300 megapixeles, que no caben enteras: se reducen al cargarlas
cuartos = np.zeros((30000, 30000), bool)
cuartos[:15000, :15000] = cuartos[15000:, 15000:] = True
paquete, puesta = np.packbits(cuartos, 1), FONDO + "1 0 0 rg q 180 0 0 180 10 10 cm /I Do Q"
dos_col = lambda a, b: pdf(FONDO + (f"{a} rg 10 100 90 90 re 100 10 90 90 re f " if a else "") + (f"{b} rg 10 10 90 90 re 100 100 90 90 re f" if b else ""))
caso("un bit de 900 megapixeles, con tinta", pdf(puesta, "/XObject<</I 10 0 R>>", {10: imagen(30000, 30000, paquete, "[/Indexed/DeviceRGB 1<ff00000000ff>]", 1)}), dos_col("0 0 1", "1 0 0"))
caso("estampa de 900 megapixeles", pdf(puesta, "/XObject<</I 10 0 R>>", {10: ("/Type/XObject/Subtype/Image/ImageMask true/Width 30000/Height 30000", paquete.tobytes())}), dos_col("", "1 0 0"))
ajedrez = (np.add.outer(np.arange(20000), np.arange(20000)) % 2 * 2).astype(np.uint8)
ajedrez[:10000, :10000] = ajedrez[10000:, 10000:] = 1
caso("Indexed de 400 megapixeles", pdf(puesta, "/XObject<</I 10 0 R>>", {10: imagen(20000, 20000, ajedrez, "[/Indexed/DeviceRGB 2<ff000000ff000000ff>]")}), dos_col("0 1 0", ".5 0 .5"))
caso("Indexed de 400 megapixeles, con un color que no se pinta", pdf(puesta, "/XObject<</I 10 0 R>>", {10: imagen(20000, 20000, ajedrez // 2 * 0 + (ajedrez == 1), "[/Indexed/DeviceRGB 2<ff000000ff000000ff>]", mas="/Mask[1 1]")}), dos_col("", "1 0 0"))
del cuartos, paquete, ajedrez
caso("miniatura de la pagina", pdf("1 0 0 rg 20 20 100 100 re f", "", {10: imagen(600, 600, np.zeros((600, 600, 3), np.uint8))}, "/Thumb 10 0 R"), pdf("1 0 0 rg 20 20 100 100 re f"))

# ------------------------------------------------------------------ contenidos
r = azar(3)
ruido = lambda n: "".join(f"{r.random():.3f} {r.random():.3f} {r.random():.3f} rg {r.uniform(0, 200):.4f} {r.uniform(0, 200):.4f} {r.uniform(.1, .6):.4f} {r.uniform(.1, .6):.4f} re f\n" for _ in range(n))
cosas = ("q 4 w 1 0 0 RG 20 20 m 80 20 80 80 v S 100 20 m 100 80 160 80 y S 0 0 1 rg 20 100 m 20 160 80 160 80 100 c h 50 80 l f Q\n",
         "q 0 .5 0 RG 5 w [12 6] 0 d 1 J 20 180 m 180 180 l S 20 190 170 5 re S Q\n", "q 30 30 60 60 re W n 1 0 1 rg 0 0 200 200 re f Q\n",
         "BT /F 40 Tf 1 0 0 1 100 100 Tm (Ag) Tj 0 -40 Td 80 Tz (Ag) Tj ET 0 .4 .4 rg BT 100 20 Td (Hj) Tj 100 Tz ET\n", "q 2 0 0 1 0 0 cm 50 50 10 10 re Q .5 g f\n")
for n in (2000, 160000, 420000):
    k = n // 6
    trozos = [ruido(k) for _ in range(6)]
    larga = "".join(t + c for t, c in zip(trozos, (*cosas, "")))
    corte = [larga[i:i + len(larga) // 7 + 1] for i in range(0, len(larga), len(larga) // 7 + 1)]
    caso(f"contenido de {len(larga) >> 20} MB", pdf(larga), tope=0.04)
    caso(f"el mismo de {len(larga) >> 20} MB, sin comprimir", pdf(larga, flate=False), pdf(larga), tope=0.002)
    lineas = larga.split("\n")
    caso(f"el mismo de {len(larga) >> 20} MB, en 30 streams", pdf(["\n".join(lineas[i::1][:len(lineas) // 30 + 1]) for i in range(0, len(lineas), len(lineas) // 30 + 1)]), pdf(larga), tope=0.002)
muchos = [f"{i % 200 / 200:.3f} .3 .6 rg\n{i % 150 * 1.3:.2f} {i // 150 * 1.4:.2f} 1.2 1.2\nre f" for i in range(20000)]
caso("20000 streams en Contents", pdf(muchos), pdf("\n".join(muchos)), tope=0.002)
caso("operando en un stream y operador en otro", pdf(["1 0 0 rg 20 20", "160 160", "re", "f", "q", "0 0 1", "rg 60 60 80 80 re", "f Q", "120 20 60 60 re f"]),
     pdf("1 0 0 rg 20 20 160 160 re f 0 0 1 rg 60 60 80 80 re f 1 0 0 rg 120 20 60 60 re f"))
menudo = "BT /F .8 Tf .9 TL 10 190 Td " + "(Lorem ipsum   dolor  sit amet      consectetur adipiscing elit sed do  eiusmod) ' " * 190 + "ET"
caso("texto diminuto con espacios", pdf("0 g " + menudo), tope=0.02)
caso("texto diminuto sobre uno grande", pdf("BT 1 0 0 rg /F 250 Tf 10 10 Td (I) Tj 0 g /F .8 Tf .9 TL 0 180 Td " + "(MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM) ' " * 170 + "ET"), tope=0.03)
caso("comentario dentro de una referencia", pdf("/S sh", "/Shading<</S 10 %uno\n 0 % R dos\n R>>", {10: grad[12:-2]}), pdf("/S sh", grad))

# ------------------------------------------------------------------ color, funciones y degradados
caso("CMYK por scn", pdf("/DeviceCMYK cs .1 .8 .2 .1 scn " + TODA), pdf(".1 .8 .2 .1 k " + TODA))
caso("CMYK sin color", pdf("1 0 0 rg /DeviceCMYK cs " + TODA), pdf("0 0 0 1 k " + TODA))
ps = {10: ("/FunctionType 4/Domain[-1 1 -1 1]/Range[0 1 0 1 0 1]", "{ 1 add 2 div exch 1 add 2 div exch 2 copy mul }")}
caso("tipo 1 con /Domain negativo", pdf("/S sh", "/Shading<</S<</ShadingType 1/ColorSpace/DeviceRGB/Domain[-1 1 -1 1]/Matrix[70 20 -20 70 100 90]/Function 10 0 R>>>>", ps), tope=0.02)
f2 = "<</FunctionType 2/Domain[0 1]/C0[1 0 0]/C1[0 0 1]/N 1>>"
for dom in ("0 1", ".2 .7", "0 3"):
    caso(f"axial con /Domain[{dom}]", pdf("/S sh", f"/Shading<</S<</ShadingType 2/ColorSpace/DeviceRGB/Coords[20 0 180 0]/Domain[{dom}]/Extend[true true]/Function{f2}>>>>"))
caso("axial sin largo", pdf(FONDO + "/S sh", f"/Shading<</S<</ShadingType 2/ColorSpace/DeviceRGB/Coords[90 90 90 90]/Extend[true true]/Function{f2}>>>>"))


def cose(n, hijo, dom="0 1"):
    return (f"<</FunctionType 3/Domain[{dom}]/Functions[" + " ".join(hijo(i) for i in range(n)) + "]/Bounds[" + " ".join(f"{(i + 1) / n:.7f}" for i in range(n - 1))
            + "]/Encode[" + "0 1 " * n + "]>>")


arco = lambda t: [(math.sin(t * 9 + k) + 1) / 2 for k in range(3)]
c3 = lambda t: " ".join(f"{v:.5f}" for v in arco(t))
eje = lambda f: "/Shading<</S<</ShadingType 2/ColorSpace/DeviceRGB/Coords[0 0 200 0]/Function " + f + ">>>>"
fino = cose(40, lambda i: f"<</FunctionType 2/Domain[0 1]/C0[{c3(i / 40)}]/C1[{c3((i + 1) / 40)}]/N 1>>")
for n in (64, 1024, 3000):
    caso(f"funcion cosida de {n} tramos", pdf("/S sh", eje(cose(n, lambda i: f"<</FunctionType 2/Domain[0 1]/C0[{c3(i / n)}]/C1[{c3((i + 1) / n)}]/N 1>>"))), pdf("/S sh", eje(fino)))
muestra = lambda n: ("/FunctionType 0/Domain[0 1]/Range[0 1 0 1 0 1]/BitsPerSample 8/Size[2]", bytes(int(v * 255 + .5) for t in (n, n + 1) for v in arco(t / 300)))
caso("300 tramos de tipo 0", pdf("/S sh", eje(cose(300, lambda i: f"{10 + i} 0 R")), {10 + i: muestra(i) for i in range(300)}), pdf("/S sh", eje(fino)))
caso("300 tramos de tipo 4", pdf("/S sh", eje(cose(300, lambda i: f"{10 + i} 0 R")),
     {10 + i: ("/FunctionType 4/Domain[0 1]/Range[0 1 0 1 0 1]", f"{{ {i} add 300 div 9 mul dup sin pop pop {c3(i / 300)} }}") for i in range(300)}), pdf("/S sh", eje(fino)))
caso("cosidas dentro de cosidas", pdf("/S sh", eje(cose(8, lambda i: f"{10 + i} 0 R")),
     {10 + i: cose(8, lambda j, i=i: f"<</FunctionType 2/Domain[0 1]/C0[{c3((i * 8 + j) / 64)}]/C1[{c3((i * 8 + j + 1) / 64)}]/N 1>>") for i in range(8)}), pdf("/S sh", eje(fino)))
# ocho y diez tintas, con una tabla de 2 por entrada: la primera quita rojo y la ultima azul
for n in (7, 10):
    tab = bytes(v for i in range(2 ** n) for v in (255 * (1 - (i & 1)), 255 if n % 2 else 200, 255 * (1 - (i >> (n - 1)))))
    nombres = "".join(f"/T{i}" for i in range(n))
    caso(f"DeviceN de {n} con tabla", pdf(f"/C cs {'.5 ' + '0 ' * (n - 2) + '1'} scn " + TODA, f"/ColorSpace<</C[/DeviceN[{nombres}]/DeviceRGB 10 0 R]>>",
         {10: (f"/FunctionType 0/Domain[{'0 1 ' * n}]/Range[0 1 0 1 0 1]/BitsPerSample 8/Size[{'2 ' * n}]", tab)}), pdf(f".5 {1 if n % 2 else 200 / 255:.4f} 0 rg " + TODA))
n32 = " ".join(["1"] + ["pop"] * 31)
caso("DeviceN de 32", pdf(f"/C cs {'.3 ' * 32} scn " + TODA, f"/ColorSpace<</C[/DeviceN[{''.join(f'/T{i}' for i in range(32))}]/DeviceRGB 10 0 R]>>",
     {10: (f"/FunctionType 4/Domain[{'0 1 ' * 32}]/Range[0 1 0 1 0 1]", "{ " + "pop " * 29 + "}")}), pdf(".3 .3 .3 rg " + TODA))
largo = "{ " + "1 add 1 sub " * 30000 + "dup dup }"
caso("tipo 4 de 120000 pasos", pdf("/S sh", eje("10 0 R"), {10: ("/FunctionType 4/Domain[0 1]/Range[0 1 0 1 0 1]", largo)}),
     pdf("/S sh", eje("<</FunctionType 2/Domain[0 1]/C0[0 0 0]/C1[1 1 1]/N 1>>")))
caso("tabla de 200000 entradas", pdf("/S sh", eje("10 0 R"), {10: ("/FunctionType 0/Domain[0 1]/Range[0 1 0 1 0 1]/BitsPerSample 8/Size[200000]", bytes(v for i in range(200000) for v in [i * 255 // 199999] * 3))}),
     pdf("/S sh", eje("<</FunctionType 2/Domain[0 1]/C0[0 0 0]/C1[1 1 1]/N 1>>")))


# ------------------------------------------------------------------ estado
caso("2000 q", pdf("1 0 0 1 .01 0 cm q " * 2000 + "0 0 1 rg 0 20 100 100 re f " + "Q " * 2000 + "1 0 0 rg 50 120 100 60 re f"),
     pdf("0 0 1 rg 20 20 100 100 re f 1 0 0 rg 50.01 120 100 60 re f"))
for g in ("", "/Group<</S/Transparency/I true>>", "/Group<</S/Transparency/K true>>"):
    caso("Form que hereda color, grosor y letra" + g[27:], pdf("0 .5 .2 rg .8 0 .3 RG 14 w 1 J BT /F 80 Tf ET /X Do", "/XObject<</X 10 0 R>>",
         {10: (forma("0 0 200 200", g), "20 20 60 60 re f 30 110 m 170 110 l S BT 90 20 Td (A) Tj ET")}),
         pdf("0 .5 .2 rg .8 0 .3 RG 14 w 1 J 20 20 60 60 re f 30 110 m 170 110 l S BT /F 80 Tf 90 20 Td (A) Tj ET"))
caso("CA de fuera, una sola vez en un grupo", pdf(FONDO + "/A gs /X Do", "/XObject<</X 10 0 R>>/ExtGState<</A<</ca .5/CA .5>>>>",
     {10: (forma("0 0 200 200", "/Group<</S/Transparency>>"), "0 0 1 rg 0 0 1 RG 30 w 40 40 120 120 re B")}),
     pdf(FONDO + "/A gs 0 0 1 rg 25 25 150 150 re f", "/ExtGState<</A<</ca .5>>>>"))
caso("CA de fuera, en cada cosa sin grupo", pdf(FONDO + "/A gs /X Do", "/XObject<</X 10 0 R>>/ExtGState<</A<</ca .5/CA .5>>>>",
     {10: (forma("0 0 200 200"), "0 0 1 rg 20 20 100 100 re f 1 0 0 rg 80 80 100 100 re f")}),
     pdf(FONDO + "/A gs 0 0 1 rg 20 20 100 100 re f 1 0 0 rg 80 80 100 100 re f", "/ExtGState<</A<</ca .5>>>>"))
for n in (600, 5000):
    celda = "".join(f"{i % 7 / 7:.2f} {i % 5 / 5:.2f} .4 rg {i % 50 * .4:.1f} {i // 50 * 20 / (n // 50):.3f} .3 {16 / (n // 50):.4f} re f " for i in range(n))
    caso(f"celda de {n} piezas", mos("0 0 20 20", 20, 20, celda), pdf(FONDO + "10 10 180 180 re W n " + "".join(f"q 1 0 0 1 {x} {y} cm {celda} Q " for x in range(0, 200, 20) for y in range(0, 200, 20))), tope=0.02)
caso("mil celdas con un degradado", mos("0 0 5 5", 5, 5, "/S sh", f"/Resources<<{grad.replace('200 0]', '5 0]')}>>"),
     pdf(FONDO + "10 10 180 180 re W n " + "".join(f"q 1 0 0 1 {x} 0 cm 0 0 5 200 re W n /S sh Q " for x in range(0, 200, 5)), grad.replace("200 0]", "5 0]")))
caso("celda bajo una mascara y Multiply", pdf(FONDO + "/G gs /Pattern cs /P scn 10 10 180 180 re f", f"/Pattern<</P 90 0 R>>/ExtGState<</G<<{SM}/BM/Multiply>>>>", {**mascara, 90: (baldosa("0 0 20 20", 20, 20), "0 .6 .6 rg 0 0 12 20 re f")}),
     pdf(FONDO + "/G gs 0 .6 .6 rg 10 10 180 180 re W n " + "".join(f"{x} 0 12 200 re f " for x in range(0, 200, 20)), f"/ExtGState<</G<<{SM}/BM/Multiply>>>>", mascara))
for nom, dic in (("Luminosity sin BC", ""), ("Luminosity con BC", "/BC[.5]"), ("Luminosity con TR", "/TR<</FunctionType 2/Domain[0 1]/C0[1]/C1[0]/N 1>>")):
    lum = {10: (forma("0 0 200 200", "/Group<</S/Transparency/CS/DeviceGray>>"), "1 g 50 50 100 100 re f")}
    fuera, medio = {"": (0, 1), "/BC[.5]": (.5, 1)}.get(dic, (1, 0))
    caso(nom, pdf("/G gs 1 0 0 rg " + TODA, f"/ExtGState<</G<</SMask<</S/Luminosity/G 10 0 R{dic}>>>>>>", lum),
         pdf(f"1 {1 - fuera} {1 - fuera} rg {TODA} 1 {1 - medio} {1 - medio} rg 50 50 100 100 re f"))
caso("mascara puesta con la matriz girada", pdf("q .8 .6 -.6 .8 60 -40 cm /G gs Q 1 0 0 rg " + TODA + "q .8 .6 -.6 .8 60 -40 cm /G gs 1 0 0 1 9 9 cm 0 0 1 rg 40 40 90 90 re f Q",
     "/ExtGState<</G<</SMask<</S/Alpha/G 10 0 R>>>>>>", {10: (forma("0 0 200 200", "/Group<</S/Transparency>>"), "50 50 100 100 re f")}),
     pdf("1 0 0 rg " + TODA + "q .8 .6 -.6 .8 60 -40 cm 50 50 100 100 re W n 0 0 1 rg 49 49 90 90 re f Q"))
caso("Difference, Screen y Exclusion sobre lo de debajo", pdf(FONDO + "/D gs .3 .9 .5 rg 10 10 60 180 re f /S gs 70 10 60 180 re f /E gs 130 10 60 180 re f",
     "/ExtGState<</D<</BM/Difference>>/S<</BM/Screen>>/E<</BM/Exclusion>>>>"),
     pdf(FONDO + ".6 .05 .2 rg 10 10 60 180 re f .93 .985 .65 rg 70 10 60 180 re f .66 .22 .5 rg 130 10 60 180 re f"))
caso("recorte vacio y recorte sin camino", pdf("q 50 50 0 0 re W n 1 0 0 rg " + TODA + "Q q W n 0 1 0 rg 0 0 50 50 re f Q 0 0 1 rg 60 60 90 90 re f"), pdf("0 1 0 rg 0 0 50 50 re f 0 0 1 rg 60 60 90 90 re f"))
caso("W y pintar a la vez", pdf("1 0 0 rg 30 30 100 100 re W f 0 0 1 rg 80 80 100 100 re f"), pdf("1 0 0 rg 30 30 100 100 re f 0 0 1 rg 80 80 50 50 re f"))
caso("re con lados negativos", pdf("1 0 0 rg 150 150 -100 -100 re 120 80 -40 40 re f*"), pdf("1 0 0 rg 50 50 100 100 re 80 80 40 40 re f*"))
caso("v, y, h y otra vez l", pdf("0 g 4 w 20 20 m 20 120 120 120 v 160 60 180 20 y h 60 60 l S"),
     pdf("0 g 4 w 20 20 m 20 20 20 120 120 120 c 160 60 180 20 180 20 c h S 0 J 20 20 m 60 60 l S"))
caso("numeros raros", pdf("1. 0 0 rg +20 20.0 0160 .16e m n 20 20 160 160 re f"), pdf("1 0 0 rg 20 20 160 160 re f"))
caso("BI pequena con abreviaturas", pdf("q 160 0 0 160 20 20 cm BI /W 2 /H 2 /BPC 8 /CS /RGB /F /AHx ID ff0000 00ff00 0000ff ffff00> EI Q"),
     pdf("1 0 0 rg 20 100 80 80 re f 0 1 0 rg 100 100 80 80 re f 0 0 1 rg 20 20 80 80 re f 1 1 0 rg 100 20 80 80 re f"))
caso("radial que se sale", pdf("/S sh", "/Shading<</S<</ShadingType 3/ColorSpace/DeviceRGB/Coords[60 100 10 140 100 60]/Extend[true true]/Function" + f2 + ">>>>"))
caso("radial de cono", pdf("/S sh", "/Shading<</S<</ShadingType 3/ColorSpace/DeviceRGB/Coords[50 100 30 150 100 5]/Extend[true true]/Function" + f2 + ">>>>"), tope=0.02)
caso("degradado con BBox y girado", pdf("q .8 .6 -.6 .8 60 -40 cm /S sh Q", "/Shading<</S<</ShadingType 2/ColorSpace/DeviceRGB/BBox[40 40 160 120]/Coords[0 0 200 0]/Function" + f2 + ">>>>"),
     pdf("q .8 .6 -.6 .8 60 -40 cm 40 40 120 80 re W n /S sh Q", "/Shading<</S<</ShadingType 2/ColorSpace/DeviceRGB/Coords[0 0 200 0]/Function" + f2 + ">>>>"))

# ------------------------------------------------------------------ topes
def hondos(n, dentro, dic="", extra=None):
    """n formularios, uno dentro de otro, y lo de dentro en el ultimo"""
    o = {10 + i: (forma("0 0 200 200", f"/Resources<</XObject<</X {11 + i} 0 R>>>>"), "/X Do") for i in range(n - 1)}
    return {**o, 9 + n: (forma("0 0 200 200", dic), dentro), **(extra or {})}


for n in (18, 38):
    X = "/XObject<</X 10 0 R>>"
    caso(f"{n} formularios anidados", pdf("/X Do", X, hondos(n, "1 0 0 rg 20 20 160 160 re f")), pdf("1 0 0 rg 20 20 160 160 re f"))
    caso(f"un mosaico bajo {n} formularios", pdf("/X Do", X, hondos(n, "/Pattern cs /P scn 20 20 160 160 re f", "/Resources<</Pattern<</P 90 0 R>>>>", {90: (baldosa("0 0 20 20", 20, 20), "1 0 0 rg 0 0 12 12 re f")})),
         pdf("/Pattern cs /P scn 20 20 160 160 re f", "/Pattern<</P 90 0 R>>", {90: (baldosa("0 0 20 20", 20, 20), "1 0 0 rg 0 0 12 12 re f")}))
    caso(f"una mascara bajo {n} formularios", pdf("/X Do", X, hondos(n, "/G gs 1 0 0 rg 20 20 160 160 re f", f"/Resources<</ExtGState<</G<<{SM.replace('10', '90')}>>>>>>", {90: mascara[10]})),
         pdf("/G gs 1 0 0 rg 20 20 160 160 re f", f"/ExtGState<</G<<{SM}>>>>", mascara))
fuentes = {10 + i: f"<</Type/Font/Subtype/Type1/BaseFont/Helvetica/Encoding<</Differences[65/{'ABCDE'[i % 5]}]>>>>" for i in range(900)}
caso("900 fuentes en una pagina", pdf("".join(f"BT /F{i} 7 Tf {5 + i % 30 * 6.4:.1f} {5 + i // 30 * 6.4:.1f} Td (A) Tj ET " for i in range(900)), "/Font<<" + "".join(f"/F{i} {10 + i} 0 R" for i in range(900)) + ">>", fuentes),
     pdf("".join(f"BT /F 7 Tf {5 + i % 30 * 6.4:.1f} {5 + i // 30 * 6.4:.1f} Td ({'ABCDE'[i % 5]}) Tj ET " for i in range(900))))
caso("marcas sin cerrar", pdf("/P BMC " * 3000 + "1 0 0 rg 20 20 160 160 re f"), pdf("1 0 0 rg 20 20 160 160 re f"))


# ------------------------------------------------------------------ anotaciones y campos sin apariencia
RENGLON = ".95 g " + TODA + "BT /F 24 Tf 0 g 20 100 Td (Subrayado) Tj ET "
CUATRO = "/QuadPoints[20 120 140 120 20 95 140 95]"


def anota(sub, rect, mas, objs=None, cat="", cont=RENGLON):
    return pdf(cont, objs={1: f"<</Type/Catalog/Pages 2 0 R{cat}>>", 80: f"<</Type/Annot/Subtype/{sub}/Rect[{rect}]/F 4{mas}>>", **(objs or {})}, pag="/Annots[80 0 R]")


caso("Highlight sin AP", anota("Highlight", "20 95 140 120", CUATRO + "/C[1 1 0]"), pdf(RENGLON + "/M gs 1 1 0 rg 20 95 120 25 re f", "/ExtGState<</M<</BM/Multiply>>>>"))
caso("Highlight sin AP, puntos en redondo y CA", anota("Highlight", "20 95 140 120", "/QuadPoints[20 95 140 95 140 120 20 120]/C[1 .5 0]/CA .5"),
     pdf(RENGLON + "/M gs 1 .5 0 rg 20 95 120 25 re f", "/ExtGState<</M<</BM/Multiply/ca .5>>>>"))
caso("Highlight sin AP ni QuadPoints: nada", anota("Highlight", "20 95 140 120", "/C[1 1 0]"), pdf(RENGLON))
caso("Underline sin AP", anota("Underline", "20 95 140 120", CUATRO + "/C[1 0 0]"), pdf(RENGLON + "1 0 0 RG 20 96 m 140 96 l S"))
caso("StrikeOut sin AP", anota("StrikeOut", "20 95 140 120", CUATRO + "/C[1 0 0]"), pdf(RENGLON + "1 0 0 RG 20 107.5 m 140 107.5 l S"))
caso("Squiggly sin AP", anota("Squiggly", "20 95 140 120", CUATRO + "/C[1 0 0]"), tope=0.02)
caso("Square sin AP", anota("Square", "20 40 140 80", "/C[1 0 0]/IC[0 1 1]/BS<</W 4>>"), pdf(RENGLON + "4 w 1 0 0 RG 0 1 1 rg 22 42 116 36 re B"))
caso("Circle sin AP", anota("Circle", "20 40 140 80", "/C[1 0 0]/IC[0 1 0]/Border[0 0 3]"))
caso("Ink sin AP", anota("Ink", "20 40 140 80", "/InkList[[25 45 60 75 100 50 135 75]]/C[1 0 0]/BS<</W 4>>"), pdf(RENGLON + "4 w 1 J 1 j 1 0 0 RG 25 45 m 60 75 l 100 50 l 135 75 l S"))
caso("Line sin AP", anota("Line", "20 40 140 80", "/L[25 45 135 75]/C[1 0 0]/BS<</W 4>>"), pdf(RENGLON + "4 w 1 0 0 RG 25 45 m 135 75 l S"))
caso("Polygon sin AP", anota("Polygon", "20 40 140 80", "/Vertices[25 45 60 75 135 50]/C[1 0 0]/IC[1 1 0]/BS<</W 4>>"), pdf(RENGLON + "4 w 1 0 0 RG 1 1 0 rg 25 45 m 60 75 l 135 50 l b"))
CAMPOS = "/AcroForm<</Fields[80 0 R]/DA(/Helv 12 Tf 0 g)/DR<</Font<</Helv 4 0 R>>>>%s>>"
MARCO = RENGLON + "1 1 0 rg 20 40 120 40 re f 0 0 1 RG 20.5 40.5 119 39 re S "
caso("campo de texto sin AP", anota("Widget", "20 40 140 80", "/FT/Tx/T(a)/V(Hola mundo)/DA(/Helv 14 Tf 1 0 0 rg)/MK<</BG[1 1 0]/BC[0 0 1]>>", cat=CAMPOS % ""),
     pdf(MARCO + "BT /F 14 Tf 1 0 0 rg 22 55.1 Td (Hola mundo) Tj ET"), tope=0.02)
caso("campo heredado, en UTF-16 y centrado", anota("Widget", "20 40 140 80", "/Parent 81 0 R/MK<</BG[1 1 0]/BC[0 0 1]>>", {81: "<</FT/Tx/T(a)/Q 1/V<FEFF0048006F006C0061>/Kids[80 0 R]>>"}, cat=CAMPOS % ""),
     pdf(MARCO + "BT /F 12 Tf 0 g 67.34 55.8 Td (Hola) Tj ET"), tope=0.02)
caso("campo con una apariencia vacia y NeedAppearances", anota("Widget", "20 40 140 80", "/FT/Tx/T(a)/V(Hola)/AP<</N 82 0 R>>", {82: (forma("0 0 120 40"), "/Tx BMC EMC")}, cat=CAMPOS % "/NeedAppearances true"),
     pdf(RENGLON + "BT /F 12 Tf 0 g 22 55.8 Td (Hola) Tj ET"), tope=0.02)
caso("Widget sin clase de campo: nada", anota("Widget", "20 40 140 80", "/T(a)/MK<</BG[1 1 0]>>", cat=CAMPOS % ""), pdf(RENGLON))
caso("casilla sin AP", anota("Widget", "20 40 60 80", "/FT/Btn/T(a)/V/Yes/AS/Yes/DA(/ZaDb 0 Tf 0 g)/MK<</CA(4)/BC[0 0 0]>>", cat=CAMPOS % ""), tope=0.02)
caso("pulsador sin AP", anota("Widget", "20 40 140 80", "/FT/Btn/Ff 65536/T(a)/MK<</CA(Pulsa)/BC[0 0 0]/BG[.8 .8 .8]>>", cat=CAMPOS % ""),
     pdf(RENGLON + ".8 g 20 40 120 40 re f 0 G 20.5 40.5 119 39 re S BT /F 12 Tf 0 g 64.65 55.8 Td (Pulsa) Tj ET"), tope=0.02)

# ------------------------------------------------------------------ lo mal escrito se salta, y se dibuja lo demas
DESPUES = " 0 0 1 rg 0 0 60 60 re f"
SOLO = pdf(DESPUES)
f3 = "/Function<</FunctionType 2/Domain[0 1]/C0[1 0 0]/C1[0 0 1]/N 1>>"
for nom, cont, rec in (("sh que no esta", "/Nada sh", ""), ("sh de un tipo que no existe", "/S sh", "/Shading<</S<</ShadingType 9/ColorSpace/DeviceRGB/Coords[0 0 200 0]" + f3 + ">>>>"),
                       ("sh sin Function", "/S sh", "/Shading<</S<</ShadingType 2/ColorSpace/DeviceRGB/Coords[0 0 200 0]>>>>"), ("patron que no esta", "1 0 0 rg /Pattern cs /Nada scn " + TODA, ""),
                       ("mosaico sin paso", "/Pattern cs /P scn " + TODA, "/Pattern<</P 90 0 R>>"), ("Form con una caja de tres", "/X Do", "/XObject<</X 91 0 R>>"),
                       ("XObject de otra clase", "/Y Do", "/XObject<</Y 92 0 R>>"), ("texto sin Tf", "BT 20 100 Td (Hola) Tj ET", ""), ("imagen sin espacio de color", "q 200 0 0 200 0 0 cm /I Do Q", "/XObject<</I 93 0 R>>"),
                       ("imagen corrupta", "q 200 0 0 200 0 0 cm /I Do Q", "/XObject<</I 94 0 R>>")):
    caso(nom, pdf(cont + DESPUES, rec, {90: (baldosa("0 0 20 20", 0, 0), "1 0 0 rg 0 0 9 9 re f"), 91: (forma("0 0 200"), "1 0 0 rg " + TODA), 92: ("/Subtype/Otra", "nada"),
                                        93: ("/Subtype/Image/Width 1/Height 1/BitsPerComponent 8", b"0"), 94: ("/Subtype/Image/Width 1/Height 1/BitsPerComponent 8/ColorSpace/DeviceGray/Filter/FlateDecode", b"esto no es zlib")}), SOLO)
caso("axial con Coords de sobra", pdf("/S sh", "/Shading<</S<</ShadingType 2/ColorSpace/DeviceRGB/Coords[0 0 200 0 5 5]" + f3 + ">>>>"), pdf("/S sh", "/Shading<</S<</ShadingType 2/ColorSpace/DeviceRGB/Coords[0 0 200 0]" + f3 + ">>>>"))
caso("espacio de color que no esta", pdf("1 0 0 rg /Nada cs " + TODA), pdf("1 0 0 rg " + TODA))
caso("numeros con dos signos", pdf("1 0 0 rg --20 20-5 160 160 re f"), pdf("1 0 0 rg -20 20 160 160 re f"))
rampa = (np.indices((40, 40)).sum(0) * 3).astype(np.uint8)
color3 = np.stack([255 - rampa, rampa, rampa * 0], 2).tobytes()
P_IM = FONDO + "q 180 0 0 180 10 10 cm /I Do Q"
sm = lambda d: {10: imagen(40, 40, color3, mas=d), 11: imagen(40, 40, np.stack([rampa] * 3, 2).tobytes()), 12: imagen(40, 40, rampa.tobytes(), "/DeviceGray"),
                13: imagen(40, 40, rampa.tobytes(), "[/Indexed/DeviceGray 255<" + "".join(f"{i:02x}" for i in range(256)) + ">]")}
caso("SMask None", pdf(P_IM, "/XObject<</I 10 0 R>>", sm("/SMask/None")), pdf(P_IM, "/XObject<</I 10 0 R>>", sm("")))
caso("SMask en RGB", pdf(P_IM, "/XObject<</I 10 0 R>>", sm("/SMask 11 0 R")), pdf(P_IM, "/XObject<</I 10 0 R>>", sm("/SMask 12 0 R")))
caso("SMask Indexed", pdf(P_IM, "/XObject<</I 10 0 R>>", sm("/SMask 13 0 R")), pdf(P_IM, "/XObject<</I 10 0 R>>", sm("/SMask 12 0 R")))
dos_oc = "/OC /A BDC 1 0 0 rg 20 20 70 160 re f EMC /OC /B BDC 0 0 1 rg 110 20 70 160 re f EMC"
caso("capa con otro /Intent: no cuenta", pdf(dos_oc, "/Properties<</A 70 0 R/B 71 0 R>>", {1: "<</Type/Catalog/Pages 2 0 R/OCProperties<</OCGs[70 0 R 71 0 R]/D<</OFF[70 0 R 71 0 R]>>>>>>",
     70: "<</Type/OCG/Name(a)/Intent/Design>>", 71: "<</Type/OCG/Name(b)/Intent[/View/Design]>>"}), pdf("1 0 0 rg 20 20 70 160 re f"))
caso("Type 3 con Tr 7: no recorta", pdf("BT /T 60 Tf 7 Tr 20 100 Td (a) Tj ET" + DESPUES, "/Font<</F 4 0 R/T<</Type/Font/Subtype/Type3/FontBBox[0 0 100 100]/FontMatrix[.01 0 0 .01 0 0]/CharProcs<</a 60 0 R>>"
     "/Encoding<</Differences[97/a]>>/FirstChar 97/LastChar 97/Widths[100]/Resources<<>>>>>>", {60: ("", "100 0 0 0 90 90 d1 0 0 90 90 re f")}), pdf("0 g 20 100 54 54 re f" + DESPUES))
# un fondo girado, o una imagen, que tapan la pagina entera, y luego una fusion que se nota si debajo no hubiera nada
FUSION = "/D gs .2 .9 .6 rg 40 40 100 100 re f"
GSD = "/ExtGState<</D<</BM/Difference>>>>"
# un mosaico de una sola tesela, que se dibuja como un formulario; y muchos grupos repetidos dentro de otro que no llega a todo
SOLA = "/Pattern cs /P scn "
arbol = {20 + k: (forma("0 0 100 100", "/Group<</S/Transparency/I true>>/Resources<</XObject<</X %d 0 R>>/ExtGState<</M<</BM/Multiply/ca .8>>>>>>" % (21 + k)),
                  "/M gs " + "".join(f"q .45 0 0 .45 {x} {y} cm /X Do Q " for x in (2, 53) for y in (2, 53))) for k in range(6)}
arbol[26] = (forma("0 0 100 100"), ".2 .6 .3 rg 10 10 80 60 re f .8 .3 .3 rg 40 30 50 60 re f")
hojas = "q 2 0 0 2 0 0 cm /X Do Q"
for nom, donde, corte in (("la pagina", "-5 -5 210 210 re f", "-5 -5 210 210"), ("casi toda", "10 10 180 180 re f", "10 10 180 180")):
    caso("grupos hondos en un mosaico que cubre " + nom, pdf(SOLA + donde, "/Pattern<</P 90 0 R>>", {**arbol, 90: (baldosa("0 0 200 200", 200, 200, "/Resources<</XObject<</X 20 0 R>>>>"), hojas)}),
         pdf(f"q {corte} re W n {hojas} Q", "/XObject<</X 20 0 R>>", arbol))
    caso("una tesela con de todo que cubre " + nom, pdf(SOLA + donde, "/Pattern<</P 90 0 R>>", {90: (baldosa("0 0 200 200", 900, 900, "/Matrix[.8 .1 -.1 .8 20 10]/Resources<</Font<</F 4 0 R>>/ExtGState<</D<</BM/Difference>>>>>>"),
         FONDO + "1 0 0 RG 9 w 20 20 m 180 90 l S /D gs .2 .9 .6 rg 40 40 100 100 re f BT /F 60 Tf 30 80 Td (Ag) Tj ET")}),
         pdf(f"q {corte} re W n .8 .1 -.1 .8 20 10 cm 0 0 200 200 re W n " + FONDO + "1 0 0 RG 9 w 20 20 m 180 90 l S /D gs .2 .9 .6 rg 40 40 100 100 re f BT /F 60 Tf 30 80 Td (Ag) Tj ET Q", "/ExtGState<</D<</BM/Difference>>>>"))
caso("fondo girado y Difference", pdf("q .8 .6 -.6 .8 60 -40 cm .9 .6 .2 rg -200 -200 600 600 re f Q " + FUSION, GSD), pdf(".9 .6 .2 rg " + TODA + ".7 .3 .4 rg 40 40 100 100 re f"))
caso("fondo girado que no llega y Difference", pdf("q .8 .6 -.6 .8 60 -40 cm .9 .6 .2 rg 20 20 160 160 re f Q " + FUSION, GSD), tope=0.02)
caso("imagen que tapa la pagina y Difference", pdf("q 200 0 0 200 0 0 cm /I Do Q " + FUSION, "/XObject<</I 10 0 R>>" + GSD, {10: imagen(1, 1, bytes((230, 153, 51)))}), pdf(".9 .6 .2 rg " + TODA + ".7 .3 .4 rg 40 40 100 100 re f"))
# lo que parece que va a tapar la pagina y no la tapa
for nom, d in (("corrupta", ("/Subtype/Image/Width 1/Height 1/BitsPerComponent 8/ColorSpace/DeviceGray/Filter/FlateDecode", b"esto no es zlib")), ("sin medidas", ("/Subtype/Image/Width 0/Height 1/BitsPerComponent 8/ColorSpace/DeviceGray", b"0"))):
    caso("imagen %s que taparia la pagina y Difference" % nom, pdf("q 200 0 0 200 0 0 cm /I Do Q " + FUSION, "/XObject<</I 10 0 R>>" + GSD, {10: d}), pdf(FUSION, GSD))
caso("camino que vuelve al principio y Difference", pdf(".9 .6 .2 rg 0 0 m 200 0 l 0 0 l 200 200 l 0 200 l f " + FUSION, GSD), pdf(".9 .6 .2 rg 0 0 m 200 200 l 0 200 l f " + FUSION, GSD))
caso("campo con una fuente Type0 en /DA", anota("Widget", "20 40 140 80", "/FT/Tx/T(a)/V(Hola mundo)/DA(/C0 14 Tf 1 0 0 rg)/DR<</Font<</C0 81 0 R>>>>/MK<</BG[1 1 0]/BC[0 0 1]>>",
     {81: "<</Type/Font/Subtype/Type0/BaseFont/Arial/Encoding/Identity-H/DescendantFonts[<</Type/Font/Subtype/CIDFontType2/BaseFont/Arial/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>>>]>>"}, cat=CAMPOS % ""),
     pdf(MARCO + "BT /F 14 Tf 1 0 0 rg 22 55.1 Td (Hola mundo) Tj ET"), tope=0.02)
caso("40 desplegables de 9000 opciones", pdf("", objs={1: "<</Type/Catalog/Pages 2 0 R" + CAMPOS % "" + ">>", 90: "[" + "".join(f"[(k{i})(t{i})]" for i in range(9000)) + "]",
     **{100 + i: f"<</Type/Annot/Subtype/Widget/Rect[{5 + i % 5 * 38} {5 + i // 5 * 20} {40 + i % 5 * 38} {20 + i // 5 * 20}]/F 4/FT/Ch/Ff 131072/V(k8999)/Opt 90 0 R/DA(/Helv 8 Tf 0 g)>>" for i in range(40)}},
     pag="/Annots[" + " ".join(f"{100 + i} 0 R" for i in range(40)) + "]"), pdf("BT /F 8 Tf " + " ".join(f"1 0 0 1 {7 + i % 5 * 38} {9.7 + i // 5 * 20:.1f} Tm (t8999) Tj" for i in range(40)) + " ET"), tope=0.02)


def nuestro(d, f):
    ruta = os.path.join(SAL, f)
    with open(ruta + ".pdf", "wb") as g:
        g.write(d)
    try:
        q = subprocess.run([os.environ.get("EXE", p.EXE), ruta + ".pdf", str(LADO), ruta, "1"], capture_output=True, timeout=60)
    except subprocess.TimeoutExpired:
        return None, "cuelgue"
    for x in (q.stdout + q.stderr).decode("latin1").split("\n"):
        if "runtime error" in x or "Sanitizer" in x:
            return None, x[-120:]
    if not os.path.exists(ruta + "_p1.ppm"):
        return None, q.stdout.decode("latin1").strip().split("\n")[-1][-90:]
    a = p.ppm(ruta + "_p1.ppm")
    os.remove(ruta + "_p1.ppm")
    return a, ""


def main():
    import pypdfium2
    from PIL import Image
    os.makedirs(SAL, exist_ok=True)
    mal = n = 0
    for i, (nom, d, igual, tope, nota) in enumerate(CASOS):
        if sys.argv[1:] and not any(a in nom for a in sys.argv[1:]):
            continue
        n += 1
        a, m = nuestro(d, f"a{i}")
        if igual:
            j, m2 = nuestro(igual, f"b{i}")
            m = m or m2 and "la pareja: " + m2
        else:
            doc = pypdfium2.PdfDocument(os.path.join(SAL, f"a{i}.pdf"))
            a7 = doc[0].render(scale=7 * LADO / 200).to_numpy()[:, :, 2::-1]        # al vuelo engorda lo fino: a mas pixeles, y su media
            j = a7.reshape(LADO, 7, LADO, 7, 3).mean((1, 3)).round().astype(int)
            doc.close()
        k = 0
        if not m:
            b = lambda v: v.reshape(LADO // 8, 8, LADO // 8, 8, 3).mean((1, 3))
            k = (np.abs(b(a) - b(j)).max(2) > 24).mean()
            m = f"{100 * k:.1f} % de los bloques, y sale {a.mean((0, 1)).round().astype(int)} y no {j.mean((0, 1)).round().astype(int)}" if k > tope else ""
            if a.min() == 255 and j.min() < 255:
                m = "nada pintado"
        if m:
            mal += 1
            print("MAL", i, nom, "| otra forma |" if igual else "| PDFium |", m, flush=True)
            if a is not None and j is not None:
                Image.fromarray(np.concatenate([a, np.zeros((LADO, 8, 3), int), j], 1).astype(np.uint8)).save(os.path.join(SAL, f"a{i}.png"))
    print(f"ajenos: {n} casos, {mal} mal")
    return mal


if __name__ == "__main__":
    sys.exit(bool(main()))
