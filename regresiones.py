"""Regresiones de texto y PDF reales de PDF Arena, en serie y con semillas reproducibles.

    python regresiones.py --semillas 647351059 1701
    python regresiones.py --solo texto --completo --semillas 101 202
    python regresiones.py --solo reales --pdfjs /ruta/a/pdf.js/test/pdfs

ARENA apunta a la arena. Texto usa su juez por letra. Para los PDF reales se comparan
los bloques, la tinta y, donde corresponde, el detalle frente a PDFium. Con --contrastar
se comprueban las discrepancias con MuPDF y Poppler. Solo --descargar accede a la red.
"""
import argparse
import json
import os
from pathlib import Path
import random
import subprocess
import sys
import types
from urllib.parse import quote
from urllib.request import urlopen

import numpy as np

import pruebas as p

# Los módulos de medida de la arena también exponen herramientas POSIX para ejecutar
# los motores. En Windows usamos únicamente sus funciones de generación y de dibujo.
if os.name == "nt":
    for modulo in ("fcntl", "resource"):
        sys.modules.setdefault(modulo, types.ModuleType(modulo))

import letras
import texto
import fino
import reales as corpus  # pruebas.py pone ARENA y ARENA/medir delante de este directorio


TEXTO = {"Symbol", "Type 3", "Type 3 de mapas de bits", "Type 3 de colores", "vertical con sus medidas"}
REALES = {"issue11403_reduced", "issue4304", "issue5421", "perf_shadings_mesh_patches", "standard_fonts", "type3_advance"}


def dibuja(pdf, lado, exe):
    rc, salida, imagen = p.dibuja(str(pdf), lado, exe, "regresion", limite=60)
    if rc or imagen is None:
        raise RuntimeError(f"rc {rc}, {salida[-200:]}")
    for linea in salida.splitlines():
        if '"aviso"' in linea:
            print(Path(pdf).name, linea, flush=True)
    return imagen.astype(np.uint8)


def paginas_texto(semilla, todos):
    if todos:
        return range(letras.PAGINAS)
    fijas = {i for i, (_, nombre, _) in enumerate(letras.PLAN) if nombre in TEXTO}
    if {letras.PLAN[i][1] for i in fijas} != TEXTO:
        raise ValueError("Ha cambiado el plan de letras de la arena")
    # Una más por sección para que la muestra pase también por otros alfabetos y fuentes.
    r = random.Random(semilla)
    for seccion in sorted({s for s, _, _ in letras.PLAN}):
        otras = [i for i, (s, _, _) in enumerate(letras.PLAN) if s == seccion and i not in fijas]
        if otras:
            fijas.add(r.choice(otras))
    return sorted(fijas)


def discrepancias(img, i):
    """Conservar las letras que difieren aunque la página supere el umbral."""
    ref = texto.arena.leer_ppm(texto.ruta(p.TMP, i, "ppm"))
    img, ref = texto.arena.encajar_como(img, ref)
    if img.shape != ref.shape:
        return []
    ruta = texto.ruta(p.TMP, i, "npz")
    with np.load(ruta) as d:
        if "estandar" in d:
            fallos = texto.juzga_estandar(img, d)
            cajas = None
        else:
            fallos = texto.hoja(ruta, d).juzga(img)
            cajas = d["cajas"]
        return [dict(indice=k, motivo=motivo, caja=cajas[k].tolist() if cajas is not None else None)
                for k, motivo in enumerate(fallos) if motivo]


def prueba_texto(args):
    mal = 0
    registro = []
    for semilla in args.semillas:
        paginas = paginas_texto(semilla, args.completo)
        fallos = bien = total = 0
        for i in paginas:
            letras._una((semilla, i, p.TMP))
            caso = dict(semilla=semilla, pagina=i, nombre=letras.PLAN[i][1])
            registro.append(caso)
            try:
                img = dibuja(texto.ruta(p.TMP, i, "pdf"), letras.lado(semilla), args.exe)
                clase, aciertos, n, detalle = texto.juzgar(img, p.TMP, i)
                caso.update(estado=clase, aciertos=aciertos, total=n, detalle=detalle)
                if aciertos != n:
                    caso["discrepancias"] = discrepancias(img, i)
                bien += aciertos
                total += n
                if clase == "bien":
                    continue
                motivo = f"{clase} {detalle}"
            except (RuntimeError, subprocess.TimeoutExpired) as e:
                motivo = str(e)
                caso.update(estado="error", motivo=motivo)
            print("MAL texto", semilla, i, letras.PLAN[i][1], motivo, flush=True)
            fallos += 1
        print(f"Texto {semilla}: {len(paginas)-fallos}/{len(paginas)} páginas, {bien}/{total} letras", flush=True)
        mal += fallos
    ruta = args.informe_texto or Path(p.AQUI) / "salida" / ("texto-completo.json" if args.completo else "texto-rapido.json")
    ruta.parent.mkdir(parents=True, exist_ok=True)
    ruta.write_text(json.dumps(dict(commit=os.getenv("GITHUB_SHA"), lector=Path(args.exe).name, paginas=registro),
                               ensure_ascii=False, indent=1), encoding="utf-8")
    print("Informe de texto", ruta, flush=True)
    return mal


