#!/bin/sh
# Traduce el RPG a C y lo compila, normal y con comprobaciones (UBSan), en bin/.
#   sh compila.sh            en un Mac, con las herramientas de Xcode
#   sh compila.sh RUTA       en un Mac o en Linux, solo el lector, y lo deja en RUTA (asi lo hace la arena). Con
#                            PYTHON=... el Python que traduce el RPG, y con SANEA=address,undefined, para cazar fallos
#   ZIG=ruta/zig sh compila.sh   en Windows (Git Bash), con Zig 0.15.2; hace también el binario de Mac M1
case "$1" in ""|/*) DEST="$1" ;; *) DEST="$PWD/$1" ;; esac
cd "$(dirname "$0")" || exit 1
rm -f bin/fiuuboom*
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
  "$PY" rpgc.py rpg/fiuuboom.rpgle bin/fiuuboom.c || exit 1
  if [ -n "$SANEA" ]; then
    $C -O1 -g -fsanitize="$SANEA" -fno-omit-frame-pointer $O bin/fiuuboom.c -o "$DEST" -lpthread -lm || exit 1
  else
    $C -O3 $O bin/fiuuboom.c -o "$DEST" -lpthread -lm || exit 1
  fi
  echo "compilado: $DEST"
  exit 0
fi
if [ "$(uname)" = Darwin ]; then
  SO=macos "$PY" rpgc.py rpg/fiuuboom.rpgle bin/fiuuboom.c || exit 1
  cc -O3 $O -mcpu=apple-m1 bin/fiuuboom.c -o bin/fiuuboom || exit 1
  cc $UB $O bin/fiuuboom.c -o bin/fiuuboom_ub || exit 1
elif [ "$(uname)" = Linux ]; then
  SO=linux "$PY" rpgc.py rpg/fiuuboom.rpgle bin/fiuuboom.c || exit 1
  # en ARM64, como un M1: sin SVE, con el que ademas clang 18 se rompe
  M=native; [ "$(uname -m)" = aarch64 ] && M=neoverse-n1
  clang -O3 $O -mcpu=$M bin/fiuuboom.c -o bin/fiuuboom -lpthread -lm || exit 1
  clang $UB $O bin/fiuuboom.c -o bin/fiuuboom_ub -lpthread -lm || exit 1
else
  Z="${ZIG:-zig}"
  SO=windows "$PY" rpgc.py rpg/fiuuboom.rpgle bin/fiuuboom.c || exit 1
  SO=macos "$PY" rpgc.py rpg/fiuuboom.rpgle bin/fiuuboom_mac.c || exit 1
  # lld-link de Zig carga las DLL de la ventana solo si se entra en --linux-ventana.
  # Pasar las opciones solo a los enlaces de Windows, sin afectar a la compilacion cruzada.
  VENTANA="${_LINK_:+$_LINK_ }-delayload:user32.dll -delayload:gdi32.dll"
  # zig cc rebaja -O3 a -O2 si no se le insiste
  _LINK_="$VENTANA" "$Z" cc -O3 -Xclang -O3 -fomit-frame-pointer $O -fno-sanitize=all -march=native bin/fiuuboom.c -o bin/fiuuboom.exe -lpthread -luser32 -lgdi32 & a=$!
  _LINK_="$VENTANA" "$Z" cc $UB $O -march=native bin/fiuuboom.c -o bin/fiuuboom_ub.exe -lpthread -luser32 -lgdi32 & b=$!
  "$Z" cc -O3 -Xclang -O3 $O -fno-sanitize=all -target aarch64-macos -mcpu=apple_m1 bin/fiuuboom_mac.c -o bin/fiuuboom_m1 & c=$!
  # con CLANG_ASAN=ruta/clang de llvm-mingw, otro mas que caza accesos fuera de sitio (su carpeta, en el PATH)
  if [ -n "$CLANG_ASAN" ]; then
    "$CLANG_ASAN" -O1 -g -fsanitize=address,undefined -fno-omit-frame-pointer $O -march=native bin/fiuuboom.c -o bin/fiuuboom_asan.exe -lpthread -luser32 -lgdi32 -Wl,--stack,16777216 || exit 1
  fi
  wait $a || exit 1; wait $b || exit 1; wait $c || exit 1
fi
echo compilado
