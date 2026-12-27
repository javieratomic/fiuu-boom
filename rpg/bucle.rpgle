**FREE
// Fiuu-Boom: funciones PostScript con pasos que se repiten miles de veces.
//
// 1. La funcion se parte por sus «if» de primer nivel y cada trozo se ejecuta en simbolico: queda
//    un grafo de expresiones en forma canonica (a - (-1) es a + 1, no (a >= b) es a < b, el orden de
//    una suma da igual...), asi que dos formas de escribir lo mismo dan el mismo resumen.
// 2. Una racha de trozos iguales (o de grupos de hasta 4) es un bucle: su cuerpo se pasa a codigo de
//    registros que se ejecuta sobre LAN pixeles a la vez.
// 3. Cada pixel da todas sus vueltas, salvo que su estado se repita exactamente: entonces lo que
//    queda es repetir ese ciclo, y se salta. No hay tolerancias ni se mira a los vecinos. Los
//    contadores (x = x + constante, que nadie mas lee) van aparte, porque nunca se repiten.
//
// Si algo no encaja, lo hace todo el interprete general.

dcl-c LAN      128;          // pixeles a la vez
dcl-c BYTESL   1024;
dcl-c MAXNOD   600;
dcl-c MAXREG   60;
dcl-c MAXSEG   8;
dcl-c MAXCOD   200;
dcl-c POR_VEZ  8;            // vueltas entre dos comprobaciones

dcl-c N_CTE    1;            // ndA = 1: es true o false
dcl-c N_ENT    2;            // valor de entrada: hueco de la pila
dcl-c N_ADD    3;
dcl-c N_SUB    4;
dcl-c N_MUL    5;
dcl-c N_DIV    6;
dcl-c N_NEG    7;
dcl-c N_ABS    8;
dcl-c N_SQRT   9;
dcl-c N_SIN    10;
dcl-c N_COS    11;
dcl-c N_LT     12;
dcl-c N_LE     13;
dcl-c N_EQ     14;
dcl-c N_NE     15;
dcl-c N_SEL    16;           // a ? b : c
dcl-c N_RARO   18;           // otro operador (v) sobre a y, si acaso, b: se sigue adelante, pero no se sabe repetir

dcl-s ndOp   int(10) dim(MAXNOD);
dcl-s ndA    int(10) dim(MAXNOD);
dcl-s ndB    int(10) dim(MAXNOD);
dcl-s ndC    int(10) dim(MAXNOD);
dcl-s ndV    float(8) dim(MAXNOD);
dcl-s ndH    int(20) dim(MAXNOD);
dcl-s nNd    int(10);
dcl-s blP    int(10) dim(104);          // pila simbolica: nodos
dcl-s blN    int(10);

// Plan de ejecucion: tramos del interprete general y bucles
dcl-s nPlan  int(10);
dcl-s plIni  int(10) dim(20);
dcl-s plFin  int(10) dim(20);
dcl-s plSeg  int(10) dim(20);           // 0 = interprete general

// Bucles
dcl-s sgVeces int(10) dim(MAXSEG);
dcl-s sgHond  int(10) dim(16);      // altura de la pila
dcl-s sgNCod  int(10) dim(16);
dcl-s sgNReg  int(10) dim(16);
dcl-s cdOp    int(10) dim(3200);        // MAXCOD por bucle, y otro tanto para orbita.rpgle: operacion, destino y operandos
dcl-s cdD     int(10) dim(3200);
dcl-s cdA     int(10) dim(3200);
dcl-s cdB     int(10) dim(3200);
dcl-s cdC     int(10) dim(3200);
dcl-s cdV     float(8) dim(3200);
dcl-s sgClase int(10) dim(1664);         // por hueco (104): 0 no cambia, 1 contador, 2 estado
dcl-s sgTipo  int(10) dim(1664);         // de que tipo sale, si cambia: un not de detras no hace lo mismo con todos
dcl-s sgSal   int(10) dim(1664);         // registro con su valor nuevo

dcl-proc mezcla64;
  dcl-pi *n int(20);
    a int(20) value;
    b int(20) value;
  end-pi;
  dcl-s x uns(20);
  x = a;
  x = %bitxor(x * 11400714819323198485 : %shr(x : 29)) + b;
  x = x * 13787848793156543929;
  return %bitxor(x : %shr(x : 32));
end-proc;

dcl-proc nodo;               // nodo canonico; 0 si no hay sitio
  dcl-pi *n int(10);
    o int(10) value;
    a int(10) value;
    b int(10) value;
    c int(10) value;
    v float(8) value;
  end-pi;
  dcl-s h int(20);
  dcl-s i int(10);
  dcl-s t int(10);
  if o = N_ADD and ndOp(a) = N_CTE and ndOp(b) = N_CTE;
    return nodo(N_CTE : 0 : 0 : 0 : ndV(a) + ndV(b));
  elseif o = N_SUB and ndOp(b) = N_CTE;
    t = nodo(N_CTE : 0 : 0 : 0 : -ndV(b));
    return %si(t = 0 : 0 : nodo(N_ADD : a : t : 0 : 0));
  elseif o = N_NEG and ndOp(a) = N_CTE;
    return nodo(N_CTE : 0 : 0 : 0 : -ndV(a));
  elseif o = N_NEG and ndOp(a) = N_SUB;
    return nodo(N_SUB : ndB(a) : ndA(a) : 0 : 0);
  elseif o = N_SEL and b = c;
    return b;
  elseif o = N_SEL and ndOp(a) = N_CTE;
    return %si(ndV(a) <> 0 : b : c);
  endif;
  if (o = N_ADD or o = N_MUL or o = N_EQ or o = N_NE) and ndH(a) > ndH(b);
    t = a;
    a = b;
    b = t;
  endif;
  h = mezcla64(o : 77);
  if o = N_CTE;
    h = mezcla64(h : resumen(%addr(v) : 8)) + a;
  elseif o = N_ENT;
    h = mezcla64(h : a);
  else;
    h = mezcla64(h : ndH(a));
    if b > 0;
      h = mezcla64(h : ndH(b));
    endif;
    if c > 0;
      h = mezcla64(h : ndH(c));
    endif;
    if o = N_RARO;
      h = mezcla64(h : %int(v));
    endif;
  endif;
  for i = nNd downto 1;
    if ndH(i) = h;
      return i;
    endif;
  endfor;
  if nNd >= MAXNOD;
    return 0;
  endif;
  nNd += 1;
  ndOp(nNd) = o;
  ndA(nNd) = a;
  ndB(nNd) = b;
  ndC(nNd) = c;
  ndV(nNd) = v;
  ndH(nNd) = h;
  return nNd;
