**FREE
// Fiuu-Boom: rondas plegadas.
//
// Una racha de rondas x = (x + a*y*y + b*y + c) mod p, con p primo, tiene muchas menos cuentas de las que
// parece. Las rondas sin cuadrado son lineales, y dos cuadraticas con cualquier numero de lineales en medio se
// juntan: si z es lo que se eleva al cuadrado en una y v lo que se elevo en la anterior, lo que se eleva en la
// siguiente es, salvo un factor, v*s + (z + h)**2 + k. El factor y h se guardan dentro de las propias variables
// (cambiar la escala o el origen de z no cuesta nada, porque se sabe de antemano), y queda
//        v = v*s + z*z + k mod p,     y por turnos z = z*s' + v*v + k',   ...
// un solo paso por ronda cuadratica, y ninguno por las lineales. s y k salen de componer las rondas al preparar
// la racha, igual que la cuenta que al acabar devuelve x e y a partir de v y z. Todo es exacto.
//
// Como se hace un paso, y con que R, lo dice pasos_*.rpgle. En el corriente, cada paso se divide por R = 2**16, como
// en primo16. Con v y z entre -8192 y 8192, s y k entre -p/2 y p/2 y p
// hasta 4096, sale (z*z + v*s - m*p)/R + k, que no pasa de 1024 + 256 + 4096 + 2048: vuelve a caber sin ajustar nada.
//
// Las rondas binarias no se pliegan (con xor no hay algebra que valga), pero van de tres en tres sin pasar por
// la memoria, con una rutina para cada combinacion de formas.

dcl-c PG_MINIMO 32;             // rondas seguidas para que compense
dcl-c PG_DATOS  20;             // enteros por racha: ronda final, primer paso, pasos, entrada (6) y salida (8)

dcl-s pgCual  pointer;          // por ronda: que racha empieza en ella; 0 = ninguna
dcl-s pgRac   pointer;
dcl-s pgS     pointer;          // por paso: s, s/p mod R y k. Delante de los de cada racha, uno con p y 1/p mod R
dcl-s pgSi    pointer;
dcl-s pgK     pointer;
dcl-s pgTrio  pointer;          // por ronda: 1 + las formas de las tres rondas binarias que empiezan en ella; 0 = no

dcl-proc pgSuelta;
  libera(pgCual);
  libera(pgRac);
  libera(pgS);
  libera(pgSi);
  libera(pgK);
  libera(pgTrio);
  pgCual = *null;
  pgRac = *null;
  pgS = *null;
  pgSi = *null;
  pgK = *null;
  pgTrio = *null;
end-proc;

dcl-proc pgFin;                 // si en la ronda r empieza una racha, la siguiente a su ultima; si no, 0
  dcl-pi *n int(10);
    r int(10) value;
  end-pi;
  dcl-s cual int(10) dim(1) based(pgCual);
  dcl-s rac  int(10) dim(1) based(pgRac);
  if pgCual = *null;
    return 0;
  endif;
  if cual(r) = 0;
    return 0;
  endif;
  return rac((cual(r) - 1) * PG_DATOS + 1);
end-proc;

dcl-proc pgPrimo;
  dcl-pi *n ind;
    p int(20) value;
  end-pi;
  dcl-s i int(20) inz(2);
  dow i * i <= p;
    if %rem(p : i) = 0;
      return *off;
    endif;
    i += 1;
  enddo;
  return p > 1;
end-proc;

