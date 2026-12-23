**FREE
// Fiuu-Boom: bandas con muchisimas tiras mas finas que un pixel (agujas, pelos), por puntos y en bits.
// Las aristas vienen casi siempre de dos en dos: los dos lados de una tira, uno de subida y otro de
// bajada, seguidos en el camino o con otra en medio (fiEmpareja). Cada pareja cubre, de cada linea de muestreo, los puntos que caen entre las dos, que suelen ser
// ninguno o uno: se marcan en un mapa de bits. Las aristas sin pareja se cruzan ordenadas, linea a linea.
// Las vueltas de un punto son las de las sueltas mas las tiras que lo tapan, todas del mismo signo; si las
// sueltas no dan nunca el signo contrario, es distinto de cero justo donde hay marca o donde lo son las
// sueltas. Si alguna vez lo dan, o hay demasiadas sueltas, se devuelve *off y lo hace raDensa.
// Mapa: por columna de pixeles, FI_LIN numeros de 64 bits, uno por linea de la banda, con sus CELDAS puntos.

dcl-c FI_UNO   65536;            // una celda, en la coma fija de fiTira; en lo demas es PASOX
dcl-c FI_DEPRISA 2e16;           // avance por linea con el que las cuentas de fiTira podrian no caber
dcl-c FI_LIN   256;              // lineas de una banda: FILASB * SUB
dcl-c FI_TOPE  200000;           // cruces de aristas sueltas en una banda
dcl-c FI_TROZO 16384;            // aristas que empareja un hilo de una vez

dcl-s pFiPar   pointer;          // por arista, en int(3): 0 suelta; 1 o 2, su pareja esta a esa distancia, y negativo
dcl-s fiMas    int(20);          // si el lado izquierdo es de bajada; 9, pareja de una de antes
dcl-s fiMenos  int(20);          // cuantas hay de cada signo
dcl-s fiSigno  int(10);          // el de las que se usan
dcl-s fiNum    uns(5) dim(256);  // por linea de la banda: 0, 1, 2...
dcl-s fiDe     uns(5) dim(256);  // cuanto se adelantan sus puntos, en partes de celda
dcl-s fiBit    uns(5) dim(256);  // su bit en la fila

dcl-proc fiPrepara;
  dcl-s i int(10);
  for i = 0 to 255;
    fiNum(i + 1) = i;
    fiDe(i + 1) = %bitand(i : 15) * 4096 + 2048;
    fiBit(i + 1) = %shl(1 : %bitand(i : 15));
  endfor;
end-proc;

// Marca los puntos [q0, q1) de una linea; pB es el primer numero de esa linea
dcl-proc fiMarca;
  dcl-pi *n;
    pB pointer value;
    q0 int(20) value;
    q1 int(20) value;
  end-pi;
  dcl-s b  uns(20) dim(1) based(pB);
  dcl-s u  uns(20) inz(0);
  dcl-s i  int(20);
  dcl-s i1 int(20);
  if q0 >= q1;
    return;
  endif;
  u = %bitnot(u);
  i = %shr(q0 : 6);
  i1 = %shr(q1 - 1 : 6);
  if i = i1;
    b(i * FI_LIN + 1) = %bitor(b(i * FI_LIN + 1) : %shl(%shr(u : 64 - (q1 - q0)) : %bitand(q0 : 63)));
    return;
  endif;
  b(i * FI_LIN + 1) = %bitor(b(i * FI_LIN + 1) : %shl(u : %bitand(q0 : 63)));
  for i = i + 1 to i1 - 1;
    b(i * FI_LIN + 1) = u;
  endfor;
  b(i1 * FI_LIN + 1) = %bitor(b(i1 * FI_LIN + 1) : %shr(u : 63 - %bitand(q1 - 1 : 63)));
end-proc;

