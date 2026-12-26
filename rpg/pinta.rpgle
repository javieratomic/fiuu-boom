**FREE
// Fiuu-Boom: pintar deprisa una fila en los casos corrientes: fusion normal, Multiply o Screen, fuera
// de un grupo knockout. Da lo mismo que el caso general de pintaFila, a los cuatro canales a la vez y
// en float(4): la opacidad de lo que se pinta es un cuarto color que siempre vale 1.

dcl-s pTapa   pointer;       // cuanto tapa cada pixel de la fila, float(4)
dcl-s nTapa   int(10);       // para cuantos hay sitio
dcl-s UNO     float(4) inz(1);
dcl-s ENTRE255 float(4) inz(0.003921568627451);

dcl-proc pintaRapida;
  dcl-pi *n ind;
    pD   pointer value;      // la fila de la capa
    pR   pointer value;      // la del recorte, o *null
    pM   pointer value;      // la de la mascara suave, o *null
    a    int(10) value;
    z    int(10) value;
    modo int(10) value;
  end-pi;
  dcl-s cob  float(4) dim(1) based(pCob);
  dcl-s ta   float(4) dim(1) based(pTapa);
  dcl-s rec  uns(3) dim(1) based(pR);
  dcl-s mas  float(4) dim(1) based(pM);
  dcl-s fil  float(4) dim(1) based(pFila);
  dcl-s al   float(4);
  dcl-s x    int(10);
  if modo > 2 or capaKo;
    return *off;
  endif;
  if ancho > nTapa;
    libera(pTapa);
    nTapa = 0;
    pTapa = reserva((ancho + 16) * 4);
    if pTapa = *null;
      return *off;
    endif;
    nTapa = ancho;
  endif;
  al = fuAlfa;
  for x = a + 1 to z;
    ta(x) = %min(cob(x) : UNO) * al;
  endfor;
  if pR <> *null;
    for x = a + 1 to z;
      ta(x) = ta(x) * (rec(x) * ENTRE255);
    endfor;
  endif;
  if pM <> *null;
    for x = a + 1 to z;
      ta(x) = ta(x) * mas(x);
    endfor;
  endif;
  if fuente = F_LISO;
    if modo = 0;
      filaLisa(pD : a : z);
    else;
      for x = a to z - 1;    // el mismo color en toda la fila
        fil(4 * x + 1) = fuR;
        fil(4 * x + 2) = fuG;
        fil(4 * x + 3) = fuB;
      endfor;
      filaFundida(pD : a : z : modo : pTapa : pFila);
    endif;
    return *on;
  endif;
  for x = a + 1 to z;
    ta(x) = ta(x) * fil(4 * x);
  endfor;
  if modo = 0;
    filaColores(pD : a : z);
  else;
    filaFundida(pD : a : z : modo : pTapa : pFila);
  endif;
  return *on;
end-proc;

dcl-c PI_BLOQUE   16;           // pixeles que se miran de una vez
dcl-c BITSUNO  1065353216;   // un 1 en float(4)

// Como es un bloque de pTapa: 0 no tapa nada, 1 lo tapa todo, 2 de todo un poco
dcl-proc comoTapa;
  dcl-pi *n int(10);
    pT pointer value;
  end-pi;
  dcl-s t uns(10) dim(PI_BLOQUE) based(pT);
  dcl-s o uns(10) inz(0);
  dcl-s y uns(10) inz(4294967295);
  dcl-s i int(10);
  for i = 1 to PI_BLOQUE;
    o = %bitor(o : t(i));
    y = %bitand(y : t(i));
  endfor;
  if o = 0;
    return 0;
  elseif o = BITSUNO and y = BITSUNO;
    return 1;
  endif;
  return 2;
end-proc;

