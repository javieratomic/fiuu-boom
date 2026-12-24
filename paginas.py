"""Las páginas corrientes de la arena (corrientes.py), con su juez: python paginas.py [SEMILLA]   (ARENA, como en pruebas.py)

Hace falta un clon de la arena del 24-12-2026 o posterior. PROCESOS: cuántos a la vez al generarlas (3; piden memoria).
"""
import concurrent.futures as cf
import json
import os
import subprocess
import sys

import numpy as np

import pruebas as p

if __name__ == "__main__":
    import corrientes
    semilla = sys.argv[1] if len(sys.argv) > 1 else "4242"
    out = os.path.join(p.TMP, "corrientes")

    os.makedirs(out, exist_ok=True)
    # Por tandas, cada una en un proceso que acaba: cada pagina pide bastante memoria
    todas = range(len(corrientes.plan()))
    orden = "import sys; sys.path.insert(0, sys.argv[1]); import corrientes as c; [c._una((int(sys.argv[2]), int(i), sys.argv[3])) for i in sys.argv[4:]]"
    with cf.ThreadPoolExecutor(int(os.environ.get("PROCESOS", 3))) as ex:
        for r in ex.map(lambda t: subprocess.run([sys.executable, "-c", orden, p.ARENA, semilla, out, *map(str, t)]).returncode,
                        [todas[i:i + 8] for i in range(0, len(todas), 8)]):
            assert r == 0, "no se han podido generar"
    plan = corrientes.plan()

    def una(i):
        ref = p.ppm(os.path.join(out, f"p{i:02d}.ppm"))
        try:
            rc, sal, img = p.dibuja(os.path.join(out, f"p{i:02d}.pdf"), max(ref.shape[:2]), p.EXE, f"c{i}", 30)
        except subprocess.TimeoutExpired:
            return i, 100, "cuelgue"
        if img is None or img.shape != ref.shape:
            return i, 100, sal[-90:] if img is None else "otro tamaño"
        return i, 100 * corrientes.distintos(img.astype(np.uint8), ref.astype(np.uint8)), ""
    with cf.ThreadPoolExecutor(4) as ex:
        res = list(ex.map(una, range(len(plan))))
    umbral = 2.5                 # el de la arena para las mas exigentes
    mal = [(i, round(d, 2), plan[i][0], m) for i, d, m in res if d > umbral]
    for x in mal:
        print("MAL", *x)
    print(f"paginas: {len(res)}, {len(mal)} mal; la peor, {max(d for _, d, _ in res):.2f} % de bloques distintos")
    sys.exit(bool(mal))
