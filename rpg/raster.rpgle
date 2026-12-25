**FREE
// Fiuu-Boom: rasterizador. Cobertura de un camino con la regla no nula (o par-impar) en SUB lineas
// de muestreo por fila de pixeles:
//   - con pocas aristas, los cortes de cada linea ordenados: exacta a lo largo de la linea;
//   - con muchisimas (agujas mas finas que un pixel), el numero de vueltas en CELDAS puntos por pixel
//     y linea: cada arista suma su sentido en la celda que cruza y se acumula de izquierda a derecha.
//     Si casi todas van por parejas (los dos lados de una tira finisima), sale antes en bits: finas.rpgle.
// Si hay mucho que cruzar, las filas se reparten por bandas entre hilos y luego se pintan en orden.

dcl-c CELDAS   64;               // puntos por pixel en cada linea, a lo denso
dcl-c PASOX    67108864;         // una celda, en la coma fija de lo denso (2^32 por pixel)
dcl-c BITSC    26;
dcl-c FILASB   16;               // filas de pixeles por banda
dcl-c FILASD   2;                // filas de cada pasada, a lo denso
dcl-c RA_POCAS 64;               // hasta cuantas aristas activas van las filas por franjas (raFila)
dcl-c RA_FRANJAS 3;              // y con cuantas franjas, como mucho
dcl-c RA_LETRA 24;               // y hasta cuantas arista a arista (raSencilla)
dcl-c RA_CERCA 64;               // pixeles que se suman de corrido, sin zonas
dcl-c RA_ZONAS 16;
dcl-c RA_SITIO 2304;             // bytes que necesita: 4 listas de RA_POCAS + 1 numeros, y las zonas
dcl-c TOPEDX   2000000000.0;     // tope de avance por linea: solo se pasa de ahi si cruza una sola

dcl-s pMesa    pointer;          // sitio de trabajo del camino sin hilos, que se reaprovecha
dcl-s capMesa  int(20);
dcl-s pMesaD   pointer;          // y ancho + 3 numeros a cero para raFila
dcl-s capMesaD int(10);
dcl-s pTab     pointer;
dcl-s capTab   int(20);

dcl-s raIgual  ind;              // la fila que se pinta tiene la cobertura de la anterior
dcl-s raPar    ind;              // el encargo de los hilos
dcl-s raY0     int(10);
dcl-s raY1     int(10);
dcl-s pRaCob   pointer;          // cobertura de cada fila de la tanda, y su tramo distinto de cero
dcl-s pRaLim   pointer;
dcl-s raMal    ind;
dcl-s pRaBan   pointer;          // primera y ultima banda de cada arista, en int(5)
dcl-s pRaOrd   pointer;          // en que orden se hacen las bandas, en int(10), o *null: como van

// ------------------------------------------------------------------ reparto entre hilos
dcl-s reCierre int(20) dim(16);
dcl-s reSig    int(20);
dcl-s reTope   int(20);

// Siguiente tarea (desde 0), o -1 si ya no quedan
dcl-proc otraTarea;
  dcl-pi *n int(20);
  end-pi;
  dcl-s r int(20) inz(-1);
  cierreEcha(%addr(reCierre));
  if reSig < reTope;
    r = reSig;
    reSig += 1;
  endif;
  cierreQuita(%addr(reCierre));
  return r;
end-proc;

// Lanza hilos que piden tareas con otraTarea hasta acabar con las n. Si reSig < reTope al volver, no se
// pudo crear ninguno y las tiene que hacer quien llama.
dcl-proc reparte;
  dcl-pi *n;
    proc pointer value;
    n    int(20) value;
  end-pi;
  dcl-s ids int(20) dim(MAXHILOS);
  dcl-s hay int(10) inz(0);
  dcl-s i   int(10);
  dcl-s h   int(10);
  reSig = 0;
  reTope = n;
  cierreInicia(%addr(reCierre) : *null);
  h = %max(1 : %min(numHilos : MAXHILOS));
  if h > n;
    h = %int(n);
  endif;
  if cuadrillaToma(proc : *null : h - 1);      // los hilos que ya hay, y este
    haceObra(*null);
    cuadrillaDeja();
    return;
  endif;
  for i = 1 to h;
    if hiloCrear(%addr(ids(i)) : proc : *null) <> 0;
      leave;
    endif;
    hay += 1;
  endfor;
  for i = 1 to hay;
    hiloEsperar(ids(i) : *null);
  endfor;
end-proc;

// ------------------------------------------------------------------ una banda de filas
// Tabla de aristas de una banda, 32 bytes cada una: x en su primera linea y avance por linea, en
// float(8); primera linea, linea final, sentido y siguiente de la lista, en int(10).

// Pasa a la tabla las aristas que cruzan alguna linea de [l0, l1). Devuelve cuantas. Con hilos, banda
// es la que toca y solo se miran las que pRaBan dice que pasan por ella; sin hilos, -1.
dcl-proc raTabla;
  dcl-pi *n int(20);
    banda int(10) value;
    pT pointer value;
    l0 int(10) value;
    l1 int(10) value;
    xd float(8) value;           // lo que empieza y acaba mas a la derecha no cuenta
  end-pi;
  dcl-s a  float(8) dim(1) based(pAri);
  dcl-s t  float(8) dim(1) based(pT);
  dcl-s e  int(10) dim(1) based(pT);
  dcl-s n  int(20) inz(0);
  dcl-s i  int(20);
  dcl-s ban int(5) dim(1) based(pRaBan);
  dcl-s y0 float(8);
  dcl-s y1 float(8);
  dcl-s ya float(8);
  dcl-s yb float(8);
  dcl-s dx float(8);
  dcl-s k0 float(8);
  dcl-s k1 float(8);
  ya = (l0 + 0.5) * INVSUB;      // primera y ultima linea de la banda
  yb = (l1 - 0.5) * INVSUB;
  for i = 0 to nAri - 1;
    if banda >= 0;
      if ban(i * 2 + 1) > banda or ban(i * 2 + 2) < banda;
        iter;
      endif;
    endif;
    y0 = a(i * 5 + 2);
    y1 = a(i * 5 + 4);
    if y0 <= yb and y1 > ya and (a(i * 5 + 1) < xd or a(i * 5 + 3) < xd);
      k0 = l0;
      if y0 > ya;
        k0 = cTecho(y0 * SUB - 0.5);
      endif;
      k1 = l1;
      if y1 <= yb;
        k1 = cTecho(y1 * SUB - 0.5);
      endif;
      if k0 < k1;
        dx = (a(i * 5 + 3) - a(i * 5 + 1)) / (y1 - y0);
        t(n * 4 + 1) = a(i * 5 + 1) + ((k0 + 0.5) * INVSUB - y0) * dx;
        t(n * 4 + 2) = %max(-TOPEDX : %min(TOPEDX : dx * INVSUB));
        e(n * 8 + 5) = %int(k0);
        e(n * 8 + 6) = %int(k1);
        e(n * 8 + 7) = %int(a(i * 5 + 5));
        n += 1;
      endif;
    endif;
  endfor;
  return n;
end-proc;

