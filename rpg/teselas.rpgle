**FREE
// Fiuu-Boom: mosaicos de mosaicos. Un patron cuyas celdas se llenan con otros patrones tiene
// demasiadas teselas para dibujarlas: aqui se pregunta, pixel a pixel, de que color es cada punto,
// bajando por los niveles con las coordenadas reducidas a la celda. Al llegar a celdas mucho mas
// pequenas que un pixel se usa el color medio de la celda, que se calcula con sus areas.
//
// El contenido de cada patron se interpreta una vez, apuntando los caminos en lugar de pintarlos.
// Solo vale si todo son rellenos y trazos opacos, de un color o de otro patron asi, y si las celdas
// no se solapan ni dejan huecos; si no, se dibuja tesela a tesela, como siempre.

dcl-c MAXNODO   512;         // patrones
dcl-c MAXPIEZA  4096;        // caminos entre todos
dcl-c PIEZAS    60;          // por patron, como mucho
dcl-c MAXLADO   2000000;     // aristas entre todos
dcl-c LADOM     256;         // el mapa de una celda tiene LADOM x LADOM casillas
dcl-c MIXTA     255;         // casilla por la que pasa un borde
dcl-c MUESTRAS  4;           // por lado (miraTextura cuenta con que son 4), en los pixeles por los que pasa un borde
dcl-c CELDAMIN  12.0;        // una celda con menos muestras de lado sale de la media por trozos
dcl-c TEXHASTA  90;          // y con menos de estas, de una textura de la celda
dcl-c TEXCELDA  64;          // lado de esa textura
dcl-c PESOMIN   0.00002;     // lo que pesa menos en el color medio no se mira

dcl-s apuntando ind;         // el interprete apunta los caminos en vez de pintar
dcl-s noApto    ind;

dcl-s nNodo    int(10);
dcl-s noPat    int(20) dim(MAXNODO);
dcl-s noPieza  int(10) dim(MAXNODO);      // primera pieza y cuantas
dcl-s noCuantas int(10) dim(MAXNODO);
dcl-s noLado   int(10) dim(MAXNODO);      // primera arista y cuantas
dcl-s noLados  int(10) dim(MAXNODO);
dcl-s noX0     float(8) dim(MAXNODO);     // /BBox
dcl-s noY0     float(8) dim(MAXNODO);
dcl-s noX1     float(8) dim(MAXNODO);
dcl-s noY1     float(8) dim(MAXNODO);
dcl-s noPx     float(8) dim(MAXNODO);     // /XStep e /YStep
dcl-s noPy     float(8) dim(MAXNODO);
dcl-s noInv    float(8) dim(3072);        // inversa de /Matrix: del contenido que lo usa al patron
dcl-s noEsc    float(8) dim(MAXNODO);     // cuanto amplia esa inversa
dcl-s noMedia  float(8) dim(1536);        // color medio
dcl-s noHecha  float(8) dim(MAXNODO);     // 0: sin calcular; -1: calculandose; o el peso con que se hizo
dcl-s noMapa   pointer dim(MAXNODO);      // pieza de cada casilla
dcl-s noDist   pointer dim(MAXNODO);      // casillas hasta un borde
dcl-s noBanda  pointer dim(MAXNODO);      // aristas de cada fila de casillas: donde empiezan...
dcl-s noLista  pointer dim(MAXNODO);      // ...y cuales
dcl-s noMedias pointer dim(MAXNODO);      // media por trozos: 16 x 16, 8 x 8... 1 x 1 (r g b)
dcl-s noTex    pointer dim(MAXNODO);      // textura de la celda: 64 x 64, 32 x 32... 1 x 1 (r g b a)
dcl-s noK      float(8) dim(8192);        // lo que hace falta al mirar un punto, junto: 16 por nodo
dcl-c K_X0      1;           // /BBox
dcl-c K_Y0      2;
dcl-c K_PX      3;           // paso, y su inverso
dcl-c K_PY      4;
dcl-c K_IPX     5;
dcl-c K_IPY     6;
dcl-c K_CX      7;           // casillas del mapa por unidad
dcl-c K_CY      8;
dcl-c K_INV     8;           // 9 a 14: inversa de /Matrix
dcl-c K_ESC     15;
dcl-c K_MIN     16;          // el menor de los pasos
dcl-s noVisto0 float(8) dim(MAXNODO);     // tamanos de muestra con que ya se ha pasado
dcl-s noVisto1 float(8) dim(MAXNODO);

dcl-s nPza     int(10);
dcl-s pzHijo   int(20) dim(MAXPIEZA);     // patron que la llena, o -1
dcl-s pzNodo   int(10) dim(MAXPIEZA);     // su nodo, cuando se sabe
dcl-s pzR      float(8) dim(MAXPIEZA);
dcl-s pzG      float(8) dim(MAXPIEZA);
dcl-s pzB      float(8) dim(MAXPIEZA);
dcl-s pzPar    ind dim(MAXPIEZA);         // regla par-impar

dcl-s pLad     pointer;      // x0 y0 x1 y1 sentido pieza, en float(8), con y0 < y1
dcl-s nLad     int(10);
dcl-s capLad   int(10);
dcl-s esLad    float(8);     // escala con que se apunta
dcl-s teVisitas int(10);

// ------------------------------------------------------------------ apuntar un patron

// Lo llama pintaCamino en lugar de pintar
dcl-proc apuntaCamino;
  dcl-pi *n;
    rellena int(10) value;
    traza   ind value;
  end-pi;
  if g(G_FUSION) <> 0 or pSuave(nivel) <> *null;
    noApto = *on;
    return;
  endif;
  if rellena > 0;
    aristasRelleno();
    apuntaPieza(G_RELL : rellena = 2);
  endif;
  if traza;
    if g(G_GROSOR) <= 0;
      noApto = *on;
      return;
    endif;
    aristasTrazo();
    if ciclo <> 1;               // guiones promediados: una pieza no guarda opacidad
      noApto = *on;
      ciclo = 1;
      return;
    endif;
    apuntaPieza(G_TRAZ : *off);
  endif;
end-proc;

dcl-proc apuntaPieza;
  dcl-pi *n;
    base int(10) value;
    par  ind value;
  end-pi;
  dcl-s a float(8) dim(1) based(pAri);
  dcl-s l float(8) dim(1) based(pLad);
  dcl-s p pointer;
  dcl-s i int(20);
  dcl-s o int(20);
  if g(base + C_ESP) = E_PATRON and g(base + C_PAT) < 0;
    return;                      // sin patron elegido no pinta
  endif;
  if g(base + C_ALFA) <> 1 or nPza >= MAXPIEZA or noCuantas(nNodo) >= PIEZAS or nLad + nAri > MAXLADO;
    noApto = *on;
    return;
  endif;
  if nLad + nAri > capLad;
    capLad = (nLad + %int(nAri)) * 2 + 1024;
    p = amplia(pLad : aEnt64(capLad) * 48);
    if p = *null;
      falla('no hay memoria para un patron');
      return;
    endif;
    pLad = p;
  endif;
  nPza += 1;
  noCuantas(nNodo) += 1;
  pzHijo(nPza) = g(base + C_PAT);
  pzNodo(nPza) = 0;
  pzPar(nPza) = par;
  pzR(nPza) = g(base + 1);
  pzG(nPza) = g(base + 2);
  pzB(nPza) = g(base + 3);
  for i = 0 to nAri - 1;
    o = (nLad + i) * 6;
    l(o + 1) = a(i * 5 + 1) / esLad;
    l(o + 2) = a(i * 5 + 2) / esLad;
    l(o + 3) = a(i * 5 + 3) / esLad;
    l(o + 4) = a(i * 5 + 4) / esLad;
    l(o + 5) = a(i * 5 + 5);
    l(o + 6) = nPza;
  endfor;
  nLad += %int(nAri);
end-proc;

// /Matrix de un patron. Las de un dibujo muy ampliado pasan de lo que admite numeros().
dcl-proc matrizPatron;
  dcl-pi *n;
    pat int(20) value;
    pM  pointer value;
  end-pi;
  dcl-s m float(8) dim(6) based(pM);
  dcl-s lista int(20);
  dcl-s q int(20);
  dcl-s i int(10);
  lista = dato(pat : '/Matrix');
  if numeros(lista : pM : 6) <> 6;
    return;
  endif;
  for i = 1 to 6;
    if %abs(m(i)) >= 1e15;
      q = elemento(lista : i);
      if pieza(pPdf : nPdf : q) = T_NUMERO;
        m(i) = tkReal;
      endif;
    endif;
  endfor;
