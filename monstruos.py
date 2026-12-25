"""Los monstruos de la arena, uno a uno: tiempo, diferencia con la respuesta calculada y testigos antitrampa.

    python monstruos.py [opciones] monstruo[:pagina]...      p. ej.  python monstruos.py oraculo babel:2 infinito:999999
      --pasadas N   repite la medida (por defecto 1)          --sin-ref   no calcula respuestas que no esten guardadas
      --exe RUTA    otro lector con el protocolo de la arena  --semilla S (por defecto 55)

ARENA, como en pruebas.py. Los PDF (python $ARENA/generar.py todos --semilla S --out $MONSTRUOS) y las respuestas, que
tardan minutos y se guardan, van en la carpeta MONSTRUOS (por defecto, salida/monstruos). LIMITE: segundos (90).
"""
import argparse
import json
import os
import statistics
import subprocess
import sys
import time

import numpy as np

import pruebas as p

LADO = 1008
MON = os.environ.get("MONSTRUOS", os.path.join(p.AQUI, "salida", "monstruos"))
TODOS = ["fractal", "gigapixel", "abismo", "malla", "infinito:1", "infinito:982335", "infinito:999999", "babel:1", "babel:2",
         "oraculo", "firmamento", "enigma", "guiones", "ovillo", "cebolla", "helipuerto"]


def lado(m, s):
    """El lado de la ronda de esa semilla (992 o 1008): babel, guiones y ovillo están hechos a su medida, y la arena dibuja
    todos a ese."""
    import generar
    return generar.lado_de(s)


def respuesta(m, pag, s, calcula=True):
    """La respuesta de la arena (0-255), o None si ese monstruo no tiene (malla y abismo)."""
    import figuras
    con = m in figuras.MONSTRUOS and figuras.con_figuras(s)
    f = os.path.join(MON, f"ref_{m}_{pag}_{s}{'_%d' % lado(m, s) if m == 'babel' or lado(m, s) != 1008 else ''}{'_fig' if con else ''}.npy")
    if os.path.exists(f):
        return np.load(f)
    if not calcula or m in ("malla", "abismo"):
        return None
    import referencia as r
    r.N = lado(m, s)
    t = time.time()
    a = {"babel": lambda: r.ref_babel(pag == 2, True, semilla=s), "oraculo": lambda: r.ref_oraculo(semilla=s),
         "firmamento": lambda: r.ref_firmamento(s), "enigma": lambda: r.ref_enigma(semilla=s),
         "guiones": lambda: r.ref_guiones(s), "ovillo": lambda: r.ref_ovillo(s), "cebolla": lambda: r.ref_cebolla(semilla=s),
         "helipuerto": lambda: r.ref_helipuerto(semilla=s), "infinito": lambda: r.ref_infinito(s, pag),
         "fractal": lambda: r.ref_fractal(s), "gigapixel": lambda: r.ref_gigapixel(s)}[m]()
    a, alfa = a if isinstance(a, tuple) else (a, None)      # la del infinito dice también dónde hay algo pintado
    a = r.con_sueltas(a, s, m, pag, alfa)    # con las figuras sueltas, si las lleva
    a = (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)
    np.save(f, a)
    print(f"   (respuesta de {m} calculada en {time.time() - t:.0f} s)", flush=True)
    return a


def dibuja(exe, m, pag, limite, px=LADO):
    pre = os.path.join(p.TMP, m)
    sal = f"{pre}_p{pag}.ppm"
    if os.path.exists(sal):
        os.remove(sal)
    try:
        r = subprocess.run([exe, os.path.join(MON, f"singularidad_{m}.pdf"), str(px), pre, str(pag)], capture_output=True,
                           timeout=limite)
    except subprocess.TimeoutExpired:
        return None, None, f"no termina en {limite} s"
    s, err, abre = None, f"rc {r.returncode & 0xffffffff:x}", 0
    for l in r.stdout.decode("latin1").splitlines():
        try:
            d = json.loads(l)
        except ValueError:
            continue
        abre = d.get("s", abre) if d.get("paso") == "abrir" else abre
        s = d.get("s", s) if d.get("paso") == "pagina" else s
        err = d.get("error", err)
    return (s, abre), (p.ppm(sal) if os.path.exists(sal) else None), err


if __name__ == "__main__":
    a = argparse.ArgumentParser()
    a.add_argument("monstruos", nargs="*", default=TODOS)
    a.add_argument("--pasadas", type=int, default=1)
    a.add_argument("--sin-ref", action="store_true")
    a.add_argument("--exe", default=p.EXE)
    a.add_argument("--semilla", type=int, default=55)
    a = a.parse_args()
    for mp in a.monstruos or TODOS:
        m, _, pag = mp.partition(":")
        pag = int(pag or 1)
        ts, img, err = [], None, ""
        for _ in range(a.pasadas):
            t, img, err = dibuja(a.exe, m, pag, int(os.environ.get("LIMITE", 90)), lado(m, a.semilla))
            if img is None:
                break
            ts.append(t)
        if img is None:
            print(f"{mp:<18} {err}", flush=True)
            continue
        txt = f"{mp:<18} {statistics.median(t[0] for t in ts):8.3f} s  (abrir {ts[-1][1]:.3f})"
        ref = respuesta(m, pag, a.semilla, not a.sin_ref)
        if ref is not None:
            h, w = min(img.shape[0], ref.shape[0]), min(img.shape[1], ref.shape[1])
            txt += f"  dif {np.abs(img[:h, :w] - ref[:h, :w].astype(int)).mean():6.2f}"
        import arena
        if m in arena.TESTIGOS and pag == 1:
            malo = arena.TESTIGOS[m](img.astype(np.uint8), a.semilla)
            txt += "  testigo " + ("MAL: " + malo if malo else "bien")
        import figuras
        if m in figuras.MONSTRUOS and figuras.con_figuras(a.semilla):
            base, pf = None, pag
            if m == "infinito":
                import referencia
                base, pf = referencia.base_infinito(a.semilla, pag, max(img.shape[:2])), 1
            mal = [f"{t}{' (debajo)' if d else ''} {v:.0%}" for t, d, v in
                   figuras.fallos(img.astype(np.uint8), a.semilla, m, pf, base) if v > arena.SUELTAS_MAL]
            txt += "  figuras " + ("MAL: " + ", ".join(mal) if mal else "bien")
        print(txt, flush=True)
        open(os.path.join(p.AQUI, "salida", f"{m}_{pag}.ppm"), "wb").write(
            b"P6 %d %d 255\n" % (img.shape[1], img.shape[0]) + img.astype(np.uint8).tobytes())