// Ordena n enteros
dcl-proc fiOrdena;
  dcl-pi *n;
    pK pointer value;
    n  int(10) value;
  end-pi;
  dcl-s c int(10) dim(1) based(pK);
  dcl-s h int(10) inz(1);
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s x int(10);
  dow h < n and n > 24;
    h = h * 3 + 1;
  enddo;
  if n <= 24;
    h = 4;
  endif;
  dow h > 1;
    h = %div(h : 3);
    for i = h + 1 to n;
      x = c(i);
      j = i;
      dow j > h;
        if c(j - h) <= x;
          leave;
        endif;
        c(j) = c(j - h);
        j -= h;
      enddo;
      c(j) = x;
    endfor;
  enddo;
end-proc;

// Una tira entre las lineas [ka, kb) de la banda: xi y xd, sus lados en la linea 0 (una celda menos), y lo que
// avanzan por linea. pB: el mapa de la banda; fin: puntos por linea.
dcl-proc fiTira;
  dcl-pi *n;
    xi  int(20) value;
    di  int(20) value;
    xd  int(20) value;
    dd  int(20) value;
    ka  int(10) value;
    kb  int(10) value;
    fin int(20) value;
    pB  pointer value;
  end-pi;
  dcl-s b   uns(20) dim(1) based(pB);
  dcl-s v   uns(5) dim(256);
  dcl-s ms  uns(5) dim(16);
  dcl-s pMs pointer;
  dcl-s mg  uns(20) dim(4) based(pMs);
  dcl-s f0  uns(5);
  dcl-s w0  uns(5);
  dcl-s df  uns(5);
  dcl-s dw  uns(5);
  dcl-s t   uns(5);
  dcl-s w   uns(5);
  dcl-s s   uns(5);
  dcl-s m   uns(20);
  dcl-s uno uns(20) inz(1);
  dcl-s x   int(20);
  dcl-s y   int(20);
  dcl-s ya  int(20);
  dcl-s f   int(10);
  dcl-s k   int(10);
  dcl-s l   int(10);
  dcl-s dentro ind;
  // de una celda a cuatro, en dos mitades: sale antes que linea a linea
  x = %max(xd - xi + ka * (dd - di) : xd - xi + (kb - 1) * (dd - di));
  if x >= PASOX - 65536 and x < 4 * PASOX;
    x = %shr(xi + xd : 1);
    y = %shr(di + dd : 1);
    fiTira(xi : di : x : y : ka : kb : fin : pB);
    fiTira(x : y : xd : dd : ka : kb : fin : pB);
    return;
  endif;
  // con menos decimales, exacta en mitad de la banda
  xi = %shr(xi + 128 * di + 512 : 10);
  di = %shr(di + 512 : 10);
  xi -= 128 * di;
  xd = %shr(xd + 128 * dd + 512 : 10);
  dd = %shr(dd + 512 : 10);
  xd -= 128 * dd;
  ya = xd - xi + ka * (dd - di);
  y = xd - xi + (kb - 1) * (dd - di);
  xi += %min(0 : %min(y : ya));  // en la punta de una aguja, el redondeo podria cruzar los lados
  if %max(y : ya) >= FI_UNO;     // de mas de una celda: linea a linea
    for l = ka to kb - 1;
      x = %shr(xi + l * di + fiDe(l + 1) : 16) + 1;
      y = %shr(xd + l * dd + fiDe(l + 1) : 16) + 1;
      fiMarca(pB + l * 8 : %max(x : 0) : %min(y : fin));
    endfor;
    return;
  endif;
  // Hay un punto dentro si la parte fraccionaria del lado derecho es menor que la anchura
  df = dd;
  dw = dd - di;
  f0 = xd;
  w0 = xd - xi;
  for k = 1 to 256;
    t = fiNum(k) * df + fiDe(k) + f0;
    w = fiNum(k) * dw + w0;
    v(k) = %si(t < w : fiBit(k) : 0);
  endfor;
  pMs = %addr(ms);
  for f = 0 to 15;
    s = 0;
    for k = 1 to 16;
      s += v(f * 16 + k);
    endfor;
    ms(f + 1) = s;
  endfor;
  x = xd + ka * dd;
  y = xd + (kb - 1) * dd;
  dentro = %min(x : y) >= 0 and %max(x : y) < (fin - 1) * FI_UNO;
  for f = 0 to 3;
    m = mg(f + 1);
    if ka > f * 64;
      m = %si(ka >= f * 64 + 64 : 0 : %shl(%shr(m : %bitand(ka : 63)) : %bitand(ka : 63)));
    endif;
    if kb < f * 64 + 64;
      m = %si(kb <= f * 64 : 0 : %bitand(m : %shl(uno : %bitand(kb : 63)) - 1));
    endif;
    if dentro;
      dow m <> 0;
        l = f * 64 + %ceros(m);
        m = %bitand(m : m - 1);
        y = %shr(xd + l * dd + fiDe(l + 1) : 16);
        ya = %shr(y : 6) * FI_LIN + l + 1;
        b(ya) = %bitor(b(ya) : %shl(uno : %bitand(y : 63)));
      enddo;
    else;
      dow m <> 0;
        l = f * 64 + %ceros(m);
        m = %bitand(m : m - 1);
        ya = %shr(xd + l * dd + fiDe(l + 1) : 16);
        if ya >= 0 and ya < fin;
          fiMarca(pB + l * 8 : ya : ya + 1);
        endif;
      enddo;
    endif;
  endfor;
