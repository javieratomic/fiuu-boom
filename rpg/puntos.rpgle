**FREE
// Fiuu-Boom: grupos repetidos, fundidos punto a punto. Diferencia, Luminosidad y compania no son lineales: fundir los colores
// medios de dos dibujos con mucho detalle no da el color medio de fundirlos, sale mas oscuro o mas claro. Lo que dice la norma
// (ISO 32000, 11.3) vale en cada punto, asi que aqui no se promedia nada hasta el final, dentro de cada pixel de la pagina.
// De cada grupo se apunta lo que coloca. Si es pequeno se guarda en una textura de puntos, con tantos por pixel como se van a leer,
// y se lee en el que cae mas cerca, sin interpolar ni reducir. Si es grande no se guarda: sus puntos se calculan al leerlos, con
// los de sus copias. Las hojas, y los grupos que pintan algo mas que grupos, se dibujan como en grupos.rpgle, muy ampliados.
// Entra el grupo aislado que abarca mucho (MINPESO) y lleva dentro modos de fusion que no sean multiplicar. Si algo no se puede,
// o seria demasiado trabajo, se dibuja como antes.

dcl-c PT_LADO   28;          // puntos por lado de pixel: con 16, el fractal a 1008 px queda a 0,56 de la respuesta; con 28, a 0,38; con 48, a 0,30
dcl-c PT_POCOS  5;           // con menos no compensa
dcl-c PT_MIN    1024;        // de una textura; la mitad, si todo mide menos de PT_CHICO pixeles
dcl-c PT_CHICO  0;
dcl-c PT_MAX    4096;        // de un lienzo, o de lo que dibuja grupos.rpgle
dcl-c PT_GRANDE 4096;        // de las que se calculan aqui: con 8192 se tarda lo mismo, y ocupan el doble
dcl-c PT_MITAD  2048;
dcl-c PT_HOJA   2048;
dcl-c PT_NODOS  128;
dcl-c PT_COLOCA 2048;
dcl-c PT_MASC   256;
dcl-c PT_HONDO  12;          // grupos sin textura, uno dentro de otro
dcl-c PT_CARO   8;           // fusiones por punto desde las que un grupo grande tambien se guarda
dcl-c PT_LOSA   64;          // pixeles de la pagina que se hacen seguidos
dcl-c PT_TOTAL  60000000;    // puntos guardados
dcl-c PT_TRABAJO 4500000000; // fusiones de un punto, entre todo lo de una pagina

dcl-s ptDentro ind;                          // se esta con uno
dcl-s ptS      int(10);                      // puntos por lado
dcl-s ptMin    int(10);                      // PT_MIN o la mitad
dcl-s ptAhora  int(10);                      // el grupo que se esta apuntando
dcl-s ptNodos  int(10);
dcl-s ptN      int(10);                      // colocaciones
dcl-s ptPuntos int(20);                      // guardados
dcl-s ptGasto  float(8);                     // fusiones, en esta pagina
dcl-s pnXo     int(20) dim(PT_NODOS);
dcl-s pnRec    int(20) dim(PT_NODOS);
dcl-s pnTinta  ind dim(PT_NODOS);
dcl-s pnListo  ind dim(PT_NODOS);
dcl-s pnEstado pointer dim(PT_NODOS);        // estado que heredo
dcl-s pnW      int(10) dim(PT_NODOS);        // lo que miden sus puntos o, si no los tiene, su lienzo: donde se apunta y se hacen sus mascaras
dcl-s pnH      int(10) dim(PT_NODOS);
dcl-s pnTex    pointer dim(PT_NODOS);        // sus puntos, o *null
dcl-s pnSuya   ind dim(PT_NODOS);            // hechos aqui (ptHaz). Si no, es una textura de grupos.rpgle
dcl-s pnPrim   int(10) dim(PT_NODOS);        // lo que coloca
dcl-s pnUlt    int(10) dim(PT_NODOS);
dcl-s pnEscX   float(8) dim(PT_NODOS);       // pixeles de la pagina por punto del lienzo
dcl-s pnEscY   float(8) dim(PT_NODOS);
dcl-s pnPx     float(8) dim(PT_NODOS);       // para que tamano se hizo, en pixeles
dcl-s pnPy     float(8) dim(PT_NODOS);
dcl-s pnCoste  float(8) dim(PT_NODOS);       // fusiones por punto
dcl-s pnHondo  int(10) dim(PT_NODOS);        // cuantos sin textura hay de aqui abajo
dcl-s pkSig    int(10) dim(PT_COLOCA);
dcl-s pkNodo   int(10) dim(PT_COLOCA);       // de quien es la copia, o 0 si es de una hoja
dcl-s pkTex    pointer dim(PT_COLOCA);
dcl-s pkBloque ind dim(PT_COLOCA);           // es de las de ptHaz
dcl-s pkW      int(10) dim(PT_COLOCA);
dcl-s pkH      int(10) dim(PT_COLOCA);
dcl-s pkInv    float(8) dim(12288);          // PT_COLOCA * 6: del lienzo del que la lleva al suyo
dcl-s pkCaja   float(8) dim(8192);           // PT_COLOCA * 4: x0 y0 x1 y1
dcl-s pkModo   int(10) dim(PT_COLOCA);
dcl-s pkAlfa   float(4) dim(PT_COLOCA);
dcl-s pkRec    pointer dim(PT_COLOCA);
dcl-s pkSua    pointer dim(PT_COLOCA);
dcl-s pmQue    pointer dim(PT_MASC);         // mascaras y recortes que guardan, de que grupo y sus bytes (0: suave)
dcl-s pmDe     int(10) dim(PT_MASC);
dcl-s pmTam    int(20) dim(PT_MASC);
dcl-s pmN      int(10);
dcl-s pnMasN   int(10) dim(PT_NODOS);        // mascaras y recortes que esperan en cada uno, y sus bytes
dcl-s pnMasB   int(20) dim(PT_NODOS);
dcl-s ptMasN   int(10);
dcl-s ptMasB   int(20);
dcl-s ptUltR   pointer;
dcl-s ptUltS   pointer;
dcl-c PT_MBYTES 805306368;
dcl-s ptNo     int(20) dim(PT_NODOS);        // los que no se pueden: se dibujan como antes
dcl-s ptNoN    int(10);
dcl-s ptRaiz   int(10);                      // lo que se pone en la pagina
dcl-s ptInv    float(8) dim(6);
dcl-s ptX0     int(10);
dcl-s ptX1     int(10);

dcl-proc ptVacia;                            // entre paginas
  ptLimpia();
  ptNoN = 0;
  ptGasto = 0;
  ptDentro = *off;