// Ordena n cortes (x, y su sentido aparte). casi: vienen casi ordenados
dcl-proc raOrdena;
  dcl-pi *n;
    pX pointer value;
    pS pointer value;
    n  int(10) value;
    casi ind value;
  end-pi;
  dcl-s c float(8) dim(1) based(pX);
  dcl-s d int(10) dim(1) based(pS);
  dcl-s h int(10) inz(1);
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s x float(8);
  dcl-s s int(10);
  dow h < n and n > 24 and not casi;
    h = h * 3 + 1;
  enddo;
  if n <= 24 or casi;
    h = 4;
  endif;
  dow h > 1;
    h = %div(h : 3);
    for i = h + 1 to n;
      x = c(i);
      s = d(i);
      j = i;
      dow j > h;
        if c(j - h) <= x;
          leave;
        endif;
        c(j) = c(j - h);
        d(j) = d(j - h);
        j -= h;
      enddo;
      c(j) = x;
      d(j) = s;
    endfor;
  enddo;
end-proc;

// Suma a la cobertura el tramo [a, b) de una linea, con ese peso. Si hay pDif, lo de dentro de un tramo
// largo no se suma ahora: se apunta donde empieza y donde acaba (en lineas), y lo hace raJunta al final.
dcl-proc raTramo;
  dcl-pi *n;
    pC   pointer value;
    a    float(8) value;
    b    float(8) value;
    peso float(8) value;
    pL   pointer value;          // limites de lo que no es cero en la fila, y si hay algo en pDif
    pDif pointer value;
  end-pi;
  dcl-s lim int(10) dim(3) based(pL);
  dcl-s c  float(4) dim(1) based(pC);
  dcl-s dif int(10) dim(1) based(pDif);
  dcl-s w  float(4);
  dcl-s ia int(10);
  dcl-s ib int(10);
  dcl-s i  int(10);
  a = %max(a : 0);
  b = %min(b : ancho);
  if not (b > a);
    return;
  endif;
  ia = %int(a);
  ib = %int(b);
  lim(1) = %min(lim(1) : ia);
  lim(2) = %max(lim(2) : %min(ib + 1 : ancho));
  if ia = ib;
    c(ia + 1) = c(ia + 1) + (b - a) * peso;
    return;
  endif;
  c(ia + 1) = c(ia + 1) + (ia + 1 - a) * peso;
  if pDif <> *null and ib - ia > 24;
    dif(ia + 2) = dif(ia + 2) + 1;
    dif(ib + 1) = dif(ib + 1) - 1;
    lim(3) = 1;
  else;
    w = peso;
    for i = ia + 2 to ib;
      c(i) = c(i) + w;
    endfor;
  endif;
  if ib < ancho;
    c(ib + 1) = c(ib + 1) + (b - ib) * peso;
  endif;
end-proc;

// Pasa a la cobertura lo apuntado en pDif, que queda a cero
dcl-proc raJunta;
  dcl-pi *n;
    pC   pointer value;
    pDif pointer value;
    a    int(10) value;
    b    int(10) value;
  end-pi;
  dcl-s c   float(4) dim(1) based(pC);
  dcl-s dif int(10) dim(1) based(pDif);
  dcl-s i   int(10);
  dcl-s n   int(10) inz(0);
  dcl-s w   float(4);
  for i = a + 1 to b;
    n += dif(i);
    dif(i) = 0;
    w = n;
    c(i) = c(i) + w * INVSUB;
  endfor;
  dif(b + 1) = 0;
end-proc;

// Los tramos de dentro de una linea con sus n cortes ya ordenados
dcl-proc raVueltas;
  dcl-pi *n;
    pX   pointer value;
    pS   pointer value;
    n    int(10) value;
    parImpar ind value;
    pC   pointer value;
    peso float(8) value;
    pL   pointer value;          // limites de lo que no es cero en la fila, y si hay algo en pDif
    pDif pointer value;
  end-pi;
  dcl-s lim int(10) dim(3) based(pL);
  dcl-s c  float(8) dim(1) based(pX);
  dcl-s d  int(10) dim(1) based(pS);
  dcl-s i  int(10);
  dcl-s v  int(10) inz(0);
  dcl-s m  int(10) inz(-1);
  dcl-s x0 float(8);
  dcl-s dentro ind inz(*off);
  if parImpar;
    m = 1;
  endif;
  for i = 1 to n;
    v += d(i);
    if (%bitand(v : m) <> 0) <> dentro;
      if dentro;
        raTramo(pC : x0 : c(i) : peso : pL : pDif);
      endif;
      dentro = not dentro;
      x0 = c(i);
    endif;
  endfor;
  if dentro;                      // se cierra a la derecha de lo que se ve
    raTramo(pC : x0 : ancho : peso : pL : pDif);
  endif;
end-proc;

// Lo que tapa, en n lineas seguidas, todo lo que queda a la derecha de una arista (sg: 1, sumarlo; -1, quitarlo). En
// pD, cada pixel lleva lo que cambia respecto al de su izquierda. Las zonas tocadas, en pZ: cuantas son y, de cada
// una, el primer pixel y el ultimo.
dcl-proc raLado;
  dcl-pi *n;
    pD pointer value;
    pZ pointer value;
    x  float(8) value;
    dx float(8) value;
    n  int(10) value;
    sg float(8) value;
  end-pi;
  dcl-s d float(8) dim(1) based(pD);
  dcl-s z int(10) dim(1) based(pZ);
  dcl-s y float(8);
  dcl-s u float(8);
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s k int(10);
  dcl-s p int(10);
  y = x + (n - 1) * dx;
  i = %int(%max(0 : %min(ancho : %min(x : y))));
  j = %int(%max(0 : %min(ancho : %max(x : y))));
  if i = j and x >= 0 and y >= 0 and x <= ancho and y <= ancho;   // en un solo pixel: todas las lineas de una vez
    u = (i + 1) * n - (n * x + dx * %shr(n * (n - 1) : 1));
    d(i + 1) = d(i + 1) + u * sg;
    d(i + 2) = d(i + 2) + (n - u) * sg;
  else;
    for k = 0 to n - 1;
      y = %max(0 : %min(ancho : x + k * dx));
      p = %int(y);
      u = p + 1 - y;
      d(p + 1) = d(p + 1) + u * sg;
      d(p + 2) = d(p + 2) + (1 - u) * sg;
    endfor;
  endif;
  j += 1;
  k = z(1);
  for p = 1 to k;
    if i <= z(p * 2 + 1) + 1 and j >= z(p * 2) - 1;
      z(p * 2) = %min(z(p * 2) : i);
      z(p * 2 + 1) = %max(z(p * 2 + 1) : j);
      return;
    endif;
  endfor;
  if k = RA_ZONAS;               // no caben: se estira la primera
    z(2) = %min(z(2) : i);
    z(3) = %max(z(3) : j);
    return;
  endif;
  z(1) = k + 1;
  z(k * 2 + 2) = i;
  z(k * 2 + 3) = j;
end-proc;

