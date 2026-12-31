**FREE
// Fiuu-Boom: imagenes enormes, reducidas promediando por area segun se descomprimen, sin guardarlas nunca.
//
// Vale para imagenes sin mascaras de 8 bits por componente en grises o RGB, con un solo filtro Flate y, si acaso,
// predictor PNG. El resto, y lo que salga mal, va por cargaImagen.
//
// El stream se reparte entre hilos por tramos. El primero lo descomprime desde el principio. Los demas empiezan en
// un comienzo de bloque que buscan hacia la mitad de lo que le queda a otro, y descomprimen con marcas hasta que en
// la ventana ya no queda ninguna: ese es su punto de partida, desde el que todo lo que sacan es seguro si lo es ese
// comienzo. No saben en que fila estan: el sitio de los bytes de filtro se deduce (es la unica posicion de la fila que
// siempre vale de 0 a 4), y arrancan en la primera fila que no dependa de la de arriba. Quien descomprime el tramo
// anterior sigue hasta alli y comprueba el bit, los 32 KB de ventana y el sitio de la fila. Si algo no cuadra se
// tira todo y se hace en serie.

dcl-c GZMINPIX  16777216;    // desde cuantos pixeles compensa
dcl-c GZLADO    4096;        // lado mayor de la copia reducida cuando la imagen no va derecha
dcl-c GZNODOS   2048;
dcl-c GZMINROBO 25165824;    // bits que tiene que tener por delante un tramo para partirlo
dcl-c GZPRUEBA  64;          // filas con las que se deduce el sitio de los filtros, como mucho,
dcl-c GZPRUEBA1 16;          // y las que se miran de cada vez
dcl-c GZBLOQUE  512;         // filas reducidas por trozo de memoria
dcl-c GZMAXMEM  1073741824;
dcl-c GZTANDA   48;          // valores de una vez; multiplo de 3

// Resultado, en pixeles de la pagina: colores de 0 a 1
dcl-s pGz     pointer;
dcl-s gzX0    int(10);
dcl-s gzY0    int(10);
dcl-s gzNc    int(10);       // columnas y filas del resultado
dcl-s gzNr    int(10);

dcl-s gzW     int(20);
dcl-s gzH     int(20);
dcl-s gzN     int(10);       // componentes
dcl-s gzTag   int(10);       // 1 si cada fila lleva delante su filtro
dcl-s gzPaso  int(20);       // bytes por fila, con el filtro
dcl-s gzVals  int(10);       // valores por fila reducida
dcl-s pGzCol  pointer;       // 4 enteros por columna (primer byte, bloques de 48, resto y ultimo pixel) y,
                             // detras, 3 float(4) por valor: lo que sobra del primero y del ultimo, y la escala
dcl-s pGzCorte pointer;      // cortes de las filas, en filas de la imagen
dcl-s pGzAcu  pointer;       // sumas por fila de la pagina, con doble precision: no se nota en que orden se suma
dcl-s pGzEnt  pointer;       // stream,
dcl-s gzSitio int(20);       // y donde esta en el PDF
dcl-s gzLargo int(20);
dcl-s gzMascara uns(3) dim(96);

dcl-s gzCierre int(20) dim(16);
dcl-s gzAviso  int(20) dim(16);   // ha acabado un tramo
dcl-s gzFallo ind;           // algo no cuadra: hay que repetirlo en serie
dcl-s gzRoto  ind;           // los datos estan mal de verdad

// Tramos, en una lista en orden
dcl-c GZ_BUSCA  0;           // todavia sin punto de partida
dcl-c GZ_ANDA   1;
dcl-c GZ_HECHO  2;
dcl-c GZ_NADA   3;           // abandonado
dcl-c GZ_LISTO  4;           // hecho, y con sus filas contadas
dcl-s gzNum   int(10);
dcl-s gzSig   int(10) dim(GZNODOS);
dcl-s gzEst   int(10) dim(GZNODOS);
dcl-s gzVa    int(20) dim(GZNODOS);    // bit por el que va
dcl-s gzIni   int(20) dim(GZNODOS);    // bit en el que empieza (el previsto, hasta que se sabe)
dcl-s gzArr   int(20) dim(GZNODOS);    // bytes desde ahi hasta su primera fila
dcl-s gzVen   pointer dim(GZNODOS);    // su ventana
dcl-s gzFilas int(20) dim(GZNODOS);
dcl-s gzFin   int(10) dim(GZNODOS);    // el tramo con el que enlaza, o 0 si llego al final del stream
dcl-s gzPri   pointer dim(GZNODOS);    // filas reducidas: trozos encadenados

// ------------------------------------------------------------------ filas
// Deshace el filtro PNG de una fila. Delante de pA y pC hay ceros. *off si el filtro no existe.
dcl-proc gzDesfiltra aparte;
  dcl-pi *n ind;
    filtro int(10) value;
    pX     pointer value;    // datos
    pA     pointer value;    // fila de arriba
    pC     pointer value;    // donde se deja
    n      int(20) value;
  end-pi;
  dcl-s x  uns(3) dim(1) based(pX);
  dcl-s b  uns(3) dim(1) based(pA);
  dcl-s c  uns(3) dim(1) based(pC);
  dcl-s i  int(20);
  dcl-s a1 uns(3) inz(0);
  dcl-s a2 uns(3) inz(0);
  dcl-s a3 uns(3) inz(0);
  if filtro = 0;
    copia(pC : pX : n);
  elseif filtro = 2;
    for i = 1 to n;
      c(i) = x(i) + b(i);
    endfor;
  elseif filtro = 1 and gzN = 3;
    for i = 1 to n by 3;
      a1 += x(i);
      a2 += x(i + 1);
      a3 += x(i + 2);
      c(i) = a1;
      c(i + 1) = a2;
      c(i + 2) = a3;
    endfor;
  elseif filtro = 1;
    for i = 1 to n;
      a1 += x(i);
      c(i) = a1;
    endfor;
  elseif filtro = 3 and gzN = 3;
    for i = 1 to n by 3;
      a1 = x(i) + %shr(a1 + b(i) : 1);
      a2 = x(i + 1) + %shr(a2 + b(i + 1) : 1);
      a3 = x(i + 2) + %shr(a3 + b(i + 2) : 1);
      c(i) = a1;
      c(i + 1) = a2;
      c(i + 2) = a3;
    endfor;
  elseif filtro = 3;
    for i = 1 to n;
      a1 = x(i) + %shr(a1 + b(i) : 1);
      c(i) = a1;
    endfor;
  elseif filtro = 4 and gzN = 3;
    for i = 1 to n by 3;
      a1 = x(i) + gzPaeth(a1 : b(i) : b(i - 3));
      a2 = x(i + 1) + gzPaeth(a2 : b(i + 1) : b(i - 2));
      a3 = x(i + 2) + gzPaeth(a3 : b(i + 2) : b(i - 1));
      c(i) = a1;
      c(i + 1) = a2;
      c(i + 2) = a3;
    endfor;
  elseif filtro = 4;
    for i = 1 to n;
      a1 = x(i) + gzPaeth(a1 : b(i) : b(i - 1));
      c(i) = a1;
    endfor;
  else;
    return *off;
  endif;
  return *on;
end-proc;

