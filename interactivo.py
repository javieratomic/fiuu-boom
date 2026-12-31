"""Interactividad, con las cuentas de la arena (medir/interactividad.py), que solo corre en macOS.

    python interactivo.py SEMILLA VUELTAS nombre=orden [nombre=orden...]

Cuatro latencias y su nota de 0 a 1: pasar paginas del pergamino, la primera pagina, esa pagina a 4 veces el lado y el
abismo. El dibujo se comprueba igual que alli: lo que se aleja de la respuesta vale 0. La arena mide una vez; aqui, la
mediana de varias vueltas alternadas. ARENA, como en pruebas.py; MONSTRUOS, carpeta de los PDF; SIN_ABISMO=1, sin el.
"""
import glob
import json
import os
import shlex
import signal
import statistics as st
import subprocess
import sys

import numpy as np

import monstruos as mo
import pruebas as p


def ejecuta(cmd, limite):
    """Como interactividad.ejecutar_pasos, sin lo que es de macOS. La memoria no se vigila."""
    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, start_new_session=True)
    estado = "ok"
    try:
        sale, _ = proc.communicate(timeout=limite)
    except subprocess.TimeoutExpired:
        if os.name == "nt":
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True)
        else:
            os.killpg(proc.pid, signal.SIGKILL)
        sale, _ = proc.communicate()
        estado = "cuelgue"
    pasos = {}
    for l in sale.decode("utf-8", "replace").splitlines():
        try:
            d = json.loads(l)
        except ValueError:
            continue
        if "s" in d and d.get("paso") in ("abrir", "pagina"):
            pasos["abrir" if d["paso"] == "abrir" else d["n"]] = d["s"]
    if estado == "ok" and (proc.returncode < 0 or proc.returncode > 255):
        estado = "cierre"
    return estado, pasos


def main():
    semilla, vueltas = int(sys.argv[1]), int(sys.argv[2])
    lectores = {a.split("=", 1)[0]: shlex.split(a.split("=", 1)[1]) for a in sys.argv[3:]}
    for o in lectores.values():
        if os.path.exists(o[0]):
            o[0] = os.path.abspath(o[0])
    import arena
    import generar
    import interactividad as it
    import referencia
    os.makedirs(mo.MON, exist_ok=True)
    for m in ["pergamino"] + ([] if os.environ.get("SIN_ABISMO") else ["abismo"]):
        subprocess.run([sys.executable, os.path.join(p.ARENA, "generar.py"), m, "--semilla", str(semilla), "--out", mo.MON],
                       check=True, stdout=subprocess.DEVNULL)
    lado = generar.lado_de(semilla)
    referencia.N = lado
    for k in it.SCROLL_PAGS:
        f = os.path.join(p.TMP, f"ref{k}.ppm")
        a = (np.clip(referencia.ref_pergamino(semilla, k), 0, 1) * 255 + 0.5).astype(np.uint8)
        open(f, "wb").write(b"P6 %d %d 255\n" % (a.shape[1], a.shape[0]) + a.tobytes())
    it.PERGAMINO = os.path.join(mo.MON, "singularidad_pergamino.pdf")
    it.ABISMO = os.path.join(mo.MON, "singularidad_abismo.pdf")
    arena.ruta_referencia = lambda pdf, n, s: os.path.join(p.TMP, f"ref{n}.ppm")

    def correr(lector, fichero, paginas, px, limite, revisar=None):
        if not os.path.exists(fichero):
            return ("ok", {}) if revisar is None else ("ok", {}, None)
        pre = os.path.join(p.TMP, f"i{list(lectores).index(lector)}")
        estado, pasos = ejecuta([*lectores[lector], fichero, str(px), pre, *map(str, paginas)], limite)
        visto = revisar(pre) if revisar else None
        for f in glob.glob(pre + "_p*.ppm"):
            os.remove(f)
        return (estado, pasos) if revisar is None else (estado, pasos, visto)
    it.correr = correr
    arena.semilla_de_ruta = lambda r: semilla
    generar.lado_ronda = lambda s: lado
    arena._generar = lambda: generar
    arena.maquina = lambda: ""                   # pregunta a macOS
    arena.contexto = lambda cmd: {}              # y esto, la carga: en Windows no la hay
    if os.environ.get("SIN_ABISMO"):
        it.SUBPRUEBAS.pop("gigante")
    regs = {n: [] for n in lectores}
    for i in range(vueltas):
        ns = list(lectores)
        for n in ns[i % len(ns):] + ns[:i % len(ns)]:
            r = it.medir_lector(n, 60)
            regs[n].append(r)
            print(n, {k: r.get(k) for k in ("salto_ms", "scroll_ms", "zoom_ms", "gigante_ms", "dibujo", "dif_zoom")}, flush=True)
    filas = []
    for n, rs in regs.items():
        r = dict(rs[0], dibujo={k: v for x in rs for k, v in (x["dibujo"] or {}).items()})
        for k in it.SUBPRUEBAS:
            v = [x[k + "_ms"] for x in rs]
            r[k + "_ms"] = None if None in v else st.median(v)
        # solo lo nuestro: los PDF de internet, que en la arena pesan tres cuartos, aqui no se miden
        notas = {k: 0.0 if k in r["dibujo"] else it.nota(r[k + "_ms"], it.SUBPRUEBAS[k][1], it.SUBPRUEBAS[k][2]) for k in it.SUBPRUEBAS}
        media = sum(notas.values()) / len(notas)
        dif = max((d for x in rs for d in [*x["dif_paginas"].values(), x["dif_zoom"]] if d is not None), default=None)
        filas.append((-media, n, r, notas, dif))
    print(f"\n### Interactividad sin corpus de internet · {lado} px, semilla {semilla}, {os.cpu_count()} núcleos, {vueltas} vueltas\n")
    nom = {"scroll": "Pasar páginas", "salto": "Primera página", "zoom": "Zoom a 4×", "gigante": "Abismo"}
    print("| Lector | Nota | " + " | ".join(nom[k] for k in it.SUBPRUEBAS) + " | Diferencia (0-255) |\n|---|---" + "|---" * (len(it.SUBPRUEBAS) + 1) + "|")
    for m, n, r, notas, dif in sorted(filas, key=lambda x: x[:2]):
        c = [("-" if r[k + "_ms"] is None else f"{r[k + '_ms']:.1f} ({notas[k]:.2f})") + (" MAL" if k in r["dibujo"] else "") for k in it.SUBPRUEBAS]
        print(f"| {n} | {-m:.2f} | " + " | ".join(c) + f" | {dif} |")


if __name__ == "__main__":
    main()