// Busca las rachas y los trios. Sin memoria no hay, y las rondas van por el camino de siempre.
dcl-proc pgPrepara;
  dcl-s dest int(10) dim(1) based(pDest);
  dcl-s tipo int(10) dim(1) based(pTipo);
  dcl-s coA  int(10) dim(1) based(pCoefA);
  dcl-s coB  int(10) dim(1) based(pCoefB);
  dcl-s mod  int(10) dim(1) based(pMod);
  dcl-s cual int(10) dim(1) based(pgCual);
  dcl-s rac  int(10) dim(1) based(pgRac);
  dcl-s trio uns(3) dim(1) based(pgTrio);
  dcl-s r    int(10) inz(1);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s fin  int(10);
  dcl-s n    int(10) inz(0);
  dcl-s pasos int(10) inz(0);
  dcl-s cod  int(10);
  pgSuelta();
  if nRondas < PG_MINIMO;
    return;
  endif;
  pgCual = reservaCeros(nRondas + 1 : 4);
  pgRac = reservaCeros(%div(nRondas : PG_MINIMO) + 1 : PG_DATOS * 4);
  pgS = reservaCeros(nRondas + 1 : 2);
  pgSi = reservaCeros(nRondas + 1 : 2);
  pgK = reservaCeros(nRondas + 1 : 2);
  pgTrio = reservaCeros(nRondas + 1 : 1);
  if pgCual = *null or pgRac = *null or pgS = *null or pgSi = *null or pgK = *null or pgTrio = *null;
    pgSuelta();
    return;
  endif;
  dow r <= nRondas;
    fin = r + 1;
    if tipo(r) <> 0;
      // tres rondas binarias que cambian una variable, la otra y la primera, sin b*b + c*b
      if r + 2 <= nRondas;
        cod = 0;
        for i = r to r + 2;
          if tipo(i) = 0 or mod(i) <> mod(r) or dest(i) <> %si(i = r + 1 : 3 - dest(r) : dest(r))
             or (coA(i) <> 0 and coB(i) <> 0);
            cod = -1;
            leave;
          endif;
          cod = cod * 4 + (tipo(i) - 1) * 2 + %si(coA(i) = 0 : 1 : 0);
        endfor;
        trio(r) = cod + 1;
      endif;
      r = fin;
      iter;
    endif;
    dow fin <= nRondas;
      if tipo(fin) <> 0 or mod(fin) <> mod(r);
        leave;
      endif;
      fin += 1;
    enddo;
    if fin - r < PG_MINIMO or mod(r) < 2100 or mod(r) > 4096 or not pgPrimo(mod(r));
      r = fin;
      iter;
    endif;
    dow fin - r >= PG_MINIMO;           // una racha se puede cortar antes, pero no con menos de dos pasos
      j = pasos + 1;
      i = pgPliega(r : fin : %addr(rac) + n * PG_DATOS * 4 : pasos : pgS : pgK : PG_ERRE : PG_UNO);
      pgAjusta(j : pasos);
      if i - r < PG_MINIMO;
        r = i;
        iter;
      endif;
      n += 1;
      cual(r) = n;
      r = i;
    enddo;
    r = fin;
  enddo;
end-proc;