// Los lados de n aristas ya ordenadas, durante nL lineas: donde se pasa de fuera a dentro y al reves
dcl-proc raFranja;
  dcl-pi *n;
    pXs pointer value;
    pDx pointer value;
    pSg pointer value;
    n   int(10) value;
    nL  int(10) value;
    m   int(10) value;           // 1 si es par-impar, y si no, -1
    pD  pointer value;
    pZ  pointer value;
  end-pi;
  dcl-s xs float(8) dim(1) based(pXs);
  dcl-s dx float(8) dim(1) based(pDx);
  dcl-s sg int(20) dim(1) based(pSg);
  dcl-s i  int(10);
  dcl-s v  int(10) inz(0);
  dcl-s dentro ind inz(*off);
  for i = 1 to n;
    v += sg(i);
    if (%bitand(v : m) <> 0) <> dentro;
      dentro = not dentro;
      raLado(pD : pZ : xs(i) : dx(i) : nL : %si(dentro : 1 : -1));
    endif;
  endfor;
  if dentro;                     // se cierra a la derecha de lo que se ve
    raLado(pD : pZ : ancho : 0 : nL : -1);
  endif;
end-proc;

// De los cambios que ha dejado raLado a la cobertura de la fila y sus limites. pD queda a cero.
dcl-proc raCubre;
  dcl-pi *n;
    pD pointer value;
    pZ pointer value;
    pC pointer value;
    pL pointer value;
  end-pi;
  dcl-s c   float(4) dim(1) based(pC);
  dcl-s lim int(10) dim(3) based(pL);
  dcl-s d   float(8) dim(1) based(pD);
  dcl-s z   int(10) dim(1) based(pZ);
  dcl-s i   int(10);
  dcl-s k   int(10);
  dcl-s h   int(10);
  dcl-s p   int(10);
  dcl-s q   int(10);
  dcl-s v   float(8) inz(0);
  dcl-s w   float(4);
  // pixel a pixel en las zonas tocadas, y de un tiron entre una y otra
  for i = 2 to z(1);
    p = z(i * 2);
    q = z(i * 2 + 1);
    k = i;
    dow k > 1;
      if z(k * 2 - 2) <= p;
        leave;
      endif;
      z(k * 2) = z(k * 2 - 2);
      z(k * 2 + 1) = z(k * 2 - 1);
      k -= 1;
    enddo;
    z(k * 2) = p;
    z(k * 2 + 1) = q;
  endfor;
  lim(1) = ancho;
  lim(2) = 0;
  if z(1) > 0;
    lim(1) = z(2);
    p = z(2);                    // siguiente pixel
    for h = 1 to z(1);
      if v > 0.000001;
        w = v * INVSUB;
        for i = p + 1 to z(h * 2);
          c(i) = w;
        endfor;
      endif;
      for i = %max(p : z(h * 2)) + 1 to z(h * 2 + 1) + 1;
        v += d(i);
        d(i) = 0;
        if i <= ancho;
          c(i) = v * INVSUB;
        endif;
      endfor;
      p = %max(p : z(h * 2 + 1) + 1);
    endfor;
    lim(2) = %min(p : ancho);
    if lim(1) >= lim(2);
      lim(1) = ancho;
      lim(2) = 0;
    endif;
  endif;
end-proc;

// Lo mismo que raFila, arista a arista, para letras y dibujos corrientes: si las aristas que coinciden en alguna linea no
// se cruzan, se sabe en que lineas entra cada una en lo relleno o sale de ello, y lo que tapa la fila es la suma de lo
// que queda a la derecha de cada una, solo en esas lineas. Devuelve -1, sin haber hecho nada, si se cruzan, si alguna
// entra en unas lineas y sale en otras, si no van seguidas o si hay mas de tres vueltas.
dcl-proc raSencilla;
  dcl-pi *n int(10);
    pT   pointer value;
    pAc  pointer value;
    nAct int(20) value;          // RA_LETRA como mucho
    l    int(10) value;
    parImpar ind value;
    pC   pointer value;
    pL   pointer value;
    pD   pointer value;
    pW   pointer value;
  end-pi;
  dcl-s t   float(8) dim(1) based(pT);
  dcl-s e   int(10) dim(1) based(pT);
  dcl-s act int(10) dim(1) based(pAc);
  dcl-s c   float(4) dim(1) based(pC);
  dcl-s lim int(10) dim(3) based(pL);
  dcl-s d   float(8) dim(1) based(pD);
  dcl-s x   float(8) dim(1) based(pW);     // 8 numeros por arista, en orden: x en su primera linea y en la ultima, avance
  dcl-s n   int(10) dim(1) based(pW);      // y la suma de las dos x; y en int(10): primera linea, final, sentido y si entra
  dcl-s pZ  pointer;
  dcl-s z   int(10) dim(1) based(pZ);
  dcl-s recta ind inz(*on);
  dcl-s v   int(10) dim(8);      // en bits, lineas con 1, 2 y 3 vueltas o mas; y desde el quinto, negativas
  dcl-s o   int(10);
  dcl-s r   int(10);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s k   int(10);
  dcl-s h   int(10);
  dcl-s m   int(10);
  dcl-s ka  int(10);
  dcl-s kb  int(10);
  dcl-s x0  float(8);
  dcl-s x1  float(8);
  dcl-s dx  float(8);
  dcl-s y   float(8);
  dcl-s u   float(8);
  dcl-s sg  float(8);
  dcl-s w   float(4);
  dcl-s mn  float(8) inz(1e30);
  dcl-s mx  float(8) inz(-1e30);
  for i = 1 to nAct;
    j = act(i);
    ka = %max(e(j * 8 + 5) - l : 0);
    kb = %min(e(j * 8 + 6) - l : SUB);
    x0 = t(j * 4 + 1);
    dx = t(j * 4 + 2);
    x1 = x0 + (kb - ka - 1) * dx;
    recta = recta and ka = 0 and kb = SUB and dx = 0;
    mn = %min(mn : %min(x0 : x1));
    y = x0 + x1;
    k = (i - 1) * 8;
    dow k > 0;
      if x(k - 4) <= y;
        leave;
      endif;
      copia(pW + k * 8 : pW + k * 8 - 64 : 64);
      k -= 8;
    enddo;
    x(k + 1) = x0;
    x(k + 2) = x1;
    x(k + 3) = dx;
    x(k + 4) = y;
    n(k * 2 + 9) = ka;
    n(k * 2 + 10) = kb;
    n(k * 2 + 11) = e(j * 8 + 7);
    n(k * 2 + 13) = j;
  endfor;
  for i = 0 to nAct - 1;
    k = i * 8;
    ka = n(k * 2 + 9);
    kb = n(k * 2 + 10);
    if %min(x(k + 1) : x(k + 2)) < mx;               // puede cruzarse con alguna de las de antes
      for j = 0 to i - 1;
        h = %max(ka : n(j * 16 + 9));
        m = %min(kb : n(j * 16 + 10)) - 1;
        if h <= m;
          if x(k + 1) + (h - ka) * x(k + 3) < x(j * 8 + 1) + (h - n(j * 16 + 9)) * x(j * 8 + 3)
             or x(k + 1) + (m - ka) * x(k + 3) < x(j * 8 + 1) + (m - n(j * 16 + 9)) * x(j * 8 + 3);
            return -1;
          endif;
        endif;
      endfor;
    endif;
    mx = %max(mx : %max(x(k + 1) : x(k + 2)));
    m = %shl(1 : kb) - %shl(1 : ka);
    o = %si(n(k * 2 + 11) > 0 : 0 : 4);              // sus vueltas, y las contrarias
    r = 4 - o;
    if parImpar;
      h = %bitand(v(1) : m);
      if h <> 0 and h <> m;
        return -1;
      endif;
      n(k * 2 + 12) = %si(h = 0 : 1 : 0);
      v(1) = %bitxor(v(1) : m);
      h = m;
    elseif %bitand(v(r + 1) : m) = 0;                // da una vuelta mas: entra donde no habia ninguna
      if %bitand(v(o + 3) : m) <> 0;
        return -1;
      endif;
      h = m - %bitand(v(o + 1) : m);
      v(o + 3) = %bitor(v(o + 3) : %bitand(v(o + 2) : m));
      v(o + 2) = %bitor(v(o + 2) : %bitand(v(o + 1) : m));
      v(o + 1) = %bitor(v(o + 1) : m);
      n(k * 2 + 12) = 1;
    else;                                            // una menos de las contrarias: sale donde solo habia una
      if %bitand(v(r + 1) : m) <> m;
        return -1;
      endif;
      h = m - %bitand(v(r + 2) : m);
      v(r + 1) = v(r + 1) - h;
      v(r + 2) = v(r + 2) - %bitand(v(r + 2) : m) + %bitand(v(r + 3) : m);
      v(r + 3) = v(r + 3) - %bitand(v(r + 3) : m);
      n(k * 2 + 12) = 0;
    endif;
    n(k * 2 + 14) = ka;                              // las lineas en las que cuenta
    n(k * 2 + 15) = ka;
    if h = m;
      n(k * 2 + 15) = kb;
    elseif h <> 0;
      ka = %ceros(h);
      if %bitand(h : h + %shl(1 : ka)) <> 0;
        return -1;
      endif;
      n(k * 2 + 14) = ka;
      n(k * 2 + 15) = ka + %bits(h);
    endif;
  endfor;
  for i = 1 to nAct;                                 // para la fila siguiente, ya casi en orden
    k = i * 8 - 8;
    j = n(k * 2 + 13);
    act(i) = j;
    t(j * 4 + 1) = x(k + 2) + x(k + 3);
  endfor;
  m = %bitor(v(1) : v(5));                           // lineas a las que les falta cerrar, a la derecha de lo que se ve
  if m <> 0 or mn < 0 or mx >= ancho or mx - mn > RA_CERCA;
    pZ = pW + (RA_POCAS + 1) * 32;
    z(1) = 0;
    for i = 0 to nAct - 1;
      if n(i * 16 + 15) > n(i * 16 + 14);
        raLado(pD : pZ : x(i * 8 + 1) + (n(i * 16 + 14) - n(i * 16 + 9)) * x(i * 8 + 3) : x(i * 8 + 3) :
               n(i * 16 + 15) - n(i * 16 + 14) : n(i * 16 + 12) * 2 - 1);
      endif;
    endfor;
    if m <> 0;
      raLado(pD : pZ : ancho : 0 : %bits(m) : -1);
    endif;
    raCubre(pD : pZ : pC : pL);
    return %si(recta : 1 : 0);
  endif;
  for i = 0 to nAct - 1;                             // como raLado, sin salirse de la fila ni apuntar zonas
    dx = x(i * 8 + 3);
    m = n(i * 16 + 15) - n(i * 16 + 14);
    if m = 0;
      iter;
    endif;
    x0 = x(i * 8 + 1) + (n(i * 16 + 14) - n(i * 16 + 9)) * dx;
    x1 = x0 + (m - 1) * dx;
    sg = (n(i * 16 + 12) * 2 - 1) * INVSUB;
    k = %int(x0);
    if k = %int(x1);
      u = (k + 1) * m - (x0 + x1) * 0.5 * m;
      d(k + 1) = d(k + 1) + u * sg;
      d(k + 2) = d(k + 2) + (m - u) * sg;
    else;
      for h = 0 to m - 1;
        y = x0 + h * dx;
        k = %int(y);
        u = (k + 1 - y) * sg;
        d(k + 1) = d(k + 1) + u;
        d(k + 2) = d(k + 2) + (sg - u);
      endfor;
    endif;
  endfor;
  y = 0;
  ka = %int(mn);
  kb = %int(mx) + 1;
  for i = ka + 1 to kb;
    y += d(i);
    d(i) = 0;
    w = y;
    c(i) = w;
  endfor;
  d(kb + 1) = 0;
  lim(1) = ka;
  lim(2) = kb;
  return %si(recta : 1 : 0);
