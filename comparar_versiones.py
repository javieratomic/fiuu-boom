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
import arena
import generar


def medir(lectores, pdf, m, pag, lado, semilla, vueltas):
    pares = []
    referencia = None
    testigo = arena.TESTIGOS.get(m) if pag == 1 else None
    # El primer par carga archivos y bibliotecas. Los demás se miden en orden AB, BA.
    for i in range(-1, vueltas):
        par = {}
        for nombre in (reversed(lectores) if i % 2 else lectores):
            dato = {}
            s, t, img = comparar.pasada([lectores[nombre]], pdf, lado, pag, os.path.join(p.TMP, nombre), dato)
            if s is None:
                raise RuntimeError(f"{m} p{pag} {nombre}: {t}")
            img = img.astype(np.uint8)
            if referencia is None:
                referencia = img
            if testigo:
                fallo = testigo(img, semilla)
                if fallo:
                    raise RuntimeError(f"{m} p{pag} {nombre}: {fallo}")
            if img.shape != referencia.shape:
                raise RuntimeError(f"{m} p{pag} {nombre}: tamaño distinto")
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
    return dict(pdf=m, pagina=pag, testigo=bool(testigo), medianas=resumen,
                razon_pareada=median(cocientes), revisar=aviso, pares=pares,
                iguales=all(d["iguales"] for par in pares for d in par.values()),
                sha256=hashlib.sha256(referencia.tobytes()).hexdigest())


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("base", type=Path)
    parser.add_argument("rama", type=Path)
    parser.add_argument("--semilla", type=int, default=815199801)
    parser.add_argument("--vueltas", type=int, default=6)
    parser.add_argument("--solo", nargs="+", choices=arena.PDFS)
    parser.add_argument("--salida", type=Path, default=Path("salida/pares.json"))
    args = parser.parse_args()
    if args.vueltas < 2 or args.vueltas % 2:
        parser.error("Las vueltas deben ser positivas y pares")
    lectores = {"base": args.base.resolve(strict=True), "rama": args.rama.resolve(strict=True)}
    lado = generar.lado_de(args.semilla)
    datos = dict(lado=lado, semilla=args.semilla, vueltas=args.vueltas, equipo=platform.platform(),
                 cpu=platform.machine(), nucleos=os.cpu_count(), commit=os.environ.get("GITHUB_SHA"), casos=[])
    args.salida.parent.mkdir(exist_ok=True, parents=True)
    print(f"### {datos['equipo']} · {lado} px · semilla {args.semilla} · {args.vueltas} pares")
    print("\n| Caso | Base (s) | Rama (s) | Variación por pares | RGB idéntico |")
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
                    caso = medir(lectores, pdf, m, pag, lado, args.semilla, args.vueltas)
                    datos["casos"].append(caso)
                    t = caso["medianas"]["total"]
                    print(f"| {m} p{pag} | {t['base']:.6f} | {t['rama']:.6f} | "
                          f"{caso['razon_pareada'] - 1:+.2%} | {'sí' if caso['iguales'] else 'NO'} |", flush=True)
                    args.salida.write_text(json.dumps(datos, indent=1), encoding="utf-8")
    print()
    for k in ("pagina", "total", "proceso"):
        a, b = [sum(x["medianas"][k][n] for x in datos["casos"]) for n in lectores]
        print(f"Suma de medianas ({k}) {a:.4f} s → {b:.4f} s ({b/a - 1:+.2%})\n")
    for caso in datos["casos"]:
        if caso["revisar"]:
            print(f"::warning::Revisar tiempo de {caso['pdf']} p{caso['pagina']} (más de 5 % y 1 ms)")
    if any(not c["iguales"] for c in datos["casos"]):
        raise SystemExit("Hay diferencias de píxeles entre pasadas o versiones")


if __name__ == "__main__":
    main()