end-proc;

dcl-proc fiBorra;              // no ha podido ser: el mapa, a cero
  dcl-pi *n ind;
    pB pointer value;
    n  int(20) value;
  end-pi;
  dcl-s b uns(20) dim(1) based(pB);
  dcl-s i int(20);
  for i = 1 to n;
    b(i) = 0;
  endfor;
  return *off;
end-proc;

// Lo que separa los extremos de dos aristas; si son del mismo sentido, muchisimo
dcl-proc fiLejos;
  dcl-pi *n float(8);
    i int(20) value;
    j int(20) value;
  end-pi;
  dcl-s a float(8) dim(1) based(pAri);
  if a(i * 5 + 5) = a(j * 5 + 5);
    return 1e30;
  endif;
  return %abs(a(j * 5 + 1) - a(i * 5 + 1)) + %abs(a(j * 5 + 2) - a(i * 5 + 2))
         + %abs(a(j * 5 + 3) - a(i * 5 + 3)) + %abs(a(j * 5 + 4) - a(i * 5 + 4));
end-proc;

// Un hilo: por que bandas de la tanda pasa cada arista (de una que no pasa por ninguna, la primera es mayor), y
// cuales van de dos en dos: de distinto sentido, con los extremos juntos para lo largas que son y sin cruzarse
dcl-proc fiEmpareja;
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  dcl-s a   float(8) dim(1) based(pAri);
  dcl-s ban int(5) dim(1) based(pRaBan);
  dcl-s par int(3) dim(1) based(pFiPar);
  dcl-s b   int(20);
  dcl-s i   int(20);
  dcl-s i1  int(20);
  dcl-s j   int(20);
  dcl-s k   int(10);
  dcl-s p   int(10);
  dcl-s f0  float(8);
  dcl-s f1  float(8);
  dcl-s y0  float(8);
  dcl-s y1  float(8);
  dcl-s l   float(8);
  dcl-s c   float(8);
  dcl-s w0  float(8);
  dcl-s w1  float(8);
  dcl-s mas int(20) inz(0);
  dcl-s menos int(20) inz(0);
  f0 = raY0;
  f1 = raY1;
  dow *on;
    b = otraTarea();
    if b < 0;
      leave;
    endif;
    i1 = %min((b + 1) * FI_TROZO : nAri) - 1;
    for i = b * FI_TROZO to i1;
      y0 = a(i * 5 + 2);
      y1 = a(i * 5 + 4);
      if y1 > f0 and y0 < f1;
        ban(i * 2 + 1) = %int((%max(y0 : f0) - f0) / FILASB);
        ban(i * 2 + 2) = %int((%min(y1 : f1) - f0) / FILASB);
      else;
        ban(i * 2 + 1) = 1;
        ban(i * 2 + 2) = 0;
      endif;
    endfor;
    if pFiPar = *null;
      iter;
    endif;
    for i = b * FI_TROZO to i1;
      par(i + 1) = 0;
    endfor;
    for i = b * FI_TROZO to i1 - 1;
      if par(i + 1) <> 0;
        iter;
      endif;
      l = (%abs(a(i * 5 + 3) - a(i * 5 + 1)) + a(i * 5 + 4) - a(i * 5 + 2)) * 0.25;
      for k = 1 to %si(i + 2 <= i1 : 2 : 1);
        j = (i + k) * 5;
        c = fiLejos(i : i + k);
        if c < l and c < 8 and par(i + k + 1) = 0;
          // si a esa le va mucho mejor con otra de despues, esta se queda sola
          if i + k + 1 <= i1 and fiLejos(i + k : %min(i + k + 1 : i1)) < c * 0.5
             or i + k + 2 <= i1 and fiLejos(i + k : %min(i + k + 2 : i1)) < c * 0.5;
            leave;
          endif;
          y0 = %max(a(j + 2) : a(i * 5 + 2));
          y1 = %min(a(j + 4) : a(i * 5 + 4));
          c = (a(j + 3) - a(j + 1)) / (a(j + 4) - a(j + 2));
          l = (a(i * 5 + 3) - a(i * 5 + 1)) / (a(i * 5 + 4) - a(i * 5 + 2));
          w0 = a(j + 1) - a(i * 5 + 1) + (y0 - a(j + 2)) * c - (y0 - a(i * 5 + 2)) * l;
          w1 = a(j + 1) - a(i * 5 + 1) + (y1 - a(j + 2)) * c - (y1 - a(i * 5 + 2)) * l;
          p = %int(a(i * 5 + 5));
          if w0 + w1 < 0;
            p = -p;
            w0 = -w0;
            w1 = -w1;
          endif;
          if y0 < y1 and w0 > -0.0000001 and w1 > -0.0000001;
            par(i + 1) = p * k;
            par(i + k + 1) = 9;
            if p > 0;
              mas += 1;
            else;
              menos += 1;
            endif;
          endif;
          leave;
        endif;
      endfor;
    endfor;
  enddo;
  cierreEcha(%addr(reCierre));
  fiMas += mas;
  fiMenos += menos;
  cierreQuita(%addr(reCierre));
  return *null;