end-proc;

dcl-proc blNiega;            // no (condicion); 0 si no es una condicion
  dcl-pi *n int(10);
    a int(10) value;
  end-pi;
  if ndOp(a) = N_LT;
    return nodo(N_LE : ndB(a) : ndA(a) : 0 : 0);
  elseif ndOp(a) = N_LE;
    return nodo(N_LT : ndB(a) : ndA(a) : 0 : 0);
  elseif ndOp(a) = N_EQ;
    return nodo(N_NE : ndA(a) : ndB(a) : 0 : 0);
  elseif ndOp(a) = N_NE;
    return nodo(N_EQ : ndA(a) : ndB(a) : 0 : 0);
  endif;
  return 0;
end-proc;

dcl-proc blEntero;           // la cima, si es una constante entera; se quita. -1000000 = no
  dcl-pi *n int(10);
  end-pi;
  dcl-s v float(8);
  if blN < 1;
    return -1000000;
  endif;
  v = ndV(blP(blN));
  if ndOp(blP(blN)) <> N_CTE or v <> cSuelo(v) or %abs(v) > 1000;
    return -1000000;
  endif;
  blN -= 1;
  return %int(v);
end-proc;

// Ejecuta en simbolico los pasos [ini, fin). *off = hay algo que no se sabe hacer aqui
dcl-proc blRango;
  dcl-pi *n ind;
    ini  int(10) value;
    fin  int(10) value;
    prof int(10) value;
  end-pi;
  dcl-s op  int(10) dim(1) based(pOp);
  dcl-s val float(8) dim(1) based(pVal);
  dcl-s ant int(10) dim(104);
  dcl-s si  int(10) dim(104);
  dcl-s i   int(10);
  dcl-s o   int(10);
  dcl-s k   int(10);
  dcl-s n   int(10);
  dcl-s j   int(10);
  dcl-s c   int(10);
  dcl-s nA  int(10);
  dcl-s cie int(10);
  dcl-s b2  int(10);
  dcl-s c2  int(10);
  if prof > 6;
    return *off;
  endif;
  i = ini;
  dow i < fin;
    o = op(i);
    if blN > 99;
      return *off;
    endif;
    if o = O_ENT or o = O_REAL or o = O_BOOL;
      blN += 1;
      blP(blN) = nodo(N_CTE : %si(o = O_BOOL : 1 : 0) : 0 : 0 : val(i));
    elseif o = O_LLAVE;
      cie = %int(val(i));
      b2 = 0;
      c2 = 0;
      k = cie + 1;
      if k < fin and op(k) = O_LLAVE;
        b2 = k + 1;
        c2 = %int(val(k));
        k = c2 + 1;
      endif;
      if k >= fin or blN < 1 or (b2 = 0 and op(k) <> O_IF) or (b2 > 0 and op(k) <> O_IFELSE);
        return *off;
      endif;
      c = blP(blN);
      blN -= 1;
      if (ndOp(c) < N_LT or ndOp(c) > N_NE) and ndOp(c) <> N_RARO and ndOp(c) <> N_CTE;
        return *off;
      endif;
      nA = blN;
      for j = 1 to nA;
        ant(j) = blP(j);
      endfor;
      if not blRango(i + 1 : cie : prof + 1);
        return *off;
      endif;
      n = blN;
      for j = 1 to n;
        si(j) = blP(j);
      endfor;
      blN = nA;
      for j = 1 to nA;
        blP(j) = ant(j);
      endfor;
      if b2 > 0;
        if not blRango(b2 : c2 : prof + 1);
          return *off;
        endif;
      endif;
      if blN <> n;
        return *off;
      endif;
      for j = 1 to n;
        blP(j) = nodo(N_SEL : c : si(j) : blP(j) : 0);
        if blP(j) = 0;
          return *off;
        endif;
      endfor;
      i = k;
    elseif blN < 1;
      return *off;
    elseif o = O_POP;
      blN -= 1;
    elseif o = O_DUP;
      blP(blN + 1) = blP(blN);
      blN += 1;
    elseif o = O_CVR;
      n = 0;
    elseif o = O_INDEX or o = O_COPY;
      n = blEntero();
      if n < 0 or n > blN or (o = O_INDEX and n >= blN) or blN + n > 99;
        return *off;
      endif;
      if o = O_INDEX;
        blP(blN + 1) = blP(blN - n);
        blN += 1;
      else;
        for j = 1 to n;
          blP(blN + j) = blP(blN - n + j);
        endfor;
        blN += n;
      endif;
    elseif o = O_NOT;
      k = blNiega(blP(blN));
      if k = 0;
        k = nodo(N_RARO : blP(blN) : 0 : 0 : o);
      endif;
      blP(blN) = k;
    elseif (o >= O_LN and o <= O_TRUNC) or o = O_CVI;
      blP(blN) = nodo(N_RARO : blP(blN) : 0 : 0 : o);
    elseif o = O_NEG or o = O_ABS or o = O_SQRT or o = O_SIN or o = O_COS;
      c = N_NEG;
      if o = O_ABS;
        c = N_ABS;
      elseif o = O_SQRT;
        c = N_SQRT;
      elseif o = O_SIN;
        c = N_SIN;
      elseif o = O_COS;
        c = N_COS;
      endif;
      blP(blN) = nodo(c : blP(blN) : 0 : 0 : 0);
    elseif blN < 2;
      return *off;
    elseif o = O_EXCH or o = O_ROLL;
      n = 2;
      j = 1;
      if o = O_ROLL;
        j = blEntero();
        n = blEntero();
      endif;
      if j = -1000000 or n < 0 or n > blN;
        return *off;
      endif;
      if n > 1;
        j = %rem(j : n);
        if j < 0;
          j += n;
        endif;
        for k = 1 to n;
          si(k) = blP(blN - n + k);
        endfor;
        for k = 1 to n;
          blP(blN - n + 1 + %rem(k - 1 + j : n)) = si(k);
        endfor;
      endif;
    else;
      n = blP(blN - 1);
      j = blP(blN);
      blN -= 1;
      if o = O_ADD;
        k = nodo(N_ADD : n : j : 0 : 0);
      elseif o = O_SUB;
        k = nodo(N_SUB : n : j : 0 : 0);
      elseif o = O_MUL;
        k = nodo(N_MUL : n : j : 0 : 0);
      elseif o = O_DIV and ndOp(j) = N_CTE and ndV(j) <> 0;
        k = nodo(N_DIV : n : j : 0 : 0);
      elseif o = O_LT;
        k = nodo(N_LT : n : j : 0 : 0);
      elseif o = O_GT;
        k = nodo(N_LT : j : n : 0 : 0);
      elseif o = O_LE;
        k = nodo(N_LE : n : j : 0 : 0);
      elseif o = O_GE;
        k = nodo(N_LE : j : n : 0 : 0);
      elseif o = O_EQ;
        k = nodo(N_EQ : n : j : 0 : 0);
      elseif o = O_NE;
        k = nodo(N_NE : n : j : 0 : 0);
      else;
        k = nodo(N_RARO : n : j : 0 : o);
      endif;
      blP(blN) = k;
      i += 1;
      if k = 0;
        return *off;
      endif;
      iter;
    endif;
    if blN > 0;
      if blP(blN) = 0;
        return *off;
      endif;
    endif;
    i += 1;
  enddo;
  return *on;
