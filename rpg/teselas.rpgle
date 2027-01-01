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
// Si por la casilla solo pasa un lado (o varios iguales: los de dos piezas que se tocan) y cruza entera su fila, lo que se ve
// depende solo de a que mano se quede; y si solo la parte uno horizontal, de si se queda encima. En el mapa va PIEZAS + su numero en la lista noUnos (l1, l2 y pendiente del lado, y la pieza de cada mano)
dcl-c UNOS      194;
dcl-c MUESTRAS  4;           // por lado (miraTextura cuenta con que son 4), en los pixeles por los que pasa un borde
dcl-c CELDAMIN  12.0;        // una celda con menos muestras de lado sale de la media por trozos
dcl-c TEXHASTA  90;          // y con menos de estas, de una textura de la celda
dcl-c TEXCELDA  256;         // lado de esa textura, si es la que se ve,
dcl-c TEXDENTRO 128;         // o si solo sirve para hacer la de otra celda o no hay patrones dentro del patron
dcl-c TEXPIDE   115;          // muestras por lado que pide esa textura a lo de dentro
dcl-c MEDLADO   32;           // lado de la media mas fina, potencia de dos
dcl-c MEDVALS   4 * MEDLADO * MEDLADO - 1;    // tres colores por trozo, incluidas todas las reducciones
dcl-c PESOMIN   0.00002;     // peso conjunto de los patrones que apenas afectan al color medio

dcl-c MAXCOSTE 2e9;          // lados que se miran punto a punto en un relleno, como mucho
dcl-c SUBLADO  16;           // en mosaicos anidados, el mismo paso que en los bordes
dcl-s teDetalle ind;         // se puede mirar cada muestra sin pasar por texturas
dcl-s teMin float(8);        // umbral de las medias, comun a la preparacion y al dibujo

dcl-c F_TESELAS 7;           // fuente: las celdas, sin pasar por una capa (sigue a F_CAPA...)

dcl-s apuntando ind;         // el interprete apunta los caminos en vez de pintar
dcl-s noApto    ind;

dcl-s nNodo    int(10);
dcl-s noPat    int(20) dim(MAXNODO);
dcl-s noAbierto ind dim(MAXNODO);          // prepara() va por el: si vuelve a salir, se contiene a si mismo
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
dcl-s noCoste  float(8) dim(MAXNODO);     // lados que hay que mirar, de media, en un punto cualquiera
dcl-s noBanda  pointer dim(MAXNODO);      // aristas de cada fila de casillas: donde empiezan...
dcl-s noLista  pointer dim(MAXNODO);      // ...y cuales
dcl-s noUnos   pointer dim(MAXNODO);
dcl-s noMedias pointer dim(MAXNODO);      // media por trozos: MEDLADO x MEDLADO ... 1 x 1 (r g b)
dcl-s noTex    pointer dim(MAXNODO);      // textura de la celda: noLadoT x noLadoT, la mitad... 1 x 1 (r g b a)
dcl-s noLadoT  int(10) dim(MAXNODO);
dcl-s teTex    int(10);                    // lado de las que se ven en este patron: TEXCELDA o TEXDENTRO
dcl-s noFino   ind dim(MAXNODO);          // se ve en la pagina, y no solo dentro de la textura de otra celda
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
dcl-s teBase   int(10);      // la matriz de la celda que se apunta, como la da baseApunta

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
  if g(base + C_PAT) >= 0 and g(base) <> teBase;
    noApto = *on;                // elegido en un formulario con otra matriz: el de dentro no va en el espacio de la celda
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
  if not (caja(3) > caja(1)) or not (caja(4) > caja(2))
     or px1 > 1e9 or py1 > 1e9 or px1 < 1e-9 or py1 < 1e-9;
    return 0;
  endif;
  det = m(1) * m(4) - m(2) * m(3);
  if not (%abs(det) > 1e-200 and %abs(det) < 1e200);
    return 0;
  endif;
  nNodo += 1;
  n = nNodo;
  noPat(n) = pat;
  noAbierto(n) = *off;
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
  noBanda(n) = *null;
  noLista(n) = *null;
  noUnos(n) = *null;
  noMedias(n) = *null;
  noTex(n) = *null;
  noFino(n) = *off;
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
  datos = leeOperadores(pat : tam);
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
    teBase = baseApunta();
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
  // Las cajas pueden solaparse aunque las piezas pintadas no lo hagan.
  if caja(3) - caja(1) > px1 * 1.000000001 or caja(4) - caja(2) > py1 * 1.000000001;
    if n <> 1 or not ajustaCelda(n);
      return 0;
    endif;
  endif;
  return n;
end-proc;

// Acotar la celda exterior por las aristas que acabamos de apuntar,
// sin mover el dibujo ni cambiar el paso. Si se pisan, volver a losas.
dcl-proc ajustaCelda;
  dcl-pi *n ind;
    n int(10) value;
  end-pi;
  dcl-s l float(8) dim(1) based(pLad);
  dcl-s i int(10);
  dcl-s x0 float(8) inz(1e30);
  dcl-s x1 float(8) inz(-1e30);
  dcl-s y0 float(8) inz(1e30);
  dcl-s y1 float(8) inz(-1e30);
  for i = noLado(n) * 6 to (noLado(n) + noLados(n)) * 6 - 1 by 6;
    x0 = %min(x0 : %min(l(i + 1) : l(i + 3)));
    x1 = %max(x1 : %max(l(i + 1) : l(i + 3)));
    y0 = %min(y0 : l(i + 2));
    y1 = %max(y1 : l(i + 4));
  endfor;
  x0 = %max(x0 : noX0(n));
  x1 = %min(x1 : noX1(n));
  y0 = %max(y0 : noY0(n));
  y1 = %min(y1 : noY1(n));
  if not (x1 > x0 and y1 > y0) or x1 - x0 > noPx(n) * 1.000000001 or y1 - y0 > noPy(n) * 1.000000001;
    return *off;
  endif;
  i = (n - 1) * 16;
  noX0(n) = x0;
  noY0(n) = y0;
  noX1(n) = x1;
  noY1(n) = y1;
  noK(i + K_X0) = x0;
  noK(i + K_Y0) = y0;
  noK(i + K_CX) = LADOM / (x1 - x0);
  noK(i + K_CY) = LADOM / (y1 - y0);
  return *on;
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
  dcl-s hijos float(8) inz(0);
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
    libera(pAct);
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
  // Lo que se pierde al cortar aqui es la suma de las piezas con patron.
  // Dos mitades con el mismo dibujo pesan juntas lo mismo que la celda
  // entera, por muchos niveles que haya. Cada color sigue pesando su area.
  for i = 1 to noCuantas(n);
    if pzHijo(noPieza(n) + i - 1) >= 0;
      hijos += %max(0 : area(i + 1));
    endif;
  endfor;
  hijos = pesa * %min(1 : hijos / total);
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
    elseif hijos < PESOMIN;
      for c = 1 to 3;
        cor(c) = cor(c) + f * 0.5;
      endfor;
    else;
      if not hijoDe(k : 0) or not mediaDe(pzNodo(k) : hijos : prof + 1);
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

// Mapa de la celda: en cada casilla, la pieza que se ve en toda ella, o MIXTA; y las aristas que pasan
// por cada fila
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
  dcl-s recta ind;               // en esta fila solo hay lados verticales, de arriba abajo; y en la de antes
  dcl-s antes ind inz(*off);
  dcl-s nUnos int(10) inz(0);
  dcl-s pasa  int(10) dim(LADOM);      // el lado que pasa por cada casilla de la fila, mas 1; 0, ninguno; -1, varios
  dcl-s mar   float(8);
  dcl-s parte int(10) dim(LADOM);      // altura en la que cambia lo que se ve en la casilla; 0, ninguna; -1, varias
  dcl-s sobre int(10) dim(LADOM);      // y la pieza de encima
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
  noUnos(n) = reserva(UNOS * 40);
  mar = 1e-9 * (noY1(n) - noY0(n));
  if noMapa(n) = *null or noBanda(n) = *null or noLista(n) = *null or noUnos(n) = *null;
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
    libera(pAct);
    return *off;
  endif;
  for f = 0 to LADOM - 1;
    y0 = noY0(n) + f / escY;
    y1 = noY0(n) + (f + 1) / escY;
    k = banda(f + 2) - banda(f + 1);
    recta = *on;
    for i = banda(f + 1) + 1 to banda(f + 2);
      pL = pLad + aEnt64(lista(i)) * 48;
      recta = recta and l(1) = l(3) and l(2) <= y0 - mar and l(4) >= y1 + mar;
    endfor;
    if recta and antes and k = banda(f + 1) - banda(f);
      if iguales(%addr(lista(banda(f + 1) + 1)) : %addr(lista(banda(f) + 1)) : k * 4) = 0;
        copia(pMa + f * LADOM : pMa + (f - 1) * LADOM : LADOM);        // los mismos: igual que la de antes
        iter;
      endif;
    endif;
    antes = recta;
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
    if h > 2;
      for x = 1 to LADOM;
        parte(x) = 0;
      endfor;
    endif;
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
          elseif parte(x) = 0;
            if mapa(f * LADOM + x) <> q;
              parte(x) = j;
              sobre(x) = q;
            endif;
          elseif sobre(x) <> q;
            parte(x) = -1;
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
    for x = 1 to %si(h > 2 : LADOM : 0);
      if parte(x) > 0;           // en esa altura ya es lo de encima
        unoPon(n : -1e20 : alt(parte(x)) : -1e40 : mapa(f * LADOM + x) : sobre(x) : nUnos : q);
        mapa(f * LADOM + x) = q;
      elseif parte(x) < 0;
        mapa(f * LADOM + x) = MIXTA;
      endif;
    endfor;
    // por donde pasa una arista
    for x = 1 to LADOM;
      pasa(x) = 0;
    endfor;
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
          if pasa(x) = 0;
            pasa(x) = lista(i) + 1;
          elseif pasa(x) > 0;
            if iguales(pL : pLad + aEnt64(pasa(x) - 1) * 48 : 32) <> 0;
              pasa(x) = -1;
            endif;
          endif;
        endfor;
      endif;
    endfor;
    for x = 1 to LADOM;
      if pasa(x) > 0;
        pL = pLad + aEnt64(pasa(x) - 1) * 48;
        if l(2) <= y0 - mar and l(4) >= y1 + mar;
          mapa(f * LADOM + x) = unoDe(n : pasa(x) - 1 : pLi + aEnt64(banda(f + 1)) * 4 : k : noX0(n) + (x - 0.5) / escX
                                      : %addr(alt) : h : nUnos);
        endif;
      endif;
    endfor;
  endfor;
  libera(pAct);
  noCoste(n) = 0;
  for f = 0 to LADOM - 1;
    k = 0;
    for x = 1 to LADOM;
      k += %si(mapa(f * LADOM + x) = MIXTA : 1 : 0);
    endfor;
    noCoste(n) += aEnt64(k) * (banda(f + 2) - banda(f + 1)) / 65536.0;
  endfor;
  return *on;
end-proc;

