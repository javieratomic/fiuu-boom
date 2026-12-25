"""Los monstruos con semillas nuevas: python semillas.py DESDE CUANTAS [monstruo...] [otro=orden]

Que ninguno falle, que pasen los testigos de la arena y, con otro lector de cotejo, que los dibujos se parezcan. Los
fallos que dependen de los numeros de una semilla no se ven probando siempre con la misma. ARENA, como en pruebas.py.
"""
import os
import shlex
import subprocess
import sys
import tempfile

import numpy as np

import comparar as co
import pruebas as p

RAPIDOS = ["fractal", "babel", "oraculo", "firmamento", "enigma", "guiones", "ovillo", "cebolla"]
UMBRAL = {"babel": 6, "guiones": 6, "ovillo": 25, "fractal": 8, "infinito": 14}      # con otro lector, no con la respuesta

if __name__ == "__main__":
    desde, n = int(sys.argv[1]), int(sys.argv[2])
    ms = [a for a in sys.argv[3:] if "=" not in a] or RAPIDOS
    otro = next((shlex.split(a.split("=", 1)[1]) for a in sys.argv[3:] if "=" in a), None)
    import arena
    import generar
    mal = total = 0
    for m in ms:
        for s in range(desde, desde + n):
            with tempfile.TemporaryDirectory(dir=os.path.join(p.AQUI, "salida")) as d:
                for _ in range(3):
                    if subprocess.run([sys.executable, os.path.join(p.ARENA, "generar.py"), m, "--semilla", str(s), "--out", d],
                                      capture_output=True).returncode == 0:
                        break
                lado, pdf = generar.lado_de(s), os.path.join(d, f"singularidad_{m}.pdf")
                for pag in co.PAGINAS.get(m, [1]):
                    total += 1
                    seg, t, img = co.pasada([p.EXE], pdf, lado, pag, os.path.join(d, "a"))
                    que = []
                    if img is None:
                        que.append(t)
                    else:
                        if m in arena.TESTIGOS and pag == 1:
                            r = arena.TESTIGOS[m](img.astype(np.uint8), s)
                            que += [r] if r else []
                        import figuras
                        if m in figuras.MONSTRUOS and figuras.con_figuras(s):      # la arena perdona una; aqui, ninguna
                            base, pf = None, pag
                            if m == "infinito":
                                import referencia
                                base, pf = referencia.base_infinito(s, pag, max(img.shape[:2])), 1
                            que += [f"figura {t} {v:.0%}" for t, _, v in figuras.fallos(img.astype(np.uint8), s, m, pf, base)
                                    if v > arena.SUELTAS_MAL]
                        if otro:
                            _, t2, b = co.pasada(otro, pdf, lado, pag, os.path.join(d, "b"))
                            if b is not None and b.shape == img.shape:
                                dif = np.abs(img.astype(int) - b.astype(int)).mean()
                                if dif > UMBRAL.get(m, 3):
                                    que.append(f"se aleja {dif:.1f} del otro lector")
                    if que:
                        mal += 1
                        print("MAL", m, "pagina", pag, "semilla", s, lado, "px:", "; ".join(que), flush=True)
    print(f"semillas nuevas: {total} dibujos, {mal} mal", flush=True)
    sys.exit(mal > 0)