end-proc;

// El nodo de un patron; lo apunta si es nuevo. 0 si no vale. ladoPix: pixeles que mide la celda.
dcl-proc nodoDe;
  dcl-pi *n int(10);
    pat     int(20) value;
    ladoPix float(8) value;
    prof    int(10) value;
  end-pi;
  dcl-s i     int(10);
  dcl-s n     int(10);
  dcl-s m     float(8) dim(6);
  dcl-s caja  float(8) dim(4);
  dcl-s bAn   float(8) dim(6);
  dcl-s datos pointer;
  dcl-s tam   int(20);
  dcl-s px1   float(8);
  dcl-s py1   float(8);
  dcl-s det   float(8);
  dcl-s gx    pointer;
  dcl-s gy    pointer;
  dcl-s gm    pointer;
  dcl-s gn    int(20);
  dcl-s gc    int(20);
  dcl-s koAn  ind;
  dcl-s scAn  ind;
  dcl-s ocAn  int(10);
  dcl-s wAn   int(10);
  dcl-s hAn   int(10);
  for i = 1 to nNodo;
    if noPat(i) = pat;
      return i;
    endif;
  endfor;
  m(1) = 1;
  m(4) = 1;
  matrizPatron(pat : %addr(m));
  px1 = %abs(numero(dato(pat : '/XStep') : 0));
  py1 = %abs(numero(dato(pat : '/YStep') : 0));
  if nNodo >= MAXNODO or prof > 12 or numero(dato(pat : '/PatternType') : 0) <> 1
     or numero(dato(pat : '/PaintType') : 1) <> 1
     or numeros(dato(pat : '/BBox') : %addr(caja) : 4) <> 4 or dato(pat : '/Resources') < 0;
    return 0;
  endif;
  // celdas que no se solapan; y en los de dentro, tampoco huecos (se mira al calcular la media)
  if not (caja(3) > caja(1)) or not (caja(4) > caja(2)) or caja(3) - caja(1) > px1 * 1.000000001
     or caja(4) - caja(2) > py1 * 1.000000001 or px1 > 1e9 or py1 > 1e9 or px1 < 1e-9 or py1 < 1e-9;
    return 0;
  endif;
  det = m(1) * m(4) - m(2) * m(3);
  if not (%abs(det) > 1e-200 and %abs(det) < 1e200);
    return 0;
  endif;
  nNodo += 1;
  n = nNodo;
  noPat(n) = pat;
  noX0(n) = caja(1);
  noY0(n) = caja(2);
  noX1(n) = caja(3);
  noY1(n) = caja(4);
  noPx(n) = px1;
  noPy(n) = py1;
  i = (n - 1) * 6;
  noInv(i + 1) = m(4) / det;
  noInv(i + 2) = -m(2) / det;
  noInv(i + 3) = -m(3) / det;
  noInv(i + 4) = m(1) / det;
  noInv(i + 5) = (m(3) * m(6) - m(4) * m(5)) / det;
  noInv(i + 6) = (m(2) * m(5) - m(1) * m(6)) / det;
  noEsc(n) = 1 / %sqrt(%abs(det));
  noHecha(n) = 0;
  noVisto0(n) = 1e300;
  noVisto1(n) = -1;
  noPieza(n) = nPza + 1;
  noCuantas(n) = 0;
  noLado(n) = nLad;
  noMapa(n) = *null;
  noDist(n) = *null;
  noBanda(n) = *null;
  noLista(n) = *null;
  noMedias(n) = *null;
  noTex(n) = *null;
  i = (n - 1) * 16;
  noK(i + K_X0) = caja(1);
  noK(i + K_Y0) = caja(2);
  noK(i + K_PX) = px1;
  noK(i + K_PY) = py1;
  noK(i + K_IPX) = 1 / px1;
  noK(i + K_IPY) = 1 / py1;
  noK(i + K_CX) = LADOM / (caja(3) - caja(1));
  noK(i + K_CY) = LADOM / (caja(4) - caja(2));
  copia(%addr(noK) + (i + K_INV) * 8 : %addr(noInv) + (n - 1) * 48 : 48);
  noK(i + K_ESC) = noEsc(n);
  noK(i + K_MIN) = %min(px1 : py1);
  datos = leeStream(pat : tam);
  if datos = *null;
    return 0;
  endif;
  // el contenido usa su propio camino y su matriz, y una pagina que no se toca
  gx = pCx;
  gy = pCy;
  gm = pCm;
  gn = nCam;
  gc = capCam;
  pCx = *null;
  pCy = *null;
  pCm = *null;
  nCam = 0;
  capCam = 0;
  koAn = capaKo;
  scAn = sinColor;
  ocAn = oculto;
  wAn = ancho;
  hAn = alto;
  copia(%addr(bAn) : %addr(matBase) : 48);
  capaKo = *off;
  sinColor = *off;
  apuntando = *on;
  // las curvas se parten segun lo grande que se vea la celda
  esLad = entre(ladoPix : 250 : 20000) / %max(px1 : py1);
  if apilaLimpio(*off);
    for i = 1 to 6;
      g(i) = 0;
    endfor;
    g(1) = esLad;
    g(4) = esLad;
    copia(%addr(matBase) : %addr(g) : 48);
    contenido(datos : tam : dato(pat : '/Resources') : prof + 1);
    desapila();
  endif;
  apuntando = *off;
  libera(datos);
  libera(pCx);
  libera(pCy);
  libera(pCm);
  pCx = gx;
  pCy = gy;
  pCm = gm;
  nCam = gn;
  capCam = gc;
  capaKo = koAn;
  sinColor = scAn;
  oculto = ocAn;
  copia(%addr(matBase) : %addr(bAn) : 48);
  noLados(n) = nLad - noLado(n);
  if noApto or pError <> *null;
    return 0;
  endif;
  return n;
end-proc;

// ------------------------------------------------------------------ color medio
// Entre dos alturas seguidas en las que empieza, acaba o se cruza alguna arista, lo que ocupa cada
// pieza en horizontal cambia en linea recta: su area es lo que ocupa a media altura por el alto.

dcl-s pMeA pointer;          // alturas
dcl-s pMeC pointer;          // cortes: x, arista
dcl-s capMe int(10);

dcl-proc ordenaPares;        // n numeros, cada paso numeros (Shell, por el primero de cada grupo de 2)
  dcl-pi *n;
    pA   pointer value;
    n    int(10) value;
  end-pi;
  dcl-s c  float(8) dim(1) based(pA);
  dcl-s h  int(10) inz(1);
  dcl-s i  int(10);
  dcl-s j  int(10);
  dcl-s x  float(8);
  dcl-s s  float(8);
  dow h < n;
    h = h * 3 + 1;
  enddo;
  dow h > 1;
    h = %div(h : 3);
    for i = h + 1 to n;
      x = c(2 * i - 1);
      s = c(2 * i);
      j = i;
      dow j > h and c(%max(2 * (j - h) - 1 : 1)) > x;
        c(2 * j - 1) = c(2 * (j - h) - 1);
        c(2 * j) = c(2 * (j - h));
        j -= h;
      enddo;
      c(2 * j - 1) = x;
      c(2 * j) = s;
    endfor;
  enddo;
end-proc;

// Cortes de las nAct aristas de act (numeradas desde 0) a la altura y, en orden: en pMeC
dcl-proc cortesA;
  dcl-pi *n;
    pAct pointer value;
    nAct int(10) value;
    y    float(8) value;
  end-pi;
  dcl-s act int(10) dim(1) based(pAct);
  dcl-s c   float(8) dim(1) based(pMeC);
  dcl-s pL  pointer;
  dcl-s l   float(8) dim(6) based(pL);
  dcl-s i   int(10);
  for i = 1 to nAct;
    pL = pLad + aEnt64(act(i)) * 48;
    c(2 * i - 1) = l(1) + (y - l(2)) * ((l(3) - l(1)) / (l(4) - l(2)));
    c(2 * i) = act(i);
  endfor;
  ordenaPares(pMeC : nAct);
end-proc;

// Pieza que se ve (de 1 a cuantas, o 0) con esas vueltas de cada una
dcl-proc laDeArriba;
  dcl-pi *n int(10);
    n  int(10) value;
    pV pointer value;
  end-pi;
  dcl-s v int(10) dim(PIEZAS) based(pV);
  dcl-s i int(10);
  for i = noCuantas(n) downto 1;
    if v(i) <> 0;
      if not pzPar(noPieza(n) + i - 1) or %bitand(v(i) : 1) <> 0;
        return i;
      endif;
    endif;
  endfor;
  return 0;
