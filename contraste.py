"""Contraste local con dos de tres jueces. Cada página va en un proceso del programa de lotes.

Requiere ARENA, numpy, pypdfium2, PyMuPDF y pdftoppm en PATH (o PDFTOPPM).
Solo se abren PDF locales. La arena oficial cuenta además con PDFKit y un testigo
para el detalle. Aquí se usa el acuerdo de los jueces disponibles.
"""
from contextlib import closing
from functools import partial
from itertools import combinations
import math
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import types

import numpy as np

import pruebas as p  # añade ARENA y ARENA/medir antes del reales.py local

if os.name == "nt":
    # Los módulos de medida también importan las herramientas POSIX del orquestador.
    for modulo in ("fcntl", "resource"):
        sys.modules.setdefault(modulo, types.ModuleType(modulo))

import arena
import fino
import reales

LIMITE_JUEZ = 25


def _mayor(w, h):
    if not (math.isfinite(w) and math.isfinite(h) and w > 0 and h > 0):
        raise ValueError("dimensiones de página inválidas")
    return max(w, h)


def _pdfium(pdf, pagina, lado, temporal):
    import pypdfium2 as pdfium

    with pdfium.PdfDocument(str(pdf)) as doc:
        doc.init_forms()  # antes de cargar la página
        with closing(doc[pagina - 1]) as hoja:
            w, h = hoja.get_size()  # CropBox y giro incluidos
            mayor = _mayor(w, h)
            # encajar() de la arena redondea al más cercano. PdfPage.render usa ceil.
            x, y = max(1, int(lado * w / mayor + .5)), max(1, int(lado * h / mayor + .5))
            raw = pdfium.raw
            with closing(pdfium.PdfBitmap.new_native(x, y, raw.FPDFBitmap_BGRx)) as bmp:
                bmp.fill_rect((255, 255, 255, 255), 0, 0, x, y)
                args = (bmp, hoja, 0, 0, x, y, 0, raw.FPDF_ANNOT)
                raw.FPDF_RenderPageBitmap(*args)
                if hoja.formenv:
                    raw.FPDF_FFLDraw(hoja.formenv, *args)
                return bmp.to_numpy()[:, :, 2::-1].copy()


def _mupdf(pdf, pagina, lado, temporal):
    import pymupdf

    with pymupdf.open(str(pdf), filetype="pdf") as doc:
        if doc.needs_pass and not doc.authenticate(""):
            raise ValueError("pide contraseña")
        hoja = doc[pagina - 1]
        caja = hoja.rect  # CropBox visible tras el giro y UserUnit
        s = lado / _mayor(caja.width, caja.height)
        pix = hoja.get_pixmap(matrix=pymupdf.Matrix(s, s), colorspace=pymupdf.csRGB, alpha=False, annots=True)
        return np.frombuffer(pix.samples, np.uint8).reshape(pix.height, pix.width, 3)