end-proc;

// La cobertura de una fila que cruzan pocas aristas, en pC (que esta a cero), y sus limites en pL. La fila se parte en
// franjas de lineas donde las aristas son las mismas; si en una no se cruzan, el orden y las vueltas valen para todas
// sus lineas. l: su primera linea. pD: ancho + 3 numeros a cero, que se dejan a cero; pW: RA_SITIO bytes.
// Devuelve 1 si todas las aristas son verticales y cruzan la fila entera; 0 si no; y -1, sin hacer nada, si hay
// demasiadas franjas (letras y curvas) y sale mejor ir linea a linea.
dcl-proc raFila;
  dcl-pi *n int(10);
    pT   pointer value;
    pAc  pointer value;
    nAct int(20) value;
    l    int(10) value;
    parImpar ind value;
    pC   pointer value;
    pL   pointer value;
    pD   pointer value;
    pW   pointer value;
  end-pi;
  dcl-s t   float(8) dim(1) based(pT);
  dcl-s e   int(10) dim(1) based(pT);
  dcl-s act int(10) dim(1) based(pAc);
  dcl-s xs  float(8) dim(1) based(pW);     // de cada arista de la franja: x en su primera linea, en la ultima,
  dcl-s pY  pointer;                       // avance y sentido
  dcl-s ys  float(8) dim(1) based(pY);
  dcl-s pX1 pointer;
  dcl-s dxs float(8) dim(1) based(pX1);
  dcl-s pS  pointer;
  dcl-s sg  int(20) dim(1) based(pS);
  dcl-s pZ  pointer;
  dcl-s z   int(10) dim(1) based(pZ);
  dcl-s recta ind inz(*on);
  dcl-s cruza ind;
  dcl-s cor int(10) inz(0);      // en que lineas empieza o acaba alguna, en bits
  dcl-s m   int(10) inz(-1);
  dcl-s n   int(10);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s k   int(10);
  dcl-s h   int(10);
  dcl-s p   int(10);
  dcl-s q   int(10);
  dcl-s ka  int(10);
  dcl-s kb  int(10);
  dcl-s x   float(8);
  dcl-s y   float(8);
  dcl-s dx  float(8);
  dcl-s s   int(20);
  pY = pW + (RA_POCAS + 1) * 8;
  pX1 = pY + (RA_POCAS + 1) * 8;
  pS = pX1 + (RA_POCAS + 1) * 8;
  pZ = pS + (RA_POCAS + 1) * 8;
  z(1) = 0;
  if parImpar;
    m = 1;
  endif;
  for i = 1 to nAct;
    j = act(i);
    ka = %max(e(j * 8 + 5) - l : 0);
    kb = %min(e(j * 8 + 6) - l : SUB);
    cor = %bitor(cor : %bitor(%shl(1 : ka) : %shl(1 : kb)));
    recta = recta and ka = 0 and kb = SUB and t(j * 4 + 2) = 0;
  endfor;
  if %bits(%bitand(cor : 65535)) > RA_FRANJAS;
    return -1;
  endif;
  p = 0;
  dow p < SUB;
    q = %shr(%bitor(cor : 65536) : p + 1);           // hasta la siguiente en la que cambia alguna
    q = p + 1 + %ceros(q);
    n = 0;
    cruza = *off;
    for i = 1 to nAct;
      j = act(i);
      ka = %max(e(j * 8 + 5) - l : 0);
      if ka <= p and e(j * 8 + 6) - l >= q;
        dx = t(j * 4 + 2);
        x = t(j * 4 + 1) + (p - ka) * dx;
        y = x + (q - p - 1) * dx;
        k = n;                                      // por donde pasan a mitad de la franja
        dow k > 0;
          if xs(k) + ys(k) <= x + y;
            leave;
          endif;
          xs(k + 1) = xs(k);
          ys(k + 1) = ys(k);
          dxs(k + 1) = dxs(k);
          sg(k + 1) = sg(k);
          k -= 1;
        enddo;
        xs(k + 1) = x;
        ys(k + 1) = y;
        dxs(k + 1) = dx;
        sg(k + 1) = e(j * 8 + 7);
        n += 1;
      endif;
    endfor;
    for i = 2 to n;
      cruza = cruza or xs(i) < xs(i - 1) or ys(i) < ys(i - 1);
    endfor;
    if not cruza;
      raFranja(pW : pX1 : pS : n : q - p : m : pD : pZ);
    else;
      for h = p to q - 1;                            // linea a linea, ordenando otra vez
        for i = 2 to n;
          x = xs(i);
          dx = dxs(i);
          s = sg(i);
          k = i;
          dow k > 1;
            if xs(k - 1) <= x;
              leave;
            endif;
            xs(k) = xs(k - 1);
            dxs(k) = dxs(k - 1);
            sg(k) = sg(k - 1);
            k -= 1;
          enddo;
          xs(k) = x;
          dxs(k) = dx;
          sg(k) = s;
        endfor;
        raFranja(pW : pX1 : pS : n : 1 : m : pD : pZ);
        for i = 1 to n;
          xs(i) = xs(i) + dxs(i);
        endfor;
      endfor;
    endif;
    p = q;
  enddo;
  for i = 1 to nAct;                                 // para la fila siguiente
    j = act(i);
    ka = %max(e(j * 8 + 5) - l : 0);
    kb = %min(e(j * 8 + 6) - l : SUB);
    t(j * 4 + 1) = t(j * 4 + 1) + (kb - ka) * t(j * 4 + 2);
  endfor;
  raCubre(pD : pZ : pC : pL);
  return %si(recta : 1 : 0);
