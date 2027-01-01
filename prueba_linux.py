"""Prueba de integración con el Linux de TinyEMU en un PDF preparado localmente.

    python prueba_linux.py salida/linux.pdf bin/fiuuboom bin/fiuuboom_ub

No descarga imágenes ni requiere un motor de JavaScript. Usar solo un PDF de confianza.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import platform
import subprocess
import tempfile


def consola(exe, pdf, ordenes):
    r = subprocess.run([exe, "--linux", pdf, "60"], input=ordenes.encode("ascii"),
                       capture_output=True, timeout=70)
    salida = r.stdout.decode("ascii", "replace")
    if r.returncode:
        raise RuntimeError(f"El invitado terminó con {r.returncode}\n{salida[-2048:]}\n"
                           + r.stderr.decode(errors="replace")[-1024:])
    if b"\x1b" in r.stdout:
        raise AssertionError("El terminal del invitado envió un escape al anfitrión")
    return [l.strip() for l in salida.splitlines()]


def prueba(exe, pdf):
    huella = hashlib.sha256(pdf.read_bytes()).digest()
    print(f"{platform.system()} {platform.machine()} · {exe.name} · PDF {huella.hex()}", flush=True)
    with tempfile.TemporaryDirectory() as d:
        prefijo = Path(d) / "portada"
        r = subprocess.run([exe, pdf, "900", prefijo, "1"], capture_output=True,
                           check=True, timeout=30, stdin=subprocess.DEVNULL)
        lineas = [json.loads(l) for l in r.stdout.splitlines()]
        assert [x["paso"] for x in lineas] == ["motor", "abrir", "pagina"], lineas
        assert "error" not in lineas[-1] and "aviso" not in lineas[-1], lineas
        assert (Path(d) / "portada_p1.ppm").stat().st_size > 10000
    primero = consola(exe, pdf, "uname -m\nuname -r\ncat /proc/cpuinfo\n/bin/busybox | head -n 1\n"
                      "echo $((137 * 23))\necho temporal > /root/prueba_fiuu\n"
                      "cat /root/prueba_fiuu\nsync && echo SINCRONIZADO\n")
    assert {"riscv32", "3151", "temporal", "SINCRONIZADO"} <= set(primero), primero
    for texto in ("rv32imafdc", "sv32", "BusyBox v", "4.15.0-"):
        linea = next((l for l in primero if texto in l), None)
        assert linea, primero
        print(linea)
    segundo = consola(exe, pdf, "test ! -f /root/prueba_fiuu && echo LIMPIO\nuname -s\n")
    assert "LIMPIO" in segundo and "Linux" in segundo, segundo
    assert hashlib.sha256(pdf.read_bytes()).digest() == huella
    print(f"{exe} pasó portada, dos arranques, órdenes, CPU, sincronización y disco temporal")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pdf", type=Path)
    parser.add_argument("lectores", type=Path, nargs="*")
    args = parser.parse_args()
    normal = Path(__file__).parent / "bin" / ("fiuuboom.exe" if os.name == "nt" else "fiuuboom")
    for lector in args.lectores or [normal]:
        prueba(lector.resolve(), args.pdf.resolve())
