**FREE
// Fiuu-Boom: grupos repetidos, fundidos punto a punto. Diferencia, Luminosidad y compania no son lineales: fundir los colores
// medios de dos dibujos con mucho detalle no da el color medio de fundirlos, sale mas oscuro o mas claro. Lo que dice la norma
// (ISO 32000, 11.3) vale en cada punto, asi que aqui no se promedia nada hasta el final, dentro de cada pixel de la pagina.
// De cada grupo se apunta lo que coloca. Si es pequeno se guarda en una textura de puntos, con tantos por pixel como se van a leer,
// y se lee en el que cae mas cerca, sin interpolar ni reducir. Si es grande no se guarda: sus puntos se calculan al leerlos, con
// los de sus copias. Las hojas se dibujan como en grupos.rpgle, muy ampliadas, y lo que un grupo pinta entre copia y copia, en una
// capa que es una colocacion mas (ptPieza).
// Entra el grupo aislado que abarca mucho (MINPESO) y lleva dentro modos de fusion. Si lleva dentro algo que no se puede (un knockout,
// un grupo que ve lo de debajo), eso se dibuja como antes; y todo, si es lo de la pagina o si pide demasiado trabajo o memoria.

dcl-c PT_LADO   28;          // puntos por lado de pixel
dcl-c PT_FINO   32;          // para un grupo grande, si queda presupuesto
dcl-c PT_POCOS  8;           // con menos no compensa
dcl-c PT_MIN    1024;        // de una textura
dcl-c PT_MAX    4096;        // de un lienzo, o de lo que dibuja grupos.rpgle
dcl-c PT_GRANDE 10240;       // tope de las texturas en bloques: ptLee usa 14 bits para el punto
dcl-c PT_MITAD  2048;
dcl-c PT_HOJA   1024;        // de una hoja; mas, si se ve grande
dcl-c PT_NODOS  128;
dcl-c PT_COLOCA 2048;
dcl-c PT_MASC   256;         // mascaras, recortes y piezas a la vez, y sus bytes: con mas, el grupo entero se dibuja como antes
dcl-c PT_MBYTES 536870912;
dcl-c PT_PIEZAS 24;          // que pinta un grupo por su cuenta
dcl-c PT_HONDO  12;          // grupos sin textura, uno dentro de otro
dcl-c PT_CARO   8;           // fusiones por punto desde las que un grupo grande tambien se guarda
dcl-c PT_LOSA   64;          // pixeles de la pagina que se hacen seguidos
dcl-c PT_TIRA   256;         // puntos de una textura que se hacen seguidos
dcl-c PT_TOTAL  134217728;   // puntos guardados: 512 MiB de RGBA, aparte del redondeo a bloques
dcl-c PT_TRABAJO 8100000000; // fusiones de un punto, entre todo lo de una pagina
dcl-c PT_PARTE  0.72;        // de lo que quede, lo que puede gastar un grupo, si con eso tiene PT_POCOS: detras puede haber otros
dcl-c PT_PREPARA 300000000;  // puntos dibujados en hojas, mascaras, piezas y grupos hechos como antes: uno o dos segundos, que puede ser en balde
dcl-c PT_BALDE  0.25;        // de los presupuestos, lo que se puede gastar en grupos que luego no se pueden: despues, ni se prueba
dcl-c PT_MIRA   1.5;         // lo que cuesta mirar si una colocacion cae en un tramo de recta, en fusiones
dcl-c PT_CORTA  60;          // y si cae, lo que no depende de cuantos puntos sean
dcl-c PT_CAPAS  2684354560;  // bytes de las capas abiertas a la vez dentro de un grupo