end-proc;

dcl-proc blEntradas;         // pila con n valores de entrada, y el grafo vacio
  dcl-pi *n;
    n int(10) value;
  end-pi;
  dcl-s i int(10);
  nNd = 0;
  for i = 1 to n;
    blP(i) = nodo(N_ENT : i : 0 : 0 : 0);
  endfor;
  blN = n;
end-proc;

// ¿Es x solo su entrada k con sumas de constantes, segun condiciones que no dependen de ella?
dcl-proc blContador;
  dcl-pi *n ind;
    x    int(10) value;
    k    int(10) value;
    pDep pointer value;      // por nodo: 1 si depende de la entrada k
  end-pi;
  dcl-s dep int(10) dim(MAXNOD) based(pDep);
  dcl-s es  ind dim(MAXNOD);
  dcl-s i   int(10);
  // de abajo arriba, que cada nodo va detras de los suyos: bajando desde x, unos if seguidos duplican los caminos
  for i = 1 to x;
    if ndOp(i) = N_ENT;
      es(i) = ndA(i) = k;
    elseif ndOp(i) = N_ADD;
      if ndOp(ndA(i)) = N_CTE and ndV(ndA(i)) = cSuelo(ndV(ndA(i))) and %abs(ndV(ndA(i))) < 1000000;
        es(i) = es(ndB(i));
      elseif ndOp(ndB(i)) = N_CTE and ndV(ndB(i)) = cSuelo(ndV(ndB(i))) and %abs(ndV(ndB(i))) < 1000000;
        es(i) = es(ndA(i));
      endif;
    elseif ndOp(i) = N_SEL;
      es(i) = dep(ndA(i)) = 0 and es(ndB(i)) and es(ndC(i));
    endif;
  endfor;
  return es(x);
end-proc;

