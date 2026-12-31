"""Compara el barrido directo de un JPEG con los mismos bloques guardados. Requiere numpy.

    python jpeg_bloques.py
    python jpeg_bloques.py --exe bin/fiuuboom_ub
"""
import argparse
import struct

import numpy as np

import pruebas_grandes as pg


def segmento(marca, datos):
    return struct.pack(">BBH", 255, marca, len(datos) + 2) + datos


def empaqueta(bits):
    bits += "1" * (-len(bits) % 8)
    return int(bits, 2).to_bytes(len(bits) // 8, "big").replace(b"\xff", b"\xff\0")


GRISES = (128, 79, 161, 128, 203, 119, 124, 201)


def jpeg(lado, largo, cada):
    """Un componente, ocho bloques que se repiten y reinicios que pueden cortar la secuencia."""
    tabla = segmento(0xDB, b"\0" + b"\1" * 64)
    marco = segmento(0xC0, struct.pack(">BHHB", 8, lado, lado, 1) + b"\1\x11\0")
    # DC: la categoría en cuatro bits. AC: 000 (+5 bits), 001 (+8), 010 (16 ceros),
    # 011 (14 ceros y 5 bits). El fin de bloque cabe en la tabla rápida o exige 11 bits.
    dc = bytes([0, 0, 0, 0, 12] + [0] * 12) + bytes(range(12))
    cuentas = [0] * 16
    cuentas[2] = 4
    cuentas[10 if largo else 2] += 1
    ac = bytes([16, *cuentas, 0x05, 0x08, 0xF0, 0xE5, 0])
    fin = "10000000000" if largo else "100"
    ultimo = "010" * 3 + "01111111"  # AC en la posición 63, sin fin de bloque
    formas = (ultimo, "00011111" + fin, fin, "010" * 3 + fin, fin, "00111001000" + fin, fin, fin)
    inicio = segmento(0xDA, b"\1\1\0\0\x3f\0")
    datos = bytearray(b"\xff\xd8" + tabla + marco + segmento(0xC4, dc + ac))
    if cada:
        datos += segmento(0xDD, struct.pack(">H", cada))
    datos += inicio
    bits = []
    anterior = 0
    for i in range((lado // 8) ** 2):
        if cada and i and i % cada == 0:
            datos += empaqueta("".join(bits)) + bytes([255, 0xD0 + (i // cada - 1) % 8])
            bits.clear()
            anterior = 0
        valor = (GRISES[i % 8] - 128) * 8
        delta = valor - anterior
        anterior = valor
        n = delta.bit_length()
        bits.append(f"{n:04b}")
        if n:
            bits.append(format(delta if delta > 0 else delta + (1 << n) - 1, f"0{n}b"))
        bits.append(formas[i % 8])
    datos += empaqueta("".join(bits))
    # Repetir la misma tabla después del barrido fuerza jSerie en fJpg.
    return bytes(datos) + b"\xff\xd9", bytes(datos) + tabla + b"\xff\xd9"


def dibuja(exe, lado, datos):
    pdf = pg.hace({
        1: ("/Type/Catalog/Pages 2 0 R", None),
        2: ("/Type/Pages/Kids[3 0 R]/Count 1", None),
        3: (f"/Type/Page/Parent 2 0 R/MediaBox[0 0 {lado} {lado}]"
            "/Resources<</XObject<</I 5 0 R>>>>/Contents 4 0 R", None),
        4: ("", f"q {lado} 0 0 {lado} 0 0 cm /I Do Q".encode()),
        5: (f"/Type/XObject/Subtype/Image/Width {lado}/Height {lado}"
            "/ColorSpace/DeviceGray/BitsPerComponent 8/Filter/DCTDecode", datos),
    })
    rc, salida, imagen = pg.dibuja(pdf, lado, exe)
    if rc or imagen is None or '"aviso"' in salida:
        raise RuntimeError(salida)
    return imagen


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--exe", default=pg.p.EXE)
    args = parser.parse_args()
    for lado, largo, cada in ((64, False, 0), (64, True, 5), (1024, False, 0)):
        directo, serie = (dibuja(args.exe, lado, d) for d in jpeg(lado, largo, cada))
        np.testing.assert_array_equal(directo, serie)
        # Comprobar también el dibujo en sí, por si las dos rutas se equivocan igual.
        for i, gris in enumerate(GRISES):
            bloque = directo[:8, 8*i:8*i+8, 0]
            if i in (0, 1, 5):
                if np.ptp(bloque) == 0:
                    raise AssertionError(f"El bloque {i} ha perdido los AC")
            else:
                np.testing.assert_array_equal(bloque, gris)
        print(f"JPEG {lado} px, fin largo {largo}, reinicio cada {cada} bloques, idéntico")


if __name__ == "__main__":
    main()