// El numero, en el mapa, de una casilla por la que solo pasa el lado e, con los que sean iguales; x es su centro, act, los k
// lados que tocan su fila, y alt, las h alturas entre las que no empieza ni acaba ninguno. nUnos: los que ya hay en la
// lista del nodo
dcl-proc unoDe;
  dcl-pi *n int(10);
    n     int(10) value;
    e     int(10) value;
    pAct  pointer value;
    k     int(10) value;
    x     float(8) value;
    pAlt  pointer value;
    h     int(10) value;
    nUnos int(10);
  end-pi;
  dcl-s alt float(8) dim(1) based(pAlt);
  dcl-s w   int(10) dim(PIEZAS);
  dcl-s pE  pointer;
  dcl-s j   int(10);
  dcl-s a   int(10);
  dcl-s y   float(8);
  dcl-s act int(10) dim(1) based(pAct);
  dcl-s pL  pointer;
  dcl-s l   float(8) dim(6) based(pL);
  dcl-s v   int(10) dim(PIEZAS);
  dcl-s i   int(10);
  dcl-s p   int(10);
  dcl-s izq int(10);
  dcl-s der int(10);
  pE = pLad + aEnt64(e) * 48;
  for j = 1 to h - 1;
    y = (alt(j) + alt(j + 1)) / 2;
    for i = 1 to noCuantas(n);
      v(i) = 0;
      w(i) = 0;
    endfor;
    for i = 1 to k;
      pL = pLad + aEnt64(act(i)) * 48;
      p = %int(l(6)) - noPieza(n) + 1;
      if iguales(pL : pE : 32) = 0;
        w(p) = w(p) + %int(l(5));
      elseif l(2) <= y and l(4) > y and l(1) + (y - l(2)) * ((l(3) - l(1)) / (l(4) - l(2))) <= x;
        v(p) = v(p) + %int(l(5));
        w(p) = w(p) + %int(l(5));
      endif;
    endfor;
    a = laDeArriba(n : %addr(v));
    p = laDeArriba(n : %addr(w));
    if j = 1;
      izq = a;
      der = p;
    elseif a <> izq or p <> der;
      return MIXTA;              // la parte un lado horizontal
    endif;
  endfor;
  if izq = der;                  // un lado que no se ve
    return izq;
  endif;
  pL = pE;
  unoPon(n : l(1) : l(2) : (l(3) - l(1)) / (l(4) - l(2)) : izq : der : nUnos : p);
  return p;
end-proc;

// Deja en q el numero de ese lado, con esas piezas a cada mano, en la lista del nodo n; MIXTA si no cabe
dcl-proc unoPon;
  dcl-pi *n;
    n     int(10) value;
    x     float(8) value;
    y     float(8) value;
    pend  float(8) value;
    izq   int(10) value;
    der   int(10) value;
    nUnos int(10);
    q     int(10);
  end-pi;
  dcl-s pU  pointer;
  dcl-s u   float(8) dim(5) based(pU);
  dcl-s i   int(10);
  for i = nUnos downto 1;
    pU = noUnos(n) + (i - 1) * 40;
    if u(1) = x and u(2) = y and u(3) = pend and u(4) = izq and u(5) = der;
      q = PIEZAS + i;
      return;
    endif;
  endfor;
  q = MIXTA;
  if nUnos >= UNOS;
    return;
  endif;
  nUnos += 1;
  pU = noUnos(n) + (nUnos - 1) * 40;
  u(1) = x;
  u(2) = y;
  u(3) = pend;
  u(4) = izq;
  u(5) = der;
  q = PIEZAS + nUnos;
end-proc;

// Color medio de cada trozo de la celda, de la malla mas fina a la de un solo trozo.
// Va por franjas: FILAS iguales, partidas tambien donde empieza o acaba alguna arista. Con solo las iguales, a una pieza
// de lados horizontales se le contaba de alto un numero justo de franjas, y la media de toda la celda salia corrida.
dcl-proc mediasDe;
  dcl-pi *n ind;
    n int(10) value;
  end-pi;
  dcl-s pT    pointer;
  dcl-s t     float(4) dim(MEDVALS) based(pT);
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
  dcl-s a     float(8) dim(1) based(pMeA);
  dcl-s h     int(10);                 // alturas, y la que viene
  dcl-s s     int(10) inz(2);
  dcl-s ya    float(8);                // la franja, y lo que pesa en su trozo
  dcl-s yb    float(8);
  dcl-s alto  float(8);
  dcl-s peso  float(8);
  dcl-c FILAS 64;              // multiplo de MEDLADO
  if noMedias(n) <> *null;
    return *on;
  endif;
  if not mediaDe(n : 1 : 1);
    return *off;
  endif;
  noMedias(n) = reservaCeros(MEDVALS : 4);
  m = noLados(n);
  pAct = reserva(aEnt64(m + 1) * 8);
  if noMedias(n) = *null or pAct = *null or not sitioMedias(m);
    libera(pAct);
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
  h = alturas(pAct : m : noY0(n) : noY1(n));
  alto = noY1(n) - noY0(n);
  yb = noY0(n);
  f = 0;
  dow f < FILAS;
    ya = yb;
    yb = noY0(n) + (f + 1) * alto / FILAS;
    y = f;
    if s < h and a(%min(2 * s - 1 : 2 * h - 1)) < yb;
      yb = a(2 * s - 1);
      s += 1;
    else;
      f += 1;
    endif;
    if yb <= ya;
      iter;
    endif;
    yy = (ya + yb) / 2;
    peso = (yb - ya) / alto * MEDLADO;
    k = lasQueCruzan(pAct : m : yy : yy : pAct + aEnt64(m + 1) * 4);
    cortesA(pAct + aEnt64(m + 1) * 4 : k : yy);
    for i = 1 to PIEZAS;
      v(i) = 0;
    endfor;
    q = 0;
    x0 = 0;
    for i = 1 to k + 1;
      x1 = MEDLADO;
      if i <= k;
        x1 = entre((c(%min(2 * i - 1 : 2 * k)) - noX0(n)) / (noX1(n) - noX0(n)) * MEDLADO : 0 : MEDLADO);
      endif;
      dow x0 < x1;
        x = %min(%int(x0) : MEDLADO - 1);
        z = %min(x1 : x + 1);
        o = (%div(y * MEDLADO : FILAS) * MEDLADO + x) * 3;
        for j = 1 to 3;
          t(o + j) = t(o + j) + (z - x0) * peso * cor(3 * q + j);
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
  enddo;
  libera(pAct);
  o = 0;
  w = MEDLADO;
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
    fino ind value;              // no se llega a el por la textura de otro
  end-pi;
  dcl-s i int(10);
  dcl-s k int(10);
  teVisitas += 1;
  if teVisitas > 20000 or prof > 100 or noAbierto(n);
    return *off;
  endif;
  if s >= noVisto0(n) and s <= noVisto1(n) and (noFino(n) or not fino);
    return *on;
  endif;
  noFino(n) = noFino(n) or fino;
  noVisto0(n) = %min(noVisto0(n) : s * 0.999999);
  noVisto1(n) = %max(noVisto1(n) : s * 1.000001);
  if %min(noPx(n) : noPy(n)) < s * teMin;
    return *on;                  // la media por trozos se calcula despues
  endif;
  if not teDetalle and %min(noPx(n) : noPy(n)) < s * TEXHASTA;
    s = %min(noPx(n) : noPy(n)) / TEXPIDE;     // lo que piden los trozos de su textura
    fino = *off;
  endif;
  if noMapa(n) = *null;
    if not mapaDe(n);
      return *off;
    endif;
  endif;
  noAbierto(n) = *on;
  for i = 1 to noCuantas(n);
    k = noPieza(n) + i - 1;
    if pzHijo(k) >= 0;
      if not hijoDe(k : 1000);
        return *off;
      endif;
      if not prepara(pzNodo(k) : s * noEsc(pzNodo(k)) : prof + 1 : fino);
        return *off;
      endif;
    endif;
  endfor;
  noAbierto(n) = *off;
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
dcl-s teCapa  pointer;           // donde se dibujan: el pixel (teOx, teOy) es el primero
dcl-s teOx    int(10);
dcl-s teOy    int(10);
dcl-s tePaso  int(10);           // y pixeles de una fila a otra
dcl-s teZona  float(8);          // pixeles del recorte, si solo se va a dibujar una parte; o 0
dcl-s teDirecto ind;             // quien pide el patron sabe pintarlo sin capa (teselasDirectas)
dcl-s teLosa  pointer;           // las celdas se repiten: un dibujo de teLx x teLy, o *null
dcl-s teLosaB pointer;           // y en bytes, si es opaco
dcl-s teLx    int(10);
dcl-s teLy    int(10);
dcl-s teRepite ind;              // cada celda mide pixeles justos
dcl-s teLisa ind;                // una pieza opaca cubre la celda entera, sin huecos al repetirla
dcl-s teOpaca ind;               // y es opaco del todo
dcl-s teHayFondo ind;            // se empieza en un patron de dentro, y por sus huecos se ve este color
dcl-s teFondo float(4) dim(3);
dcl-s teBajo  int(10);           // la pieza que hay debajo de la que da zonaEn, o 0

// Un nodo visto a un tamano y con un giro: los pixeles que llegan a el por el mismo camino son todos
// iguales, asi que todo lo que no depende del sitio se calcula una vez.
dcl-c MAXVISTA  64;
dcl-c RACHA     16;
dcl-c V_PUNTOS  0;               // se mira muestra a muestra
dcl-c V_TEXTURA 1;
dcl-c V_MAPA    2;
dcl-s nVis     int(10);
dcl-s viNodo   int(10) dim(MAXVISTA);
dcl-s viTipo   int(10) dim(MAXVISTA);
dcl-s viPix    float(8) dim(320);          // un pixel a la derecha, uno hacia abajo y entre muestras
dcl-s viLibre  pointer dim(MAXVISTA);      // pieza que llena la casilla y las que toca un pixel, o MIXTA
dcl-s viRacha  pointer dim(MAXVISTA);      // lo mismo con lo que tocan RACHA pixeles seguidos, o *null
dcl-s viHijo   int(10) dim(3904);          // vista de lo que llena cada pieza: 61 por vista
dcl-s viTex    pointer dim(MAXVISTA);      // nivel de la textura que toca, y su lado
dcl-s viLado   int(10) dim(MAXVISTA);
dcl-s viFil    pointer dim(MAXVISTA);      // lo que se ve en un pixel segun donde caiga su centro (filtraVista), o *null
dcl-s viDe     float(8) dim(23424);        // y de las casillas de esta a celdas de aquella: 6 por pieza

// Lo mismo que piezaEn, en una casilla con un solo lado: q es lo que hay en el mapa
dcl-proc piezaUno inline;
  dcl-pi *n int(10);
    n int(10) value;
    q int(10) value;
    x float(8) value;
    y float(8) value;
  end-pi;
  dcl-s pU pointer;
  dcl-s u  float(8) dim(5) based(pU);
  pU = noUnos(n) + (q - PIEZAS - 1) * 40;
  return %int(%si(u(1) + (y - u(2)) * u(3) <= x : u(5) : u(4)));
end-proc;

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
    detalle float(8) value;      // para elegir la media, cuantas muestras reales hay por cada una de prepara()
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
      w = noLadoT(n);
      o = nivelTex(z / s : w);
      z = w / 256.0;
      q = %int(entre((x - k(K_X0)) * k(K_CX) * z : 0 : w - 1));
      f = %int(entre((y - k(K_Y0)) * k(K_CY) * z : 0 : w - 1));
      pT = noTex(n) + (o + f * w + q) * 16;
      for f = 1 to 4;
        cor(f) = cor(f) + t(f);
      endfor;
      return;
    elseif z < s * teMin;
      w = MEDLADO;
      o = nivelTex(z / s * detalle : w);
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
    elseif q > PIEZAS;
      q = piezaUno(n : q : x : y);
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

