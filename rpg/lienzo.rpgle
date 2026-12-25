**FREE
// Fiuu-Boom: la capa de la pagina, que se blanquea segun se pinta. En la pagina corriente queda en blanco
// la mayor parte, y blanquearla entera y pasarla entera a bytes costaba mas que dibujar lo demas.
//
// De cada fila de la capa de la pagina solo vale el intervalo [liA, liB); fuera, la fila es blanca aunque
// la memoria diga otra cosa. Quien escriba en pCapa sin pasar por pintaFila tiene que llamar antes a
// liVale() con lo que toca de cada fila, o a liCaja() si no se sale del recorte rectangular. Las capas de los grupos no van asi.

dcl-c LIGUARDA 67108864;     // la capa se guarda para la pagina siguiente si no pasa de aqui

dcl-s liCapa pointer;        // la capa de la pagina, en float(4) como todas
dcl-s liCabe int(20);        // bytes que tiene
dcl-s liAncho int(10);       // y lo que mide
dcl-s liAlto int(10);
dcl-s liPA   pointer;
dcl-s liPB   pointer;
dcl-s liA    int(10) dim(1) based(liPA);
dcl-s liB    int(10) dim(1) based(liPB);

// Donde una imagen lo tapa todo no hace falta la capa: dentro de [liA, liB), el trozo [liC, liD) de la fila esta ya
// en los bytes de la pagina, y sus colores son suma x liInv: las sumas, en liSumas o, si liT es 0, los
// mismos bytes. Si luego se pinta encima (liFila), pasa a la capa como si hubiera estado siempre alli.
dcl-s liPC   pointer;
dcl-s liC    int(10) dim(1) based(liPC);
dcl-s liPD   pointer;
dcl-s liD    int(10) dim(1) based(liPD);
dcl-s liPInv pointer;
dcl-s liInv  float(4) dim(1) based(liPInv);
dcl-s liPT   pointer;
dcl-s liT    uns(3) dim(1) based(liPT);      // colores por pixel de las sumas, 1 o 3; 0, bytes
dcl-s liSumas pointer;       // 3 uns(5) por pixel de la pagina

// Prepara la capa de una pagina de ancho x alto y la devuelve, o *null si no hay memoria
dcl-proc liNueva;
  dcl-pi *n pointer;
  end-pi;
  dcl-s n int(20);
  n = ancho;
  n = n * alto * 16;
  liAncho = ancho;
  liAlto = alto;
  if liCapa <> *null and liCabe < n;
    libera(liCapa);
    liCapa = *null;
  endif;
  if liCapa = *null;
    liCapa = reserva(n);
    liCabe = n;
  endif;
  libera(liPA);
  libera(liPB);
  libera(liPC);
  libera(liPD);
  libera(liPInv);
  libera(liPT);
  libera(liSumas);
  liSumas = *null;
  liPC = reservaCeros(alto : 4);
  liPD = reservaCeros(alto : 4);
  liPInv = reservaCeros(alto : 4);
  liPT = reservaCeros(alto : 1);
  liPA = reservaCeros(alto : 4);
  liPB = reservaCeros(alto : 4);
  if liCapa = *null or liPA = *null or liPB = *null or liPC = *null or liPD = *null or liPInv = *null or liPT = *null;
    return *null;
  endif;
  return liCapa;
end-proc;

dcl-proc liAcaba;            // la pagina ya esta
  if liCabe > LIGUARDA;
    libera(liCapa);
    liCapa = *null;
  endif;
end-proc;

dcl-proc liBlanco;           // pixeles [a, z) de una fila
  dcl-pi *n;
    pD pointer value;
    a  int(10) value;
    z  int(10) value;
  end-pi;
  dcl-s d float(4) dim(1) based(pD);
  dcl-s i int(10);
  for i = a * 4 + 1 to z * 4;
    d(i) = 1;
  endfor;
end-proc;