// Pasa el grafo a codigo de registros en el bucle s. Registros 1 a hondura: la pila.
dcl-proc blCodigo;
  dcl-pi *n ind;
    s    int(10) value;
    hond int(10) value;
  end-pi;
  dcl-s dep  int(10) dim(MAXNOD);
  dcl-s usa  int(10) dim(MAXNOD);       // ultimo nodo que lo lee
  dcl-s reg  int(10) dim(MAXNOD);
  dcl-s libre int(10) dim(MAXREG);
  dcl-s logico ind dim(MAXNOD);         // una condicion, true o false; o lo es en una de sus ramas
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s k    int(10);
  dcl-s n    int(10) inz(0);
  dcl-s mas  int(10);
  dcl-s base int(10);
  dcl-s hay  ind;
  for i = 1 to nNd;
    if ndOp(i) = N_RARO;                // basta con que salga en el cuerpo
      return *off;
    endif;
    logico(i) = (ndOp(i) >= N_LT and ndOp(i) <= N_NE) or (ndOp(i) = N_CTE and ndA(i) = 1);
    if ndOp(i) = N_SEL;
      logico(i) = logico(ndB(i)) or logico(ndC(i));
    endif;
  endfor;
  base = (s - 1) * MAXCOD;
  if hond > 40;
    return *off;
  endif;
  // que clase de valor es cada hueco
  for k = 1 to hond;
    sgClase((s - 1) * 104 + k) = 2;
    sgTipo((s - 1) * 104 + k) = %si(logico(blP(k)) : TV_BOOL : TV_REAL);
    if ndOp(blP(k)) = N_ENT and ndA(blP(k)) = k;
      sgClase((s - 1) * 104 + k) = 0;
    else;
      for i = 1 to nNd;
        dep(i) = 0;
        if ndOp(i) = N_ENT;
          if ndA(i) = k;
            dep(i) = 1;
          endif;
        elseif ndOp(i) > N_ENT;
          dep(i) = dep(ndA(i));
          if ndB(i) > 0;
            dep(i) = %max(dep(i) : dep(ndB(i)));
          endif;
          if ndC(i) > 0;
            dep(i) = %max(dep(i) : dep(ndC(i)));
          endif;
        endif;
      endfor;
      hay = blContador(blP(k) : k : %addr(dep));
      for j = 1 to hond;                // nadie mas lo puede leer
        if j <> k and dep(blP(j)) = 1;
          hay = *off;
        endif;
      endfor;
      if hay;
        sgClase((s - 1) * 104 + k) = 1;
      endif;
    endif;
  endfor;
  // ultima lectura de cada nodo que hace falta (los de las salidas viven hasta el final)
  for i = 1 to nNd;
    usa(i) = 0;
  endfor;
  for k = 1 to hond;
    usa(blP(k)) = MAXNOD + 1;
  endfor;
  if s > MAXSEG;                        // las guardas de orbita.rpgle
    for k = 1 to esNGua;
      usa(esGua(k)) = MAXNOD + 1;
    endfor;
  endif;
  for i = nNd downto 1;
    if usa(i) > 0 and ndOp(i) > N_ENT;
      usa(ndA(i)) = %max(usa(ndA(i)) : i);
      if ndB(i) > 0;
        usa(ndB(i)) = %max(usa(ndB(i)) : i);
      endif;
      if ndC(i) > 0;
        usa(ndC(i)) = %max(usa(ndC(i)) : i);
      endif;
    endif;
  endfor;
  mas = hond;
  for i = 1 to MAXREG;
    libre(i) = 1;
  endfor;
  // las constantes se cargan una vez, antes del bucle: su registro no puede ser de nadie mas
  for i = 1 to nNd;
    if ndOp(i) = N_CTE and usa(i) > 0;
      mas += 1;
      if mas > MAXREG or n >= MAXCOD;
        return *off;
      endif;
      reg(i) = mas;
      libre(mas) = 0;
      n += 1;
      cdOp(base + n) = N_CTE;
      cdD(base + n) = mas;
      cdV(base + n) = ndV(i);
    endif;
  endfor;
  for k = 1 to hond;                    // un hueco que pasa tal cual a otro: no se sabe hacer
    if ndOp(blP(k)) = N_ENT and ndA(blP(k)) <> k;
      return *off;
    endif;
  endfor;
  for i = 1 to nNd;
    if ndOp(i) = N_ENT;
      reg(i) = ndA(i);
      iter;
    elseif usa(i) = 0 or ndOp(i) = N_CTE;
      iter;
    endif;
    // los operandos que mueren aqui dejan libre su registro (tambien para el destino)
    if ndOp(i) > N_ENT;
      for j = 1 to nNd;
        if usa(j) = i and ndOp(j) > N_ENT;
          libre(reg(j)) = 1;
        endif;
      endfor;
    endif;
    k = hond + 1;
    dow k <= MAXREG and libre(%min(k : MAXREG)) = 0;
      k += 1;
    enddo;
    if k > MAXREG or n >= MAXCOD;
      return *off;
    endif;
    libre(k) = 0;
    mas = %max(mas : k);
    reg(i) = k;
    n += 1;
    cdOp(base + n) = ndOp(i);
    cdD(base + n) = k;
    cdA(base + n) = 0;
    cdB(base + n) = 0;
    cdC(base + n) = 0;
    cdV(base + n) = ndV(i);
    if ndOp(i) > N_ENT;
      cdA(base + n) = reg(ndA(i));
      if ndB(i) > 0;
        cdB(base + n) = reg(ndB(i));
      endif;
      if ndC(i) > 0;
        cdC(base + n) = reg(ndC(i));
      endif;
    endif;
  endfor;
  for k = 1 to hond;
    sgSal((s - 1) * 104 + k) = reg(blP(k));
  endfor;
  if s > MAXSEG;
    for k = 1 to esNGua;
      obGua((s - MAXSEG - 1) * MAXGUA + k) = reg(esGua(k));
      obPol((s - MAXSEG - 1) * MAXGUA + k) = esGuaPol(k);
    endfor;
    obNGua(s - MAXSEG) = esNGua;
  endif;
  sgNCod(s) = n;
  sgNReg(s) = mas;
  sgHond(s) = hond;
  return *on;
end-proc;

dcl-proc blIgual;            // son los mismos los pasos [a, a + n) y [b, b + m)?
  dcl-pi *n ind;
    a int(10) value;
    b int(10) value;
    n int(10) value;
    m int(10) value;
  end-pi;
  dcl-s op  int(10) dim(1) based(pOp);
  dcl-s val float(8) dim(1) based(pVal);
  dcl-s i   int(10);
  dcl-s d   float(8);
  dcl-s malos int(10) inz(0);
  if n <> m;
    return *off;
  endif;
  if op(a) <> op(b) or iguales(%addr(op(a)) : %addr(op(b)) : 4 * n) <> 0;
    return *off;
  endif;
  d = b - a;
  for i = 0 to n - 1;                   // las llaves llevan donde cierran; lo demas, un numero
    malos += %si(val(b + i) - val(a + i) = %si(op(a + i) = O_LLAVE : d : 0) : 0 : 1);
  endfor;
  return malos = 0;
end-proc;