end-proc;

// Suma lo que se ve de cada pieza entre las alturas y0 e y1, en area(0 a cuantas)
dcl-proc sumaAreas;
  dcl-pi *n;
    n     int(10) value;
    pAct  pointer value;     // aristas que cruzan toda la franja
    nAct  int(10) value;
    y0    float(8) value;
    y1    float(8) value;
    pArea pointer value;
    prof  int(10) value;
  end-pi;
  dcl-s pL   pointer;
  dcl-s l    float(8) dim(6) based(pL);
  dcl-s c    float(8) dim(1) based(pMeC);
  dcl-s area float(8) dim(1) based(pArea);
  dcl-s v    int(10) dim(PIEZAS);
  dcl-s i    int(10);
  dcl-s k    int(10);
  dcl-s q    int(10);
  dcl-s x    float(8);
  dcl-s ant  float(8);
  dcl-s xa   float(8);
  dcl-s xb   float(8);
  dcl-s aa   float(8) inz(-1e300);
  dcl-s ab   float(8) inz(-1e300);
  dcl-s tol  float(8);
  cortesA(pAct : nAct : (y0 + y1) / 2);
  tol = noPx(n) * 1e-9;
  if prof < 5;
    for i = 1 to nAct;
      pL = pLad + aEnt64(%int(c(2 * i))) * 48;
      x = (l(3) - l(1)) / (l(4) - l(2));
      xa = l(1) + (y0 - l(2)) * x;
      xb = l(1) + (y1 - l(2)) * x;
      if xa < aa - tol or xb < ab - tol;     // se cruzan dentro: por mitades
        sumaAreas(n : pAct : nAct : y0 : (y0 + y1) / 2 : pArea : prof + 1);
        sumaAreas(n : pAct : nAct : (y0 + y1) / 2 : y1 : pArea : prof + 1);
        return;
      endif;
      aa = xa;
      ab = xb;
    endfor;
  endif;
  ant = noX0(n);
  q = 0;
  for i = 1 to nAct + 1;
    x = noX1(n);
    if i <= nAct;
      x = entre(c(%min(2 * i - 1 : 2 * nAct)) : noX0(n) : noX1(n));
    endif;
    if x > ant;
      area(q + 1) = area(q + 1) + (x - ant) * (y1 - y0);
      ant = x;
    endif;
    if i <= nAct;
      pL = pLad + aEnt64(%int(c(2 * i))) * 48;
      k = %int(l(6)) - noPieza(n) + 1;
      v(k) = v(k) + %int(l(5));
      q = laDeArriba(n : %addr(v));
    endif;
  endfor;
end-proc;

// Alturas entre las que mirar el nodo n en [y0, y1], en pMeA: devuelve cuantas
dcl-proc alturas;
  dcl-pi *n int(10);
    pAct pointer value;          // aristas que tocan la franja
    nAct int(10) value;
    y0   float(8) value;
    y1   float(8) value;
  end-pi;
  dcl-s act int(10) dim(1) based(pAct);
  dcl-s a   float(8) dim(1) based(pMeA);
  dcl-s pL  pointer;
  dcl-s l   float(8) dim(6) based(pL);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s n   int(10) inz(2);
  dcl-s tol float(8);
  tol = (y1 - y0) * 1e-9;
  a(1) = y0;
  a(3) = y1;
  for i = 1 to nAct;
    pL = pLad + aEnt64(act(i)) * 48;
    if l(2) > y0 + tol and l(2) < y1 - tol;
      n += 1;
      a(2 * n - 1) = l(2);
    endif;
    if l(4) > y0 + tol and l(4) < y1 - tol;
      n += 1;
      a(2 * n - 1) = l(4);
    endif;
  endfor;
  ordenaPares(pMeA : n);
  j = 1;
  for i = 2 to n;
    if a(2 * i - 1) > a(2 * j - 1) + tol;
      j += 1;
      a(2 * j - 1) = a(2 * i - 1);
    endif;
  endfor;
  return j;
end-proc;

// De las nAct aristas, las que cruzan entera la franja [y0, y1]: a pB
dcl-proc lasQueCruzan;
  dcl-pi *n int(10);
    pAct pointer value;
    nAct int(10) value;
    y0   float(8) value;
    y1   float(8) value;
    pB   pointer value;
  end-pi;
  dcl-s act int(10) dim(1) based(pAct);
  dcl-s b   int(10) dim(1) based(pB);
  dcl-s pL  pointer;
  dcl-s l   float(8) dim(6) based(pL);
  dcl-s i   int(10);
  dcl-s n   int(10) inz(0);
  dcl-s ym  float(8);
  ym = (y0 + y1) / 2;
  for i = 1 to nAct;
    pL = pLad + aEnt64(act(i)) * 48;
    if l(2) < ym and l(4) > ym;
      n += 1;
      b(n) = act(i);
    endif;
  endfor;
  return n;
end-proc;

dcl-proc sitioMedias;        // sitio para trabajar con m aristas
  dcl-pi *n ind;
    m int(10) value;
  end-pi;
  if m + 8 > capMe;
    libera(pMeA);
    libera(pMeC);
    capMe = m * 2 + 1024;
    pMeA = reserva(aEnt64(capMe) * 40);
    pMeC = reserva(aEnt64(capMe) * 16);
    if pMeA = *null or pMeC = *null;
      capMe = 0;
      falla('no hay memoria para un patron');
      return *off;
    endif;
  endif;
  return *on;
end-proc;

// Color medio de la celda de n, que pesa eso en lo que se quiere saber. *off si no vale.
dcl-proc mediaDe;
  dcl-pi *n ind;
    n    int(10) value;
    pesa float(8) value;
    prof int(10) value;
  end-pi;
  dcl-s area float(8) dim(61);
  dcl-s cor  float(8) dim(3);
  dcl-s a    float(8) dim(1) based(pMeA);
  dcl-s pAct pointer;
  dcl-s act  int(10) dim(1) based(pAct);
  dcl-s i    int(10);
  dcl-s k    int(10);
  dcl-s c    int(10);
  dcl-s h    int(10);
  dcl-s m    int(10);
  dcl-s f    float(8);
  dcl-s total float(8);
  if noHecha(n) < 0 or prof > 600;
    return *off;                 // un patron que se contiene a si mismo
  endif;
  if noHecha(n) > 0 and pesa <= 10 * noHecha(n);
    return *on;
  endif;
  noHecha(n) = -1;
  m = noLados(n);
  pAct = reserva(aEnt64(m + 1) * 8);
  if pAct = *null or not sitioMedias(m);
    return *off;
  endif;
  for i = 1 to m;
    act(i) = noLado(n) + i - 1;
  endfor;
  h = alturas(pAct : m : noY0(n) : noY1(n));
  for i = 1 to h - 1;
    k = lasQueCruzan(pAct : m : a(2 * i - 1) : a(2 * i + 1) : pAct + aEnt64(m + 1) * 4);
    sumaAreas(n : pAct + aEnt64(m + 1) * 4 : k : a(2 * i - 1) : a(2 * i + 1) : %addr(area) : 0);
  endfor;
  libera(pAct);
  total = noPx(n) * noPy(n);
  if prof > 0 and area(1) + total - (noX1(n) - noX0(n)) * (noY1(n) - noY0(n)) > total * 1e-6;
    return *off;                 // por el hueco se veria lo de debajo
  endif;
  for i = 1 to noCuantas(n);
    f = area(i + 1) / total;
    if f <= 0;
      iter;
    endif;
    k = noPieza(n) + i - 1;
    if pzHijo(k) < 0;
      cor(1) = cor(1) + f * pzR(k);
      cor(2) = cor(2) + f * pzG(k);
      cor(3) = cor(3) + f * pzB(k);
    elseif f * pesa < PESOMIN;
      for c = 1 to 3;
        cor(c) = cor(c) + f * 0.5;
      endfor;
    else;
      if not hijoDe(k : 0) or not mediaDe(pzNodo(k) : f * pesa : prof + 1);
        return *off;
      endif;
      for c = 1 to 3;
        cor(c) = cor(c) + f * noMedia((pzNodo(k) - 1) * 3 + c);
      endfor;
    endif;
  endfor;
  for c = 1 to 3;
    noMedia((n - 1) * 3 + c) = cor(c);
  endfor;
  noHecha(n) = pesa;
  return *on;
end-proc;

// Deja en pzNodo el nodo del patron que llena la pieza k
dcl-proc hijoDe;
  dcl-pi *n ind;
    k       int(10) value;
    ladoPix float(8) value;
  end-pi;
  if pzNodo(k) = 0;
    pzNodo(k) = nodoDe(pzHijo(k) : ladoPix : 0);
  endif;
  return pzNodo(k) > 0;