// Los trozos de textura por los que pasa un segmento (ux, uy) centrado en uno de ellos, y la parte de el que cae en cada
// uno. Devuelve cuantos son: si no caben, se dan MAXPASOS puntos repartidos.
dcl-c MAXPASOS 96;
dcl-proc pasosDe;
  dcl-pi *n int(10);
    ux float(8) value;
    uy float(8) value;
    pX pointer value;
    pY pointer value;
    pW pointer value;
  end-pi;
  dcl-s sx int(10) dim(MAXPASOS) based(pX);
  dcl-s sy int(10) dim(MAXPASOS) based(pY);
  dcl-s sw float(4) dim(MAXPASOS) based(pW);
  dcl-s n  int(10) inz(0);
  dcl-s t  float(8) inz(0);
  dcl-s z  float(8);
  dcl-s x  float(8);
  dcl-s y  float(8);
  dcl-s tx float(8);
  dcl-s ty float(8);
  if %abs(ux) + %abs(uy) > MAXPASOS - 4;
    for n = 1 to MAXPASOS;
      z = (n - 0.5) / MAXPASOS - 0.5;
      sx(n) = %int(cSuelo(z * ux + 0.5));
      sy(n) = %int(cSuelo(z * uy + 0.5));
      sw(n) = 1.0 / MAXPASOS;
    endfor;
    return MAXPASOS;
  endif;
  x = cSuelo(0.5 - ux / 2);
  y = cSuelo(0.5 - uy / 2);
  dow t < 1 and n < MAXPASOS;
    // donde se sale de este trozo a lo ancho y a lo alto
    tx = 2;
    ty = 2;
    if ux <> 0;
      tx = (x + %si(ux > 0 : 0.5 : -0.5)) / ux + 0.5;
    endif;
    if uy <> 0;
      ty = (y + %si(uy > 0 : 0.5 : -0.5)) / uy + 0.5;
    endif;
    z = %min(%min(tx : ty) : 1);
    n += 1;
    sx(n) = %int(x);
    sy(n) = %int(y);
    sw(n) = %max(z - t : 0);
    t = %max(z : t);
    if tx <= ty;
      x += %si(ux > 0 : 1 : -1);
    else;
      y += %si(uy > 0 : 1 : -1);
    endif;
  enddo;
  return n;
end-proc;

// En una vista todos los pixeles son iguales, y las celdas se repiten: el color medio de un pixel que cae entero en ellas solo
// depende del sitio de su centro en la celda. Aqui se calcula para teTex x teTex sitios; despues basta con interpolar.
// Cada sitio es el centro de un trozo, asi que los trozos que toca y lo que pesan son los mismos para todos, y se suman
// filas enteras. filtraJusto pesa cada trozo por lo que tapa de el el pixel; si el pixel es demasiado largo o estrecho, se
// promedia a lo largo de un lado y luego del otro.
dcl-proc filtraVista;
  dcl-pi *n;
    v int(10) value;
  end-pi;
  dcl-s pK  pointer;
  dcl-s k   float(8) dim(16) based(pK);
  dcl-s pP  pointer;
  dcl-s p   float(8) dim(5) based(pP);
  dcl-s pA  pointer;                 // la textura, en trozos del paso, y promediada a lo largo del primer lado
  dcl-s pF  pointer;                 // y del segundo, con la primera fila y la primera columna repetidas al final
  dcl-s pO  pointer;
  dcl-s pD  pointer;
  dcl-s px  int(10) dim(MAXPASOS);
  dcl-s py  int(10) dim(MAXPASOS);
  dcl-s pw  float(4) dim(MAXPASOS);
  dcl-s fila float(4) dim(1024);
  dcl-s vez int(10);
  dcl-s x   int(10);
  dcl-s y   int(10);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s n   int(10);
  dcl-s cx  float(8);
  dcl-s cy  float(8);
  dcl-s ux  float(8);
  dcl-s uy  float(8);
  dcl-s l   float(8);
  dcl-s octetos int(10);                // de una fila de la textura
  dcl-s largo   int(10);                // y del resultado: la primera columna va repetida al final
  octetos = teTex * 16;
  largo = octetos + 16;
  pK = %addr(noK) + (viNodo(v) - 1) * 128;
  pP = %addr(viPix) + (v - 1) * 40;
  pA = reserva(2 * teTex * octetos);
  pF = reserva((teTex + 1) * largo);
  if pA = *null or pF = *null;
    libera(pA);
    libera(pF);
    falla('no hay memoria para un patron');
    return;
  endif;
  // la celda dibujada mide cx x cy trozos de la textura; lo que pase de ahi es el hueco entre celda y celda
  cx = k(K_CX) * k(K_PX) / LADOM;
  cy = k(K_CY) * k(K_PY) / LADOM;
  if %abs(cx - 1) < 1e-6 and %abs(cy - 1) < 1e-6;
    copia(pA : noTex(viNodo(v)) : teTex * octetos);
  else;
    for y = 0 to teTex - 1;
      for x = 0 to teTex - 1;
        pD = pA + y * octetos + x * 16;
        i = %int((x + 0.5) * cx);
        j = %int((y + 0.5) * cy);
        if i < teTex and j < teTex;
          copia(pD : noTex(viNodo(v)) + j * octetos + i * 16 : 16);
        else;
          sinPunto(pD);
        endif;
      endfor;
    endfor;
  endif;
  for vez = %si(filtraJusto(pA : pF : %addr(p) : k(K_IPX) : k(K_IPY)) : 3 : 1) to 2;
    ux = p(2 * vez - 1) * k(K_IPX) * teTex;
    uy = p(2 * vez) * k(K_IPY) * teTex;
    // los trozos y la interpolacion ya emborronan algo: el lado, mas corto, para que el total sea el justo
    l = ux * ux + uy * uy;
    l = %sqrt(%max(1 - 4 / %max(l : 1e-9) : 0.01));
    n = pasosDe(ux * l : uy * l : %addr(px) : %addr(py) : %addr(pw));
    for y = 0 to teTex - 1;
      for x = 1 to 4 * teTex;
        fila(x) = 0;
      endfor;
      for i = 1 to n;
        pO = pA + (vez - 1) * teTex * octetos + %bitand(y + py(i) : teTex - 1) * octetos;
        j = %bitand(px(i) : teTex - 1);
        masFila(%addr(fila) : pO + j * 16 : (teTex - j) * 4 : pw(i));
        masFila(%addr(fila) + (teTex - j) * 16 : pO : j * 4 : pw(i));
      endfor;
      pD = %si(vez = 1 : pA + teTex * octetos + y * octetos : pF + y * largo);
      copia(pD : %addr(fila) : octetos);
    endfor;
  endfor;
  for y = 0 to teTex - 1;
    copia(pF + y * largo + octetos : pF + y * largo : 16);
  endfor;
  copia(pF + teTex * largo : pF : largo);
  libera(pA);
  viFil(v) = pF;
end-proc;

// Lo mismo con el area justa: el pixel, un paralelogramo, se parte en lineas, SUB por fila de trozos, y de cada una se sabe
// donde empieza y donde acaba. Con las sumas de cada fila desde su principio solo cuentan los dos extremos. *off si no es el caso.
dcl-proc filtraJusto;
  dcl-pi *n ind;
    pA  pointer value;                  // la textura, teTex x teTex
    pF  pointer value;                  // el resultado, en filas de teTex + 1
    pP  pointer value;                  // un pixel a la derecha y uno hacia abajo
    ipx float(8) value;
    ipy float(8) value;
  end-pi;
  dcl-s media   int(10);
  dcl-s sumas   int(10);                // las de una fila, que empieza media trozos antes
  dcl-s largo   int(10);
  dcl-c MAXPESO 4000;
  dcl-s p   float(8) dim(4) based(pP);
  dcl-s a   float(4) dim(1) based(pA);
  dcl-s pS  pointer;
  dcl-s s   float(4) dim(1) based(pS);
  dcl-s l   float(8) dim(4);
  dcl-s qx  float(8) dim(4);
  dcl-s qy  float(8) dim(4);
  dcl-s w   float(8) dim(516);          // lo que pesa cada suma en una fila
  dcl-s pfi int(10) dim(MAXPESO);       // fila, columna y peso de las que cuentan
  dcl-s pco int(10) dim(MAXPESO);
  dcl-s pw  float(4) dim(MAXPESO);
  dcl-s fila float(4) dim(1024);
  dcl-s suma float(8) dim(4);
  dcl-s n   int(10) inz(0);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s c   int(10);
  dcl-s y   int(10);
  dcl-s y0  int(10);
  dcl-s y1  int(10);
  dcl-s c0  int(10);
  dcl-s c1  int(10);
  dcl-s yy  float(8);
  dcl-s x   float(8);
  dcl-s xa  float(8);
  dcl-s xb  float(8);
  dcl-s z   float(8);
  dcl-s total float(8) inz(0);
  media = %div(teTex : 2);
  sumas = 2 * teTex + 1;
  largo = (teTex + 1) * 16;
  // los trozos y la interpolacion ya emborronan algo: el lado, mas corto, para que el total sea el justo
  for i = 0 to 2 by 2;
    xa = p(i + 1) * ipx * teTex;
    xb = p(i + 2) * ipy * teTex;
    z = xa * xa + xb * xb;
    z = %sqrt(%max(1 - 4 / %max(z : 1e-9) : 0.01));
    l(i + 1) = xa * z;
    l(i + 2) = xb * z;
  endfor;
  if not (%abs(l(1)) + %abs(l(3)) < teTex - 6 and %abs(l(2)) + %abs(l(4)) < teTex - 6) or %abs(l(1) * l(4) - l(2) * l(3)) < 4;
    return *off;
  endif;
  // las esquinas, con el centro en medio del trozo (0, 0)
  for i = 1 to 4;
    xa = %si(i = 1 or i = 4 : -0.5 : 0.5);
    xb = %si(i <= 2 : -0.5 : 0.5);
    qx(i) = 0.5 + xa * l(1) + xb * l(3);
    qy(i) = 0.5 + xa * l(2) + xb * l(4);
  endfor;
  y0 = %int(cSuelo(%min(%min(qy(1) : qy(2)) : %min(qy(3) : qy(4)))));
  y1 = %int(cSuelo(%max(%max(qy(1) : qy(2)) : %max(qy(3) : qy(4)))));
  for y = y0 to y1;
    c0 = 516;
    c1 = 0;
    for j = 0 to SUB - 1;
      yy = y + (j + 0.5) * INVSUB;
      xa = 1e30;
      xb = -1e30;
      for i = 1 to 4;
        c = %rem(i : 4) + 1;
        if (qy(i) <= yy) <> (qy(c) <= yy);
          x = qx(i) + (yy - qy(i)) * (qx(c) - qx(i)) / (qy(c) - qy(i));
          xa = %min(xa : x);
          xb = %max(xb : x);
        endif;
      endfor;
      if xa < xb;
        total += xb - xa;
        c = %int(cSuelo(xa));
        z = xa - c;
        c += media + 1;
        w(c) = w(c) - (1 - z);
        w(c + 1) = w(c + 1) - z;
        c0 = %min(c0 : c);
        c = %int(cSuelo(xb));
        z = xb - c;
        c += media + 1;
        w(c) = w(c) + (1 - z);
        w(c + 1) = w(c + 1) + z;
        c1 = %max(c1 : c + 1);
      endif;
    endfor;
    for c = c0 to c1;
      if %abs(w(c)) > 1e-12;
        if n >= MAXPESO;
          return *off;
        endif;
        n += 1;
        pfi(n) = y;
        pco(n) = c - 1;
        pw(n) = w(c);
      endif;
      w(c) = 0;
    endfor;
  endfor;
  if n = 0;
    return *off;
  endif;
  pS = reserva(teTex * sumas * 16);
  if pS = *null;
    return *off;
  endif;
  z = 1 / total;
  for i = 1 to n;
    pw(i) = pw(i) * z;
  endfor;
  for y = 0 to teTex - 1;
    for j = 1 to 4;
      suma(j) = 0;
      s(y * sumas * 4 + j) = 0;
    endfor;
    for i = 1 to sumas - 1;
      c = (y * teTex + %bitand(i - 1 + media : teTex - 1)) * 4;
      for j = 1 to 4;
        suma(j) = suma(j) + a(c + j);
        s((y * sumas + i) * 4 + j) = suma(j);
      endfor;
    endfor;
  endfor;
  for y = 0 to teTex - 1;
    for i = 1 to 4 * teTex;
      fila(i) = 0;
    endfor;
    for i = 1 to n;
      masFila(%addr(fila) : pS + (%bitand(y + pfi(i) : teTex - 1) * sumas + pco(i)) * 16 : teTex * 4 : pw(i));
    endfor;
    copia(pF + y * largo : %addr(fila) : teTex * 16);
  endfor;
  libera(pS);
  return *on;