// El que mas se acerca a a + b - c, sin valores absolutos: si c esta entre a y b gana c cuando los tercios
// quedan dentro; si no, el menor o el mayor de los dos. Cada pixel espera al de su izquierda, asi que lo que cuenta es
// lo que tarda la cadena desde a: con enteros de 64 bits clang no la pasa a vectores de ARM, donde tarda el doble.
dcl-proc gzPaeth inline;
  dcl-pi *n int(20);
    a int(20) value;
    b int(20) value;
    c int(20) value;
  end-pi;
  dcl-s t  int(20);
  dcl-s me int(20);
  dcl-s ma int(20);
  t = (3 * c - b) - a;
  me = %min(a : b);
  ma = %max(a : b);
  c = %si(ma <= t : me : c);
  return %si(t <= me : ma : c);
end-proc;

// Suma por componentes de los nb bloques de 48 bytes que hay en pB y los primeros del siguiente, los que deja pasar la
// mascara. Primero se acumula cada byte del bloque con el mismo byte de los demas; solo al final se separan los colores.
dcl-proc gzBloques aparte;
  dcl-pi *n;
    pB pointer value;
    nb int(10) value;
    pM pointer value;
    pT pointer value;        // 3 uns(10)
  end-pi;
  dcl-s b  uns(3) dim(48) based(pB);
  dcl-s m  uns(3) dim(48) based(pM);
  dcl-s suma uns(10) dim(3) based(pT);
  dcl-s t  uns(5) dim(48);
  dcl-s s1 uns(10) inz(0);
  dcl-s s2 uns(10) inz(0);
  dcl-s s3 uns(10) inz(0);
  dcl-s i  int(10);
  dcl-s j  int(10);
  dcl-s n  int(10);
  dow *on;
    n = %min(nb : 255);      // con el ultimo, 256: lo que cabe en 16 bits
    for i = 1 to 48;
      t(i) = 0;
    endfor;
    for j = 1 to n;
      for i = 1 to 16 junto;
        t(i) += b(i);
        t(16 + i) += b(16 + i);
        t(32 + i) += b(32 + i);
      endfor;
      pB += 48;
    endfor;
    nb -= n;
    if nb = 0;
      for i = 1 to 16 junto;
        t(i) += %bitand(b(i) : m(i));
        t(16 + i) += %bitand(b(16 + i) : m(16 + i));
        t(32 + i) += %bitand(b(32 + i) : m(32 + i));
      endfor;
    endif;
    for i = 1 to 16 junto;
      s1 += t(3 * i - 2);
      s2 += t(3 * i - 1);
      s3 += t(3 * i);
    endfor;
    if nb = 0;
      leave;
    endif;
  enddo;
  suma(1) = s1;
  suma(2) = s2;
  suma(3) = s3;
end-proc;

// Media de cada columna de la pagina en una fila de la imagen, en 1/256 de nivel. Detras de la fila hay sitio.
// Primero la suma de todos los pixeles que toca la columna; luego se le quita lo que sobra del primero y del ultimo.
dcl-proc gzReduce;
  dcl-pi *n;
    pF pointer value;
    pS pointer value;
  end-pi;
  dcl-s f   uns(3) dim(1) based(pF);
  dcl-s s   uns(5) dim(1) based(pS);
  dcl-s ent int(10) dim(1) based(pGzCol);
  dcl-s pP  pointer;
  dcl-s pes float(4) dim(1) based(pP);
  dcl-s suma uns(10) dim(3);
  dcl-s todo int(10) dim(GZTANDA);
  dcl-s x1  int(10) dim(GZTANDA);
  dcl-s x2  int(10) dim(GZTANDA);
  dcl-s c   int(10) inz(0);
  dcl-s i   int(10);
  dcl-s k   int(10);
  dcl-s o   int(10);
  dcl-s pri int(10);
  dcl-s ult int(10);
  dow c < gzNc;
    o = 0;
    pP = pGzCol + gzNc * 16 + c * gzN * 12;
    dow c < gzNc and o < GZTANDA;
      pri = ent(4 * c + 1);
      ult = ent(4 * c + 4);
      gzBloques(pF + pri : ent(4 * c + 2) : %addr(gzMascara) + 48 - ent(4 * c + 3) : %addr(suma));
      if gzN = 1;
        suma(1) += suma(2) + suma(3);
      endif;
      for k = 1 to gzN;
        todo(o + k) = suma(k);
        x1(o + k) = f(pri + k);
        x2(o + k) = f(ult + k);
      endfor;
      o += gzN;
      c += 1;
    enddo;
    for i = 1 to o;
      s(i) = %int((todo(i) - pes(3 * i - 2) * x1(i) - pes(3 * i - 1) * x2(i)) * pes(3 * i) + 0.5);
    endfor;
    pS += o * 2;
  enddo;
end-proc;

// Reparte la fila r de la imagen, ya reducida, entre las de la pagina. Las filas llegan en orden. En pB, lo
// que lleva este hilo: por que fila de la pagina va (o -1) y, desde el byte 64, su suma.
dcl-proc gzSuma;
  dcl-pi *n;
    r  int(20) value;
    pS pointer value;
    pB pointer value;
  end-pi;
  dcl-s s   uns(5) dim(1) based(pS);
  dcl-s cor float(8) dim(1) based(pGzCorte);
  dcl-s va  int(10) dim(1) based(pB);
  dcl-s pA  pointer;
  dcl-s a   float(8) dim(1) based(pA);
  dcl-s w   float(8);
  dcl-s i   int(10);
  dcl-s k   int(10);
  dcl-s lo  int(10);
  dcl-s hi  int(10);
  pA = pB + 64;
  k = va(1);
  if k < 0;                  // la primera: que fila de la pagina toca
    lo = 0;
    hi = gzNr;
    dow lo < hi;
      k = %shr(lo + hi : 1);
      if cor(k + 2) <= r and k < gzNr;
        lo = k + 1;
      else;
        hi = k;
      endif;
    enddo;
    k = lo;
  endif;
  dow k < gzNr;
    if cor(k + 1) >= r + 1;
      leave;
    endif;
    w = %min(cor(k + 2) : r + 1.0) - %max(cor(k + 1) : r + 0.0);
    if w > 0;
      if va(1) <> k;
        gzVuelca(pB);
        va(1) = k;
      endif;
      for i = 1 to gzVals;
        a(i) = a(i) + w * s(i);
      endfor;
    endif;
    k += 1;
  enddo;
end-proc;

// Las filas de la imagen que caen enteras en una de la pagina se suman tal cual, y se reducen todas de una vez: con
// muchisimas filas y las columnas casi a su tamano, lo caro es reducir. En pJ: cuantas van, que fila de la pagina es, y sus sumas.
dcl-proc gzJunta;
  dcl-pi *n ind;             // *off: la fila r no cae entera, y no hay nada pendiente
    r  int(20) value;
    pF pointer value;
    n  int(20) value;
    pJ pointer value;
    pB pointer value;
  end-pi;
  dcl-s ju  int(20) dim(2) based(pJ);
  dcl-s cor float(8) dim(1) based(pGzCorte);
  dcl-s k   int(20);
  dcl-s bien ind;
  k = ju(2);
  dow k < gzNr - 1 and cor(k + 2) <= r;
    k += 1;
  enddo;
  bien = cor(k + 1) <= r and cor(k + 2) >= r + 1;
  if ju(1) > 0 and (k <> ju(2) or not bien or ju(1) >= 16000000);
    gzJuntas(pJ : n : pB);
  endif;
  ju(2) = k;
  if bien;
    gzSumaTal(pF : pJ + 64 : n);
    ju(1) = ju(1) + 1;
  endif;
  return bien;