// Que los pixeles [a, z) de la fila y valgan
dcl-proc liFila;
  dcl-pi *n;
    y int(10) value;
    a int(10) value;
    z int(10) value;
  end-pi;
  dcl-s p pointer;
  dcl-s t int(20);
  if z <= a;
    return;
  endif;
  if a < liD(y + 1) and z > liC(y + 1);
    liACapa(y);
  endif;
  if liA(y + 1) <= a and liB(y + 1) >= z;
    return;
  endif;
  t = y;
  p = liCapa + t * ancho * 16;
  a = %bitand(a : -16);
  z = %min(%bitand(z + 15 : -16) : ancho);
  if liB(y + 1) <= liA(y + 1);
    liBlanco(p : a : z);
    liA(y + 1) = a;
    liB(y + 1) = z;
    return;
  endif;
  if a < liA(y + 1);
    liBlanco(p : a : liA(y + 1));
    liA(y + 1) = a;
  endif;
  if z > liB(y + 1);
    liBlanco(p : liB(y + 1) : z);
    liB(y + 1) = z;
  endif;
end-proc;

dcl-proc liConSumas;         // se van a poner filas con sumas
  dcl-s n int(20);
  if liSumas = *null;
    n = ancho;
    liSumas = reserva(n * alto * 6);
    if liSumas = *null;
      falla('no hay memoria para una imagen');
    endif;
  endif;
end-proc;

// El trozo que esta en bytes, a la capa
dcl-proc liACapa;
  dcl-pi *n;
    y int(10) value;
  end-pi;
  dcl-s pD pointer;
  dcl-s d  float(4) dim(1) based(pD);
  dcl-s pB pointer;
  dcl-s b  uns(3) dim(1) based(pB);
  dcl-s pS pointer;
  dcl-s s  uns(5) dim(1) based(pS);
  dcl-s i  int(20);
  dcl-s o  int(20);
  dcl-s f  float(4);
  dcl-s v  float(4);
  o = y;
  o = o * ancho;
  pD = liCapa + o * 16;
  pB = pImagen + o * 3;
  if liT(y + 1) > 0;
    pS = liSumas + o * 6;
  endif;
  f = liInv(y + 1);
  if liT(y + 1) = 0;
    for i = liC(y + 1) to liD(y + 1) - 1;
      d(4 * i + 1) = b(3 * i + 1) * f;
      d(4 * i + 2) = b(3 * i + 2) * f;
      d(4 * i + 3) = b(3 * i + 3) * f;
      d(4 * i + 4) = 1;
    endfor;
  elseif liT(y + 1) = 1;
    for i = liC(y + 1) to liD(y + 1) - 1;
      v = s(i + 1) * f;
      d(4 * i + 1) = v;
      d(4 * i + 2) = v;
      d(4 * i + 3) = v;
      d(4 * i + 4) = 1;
    endfor;
  else;
    for i = liC(y + 1) to liD(y + 1) - 1;
      d(4 * i + 1) = s(3 * i + 1) * f;
      d(4 * i + 2) = s(3 * i + 2) * f;
      d(4 * i + 3) = s(3 * i + 3) * f;
      d(4 * i + 4) = 1;
    endfor;
  endif;
  liC(y + 1) = 0;
  liD(y + 1) = 0;
end-proc;

// Pone en [a, z) de la fila y algo que lo tapa todo: pB, sus bytes; pS, las sumas de las que salen (t por pixel), o
// *null si son los mismos bytes; color = suma x inv
dcl-proc liOpaca;
  dcl-pi *n;
    y   int(10) value;
    a   int(10) value;
    z   int(10) value;
    pB  pointer value;
    pS  pointer value;
    t   int(10) value;
    inv float(4) value;
  end-pi;
  dcl-s o  int(20);
  o = y;
  o = o * ancho;
  if pS = *null;
    t = 0;
  endif;
  liEnBytes(y : a : z : t : inv);
  copia(pImagen + (o + a) * 3 : pB : aEnt64(z - a) * 3);
  if t > 0;
    copia(liSumas + o * 6 + aEnt64(a) * t * 2 : pS : aEnt64(z - a) * t * 2);
  endif;