end-proc;

dcl-proc masFila inline;                // d += o * w
  dcl-pi *n;
    pD pointer value;
    pO pointer value;
    n  int(10) value;
    w  float(4) value;
  end-pi;
  dcl-s d float(4) dim(1) based(pD);
  dcl-s o float(4) dim(1) based(pO);
  dcl-s i int(10);
  for i = 1 to n;
    d(i) = d(i) + o(i) * w;
  endfor;
end-proc;

dcl-proc filtrador;          // hilo: una vista cada vez
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s v int(10);
  dow *on;
    v = siguienteFila();
    if v < 0;
      leave;
    endif;
    if viTipo(v) = V_TEXTURA;
      filtraVista(v);
    endif;
  enddo;
  return *null;
end-proc;

// Un pixel que cae en celdas con textura, con el centro en (x, y), en celdas: suma a cor su color por pesa
dcl-proc miraFiltro;
  dcl-pi *n;
    v    int(10) value;
    x    float(8) value;
    y    float(8) value;
    pesa float(4) value;
    pCor pointer value;
  end-pi;
  dcl-s cor  float(4) dim(4) based(pCor);
  dcl-s pA   pointer;
  dcl-s a    float(4) dim(8) based(pA);
  dcl-s pB   pointer;
  dcl-s b    float(4) dim(8) based(pB);
  dcl-s fx   float(4);
  dcl-s fy   float(4);
  dcl-s w0   float(4);
  dcl-s w1   float(4);
  dcl-s w2   float(4);
  dcl-s w3   float(4);
  dcl-s r1   float(4);
  dcl-s r2   float(4);
  dcl-s r3   float(4);
  dcl-s r4   float(4);
  dcl-s i    int(10);
  dcl-s j    int(10);
  x -= 0.5 / teTex;
  y -= 0.5 / teTex;
  x = (x - cSuelo(x)) * teTex;
  y = (y - cSuelo(y)) * teTex;
  i = %int(%min(x : teTex - 1));
  j = %int(%min(y : teTex - 1));
  fx = x - i;
  fy = y - j;
  pA = viFil(v) + (j * (teTex + 1) + i) * 16;
  pB = pA + (teTex + 1) * 16;
  w3 = fx * fy * pesa;
  w2 = fy * pesa - w3;
  w1 = fx * pesa - w3;
  w0 = pesa - fx * pesa - w2;
  r1 = a(1) * w0 + a(5) * w1 + b(1) * w2 + b(5) * w3;
  r2 = a(2) * w0 + a(6) * w1 + b(2) * w2 + b(6) * w3;
  r3 = a(3) * w0 + a(7) * w1 + b(3) * w2 + b(7) * w3;
  r4 = a(4) * w0 + a(8) * w1 + b(4) * w2 + b(8) * w3;
  r1 += cor(1);
  r2 += cor(2);
  r3 += cor(3);
  r4 += cor(4);
  cor(1) = r1;
  cor(2) = r2;
  cor(3) = r3;
  cor(4) = r4;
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
  dcl-s w    int(10);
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
  w = noLadoT(n);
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

// La vista del nodo n con esos pixeles, y las de lo que se ve dentro. 0 si son demasiadas.
dcl-proc vistaDe;
  dcl-pi *n int(10);
    n  int(10) value;
    ux float(8) value;
    uy float(8) value;
    vx float(8) value;
    vy float(8) value;
    s  float(8) value;
  end-pi;
  dcl-s pK  pointer;
  dcl-s k   float(8) dim(16) based(pK);
  dcl-s pP  pointer;
  dcl-s p   float(8) dim(5) based(pP);
  dcl-s rx  float(8);
  dcl-s ry  float(8);
  dcl-s v   int(10);
  dcl-s h   int(10);
  dcl-s i   int(10);
  dcl-s q   int(10);
  dcl-s w   int(10);
  // a cada nivel se llega por muchos caminos, y los que acaban en lo mismo comparten vista
  for i = 1 to nVis;
    pP = %addr(viPix) + (i - 1) * 40;
    if viNodo(i) = n and p(1) = ux and p(2) = uy and p(3) = vx and p(4) = vy and p(5) = s;
      return i;
    endif;
  endfor;
  if nVis >= MAXVISTA;
    return 0;
  endif;
  nVis += 1;
  v = nVis;
  viNodo(v) = n;
  viTipo(v) = V_PUNTOS;
  viLibre(v) = *null;
  viRacha(v) = *null;
  viFil(v) = *null;
  pP = %addr(viPix) + (v - 1) * 40;
  p(1) = ux;
  p(2) = uy;
  p(3) = vx;
  p(4) = vy;
  p(5) = s;
  pK = %addr(noK) + (n - 1) * 128;
  if k(K_MIN) < s * TEXHASTA;
    if noTex(n) <> *null and noLadoT(n) = teTex;
      viTipo(v) = V_TEXTURA;
      w = noLadoT(n);            // en los bordes se mira con MUESTRAS veces mas detalle: miraBorde
      viTex(v) = noTex(n) + aEnt64(nivelTex(k(K_MIN) / s * MUESTRAS : w)) * 16;
      viLado(v) = w;
    endif;
    return v;
  endif;
  if noMapa(n) = *null;
    return 0;
  endif;
  viTipo(v) = V_MAPA;
  viLibre(v) = libreDe(n : cTecho((%abs(ux) + %abs(vx)) * 0.5 * k(K_CX) + 1e-6) :
                           cTecho((%abs(uy) + %abs(vy)) * 0.5 * k(K_CY) + 1e-6));
  if viLibre(v) = *null;
    return 0;
  endif;
  rx = cTecho((%abs(ux) * RACHA + %abs(vx)) * 0.5 * k(K_CX) + 1e-6);
  ry = cTecho((%abs(uy) * RACHA + %abs(vy)) * 0.5 * k(K_CY) + 1e-6);
  if not teRepite and rx <= 12 and ry <= 12;      // en celdas pequenas casi ningun tramo cae en una pieza
    viRacha(v) = libreDe(n : rx : ry);
  endif;
  for i = 1 to noCuantas(n);
    q = noPieza(n) + i - 1;
    viHijo((v - 1) * 61 + i) = 0;
    if pzHijo(q) >= 0;
      if pzNodo(q) <= 0;
        return 0;
      endif;
      pK = %addr(noK) + (pzNodo(q) - 1) * 128;
      h = vistaDe(pzNodo(q) : ux * k(K_INV + 1) + uy * k(K_INV + 3) : ux * k(K_INV + 2) + uy * k(K_INV + 4) :
                  vx * k(K_INV + 1) + vy * k(K_INV + 3) : vx * k(K_INV + 2) + vy * k(K_INV + 4) : s * k(K_ESC));
      if h = 0;
        return 0;
      endif;
      viHijo((v - 1) * 61 + i) = h;
      deCasillas(n : h : %addr(viDe) + ((v - 1) * 61 + i - 1) * 48);
    endif;
  endfor;
  return v;
end-proc;

// Como pasar de casillas del mapa del nodo n a celdas de la vista h, sin negativos
dcl-proc deCasillas;
  dcl-pi *n;
    n  int(10) value;
    h  int(10) value;
    pD pointer value;            // depende de las dos: a una vista se puede llegar desde varias
  end-pi;
  dcl-s pK pointer;
  dcl-s k  float(8) dim(16) based(pK);
  dcl-s d  float(8) dim(6) based(pD);
  dcl-s icx float(8);
  dcl-s icy float(8);
  dcl-s x0  float(8);
  dcl-s y0  float(8);
  dcl-s c   int(10);
  dcl-s z   float(8);
  pK = %addr(noK) + (n - 1) * 128;
  icx = 1 / k(K_CX);
  icy = 1 / k(K_CY);
  x0 = k(K_X0);
  y0 = k(K_Y0);
  pK = %addr(noK) + (viNodo(h) - 1) * 128;
  d(1) = icx * k(K_INV + 1) * k(K_IPX);
  d(2) = icy * k(K_INV + 3) * k(K_IPX);
  d(3) = (x0 * k(K_INV + 1) + y0 * k(K_INV + 3) + k(K_INV + 5) - k(K_X0)) * k(K_IPX);
  d(4) = icx * k(K_INV + 2) * k(K_IPY);
  d(5) = icy * k(K_INV + 4) * k(K_IPY);
  d(6) = (x0 * k(K_INV + 2) + y0 * k(K_INV + 4) + k(K_INV + 6) - k(K_Y0)) * k(K_IPY);
  for c = 0 to 3 by 3;
    z = d(c + 3) + %min(LADOM * d(c + 1) : 0) + %min(LADOM * d(c + 2) : 0);
    d(c + 3) = d(c + 3) + 1 - cSuelo(z);
    z = d(c + 3) + %max(LADOM * d(c + 1) : 0) + %max(LADOM * d(c + 2) : 0);
    if not (z < 30000);
      viTipo(h) = V_PUNTOS;      // demasiadas celdas para float(4)
    endif;
  endfor;
end-proc;

// Casillas del mapa del nodo n que son de la misma pieza que todas las que hay a rx columnas o ry filas;
// las demas, MIXTA. *null si falla.
dcl-proc libreDe;
  dcl-pi *n pointer;
    n   int(10) value;
    crx float(8) value;
    cry float(8) value;
  end-pi;
  dcl-c MARGEN 32;               // un pixel mide menos de 12 casillas
  dcl-s pM pointer;
  dcl-s pB pointer;
  dcl-s pH pointer;
  dcl-s pA pointer;
  dcl-s m  uns(3) dim(LADOM) based(pM);
  dcl-s h  uns(3) dim(LADOM) based(pH);
  dcl-s a  uns(3) dim(LADOM) based(pA);
  dcl-s f  uns(3) dim(320);      // una fila, con mixtas a los lados
  dcl-s c  uns(3) dim(LADOM);
  dcl-s y  int(10);
  dcl-s x  int(10);
  dcl-s i  int(10);
  dcl-s rx int(10);
  dcl-s ry int(10);
  dcl-s pL pointer;
  dcl-s limpia uns(3) dim(LADOM);              // la fila, sin distinguir las casillas con un solo lado
  dcl-s tope uns(3) inz(PIEZAS);
  if not (crx <= MARGEN and cry <= MARGEN);
    return *null;
  endif;
  rx = %int(crx);
  ry = %int(cry);
  pL = reserva(LADOM * LADOM);
  pB = reserva(LADOM * (LADOM + 2 * MARGEN));
  if pL = *null or pB = *null;
    libera(pL);
    libera(pB);
    falla('no hay memoria para un patron');
    return *null;
  endif;
  for x = 1 to 320;
    f(x) = MIXTA;
  endfor;
  pH = pB;
  for y = -MARGEN to LADOM + MARGEN - 1;       // a lo ancho; por encima y por debajo, mixtas
    if y < 0 or y >= LADOM;
      for x = 1 to LADOM;
        h(x) = MIXTA;
      endfor;
    else;
      pM = noMapa(n) + y * LADOM;
      for x = 1 to LADOM;
        limpia(x) = %si(m(x) > tope : MIXTA : m(x));
      endfor;
      pM = %addr(limpia);
      copia(%addr(f) + MARGEN : pM : LADOM);
      copia(%addr(c) : pM : LADOM);
      for i = -rx to rx;
        pA = %addr(f) + MARGEN + i;
        for x = 1 to LADOM;
          c(x) = %si(m(x) = a(x) : c(x) : MIXTA);
        endfor;
      endfor;
      copia(pH : %addr(c) : LADOM);
    endif;
    pH = pH + LADOM;
  endfor;
  for y = 0 to LADOM - 1;
    pH = pB + (y + MARGEN) * LADOM;
    copia(%addr(c) : pH : LADOM);
    for i = -ry to ry;
      pA = pH + i * LADOM;
      for x = 1 to LADOM;
        c(x) = %si(h(x) = a(x) : c(x) : MIXTA);
      endfor;
    endfor;
    copia(pL + y * LADOM : %addr(c) : LADOM);
  endfor;
  libera(pB);
  return pL;