end-proc;

// Filas [y0, y1) con los cortes ordenados. Cada fila va a pSal (una tras otra, con sus limites en pLim)
// o, si es *null, se compone en pCob y se pinta (accion 1) o recorta (accion 2) ya.
// La mesa: sitio para raFila, cabeza de lista por fila, lo apuntado para raJunta, aristas activas y, por linea, x y
// sentido de cada corte. pD: lo que pide raFila.
dcl-proc raExacta;
  dcl-pi *n;
    pT       pointer value;
    nT       int(20) value;
    y0       int(10) value;
    y1       int(10) value;
    parImpar ind value;
    pM       pointer value;
    pD       pointer value;
    pSal     pointer value;
    pLim     pointer value;
    accion   int(10) value;
  end-pi;
  dcl-s t    float(8) dim(1) based(pT);
  dcl-s e    int(10) dim(1) based(pT);
  dcl-s pCab pointer;
  dcl-s cab  int(10) dim(1) based(pCab);
  dcl-s pDif pointer;
  dcl-s dif  int(10) dim(1) based(pDif);
  dcl-s difLista ind inz(*off);
  dcl-s pAc  pointer;
  dcl-s act  int(10) dim(1) based(pAc);
  dcl-s pX   pointer;
  dcl-s cx   float(8) dim(1) based(pX);
  dcl-s pS   pointer;
  dcl-s cs   int(10) dim(1) based(pS);
  dcl-s pC   pointer;
  dcl-s cob  float(4) dim(1) based(pC);
  dcl-s lims int(10) dim(1) based(pLim);
  dcl-s cnt  int(10) dim(SUB);
  dcl-s lim  int(10) dim(3);
  dcl-s orden ind;                // las activas van por su x al empezar la fila
  dcl-s nAct int(20) inz(0);
  dcl-s i    int(20);
  dcl-s j    int(20);
  dcl-s y    int(10);
  dcl-s l    int(10);
  dcl-s k    int(10);
  dcl-s ka   int(10);
  dcl-s kb   int(10);
  dcl-s c    int(10);
  dcl-s x    float(8);
  dcl-s dx   float(8);
  dcl-s recta ind;                // todas las activas son verticales y cruzan la fila entera
  dcl-s misma ind inz(*off);      // y son las de la fila anterior: vale su cobertura
  dcl-s repite ind;
  dcl-s torpes int(10) inz(0);    // si raSencilla falla mucho, se deja de probar
  dcl-s filas int(20);
  filas = y1 - y0;
  pCab = pM + RA_SITIO;
  pDif = pCab + filas * 4;
  pAc = pDif + (ancho + 2) * 4;
  pX = pCab + %shr((filas + ancho + 2 + nT) * 4 + 7 : 3) * 8;
  pS = pX + nT * SUB * 8;
  for i = 1 to filas;
    cab(i) = -1;
  endfor;
  for i = nT - 1 downto 0;
    k = %shr(e(i * 8 + 5) : 4) - y0 + 1;
    e(i * 8 + 8) = cab(k);
    cab(k) = %int(i);
  endfor;
  pC = pCob;
  lim(1) = ancho;
  lim(2) = 0;
  for y = y0 to y1 - 1;
    l = y * SUB;
    if cab(y - y0 + 1) >= 0;
      misma = *off;
      i = cab(y - y0 + 1);
      dow i >= 0;
        nAct += 1;
        act(nAct) = %int(i);
        i = e(i * 8 + 8);
      enddo;
    endif;
    repite = misma;
    if not misma or pSal <> *null;
      if pSal <> *null;
        pC = pSal + (y - y0) * ancho * 4;
      else;
        for k = lim(1) + 1 to lim(2);
          cob(k) = 0;
        endfor;
      endif;
      lim(1) = ancho;
      lim(2) = 0;
      lim(3) = 0;
      k = 0;
      if nAct > 0;
        k = -1;
        if nAct <= RA_LETRA and torpes < 8;
          k = raSencilla(pT : pAc : nAct : l : parImpar : pC : %addr(lim) : pD : pM);
          torpes += %si(k < 0 : 2 : %si(torpes > 0 : -1 : 0));
        endif;
        if k < 0 and nAct <= RA_POCAS;
          k = raFila(pT : pAc : nAct : l : parImpar : pC : %addr(lim) : pD : pM);
        endif;
        recta = k = 1;
      endif;
      if k < 0;
        orden = nAct > 2 and nAct <= 512;
        if orden;                 // casi siempre ya lo estan de la fila anterior
          for i = 2 to nAct;
            c = act(i);
            x = t(c * 4 + 1);
            j = i;
            dow j > 1;
              if t(act(j - 1) * 4 + 1) <= x;
                leave;
              endif;
              act(j) = act(j - 1);
              j -= 1;
            enddo;
            act(j) = c;
          endfor;
        endif;
        for k = 1 to SUB;
          cnt(k) = 0;
        endfor;
        if not difLista;
          difLista = *on;
          for k = 1 to ancho + 2;
            dif(k) = 0;
          endfor;
        endif;
        for i = 1 to nAct;
          j = act(i);
          ka = %max(e(j * 8 + 5) - l : 0);
          kb = %min(e(j * 8 + 6) - l : SUB);
          x = t(j * 4 + 1);
          dx = t(j * 4 + 2);
          for k = ka to kb - 1;
            c = cnt(k + 1);
            cx(k * nT + c + 1) = x;
            cs(k * nT + c + 1) = e(j * 8 + 7);
            cnt(k + 1) = c + 1;
            x += dx;
          endfor;
          t(j * 4 + 1) = x;
        endfor;
        for k = 0 to SUB - 1;
          if cnt(k + 1) > 0;
            if cnt(k + 1) <> 2;
              raOrdena(pX + k * nT * 8 : pS + k * nT * 4 : cnt(k + 1) : orden);
            elseif cx(k * nT + 1) > cx(k * nT + 2);
              x = cx(k * nT + 1);
              cx(k * nT + 1) = cx(k * nT + 2);
              cx(k * nT + 2) = x;
              c = cs(k * nT + 1);
              cs(k * nT + 1) = cs(k * nT + 2);
              cs(k * nT + 2) = c;
            endif;
            raVueltas(pX + k * nT * 8 : pS + k * nT * 4 : cnt(k + 1) : parImpar : pC : INVSUB : %addr(lim) : pDif);
          endif;
        endfor;
        if lim(3) <> 0;
          raJunta(pC : pDif : lim(1) : lim(2));
        endif;
      endif;
      misma = recta or nAct = 0;
    endif;
    if pSal <> *null;
      lims((y - y0) * 2 + 1) = lim(1);
      lims((y - y0) * 2 + 2) = lim(2);
    else;
      cobA = lim(1);
      cobB = lim(2);
      if accion = 2;
        recortaFila(y : repite : pCob);
      elseif cobB > cobA;
        raIgual = repite;
        pintaFila(y);
        raIgual = *off;
      endif;
    endif;
    j = 0;                        // fuera las que acaban en esta fila
    for i = 1 to nAct;
      if e(act(i) * 8 + 6) > l + SUB;
        j += 1;
        act(j) = act(i);
        misma = misma and e(act(i) * 8 + 6) >= l + 2 * SUB;
      endif;
    endfor;
    if j < nAct;
      misma = *off;
    endif;
    nAct = j;
  endfor;
  if pSal = *null;
    for k = lim(1) + 1 to lim(2);
      cob(k) = 0;
    endfor;
  endif;