end-proc;

dcl-proc ptLimpia;                           // suelta todo lo guardado
  dow ptNodos > 0;
    ptFuera(ptNodos);
    ptNodos -= 1;
  enddo;
  ptN = 0;
  ptPuntos = 0;
end-proc;

dcl-proc ptFuera;                            // suelta lo de un grupo
  dcl-pi *n;
    k int(10) value;
  end-pi;
  ptSinMascaras(k);
  libera(pnEstado(k));
  pnEstado(k) = *null;
  if pnSuya(k);
    libera(pnTex(k));
    ptPuntos -= aEnt64(pnW(k)) * pnH(k);
  endif;
  pnTex(k) = *null;
  pnSuya(k) = *off;
end-proc;

dcl-proc ptSinMascaras;                      // las que guardaba un grupo
  dcl-pi *n;
    k int(10) value;
  end-pi;
  dcl-s i int(10);
  dcl-s n int(10) inz(0);
  for i = 1 to pmN;
    if pmDe(i) <> k;
      n += 1;
      pmQue(n) = pmQue(i);
      pmDe(n) = pmDe(i);
      pmTam(n) = pmTam(i);
    elseif pmTam(i) > 0;
      recorteSuelta(pmQue(i) : pmTam(i));
    else;
      suaveSuelta(pmQue(i));
    endif;
  endfor;
  pmN = n;
  ptMasN -= pnMasN(k);
  ptMasB -= pnMasB(k);
  pnMasN(k) = 0;
  pnMasB(k) = 0;
end-proc;

// Una mascara suave (tam = 0) o un recorte que se iba a soltar: si lo necesita alguna colocacion, se queda
dcl-proc ptGuarda;
  dcl-pi *n ind;
    p   pointer value;
    tam int(20) value;
  end-pi;
  dcl-s i int(10);
  if ptAhora = 0 or p = *null or prEstado = PR_NADA;
    return *off;
  endif;
  i = pnPrim(ptAhora);
  dow i > 0;
    if pkSua(i) = p or pkRec(i) = p;
      if pmN >= PT_MASC;
        prEstado = PR_NO;
        return *off;
      endif;
      pmN += 1;
      pmQue(pmN) = p;
      pmDe(pmN) = ptAhora;
      pmTam(pmN) = tam;
      return *on;
    endif;
    i = pkSig(i);
  enddo;
  return *off;
end-proc;

// ------------------------------------------------------------------ apuntar

// El formulario xo, dentro del grupo que se apunta: *off si no se puede
dcl-proc ptColoca;
  dcl-pi *n ind;
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s caja float(8) dim(4);
  dcl-s mf   float(8) dim(6);
  dcl-s m    float(8) dim(6);
  dcl-s gr   int(20);
  dcl-s re   int(20);
  dcl-s px   float(8);
  dcl-s py   float(8);
  dcl-s i    int(10);
  dcl-s k    int(10);
  if oculto > 0 or not seVe(dato(xo : '/OC'));
    return *on;
  endif;
  if not medidasForm(xo : %addr(caja) : %addr(mf) : %addr(m));
    return *off;
  endif;
  px = %sqrt(cuad(m(1) * pnEscX(ptAhora)) + cuad(m(2) * pnEscY(ptAhora))) * (caja(3) - caja(1));
  py = %sqrt(cuad(m(3) * pnEscX(ptAhora)) + cuad(m(4) * pnEscY(ptAhora))) * (caja(4) - caja(2));
  gr = dato(xo : '/Group');
  if not esNombre(dato(gr : '/S') : '/Transparency');
    k = 0;
    for i = 1 to nHoNo;
      if hoNo(i) = xo;
        k = -1;
      endif;
    endfor;
    if k = 0;
      k = texturaDe(xo : recursos : prof : ptLadoHoja(px) : ptLadoHoja(py) : %addr(caja) : %addr(mf) : *on : *off);
    endif;
    if pError <> *null;
      return *off;
    elseif k <= 0;                           // no es de las que se guardan por piezas: lo que coloque, aqui mismo
      interpretaForm(xo : recursos : prof);
      return prEstado = PR_PUNTOS and pError = *null;
    endif;
    for i = k to k + txPartes(k) - 1;
      if not ptApunta(0 : txMip((i - 1) * NMIP + 1) : txAncho(i) : txAlto(i) : %addr(caja) : %addr(m)
                      : g(%si(txTrazo(i) : G_TRAZ : G_RELL) + C_ALFA));
        return *off;
      endif;
    endfor;
    return *on;
  endif;
  if esVerdad(dato(gr : '/K') : *off);
    return *off;
  elseif not esVerdad(dato(gr : '/I') : *off);
    re = dato(xo : '/Resources');
    if usaFusion(%si(re >= 0 : re : recursos) : 0) > UF_NO;
      return *off;                           // ve lo que tiene debajo
    endif;
  endif;
  k = ptNodo(xo : recursos : prof : px : py : %addr(caja) : %addr(mf));
  if k = 0;
    return *off;
  endif;
  return ptApunta(k : pnTex(k) : pnW(k) : pnH(k) : %addr(caja) : %addr(m) : g(G_RELL + C_ALFA));
end-proc;

dcl-proc ptRecorta;                          // un operador que solo hace caminos para recortar
  dcl-pi *n ind;
    cl int(20) value;
  end-pi;
  return cl = c_re or cl = c_m or cl = c_l or cl = c_c or cl = c_v or cl = c_y or cl = c_h or cl = c_Wmay or cl = c_Wmayast or cl = c_n;
end-proc;

dcl-proc cuad;
  dcl-pi *n float(8);
    x float(8) value;
  end-pi;
  return x * x;
end-proc;

dcl-proc ptLadoHoja;                         // de la textura de una hoja que mide px pixeles
  dcl-pi *n int(10);
    px float(8) value;
  end-pi;
  dcl-s w int(10) inz(PT_HOJA);
  dow w < PT_MAX and px * 24 > w;            // va suavizada: unos cuantos texeles por pixel bastan
    w *= 2;
  enddo;
  return w;
end-proc;