end-proc;

// Un pixel que cae en celdas grandes, pero quiza no en una sola pieza: (a, b) es su centro, en casillas de la vista v.
// Si las 16 x 16 muestras caen en una, se sigue por ella; si no, cada una mira su color. Lo que deja en cor, que llega a
// cero, son 16 veces el color.
dcl-proc miraBorde;
  dcl-pi *n;
    v    int(10) value;
    a    float(8) value;
    b    float(8) value;
    pCor pointer value;
  end-pi;
  dcl-s cor  float(4) dim(4) based(pCor);
  dcl-s todo float(4) dim(4);
  dcl-s pK   pointer;
  dcl-s k    float(8) dim(16) based(pK);
  dcl-s pP   pointer;
  dcl-s p    float(8) dim(5) based(pP);
  dcl-s pD   pointer;
  dcl-s d    float(8) dim(6) based(pD);
  dcl-s sa   float(4) dim(16);
  dcl-s sb   float(4) dim(16);
  dcl-s idx  int(10) dim(16);
  dcl-s i    int(10);
  dcl-s q    int(10);
  dcl-s h    int(10);
  dcl-s x    float(8);
  dcl-s y    float(8);
  dow *on;
    q = piezaUnica(v : a : b);
    if q = 0;
      return;                    // un hueco
    endif;
    if q < 0;
      leave;
    endif;
    h = viHijo((v - 1) * 61 + q);
    if h = 0;
      q = noPieza(viNodo(v)) + q - 1;
      cor(1) = 16 * pzR(q);
      cor(2) = 16 * pzG(q);
      cor(3) = 16 * pzB(q);
      cor(4) = 16;
      return;
    endif;
    pD = %addr(viDe) + ((v - 1) * 61 + q - 1) * 48;
    x = d(3) + a * d(1) + b * d(2);
    y = d(6) + a * d(4) + b * d(5);
    if viFil(h) <> *null;
      miraFiltro(h : x : y : 16 : pCor);
      return;
    elseif viTipo(h) <> V_MAPA;
      leave;
    endif;
    v = h;
    pK = %addr(noK) + (viNodo(v) - 1) * 128;
    a = (x - cSuelo(x)) * k(K_PX) * k(K_CX);
    b = (y - cSuelo(y)) * k(K_PY) * k(K_CY);
  enddo;
  pK = %addr(noK) + (viNodo(v) - 1) * 128;
  pP = %addr(viPix) + (v - 1) * 40;
  for i = 1 to 16;
    ponMuestras(v : a + (teI(i) * p(1) + teJ(i) * p(3)) * k(K_CX) : b + (teI(i) * p(2) + teJ(i) * p(4)) * k(K_CY) :
                %addr(sa) : %addr(sb) : %addr(idx));
    miraGrupo(v : %addr(sa) : %addr(sb) : %addr(idx) : %addr(todo));
  endfor;
  for i = 1 to 4;
    cor(i) = todo(i) * 0.0625;
  endfor;
end-proc;

// Las 4 x 4 muestras de un trozo de la dieciseisava parte de un pixel, con el centro en (a, b), en casillas de la vista v,
// ya dentro de una celda. En idx, su casilla, o -1 si cae entre celda y celda. Devuelve cuantas han pasado a otra celda.
dcl-proc ponMuestras inline;
  dcl-pi *n int(10);
    v  int(10) value;
    a  float(8) value;
    b  float(8) value;
    pA pointer value;
    pB pointer value;
    pI pointer value;
  end-pi;
  dcl-s sa   float(4) dim(16) based(pA);
  dcl-s sb   float(4) dim(16) based(pB);
  dcl-s idx  int(10) dim(16) based(pI);
  dcl-s pK   pointer;
  dcl-s k    float(8) dim(16) based(pK);
  dcl-s pP   pointer;
  dcl-s p    float(8) dim(5) based(pP);
  dcl-s fa   float(4);
  dcl-s fb   float(4);
  dcl-s fua  float(4);
  dcl-s fub  float(4);
  dcl-s fva  float(4);
  dcl-s fvb  float(4);
  dcl-s la   float(4);
  dcl-s lb   float(4);
  dcl-s ta   float(4);
  dcl-s tb   float(4);
  dcl-s wa   float(4);
  dcl-s wb   float(4);
  dcl-s i    int(10);
  dcl-s otra int(10) inz(0);
  pK = %addr(noK) + (viNodo(v) - 1) * 128;
  pP = %addr(viPix) + (v - 1) * 40;
  fa = a;
  fb = b;
  fua = p(1) * k(K_CX) / MUESTRAS;
  fub = p(2) * k(K_CY) / MUESTRAS;
  fva = p(3) * k(K_CX) / MUESTRAS;
  fvb = p(4) * k(K_CY) / MUESTRAS;
  // de una celda a otra; si no hay hueco entre ellas, que el redondeo no lo invente
  la = k(K_PX) * k(K_CX);
  lb = k(K_PY) * k(K_CY);
  ta = %si(la < 256.001 : 255.9999 : 1e9);
  tb = %si(lb < 256.001 : 255.9999 : 1e9);
  for i = 1 to 16;
    wa = fa + teI(i) * fua + teJ(i) * fva;
    wb = fb + teI(i) * fub + teJ(i) * fvb;
    otra += %si((wa < 0) or (wb < 0) or (wa >= la) or (wb >= lb) : 1 : 0);
    wa = %si(wa < 0 : wa + la : wa);
    wb = %si(wb < 0 : wb + lb : wb);
    wa = %si(wa >= la : wa - la : wa);
    wb = %si(wb >= lb : wb - lb : wb);
    wa = %min(wa : ta);
    wb = %min(wb : tb);
    sa(i) = wa;
    sb(i) = wb;
    idx(i) = %si((wa < 256) and (wb < 256) : %int(wb) * LADOM + %int(wa) : -1);
  endfor;
  return otra;
end-proc;

// La pieza de la vista v en que caen, en la misma celda, las 16 x 16 muestras del pixel con el centro en (a, b); 0 si es un
// hueco, y -1 si no es una sola
dcl-proc piezaUnica;
  dcl-pi *n int(10);
    v    int(10) value;
    a    float(8) value;
    b    float(8) value;
  end-pi;
  dcl-s pMa  pointer;
  dcl-s mapa uns(3) dim(65536) based(pMa);
  dcl-s pK   pointer;
  dcl-s k    float(8) dim(16) based(pK);
  dcl-s pP   pointer;
  dcl-s p    float(8) dim(5) based(pP);
  dcl-s sa   float(4) dim(16);
  dcl-s sb   float(4) dim(16);
  dcl-s idx  int(10) dim(16);
  dcl-s n    int(10);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s g1   int(10);
  dcl-s q    int(10);
  dcl-s unica int(10) inz(-1);
  n = viNodo(v);
  pMa = noMapa(n);
  pK = %addr(noK) + (n - 1) * 128;
  pP = %addr(viPix) + (v - 1) * 40;
  for j = 0 to 15;
    g1 = %bitand(j * 11 : 15) + 1;           // salteados: si hay otra pieza, se ve antes
    if ponMuestras(v : a + (teI(g1) * p(1) + teJ(g1) * p(3)) * k(K_CX) : b + (teI(g1) * p(2) + teJ(g1) * p(4)) * k(K_CY) :
                   %addr(sa) : %addr(sb) : %addr(idx)) > 0;
      return -1;
    endif;
    for i = 1 to 16;
      q = 0;
      if idx(i) >= 0;
        q = piezaSitio(n : mapa(idx(i) + 1) : sa(i) : sb(i));
      endif;
      if unica < 0;
        unica = q;
      elseif q <> unica;
        return -1;
      endif;
    endfor;
  endfor;
  return unica;
end-proc;

// La pieza que hay en (a, b), en casillas del nodo n; q es lo que dice el mapa
dcl-proc piezaSitio inline;
  dcl-pi *n int(10);
    n int(10) value;
    q int(10) value;
    a float(4) value;
    b float(4) value;
  end-pi;
  dcl-s pK pointer;
  dcl-s k  float(8) dim(16) based(pK);
  if q <= PIEZAS;
    return q;
  endif;
  pK = %addr(noK) + (n - 1) * 128;
  if q = MIXTA;
    return piezaEn(n : k(K_X0) + a / k(K_CX) : k(K_Y0) + b / k(K_CY) : %int(b));
  endif;
  return piezaUno(n : q : k(K_X0) + a / k(K_CX) : k(K_Y0) + b / k(K_CY));
end-proc;