end-proc;

// Apunta que [a, z) de la fila y pasa a estar en bytes, y lo tapa todo: quien llama los escribe despues en pImagen
dcl-proc liEnBytes;
  dcl-pi *n;
    y   int(10) value;
    a   int(10) value;
    z   int(10) value;
    t   int(10) value;
    inv float(4) value;
  end-pi;
  dcl-s p  pointer;
  dcl-s c  int(10);
  dcl-s d  int(10);
  p = liCapa + aEnt64(y) * ancho * 16;
  c = a;
  d = z;
  if liD(y + 1) > liC(y + 1) and (a > liC(y + 1) or z < liD(y + 1));     // no tapa todo lo que habia en bytes
    if liT(y + 1) = t and liInv(y + 1) = inv and a <= liD(y + 1) and z >= liC(y + 1);
      c = %min(a : liC(y + 1));
      d = %max(z : liD(y + 1));
    else;
      liACapa(y);
    endif;
  endif;
  if liB(y + 1) <= liA(y + 1);
    liA(y + 1) = a;
    liB(y + 1) = z;
  else;
    if z < liA(y + 1);
      liBlanco(p : z : liA(y + 1));
    endif;
    if a > liB(y + 1);
      liBlanco(p : liB(y + 1) : a);
    endif;
    liA(y + 1) = %min(a : liA(y + 1));
    liB(y + 1) = %max(z : liB(y + 1));
  endif;
  liC(y + 1) = c;
  liD(y + 1) = d;
  liT(y + 1) = t;
  liInv(y + 1) = inv;
end-proc;

dcl-proc liPasa;             // n pixeles de una capa, opacos, a bytes
  dcl-pi *n;
    pD pointer value;
    pO pointer value;
    n  int(10) value;
  end-pi;
  dcl-s c float(4) dim(1) based(pO);
  dcl-s d uns(3) dim(1) based(pD);
  dcl-s m float(4) inz(0.5);
  dcl-s i int(20);
  for i = 0 to n - 1;
    d(3 * i + 1) = %int(c(4 * i + 1) * 255 + m);
    d(3 * i + 2) = %int(c(4 * i + 2) * 255 + m);
    d(3 * i + 3) = %int(c(4 * i + 3) * 255 + m);
  endfor;
end-proc;

dcl-proc liPorPasar;         // pixeles por fila, de media, que quedan por pasar a bytes
  dcl-pi *n int(10);
  end-pi;
  dcl-s n int(20) inz(0);
  dcl-s y int(10);
  for y = 1 to alto;
    n += liD(y) - liC(y);
  endfor;
  return %max(ancho - %int(%div(n : alto)) : 1);
end-proc;

// Se van a pintar los pixeles [a, z) de la fila y de pCapa. *off si no hay nada que hacer: blanco sobre lo
// que sigue en blanco no cambia nada.
dcl-proc liPrepara;
  dcl-pi *n ind;
    y int(10) value;
    a int(10);
    z int(10);
  end-pi;
  if quN > 0 and quLona = pCapa;
    colaVuelca();
  endif;
  if pCapa <> liCapa;
    return *on;
  endif;
  if fuente = F_LISO and fuR = 1 and fuG = 1 and fuB = 1 and g(G_FUSION) = 0 and not capaKo;
    a = %max(a : liA(y + 1));
    z = %min(z : liB(y + 1));
    if z <= a;
      return *off;
    endif;
  endif;
  liFila(y : a : z);
  return *on;
end-proc;

