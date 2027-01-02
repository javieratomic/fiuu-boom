"""Dos versiones, mismos PDF y equipo. Requiere ARENA igual que comparar.py.

    python comparar_versiones.py bin/anterior bin/fiuuboom [--solo babel guiones]
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
from statistics import median
import subprocess
import sys
import tempfile

import numpy as np

import comparar
import pruebas as p


class RangoRGB:
    """Valores observados en cada canal de cada píxel, sin promediar zonas."""
    def __init__(self):
        self.bajo = self.alto = None

    def incluir(self, img):
        if self.bajo is None:
            self.bajo, self.alto = img.copy(), img.copy()
        else:
            np.minimum(self.bajo, img, out=self.bajo)
            np.maximum(self.alto, img, out=self.alto)

    def contraste(self, rama):
        # Solo puede variar un nivel, en el mismo canal, y ambos valores han de
        # haberse visto en la base. Si la base es estable se exige igualdad exacta.
        ancho = self.alto - self.bajo
        conjunto = np.maximum(self.alto, rama.alto) - np.minimum(self.bajo, rama.bajo)
        fuera = (rama.bajo < self.bajo) | (rama.alto > self.alto)
        ejemplos = []
        for i in np.flatnonzero(fuera if fuera.any() else ancho)[:12]:
            y, x, canal = np.unravel_index(i, ancho.shape)
            ejemplos.append(dict(x=int(x), y=int(y), canal="RGB"[canal],
                                 base=[int(self.bajo.flat[i]), int(self.alto.flat[i])],
                                 rama=[int(rama.bajo.flat[i]), int(rama.alto.flat[i])]))
        return dict(canales_base=int(np.count_nonzero(ancho)),
                    canales_rama=int(np.count_nonzero(rama.alto - rama.bajo)),
                    salto_base=int(ancho.max()), salto_conjunto=int(conjunto.max()),
                    fuera=int(np.count_nonzero(fuera)), ejemplos=ejemplos,
                    valido=bool(not fuera.any() and ancho.max() <= 1))


def controles(archivo, datos):
    """Solo huellas de la referencia, del mismo entorno y la misma ronda."""
    registro = json.loads(archivo.read_text(encoding="utf-8"))
    if (registro["base"], registro["arena"]) != (os.environ.get("BASE"), os.environ.get("ARENA_COMMIT")):
        return {}
    firmas = {}
    for muestra in registro["muestras"]:
        if all(datos[k] == muestra[k] for k in ("equipo", "cpu", "nucleos", "semilla", "lado")):
            for caso, lista in muestra["huellas"].items():
                firmas.setdefault(caso, set()).update(lista)
    return firmas


def reproducida(rgb, huellas, conocidas):
    """Exigir una imagen común en vivo y todas las imágenes de la rama en la base."""
    base, rama = set(huellas["base"]), set(huellas["rama"])
    return (not rgb["valido"] and rgb["salto_base"] == 1 and rgb["salto_conjunto"] == 1 and
            bool(base & rama) and bool(base & conocidas) and rama <= base | conocidas)


def medir(lectores, pdf, m, pag, lado, semilla, vueltas, testigo=None, conocidas=frozenset()):
    pares = []
    referencia = None
    rangos = {n: RangoRGB() for n in lectores}
    huellas = {n: set() for n in lectores}

    def muestra(nombre):
        dato = {}
        s, t, img = comparar.pasada([lectores[nombre]], pdf, lado, pag, os.path.join(p.TMP, nombre), dato)
        if s is None:
            raise RuntimeError(f"{m} p{pag} {nombre}: {t}")
        img = img.astype(np.uint8)
        if testigo:
            fallo = testigo(img, semilla)
            if fallo:
                raise RuntimeError(f"{m} p{pag} {nombre}: {fallo}")
        if referencia is not None and img.shape != referencia.shape:
            raise RuntimeError(f"{m} p{pag} {nombre}: tamaño distinto")
        rangos[nombre].incluir(img)
        huellas[nombre].add(hashlib.sha256(img.tobytes()).hexdigest())
        return dato, img

    # El primer par carga archivos y bibliotecas. Los demás se miden en orden AB, BA.
    for i in range(-1, vueltas):
        par = {}
        for nombre in (reversed(lectores) if i % 2 else lectores):
            dato, img = muestra(nombre)
            if referencia is None:
                referencia = img
            dato["iguales"] = bool(np.array_equal(img, referencia))
            if not dato["iguales"]:
                dato["diferencia"] = float(np.abs(img.astype(int) - referencia).mean())
            par[nombre] = dato
        if i >= 0:
            pares.append(par)
    resumen = {k: {n: median(par[n][k] for par in pares) for n in lectores}
               for k in ("abrir", "pagina", "total", "proceso")}
    cocientes = [par["rama"]["total"] / par["base"]["total"] for par in pares]
    r = resumen["total"]
    aviso = median(cocientes) > 1.05 and r["rama"] - r["base"] > 0.001
    # Control adicional sin tocar los tiempos ni descartar ninguna imagen. El
    # reparto entre hilos puede cambiar el último bit del redondeo en la base.
    rgb = rangos["base"].contraste(rangos["rama"])
    controles = 0
    while (rgb["fuera"] and rgb["salto_base"] <= 1 and controles < 24 and controles * r["base"] < 45
           and not reproducida(rgb, huellas, conocidas)):
        muestra("base")
        controles += 1
        rgb = rangos["base"].contraste(rangos["rama"])
    return dict(pdf=m, pagina=pag, testigo=bool(testigo), medianas=resumen,
                razon_pareada=median(cocientes), revisar=aviso, pares=pares,
                historica=reproducida(rgb, huellas, conocidas),
                iguales=rgb["valido"] and not rgb["canales_base"], rgb=rgb, controles=controles,
                sha256={n: sorted(h) for n, h in huellas.items()})


def main():
    import arena
    import generar

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base", type=Path)
    parser.add_argument("rama", type=Path)
    parser.add_argument("--semilla", type=int, default=815199801)
    parser.add_argument("--vueltas", type=int, default=6)
    parser.add_argument("--solo", nargs="+", choices=arena.PDFS)
    parser.add_argument("--salida", type=Path, default=Path("salida/pares.json"))
    parser.add_argument("--controles", type=Path, help="Huellas completas de la base en otras ejecuciones")
    args = parser.parse_args()
    if args.vueltas < 2 or args.vueltas % 2:
        parser.error("Las vueltas deben ser positivas y pares")
    lectores = {"base": args.base.resolve(strict=True), "rama": args.rama.resolve(strict=True)}
    lado = generar.lado_de(args.semilla)
    datos = dict(lado=lado, semilla=args.semilla, vueltas=args.vueltas, equipo=platform.platform(),
                 cpu=platform.machine(), nucleos=os.cpu_count(), commit=os.environ.get("GITHUB_SHA"), casos=[])
    historico = controles(args.controles, datos) if args.controles else {}
    args.salida.parent.mkdir(exist_ok=True, parents=True)
    print(f"### {datos['equipo']} · {lado} px · semilla {args.semilla} · {args.vueltas} pares")
    print("\n| Caso | Base (s) | Rama (s) | Variación por pares | RGB |")
    print("|---|---:|---:|---:|:---:|")
    for m in args.solo or arena.PDFS:
        # Un único documento en disco cada vez, incluido el gigapíxel.
        with tempfile.TemporaryDirectory(dir=p.TMP) as carpeta:
            subprocess.run([sys.executable, os.path.join(p.ARENA, "generar.py"), m,
                            "--semilla", str(args.semilla), "--out", carpeta],
                           check=True, stdout=subprocess.DEVNULL)
            pdf = Path(carpeta) / f"singularidad_{m}.pdf"
            for nombre, _, paginas in arena.SESIONES:
                if nombre != m:
                    continue
                for pag in paginas:
                    testigo = arena.TESTIGOS.get(m) if pag == 1 else None
                    caso = medir(lectores, pdf, m, pag, lado, args.semilla, args.vueltas,
                                 testigo, historico.get(f"{m}:{pag}", set()))
                    datos["casos"].append(caso)
                    t = caso["medianas"]["total"]
                    rgb = caso["rgb"]
                    estado = ("idéntico" if caso["iguales"] else
                              "reproducido en la base histórica (SHA-256)" if caso["historica"] else
                              f"variación ya presente en {rgb['canales_base']} canales" if rgb["valido"]
                              else f"revisar ({rgb['fuera']} canales nuevos, salto base {rgb['salto_base']})")
                    print(f"| {m} p{pag} | {t['base']:.6f} | {t['rama']:.6f} | "
                          f"{caso['razon_pareada'] - 1:+.2%} | {estado} |", flush=True)
                    args.salida.write_text(json.dumps(datos, indent=1), encoding="utf-8")
    print()
    for k in ("pagina", "total", "proceso"):
        a, b = [sum(x["medianas"][k][n] for x in datos["casos"]) for n in lectores]
        print(f"Suma de medianas ({k}) {a:.4f} s → {b:.4f} s ({b/a - 1:+.2%})\n")
    for caso in datos["casos"]:
        if caso["revisar"]:
            print(f"::warning::Revisar tiempo de {caso['pdf']} p{caso['pagina']} (más de 5 % y 1 ms)")
    if any(not c["rgb"]["valido"] and not c["historica"] for c in datos["casos"]):
        raise SystemExit("Hay píxeles nuevos o la base varía más de un nivel por canal")


if __name__ == "__main__":
    main()