// Pliega las rondas de r a fin - 1 y devuelve la ronda en que se para. El estado de verdad se lleva escrito
// como x = c1*v + c2*z + c3*z*z + c4, y lo mismo y, con c5 a c8.
dcl-proc pgPliega;
  dcl-pi *n int(10);
    r     int(10) value;
    fin   int(10) value;
    pD    pointer value;
    pasos int(10);
    pTs   pointer value;        // donde deja los s y los k, y con que division: por erre, tras sumar uno si uno = 1,
    pTk   pointer value;        // solo a z*z si uno = 1, y a todo si no
    erre  int(20) value;
    uno   int(20) value;
  end-pi;
  dcl-s dest int(10) dim(1) based(pDest);
  dcl-s coA  int(10) dim(1) based(pCoefA);
  dcl-s coB  int(10) dim(1) based(pCoefB);
  dcl-s coC  int(10) dim(1) based(pCoefC);
  dcl-s mod  int(10) dim(1) based(pMod);
  dcl-s dat  int(10) dim(PG_DATOS) based(pD);
  dcl-s ss   int(5) dim(1) based(pTs);
  dcl-s kk   int(5) dim(1) based(pTk);
  dcl-s inv  int(20) dim(4096);         // inversos mod p
  dcl-s c    int(20) dim(8);
  dcl-s e    int(20) dim(6);            // entrada: v = e1*x + e2*y + e3, z = e4*x + e5*y + e6
  dcl-s f    int(20) dim(3);
  dcl-s p    int(20);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s d    int(10);
  dcl-s o    int(10);
  dcl-s n    int(10) inz(0);
  dcl-s b    int(20);
  dcl-s h    int(20);
  dcl-s t    int(20);
  dcl-s gr   int(20);                   // R mod p, y su inverso
  dcl-s ig   int(20);
  p = mod(r);
  pasos += 1;
  ss(pasos) = p;
  gr = %rem(erre : p);
  inv(1) = 1;
  for i = 2 to p - 1;
    inv(i) = %rem((p - %div(p : i)) * inv(%rem(p : i)) : p);
  endfor;
  ig = inv(gr);
  c(1) = 1;
  c(6) = 1;
  e(1) = 1;
  e(5) = 1;
  i = r;
  dow i < fin;
    d = %si(dest(i) = 1 : 0 : 4);
    o = 4 - d;
    // se eleva algo que depende de v y no hay cuadrado pendiente: solo tiene arreglo al empezar
    if coA(i) <> 0 and c(o + 1) <> 0 and c(o + 3) = 0 and n > 0;
      leave;
    endif;
    b = %rem(coB(i) : p);
    if b > 0;
      for j = 1 to 4;
        c(d + j) = %rem(c(d + j) + b * c(o + j) : p);
      endfor;
    endif;
    c(d + 4) = %rem(c(d + 4) + coC(i) : p);
    i += 1;
    if coA(i - 1) = 0;
      iter;
    endif;
    if c(o + 1) <> 0 and c(o + 3) = 0;
      // de entrada, z se elige para que sea lo que se eleva, y v, lo que era z
      t = %rem(c(d + 1) * inv(c(o + 1)) : p);
      for j = 1 to 3;
        f(j) = %rem(c(o + 1) * e(j) + c(o + 2) * e(3 + j) + %si(j = 3 : c(o + 4) : 0) : p);
      endfor;
      for j = 1 to 3;
        e(j) = e(3 + j);
        e(3 + j) = f(j);
      endfor;
      c(d + 1) = %rem(c(d + 2) + (p - t) * c(o + 2) : p);
      c(d + 2) = t;
      c(d + 4) = %rem(c(d + 4) + (p - t) * c(o + 4) : p);
      c(o + 1) = 0;
      c(o + 2) = 1;
      c(o + 4) = 0;
    elseif c(o + 1) <> 0;
      // un paso. Primero z cambia de origen, para que no quede un termino suelto con z
      b = inv(c(o + 3));
      h = %rem(%rem(c(o + 2) * b : p) * inv(2) : p);
      if n = 0;
        e(6) = %rem(e(6) + h : p);
      else;
        kk(pasos) = %rem(kk(pasos) + h : p);
      endif;
      for j = 0 to 4 by 4;
        t = %rem(c(j + 3) * h : p);
        c(j + 4) = %rem(c(j + 4) + (p - c(j + 2)) * h + t * h : p);
        c(j + 2) = %rem(c(j + 2) + 2 * (p - t) : p);
      endfor;
      n += 1;
      pasos += 1;
      ss(pasos) = %rem(%rem(c(o + 1) * b : p) * %si(uno = 1 : ig : 1) : p);
      t = %rem(c(o + 4) * b : p);
      kk(pasos) = %rem((t + p - uno) * ig : p);
      c(d + 1) = c(d + 2);
      c(d + 2) = %rem(c(d + 3) * gr : p);
      c(d + 4) = %rem(c(d + 4) + (p - t) * c(d + 3) : p);
      c(d + 3) = 0;
      c(o + 1) = 0;
      c(o + 2) = %rem(c(o + 3) * gr : p);
      c(o + 3) = 0;
      c(o + 4) = 0;
    endif;
    // lo que se eleva ya es c2*z + c4
    c(d + 3) = %rem(c(d + 3) + c(o + 2) * c(o + 2) : p);
    c(d + 2) = %rem(c(d + 2) + 2 * c(o + 2) * c(o + 4) : p);
    c(d + 4) = %rem(c(d + 4) + c(o + 4) * c(o + 4) : p);
  enddo;
  dat(1) = i;
  dat(2) = pasos - n + 1;
  dat(3) = n;
  for j = 1 to 6;
    dat(3 + j) = e(j);
  endfor;
  for j = 1 to 8;
    dat(9 + j) = c(j);
  endfor;
  return i;
