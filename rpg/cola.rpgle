**FREE
// Fiuu-Boom: rellenos lisos en espera. Un relleno corriente (de un color, sin mascara ni modo de fusion, sobre la capa de
// la pagina) no se pinta al leerlo: se apuntan sus aristas, y se pintan todos juntos, por bandas de filas entre
// los hilos, cuando algo distinto va a tocar la capa. En cada banda van en su orden, asi que sale lo mismo.
//
// Lo que queda al acabar la pagina ya no pasa por la capa: cada banda se compone en un sitio pequeno, que cabe en la cache, sobre lo
// que hubiera, y pasa a bytes de una vez. Si no se ha pintado nada mas, la capa no llega a usarse.
//
// Quien pinte en la capa de la pagina por su cuenta llama antes a colaVuelca(). Ya lo hacen por el pintaFila,
// liVale, liCaja y lanzaObreros. Si antes se dice donde va a caer (colaAparta) y ahi no hay nada apuntado, siguen en espera.

dcl-c CO_MAX  32768;         // rellenos apuntados
dcl-c CO_ARI  4194304;       // aristas entre todos
dcl-c CO_ARI0 1048576;       // el sitio se pide de una vez, que solo ocupa lo que se usa: crecer es copiar
dcl-c CO_UNO  1048576;       // y en uno solo
dcl-c CO_BLO  64;            // de tantas en tantas se sabe de que fila a que fila van

dcl-s quN     int(10);
dcl-s quNAri  int(20);
dcl-s pQuAri  pointer;       // como en pAri: 40 bytes por arista
dcl-s quCapA  int(20);
dcl-s quIni   int(20) dim(CO_MAX);     // su primera arista, y cuantas
dcl-s quCua   int(10) dim(CO_MAX);
dcl-s quXd    float(8) dim(CO_MAX);    // lo que cae a la derecha de aqui no cuenta
dcl-s quY0    int(10) dim(CO_MAX);
dcl-s quY1    int(10) dim(CO_MAX);
dcl-s quX0    int(10) dim(CO_MAX);     // recorte
dcl-s quX1    int(10) dim(CO_MAX);
dcl-s quPar   ind dim(CO_MAX);
dcl-s quFran  ind dim(CO_MAX);         // no son aristas: son las quCua franjas que siguen a la quIni (guiones.rpgle); se suman, si quPar
dcl-s quLet   ind dim(CO_MAX);         // tampoco: es una letra ya hecha, con quCua puntos desde el quIni (letras.rpgle), y su sitio y su matriz
dcl-s quMat   float(8) dim(262144);    // son estos: x, y, y los seis de siempre
dcl-s quR     float(4) dim(CO_MAX);
dcl-s quG     float(4) dim(CO_MAX);
dcl-s quB     float(4) dim(CO_MAX);
dcl-s quAlfa  float(4) dim(CO_MAX);
dcl-s quCaja  int(10) dim(262144);     // recorte de bordes a medias, como en czCaja, o un 0
dcl-s quDirecto ind;                   // a bytes, sin pasar por la capa
dcl-s quMal   ind;
dcl-s quVeces int(20);                 // cuantas veces se ha vaciado, o se ha pintado algo sin pasar por aqui
dcl-s quXa    int(10) dim(CO_MAX);     // columnas que toca
dcl-s quXz    int(10) dim(CO_MAX);
dcl-s quBa    float(4) dim(65552);     // CO_ARI / CO_BLO: lo mas alto y lo mas bajo de cada bloque de aristas
dcl-s quBz    float(4) dim(65552);
dcl-s coLibre ind;                     // lo que se esta pintando no toca nada de lo apuntado
dcl-s quHecho int(10) dim(1280);       // en cada banda de FILASB filas, cuantos de los primeros estan ya pintados en la capa
dcl-s quTrozos int(10);                // veces que colaAparta ha pintado bastante desde que se vacio
dcl-s quPri   int(10);                 // el primero que se mira, y la capa en la que van
dcl-s quLienzo  pointer;
dcl-s quSolo  ind;                     // se esta pintando uno que no espera
dcl-s quMasc  pointer;                 // y va a traves de esta mascara de recorte, o *null
dcl-s quARec  ind;                     // o no se pinta: es un recorte (recortaFila)
dcl-c CO_YA   100000.0;                // pixeles desde los que un relleno para la capa de un grupo se reparte

// Sitio de trabajo de cada hilo, que se queda para la vez siguiente
dcl-s quTurno int(10);
dcl-s quPasoS int(20);                 // bytes de cada uno
dcl-s pQuSit  pointer;
dcl-s quCapS  int(20);
dcl-s quPT    pointer dim(MAXREPARTO);  // y lo que crece con las aristas de la banda
dcl-s quCapT  int(20) dim(MAXREPARTO);
dcl-s quPM    pointer dim(MAXREPARTO);
dcl-s quCapM  int(20) dim(MAXREPARTO);

// Apunta el relleno de las aristas que hay, en las filas [y0, y1). *off si no es de los que valen.
dcl-proc colaPon;
  dcl-pi *n ind;
    y0  int(10) value;
    y1  int(10) value;
    par ind value;
  end-pi;
  dcl-s caja ind;
  dcl-s ya   ind;                      // no espera
  if fuente <> F_LISO or g(G_FUSION) <> 0 or capaKo or oculto > 0 or reEstado > 1 or (reEstado = 1 and reVirgen)
     or pSuave(nivel) <> *null or nAri > CO_UNO;
    return *off;
  endif;
  caja = pRecorte(nivel) <> *null and czCaja(nivel * 8 - 7) = 1;
  ya = pCapa <> liCapa;                // en la de un grupo, o con una mascara, no se espera, pero si es grande se pinta entre todos
  if pRecorte(nivel) <> *null and not caja and not ya;
    ya = not apPide(AP_VECES);
  endif;
  if ya;
    if (y1 - y0) * (entre(ariX1 : g(G_REC + 1) : g(G_REC + 3)) - entre(ariX0 : g(G_REC + 1) : g(G_REC + 3))) < CO_YA;
      return *off;
    endif;
    colaAparta(ariX0 : ariY0 : ariX1 : ariY1);
  endif;
  if not ya and nAri > 0 and fuR = 1 and fuG = 1 and fuB = 1 and fuAlfa = 1;
    if blancoSobra(y0 : y1);
      return *on;
    endif;
  endif;
  if not colaMete(y0 : y1 : par);
    return *off;
  endif;
  if nAri = 0;
    return *on;
  endif;
  quR(quN) = fuR;
  quG(quN) = fuG;
  quB(quN) = fuB;
  quAlfa(quN) = fuAlfa;
  if caja;
    copia(%addr(quCaja) + (quN - 1) * 32 : %addr(czCaja) + (nivel - 1) * 32 : 32);
  endif;
  if ya;
    quARec = *off;
    quMasc = %si(caja : *null : pRecorte(nivel));
    colaYa(y0 : y1);
  endif;
  coLibre = *off;
  return *on;
end-proc;