end-proc;

// Filas [y0, y1) con el numero de vueltas en CELDAS puntos por pixel y linea, entre las columnas
// [xa, xb). pCel: FILASD filas de (xb - xa) * CELDAS + 1 celdas de SUB numeros, a cero. pF: sitio para
// 16 bytes por arista: las que cruzan la banda entera, con la x y el avance en coma fija y el sentido en
// el ultimo bit del avance. Las cuentas van en 16 bits: 65536 vueltas justas se tomarian por ninguna.
dcl-proc raDensa;
  dcl-pi *n;
    pT       pointer value;
    nT       int(20) value;
    pF       pointer value;
    y0       int(10) value;
    y1       int(10) value;
    xa       int(10) value;
    xb       int(10) value;
    parImpar ind value;
    pCel     pointer value;
    pSal     pointer value;
    pLim     pointer value;
  end-pi;
  dcl-s t    float(8) dim(1) based(pT);
  dcl-s tx   int(20) dim(1) based(pT);      // la x y el avance, en su sitio, pasan a coma fija
  dcl-s e    int(10) dim(1) based(pT);
  dcl-s fx   int(20) dim(1) based(pF);
  dcl-s nF   int(20) inz(0);
  dcl-s nP   int(20) inz(0);
  dcl-s pC   pointer;
  dcl-s cob  float(4) dim(1) based(pC);
  dcl-s lims int(10) dim(1) based(pLim);
  dcl-s pD   pointer;
  dcl-s d    int(5) dim(1) based(pD);
  dcl-s v    int(5) dim(SUB);
  dcl-s c    int(5) dim(SUB);
  dcl-s x    int(20);
  dcl-s dx   int(20);
  dcl-s fin  int(20);
  dcl-s i    int(20);
  dcl-s q    int(20);
  dcl-s y    int(10);
  dcl-s l    int(10);
  dcl-s k    int(10);
  dcl-s f    int(10);
  dcl-s nf1  int(10);             // filas de esta vez
  dcl-s ka   int(10);
  dcl-s kb   int(10);
  dcl-s s    int(5);
  dcl-s n    int(10);
  dcl-s suma int(10);
  dcl-s m    int(5) inz(-1);
  if parImpar;
    m = 1;
  endif;
  fin = xb - xa;
  fin = fin * CELDAS;
  for i = 0 to nT - 1;
    x = (t(i * 4 + 1) - xa) * 4294967296.0;
    dx = t(i * 4 + 2) * 4294967296.0;
    if e(i * 8 + 5) = y0 * SUB and e(i * 8 + 6) = y1 * SUB;
      fx(nF * 2 + 1) = x;
      fx(nF * 2 + 2) = %bitor(dx : 1) - %si(e(i * 8 + 7) > 0 : 1 : 0);
      nF += 1;
    else;
      tx(nP * 4 + 1) = x;
      tx(nP * 4 + 2) = dx;
      e(nP * 8 + 5) = e(i * 8 + 5);
      e(nP * 8 + 6) = e(i * 8 + 6);
      e(nP * 8 + 7) = e(i * 8 + 7);
      nP += 1;
    endif;
  endfor;
  y = y0;
  dow y < y1;
    nf1 = %min(FILASD : y1 - y);
    // El punto de la celda esta en (linea + 0.5) / SUB de su anchura, cada linea en un sitio: por eso
    // al sumar el avance lleva 1/SUB de celda de menos, que se devuelve al acabar la fila
    for i = 0 to nF - 1;
      x = fx(i * 2 + 1);
      dx = fx(i * 2 + 2);
      q = x + (nf1 * SUB - 1) * dx;
      fx(i * 2 + 1) = q + dx;
      if %min(x : q) >= 0 and %max(x : q) < (fin - 1) * PASOX;
        s = 1 - 2 * %bitand(dx : 1);
        dx -= %div(PASOX : SUB);
        x += PASOX - %div(PASOX : 32);
        pD = pCel;
        for f = 1 to nf1;
          for k = 1 to SUB;
            q = %shr(x : BITSC) * SUB + k;
            d(q) = d(q) + s;
            x += dx;
          endfor;
          x += PASOX;
          pD = pD + (fin + 1) * SUB * 2;
        endfor;
      else;
        raSuelta(x : dx : 1 - 2 * %int(%bitand(dx : 1)) : 0 : nf1 * SUB : fin : pCel);
      endif;
    endfor;
    l = y * SUB;
    for i = 0 to nP - 1;
      ka = %max(e(i * 8 + 5) - l : 0);
      kb = %min(e(i * 8 + 6) - l : nf1 * SUB);
      if ka < kb;
        raSuelta(tx(i * 4 + 1) : tx(i * 4 + 2) : e(i * 8 + 7) : ka : kb : fin : pCel);
        tx(i * 4 + 1) = tx(i * 4 + 1) + (kb - ka) * tx(i * 4 + 2);
      endif;
    endfor;
    pD = pCel;
    for f = 0 to nf1 - 1;
      pC = pSal + (y + f - y0) * ancho * 4;
      for k = 1 to SUB;
        v(k) = 0;
      endfor;
      for i = xa + 1 to xb;
        for k = 1 to SUB;
          c(k) = 0;
        endfor;
        for n = 1 to CELDAS;
          for k = 1 to SUB;
            v(k) = v(k) + d(k);
            d(k) = 0;
            c(k) = c(k) + %si(%bitand(v(k) : m) <> 0 : 1 : 0);
          endfor;
          pD = pD + SUB * 2;
        endfor;
        suma = 0;
        for k = 1 to SUB;
          suma += c(k);
        endfor;
        cob(i) = suma * 0.0009765625;        // 1 / (SUB * CELDAS)
      endfor;
      for k = 1 to SUB;
        d(k) = 0;
      endfor;
      pD = pD + SUB * 2;
      lims((y + f - y0) * 2 + 1) = xa;
      lims((y + f - y0) * 2 + 2) = xb;
    endfor;
    y += nf1;
  enddo;
