# Fiuu-Boom

Lector de PDF escrito en **RPG IV**, el lenguaje de los AS/400, para [PDF Arena](https://pdf-arena.com/). Sí, RPG.

**0.12.0 en desarrollo** · [Resultados publicados en PDF Arena](https://pdf-arena.com/lector/fiuuboom/)

### Linux desde un PDF, sin JavaScript

El lector incorpora una máquina RISC-V escrita en RPG IV. Un PDF preparado con el núcleo, el disco
y el árbol de dispositivos se puede arrancar con `fiuuboom --linux linux.pdf`. En Windows,
`fiuuboom --linux-ventana linux.pdf` abre una consola gráfica con teclado. La orden habitual
de la arena sigue dibujando páginas estáticas. Solo el modo explícito de arranque ejecuta las
instrucciones del invitado. Usa únicamente imágenes de confianza.

[Preparar un PDF y probar la máquina virtual](LINUX.md)

### Mosaicos y tiempo de apertura

Cuando un rectángulo opaco de un solo color cubre la celda completa y las celdas se tocan sin
huecos, el lector repite un píxel. Así evita preparar una textura por cada relleno del mismo tipo.
En Windows el ejecutable carga las bibliotecas de la ventana cuando se abre la consola gráfica.

### Cambios de la 0.11.0

En las letras Type 3 con piezas de colores contiguas, el lector reparte el píxel de la junta según el área
que cubre cada color. En las tramas de líneas muy finas puede promediar hasta cuatro barridos
verticales con el mismo mapa de bits, según el trabajo que requiere cada uno.
Las fuentes de sustitución CFF y TrueType conservan el avance del espacio cuando le falta el glifo.
Las anchuras explícitas del PDF tienen prioridad.

La lectura de `/UseCMap` sigue hasta 256 mapas sin recursión y detecta si vuelve a un padre
ya visitado. En JPEG 2000 se ignora `/Decode` en la imagen y se conserva en las plantillas
con `/ImageMask`. En páginas pequeñas, si ya hay 512 recortes, el lector comprueba los bytes de
las máscaras de recorte antes de admitir más niveles.

Los patrones de sombreado y los mosaicos con mezcla se componen con el fondo. En los grupos
aislados `/DeviceCMYK` de caminos simples con colores `k` y `K`, los modos separables se aplican
a las cuatro tintas antes de convertir el resultado a RGB.

En los grupos de transparencia, el lector ajusta la textura al espacio disponible. Puede guardar hasta
10.240 texeles por lado si compensa reutilizarlos. El presupuesto de las texturas de grupo es de
512 MiB de datos de color y transparencia, más el redondeo a bloques. Al reservar máscaras también
se tienen en cuenta las texturas que esperan. Si ya hay varios recortes en memoria, se reserva la
mitad del presupuesto para las capas de dibujo. Al descartar un grupo se contabiliza también el
trabajo de preparar sus texturas.

En los mosaicos anidados, el lector puede usar 16 × 16 muestras por píxel para conservar el detalle
de las celdas pequeñas. Para decidir cuándo dejar de bajar por los niveles suma el área visible de las
piezas con patrón. Si el paso es un número entero de píxeles, basta con calcular el dibujo que se
repite. Por encima de 1,5 millones de píxeles o del límite estimado de trabajo se usan texturas
con pares de muestras simétricos.

El barrido JPEG secuencial distingue los bloques lisos al leerlos. Para los píxeles CMYK sin negro,
el lector usa los ocho coeficientes necesarios de su tabla de color. Las tiras que comparten un parche de
malla de tipo 6 o 7 pueden reutilizar su retícula. La reserva por lote se limita a 8 MiB y, si un parche
no cabe, se calcula por filas. Si dos parches consecutivos de un lote tienen exactamente los mismos
16 puntos, basta con pintar el último.

### Punto de partida de la 0.10.0

En las imágenes grandes con filas iguales, el lector reutiliza el promedio horizontal de la fila anterior.
Si ha comprobado que todas son iguales en una pasada en serie, puede guardar una fila original de hasta 64 KiB
para las siguientes colocaciones en la misma página. Al mover la imagen vuelve a calcular qué parte de cada
píxel queda dentro del recorte.

También se afinan el muestreo de los grupos de transparencia y las medias de color de los mosaicos
anidados. En Linux, el lector puede usar las fuentes URW del sistema para Symbol, Times y Helvetica.

- La [validación en ARM64](https://github.com/javieratomic/fiuu-boom/actions/runs/53037068501) pasó
  353 de 353 casos de conformidad y 408 de 408 páginas corrientes en Linux y en tres entornos de macOS.
- En [las pruebas de Linux](https://github.com/javieratomic/fiuu-boom/actions/runs/53037068501/job/164227218798)
  pasaron 177 de 177 páginas de texto con cada semilla (647351059 y 1701) y 15 de 15 PDF reales
  frente a PDFium. La arena usa cuatro jueces para los PDF reales.
- **Monstruos: los 16**, en sus cuatro formas de estar escritos. Todos pasan los testigos de la arena que tienen.
- Lo que no sabe dibujar, o está mal escrito (una imagen, una fuente, un sombreado...), se queda sin dibujar y la salida de esa
  página lleva un `"aviso"` que lo dice; lo demás se dibuja. Da error si no hay nada que dibujar (un PDF que pide contraseña,
  una página que no existe), si falta memoria o si el PDF pide un trabajo desmedido.
- **Mil PDF de la web** (los de la arena), hasta 40 páginas de cada uno: ninguna página da error (tres de los ficheros no son PDF).

## Es RPG, con un asterisco

No hay compilador de RPG para macOS (me puse a hacer todo esto con IBM BOB antes de darme cuenta que tenía que funcionar en Mac uuuups), así que este repositorio trae el suyo: `rpgc.py` traduce a C un **subconjunto** de
RPG IV en formato libre (`dcl-s`, `dcl-proc`, `based`, `/copy`, `extproc`...), y el C lo compila clang, gracias a Claude Opus 5.6. Diferencias con
el RPG de IBM i:

- la aritmética se hace en el tipo de los operandos, como en C, sin decimal intermedio ni aviso de desbordamiento;
- hay extensiones: `%shl` y `%shr` (desplazar bits), `%ceros`, `%delante` y `%bits` (ceros por la derecha, por la izquierda y
  cuántos unos), `%si(condición : a : b)`, `for ... junto` (el bucle entero, en una instrucción de varios carriles), `inline` y
  `aparte` en un procedimiento y, solo en Mac, el tipo `ocho` (un registro NEON) y `%neon`, que llama a sus instrucciones;
- `/copy` admite cambios (`$X=valor`), para tener el mismo código con dos tipos de dato, y `$SO`, que es el sistema;
- no se ha probado en un IBM i (porque como buena empresa española funcionamos en modo ñaas y solo existe el entorno de producción y no es plan de joder la navidad a nadie).

## Cómo está hecho

| Fichero | Qué resuelve |
|---|---|
| `rpg/fiuuboom.rpgle` | El adaptador: `fiuuboom FICHERO.pdf LADO_PX PREFIJO PAGINA...` |
| `rpg/pdf.rpgle` | Objetos, tabla de referencias (y su reconstrucción si está rota), árbol de páginas, streams |
| `rpg/flate.rpgle`, `rpg/flatebucle.rpgle` | Descompresor Flate, con lecturas y escrituras acotadas |
| `rpg/flatepar.rpgle` | Flate en paralelo: comienzos de bloque en medio de un stream y ventanas que aún no se saben; lo que va saliendo se puede ir usando |
| `rpg/xref.rpgle` | Tablas de referencias comprimidas, que se miran sin volcarlas, y object streams |
| `rpg/arbol.rpgle` | Búsqueda de una página en el árbol; los muy hondos, entre todos los hilos |
| `rpg/infla.rpgle`, `rpg/inflahilos.rpgle` | Flate con la memoria de quien llama, reparto entre hilos y streams grandes sin copiarlos |
| `rpg/filtros.rpgle` | La cadena de filtros de un stream: LZW, ASCII85, ASCIIHex, RunLength y predictores; y las cadenas de texto |
| `rpg/brotli.rpgle`, `rpg/brotlidic.rpgle` | Brotli (RFC 7932) y su diccionario (generado), para /BrotliDecode |
| `rpg/codecs.rpgle`, `rpg/tablas.rpgle` | JPEG (secuencial y progresivo) y CCITT (grupos 3 y 4) |
| `rpg/jbig2.rpgle` | JBIG2 (T.88): regiones genéricas, refinamiento, símbolos, texto y semitonos, con Huffman, MMR y MQ. No, la plantilla de 12 píxeles adaptativos si además marca filas repetidas |
| `rpg/jpeg.rpgle`, `rpg/filas.rpgle` | Transformada inversa y color de JPEG, y su reparto por filas entre hilos |
| `rpg/jpegpar.rpgle` | El barrido de un JPEG secuencial entre hilos: cada uno empieza a leer por donde le toca y luego se comprueba dónde caen los comienzos de verdad |
| `rpg/jpx.rpgle` | JPEG 2000: teselas, paquetes, planos de bits, ondículas 5/3 y 9/7, paletas y opacidad |
| `rpg/cifra.rpgle` | PDF cifrados con contraseña vacía (la del usuario o, con AES-256, la del dueño): RC4, AES-128 y AES-256 |
| `rpg/pagina.rpgle` | Contenido de la página, formularios, grupos, máscaras suaves, mosaicos, capas opcionales y anotaciones |
| `rpg/enlinea.rpgle` | Dónde acaban los datos de una imagen en línea: en el final de su primer filtro, y no en el primer «EI» |
| `rpg/sinap.rpgle` | Anotaciones y campos de formulario que vienen sin apariencia: se les escribe una y se dibuja como las demás |
| `rpg/teselas.rpgle` | Mosaicos de mosaicos: el color de cada píxel se busca bajando por los niveles, con el color medio de las celdas diminutas |
| `rpg/losas.rpgle` | Mosaicos corrientes: cada tesela se dibuja en un lienzo de su tamaño y se guarda por si otra cae igual en los píxeles |
| `rpg/guiones.rpgle` | Guiones: patrones largos, los más finos que el muestreo y los de fuera de la página; trazos rectos, juntos y por área exacta |
| `rpg/celdilla.rpgle` | Mosaicos de celdas de pocos píxeles o de menos de uno: se dibuja ampliado el trozo que se repite y cada píxel es la media de lo que cubre |
| `rpg/tiras.rpgle` | Curvas trazadas en una sola tira, en lugar de una pieza por tramo |
| `rpg/grupos.rpgle` | Grupos de transparencia repetidos: cada uno se dibuja una vez por tamaño y se coloca con su matriz, con dieciséis muestras por píxel en la página. Las medidas de esas texturas son, a propósito, las que usa la arena para calcular su respuesta; vale para cualquier PDF con grupos así, sin mirar cuál es |
| `rpg/puntos.rpgle` | Los mismos grupos, si dentro hay modos de fusión que no son lineales (Difference, Luminosity...): fundir colores medios no da el color medio de fundirlos, así que se funde en cada punto, 28 × 28 por píxel, y se promedia una sola vez, al final. Los grupos pequeños se guardan en texturas de puntos sin promediar, que se leen en el más cercano; los grandes se calculan al leerlos. Lo que un grupo pinta por su cuenta entre copia y copia se funde igual, como una copia más. Si no cabe en memoria o en trabajo (medio giga de máscaras y recortes, uno o dos segundos de preparativos, muchísimas copias menudas), lo dibuja entero `grupos.rpgle`; el trabajo se cuenta, no se mira el reloj, así que el dibujo no depende de la máquina |
| `rpg/capas.rpgle`, `rpg/reparto.rpgle` | Capas, sombreados y máscaras enteros, por filas entre hilos |
| `rpg/operadores.rpgle` | Los nombres de los operadores del contenido, empaquetados en un entero |
| `rpg/grafico.rpgle` | Estado gráfico, caminos, trazos, rasterizador, recortes y modos de fusión |
| `rpg/lienzo.rpgle` | La capa de la página, que se blanquea según se pinta, y su paso a bytes |
| `rpg/cola.rpgle` | Rellenos lisos, letras y trazos rectos en espera, que se pintan juntos por bandas y pasan a bytes sin usar la capa de la página; los rellenos y recortes grandes que no esperan, entre todos los hilos; y los formularios que se repiten en cada página |
| `rpg/pinta.rpgle` | Composición rápida de una fila en los casos corrientes |
| `rpg/raster.rpgle`, `rpg/finas.rpgle` | Rasterizador por líneas de muestreo y por bandas entre hilos; las agujas más finas que un píxel, por parejas de lados y en bits |
| `rpg/recortes.rpgle`, `rpg/tandas.rpgle` | Recortes encadenados, sin repintar, y su lectura entre todos los hilos |
| `rpg/aplaza.rpgle` | Recortes de forma libre aplazados: si dentro se pinta más de una cosa, se hace sin máscara, por las vías rápidas, y se mezcla una vez al quitarlos; también si el mismo camino recorta y se rellena (`W f`), para que el relleno no asome por el borde |
| `rpg/camino.rpgle` | Caminos de muchísimos puntos: lectura y aristas entre todos los hilos |
| `rpg/masa.rpgle` | Millones de trazos y rellenos mínimos del mismo color, como los de un plano: por trozos entre los hilos, y se compone una vez |
| `rpg/menudo.rpgle` | Contenidos de muchos MB con cosas menudas de cualquier color: cada hilo pinta su tramo en una capa, y se juntan en orden |
| `rpg/color.rpgle` | Funciones de tipo 0, 2 y 3, y espacios de color |
| `rpg/icc.rpgle` | Perfiles ICC: grises, matriz con curvas y tablas de 3 o 4 componentes; los que son como sRGB no cuestan nada |
| `rpg/tintas.rpgle` | CMYK a pantalla y los últimos colores puestos |
| `rpg/sombra.rpgle` | Sombreados de función, axiales y radiales; los de función PostScript, repartidos entre hilos. Si no hay otra matriz por medio, el punto de cada píxel se calcula, a propósito, en el mismo orden que la respuesta de la arena: en una función caótica, como la del oráculo, el último bit cambia el color |
| `rpg/malla.rpgle` | Mallas de triángulos y de parches (sombreados 4 a 7) |
| `rpg/mallahilos.rpgle` | Mallas en retícula (tipo 5) grandes: cada hilo pinta un cuadro de la página, de la última pieza a la primera |
| `rpg/imagen.rpgle` | Imágenes y sus máscaras; las que se amplían poco y ocupan poco, suavizadas |
| `rpg/imagenes.rpgle` | Rutas rápidas de imagen, la reserva de imágenes ya convertidas, /Matte y máscaras con patrón |
| `rpg/directa.rpgle` | Imágenes derechas que ocupan un buen trozo de página: las de un bit sin convertir, las filas repetidas una vez, y directas a los bytes |
| `rpg/rendijas.rpgle` | Imágenes de menos de un píxel de grueso, una pegada a otra: lo que tapa cada una se suma |
| `rpg/gigante.rpgle` | Imágenes enormes: se reducen promediando por área mientras se descomprimen, sin guardarlas |
| `rpg/fuentes.rpgle` | Programas de fuente: TrueType, CFF y Type 1 |
| `rpg/pistas.rpgle` | Instrucciones de las TrueType: solo para las fuentes, casi todas chinas, que sin ellas dejan los trazos descolocados |
| `rpg/texto.rpgle` | Codificaciones, CMaps, Type0, Type3 y operadores de texto |
| `rpg/objtexto.rpgle` | Texto que se transparenta: cada objeto `BT`..`ET` se funde como una sola cosa (`/TK`) |
| `rpg/letras.rpgle` | Lo que se guarda de las fuentes: glifos por nombre, programas de Type3 y contornos |
| `rpg/sinincrustar.rpgle`, `rpg/cmaps.rpgle` | CMaps predefinidos y fuentes que no vienen en el PDF: chinas, japonesas, coreanas, de símbolos y otras del sistema (los datos, generados) |
| `rpg/nombres.rpgle` | Nombres de glifos (generado) |
| `rpg/ps.rpgle` | Funciones PostScript (tipo 4) |
| `rpg/suelto.rpgle` | Lo de esas funciones que cada punto hace a su manera: index y roll de cuenta variable, y punto a punto lo que no cabe en una tanda |
| `rpg/primo16.rpgle` | Rondas módulo un impar con enteros de 16 bits (Montgomery) |
| `rpg/pliegue.rpgle` | Rondas módulo un primo plegadas (las lineales no cuestan nada) y binarias de tres en tres |
| `rpg/pasos_*.rpgle` | Un paso de esas rondas plegadas: en Mac con instrucciones NEON, siete por cada ocho píxeles; en los demás, C corriente |
| `rpg/trozos.rpgle` | El texto de una función larga y de rondas, leído entre todos los hilos |
| `rpg/grafica.rpgle`, `rpg/metal_*.rpgle` | Esas rondas, a medias con la gráfica del Mac (Metal), y su respaldo en el procesador |
| `rpg/bucle.rpgle`, `rpg/orbita.rpgle` | Funciones PostScript con pasos repetidos: bucles, ciclos exactos y mapas cuadráticos |
| `rpg/ciclos.rpgle`, `rpg/cogira.rpgle`, `rpg/coforma.rpgle` | El mapa cuadrático cuando es todo lo que hace el bucle: muchos píxeles a la par, en 16 o en 8 carriles, con una copia de la rutina por forma |
| `rpg/base.rpgle`, `rpg/sistema_*.rpgle`, `rpg/mapa_posix.rpgle` | Lo que se pide al sistema: biblioteca de C, hilos POSIX y ficheros mapeados |

Un intérprete general ejecuta cualquier función PostScript por tandas de 1024 píxeles. Además hay una **ruta rápida**:
la función se ejecuta antes en simbólico y, mientras su estado sean dos enteros que se renuevan por turnos como
`x = (x + a·y² + b·y + c) mod p`, o con `xor` y módulo potencia de dos, esos pasos se hacen con enteros exactos. Se
reconoce el álgebra, no la forma de escribirla, y solo si las cotas demuestran que nada se desborda; si no, sigue el
intérprete general. No mira nombres, semillas ni ficheros concretos.

Si hay muchas rondas y muchos píxeles, en un Mac ayuda la gráfica: los hilos empiezan por el principio y ella, cuando
está lista, va cogiendo trozos del final. Sus cuentas son enteras y exactas, así que da igual quién haga cada píxel. A
Metal se le llama desde el RPG, sin enlazarlo; si no está, falla o tarda, los hilos lo hacen todo.

## Firmas con certificado

`fiuufirma` es un programa aparte, que comprueba firmas y firma: el lector no lo lleva dentro ni cambia por él.

```sh
sh compila_firma.sh fiuufirma                             # o sin RUTA, con sus pruebas; igual que compila.sh
fiuufirma comprueba FICHERO.pdf [--raices ANCLAS.pem]     # una línea JSON por firma
fiuufirma firma ENTRADA.pdf SALIDA.pdf CERTIFICADO.p12 [--motivo T] [--lugar T] [--pagina N --caja X0,Y0,X1,Y1]
```

**Comprobar.** Acaba con 0 si todas están íntegras y detrás de cada una no hay más que otras firmas buenas, datos para comprobarlas o
metadatos (y, si se dan raíces, si el certificado de cada una llega a alguna, con todos en fecha hoy); con 1 si alguna no; con 2 si no se ha
podido comprobar, o no hay ninguna. **Una firma de detrás puede verse, y tapar lo que firmó la de delante**: eso también acaba con 0, y se
dice en `detras_pinta`, en los avisos y en el dictamen, porque hay que mirarlo.

- Formatos `adbe.pkcs7.detached`, `ETSI.CAdES.detached`, `adbe.pkcs7.sha1` y sellos de tiempo del documento (`ETSI.RFC3161`);
  RSA (PKCS#1 v1.5 y PSS) y ECDSA con P-256 y P-384; SHA-256, 384 y 512, y SHA-1 con aviso de que es débil. MD5 no se comprueba.
- `/ByteRange` tiene que dejar fuera justo el `/Contents` de esa firma, y nada más.
- Si hay algo detrás de lo firmado, se abre el PDF tal como era y se compara objeto a objeto: otra firma, datos para comprobar firmas,
  o una actualización que puede cambiar lo que se ve. Ante la duda, dice esto último. Otra firma solo cuenta si es posterior y está
  comprobada; un campo de firma nuevo sin firmar, o que apunta a una firma que ya estaba, es un cambio.
- Lo añadido tiene que poder leerse de una sola manera: con entradas o claves repetidas en sus tablas, objetos que no nombra ninguna o un
  `startxref` de más, otro lector puede enseñar otra cosa, y acaba con 1.
- Si quien firmó certificó el documento (DocMDP), dice qué dejaba cambiar; si no dejaba nada y se ha cambiado, acaba con 1.
- Para la cadena, cada certificado tiene que servir para firmar documentos (`extKeyUsage`), también los de los emisores. De los RSA de menos
  de 2048 bits y de los firmados con SHA-1, avisa.
- No mira si los certificados están revocados (haría falta la red), ni comprueba los sellos de tiempo que vengan dentro de una firma,
  y la hora es la que declara quien firma: lo dice en cada línea. Sin raíces, no se sabe de quién es la firma, y también lo dice.

**Firmar.** PAdES básico (`ETSI.CAdES.detached`), con RSA de 2048 bits o más (PKCS#1 v1.5 y SHA-256) o con las curvas P-256 (SHA-256)
y P-384 (SHA-384). Acaba con 0 si ha firmado y con 2 si no, y entonces no deja ningún fichero.

- Lo que ya tiene el PDF no se toca: la firma va detrás, con una tabla de referencias de la misma clase que la última que lleve. Si ya
  había firmas, siguen íntegras. No escribe encima de la entrada ni de una salida que ya exista.
- La contraseña del `.p12` se lee de la variable `FIUU_CLAVE`; si no está, se teclea sin que se vea o es la primera línea de la
  entrada. Nunca va en la orden, que la ven los demás programas. La clave privada y la contraseña se borran de la memoria antes de
  escribir la salida; de `FIUU_CLAVE` pueden quedar copias que hace el sistema, y por la entrada no.
- El `.p12`: AES o DES triple con PBKDF2, y los antiguos (DES triple y RC2, también de 40 bits). Su MAC se comprueba siempre. Van dentro
  de la firma el certificado y los que lo avalan, si vienen en el `.p12`: con ellos va lo que digan de su dueño, como el DNI.
- Es invisible, salvo con `--pagina` y `--caja`: el nombre y la fecha, en una caja en puntos desde la esquina de abajo a la izquierda, tal
  como se ve la página. Usa Helvetica sin incrustar: un PDF/A deja de serlo.
- La hora es la de este equipo: no lleva sello de tiempo ni datos de revocación (es el nivel B-B, no el B-T ni el B-LT).
- Si el PDF no tenía formulario, la firma le pone uno. Hay lectores que entonces dibujan los campos sueltos que hubiera: lo avisa.
- No firma un PDF cifrado, ni con la tabla de objetos rota, ni si quien lo certificó no deja cambiarlo; ni con un certificado fuera de
  fecha o que no es para firmar. Tampoco usa los campos de firma vacíos que ya traiga: añade uno suyo.

El DNI electrónico y las demás tarjetas quedan fuera de las dos órdenes: para firmar hace falta el certificado en un fichero.

| Fichero | Qué resuelve |
|---|---|
| `rpg/fiuufirma.rpgle`, `rpg/comprueba.rpgle` | El programa, y la orden que busca las firmas y cuenta lo que sabe de cada una |
| `rpg/revisiones.rpgle`, `rpg/anadido.rpgle` | Qué ha cambiado desde que se firmó, y si lo añadido lo leen igual todos los lectores |
| `rpg/cms.rpgle`, `rpg/x509.rpgle`, `rpg/der.rpgle` | La firma (RFC 5652), los certificados y su cadena (RFC 5280), y cómo van escritos |
| `rpg/rsa.rpgle`, `rpg/curvas.rpgle`, `rpg/grandes.rpgle` | RSA (RFC 8017), P-256 y P-384 (FIPS 186-5), y enteros grandes con Montgomery, sin ramas que dependan de los datos |
| `rpg/resumen.rpgle` | SHA-1 y SHA-2 por trozos, HMAC y MGF1 |
| `rpg/firma.rpgle`, `rpg/incremental.rpgle` | La orden que firma, y cómo se añade algo a un PDF sin tocar lo que hay |
| `rpg/pades.rpgle`, `rpg/privada.rpgle` | La firma que se mete dentro, y las cuentas con la clave privada: RSA por el teorema chino y ECDSA con el número de un solo uso calculado (RFC 6979) |
| `rpg/pkcs12.rpgle`, `rpg/pbe.rpgle` | El `.p12` (RFC 7292), y sus claves y cifrados (RFC 8018, DES triple y RC2) |
| `rpg/usuario_*.rpgle`, `rpg/fiuufirma.manifest` | La contraseña, la hora local y los textos de la orden en cada sistema; y que Windows dé la orden en UTF-8 |
| `rpg/json.rpgle`, `rpg/sinpintar.rpgle` | La salida, y lo que las piezas del lector piden a las de dibujar |
| `rpg/firma_prueba.rpgle` | La aritmética por separado, para `firmas.py` |

## Compilar y probar

```sh
sh compila.sh fiuuboom              # solo el lector, en un Mac con Apple Silicon (o Linux): Python 3 y las herramientas de Xcode
sh compila.sh                       # y con sus pruebas: Mac con Apple Silicon y las herramientas de Xcode; o Windows con Zig 0.15.2
git clone https://github.com/devruso-php-caca/pdf-arena
python pruebas.py forma             # también: estado, funciones, bucles, semillas, lectura, recortes, patrones, largos, envueltos, papel, roto y jbig2. Necesita numpy
python pruebas_grandes.py contenido   # también: malla, flate, tubo y roto. Las rutas por hilos contra el camino general
python conforme.py                  # las pruebas de conformidad de la arena
python conforme.py 4242 gigante_repetida  # genera solo el caso pedido y prueba los dos binarios
python gigantes.py                  # imágenes enormes y Flate en paralelo
python gigantes.py repetidas        # solo filas repetidas, con y sin predictor, cambios de posición y recorte
python semillas.py 9000 10          # los monstruos con semillas nuevas: testigos y, si se da otro lector, cotejo
python variantes.py --corta         # los monstruos envueltos de otra manera (formulario, máscara suave, fusión, girados...): tiempo y dibujo
python paginas.py                   # las páginas corrientes de la arena
python arbol.py                     # árboles de páginas raros, hondos o rotos
python hostiles.py corpus           # los PDF malintencionados de la arena; también: propios y mutar --de CARPETA
python sencillos.py 1 8             # PDF pequeños y válidos sorteados, 40 temas, contra PDFium (pide pypdfium2, fontTools, Pillow y cryptography)
python sencillos.py propios         # un caso por fallo corregido, con la respuesta calculada
python norma.py 1 300               # grupos de transparencia sorteados, contra las fórmulas de la norma (ISO 32000-2, 11.4.8)
python ajenos.py                    # lo que otros lectores dibujan mal: la misma página escrita de otra forma, o PDFium
python reales.py                    # los PDF reales de pdf.js, contra PDFium (pide pypdfium2)
python regresiones.py --semillas 647351059 1701  # texto y una muestra reproducible de PDF reales
python prueba_color_malla.py        # espacios, CMYK, juntas de glifos y parches solapados
python prueba_muestreo.py           # texturas grandes, mosaicos anidados y líneas subpíxel
python jpeg_bloques.py              # bloques uniformes y con detalle, con y sin reinicios
python -m unittest test_tiempos test_bateria
python grafica.py                   # el Enigma a medias con la gráfica, contra el procesador solo, y con averías
python firmas.py                    # fiuufirma: vectores, algoritmos, cadenas, PDF alterados, cambios, trampas y firmar (pide openssl y cryptography); también: mutar y mutar_firma --n 3000
python medir.py 5 12345 "Fiuu-Boom=bin/fiuuboom"
```

En Ubuntu, `fonts-urw-base35` proporciona las fuentes de sustitución para Symbol, Helvetica y Times
cuando el PDF no las incorpora. El lector usa las métricas de los archivos OpenType y respeta las
anchuras explícitas del documento. Si faltan esas fuentes, conserva las alternativas del sistema.

Con `HILOS=1`, `conforme.py` pasa un caso cada vez. El lector conserva su propio reparto entre hilos.

### Regresiones con varias semillas

`regresiones.py` genera las páginas de texto en una carpeta temporal y usa el juez por letra de la arena.
Incluye Symbol, las Type 3 y el texto vertical, y sortea otra página de cada sección. La opción `--solo texto --completo`
comprueba todas las páginas de cada semilla. Con `--exe bin/fiuuboom_ub` se puede probar también el lector con comprobaciones.
Los informes `salida/texto-rapido.json` y `salida/texto-completo.json` incluyen las letras discrepantes
incluso en las páginas que aprueban. El índice de letra y el de página empiezan en cero.

En `--solo reales` las semillas eligen documentos del corpus de pdf.js, además de seis regresiones fijas.
Se comparan la tinta, los bloques y, cuando lo pide la arena, el detalle. Con `--contrastar`, si PDFium
discrepa, se conserva su resultado y se exige que MuPDF y Poppler coincidan entre sí y con el lector.
Si falta uno de esos votos, la prueba falla. Usa `--pdfjs RUTA` para indicar la carpeta `test/pdfs` de un corpus local o
`--descargar` para traer solo los PDF que falten del commit que fija la arena.

Las pruebas de ARM y Mac usan la [revisión de PDF Arena con 489 casos de conformidad y 318 de
estabilidad](https://github.com/devruso-php-caca/pdf-arena/commit/8b7c3f76e7c55c3e73095e5fb6baf08adb587d49).
Con `python conforme.py 368747421` se puede repetir la semilla usada para los 136 casos añadidos.

### Comparación de documentos con tres jueces

Para `bateria.py` hacen falta NumPy, pypdfium2, PyMuPDF y la orden `pdftoppm` de Poppler. Se usan
para las pruebas. El lector sigue siendo independiente de ellos. El [flujo de PDF reales](.github/workflows/corpus.yml)
prepara el corpus y compila también la versión de referencia. Para usar los ficheros ya descargados de la arena,
define `ARENA` e indica la ruta de ese lector con `--base`.

```sh
python bateria.py rapido --base bin/anterior --esperados 50
python bateria.py completo --base bin/anterior --esperados 800
python bateria.py extendido --base bin/anterior --esperados 2133
```

La selección rápida incluye seis casos fijos, entre ellos `issue4304`, y 44 elegidos por semilla.
Los seis fijos deben aprobar incluso si ya fallaban en la versión anterior. La selección completa
incluye los 800 PDF de pdf.js juzgados en la revisión fijada de la arena. La extendida recorre los 1.133 PDF
del repositorio pdf.js y los 1.000 de la lista pública de internet. Se compara la primera página a 800 px.
Con `--pdfjs` y `--internet` se pueden indicar otras ubicaciones de ambos corpus.

Los dos lectores se comparan con los mismos dibujos de los jueces. Si no coinciden al menos dos
jueces, el documento queda sin consenso. El JSON de `salida/bateria-*.json` separa estos casos de
las diferencias previas, las regresiones y los fallos de infraestructura. Se conservan las huellas y
los resultados, sin publicar los PDF ni sus dibujos. La arena oficial emplea un cuarto juez, PDFKit.

En CI, las pruebas de las capas en grupos confirman un cociente de tiempos cercano al límite con
tres mediciones y publican la mediana. Un dibujo incorrecto, un tiempo no finito o una página ausente
siguen siendo fallos. Las tablas de comparación muestran la peor diferencia de las pasadas.

GitHub Actions pasa las pruebas en un Mac y en Linux, los dos con ARM64, y mide el Enigma junto a otros lectores de la
arena, compilados con las recetas de esta. Son máquinas virtuales con pocos núcleos: sirven para comparar, no para
predecir la marca oficial.

## Licencia

[MIT](LICENSE). Datos de terceros, en [AVISOS.md](AVISOS.md).
