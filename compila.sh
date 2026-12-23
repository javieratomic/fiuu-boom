#!/bin/sh
# Traduce el RPG a C y lo compila, normal y con comprobaciones (UBSan), en bin/.
#   sh compila.sh            en un Mac, con las herramientas de Xcode
#   ZIG=ruta/zig sh compila.sh   en Windows (Git Bash), con Zig 0.15.2; hace también el binario de Mac M1
cd "$(dirname "$0")" || exit 1
rm -f bin/fiuuboom*
mkdir -p bin salida
PY="${PYTHON:-$(command -v python3 >/dev/null && [ "$(uname)" = Darwin ] && echo python3 || echo python)}"
O="-w -fno-strict-aliasing -fwrapv"
UB="-O1 -g -fsanitize=undefined -fsanitize-trap=undefined"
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
  # zig cc rebaja -O3 a -O2 si no se le insiste
  "$Z" cc -O3 -Xclang -O3 -fomit-frame-pointer $O -fno-sanitize=all -march=native bin/fiuuboom.c -o bin/fiuuboom.exe -lpthread & a=$!
  "$Z" cc $UB $O -march=native bin/fiuuboom.c -o bin/fiuuboom_ub.exe -lpthread & b=$!
  "$Z" cc -O3 -Xclang -O3 $O -fno-sanitize=all -target aarch64-macos -mcpu=apple_m1 bin/fiuuboom_mac.c -o bin/fiuuboom_m1 & c=$!
  wait $a || exit 1; wait $b || exit 1; wait $c || exit 1
fi
echo compilado