end-proc;

dcl-proc gzSumaTal aparte;
  dcl-pi *n;
    pF pointer value;
    pS pointer value;
    n  int(20) value;
  end-pi;
  dcl-s f  uns(3) dim(1) based(pF);
  dcl-s su uns(10) dim(1) based(pS);
  dcl-s i  int(20);
  for i = 1 to n;
    su(i) = su(i) + f(i);
  endfor;
end-proc;

// Reduce las filas juntas y las suma a su fila de la pagina
dcl-proc gzJuntas;
  dcl-pi *n;
    pJ pointer value;
    n  int(20) value;
    pB pointer value;
  end-pi;
  dcl-s ju  int(20) dim(2) based(pJ);
  dcl-s pS  pointer;
  dcl-s su  uns(10) dim(1) based(pS);
  dcl-s va  int(10) dim(1) based(pB);
  dcl-s pA  pointer;
  dcl-s a   float(8) dim(1) based(pA);
  dcl-s ent int(10) dim(1) based(pGzCol);
  dcl-s pP  pointer;
  dcl-s pes float(4) dim(3) based(pP);
  dcl-s c   int(10);
  dcl-s k   int(10);
  dcl-s i   int(20);
  dcl-s v   float(8);
  if ju(1) = 0;
    return;
  endif;
  pS = pJ + 64;
  pA = pB + 64;
  if va(1) <> ju(2);
    gzVuelca(pB);
    va(1) = %int(ju(2));
  endif;
  for c = 0 to gzNc - 1;
    for k = 1 to gzN;
      pP = pGzCol + gzNc * 16 + (c * gzN + k - 1) * 12;
      v = 0;
      for i = ent(4 * c + 1) + k to ent(4 * c + 4) + k by gzN;
        v += su(i);
      endfor;
      v -= pes(1) * (su(ent(4 * c + 1) + k) + 0.0) + pes(2) * (su(ent(4 * c + 4) + k) + 0.0);
      a(c * gzN + k) = a(c * gzN + k) + v * pes(3);
    endfor;
  endfor;
  for i = 1 to n;
    su(i) = 0;
  endfor;
  ju(1) = 0;
end-proc;

// Pasa la suma de un hilo a la de todos y la deja a cero
dcl-proc gzVuelca;
  dcl-pi *n;
    pB pointer value;
  end-pi;
  dcl-s va  int(10) dim(1) based(pB);
  dcl-s pA  pointer;
  dcl-s a   float(8) dim(1) based(pA);
  dcl-s pT  pointer;
  dcl-s t   float(8) dim(1) based(pT);
  dcl-s i   int(20);
  pA = pB + 64;
  if va(1) >= 0;
    i = va(1);
    pT = pGzAcu + i * gzVals * 8;
    cierreEcha(%addr(gzCierre));
    for i = 1 to gzVals;
      t(i) = t(i) + a(i);
    endfor;
    cierreQuita(%addr(gzCierre));
  endif;
  va(1) = -1;
  for i = 1 to gzVals;
    a(i) = 0;
  endfor;
end-proc;

// Suma las filas de los tramos acabados de los que ya se sabe en que fila de la imagen empiezan
dcl-proc gzSumaTramos;
  dcl-pi *n;
    pB pointer value;
  end-pi;
  dcl-s i  int(10);
  dcl-s r  int(20);
  dcl-s k  int(20);
  dcl-s pT pointer;
  dow *on;
    cierreEcha(%addr(gzCierre));
    r = 0;
    i = 1;
    dow i > 0;
      if gzEst(i) <> GZ_LISTO or gzFallo;
        i = 0;
        leave;
      endif;
      if gzPri(i) <> *null;
        leave;
      endif;
      r += gzFilas(i);
      i = gzFin(i);
    enddo;
    if i > 0;
      pT = gzPri(i);
      gzPri(i) = *null;
    endif;
    cierreQuita(%addr(gzCierre));
    if i = 0;
      return;
    endif;
    for k = 0 to gzFilas(i) - 1;
      if k > 0 and %rem(k : GZBLOQUE) = 0;
        pT = gzQuita(pT);
      endif;
      if r + k < gzH;
        gzSuma(r + k : pT + 64 + %rem(k : GZBLOQUE) * gzVals * 2 : pB);
      endif;
    endfor;
    gzVuelca(pB);
    dow pT <> *null;
      pT = gzQuita(pT);
    enddo;
  enddo;
end-proc;

dcl-proc gzQuita;            // libera un trozo de filas y devuelve el siguiente
  dcl-pi *n pointer;
    pT pointer value;
  end-pi;
  dcl-s cad pointer dim(1) based(pT);
  dcl-s p   pointer;
  p = cad(1);
  libera(pT);
  return p;
end-proc;

// ------------------------------------------------------------------ tramos
dcl-proc gzMal;
  dcl-pi *n;
    deVerdad ind value;
  end-pi;
  cierreEcha(%addr(gzCierre));
  gzFallo = *on;
  if deVerdad;
    gzRoto = *on;
  endif;
  hiloAvisaTodos(%addr(gzAviso));
  cierreQuita(%addr(gzCierre));
end-proc;

// Deja solo lo que sigue haciendo falta de la salida: desde guarda
dcl-proc gzDesliza;
  dcl-pi *n;
    pE     pointer value;
    guarda int(20) value;
    ancho1 int(10) value;    // bytes por simbolo
  end-pi;
  dcl-s e  int(20) dim(64) based(pE);
  dcl-s ep pointer dim(64) based(pE);
  dcl-s n  int(20);
  n = e(FZ_TAM) - guarda;
  if n > guarda;
    return;                  // se pisarian
  endif;
  copia(ep(FZ_SAL) : ep(FZ_SAL) + guarda * ancho1 : n * ancho1);
  e(FZ_TAM) = n;
end-proc;

dcl-c GZPIEZA  262144;       // bytes de entrada que se traen de cada vez (ver fzTrae)

