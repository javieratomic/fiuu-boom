"""Arboles de paginas raros: python arbol.py [SEMILLA]...

Cada caso es un PDF con un arbol hecho al azar (cadenas muy hondas, nodos con muchos hijos, subarboles en cualquier sitio)
repartido en object streams, con /MediaBox y /Rotate heredados de lejos. Se piden varias paginas y se compara su tamano con
el que sale de recorrer el arbol aqui. Unos cuantos llevan ademas actualizaciones, nombres con #xx, nodos sueltos,
circulos o bytes cambiados, que no pueden colgar ni tirar el lector.
"""
import itertools
import json
import os
import random
import struct
import subprocess
import sys
import zlib

import pruebas as p


class Arbol:
    def __init__(self, r, n, forma):
        self.r, self.obj, self.pags, self.sueltos = r, {}, [], set()
        self.libre = list(range(3, 3 * n + 100))
        r.shuffle(self.libre)
        self.raiz = self.libre.pop()
        self.justo = False
        self.relleno = 0                            # parte de los object streams que acaban en el relleno
        # pila de (objeto, paginas que cuelgan, caja, giro, padre)
        pila, self.nodos = [(self.raiz, n, None, 0, None)], []
        while pila:
            num, k, caja, giro, padre = pila.pop()
            d = {"Type": "/Pages" if k > 1 or padre is None else "/Page"}
            if padre:
                d["Parent"] = f"{padre} 0 R"
            if padre is None or r.random() < (0.5 if k == 1 else 0.002):
                caja = (100 + r.randrange(900), 100 + r.randrange(900))
                d["MediaBox"] = f"[0 0 {caja[0]} {caja[1]}]"
            if r.random() < 0.002:
                giro = r.choice((0, 90, 180, 270))
                d["Rotate"] = str(giro)
            self.obj[num] = d
            if d["Type"] == "/Page":
                self.pags.append((num, caja, giro))
                continue
            self.nodos.append(num)
            m = r.random()
            if k == 1:
                partes = [1]
            elif forma == "cadena" or (forma == "mezcla" and m < 0.99):
                partes = [1] * r.choice((1, 1, 1, 2, 3)) if m > 0.1 else [r.randint(1, 5)]
                partes = [x for x in partes if x < k][:max(1, k - 1)]
                while partes and sum(partes) >= k:
                    partes.pop()
                partes.append(k - sum(partes))
                if forma == "mezcla" and r.random() < 0.05:
                    r.shuffle(partes)
            else:
                c = min(k, r.randint(2, 12))
                corte = sorted(r.sample(range(1, k), c - 1)) if k > c else list(range(1, k))
                partes = [b - a for a, b in zip([0] + corte, corte + [k])]
            hijos = [self.libre.pop() for _ in partes]
            d["Kids"] = "[" + " ".join(f"{h} 0 R" for h in hijos) + "]"
            d["Count"] = str(k)
            pila += [(h, x, caja, giro, num) for h, x in reversed(list(zip(hijos, partes)))]

    def texto(self, d):
        c = list(d.items())
        self.r.shuffle(c)
        s = self.r.choice((" ", "\n", ""))
        return "<<" + s + s.join(f"/{a}{'' if b[0] in '/[' and not s else ' '}{b}" for a, b in c) + s + ">>"

    def rompe(self, b, veces):
        b = bytearray(b)
        for _ in range(veces):
            b[self.r.randrange(len(b))] = self.r.choice(b"0123456789 []<>()/%#RKCount\\") if self.r.random() < 0.8 else self.r.randrange(256)
        return bytes(b)

    def pdf(self, por_stm=200, roto=0):
        out, pos = b"%PDF-1.7\n", {}
        cuerpo = {n: self.texto(d) for n, d in self.obj.items()}
        cuerpo[1] = f"<</Type/Catalog/Pages {self.raiz} 0 R>>"
        dentro = [n for n in cuerpo if n not in self.sueltos]
        self.r.shuffle(dentro)
        if self.relleno:                            # en cada object stream, muchos objetos que no son del arbol, y a
            partes, cuantos = [], 100 if por_stm < 200 else 400  # veces detras mas nodos
            libre = itertools.count(max(cuerpo) + 1)
            for i in range(0, len(dentro), por_stm):
                t = dentro[i:i + por_stm]
                corte = len(t) if self.r.random() < self.relleno else self.r.randint(1, len(t))
                otros = [next(libre) for _ in range(cuantos)]
                for n in otros:
                    cuerpo[n] = f"<</Title(Marcador {n})/Parent {self.raiz} 0 R/Dest[{self.raiz} 0 R/Fit]>>"
                partes.append(t[:corte] + otros + t[corte:])
            dentro, por_stm = [n for t in partes for n in t], por_stm + cuantos
        trozos, sig, donde = [out], max(cuerpo) + 1, len(out)

        def pon(b):
            nonlocal donde
            trozos.append(b)
            donde += len(b)
        for n in self.sueltos:
            pos[n] = (1, donde, 0)
            pon(b"%d 0 obj\n%s\nendobj\n" % (n, cuerpo[n].encode()))
        for i in range(0, len(dentro), por_stm):
            t, ind, o = [], [], 0
            for j, n in enumerate(dentro[i:i + por_stm]):
                ind.append(f"{n} {o}")
                t.append(cuerpo[n])
                o += len(cuerpo[n]) + 1
                pos[n] = (2, sig, j)
            cab = (" ".join(ind) + "\n").encode()
            if self.justo and i // por_stm % 20 == 0:   # sin comprimir y acabando justo donde acaba la memoria que se pide de entrada
                cab = cab.ljust(257408)
                b = (cab + "\n".join(t).encode()).ljust(262144)
                assert len(b) == 262144
                k = range(0, len(b), 52429)
                z = b"\x78\1" + b"".join(bytes([q == k[-1]]) + struct.pack("<HH", len(b[q:q + 52429]), len(b[q:q + 52429]) ^ 65535) + b[q:q + 52429] for q in k) + struct.pack(">I", zlib.adler32(b))
            else:
                z = zlib.compress(self.rompe(cab + "\n".join(t).encode(), roto and self.r.randrange(roto)))
            if roto and self.r.random() < 0.05:
                z = self.rompe(z, 3)
            pos[sig] = (1, donde, 0)
            pon(b"%d 0 obj\n<</Type/ObjStm/N %d/First %d/Filter/FlateDecode/Length %d>>stream\n" % (sig, len(t), len(cab), len(z))
                + z + b"\nendstream\nendobj\n")
            sig += 1
        self.pon, self.sig, self.trozos, self.roto = pon, sig, trozos, roto
        self.donde = lambda: donde
        self.xref(pos, sig + 1)
        return b"".join(self.trozos)

    def xref(self, pos, tam, indice="", prev=None):
        x = self.donde()
        nums = sorted(pos) if indice else range(tam)
        d = b"".join(b"%c" % pos.get(n, (0, 0, 0))[0] + pos.get(n, (0, 0, 0))[1].to_bytes(4, "big")
                     + pos.get(n, (0, 0, 0))[2].to_bytes(2, "big") for n in nums)
        z = zlib.compress(self.rompe(d, self.roto))
        self.pon(b"%d 0 obj\n<</Type/XRef/W[1 4 2]/Size %d/Root 1 0 R%s%s/Filter/FlateDecode/Length %d>>stream\n"
                 % (tam - 1, tam, indice.encode(), b"/Prev %d" % prev if prev else b"", len(z)) + z
                 + b"\nendstream\nendobj\nstartxref\n%d\n%%%%EOF\n" % x)
        self.ini = x


