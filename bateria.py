"""Pruebas por documento con PDFium, MuPDF y Poppler, sin descargar el corpus.

    python bateria.py rapido --base ../anterior/bin/fiuuboom
    python bateria.py completo --base ../anterior/bin/fiuuboom --esperados 800
    python bateria.py extendido --base ../anterior/bin/fiuuboom --esperados 2133

Las tres selecciones están anidadas. El informe de la más grande contiene también
los resultados de las menores. Solo se juzga la primera página, a 800 px.
"""
import argparse
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import hashlib
import json
import os
from pathlib import Path
import random
import shutil
import signal
import subprocess
import sys
import tempfile


AQUI = Path(__file__).resolve().parent
ARENA = Path(os.environ.get("ARENA", AQUI / "pdf-arena")).resolve()
PERFILES = ("rapido", "completo", "extendido")
TIEMPO = 2 * 30 + 3 * 25 + 15  # dos lectores, tres jueces y el coste de arrancar y comparar
FIJOS = ("issue11403_reduced", "issue4304", "issue5421", "perf_shadings_mesh_patches", "standard_fonts", "type3_advance")


def seleccion(args):
    datos = json.loads((ARENA / "medir/reales_corpus.json").read_text(encoding="utf-8"))
    casos = datos["paginas"]
    if not set(FIJOS) <= casos.keys():
        raise ValueError("Faltan regresiones fijas en el corpus de la arena")
    rapidos = set(FIJOS)
    rapidos.update(random.Random(args.semilla).sample(sorted(casos.keys() - rapidos), 50 - len(rapidos)))
    todos = set(casos)
    if args.perfil == "extendido":
        todos.update(pdf.stem for pdf in args.pdfjs.glob("*.pdf"))
    for n in sorted(todos):
        if args.perfil == "rapido" and n not in rapidos:
            continue
        grupo = "rapido" if n in rapidos else "completo" if n in casos else "extendido"
        yield grupo, "pdfjs/" + n, args.pdfjs / (n + ".pdf"), casos.get(n, {}).get("detalle", True), None
    if args.perfil == "extendido":
        lista = json.loads((ARENA / "medir/internet_lista.json").read_text(encoding="utf-8"))
        for d in lista["pdfs"]:
            yield "extendido", "web/" + d["id"], args.internet / (d["id"] + ".pdf"), True, d["sha256"]


def lote(args):
    casos = list(seleccion(args))
    nombres = Counter(c[1] for c in casos)
    repetidos = [n for n, veces in nombres.items() if veces > 1]
    if repetidos:
        raise ValueError(f"Identificadores repetidos en el lote: {', '.join(repetidos[:5])}")
    if args.esperados is not None:
        if args.esperados < 1 or len(casos) != args.esperados:
            raise ValueError(f"Perfil {args.perfil}: se esperaban {args.esperados} PDF y hay {len(casos)}")
    elif args.perfil == "extendido" and len(casos) < 2000:
        raise ValueError("El perfil extendido necesita el corpus completo de pdf.js y la lista de internet")
    return casos


def una(pdf, exe, base, detalle, tmp):
    # Cada proceso abre solo un documento. No heredar una caché de la página anterior.
    if sys.platform.startswith("linux"):
        import resource
        tope = 4 * 1024**3
        resource.setrlimit(resource.RLIMIT_AS, (tope, tope))
    import numpy as np
    import pruebas as p
    from contraste import Panel

    def pintar(binario, prefijo):
        try:
            rc, salida, imagen = p.dibuja(str(pdf), 800, str(binario), prefijo, limite=30)
        except subprocess.TimeoutExpired:
            return None, "tiempo"
        except (ValueError, IndexError):
            return None, "PPM inválido"
        if rc or imagen is None:
            return None, f"salida {rc}"
        return imagen.astype(np.uint8), ""

    img, fallo = pintar(exe, "actual")
    if base:
        antes, fallo_base = pintar(base, "anterior")
    # Las dos versiones se juzgan contra exactamente los mismos dibujos.
    panel = Panel(pdf, 1, 800, tmp, detalle)
    r = panel.resultado(img)
    if fallo:
        r["lector"] = fallo
    if base:
        iguales = img is not None and np.array_equal(img, antes)
        r["identico"] = iguales
        r["base"] = r["estado"] if iguales else panel.juzgar(antes)
        if fallo_base:
            r["lector_base"] = fallo_base
    return r