// Busca un punto de partida para el tramo nodo. Deja en pE un descompresor de 8 bits a punto, con las primeras
// filas ya en la salida; devuelve donde empieza la primera fila (desde el principio de la salida), o -1.
dcl-proc gzArranca;
  dcl-pi *n int(20);
    nodo int(10) value;
    pE   pointer value;
    pS16 pointer value;
    pS8  pointer value;
  end-pi;
  dcl-s e    int(20) dim(64) based(pE);
  dcl-s ep   pointer dim(64) based(pE);
  dcl-s w    uns(5) dim(1) based(pS16);
  dcl-s b    uns(3) dim(1) based(pS8);
  dcl-s pV   pointer;
  dcl-s pT   pointer;
  dcl-s pM   pointer;
  dcl-s mx   uns(3) dim(1) based(pM);
  dcl-s i    int(20);
  dcl-s k    int(20);
  dcl-s bit  int(20);
  dcl-s fin  int(20);
  dcl-s nuevos int(20);
  dcl-s antes int(20);
  dcl-s bloques int(10);
  dcl-s limpio ind;
  dcl-s fase int(20);
  dcl-s vistas int(20) inz(0);
  dcl-s arr  int(20);
  dcl-s v    int(10);
  dcl-s ant  int(10);
  dcl-s bien ind;
  bit = gzIni(nodo);
  limpio = *off;
  dow not limpio;
    cierreEcha(%addr(gzCierre));
    fin = gzLargo * 8;
    if gzSig(nodo) > 0;
      fin = gzIni(gzSig(nodo));
    endif;
    cierreQuita(%addr(gzCierre));
    bit = fzBuscaTrae(pE : bit : fin : gzSitio : GZPIEZA);
    if bit < 0;
      return -1;
    endif;
    for i = 1 to FZ_VENTANA;
      w(i) = FZ_MARCA + i - 1;
    endfor;
    ep(FZ_SAL) = pS16;
    e(FZ_TAM) = FZ_VENTANA;
    e(FZ_TOPE) = GZCAP16 - FZ_MARGEN;
    nuevos = 0;
    bloques = 0;
    dow not limpio;
      if gzFallo;
        return -1;
      endif;
      antes = e(FZ_TAM);
      fzTrae(pE : gzSitio : GZPIEZA);
      if e(FZ_EST) = 0;
        fzCabecera(pE);
      endif;
      if e(FZ_EST) = 1;
        fzBloque16(pE);
      elseif e(FZ_EST) = 2;
        fzCrudo16(pE);
      endif;
      nuevos += e(FZ_TAM) - antes;
      if e(FZ_EST) >= 3;
        leave;
      endif;
      if e(FZ_EST) = 0;
        bloques += 1;
        if fzBit(pE) >= fin;
          return -1;
        endif;
        if nuevos >= FZ_VENTANA;
          nuevos = 0;
          limpio = not fzMarcas(pS16 + (e(FZ_TAM) - FZ_VENTANA) * 2 : FZ_VENTANA);
        endif;
      endif;
      if not limpio and e(FZ_TAM) > GZCAP16 - 131072;
        gzDesliza(pE : e(FZ_TAM) - FZ_VENTANA : 2);
      endif;
    enddo;
    if not limpio;
      if e(FZ_EST) = 3 or bloques > 8;
        return -1;
      endif;
      bit += 1;              // no era un bloque: a por otro
    endif;
  enddo;
  // la ventana, ya en bytes, y las primeras filas
  bit = fzBit(pE);
  k = e(FZ_TAM) - FZ_VENTANA;
  for i = 1 to FZ_VENTANA;
    b(i) = w(k + i);
  endfor;
  pV = reserva(FZ_VENTANA);
  pM = reserva(gzPaso);
  if pV = *null or pM = *null;
    libera(pV);
    libera(pM);
    return -1;
  endif;
  copia(pV : pS8 : FZ_VENTANA);
  ep(FZ_SAL) = pS8;
  e(FZ_TAM) = FZ_VENTANA;
  for i = 1 to gzPaso;
    mx(i) = 0;
  endfor;
  fase = -2;
  dow fase = -2 and vistas < GZPRUEBA;
    e(FZ_TOPE) = FZ_VENTANA + (vistas + GZPRUEBA1 + 1) * gzPaso;
    dow e(FZ_EST) < 3 and e(FZ_TAM) <= e(FZ_TOPE);
      fzTrae(pE : gzSitio : GZPIEZA);
      fzSigue(pE);
    enddo;
    fase = -1;
    if e(FZ_EST) >= 3;
      leave;
    endif;
    for k = vistas to vistas + GZPRUEBA1 - 1;
      pT = pS8 + FZ_VENTANA + k * gzPaso;
      gzMaximo(pM : pT : gzPaso);
    endfor;
    vistas += GZPRUEBA1;
    for i = 1 to gzPaso;
      if mx(i) <= 4;
        if fase >= 0;
          fase = -2;
          leave;
        endif;
        fase = i - 1;
      endif;
    endfor;
  enddo;
  libera(pM);
  arr = -1;
  if fase >= 0;
    for k = 0 to vistas - 1;
      v = b(FZ_VENTANA + fase + k * gzPaso + 1);
      if v < 2;
        arr = fase + k * gzPaso;
        leave;
      endif;
    endfor;
  endif;
  if arr < 0;
    libera(pV);
    return -1;
  endif;
  // se publica, si el de antes no ha pasado ya por aqui ni este ha llegado al de despues
  cierreEcha(%addr(gzCierre));
  ant = 1;
  i = 1;
  dow i <> nodo;
    if gzEst(i) <> GZ_BUSCA and gzEst(i) <> GZ_NADA;
      ant = i;
    endif;
    i = gzSig(i);
  enddo;
  bien = gzEst(ant) = GZ_ANDA and gzVa(ant) < bit;
  i = gzSig(nodo);
  dow i > 0;
    if gzEst(i) <> GZ_BUSCA and gzEst(i) <> GZ_NADA;
      bien = bien and fzBit(pE) < gzIni(i);
      leave;
    endif;
    i = gzSig(i);
  enddo;
  if bien;
    gzIni(nodo) = bit;
    gzVa(nodo) = fzBit(pE);
    gzArr(nodo) = arr;
    gzVen(nodo) = pV;
    gzEst(nodo) = GZ_ANDA;
  endif;
  cierreQuita(%addr(gzCierre));
  if not bien;
    libera(pV);
    return -1;
  endif;
  return FZ_VENTANA + arr;
end-proc;

dcl-proc gzMaximo;
  dcl-pi *n;
    pM pointer value;
    pT pointer value;
    n  int(20) value;
  end-pi;
  dcl-s m uns(3) dim(1) based(pM);
  dcl-s t uns(3) dim(1) based(pT);
  dcl-s i int(20);
  for i = 1 to n;
    m(i) = %max(m(i) : t(i));
  endfor;
end-proc;

// Si todas las filas son iguales, basta guardar una sin reducir. En cada colocacion se vuelven
// a calcular las columnas: pueden cambiar el recorte, la escala y la parte decimal del origen.
// Una sola entrada, solo para streams del fichero (los datos anexados pueden cambiar de sitio).
dcl-c GZ_MAXFILA 65536;
dcl-s gzUnica uns(3) dim(GZ_MAXFILA + 48);    // gzBloques lee hasta el final del bloque de 48
dcl-s gzUnicaIni int(20) inz(-1);
dcl-s gzUnicaTam int(20);
dcl-s gzUnicaW   int(20);
dcl-s gzUnicaH   int(20);
dcl-s gzUnicaN   int(10);
dcl-s gzUnicaTag int(10);

