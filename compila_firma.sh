#!/bin/sh
# Lo mismo que compila.sh, con fiuufirma (comprueba las firmas con certificado de un PDF): normal y con comprobaciones, en bin/.
#   sh compila_firma.sh            en un Mac, con las herramientas de Xcode; en Linux, con clang
#   sh compila_firma.sh RUTA       en un Mac o en Linux, solo el programa, y lo deja en RUTA. Con PYTHON=... el Python que
#                                  traduce el RPG, y con SANEA=address,undefined, para cazar fallos
#   ZIG=ruta/zig sh compila_firma.sh   en Windows (Git Bash), con Zig 0.15.2; hace tambien el binario de Mac M1
# firma_prueba es para firmas.py: prueba la aritmetica por separado.
case "$1" in ""|/*) DEST="$1" ;; *) DEST="$PWD/$1" ;; esac
cd "$(dirname "$0")" || exit 1
rm -f bin/fiuufirma* bin/firma_prueba*
mkdir -p bin salida
PY="${PYTHON:-$(command -v python3 >/dev/null && [ "$(uname)" = Darwin ] && echo python3 || echo python)}"
O="-w -fno-strict-aliasing -fwrapv"
UB="-O1 -g -fsanitize=undefined -fsanitize-trap=undefined"
if [ -n "$DEST" ]; then
  case "$(uname)-$(uname -m)" in
    Darwin-*) SO=macos; C="cc -mcpu=apple-m1" ;;
    Linux-aarch64) SO=linux; C="clang -mcpu=neoverse-n1" ;;
    Linux-*) SO=linux; C="clang -march=native" ;;
    *) echo "aqui, sin RUTA (Windows)"; exit 1 ;;
  esac
  export SO
  "$PY" rpgc.py rpg/fiuufirma.rpgle bin/fiuufirma.c || exit 1
  if [ -n "$SANEA" ]; then
    $C -O1 -g -fsanitize="$SANEA" -fno-omit-frame-pointer $O bin/fiuufirma.c -o "$DEST" -lpthread -lm || exit 1
  else
    $C -O3 $O bin/fiuufirma.c -o "$DEST" -lpthread -lm || exit 1
  fi
  echo "compilado: $DEST"
  exit 0
fi
if [ "$(uname)" = Darwin ]; then
  export SO=macos
  "$PY" rpgc.py rpg/fiuufirma.rpgle bin/fiuufirma.c && "$PY" rpgc.py rpg/firma_prueba.rpgle bin/firma_prueba.c || exit 1
  cc -O3 $O -mcpu=apple-m1 bin/fiuufirma.c -o bin/fiuufirma || exit 1
  cc $UB $O bin/fiuufirma.c -o bin/fiuufirma_ub || exit 1
  cc $UB $O bin/firma_prueba.c -o bin/firma_prueba || exit 1
elif [ "$(uname)" = Linux ]; then
  export SO=linux
  "$PY" rpgc.py rpg/fiuufirma.rpgle bin/fiuufirma.c && "$PY" rpgc.py rpg/firma_prueba.rpgle bin/firma_prueba.c || exit 1
  # en ARM64, como un M1: sin SVE, con el que ademas clang 18 se rompe
  M=native; [ "$(uname -m)" = aarch64 ] && M=neoverse-n1
  clang -O3 $O -mcpu=$M bin/fiuufirma.c -o bin/fiuufirma -lpthread -lm || exit 1
  clang $UB $O bin/fiuufirma.c -o bin/fiuufirma_ub -lpthread -lm || exit 1
  clang $UB $O bin/firma_prueba.c -o bin/firma_prueba -lpthread -lm || exit 1
else
  Z="${ZIG:-zig}"
  SO=windows "$PY" rpgc.py rpg/fiuufirma.rpgle bin/fiuufirma.c || exit 1
  SO=windows "$PY" rpgc.py rpg/firma_prueba.rpgle bin/firma_prueba.c || exit 1
  SO=macos "$PY" rpgc.py rpg/fiuufirma.rpgle bin/fiuufirma_mac.c || exit 1
  # el manifiesto pide a Windows la orden y los nombres de fichero en UTF-8
  # zig cc rebaja -O3 a -O2 si no se le insiste
  "$Z" cc -O3 -Xclang -O3 -fomit-frame-pointer $O -fno-sanitize=all -march=native bin/fiuufirma.c rpg/fiuufirma.manifest -o bin/fiuufirma.exe -lpthread & a=$!
  "$Z" cc $UB $O -march=native bin/fiuufirma.c rpg/fiuufirma.manifest -o bin/fiuufirma_ub.exe -lpthread & b=$!
  "$Z" cc -O3 -Xclang -O3 $O -fno-sanitize=all -target aarch64-macos -mcpu=apple_m1 bin/fiuufirma_mac.c -o bin/fiuufirma_m1 & c=$!
  "$Z" cc $UB $O -march=native bin/firma_prueba.c -o bin/firma_prueba.exe -lpthread & d=$!
  # con CLANG_ASAN=ruta/clang de llvm-mingw, otro mas que caza accesos fuera de sitio (su carpeta, en el PATH)
  if [ -n "$CLANG_ASAN" ]; then
    echo '1 24 "rpg/fiuufirma.manifest"' > bin/manifiesto.rc && windres bin/manifiesto.rc -o bin/manifiesto.o || exit 1
    "$CLANG_ASAN" -O1 -g -fsanitize=address,undefined -fno-omit-frame-pointer $O -march=native bin/fiuufirma.c bin/manifiesto.o -o bin/fiuufirma_asan.exe -lpthread || exit 1
  fi
  wait $a || exit 1; wait $b || exit 1; wait $c || exit 1; wait $d || exit 1
fi
echo compilado
