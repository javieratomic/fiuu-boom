"""Compara Fiuu-Boom con otros lectores de PDF Arena en el Enigma completo.

    python medir.py PASADAS SEMILLA nombre=orden [nombre=orden...]

Cada orden es la línea que va antes de «PDF LADO PREFIJO 1». Las pasadas van alternadas y en serie, y cada imagen se
compara con la respuesta que calcula la arena sin ningún lector. ARENA, como en pruebas.py; LIMITE, segundos por pasada.
El primero de la lista es el que se juzga: si falla o dibuja mal, acaba con un 1, con la tabla ya escrita.
"""
import json
import os
import shlex
import signal
import statistics as st
import subprocess
import sys

import numpy as np

import pruebas as p

LADO = 1008
RONDAS = int(os.environ.get("RONDAS", 100000))
LIMITE = int(os.environ.get("LIMITE", 90))  # el de la arena


def pasada(nombre, orden, pdf, esperada):
    pre = os.path.join(p.TMP, nombre)
    sal = pre + "_p1.ppm"
    if os.path.exists(sal):
        os.remove(sal)
    proc = subprocess.Popen([*orden, pdf, str(LADO), pre, "1"], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            start_new_session=True)
    try:
        out, err = proc.communicate(timeout=LIMITE)
    except subprocess.TimeoutExpired:
        if os.name == "nt":
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True)
        else:
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except (ProcessLookupError, PermissionError):  # macOS, si ya se estaba cerrando
                proc.kill()
        proc.communicate()
        return None, f"no termina en {LIMITE} s"
    for l in out.decode("utf-8", "replace").splitlines():
        try:
            d = json.loads(l)
        except ValueError:
            continue
        if proc.returncode == 0 and d.get("paso") == "pagina" and "s" in d and os.path.exists(sal):
            img = p.ppm(sal)
            return d["s"], "otro tamaño" if img.shape != esperada.shape else f"{np.abs(img - esperada).mean():.3f}"
    return None, "error: " + (out + err).decode("utf-8", "replace").strip()[-200:].replace("\n", " ")


if __name__ == "__main__":
    pasadas, semilla = int(sys.argv[1]), int(sys.argv[2])
    lectores = {a.split("=", 1)[0]: shlex.split(a.split("=", 1)[1]) for a in sys.argv[3:]}
    for orden in lectores.values():
        if os.path.exists(orden[0]):
            orden[0] = os.path.abspath(orden[0])
    pdf = p.genera(semilla, RONDAS)
    import arena
    import referencia as ref
    ref.N = LADO
    esperada = ref.con_sueltas(ref.ref_enigma(RONDAS, semilla), semilla, "enigma", 1)      # con las figuras sueltas
    esperada = np.floor(np.clip(esperada, 0, 1) * 255 + 0.5).astype(int)
    datos = {n: [] for n in lectores}
    for i in range(pasadas):
        nombres = list(lectores)
        for n in nombres[i % len(nombres):] + nombres[:i % len(nombres)]:
            if datos[n] and datos[n][0][0] is None:
                continue  # el que falla o no llega a tiempo no se repite
            datos[n].append(pasada(n, lectores[n], pdf, esperada))
            print(n, *datos[n][-1], flush=True)
    print(f"\nEnigma, {RONDAS} rondas, {LADO} px, semilla {semilla}, {os.cpu_count()} núcleos\n")
    print("| Lector | Mediana (s) | Mín. | Máx. | Pasadas válidas | Peor diferencia o fallo |\n|---|---|---|---|---|---|")
    for n, r in sorted(datos.items(), key=lambda x: st.median(v[0] or 1e9 for v in x[1])):
        s = [t for t, d in r if t is not None and d != "otro tamaño"]
        fallo = next((d for t, d in r if t is None or d == "otro tamaño"), None)
        peor = fallo or max((d for _, d in r), key=float)
        tiempos = f"{st.median(s):.2f} | {min(s):.2f} | {max(s):.2f}" if s else "- | - | -"
        print(f"| {n} | {tiempos} | {len(s)}/{pasadas} | {peor} |")
    nuestro = next(iter(lectores))
    malos = [d for s, d in datos[nuestro] if s is None or d == "otro tamaño" or float(d) > arena.UMBRAL_REF]
    if malos:
        print(f"\nMAL {nuestro} en enigma: {malos[0]}")
    sys.exit(bool(malos))