// Descomprime y reduce el tramo nodo. fila: donde empieza su primera fila en la salida.
dcl-proc gzTramo;
  dcl-pi *n;
    nodo int(10) value;
    pE   pointer value;
    fila int(20) value;
    pFil pointer value;      // sitio para dos filas de la imagen y una reducida
    pB   pointer value;      // la suma del hilo (gzSuma)
    pJ   pointer value;      // las filas juntas (gzJunta), o *null
  end-pi;
  dcl-s e     int(20) dim(64) based(pE);
  dcl-s ep    pointer dim(64) based(pE);
  dcl-s sal   uns(3) dim(1) based(ep(FZ_SAL));
  dcl-s pA    pointer;
  dcl-s pC    pointer;
  dcl-s pX    pointer;
  dcl-s pT    pointer;
  dcl-s cad   pointer dim(1) based(pT);
  dcl-s pU    pointer inz(*null);
  dcl-s ult   pointer dim(1) based(pU);
  dcl-s n     int(20) inz(0);          // filas hechas
  dcl-s datos int(20);
  dcl-s hasta int(20) inz(-1);         // aqui empieza la primera fila del tramo siguiente
  dcl-s guarda int(20);
  dcl-s sigue int(10) inz(0);
  dcl-s i     int(20);
  dcl-s bit   int(20);
  dcl-s f     int(10);
  dcl-s bien  ind;
  dcl-s unica ind;
  datos = gzPaso - gzTag;
  pA = pFil + 64;
  pC = pA + gzPaso + 128;
  pT = pC + gzPaso + 128;
  for i = 1 to %shr(2 * gzPaso + 256 : 3);
    ponCero(pFil : i);
  endfor;
  e(FZ_TOPE) = FZ_VENTANA + %max(524288 : 2 * gzPaso);
  unica = gzSolo and pJ = *null and datos <= GZ_MAXFILA and gzSitio + gzLargo <= nFich;
  if unica and gzUnicaIni = gzSitio and gzUnicaTam = gzLargo and gzUnicaW = gzW
     and gzUnicaH = gzH and gzUnicaN = gzN and gzUnicaTag = gzTag;
    gzReduce(%addr(gzUnica) : pT);
    dow n < gzH;
      gzSuma(n : pT : pB);
      n += 1;
    enddo;
    unica = *off;                       // ya esta guardada
  endif;
  dow not gzFallo and n < gzH;
    // en un final de bloque: donde esta y si ha llegado al tramo siguiente
    if hasta < 0 and (e(FZ_EST) = 0 or e(FZ_EST) = 3);
      bit = fzBit(pE);
      cierreEcha(%addr(gzCierre));
      gzVa(nodo) = bit;
      i = gzSig(nodo);
      dow i > 0;
        if gzEst(i) <> GZ_BUSCA and gzEst(i) <> GZ_NADA;
          leave;
        endif;
        i = gzSig(i);
      enddo;
      sigue = 0;
      if i > 0 and bit >= gzIni(%max(i : 1));
        sigue = i;
        gzEst(nodo) = GZ_HECHO;
      endif;
      cierreQuita(%addr(gzCierre));
      if sigue > 0;
        if bit <> gzIni(sigue) or e(FZ_EST) <> 0
           or compara(ep(FZ_SAL) + e(FZ_TAM) - FZ_VENTANA : gzVen(sigue) : FZ_VENTANA) <> 0;
          gzMal(*off);
          return;
        endif;
        hasta = e(FZ_TAM) + gzArr(sigue);
        if hasta < fila or %rem(hasta - fila : gzPaso) <> 0;
          gzMal(*off);
          return;
        endif;
      endif;
    endif;
    // filas enteras
    dow fila + gzPaso <= e(FZ_TAM) and (hasta < 0 or fila < hasta) and n < gzH;
      f = 0;
      if gzTag = 1;
        f = sal(fila + 1);
      endif;
      if not gzDesfiltra(f : ep(FZ_SAL) + fila + gzTag : pA : pC : datos);
        gzMal(nodo = 1);
        return;
      endif;
      if nodo = 1;
        bien = *off;
        if pJ <> *null;
          bien = gzJunta(n : pC : datos : pJ : pB);
        endif;
        if not bien;
          // pT conserva la reduccion de la fila anterior salvo si se juntan filas en pJ.
          // Se comparan despues de deshacer el predictor, incluidos los pixeles fuera del recorte.
          if n = 0 or pJ <> *null or compara(pA : pC : datos) <> 0;
            unica = unica and n = 0;
            gzReduce(pC : pT);
          endif;
          gzSuma(n : pT : pB);
        endif;
      else;
        if %rem(n : GZBLOQUE) = 0;
          pT = reserva(64 + GZBLOQUE * gzVals * 2);
          if pT = *null;
            gzMal(*off);
            return;
          endif;
          cad(1) = *null;
          if pU = *null;
            gzPri(nodo) = pT;
          else;
            ult(1) = pT;
          endif;
          pU = pT;
        endif;
        gzReduce(pC : pU + 64 + %rem(n : GZBLOQUE) * gzVals * 2);
      endif;
      pT = %si(nodo = 1 : pT : pU);
      n += 1;
      fila += gzPaso;
      pX = pA;
      pA = pC;
      pC = pX;
    enddo;
    if n >= gzH or e(FZ_EST) = 3 or (hasta >= 0 and fila >= hasta);
      leave;
    endif;
    if e(FZ_EST) = 4;
      gzMal(nodo = 1);
      return;
    endif;
    if e(FZ_TAM) > e(FZ_TOPE);
      guarda = %min(fila : e(FZ_TAM) - FZ_VENTANA);
      gzDesliza(pE : guarda : 1);
      fila -= guarda;
      if hasta >= 0;
        hasta -= guarda;
      endif;
    endif;
    fzTrae(pE : gzSitio : GZPIEZA);
    fzSigue(pE);
  enddo;
  if nodo = 1 and pJ <> *null;
    gzJuntas(pJ : datos : pB);
  endif;
  if unica and n = gzH and not gzFallo;
    copia(%addr(gzUnica) : pA : datos);
    gzUnicaIni = gzSitio;
    gzUnicaTam = gzLargo;
    gzUnicaW = gzW;
    gzUnicaH = gzH;
    gzUnicaN = gzN;
    gzUnicaTag = gzTag;
  endif;
  gzVuelca(pB);
  cierreEcha(%addr(gzCierre));
  gzEst(nodo) = GZ_LISTO;
  gzFilas(nodo) = n;
  gzFin(nodo) = %si(hasta >= 0 : sigue : 0);
  gzVa(nodo) = gzLargo * 8;
  hiloAvisaTodos(%addr(gzAviso));
  cierreQuita(%addr(gzCierre));
end-proc;

dcl-proc ponCero;
  dcl-pi *n;
    p pointer value;
    i int(20) value;
  end-pi;
  dcl-s v int(20) dim(1) based(p);
  v(i) = 0;
end-proc;

dcl-pr compara int(10) extproc('memcmp');
  a     pointer value;
  b     pointer value;
  bytes int(20) value;
end-pr;

// Parte en dos el tramo al que mas le queda; devuelve el nuevo, o 0 si ya no compensa
dcl-proc gzRoba;
  dcl-pi *n int(10);
  end-pi;
  dcl-s i   int(10);
  dcl-s q   int(10) inz(0);
  dcl-s s   int(10);
  dcl-s fin int(20);
  dcl-s mas int(20) inz(GZMINROBO);
  cierreEcha(%addr(gzCierre));
  i = 1;
  dow i > 0 and gzNum < GZNODOS;
    if gzEst(i) = GZ_ANDA or gzEst(i) = GZ_BUSCA;
      s = gzSig(i);
      dow s > 0;
        if gzEst(s) <> GZ_NADA;
          leave;
        endif;
        s = gzSig(s);
      enddo;
      fin = gzLargo * 8;
      if s > 0;
        fin = gzIni(s);
      endif;
      if fin - gzVa(i) > mas;
        mas = fin - gzVa(i);
        q = i;
      endif;
    endif;
    i = gzSig(i);
  enddo;
  if q > 0;
    gzNum += 1;
    gzIni(gzNum) = gzVa(q) + %shr(mas : 1);
    gzVa(gzNum) = gzIni(gzNum);
    gzEst(gzNum) = GZ_BUSCA;
    gzSig(gzNum) = gzSig(q);
    gzSig(q) = gzNum;
    q = gzNum;
  endif;
  cierreQuita(%addr(gzCierre));
  return q;
