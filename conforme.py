"""Pasa a Fiuu-Boom las pruebas de conformidad de la arena: python conforme.py [SEMILLA] [prueba...]  (ARENA, como en pruebas.py)"""
import json
import os
import subprocess
import sys
import types
from concurrent.futures import ThreadPoolExecutor

import pruebas as p

if __name__ == "__main__":
    semilla = sys.argv[1] if len(sys.argv) > 1 else "4242"
    out = os.path.join(p.TMP, "conforme")
    subprocess.run([sys.executable, os.path.join(p.ARENA, "conforme.py"), "todos", "--semilla", semilla, "--out", out],
                   capture_output=True, check=True)
    datos = json.load(open(os.path.join(out, "objetivos.json")))
    man, tambien = datos["objetivos"], datos.get("tambien", {})
    import conforme as arena_conforme       # el de la arena: pruebas.py pone su carpeta delante
    if os.name == "nt":
        sys.modules.setdefault("fcntl", types.ModuleType("fcntl"))      # Windows no lo tiene, y aqui no hace falta
    import conformidad
    fallos = getattr(arena_conforme, "conforme_fallos", None)
    nombres = sys.argv[2:] or list(dict(arena_conforme.PRUEBAS))     # todas, tambien las que no son de un color

    def una(n):
        pdf = next(os.path.join(out, f) for f in os.listdir(out) if f.endswith(".pdf") and f[:-4].endswith(n))
        pags = [str(x) for x in (fallos.PAGINAS.get(n, [1]) if fallos else [1])]        # se juzga la ultima
        zonas = fallos.ZONAS.get(n) if fallos else None
        res = []
        for exe in (p.EXE, p.UB):
            try:
                rc, sal, img = p.dibuja(pdf, 1008, exe, n + os.path.basename(exe)[:11], pags=pags)
            except subprocess.TimeoutExpired:
                res.append((False, "cuelgue"))
                continue
            if img is None:
                res.append((False, f"rc {rc & 0xffffffff:x} " + sal.split('"error":')[-1].strip()[:90]))
                continue
            if n not in man:                 # JBIG2: varias casillas con un dibujo, cada una con una variante
                cas = conformidad.casillas_jbig2(n, int(semilla), img)
                malas = [v for v, d in cas if d > conformidad.UMBRAL_JBIG2]
                res.append((not malas, f"dif 0  {len(cas)} casillas" if not malas else f"fallan {len(malas)} de {len(cas)} casillas: {malas[:6]}"))
                continue
            h, w, _ = img.shape
            c = img[h // 4:h - h // 4, w // 4:w - w // 4].reshape(-1, 3).mean(axis=0)
            if zonas:
                c = conformidad.color_zonas(img, zonas)
            debe = min([man[n], *tambien.get(n, [])], key=lambda o: abs(c - o).mean())
            d = abs(c - debe).mean()
            res.append((d <= 16, f"dif {d:.1f}  sale {c.round().astype(int).tolist()} y debe ser {debe}"))
        return n, res
    with ThreadPoolExecutor(4) as ex:
        todos = list(ex.map(una, nombres))
    for n, (a, b) in todos:
        if not a[0] or not b[0] or not a[1].startswith("dif 0"):
            print("bien" if a[0] and b[0] else "MAL ", n, a[1], "" if a[1] == b[1] else "| con comprobaciones: " + b[1])
    bien = sum(a[0] and b[0] for _, (a, b) in todos)
    print(bien, "de", len(todos))
    sys.exit(int(bien) < len(todos))
