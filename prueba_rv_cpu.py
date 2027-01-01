"""Prueba RV32 con un programa mínimo dentro del PDF, sin Linux ni ensamblador.

    python prueba_rv_cpu.py [bin/fiuuboom ...]
"""
import os
import json
from pathlib import Path
import re
import struct
import subprocess
import sys
import tempfile
import zlib

from plataforma_rv import arbol


INICIO = 0x80400000
MARCA = b"RV32IMAFDC OK"


def programa():
    # Las dos primeras JAL ejecutadas llevan a uno el bit 10 del desplazamiento.
    # Las palabras se codifican aquí independientemente del decodificador.
    datos = bytearray(0x804)
    struct.pack_into("<I", datos, 0, 0x404002EF)      # jal x5, +1028 -> 0x404
    struct.pack_into("<I", datos, 0x404, 0xC01FF36F)  # jal x6, -1024 -> 4
    struct.pack_into("<I", datos, 4, 0x0010006F)      # jal x0, +2048 -> 0x804
    fallos = {}

    def emite(*ops):
        for op in ops:
            datos.extend(struct.pack("<I" if op & 3 == 3 else "<H", op))

    def carga(rd, n):
        # LUI + ADDI. La parte baja se extiende con signo.
        emite(((n + 0x800) & 0xFFFFF000) | rd << 7 | 0x37,
              (n & 0xFFF) << 20 | rd << 15 | rd << 7 | 0x13)

    def exige(reg, n, caso):
        carga(31, n)
        emite(0x01F00463 | reg << 15)  # beq reg, x31, +8
        fallos[INICIO + len(datos)] = caso
        emite(0x00100073)              # ebreak si reg no era el esperado

    exige(5, INICIO + 4, "JAL hacia delante")
    exige(6, INICIO + 0x408, "JAL hacia atrás")
    exige(10, 0, "hart inicial")
    emite(0x0005A483)                  # lw x9, 0(a1)
    exige(9, 0xEDFE0DD0, "cabecera del árbol de dispositivos")

    carga(2, INICIO + 0x2000)
    emite(0x451D, 0x157D, 0x050E)     # c.li a0, 7 / c.addi a0, -1 / c.slli a0, 3
    emite(0xC22A, 0x4592)             # c.swsp a0, 4(sp) / c.lwsp a1, 4(sp)
    exige(11, 48, "pila comprimida e instrucción de 32 bits alineada a dos bytes")
    enlace = INICIO + len(datos) + 2
    emite(0x2011, 0x9002)             # c.jal +4 / c.ebreak
    exige(1, enlace, "C.JAL devuelve PC+2")
    carga(5, INICIO + len(datos) + 8 + 4)
    enlace = INICIO + len(datos) + 2
    emite(0x9282, 0x9002)             # c.jalr x5 / c.ebreak
    exige(1, enlace, "C.JALR devuelve PC+2")

    # funct3, operandos y resultado de la extensión M.
    for f, a, b, esperado in (
        (0, -3, 7, -21), (1, -3, 0x7FFFFFFF, -2), (2, -3, -1, -3), (3, -3, -1, -4),
        (4, -17, 5, -3), (5, -7, 8, 0x1FFFFFFF), (6, -17, 5, -2), (7, -2, 8, 6),
        (4, 0x80000000, -1, 0x80000000), (6, 0x80000000, -1, 0),
        (4, 7, 0, -1), (5, 7, 0, -1), (6, -7, 0, -7), (7, -7, 0, -7),
    ):
        carga(7, a)
        carga(8, b)
        emite(0x028384B3 | f << 12)     # x9 = x7 op x8
        exige(9, esperado, f"M funct3={f}, {a} y {b}")

    # Todos los AMO devuelven el valor anterior y cambian la memoria.
    previo = 0x80000005
    carga(5, previo)
    carga(6, 7)
    guarda, lee = 0x00512023, 0x00012483   # sw x5, 0(sp) / lw x9, 0(sp)
    amo = 0x006124AF                       # amoadd.w x9, x6, (sp)
    for f, esperado in ((0, previo + 7), (1, 7), (4, previo ^ 7), (8, previo | 7),
                        (12, previo & 7), (16, previo), (20, 7), (24, 7), (28, previo)):
        emite(guarda, amo | f << 27)
        exige(9, previo, f"AMO {f}, valor anterior")
        emite(lee)
        exige(9, esperado, f"AMO {f}, resultado")
    emite(guarda, 0x140124AF)              # lr.w.aq x9, (sp)
    exige(9, previo, "LR.W")
    emite(0x1A6124AF)                      # sc.w.rl x9, x6, (sp)
    exige(9, 0, "SC.W con reserva")
    emite(0x185124AF)                      # sc.w x9, x5, (sp)
    exige(9, 1, "SC.W sin reserva")
    emite(lee)
    exige(9, 7, "SC.W fallida conserva el dato")

    carga(11, 0x6000)
    emite(0x1005A073)                      # csrs sstatus, x11 habilita FS
    carga(12, 0x3FC00000)                  # 1,5
    emite(0xF00600D3, 0x0010F153, 0x1020F1D3, 0xE00184D3)  # f2 = 1,5 + 1,5 / f3 = 1,5 * f2
    exige(9, 0x40900000, "FADD.S y FMUL.S")
    emite(0x420101D3, 0x00313427, 0x00813207, 0xC20214D3)  # FCVT.D.S, FSD, FLD, FCVT.W.D
    exige(9, 3, "conversión y memoria de doble precisión")

    carga(17, 1)                          # SBI console_putchar
    for c in MARCA + b"\n":
        emite(c << 20 | 0x513, 0x73)
    carga(17, 8)                          # SBI shutdown
    emite(0x73, 0x00100073)
    return bytes(datos), fallos