end-proc;

// Sin mas tramos que partir, suma los que van acabando los demas
dcl-proc gzAguarda;
  dcl-pi *n;
    pB pointer value;
  end-pi;
  dcl-s i    int(10);
  dcl-s hay  ind inz(*on);
  dow hay;
    gzSumaTramos(pB);
    cierreEcha(%addr(gzCierre));
    hay = *off;
    for i = 1 to gzNum;
      hay = hay or gzEst(i) = GZ_BUSCA or gzEst(i) = GZ_ANDA or gzEst(i) = GZ_HECHO;
    endfor;
    hay = hay and not gzFallo;
    if hay;
      hiloEspera(%addr(gzAviso) : %addr(gzCierre));
    endif;
    cierreQuita(%addr(gzCierre));
  enddo;
end-proc;

dcl-c GZCAP16 589824;

dcl-proc gzHilo;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s suyo int(10) dim(1) based(arg);
  dcl-s nodo int(10);
  dcl-s pE   pointer;
  dcl-s e    int(20) dim(64) based(pE);
  dcl-s ep   pointer dim(64) based(pE);
  dcl-s pS8  pointer;
  dcl-s pS16 pointer inz(*null);
  dcl-s pFil pointer;
  dcl-s pM   pointer;
  dcl-s pB   pointer;
  dcl-s pJ   pointer inz(*null);
  dcl-s va   int(10) dim(1) based(pB);
  dcl-s fila int(20);
  dcl-s cap  int(20);
  nodo = suyo(1);
  cap = FZ_VENTANA + %max(524288 : (GZPRUEBA + 2) * gzPaso) + 1024;
  if nodo = 1;
    cap = FZ_VENTANA + %max(524288 : 2 * gzPaso) + 1024;
  endif;
  pE = fzNuevo(pGzEnt : gzLargo : 16);
  pS8 = reserva(cap);
  pFil = reserva(2 * gzPaso + 512 + gzVals * 2);
  pB = reserva(64 + gzVals * 8);
  pM = reserva(GZPIEZA + FZ_HOLGURA + 128);
  if pE = *null or pM = *null or pS8 = *null or pFil = *null or pB = *null;
    gzMal(*off);
    nodo = 0;
  else;
    ep(FZ_MEM) = pM;
    e(FZ_VISTO) = 0;
    va(1) = -1;
    gzVuelca(pB);            // la pone a cero
  endif;
  dow nodo > 0 and not gzFallo;
    if nodo = 1;
      ep(FZ_SAL) = pS8;
      if gzW < 8 * gzNc and gzH > 8 * gzNr;
        pJ = reservaCeros(gzPaso * 4 + 128 : 1);     // si no hay sitio, de una en una
      endif;
      gzTramo(1 : pE : 0 : pFil : pB : pJ);
      libera(pJ);
      // para lo siguiente hace falta mas sitio
      cap = FZ_VENTANA + %max(524288 : (GZPRUEBA + 2) * gzPaso) + 1024;
      libera(pS8);
      pS8 = reserva(cap);
    else;
      if pS16 = *null;
        pS16 = reserva(GZCAP16 * 2);
      endif;
      fila = -1;
      if pS16 <> *null and pS8 <> *null;
        fila = gzArranca(nodo : pE : pS16 : pS8);
      endif;
      if fila < 0;
        cierreEcha(%addr(gzCierre));
        gzEst(nodo) = GZ_NADA;
        hiloAvisaTodos(%addr(gzAviso));
        cierreQuita(%addr(gzCierre));
      else;
        gzTramo(nodo : pE : fila : pFil : pB : *null);
      endif;
    endif;
    gzSumaTramos(pB);
    nodo = 0;
    if gzSolo = *off and pS8 <> *null;
      nodo = gzRoba();
    endif;
  enddo;
  if gzSolo = *off and pB <> *null;
    gzAguarda(pB);
  endif;
  libera(pE);
  libera(pS8);
  libera(pS16);
  libera(pFil);
  libera(pM);
  libera(pB);
  return *null;
end-proc;

dcl-s gzSolo ind;            // en serie

// Una pasada con n hilos. *on si las cuentas salen y estan todas las filas.
dcl-proc gzPasada;
  dcl-pi *n ind;
    n int(10) value;
  end-pi;
  dcl-s ids  int(20) dim(MAXHILOS);
  dcl-s suyo int(10) dim(MAXHILOS);
  dcl-s a    float(8) dim(1) based(pGzAcu);
  dcl-s i    int(20);
  dcl-s k    int(20);
  dcl-s r    int(20);
  dcl-s hay  int(10) inz(0);
  dcl-s bien ind;
  avisoInicia(%addr(gzAviso) : *null);
  gzSolo = n = 1;
  cierreInicia(%addr(gzCierre) : *null);     // en macOS, uno a cero no cierra nada
  gzFallo = *off;
  gzRoto = *off;
  k = gzNr;
  k *= gzVals;
  for i = 1 to k;
    a(i) = 0;
  endfor;
  gzNum = n;
  for i = 1 to GZNODOS;
    gzVen(i) = *null;
    gzPri(i) = *null;
    gzFilas(i) = 0;
    gzFin(i) = 0;
    gzSig(i) = 0;
    gzEst(i) = GZ_NADA;
  endfor;
  for i = 1 to n;
    suyo(i) = i;
    gzEst(i) = GZ_BUSCA;
    gzIni(i) = %div(gzLargo * 8 : n) * (i - 1);
    gzVa(i) = gzIni(i);
    if i < n;
      gzSig(i) = i + 1;
    endif;
  endfor;
  gzEst(1) = GZ_ANDA;
  for i = 2 to n;
    if hiloCrear(%addr(ids(i)) : %paddr(gzHilo) : %addr(suyo(i))) <> 0;
      gzMal(*off);
      leave;
    endif;
    hay += 1;
  endfor;
  gzHilo(%addr(suyo(1)));
  for i = 2 to hay + 1;
    hiloEsperar(ids(i) : *null);
  endfor;
  // estan todas las filas, siguiendo la cadena?
  bien = not gzFallo;
  r = 0;
  i = 1;
  dow bien and i > 0 and r < gzH;
    bien = gzEst(i) = GZ_LISTO;
    r += gzFilas(i);
    i = gzFin(i);
  enddo;
  for i = 1 to gzNum;
    libera(gzVen(i));
    dow gzPri(i) <> *null;
      gzPri(i) = gzQuita(gzPri(i));
    enddo;
  endfor;
  return bien and r >= gzH;
end-proc;

// ------------------------------------------------------------------ de la imagen del PDF a la pagina