// Apunta una copia, de w x h puntos y con esa caja, que m lleva al lienzo de ahora
dcl-proc ptApunta;
  dcl-pi *n ind;
    nodo  int(10) value;
    tex   pointer value;
    w     int(10) value;
    h     int(10) value;
    pCaja pointer value;
    pM    pointer value;
    alfa  float(8) value;
  end-pi;
  dcl-s t    float(8) dim(6);
  dcl-s c    float(8) dim(4);
  dcl-s i    int(10);
  dcl-s k    int(10);
  dcl-s area float(8);
  dcl-s x0   float(8);
  dcl-s x1   float(8);
  dcl-s y0   float(8);
  dcl-s y1   float(8);
  ptDeLienzo(pCaja : w : h : %addr(t));
  multiplica(%addr(t) : pM : %addr(t));
  if ptN >= PT_COLOCA or pmN >= PT_MASC - 2;
    return *off;
  endif;
  i = ptN + 1;
  if alfa <= 0 or not invierte(%addr(t) : %addr(pkInv) + (i - 1) * 48);
    return *on;                              // no se ve
  endif;
  x0 = %min(%min(t(5) : t(5) + t(1) * w) : %min(t(5) + t(3) * h : t(5) + t(1) * w + t(3) * h));
  x1 = %max(%max(t(5) : t(5) + t(1) * w) : %max(t(5) + t(3) * h : t(5) + t(1) * w + t(3) * h));
  y0 = %min(%min(t(6) : t(6) + t(2) * w) : %min(t(6) + t(4) * h : t(6) + t(2) * w + t(4) * h));
  y1 = %max(%max(t(6) : t(6) + t(2) * w) : %max(t(6) + t(4) * h : t(6) + t(2) * w + t(4) * h));
  for k = 1 to 4;
    c(k) = g(G_REC + k);
    pkCaja(4 * i - 4 + k) = c(k);
  endfor;
  x0 = %max(x0 : c(1));
  x1 = %min(x1 : c(3));
  y0 = %max(y0 : c(2));
  y1 = %min(y1 : c(4));
  if x0 >= x1 or y0 >= y1;
    return *on;
  endif;
  area = %min((x1 - x0) * (y1 - y0) : %abs(t(1) * t(4) - t(2) * t(3)) * w * h) / ancho / alto;
  ptN = i;
  pkSig(i) = 0;
  pkNodo(i) = nodo;
  pkTex(i) = tex;
  pkBloque(i) = *off;
  if nodo > 0;
    pkBloque(i) = pnSuya(nodo);
  endif;
  pkW(i) = w;
  pkH(i) = h;
  pkModo(i) = %int(g(G_FUSION));
  pkAlfa(i) = alfa;
  czEntera();
  pkRec(i) = pRecorte(nivel);
  pkSua(i) = pSuave(nivel);
  if pkRec(i) <> *null and pkRec(i) <> ptUltR;
    ptMasN += 1;
    pnMasN(ptAhora) += 1;
    ptMasB += aEnt64(ancho) * alto;
    pnMasB(ptAhora) += aEnt64(ancho) * alto;
  endif;
  if pkSua(i) <> *null and pkSua(i) <> ptUltS;
    ptMasN += 1;
    pnMasN(ptAhora) += 1;
    ptMasB += aEnt64(ancho) * alto * 4;
    pnMasB(ptAhora) += aEnt64(ancho) * alto * 4;
  endif;
  ptUltR = pkRec(i);
  ptUltS = pkSua(i);
  if pnPrim(ptAhora) = 0;
    pnPrim(ptAhora) = i;
  else;
    pkSig(pnUlt(ptAhora)) = i;
  endif;
  pnUlt(ptAhora) = i;
  pnCoste(ptAhora) += area * (1 + %si(tex = *null : pnCoste(%max(nodo : 1)) : 0));
  if tex = *null;
    pnHondo(ptAhora) = %int(%max(pnHondo(ptAhora) : pnHondo(nodo) + 1));
  endif;
  return pnHondo(ptAhora) < PT_HONDO and ptMasN < PT_MASC and ptMasB <= PT_MBYTES;
end-proc;

dcl-proc ptDeLienzo;                         // de un lienzo de w x h, con y hacia abajo, a la caja que ocupa
  dcl-pi *n;
    pCaja pointer value;
    w     int(10) value;
    h     int(10) value;
    pT    pointer value;
  end-pi;
  dcl-s caja float(8) dim(4) based(pCaja);
  dcl-s t    float(8) dim(6) based(pT);
  t(1) = (caja(3) - caja(1)) / w;
  t(2) = 0;
  t(3) = 0;
  t(4) = -(caja(4) - caja(2)) / h;
  t(5) = caja(1);
  t(6) = caja(4);
end-proc;

