"""El Enigma a medias entre el procesador y la grafica, contra el procesador solo, pixel a pixel.

    python grafica.py [SEMILLAS] [RONDAS]

En un Mac se prueba con su grafica (Metal); en Windows (ZIG, como en compila.sh), con una de mentira que hace las mismas
cuentas con las mismas tablas. Se compilan variantes en salida/: con la grafica quitada, que es la que manda; tal cual;
con los demas hilos frenados, para que casi todo lo haga ella; y con averias: que no se abra, que falle, que no vuelva.
ARENA, como en pruebas.py.
"""
import os
import random
import re
import shutil
import subprocess
import sys

import pruebas as p

MAC = sys.platform == "darwin"
SAL = os.path.join(p.AQUI, "salida", "grafica")
MOTOR = "metal_macos.rpgle" if MAC else "metal_windows.rpgle"
# los demas hilos se duermen un poco con cada trozo mientras vive el de la grafica
FRENO = "    if grVive;\n      duerme(%s);\n    endif;\n    nT = 0;\n"


def variante(nombre, *cambios):
    """Compila una copia del lector con cambios (fichero, viejo, nuevo) y devuelve su ruta."""
    d = os.path.join(SAL, nombre)
    shutil.rmtree(d, ignore_errors=True)
    shutil.copytree(os.path.join(p.AQUI, "rpg"), os.path.join(d, "rpg"))
    if not MAC:
        shutil.copy(os.path.join(d, "rpg", "metal_prueba.rpgle"), os.path.join(d, "rpg", MOTOR))
    for f, viejo, nuevo in [("grafica.rpgle", r"dcl-c GR_CUENTAS \d+;", "dcl-c GR_CUENTAS 1000;"),
                            ("trozos.rpgle", r"dcl-c TZ_MINIMO \d+;", "dcl-c TZ_MINIMO 4000;"), *cambios]:
        ruta = os.path.join(d, "rpg", f)
        with open(ruta, encoding="utf-8") as h:
            s, n = re.subn(viejo, lambda _: nuevo, h.read())
        assert n == 1, (f, viejo, n)
        with open(ruta, "w", encoding="utf-8", newline="\n") as h:
            h.write(s)
    c, exe = os.path.join(d, "f.c"), os.path.join(d, "f.exe")
    so = "macos" if MAC else "windows"
    subprocess.run([sys.executable, os.path.join(p.AQUI, "rpgc.py"), os.path.join(d, "rpg", "fiuuboom.rpgle"), c],
                   check=True, env={**os.environ, "SO": so})
    orden = ["cc", "-mcpu=apple-m1"] if MAC else [os.environ["ZIG"], "cc", "-march=native", "-fno-sanitize=all"]
    subprocess.run([*orden, "-O3", "-w", "-fno-strict-aliasing", "-fwrapv", c, "-o", exe, "-lpthread"], check=True)
    return exe


def dibuja(exe, pdf, lado, veces=1, **entorno):
    pre = os.path.join(SAL, "x")
    if os.path.exists(pre + "_p1.ppm"):
        os.remove(pre + "_p1.ppm")
    r = subprocess.run([exe, pdf, str(lado), pre, *["1"] * veces], capture_output=True, text=True, timeout=90,
                       env={**os.environ, **entorno})
    if r.returncode or not os.path.exists(pre + "_p1.ppm"):
        return f"sale {r.returncode}: {r.stdout[-200:]}{r.stderr[-300:]}", 0
    with open(pre + "_p1.ppm", "rb") as f:
        return f.read(), r.stdout.count("hecho por la grafica")


def mezcla(r):
    """Una funcion con tramos de rondas de todas las clases: modulo un primo, un compuesto o una potencia de dos."""
    f, tope = ["{cvi exch cvi exch"], 1000
    for _ in range(r.randint(2, 6)):
        clase = r.choice("ppbbc")
        if clase == "b":
            m = r.choice([k for k in (1024, 4096, 16384, 32768) if k >= tope])
            for _ in range(r.randint(1, 900)):
                q = r.random() < 0.5
                f.append(f"dup {'dup' if q else r.randrange(1, m if m < 30000 else 30000)} mul {r.randrange(m)} add 3 -1 roll "
                         f"{r.choice(('add', 'xor'))} {r.choice((f'{m} mod', f'{m - 1} and'))}")
                if r.random() < 0.004:
                    f.append("exch")
        else:
            m = r.choice((2111, 2503, 3001, 4001, 4091, 4093) if clase == "p" else (2200, 3000, 4095))
            if tope > 4096:
                continue                                # no cabrian en 24 bits
            for i in range(r.randint(40, 1500) if clase == "p" else r.randint(1, 90)):
                b, k = r.randrange(1, m), r.randrange(m)
                lin = i < 2 or r.random() < 0.4
                f.append(f"dup {b if i > 1 else b % 900 + 1} mul {k} add 3 -1 roll add {m} mod" if lin else
                         f"dup dup mul {k % 90} add 3 -1 roll add {m} mod" if m > 4000 or r.random() < 0.7 else
                         f"dup dup mul 1 index {b % 500} mul add {k} add 3 -1 roll add {m} mod")
                if r.random() < 0.004:
                    f.append("exch")
        tope = m
    f.append(f"{tope} div exch {tope} div 1 index 1 index mul}}")
    return " \n"[r.random() < 0.5].join(f)