// Un blanco opaco donde la pagina sigue en blanco y no espera nada debajo no cambia nada: no se apunta. Es el fondo blanco
// que muchas paginas pintan lo primero; apuntado, toca a todo lo que venga y obliga a pintar en la capa lo que espera.
// El papel ya no se puede quitar, como en quCompon. El gasto, con el tope de papelVirgen. Dentro de un formulario que se esta
// guardando para repetirlo (rfGuarda) no: la proxima vez puede caer sobre algo.
dcl-proc blancoSobra;
  dcl-pi *n ind;
    y0 int(10) value;
    y1 int(10) value;
  end-pi;
  dcl-s a int(10);
  dcl-s z int(10);
  dcl-s i int(10);
  dcl-s n int(10) inz(0);
  if liVacio <> 1 or rfDentro > 0 or frN > 0 or gcN > 0 or gcVirgen <> *null or apN > 0 or reEstado > 0
     or pvGasto + quN + (y1 - y0) > PV_MAX;
    return *off;
  endif;
  a = %int(entre(cSuelo(ariX0) - 1 : g(G_REC + 1) : g(G_REC + 3)));
  z = %int(entre(cTecho(ariX1) + 1 : g(G_REC + 1) : g(G_REC + 3)));
  pvGasto += quN + (y1 - y0);
  for i = y0 + 1 to y1;
    if liB(i) > liA(i) and liA(i) < z and liB(i) > a;
      return *off;
    endif;
  endfor;
  for i = 1 to quN;
    n += %si(quXa(i) < z : 1 : 0) * %si(quXz(i) > a : 1 : 0) * %si(quY0(i) < y1 : 1 : 0) * %si(quY1(i) > y0 : 1 : 0);
  endfor;
  if n > 0;
    return *off;
  endif;
  if not papelTapa;                    // si luego hay que quitar el papel, se empezaria la pagina otra vez
    if usaFusion(pgRecursos : 0) = UF_SI;
      return *off;
    endif;
  endif;
  liCallado = *on;
  return *on;
end-proc;

// Pinta ahora el ultimo apuntado, y lo quita
dcl-proc colaYa;
  dcl-pi *n;
    y0  int(10) value;
    y1  int(10) value;
  end-pi;
  quDirecto = *off;
  quPri = quN;
  quLienzo = pCapa;
  quSolo = *on;
  colaReparte(y0 : y1);
  quSolo = *off;
  quMasc = *null;
  quN -= 1;
  quNAri = quIni(quN + 1);
end-proc;

// Un recorte grande con las aristas que hay: la mascara, entre todos. *off si no es para tanto
dcl-proc colaRecorta;
  dcl-pi *n ind;
    par ind value;
  end-pi;
  dcl-s y0 int(10);
  dcl-s y1 int(10);
  y0 = %int(g(G_REC + 2));
  y1 = %int(g(G_REC + 4));
  if (y1 - y0) * (g(G_REC + 3) - g(G_REC + 1)) < CO_YA or nAri = 0 or nAri > CO_UNO or numHilos < 2;
    return *off;
  endif;
  if not colaMete(y0 : y1 : par);
    return *off;
  endif;
  quARec = *on;
  colaYa(y0 : y1);
  quARec = *off;
  return *on;
end-proc;

// Apunta las aristas que hay, sin el color. *off si no hay sitio
dcl-proc colaMete;
  dcl-pi *n ind;
    y0  int(10) value;
    y1  int(10) value;
    par ind value;
  end-pi;
  dcl-s p pointer;
  dcl-s n int(20);
  if quN >= CO_MAX or quNAri + nAri > CO_ARI;
    coLibre = *off;
    colaVuelca();
  endif;
  if quNAri + nAri > quCapA;
    n = %min(%max(CO_ARI0 : 2 * (quNAri + nAri)) : CO_ARI);
    p = amplia(pQuAri : n * 40);
    if p = *null;
      return *off;
    endif;
    pQuAri = p;
    quCapA = n;
  endif;
  if nAri = 0;
    return *on;
  endif;
  copia(pQuAri + quNAri * 40 : pAri : nAri * 40);
  quAcota(quNAri : nAri);
  quN += 1;
  quXa(quN) = %int(entre(cSuelo(ariX0) - 1 : g(G_REC + 1) : g(G_REC + 3)));
  quXz(quN) = %int(entre(cTecho(ariX1) + 1 : g(G_REC + 1) : g(G_REC + 3)));
  quIni(quN) = quNAri;
  quCua(quN) = %int(nAri);
  quNAri += nAri;
  quXd(quN) = g(G_REC + 3);
  quY0(quN) = y0;
  quY1(quN) = y1;
  quX0(quN) = %int(g(G_REC + 1));
  quX1(quN) = %int(g(G_REC + 3));
  quPar(quN) = par;
  quFran(quN) = *off;
  quLet(quN) = *off;
  quCaja(quN * 8 - 7) = 0;
  return *on;
end-proc;

// Apunta una letra de la fuente activa con matG, si ya se ha dibujado otra igual: solo donde va. Sus aristas las sacan los hilos,
// banda a banda. *off si no es el caso, y hay que seguir como siempre.
dcl-proc colaLetra;
  dcl-pi *n ind;
    gid int(10) value;
  end-pi;
  dcl-s cla float(8) dim(10);
  dcl-s igual ind;
  dcl-s caja ind;
  dcl-s s   int(10);
  dcl-s i   int(10);
  dcl-s x   float(8);
  dcl-s y   float(8);
  dcl-s x0  float(8) inz(1e30);
  dcl-s y0  float(8) inz(1e30);
  dcl-s x1  float(8) inz(-1e30);
  dcl-s y1  float(8) inz(-1e30);
  if pCapa <> liCapa or g(G_FUSION) <> 0 or capaKo or apuntando or oculto > 0 or reEstado > 0 or pSuave(nivel) <> *null
     or g(G_RELL + C_PAT) >= 0 or g(G_RELL + C_ESP) = E_PATRON or pCoX = *null;
    return *off;
  endif;
  caja = pRecorte(nivel) <> *null;
  if caja;
    if czCaja(nivel * 8 - 7) = 0;
      return *off;
    endif;
  endif;
  s = contornoSitio(gid : %addr(cla) : igual);
  if not igual;
    return *off;
  endif;
  if coN(s + 1) < 2;
    return coN(s + 1) = 0;
  endif;
  for i = 0 to 3;                      // lo que ocupa: si la matriz gira, algo de mas
    x = coCaja(4 * s + 1 + %bitand(i : 1) * 2) + matG(5);
    y = coCaja(4 * s + 2 + %bitand(i : 2)) + matG(6);
    x0 = %min(x0 : x * g(1) + y * g(3) + g(5));
    x1 = %max(x1 : x * g(1) + y * g(3) + g(5));
    y0 = %min(y0 : x * g(2) + y * g(4) + g(6));
    y1 = %max(y1 : x * g(2) + y * g(4) + g(6));
  endfor;
  if not (x1 - x0 < 1e6 and y1 - y0 < 1e6);
    return *off;
  endif;
  franjasVuelca();
  if quN >= CO_MAX;
    coLibre = *off;
    colaVuelca();
  endif;
  coLibre = *off;
  quN += 1;
  quIni(quN) = coIni(s + 1);
  quCua(quN) = coN(s + 1);
  quFran(quN) = *off;
  quLet(quN) = *on;
  quMat(8 * quN - 7) = matG(5);
  quMat(8 * quN - 6) = matG(6);
  copia(%addr(quMat) + aEnt64(quN) * 64 - 48 : %addr(g) : 48);
  quXa(quN) = %int(entre(cSuelo(x0) - 1 : g(G_REC + 1) : g(G_REC + 3)));
  quXz(quN) = %int(entre(cTecho(x1) + 1 : g(G_REC + 1) : g(G_REC + 3)));
  quY0(quN) = %int(entre(cSuelo(y0) : g(G_REC + 2) : g(G_REC + 4)));
  quY1(quN) = %int(entre(cTecho(y1) : g(G_REC + 2) : g(G_REC + 4)));
  quXd(quN) = g(G_REC + 3);
  quX0(quN) = %int(g(G_REC + 1));
  quX1(quN) = %int(g(G_REC + 3));
  quPar(quN) = *off;
  quR(quN) = g(G_RELL + 1);
  quG(quN) = g(G_RELL + 2);
  quB(quN) = g(G_RELL + 3);
  quAlfa(quN) = g(G_RELL + C_ALFA);
  quCaja(quN * 8 - 7) = 0;
  if caja;
    copia(%addr(quCaja) + (quN - 1) * 32 : %addr(czCaja) + (nivel - 1) * 32 : 32);
  endif;
  if quY1(quN) <= quY0(quN) or quXz(quN) <= quXa(quN);
    quN -= 1;                          // no se ve
  endif;
  return *on;
