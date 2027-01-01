"""Un monstruo de la arena, dibujado por varios lectores en la misma máquina, como lo mide la arena.

    python comparar.py MONSTRUO SEMILLA PASADAS nombre=orden [nombre=orden...]

Genera el PDF con esa semilla y lo dibuja al lado de su ronda (992 o 1008 px). Las pasadas van alternadas y en serie; el
que falla o no llega a tiempo no se repite. El tiempo es el que da cada lector, abrir más dibujar, y al lado va el del
proceso entero, que nadie declara. Cada imagen se compara con la respuesta de la arena y pasa por su testigo.
ARENA, como en pruebas.py; MONSTRUOS, carpeta de los PDF; LIMITE, segundos por proceso (90); MEMORIA, GB por proceso (12; solo se vigila en Linux);
SIN_REF=1, sin calcular la respuesta, que en algunos tarda minutos.

El primero de la lista es el que se juzga: si falla o dibuja mal, acaba con un 1, con la tabla ya escrita.
"""
import json
import os
import shlex
import signal
import statistics as st
import subprocess
import sys
import time

import numpy as np

import monstruos as mo
import pruebas as p

LIMITE = int(os.environ.get("LIMITE", 90))
MEMORIA = float(os.environ.get("MEMORIA", 12))
PAGINAS = {"infinito": [1, 982335, 999999], "babel": [1, 2]}


def ocupa(grupo):
    """GB que ocupan los procesos de un grupo (Linux; en otros sistemas, 0)."""
    kb = 0
    for d in os.listdir("/proc") if sys.platform == "linux" else []:
        try:
            if d.isdigit() and os.getpgid(int(d)) == grupo:
                kb += sum(int(l.split()[1]) for l in open(f"/proc/{d}/status") if l.startswith("RssAnon"))
        except (OSError, ValueError):
            pass
    return kb / 2 ** 20


def pasada(orden, pdf, lado, pag, pre, detalle=None):
    """(segundos que declara, segundos del proceso, imagen) o (None, motivo, None)."""
    sal = f"{pre}_p{pag}.ppm"
    if os.path.exists(sal):
        os.remove(sal)
    t = time.perf_counter()
    proc = subprocess.Popen([*orden, pdf, str(lado), pre, str(pag)], stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            start_new_session=True)
    motivo = None
    while motivo is None:
        try:
            out, err = proc.communicate(timeout=0.5)
            break
        except subprocess.TimeoutExpired:
            if time.perf_counter() - t > LIMITE:
                motivo = f"no termina en {LIMITE} s"
            elif ocupa(proc.pid) > MEMORIA:
                motivo = f"pasa de {MEMORIA:g} GB de memoria"
    if motivo:
        if os.name == "nt":
            subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True)
        else:
            try:
                os.killpg(proc.pid, signal.SIGKILL)
            except (ProcessLookupError, PermissionError):  # macOS, si ya se estaba cerrando
                proc.kill()
        proc.communicate()
        return None, motivo, None
    t = time.perf_counter() - t
    abrir, pagina, fallo = 0, None, ""
    for l in out.decode("utf-8", "replace").splitlines():
        try:
            d = json.loads(l)
        except ValueError:
            continue
        fallo = d.get("error", fallo)
        if d.get("paso") == "abrir":
            abrir = d.get("s", 0)
        elif d.get("paso") == "pagina":
            pagina = d.get("s")
    if proc.returncode or pagina is None or fallo or not os.path.exists(sal):
        motivo = fallo or err.decode("utf-8", "replace").strip()[-120:] or "sin imagen"
        return None, f"error ({proc.returncode}): " + " ".join(motivo.replace("|", "/").split()), None
    if detalle is not None:
        detalle.update(abrir=abrir, pagina=pagina, total=abrir + pagina, proceso=t)
    return abrir + pagina, t, p.ppm(sal)


