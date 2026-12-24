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

    # Pocos procesos y que se renuevan: cada pagina pide bastante memoria
    corrientes.ProcessPoolExecutor = lambda n: cf.ProcessPoolExecutor(int(os.environ.get("PROCESOS", 3)), max_tasks_per_child=4)
    sys.argv = ["corrientes.py", "--semilla", semilla, "--out", out]
    rel = os.path.relpath         # en Windows no sabe ir de un disco a otro, y solo es para el mensaje
    os.path.relpath = lambda a, *b: a
    corrientes.main()
    os.path.relpath = rel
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