dcl-proc filaLisa;
  dcl-pi *n;
    pD pointer value;
    a  int(10) value;
    z  int(10) value;
  end-pi;
  dcl-s d  float(4) dim(4) based(pD);
  dcl-s b  float(4) dim(64) based(pD);
  dcl-s ta float(4) dim(1) based(pTapa);
  dcl-s s  float(4) dim(4);
  dcl-s c  float(4) dim(64);            // el color, repetido en un bloque
  dcl-s f  float(4);
  dcl-s x  int(10);
  dcl-s k  int(10);
  dcl-s w  int(10);
  dcl-s cual int(10);
  s(1) = fuR;
  s(2) = fuG;
  s(3) = fuB;
  s(4) = 1;
  for k = 0 to 63;
    c(k + 1) = s(%bitand(k : 3) + 1);
  endfor;
  pD = pD + a * 16;
  x = a + 1;
  dow x <= z;
    w = %min(PI_BLOQUE : z - x + 1);
    if w = PI_BLOQUE;
      cual = comoTapa(pTapa + (x - 1) * 4);
      if cual < 2;
        if cual = 1;
          for k = 1 to 64;
            b(k) = c(k);
          endfor;
        endif;
        pD = pD + PI_BLOQUE * 16;
        x += PI_BLOQUE;
        iter;
      endif;
    endif;
    w = x + w - 1;
    for x = x to w;
      f = ta(x);
      for k = 1 to 4;
        d(k) = d(k) * (UNO - f) + f * s(k);
      endfor;
      pD = pD + 16;
    endfor;
  enddo;
end-proc;

dcl-proc filaColores;
  dcl-pi *n;
    pD pointer value;
    a  int(10) value;
    z  int(10) value;
  end-pi;
  dcl-s d  float(4) dim(4) based(pD);
  dcl-s ta float(4) dim(1) based(pTapa);
  dcl-s pS pointer;
  dcl-s c  float(4) dim(4) based(pS);
  dcl-s s  float(4) dim(4);
  dcl-s f  float(4);
  dcl-s x  int(10);
  dcl-s fin int(10);
  dcl-s k  int(10);
  dcl-s cual int(10);
  pD = pD + a * 16;
  pS = pFila + a * 16;
  x = a + 1;
  dow x <= z;
    fin = %min(x + PI_BLOQUE - 1 : z);
    if fin = x + PI_BLOQUE - 1;
      cual = comoTapa(pTapa + (x - 1) * 4);
      if cual < 2;                      // si lo tapa todo, su cuarto numero tambien es un 1
        if cual = 1;
          copia(pD : pS : PI_BLOQUE * 16);
        endif;
        pD = pD + PI_BLOQUE * 16;
        pS = pS + PI_BLOQUE * 16;
        x += PI_BLOQUE;
        iter;
      endif;
    endif;
    for x = x to fin;
      f = ta(x);
      for k = 1 to 4;
        s(k) = c(k);
      endfor;
      s(4) = UNO;
      for k = 1 to 4;
        d(k) = d(k) * (UNO - f) + f * s(k);
      endfor;
      pD = pD + 16;
      pS = pS + 16;
    endfor;
  enddo;
end-proc;

// Multiply y Screen sobre un fondo con opacidad ab y color d / ab:
// (1 - ab) s + ab B(d / ab, s), que sale (1 - ab) s + d s  y  s + d - d s
dcl-proc filaFundida;
  dcl-pi *n;
    pD   pointer value;
    a    int(10) value;
    z    int(10) value;
    modo int(10) value;
    pT   pointer value;      // lo que tapa cada pixel
    pS   pointer value;      // y su color, los dos por la x de la pagina
  end-pi;
  dcl-s d  float(4) dim(4) based(pD);
  dcl-s ta float(4) dim(1) based(pT);
  dcl-s c  float(4) dim(4) based(pS);
  dcl-s s  float(4) dim(4);
  dcl-s f  float(4);
  dcl-s ab float(4);
  dcl-s x  int(10);
  dcl-s k  int(10);
  pD = pD + a * 16;
  pS = pS + a * 16;
  for x = a + 1 to z;
    f = ta(x);
    ab = d(4);
    for k = 1 to 4;
      s(k) = c(k);
    endfor;
    s(4) = UNO;
    if modo = 1;
      for k = 1 to 4;
        d(k) = d(k) * (UNO - f) + f * ((UNO - ab) * s(k) + d(k) * s(k));
      endfor;
    else;
      for k = 1 to 4;
        d(k) = d(k) * (UNO - f) + f * (s(k) + d(k) - d(k) * s(k));
      endfor;
    endif;
    pD = pD + 16;
    pS = pS + 16;
  endfor;
end-proc;