end-proc;

// Una arista entre dos lineas de las que se estan sumando, o que se sale por un lado: a la izquierda
// cuenta desde la primera celda, y a la derecha, en la que sobra
dcl-proc raSuelta;
  dcl-pi *n;
    x    int(20) value;
    dx   int(20) value;
    s    int(10) value;
    ka   int(10) value;
    kb   int(10) value;
    fin  int(20) value;
    pCel pointer value;
  end-pi;
  dcl-s d int(5) dim(1) based(pCel);
  dcl-s k int(10);
  dcl-s q int(20);
  for k = ka to kb - 1;
    q = %shr(x + PASOX - %div(PASOX : 32) - %bitand(k : SUB - 1) * %div(PASOX : SUB) : BITSC);
    q = %max(0 : %min(fin : q)) + %shr(k : 4) * (fin + 1);
    q = q * SUB + %bitand(k : SUB - 1) + 1;
    d(q) = d(q) + s;
    if k + 1 < kb;
      x += dx;
    endif;
  endfor;
end-proc;

// Las bandas de mas trabajo primero: si la ultima que se reparte es grande y le toca a un nucleo lento, los demas la
// esperan. El trabajo se calcula con una de cada ocho aristas. En el dibujo no cambia nada.
dcl-proc raReparto;
  dcl-pi *n;
    nB int(10) value;
  end-pi;
  dcl-s ban int(5) dim(1) based(pRaBan);
  dcl-s o   int(10) dim(1) based(pRaOrd);
  dcl-s pP  pointer;
  dcl-s p   float(8) dim(1) based(pP);
  dcl-s i   int(20);
  libera(pRaOrd);
  pRaOrd = reserva(nB * 4 + 4);
  pP = reservaCeros(nB + 3 : 8);
  if pRaOrd = *null or pP = *null;
    libera(pRaOrd);
    libera(pP);
    pRaOrd = *null;
    return;
  endif;
  for i = 0 to nAri - 1 by 8;
    p(ban(i * 2 + 1) + 1) = p(ban(i * 2 + 1) + 1) - 1;       // en negativo, para que queden de mayor a menor
    p(ban(i * 2 + 2) + 2) = p(ban(i * 2 + 2) + 2) + 1;
  endfor;
  o(1) = 0;
  for i = 2 to nB;
    p(i) = p(i) + p(i - 1);
    o(i) = %int(i) - 1;
  endfor;
  raOrdena(pP : pRaOrd : nB : *off);
  libera(pP);
end-proc;

// Un hilo: bandas de FILASB filas de la tanda, hasta que no quedan
dcl-proc raHilo;
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  dcl-s pT   pointer;
  dcl-s pM   pointer;
  dcl-s pD   pointer;
  dcl-s pCel pointer;
  dcl-s pF   pointer;
  dcl-s pBit pointer;
  dcl-s pK   pointer;
  dcl-s capF int(20) inz(0);
  dcl-s cap  int(20) inz(0);
  dcl-s capM int(20) inz(0);
  dcl-s b    int(20);
  dcl-s i    int(20);
  dcl-s n    int(20);
  dcl-s y0   int(10);
  dcl-s y1   int(10);
  dcl-s xa   int(10);
  dcl-s xb   int(10);
  dcl-s ban  int(5) dim(1) based(pRaBan);
  dcl-s ord  int(10) dim(1) based(pRaOrd);
  dcl-s bi   int(5);
  dcl-s pSal pointer;
  pT = *null;
  pM = *null;
  pD = *null;
  pCel = *null;
  pF = *null;
  pBit = *null;
  pK = *null;
  xa = %int(g(G_REC + 1));
  xb = %int(g(G_REC + 3));
  dow *on;
    b = otraTarea();
    if b < 0;
      leave;
    endif;
    if pRaOrd <> *null;
      b = ord(b + 1);
    endif;
    y0 = raY0 + %int(b) * FILASB;
    y1 = %min(y0 + FILASB : raY1);
    n = 0;                       // cuantas tocan la banda, para el tamano de la tabla
    bi = b;
    for i = 0 to nAri - 1;
      n += %si(ban(i * 2 + 1) <= bi : 1 : 0) * %si(ban(i * 2 + 2) >= bi : 1 : 0);
    endfor;
    if n > cap;
      cap = n + %div(n : 4);
      libera(pT);
      pT = reserva(cap * 32 + 128);
    endif;
    if pT = *null and n > 0;
      raMal = *on;
      leave;
    endif;
    i = b * FILASB;
    pSal = pRaCob + i * ancho * 4;
    if fiSigno <> 0 and n >= 1024 and n >= 8 * (xb - xa);
      if pBit = *null;
        i = xb - xa + 2;
        pBit = reservaCeros(i * FI_ANCHO : 8);
        pK = reserva(FI_TOPE * 4 + 64);
      endif;
      if pBit <> *null and pK <> *null;
        if raFina(%int(b) : pT : y0 : y1 : xa : xb : pBit : pK : pSal : pRaLim + b * FILASB * 8);
          iter;
        endif;                   // si no sale, cada banda lo prueba: lo que se dibuja no depende de quien acabe antes
      endif;
    endif;
    n = raTabla(%int(b) : pT : y0 * SUB : y1 * SUB : xb);
    if n >= 1024 and n >= 8 * (xb - xa) and xb - xa <= 4096;
      if pCel = *null;
        i = ((xb - xa) * CELDAS + 1) * FILASD;
        pCel = reservaCeros(i : SUB * 2);
      endif;
      if n > capF;
        capF = cap;
        libera(pF);
        pF = reserva(capF * 16);
        if pF = *null;
          capF = 0;
        endif;
      endif;
      if pCel <> *null and pF <> *null;
        raDensa(pT : n : pF : y0 : y1 : xa : xb : raPar : pCel : pSal : pRaLim + b * FILASB * 8);
        iter;
      endif;
    endif;
    if RA_SITIO + (FILASB + ancho) * 4 + n * 204 + 32 > capM;
      capM = RA_SITIO + (FILASB + ancho) * 4 + n * 255 + 32;
      libera(pM);
      pM = reserva(capM);
    endif;
    if pD = *null;
      pD = reservaCeros(ancho + 3 : 8);
    endif;
    if pM = *null or pD = *null;
      raMal = *on;
      leave;
    endif;
    raExacta(pT : n : y0 : y1 : raPar : pM : pD : pSal : pRaLim + b * FILASB * 8 : 0);
  enddo;
  libera(pT);
  libera(pM);
  libera(pD);
  libera(pCel);
  libera(pF);
  libera(pBit);
  libera(pK);
  return *null;