end-proc;

dcl-proc colaSinLetras;                // se van a perder los contornos guardados
  dcl-s i int(10);
  dcl-s n int(10) inz(0);
  for i = 1 to quN;
    n += %si(quLet(i) : 1 : 0);
  endfor;
  if n > 0;
    coLibre = *off;
    colaVuelca();
  endif;
end-proc;

// Las aristas de una letra que cruzan alguna linea de [l0, l1): las cuentas de contornoDe, aristasRelleno y quArista
dcl-proc quLetra;
  dcl-pi *n int(20);
    i  int(10) value;
    pT pointer value;
    l0 int(10) value;
    l1 int(10) value;
  end-pi;
  dcl-s pX pointer;
  dcl-s cx float(8) dim(1) based(pX);
  dcl-s pY pointer;
  dcl-s cy float(8) dim(1) based(pY);
  dcl-s pM pointer;
  dcl-s cm uns(3) dim(1) based(pM);
  dcl-s pV pointer;
  dcl-s m  float(8) dim(8) based(pV);
  dcl-s k  int(10);
  dcl-s n  int(20) inz(0);
  dcl-s x  float(8);
  dcl-s y  float(8);
  dcl-s xp float(8);
  dcl-s yp float(8);
  dcl-s ix float(8);
  dcl-s iy float(8);
  dcl-s xd float(8);
  pX = pCoX + quIni(i) * 8;
  pY = pCoY + quIni(i) * 8;
  pM = pCoM + quIni(i);
  pV = %addr(quMat) + aEnt64(i - 1) * 64;
  xd = quXd(i);
  xp = entre((cx(1) + m(1)) * m(3) + (cy(1) + m(2)) * m(5) + m(7) : -1e9 : 1e9);
  yp = entre((cx(1) + m(1)) * m(4) + (cy(1) + m(2)) * m(6) + m(8) : -1e9 : 1e9);
  ix = xp;
  iy = yp;
  for k = 1 to quCua(i);
    x = entre((cx(k) + m(1)) * m(3) + (cy(k) + m(2)) * m(5) + m(7) : -1e9 : 1e9);
    y = entre((cx(k) + m(1)) * m(4) + (cy(k) + m(2)) * m(6) + m(8) : -1e9 : 1e9);
    if cm(k) = 1;                      // se cierra el que habia
      n += quArista(pT + n * 32 : xp : yp : ix : iy : l0 : l1 : xd);
      ix = x;
      iy = y;
    else;
      n += quArista(pT + n * 32 : xp : yp : x : y : l0 : l1 : xd);
    endif;
    xp = x;
    yp = y;
  endfor;
  n += quArista(pT + n * 32 : xp : yp : ix : iy : l0 : l1 : xd);
  return n;
end-proc;

dcl-proc quArista inline;              // una, como en quTabla. Devuelve cuantas: 1 o 0
  dcl-pi *n int(10);
    pT pointer value;
    x0 float(8) value;
    y0 float(8) value;
    x1 float(8) value;
    y1 float(8) value;
    l0 int(10) value;
    l1 int(10) value;
    xd float(8) value;
  end-pi;
  dcl-s t  float(8) dim(4) based(pT);
  dcl-s e  int(10) dim(8) based(pT);
  dcl-s ya float(8);
  dcl-s yb float(8);
  dcl-s k0 float(8);
  dcl-s k1 float(8);
  dcl-s dx float(8);
  dcl-s v  float(8);
  dcl-s s  int(10) inz(1);
  if y0 = y1;
    return 0;
  endif;
  if y0 > y1;
    v = y0;
    y0 = y1;
    y1 = v;
    v = x0;
    x0 = x1;
    x1 = v;
    s = -1;
  endif;
  ya = (l0 + 0.5) * INVSUB;
  yb = (l1 - 0.5) * INVSUB;
  if y0 > yb or y1 <= ya or (x0 >= xd and x1 >= xd);
    return 0;
  endif;
  k0 = l0;
  if y0 > ya;
    k0 = cTecho(y0 * SUB - 0.5);
  endif;
  k1 = l1;
  if y1 <= yb;
    k1 = cTecho(y1 * SUB - 0.5);
  endif;
  if k0 >= k1;
    return 0;
  endif;
  dx = (x1 - x0) / (y1 - y0);
  t(1) = x0 + ((k0 + 0.5) * INVSUB - y0) * dx;
  t(2) = %max(-TOPEDX : %min(TOPEDX : dx * INVSUB));
  e(5) = %int(k0);
  e(6) = %int(k1);
  e(7) = s;
  return 1;
end-proc;

// Apunta n franjas del mismo color y con el mismo recorte, desde la a
dcl-proc colaFranjas;
  dcl-pi *n;
    a    int(10) value;
    n    int(10) value;
    suma ind value;
  end-pi;
  dcl-s i  int(10);
  dcl-s x0 float(8) inz(1e30);
  dcl-s x1 float(8) inz(-1e30);
  dcl-s y0 float(8) inz(1e30);
  dcl-s y1 float(8) inz(-1e30);
  if quN >= CO_MAX;
    coLibre = *off;
    colaVuelca();
  endif;
  for i = 4 * a - 3 to 4 * (a + n - 1);
    x0 = %min(x0 : frX(i));
    x1 = %max(x1 : frX(i));
    y0 = %min(y0 : frY(i));
    y1 = %max(y1 : frY(i));
  endfor;
  i = 4 * a - 4;
  coLibre = *off;
  quN += 1;
  quIni(quN) = a - 1;
  quCua(quN) = n;
  quPar(quN) = suma;
  quFran(quN) = *on;
  quLet(quN) = *off;
  quX0(quN) = frRec(i + 1);
  quX1(quN) = frRec(i + 3);
  quXa(quN) = %int(entre(cSuelo(x0) - 1 : frRec(i + 1) : frRec(i + 3)));
  quXz(quN) = %int(entre(cTecho(x1) + 1 : frRec(i + 1) : frRec(i + 3)));
  quY0(quN) = %int(entre(cSuelo(y0) : frRec(i + 2) : frRec(i + 4)));
  quY1(quN) = %int(entre(cTecho(y1) : frRec(i + 2) : frRec(i + 4)));
  copia(%addr(quCaja) + (quN - 1) * 32 : %addr(frCaja) + aEnt64(a - 1) * 32 : 32);
  if quY1(quN) <= quY0(quN) or quXz(quN) <= quXa(quN);
    quN -= 1;
  endif;