end-proc;

// Lineas [ka, kb) de la banda (desde l0, y no mas de n) que cruza la arista i, y su recta: x en la linea 0, con
// una celda menos, y lo que avanza por linea; todo desde la columna xa.
dcl-proc fiArista;
  dcl-pi *n;
    i   int(20) value;
    l0  int(10) value;
    n   int(10) value;
    xa  int(10) value;
    ka  int(10);
    kb  int(10);
    x   int(20);
    d   int(20);
  end-pi;
  dcl-s a  float(8) dim(1) based(pAri);
  dcl-s y0 float(8);
  dcl-s y1 float(8);
  dcl-s dx float(8);
  dcl-s k  float(8);
  y0 = (a(i * 5 + 2)) * SUB - 0.5 - l0;
  y1 = (a(i * 5 + 4)) * SUB - 0.5 - l0;
  ka = 0;
  if y0 > 0;
    ka = %int(cTecho(%min(y0 : n)));
  endif;
  kb = n;
  if y1 < n;
    kb = %int(cTecho(%max(y1 : 0)));
  endif;
  dx = (a(i * 5 + 3) - a(i * 5 + 1)) / (y1 - y0);
  k = ka;                        // si solo cruza una linea, el avance no importa y podria no caber
  x = (a(i * 5 + 1) - xa + (k - y0) * dx) * 4294967296.0;
  d = %si(kb - ka > 1 : %max(-TOPEDX : %min(TOPEDX : dx)) : 0) * 4294967296.0;
  x = x - PASOX - ka * d;
end-proc;