dcl-s ptDentro ind;                          // se esta con uno
dcl-s ptS      int(10);                      // puntos por lado
dcl-s ptMinimo int(10);                      // resolucion minima del grupo y de las hojas que coloca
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
dcl-s pnPiezas int(10) dim(PT_NODOS);
dcl-s pnPrim   int(10) dim(PT_NODOS);        // lo que coloca
dcl-s pnUlt    int(10) dim(PT_NODOS);
dcl-s pnEscX   float(8) dim(PT_NODOS);       // pixeles de la pagina por punto del lienzo
dcl-s pnEscY   float(8) dim(PT_NODOS);
dcl-s pnPx     float(8) dim(PT_NODOS);       // para que tamano se hizo, en pixeles
dcl-s pnPy     float(8) dim(PT_NODOS);
dcl-s pnCoste  float(8) dim(PT_NODOS);       // fusiones por punto
dcl-s pnFijo   float(8) dim(PT_NODOS);       // y por tramo de recta, tenga los puntos que tenga; y lo que crece con su largo, por pixel
dcl-s pnLargo  float(8) dim(PT_NODOS);
dcl-s pnHondo  int(10) dim(PT_NODOS);        // cuantos sin textura hay de aqui abajo
dcl-s pkSig    int(10) dim(PT_COLOCA);
dcl-s pkNodo   int(10) dim(PT_COLOCA);       // de quien es la copia, o 0 si es de una hoja
dcl-s pkTex    pointer dim(PT_COLOCA);
dcl-s pkW      int(10) dim(PT_COLOCA);
dcl-s pkH      int(10) dim(PT_COLOCA);
dcl-s pkInv    float(8) dim(12288);          // PT_COLOCA * 6: del lienzo del que la lleva al suyo
dcl-s pkCaja   float(8) dim(8192);           // PT_COLOCA * 4: x0 y0 x1 y1
dcl-s pkToca   float(8) dim(8192);           // lo que ocupa, con holgura: fuera de ahi ni se mira
dcl-s pkModo   int(10) dim(PT_COLOCA);
dcl-s pkAlfa   float(4) dim(PT_COLOCA);
dcl-s pkRec    pointer dim(PT_COLOCA);
dcl-s pkSua    pointer dim(PT_COLOCA);
dcl-s pmQue    pointer dim(PT_MASC);         // mascaras, recortes y piezas que guardan, de que grupo y sus bytes (0: suave; negativos: pieza)
dcl-s pmDe     int(10) dim(PT_MASC);
dcl-s pmTam    int(20) dim(PT_MASC);
dcl-s pmN      int(10);
dcl-s ptNada   float(8) dim(8);              // pCapa, mientras en el grupo que se apunta no se pinta nada
dcl-s ptPrep   float(8);                     // puntos dibujados para preparar grupos, en esta pagina
dcl-s ptNo     int(20) dim(PT_NODOS);        // los que no se pueden: se dibujan como antes
dcl-s ptNoN    int(10);
dcl-s ptMal    float(8);                     // gastado en balde en esta pagina, en partes de los presupuestos
dcl-s ptDejo   ind;                          // hay texturas de grupos.rpgle hechas para grupos de aqui
dcl-s ptAnNodos int(10);                     // como estaba todo antes de empezar con el grupo de la pagina: si no se puede, asi se queda
dcl-s ptAnN    int(10);
dcl-s ptAnTex  int(10);
dcl-s ptAnMalas int(10);
dcl-s ptAnPrep float(8);
dcl-s ptAnGasto float(8);
dcl-s ptAnCapas int(10);
dcl-s ptRaiz   int(10);                      // lo que se pone en la pagina
dcl-s ptInv    float(8) dim(6);
dcl-s ptX0     int(10);
dcl-s ptX1     int(10);

dcl-proc ptVacia;                            // entre paginas
  ptLimpia();
  ptNoN = 0;
  ptGasto = 0;
  ptPrep = 0;
  ptMal = 0;
  ptDejo = *off;
  ptDentro = *off;
  ptAhora = 0;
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
    elseif pmTam(i) < 0;
      libera(pmQue(i));
    else;
      suaveSuelta(pmQue(i));
    endif;
  endfor;
  pmN = n;
end-proc;

// En un grupo de los de aqui, hay sitio para otra mascara, recorte o pieza de n bytes? Cuentan los que esperan y los de los niveles
// abiertos. Si no, un error, que solo ve ptGrupo: se renuncia a todo el
dcl-proc ptCabe;
  dcl-pi *n ind;
    n int(20) value;
  end-pi;
  dcl-s i int(10);
  dcl-s c int(10);
  dcl-s recortes int(10) inz(0);
  if not ptDentro;
    return *on;
  endif;
  c = pmN + 1;
  for i = 1 to pmN;
    n += %si(pmTam(i) = 0 : suaveBytes(pmQue(i)) : %abs(pmTam(i)));
    if pmTam(i) > 0;
      recortes += 1;
    endif;
  endfor;
  for i = 1 to nivel;
    if esMio(i);
      c += 1;
      recortes += 1;
      n += tamMio(i);
    endif;
    if suaveMio(i);
      c += 1;
      n += suaveBytes(pSuave(i));
    endif;
  endfor;
  ptPrep += aEnt64(ancho) * alto;
  // Los recortes y las texturas ya calculadas del grupo conviven hasta que se compone.
  // Con varios recortes vivos reservar la otra mitad para las capas de dibujo.
  if c <= PT_MASC and n + 4 * ptPuntos <= %si(recortes >= 2 : %div(PT_MBYTES : 2) : PT_MBYTES) and ptPrep <= PT_PREPARA;
    return *on;
  endif;
  falla('no caben las mascaras de un grupo');
  return *off;
end-proc;

// Se va a pintar una caja de w x h puntos en algo de un grupo de los de aqui. *off si ya es demasiado
dcl-proc ptTinta;
  dcl-pi *n ind;
    w float(8) value;
    h float(8) value;
  end-pi;
  ptPrep += %max(0 : w) * h / 3;             // rellenar cuesta menos que lo demas que se hace con cada punto
  if ptPrep <= PT_PREPARA * 1.5;             // lo que ya se ha empezado, un poco mas
    return *on;
  endif;
  falla('demasiado trabajo para un grupo');
  return *off;
end-proc;