// El grupo xo, que en la pagina mide px x py pixeles, ya apuntado o con sus puntos hechos. 0 si no se puede
dcl-proc ptNodo;
  dcl-pi *n int(10);
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
    px       float(8) value;
    py       float(8) value;
    pCaja    pointer value;
    pMf      pointer value;                  // su /Matrix
  end-pi;
  dcl-s caja  float(8) dim(4) based(pCaja);
  dcl-s nada  float(8) dim(8);
  dcl-s m     float(8) dim(6);
  dcl-s t     float(8) dim(6);
  dcl-s bAn   float(8) dim(6);
  dcl-s rec1  int(20);
  dcl-s w     int(10);
  dcl-s h     int(10);
  dcl-s lw    int(10);                       // su lienzo
  dcl-s lh    int(10);
  dcl-s k     int(10);
  dcl-s i     int(10);
  dcl-s guarda ind;
  dcl-s vale  ind;
  dcl-s antes pointer;
  dcl-s cobAn pointer;
  dcl-s filAn pointer;
  dcl-s wAn   int(10);
  dcl-s hAn   int(10);
  dcl-s koAn  ind;
  dcl-s enAn  ind;
  dcl-s guAn  ind;
  dcl-s prAn  int(10);
  dcl-s ptAn  int(10);
  rec1 = recursos;
  if dato(xo : '/Resources') >= 0;
    rec1 = -1;
  endif;
  guarda = px * ptS <= PT_GRANDE and py * ptS <= PT_GRANDE;
  w = ptLadoDe(px : guarda);
  h = ptLadoDe(py : guarda);
  for i = 1 to ptNodos;
    if pnXo(i) = xo and pnListo(i) and pnRec(i) = rec1 and pnTinta(i) = sinColor and ptSirve(pnPx(i) : px) and ptSirve(pnPy(i) : py);
      if mismoEstado(pnEstado(i));
        return i;
      endif;
    endif;
  endfor;
  if ptNodos >= PT_NODOS or not invierte(pMf : %addr(m));
    return 0;
  endif;
  k = ptNodos + 1;
  pnEstado(k) = reserva(512);
  if pnEstado(k) = *null;
    return 0;
  endif;
  copia(pnEstado(k) : %addr(g) : 512);
  ptNodos = k;
  pnXo(k) = xo;
  pnMasN(k) = 0;
  pnMasB(k) = 0;
  pnRec(k) = rec1;
  pnTinta(k) = sinColor;
  pnListo(k) = *off;
  lw = %int(%min(w : ptLadoDe(px : *off)));
  lh = %int(%min(h : ptLadoDe(py : *off)));
  pnW(k) = lw;
  pnH(k) = lh;
  pnTex(k) = *null;
  pnSuya(k) = *off;
  pnPrim(k) = 0;
  pnUlt(k) = 0;
  pnPx(k) = px;
  pnPy(k) = py;
  pnEscX(k) = px / lw;
  pnEscY(k) = py / lh;
  pnCoste(k) = 0;
  pnHondo(k) = 0;
  t(1) = lw / (caja(3) - caja(1));
  t(2) = 0;
  t(3) = 0;
  t(4) = -lh / (caja(4) - caja(2));
  t(5) = -caja(1) * t(1);
  t(6) = -caja(4) * t(4);
  multiplica(%addr(m) : %addr(t) : %addr(m));
  wAn = ancho;
  hAn = alto;
  antes = pCapa;
  cobAn = pCob;
  filAn = pFila;
  koAn = capaKo;
  enAn = enTextura;
  prAn = prEstado;
  ptAn = ptAhora;
  copia(%addr(bAn) : %addr(matBase) : 48);
  ancho = lw;
  alto = lh;
  pCapa = %addr(nada);                       // no se pinta nada
  pCob = reservaCeros(ancho + 2 : 4);
  pFila = reservaCeros(ancho + 2 : 16);
  capaKo = *off;
  enTextura = *on;
  prEstado = PR_PUNTOS;
  ptAhora = k;
  vale = pCob <> *null and pFila <> *null;
  if vale;
    vale = apilaLimpio(*on);
  endif;
  if vale;
    g(G_REC + 1) = 0;
    g(G_REC + 2) = 0;
    g(G_REC + 3) = lw;
    g(G_REC + 4) = lh;
    copia(%addr(g) : %addr(m) : 48);
    g(G_RELL) = 0;                           // como en texturaDe
    g(G_TRAZ) = 0;
    interpretaForm(xo : recursos : prof);
    desapila();
    vale = prEstado = PR_PUNTOS and pError = *null;
  endif;
  prEstado = prAn;
  ptAhora = ptAn;
  libera(pCob);
  libera(pFila);
  ancho = wAn;
  alto = hAn;
  pCapa = antes;
  pCob = cobAn;
  pFila = filAn;
  capaKo = koAn;
  enTextura = enAn;
  copia(%addr(matBase) : %addr(bAn) : 48);
  if pError <> *null;
    return 0;
  endif;
  if vale and not guarda and pnCoste(k) > PT_CARO and %max(px : py) * PT_POCOS <= PT_GRANDE;
    guarda = *on;                            // calcularlo cada vez que se lee cuesta mas que tenerlo con menos puntos
    w = cTechoEnt(%min(px * ptS : PT_GRANDE));
    h = cTechoEnt(%min(py * ptS : PT_GRANDE));
  endif;
  if vale and guarda;
    vale = ptHaz(k : w : h);
    if not vale;
      return 0;
    endif;
  elseif not vale;                           // lleva algo mas: se dibuja, y lo que repita dentro, desde sus texturas
    ptSinMascaras(k);
    pnPrim(k) = 0;
    pnHondo(k) = 0;
    guAn = guardando;
    guardando = *on;
    i = texturaDe(xo : recursos : prof : %int(%min(lw : PT_MITAD)) : %int(%min(lh : PT_MITAD)) : pCaja : pMf : *off : *off);
    guardando = guAn;
    if i = 0 or pError <> *null;
      return 0;
    endif;
    pnTex(k) = txMip((i - 1) * NMIP + 1);
    pnW(k) = txAncho(i);
    pnH(k) = txAlto(i);
  endif;
  pnListo(k) = *on;
  return k;
end-proc;

dcl-proc ptSirve;                            // lo hecho para hecho pixeles, vale para px?
  dcl-pi *n ind;
    hecho float(8) value;
    px    float(8) value;
  end-pi;
  dcl-s poco float(8);
  poco = ptMin / (2.0 * ptS);                // hasta aqui todo mide lo mismo (ptLadoDe)
  hecho = %max(hecho : poco);
  px = %max(px : poco);
  return hecho >= 0.9 * px and hecho <= 2.1 * px;
end-proc;

dcl-proc ptLadoDe;                           // del lienzo de un grupo de px pixeles
  dcl-pi *n int(10);
    px     float(8) value;
    guarda ind value;
  end-pi;
  px = %max(px : 0.001);
  if guarda;                                 // lo pequeno, con el doble de los puntos que se leen: casi no cuesta
    return cTechoEnt(%max(%max(ptMin : %min(PT_MITAD : px * ptS * 2)) : px * ptS));
  endif;
  return cTechoEnt(%min(PT_MAX : %max(%max(ptMin : %min(PT_MITAD : px * 4)) : px * 2)));      // solo para sus mascaras
end-proc;

dcl-proc cTechoEnt;
  dcl-pi *n int(10);
    x float(8) value;
  end-pi;
  return %int(entre(cTecho(x - 0.001) : 1 : PT_GRANDE));
end-proc;

// ------------------------------------------------------------------ calcular los puntos

dcl-s phQuien int(10);                       // el grupo que se hace
dcl-s phW     int(10);
dcl-s phH     int(10);
dcl-proc ptHaz;                              // los puntos de un grupo ya apuntado, w x h, a su textura
  dcl-pi *n ind;
    k int(10) value;
    w int(10) value;
    h int(10) value;
  end-pi;
  dcl-s n int(20);
  n = w;
  n = n * h;
  if ptPuntos + n > PT_TOTAL or n * (pnCoste(k) + 0.2) > PT_TRABAJO / 8 or ptGasto > PT_TRABAJO / 2;
    return *off;
  endif;
  ptGasto += n * (pnCoste(k) + 0.2);
  pnTex(k) = reserva(aEnt64(ptBloques(w)) * ptBloques(h) * 256);
  if pnTex(k) = *null;
    return *off;
  endif;
  pnSuya(k) = *on;
  phW = w;
  phH = h;
  phQuien = k;
  ptUmbrales();
  lanzaObreros(%paddr(ptHacedor) : 0 : h : 32 : MAXREPARTO);
  ptHacedor(*null);
  esperaObreros();
  ptSinMascaras(k);
  pnHondo(k) = 0;
  pnW(k) = w;                                // desde ahora, lo suyo se mide en ellos
  pnH(k) = h;
  ptPuntos += n;
  return pError = *null;
end-proc;

dcl-proc ptBloques;                          // de 8 en 8
  dcl-pi *n int(10);
    n int(10) value;
  end-pi;
  return %shr(n + 7 : 3);
