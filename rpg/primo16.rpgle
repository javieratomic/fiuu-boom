**FREE
// Fiuu-Boom: rondas mod p con enteros de 16 bits.
//
// Una racha larga de rondas x = (x + y*y + k) mod p, o x = (x + c*y + k) mod p, con p impar de 12 bits, se
// hace en forma de Montgomery: cada variable se guarda multiplicada por R = 2**16, y entonces
// (y*y - m*p) / R, con m = y*y / p mod 2**16, es entero y cabe en 16 bits. Los restos van con signo y sin
// ajustar; al preparar la racha se acota cuanto puede crecer cada variable y se apunta delante de que
// rondas hay que reducirla para que nunca se salga de 16 bits. El resultado es exacto.
//
// Las rachas de modulo primo van antes por pliegue.rpgle; aqui quedan las de modulo compuesto.
//
// ES_ARM (en sistema_*.rpgle) solo elige entre dos formas de escribir la misma cuenta: x86-64 tiene la
// parte alta de un producto (pmulhw), y en ARM64 sale mejor acumular en 32 bits (smlsl).

dcl-c ALTA       16;
dcl-c P16_MINIMO 32;            // rondas seguidas para que compense la conversion

dcl-s p16Que  pointer;          // por ronda: 0 = no es de una racha, 1 cuadratica, 2 lineal
dcl-s p16K    pointer;          // k*R mod p, centrado
dcl-s p16C    pointer;          // c*R mod p, centrado
dcl-s p16Cm   pointer;          // y eso por 1/p mod 2**16
dcl-s p16Red  pointer;          // bit 1: antes hay que reducir la que cambia; bit 2: la otra

dcl-proc p16Centra;             // v mod p, entre -p/2 y p/2
  dcl-pi *n int(10);
    v int(20) value;
    p int(20) value;
  end-pi;
  dcl-s r int(20);
  r = %rem(v : p);
  if r < 0;
    r += p;
  endif;
  if r > %div(p : 2);
    r -= p;
  endif;
  return r;
end-proc;

dcl-proc p16Inverso;            // 1/p mod 2**16, con signo; p impar
  dcl-pi *n int(5);
    p int(10) value;
  end-pi;
  dcl-s x uns(10);
  dcl-s i int(10);
  x = p;
  for i = 1 to 4;
    x = x * (2 - p * x);
  endfor;
  return x;
end-proc;