def documento(kernel, *, comprimir=True, con_hijos=False, tam_disco=512, dtb=None):
    """Una página en blanco y tres adjuntos, escritos con la biblioteca estándar."""
    objetos = [b"", b"<</Type/Pages/Count 1/Kids[3 0 R]>>",
               b"<</Type/Page/Parent 2 0 R/MediaBox[0 0 100 100]/Resources<<>>>>"]
    nombres = []
    for nombre, datos in (("arranque.dtb", arbol() if dtb is None else dtb),
                          ("kernel.bin", kernel), ("raiz.bin", bytes(512))):
        i = len(objetos) + 1
        nombres.append(f"({nombre}) {i} 0 R")
        objetos.append(f"<</Type/Filespec/F({nombre})/EF<</F {i+1} 0 R>>>>".encode())
        z = zlib.compress(datos) if comprimir else datos
        filtro = "/Filter/FlateDecode" if comprimir else ""
        tam = tam_disco if nombre == "raiz.bin" else len(datos)
        objetos.append((f"<</Type/EmbeddedFile{filtro}/Length {len(z)}/Params<</Size {tam}>>>>"
                        "stream\n").encode() + z + b"\nendstream")
    rama = f"/Names[{' '.join(nombres)}]"
    if con_hijos:
        objetos.append(f"<<{rama}/Limits[(arranque.dtb)(raiz.bin)]>>".encode())
        rama = f"/Kids[{len(objetos)} 0 R]"
    objetos[0] = f"<</Type/Catalog/Pages 2 0 R/Names<</EmbeddedFiles<<{rama}>>>>>>".encode()
    pdf = bytearray(b"%PDF-1.7\n%\xe2\xe3\xcf\xd3\n")
    xref = [b"0000000000 65535 f \n"]
    for i, obj in enumerate(objetos, 1):
        xref.append(f"{len(pdf):010d} 00000 n \n".encode())
        pdf.extend(f"{i} 0 obj\n".encode() + obj + b"\nendobj\n")
    inicio = len(pdf)
    pdf.extend(f"xref\n0 {len(xref)}\n".encode() + b"".join(xref))
    pdf.extend(f"trailer\n<</Size {len(xref)}/Root 1 0 R>>\nstartxref\n{inicio}\n%%EOF\n".encode())
    return bytes(pdf)