end-proc;

// Sus filas [y0, y1). pC son dos filas de cobertura a cero, y asi se quedan; pB, la banda en la que se compone, que empieza en la
// fila f, o *null si es en la capa
dcl-proc quFranjas;
  dcl-pi *n;
    i  int(10) value;
    y0 int(10) value;
    y1 int(10) value;
    pC pointer value;
    pB pointer value;
    f  int(10) value;
    pV pointer value;                  // como en quAbre, desde la fila f
  end-pi;
  dcl-s act int(10) dim(FR_MAX);
  dcl-s n   int(10) inz(0);
  dcl-s j   int(10);
  dcl-s y   int(10);
  dcl-s cA  int(10);
  dcl-s cB  int(10);
  dcl-s p2  pointer;
  dcl-s pO  pointer;
  p2 = %si(quPar(i) : pC : pC + (ancho + 16) * 4);
  for j = %int(quIni(i)) + 1 to %int(quIni(i)) + quCua(i);
    if frAlto0(j) < y1 and frAlto1(j) > y0;
      n += 1;
      act(n) = j;
    endif;
  endfor;
  if n = 0;
    return;
  endif;
  for y = y0 to y1 - 1;
    cA = ancho;
    cB = 0;
    for j = 1 to n;
      franjaFila(act(j) : y : p2 : quPar(i) : pC : cA : cB);
    endfor;
    if cB <= cA;
      iter;
    endif;
    if quCaja(i * 8 - 7) = 1;
      quBordes(pC : y : cA : cB : %addr(quCaja) + (i - 1) * 32);
    endif;
    if pB = *null;
      liFila(y : cA : cB);
      pO = liCapa + aEnt64(y) * ancho * 16;
    else;
      pO = pB + aEnt64(y - f) * ancho * 16;
      quAbre(y : cA : cB : pO : pV + (y - f) * 8);
    endif;
    franjaCompon(%int(quIni(i)) + 1 : pO : pC : cA : cB : y : 0 : *null);
  endfor;
end-proc;

// Pinta en la capa lo apuntado
dcl-proc colaVuelca;
  dcl-s i int(10);
  if quN = 0 or coLibre;
    return;
  endif;
  quVeces += 1;
  quDirecto = *off;
  colaTodos();
  colaReparte(0 : alto);
  quN = 0;
  quNAri = 0;
  quTrozos = 0;
  for i = 1 to %div(alto - 1 : FILASB) + 1;
    quHecho(i) = 0;
  endfor;
end-proc;

dcl-proc colaTodos;
  quPri = 1;
  quLienzo = liCapa;
end-proc;

// Se va a pintar algo que no se sale de esa caja, en pixeles. Si algo de lo apuntado cae ahi, se pinta ya lo de esas filas, que lo
// de una no depende de lo de otra; lo demas sigue en espera. Vale hasta colaJunta() o hasta que se apunte otra cosa.
dcl-proc colaAparta;
  dcl-pi *n;
    x0 float(8) value;
    y0 float(8) value;
    x1 float(8) value;
    y1 float(8) value;
  end-pi;
  dcl-s a  int(10);
  dcl-s z  int(10);
  dcl-s f0 int(10);
  dcl-s f1 int(10);
  dcl-s b0 int(10);
  dcl-s b1 int(10);
  dcl-s p  int(10);
  dcl-s i  int(10);
  dcl-s n  int(10) inz(0);
  dcl-s pesa float(8) inz(0);
  quVeces += 1;                        // lo que se va a pintar no queda apuntado: un formulario con esto no se puede repetir (rfGuarda)
  coLibre = *off;
  if quN = 0;
    quTrozos = 0;
  endif;
  if quN = 0 or pCapa <> liCapa;
    return;
  endif;
  a = %int(entre(cSuelo(x0) - 1 : g(G_REC + 1) : g(G_REC + 3)));
  z = %int(entre(cTecho(x1) + 1 : g(G_REC + 1) : g(G_REC + 3)));
  f0 = %int(entre(cSuelo(y0) - 1 : g(G_REC + 2) : g(G_REC + 4)));
  f1 = %int(entre(cTecho(y1) + 1 : g(G_REC + 2) : g(G_REC + 4)));
  coLibre = *on;
  if f1 <= f0;
    return;
  endif;
  b0 = %div(f0 : FILASB) + 1;
  b1 = %div(f1 - 1 : FILASB) + 1;
  p = quN;
  for i = b0 to b1;
    p = %min(p : quHecho(i));          // de estos no queda nada por pintar en esas bandas
  endfor;
  for i = p + 1 to quN;
    n += %si(quXa(i) < z : 1 : 0) * %si(quXz(i) > a : 1 : 0) * %si(quY0(i) < f1 : 1 : 0) * %si(quY1(i) > f0 : 1 : 0);
  endfor;
  if n = 0;
    return;
  endif;
  for i = p + 1 to quN;
    pesa += %max(0 : %min(b1 * FILASB : quY1(i)) - %max((b0 - 1) * FILASB : quY0(i))) * (200.0 + quCua(i));
  endfor;
  if pesa > 40000;                     // hay para varios hilos: bandas para todos, y mas cada vez, que si no se iria en vaciarla a trozos
    quTrozos += 1;
    n = %max(0 : %min(MAXREPARTO : numHilos) * quTrozos - (b1 - b0 + 1));
    b0 = %max(1 : b0 - %div(n : 2));
    b1 = %min(%div(alto - 1 : FILASB) + 1 : b1 + n - %div(n : 2));
    for i = b0 to b1;
      p = %min(p : quHecho(i));
    endfor;
  endif;
  quDirecto = *off;
  colaTodos();
  quPri = p + 1;
  colaReparte((b0 - 1) * FILASB : %min(b1 * FILASB : alto));
  for i = b0 to b1;
    quHecho(i) = quN;
  endfor;
end-proc;

dcl-proc colaJunta;
  coLibre = *off;
end-proc;

// De que fila a que fila van las aristas [n, n + k), que se acaban de apuntar, por bloques
dcl-proc quAcota;
  dcl-pi *n;
    n int(20) value;
    k int(20) value;
  end-pi;
  dcl-s pO pointer;
  dcl-s a  float(8) dim(1) based(pO);
  dcl-s i  int(20);
  dcl-s b  int(20);
  dcl-s f  int(20);
  dcl-s y0 float(8);
  dcl-s y1 float(8);
  k += n;
  dow n < k;
    b = %div(n : CO_BLO);
    f = %min(k : (b + 1) * CO_BLO);
    y0 = 1e30;
    y1 = -1e30;
    if n > b * CO_BLO;                 // el bloque ya tenia algo
      y0 = quBa(b + 1);
      y1 = quBz(b + 1);
    endif;
    pO = pQuAri + n * 40;
    for i = 0 to f - n - 1;
      y0 = %min(y0 : a(i * 5 + 2));
      y1 = %max(y1 : a(i * 5 + 4));
    endfor;
    quBa(b + 1) = y0 - 1;
    quBz(b + 1) = y1 + 1;
    n = f;
  enddo;
end-proc;

// La pagina esta leida: pasa a pImagen, con lo que haya en la capa. *off, sin hacer nada, si no hay nada apuntado.
dcl-proc colaAcaba;
  dcl-pi *n ind;
  end-pi;
  coLibre = *off;
  if quN = 0;
    return *off;
  endif;
  quDirecto = *on;
  colaTodos();
  colaReparte(0 : alto);
  quN = 0;
  quNAri = 0;
  return *on;