// Las 16 muestras (sa, sb), en casillas de la vista v; idx es la casilla, o -1 si esa muestra no cuenta
dcl-proc miraGrupo;
  dcl-pi *n;
    v    int(10) value;
    pA   pointer value;
    pB   pointer value;
    pI   pointer value;
    pCor pointer value;
  end-pi;
  dcl-s sa   float(4) dim(16) based(pA);
  dcl-s sb   float(4) dim(16) based(pB);
  dcl-s idx  int(10) dim(16) based(pI);
  dcl-s cor  float(4) dim(4) based(pCor);
  dcl-s pMa  pointer;
  dcl-s mapa uns(3) dim(65536) based(pMa);
  dcl-s pK   pointer;
  dcl-s k    float(8) dim(16) based(pK);
  dcl-s pH   pointer;
  dcl-s kh   float(8) dim(16) based(pH);
  dcl-s pP   pointer;
  dcl-s p    float(8) dim(6) based(pP);
  dcl-s pT   pointer;
  dcl-s t    float(4) dim(4) based(pT);
  dcl-s pie  int(10) dim(16);
  dcl-s ha   float(4) dim(16);
  dcl-s hb   float(4) dim(16);
  dcl-s hi   int(10) dim(16);
  dcl-s fa   float(4);
  dcl-s fb   float(4);
  dcl-s fua  float(4);
  dcl-s fub  float(4);
  dcl-s fva  float(4);
  dcl-s fvb  float(4);
  dcl-s la   float(4);
  dcl-s lb   float(4);
  dcl-s lw   float(4);
  dcl-s wa   float(4);
  dcl-s wb   float(4);
  dcl-s n    int(10);
  dcl-s h    int(10);
  dcl-s c    int(10);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s q    int(10);
  dcl-s w    int(10);
  dcl-s xx   float(8);
  dcl-s yy   float(8);
  n = viNodo(v);
  pMa = noMapa(n);
  pK = %addr(noK) + (n - 1) * 128;
  for i = 1 to 16;
    q = 0;
    if idx(i) >= 0;
      q = piezaSitio(n : mapa(idx(i) + 1) : sa(i) : sb(i));
    endif;
    pie(i) = q;
  endfor;
  // las de cada pieza, juntas
  for i = 1 to 16;
    q = pie(i);
    if q = 0;
      iter;
    endif;
    h = viHijo((v - 1) * 61 + q);
    if h = 0;
      c = 0;
      for j = i to 16;
        if pie(j) = q;
          pie(j) = 0;
          c += 1;
        endif;
      endfor;
      q = noPieza(n) + q - 1;
      cor(1) = cor(1) + pzR(q) * c;
      cor(2) = cor(2) + pzG(q) * c;
      cor(3) = cor(3) + pzB(q) * c;
      cor(4) = cor(4) + c;
      iter;
    endif;
    pH = %addr(noK) + (viNodo(h) - 1) * 128;
    if viTipo(h) = V_PUNTOS;
      pP = %addr(viPix) + (h - 1) * 40;
      for j = i to 16;
        if pie(j) = q;
          pie(j) = 0;
          xx = k(K_X0) + sa(j) / k(K_CX);
          yy = k(K_Y0) + sb(j) / k(K_CY);
          miraPunto(viNodo(h) : xx * kh(K_INV + 1) + yy * kh(K_INV + 3) + kh(K_INV + 5) :
                    xx * kh(K_INV + 2) + yy * kh(K_INV + 4) + kh(K_INV + 6) : p(5) : 1 : pCor);
        endif;
      endfor;
      iter;
    endif;
    // en casillas del mapa de h, o en trozos de su textura
    w = %si(viTipo(h) = V_MAPA : LADOM : viLado(h));
    lw = w;
    la = kh(K_CX) * kh(K_PX) * w / LADOM;
    lb = kh(K_CY) * kh(K_PY) * w / LADOM;
    pP = %addr(viDe) + ((v - 1) * 61 + q - 1) * 48;
    fua = p(1);
    fva = p(2);
    fa = p(3);
    fub = p(4);
    fvb = p(5);
    fb = p(6);
    for j = 1 to 16;
      wa = fa + sa(j) * fua + sb(j) * fva;
      wb = fb + sa(j) * fub + sb(j) * fvb;
      wa = (wa - %int(wa)) * la;
      wb = (wb - %int(wb)) * lb;
      ha(j) = wa;
      hb(j) = wb;
      hi(j) = %si((pie(j) = q) and (wa < lw) and (wb < lw) : %int(wb) * w + %int(wa) : -1);
      pie(j) = %si(pie(j) = q : 0 : pie(j));
    endfor;
    if viTipo(h) = V_MAPA;
      miraGrupo(h : %addr(ha) : %addr(hb) : %addr(hi) : pCor);
      iter;
    endif;
    for j = i to 16;
      if hi(j) >= 0;
        pT = viTex(h) + hi(j) * 16;
        for c = 1 to 4;
          cor(c) = cor(c) + t(c);
        endfor;
      endif;
    endfor;
  endfor;
end-proc;

// Baja desde la vista v mientras todo lo que se mira alrededor de (x, y) caiga en una sola pieza, y deja en
// v la vista a la que llega y en (x, y) su sitio en ella. Devuelve 0 si ahi hay que mirar mejor, o el
// numero de la pieza lisa (en todo el dibujo), o -1 si es un hueco. seguidos: lo que se mira son RACHA pixeles.
dcl-proc bajaVista;
  dcl-pi *n int(10);
    v     int(10);
    x     float(8);
    y     float(8);
    seguidos ind value;
  end-pi;
  dcl-s pL   pointer;
  dcl-s libre uns(3) dim(65536) based(pL);
  dcl-s pK   pointer;
  dcl-s k    float(8) dim(16) based(pK);
  dcl-s w    int(10);
  dcl-s h    int(10);
  dcl-s q    int(10);
  dcl-s xx   float(8);
  dcl-s yy   float(8);
  dcl-s z    float(8);
  dcl-s a    float(8);
  dcl-s b    float(8);
  w = v;
  xx = x;
  yy = y;
  q = 0;
  pK = %addr(noK) + (viNodo(w) - 1) * 128;
  dow viTipo(w) = V_MAPA;
    pL = %si(seguidos : viRacha(w) : viLibre(w));
    if pL = *null;
      leave;
    endif;
    z = cSuelo((xx - k(K_X0)) * k(K_IPX));
    if z <> 0;
      xx -= z * k(K_PX);
    endif;
    z = cSuelo((yy - k(K_Y0)) * k(K_IPY));
    if z <> 0;
      yy -= z * k(K_PY);
    endif;
    a = (xx - k(K_X0)) * k(K_CX);
    b = (yy - k(K_Y0)) * k(K_CY);
    if not (a < LADOM and b < LADOM);
      leave;
    endif;
    q = libre(%int(%max(b : 0)) * LADOM + %int(%max(a : 0)) + 1);
    if q = MIXTA;
      q = 0;
      leave;
    elseif q = 0;
      q = -1;
      leave;
    endif;
    h = viHijo((w - 1) * 61 + q);
    if h = 0;
      q = noPieza(viNodo(w)) + q - 1;
      leave;
    endif;
    q = 0;
    w = h;
    pK = %addr(noK) + (viNodo(w) - 1) * 128;
    z = xx * k(K_INV + 1) + yy * k(K_INV + 3) + k(K_INV + 5);
    yy = xx * k(K_INV + 2) + yy * k(K_INV + 4) + k(K_INV + 6);
    xx = z;
  enddo;
  v = w;
  x = xx;
  y = yy;
  return q;
end-proc;

// Un pixel entero, con el centro en (x, y): baja mientras caiga en una sola pieza, y luego lo mira por
// muestras. cor llega a cero.
dcl-proc miraPixel;
  dcl-pi *n;
    v    int(10) value;
    x    float(8) value;
    y    float(8) value;
    pCor pointer value;
  end-pi;
  dcl-s cor  float(4) dim(4) based(pCor);
  dcl-s pK   pointer;
  dcl-s k    float(8) dim(16) based(pK);
  dcl-s pP   pointer;
  dcl-s p    float(8) dim(5) based(pP);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s q    int(10);
  dcl-s a    float(8);
  dcl-s b    float(8);
  dcl-s esc  float(4);
  dcl-s lado int(10);
  q = bajaVista(v : x : y : *off);
  if q <> 0;
    liso(q : pCor);
    return;
  endif;
  if viFil(v) <> *null;
    pK = %addr(noK) + (viNodo(v) - 1) * 128;
    miraFiltro(v : (x - k(K_X0)) * k(K_IPX) : (y - k(K_Y0)) * k(K_IPY) : 1 : pCor);
    return;
  endif;
  esc = 1.0 / (MUESTRAS * MUESTRAS);
  pP = %addr(viPix) + (v - 1) * 40;
  if viTipo(v) = V_MAPA;
    pK = %addr(noK) + (viNodo(v) - 1) * 128;
    a = (x - k(K_X0)) * k(K_CX);
    b = (y - k(K_Y0)) * k(K_CY);
    miraBorde(v : %max(a : 0) : %max(b : 0) : pCor);
  elseif viTipo(v) = V_TEXTURA;
    miraTextura(viNodo(v) : x : y : p(5) : p(1) : p(2) : p(3) : p(4) : pCor);
  else;
    lado = %si(teDetalle : SUBLADO : MUESTRAS);
    esc = 1.0 / (lado * lado);
    for j = 0 to lado - 1;
      b = (j + 0.5) / lado - 0.5;
      for i = 0 to lado - 1;
        a = (i + 0.5) / lado - 0.5;
        miraPunto(viNodo(v) : x + a * p(1) + b * p(3) : y + a * p(2) + b * p(4) : p(5) : 1 : pCor);
      endfor;
    endfor;
  endif;
  for i = 1 to 4;
    cor(i) = cor(i) * esc;
  endfor;
end-proc;

dcl-proc liso;               // el color de una pieza, o nada si es -1
  dcl-pi *n;
    q    int(10) value;
    pCor pointer value;
  end-pi;
  dcl-s cor float(4) dim(4) based(pCor);
  if q > 0;
    cor(1) = pzR(q);
    cor(2) = pzG(q);
    cor(3) = pzB(q);
    cor(4) = 1;
  endif;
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
        miraEn(x : y : teCapa + (aEnt64(y - teOy) * tePaso + x - teOx) * 16);
      endfor;
    endfor;
  enddo;
  return *null;
end-proc;

dcl-proc miraEn;             // el pixel (x, y) de la pagina
  dcl-pi *n;
    x    int(10) value;
    y    int(10) value;
    pCor pointer value;
  end-pi;
  miraPixel(1 : teX + (x - teRx) * teUx + (y - teRy) * teVx : teY + (x - teRx) * teUy + (y - teRy) * teVy : pCor);
end-proc;

dcl-s tcNodo int(10);         // la que se esta haciendo
dcl-s tcTex  pointer;
dcl-s tcLado int(10);

dcl-proc texturador;         // hilo: filas de esa textura
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s t   float(4) dim(1) based(tcTex);
  dcl-s cor float(4) dim(4);
  dcl-s n   int(10);
  dcl-s f   int(10);
  dcl-s i   int(10);
  dcl-s x   int(10);
  dcl-s y   int(10);
  dcl-s s   float(8);
  dcl-s dx  float(8);
  dcl-s dy  float(8);
  dcl-s jx  float(8);
  dcl-s jy  float(8);
  dcl-s u   float(8);
  dcl-s v   float(8);
  dcl-s detalle float(8);
  n = tcNodo;
  s = %min(noPx(n) : noPy(n)) / TEXPIDE;
  // TEXPIDE limita la profundidad a la que se preparan mapas. Una vez en las medias,
  // elegir el nivel por los texeles que de verdad ocupa la celda hija en esta textura.
  detalle = tcLado * 1.0 / TEXPIDE;
  dx = (noX1(n) - noX0(n)) / tcLado;
  dy = (noY1(n) - noY0(n)) / tcLado;
  dow *on;
    f = siguienteFila();
    if f < 0;
      leave;
    endif;
    for y = f to %min(f + rpGrano : rpFin) - 1;
      for x = 0 to tcLado - 1;
        for i = 1 to 4;
          cor(i) = 0;
        endfor;
        // Una muestra en cada cuadrante y una en cada cuarto de cada eje. Se mueven de un
        // trozo a otro, pero las dos parejas opuestas conservan el centro del trozo: una
        // rampa de color da su media y los bordes rectos ya no ven solo dos posiciones.
        jx = (x + 0.5) * 0.7548776662466927 + (y + 0.5) * 0.5698402909980532;
        jy = (x + 0.5) * 0.5698402909980532 + (y + 0.5) * 0.2451223337533073;
        jx = (jx - cSuelo(jx)) * 0.5;
        jy = (jy - cSuelo(jy)) * 0.5;
        for i = 0 to 1;
          u = jx + 0.5 * i;
          v = %si(i = 0 : jy : 0.5 - jy);
          miraPunto(n : noX0(n) + (x + u) * dx : noY0(n) + (y + v) * dy : s : detalle : %addr(cor));
          miraPunto(n : noX0(n) + (x + 1 - u) * dx : noY0(n) + (y + 1 - v) * dy :
                    s : detalle : %addr(cor));
        endfor;
        for i = 1 to 4;
          t((y * tcLado + x) * 4 + i) = cor(i) / 4;
        endfor;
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
  dcl-s i   int(10);
  dcl-s k   int(10);
  dcl-s s   float(8);
  if noTex(n) <> *null;
    return *on;
  endif;
  s = %min(noPx(n) : noPy(n)) / TEXPIDE;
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
  tcLado = %si(noFino(n) : teTex : TEXDENTRO);
  pT = reserva(%div(4 * tcLado * tcLado - 1 : 3) * 16);
  if pT = *null;
    falla('no hay memoria para un patron');
    return *off;
  endif;
  tcNodo = n;
  tcTex = pT;
  lanzaObreros(%paddr(texturador) : 0 : tcLado : 4 : MAXREPARTO);
  texturador(*null);
  esperaObreros();
  reduceTex(pT : tcLado);
  noTex(n) = pT;
  noLadoT(n) = tcLado;
  return *on;