// Lo mismo, si p es la capa de la pagina. Vale desde varios hilos si cada fila es de uno solo.
dcl-proc liVale;
  dcl-pi *n;
    p pointer value;
    y int(10) value;
    a int(10) value;
    z int(10) value;
  end-pi;
  if p = liCapa;
    colaVuelca();            // en un hilo no hay nada: lo pinto quien lo lanza
    liFila(y : a : z);
  elseif quN > 0;
    colaDeja();
  endif;
end-proc;

dcl-proc liCaja;             // que valga todo lo que deja el recorte rectangular
  dcl-s y int(10);
  dcl-s z int(10);
  dcl-s a int(10);
  dcl-s b int(10);
  if quLona = pCapa;
    colaVuelca();
  endif;
  if pCapa <> liCapa;
    return;
  endif;
  y = %int(g(G_REC + 2));
  z = %int(g(G_REC + 4));
  a = %int(g(G_REC + 1));
  b = %int(g(G_REC + 3));
  // las filas que ya valen: casi siempre todas, si ya se ha pasado por aqui
  dow y < z;
    if a < b and (liA(y + 1) > a or liB(y + 1) < b or (a < liD(y + 1) and b > liC(y + 1)));
      leave;
    endif;
    y += 1;
  enddo;
  if y < z and numHilos > 1 and (b - a) * (z - y) > 200000;
    obra(OB_BLANCO : y : z : b - a : 16);
    return;
  endif;
  dow y < z;
    liFila(y : a : b);
    y += 1;
  enddo;
end-proc;

// Lo mismo, para quien va a escribir todos los pixeles del recorte: no hace falta blanquear antes
dcl-proc liCubre;
  dcl-s y int(10);
  dcl-s a int(10);
  dcl-s z int(10);
  if quLona = pCapa;
    colaVuelca();
  endif;
  if pCapa <> liCapa;
    return;
  endif;
  a = %int(g(G_REC + 1));
  z = %int(g(G_REC + 3));
  for y = %int(g(G_REC + 2)) to %int(g(G_REC + 4)) - 1;
    if liB(y + 1) <= liA(y + 1) and z > a;
      liA(y + 1) = a;
      liB(y + 1) = z;
    else;
      liFila(y : a : z);
    endif;
  endfor;
end-proc;

// La fila y de la pagina, en bytes
dcl-proc liBytes;
  dcl-pi *n;
    y    int(10) value;
    pImg pointer value;
  end-pi;
  dcl-s pO pointer;
  dcl-s pD pointer;
  dcl-s c  float(4) dim(1) based(pO);
  dcl-s d  uns(3) dim(1) based(pD);
  dcl-s i  int(20);
  dcl-s a  int(20);
  dcl-s z  int(20);
  dcl-s n  int(20);
  dcl-s k  int(20);
  dcl-s t  int(20);
  dcl-s m  float(4) inz(0.5);
  n = ancho;
  t = y;
  pO = liCapa + t * n * 16;
  pD = pImg + t * n * 3;
  a = liA(y + 1);
  z = liB(y + 1);
  if z <= a;
    a = n;
    z = n;
  endif;
  for i = 1 to a * 3;
    d(i) = 255;
  endfor;
  k = z;
  if liD(y + 1) > liC(y + 1);          // lo que ya esta
    k = liC(y + 1);
  endif;
  for i = a to k - 1;
    d(3 * i + 1) = %int(c(4 * i + 1) * 255 + m);
    d(3 * i + 2) = %int(c(4 * i + 2) * 255 + m);
    d(3 * i + 3) = %int(c(4 * i + 3) * 255 + m);
  endfor;
  if k < z;
    k = liD(y + 1);
  endif;
  for i = k to z - 1;
    d(3 * i + 1) = %int(c(4 * i + 1) * 255 + m);
    d(3 * i + 2) = %int(c(4 * i + 2) * 255 + m);
    d(3 * i + 3) = %int(c(4 * i + 3) * 255 + m);
  endfor;
  for i = z * 3 + 1 to n * 3;
    d(i) = 255;
  endfor;
end-proc;