dcl-proc fiSuelta;               // apunta el trozo [ka, kb) de una arista sin pareja
  dcl-pi *n int(20);
    pE pointer value;
    n  int(20) value;
    ka int(10) value;
    kb int(10) value;
    xi int(20) value;
    d  int(20) value;
    s  int(10) value;
  end-pi;
  dcl-s x  int(20) dim(1) based(pE);
  dcl-s e  int(10) dim(1) based(pE);
  if ka >= kb;
    return n;
  endif;
  x(n * 4 + 1) = xi;
  x(n * 4 + 2) = d;
  e(n * 8 + 5) = ka;
  e(n * 8 + 6) = kb;
  e(n * 8 + 7) = s;
  return n + 1;
end-proc;

// Filas [y0, y1) entre las columnas [xa, xb): la banda ba de la tanda. pE: 32 bytes por arista de las que pasan
// por ella (y 64 mas); pB: FI_LIN * (xb - xa) numeros de 64 bits a cero, que se dejan a cero; pK: sitio para
// FI_TOPE enteros. *off si no se puede asi.
dcl-proc raFina;
  dcl-pi *n ind;
    ba   int(10) value;
    pE   pointer value;
    y0   int(10) value;
    y1   int(10) value;
    xa   int(10) value;
    xb   int(10) value;
    pB   pointer value;
    pK   pointer value;
    pSal pointer value;
    pLim pointer value;
  end-pi;
  dcl-s a    float(8) dim(1) based(pAri);
  dcl-s ban  int(5) dim(1) based(pRaBan);
  dcl-s par  int(3) dim(1) based(pFiPar);
  dcl-s x    int(20) dim(1) based(pE);      // lo suelto: x en la linea 0 y avance; primera linea, final
  dcl-s e    int(10) dim(1) based(pE);      // y sentido
  dcl-s b    uns(20) dim(1) based(pB);
  dcl-s c    int(10) dim(1) based(pK);
  dcl-s pC   pointer;
  dcl-s cob  float(4) dim(1) based(pC);
  dcl-s lims int(10) dim(1) based(pLim);
  dcl-s cu   int(10) dim(258);
  dcl-s nS   int(20) inz(0);
  dcl-s fin  int(20);
  dcl-s i    int(20);
  dcl-s j    int(20);
  dcl-s q    int(20);
  dcl-s x1   int(20);
  dcl-s d1   int(20);
  dcl-s x2   int(20);
  dcl-s d2   int(20);
  dcl-s w1   int(20);
  dcl-s l0   int(10);
  dcl-s nL   int(10);
  dcl-s a1   int(10);
  dcl-s b1   int(10);
  dcl-s a2   int(10);
  dcl-s b2   int(10);
  dcl-s s    int(10);
  dcl-s k    int(10);
  dcl-s l    int(10);
  dcl-s v    int(10);
  dcl-s n    int(20);
  dcl-s signo int(10);           // fiSigno al empezar: otro hilo puede ponerlo a 0 a mitad de esta banda
  signo = fiSigno;
  if signo = 0;
    return *off;
  endif;
  l0 = y0 * SUB;
  nL = (y1 - y0) * SUB;
  fin = (xb - xa) * CELDAS;
  for i = 0 to nAri - 1;
    k = par(i + 1);
    if k = 9;
      iter;
    endif;
    if k = 0;
      if ban(i * 2 + 1) <= ba and ban(i * 2 + 2) >= ba;
        fiArista(i : l0 : nL : xa : a1 : b1 : x1 : d1);
        nS = fiSuelta(pE : nS : a1 : b1 : x1 : d1 : %int(a(i * 5 + 5)));
      endif;
      iter;
    endif;
    j = i + %si(k < 0 : -k : k);
    if %min(ban(i * 2 + 1) : ban(j * 2 + 1)) > ba or %max(ban(i * 2 + 2) : ban(j * 2 + 2)) < ba;
      iter;
    endif;
    fiArista(i : l0 : nL : xa : a1 : b1 : x1 : d1);
    fiArista(j : l0 : nL : xa : a2 : b2 : x2 : d2);
    s = %int(a(i * 5 + 5));
    k = %si(k < 0 : -1 : 1);
    if k <> signo or %max(a1 : a2) >= %min(b1 : b2)
       or %max(%abs(d1) : %abs(d2)) > FI_DEPRISA;
      nS = fiSuelta(pE : nS : a1 : b1 : x1 : d1 : s);
      nS = fiSuelta(pE : nS : a2 : b2 : x2 : d2 : -s);
      iter;
    endif;
    if s = k;                    // el de subida, a la izquierda si el signo es positivo
      fiTira(x1 : d1 : x2 : d2 : %max(a1 : a2) : %min(b1 : b2) : fin : pB);
    else;
      fiTira(x2 : d2 : x1 : d1 : %max(a1 : a2) : %min(b1 : b2) : fin : pB);
    endif;
    // lo que sobresale una de otra, por arriba y por abajo
    if a1 <> a2;
      nS = fiSuelta(pE : nS : a1 : %min(a2 : b1) : x1 : d1 : s);
      nS = fiSuelta(pE : nS : a2 : %min(a1 : b2) : x2 : d2 : -s);
    endif;
    if b1 <> b2;
      nS = fiSuelta(pE : nS : %max(b2 : a1) : b1 : x1 : d1 : s);
      nS = fiSuelta(pE : nS : %max(b1 : a2) : b2 : x2 : d2 : -s);
    endif;
  endfor;
  // cruces sueltos de cada linea: donde caen y su sentido, juntos en un entero
  n = 0;
  for i = 0 to nS - 1;
    n += e(i * 8 + 6) - e(i * 8 + 5);
    if n > FI_TOPE;
      return fiBorra(pB : (xb - xa) * FI_LIN);
    endif;
    for l = e(i * 8 + 5) + 2 to e(i * 8 + 6) + 1;
      cu(l) = cu(l) + 1;
    endfor;
  endfor;
  for l = 2 to 257;              // donde empieza cada linea (la primera, en cu(1))
    cu(l) = cu(l) + cu(l - 1);
  endfor;
  for i = 0 to nS - 1;
    x1 = x(i * 4 + 1);
    d1 = x(i * 4 + 2);
    for l = e(i * 8 + 5) to e(i * 8 + 6) - 1;
      q = %shr(x1 + l * d1 + %shl(fiDe(l + 1) : 10) : BITSC) + 1;
      q = %max(0 : %min(fin : q));
      cu(l + 1) = cu(l + 1) + 1;
      c(cu(l + 1)) = %int(q * 4 + e(i * 8 + 7) + 1);
    endfor;
  endfor;
  j = 0;                         // ahora cu(l + 1) dice donde acaba
  for l = 0 to nL - 1;
    n = cu(l + 1) - j;
    if n > 0;
      fiOrdena(pK + j * 4 : %int(n));
      v = 0;
      for i = 1 to n;
        v += %bitand(c(j + i) : 3) - 1;
        if v <> 0;
          q = %shr(c(j + i) : 2);
          w1 = fin;
          if i < n;
            w1 = %shr(c(j + i + 1) : 2);
          endif;
          if q < w1;
            if v * signo < 0;
              return fiBorra(pB : (xb - xa) * FI_LIN);
            endif;
            fiMarca(pB + l * 8 : q : w1);
          endif;
        endif;
      endfor;
      j = cu(l + 1);
    endif;
  endfor;
  for k = 0 to y1 - y0 - 1;
    pC = pSal + k * ancho * 4;
    j = k * SUB;
    for i = xa + 1 to xb;
      n = 0;
      for l = 1 to SUB;
        n += %bits(b(j + l));
        b(j + l) = 0;
      endfor;
      j += FI_LIN;
      cob(i) = n * 0.0009765625; // 1 / (SUB * CELDAS)
    endfor;
    lims(k * 2 + 1) = xa;
    lims(k * 2 + 2) = xb;
  endfor;
  return *on;
end-proc;