// Busca los bucles de la funcion compilada. Deja nPlan = 0 si no hay ninguno.
dcl-proc blAnaliza;
  dcl-pi *n;
    nIn int(10) value;
  end-pi;
  dcl-s op   int(10) dim(1) based(pOp);
  dcl-s val  float(8) dim(1) based(pVal);
  dcl-s pT   pointer;
  dcl-s tIni int(10) dim(1) based(pT);  // cada trozo: principio, fin y altura de la pila al empezar
  dcl-s pH   pointer;
  dcl-s tH   int(20) dim(1) based(pH);
  dcl-s m    int(10) inz(0);
  dcl-s i    int(10);
  dcl-s ini  int(10) inz(1);
  dcl-s hond int(10);
  dcl-s k    int(10);
  dcl-s p    int(10);
  dcl-s n    int(10);
  dcl-s mejor int(10);
  dcl-s mejorP int(10);
  dcl-s h    int(20);
  dcl-c VISTOS 16;
  dcl-s nVis int(10) inz(0);
  dcl-s toca int(10) inz(1);
  dcl-s vIni int(10) dim(VISTOS);
  dcl-s vLon int(10) dim(VISTOS);
  dcl-s vHond int(10) dim(VISTOS);
  dcl-s vSale int(10) dim(VISTOS);
  dcl-s vH   int(20) dim(VISTOS);
  dcl-s hecho int(10) inz(1);           // hasta donde llega el plan
  dcl-s nSeg int(10) inz(0);
  dcl-s bien ind;
  dcl-c MAXVL 32;                       // lineas del programa (ver psRepite) ya troceadas: en que trozos y como
  dcl-s lHond int(10) dim(MAXVL);       // altura de la pila al empezarla, mas 1; 0 = no se sabe
  dcl-s lSale int(10) dim(MAXVL);
  dcl-s lM    int(10) dim(MAXVL);       // su primer trozo, contando desde 0, y cuantos
  dcl-s lCuan int(10) dim(MAXVL);
  dcl-s lIni  int(10) dim(MAXVL);       // donde empieza y cuantos pasos tiene
  dcl-s lPasos int(10) dim(MAXVL);
  dcl-s r    int(10) inz(1);            // linea por la que se va
  dcl-s u    int(10) inz(0);            // la que se esta troceando
  dcl-s j    int(10);
  dcl-s puestos int(10) inz(0);         // pasos por los que ya ha pasado psPon
  nPlan = 0;
  if nOps < 200;
    return;
  endif;
  pT = reserva((nOps + 4) * 12);
  pH = reserva((nOps + 4) * 8);
  if pT = *null or pH = *null;
    libera(pT);
    libera(pH);
    return;
  endif;
  hond = nIn;
  i = 1;
  dow i <= nOps;
    if u > 0 and i >= lIni(%max(u : 1)) + lPasos(%max(u : 1));
      if i = ini and i = lIni(u) + lPasos(u);
        lCuan(u) = m - lM(u);
        lSale(u) = hond;
      else;                             // no acaba con un trozo entero
        lHond(u) = 0;
      endif;
      u = 0;
    endif;
    if i = ini and u = 0 and r <= nRen;
      dow r < nRen and rePaso(r) < i;
        r += 1;
      enddo;
      if rePaso(r) = i and reNum(r) <= MAXVL;
        u = reNum(r);
        if lHond(u) = hond + 1;         // como la otra vez
          for j = 0 to lCuan(u) - 1;
            tIni((m + j) * 3 + 1) = tIni((lM(u) + j) * 3 + 1) + i - lIni(u);
            tIni((m + j) * 3 + 2) = tIni((lM(u) + j) * 3 + 2) + i - lIni(u);
            tIni((m + j) * 3 + 3) = tIni((lM(u) + j) * 3 + 3);
            tH(m + j + 1) = tH(lM(u) + j + 1);
          endfor;
          m += lCuan(u);
          hond = lSale(u);
          i += lPasos(u);
          ini = i;
          u = 0;
          iter;
        endif;
        lHond(u) = hond + 1;
        lIni(u) = i;
        lPasos(u) = rePasos(r);
        lM(u) = m;
      endif;
    endif;
    if i > puestos;
      puestos = i + 63;
      psPon(i : puestos + 1);
    endif;
    if op(i) = O_LLAVE;
      i = %int(val(i)) + 1;
      iter;
    endif;
    if op(i) = O_IF or op(i) = O_IFELSE;
      // un trozo escrito igual que otro de los ultimos vale lo mismo
      psPon(ini : i + 1);
      k = 1;
      dow k <= nVis and not blIgual(ini : vIni(%min(k : VISTOS)) : i + 1 - ini : vLon(%min(k : VISTOS)))
          or (k <= nVis and vHond(%min(k : VISTOS)) <> hond);
        k += 1;
      enddo;
      if k > nVis;
        blEntradas(hond);
        if not blRango(ini : i + 1 : 0);
          leave;
        endif;
        h = blN * 1000 + hond;
        for k = 1 to blN;
          h = mezcla64(h : ndH(blP(k)));
        endfor;
        k = nVis + 1;
        if k > VISTOS;
          k = toca;
          toca = %rem(toca : VISTOS) + 1;
        else;
          nVis = k;
        endif;
        vIni(k) = ini;
        vLon(k) = i + 1 - ini;
        vHond(k) = hond;
        vSale(k) = blN;
        vH(k) = h;
      endif;
      tIni(m * 3 + 1) = ini;
      tIni(m * 3 + 2) = i + 1;
      tIni(m * 3 + 3) = hond;
      m += 1;
      tH(m) = vH(k);
      hond = vSale(k);
      ini = i + 1;
    endif;
    i += 1;
  enddo;
  // rachas de grupos iguales
  k = 1;
  dow k <= m and nSeg < MAXSEG and nPlan < 16;
    mejor = 0;
    for p = 1 to 4;
      n = 0;
      dow k + n + p <= m and tH(k + n) = tH(%min(k + n + p : m));
        n += 1;
      enddo;
      n = %div(n : p) + 1;              // veces que sale el grupo
      if n >= 16 and n * p > mejor;
        mejor = n * p;
        mejorP = p;
      endif;
    endfor;
    if mejor = 0;
      k += 1;
      iter;
    endif;
    blEntradas(tIni((k - 1) * 3 + 3));
    psPon(tIni((k - 1) * 3 + 1) : tIni((k + mejorP - 2) * 3 + 2));
    bien = blRango(tIni((k - 1) * 3 + 1) : tIni((k + mejorP - 2) * 3 + 2) : 0);
    if bien and blN = tIni((k - 1) * 3 + 3);
      if blCodigo(nSeg + 1 : blN);
        nSeg += 1;
        sgVeces(nSeg) = %div(mejor : mejorP);
        i = tIni((k - 1) * 3 + 1);
        if mejorP = 1 and k > 1;
          // el trozo de antes puede acabar con otra vuelta, detras de lo que prepara la pila
          p = k;
          n = 0;
          dow n = 0 and p < k + %min(mejor : 64);
            j = tIni((p - 1) * 3 + 2) - tIni((p - 1) * 3 + 1);
            if i - j > %max(tIni((k - 2) * 3 + 1) : hecho);
              psPon(i - j : i);
              psPon(tIni((p - 1) * 3 + 1) : tIni((p - 1) * 3 + 1) + j);
              if blIgual(i - j : tIni((p - 1) * 3 + 1) : j : j);
                n = j;
              endif;
            endif;
            p += 1;
          enddo;
          if n > 0;
            i -= n;
            sgVeces(nSeg) = sgVeces(nSeg) + 1;
          endif;
        endif;
        obAnaliza(nSeg : blN);
        if i > hecho;
          nPlan += 1;
          plIni(nPlan) = hecho;
          plFin(nPlan) = i;
          plSeg(nPlan) = 0;
        endif;
        nPlan += 1;
        plSeg(nPlan) = nSeg;
        hecho = tIni((k + mejor - 2) * 3 + 2);
      endif;
    endif;
    k += mejor;
  enddo;
  if nPlan > 0 and hecho <= nOps;
    nPlan += 1;
    plIni(nPlan) = hecho;
    plFin(nPlan) = nOps + 1;
    plSeg(nPlan) = 0;
  endif;
  libera(pT);
  libera(pH);