// Y para otra capa, si hay n abiertas? Las de un grupo son mayores que la pagina
dcl-proc ptCabeCapa;
  dcl-pi *n ind;
    n int(10) value;
  end-pi;
  if not ptDentro or aEnt64(n - ptAnCapas + 1) * ancho * alto * 16 <= PT_CAPAS;
    return *on;
  endif;
  falla('no caben las capas de un grupo');
  return *off;
end-proc;

// Una mascara suave (tam = 0) o un recorte que se iba a soltar: si lo necesita alguna colocacion, se queda
dcl-proc ptGuarda;
  dcl-pi *n ind;
    p   pointer value;
    tam int(20) value;
  end-pi;
  dcl-s i int(10);
  if ptAhora = 0 or p = *null;
    return *off;
  endif;
  i = pnPrim(ptAhora);
  dow i > 0;
    if pkSua(i) = p or pkRec(i) = p;
      if pmN >= PT_MASC;                     // no llega: ptCabe las cuenta antes
        falla('no caben las mascaras de un grupo');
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
  elseif not ptPieza(0);                     // lo que se haya pintado va debajo
    return *off;
  endif;
  if not medidasForm(xo : %addr(caja) : %addr(mf) : %addr(m));
    return *off;
  endif;
  px = %sqrt(cuad(m(1) * pnEscX(ptAhora)) + cuad(m(2) * pnEscY(ptAhora))) * (caja(3) - caja(1));
  py = %sqrt(cuad(m(3) * pnEscX(ptAhora)) + cuad(m(4) * pnEscY(ptAhora))) * (caja(4) - caja(2));
  gr = dato(xo : '/Group');
  if not esNombre(dato(gr : '/S') : '/Transparency');
    k = 0;
    re = dato(xo : '/Resources');
    re = %si(re >= 0 : re : recursos);
    if dato(re : '/Pattern') >= 0;
      if usaFusion(re : 0) > UF_NO;          // una celda que se funde no puede ir en una hoja: que lo mire ptPinta
        k = -1;
      endif;
    endif;
    for i = 1 to nHoNo;
      if hoNo(i) = xo;
        k = -1;
      endif;
    endfor;
    if k = 0;
      i = nTex;
      k = texturaDe(xo : recursos : prof : ptLadoHoja(px) : ptLadoHoja(py) : %addr(caja) : %addr(mf) : *on : *off);
      for i = i + 1 to nTex;
        ptPrep += aEnt64(txAncho(i)) * txAlto(i);
      endfor;
    endif;
    if pError <> *null;
      return *off;
    elseif k <= 0;                           // no es de las que se guardan por piezas: lo que coloque, aqui mismo
      interpretaForm(xo : recursos : prof);
      return prEstado = PR_PUNTOS and pError = *null;
    endif;
    for i = k to k + txPartes(k) - 1;
      if not ptApunta(0 : ptBloquesDe(i) : txAncho(i) : txAlto(i) : %addr(caja) : %addr(m)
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

// Lo que un grupo pinta por su cuenta, entre colocacion y colocacion, va a una capa. Con Normal se junta; con otro modo, cada
// operador en la suya. Al acabar es una colocacion mas (ptPieza), que se funde punto a punto con las otras.
// Viene un operador que pinta: que haya capa. *off si no se puede
dcl-proc ptPinta;
  dcl-pi *n ind;
    cl       int(20) value;
    recursos int(20) value;
  end-pi;
  dcl-s re int(20);
  dcl-s letras ind;
  letras = cl = c_Tmayj or cl = c_TmayJmay or cl = c_comilla or cl = c_comillas;
  if letras and g(G_SUELTAS) = 0 and (g(G_RELL + C_ALFA) < 1 or g(G_TRAZ + C_ALFA) < 1 or pSuave(nivel) <> *null);
    return *off;                             // el objeto de texto se junta (objtexto.rpgle)
  endif;
  if ptFunde(G_RELL) or ptFunde(G_TRAZ);
    return *off;                             // la celda del patron ve lo que tiene debajo, y en la capa no esta
  elseif letras and g(G_TF) >= 1;            // y una letra Type3, igual
    if foTipo(%int(g(G_TF))) = FU_T3;
      re = dato(foPos(%int(g(G_TF))) - 2 : '/Resources');
      if usaFusion(%si(re >= 0 : re : recursos) : 0) > UF_NO;
        return *off;
      endif;
    endif;
  endif;
  if g(G_FUSION) <> 0;
    if letras;
      return *off;                           // son varias cosas, una encima de otra. Un relleno con su trazo es una (pintaJuntos)
    elseif not ptPieza(0);
      return *off;
    endif;
  endif;
  if pCapa = %addr(ptNada);
    pCapa = capaDeGrupo();
    if pCapa = *null;
      pCapa = %addr(ptNada);
      return *off;
    endif;
  endif;
  prEstado = PR_NADA;                        // mientras, como siempre
  return *on;
end-proc;

dcl-proc ptFunde;                            // el patron con que se rellena o se traza lleva modos de fusion?
  dcl-pi *n ind;
    base int(10) value;
  end-pi;
  if g(base + C_PAT) < 0;
    return *off;
  endif;
  return usaFusion(dato(aInt(g(base + C_PAT)) : '/Resources') : 0) > UF_NO;
end-proc;

dcl-proc ptPintado;                          // y ya ha pintado
  prEstado = PR_PUNTOS;
  if g(G_FUSION) <> 0;
    if not ptPieza(g(G_FUSION));
      prEstado = PR_NO;
    endif;
  endif;
end-proc;

dcl-proc ptPieza;                            // la capa, si se ha pintado algo, a una textura que se coloca con ese modo
  dcl-pi *n ind;
    modo float(8) value;
  end-pi;
  dcl-s tex pointer inz(*null);
  dcl-s n   int(20);
  dcl-s i   int(10);
  dcl-s k   int(10);
  dcl-s x0  int(10) inz(0);                  // lo tocado
  dcl-s y0  int(10) inz(0);
  dcl-s x1  int(10);
  dcl-s y1  int(10);
  dcl-s w   int(20);
  dcl-s nada ind;
  if pCapa = %addr(ptNada);
    return *on;
  endif;
  reCierra();
  franjasVuelca();
  x1 = ancho;
  y1 = alto;
  capaCaja(pCapa : x0 : y0 : x1 : y1);
  nada = x0 >= x1 or y0 >= y1;
  w = x1 - x0;
  n = aEnt64(ptBloques(%int(w))) * ptBloques(y1 - y0) * 256;
  if not nada and pnPiezas(ptAhora) < PT_PIEZAS and ptN < PT_COLOCA and pError = *null;
    if ptCabe(n);
      tex = reserva(n);
    endif;
  endif;
  if tex <> *null;
    for i = y0 to y1 - 1;
      ptGuardaFila(pCapa + (aEnt64(i) * ancho + x0) * 16 : tex : %int(w) : 0 : i - y0 : %int(w));
    endfor;
  endif;
  capaSuelta(pCapa);
  pCapa = %addr(ptNada);
  if tex = *null;
    return nada and pError = *null;
  endif;
  pnPiezas(ptAhora) += 1;
  pmN += 1;
  pmQue(pmN) = tex;
  pmDe(pmN) = ptAhora;
  pmTam(pmN) = -n;
  i = ptN + 1;
  for k = 1 to 6;
    pkInv(6 * i - 6 + k) = %si(k = 1 or k = 4 : 1 : 0);
  endfor;
  pkInv(6 * i - 1) = -x0;
  pkInv(6 * i) = -y0;
  pkCaja(4 * i - 3) = x0;
  pkCaja(4 * i - 2) = y0;
  pkCaja(4 * i - 1) = x1;
  pkCaja(4 * i) = y1;
  pkNodo(i) = 0;
  pkTex(i) = tex;
  pkW(i) = %int(w);
  pkH(i) = y1 - y0;
  pkModo(i) = %int(modo);
  pkAlfa(i) = 1;
  pkRec(i) = *null;
  pkSua(i) = *null;
  ptEngancha(i : x0 : y0 : x1 : y1 : w * (y1 - y0));
  return *on;
end-proc;

// Un punto de la colocacion i, en fusiones de las rapidas. Una mascara cuesta otro tanto
dcl-proc ptCuesta;
  dcl-pi *n float(8);
    i int(10) value;
  end-pi;
  dcl-s c float(8) inz(1);
  if pkRec(i) <> *null or pkSua(i) <> *null;
    c += 1;
  endif;
  if pkModo(i) > 2 and pkModo(i) <> 10;      // los que fundeFila no hace de varios en varios
    c += %si(pkModo(i) = 15 : 1 : 4);
  endif;
  return c;
end-proc;

// La colocacion i, detras de las del grupo que se apunta. Cae en esa caja de su lienzo, y ocupa esa area
dcl-proc ptEngancha;
  dcl-pi *n;
    i    int(10) value;
    x0   float(8) value;
    y0   float(8) value;
    x1   float(8) value;
    y1   float(8) value;
    area float(8) value;
  end-pi;
  dcl-s c float(8);
  dcl-s f float(8);
  dcl-s w float(8);                          // en pixeles de la pagina
  dcl-s h float(8);
  dcl-s l float(8);
  dcl-s p0 float(8);
  dcl-s p1 float(8);
  dcl-s n int(10);
  pkToca(4 * i - 3) = x0 - 0.01;
  pkToca(4 * i - 2) = y0 - 0.01;
  pkToca(4 * i - 1) = x1 + 0.01;
  pkToca(4 * i) = y1 + 0.01;
  c = ptCuesta(i);
  f = PT_CORTA;
  n = pkNodo(i);
  if pkTex(i) = *null and n > 0;
    c += pnCoste(n);
    f += ptTramo(n : PT_LOSA);
    pnHondo(ptAhora) = %int(%max(pnHondo(ptAhora) : pnHondo(n) + 1));
  endif;
  pnCoste(ptAhora) += area / ancho / alto * c;
  w = (x1 - x0) * pnEscX(ptAhora);
  h = (y1 - y0) * pnEscY(ptAhora);
  p0 = %max(pnPx(ptAhora) : 0.001) * %max(pnPy(ptAhora) : 0.001);
  l = %max(0.001 : %min(PT_LOSA : %max(pnPx(ptAhora) : pnPy(ptAhora))));
  p1 = %min(1 : (w * h + l * %max(w : h)) / p0);       // de los tramos de largo l, los que caen en ella
  p0 = %min(p1 : w * h / p0);                // y de los muy cortos
  pnFijo(ptAhora) += PT_MIRA + f * p0;
  pnLargo(ptAhora) += f * (p1 - p0) / l;
  ptN = i;
  pkSig(i) = 0;
  if pnPrim(ptAhora) = 0;
    pnPrim(ptAhora) = i;
  else;
    pkSig(pnUlt(ptAhora)) = i;
  endif;
  pnUlt(ptAhora) = i;
end-proc;

dcl-proc ptTramo;                            // lo que cuesta un tramo de recta de px pixeles por el grupo k, aparte de sus puntos
  dcl-pi *n float(8);
    k  int(10) value;
    px float(8) value;
  end-pi;
  return pnFijo(k) + pnLargo(k) * %min(px : %max(pnPx(k) : pnPy(k)));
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
  w = %max(w : ptMinimo);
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
  if tex = *null and nodo = 0;
    return *off;                             // no hay memoria
  endif;
  ptDeLienzo(pCaja : w : h : %addr(t));
  multiplica(%addr(t) : pM : %addr(t));
  if ptN >= PT_COLOCA;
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
  area = %min((x1 - x0) * (y1 - y0) : %abs(t(1) * t(4) - t(2) * t(3)) * w * h);
  pkNodo(i) = nodo;
  pkTex(i) = tex;
  pkW(i) = w;
  pkH(i) = h;
  pkModo(i) = %int(g(G_FUSION));
  pkAlfa(i) = alfa;
  czEntera();
  pkRec(i) = pRecorte(nivel);
  pkSua(i) = pSuave(nivel);
  ptEngancha(i : x0 : y0 : x1 : y1 : area);
  return pnHondo(ptAhora) < PT_HONDO;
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
  dcl-s prof0 ind;                           // no va dentro de otro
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
  i = ptBusca(xo : rec1 : px : py);
  if i > 0;
    return i;
  endif;
  if ptPrep > PT_PREPARA;
    falla('demasiado trabajo para un grupo');  // solo lo ve ptGrupo
    return 0;
  endif;
  if ptNodos >= PT_NODOS or not invierte(pMf : %addr(m));
    return 0;
  endif;
  prof0 = ptAhora = 0;
  k = ptNodos + 1;
  pnEstado(k) = reserva(512);
  if pnEstado(k) = *null;
    return 0;
  endif;
  copia(pnEstado(k) : %addr(g) : 512);
  ptNodos = k;
  pnXo(k) = xo;
  pnPiezas(k) = 0;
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
  pnFijo(k) = 0;
  pnLargo(k) = 0;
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
  pCapa = %addr(ptNada);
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
    if prEstado = PR_PUNTOS;
      vale = ptPieza(0);
    endif;
    desapila();
    vale = vale and prEstado = PR_PUNTOS and pError = *null;
  endif;
  if pCapa <> %addr(ptNada);
    capaSuelta(pCapa);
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
  if vale and not guarda and ptCaro(k) > PT_CARO and %max(px : py) * PT_POCOS <= PT_GRANDE;
    guarda = *on;                            // calcularlo cada vez que se lee cuesta mas que tenerlo con menos puntos
    w = cTechoEnt(%min(px * ptS : PT_GRANDE));
    h = cTechoEnt(%min(py * ptS : PT_GRANDE));
  endif;
  if vale and guarda;
    if not ptHaz(k : w : h);
      if pError <> *null;
        return 0;
      endif;
      vale = pnCoste(k) <= PT_CARO * 4 and pnHondo(k) < PT_HONDO - 1;      // no cabe mas: se calcula cada vez que se lee, si no es muy caro
    endif;
  endif;
  if not vale and prof0;
    return 0;                                // el de la pagina, si no puede ser entero punto a punto, mejor en la pagina
  elseif not vale;                           // lleva algo mas: se dibuja, y lo que repita dentro, desde sus texturas
    ptPrep += aEnt64(%min(lw : PT_MITAD)) * %min(lh : PT_MITAD) * 4;
    ptSinMascaras(k);
    pnPrim(k) = 0;
    pnHondo(k) = 0;
    pnCoste(k) = 1;
    guAn = guardando;
    guardando = *on;
    i = texturaDe(xo : recursos : prof : %int(%min(lw : PT_MITAD)) : %int(%min(lh : PT_MITAD)) : pCaja : pMf : *off : *off);
    guardando = guAn;
    if i = 0 or pError <> *null;
      return 0;
    endif;
    pnTex(k) = ptBloquesDe(i);
    if pnTex(k) = *null;
      return 0;
    endif;
    pnW(k) = txAncho(i);
    pnH(k) = txAlto(i);
  endif;
  pnListo(k) = *on;
  return k;
end-proc;

dcl-proc ptCaro;                             // fusiones por punto, con su parte de lo que cuesta cada tramo
  dcl-pi *n float(8);
    k int(10) value;
  end-pi;
  dcl-s px float(8);
  px = %max(1 : %min(PT_LOSA : pnPx(k)));
  return pnCoste(k) + ptTramo(k : px) / (px * ptS);
end-proc;

// Si el grupo xo ya esta, y sirve para px x py pixeles. rec1: los recursos que hereda, o -1 si lleva los suyos
dcl-proc ptBusca;
  dcl-pi *n int(10);
    xo   int(20) value;
    rec1 int(20) value;
    px   float(8) value;
    py   float(8) value;
  end-pi;
  dcl-s i int(10);
  for i = 1 to ptNodos;
    if pnXo(i) = xo and pnListo(i) and pnRec(i) = rec1 and pnTinta(i) = sinColor and ptSirve(pnPx(i) : px) and ptSirve(pnPy(i) : py);
      if mismoEstado(pnEstado(i));
        return i;
      endif;
    endif;
  endfor;
  return 0;
end-proc;

dcl-proc ptSirve;                            // lo hecho para hecho pixeles, vale para px?
  dcl-pi *n ind;
    hecho float(8) value;
    px    float(8) value;
  end-pi;
  dcl-s poco float(8);
  poco = ptMinimo / (2.0 * ptS);             // hasta aqui todo mide lo mismo (ptLadoDe)
  hecho = %max(hecho : poco);
  px = %max(px : poco);
  return hecho >= 0.9 * px and hecho <= 2.1 * px;
end-proc;

dcl-proc ptLadoDe;                           // del lienzo de un grupo de px pixeles
  dcl-pi *n int(10);
    px     float(8) value;
    guarda ind value;
  end-pi;
  dcl-s k float(8);
  px = %max(px : 0.001);
  if guarda;                                 // lo pequeno, con el doble de los puntos que se leen: casi no cuesta
    return cTechoEnt(%max(%max(ptMinimo : %min(PT_MITAD : px * ptS * 2)) : px * ptS));
  endif;
  k = cTecho(%max(%max(ptMinimo : %min(PT_MITAD : px * 4)) : px * 2) / px - 0.25);
  dow k > 1 and px * k > PT_MAX;
    k -= 1;
  enddo;
  return cTechoEnt(%min(PT_MAX : px * k));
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
  dcl-s c float(8);
  dcl-s escala float(8);
  dcl-s caben int(20);
  dcl-s tramo float(8);
  n = w;
  n = n * h;
  // Un nivel grande puede ahorrar varias fusiones por cada muestra de la pagina.
  // Dejar al menos un decimo del espacio libre para los grupos que vengan detras.
  caben = PT_TOTAL - ptPuntos;
  caben = %si(ptS = PT_FINO : %div(9 * caben : 10) : %div(caben : 3));
  // Si faltan pocos puntos para que quepa, aprovechar los disponibles en los dos ejes.
  // Sin la textura habria que fundir otro nivel en cada punto y bajar el muestreo de toda la pagina.
  // Una textura muy grande solo compensa si cabe a la densidad pedida.
  // Si no, el padre calcula las muestras directamente, sin otra reduccion.
  if n > caben and %max(w : h) > 8192;
    return *off;
  endif;
  if n > caben and ptS = PT_FINO;
    escala = %sqrt(caben / (1.0 * n));
    if escala * PT_FINO < PT_LADO;
      return *off;
    endif;
    w = %int(w * escala);
    h = %int(h * escala);
    if w < pnW(k) or h < pnH(k);
      return *off;
    endif;
    n = aEnt64(w) * h;
  endif;
  // Una textura muy grande con muchas copias pequenas cuesta mas de
  // recorrer que de pintar. Dejar que el padre cuente tambien sus tramos.
  tramo = ptTramo(k : PT_TIRA * pnPx(k) / w);
  if %max(w : h) > 8192 and tramo > PT_TIRA;
    return *off;
  endif;
  c = n * (pnCoste(k) + 0.2) + h * cTecho(w / (PT_TIRA + 0.0)) * tramo;
  if n > caben or c > %min(PT_TRABAJO / 8 : PT_TRABAJO - ptGasto);
    return *off;
  endif;
  ptGasto += c;
  pnTex(k) = reserva(aEnt64(ptBloques(w)) * ptBloques(h) * 256);
  if pnTex(k) = *null;
    return *off;
  endif;
  pnSuya(k) = *on;
  phW = w;
  phH = h;
  phQuien = k;
  lanzaObreros(%paddr(ptHacedor) : 0 : h : 32 : MAXREPARTO);
  ptHacedor(*null);
  esperaObreros();
  ptSinMascaras(k);
  pnHondo(k) = 0;
  pnCoste(k) = 1;
  pnW(k) = w;                                // desde ahora, lo suyo se mide en ellos
  pnH(k) = h;
  ptPuntos += n;
  return pError = *null;
end-proc;

// La textura i de grupos.rpgle, en bloques: por filas, leerla en diagonal cuesta diez veces mas. *null si no hay memoria
dcl-s pbTex  pointer;
dcl-s pbDe   int(10);
dcl-proc ptBloquesDe;
  dcl-pi *n pointer;
    i int(10) value;
  end-pi;
  if txBloq(i) = *null;
    pbTex = reserva(aEnt64(ptBloques(txAncho(i))) * ptBloques(txAlto(i)) * 256);
    pbDe = i;
    if pbTex <> *null;
      lanzaObreros(%paddr(ptBlocador) : 0 : txAlto(i) : 32 : %int(%min(%div(aEnt64(txAncho(i)) * txAlto(i) : 100000) + 1 : MAXREPARTO)));
      ptBlocador(*null);
      esperaObreros();
      txBloq(i) = pbTex;
    endif;
  endif;
  return txBloq(i);
end-proc;

dcl-proc ptBlocador;                         // hilo
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s f   int(10);
  dcl-s y   int(10);
  dcl-s x   int(10);
  dcl-s k   int(10);
  dcl-s w   int(10);
  dcl-s n   int(10);
  dcl-s esc float(4) inz(0.0000152590218966964);
  dcl-s o   float(4) dim(1024);
  dcl-s pT  pointer;
  dcl-s t   uns(5) dim(1) based(pT);
  w = txAncho(pbDe);
  dow *on;
    f = siguienteFila();
    if f < 0;
      leave;
    endif;
    for y = f to %min(f + rpGrano : rpFin) - 1;
      for x = 0 to w - 1 by 256;
        n = %int(%min(256 : w - x));
        pT = txMip((pbDe - 1) * NMIP + 1) + ((aEnt64(y) + 1) * (w + 2) + 1 + x) * 8;       // tiene borde
        for k = 1 to n * 4;
          o(k) = t(k) * esc;
        endfor;
        ptGuardaFila(%addr(o) : pbTex : w : x : y : n);
      endfor;
    endfor;
  enddo;
  return *null;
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
  du = pnW(phQuien) / (phW + 0.0);
  pB = reserva(aEnt64(pnHondo(phQuien) + 3) * PT_TIRA * 16);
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
      n = %int(%min(PT_TIRA : phW - x));
      for y = f to %min(f + rpGrano : rpFin) - 1;
        ptLinea(phQuien : x * du : (y + 0.5) * pnH(phQuien) / phH : du : 0 : n : pB : pB + PT_TIRA * 16);
        ptGuardaFila(pB : pnTex(phQuien) : phW : x : y : n);
      endfor;
      x += PT_TIRA;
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
  dcl-s pT  pointer;
  dcl-s t   float(8) dim(4) based(pT);
  dcl-s ux  float(8);                        // la caja de la recta
  dcl-s uz  float(8);
  dcl-s vx  float(8);
  dcl-s vz  float(8);
  dcl-s u1  float(8);
  dcl-s v1  float(8);
  dcl-s d1  float(8);
  dcl-s e1  float(8);
  llena(pD : 0 : aEnt64(n) * 16);
  ta = n;
  tz = 0;
  ux = %min(u : u + du * n);
  uz = %max(u : u + du * n);
  vx = %min(v : v + dv * n);
  vz = %max(v : v + dv * n);
  i = pnPrim(k);
  dow i > 0;
    pT = %addr(pkToca) + (i - 1) * 32;
    if ux > t(3) or uz < t(1) or vx > t(4) or vz < t(2);
      i = pkSig(i);
      iter;
    endif;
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
    ptLee(pkTex(i) : pkW(i) : pkH(i) : u1 : v1 : d1 : e1 : m : pS : pkAlfa(i));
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

// n puntos de una textura, los que caen mas cerca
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
  dcl-s t   uns(10) dim(1) based(tex);
  dcl-s u   int(20);
  dcl-s v   int(20);
  dcl-s du  int(20);
  dcl-s dv  int(20);
  dcl-s uu  uns(10);                         // la textura no pasa de 10240: 14 bits, y 18 de fraccion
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
  dcl-s bits int(10) inz(19);
  dcl-s unidad float(8) inz(524288.0);
  // Conservar el paso fino en texturas que caben en trece bits.
  if w > 8192 or h > 8192;
    bits = 18;
    unidad = 262144.0;
  endif;
  esc = alfa / 255;
  u = ptPaso(x : dx : w : n : unidad : du);
  v = ptPaso(y : dy : h : n : unidad : dv);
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
      a = %shr(uu + ku(k) : bits);
      b = %shr(vv + kv(k) : bits);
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
    a = %shr(u + du * i : bits);
    b = %shr(v + dv * i : bits);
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
  dcl-s hondos int(10);
  dcl-s cabe float(8);
  dcl-s tramos float(8);
  dcl-s fila0 int(10);
  dcl-s fila1 int(10);
  if ptDentro or enTextura or hoDentro or capaKo or apuntando or oculto > 0 or prEstado <> PR_NADA or (enTipo3 > 0 and sinColor)
     or (fondoPara = pCapa and pFondo <> *null) or ptPrep > PT_PREPARA or ptMal > PT_BALDE or ptNoN >= PT_NODOS;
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
  ptS = %si(area >= 65536 or area >= 0.75 * ancho * alto : PT_FINO : PT_LADO);
  cabe = (PT_TRABAJO - ptGasto) * PT_PARTE;
  dow ptS > PT_POCOS and area * ptS * ptS * 3 > cabe;
    ptS -= 1;
  enddo;
  ptMinimo = %si(ptS = PT_FINO : PT_MITAD : PT_MIN);
  if area * ptS * ptS > PT_TRABAJO - ptGasto;
    return *off;                             // ni con uno por punto: sin gastar en prepararlo
  endif;
  gcVuelca();
  colaVuelca();
  if ptBusca(xo : %si(re >= 0 : -1 : recursos) : px : py) = 0 and (ptPuntos > PT_TOTAL / 2 or ptN > PT_COLOCA / 2 or ptNodos > PT_NODOS / 2 or pmN > PT_MASC / 2);
    ptLimpia();
  endif;
  ptAnNodos = ptNodos;
  ptAnN = ptN;
  ptAnTex = nTex;
  ptAnMalas = nHoNo;
  ptAnPrep = ptPrep;
  ptAnGasto = ptGasto;
  ptAnCapas = nCaViva + nCaMas;
  hondos = fmDeMas;
  ptUmbrales();
  ptDentro = *on;
  ptAhora = 0;
  k = ptNodo(xo : recursos : prof : px : py : %addr(caja) : %addr(mf));
  ptDentro = *off;
  if fuPide or papelPide;
    return *on;                              // la pagina entera, otra vez
  elseif k = 0 or pError <> *null;
    pError = *null;                          // si no es solo de aqui, ya saldra al dibujarlo como antes
    fmDeMas = hondos;
    ptOlvida(xo);
    return *off;
  endif;
  y = area * (pnCoste(k) + 0.3) * %si(pnTex(k) = *null and ptPuntos > PT_TOTAL / 2 : 1.5 : 1);     // lo guardado ya no cabe en la cache
  tramos = 0;                                // de cada linea de puntos, los de todas las losas
  if pnTex(k) = *null;
    tramos = aEnt64(fila1 - fila0) * %div(ptX1 - ptX0 + PT_LOSA - 1 : PT_LOSA) * ptTramo(k : PT_LOSA);
  endif;
  cabe = (PT_TRABAJO - ptGasto) * PT_PARTE;
  // Preparar las texturas y leerlas con la misma densidad evita perder detalle entre rejillas.
  // Al fundir varios niveles que ocupan casi toda la pagina se puede aprovechar la mitad
  // de la reserva para los grupos siguientes. Se conserva el tope de trabajo de la pagina.
  if ptS = PT_FINO and pnTex(k) = *null and pnHondo(k) > 0;
    cabe = (cabe + PT_TRABAJO - ptGasto) / 2;
  endif;
  dow ptS > PT_POCOS and (y * ptS + tramos) * ptS > cabe;
    ptS -= 1;
  enddo;
  if (y * ptS + tramos) * ptS > PT_TRABAJO - ptGasto or (tramos > y * ptS and ptS < PT_LADO / 2);
    ptOlvida(xo);                            // muchisimas copias menudas, y con pocos puntos se quedaria en ruido
    return *off;
  endif;
  ptGasto += (y * ptS + tramos) * ptS;
  ptDejo = ptDejo or nTex > ptAnTex;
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

dcl-proc ptOlvida;                           // xo no se puede: que no se vuelva a mirar, y todo como estaba antes de empezar con el
  dcl-pi *n;
    xo int(20) value;
  end-pi;
  dcl-s puntos int(20);
  puntos = ptPuntos;
  dow ptNodos > ptAnNodos;
    ptFuera(ptNodos);
    ptNodos -= 1;
  enddo;
  // Los texeles que se han preparado en balde tambien cuentan. Medirlos
  // antes de ptLimpia, que puede soltar texturas utiles de otros grupos.
  ptMal += (puntos - ptPuntos) / PT_TOTAL;
  ptN = ptAnN;
  if ptDejo and txTotal > MAXTEXTOT / 4;     // las de otros grupos le quitan sitio al camino de antes
    ptLimpia();
    ptAnTex = 0;
    ptDejo = *off;
  endif;
  dow nTex > ptAnTex;
    texturaFuera();
  enddo;
  nHoNo = ptAnMalas;
  ptMal += (ptPrep - ptAnPrep) / PT_PREPARA + (ptGasto - ptAnGasto) / PT_TRABAJO;
  ptNoN += 1;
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
      ptLee(pnTex(ptRaiz) : pnW(ptRaiz) : pnH(ptRaiz) : u + du * a : v + dv * a : du : dv : z - a : pB + aEnt64(a) * 16 : 1);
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