end-proc;

// ------------------------------------------------------------------ mapa y medias por trozos

// Mapa de la celda: en cada casilla, la pieza que se ve en toda ella, o MIXTA; cuantas casillas hay
// hasta la mixta mas cercana; y las aristas que pasan por cada fila
dcl-proc mapaDe;
  dcl-pi *n ind;
    n int(10) value;
  end-pi;
  dcl-s pMa   pointer;
  dcl-s mapa  uns(3) dim(65536) based(pMa);
  dcl-s pBa   pointer;
  dcl-s banda int(10) dim(257) based(pBa);
  dcl-s pLi   pointer;
  dcl-s lista int(10) dim(1) based(pLi);
  dcl-s a     float(8) dim(1) based(pMeA);
  dcl-s c     float(8) dim(1) based(pMeC);
  dcl-s pL    pointer;
  dcl-s l     float(8) dim(6) based(pL);
  dcl-s pAct  pointer;
  dcl-s v     int(10) dim(PIEZAS);
  dcl-s ini   int(10) dim(258);
  dcl-s alt   float(8) dim(128);
  dcl-s i     int(10);
  dcl-s j     int(10);
  dcl-s k     int(10);
  dcl-s f     int(10);
  dcl-s f0    int(10);
  dcl-s f1    int(10);
  dcl-s h     int(10);
  dcl-s q     int(10);
  dcl-s x     int(10);
  dcl-s x0    int(10);
  dcl-s x1    int(10);
  dcl-s nAct  int(10);
  dcl-s total int(20) inz(0);
  dcl-s escX  float(8);
  dcl-s escY  float(8);
  dcl-s y0    float(8);
  dcl-s y1    float(8);
  dcl-s xa    float(8);
  dcl-s xb    float(8);
  dcl-s pend  float(8);
  escX = LADOM / (noX1(n) - noX0(n));
  escY = LADOM / (noY1(n) - noY0(n));
  // reparto de aristas por filas, las de las piezas de arriba primero
  for i = 0 to noLados(n) - 1;
    pL = pLad + aEnt64(noLado(n) + i) * 48;
    if l(4) > noY0(n) and l(2) < noY1(n);
      f0 = %int(entre((l(2) - noY0(n)) * escY - 1e-6 : 0 : LADOM - 1));
      f1 = %int(entre((l(4) - noY0(n)) * escY + 1e-6 : 0 : LADOM - 1));
      total += f1 - f0 + 1;
      for f = f0 to f1;
        ini(f + 2) = ini(f + 2) + 1;
      endfor;
    endif;
  endfor;
  if total > 20000000;
    return *off;
  endif;
  noMapa(n) = reservaCeros(65536 : 1);
  noBanda(n) = reserva(257 * 4);
  noLista(n) = reserva((total + 1) * 4);
  if noMapa(n) = *null or noBanda(n) = *null or noLista(n) = *null;
    falla('no hay memoria para un patron');
    return *off;
  endif;
  pMa = noMapa(n);
  pBa = noBanda(n);
  pLi = noLista(n);
  for f = 1 to LADOM;
    ini(f + 1) = ini(f + 1) + ini(f);
  endfor;
  for f = 1 to LADOM + 1;
    banda(f) = ini(f);
  endfor;
  k = 0;
  for i = noLados(n) - 1 downto 0;
    pL = pLad + aEnt64(noLado(n) + i) * 48;
    if l(4) > noY0(n) and l(2) < noY1(n);
      f0 = %int(entre((l(2) - noY0(n)) * escY - 1e-6 : 0 : LADOM - 1));
      f1 = %int(entre((l(4) - noY0(n)) * escY + 1e-6 : 0 : LADOM - 1));
      for f = f0 to f1;
        ini(f + 1) = ini(f + 1) + 1;
        lista(ini(f + 1)) = noLado(n) + i;
      endfor;
    endif;
  endfor;
  for f = 0 to LADOM - 1;
    k = %max(k : banda(f + 2) - banda(f + 1));
  endfor;
  pAct = reserva(aEnt64(k + 1) * 4);
  if pAct = *null or not sitioMedias(k);
    return *off;
  endif;
  for f = 0 to LADOM - 1;
    y0 = noY0(n) + f / escY;
    y1 = noY0(n) + (f + 1) / escY;
    k = banda(f + 2) - banda(f + 1);
    h = alturas(pLi + aEnt64(banda(f + 1)) * 4 : k : y0 : y1);
    if h > 128;
      for x = 1 to LADOM;        // demasiado detalle: que se mire punto a punto
        mapa(f * LADOM + x) = MIXTA;
      endfor;
      iter;
    endif;
    for j = 1 to h;
      alt(j) = a(2 * j - 1);
    endfor;
    for j = 1 to h - 1;
      nAct = lasQueCruzan(pLi + aEnt64(banda(f + 1)) * 4 : k : alt(j) : alt(j + 1) : pAct);
      cortesA(pAct : nAct : (alt(j) + alt(j + 1)) / 2);
      for i = 1 to PIEZAS;
        v(i) = 0;
      endfor;
      x0 = 0;
      q = 0;
      for i = 1 to nAct + 1;
        x1 = LADOM;
        if i <= nAct;
          x1 = %int(entre((c(%min(2 * i - 1 : 2 * nAct)) - noX0(n)) * escX + 0.5 : 0 : LADOM));
        endif;
        for x = x0 + 1 to x1;
          if j = 1;
            mapa(f * LADOM + x) = q;
          elseif mapa(f * LADOM + x) <> q;
            mapa(f * LADOM + x) = MIXTA;
          endif;
        endfor;
        x0 = %max(x0 : x1);
        if i <= nAct;
          pL = pLad + aEnt64(%int(c(2 * i))) * 48;
          x = %int(l(6)) - noPieza(n) + 1;
          v(x) = v(x) + %int(l(5));
          q = laDeArriba(n : %addr(v));
        endif;
      endfor;
    endfor;
    // por donde pasa una arista
    for i = banda(f + 1) + 1 to banda(f + 2);
      pL = pLad + aEnt64(lista(i)) * 48;
      pend = (l(3) - l(1)) / (l(4) - l(2));
      xa = l(1) + (%max(y0 : l(2)) - l(2)) * pend;
      xb = l(1) + (%min(y1 : l(4)) - l(2)) * pend;
      x0 = %int(entre((%min(xa : xb) - noX0(n)) * escX - 1e-6 : 0 : LADOM - 1));
      x1 = %int(entre((%max(xa : xb) - noX0(n)) * escX + 1e-6 : 0 : LADOM - 1));
      if (%max(xa : xb) - noX0(n)) * escX > -1e-6 and (%min(xa : xb) - noX0(n)) * escX < LADOM + 1e-6;
        for x = x0 + 1 to x1 + 1;
          mapa(f * LADOM + x) = MIXTA;
        endfor;
      endif;
    endfor;
  endfor;
  libera(pAct);
  return distancias(n);
end-proc;

dcl-proc distancias;
  dcl-pi *n ind;
    n int(10) value;
  end-pi;
  dcl-s pMa  pointer;
  dcl-s pDi  pointer;
  dcl-s mapa uns(3) dim(65536) based(pMa);
  dcl-s d    uns(3) dim(65536) based(pDi);
  dcl-s x    int(10);
  dcl-s y    int(10);
  dcl-s i    int(10);
  dcl-s v    int(10);
  noDist(n) = reservaCeros(65536 : 1);
  if noDist(n) = *null;
    falla('no hay memoria para un patron');
    return *off;
  endif;
  pMa = noMapa(n);
  pDi = noDist(n);
  // fuera de la celda y en las mixtas, 0; cada casilla, una mas que la menor de sus ocho vecinas
  for y = 1 to LADOM;
    for x = 1 to LADOM;
      i = (y - 1) * LADOM + x;
      if mapa(i) <> MIXTA;
        if x = 1 or x = LADOM or y = 1 or y = LADOM;
          d(i) = 1;
        else;
          v = %min(d(i - 1) : d(i - LADOM));
          v = %min(v : %min(d(i - LADOM - 1) : d(i - LADOM + 1)));
          d(i) = %min(v + 1 : 255);
        endif;
      endif;
    endfor;
  endfor;
  for y = LADOM - 1 downto 2;
    for x = LADOM - 1 downto 2;
      i = (y - 1) * LADOM + x;
      if d(i) > 1;
        v = %min(d(i + 1) : d(i + LADOM));
        v = %min(v : %min(d(i + LADOM - 1) : d(i + LADOM + 1)));
        d(i) = %min(v + 1 : d(i));
      endif;
    endfor;
  endfor;
  return *on;