end-proc;

// ------------------------------------------------------------------ ejecucion

// Seno en grados: resto exacto, doblado a [-90, 90], y serie de Taylor hasta x^21
dcl-proc blSeno inline;
  dcl-pi *n float(8);
    g float(8) value;
  end-pi;
  dcl-s x float(8);
  dcl-s y float(8);
  x = g - 360 * cSuelo(g * 0.002777777777777778 + 0.5);
  x = %si(x > 90 : 180 - x : x);
  x = %si(x < -90 : -180 - x : x);
  x = x * 0.017453292519943295;
  y = x * x;
  return x * (1 + y * (-0.16666666666666666 + y * (0.008333333333333333 + y * (-0.0001984126984126984
         + y * (0.0000027557319223985893 + y * (-2.505210838544172e-8 + y * (1.6059043836821613e-10
         + y * (-7.647163731819816e-13 + y * (2.8114572543455206e-15 + y * (-8.22063524662433e-18
         + y * 1.9572941063391263e-20))))))))));
end-proc;

dcl-proc blConstantes;       // carga las constantes del codigo s en sus registros
  dcl-pi *n;
    s  int(10) value;
    pR pointer value;
  end-pi;
  dcl-s r float(8) dim(1) based(pR);
  dcl-s i int(10);
  dcl-s l int(10);
  for i = (s - 1) * MAXCOD + 1 to (s - 1) * MAXCOD + sgNCod(s);
    if cdOp(i) = N_CTE;
      for l = 1 to LAN;
        r((cdD(i) - 1) * LAN + l) = cdV(i);
      endfor;
    endif;
  endfor;
end-proc;

// Una operacion sobre LAN valores
dcl-proc blUna;
  dcl-pi *n;
    o  int(10) value;
    pD pointer value;
    pA pointer value;
    pB pointer value;
    pC pointer value;
  end-pi;
  dcl-s d float(8) dim(LAN) based(pD);
  dcl-s a float(8) dim(LAN) based(pA);
  dcl-s b float(8) dim(LAN) based(pB);
  dcl-s c float(8) dim(LAN) based(pC);
  dcl-s i int(10);
  dcl-s x float(8);
  if o = N_MUL;
    for i = 1 to LAN;
      d(i) = a(i) * b(i);
    endfor;
  elseif o = N_ADD;
    for i = 1 to LAN;
      d(i) = a(i) + b(i);
    endfor;
  elseif o = N_SEL;
    for i = 1 to LAN;
      d(i) = %si(a(i) <> 0 : b(i) : c(i));
    endfor;
  elseif o = N_SUB;
    for i = 1 to LAN;
      d(i) = a(i) - b(i);
    endfor;
  elseif o = N_LT;
    for i = 1 to LAN;
      d(i) = %si(a(i) < b(i) : 1.0 : 0.0);
    endfor;
  elseif o = N_LE;
    for i = 1 to LAN;
      d(i) = %si(a(i) <= b(i) : 1.0 : 0.0);
    endfor;
  elseif o = N_ABS;
    for i = 1 to LAN;
      d(i) = %abs(a(i));
    endfor;
  elseif o = N_SIN or o = N_COS;
    for i = 1 to LAN;
      x = a(i);
      if o = N_COS;
        x = x + 90;
      endif;
      d(i) = blSeno(x);
    endfor;
  elseif o = N_SENK;
    for i = 1 to LAN;
      x = a(i) * b(i);
      d(i) = blSeno(x);
    endfor;
  elseif o = N_NEG;
    for i = 1 to LAN;
      d(i) = -a(i);
    endfor;
  elseif o = N_SQRT;
    for i = 1 to LAN;
      d(i) = %sqrt(%max(a(i) : 0));
    endfor;
  elseif o = N_DIV;
    for i = 1 to LAN;
      d(i) = a(i) / b(i);
    endfor;
  elseif o = N_EQ;
    for i = 1 to LAN;
      d(i) = %si(a(i) = b(i) : 1.0 : 0.0);
    endfor;
  elseif o = N_NE;
    for i = 1 to LAN;
      d(i) = %si(a(i) <> b(i) : 1.0 : 0.0);
    endfor;
  endif;
end-proc;

dcl-proc blCuerpo;           // el cuerpo del bucle s, una vez, con los registros de pR
  dcl-pi *n;
    s  int(10) value;
    pR pointer value;
  end-pi;
  dcl-s i int(10);
  for i = (s - 1) * MAXCOD + 1 to (s - 1) * MAXCOD + sgNCod(s);
    if cdOp(i) <> N_CTE;
      blUna(cdOp(i) : pR + (cdD(i) - 1) * BYTESL : pR + (cdA(i) - 1) * BYTESL
            : pR + (cdB(i) - 1) * BYTESL : pR + (cdC(i) - 1) * BYTESL);
    endif;
  endfor;
end-proc;

dcl-proc blPasa;             // y sus resultados, a la pila
  dcl-pi *n;
    s  int(10) value;
    pR pointer value;
  end-pi;
  dcl-s k  int(10);
  dcl-s cl int(10);
  cl = (s - 1) * 104;
  for k = 1 to sgHond(s);
    if sgClase(cl + k) > 0;
      copia(pR + (k - 1) * BYTESL : pR + (sgSal(cl + k) - 1) * BYTESL : BYTESL);
    endif;
  endfor;
end-proc;

dcl-proc blVueltas;          // n vueltas del bucle s
  dcl-pi *n;
    s  int(10) value;
    pR pointer value;
    n  int(10) value;
  end-pi;
  dcl-s v int(10);
  for v = 1 to n;
    blCuerpo(s : pR);
    blPasa(s : pR);
  endfor;
end-proc;

dcl-proc blAdelanta;         // un contador que pasa de a a b sumara siempre b - a, sin redondeos?
  dcl-pi *n ind;
    b float(8) value;
    a float(8) value;
  end-pi;
  return a = b or (cSuelo(a) = a and cSuelo(b) = b and %abs(a) < 1000000000.0 and %abs(b) < 1000000000.0);
end-proc;

