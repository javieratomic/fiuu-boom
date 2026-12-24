A="$PWD/pdf-arena"; T="$PWD/obra"; mkdir -p "$T"
python3 sondeo/diag.py "$T/dice" dice; python3 sondeo/diag.py "$T/sin" sin; python3 sondeo/diag.py "$T/frena" dice frena
git fetch -q --depth 1 origin main && mkdir -p "$T/viejo" && git archive FETCH_HEAD | tar x -C "$T/viejo"
sh compila.sh "$T/nuevo.x" || exit 1
for v in viejo sin dice frena; do sh "$T/$v/compila.sh" "$T/$v.x" > /dev/null || echo "NO COMPILA $v"; done
SANEA=address,undefined sh "$T/dice/compila.sh" "$T/asan.x" | tail -1
[ -x rivales/kriptapdf/kriptapdf ] && cp rivales/kriptapdf/kriptapdf "$T/kripta.x"
seg() { sed -n 's/.*"n":1,"s":\([0-9.]*\).*/\1/p' "$1"; }
for s in $SEMILLAS; do
  python3 "$A/generar.py" enigma --semilla $s --out "$T/$s" > /dev/null
  P="$T/$s/singularidad_enigma.pdf"; L=$(python3 -c "import sys; sys.path.insert(0,'$A'); import generar; print(generar.lado_de($s))")
  echo "== semilla $s, $L px"
  for i in $(seq 1 ${VECES:-7}); do
    for v in viejo sin nuevo kripta; do
      [ -x "$T/$v.x" ] || continue
      "$T/$v.x" "$P" $L "$T/$v" 1 > "$T/$v.txt" 2>&1 || cat "$T/$v.txt"
      seg "$T/$v.txt" >> "$T/$v.$s.s"
      [ $v = viejo ] || cmp -s "$T/viejo_p1.ppm" "$T/${v}_p1.ppm" || echo "DISTINTO $v"
    done
  done
  for v in viejo sin nuevo kripta; do [ -f "$T/$v.$s.s" ] && echo "$v: $(sort -n "$T/$v.$s.s" | tr '\n' ' ')"; done
  for v in dice frena; do
    echo "-- $v"; "$T/$v.x" "$P" $L "$T/d" 1 1 > "$T/d.txt" 2>&1; echo "sale $?"
    grep -v motor "$T/d.txt" | cut -c1-90 | { [ $v = frena ] && grep -E "fin;|\"n\"" || head -60; }
    cmp "$T/viejo_p1.ppm" "$T/d_p1.ppm" && echo "igual"
  done
done
echo "-- asan"; "$T/asan.x" "$P" $L "$T/d" 1 2>&1 | grep -E "fin;|ERROR|runtime|\"n\"|#[0-9] " | head -20; cmp "$T/viejo_p1.ppm" "$T/d_p1.ppm" && echo "igual"