def aislada(caso, args, previos):
    grupo, nombre, pdf, detalle, huella = caso
    r = dict(grupo=grupo, nombre=nombre, detalle=detalle)
    if not pdf.is_file():
        return dict(r, estado="incompleto", motivo="PDF ausente")
    huella_pdf = hashlib.sha256()
    with pdf.open("rb") as f:
        for trozo in iter(lambda: f.read(1024 * 1024), b""):
            huella_pdf.update(trozo)
    r["sha256"] = huella_pdf.hexdigest()
    if huella and r["sha256"] != huella:
        return dict(r, estado="incompleto", motivo="huella incorrecta")
    anterior = previos.get(nombre)
    if anterior and "votos" in anterior and anterior.get("estado") != "incompleto" and all(anterior.get(k) == v for k, v in r.items()):
        return anterior
    with tempfile.TemporaryDirectory(prefix="lote_") as tmp:
        destino = Path(tmp) / "resultado.json"
        # Los motores de terceros pueden escribir mensajes en stdout. El resultado
        # viaja por un fichero distinto, y el directorio desaparece incluso si se cuelgan.
        env = dict(os.environ, TEMP=tmp, TMPDIR=tmp, TMP=tmp, ARENA=str(ARENA),
                   OPENBLAS_NUM_THREADS="1", OMP_NUM_THREADS="1", MKL_NUM_THREADS="1")
        cmd = [sys.executable, str(Path(__file__).resolve()), "--caso", str(pdf.resolve()),
               str(args.exe.resolve()), str(args.base.resolve()) if args.base else "", str(int(detalle)), str(destino)]
        with subprocess.Popen(cmd, cwd=tmp, env=env, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                              stderr=subprocess.DEVNULL, start_new_session=True) as proc:
            try:
                rc = proc.wait(timeout=TIEMPO)
            except subprocess.TimeoutExpired:
                if os.name == "nt":
                    subprocess.run(["taskkill", "/T", "/F", "/PID", str(proc.pid)], capture_output=True)
                else:
                    try:
                        os.killpg(proc.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                return dict(r, estado="incompleto", motivo="tiempo de contraste")
        if rc or not destino.exists():
            return dict(r, estado="incompleto", motivo=f"proceso de contraste {rc}")
        r.update(json.loads(destino.read_text(encoding="utf-8")))
    return r


def retrocede(r):
    # Incluso sin consenso sobre el dibujo, perder una página que antes se
    # podía dibujar merece revisión. Una diferencia preexistente queda en el informe.
    if r["estado"] == "error":
        return r.get("base") != "error" or r.get("lector") != r.get("lector_base")
    base = r.get("base", "bien")
    if r["estado"] == "mal":
        return base in ("bien", "detalle")
    return r["estado"] == "detalle" and base == "bien"


def resumen(resultados):
    from contraste import JUECES

    fijos = {"pdfjs/" + n for n in FIJOS}
    cuenta = Counter(r["estado"] for r in resultados)
    votos = Counter(j for r in resultados for j in r.get("votos", []))
    fallos = Counter(j for r in resultados for j in r.get("fallos", {}))
    acuerdo = Counter(len(r["jueces"]) for r in resultados if "jueces" in r)
    return dict(total=len(resultados), estados=dict(cuenta),
                votos={j: votos[j] for j in JUECES}, fallos_jueces={j: fallos[j] for j in JUECES},
                consenso=dict(tres=acuerdo[3], dos=acuerdo[2], sin=acuerdo[0]),
                incompletos=[r["nombre"] for r in resultados if r["estado"] == "incompleto"],
                fijos_sin_validar=[r["nombre"] for r in resultados if r["nombre"] in fijos and r["estado"] != "bien"],
                cambios_sin_consenso=[r["nombre"] for r in resultados if r["estado"] == "sin consenso"
                                      and r.get("identico") is False and r.get("base") != "error"],
                identicos=sum(bool(r.get("identico")) for r in resultados),
                recuperados=sum(r["estado"] == "bien" and r.get("base") in ("mal", "detalle", "error") for r in resultados),
                regresiones=[r["nombre"] for r in resultados if retrocede(r)])


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("perfil", choices=PERFILES)
    parser.add_argument("--semilla", type=int, default=1701)
    parser.add_argument("--pdfjs", type=Path, default=ARENA / "out/reales/pdfjs/test/pdfs")
    parser.add_argument("--internet", type=Path, default=ARENA / "out/internet")
    parser.add_argument("--exe", type=Path, default=AQUI / "bin" / ("fiuuboom.exe" if os.name == "nt" else "fiuuboom"))
    parser.add_argument("--base", type=Path)
    parser.add_argument("--hilos", type=int, default=1)
    parser.add_argument("--esperados", type=int, help="número exacto de documentos del perfil antes de dibujar")
    parser.add_argument("--informe", type=Path)
    parser.add_argument("--continuar", type=Path, help="reutilizar los casos ya terminados en la misma ejecución")
    args = parser.parse_args()
    try:
        casos = lote(args)
    except (OSError, ValueError) as e:
        parser.error(str(e))
    if args.hilos < 1 or not args.exe.is_file() or (args.base and not args.base.is_file()):
        parser.error("Se necesitan un lector válido y al menos un proceso")
    poppler = shutil.which(os.environ.get("PDFTOPPM", "pdftoppm"))
    if not poppler:
        parser.error("Falta pdftoppm de Poppler")
    os.environ["PDFTOPPM"] = str(Path(poppler).resolve())  # los procesos hijos cambian de directorio
    try:
        import pymupdf
        import pypdfium2
    except ImportError as e:
        parser.error(f"Se necesitan PyMuPDF y pypdfium2 ({e})")

    version = subprocess.run([poppler, "-v"], capture_output=True, check=True, timeout=10)
    contexto = dict(semilla=args.semilla, commit=os.getenv("GITHUB_SHA"), ejecucion=os.getenv("GITHUB_RUN_ID"),
                    lector=hashlib.sha256(args.exe.read_bytes()).hexdigest(),
                    base=hashlib.sha256(args.base.read_bytes()).hexdigest() if args.base else None,
                    arena=hashlib.sha256((ARENA / "medir/reales_corpus.json").read_bytes()).hexdigest(),
                    pymupdf=pymupdf.VersionBind, pdfium=str(pypdfium2.PDFIUM_INFO),
                    poppler=(version.stderr or version.stdout).decode("utf-8", "replace").splitlines()[0])
    previos = {}
    if args.continuar:
        previo = json.loads(args.continuar.read_text(encoding="utf-8"))
        if not contexto["ejecucion"] or contexto != previo["contexto"]:
            parser.error("Se requiere la misma ejecución de Actions, compilaciones, jueces, semilla y corpus")
        previos = {r["nombre"]: r for r in previo["casos"]}
    salida = args.informe or AQUI / "salida" / ("bateria-" + args.perfil + ".json")
    salida.parent.mkdir(parents=True, exist_ok=True)
    resultados = []
    with ThreadPoolExecutor(args.hilos) as pool:
        for i, r in enumerate(pool.map(lambda c: aislada(c, args, previos), casos), 1):
            resultados.append(r)
            if retrocede(r) or r["estado"] == "incompleto":
                print("REVISAR", r["nombre"], r["estado"], r.get("motivo", ""), flush=True)
            if i % 100 == 0:
                print(i, "de", len(casos), flush=True)
    tablas = {}
    for i, perfil in enumerate(PERFILES[:PERFILES.index(args.perfil) + 1]):
        tablas[perfil] = resumen([r for r in resultados if r["grupo"] in PERFILES[:i + 1]])
        print(perfil, json.dumps(tablas[perfil], ensure_ascii=False))
    informe = dict(contexto=contexto, resumen=tablas, casos=resultados)
    salida.write_text(json.dumps(informe, indent=1, ensure_ascii=False), encoding="utf-8")
    print("Informe", salida)
    return int(any(t["regresiones"] or t["incompletos"] or t["fijos_sin_validar"] or not all(t["votos"].values())
                   or not t["estados"].get("bien") for t in tablas.values()))


if __name__ == "__main__":
    if sys.argv[1:2] == ["--caso"]:
        _, _, pdf, exe, base, detalle, destino = sys.argv
        ruta = Path(destino)
        resultado = una(Path(pdf), exe, base, bool(int(detalle)), ruta.parent)
        ruta.write_text(json.dumps(resultado), encoding="utf-8")
    else:
        sys.exit(main())