end-proc;

dcl-proc reduceTex;
  dcl-pi *n;
    pT pointer value;
    w  int(10) value;
  end-pi;
  dcl-s t float(4) dim(1) based(pT);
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
  dcl-s w    int(10) dim(PIEZAS);
  dcl-s pL   pointer;
  dcl-s l    float(8) dim(6) based(pL);
  dcl-s i    int(10);
  dcl-s k    int(10);
  dcl-s p    float(8);
  dcl-s a    float(8);
  dcl-s b    float(8);
  if x0 < noX0(n) or y0 < noY0(n) or x1 >= noX1(n) or y1 >= noY1(n);
    return -1;
  endif;
  // Si ningun lado la cruza, las vueltas son las mismas en toda la zona, y se cuentan arriba y abajo: los lados
  // horizontales no estan en la lista, y si uno la parte salen distintas. Que un vertice de otro sitio este a la misma
  // altura da igual.
  for i = 0 to noLados(n) - 1;
    pL = pLad + aEnt64(noLado(n) + i) * 48;
    if l(4) < y0 or l(2) > y1 or %min(l(1) : l(3)) > x1;
      iter;
    endif;
    p = (l(3) - l(1)) / (l(4) - l(2));
    if %max(l(1) : l(3)) >= x0;
      a = l(1) + (%max(l(2) : y0) - l(2)) * p;
      b = l(1) + (%min(l(4) : y1) - l(2)) * p;
      if %max(a : b) >= x0 and %min(a : b) <= x1;
        return -1;
      endif;
      if %min(a : b) > x1;
        iter;
      endif;
    endif;
    k = %int(l(6)) - noPieza(n) + 1;            // queda a la izquierda
    if l(2) <= y0 and l(4) > y0;
      v(k) = v(k) + %int(l(5));
    endif;
    if l(2) <= y1 and l(4) > y1;
      w(k) = w(k) + %int(l(5));
    endif;
  endfor;
  for i = 1 to noCuantas(n);
    if v(i) <> w(i);
      return -1;
    endif;
  endfor;
  k = laDeArriba(n : %addr(v));
  teBajo = 0;
  if k > 0;
    v(k) = 0;
    teBajo = laDeArriba(n : %addr(v));
  endif;
  return k;
end-proc;

dcl-proc sueltaNodos;
  dcl-s i int(10);
  for i = 1 to nVis;
    libera(viLibre(i));
    libera(viRacha(i));
    libera(viFil(i));
  endfor;
  nVis = 0;
  for i = 1 to nNodo;
    libera(noMapa(i));
    libera(noBanda(i));
    libera(noLista(i));
    libera(noUnos(i));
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
    pat  int(20) value;
    zona float(8) value;
  end-pi;
  dcl-s capa pointer inz(*null);
  dcl-s bien ind;
  if apuntando or prohibida(pat : zona);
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

// Prepara el patron pat para pintarlo por filas con filaTeselas, sin capa; se acaba con acabaTeselas.
// *off si no vale, o si falla.
dcl-proc teselasDirectas;
  dcl-pi *n ind;
    pat  int(20) value;
    zona float(8) value;
  end-pi;
  dcl-s y0 int(10);
  dcl-s i  int(20);
  dcl-s t  float(4) dim(1) based(teLosa);
  dcl-s lisos int(20) inz(0);
  dcl-s uno float(4) inz(0.99999);     // una suma de fracciones no siempre llega
  if apuntando or prohibida(pat : zona);
    return *off;
  endif;
  if not preparaTeselas(pat) or pError <> *null;
    sueltaNodos();
    return *off;
  endif;
  y0 = %int(g(G_REC + 2));
  teOx = teX0;
  teOy = y0;
  if not teRepite;
    return *on;
  endif;
  teLosa = reservaCeros(aEnt64(teLx) * teLy : 16);
  if teLosa = *null;
    falla('no hay memoria para un patron');
    sueltaNodos();
    return *off;
  endif;
  teCapa = teLosa;
  tePaso = teLx;
  miraCeldas(y0 : y0 + teLy : teX0 + teLx);
  for i = 1 to aEnt64(teLx) * teLy;
    lisos += %si(t(4 * i) >= uno : 1 : 0);
  endfor;
  teOpaca = lisos = aEnt64(teLx) * teLy;
  if teOpaca;
    teLosaB = reserva(aEnt64(teLx) * teLy * 3);
    if teLosaB = *null;
      teOpaca = *off;
    else;
      liPasa(teLosaB : teLosa : teLx * teLy);
    endif;
  endif;
  return *on;
end-proc;

dcl-proc acabaTeselas;
  libera(teLosa);
  libera(teLosaB);
  teLosa = *null;
  teLosaB = *null;
  teOpaca = *off;
  sueltaNodos();
end-proc;

dcl-proc conPatrones;
  dcl-pi *n ind;
    pat int(20) value;
  end-pi;
  return dato(dato(pat : '/Resources') : '/Pattern') >= 0;
end-proc;

dcl-proc prohibida;          // solo merece la pena si hay patrones dentro o muchisimas teselas
  dcl-pi *n ind;
    pat  int(20) value;
    zona float(8) value;         // el mismo patron, siempre de la misma manera aunque se vea poco trozo
  end-pi;
  dcl-s m   float(8) dim(6);
  dcl-s x   float(8);
  dcl-s caja float(8) dim(4);
  if conPatrones(pat);
    return *off;
  endif;
  m(1) = 1;
  m(4) = 1;
  matrizPatron(pat : %addr(m));
  multiplica(%addr(m) : %addr(matBase) : %addr(m));
  x = %abs(numero(dato(pat : '/XStep') : 0) * numero(dato(pat : '/YStep') : 0));
  if numeros(dato(pat : '/BBox') : %addr(caja) : 4) = 4;
    if (caja(3) - caja(1)) * (caja(4) - caja(2)) >= x * 5000;
      return *off;            // tambien cuenta lo que se solapa dentro de un solo paso
    endif;
  endif;
  x *= %abs(m(1) * m(4) - m(2) * m(3));
  return %max((g(G_REC + 3) - g(G_REC + 1)) * (g(G_REC + 4) - g(G_REC + 2)) : zona) < x * 5000;
end-proc;

dcl-proc preparaTeselas;
  dcl-pi *n ind;
    pat int(20) value;
  end-pi;
  teDetalle = conPatrones(pat);
  if preparaVistas(pat);
    return *on;
  endif;
  if not teDetalle or pError <> *null;
    return *off;
  endif;
  // Si el arbol es demasiado costoso, prepararlo de nuevo con texturas.
  sueltaNodos();
  teDetalle = *off;
  return preparaVistas(pat);
end-proc;

// Las aristas horizontales no se guardan. Dos verticales opuestas de alto
// completo, en los extremos de la caja, encierran un rectangulo sin huecos.
// En la raiz no hay que combinarlo con el color de un patron exterior.
dcl-proc celdaLisa;
  dcl-pi *n ind;
    n int(10) value;
  end-pi;
  dcl-s a float(8) dim(12) based(pLad);
  if n <> 1 or noPieza(1) <> 1 or noLado(1) <> 0 or noCuantas(1) <> 1 or noLados(1) <> 2
     or pzHijo(1) >= 0 or noX1(1) - noX0(1) <> noPx(1) or noY1(1) - noY0(1) <> noPy(1);
    return *off;
  endif;
  return a(1) = a(3) and a(7) = a(9) and %abs(a(5)) = 1 and a(5) = -a(11)
     and a(2) = noY0(1) and a(8) = noY0(1) and a(4) = noY1(1) and a(10) = noY1(1)
     and %min(a(1) : a(7)) = noX0(1) and %max(a(1) : a(7)) = noX1(1);
end-proc;

dcl-proc preparaVistas;
  dcl-pi *n ind;
    pat int(20) value;
  end-pi;
  dcl-s coste float(8) inz(0);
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
  dcl-s pasos int(10) inz(0);
  dcl-s y0   int(10);
  dcl-s y1   int(10);
  dcl-s tapa ind inz(*off);      // debajo del patron en el que se empieza hay otro
  teHayFondo = *off;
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
  teLisa = celdaLisa(n);
  if teLisa;
    // Basta repetir un pixel. No hace falta construir mapas ni texturas.
    teNodo = n;
    teLx = 1;
    teLy = 1;
    teRepite = *on;
    return *on;
  endif;
  // mientras toda la zona caiga dentro de una pieza llena de otro patron, se empieza en ese. Si tiene huecos, por ellos se
  // ve la pieza de debajo; y si no la hay, lo que se viera por los de fuera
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
    if teBajo > 0;
      i = noPieza(n) + teBajo - 1;
      tapa = pzHijo(i) >= 0;
      if not tapa;
        teHayFondo = *on;
        teFondo(1) = pzR(i);
        teFondo(2) = pzG(i);
        teFondo(3) = pzB(i);
      endif;
    endif;
    if not hijoDe(q : 20000);
      return *off;
    endif;
    n = pzNodo(q);
    pasos += 1;
    if pasos > MAXNODO;            // ha vuelto a pasar por alguno: un patron que se contiene a si mismo
      return *off;
    endif;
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
  tapa = tapa and q <= 0;        // si se ve un color liso y nada mas, los huecos dan igual
  s = %sqrt(%abs(teUx * teVy - teUy * teVx)) / MUESTRAS;
  if %min(noPx(n) : noPy(n)) < s * CELDAMIN;
    return *off;                 // hasta las celdas de fuera son diminutas
  endif;
  teS = s;
  for i = 0 to 15;
    teI(i + 1) = (%rem(i : 4) + 0.5) / 4 - 0.5;
    teJ(i + 1) = (%div(i : 4) + 0.5) / 4 - 0.5;
  endfor;
  // (sin nada dentro, el doble de trozos apenas se nota, y puede haber cientos de pinturas asi en una pagina)
  teTex = %si(conPatrones(pat) : TEXCELDA : TEXDENTRO);
  teRepite = periodo(teX1 - teX0 : y1 - y0);
  // Cuenta solo el periodo que se pinta. Por debajo de medio pixel se
  // promedian las piezas aun en el camino de mayor detalle.
  teDetalle = teDetalle and aEnt64(teLx) * teLy <= 1500000;
  teMin = %si(teDetalle : MUESTRAS * 0.5 : CELDAMIN);
  if not prepara(n : s : 0 : *on);
    return *off;
  endif;
  if teDetalle;
    // Una consulta de mapa y las aristas que haya que mirar en cada nodo.
    for i = 1 to nNodo;
      if noMapa(i) <> *null;
        coste += 1 + noCoste(i);
      endif;
    endfor;
    if coste * teLx * teLy * SUBLADO * SUBLADO > MAXCOSTE;
      return *off;
    endif;
  endif;
  // las que se veran por trozos, y que ninguna de dentro tenga huecos, ni la primera si debajo hay otro patron
  q = nNodo;
  for i = 1 to q;
    if noVisto1(i) > 0 and %min(noPx(i) : noPy(i)) < noVisto1(i) * teMin;
      if not mediasDe(i);
        return *off;
      endif;
    endif;
  endfor;
  for i = 1 to q;
    if noVisto1(i) > 0 and (i <> n or tapa);
      if not mediaDe(i : PESOMIN : 1);
        return *off;
      endif;
    endif;
  endfor;
  for i = 1 to q;
    if not teDetalle and noMapa(i) <> *null and noK(i * 16) < noVisto1(i) * TEXHASTA;
      if not texturaCelda(i);
        return *off;
      endif;
    endif;
  endfor;
  // punto a punto no se acabaria: tesela a tesela. Si sale de la textura, que ya esta hecha, los lados ni se miran
  if noMapa(n) <> *null and noK(n * 16) >= teS * TEXHASTA and noCoste(n) * teLx * teLy * 256 > MAXCOSTE;
    return *off;
  endif;
  if vistaDe(n : teUx : teUy : teVx : teVy : teS) = 0;
    return *off;
  endif;
  lanzaObreros(%paddr(filtrador) : 1 : nVis + 1 : 1 : %min(nVis : 8));
  filtrador(*null);
  esperaObreros();
  return pError = *null;