end-proc;

dcl-proc colaReparte;
  dcl-pi *n;
    f0 int(10) value;                            // solo las filas [f0, f1)
    f1 int(10) value;
  end-pi;
  dcl-s y0   int(10);
  dcl-s y1   int(10) inz(0);
  dcl-s i    int(10);
  dcl-s h    int(10);
  dcl-s pesa float(8) inz(0);
  dcl-s libre ind;
  y0 = alto;
  for i = quPri to quN;
    y0 = %min(y0 : quY0(i));
    y1 = %max(y1 : quY1(i));
    pesa += %max(0 : %min(f1 : quY1(i)) - %max(f0 : quY0(i))) * (200.0 + quCua(i) + (quXz(i) - quXa(i)) * 0.25);
  endfor;
  y0 = %max(y0 : f0);
  y1 = %min(y1 : f1);
  if quDirecto;
    y0 = 0;
    y1 = alto;
    pesa += alto * (ancho / 2.0);
  endif;
  y0 = %div(y0 : FILASB) * FILASB;               // las bandas, siempre las mismas
  quHay = quN;
  quMal = *off;
  h = %int(%min(pesa / 40000 + 1 : %min(MAXREPARTO : %max(1 : numHilos))));
  quPasoS = %div(aEnt64(ancho + 16) * (8 + FILASB * 4) + 4095 : 4096) * 4096;     // primero, lo que tiene que estar a cero
  quTam = quPasoS + aEnt64(ancho + 16) * FILASB * 16;
  if quTam <> quAncho1;                          // con otro ancho lo de cada hilo empieza en otro sitio, y ahi puede haber colores
    quAncho1 = quTam;
    quCapS = 0;
  endif;
  if h * quTam > quCapS;
    libera(pQuSit);
    quCapS = h * quTam;
    pQuSit = reservaCeros(quCapS : 1);
    if pQuSit = *null;
      quCapS = 0;
      falla('no hay memoria para pintar');
      return;
    endif;
  endif;
  quTurno = 0;
  libre = coLibre;
  coLibre = *on;                                 // lanzaObreros no tiene que volver aqui
  lanzaObreros(%paddr(quObrero) : y0 : y1 : FILASB : h);
  quObrero(*null);
  esperaObreros();
  coLibre = libre;
  if quMal;
    quCapS = 0;                                  // a medias: puede no estar a cero
    falla('no hay memoria para pintar');
  endif;
end-proc;
dcl-s quHay int(10);         // cuantos estan pintando los hilos
dcl-s quAncho1 int(20);      // y los que tenia la vez anterior
dcl-s quTam int(20);         // bytes de cada hilo

dcl-proc quObrero;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s h   int(10);
  dcl-s pD  pointer;
  dcl-s pC  pointer;                   // cobertura de la banda
  dcl-s pB  pointer;                   // y sus colores, si no van a la capa
  dcl-s lim int(10) dim(32);
  dcl-s f   int(10);
  dcl-s z   int(10);
  dcl-s i   int(10);
  dcl-s y   int(10);
  dcl-s y0  int(10);
  dcl-s y1  int(10);
  dcl-s a   int(10);
  dcl-s b   int(10);
  dcl-s n   int(20);
  dcl-s pri int(10);
  dcl-s pF  pointer;
  dcl-s val int(10) dim(32);           // de cada fila de la banda, las columnas [a, z) de pB que valen
  dcl-s ca  int(10);
  dcl-s cb  int(10);
  dcl-s des int(10);                   // desde cual hay que pintar en la banda
  cierreEcha(%addr(rpCierre));
  quTurno += 1;
  h = quTurno;
  cierreQuita(%addr(rpCierre));
  pD = pQuSit + (h - 1) * quTam;
  pC = pD + aEnt64(ancho + 16) * 8;
  pB = pD + quPasoS;
  dow not quMal;
    f = siguienteFila();
    if f < 0;
      leave;
    endif;
    z = %min(f + FILASB : rpFin);
    des = quPri;
    if quLienzo = liCapa and not quSolo;
      des = quHecho(%div(f : FILASB) + 1) + 1;
    endif;
    pri = des;
    if quDirecto;
      pri = %max(pri : quFondo(f : z) + 1);
      if pri > des;                      // lo de debajo no se ve, ni el blanco
        for y = 1 to z - f;
          val(2 * y - 1) = 0;
          val(2 * y) = ancho;
        endfor;
        quTinta(pB : (z - f) * ancho : quR(pri - 1) : quG(pri - 1) : quB(pri - 1));
      else;
        for y = 1 to z - f;                // nada todavia: quAbre
          val(2 * y - 1) = ancho;
          val(2 * y) = 0;
        endfor;
      endif;
    endif;
    for i = pri to quHay;
      y0 = %max(f : quY0(i));
      y1 = %min(z : quY1(i));
      if y0 >= y1;
        iter;
      endif;
      if quFran(i);
        quFranjas(i : y0 : y1 : pC : %si(quDirecto : pB : *null) : f : %addr(val));
        iter;
      endif;
      if 2 * quCua(i) + 2 > quCapT(h);           // las de una letra pueden ser mas que sus puntos: se cierra cada trozo
        quCapT(h) = 2 * quCua(i) + 256;
        libera(quPT(h));
        quPT(h) = reserva(quCapT(h) * 32);
        if quPT(h) = *null;
          quCapT(h) = 0;
          quMal = *on;
          leave;
        endif;
      endif;
      if quLet(i);
        n = quLetra(i : quPT(h) : y0 * SUB : y1 * SUB);
      else;
        n = quTabla(i : quPT(h) : y0 * SUB : y1 * SUB);
      endif;
      if n = 0;
        if quARec;                     // la cobertura es cero
          for y = y0 to y1 - 1;
            recortaFila(y : *off : pC);
          endfor;
        endif;
        iter;
      endif;
      if RA_SITIO + (FILASB + ancho) * 4 + n * 204 + 32 > quCapM(h);
        quCapM(h) = RA_SITIO + (FILASB + ancho) * 4 + (n + 64) * 204 + 32;
        libera(quPM(h));
        quPM(h) = reserva(quCapM(h));
        if quPM(h) = *null;
          quCapM(h) = 0;
          quMal = *on;
          leave;
        endif;
      endif;
      raExacta(quPT(h) : n : y0 : y1 : quPar(i) : quPM(h) : pD : pC : %addr(lim) : 0);
      for y = y0 to y1 - 1;
        pF = pC + aEnt64(y - y0) * ancho * 4;
        a = lim((y - y0) * 2 + 1);
        b = lim((y - y0) * 2 + 2);
        if quARec;
          recortaFila(y : *off : pF);
          if b > a;
            quLimpia(pF : a : b);
          endif;
        elseif b > a;
          ca = %max(a : quX0(i));
          cb = %min(b : quX1(i));
          if quMasc <> *null;
            quCuela(pF : quMasc + aEnt64(y) * ancho : ca : cb);
            quCorta(pF : ca : cb);         // lo que la mascara no deja pasar no hay ni que mirarlo
          endif;
          if quCaja(i * 8 - 7) = 1;
            quBordes(pF : y : a : b : %addr(quCaja) + (i - 1) * 32);
          endif;
          quCompon(i : y : pF : ca : cb
                   : %si(quDirecto : pB + aEnt64(y - f) * ancho * 16 : *null) : %addr(val) + (y - f) * 8);
          quLimpia(pF : a : b);
        endif;
      endfor;
    endfor;
    if quDirecto and not quMal;
      for y = f to z - 1;
        a = %min(val(2 * (y - f) + 1) : val(2 * (y - f) + 2));
        b = val(2 * (y - f) + 2);
        liTrozo(y : pImagen + aEnt64(y) * ancho * 3 : 0 : a);
        liPasa(pImagen + (aEnt64(y) * ancho + a) * 3 : pB + (aEnt64(y - f) * ancho + a) * 16 : b - a);
        liTrozo(y : pImagen + aEnt64(y) * ancho * 3 : b : ancho);
      endfor;
    endif;
  enddo;
  return *null;