end-proc;

// Los puntos guardados van en 8 bits por canal, multiplicados por el alfa, y en bloques de 8 x 8: se leen en cualquier direccion,
// y por filas una recta inclinada saltaria a otra pagina de memoria en cada punto. Con 256 valores, redondear siempre igual
// desplaza un color liso hasta medio nivel; asi cada punto redondea hacia arriba o hacia abajo segun su sitio en el bloque, el mismo
// para los cuatro canales, y la media es la que era
dcl-s ptUmbral float(4) dim(256);            // 64 puntos, cuatro veces cada uno
dcl-proc ptUmbrales;
  dcl-s x int(10);
  dcl-s y int(10);
  dcl-s k int(10);
  dcl-s v int(10);
  dcl-s b int(10);
  for y = 0 to 7;
    for x = 0 to 7;
      v = 0;
      for b = 0 to 2;                        // los bits de x xor y y los de y, alternados y al reves
        v = v * 4 + %bitand(%shr(x + y - 2 * %bitand(x : y) : b) : 1) * 2 + %bitand(%shr(y : b) : 1);
      endfor;
      for k = 1 to 4;
        ptUmbral((y * 8 + x) * 4 + k) = (v + 0.5) / 64;
      endfor;
    endfor;
  endfor;
end-proc;

dcl-proc ptGuardaFila;                       // n puntos de la fila y, desde x
  dcl-pi *n;
    pO pointer value;
    pD pointer value;
    w  int(10) value;
    x  int(10) value;
    y  int(10) value;
    n  int(10) value;
  end-pi;
  dcl-s o    float(4) dim(1) based(pO);
  dcl-s d    uns(3) dim(32) based(pD);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s f    float(4);
  dcl-s cero float(4) inz(0);
  dcl-s uno  float(4) inz(1);
  dcl-s esc  float(4) inz(255);
  dcl-s pU   pointer;
  dcl-s um   float(4) dim(32) based(pU);
  pU = %addr(ptUmbral) + %bitand(y : 7) * 128;
  pD = pD + (aEnt64(%shr(y : 3)) * ptBloques(w) + %shr(x : 3)) * 256 + %bitand(y : 7) * 32;
  for i = 0 to n - 1 by 8;                   // x es multiplo de 8
    for j = 1 to %int(%min(n - i : 8)) * 4;
      f = %min(%max(o(j) : cero) : uno);
      d(j) = %int(f * esc + um(j));
    endfor;
    pO += 128;
    pD += 256;
  endfor;
end-proc;

dcl-proc ptHacedor;                          // hilo
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s pB pointer;
  dcl-s f  int(10);
  dcl-s y  int(10);
  dcl-s x  int(10);
  dcl-s n  int(10);
  dcl-s du float(8);
  dcl-c TIRA 256;
  du = pnW(phQuien) / (phW + 0.0);
  pB = reserva(aEnt64(pnHondo(phQuien) + 3) * TIRA * 16);
  if pB = *null;
    falla('no hay memoria para un hilo');
    return *null;
  endif;
  dow *on;
    f = siguienteFila();
    if f < 0;
      leave;
    endif;
    x = 0;
    dow x < phW;
      n = %int(%min(TIRA : phW - x));
      for y = f to %min(f + rpGrano : rpFin) - 1;
        ptLinea(phQuien : x * du : (y + 0.5) * pnH(phQuien) / phH : du : 0 : n : pB : pB + TIRA * 16);
        ptGuardaFila(pB : pnTex(phQuien) : phW : x : y : n);
      endfor;
      x += TIRA;
    enddo;
  enddo;
  libera(pB);
  return *null;
end-proc;

// n puntos de una recta por el lienzo del grupo k, en pD: el i (desde 0) esta en (u, v) + (i + 0.5) (du, dv). Desde pL, sitio para
// lo que haga falta
dcl-proc ptLinea;
  dcl-pi *n;
    k  int(10) value;
    u  float(8) value;
    v  float(8) value;
    du float(8) value;
    dv float(8) value;
    n  int(10) value;
    pD pointer value;
    pL pointer value;
  end-pi;
  dcl-s i   int(10);
  dcl-s a   int(10);
  dcl-s z   int(10);
  dcl-s b   int(10);
  dcl-s m   int(10);
  dcl-s ta  int(10);                         // lo que ya tiene algo
  dcl-s tz  int(10);
  dcl-s pI  pointer;
  dcl-s inv float(8) dim(6) based(pI);
  dcl-s pC  pointer;
  dcl-s c   float(8) dim(4) based(pC);
  dcl-s u1  float(8);
  dcl-s v1  float(8);
  dcl-s d1  float(8);
  dcl-s e1  float(8);
  llena(pD : 0 : aEnt64(n) * 16);
  ta = n;
  tz = 0;
  i = pnPrim(k);
  dow i > 0;
    a = 0;
    z = n;
    pI = %addr(pkInv) + (i - 1) * 48;
    pC = %addr(pkCaja) + (i - 1) * 32;
    u1 = inv(1) * u + inv(3) * v + inv(5);
    v1 = inv(2) * u + inv(4) * v + inv(6);
    d1 = inv(1) * du + inv(3) * dv;
    e1 = inv(2) * du + inv(4) * dv;
    tramoDentro(u1 : d1 : pkW(i) : a : z);
    tramoDentro(v1 : e1 : pkH(i) : a : z);
    if a < z;
      tramoDentro(u - c(1) : du : c(3) - c(1) : a : z);
      tramoDentro(v - c(2) : dv : c(4) - c(2) : a : z);
    endif;
    if a < z;                                // lo que cae sobre nada va directo; lo demas, aparte y luego se funde
      if a >= tz or z <= ta;
        ptTrozo(k : i : u : v : du : dv : u1 : v1 : d1 : e1 : a : z : pD + aEnt64(a) * 16 : pL);
      else;
        if a < ta;
          ptTrozo(k : i : u : v : du : dv : u1 : v1 : d1 : e1 : a : ta : pD + aEnt64(a) * 16 : pL);
        endif;
        if z > tz;
          ptTrozo(k : i : u : v : du : dv : u1 : v1 : d1 : e1 : tz : z : pD + aEnt64(tz) * 16 : pL);
        endif;
        b = %int(%max(a : ta));
        m = %int(%min(z : tz)) - b;
        ptTrozo(k : i : u : v : du : dv : u1 : v1 : d1 : e1 : b : b + m : pL : pL + aEnt64(m) * 16);
        fundeFila(pD + aEnt64(b) * 16 : pL : m : pkModo(i));
      endif;
      ta = %int(%min(ta : a));
      tz = %int(%max(tz : z));
    endif;
    i = pkSig(i);
  enddo;