// Prepara las rachas de la funcion. Sin memoria no hay rachas, y las rondas van por rondaPrimo.
dcl-proc p16Prepara;
  dcl-s dest int(10) dim(1) based(pDest);
  dcl-s tipo int(10) dim(1) based(pTipo);
  dcl-s coA  int(10) dim(1) based(pCoefA);
  dcl-s coB  int(10) dim(1) based(pCoefB);
  dcl-s coC  int(10) dim(1) based(pCoefC);
  dcl-s mod  int(10) dim(1) based(pMod);
  dcl-s que  uns(3) dim(1) based(p16Que);
  dcl-s red  uns(3) dim(1) based(p16Red);
  dcl-s kk   int(5) dim(1) based(p16K);
  dcl-s cc   int(5) dim(1) based(p16C);
  dcl-s cm   int(5) dim(1) based(p16Cm);
  dcl-s cota int(20) dim(2);
  dcl-s r    int(10) inz(1);
  dcl-s i    int(10);
  dcl-s fin  int(10);
  dcl-s p    int(20);
  dcl-s x    int(10);
  dcl-s y    int(10);
  dcl-s v    int(20);
  dcl-s sale int(20);           // cota de una variable recien reducida
  p16Suelta();
  if nRondas < P16_MINIMO;
    return;
  endif;
  p16Que = reservaCeros(nRondas + 1 : 1);
  p16Red = reservaCeros(nRondas + 1 : 1);
  p16K = reservaCeros(nRondas + 1 : 2);
  p16C = reservaCeros(nRondas + 1 : 2);
  p16Cm = reservaCeros(nRondas + 1 : 2);
  if p16Que = *null or p16Red = *null or p16K = *null or p16C = *null or p16Cm = *null;
    p16Suelta();
    return;
  endif;
  dow r <= nRondas;
    if pgFin(r) > 0;                    // plegadas
      r = pgFin(r);
      iter;
    endif;
    p = mod(r);
    fin = r;
    dow fin <= nRondas and tipo(%min(fin : nRondas)) = 0 and mod(%min(fin : nRondas)) = p
        and (coA(%min(fin : nRondas)) = 0 or coB(%min(fin : nRondas)) = 0);
      fin += 1;
    enddo;
    if fin - r < P16_MINIMO or %rem(p : 2) = 0 or p < 2100 or p > 4096;
      r = %max(fin : r + 1);
      iter;
    endif;
    sale = %div(p * 51 : 100) + 2;
    cota(1) = sale;
    cota(2) = sale;
    for i = r to fin - 1;
      x = dest(i);
      y = 3 - x;
      kk(i) = p16Centra(%shl(coC(i) + 0 * p : ALTA) : p);
      que(i) = 1;
      if coA(i) = 0;
        que(i) = 2;
        cc(i) = p16Centra(%shl(coB(i) + 0 * p : ALTA) : p);
        cm(i) = cc(i) * p16Inverso(p);
      endif;
      dow *on;
        v = cota(y);
        if que(i) = 2;
          v = %si(cc(i) < 0 : -cc(i) : cc(i));
        endif;
        // y*v/R + m*p/R, con m de 16 bits con signo, y k
        v = cota(x) + %shr(cota(y) * v : ALTA) + %shr(p * 32768 : ALTA) + %si(kk(i) < 0 : -kk(i) : kk(i)) + 2;
        if v <= 32700;
          leave;
        endif;
        if cota(x) >= cota(y);
          red(i) = %bitor(red(i) : 1);
          cota(x) = sale;
        else;
          red(i) = %bitor(red(i) : 2);
          cota(y) = sale;
        endif;
      enddo;
      cota(x) = v;
    endfor;
    r = fin;
  enddo;
end-proc;

dcl-proc p16Suelta;
  libera(p16Que);
  libera(p16Red);
  libera(p16K);
  libera(p16C);
  libera(p16Cm);
  p16Que = *null;
  p16Red = *null;
  p16K = *null;
  p16C = *null;
  p16Cm = *null;
end-proc;

dcl-proc p16Toca;               // hay racha en la ronda r?
  dcl-pi *n ind;
    r int(10) value;
  end-pi;
  dcl-s que uns(3) dim(1) based(p16Que);
  return que(r) > 0;
end-proc;

dcl-proc p16Alta inline;        // parte alta del producto
  dcl-pi *n int(5);
    a int(5) value;
    b int(5) value;
  end-pi;
  dcl-s x int(10);
  x = a;
  return %shr(x * b : 16);
end-proc;

// a = a + k + (b*c - m*p) / 2**16, con m = b*inv mod 2**16. La division es exacta: las mitades bajas de
// los dos productos son iguales y se anulan. En una ronda cuadratica c es la propia b, y m = b*b*inv.
// Se copia donde se usa, y cuadra es una constante: quedan dos rutinas. pP: p repetido, para que el
// compilador vea productos de 16 por 16 bits.
dcl-proc p16Suma inline;
  dcl-pi *n;
    cuadra ind value;
    pA  pointer value;
    pB  pointer value;
    c   int(5) value;
    pP  pointer value;
    inv int(5) value;
    k   int(5) value;
  end-pi;
  dcl-s a int(5) dim(TANDA) based(pA);
  dcl-s b int(5) dim(TANDA) based(pB);
  dcl-s p int(5) dim(TANDA) based(pP);
  dcl-s i int(10);
  dcl-s m int(5);
  dcl-s x int(10);
  dcl-s y int(10);
  for i = 1 to TANDA;
    m = %si(cuadra : b(i) * b(i) : b(i)) * inv;
    if ES_ARM = 0;
      a(i) = a(i) + k + (p16Alta(b(i) : %si(cuadra : b(i) : c)) - p16Alta(m : p(i)));
    else;
      x = b(i);
      y = m;
      a(i) = a(i) + k + %shr(x * %si(cuadra : b(i) : c) - y * p(i) : 16);
    endif;
  endfor;