end-proc;

// ------------------------------------------------------------------ entrada
// Que se hace con cada fila: 1 pintar con la fuente activa; 2 recortar
dcl-proc rasteriza;
  dcl-pi *n;
    parImpar ind value;
    accion   int(10) value;
  end-pi;
  dcl-s a     float(8) dim(1) based(pAri);
  dcl-s cob   float(4) dim(1) based(pCob);
  dcl-s lims  int(10) dim(1) based(pRaLim);
  dcl-s y0    int(10);
  dcl-s y1    int(10);
  dcl-s y     int(10);
  dcl-s k     int(10);
  dcl-s i     int(20);
  dcl-s n     int(20);
  dcl-s tanda int(20);
  dcl-s cruces float(8) inz(0);
  dcl-s guarda pointer;
  if apuntando;                  // letras y demas: el patron no se puede apuntar
    noApto = *on;
    return;
  endif;
  y0 = %int(entre(cSuelo(ariY0) : g(G_REC + 2) : g(G_REC + 4)));
  y1 = %int(entre(cTecho(ariY1) : g(G_REC + 2) : g(G_REC + 4)));
  if accion = 2;
    y0 = %int(g(G_REC + 2));
    y1 = %int(g(G_REC + 4));
  endif;
  if y1 <= y0 or g(G_REC + 3) <= g(G_REC + 1);
    return;
  endif;
  if nAri > 100000000;            // los indices de la tabla son de 32 bits
    falla('demasiadas aristas en un camino');
    return;
  endif;
  if nAri >= 256;
    for i = 0 to nAri - 1;
      cruces += %max(0 : %min(a(i * 5 + 4) : y1) - %max(a(i * 5 + 2) : y0));
      if cruces * SUB >= 400000;
        leave;
      endif;
    endfor;
  endif;
  if cruces * SUB < 400000;       // unos milisegundos: no compensa lanzar hilos
    if accion = 1;
      if colaPon(y0 : y1 : parImpar);          // se pintara con los que vengan
        return;
      endif;
      colaAparta(ariX0 : ariY0 : ariX1 : ariY1);
    elseif colaRecorta(parImpar);
      return;
    endif;
    if nAri + 1 > capTab;
      capTab = (nAri + 1) * 2;
      libera(pTab);
      pTab = reserva(capTab * 32);
    endif;
    n = 0;
    if pTab <> *null;
      n = raTabla(-1 : pTab : y0 * SUB : y1 * SUB : g(G_REC + 3));
    endif;
    i = y1 - y0;
    i = RA_SITIO + (i + ancho) * 4 + n * 204 + 32;
    if i > capMesa;
      capMesa = i * 2;
      libera(pMesa);
      pMesa = reserva(capMesa);
    endif;
    if ancho > capMesaD;
      libera(pMesaD);
      pMesaD = reservaCeros(ancho + 3 : 8);
      capMesaD = %si(pMesaD = *null : 0 : ancho);
    endif;
    if pTab = *null or pMesa = *null or pMesaD = *null;
      capTab = 0;
      capMesa = 0;
      falla('no hay memoria para rasterizar');
      return;
    endif;
    raExacta(pTab : n : y0 : y1 : parImpar : pMesa : pMesaD : *null : *null : accion);
    if accion = 1 and pFaCob = *null;
      colaJunta();
    endif;
    return;
  endif;
  // por tandas de filas, para no pasar de 64 MB de cobertura
  tanda = %max(1 : %div(16777216 : ancho * FILASB)) * FILASB;
  tanda = %min(tanda : y1 - y0);
  pRaCob = reservaCeros(tanda * ancho : 4);
  pRaLim = reserva(tanda * 8);
  pRaBan = reserva(nAri * 4);
  pFiCla = *null;
  pFiLar = *null;
  pFiPar = *null;                // si es muy ancho o par-impar no se buscan tiras
  if not parImpar and nAri >= 1024 and g(G_REC + 3) - g(G_REC + 1) <= 4096;
    pFiPar = reserva(nAri);
    pFiCla = reserva(nAri * 4);
    pFiLar = reserva(FI_LARGAS * 8);
    if pFiLar = *null;
      libera(pFiPar);
      pFiPar = *null;
    endif;
    fiPrepara();
  endif;
  raPar = parImpar;
  raMal = pRaCob = *null or pRaLim = *null or pRaBan = *null;
  guarda = pCob;
  raY0 = y0;
  dow raY0 < y1 and not raMal;
    raY1 = %int(%min(raY0 + tanda : y1));
    fiMas = 0;
    fiMenos = 0;
    nFiLar = 0;
    reparte(%paddr(fiEmpareja) : %div(nAri + FI_TROZO - 1 : FI_TROZO));
    if reSig < reTope;
      fiEmpareja(*null);
    endif;
    fiSigno = 0;                 // con muchas tiras, por bits; si no, como si no hubiera ninguna
    if (fiMas + fiMenos) * 8 > nAri and %min(fiMas : fiMenos) * 64 <= %max(fiMas : fiMenos);   // si no, no saldria
      fiSigno = %si(fiMas >= fiMenos : 1 : -1);
      fiAnula();
      fiBuscaRepetidas(fiMas + fiMenos);
    endif;
    raReparto(%div(raY1 - raY0 + FILASB - 1 : FILASB));
    reparte(%paddr(raHilo) : %div(raY1 - raY0 + FILASB - 1 : FILASB));
    if reSig < reTope and not raMal;
      raHilo(*null);
    endif;
    if raMal;
      leave;
    endif;
    for y = raY0 to raY1 - 1;
      i = y - raY0;
      cobA = lims(i * 2 + 1);
      cobB = lims(i * 2 + 2);
      pCob = pRaCob + i * ancho * 4;
      if accion = 2;
        recortaFila(y : *off : pCob);
      elseif cobB > cobA;
        pintaFila(y);
      endif;
      for k = cobA + 1 to cobB;
        cob(k) = 0;
      endfor;
    endfor;
    raY0 = raY1;
  enddo;
  pCob = guarda;
  if raMal;
    falla('no hay memoria para rasterizar');
  endif;
  libera(pRaCob);
  libera(pRaLim);
  libera(pRaBan);
  libera(pFiPar);
  libera(pFiCla);
  libera(pFiLar);
  libera(pRaOrd);
  pRaOrd = *null;
  pRaCob = *null;
  pRaLim = *null;
end-proc;