end-proc;

// Se van a pintar los pixeles [a, z) de la fila y en la banda. En pO, su fila; en pV, lo que ya vale de ella: lo que falta se trae de
// la capa o se blanquea, y lo que no pida nadie no pasa por aqui, que es media pagina de texto.
dcl-proc quAbre;
  dcl-pi *n;
    y  int(10) value;
    a  int(10) value;
    z  int(10) value;
    pO pointer value;
    pV pointer value;
  end-pi;
  dcl-s v int(10) dim(2) based(pV);
  if z <= a or (a >= v(1) and z <= v(2));
    return;
  endif;
  a = %bitand(a : -32);
  z = %min(%bitand(z + 31 : -32) : ancho);
  if v(2) <= v(1);
    liLee(y : a : z : pO);
    v(1) = a;
    v(2) = z;
    return;
  endif;
  if a < v(1);
    liLee(y : a : v(1) : pO);
    v(1) = a;
  endif;
  if z > v(2);
    liLee(y : v(2) : z : pO);
    v(2) = z;
  endif;
end-proc;

// El ultimo relleno que tapa enteras las filas [f, z), sin transparencia, o 0: dos lados verticales, uno a cada lado de la
// pagina, que pasan de largo por arriba y por abajo (el fondo de color de una pagina).
dcl-proc quFondo;
  dcl-pi *n int(10);
    f int(10) value;
    z int(10) value;
  end-pi;
  dcl-s pO pointer;
  dcl-s a  float(8) dim(10) based(pO);
  dcl-s i  int(10);
  for i = quHay downto 1;
    if quCua(i) = 2 and quY0(i) <= f and quY1(i) >= z and quX0(i) <= 0 and quX1(i) >= ancho and quAlfa(i) = UNO
       and quCaja(i * 8 - 7) = 0 and not quFran(i) and not quLet(i);
      pO = pQuAri + quIni(i) * 40;
      if a(1) = a(3) and a(6) = a(8) and %max(a(2) : a(7)) <= f and %min(a(4) : a(9)) >= z
         and %min(a(1) : a(6)) <= 0 and %max(a(1) : a(6)) >= ancho;
        return i;
      endif;
    endif;
  endfor;
  return 0;
end-proc;

dcl-proc quTinta;                      // n pixeles de un color
  dcl-pi *n;
    pO pointer value;
    n  int(20) value;
    r1 float(4) value;
    g1 float(4) value;
    b1 float(4) value;
  end-pi;
  dcl-s d float(4) dim(1) based(pO);
  dcl-s u float(4) inz(1);
  dcl-s i int(20);
  for i = 0 to n - 1;
    d(4 * i + 1) = r1;
    d(4 * i + 2) = g1;
    d(4 * i + 3) = b1;
    d(4 * i + 4) = u;
  endfor;
end-proc;

// Las aristas del relleno i que cruzan alguna linea de [l0, l1), para raExacta, como raTabla. Devuelve cuantas.
dcl-proc quTabla;
  dcl-pi *n int(20);
    i  int(10) value;
    pT pointer value;
    l0 int(10) value;
    l1 int(10) value;
  end-pi;
  dcl-s pO pointer;
  dcl-s a  float(8) dim(5) based(pO);
  dcl-s t  float(8) dim(4) based(pT);
  dcl-s e  int(10) dim(8) based(pT);
  dcl-s k  int(10);
  dcl-s ya float(8);
  dcl-s yb float(8);
  dcl-s k0 float(8);
  dcl-s k1 float(8);
  dcl-s dx float(8);
  dcl-s xd float(8);
  dcl-s n  int(20) inz(0);
  dcl-s m  int(20);
  dcl-s b  int(20);
  ya = (l0 + 0.5) * INVSUB;
  yb = (l1 - 0.5) * INVSUB;
  xd = quXd(i);
  pO = pQuAri + quIni(i) * 40;
  for k = 1 to quCua(i);
    if %bitand(quIni(i) + k - 1 : CO_BLO - 1) = 0 or k = 1;      // un bloque que no llega a la banda
      m = %min(quCua(i) - k + 1 : CO_BLO - %bitand(quIni(i) + k - 1 : CO_BLO - 1));
      b = %div(quIni(i) + k - 1 : CO_BLO) + 1;
      if quBa(b) > yb or quBz(b) < ya;
        k += %int(m) - 1;
        pO += m * 40;
        iter;
      endif;
    endif;
    if a(2) <= yb and a(4) > ya and (a(1) < xd or a(3) < xd);
      k0 = l0;
      if a(2) > ya;
        k0 = cTecho(a(2) * SUB - 0.5);
      endif;
      k1 = l1;
      if a(4) <= yb;
        k1 = cTecho(a(4) * SUB - 0.5);
      endif;
      if k0 < k1;
        dx = (a(3) - a(1)) / (a(4) - a(2));
        t(1) = a(1) + ((k0 + 0.5) * INVSUB - a(2)) * dx;
        t(2) = %max(-TOPEDX : %min(TOPEDX : dx * INVSUB));
        e(5) = %int(k0);
        e(6) = %int(k1);
        e(7) = %int(a(5));
        pT += 32;
        n += 1;
      endif;
    endif;
    pO += 40;
  endfor;
  return n;
end-proc;

// La cobertura [a, z) de la fila y, con el recorte de bordes a medias
dcl-proc quBordes;
  dcl-pi *n;
    pF pointer value;
    y  int(10) value;
    a  int(10) value;
    z  int(10) value;
    pV pointer value;
  end-pi;
  dcl-s c float(4) dim(1) based(pF);
  dcl-s v int(10) dim(8) based(pV);
  dcl-s x int(10);
  dcl-s r int(10);
  dcl-s f float(4);
  r = v(%si(y = v(3) : 6 : %si(y = v(5) - 1 : 8 : 7)));
  if %bitand(%shr(r : 8) : 255) < 255;             // toda la fila
    f = %bitand(%shr(r : 8) : 255) * ENTRE255;
    for x = %max(a : v(2) + 1) + 1 to %min(z : v(4) - 1);
      c(x) = %min(c(x) : UNO) * f;
    endfor;
  endif;
  if v(2) >= a and v(2) < z;
    c(v(2) + 1) = %min(c(v(2) + 1) : UNO) * (%bitand(r : 255) * ENTRE255);
  endif;
  if v(4) - 1 > v(2) and v(4) - 1 >= a and v(4) <= z;
    c(v(4)) = %min(c(v(4)) : UNO) * (%shr(r : 16) * ENTRE255);
  endif;
end-proc;

