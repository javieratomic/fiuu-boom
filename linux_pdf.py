"""Crea un PDF de arranque sin acciones ni scripts. Requiere reportlab y pypdf.

    python linux_pdf.py --archivo bin/rv/linux-riscv.tar.gz --salida salida/linux.pdf
    python linux_pdf.py --descargar --salida salida/linux.pdf
    python linux_pdf.py --kernel kernel.bin --raiz raiz.bin --salida salida/linux.pdf

Solo --descargar permite acceder a la red. Las imágenes se adjuntan como datos.
"""
import argparse
import hashlib
import io
from pathlib import Path
import tarfile
import tempfile
import zlib

from pypdf import PdfWriter
from pypdf.generic import NameObject, NumberObject, TextStringObject
from reportlab.lib.colors import HexColor
from reportlab.lib.pagesizes import A4
from reportlab.pdfgen.canvas import Canvas

from plataforma_rv import arbol


ORIGEN = "https://bellard.org/tinyemu/diskimage-linux-riscv-2018-09-23.tar.gz"
SHA256 = "808ecc1b32efdd76103172129b77b46002a616dff2270664207c291e4fde9e14"
KERNEL = 32 << 20
RAIZ = 64 << 20
ARBOL = 64 << 10


def imagenes(archivo, descargar):
    """Verificar el archivo antes de leer los dos miembros regulares en memoria."""
    if not archivo.is_file() and descargar:
        from urllib.request import urlopen

        with urlopen(ORIGEN, timeout=60) as respuesta:
            datos = respuesta.read((96 << 20) + 1)
        if hashlib.sha256(datos).hexdigest() != SHA256:
            raise ValueError("El SHA-256 de la descarga no coincide con la imagen de TinyEMU")
        archivo.parent.mkdir(parents=True, exist_ok=True)
        with archivo.open("xb") as f:
            f.write(datos)
    else:
        if archivo.stat().st_size > 96 << 20:
            raise ValueError("El archivo excede el tamaño previsto para la imagen de TinyEMU")
        datos = archivo.read_bytes()
        if hashlib.sha256(datos).hexdigest() != SHA256:
            raise ValueError("El archivo de TinyEMU no coincide con la versión del 23 de septiembre de 2018")
    carpeta = "diskimage-linux-riscv-2018-09-23"
    with tarfile.open(fileobj=io.BytesIO(datos), mode="r:gz") as tar:
        def leer(nombre, tope):
            miembro = tar.getmember(f"{carpeta}/{nombre}-riscv32.bin")
            if not miembro.isfile() or not 0 < miembro.size <= tope:
                raise ValueError(f"Imagen inválida de TinyEMU en {miembro.name}")
            with tar.extractfile(miembro) as f:
                return f.read()

        return leer("kernel", KERNEL), leer("root", RAIZ)


def leer_imagen(ruta, tope):
    with ruta.open("rb") as f:
        datos = f.read(tope + 1)
    if not 0 < len(datos) <= tope:
        raise ValueError(f"{ruta} debe tener entre 1 y {tope} bytes")
    return datos


def portada(adjuntos, oficial):
    """Una página estática con el comando de inicio y los tamaños sin comprimir."""
    buf = io.BytesIO()
    pdf = Canvas(buf, pagesize=A4, invariant=True, pageCompression=1)
    ancho, alto = A4
    tinta, claro, fondo = "#142A30", "#F5F5EF", "#102F33"
    verde, gris, coral = "#9AF1C0", "#435B60", "#FF7456"
    margen, derecha = 42, ancho - 42

    def texto(x, y, contenido, tam, fuente="Helvetica", color=tinta, al_final=False):
        pdf.setFillColor(HexColor(color))
        pdf.setFont(fuente, tam)
        escribir = pdf.drawRightString if al_final else pdf.drawString
        escribir(x, y, contenido)

    def caja(x, y, w, h, color, radio=0):
        pdf.setFillColor(HexColor(color))
        pdf.roundRect(x, y, w, h, radio, fill=1, stroke=0)

    caja(0, 0, ancho, alto, claro)
    caja(0, alto - 7, ancho, 7, coral)
    texto(margen, 790, "Fiuu-Boom", 17, "Helvetica-Bold")
    texto(derecha, 791, "RISC-V   /   RV32   /   128 MiB", 11, "Courier-Bold", gris, True)
    caja(margen, 768, derecha - margen, 1, "#B8C6C1")
    texto(margen - 3, 682, "Linux", 83, "Helvetica-Bold")
    texto(margen, 644, "Una máquina virtual dentro de un PDF", 22, "Helvetica-Bold")
    # Símbolo de consola dibujado con líneas, sin fuentes externas.
    caja(derecha - 76, 681, 76, 64, fondo, 9)
    pdf.setLineWidth(4)
    pdf.setStrokeColor(HexColor(verde))
    pdf.line(derecha - 58, 725, derecha - 44, 713)
    pdf.line(derecha - 44, 713, derecha - 58, 701)
    pdf.setStrokeColor(HexColor(coral))
    pdf.line(derecha - 38, 701, derecha - 17, 701)
    texto(margen, 609, "El lector habitual muestra esta página. Para arrancar Linux, abre una terminal", 13, color=gris)
    texto(margen, 589, "en la carpeta del PDF y ejecuta el siguiente comando con Fiuu-Boom.", 13, color=gris)

    caja(margen, 369, derecha - margen, 191, fondo, 13)
    texto(62, 529, "01   /   EN TU EQUIPO", 10, "Courier-Bold", verde)
    texto(62, 497, "fiuuboom --linux linux.pdf", 19, "Courier-Bold", "#FFFFFF")
    caja(62, 476, derecha - 82, 1, "#426267")
    texto(62, 452, "02   /   EJEMPLO DE CONSOLA LINUX", 10, "Courier-Bold", verde)
    texto(62, 426, "# echo Hola, mundo", 14, "Courier", claro)
    texto(62, 407, "Hola, mundo", 14, "Courier", claro)
    texto(62, 388, "# uname -a", 14, "Courier", claro)
    caja(150, 386, 8, 13, coral)

    texto(margen, 340, "Ventana con teclado en Windows", 12, "Helvetica-Bold")
    texto(derecha, 340, "fiuuboom --linux-ventana linux.pdf", 13, "Courier-Bold", tinta, True)
    texto(margen, 315, "Escribe una orden y pulsa Intro. Para salir, pulsa Ctrl+C en tu terminal.", 13)
    texto(margen, 292, "Los cambios en el disco virtual se descartan al cerrar la sesión.", 13, "Helvetica-Bold")
    texto(margen, 256, "Archivos adjuntos", 19, "Helvetica-Bold")
    for i, (nombre, datos, descripcion) in enumerate(adjuntos):
        y = 221 - i * 36
        caja(margen, y + 20, derecha - margen, 1, "#CFD8D2")
        texto(margen, y, nombre, 12, "Courier-Bold")
        texto(198, y, descripcion, 12, color=gris)
        texto(derecha, y, f"{len(datos):,} bytes".replace(",", "."), 11, "Courier", gris, True)
    caja(margen, 125, derecha - margen, 1, "#CFD8D2")
    origen = "Imágenes de TinyEMU   /   bellard.org/tinyemu   /   23.09.2018" if oficial else "Imágenes aportadas por el usuario"
    texto(margen, 91, origen, 11, color=gris)
    texto(margen, 61, "Arranca solo documentos de confianza.", 12, "Helvetica-Bold")
    texto(derecha, 61, "01 / 01", 11, "Courier-Bold", gris, True)
    pdf.showPage()
    pdf.save()
    return io.BytesIO(buf.getvalue())