// Ponerla derecha es descomprimirla entera cada vez, y sale lo mejor posible. La que en una pagina pasa de tantos pixeles, entre todas
// las veces, se queda en una copia reducida, como si fuera girada: sale casi igual, y si no, la pagina no se acababa
dcl-c GZ_HARTA 8000000000;
dcl-s gzPix   int(20) dim(16);
dcl-s gzPixIm int(20) dim(16);             // de que imagen, mas uno

dcl-proc gzVuelve;                         // otros n pixeles de esa
  dcl-pi *n;
    im int(20) value;
    n  int(20) value;
  end-pi;
  dcl-s i int(10);
  i = %int(%rem(im : 16)) + 1;
  if gzPixIm(i) <> im + 1;
    gzPixIm(i) = im + 1;
    gzPix(i) = 0;
  endif;
  gzPix(i) = %min(gzPix(i) + n : 4 * GZ_HARTA);
end-proc;

dcl-proc gzMuchas;
  dcl-pi *n ind;
    im int(20) value;
  end-pi;
  dcl-s i int(10);
  i = %int(%rem(im : 16)) + 1;
  return gzPixIm(i) = im + 1 and gzPix(i) > GZ_HARTA;
end-proc;

// Reduce la imagen, si es de las que valen. *off si hay que ir por el camino general.
dcl-proc gzCarga;
  dcl-pi *n ind;
    im       int(20) value;
    recursos int(20) value;
  end-pi;
  dcl-s esp   int(20);
  dcl-s filtro int(20);
  dcl-s parms int(20);
  dcl-s dec   float(8) dim(6);
  dcl-s ini   int(20);
  dcl-s pred  int(10);
  dcl-s derecha ind;
  dcl-s ent   int(10) dim(1) based(pGzCol);
  dcl-s pP    pointer;
  dcl-s pes   float(4) dim(3) based(pP);
  dcl-s cor   float(8) dim(1) based(pGzCorte);
  dcl-s a     float(8) dim(1) based(pGzAcu);
  dcl-s f     float(4) dim(1) based(pGz);
  dcl-s rgb   uns(3) dim(1) based(pImRgb);
  dcl-s x1    int(10);
  dcl-s y1    int(10);
  dcl-s i     int(20);
  dcl-s j     int(20);
  dcl-s k     int(10);
  dcl-s c     int(10);
  dcl-s u     float(8);
  dcl-s v     float(8);
  dcl-s p     int(20);
  dcl-s q     int(20);
  dcl-s o     int(20);
  dcl-s n     int(10);
  dcl-s mem   float(8);
  dcl-s bien  ind;
  if esVerdad(dato(im : '/ImageMask') : *off) or imMascaraDe(im : '/SMask') >= 0 or dato(im : '/Mask') >= 0
     or ciStm <> CI_NADA or numero(dato(im : '/BitsPerComponent') : 0) <> 8;
    return *off;
  endif;
  gzW = %int(entre(numero(dato(im : '/Width') : 0) : 0 : 1000000));
  gzH = %int(entre(numero(dato(im : '/Height') : 0) : 0 : 1000000));
  if gzW < 1 or gzH < 1 or gzW * gzH < GZMINPIX;
    return *off;
  endif;
  esp = perfilado(espacio(dato(im : '/ColorSpace') : recursos) : recursos);
  if esp <> E_RGB and esp <> E_GRIS;
    return *off;
  endif;
  gzN = %si(esp = E_RGB : 3 : 1);
  filtro = dato(im : '/Filter');
  parms = dato(im : '/DecodeParms');
  if esLista(filtro);
    if elemento(filtro : 2) >= 0;
      return *off;
    endif;
    filtro = elemento(filtro : 1);
  endif;
  if esLista(parms);
    parms = elemento(parms : 1);
  endif;
  if not esNombre(filtro : '/FlateDecode') and not esNombre(filtro : '/Fl');
    return *off;
  endif;
  pred = entero(dato(parms : '/Predictor') : 1);
  gzTag = 0;
  if pred >= 10;
    gzTag = 1;
    if numero(dato(parms : '/Columns') : 1) <> gzW or numero(dato(parms : '/Colors') : 1) <> gzN
       or numero(dato(parms : '/BitsPerComponent') : 8) <> 8;
      return *off;
    endif;
  elseif pred > 1;
    return *off;
  endif;
  gzPaso = gzW * gzN + gzTag;
  for i = 1 to 3;
    dec(2 * i - 1) = 0;
    dec(2 * i) = 1;
  endfor;
  if dato(im : '/Decode') >= 0;
    if numeros(dato(im : '/Decode') : %addr(dec) : 2 * gzN) <> 2 * gzN;
      return *off;
    endif;
  endif;
  ini = sitioStream(im : gzLargo);
  if ini < 0 or gzLargo < 64;
    return *off;
  endif;
  pGzEnt = pPdf + ini;
  gzSitio = ini;
  if not fzZlib(pGzEnt : gzLargo);
    return *off;
  endif;
  // que pixeles de la pagina toca; si la imagen no va derecha, una copia mas pequena
  derecha = imInv(2) = 0 and imInv(3) = 0;
  if derecha;
    derecha = not gzMuchas(im);
    gzVuelve(im : gzW * gzH);
  endif;
  if derecha;
    // apenas se reduce: entera se tarda menos. Con un lado mucho mas reducido que el otro, no: sale menos fiel
    if gzW * gzH <= MAXPIX and gzW < 2 * imPxW and gzH < 2 * imPxH;
      return *off;
    endif;
    u = -imInv(5) / imInv(1);
    v = (1 - imInv(5)) / imInv(1);
    gzX0 = %int(entre(cSuelo(%min(u : v)) : g(G_REC + 1) : g(G_REC + 3)));
    x1 = %int(entre(cTecho(%max(u : v)) : g(G_REC + 1) : g(G_REC + 3)));
    u = -imInv(6) / imInv(4);
    v = (1 - imInv(6)) / imInv(4);
    gzY0 = %int(entre(cSuelo(%min(u : v)) : g(G_REC + 2) : g(G_REC + 4)));
    y1 = %int(entre(cTecho(%max(u : v)) : g(G_REC + 2) : g(G_REC + 4)));
  else;
    // el triple de lo que ocupa: al colocarla se vuelve a promediar. Si no caben las filas de todos los hilos, algo menos
    gzX0 = 0;
    gzY0 = 0;
    u = %max(1 : %min(3 * imPxW : GZMAXMEM / (2.0 * gzH * gzN)));
    x1 = %int(%min(gzW : %min(cTecho(%max(u : 2 * imPxW)) : GZLADO)));
    y1 = %int(%min(gzH : %min(cTecho(%max(1 : 3 * imPxH)) : GZLADO)));
    if gzW * gzH <= MAXPIX and (gzW < 2 * x1 or gzH < 2 * y1);
      return *off;
    endif;
  endif;
  gzNc = %max(x1 - gzX0 : 1);
  gzNr = %max(y1 - gzY0 : 1);
  gzVals = gzNc * gzN;
  fzPrepara();
  for i = 1 to 48;
    gzMascara(i) = 255;
    gzMascara(48 + i) = 0;
  endfor;
  o = gzVals;
  pGzCol = reserva(gzNc * 16 + o * 12);
  pGzCorte = reserva((gzNr + 2) * 8);
  pGzAcu = reserva(o * gzNr * 8);
  if pGzCol = *null or pGzCorte = *null or pGzAcu = *null;
    libera(pGzCol);
    libera(pGzCorte);
    libera(pGzAcu);
    return *off;
  endif;
  // cada columna: que trozo de la fila promedia
  for c = 0 to gzNc - 1;
    if derecha;
      u = imInv(1) * (gzX0 + c) + imInv(5);
      v = u + imInv(1);
    else;
      u = c / gzNc;
      v = (c + 1.0) / gzNc;
    endif;
    mem = entre(%min(u : v) : 0 : 1) * gzW;
    v = entre(%max(u : v) : 0 : 1) * gzW;
    u = mem;
    p = %int(%min(cSuelo(u) : gzW - 1.0));
    q = %int(%max(cTecho(v) : p + 1.0));
    if v - u < 1e-9;         // apenas la toca: el pixel de al lado
      u = p;
      v = q;
    endif;
    ent(4 * c + 1) = p * gzN;
    o = (q - p) * gzN;
    ent(4 * c + 2) = %div(o : 48);
    ent(4 * c + 3) = %rem(o : 48);
    ent(4 * c + 4) = (q - 1) * gzN;
    for k = 0 to gzN - 1;
      pP = pGzCol + gzNc * 16 + (c * gzN + k) * 12;
      pes(1) = u - p;
      pes(2) = q - v;
      pes(3) = 256 / (v - u);
    endfor;
  endfor;
  // cortes de las filas de arriba abajo de la imagen (la fila 0 es la de v = 1)
  for i = 0 to gzNr;
    if not derecha;
      v = i / gzNr;
    elseif imInv(4) < 0;
      v = 1 - (imInv(4) * (gzY0 + i) + imInv(6));
    else;
      v = 1 - (imInv(4) * (gzY0 + gzNr - i) + imInv(6));
    endif;
    cor(i + 1) = entre(v : 0 : 1) * gzH;
  endfor;
  // cuantos hilos: los tramos guardan sus filas reducidas y cada uno necesita sus memorias
  n = %max(1 : %min(numHilos : %min(MAXHILOS : %int(%div(gzLargo * 8 : GZMINROBO) + 1))));
  mem = gzVals;
  if gzTag = 0 or mem * gzH * 2 > GZMAXMEM or (GZPRUEBA + 2) * gzPaso > 67108864;
    n = 1;
  endif;
  bien = gzPasada(n);
  if not bien and n > 1 and not gzRoto;
    bien = gzPasada(1);
  endif;
  if bien and derecha;
    o = gzNc;
    pGz = reserva(o * gzNr * 12);
    bien = pGz <> *null;
  elseif bien;
    imW = gzNc;
    imH = gzNr;
    imPaso = 3;
    imPart = *on;            // a mayor tamano no vale
    pImRgb = reserva(imW * imH * 3);
    bien = pImRgb <> *null;
  endif;
  for i = 0 to gzNr - 1;
    if not bien;
      leave;
    endif;
    j = i;
    if derecha and imInv(4) > 0;
      j = gzNr - 1 - i;
    endif;
    v = cor(i + 2) - cor(i + 1);
    for c = 0 to gzNc - 1;
      for k = 1 to 3;
        u = 0;
        if v > 1e-9;
          u = a(i * gzVals + c * gzN + %min(k : gzN)) / v / 65280;
        endif;
        p = %min(k : gzN);
        u = entre(dec(2 * p - 1) + u * (dec(2 * p) - dec(2 * p - 1)) : 0 : 1);
        o = (j * gzNc + c) * 3 + k;
        if derecha;
          f(o) = u;
        else;
          rgb(o) = %int(u * 255 + 0.5);
        endif;
      endfor;
    endfor;
  endfor;
  libera(pGzCol);
  libera(pGzCorte);
  libera(pGzAcu);
  return bien;