def prueba(lectores):
    kernel, fallos = programa()
    with tempfile.TemporaryDirectory() as carpeta:
        pdf = Path(carpeta) / "cpu.pdf"
        datos_pdf = documento(kernel)
        pdf.write_bytes(datos_pdf)
        sin_comprimir = Path(carpeta) / "crudo.pdf"
        sin_comprimir.write_bytes(documento(kernel, comprimir=False, con_hijos=True))
        disco = zlib.compress(bytes(512))
        corrupto = disco[:-1] + bytes([disco[-1] ^ 1])
        assert datos_pdf.count(disco) == 1
        casos = {
            "sin_disco": datos_pdf.replace(b"raiz.bin", b"otro.bin"),
            "sin_nucleo": datos_pdf.replace(b"kernel.bin", b"ningun.bin"),
            "sin_arbol": datos_pdf.replace(b"arranque.dtb", b"distinto.dtb"),
            "adler32": datos_pdf.replace(disco, corrupto),
            "tam_grande": documento(kernel, tam_disco=10**22),
            "tam_corto": documento(kernel, tam_disco=511),
            "tam_fraccion": documento(kernel, tam_disco=512.5),
            "cabecera_dtb": documento(kernel, dtb=arbol()[:40]),
        }
        for exe in lectores:
            # La orden de la arena siempre debe producir una página estática.
            prefijo = Path(carpeta) / "estatica"
            normal = subprocess.run([exe, pdf, "128", prefijo, "1"], stdin=subprocess.DEVNULL,
                                    capture_output=True, check=True, timeout=12)
            assert MARCA not in normal.stdout
            assert [json.loads(x)["paso"] for x in normal.stdout.splitlines()] == ["motor", "abrir", "pagina"]
            assert (Path(carpeta) / "estatica_p1.ppm").is_file()
            r = subprocess.run([exe, "--linux", pdf, "5"], stdin=subprocess.DEVNULL,
                               capture_output=True, timeout=12)
            if r.returncode or MARCA not in r.stdout.splitlines():
                salida = (r.stdout + r.stderr).decode(errors="replace")
                pc = re.search(r"sepc=([\da-fA-F]+)", salida)
                causa = fallos.get(int(pc[1], 16), "arranque o salida") if pc else "sin consola"
                raise AssertionError(f"{exe}, {causa}, salida {r.returncode}\n{salida}")
            print(f"{exe} superó {len(fallos)} comprobaciones RV32IMAFDC, consola y apagado SBI")

            r = subprocess.run([exe, "--linux", sin_comprimir, "5"], stdin=subprocess.DEVNULL,
                               capture_output=True, timeout=12, check=True)
            assert MARCA in r.stdout.splitlines()
            for nombre, datos in casos.items():
                otro = Path(carpeta) / (nombre + ".pdf")
                otro.write_bytes(datos)
                r = subprocess.run([exe, "--linux", otro, "3"], stdin=subprocess.DEVNULL,
                                   capture_output=True, timeout=8)
                aviso = b"Imagen de arranque" if nombre == "cabecera_dtb" else b"adjuntos"
                assert r.returncode == 1 and MARCA not in r.stdout and aviso in r.stdout, (nombre, r)
            for limite in ("0", "1801", "3s", "-5"):
                r = subprocess.run([exe, "--linux", pdf, limite], capture_output=True, timeout=5)
                assert r.returncode == 2 and MARCA not in r.stdout
            bucle = Path(carpeta) / "espera.pdf"
            bucle.write_bytes(documento(struct.pack("<I", 0x0000006F)))  # jal x0, 0
            r = subprocess.run([exe, "--linux", bucle, "1"], stdin=subprocess.DEVNULL,
                               capture_output=True, timeout=8)
            assert r.returncode == 124, (r.returncode, r.stdout)
            print(f"{exe} respetó el modo estático y el plazo, leyó adjuntos en /Kids y rechazó {len(casos)} PDF incorrectos")


if __name__ == "__main__":
    ruta = Path(__file__).parent / "bin"
    sufijo = ".exe" if os.name == "nt" else ""
    normal = ruta / ("fiuuboom" + sufijo)
    prueba(sys.argv[1:] or [normal])