def pide(exe, ruta, pags):
    q = subprocess.run([exe, ruta, "8", os.path.join(p.TMP, "arbol"), *map(str, pags)], capture_output=True, timeout=60)
    r = {}
    for l in q.stdout.decode("latin1").splitlines():
        d = json.loads(l)
        if d.get("paso") == "pagina":
            r[d["n"]] = d.get("pt") or d.get("error")
        elif "error" in d:
            r["abrir"] = d["error"]
    return q.returncode, r


def caso(semilla, k):
    r = random.Random(f"{semilla}.{k}")
    forma = ("cadena", "mezcla", "arbusto")[k % 3]
    n = r.choice((9000, 14000)) if k % 5 else 300
    a = Arbol(r, n, forma)
    extra = k % 7
    if extra == 1:                                  # nodos sueltos
        a.sueltos = set(r.sample(a.nodos, 5))
    elif extra == 2:                                # nombres con #xx
        for q in r.sample(a.nodos, 5):
            d = a.obj[q]
            d["K#69ds"] = d.pop("Kids")
    elif extra == 3:                                # un nodo que no lo parece
        for q in r.sample(a.nodos, 5):
            a.obj[q]["Info"] = "<</Kids[1 0 R]/T(a\\)/Kids)>>"
    a.relleno = (0, 0, 1, 0.9)[k // 7 % 4]
    b = a.pdf(r.choice((37, 200, 2000)), 8 if extra == 6 else 0)
    if extra == 4:                                  # actualizacion: otra caja para una pagina y para un nodo
        nuevos, prev = {}, a.ini
        for q in {a.pags[n // 2][0], r.choice(a.nodos)}:
            a.obj[q]["MediaBox"] = "[0 0 77 99]"
            nuevos[q] = (1, a.donde(), 0)
            a.pon(b"%d 0 obj\n%s\nendobj\n" % (q, a.texto(a.obj[q]).encode()))
        a.xref(nuevos, a.sig + 1, "/Index[" + " ".join(f"{q} 1" for q in sorted(nuevos)) + "]", prev)
        b = b"".join(a.trozos)
        recorre(a)
    ruta = os.path.join(p.TMP, f"arbol{k}.pdf")
    circulo = extra == 5
    if circulo:
        q = a.nodos[-1]
        a.obj[q]["Kids"] = f"[{a.nodos[len(a.nodos) // 2]} 0 R]"
        b = a.pdf(200)
    open(ruta, "wb").write(b)
    pags = sorted({1, 2, n, n - 1, n // 2, n // 2 + 1, *(r.randint(1, n) for _ in range(6))})
    mal = 0
    for exe in (p.EXE, p.UB):
        rc, sal = pide(exe, ruta, pags)
        if circulo or extra == 6:                   # solo no caerse ni colgarse
            mal += rc not in (0, 1)
            continue
        for q in pags:
            _, caja, giro = a.pags[q - 1]
            debe = [float(x) for x in (caja[::-1] if giro % 180 else caja)]
            if sal.get(q) != debe:
                print("MAL", semilla, k, forma, extra, os.path.basename(exe), "pagina", q, sal.get(q, sal), debe)
                mal += 1
    os.remove(ruta)
    return mal


def recorre(a):
    """Rehace la lista de paginas leyendo a.obj."""
    a.pags, pila = [], [(a.raiz, None, 0)]
    while pila:
        q, caja, giro = pila.pop()
        d = a.obj[q]
        if "MediaBox" in d:
            caja = tuple(int(x) for x in d["MediaBox"][1:-1].split()[2:])
        giro = int(d.get("Rotate", giro))
        if "Kids" not in d:
            a.pags.append((q, caja, giro))
        else:
            pila += [(int(h.split()[0]), caja, giro) for h in reversed(d["Kids"][1:-1].split("R")[:-1])]


def justo():
    """Object streams que llenan justo la memoria: ni un byte detras (lo ve el binario con ASan, si esta)."""
    a = Arbol(random.Random(5), 9000, "cadena")
    a.justo = True
    ruta = os.path.join(p.TMP, "arbol_justo.pdf")
    with open(ruta, "wb") as f:
        f.write(a.pdf(37))
    asan = p.EXE.replace("fiuuboom", "fiuuboom_asan")
    pags, mal = [1, 4500, 9000], 0
    for exe in [p.EXE, p.UB] + [asan] * os.path.exists(asan):
        rc, sal = pide(exe, ruta, pags)
        for q in pags:
            _, caja, giro = a.pags[q - 1]
            if rc or sal.get(q) != [float(x) for x in (caja[::-1] if giro % 180 else caja)]:
                print("MAL justo", os.path.basename(exe), rc, q, sal.get(q, sal))
                mal += 1
    os.remove(ruta)
    return mal


if __name__ == "__main__":
    total = justo()
    for s in sys.argv[1:] or ["1"]:
        total += sum(caso(s, k) for k in range(35))
    print("arbol:", 35 * max(1, len(sys.argv) - 1) + 1, "casos,", total, "mal")
    sys.exit(total > 0)