end-proc;

// Una imagen partida en trozos: los que se tocan por un lado miden lo mismo en ese lado. Hay en estos recursos, o en los de sus
// formularios, otra del mismo ancho o del mismo alto? Si son tantos que no se pueden mirar todos, se dice que si.
dcl-c GZ_MIRADAS 2000;
dcl-s gzMiradas int(10);

dcl-proc gzOtroTrozo;
  dcl-pi *n ind;
    re    int(20) value;
    im    int(20) value;
    hondo int(10) value;
  end-pi;
  dcl-s q int(20);
  dcl-s v int(20);
  q = dato(re : '/XObject');
  if q < 0;
    return *off;
  endif;
  if pieza(pPdf : nPdf : q) <> T_ABRED;
    return *off;
  endif;
  dow pieza(pPdf : nPdf : q) = T_NOMBRE;
    gzMiradas += 1;
    if gzMiradas > GZ_MIRADAS or hondo > 20;
      return *on;
    endif;
    v = valor(q);
    if v = im;
    elseif esNombre(dato(v : '/Subtype') : '/Image');
      if numero(dato(v : '/Width') : 0) = gzW or numero(dato(v : '/Height') : 0) = gzH;
        return *on;
      endif;
    elseif esNombre(dato(v : '/Subtype') : '/Form');
      if gzOtroTrozo(dato(v : '/Resources') : im : hondo + 1);
        return *on;
      endif;
    endif;
    if not saltaValor(q);
      leave;
    endif;
  enddo;
  return *off;
end-proc;

// La que se acaba de reducir, va suelta? Si no es un trozo de otra ni la corta una caja, sus bordes pintan la parte del pixel
// que tapan, como el promedio de lo de dentro: no hay ninguna junta por la que asome el fondo.
dcl-proc gzSuelta;
  dcl-pi *n ind;
    im       int(20) value;
    recursos int(20) value;
  end-pi;
  dcl-s c int(10);
  if pGz = *null;
    return *off;
  endif;
  c = nivel * 8 - 7;
  if pRecorte(nivel) <> *null and czCaja(c) = 1;
    if czCaja(c + 1) > g(5) + %min(0 : g(1)) or czCaja(c + 2) > g(6) + %min(0 : g(4))
       or czCaja(c + 3) < g(5) + %max(0 : g(1)) or czCaja(c + 4) < g(6) + %max(0 : g(4));
      return *off;
    endif;
  endif;
  gzMiradas = 0;
  return not gzOtroTrozo(recursos : im : 0) and (recursos = pgRecursos or not gzOtroTrozo(pgRecursos : im : 0));
end-proc;

// Color de los pixeles [a, z) de la fila y
dcl-proc gzColor;
  dcl-pi *n;
    y int(10) value;
    a int(10) value;
    z int(10) value;
  end-pi;
  dcl-s fil float(4) dim(1) based(pFila);
  dcl-s f   float(4) dim(1) based(pGz);
  dcl-s x   int(10);
  dcl-s k   int(10);
  dcl-s o   int(20);
  o = entre(y - gzY0 : 0 : gzNr - 1);
  o = o * gzNc;
  for x = a to z - 1;
    k = %int(entre(x - gzX0 : 0 : gzNc - 1));
    fil(4 * x + 1) = f((o + k) * 3 + 1);
    fil(4 * x + 2) = f((o + k) * 3 + 2);
    fil(4 * x + 3) = f((o + k) * 3 + 3);
    fil(4 * x + 4) = 1;
  endfor;
end-proc;
