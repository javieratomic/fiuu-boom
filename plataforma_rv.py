"""Árbol de dispositivos de la placa virtual. Solo interviene al preparar el PDF."""
import struct


def arbol():
    """FDT v17, RV32 con 128 MiB, temporizador, PLIC, disco y consola VirtIO."""
    tabla = bytearray()
    instrucciones = bytearray()
    nombres = {}

    def celdas(*numeros):
        return struct.pack(">" + "I" * len(numeros), *numeros)

    def alinear():
        instrucciones.extend(bytes(-len(instrucciones) % 4))

    def nodo(nombre):
        instrucciones.extend(celdas(1) + nombre.encode("ascii") + b"\0")
        alinear()

    def fin():
        instrucciones.extend(celdas(2))

    def propiedad(nombre, *valores):
        if nombre not in nombres:
            nombres[nombre] = len(tabla)
            tabla.extend(nombre.encode("ascii") + b"\0")
        if valores and isinstance(valores[0], str):
            datos = b"".join(v.encode("ascii") + b"\0" for v in valores)
        else:
            datos = celdas(*valores)
        instrucciones.extend(celdas(3, len(datos), nombres[nombre]) + datos)
        alinear()

    nodo("")
    propiedad("#address-cells", 2)
    propiedad("#size-cells", 2)
    propiedad("model", "Fiuu-Boom RV32")
    propiedad("compatible", "fiuuboom,rv32")
    nodo("chosen")
    propiedad("bootargs", "console=hvc0 root=/dev/vda rootfstype=ext4 rw loglevel=6")
    fin()
    nodo("cpus")
    propiedad("#address-cells", 1)
    propiedad("#size-cells", 0)
    propiedad("timebase-frequency", 10000000)
    nodo("cpu@0")
    propiedad("device_type", "cpu")
    propiedad("compatible", "riscv")
    propiedad("reg", 0)
    propiedad("status", "okay")
    propiedad("riscv,isa", "rv32imafdc")
    propiedad("mmu-type", "riscv,sv32")
    propiedad("clock-frequency", 100000000)
    nodo("interrupt-controller")
    propiedad("#interrupt-cells", 1)
    propiedad("interrupt-controller")
    propiedad("compatible", "riscv,cpu-intc")
    propiedad("phandle", 1)
    fin()
    fin()
    fin()
    nodo("memory@80000000")
    propiedad("device_type", "memory")
    propiedad("reg", 0, 0x80000000, 0, 128 << 20)
    fin()
    nodo("soc")
    propiedad("#address-cells", 2)
    propiedad("#size-cells", 2)
    propiedad("compatible", "simple-bus")
    propiedad("ranges")
    nodo("plic@c000000")
    propiedad("compatible", "riscv,plic0")
    propiedad("reg", 0, 0x0C000000, 0, 0x400000)
    propiedad("interrupt-controller")
    propiedad("interrupts-extended", 1, 9)
    propiedad("#interrupt-cells", 1)
    propiedad("riscv,ndev", 2)
    propiedad("phandle", 2)
    fin()
    for direccion, irq in ((0x10001000, 1), (0x10002000, 2)):
        nodo(f"virtio@{direccion:x}")
        propiedad("compatible", "virtio,mmio")
        propiedad("reg", 0, direccion, 0, 0x1000)
        propiedad("interrupt-parent", 2)
        propiedad("interrupts", irq)
        fin()
    fin()
    fin()
    instrucciones.extend(celdas(9))
    inicio = 40 + 16  # cabecera y final de la tabla de reservas
    cadenas = inicio + len(instrucciones)
    return bytes(celdas(0xD00DFEED, cadenas + len(tabla), inicio, cadenas, 40,
                        17, 16, 0, len(tabla), len(instrucciones)) +
                 bytes(16) + instrucciones + tabla)