end-proc;

// Hace la racha que empieza en la ronda r, con bloques de 64 pixeles, y devuelve la siguiente ronda
dcl-proc pgRacha aparte;
  dcl-pi *n int(10);
    r  int(10) value;
    pX pointer value;
    pY pointer value;
    bloques int(10) value;
  end-pi;
  dcl-s cual int(10) dim(1) based(pgCual);
  dcl-s mod  int(10) dim(1) based(pMod);
  dcl-s pD   pointer;
  dcl-s dat  int(10) dim(PG_DATOS) based(pD);
  dcl-s ss   int(5) dim(1) based(pgS);
  dcl-s si   int(5) dim(1) based(pgSi);
  dcl-s kk   int(5) dim(1) based(pgK);
  dcl-s x    uns(10) dim(PS_LOTE) based(pX);
  dcl-s y    uns(10) dim(PS_LOTE) based(pY);
  dcl-s v    int(5) dim(PS_LOTE);
  dcl-s z    int(5) dim(PS_LOTE);
  dcl-s c    uns(10) dim(8);
  dcl-s e    uns(10) dim(6);
  dcl-s n    int(10);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s p    uns(10);
  dcl-s a    uns(10);
  dcl-s b    uns(10);
  dcl-s q    uns(10);
  dcl-s inv  int(5);                    // leidos de la tabla: si el compilador ve de donde salen, multiplica en 32
  dcl-s p16  int(5);
  n = bloques * 64;
  p = mod(r);
  pD = pgRac + (cual(r) - 1) * PG_DATOS * 4;
  for i = 1 to 6;
    e(i) = dat(3 + i);
  endfor;
  for i = 1 to 8;
    c(i) = dat(9 + i);
  endfor;
  for i = 1 to n;
    a = %rem(e(1) * x(i) + e(2) * y(i) + e(3) : p);
    b = %rem(e(4) * x(i) + e(5) * y(i) + e(6) : p);
    v(i) = a - %si(a > %div(p : 2) : p : 0);
    z(i) = b - %si(b > %div(p : 2) : p : 0);
  endfor;
  j = dat(2);
  p16 = ss(j - 1);
  inv = si(j - 1);
  pgPasos(%addr(v) : %addr(z) : n : j : j + dat(3) : p16 : inv);
  for i = 1 to n;
    a = %rem(v(i) + 4 * p : p);
    b = %rem(z(i) + 4 * p : p);
    q = %rem(b * b : p);
    x(i) = %rem(c(1) * a + c(2) * b + c(3) * q + c(4) : p);
    y(i) = %rem(c(5) * a + c(6) * b + c(7) * q + c(8) : p);
  endfor;
  return dat(1);
end-proc;

// ------------------------------------------------------------------ rondas binarias, de tres en tres

// a + (b*b + k), a + (b*c + k), a xor (b*b + k) o a xor (b*c + k), segun forma (0 a 3)
dcl-proc pgBina inline;
  dcl-pi *n int(5);
    forma int(10) value;
    a     int(5) value;
    b     int(5) value;
    c     int(5) value;
    k     int(5) value;
  end-pi;
  dcl-s m int(5);
  m = b * %si(%bitand(forma : 1) = 0 : b : c);
  if forma < 2;
    a = a + k;
    return a + m;
  endif;
  m = m + k;
  return %bitxor(a : m);