if __name__ == "__main__":
    semillas = int(sys.argv[1]) if len(sys.argv) > 1 else 12
    rondas = int(sys.argv[2]) if len(sys.argv) > 2 else 4000
    os.makedirs(SAL, exist_ok=True)
    sola = ("grafica.rpgle", r"    n = 0;\n    if bien and grFalta", "    n = 0;\n    di('hecho por la grafica');\n    if bien and grFalta")
    freno = ("sombra.rpgle", r"    nT = 0;\n", FRENO % ("200000" if MAC else "1000 * fgOpc('FG_FRENA') + 1"))
    poco = ("sombra.rpgle", r"    nT = 0;\n", FRENO % "2000")       # con averias lo acaban haciendo ellos todo
    # la grafica quitada: es la referencia
    sin = variante("sin", (MOTOR, r"dcl-c HAY_GRAFICA 1;", "dcl-c HAY_GRAFICA 0;"))
    if MAC:
        casos = {"tal cual": (variante("cual", sola), {}),
                 "ella casi sola": (variante("sola", sola, freno), {}),
                 "no se abre": (variante("noabre", sola, (MOTOR, r"'MTLCreateSystemDefaultDevice'", "'MTLNoExiste'")), {}),
                 "falla": (variante("falla", poco, (MOTOR, r"'status'\)\) = 4;", "'status')) = 99;")), {}),
                 "no vuelve": (variante("cuelga", poco, ("grafica.rpgle", r"    bien = gpEspera\(toca\) and bien;\n",
                                                          "    dow n = n;\n      duerme(100000);\n    enddo;\n")), {})}
    else:
        exe = variante("mentira", freno)
        casos = {"tal cual": (exe, {}), "ella casi sola": (exe, {"FG_FRENA": "300"}), "tarda en abrir": (exe, {"FG_ABRE": "40", "FG_FRENA": "5"}),
                 "no se abre": (exe, {"FG_ABRE": "-1"}), "no acepta": (exe, {"FG_NO": "2", "FG_FRENA": "5"}),
                 "falla": (exe, {"FG_FALLA": "3", "FG_FRENA": "5"}), "no vuelve": (exe, {"FG_CUELGA": "2", "FG_FRENA": "5"}),
                 "va lenta": (exe, {"FG_LENTA": "100", "FG_FRENA": "5"})}
    mal = 0
    encargos = dict.fromkeys(casos, 0)
    for s in range(7000, 7000 + 4 * semillas):
        if s % 4:
            pdf = os.path.join(SAL, "mezcla.pdf")
            with open(pdf, "wb") as f:
                f.write(p.pdf(mezcla(random.Random(s)), dom=(0, 1000, 0, 1000), caja="0 0 1000 1000"))
        for vez in range(4):                # el generador apunta las semillas en un fichero, y tropieza si hay otro a la vez
            if s % 4:
                break
            try:
                pdf = p.genera(s, rondas + s % 7)
                break
            except subprocess.CalledProcessError:
                if vez == 3:
                    raise
        for lado in (992, 1008) if s % 16 == 0 else (992 + s % 3 * 8,):
            bien, _ = dibuja(sin, pdf, lado)
            assert isinstance(bien, bytes), bien
            for n, (exe, ent) in casos.items():
                try:
                    r, k = dibuja(exe, pdf, lado, 1 + s % 3, **ent)
                except subprocess.TimeoutExpired:
                    r, k = "no acaba", 0
                encargos[n] += k
                if r != bien:
                    mal += 1
                    print("MAL", n, "semilla", s, lado, "px:", r if isinstance(r, str) else "otro dibujo", flush=True)
    print(f"grafica: {semillas} semillas de {rondas} rondas y el triple de mezclas, {mal} mal; encargos hechos por ella: {encargos}")
    sys.exit(mal > 0)