end-proc;

dcl-proc p16Reduce;             // resta el multiplo de p mas cercano, o casi
  dcl-pi *n;
    pA pointer value;
    p  int(5) value;
  end-pi;
  dcl-s a int(5) dim(TANDA) based(pA);
  dcl-s i int(10);
  dcl-s v int(5);
  dcl-s q int(5);
  v = %div(67108864 + %div(p : 2) : p);                          // 2**26 / p
  for i = 1 to TANDA;
    q = %shr(p16Alta(a(i) : v) + 512 : 10);
    a(i) = a(i) - q * p;
  endfor;
end-proc;

// Hace la racha que empieza en la ronda r, con x e y enteros menores que 65536, y devuelve la siguiente ronda
dcl-proc p16Racha;
  dcl-pi *n int(10);
    r  int(10) value;
    pX pointer value;
    pY pointer value;
  end-pi;
  dcl-s dest int(10) dim(1) based(pDest);
  dcl-s mod  int(10) dim(1) based(pMod);
  dcl-s que  uns(3) dim(1) based(p16Que);
  dcl-s red  uns(3) dim(1) based(p16Red);
  dcl-s kk   int(5) dim(1) based(p16K);
  dcl-s cc   int(5) dim(1) based(p16C);
  dcl-s cm   int(5) dim(1) based(p16Cm);
  dcl-s x    uns(10) dim(TANDA) based(pX);
  dcl-s y    uns(10) dim(TANDA) based(pY);
  dcl-s xm   int(5) dim(TANDA);
  dcl-s ym   int(5) dim(TANDA);
  dcl-s pp   int(5) dim(TANDA);   // p repetido: asi el compilador ve productos de 16 por 16
  dcl-s i    int(10);
  dcl-s p    int(10);
  dcl-s inv  int(5);
  dcl-s vuelve int(20);         // 1/R mod p
  dcl-s pA   pointer;
  dcl-s pB   pointer;
  p = mod(r);
  inv = p16Inverso(p);
  vuelve = 1;
  for i = 1 to ALTA;
    if %rem(vuelve : 2) = 1;
      vuelve += p;
    endif;
    vuelve = %div(vuelve : 2);
  endfor;
  for i = 1 to TANDA;
    xm(i) = p16Centra(%shl(%rem(x(i) : p) : ALTA) : p);
    pp(i) = p;
    ym(i) = p16Centra(%shl(%rem(y(i) : p) : ALTA) : p);
  endfor;
  dow r <= nRondas and que(%min(r : nRondas)) > 0 and mod(%min(r : nRondas)) = p;
    pA = %addr(xm);
    pB = %addr(ym);
    if dest(r) = 2;
      pA = %addr(ym);
      pB = %addr(xm);
    endif;
    if red(r) > 0;
      if %bitand(red(r) : 1) > 0;
        p16Reduce(pA : p);
      endif;
      if %bitand(red(r) : 2) > 0;
        p16Reduce(pB : p);
      endif;
    endif;
    if que(r) = 1;
      p16Suma(*on : pA : pB : 0 : %addr(pp) : inv : kk(r));
    else;
      p16Suma(*off : pA : pB : cc(r) : %addr(pp) : cm(r) : kk(r));
    endif;
    r += 1;
  enddo;
  for i = 1 to TANDA;
    x(i) = %rem((%rem(xm(i) : p) + p) * vuelve : p);
    y(i) = %rem((%rem(ym(i) : p) + p) * vuelve : p);
  endfor;
  return r;
end-proc;