dcl-proc quCuela;                      // la cobertura, por lo que deja pasar la mascara
  dcl-pi *n;
    pF pointer value;
    pR pointer value;
    a  int(10) value;
    z  int(10) value;
  end-pi;
  dcl-s c float(4) dim(1) based(pF);
  dcl-s r uns(3) dim(1) based(pR);
  dcl-s x int(10);
  for x = a + 1 to z;
    c(x) = %min(c(x) : UNO) * (r(x) * ENTRE255);
  endfor;
end-proc;

dcl-proc quCorta;                       // quita de [a, z) los ceros de los lados, de 16 en 16 desde a: quCompon va por
  dcl-pi *n;                           // bloques de 16 y un resto, y asi cada pixel sigue en el mismo bloque o resto que antes
    pF pointer value;
    a  int(10);
    z  int(10);
  end-pi;
  dcl-s c float(4) dim(1) based(pF);
  dcl-s x int(10);
  dcl-s r int(10);
  dow z - a >= 16 and quCeros(pF + aEnt64(a) * 4 : 16);
    a += 16;
  enddo;
  r = %rem(z - a : 16);
  if r > 0;
    if not quCeros(pF + aEnt64(z - r) * 4 : r);
      return;
    endif;
    z -= r;
  endif;
  dow z > a and quCeros(pF + aEnt64(z - 16) * 4 : 16);
    z -= 16;
  enddo;
end-proc;

dcl-proc quCeros;                       // son cero esos n?
  dcl-pi *n ind;
    pF pointer value;
    n  int(10) value;
  end-pi;
  dcl-s c float(4) dim(16) based(pF);
  dcl-s i int(10);
  for i = 1 to n;
    if c(i) <> 0;
      return *off;
    endif;
  endfor;
  return *on;
end-proc;

dcl-proc quLimpia;
  dcl-pi *n;
    pF pointer value;
    a  int(10) value;
    z  int(10) value;
  end-pi;
  dcl-s c float(4) dim(1) based(pF);
  dcl-s x int(10);
  for x = a + 1 to z;
    c(x) = 0;
  endfor;
end-proc;

// Los pixeles [a, z) de la fila y del relleno i, con la cobertura de pF. Las cuentas son las de pintaNormal.
// pO: donde esta la fila, o *null si es en la capa.
dcl-proc quCompon;
  dcl-pi *n;
    i  int(10) value;
    y  int(10) value;
    pF pointer value;
    a  int(10) value;
    z  int(10) value;
    pO pointer value;
    pV pointer value;                  // como en quAbre
  end-pi;
  dcl-s v  int(10) dim(2) based(pV);
  dcl-s c  float(4) dim(1) based(pF);
  dcl-s pP pointer;
  dcl-s p  float(4) dim(16) based(pP);
  dcl-s pB pointer;
  dcl-s d  float(4) dim(64) based(pB);
  dcl-s s  float(4) dim(4);
  dcl-s x  int(10);
  dcl-s k  int(10);
  dcl-s f  float(4);
  dcl-s me float(4);
  dcl-s al float(4);
  al = quAlfa(i);
  s(1) = quR(i);
  s(2) = quG(i);
  s(3) = quB(i);
  s(4) = 1;
  if pO = *null and quLienzo <> liCapa;
    if z <= a;
      return;
    endif;
    capaMarca(quLienzo : y : a : z);
    pO = quLienzo + aEnt64(y) * ancho * 16;
  elseif pO = *null;
    if s(1) = 1 and s(2) = 1 and s(3) = 1 and liVacio = 1;       // blanco sobre blanco, como en liPrepara
      if a < liA(y + 1) or z > liB(y + 1);
        liCallado = *on;
      endif;
      a = %max(a : liA(y + 1));
      z = %min(z : liB(y + 1));
    endif;
    if z <= a;
      return;
    endif;
    if al = UNO and liT(y + 1) = 0 and %abs(liInv(y + 1) * 255 - 1) < 1e-6 and a >= liC(y + 1) and z <= liD(y + 1);
      if quTapa(i : y : pF : a : z);
        return;
      endif;
    endif;
    liFila(y : a : z);
    pO = liCapa + aEnt64(y) * ancho * 16;
  else;
    if s(1) = 1 and s(2) = 1 and s(3) = 1;
      a = %max(a : %min(%si(v(2) > v(1) : v(1) : ancho) : %si(liB(y + 1) > liA(y + 1) : liA(y + 1) : ancho)));
      z = %min(z : %max(v(2) : liB(y + 1)));
    endif;
    if z <= a;
      return;
    endif;
    quAbre(y : a : z : pO : pV);
  endif;
  x = a;
  dow x + 16 <= z;
    pP = pF + x * 4;
    pB = pO + x * 16;
    me = UNO;
    for k = 1 to 16;
      me = %min(me : p(k));
    endfor;
    if me >= UNO and al = UNO;                   // dentro: el color y ya esta
      for k = 0 to 15;
        d(4 * k + 1) = s(1);
        d(4 * k + 2) = s(2);
        d(4 * k + 3) = s(3);
        d(4 * k + 4) = s(4);
      endfor;
    else;
      for k = 0 to 15;
        f = %min(p(k + 1) : UNO) * al;
        d(4 * k + 1) = d(4 * k + 1) * (UNO - f) + s(1) * f;
        d(4 * k + 2) = d(4 * k + 2) * (UNO - f) + s(2) * f;
        d(4 * k + 3) = d(4 * k + 3) * (UNO - f) + s(3) * f;
        d(4 * k + 4) = d(4 * k + 4) * (UNO - f) + f;
      endfor;
    endif;
    x += 16;
  enddo;
  pB = pO + x * 16;
  for x = x + 1 to z;
    f = %min(c(x) : UNO) * al;
    d(1) = d(1) * (UNO - f) + s(1) * f;
    d(2) = d(2) * (UNO - f) + s(2) * f;
    d(3) = d(3) * (UNO - f) + s(3) * f;
    d(4) = d(4) * (UNO - f) + f;
    pB += 16;
  endfor;
end-proc;

// Lo mismo donde la pagina ya esta en bytes, si lo tapa todo de [a, z). *off, sin tocar nada, si no
dcl-proc quTapa;
  dcl-pi *n ind;
    i  int(10) value;
    y  int(10) value;
    pF pointer value;
    a  int(10) value;
    z  int(10) value;
  end-pi;
  dcl-s c  float(4) dim(1) based(pF);
  dcl-s pB pointer;
  dcl-s b  uns(3) dim(1) based(pB);
  dcl-s s  float(4) dim(4);
  dcl-s x  int(20);
  dcl-s n  int(10) inz(0);
  dow a < z and c(a + 1) = 0;                    // los limites vienen con algun pixel de mas
    a += 1;
  enddo;
  dow z > a and c(%max(z : 1)) = 0;
    z -= 1;
  enddo;
  if a >= z;
    return *on;
  endif;
  for x = a + 1 to z;
    n += %si(c(x) < UNO : 1 : 0);
  endfor;
  if n > 0;
    return *off;
  endif;
  s(1) = quR(i);
  s(2) = quG(i);
  s(3) = quB(i);
  pB = pImagen + aEnt64(y) * ancho * 3;
  liPasa(pB + a * 3 : %addr(s) : 1);
  for x = a + 1 to z - 1;
    b(3 * x + 1) = b(3 * a + 1);
    b(3 * x + 2) = b(3 * a + 2);
    b(3 * x + 3) = b(3 * a + 3);
  endfor;
  return *on;