end-proc;

dcl-proc pgTres inline;
  dcl-pi *n;
    cod int(10) value;
    r   int(10) value;
    pA  pointer value;
    pB  pointer value;
    n   int(10) value;
  end-pi;
  dcl-s coB  int(10) dim(1) based(pCoefB);
  dcl-s coC  int(10) dim(1) based(pCoefC);
  dcl-s a  int(5) dim(PS_LOTE) based(pA);
  dcl-s b  int(5) dim(PS_LOTE) based(pB);
  dcl-s ai int(5);
  dcl-s bi int(5);
  dcl-s i  int(10);
  dcl-s c1 int(5);
  dcl-s c2 int(5);
  dcl-s c3 int(5);
  dcl-s k1 int(5);
  dcl-s k2 int(5);
  dcl-s k3 int(5);
  c1 = coB(r);
  c2 = coB(r + 1);
  c3 = coB(r + 2);
  k1 = coC(r);
  k2 = coC(r + 1);
  k3 = coC(r + 2);
  for i = 1 to n;
    ai = pgBina(%shr(cod : 4) : a(i) : b(i) : c1 : k1);
    bi = pgBina(%bitand(%shr(cod : 2) : 3) : b(i) : ai : c2 : k2);
    a(i) = pgBina(%bitand(cod : 3) : ai : bi : c3 : k3);
    b(i) = bi;
  endfor;
end-proc;

dcl-proc pgCuatro inline;       // elige entre cuatro rutinas; base es una constante
  dcl-pi *n;
    base int(10) value;
    cod  int(10) value;
    r    int(10) value;
    pA   pointer value;
    pB   pointer value;
    n    int(10) value;
  end-pi;
  if cod = 0;
    pgTres(base : r : pA : pB : n);
  elseif cod = 1;
    pgTres(base + 1 : r : pA : pB : n);
  elseif cod = 2;
    pgTres(base + 2 : r : pA : pB : n);
  else;
    pgTres(base + 3 : r : pA : pB : n);
  endif;
end-proc;

dcl-proc pgBinarias;            // las tres rondas que empiezan en r: cambian a, b y a
  dcl-pi *n;
    r     int(10) value;
    pA    pointer value;
    pB    pointer value;
    bloques int(10) value;
  end-pi;
  dcl-s trio uns(3) dim(1) based(pgTrio);
  dcl-s u int(10);
  dcl-s d int(10);
  dcl-s n int(10);
  n = bloques * 64;
  d = trio(r) - 1;
  u = %bitand(d : 3);
  d = %shr(d : 2);
  if d = 0;
    pgCuatro(0 : u : r : pA : pB : n);
  elseif d = 1;
    pgCuatro(4 : u : r : pA : pB : n);
  elseif d = 2;
    pgCuatro(8 : u : r : pA : pB : n);
  elseif d = 3;
    pgCuatro(12 : u : r : pA : pB : n);
  elseif d = 4;
    pgCuatro(16 : u : r : pA : pB : n);
  elseif d = 5;
    pgCuatro(20 : u : r : pA : pB : n);
  elseif d = 6;
    pgCuatro(24 : u : r : pA : pB : n);
  elseif d = 7;
    pgCuatro(28 : u : r : pA : pB : n);
  elseif d = 8;
    pgCuatro(32 : u : r : pA : pB : n);
  elseif d = 9;
    pgCuatro(36 : u : r : pA : pB : n);
  elseif d = 10;
    pgCuatro(40 : u : r : pA : pB : n);
  elseif d = 11;
    pgCuatro(44 : u : r : pA : pB : n);
  elseif d = 12;
    pgCuatro(48 : u : r : pA : pB : n);
  elseif d = 13;
    pgCuatro(52 : u : r : pA : pB : n);
  elseif d = 14;
    pgCuatro(56 : u : r : pA : pB : n);
  else;
    pgCuatro(60 : u : r : pA : pB : n);
  endif;
end-proc;