end-proc;

// Los puntos [a, z) de esa recta de lo que pone la colocacion i del grupo k, con su opacidad y sus mascaras, en pS. La recta, en
// el lienzo de la copia, empieza en (u1, v1) y avanza (d1, e1)
dcl-proc ptTrozo;
  dcl-pi *n;
    k  int(10) value;
    i  int(10) value;
    u  float(8) value;
    v  float(8) value;
    du float(8) value;
    dv float(8) value;
    u1 float(8) value;
    v1 float(8) value;
    d1 float(8) value;
    e1 float(8) value;
    a  int(10) value;
    z  int(10) value;
    pS pointer value;
    pL pointer value;
  end-pi;
  dcl-s s    float(4) dim(1) based(pS);
  dcl-s alfa float(4);
  dcl-s j    int(20);
  dcl-s m    int(10);
  m = z - a;
  u1 += d1 * a;
  v1 += e1 * a;
  if pkTex(i) <> *null;
    if pkBloque(i);
      ptLeeBloque(pkTex(i) : pkW(i) : pkH(i) : u1 : v1 : d1 : e1 : m : pS : pkAlfa(i));
    else;
      ptLee(pkTex(i) : pkW(i) : pkH(i) : u1 : v1 : d1 : e1 : m : pS : pkAlfa(i));
    endif;
  else;
    ptLinea(pkNodo(i) : u1 : v1 : d1 : e1 : m : pS : pL);
    alfa = pkAlfa(i);
    if alfa <> 1;
      for j = 1 to aEnt64(m) * 4;
        s(j) = s(j) * alfa;
      endfor;
    endif;
  endif;
  if pkRec(i) <> *null or pkSua(i) <> *null;
    ptTapa(pkRec(i) : pkSua(i) : pnW(k) : pnH(k) : u + du * a : v + dv * a : du : dv : m : pS);
  endif;
end-proc;

// Una coordenada en partes de 1 / uno y su paso, para n puntos sin salir de [0, tope)
dcl-proc ptPaso;
  dcl-pi *n int(20);
    x    float(8) value;
    dx   float(8) value;
    tope int(10) value;
    n    int(10) value;
    uno  float(8) value;
    paso int(20);
  end-pi;
  dcl-s a int(20);
  dcl-s z int(20);
  dcl-s t int(20);
  t = tope * uno - 1;
  a = entre(x + dx / 2 : 0 : tope) * uno;
  a = %min(a : t);
  paso = entre(dx : -1000000 : 1000000) * uno;
  if n > 1;
    z = a + paso * (n - 1);
    if z < 0 or z > t;
      paso = %div(%max(0 : %min(z : t)) - a : n - 1);
    endif;
  endif;
  return a;
end-proc;

// n puntos de una textura de grupos.rpgle, los que caen mas cerca
dcl-proc ptLee;
  dcl-pi *n;
    tex  pointer value;
    w    int(10) value;
    h    int(10) value;
    x    float(8) value;
    y    float(8) value;
    dx   float(8) value;
    dy   float(8) value;
    n    int(10) value;
    pS   pointer value;
    alfa float(4) value;
  end-pi;
  dcl-s s   float(4) dim(1) based(pS);
  dcl-s pT  pointer;
  dcl-s t   uns(5) dim(4) based(pT);
  dcl-s u   int(20);
  dcl-s v   int(20);
  dcl-s du  int(20);
  dcl-s dv  int(20);
  dcl-s fil int(20);
  dcl-s i   int(20);
  dcl-s esc float(4);
  dcl-s r1  float(4);
  dcl-s r2  float(4);
  dcl-s r3  float(4);
  dcl-s r4  float(4);
  esc = alfa / 65535;
  u = ptPaso(x : dx : w : n : 4294967296.0 : du);
  v = ptPaso(y : dy : h : n : 4294967296.0 : dv);
  fil = (aEnt64(w) + 2) * 8;
  tex = tex + fil + 8;                       // el borde
  for i = 0 to n - 1;
    pT = tex + %shr(v : 32) * fil + %shr(u : 32) * 8;
    u += du;
    v += dv;
    r1 = t(1) * esc;
    r2 = t(2) * esc;
    r3 = t(3) * esc;
    r4 = t(4) * esc;
    s(4 * i + 1) = r1;                       // en dos pasos: asi clang las lleva juntas
    s(4 * i + 2) = r2;
    s(4 * i + 3) = r3;
    s(4 * i + 4) = r4;
  endfor;
end-proc;

dcl-proc ptLeeBloque;                        // lo mismo, de los de ptHaz
  dcl-pi *n;
    tex  pointer value;
    w    int(10) value;
    h    int(10) value;
    x    float(8) value;
    y    float(8) value;
    dx   float(8) value;
    dy   float(8) value;
    n    int(10) value;
    pS   pointer value;
    alfa float(4) value;
  end-pi;
  dcl-s s   float(4) dim(1) based(pS);
  dcl-s t   uns(10) dim(1) based(tex);
  dcl-s u   int(20);
  dcl-s v   int(20);
  dcl-s du  int(20);
  dcl-s dv  int(20);
  dcl-s uu  uns(10);                         // la textura no pasa de 8192: 13 bits, y 19 de fraccion
  dcl-s vv  uns(10);
  dcl-s a   uns(10);
  dcl-s b   uns(10);
  dcl-s fil uns(10);
  dcl-s ku  uns(10) dim(8);
  dcl-s kv  uns(10) dim(8);
  dcl-s o   uns(10) dim(8);
  dcl-s p   uns(10) dim(8);
  dcl-s pP  pointer;
  dcl-s c   uns(3) dim(32) based(pP);
  dcl-s i   int(10);
  dcl-s k   int(10);
  dcl-s esc float(4);
  esc = alfa / 255;
  u = ptPaso(x : dx : w : n : 524288.0 : du);
  v = ptPaso(y : dy : h : n : 524288.0 : dv);
  fil = ptBloques(w) * 64;
  for k = 1 to 8;
    ku(k) = du * (k - 1);
    kv(k) = dv * (k - 1);
  endfor;
  pP = %addr(p);
  for i = 0 to n - 8 by 8;
    uu = u + du * i;
    vv = v + dv * i;
    for k = 1 to 8 junto;
      a = %shr(uu + ku(k) : 19);
      b = %shr(vv + kv(k) : 19);
      o(k) = %shr(b : 3) * fil + %shl(%bitand(b : 7) : 3) + %shl(%shr(a : 3) : 6) + %bitand(a : 7);
    endfor;
    for k = 1 to 8;
      p(k) = t(o(k) + 1);
    endfor;
    for k = 1 to 32 junto;
      s(k) = c(k) * esc;
    endfor;
    pS += 128;
  endfor;
  for i = n - %bitand(n : 7) to n - 1;
    a = %shr(u + du * i : 19);
    b = %shr(v + dv * i : 19);
    p(1) = t(%shr(b : 3) * fil + %shl(%bitand(b : 7) : 3) + %shl(%shr(a : 3) : 6) + %bitand(a : 7) + 1);
    for k = 1 to 4;
      s(k) = c(k) * esc;
    endfor;
    pS += 16;
  endfor;