end-proc;

// ------------------------------------------------------------------ formularios que se repiten
// Un membrete o una cenefa salen igual en todas las paginas. Si de un formulario solo han salido rellenos en espera, se
// guardan, y la proxima vez que se dibuje con el mismo estado grafico (los NE numeros, con su matriz) y en una pagina del mismo
// tamano se apuntan otra vez sin leerlo.
dcl-c RF_MAX  8;
dcl-c RF_REL  1024;          // rellenos y aristas de uno, como mucho
dcl-c RF_ARI  65536;
dcl-c RF_NUM  31;            // numeros por relleno
dcl-c RF_CAB  648;           // bytes: 64 numeros del estado, 17 enteros

dcl-s rfDatos pointer dim(RF_MAX);     // cabecera, RF_NUM numeros por relleno y sus aristas
dcl-s rfSig   int(10);
dcl-s rfDentro int(10);                // formularios que se estan mirando para guardarlos

// Dibuja un formulario que no necesita capa propia
dcl-proc formDirecto;
  dcl-pi *n;
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s est  float(8) dim(NE);         // el estado al entrar
  dcl-s n    int(10);
  dcl-s a    int(20);
  dcl-s v    int(20);
  dcl-s ei   int(20);
  dcl-s n1   int(10);
  dcl-s vale ind;
  if pRecorte(nivel) <> *null;
    if czCaja(nivel * 8 - 7) = 0;      // los de caja no estorban
      apPide(AP_VECES);
    endif;
  endif;
  if quN = 0 or frN > 0 or pCapa <> liCapa or apuntando or capaKo or reEstado > 0 or sinColor or enTipo3 > 0
     or pRecorte(nivel) <> *null or pSuave(nivel) <> *null or g(G_RELL + C_PAT) >= 0 or g(G_TRAZ + C_PAT) >= 0;
    interpretaForm(xo : recursos : prof);
    return;
  endif;
  n = quN;
  if rfRepite(xo : recursos : prof);
    fmMuyHondo(prof : %div(%max(quN - n : 0) : 8));
    return;
  endif;
  copia(%addr(est) : pG : NE * 8);
  n = quN;
  a = quNAri;
  v = quVeces;
  ei = eiGasto;
  rfDentro += 1;
  interpretaForm(xo : recursos : prof);
  rfDentro -= 1;
  vale = pError = *null and v = quVeces and ei = eiGasto and frN = 0 and gcN = 0 and reEstado = 0;
  for n1 = n + 1 to quN;
    vale = vale and not quFran(n1);
  endfor;
  if vale and quN > n and quN - n <= RF_REL and quNAri - a <= RF_ARI;
    rfGuarda(xo : recursos : prof : %addr(est) : n : a);
  endif;
end-proc;

dcl-proc rfRepite;
  dcl-pi *n ind;
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s p   pointer;
  dcl-s c   int(20) dim(81) based(p);
  dcl-s pR  pointer;
  dcl-s r   float(8) dim(RF_NUM) based(pR);
  dcl-s i   int(10);
  dcl-s k   int(10);
  dcl-s q   pointer;
  for i = 1 to RF_MAX;
    p = rfDatos(i);
    if p = *null;
      leave;
    endif;
    if (c(72) = 0 or c(72) = coVez + 1) and c(65) = xo and c(66) = recursos and c(67) = prof and c(68) = ancho and c(69) = alto and compara(p : pG : NE * 8) = 0;
      leave;
    endif;
    p = *null;
  endfor;
  if p = *null;
    return *off;
  endif;
  if quN + c(70) > CO_MAX or quNAri + c(71) > CO_ARI;
    colaVuelca();
  endif;
  if quNAri + c(71) > quCapA;
    q = amplia(pQuAri : CO_ARI * 40);
    if q = *null;
      return *off;
    endif;
    pQuAri = q;
    quCapA = CO_ARI;
  endif;
  pR = p + RF_CAB;
  copia(pQuAri + quNAri * 40 : pR + c(70) * RF_NUM * 8 : c(71) * 40);
  quAcota(quNAri : c(71));
  for i = 1 to %int(c(70));
    quN += 1;
    quIni(quN) = quNAri;
    quCua(quN) = %int(r(1));
    quLet(quN) = r(22) > 0;
    if quLet(quN);                     // sus puntos siguen guardados
      quIni(quN) = r(23);
      copia(%addr(quMat) + aEnt64(quN - 1) * 64 : pR + 184 : 64);
    else;
      quNAri += quCua(quN);
    endif;
    quY0(quN) = %int(r(2));
    quY1(quN) = %int(r(3));
    quX0(quN) = %int(r(4));
    quX1(quN) = %int(r(5));
    quPar(quN) = r(6) > 0;
    quFran(quN) = *off;
    quR(quN) = r(7);
    quG(quN) = r(8);
    quB(quN) = r(9);
    quAlfa(quN) = r(10);
    quXd(quN) = r(11);
    quXa(quN) = %int(r(20));
    quXz(quN) = %int(r(21));
    for k = 1 to 8;
      quCaja(quN * 8 - 8 + k) = %int(r(11 + k));
    endfor;
    pR += RF_NUM * 8;
  endfor;
  nCam = 0;                  // como lo deja contenido()
  taSigue = 0;
  return *on;
end-proc;

dcl-proc rfGuarda;           // los rellenos desde el n, y las aristas desde la a
  dcl-pi *n;
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
    pEst     pointer value;
    n        int(10) value;
    a        int(20) value;
  end-pi;
  dcl-s p   pointer;
  dcl-s c   int(20) dim(81) based(p);
  dcl-s pR  pointer;
  dcl-s r   float(8) dim(RF_NUM) based(pR);
  dcl-s i   int(10);
  dcl-s k   int(10);
  p = reserva(RF_CAB + aEnt64(quN - n) * RF_NUM * 8 + (quNAri - a) * 40);
  if p = *null;
    return;
  endif;
  rfSig = %rem(rfSig : RF_MAX) + 1;
  libera(rfDatos(rfSig));
  rfDatos(rfSig) = p;
  copia(p : pEst : NE * 8);
  c(65) = xo;
  c(66) = recursos;
  c(67) = prof;
  c(68) = ancho;
  c(69) = alto;
  c(70) = quN - n;
  c(71) = quNAri - a;
  c(72) = 0;                           // si hay letras, desde cuando valen
  pR = p + RF_CAB;
  copia(pR + c(70) * RF_NUM * 8 : pQuAri + a * 40 : c(71) * 40);
  for i = n + 1 to quN;
    r(1) = quCua(i);
    r(2) = quY0(i);
    r(3) = quY1(i);
    r(4) = quX0(i);
    r(5) = quX1(i);
    r(6) = %si(quPar(i) : 1 : 0);
    r(7) = quR(i);
    r(8) = quG(i);
    r(9) = quB(i);
    r(10) = quAlfa(i);
    r(11) = quXd(i);
    r(20) = quXa(i);
    r(21) = quXz(i);
    r(22) = 0;
    if quLet(i);
      r(22) = 1;
      r(23) = quIni(i);
      copia(pR + 184 : %addr(quMat) + aEnt64(i - 1) * 64 : 64);
      c(72) = coVez + 1;
    endif;
    for k = 1 to 8;
      r(11 + k) = quCaja(i * 8 - 8 + k);
    endfor;
    pR += RF_NUM * 8;
  endfor;
end-proc;