// Da e vueltas (como mucho un grupo) a los n pixeles de la lista, mirando en cada una si el estado se queda
// quieto: entonces ese pixel esta acabado, porque las demas serian iguales. Devuelve cuantos no lo estan, que
// quedan al principio de la lista con e vueltas menos. fal: grupos que faltan despues de estas e.
dcl-proc blCelda inline;     // donde esta el hueco k del pixel p de un lote de tandas
  dcl-pi *n pointer;
    pTab pointer value;      // por tanda, 128 punteros: sus huecos
    k    int(10) value;
    p    int(10) value;
  end-pi;
  dcl-s tab pointer dim(1) based(pTab);
  return tab(%shl(%shr(p - 1 : 10) : 7) + k) + %bitand(p - 1 : TANDA - 1) * 8;
end-proc;

dcl-proc blSueltas;
  dcl-pi *n int(10);
    s    int(10) value;
    pTab pointer value;
    pR   pointer value;
    pLis pointer value;
    pFal pointer value;
    n    int(10) value;
    e    int(10) value;
  end-pi;
  dcl-s lis  int(10) dim(1) based(pLis);
  dcl-s fal  int(10) dim(1) based(pFal);
  dcl-s r    float(8) dim(1) based(pR);
  dcl-s pX   pointer;
  dcl-s x    float(8) dim(1) based(pX);
  dcl-s hecho int(10) dim(LAN);
  dcl-s igual int(20) dim(LAN);
  dcl-s sale int(10) inz(0);
  dcl-s hond int(10);
  dcl-s cl   int(10);
  dcl-s q    int(10);
  dcl-s m    int(10);
  dcl-s l    int(10);
  dcl-s k    int(10);
  dcl-s o    int(10);
  dcl-s v    int(10);
  dcl-s quedan int(10);
  dcl-s exacto ind;
  hond = sgHond(s);
  cl = (s - 1) * 104;
  for q = 0 to n - 1 by LAN;
    m = %min(LAN : n - q);
    for l = 1 to LAN;
      hecho(l) = %si(l <= m : 0 : 1);
    endfor;
    for k = 1 to hond;
      for l = 1 to m;
        pX = blCelda(pTab : k : lis(q + l));
        r((k - 1) * LAN + l) = x(1);
      endfor;
    endfor;
    quedan = m;
    v = 1;
    dow v <= e and quedan > 0;
      for l = 1 to LAN;
        igual(l) = 1;
      endfor;
      blCuerpo(s : pR);
      for k = 1 to hond;
        if sgClase(cl + k) = 2;
          o = (sgSal(cl + k) - k) * LAN;
          for l = (k - 1) * LAN + 1 to k * LAN;
            igual(l - (k - 1) * LAN) = %bitand(igual(l - (k - 1) * LAN) : %si(r(l) = r(o + l) : 1 : 0));
          endfor;
        endif;
      endfor;
      for l = 1 to m;
        if igual(l) = 1 and hecho(l) = 0;
          exacto = *on;
          for k = 1 to hond;
            if sgClase(cl + k) = 1;
              exacto = exacto and blAdelanta(r((sgSal(cl + k) - 1) * LAN + l) : r((k - 1) * LAN + l));
            endif;
          endfor;
          if exacto;
            for k = 1 to hond;
              if sgClase(cl + k) = 1;
                pX = blCelda(pTab : k : lis(q + l));
                o = (k - 1) * LAN + l;
                x(1) = r(o) + (r((sgSal(cl + k) - 1) * LAN + l) - r(o)) * (e - v + 1 + fal(q + l) * POR_VEZ);
              elseif sgClase(cl + k) = 2;
                pX = blCelda(pTab : k : lis(q + l));
                x(1) = r((k - 1) * LAN + l);
              endif;
            endfor;
            hecho(l) = 1;
            quedan -= 1;
          endif;
        endif;
      endfor;
      blPasa(s : pR);
      v += 1;
    enddo;
    for l = 1 to m;
      if hecho(l) = 0;
        for k = 1 to hond;
          if sgClase(cl + k) > 0;
            pX = blCelda(pTab : k : lis(q + l));
            x(1) = r((k - 1) * LAN + l);
          endif;
        endfor;
        if fal(q + l) > 0;
          sale += 1;
          lis(sale) = lis(q + l);
          fal(sale) = fal(q + l);
        endif;
      endif;
    endfor;
  endfor;
  return sale;
end-proc;

// El bucle s entero sobre un lote de nT tandas
dcl-proc blEjecuta;
  dcl-pi *n ind;
    s    int(10) value;
    pTab pointer value;                 // ver blCelda
    nT   int(10) value;
  end-pi;
  dcl-s mal   int(20) dim(4096);        // LOTE tandas
  dcl-s lis   int(10) dim(4104);        // pixeles por hacer, y grupos de vueltas que les faltan
  dcl-s fal   int(10) dim(4096);
  dcl-s lis2  int(10) dim(4096);
  dcl-s fal2  int(10) dim(4096);
  dcl-s n     int(10) inz(0);
  dcl-s m     int(10) inz(0);
  dcl-s total int(10);
  dcl-s resto int(10);
  dcl-s hechas ind inz(*off);
  dcl-s rapido ind inz(*off);           // lo ha hecho coBucle, menos lo que hay en las listas
  dcl-s l     int(10);
  dcl-s pR    pointer;                  // registros
  total = %div(sgVeces(s) : POR_VEZ);
  resto = %rem(sgVeces(s) : POR_VEZ);
  if coHay(s);
    rapido = coBucle(s : pTab : nT : %addr(lis) : n : %addr(lis2) : %addr(fal2) : m);
    if rapido and n = 0 and m = 0;
      return *on;
    endif;
    for l = 1 to n;
      fal(l) = total;
    endfor;
  endif;
  pR = tomaBloque();
  if pR = *null;
    falla('no hay memoria para un bucle');
    return *off;
  endif;
  blConstantes(s : pR);
  // las vueltas que no llenan un grupo, primero
  if resto > 0 and obHay(s) and not rapido;
    hechas = obSueltas(s : pTab : nT : resto : %addr(mal));
  endif;
  for l = 1 to %si(rapido : 0 : nT * TANDA);
    if resto > 0 and (not hechas or mal(l) <> 0);
      n += 1;
      lis(n) = l;
      fal(n) = total;
    elseif total > 0;
      m += 1;
      lis2(m) = l;
      fal2(m) = total;
    endif;
  endfor;
  if n > 0 and resto > 0;
    n = blSueltas(s : pTab : pR : %addr(lis) : %addr(fal) : n : resto);
  elseif n > 0;                         // de coBucle: casi todos se quedan quietos en una vuelta o dos
    for l = 1 to n;
      fal(l) = fal(l) - 1;
    endfor;
    n = blSueltas(s : pTab : pR : %addr(lis) : %addr(fal) : n : POR_VEZ);
  endif;
  // y lo demas: primero por el camino de siempre, y lo que se salga de el, aqui
  if obHay(s) and m > 0;
    m = orbita(s : pTab : nT : %addr(lis2) : %addr(fal2) : m);
    for l = 1 to m;
      fal2(l) = fal2(l) - 1;
    endfor;
    m = blSueltas(s : pTab : pR : %addr(lis2) : %addr(fal2) : m : POR_VEZ);
  endif;
  for l = 1 to m;
    lis(n + l) = lis2(l);
    fal(n + l) = fal2(l);
  endfor;
  n += m;
  if n > 0;
    blTermina(s : pTab : pR : %addr(lis) : %addr(fal) : n);
  endif;
  dejaBloque(pR);
  return pError = *null;