def bloques(img):
    k = corpus.BLOQUE
    h, w = img.shape[0] // k, img.shape[1] // k
    return img[:h*k, :w*k].reshape(h, k, w, k, 3).mean((1, 3)).round().astype(np.uint8)


def juez(pdf):
    import pypdfium2 as pdfium

    with pdfium.PdfDocument(str(pdf)) as doc:
        doc.init_forms()
        pagina = doc[0]
        escala = corpus.LADO / max(pagina.get_size())
        bitmap = pagina.render(scale=escala, may_draw_forms=True, force_bitmap_format=pdfium.raw.FPDFBitmap_BGR)
        return bitmap.to_numpy()[:, :, ::-1].copy()


def ruta_real(nombre, args):
    pdf = args.pdfjs / (nombre + ".pdf")
    if pdf.is_file() or not args.descargar:
        return pdf
    # El commit es el que fija la propia arena. El PDF temporal se borra al salir.
    url = f"https://raw.githubusercontent.com/mozilla/pdf.js/{corpus.PDFJS_COMMIT}/test/pdfs/{quote(pdf.name)}"
    destino = Path(p.TMP) / pdf.name
    with urlopen(url, timeout=30) as resp:
        destino.write_bytes(resp.read())
    return destino


def diferencia(img, ref, detalle):
    a, b = bloques(img), bloques(ref)
    if not corpus.coinciden(a, b):
        return f"bloques {corpus.distintos(a, b):.3%}, tinta {corpus.tinta(a, b):.3%}"
    if detalle and not fino.se_parecen(fino.gris(img), fino.gris(ref)):
        return "detalle"
    return None


def contraste_adicional(pdf, img, detalle):
    # Una fuente de sustitución puede cambiar el espaciado en un solo juez.
    # Exigir que ambos votos coincidan entre sí y con el lector, también en detalle.
    from contraste import JUECES

    mu, po = (JUECES[j](pdf, 1, corpus.LADO, p.TMP) for j in ("mupdf", "poppler"))
    for a, b, par in ((mu, po, "MuPDF y Poppler"), (img, mu, "lector y MuPDF"), (img, po, "lector y Poppler")):
        motivo = diferencia(a, b, detalle)
        if motivo:
            return f"{par}: {motivo}"
    return None


def prueba_reales(args):
    datos = json.loads(Path(corpus.JUZGADAS).read_text(encoding="utf-8"))
    if datos["commit"] != corpus.PDFJS_COMMIT:
        raise ValueError("La versión del corpus de pdf.js no corresponde a la arena")
    paginas = datos["paginas"]
    # Los documentos de pdf.js son fijos. La semilla cambia la selección, no el PDF.
    elegidas = set(REALES)
    candidatos = {n for n, d in paginas.items() if "pdfium" in d["jueces"]} - elegidas
    for semilla in args.semillas:
        muestra = random.Random(semilla).sample(sorted(candidatos), args.muestra)
        elegidas.update(muestra)
        print(f"PDF reales {semilla}: {', '.join(muestra)}", flush=True)
    mal = confirmados = 0
    for nombre in sorted(elegidas):
        pdf = ruta_real(nombre, args)
        if not pdf.is_file():
            raise FileNotFoundError(f"Falta {pdf}. Indica --pdfjs o usa --descargar.")
        try:
            img = dibuja(pdf, corpus.LADO, args.exe)
            detalle = paginas[nombre]["detalle"]
            motivo = diferencia(img, juez(pdf), detalle)
            if not motivo:
                continue
            if args.contrastar:
                print("Discrepancia con PDFium", nombre, motivo, flush=True)
                motivo = contraste_adicional(pdf, img, detalle)
                if not motivo:
                    print("Acuerdo del lector con MuPDF y Poppler", nombre, flush=True)
                    confirmados += 1
                    continue
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as e:
            motivo = str(e)
        print("MAL PDF real", nombre, motivo, flush=True)
        mal += 1
    print(f"PDF reales frente a PDFium: {len(elegidas)-mal-confirmados}/{len(elegidas)}", flush=True)
    if args.contrastar:
        print(f"PDF reales tras el contraste: {len(elegidas)-mal}/{len(elegidas)}", flush=True)
    return mal


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--semillas", type=int, nargs="+", default=[647351059, 1701])
    parser.add_argument("--solo", choices=["texto", "reales"])
    parser.add_argument("--contrastar", action="store_true", help="contrastar discrepancias con MuPDF y Poppler")
    parser.add_argument("--completo", action="store_true", help="todas las páginas de texto por semilla")
    parser.add_argument("--informe-texto", type=Path, help="resultados por página y por letra discrepante en JSON")
    parser.add_argument("--muestra", type=int, default=5, help=f"PDF de pdf.js por semilla, además de los {len(REALES)} fijos")
    parser.add_argument("--pdfjs", type=Path, default=Path(corpus.CORPUS) / "test" / "pdfs")
    parser.add_argument("--descargar", action="store_true", help="descargar de pdf.js solo los PDF que falten")
    parser.add_argument("--exe", default=p.EXE)
    args = parser.parse_args()
    mal = 0
    if args.solo != "reales":
        mal += prueba_texto(args)
    if args.solo != "texto":
        mal += prueba_reales(args)
    return int(mal > 0)


if __name__ == "__main__":
    sys.exit(main())