end-proc;

// Color medio de cada trozo de la celda: 16 x 16, 8 x 8, 4 x 4, 2 x 2 y 1 x 1, seguidos (r g b)
dcl-proc mediasDe;
  dcl-pi *n ind;
    n int(10) value;
  end-pi;
  dcl-s pT    pointer;
  dcl-s t     float(4) dim(1023) based(pT);
  dcl-s c     float(8) dim(1) based(pMeC);
  dcl-s pL    pointer;
  dcl-s l     float(8) dim(6) based(pL);
  dcl-s pAct  pointer;
  dcl-s act   int(10) dim(1) based(pAct);
  dcl-s v     int(10) dim(PIEZAS);
  dcl-s cor   float(8) dim(183);       // color de cada pieza
  dcl-s i     int(10);
  dcl-s j     int(10);
  dcl-s k     int(10);
  dcl-s q     int(10);
  dcl-s f     int(10);
  dcl-s m     int(10);
  dcl-s x     int(10);
  dcl-s y     int(10);
  dcl-s o     int(10);
  dcl-s w     int(10);
  dcl-s x0    float(8);
  dcl-s x1    float(8);
  dcl-s yy    float(8);
  dcl-s z     float(8);
  dcl-c FILAS 64;
  if noMedias(n) <> *null;
    return *on;
  endif;
  if not mediaDe(n : 1 : 1);
    return *off;
  endif;
  noMedias(n) = reservaCeros(1023 : 4);
  m = noLados(n);
  pAct = reserva(aEnt64(m + 1) * 8);
  if noMedias(n) = *null or pAct = *null or not sitioMedias(m);
    falla('no hay memoria para un patron');
    return *off;
  endif;
  pT = noMedias(n);
  for i = 1 to m;
    act(i) = noLado(n) + i - 1;
  endfor;
  for i = 1 to noCuantas(n);
    k = noPieza(n) + i - 1;
    cor(3 * i + 1) = pzR(k);
    cor(3 * i + 2) = pzG(k);
    cor(3 * i + 3) = pzB(k);
    if pzHijo(k) >= 0;
      if pzNodo(k) = 0;
        for j = 1 to 3;
          cor(3 * i + j) = 0.5;      // no se ve, o no pesaba
        endfor;
      else;
        for j = 1 to 3;
          cor(3 * i + j) = noMedia((pzNodo(k) - 1) * 3 + j);
        endfor;
      endif;
    endif;
  endfor;
  for f = 0 to FILAS - 1;
    yy = noY0(n) + (f + 0.5) * (noY1(n) - noY0(n)) / FILAS;
    k = lasQueCruzan(pAct : m : yy : yy : pAct + aEnt64(m + 1) * 4);
    cortesA(pAct + aEnt64(m + 1) * 4 : k : yy);
    for i = 1 to PIEZAS;
      v(i) = 0;
    endfor;
    q = 0;
    x0 = 0;
    for i = 1 to k + 1;
      x1 = 16;
      if i <= k;
        x1 = entre((c(%min(2 * i - 1 : 2 * k)) - noX0(n)) / (noX1(n) - noX0(n)) * 16 : 0 : 16);
      endif;
      dow x0 < x1;
        x = %min(%int(x0) : 15);
        z = %min(x1 : x + 1);
        o = (%div(f : 4) * 16 + x) * 3;
        for j = 1 to 3;
          t(o + j) = t(o + j) + (z - x0) * cor(3 * q + j) / 4;
        endfor;
        x0 = z;
      enddo;
      if i <= k;
        pL = pLad + aEnt64(%int(c(2 * i))) * 48;
        x = %int(l(6)) - noPieza(n) + 1;
        v(x) = v(x) + %int(l(5));
        q = laDeArriba(n : %addr(v));
      endif;
    endfor;
  endfor;
  libera(pAct);
  o = 0;
  w = 16;
  dow w > 1;
    m = o + w * w * 3;
    for y = 0 to %div(w : 2) - 1;
      for x = 0 to %div(w : 2) - 1;
        k = o + (2 * y * w + 2 * x) * 3;
        for j = 1 to 3;
          t(m + (y * %div(w : 2) + x) * 3 + j) =
            (t(k + j) + t(k + 3 + j) + t(k + 3 * w + j) + t(k + 3 * w + 3 + j)) / 4;
        endfor;
      endfor;
    endfor;
    o = m;
    w = %div(w : 2);
  enddo;
  return *on;
end-proc;

// ------------------------------------------------------------------ preparar lo que se va a ver

// Prepara el nodo n, visto con muestras cada s unidades suyas, y los que se ven dentro
dcl-proc prepara;
  dcl-pi *n ind;
    n    int(10) value;
    s    float(8) value;
    prof int(10) value;
  end-pi;
  dcl-s i int(10);
  dcl-s k int(10);
  teVisitas += 1;
  if teVisitas > 20000 or prof > 100;
    return *off;
  endif;
  if s >= noVisto0(n) and s <= noVisto1(n);
    return *on;
  endif;
  noVisto0(n) = %min(noVisto0(n) : s * 0.999999);
  noVisto1(n) = %max(noVisto1(n) : s * 1.000001);
  if %min(noPx(n) : noPy(n)) < s * CELDAMIN;
    return *on;                  // la media por trozos se calcula despues
  endif;
  if %min(noPx(n) : noPy(n)) < s * TEXHASTA;
    s = %min(noPx(n) : noPy(n)) / TEXCELDA;     // lo que piden los trozos de su textura
  endif;
  if noMapa(n) = *null;
    if not mapaDe(n);
      return *off;
    endif;
  endif;
  for i = 1 to noCuantas(n);
    k = noPieza(n) + i - 1;
    if pzHijo(k) >= 0;
      if not hijoDe(k : 1000);
        return *off;
      endif;
      if not prepara(pzNodo(k) : s * noEsc(pzNodo(k)) : prof + 1);
        return *off;
      endif;
    endif;
  endfor;
  return *on;
end-proc;

// ------------------------------------------------------------------ mirar un punto

dcl-s teNodo  int(10);           // donde empiezan a mirar todos los pixeles
dcl-s teX     float(8);          // sitio, en ese nodo, del centro del pixel (teRx, teRy)
dcl-s teY     float(8);
dcl-s teRx    int(10);
dcl-s teRy    int(10);
dcl-s teUx    float(8);          // un pixel a la derecha
dcl-s teUy    float(8);
dcl-s teVx    float(8);          // y uno hacia abajo
dcl-s teVy    float(8);
dcl-s teS     float(8);          // y lo que hay entre dos muestras
dcl-s teI     float(4) dim(16);  // las 4 x 4 muestras de un pixel, desde su centro
dcl-s teJ     float(4) dim(16);
dcl-s teX0    int(10);
dcl-s teX1    int(10);
dcl-s teCapa  pointer;

// Pieza que se ve en el punto (x, y) de la celda, cuando su casilla (de la fila f) es mixta
dcl-proc piezaEn;
  dcl-pi *n int(10);
    n int(10) value;
    x float(8) value;
    y float(8) value;
    f int(10) value;
  end-pi;
  dcl-s pBa   pointer;
  dcl-s banda int(10) dim(257) based(pBa);
  dcl-s pLi   pointer;
  dcl-s lista int(10) dim(1) based(pLi);
  dcl-s pL    pointer;
  dcl-s l     float(8) dim(6) based(pL);
  dcl-s i     int(10);
  dcl-s v     int(10) inz(0);
  dcl-s p     float(8) inz(0);
  pBa = noBanda(n);
  pLi = noLista(n);
  for i = banda(f + 1) + 1 to banda(f + 2);
    pL = pLad + aEnt64(lista(i)) * 48;
    if l(6) <> p;
      if v <> 0;
        if not pzPar(%int(p)) or %bitand(v : 1) <> 0;
          return %int(p) - noPieza(n) + 1;
        endif;
      endif;
      p = l(6);
      v = 0;
    endif;
    if l(2) <= y and l(4) > y;
      if l(1) + (y - l(2)) * ((l(3) - l(1)) / (l(4) - l(2))) <= x;
        v += %int(l(5));
      endif;
    endif;
  endfor;
  if v <> 0;
    if not pzPar(%int(p)) or %bitand(v : 1) <> 0;
      return %int(p) - noPieza(n) + 1;
    endif;
  endif;
  return 0;
end-proc;