def crear_pdf(salida, kernel, raiz, oficial=False):
    if not 0 < len(kernel) <= KERNEL or not 0 < len(raiz) <= RAIZ or len(raiz) % 512:
        raise ValueError("El núcleo admite hasta 32 MiB y el disco hasta 64 MiB en sectores completos de 512 bytes")
    dtb = arbol()
    if not 0 < len(dtb) <= ARBOL:
        raise ValueError("Tamaño incorrecto del árbol de dispositivos")
    adjuntos = [("arranque.dtb", dtb, "Árbol de dispositivos"),
                ("kernel.bin", kernel, "Núcleo de Linux"),
                ("raiz.bin", raiz, "Disco virtual")]
    escritor = PdfWriter(clone_from=portada(adjuntos, oficial))
    escritor.pdf_header = "%PDF-1.7"
    escritor.add_metadata({"/Title": "Linux en Fiuu-Boom", "/Author": "Fiuu-Boom",
                           "/Subject": "Consola RISC-V con disco virtual en memoria"})
    for nombre, datos, descripcion in adjuntos:
        adjunto = escritor.add_attachment(nombre, zlib.compress(datos, level=6))
        adjunto.description = TextStringObject(descripcion)
        adjunto.size = NumberObject(len(datos))
        adjunto.pdf_object["/EF"]["/F"][NameObject("/Filter")] = NameObject("/FlateDecode")
    salida.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=salida.parent, delete=False) as temp:
        provisional = Path(temp.name)
    try:
        escritor.write(str(provisional))
        provisional.replace(salida)
    finally:
        provisional.unlink(missing_ok=True)


def main():
    parser = argparse.ArgumentParser(description="Empaqueta imágenes de Linux RV32 en un PDF para Fiuu-Boom.")
    parser.add_argument("--archivo", type=Path, help="Archivo original diskimage-linux-riscv-2018-09-23.tar.gz")
    parser.add_argument("--descargar", action="store_true", help="Descargar el archivo de TinyEMU si no existe")
    parser.add_argument("--kernel", type=Path, help="Núcleo binario RV32 sin cabecera ELF, hasta 32 MiB")
    parser.add_argument("--raiz", type=Path, help="Imagen de disco cruda RV32, hasta 64 MiB")
    parser.add_argument("--salida", type=Path, default=Path("linux.pdf"), help="PDF de destino (linux.pdf por defecto)")
    args = parser.parse_args()
    oficial = bool(args.archivo or args.descargar)
    if oficial and (args.kernel or args.raiz):
        parser.error("Elige TinyEMU o imágenes propias, sin mezclar ambos orígenes")
    if not oficial and not (args.kernel and args.raiz):
        parser.error("Indica --archivo, --descargar o ambos --kernel y --raiz")
    archivo = args.archivo or Path("bin/rv/linux-riscv.tar.gz")
    try:
        origenes = [archivo] if oficial else [args.kernel, args.raiz]
        if any(args.salida.resolve() == ruta.resolve() for ruta in origenes):
            parser.error("La salida no puede ser el fichero de entrada")
        if oficial:
            kernel, raiz = imagenes(archivo, args.descargar)
        else:
            kernel = leer_imagen(args.kernel, KERNEL)
            raiz = leer_imagen(args.raiz, RAIZ)
        crear_pdf(args.salida, kernel, raiz, oficial)
    except (OSError, ValueError, tarfile.TarError, KeyError) as error:
        parser.error(str(error))
    print(f"{args.salida} ({args.salida.stat().st_size} bytes)")


if __name__ == "__main__":
    main()