end-proc;

// Lo que dejan pasar un recorte y una mascara suave (o *null) de un lienzo de w x h, en n puntos
dcl-proc ptTapa;
  dcl-pi *n;
    pR pointer value;
    pV pointer value;
    w  int(10) value;
    h  int(10) value;
    x  float(8) value;
    y  float(8) value;
    dx float(8) value;
    dy float(8) value;
    n  int(10) value;
    pS pointer value;
  end-pi;
  dcl-s s   float(4) dim(1) based(pS);
  dcl-s rec uns(3) dim(1) based(pR);
  dcl-s sua float(4) dim(1) based(pV);
  dcl-s u   int(20);
  dcl-s v   int(20);
  dcl-s du  int(20);
  dcl-s dv  int(20);
  dcl-s i   int(20);
  dcl-s o   int(20);
  dcl-s m   float(4);
  dcl-s esc float(4) inz(0.00392156862745098);
  u = ptPaso(x : dx : w : n : 4294967296.0 : du);
  v = ptPaso(y : dy : h : n : 4294967296.0 : dv);
  for i = 0 to n - 1;
    o = %shr(v : 32) * w + %shr(u : 32) + 1;
    u += du;
    v += dv;
    m = 1;
    if pR <> *null;
      m = rec(o) * esc;
    endif;
    if pV <> *null;
      m = m * sua(o);
    endif;
    s(4 * i + 1) = s(4 * i + 1) * m;
    s(4 * i + 2) = s(4 * i + 2) * m;
    s(4 * i + 3) = s(4 * i + 3) * m;
    s(4 * i + 4) = s(4 * i + 4) * m;
  endfor;
end-proc;

// ------------------------------------------------------------------ en la pagina

// Dibuja asi el grupo aislado xo en la capa activa. *off si hay que dibujarlo como siempre
dcl-proc ptGrupo;
  dcl-pi *n ind;
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s caja float(8) dim(4);
  dcl-s mf   float(8) dim(6);
  dcl-s m    float(8) dim(6);
  dcl-s t    float(8) dim(6);
  dcl-s re   int(20);
  dcl-s px   float(8);
  dcl-s py   float(8);
  dcl-s x0   float(8) inz(1e30);
  dcl-s y0   float(8) inz(1e30);
  dcl-s x1   float(8) inz(-1e30);
  dcl-s y1   float(8) inz(-1e30);
  dcl-s x    float(8);
  dcl-s y    float(8);
  dcl-s area float(8);
  dcl-s k    int(10);
  dcl-s i    int(10);
  dcl-s habia int(10);
  dcl-s malas int(10);
  dcl-s fila0 int(10);
  dcl-s fila1 int(10);
  if ptDentro or enTextura or hoDentro or capaKo or apuntando or oculto > 0 or prEstado <> PR_NADA or (enTipo3 > 0 and sinColor)
     or (fondoPara = pCapa and pFondo <> *null);
    return *off;
  endif;
  for i = 1 to ptNoN;
    if ptNo(i) = xo;
      return *off;
    endif;
  endfor;
  re = dato(xo : '/Resources');
  if usaFusion(%si(re >= 0 : re : recursos) : 0) = UF_NO or not medidasForm(xo : %addr(caja) : %addr(mf) : %addr(m));
    return *off;
  endif;
  px = %sqrt(cuad(m(1)) + cuad(m(2))) * (caja(3) - caja(1));
  py = %sqrt(cuad(m(3)) + cuad(m(4))) * (caja(4) - caja(2));
  if px > PT_MAX or py > PT_MAX or px < 1 or py < 1;       // muy ampliado: lo que se repite ya se ve
    return *off;
  endif;
  for i = 0 to 3;
    x = caja(%si(i = 0 or i = 3 : 1 : 3));
    y = caja(%si(i < 2 : 2 : 4));
    x0 = %min(x0 : x * m(1) + y * m(3) + m(5));
    x1 = %max(x1 : x * m(1) + y * m(3) + m(5));
    y0 = %min(y0 : x * m(2) + y * m(4) + m(6));
    y1 = %max(y1 : x * m(2) + y * m(4) + m(6));
  endfor;
  ptX0 = %int(entre(cSuelo(x0) : g(G_REC + 1) : g(G_REC + 3)));
  fila0 = %int(entre(cSuelo(y0) : g(G_REC + 2) : g(G_REC + 4)));
  ptX1 = %int(entre(cTecho(x1) : g(G_REC + 1) : g(G_REC + 3)));
  fila1 = %int(entre(cTecho(y1) : g(G_REC + 2) : g(G_REC + 4)));
  if ptX0 >= ptX1 or fila0 >= fila1;
    return *off;
  endif;
  area = %min((x1 - x0) * (y1 - y0) : px * py);
  area = %min(area : aEnt64(ptX1 - ptX0) * (fila1 - fila0));
  ptS = PT_LADO;
  ptMin = %si(%max(px : py) < PT_CHICO : PT_MIN / 2 : PT_MIN);
  dow ptS > PT_POCOS and area * ptS * ptS * 3 > PT_TRABAJO - ptGasto;
    ptS -= 1;
  enddo;
  gcVuelca();
  colaVuelca();
  if ptPuntos > PT_TOTAL / 2 or ptN > PT_COLOCA / 2 or ptNodos > PT_NODOS / 2 or pmN > PT_MASC / 2;
    ptLimpia();
  endif;
  habia = nTex;
  malas = nHoNo;
  ptDentro = *on;
  ptAhora = 0;
  k = ptNodo(xo : recursos : prof : px : py : %addr(caja) : %addr(mf));
  ptDentro = *off;
  if grave();
    return *on;
  elseif k = 0 or pError <> *null;
    pError = *null;                          // si es de lo que se perdona, ya saldra al dibujarlo como antes
    ptOlvida(xo : habia : malas);
    return *off;
  endif;
  dow ptS > PT_POCOS and area * ptS * ptS * (pnCoste(k) + 0.3) + ptGasto > PT_TRABAJO;
    ptS -= 1;
  enddo;
  if area * ptS * ptS * (pnCoste(k) + 0.3) + ptGasto > PT_TRABAJO;
    ptOlvida(xo : habia : malas);
    return *off;
  endif;
  ptGasto += area * ptS * ptS * (pnCoste(k) + 0.3);
  ptDeLienzo(%addr(caja) : pnW(k) : pnH(k) : %addr(t));
  multiplica(%addr(t) : %addr(m) : %addr(t));
  if not invierte(%addr(t) : %addr(ptInv));
    return *on;                              // aplastado: no se ve
  endif;
  nCam = 0;
  ptRaiz = k;
  gcAncho = ancho;
  gcSobre = pCapa;
  gcSoModo = %int(g(G_FUSION));
  gcSoAlfa = g(G_RELL + C_ALFA);
  czEntera();
  gcSoRec = pRecorte(nivel);
  gcSoSua = pSuave(nivel);
  lanzaObreros(%paddr(ptPintor) : fila0 : fila1 : 4 : MAXREPARTO);
  ptPintor(*null);
  esperaObreros();
  gcSobre = *null;
  return *on;