end-proc;

// Si el paso de las celdas son pixeles justos, el dibujo se repite: deja en teLx y teLy lo que hay que
// dibujar de w x h. *off si es todo.
dcl-proc periodo;
  dcl-pi *n ind;
    w int(10) value;
    h int(10) value;
  end-pi;
  dcl-s det  float(8);
  dcl-s ax   float(8);
  dcl-s ay   float(8);
  dcl-s bx   float(8);
  dcl-s by1  float(8);
  teLx = w;
  teLy = h;
  det = teUx * teVy - teUy * teVx;
  ax = noPx(teNodo) * teVy / det;
  ay = -noPx(teNodo) * teUy / det;
  bx = -noPy(teNodo) * teVx / det;
  by1 = noPy(teNodo) * teUx / det;
  if esEntero(ax) and esEntero(by1) and %abs(ay) < 1e-7 and %abs(bx) < 1e-7
     and %abs(ax) > 0.5 and %abs(by1) > 0.5;
    if %abs(ax) < w;
      teLx = %int(cSuelo(%abs(ax) + 0.5));
    endif;
    if %abs(by1) < h;
      teLy = %int(cSuelo(%abs(by1) + 0.5));
    endif;
  endif;
  return teLx < w or teLy < h;
end-proc;

// Dibuja los pixeles [teX0, x1) x [y0, y1) en teCapa
dcl-proc miraCeldas;
  dcl-pi *n;
    y0 int(10) value;
    y1 int(10) value;
    x1 int(10) value;
  end-pi;
  dcl-s fin int(10);
  dcl-s y   int(10);
  if teLisa;
    liso(1 : teCapa + (aEnt64(y0 - teOy) * tePaso + teX0 - teOx) * 16);
    return;
  endif;
  fin = teX1;
  teX1 = x1;
  lanzaObreros(%paddr(mirador) : y0 : y1 : 4 : %int(%min(aEnt64(y1 - y0) * (x1 - teX0) / 5000 + 1 : MAXREPARTO)));
  mirador(*null);
  esperaObreros();
  teX1 = fin;
  if teHayFondo;
    for y = y0 to y1 - 1;
      ponFondo(teCapa + (aEnt64(y - teOy) * tePaso + teX0 - teOx) * 16 : x1 - teX0 : *null);
    endfor;
  endif;
end-proc;

// Pone teFondo debajo de n pixeles, menos en los que no se ven (pCo, como en filaTeselas)
dcl-proc ponFondo;
  dcl-pi *n;
    pD  pointer value;
    n   int(20) value;
    pCo pointer value;
  end-pi;
  dcl-s d  float(4) dim(1) based(pD);
  dcl-s co float(4) dim(1) based(pCo);
  dcl-s uno float(4) inz(1);
  dcl-s q  float(4);
  dcl-s i  int(20);
  for i = 0 to n - 1;
    if pCo <> *null;
      if co(i + 1) <= 0;
        iter;
      endif;
    endif;
    q = %max(uno - d(4 * i + 4) : 0);
    d(4 * i + 1) = d(4 * i + 1) + q * teFondo(1);
    d(4 * i + 2) = d(4 * i + 2) + q * teFondo(2);
    d(4 * i + 3) = d(4 * i + 3) + q * teFondo(3);
    d(4 * i + 4) = uno;
  endfor;
end-proc;

dcl-proc pintaTeselas;
  dcl-pi *n;
    capa pointer value;
  end-pi;
  dcl-s y0   int(10);
  dcl-s y1   int(10);
  dcl-s y    int(10);
  dcl-s x    int(10);
  dcl-s n    int(10);
  dcl-s w    int(10);
  dcl-s p    pointer;
  teCapa = capa;
  teOx = 0;
  teOy = 0;
  tePaso = ancho;
  y0 = %int(g(G_REC + 2));
  y1 = %int(g(G_REC + 4));
  w = teX1 - teX0;
  miraCeldas(y0 : y0 + teLy : teX0 + teLx);
  if teLx < w;
    for y = y0 to y0 + teLy - 1;
      p = capa + (aEnt64(y) * ancho + teX0) * 16;
      x = teLx;
      dow x < w;
        n = %min(x : w - x);
        copia(p + x * 16 : p : n * 16);
        x += n;
      enddo;
    endfor;
  endif;
  for y = y0 + teLy to y1 - 1;
    p = capa + (aEnt64(y) * ancho + teX0) * 16;
    copia(p : p - aEnt64(teLy) * ancho * 16 : w * 16);
  endfor;
end-proc;

// Los pixeles [a, z) de la fila y, sobre blanco o tapandolo todo, directos a los bytes de la pagina: la capa, cinco
// veces mayor, ni se estrena (ver liEnBytes). *off si no es el caso. pO: sitio para una fila.
dcl-proc teselasBytes;
  dcl-pi *n ind;
    y   int(10) value;
    a   int(10) value;
    z   int(10) value;
    pCo pointer value;
    pO  pointer value;
  end-pi;
  dcl-s co float(4) dim(1) based(pCo);
  dcl-s c  float(4) dim(1) based(pO);
  dcl-s pB pointer;
  dcl-s b  uns(3) dim(1) based(pB);
  dcl-s p  pointer;
  dcl-s i  int(20);
  dcl-s x  int(10);
  dcl-s o  int(10);
  dcl-s n  int(10);
  dcl-s medias int(10) inz(0);         // pixeles tapados a medias
  dcl-s claros int(10) inz(0);         // y en los que queda blanco
  dcl-s uno float(4) inz(1);
  dcl-s m  float(4);
  dcl-s q  float(4);
  if pCapa <> liCapa or cpModo <> 0 or cpRec <> *null or cpSua <> *null or cpAlfa <> 1;
    return *off;
  endif;
  if (liB(y + 1) > liA(y + 1) or liVacio = 0) and not (teOpaca and pCo = *null);
    return *off;
  endif;
  liEnBytes(y : a : z : 0 : 0.00392156862745098);
  pB = pImagen + (aEnt64(y) * ancho + a) * 3;
  if pCo <> *null;
    pCo = pCo + a * 4;
    for i = 1 to z - a;
      medias += %si((co(i) > 0) and (co(i) < uno) : 1 : 0);
      claros += %si(co(i) < uno : 1 : 0);
    endfor;
  endif;
  if teOpaca and medias = 0;
    if claros > 0;
      liCallado = *on;
    endif;
    p = teLosaB + aEnt64(%rem(%max(y - teOy : 0) : teLy)) * teLx * 3;
    x = a;
    dow x < z;
      o = %rem(%max(x - teOx : 0) : teLx);
      n = %min(teLx - o : z - x);
      copia(pB + (x - a) * 3 : p + o * 3 : n * 3);
      x += n;
    enddo;
    if pCo <> *null;
      for i = 0 to z - a - 1;
        n = %si(co(i + 1) > 0 : 0 : 255);
        b(3 * i + 1) = %bitor(b(3 * i + 1) : n);
        b(3 * i + 2) = %bitor(b(3 * i + 2) : n);
        b(3 * i + 3) = %bitor(b(3 * i + 3) : n);
      endfor;
    endif;
    return *on;
  endif;
  filaTeselas(y : a : z : %si(pCo = *null : pCo : pCo - a * 4) : pO);
  for i = 0 to z - a - 1;
    m = uno;
    if pCo <> *null;
      m = %min(co(i + 1) : uno);
    endif;
    q = uno - c(4 * i + 4) * m;
    claros += %si(q > 0 : 1 : 0);
    c(4 * i + 1) = c(4 * i + 1) * m + q;
    c(4 * i + 2) = c(4 * i + 2) * m + q;
    c(4 * i + 3) = c(4 * i + 3) * m + q;
  endfor;
  if claros > 0;
    liCallado = *on;
  endif;
  liPasa(pB : pO : z - a);
  return *on;
end-proc;

// Los pixeles [a, z) de la fila y, a partir de pD. pCo dice cuanto se ve de cada uno (como la de
// cuantoSeVe): los que no se ven quedan a cero.
dcl-proc filaTeselas;
  dcl-pi *n;
    y   int(10) value;
    a   int(10) value;
    z   int(10) value;
    pCo pointer value;
    pD  pointer value;
  end-pi;
  dcl-s co float(4) dim(1) based(pCo);
  dcl-s pP pointer;
  dcl-s pix float(8) dim(5) based(pP);
  dcl-s fx float(8);
  dcl-s fy float(8);
  dcl-s sx float(8);
  dcl-s v  int(10);
  dcl-s q  int(10);
  dcl-s i  int(10);
  dcl-s p  pointer;
  dcl-s x  int(10);
  dcl-s o  int(10);
  dcl-s n  int(10);
  if teLosa <> *null;
    // (el camino no se sale de lo preparado, pero si el redondeo lo saca no se lee fuera)
    p = teLosa + aEnt64(%rem(%max(y - teOy : 0) : teLy)) * teLx * 16;
    x = a;
    dow x < z;
      o = %rem(%max(x - teOx : 0) : teLx);
      n = %min(teLx - o : z - x);
      copia(pD + aEnt64(x - a) * 16 : p + aEnt64(o) * 16 : aEnt64(n) * 16);
      x += n;
    enddo;
    return;
  endif;
  // de tramo en tramo: lo que es igual para todos sus pixeles se mira una vez
  x = a;
  dow x < z;
    n = %min(RACHA : z - x);
    v = 1;
    q = 0;
    sx = x + RACHA * 0.5 - 0.5 - teRx;
    fx = teX + sx * teUx + (y - teRy) * teVx;
    fy = teY + sx * teUy + (y - teRy) * teVy;
    q = bajaVista(v : fx : fy : *on);
    pP = %addr(viPix) + (v - 1) * 40;
    for i = 0 to n - 1;
      p = pD + aEnt64(x + i - a) * 16;
      sinPunto(p);
      if q <> 0;
        liso(q : p);
        iter;
      endif;
      if pCo <> *null;
        if co(x + i + 1) <= 0;
          iter;
        endif;
      endif;
      sx = i - (RACHA * 0.5 - 0.5);
      miraPixel(v : fx + sx * pix(1) : fy + sx * pix(2) : p);
    endfor;
    x += n;
  enddo;
  if teHayFondo;
    ponFondo(pD : z - a : %si(pCo = *null : pCo : pCo + a * 4));
  endif;
end-proc;