// Nivel de una textura de lado w cuyos trozos miden como una muestra, si en la celda caben z muestras:
// deja su lado en w y devuelve donde empieza (en trozos)
dcl-proc nivelTex;
  dcl-pi *n int(10);
    z float(8) value;
    w int(10);
  end-pi;
  dcl-s o int(10) inz(0);
  dow w > 1 and z < w * 0.7;
    o += w * w;
    w = %div(w : 2);
  enddo;
  return o;
end-proc;

// Color en el punto (x, y) del nodo n, con muestras cada s: lo suma a cor(1 a 4)
dcl-proc miraPunto;
  dcl-pi *n;
    n    int(10) value;
    x    float(8) value;
    y    float(8) value;
    s    float(8) value;
    pCor pointer value;
  end-pi;
  dcl-s cor  float(4) dim(4) based(pCor);
  dcl-s pMa  pointer;
  dcl-s mapa uns(3) dim(65536) based(pMa);
  dcl-s pT   pointer;
  dcl-s t    float(4) dim(1) based(pT);
  dcl-s pK   pointer;
  dcl-s k    float(8) dim(16) based(pK);
  dcl-s q    int(10);
  dcl-s f    int(10);
  dcl-s w    int(10);
  dcl-s o    int(10);
  dcl-s z    float(8);
  dow *on;
    pK = %addr(noK) + (n - 1) * 128;
    // a la celda; en la de origen las coordenadas no se tocan, y no pierden digitos
    z = cSuelo((x - k(K_X0)) * k(K_IPX));
    if z <> 0;
      x -= z * k(K_PX);
    endif;
    z = cSuelo((y - k(K_Y0)) * k(K_IPY));
    if z <> 0;
      y -= z * k(K_PY);
    endif;
    z = k(K_MIN);
    if z < s * TEXHASTA and noTex(n) <> *null;
      w = TEXCELDA;
      o = nivelTex(z / s : w);
      z = w / 256.0;
      q = %int(entre((x - k(K_X0)) * k(K_CX) * z : 0 : w - 1));
      f = %int(entre((y - k(K_Y0)) * k(K_CY) * z : 0 : w - 1));
      pT = noTex(n) + (o + f * w + q) * 16;
      for f = 1 to 4;
        cor(f) = cor(f) + t(f);
      endfor;
      return;
    elseif z < s * CELDAMIN;
      w = 16;
      o = nivelTex(z / s : w);
      z = w / 256.0;
      q = %int(entre((x - k(K_X0)) * k(K_CX) * z : 0 : w - 1));
      f = %int(entre((y - k(K_Y0)) * k(K_CY) * z : 0 : w - 1));
      pT = noMedias(n) + (o + f * w + q) * 12;
      cor(1) = cor(1) + t(1);
      cor(2) = cor(2) + t(2);
      cor(3) = cor(3) + t(3);
      cor(4) = cor(4) + 1;
      return;
    endif;
    z = (x - k(K_X0)) * k(K_CX);
    if not (z < LADOM);
      return;                    // entre celda y celda
    endif;
    q = %int(%max(z : 0));
    z = (y - k(K_Y0)) * k(K_CY);
    if not (z < LADOM);
      return;
    endif;
    f = %int(%max(z : 0));
    pMa = noMapa(n);
    q = mapa(f * LADOM + q + 1);
    if q = MIXTA;
      q = piezaEn(n : x : y : f);
    endif;
    if q = 0;
      return;
    endif;
    q = noPieza(n) + q - 1;
    if pzHijo(q) < 0;
      cor(1) = cor(1) + pzR(q);
      cor(2) = cor(2) + pzG(q);
      cor(3) = cor(3) + pzB(q);
      cor(4) = cor(4) + 1;
      return;
    endif;
    n = pzNodo(q);
    pK = %addr(noK) + (n - 1) * 128;
    z = x * k(K_INV + 1) + y * k(K_INV + 3) + k(K_INV + 5);
    y = x * k(K_INV + 2) + y * k(K_INV + 4) + k(K_INV + 6);
    x = z;
    s *= k(K_ESC);
  enddo;
end-proc;

// Las muestras de un pixel que cae en celdas con textura
dcl-proc miraTextura;
  dcl-pi *n;
    n    int(10) value;
    x    float(8) value;
    y    float(8) value;
    s    float(8) value;
    ux   float(8) value;
    uy   float(8) value;
    vx   float(8) value;
    vy   float(8) value;
    pCor pointer value;
  end-pi;
  dcl-s cor  float(4) dim(4) based(pCor);
  dcl-s pK   pointer;
  dcl-s k    float(8) dim(16) based(pK);
  dcl-s pB   pointer;
  dcl-s pT   pointer;
  dcl-s t    float(4) dim(4) based(pT);
  dcl-s w    int(10) inz(TEXCELDA);
  dcl-s i    int(20);
  dcl-s o    int(10);
  dcl-s idx  int(10) dim(16);
  dcl-s ww   float(4);
  dcl-s fx   float(4);
  dcl-s fy   float(4);
  dcl-s fux  float(4);
  dcl-s fuy  float(4);
  dcl-s fvx  float(4);
  dcl-s fvy  float(4);
  dcl-s c    float(4);
  dcl-s d    float(4);
  dcl-s wx   float(4);
  dcl-s wy   float(4);
  dcl-s r1   float(4) inz(0);
  dcl-s r2   float(4) inz(0);
  dcl-s r3   float(4) inz(0);
  dcl-s r4   float(4) inz(0);
  pK = %addr(noK) + (n - 1) * 128;
  pB = noTex(n) + aEnt64(nivelTex(k(K_MIN) / s : w)) * 16;
  // en celdas, con el centro del pixel en la de origen: lo que queda cabe en float(4)
  x = (x - k(K_X0)) * k(K_IPX);
  y = (y - k(K_Y0)) * k(K_IPY);
  fx = x - cSuelo(x);
  fy = y - cSuelo(y);
  fux = ux * k(K_IPX);
  fuy = uy * k(K_IPY);
  fvx = vx * k(K_IPX);
  fvy = vy * k(K_IPY);
  // la celda dibujada mide w trozos; lo que pase de ahi es el hueco entre celda y celda
  c = k(K_CX) * k(K_PX) * w / LADOM;
  d = k(K_CY) * k(K_PY) * w / LADOM;
  ww = w;
  for i = 1 to 16;
    wx = fx + teI(i) * fux + teJ(i) * fvx + 8;
    wy = fy + teI(i) * fuy + teJ(i) * fvy + 8;
    wx = (wx - %int(wx)) * c;
    wy = (wy - %int(wy)) * d;
    idx(i) = %si((wx < ww) and (wy < ww) : %int(wy) * w + %int(wx) : -1);
  endfor;
  for i = 1 to 16;
    o = idx(i);
    if o >= 0;
      pT = pB + o * 16;
      r1 += t(1);
      r2 += t(2);
      r3 += t(3);
      r4 += t(4);
    endif;
  endfor;
  cor(1) = r1;
  cor(2) = r2;
  cor(3) = r3;
  cor(4) = r4;
end-proc;