end-proc;

dcl-proc ptOlvida;                           // xo no se puede: que no se vuelva a mirar, y fuera lo que se haya hecho
  dcl-pi *n;
    xo    int(20) value;
    habia int(10) value;                     // las texturas y las hojas malas que habia antes
    malas int(10) value;
  end-pi;
  ptLimpia();
  dow nTex > 0;                             // todas: las que queden le quitan sitio al camino de antes
    texturaFuera();
  enddo;
  nHoNo = malas;
  ptNoN = %int(%min(ptNoN + 1 : PT_NODOS));
  ptNo(ptNoN) = xo;
end-proc;

dcl-proc ptPintor;                           // hilo
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s pF pointer;
  dcl-s f  int(10);
  dcl-s y  int(10);
  dcl-s a  int(10);
  dcl-s z  int(10);
  pF = reserva(aEnt64(pnHondo(ptRaiz) + 4) * PT_LOSA * ptS * 16 + PT_LOSA * 20);
  if pF = *null;
    falla('no hay memoria para un hilo');
    return *null;
  endif;
  dow *on;
    f = siguienteFila();
    if f < 0;
      leave;
    endif;
    a = ptX0;
    dow a < ptX1;                            // por losas, para que lo que se lee siga en la cache
      z = %int(%min(a + PT_LOSA : ptX1));
      for y = f to %min(f + rpGrano : rpFin) - 1;
        ptFila(y : a : z - a : pF);
      endfor;
      a = z;
    enddo;
  enddo;
  libera(pF);
  return *null;
end-proc;

dcl-proc ptFila;                             // w pixeles de la fila y, desde x0
  dcl-pi *n;
    y  int(10) value;
    x0 int(10) value;
    w  int(10) value;
    pF pointer value;
  end-pi;
  dcl-s mu  float(4) dim(1) based(pF);
  dcl-s pA  pointer;
  dcl-s ac  float(4) dim(1) based(pA);
  dcl-s pB  pointer;
  dcl-s b   float(4) dim(1) based(pB);
  dcl-s i   int(20);
  dcl-s k   int(20);
  dcl-s o   int(20);
  dcl-s j   int(10);
  dcl-s a   int(10);
  dcl-s z   int(10);
  dcl-s n   int(10);
  dcl-s u   float(8);
  dcl-s v   float(8);
  dcl-s du  float(8);
  dcl-s dv  float(8);
  dcl-s cy  float(8);
  dcl-s hay ind inz(*off);
  dcl-s r1  float(4);
  dcl-s r2  float(4);
  dcl-s r3  float(4);
  dcl-s r4  float(4);
  n = w * ptS;
  pA = pF + PT_LOSA * 4;
  pB = pA + PT_LOSA * 16;
  llena(pA : 0 : w * 16);
  du = ptInv(1) / ptS;
  dv = ptInv(2) / ptS;
  for j = 0 to ptS - 1;
    cy = y + (j + 0.5) / ptS;
    u = ptInv(1) * x0 + ptInv(3) * cy + ptInv(5);
    v = ptInv(2) * x0 + ptInv(4) * cy + ptInv(6);
    a = 0;
    z = n;
    tramoDentro(u : du : pnW(ptRaiz) : a : z);
    tramoDentro(v : dv : pnH(ptRaiz) : a : z);
    if a >= z;
      iter;
    endif;
    hay = *on;
    llena(pB : 0 : aEnt64(a) * 16);
    llena(pB + aEnt64(z) * 16 : 0 : aEnt64(n - z) * 16);
    if pnTex(ptRaiz) <> *null;
      if pnSuya(ptRaiz);
        ptLeeBloque(pnTex(ptRaiz) : pnW(ptRaiz) : pnH(ptRaiz) : u + du * a : v + dv * a : du : dv : z - a : pB + aEnt64(a) * 16 : 1);
      else;
        ptLee(pnTex(ptRaiz) : pnW(ptRaiz) : pnH(ptRaiz) : u + du * a : v + dv * a : du : dv : z - a : pB + aEnt64(a) * 16 : 1);
      endif;
    else;
      ptLinea(ptRaiz : u + du * a : v + dv * a : du : dv : z - a : pB + aEnt64(a) * 16 : pB + aEnt64(n) * 16);
    endif;
    o = 0;
    for i = 0 to w - 1;
      r1 = 0;
      r2 = 0;
      r3 = 0;
      r4 = 0;
      for k = 1 to ptS;
        r1 += b(o + 1);
        r2 += b(o + 2);
        r3 += b(o + 3);
        r4 += b(o + 4);
        o += 4;
      endfor;
      ac(4 * i + 1) += r1;
      ac(4 * i + 2) += r2;
      ac(4 * i + 3) += r3;
      ac(4 * i + 4) += r4;
    endfor;
  endfor;
  if not hay;
    return;
  endif;
  liVale(gcSobre : y : x0 : x0 + w);
  cuantoDe(y : x0 : w : pF : gcSoRec : gcSoSua);
  for i = 0 to w - 1;
    r1 = mu(i + 1) * gcSoAlfa / (ptS * ptS);
    ac(4 * i + 1) = ac(4 * i + 1) * r1;
    ac(4 * i + 2) = ac(4 * i + 2) * r1;
    ac(4 * i + 3) = ac(4 * i + 3) * r1;
    ac(4 * i + 4) = ac(4 * i + 4) * r1;
  endfor;
  fundeFila(gcSobre + (aEnt64(y) * gcAncho + x0) * 16 : pA : w : gcSoModo);
end-proc;