end-proc;

// Los n pixeles de la lista, hasta el final, con todas sus condiciones
dcl-proc blTermina;
  dcl-pi *n;
    s    int(10) value;
    pTab pointer value;
    pR   pointer value;
    pLis pointer value;
    pFal pointer value;
    n    int(10) value;
  end-pi;
  dcl-s lis   int(10) dim(1) based(pLis);
  dcl-s fal   int(10) dim(1) based(pFal);
  dcl-s r     float(8) dim(1) based(pR);
  dcl-s pG1   pointer;                  // estado guardado y el de antes de las ultimas vueltas
  dcl-s gu    float(8) dim(1) based(pG1);
  dcl-s pX    pointer;
  dcl-s x     float(8) dim(1) based(pX);
  dcl-s quien int(10) dim(LAN);         // pixel de cada carril, 0 = ninguno
  dcl-s quedan int(10) dim(LAN);        // grupos de vueltas que le faltan
  dcl-s edad  int(10) dim(LAN);
  dcl-s marca int(10) dim(LAN);         // edad que tenia el estado guardado
  dcl-s tope  int(10) dim(LAN);         // cuando toca guardar otro
  dcl-s igual1 int(10) dim(LAN);
  dcl-s igual2 int(10) dim(LAN);
  dcl-s hond  int(10);
  dcl-s cl    int(10);
  dcl-s sig   int(10) inz(1);           // siguiente pixel por entrar
  dcl-s vivos int(10) inz(0);
  dcl-s i     int(10);
  dcl-s k     int(10);
  dcl-s o     int(10);
  dcl-s l     int(10);
  dcl-s q     int(10);
  dcl-s exacto ind;
  hond = sgHond(s);
  cl = (s - 1) * 104;
  pG1 = pR + MAXREG * BYTESL;           // en el mismo bloque
  dow *on;
    // entran pixeles en los carriles vacios
    if vivos < LAN and sig <= n;
      for l = 1 to LAN;
        if quien(l) = 0 and sig <= n;
          for k = 1 to hond;
            pX = blCelda(pTab : k : lis(sig));
            r((k - 1) * LAN + l) = x(1);
            gu((k - 1) * LAN + l) = x(1);
          endfor;
          quien(l) = lis(sig);
          quedan(l) = fal(sig);
          edad(l) = 0;
          marca(l) = 0;
          tope(l) = 1;
          sig += 1;
          vivos += 1;
        endif;
      endfor;
    endif;
    if vivos = 0;
      leave;
    endif;
    copia(pG1 + hond * BYTESL : pR : hond * BYTESL);
    blVueltas(s : pR : POR_VEZ);
    for l = 1 to LAN;
      igual1(l) = 1;
      igual2(l) = 1;
    endfor;
    for k = 1 to hond;
      if sgClase(cl + k) = 2;
        o = (k - 1) * LAN;
        for l = 1 to LAN;
          igual1(l) = %bitand(igual1(l) : r(o + l) = gu(o + hond * LAN + l));
          igual2(l) = %bitand(igual2(l) : r(o + l) = gu(o + l));
        endfor;
      endif;
    endfor;
    for l = 1 to LAN;
      if quien(l) = 0;
        iter;
      endif;
      quedan(l) = quedan(l) - 1;
      edad(l) = edad(l) + 1;
      if tope(l) > 0 and quedan(l) > 0 and (igual1(l) = 1 or igual2(l) = 1);
        // el estado se repite: se salta los ciclos enteros que quedan
        q = 1;
        o = hond * LAN;
        if igual1(l) = 0;
          q = edad(l) - marca(l);
          o = 0;
        endif;
        exacto = *on;                   // los contadores enteros se pueden adelantar de golpe
        for k = 1 to hond;
          if sgClase(cl + k) = 1;
            i = (k - 1) * LAN + l;
            exacto = exacto and blAdelanta(r(i) : gu(o + i));
          endif;
        endfor;
        if exacto;
          for k = 1 to hond;
            if sgClase(cl + k) = 1;
              i = (k - 1) * LAN + l;
              r(i) = r(i) + (r(i) - gu(o + i)) * %div(quedan(l) : q);
            endif;
          endfor;
          quedan(l) = %rem(quedan(l) : q);
        endif;
        tope(l) = 0;
      endif;
      if quedan(l) <= 0;
        for k = 1 to hond;
          pX = blCelda(pTab : k : quien(l));
          x(1) = r((k - 1) * LAN + l);
        endfor;
        quien(l) = 0;
        vivos -= 1;
      elseif edad(l) = tope(l);
        for k = 1 to hond;
          gu((k - 1) * LAN + l) = r((k - 1) * LAN + l);
        endfor;
        marca(l) = edad(l);
        tope(l) = tope(l) + %div(tope(l) : 4) + 1;
      endif;
    endfor;
  enddo;
end-proc;