def _poppler(pdf, pagina, lado, temporal):
    # Un prefijo nuevo impide reutilizar una salida anterior si falla pdftoppm.
    with tempfile.TemporaryDirectory(dir=temporal, prefix="poppler_") as carpeta:
        destino = Path(carpeta) / "hoja"
        cmd = [os.environ.get("PDFTOPPM", "pdftoppm"), "-q", "-f", str(pagina), "-l", str(pagina),
               "-singlefile", "-cropbox", "-scale-to", str(lado), str(pdf), str(destino)]
        subprocess.run(cmd, check=True, timeout=LIMITE_JUEZ, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                       stderr=subprocess.DEVNULL, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        ppm = destino.with_suffix(".ppm")
        if ppm.stat().st_size > 3 * (lado + 1) ** 2 + 1024:
            raise ValueError("PPM mayor que el tamaño solicitado")
        return arena.leer_ppm(ppm)


def _medidas(img, lado, detalle):
    h, w, canales = img.shape
    if canales != 3 or img.dtype != np.uint8 or abs(max(h, w) - lado) > 1:
        raise ValueError("tamaño o formato RGB inesperado")
    k = reales.BLOQUE
    if min(h, w) < k:
        raise ValueError("página sin bloques completos")
    # Cada motor redondea el lado corto por su cuenta. Se conservan sus píxeles
    # originales para que reales y fino apliquen sus propias tolerancias.
    filas, columnas = h // k, w // k
    bloques = img[:filas*k, :columnas*k].reshape(filas, k, columnas, k, 3).mean((1, 3)).round().astype(np.uint8)
    return bloques, fino.gris(img) if detalle else None


def _grupo(votos):
    # Primero los tres. En un empate entre parejas se respeta el orden de la
    # arena, sin consultar qué juez se parece más al lector que se evalúa.
    for n in (3, 2):
        for grupo in combinations(votos, n):
            if all(reales.coinciden(votos[a][0], votos[b][0]) for a, b in combinations(grupo, 2)):
                return list(grupo)
    return []


def _juzgar(propio, votos, grupo, detalle):
    bloques, gris = propio
    afines = [j for j in grupo if reales.coinciden(bloques, votos[j][0])]
    if not afines:
        return "mal"
    if detalle and not any(fino.se_parecen(gris, votos[j][1]) for j in afines):
        # Como en reales.con_detalle, cada juez debe tener al menos otro
        # que coincida con él también de cerca. Solo hace falta comprobarlo
        # cuando el lector discrepa de todos los jueces afines.
        acuerdo = set()
        for a, b in combinations(grupo, 2):
            if fino.se_parecen(votos[a][1], votos[b][1]):
                acuerdo.update((a, b))
        if len(acuerdo) == len(grupo):
            return "detalle"
    return "bien"


_BIBLIOTECAS = {"mupdf": _mupdf, "pdfium": _pdfium}


def _externo(nombre, pdf, pagina, lado, temporal):
    """Un bloqueo o cierre de una biblioteca nativa solo invalida su propio voto."""
    with tempfile.TemporaryDirectory(dir=temporal, prefix=nombre + "_") as carpeta:
        destino = Path(carpeta).resolve() / "rgb.npy"
        cmd = [sys.executable, str(Path(__file__).resolve()), "--juez", nombre, str(pdf),
               str(pagina), str(lado), str(destino)]
        try:
            res = subprocess.run(cmd, cwd=carpeta, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL,
                                 stderr=subprocess.DEVNULL, timeout=LIMITE_JUEZ,
                                 creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        except subprocess.TimeoutExpired as e:
            raise TimeoutError(f"{nombre} superó {LIMITE_JUEZ} s") from e
        if res.returncode:
            raise RuntimeError(f"{nombre} terminó con código {res.returncode}")
        if destino.stat().st_size > 3 * (lado + 1) ** 2 + 1024:
            raise ValueError(f"{nombre} produjo una imagen mayor de lo solicitado")
        return np.load(destino, allow_pickle=False)


JUECES = {nombre: partial(_externo, nombre) for nombre in _BIBLIOTECAS}
JUECES["poppler"] = _poppler  # pdftoppm ya tiene su propio proceso y límite


class Panel:
    """Una sola referencia por página para comparar varias versiones del lector."""

    def __init__(self, pdf, pagina, lado, temporal, detalle=True):
        if pagina < 1 or not 1 <= lado <= 4096:
            raise ValueError("se espera una página desde 1 y un lado de 1 a 4096 px")
        if any(str(ruta).startswith(("//", "\\\\")) or "://" in str(ruta) for ruta in (pdf, temporal)):
            raise ValueError("se requieren rutas locales")
        self.lado, self.detalle = lado, detalle
        self.votos, self.fallos = {}, {}
        pdf = Path(pdf).absolute()
        for nombre, dibuja in JUECES.items():
            try:
                self.votos[nombre] = _medidas(dibuja(pdf, pagina, lado, temporal), lado, detalle)
            except Exception as exc:
                self.fallos[nombre] = f"{type(exc).__name__}: {exc}"[:240]
        self.grupo = _grupo(self.votos)

    def juzgar(self, imagen):
        if imagen is None:
            return "error"
        try:
            propio = _medidas(imagen, self.lado, self.detalle)
        except ValueError:
            return "error"
        if not self.grupo:
            return "sin consenso"
        return _juzgar(propio, self.votos, self.grupo, self.detalle)

    def resultado(self, imagen):
        return dict(estado=self.juzgar(imagen), jueces=self.grupo, votos=list(self.votos), fallos=self.fallos)


def contrastar(pdf, pagina, lado, imagen, temporal, detalle=True):
    """Compara la imagen RGB uint8 del lector. La primera página es la 1."""
    if imagen is None:
        return dict(estado="error", jueces=[], votos=[], fallos={})
    return Panel(pdf, pagina, lado, temporal, detalle).resultado(imagen)


if __name__ == "__main__":
    if len(sys.argv) != 7 or sys.argv[1] != "--juez":
        raise SystemExit("Usa bateria.py para comparar documentos")
    _, _, nombre, pdf, pagina, lado, destino = sys.argv
    rgb = _BIBLIOTECAS[nombre](Path(pdf), int(pagina), int(lado), Path(destino).parent)
    np.save(destino, rgb, allow_pickle=False)
