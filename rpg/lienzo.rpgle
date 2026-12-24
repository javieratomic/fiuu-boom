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
dcl-s liPA   pointer;
dcl-s liPB   pointer;
dcl-s liA    int(10) dim(1) based(liPA);
dcl-s liB    int(10) dim(1) based(liPB);

// Prepara la capa de una pagina de ancho x alto y la devuelve, o *null si no hay memoria
dcl-proc liNueva;
  dcl-pi *n pointer;
  end-pi;
  dcl-s n int(20);
  n = ancho;
  n = n * alto * 16;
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
  liPA = reservaCeros(alto : 4);
  liPB = reservaCeros(alto : 4);
  if liCapa = *null or liPA = *null or liPB = *null;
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
  if z <= a or liA(y + 1) <= a and liB(y + 1) >= z;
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

// Se van a pintar los pixeles [a, z) de la fila y de pCapa. *off si no hay nada que hacer: blanco sobre lo
// que sigue en blanco no cambia nada.
dcl-proc liPrepara;
  dcl-pi *n ind;
    y int(10) value;
    a int(10);
    z int(10);
  end-pi;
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
    liFila(y : a : z);
  endif;
end-proc;

dcl-proc liCaja;             // que valga todo lo que deja el recorte rectangular
  dcl-s y int(10);
  if pCapa = liCapa and numHilos > 1 and (g(G_REC + 3) - g(G_REC + 1)) * (g(G_REC + 4) - g(G_REC + 2)) > 200000;
    obra(OB_BLANCO : %int(g(G_REC + 2)) : %int(g(G_REC + 4)) : %int(g(G_REC + 3) - g(G_REC + 1)) : 16);
  elseif pCapa = liCapa;
    for y = %int(g(G_REC + 2)) to %int(g(G_REC + 4)) - 1;
      liFila(y : %int(g(G_REC + 1)) : %int(g(G_REC + 3)));
    endfor;
  endif;
end-proc;

// Lo mismo, para quien va a escribir todos los pixeles del recorte: no hace falta blanquear antes
dcl-proc liCubre;
  dcl-s y int(10);
  dcl-s a int(10);
  dcl-s z int(10);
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
  for i = a to z - 1;
    d(3 * i + 1) = %int(c(4 * i + 1) * 255 + m);
    d(3 * i + 2) = %int(c(4 * i + 2) * 255 + m);
    d(3 * i + 3) = %int(c(4 * i + 3) * 255 + m);
  endfor;
  for i = z * 3 + 1 to n * 3;
    d(i) = 255;
  endfor;
end-proc;