def cotejar(a, ref, testigo, semilla):
    dif, tes = None, "-"
    if ref is not None:
        dif = float("inf") if a.shape != ref.shape else float(np.abs(a.astype(int) - ref.astype(int)).mean())
    if testigo is not None:
        try:
            malo = testigo(a.astype(np.uint8), semilla)
            tes = "MAL: " + malo if malo else "bien"
        except Exception as e:
            tes = f"sin comprobar ({type(e).__name__}: {e})"
    return dif, tes


def main():
    m, semilla, pasadas = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
    lectores = {a.split("=", 1)[0]: shlex.split(a.split("=", 1)[1]) for a in sys.argv[4:]}
    for orden in lectores.values():
        if os.path.exists(orden[0]):
            orden[0] = os.path.abspath(orden[0])
    os.makedirs(mo.MON, exist_ok=True)
    subprocess.run([sys.executable, os.path.join(p.ARENA, "generar.py"), m, "--semilla", str(semilla), "--out", mo.MON],
                   check=True, stdout=subprocess.DEVNULL)
    import arena
    import generar
    lado = mo.LADO = generar.lado_de(semilla)
    pdf = os.path.join(mo.MON, f"singularidad_{m}.pdf")
    tabla, malos = [], []
    for pag in PAGINAS.get(m, [1]):
        datos = {n: [] for n in lectores}
        ref = None if os.environ.get("SIN_REF") else mo.respuesta(m, pag, semilla)
        testigo = arena.TESTIGOS.get(m) if pag == 1 else None
        for i in range(pasadas):
            nombres = list(lectores)
            for k, n in enumerate(nombres[i % len(nombres):] + nombres[:i % len(nombres)]):
                if datos[n] and datos[n][0][0] is None:
                    continue
                s, t, im = pasada(lectores[n], pdf, lado, pag, os.path.join(p.TMP, f"l{nombres.index(n)}"))
                dif, tes = cotejar(im, ref, testigo, semilla) if im is not None else (None, "-")
                datos[n].append((s, t, dif, tes))
                print(f"{m}:{pag}", n, s, t, flush=True)
        for n, r in datos.items():
            s = [x[0] for x in r if x[0] is not None]
            if len(s) < len(r):
                motivo = next(x[1] for x in r if x[0] is None)
                if n == next(iter(lectores)):
                    malos.append(f"p{pag}: {motivo}")
                tabla.append((pag, 1e9, f"| {m} p{pag} | {n} | - | - | - | - | {motivo} |"))
                continue
            peor = max((x[2] for x in r if x[2] is not None), default=None)
            dif = "-" if peor is None else "otro tamaño" if peor == float("inf") else f"{peor:.2f}"
            tes = next((x[3] for x in r if x[3] not in ("-", "bien")), r[0][3])
            if n == next(iter(lectores)):
                lejos = m in arena.CON_UMBRAL_REF and peor is not None and peor > arena.UMBRALES_REF.get(m, arena.UMBRAL_REF)
                if lejos or dif == "otro tamaño" or tes not in ("-", "bien"):
                    malos.append(f"p{pag}: diferencia {dif}, testigo {tes}")
            tabla.append((pag, st.median(s), f"| {m} p{pag} | {n} | {st.median(s):.3f} | {min(s):.3f}-{max(s):.3f} | "
                          f"{st.median(x[1] for x in r):.2f} | {dif} | {tes} |"))
    print(f"\n### {m}: {lado} px, semilla {semilla}, {os.cpu_count()} núcleos, {pasadas} pasadas\n")
    print("| Página | Lector | Mediana (s) | Mín.-máx. | Proceso (s) | Peor diferencia (0-255) | Testigo |\n|---|---|---|---|---|---|---|")
    for x in sorted(tabla, key=lambda x: x[:2]):
        print(x[2])
    if malos:
        print(f"\nMAL {next(iter(lectores))} en {m}, " + "; ".join(malos))
    sys.exit(bool(malos))


if __name__ == "__main__":
    main()