// Un pixel entero: baja mientras caiga en una sola pieza, y luego lo mira por muestras
dcl-proc miraPixel;
  dcl-pi *n;
    x    float(8) value;
    y    float(8) value;
    pCor pointer value;
  end-pi;
  dcl-s cor  float(4) dim(4) based(pCor);
  dcl-s pMa  pointer;
  dcl-s mapa uns(3) dim(65536) based(pMa);
  dcl-s pDi  pointer;
  dcl-s dist uns(3) dim(65536) based(pDi);
  dcl-s pK   pointer;
  dcl-s k    float(8) dim(16) based(pK);
  dcl-s n    int(10);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s q    int(10);
  dcl-s o    int(10);
  dcl-s z    float(8);
  dcl-s ux   float(8);
  dcl-s uy   float(8);
  dcl-s vx   float(8);
  dcl-s vy   float(8);
  dcl-s s    float(8);
  dcl-s a    float(8);
  dcl-s b    float(8);
  dcl-s esc  float(4);
  n = teNodo;
  ux = teUx;
  uy = teUy;
  vx = teVx;
  vy = teVy;
  s = teS;
  esc = 1.0 / (MUESTRAS * MUESTRAS);
  pK = %addr(noK) + (n - 1) * 128;
  dow k(K_MIN) >= s * TEXHASTA;
    z = cSuelo((x - k(K_X0)) * k(K_IPX));
    if z <> 0;
      x -= z * k(K_PX);
    endif;
    z = cSuelo((y - k(K_Y0)) * k(K_IPY));
    if z <> 0;
      y -= z * k(K_PY);
    endif;
    a = (x - k(K_X0)) * k(K_CX);
    b = (y - k(K_Y0)) * k(K_CY);
    if not (a < LADOM and b < LADOM);
      leave;
    endif;
    o = %int(%max(b : 0)) * LADOM + %int(%max(a : 0)) + 1;
    pDi = noDist(n);
    a = (%abs(ux) + %abs(vx)) * 0.5 * k(K_CX);
    b = (%abs(uy) + %abs(vy)) * 0.5 * k(K_CY);
    if %max(a : b) > dist(o) - 1;
      leave;
    endif;
    pMa = noMapa(n);
    q = mapa(o);
    if q = 0;
      return;                    // la capa ya esta a cero
    endif;
    q = noPieza(n) + q - 1;
    if pzHijo(q) < 0;
      cor(1) = pzR(q);
      cor(2) = pzG(q);
      cor(3) = pzB(q);
      cor(4) = 1;
      return;
    endif;
    n = pzNodo(q);
    pK = %addr(noK) + (n - 1) * 128;
    z = x * k(K_INV + 1) + y * k(K_INV + 3) + k(K_INV + 5);
    y = x * k(K_INV + 2) + y * k(K_INV + 4) + k(K_INV + 6);
    x = z;
    z = ux * k(K_INV + 1) + uy * k(K_INV + 3);
    uy = ux * k(K_INV + 2) + uy * k(K_INV + 4);
    ux = z;
    z = vx * k(K_INV + 1) + vy * k(K_INV + 3);
    vy = vx * k(K_INV + 2) + vy * k(K_INV + 4);
    vx = z;
    s *= k(K_ESC);
  enddo;
  if k(K_MIN) < s * TEXHASTA and noTex(n) <> *null;
    miraTextura(n : x : y : s : ux : uy : vx : vy : pCor);
  else;
    for j = 0 to MUESTRAS - 1;
      b = (j + 0.5) / MUESTRAS - 0.5;
      for i = 0 to MUESTRAS - 1;
        a = (i + 0.5) / MUESTRAS - 0.5;
        miraPunto(n : x + a * ux + b * vx : y + a * uy + b * vy : s : pCor);
      endfor;
    endfor;
  endif;
  for i = 1 to 4;
    cor(i) = cor(i) * esc;
  endfor;
end-proc;

dcl-proc mirador;            // hilo
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s f int(10);
  dcl-s x int(10);
  dcl-s y int(10);
  dow *on;
    f = siguienteFila();
    if f < 0;
      leave;
    endif;
    for y = f to %min(f + rpGrano : rpFin) - 1;
      for x = teX0 to teX1 - 1;
        miraPixel(teX + (x - teRx) * teUx + (y - teRy) * teVx : teY + (x - teRx) * teUy + (y - teRy) * teVy :
                  teCapa + (aEnt64(y) * ancho + x) * 16);
      endfor;
    endfor;
  enddo;
  return *null;
end-proc;

// Textura de la celda de n: cada trozo, con 2 x 2 muestras. Antes, las de los nodos de dentro.
dcl-proc texturaCelda;
  dcl-pi *n ind;
    n int(10) value;
  end-pi;
  dcl-s pT  pointer;
  dcl-s t   float(4) dim(1) based(pT);
  dcl-s cor float(4) dim(4);
  dcl-s i   int(10);
  dcl-s k   int(10);
  dcl-s x   int(10);
  dcl-s y   int(10);
  dcl-s s   float(8);
  dcl-s dx  float(8);
  dcl-s dy  float(8);
  if noTex(n) <> *null;
    return *on;
  endif;
  s = %min(noPx(n) : noPy(n)) / TEXCELDA;
  for i = noPieza(n) to noPieza(n) + noCuantas(n) - 1;
    k = pzNodo(i);
    if pzHijo(i) >= 0 and k > 0;
      if noMapa(k) <> *null and %min(noPx(k) : noPy(k)) < s * noEsc(k) * TEXHASTA;
        if not texturaCelda(k);
          return *off;
        endif;
      endif;
    endif;
  endfor;
  pT = reserva(5461 * 16);
  if pT = *null;
    falla('no hay memoria para un patron');
    return *off;
  endif;
  dx = (noX1(n) - noX0(n)) / TEXCELDA;
  dy = (noY1(n) - noY0(n)) / TEXCELDA;
  for y = 0 to TEXCELDA - 1;
    for x = 0 to TEXCELDA - 1;
      for i = 1 to 4;
        cor(i) = 0;
      endfor;
      for i = 0 to 3;
        miraPunto(n : noX0(n) + (x + 0.25 + 0.5 * %rem(i : 2)) * dx : noY0(n) + (y + 0.25 + 0.5 * %div(i : 2)) * dy :
                  s : %addr(cor));
      endfor;
      for i = 1 to 4;
        t((y * TEXCELDA + x) * 4 + i) = cor(i) / 4;
      endfor;
    endfor;
  endfor;
  reduceTex(pT);
  noTex(n) = pT;
  return *on;
end-proc;

dcl-proc reduceTex;
  dcl-pi *n;
    pT pointer value;
  end-pi;
  dcl-s t float(4) dim(1) based(pT);
  dcl-s w int(10) inz(TEXCELDA);
  dcl-s o int(10) inz(0);
  dcl-s m int(10);
  dcl-s k int(10);
  dcl-s i int(10);
  dcl-s x int(10);
  dcl-s y int(10);
  dow w > 1;
    m = o + w * w * 4;
    for y = 0 to %div(w : 2) - 1;
      for x = 0 to %div(w : 2) - 1;
        k = o + (2 * y * w + 2 * x) * 4;
        for i = 1 to 4;
          t(m + (y * %div(w : 2) + x) * 4 + i) =
            (t(k + i) + t(k + 4 + i) + t(k + 4 * w + i) + t(k + 4 * w + 4 + i)) / 4;
        endfor;
      endfor;
    endfor;
    o = m;
    w = %div(w : 2);
  enddo;
end-proc;

// ------------------------------------------------------------------ entrada

// Pieza en que cae entera la zona [x0, x1] x [y0, y1] de la celda de n, 0 si es un hueco, o -1 si no
// se puede asegurar
dcl-proc zonaEn;
  dcl-pi *n int(10);
    n  int(10) value;
    x0 float(8) value;
    y0 float(8) value;
    x1 float(8) value;
    y1 float(8) value;
  end-pi;
  dcl-s v    int(10) dim(PIEZAS);
  dcl-s pL   pointer;
  dcl-s l    float(8) dim(6) based(pL);
  dcl-s i    int(10);
  dcl-s k    int(10);
  dcl-s x    float(8);
  if x0 < noX0(n) or y0 < noY0(n) or x1 >= noX1(n) or y1 >= noY1(n);
    return -1;
  endif;
  for i = 0 to noLados(n) - 1;
    pL = pLad + aEnt64(noLado(n) + i) * 48;
    if (l(2) >= y0 and l(2) <= y1) or (l(4) >= y0 and l(4) <= y1);
      return -1;
    endif;
    if l(2) < y0 and l(4) > y1 and %min(l(1) : l(3)) <= x1;
      x = (l(3) - l(1)) / (l(4) - l(2));
      if %max(l(1) + (y0 - l(2)) * x : l(1) + (y1 - l(2)) * x) < x0;
        k = %int(l(6)) - noPieza(n) + 1;
        v(k) = v(k) + %int(l(5));
      elseif %min(l(1) + (y0 - l(2)) * x : l(1) + (y1 - l(2)) * x) <= x1;
        return -1;
      endif;
    endif;
  endfor;
  return laDeArriba(n : %addr(v));
end-proc;

dcl-proc sueltaNodos;
  dcl-s i int(10);
  for i = 1 to nNodo;
    libera(noMapa(i));
    libera(noDist(i));
    libera(noBanda(i));
    libera(noLista(i));
    libera(noMedias(i));
    libera(noTex(i));
  endfor;
  nNodo = 0;
  nPza = 0;
  nLad = 0;
  noApto = *off;
  teVisitas = 0;
end-proc;

dcl-proc esEntero;           // casi: que tras repetirlo no se desvie ni una milesima de pixel
  dcl-pi *n ind;
    x float(8) value;
  end-pi;
  return %abs(x - cSuelo(x + 0.5)) < 1e-7;
end-proc;

