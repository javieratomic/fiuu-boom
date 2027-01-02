# Linux RV32 desde Fiuu-Boom

Esta función experimental de la 0.12.0 ejecuta Linux en una máquina virtual escrita en RPG IV. La portada del PDF se puede abrir en cualquier visor. Para arrancar la máquina se necesita el lector con el modo `--linux` o, en Windows, `--linux-ventana`.

El PDF contiene el programa del invitado y sus datos. El lector implementa el procesador y los dispositivos. Al ejecutar la orden normal de PDF Arena se dibuja la página, aunque el documento contenga un núcleo. No se buscan acciones JavaScript ni se arranca una máquina por el nombre del archivo. Los PDF que llevan su propio emulador en JavaScript, como [LinuxPDF](https://github.com/ading2210/linuxpdf), no se convierten automáticamente.

## Arrancar

Con la demostración ya preparada, en Windows se puede abrir `Iniciar Linux.cmd` o ejecutar en PowerShell desde la carpeta que contiene el ejecutable y el PDF.

```powershell
.\fiuuboom.exe --linux-ventana .\linux.pdf 1800
.\fiuuboom.exe --linux .\linux.pdf 180
```

En una terminal de Linux o macOS, se puede usar la compilación local del proyecto.

```sh
bin/fiuuboom --linux linux.pdf 180
```

Cuando aparezca `~ #`, escribe una orden y pulsa Intro. Algunas pruebas útiles son `uname -a`, `cat /proc/cpuinfo`, `ls /`, `echo $((6*7))` y `/bin/busybox`. El disco se modifica en memoria. Una sesión nueva vuelve a partir del contenido del PDF. El script de inicio de la imagen de ejemplo vuelve a abrir el intérprete si escribes `exit`. Para terminar cierra la ventana o pulsa Ctrl+C en la terminal anfitriona.

- El último argumento fija el tiempo de sesión en segundos, incluida la apertura. Por defecto son 180, con valores admitidos de 1 a 1800. La ventana muestra el tiempo restante. El límite devuelve el código 124.
- La consola gráfica de Windows tiene 80 columnas y 25 filas. Admite el teclado físico y los botones en pantalla. Mayus y Ctrl en pantalla afectan a la siguiente pulsación. Se admite texto ASCII y un subconjunto de las operaciones de cursor y borrado. No se ofrece un escritorio gráfico de Linux.
- La terminal acepta órdenes por entrada estándar. Si se cierra una tubería tras enviar órdenes, termina tras aproximadamente un segundo en reposo sin más caracteres. Para procesos que necesiten más tiempo mantén abierta la entrada. La salida se limita a 4 MiB de texto y no se reenvían escapes al terminal del equipo.
- El modo de consola es independiente del protocolo JSON y PPM del lector de páginas.

## Preparar el PDF de ejemplo

El [empaquetador](linux_pdf.py) y el [generador del árbol de dispositivos](plataforma_rv.py) son herramientas de construcción. Solo se necesita Python para preparar el documento, traducir los fuentes con el compilador del proyecto o ejecutar las pruebas. **El ejecutable y el PDF bastan para usar la máquina.**

```sh
python -m pip install reportlab pypdf
python linux_pdf.py --descargar --salida linux.pdf
```

Solo `--descargar` autoriza al empaquetador a conectarse a la red. Usa el [archivo de imágenes RV32 de TinyEMU](https://bellard.org/tinyemu/diskimage-linux-riscv-2018-09-23.tar.gz) del 23 de septiembre de 2018. Verifica el SHA-256 antes de leer los dos miembros y conserva el archivo en `bin/rv/linux-riscv.tar.gz`. Con una copia local se puede omitir la descarga.

```sh
python linux_pdf.py --archivo bin/rv/linux-riscv.tar.gz --salida linux.pdf
```

También se pueden empaquetar imágenes propias de confianza compatibles con esta placa.

```sh
python linux_pdf.py --kernel kernel.bin --raiz raiz.bin --salida propio.pdf
```

La imagen de ejemplo combina Linux 4.15 y BusyBox 1.21.1. El arranque utiliza el `/sbin/init` de la imagen, con `console=hvc0 root=/dev/vda rootfstype=ext4 rw`. La imagen es antigua, de demostración. La advertencia del invitado sobre protección de memoria procede de este kernel. No se han incorporado las imágenes de terceros al código fuente del lector. Consulta las [fuentes y avisos de TinyEMU](https://bellard.org/tinyemu/) antes de redistribuirlas.

## Formato y límites de la placa

En el catálogo del PDF, `/Names /EmbeddedFiles` contiene tres nombres lógicos. El lector comprueba los adjuntos, los mantiene en memoria y nunca usa sus nombres como rutas del sistema anfitrión.

| Nombre | Contenido | Límite |
|---|---|---:|
| `kernel.bin` | Imagen binaria plana RV32 en modo supervisor | 32 MiB |
| `raiz.bin` | Disco de bloques de 512 bytes, múltiplo de un sector | 64 MiB |
| `arranque.dtb` | Árbol de dispositivos FDT v17 | 64 KiB |

Se admiten flujos sin comprimir o con un único filtro Flate sin parámetros. Se comprueba el fin del flujo, su tamaño y la suma Adler-32. No se admiten adjuntos ambiguos, cifrados ni externos. Las comprobaciones de formato no autentican al autor.

- [CPU](rpg/rvcpu.rpgle) de un hart con RV32I, multiplicación y división, operaciones atómicas, [instrucciones comprimidas](rpg/rvcomprime.rpgle) y [coma flotante F/D](rpg/rvflota.rpgle). La aritmética usa la coma flotante del anfitrión. Algunos redondeos e indicadores de excepciones de precisión doble son aproximados.
- [128 MiB de RAM y MMU Sv32](rpg/rvmem.rpgle) a partir de `0x80000000`. El [arranque en modo supervisor](https://docs.kernel.org/arch/riscv/boot.html) entra en `0x80400000` con `a0=0`, `a1=0x84000000` y la traducción desactivada. El lector atiende un subconjunto de SBI, los traps y el temporizador.
- [VirtIO MMIO 2](rpg/rvvirtio.rpgle) con anillos separados para consola y disco. El controlador de interrupciones está en `0x0c000000`, la consola en `0x10001000` y el disco en `0x10002000`. No se ofrecen interfaces de red ni carpetas compartidas.
- [Extractor de adjuntos](rpg/rvpdf.rpgle), [sesión](rpg/rvlinux.rpgle), [ventana Win32](rpg/rvvista_windows.rpgle) y [teclado](rpg/rvteclado.rpgle). El invitado se ejecuta en el mismo proceso que el lector. **Usa únicamente documentos de confianza.** Los límites y la RAM separada no constituyen una barrera de seguridad auditada.

## Verificar

[Compila como de costumbre](README.md#compilar-y-probar). En Windows añade `.exe` a los nombres de los binarios.

```sh
python prueba_rv_cpu.py bin/fiuuboom bin/fiuuboom_ub
python prueba_linux.py linux.pdf bin/fiuuboom bin/fiuuboom_ub
```

La primera prueba genera sus propios PDF sin dependencias externas. Comprueba 45 resultados de la CPU, la consola, el apagado por SBI, el plazo y la lectura pasiva. Usa adjuntos comprimidos y sin comprimir, con un árbol de nombres de uno o dos niveles. Verifica que el lector rechace ocho documentos con adjuntos ausentes, tamaños inválidos, una suma Adler-32 incorrecta o una cabecera de arranque truncada.

La segunda utiliza el PDF de ejemplo, verifica la portada, arranca Linux dos veces, envía órdenes y comprueba que una escritura en el disco seguida de `sync` no persista ni altere el PDF.

La CI general usa la primera prueba sin descargar un sistema invitado. El [flujo de arranque y comparación](.github/workflows/contraste-arm.yml) se ejecuta en macOS y Linux ARM64 al subir la rama de desarrollo 0.12.0 o a petición. Descarga la imagen de TinyEMU, comprueba su huella y arranca Linux con el ejecutable optimizado y con UBSan. Solo conserva registros y medidas.

En cada equipo se compila también la 0.11.0 con la misma receta. [La comparación](comparar_versiones.py) genera los 13 PDF de la ronda de control (semilla 815199801) y mide sus 16 sesiones. Descarta del tiempo un par de calentamiento y alterna el orden de las versiones en seis pares. Registra apertura, dibujo y duración del proceso. Señala los casos que superen un 5 % de aumento en la mediana de los cocientes de apertura más dibujo y 1 ms de diferencia entre medianas. Ese aviso sirve para decidir qué repetir, no es un umbral oficial de la arena. También se miden por separado Pergamino y Abismo con las reglas de interactividad.

Se comprueban todas las imágenes, incluidas las del calentamiento. En cada posición y canal RGB se exige un valor que haya producido la 0.11.0 en esa misma posición y canal. Cuando hay discrepancias se repite la referencia hasta 24 veces fuera del cronometraje. Si la base siempre da el mismo resultado se exige igualdad exacta. La prueba falla ante valores nuevos, diferencias de más de un nivel por canal o fallos de los testigos de la arena.

Algunas páginas varían al agrupar las operaciones entre hilos. Si la base varía en la ejecución actual y hay al menos una imagen común entre ambos lectores, se pueden contrastar también [huellas históricas de la base](.github/controles-rgb.json). Se exige la misma revisión de la arena y del lector base, sistema, CPU, número de núcleos, semilla, tamaño y página. Al menos una imagen de la base actual debe coincidir con una de las históricas. Para resolver una discrepancia por esta vía, cada imagen completa de la candidata debe tener el mismo SHA-256 de sus bytes RGB que una imagen de la base. El informe conserva la discrepancia original y la marca como histórica.

El registro proviene de [dos mediciones anteriores en Actions](https://github.com/javieratomic/fiuu-boom/actions/runs/53200029214). Se conservan el identificador de cada artefacto y la huella de su ZIP. Para reconstruirlo, en el archivo `pares.json` de cada artefacto se toman exclusivamente las entradas `sha256.base` con más de una huella y con `rgb.salto_base` igual a 1. El lector de PDF nunca utiliza este archivo.

## Referencias

La implementación sigue la [ISA de RISC-V](https://docs.riscv.org/reference/isa/index.html), la [interfaz SBI](https://docs.riscv.org/reference/sbi/index.html) y las [interfaces MMIO y de colas de VirtIO](https://docs.oasis-open.org/virtio/virtio/v1.2/virtio-v1.2.html). El proyecto [LinuxPDF](https://github.com/ading2210/linuxpdf) inspiró la demostración. Se usa una placa propia en RPG, sin JavaScript ni un emulador externo.