// Capa con el patron pat en todo lo que deja el recorte. *null si no vale (y sin error) o si falla.
dcl-proc teselas;
  dcl-pi *n pointer;
    pat int(20) value;
  end-pi;
  dcl-s capa pointer inz(*null);
  dcl-s bien ind;
  if apuntando or prohibida(pat);
    return *null;
  endif;
  bien = preparaTeselas(pat);
  if bien and pError = *null;
    capa = nuevaCapa();
    if capa <> *null;
      pintaTeselas(capa);
    endif;
  endif;
  sueltaNodos();
  return capa;
end-proc;

dcl-proc prohibida;          // solo merece la pena si hay patrones dentro o muchisimas teselas
  dcl-pi *n ind;
    pat int(20) value;
  end-pi;
  dcl-s m   float(8) dim(6);
  dcl-s x   float(8);
  if dato(dato(pat : '/Resources') : '/Pattern') >= 0;
    return *off;
  endif;
  m(1) = 1;
  m(4) = 1;
  matrizPatron(pat : %addr(m));
  multiplica(%addr(m) : %addr(matBase) : %addr(m));
  x = %abs(m(1) * m(4) - m(2) * m(3)) * %abs(numero(dato(pat : '/XStep') : 0) * numero(dato(pat : '/YStep') : 0));
  return (g(G_REC + 3) - g(G_REC + 1)) * (g(G_REC + 4) - g(G_REC + 2)) < x * 5000;
end-proc;

dcl-proc preparaTeselas;
  dcl-pi *n ind;
    pat int(20) value;
  end-pi;
  dcl-s m    float(8) dim(6);
  dcl-s pI   pointer;
  dcl-s inv  float(8) dim(6) based(pI);
  dcl-s det  float(8);
  dcl-s s    float(8);
  dcl-s z    float(8);
  dcl-s dx   float(8);
  dcl-s dy   float(8);
  dcl-s i    int(10);
  dcl-s n    int(10);
  dcl-s q    int(10);
  dcl-s y0   int(10);
  dcl-s y1   int(10);
  m(1) = 1;
  m(4) = 1;
  matrizPatron(pat : %addr(m));
  multiplica(%addr(m) : %addr(matBase) : %addr(m));
  det = m(1) * m(4) - m(2) * m(3);
  teX0 = %int(g(G_REC + 1));
  teX1 = %int(g(G_REC + 3));
  y0 = %int(g(G_REC + 2));
  y1 = %int(g(G_REC + 4));
  if not (%abs(det) > 1e-200 and %abs(det) < 1e200) or teX1 <= teX0 or y1 <= y0;
    return *off;
  endif;
  // un pixel, en unidades del patron
  teUx = m(4) / det;
  teUy = -m(2) / det;
  teVx = -m(3) / det;
  teVy = m(1) / det;
  teRx = %div(teX0 + teX1 : 2);
  teRy = %div(y0 + y1 : 2);
  teX = (teRx + 0.5 - m(5)) * teUx + (teRy + 0.5 - m(6)) * teVx;
  teY = (teRx + 0.5 - m(5)) * teUy + (teRy + 0.5 - m(6)) * teVy;
  s = %sqrt(%abs(teUx * teVy - teUy * teVx));
  n = nodoDe(pat : %abs(numero(dato(pat : '/XStep') : 0)) / s : 0);
  // mientras toda la zona caiga dentro de una pieza llena de otro patron, se empieza en ese
  dow n > 0;
    teNodo = n;
    z = cSuelo((teX - noX0(n)) / noPx(n));
    if z <> 0;
      teX -= z * noPx(n);
    endif;
    z = cSuelo((teY - noY0(n)) / noPy(n));
    if z <> 0;
      teY -= z * noPy(n);
    endif;
    dx = (%abs(teUx) * (teX1 - teX0 + 2) + %abs(teVx) * (y1 - y0 + 2)) / 2;
    dy = (%abs(teUy) * (teX1 - teX0 + 2) + %abs(teVy) * (y1 - y0 + 2)) / 2;
    q = zonaEn(n : teX - dx : teY - dy : teX + dx : teY + dy);
    if q <= 0;
      leave;
    endif;
    q = noPieza(n) + q - 1;
    if pzHijo(q) < 0;
      leave;
    endif;
    s = %sqrt(%abs(teUx * teVy - teUy * teVx));
    if not hijoDe(q : 20000);
      return *off;
    endif;
    n = pzNodo(q);
    pI = %addr(noInv) + (n - 1) * 48;
    z = teX * inv(1) + teY * inv(3) + inv(5);
    teY = teX * inv(2) + teY * inv(4) + inv(6);
    teX = z;
    z = teUx * inv(1) + teUy * inv(3);
    teUy = teUx * inv(2) + teUy * inv(4);
    teUx = z;
    z = teVx * inv(1) + teVy * inv(3);
    teVy = teVx * inv(2) + teVy * inv(4);
    teVx = z;
  enddo;
  if n = 0;
    return *off;
  endif;
  s = %sqrt(%abs(teUx * teVy - teUy * teVx)) / MUESTRAS;
  if %min(noPx(n) : noPy(n)) < s * CELDAMIN;
    return *off;                 // hasta las celdas de fuera son diminutas
  endif;
  teS = s;
  for i = 0 to 15;
    teI(i + 1) = (%rem(i : 4) + 0.5) / 4 - 0.5;
    teJ(i + 1) = (%div(i : 4) + 0.5) / 4 - 0.5;
  endfor;
  if not prepara(n : s : 0);
    return *off;
  endif;
  // las que se veran por trozos, y que ninguna de dentro tenga huecos
  q = nNodo;
  for i = 1 to q;
    if noVisto1(i) > 0 and %min(noPx(i) : noPy(i)) < noVisto1(i) * CELDAMIN;
      if not mediasDe(i);
        return *off;
      endif;
    endif;
  endfor;
  for i = 1 to q;
    if noVisto1(i) > 0 and i <> n;
      if not mediaDe(i : PESOMIN : 1);
        return *off;
      endif;
    endif;
  endfor;
  for i = 1 to q;
    if noMapa(i) <> *null and noK(i * 16) < noVisto1(i) * TEXHASTA;
      if not texturaCelda(i);
        return *off;
      endif;
    endif;
  endfor;
  return *on;
end-proc;

dcl-proc pintaTeselas;
  dcl-pi *n;
    capa pointer value;
  end-pi;
  dcl-s det  float(8);
  dcl-s ax   float(8);
  dcl-s ay   float(8);
  dcl-s bx   float(8);
  dcl-s by1  float(8);
  dcl-s y0   int(10);
  dcl-s y1   int(10);
  dcl-s x1   int(10);
  dcl-s lx   int(10);
  dcl-s ly   int(10);
  dcl-s y    int(10);
  dcl-s x    int(10);
  dcl-s n    int(10);
  dcl-s w    int(10);
  dcl-s p    pointer;
  teCapa = capa;
  y0 = %int(g(G_REC + 2));
  y1 = %int(g(G_REC + 4));
  w = teX1 - teX0;
  lx = w;
  ly = y1 - y0;
  // si el paso de las celdas son pixeles justos, el dibujo se repite: basta con hacerlo una vez
  det = teUx * teVy - teUy * teVx;
  ax = noPx(teNodo) * teVy / det;
  ay = -noPx(teNodo) * teUy / det;
  bx = -noPy(teNodo) * teVx / det;
  by1 = noPy(teNodo) * teUx / det;
  if esEntero(ax) and esEntero(by1) and %abs(ay) < 1e-7 and %abs(bx) < 1e-7
     and %abs(ax) > 0.5 and %abs(by1) > 0.5;
    if %abs(ax) < w;
      lx = %int(cSuelo(%abs(ax) + 0.5));
    endif;
    if %abs(by1) < y1 - y0;
      ly = %int(cSuelo(%abs(by1) + 0.5));
    endif;
  endif;
  x1 = teX1;
  teX1 = teX0 + lx;
  n = %int(%min(aEnt64(lx) * ly / 2000 + 1 : MAXREPARTO));
  lanzaObreros(%paddr(mirador) : y0 : y0 + ly : 4 : n);
  mirador(*null);
  esperaObreros();
  teX1 = x1;
  if lx < w;
    for y = y0 to y0 + ly - 1;
      p = capa + (aEnt64(y) * ancho + teX0) * 16;
      x = lx;
      dow x < w;
        n = %min(x : w - x);
        copia(p + x * 16 : p : n * 16);
        x += n;
      enddo;
    endfor;
  endif;
  for y = y0 + ly to y1 - 1;
    p = capa + (aEnt64(y) * ancho + teX0) * 16;
    copia(p : p - aEnt64(ly) * ancho * 16 : w * 16);
  endfor;
end-proc;
