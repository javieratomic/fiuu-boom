**FREE
// Fiuu-Boom: contenido de la pagina, formularios, grupos, mascaras, patrones y anotaciones.
// Lo que no se sabe dibujar da error: nunca una pagina a medias.

dcl-s ptAncho  float(8);         // puntos, ya girada
dcl-s ptAlto   float(8);
dcl-s pImagen  pointer;
dcl-s matBase  float(8) dim(6);  // matriz con la que empieza el contenido (para los patrones)
dcl-s sinColor ind;              // patron sin color propio: se ignoran los cambios de color

// Un patron va con la matriz del contenido donde se elige (scn), que no siempre es donde se pinta: un formulario o una
// letra pueden heredarlo. El estado guarda, en g(G_RELL) y g(G_TRAZ), cual de estas es; 0, la que haya al pintar.
dcl-s pBases  pointer;           // 6 numeros cada una
dcl-s baN     int(10);
dcl-s baCap   int(10);

dcl-proc baseApunta;             // el numero de matBase; la apunta si no es de las ultimas
  dcl-pi *n int(10);
  end-pi;
  dcl-s i int(10);
  dcl-s p pointer;
  for i = baN downto %max(baN - 15 : 1);
    if compara(pBases + aEnt64(i - 1) * 48 : %addr(matBase) : 48) = 0;
      return i;
    endif;
  endfor;
  if baN >= baCap;
    p = *null;
    if baCap < 100000000;
      p = amplia(pBases : (aEnt64(baCap) * 2 + 64) * 48);
    endif;
    if p = *null;
      falla('no hay memoria para un patron');
      return 0;
    endif;
    pBases = p;
    baCap = baCap * 2 + 64;
  endif;
  copia(pBases + aEnt64(baN) * 48 : %addr(matBase) : 48);
  baN += 1;
  return baN;
end-proc;

// ------------------------------------------------------------------ contenido opcional
dcl-proc enLista;                // esta ese objeto en la lista?
  dcl-pi *n ind;
    lista int(20) value;
    pos   int(20) value;
  end-pi;
  dcl-s t int(20) dim(1) based(pDl);
  dcl-s i int(10);
  dcl-s v int(20);
  dcl-s cabe ind inz(*on);
  dcl-s antes int(20);
  if lista < 0 or pos < 0;
    return *off;
  endif;
  if dlMira(lista) = 0;              // la primera vez se apuntan todos: hay planos con miles de capas (dlPon, en pdf.rpgle)
    dlHueco();
    antes = dlVez;
    for i = 1 to 1000000;
      v = elemento(lista : i);
      if v < 0 or not cabe;
        leave;
      endif;
      cabe = dlPon(lista : v + 1 : 1);
    endfor;
    if dlVez = antes and dlPon(lista : 0 : %si(cabe : 2 : 3));     // si por el camino se vacia la tabla, no estan todos
      dlFiltro(%int(%bitand(lista : 4095)) + 1) = *on;
    endif;
  endif;
  if dlMira(lista) = 2;
    return t(3 * dlSitio(lista : pos + 1) + 1) <> 0;
  endif;
  v = 0;
  i = 1;
  dow i < 100000 and v >= 0 and v <> pos;
    v = elemento(lista : i);
    i += 1;
  enddo;
  return v = pos;
end-proc;

dcl-c MAXOC 20000;               // grupos y expresiones que se miran, como mucho, para decidir si algo se ve
dcl-s ocMirados int(10);

dcl-proc conView;            // esta /View entre las categorias?
  dcl-pi *n ind;
    lista int(20) value;
  end-pi;
  dcl-s i int(10);
  for i = 1 to 8;
    if esNombre(elemento(lista : i) : '/View');
      return *on;
    endif;
  endfor;
  return *off;
end-proc;

// Comparten /Intent la configuracion y la capa? Si no, la capa no cuenta y lo suyo se ve (8.11.2.1). Lo de fabrica, /View
dcl-proc mismoFin;
  dcl-pi *n ind;
    conf int(20) value;
    oc   int(20) value;
  end-pi;
  dcl-s a int(20);
  dcl-s b int(20);
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s v int(20);
  dcl-s w int(20);
  dcl-s k int(10);
  a = dato(conf : '/Intent');
  b = dato(oc : '/Intent');
  if a < 0 and b < 0;
    return *on;
  endif;
  for i = 1 to 8;
    v = %si(esLista(a) : elemento(a : i) : %si(i = 1 : a : -1));
    if v < 0 and i > 1;
      leave;
    endif;
    if esNombre(v : '/All');
      return *on;
    endif;
    for j = 1 to 8;
      w = %si(esLista(b) : elemento(b : j) : %si(j = 1 : b : -1));
      if w < 0 and j > 1;
        leave;
      endif;
      if v < 0 and w < 0;
        return *on;
      elseif v < 0 or w < 0;
        if esNombre(%max(v : w) : '/View');
          return *on;
        endif;
      else;
        k = pieza(pPdf : nPdf : w);              // w ya no vale: tkIni y tkFin dicen donde esta
        w = tkIni;
        if k = T_NOMBRE and tkFin - tkIni < 60 and mismoNombre(v : w : tkFin);
          return *on;
        endif;
      endif;
    endfor;
  endfor;
  return *off;
end-proc;

dcl-proc mismoNombre;            // el nombre de pos, igual byte a byte que el de [ini, fin)
  dcl-pi *n ind;
    pos int(20) value;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  if pieza(pPdf : nPdf : pos) <> T_NOMBRE or tkFin - tkIni <> fin - ini;
    return *off;
  endif;
  return compara(pPdf + tkIni : pPdf + ini : fin - ini) = 0;
end-proc;

dcl-s svOc int(20) dim(8192);      // lo ya decidido: sitio mas 1, y si se ve
dcl-s svVe ind dim(8192);

dcl-proc svSitio;                // donde esta en esas tablas, o donde se apunta: de los ocho que le tocan, el primero libre
  dcl-pi *n int(10);
    oc int(20) value;
  end-pi;
  dcl-s h int(10);
  dcl-s k int(10);
  dcl-s i int(10);
  h = %int(%bitand(%shr(%bitand(oc : 2147483647) * 2654435769 : 19) : 8191));
  for i = 0 to 7;
    k = %bitand(h + i : 8191) + 1;
    if svOc(k) = oc + 1 or svOc(k) = 0;
      return k;
    endif;
  endfor;
  return h + 1;
end-proc;

dcl-proc seVe;                   // se ve lo de esa capa, grupo de capas o expresion? No cambia en todo el documento
  dcl-pi *n ind;
    oc int(20) value;
  end-pi;
  dcl-s k     int(10);
  dcl-s antes ind;
  dcl-s ve    ind;
  if oc < 0;
    return *on;
  endif;
  k = svSitio(oc);
  if svOc(k) = oc + 1;
    return svVe(k);
  endif;
  antes = rehecho;
  ve = seVeDe(oc : 0);
  if rehecho = antes;            // si por el camino se rehace la tabla de objetos, no vale para luego
    k = svSitio(oc);             // el de antes puede ser ya de una de sus capas
    svVe(k) = ve;
    svOc(k) = oc + 1;
  endif;
  return ve;
end-proc;

// Una parte de una expresion o un grupo. Lo que se cita muchas veces se decide una, salvo que se haya cortado a medias
dcl-s ocCorte ind;
dcl-proc seVeDe;
  dcl-pi *n ind;
    oc   int(20) value;
    prof int(10) value;
  end-pi;
  dcl-s k     int(10);
  dcl-s antes ind;
  dcl-s ve    ind;
  if prof = 0;
    ocMirados = 0;
    ocCorte = *off;
  endif;
  if oc < 0;
    return *on;
  endif;
  k = svSitio(oc);
  if svOc(k) = oc + 1;
    return svVe(k);
  endif;
  ocMirados += 1;
  if prof > 100 or ocMirados > MAXOC;              // con ciclos, se llega a lo mismo por muchisimos caminos
    ocCorte = *on;
    return *on;
  endif;
  antes = rehecho;
  ve = seVeMira(oc : prof);
  if rehecho = antes and not ocCorte;
    k = svSitio(oc);
    svVe(k) = ve;
    svOc(k) = oc + 1;
  endif;
  return ve;
end-proc;

dcl-proc seVeMira;
  dcl-pi *n ind;
    oc   int(20) value;
    prof int(10) value;
  end-pi;
  dcl-s lista int(20);
  dcl-s v     int(20);
  dcl-s p     int(20);
  dcl-s i     int(10);
  dcl-s antes ind;
  dcl-s alguna ind inz(*off);
  dcl-s todas ind inz(*on);
  if esLista(oc);                // expresion /VE
    v = elemento(oc : 1);
    if esNombre(v : '/Not');
      return not seVeDe(elemento(oc : 2) : prof + 1);
    endif;
    pieza(pPdf : nPdf : oc);         // se anda por la lista: elemento() perderia el sitio al mirar lo de dentro
    dow saltaValor(oc) and ocMirados <= MAXOC;
      p = oc;
      if pieza(pPdf : nPdf : p) = T_CIERRAL;
        leave;
      endif;
      p = valor(oc);
      if p < 0;
        leave;
      endif;
      if seVeDe(p : prof + 1);
        alguna = *on;
      else;
        todas = *off;
      endif;
    enddo;
    if esNombre(v : '/And');
      return todas;
    endif;
    return alguna;
  endif;
  if esNombre(dato(oc : '/Type') : '/OCMD');
    if dato(oc : '/VE') >= 0;
      return seVeDe(dato(oc : '/VE') : prof + 1);
    endif;
    lista = dato(oc : '/OCGs');
    if lista < 0;
      return *on;
    endif;
    p = dato(oc : '/P');
    if not esLista(lista);
      alguna = seVeDe(lista : prof + 1);
      todas = alguna;
    else;
      i = 0;
      pieza(pPdf : nPdf : lista);
      dow *on;
        v = lista;
        if pieza(pPdf : nPdf : v) = T_CIERRAL;
          leave;
        endif;
        v = valor(lista);
        if v >= 0 and not esNulo(v);       // las que son null no cuentan
          i += 1;
          if seVeDe(v : prof + 1);
            alguna = *on;
          else;
            todas = *off;
          endif;
        endif;
        if not saltaValor(lista);
          leave;
        endif;
      enddo;
      if i = 0;
        return *on;
      endif;
    endif;
    if esNombre(p : '/AllOn');
      return todas;
    elseif esNombre(p : '/AnyOff');
      return not todas;
    elseif esNombre(p : '/AllOff');
      return not alguna;
    endif;
    return alguna;
  endif;
  i = svSitio(oc);
  if svOc(i) = oc + 1;           // una capa que ya se miro en otro grupo
    return svVe(i);
  endif;
  antes = rehecho;
  alguna = capaVe(oc);
  if rehecho = antes;
    svVe(i) = alguna;
    svOc(i) = oc + 1;
  endif;
  return alguna;
end-proc;

dcl-proc capaVe;                 // se ve esa capa, segun la configuracion del documento?
  dcl-pi *n ind;
    oc int(20) value;
  end-pi;
  dcl-s conf  int(20);
  dcl-s lista int(20);
  dcl-s v     int(20);
  dcl-s p     int(20);
  dcl-s i     int(10);
  conf = dato(dato(pRaiz : '/OCProperties') : '/D');
  if not mismoFin(conf : oc);
    return *on;
  endif;
  // /AS: al abrir para ver, manda el /ViewState de las capas que nombra
  lista = dato(conf : '/AS');
  if esLista(lista) and dato(oc : '/Usage') >= 0;
    pieza(pPdf : nPdf : lista);
    for i = 1 to 100;                    // sin elemento(), que con lo de dentro perderia el sitio
      p = lista;
      if pieza(pPdf : nPdf : p) = T_CIERRAL;
        leave;
      endif;
      v = valor(lista);
      if v < 0 or not saltaValor(lista);
        leave;
      endif;
      if esNombre(dato(v : '/Event') : '/View') and enLista(dato(v : '/OCGs') : oc);
        p = dato(dato(dato(oc : '/Usage') : '/View') : '/ViewState');
        if p >= 0 and conView(dato(v : '/Category'));
          return not esNombre(p : '/OFF');
        endif;
      endif;
    endfor;
  endif;
  if esNombre(dato(conf : '/BaseState') : '/OFF');
    return enLista(dato(conf : '/ON') : oc);
  endif;
  return not enLista(dato(conf : '/OFF') : oc);
end-proc;

// ------------------------------------------------------------------ estado
// Estado de partida, sin tocar la matriz ni el recorte rectangular
dcl-proc estadoInicial;
  dcl-s i int(10);
  for i = 11 to NE;
    g(i) = 0;
  endfor;
  g(G_GROSOR) = 1;
  g(G_INGLETE) = 10;
  g(G_TZ) = 1;
  g(G_RELL + C_ESP) = E_GRIS;
  g(G_TRAZ + C_ESP) = E_GRIS;
  g(G_RELL + C_PAT) = -1;
  g(G_TRAZ + C_PAT) = -1;
  g(G_RELL + C_ALFA) = 1;
  g(G_TRAZ + C_ALFA) = 1;
end-proc;

// Un nivel nuevo, limpio, para dibujar en otra capa
dcl-proc apilaLimpio;
  dcl-pi *n ind;
    conColor ind value;          // hereda el estado, salvo lo que se aplica al grupo entero
  end-pi;
  if not apila();
    return *off;
  endif;
  pRecorte(nivel) = *null;
  pSuave(nivel) = *null;
  if conColor;
    g(G_FUSION) = 0;
    g(G_RELL + C_ALFA) = 1;
    g(G_TRAZ + C_ALFA) = 1;
  else;
    estadoInicial();
    g(G_REC + 1) = 0;
    g(G_REC + 2) = 0;
    g(G_REC + 3) = ancho;
    g(G_REC + 4) = alto;
  endif;
  return *on;
end-proc;

dcl-proc modoFusion;
  dcl-pi *n int(10);
    pos int(20) value;
  end-pi;
  dcl-s i int(10);
  dcl-s v int(20);
  if esLista(pos);                 // el primero que se conozca
    for i = 1 to 100;
      v = elemento(pos : i);
      if v < 0 or esNombre(v : '/Normal') or esNombre(v : '/Compatible');
        return 0;
      endif;
      if not esLista(v) and modoFusion(v) > 0;
        return modoFusion(v);
      endif;
    endfor;
    return 0;
  endif;
  if esNombre(pos : '/Multiply');
    return 1;
  elseif esNombre(pos : '/Screen');
    return 2;
  elseif esNombre(pos : '/Overlay');
    return 3;
  elseif esNombre(pos : '/Darken');
    return 4;
  elseif esNombre(pos : '/Lighten');
    return 5;
  elseif esNombre(pos : '/ColorDodge');
    return 6;
  elseif esNombre(pos : '/ColorBurn');
    return 7;
  elseif esNombre(pos : '/HardLight');
    return 8;
  elseif esNombre(pos : '/SoftLight');
    return 9;
  elseif esNombre(pos : '/Difference');
    return 10;
  elseif esNombre(pos : '/Exclusion');
    return 11;
  elseif esNombre(pos : '/Hue');
    return 12;
  elseif esNombre(pos : '/Saturation');
    return 13;
  elseif esNombre(pos : '/Color');
    return 14;
  elseif esNombre(pos : '/Luminosity');
    return 15;
  endif;
  return 0;
end-proc;

// La mascara suave de un gs no se llega a usar si detras solo viene una imagen que trae la suya (la de la imagen
// sustituye a la del estado, ISO 32000-2, tabla 87) y el Q que deshace el estado: «/GS gs a b c d e f cm /Im Do Q»,
// que es como se escriben las imagenes con transparencia. Entonces no se calcula.
dcl-s gsSobra ind inz(*off);

dcl-proc gsMascaraSobra;
  dcl-pi *n ind;
    pBuf     pointer value;
    tam      int(20) value;
    pos      int(20) value;
    recursos int(20) value;
  end-pi;
  dcl-s b    uns(3) dim(1) based(pBuf);
  dcl-s t    int(10);
  dcl-s i    int(10);
  dcl-s n    int(10) inz(0);       // numeros sueltos
  dcl-s nomI int(20) inz(0);
  dcl-s nomF int(20) inz(0);
  dcl-s cl   int(20);
  dcl-s im   int(20) inz(-1);
  dow *on;
    t = pieza(pBuf : tam : pos);
    if t = T_NUMERO;
      n += 1;
      iter;
    elseif t = T_NOMBRE;
      if n <> 0 or nomF > 0 or im >= 0;
        return *off;
      endif;
      nomI = tkIni;
      nomF = tkFin;
      iter;
    elseif t <> T_PALABRA or tkFin - tkIni > 2;
      return *off;
    endif;
    cl = 0;
    for i = 1 to tkFin - tkIni;
      cl = cl * 256 + b(tkIni + i);
    endfor;
    if cl = c_cm and n = 6 and nomF = 0 and im < 0;
      n = 0;
    elseif cl = c_Dmayo and n = 0 and nomF > 0 and im < 0;
      im = recurso(recursos : '/XObject' : pBuf : nomI : nomF);
      if im < 0;
        return *off;
      elseif not esNombre(dato(im : '/Subtype') : '/Image');
        return *off;
      elseif imMascaraDe(im : '/SMask') < 0 and not (numero(dato(im : '/SMaskInData') : 0) >= 1 and esJpx(im));
        return *off;
      endif;
      nomF = 0;
    elseif cl = c_Qmay and n = 0 and nomF = 0 and im >= 0;
      return *on;
    else;
      return *off;
    endif;
  enddo;
  return *off;
end-proc;

dcl-proc aplicaGs;
  dcl-pi *n;
    gs       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s v int(20);
  dcl-s i int(10);
  dcl-s cla float(8) dim(SU_NUM);
  if gs < 0;
    return;                      // no esta en el PDF: no cambia nada
  endif;
  g(G_GROSOR) = numero(dato(gs : '/LW') : g(G_GROSOR));
  g(G_REMATE) = entre(numero(dato(gs : '/LC') : g(G_REMATE)) : 0 : 3);
  g(G_UNION) = numero(dato(gs : '/LJ') : g(G_UNION));
  g(G_INGLETE) = numero(dato(gs : '/ML') : g(G_INGLETE));
  v = dato(gs : '/D');
  if v >= 0;
    guionGs(elemento(v : 1) : numero(elemento(v : 2) : 0));
  endif;
  v = dato(gs : '/Font');
  if v >= 0 and elemento(v : 1) >= 0;
    g(G_TF) = fuenteDe(elemento(v : 1));
    g(G_TFS) = numero(elemento(v : 2) : g(G_TFS));
  endif;
  g(G_RELL + C_ALFA) = entre(numero(dato(gs : '/ca') : g(G_RELL + C_ALFA) / grAlfa) : 0 : 1) * grAlfa;
  g(G_TRAZ + C_ALFA) = entre(numero(dato(gs : '/CA') : g(G_TRAZ + C_ALFA) / grAlfa) : 0 : 1) * grAlfa;
  if dato(gs : '/AIS') >= 0;
    g(G_AIS) = %si(esVerdad(dato(gs : '/AIS') : *off) : 1 : 0);
  endif;
  if dato(gs : '/TK') >= 0;
    g(G_SUELTAS) = %si(esVerdad(dato(gs : '/TK') : *on) : 0 : 1);
  endif;
  if dato(gs : '/BM') >= 0;
    g(G_FUSION) = modoFusion(dato(gs : '/BM'));
  endif;
  v = dato(gs : '/SMask');
  if v >= 0 and pSuave(nivel) <> *null and prEstado <> PR_MIRA;
    suaveClave(v : recursos : %addr(cla));
    if suaveEsa(pSuave(nivel) - SU_CABE : %addr(cla) : prof);
      return;                    // es la que hay puesta
    endif;
  endif;
  if v >= 0;
    franjasVuelca();
    if suaveMio(nivel);
      sueltaMascara(pSuave(nivel) : 0);
      nMias -= 1;
    endif;
    pSuave(nivel) = *null;
    suaveMio(nivel) = *off;
    if not esNombre(v : '/None') and not gsSobra;
      mascaraSuave(v : recursos : prof);
    endif;
  endif;
end-proc;

// Luminosidad de n pixeles de una capa sobre un fondo de luminosidad lf
dcl-proc mascaraLuz;
  dcl-pi *n;
    pC pointer value;
    pM pointer value;
    n  int(10) value;
    lf float(4) value;
  end-pi;
  dcl-s c  float(4) dim(1) based(pC);
  dcl-s m  float(4) dim(1) based(pM);
  dcl-s i  int(20);
  dcl-s kr float(4) inz(0.3);
  dcl-s kg float(4) inz(0.59);
  dcl-s kb float(4) inz(0.11);
  for i = 0 to n - 1;
    m(i + 1) = c(4 * i + 1) * kr + c(4 * i + 2) * kg + c(4 * i + 3) * kb + (UNO - c(4 * i + 4)) * lf;
  endfor;
end-proc;

dcl-proc mascaraSuave;
  dcl-pi *n;
    sm       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s pM    pointer;
  dcl-s capa  pointer;
  dcl-s libre ind;
  dcl-s antes pointer;
  dcl-s koAnt ind;
  dcl-s ocAnt int(10);
  dcl-s scAnt ind;
  dcl-s form  int(20);
  dcl-s tr    int(20);
  dcl-s fondo float(8) dim(3);
  dcl-s comp  float(8) dim(MAXCOMP);
  dcl-s esp   int(20);
  dcl-s n     int(20);
  dcl-s i     int(20);
  dcl-s k     int(10);
  dcl-s luzM  ind;
  dcl-s hecha ind inz(*off);
  dcl-s caja  float(8) dim(4);
  dcl-s m     float(8) dim(6);
  dcl-s lf    float(4);          // luminosidad del fondo
  dcl-s vis   int(10) dim(4);    // parte que se ve
  dcl-s den   int(10) dim(4);    // y dentro de ella, la de la /BBox
  dcl-s era   int(10) dim(4);    // la que hay que limpiar, de la mascara anterior
  dcl-s motivo pointer;
  dcl-s pT    pointer;
  dcl-s t     float(8) dim(1) based(pT);
  dcl-s cla   float(8) dim(SU_NUM);
  dcl-s cortAnt int(20);
  dcl-s prAnt int(10);
  if prEstado = PR_MIRA;
    return;
  endif;
  perdona();                     // lo que deje la /Font del mismo gs no es cosa de la mascara
  capa = *null;
  form = dato(sm : '/G');
  luzM = esNombre(dato(sm : '/S') : '/Luminosity');
  n = ancho;
  n = n * alto;
  if nMias >= MAXMASC;
    cortes += 1;
    falla('~demasiadas mascaras anidadas');
    return;
  endif;
  if not apuntando;              // si es otra vez la misma, ya esta hecha
    suaveClave(sm : recursos : %addr(cla));
    pM = suaveBusca(%addr(cla) : prof);
    if pM <> *null;
      pSuave(nivel) = pM;
      suaveMio(nivel) = *on;
      nMias += 1;
      return;
    endif;
  endif;
  cortAnt = cortes;
  if fmMuyHondo(prof : fmPeso());
    return;
  endif;
  pM = suavePide(n * 4);
  copia(%addr(era) : %addr(suAntes) : 16);
  if pM = *null or fmNoCabe(prof);
    cortes += 1;
    suaveSuelta(pM);
    falla('~mascara suave no soportada');
    return;
  endif;
  if apuntando;                  // lo que se pinte con ella no se puede apuntar: da igual lo que valga
    pSuave(nivel) = pM;
    suaveMio(nivel) = *on;
    nMias += 1;
    return;
  endif;
  prAnt = prEstado;
  if prEstado = PR_PUNTOS;       // ella se dibuja como siempre
    prEstado = PR_NADA;
  endif;
  antes = pCapa;
  koAnt = capaKo;
  ocAnt = oculto;
  scAnt = sinColor;
  oculto = 0;
  sinColor = *off;               // aunque se ponga desde un patron o una letra sin color propio, la mascara lleva el suyo
  capaKo = *off;
  for k = 1 to 4;                // el recorte de este nivel solo puede encoger: fuera no se mira nunca
    vis(k) = %int(g(G_REC + k));
  endfor;
  if apilaLimpio(*off);
    for k = 1 to 4;
      g(G_REC + k) = vis(k);
    endfor;
    if luzM and dato(sm : '/BC') >= 0;
      esp = espacio(dato(dato(form : '/Group') : '/CS') : -1);       // en un grupo se funde: ahi no hay tintas que valgan
      if esp = E_NADA;
        esp = espacio(dato(dato(form : '/Group') : '/CS') : recursos);
      endif;
      k = numeros(dato(sm : '/BC') : %addr(comp) : MAXCOMP);
      if esp = E_NADA;
        esp = E_GRIS;
        if k = 3;
          esp = E_RGB;
        elseif k = 4;
          esp = E_CMYK;
        endif;
      endif;
      g(G_RELL + C_ESP) = esp;
      ponColor(G_RELL : %addr(comp) : k);
      if pError = *null;
        for k = 1 to 3;
          fondo(k) = g(G_RELL + k);
        endfor;
      endif;
      perdona();                 // mal escrito: el negro de fabrica
      g(G_RELL + C_ESP) = E_GRIS;
      ponEspacio(G_RELL : E_GRIS);
    endif;
    // si solo es un degradado se calcula sin capa
    if apila();
      if numeros(dato(form : '/BBox') : %addr(caja) : 4) = 4 and oculto = 0;
        if numeros(dato(form : '/Matrix') : %addr(m) : 6) = 6;
          multiplica(%addr(m) : %addr(g) : %addr(g));
        endif;
        recortaCaja(%addr(caja));
        hecha = mascaraSombra(form : recursos : pM : luzM : %addr(fondo));
      endif;
      desapila();
    endif;
    if not hecha and pError = *null;
      capa = capaDeGrupo();
      if capa <> *null;
        pCapa = capa;
        interpretaForm(form : recursos : prof + 1);
        pCapa = antes;
      endif;
    endif;
    desapila();
  endif;
  prEstado = prAnt;
  capaKo = koAnt;
  oculto = ocAnt;
  sinColor = scAnt;
  den(1) = vis(1);                 // fuera de la /BBox, la mascara vale lo mismo en todas partes
  den(2) = vis(2);
  den(3) = vis(3);
  den(4) = vis(4);
  if not hecha and apila();
    encogeForm(form);
    for k = 1 to 4;
      den(k) = %min(%int(g(G_REC + k)) : vis(%rem(k - 1 : 2) + 3));      // encoge() deja la caja vacia fuera del recorte
    endfor;
    desapila();
  endif;
  lf = 0;
  if luzM;
    lf = 0.3 * fondo(1) + 0.59 * fondo(2) + 0.11 * fondo(3);
  endif;
  suFon = lf;
  suLf = 0;
  pT = *null;
  pSuTab = *null;
  tr = dato(sm : '/TR');
  if tr >= 0 and not esNombre(tr : '/Identity') and pError = *null;
    pT = reserva((1 + MAXCOMP) * BYTESV);
    for i = 1 to TANDA;
      t(i) = (i - 1) / 1023.0;
    endfor;
    if fnEvalua(tr : pT : pT + BYTESV : MAXCOMP : 0) >= 1;
      pSuTab = pT;
      lf = entre(t(TANDA + %int(entre(lf : 0 : 1) * 1023 + 0.5) + 1) : 0 : 1);
    endif;
    perdona();                   // mal escrita: la mascara vale tal cual
  endif;
  copia(%addr(suAntes) : %addr(era) : 16);
  if hecha;                        // esa ya lo ha limpiado; y si ha fallado, no se sabe hasta donde
    llena(%addr(suAntes) : 0 : 16);
    if pError <> *null;
      suAntes(3) = ancho;
      suAntes(4) = alto;
    endif;
  endif;
  if suAntes(4) > 0 or (pError = *null and (capa <> *null or pSuTab <> *null or lf <> 0));
    suLf = lf;
    for k = 1 to 4;
      suVis(k) = vis(k);
      suDen(k) = den(k);
    endfor;
    cpDe = capa;
    if pError <> *null;            // se queda a cero
      suLf = 0;
      cpDe = *null;
      pSuTab = *null;
    endif;
    cpA = pM;
    cpLuz = luzM;
    libre = coLibre;
    coLibre = *on;                 // no toca la pagina
    motivo = pError;
    pError = *null;                // con un error los hilos no harian nada, y hay que limpiar
    if suAntes(4) > 0;             // y las filas que haya que limpiar
      obra(OB_SUAVE : %min(vis(2) : suAntes(2)) : %max(vis(4) : suAntes(4)) : %max(vis(3) - vis(1) : suAntes(3) - suAntes(1)) : 16);
    else;
      obra(OB_SUAVE : vis(2) : vis(4) : vis(3) - vis(1) : 16);
    endif;
    if motivo <> *null;
      pError = motivo;
    endif;
    coLibre = libre;
  endif;
  libera(pT);
  capaSuelta(capa);
  if hecha and suFon <> 0;         // la ha escrito entera; y si no, solo dentro de vis
    den(1) = 0;
    den(2) = 0;
    den(3) = ancho;
    den(4) = alto;
  endif;
  copia(pM - SU_CABE + 8 : %si(suLf <> 0 and not hecha : %addr(vis) : %addr(den)) : 16);
  if pError = *null;
    if cortes <> cortAnt;
      cla(SU_NUM) = suaveDonde(prof);
    endif;
    copia(pM - SU_CABE + SU_CLAVE : %addr(cla) : SU_NUM * 8);
  endif;
  pSuave(nivel) = pM;
  suaveMio(nivel) = *on;
  nMias += 1;
end-proc;

// ------------------------------------------------------------------ patrones y pintura

dcl-c MAXTESELAS 20000;
dcl-c MAXFORMA   2000;         // si hay que llevar su forma, hasta estas se dibujan una a una en su sitio
dcl-c FO_GASTO   30000000;     // y lo que se lee en la pagina para dibujarlas asi. Pasado eso, como las demas: se copia, con su forma
dcl-s foGasto float(8);
dcl-c MAXLOSAS   400000;       // si se pueden copiar unas de otras

// Los mosaicos que se estan dibujando: uno dentro de si mismo no pinta nada, y una cadena de ellos no puede ser muy larga
dcl-c MAXMOSAICO 12;
dcl-c MAXMODIRECTO 256;        // una sola celda sobre la pagina no necesita otra capa
dcl-s moPat int(20) dim(MAXMODIRECTO);
dcl-s moHay int(10);
dcl-s moCaja ind;              // el camino se rellena sin mas: si es una caja, el patron puede ir directo

// Dibuja en una capa nueva todas las teselas que toca el recorte. *null si no se puede.
dcl-proc mosaico;
  dcl-pi *n pointer;
    pat      int(20) value;
    base     int(10) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s capa  pointer;
  dcl-s antes pointer;
  dcl-s koAnt ind;
  dcl-s scAnt ind;
  dcl-s ari   float(8) dim(10) based(pAri);
  dcl-s m     float(8) dim(6);
  dcl-s inv   float(8) dim(6);
  dcl-s bAnt  float(8) dim(6);
  dcl-s caja  float(8) dim(4);
  dcl-s col   float(8) dim(3);
  dcl-s visto int(10) dim(4);
  dcl-s px1   float(8);
  dcl-s py1   float(8);
  dcl-s u0    float(8) inz(1e30);
  dcl-s u1    float(8) inz(-1e30);
  dcl-s v0    float(8) inz(1e30);
  dcl-s v1    float(8) inz(-1e30);
  dcl-s u     float(8);
  dcl-s v     float(8);
  dcl-s cx    float(8);
  dcl-s cy    float(8);
  dcl-s i     int(10);
  dcl-s j     int(10);
  dcl-s i0    int(10);
  dcl-s i1    int(10);
  dcl-s j0    int(10);
  dcl-s j1    int(10);
  dcl-s datos pointer;
  dcl-s tam   int(20);
  dcl-s gx    pointer;
  dcl-s gy    pointer;
  dcl-s gm    pointer;
  dcl-s gn    int(20);
  dcl-s gc    int(20);
  dcl-s chica ind;
  dcl-s directo ind;
  dcl-s limpio ind;
  dcl-s fonP  pointer;
  dcl-s fon   pointer;
  dcl-s propio ind inz(*off);
  dcl-s suAnt ind;
  dcl-s foAnt pointer;
  dcl-s forma pointer inz(*null);
  dcl-s conForma ind;
  dcl-s unaAuna ind;
  dcl-s mezcla ind;
  dcl-s cuantas float(8);
  for i = 1 to moHay;
    if moPat(i) = pat;
      cortes += 1;
      return *null;
    endif;
  endfor;
  m(1) = 1;
  m(4) = 1;
  matrizPatron(pat : %addr(m));
  multiplica(%addr(m) : %addr(matBase) : %addr(m));
  if numeros(dato(pat : '/BBox') : %addr(caja) : 4) = 4 and (dato(pat : '/XStep') < 0 or dato(pat : '/YStep') < 0);
    return *null;                  // sin paso no hay mosaico
  endif;
  px1 = %abs(numero(dato(pat : '/XStep') : 0));
  py1 = %abs(numero(dato(pat : '/YStep') : 0));
  if numeros(dato(pat : '/BBox') : %addr(caja) : 4) <> 4 or not (px1 > 0) or not (py1 > 0);
    falla('~patron mal escrito');
    return *null;
  endif;
  if not invierte(%addr(m) : %addr(inv));
    return *null;                  // aplastado: no se ve
  endif;
  if fmNoCabe(prof) or moHay >= MAXMOSAICO;
    cortes += 1;
    falla('~patron de mosaico no soportado');
    return *null;
  endif;
  for i = 0 to 3;
    cx = g(G_REC + 1);
    cy = g(G_REC + 2);
    if i = 1 or i = 3;
      cx = g(G_REC + 3);
    endif;
    if i > 1;
      cy = g(G_REC + 4);
    endif;
    u = inv(1) * cx + inv(3) * cy + inv(5);
    v = inv(2) * cx + inv(4) * cy + inv(6);
    u0 = %min(u0 : u);
    u1 = %max(u1 : u);
    v0 = %min(v0 : v);
    v1 = %max(v1 : v);
  endfor;
  u0 = cTecho((u0 - %max(caja(1) : caja(3))) / px1);
  u1 = cSuelo((u1 - %min(caja(1) : caja(3))) / px1);
  v0 = cTecho((v0 - %max(caja(2) : caja(4))) / py1);
  v1 = cSuelo((v1 - %min(caja(2) : caja(4))) / py1);
  conForma = u1 >= u0 and v1 >= v0 and patronForma(pat : recursos);
  if dato(pat : '/Resources') >= 0;
    recursos = dato(pat : '/Resources');
  endif;
  mezcla = usaFusion(recursos : 0) > UF_NO;
  unaAuna = conForma and (u1 - u0 + 1) * (v1 - v0 + 1) <= MAXFORMA and foGasto <= FO_GASTO;
  if unaAuna;
    libera(leeOperadores(pat : tam));
    foGasto += (u1 - u0 + 1) * (v1 - v0 + 1) * (tam + 100) * peso(pat : recursos : 0);
    unaAuna = foGasto <= FO_GASTO;
  endif;
  chica = u1 >= u0 and v1 >= v0 and not unaAuna;
  if chica;
    cuantas = (u1 - u0 + 1) * (v1 - v0 + 1);
    chica = esCeldilla(%addr(m) : px1 : py1 : %addr(caja) : cuantas);
    // Si hay fusion, la misma celda puede dar un color distinto en cada
    // sitio. Usar el fondo real de cada tesela si cabe el trabajo.
    if chica and mezcla and cuantas <= MAXTESELAS and foGasto <= FO_GASTO;
      libera(leeOperadores(pat : tam));
      foGasto += cuantas * (tam + 100) * peso(pat : recursos : 0);
      chica = foGasto > FO_GASTO;
    endif;
  endif;
  if chica;
    u0 = 0;                        // las teselas se cuentan de otra manera
    u1 = 0;
    v0 = 0;
    v1 = 0;
  endif;
  if not ((u1 - u0 + 1) * (v1 - v0 + 1) <= MAXLOSAS) or not (%abs(u0) <= 1e8 and %abs(v0) <= 1e8)
     or not (%abs(u1) <= 1e9 and %abs(v1) <= 1e9);
    falla('~patron con demasiadas teselas: todavia no soportado');
    return *null;
  endif;
  for i = 1 to 4;
    visto(i) = %int(g(G_REC + i));
  endfor;
  i0 = %int(u0);
  i1 = %int(u1);
  j0 = %int(v0);
  j1 = %int(v1);
  // Las teselas grandes, dentro de una caja que se rellena sin mas, van directas a la capa de ahora con esa caja de recorte. Si hay varias
  // tienen que ser de las que losas() no guarda: las otras se dibujan una vez y se copian
  directo = moCaja and not chica and pCapa <> *null
            and %abs(m(1) * m(4) - m(2) * m(3)) * %abs((caja(3) - caja(1)) * (caja(4) - caja(2))) >= %si(i0 = i1 and j0 = j1 : LS_GRANDE : LS_COPIA);
  if directo;
    aristasRelleno();
    directo = esCaja() and (ariX1 - ariX0) * (ariY1 - ariY0) >= LS_GRANDE;
  endif;
  moCaja = *off;
  if directo;
    if not apila();
      return *null;
    endif;
    // a pixeles enteros, como PDFium: con los bordes a medias, cada cosa del patron dejaria ver por ellos lo que tapa
    encoge(cSuelo(alPixel(entre(%min(ari(1) : ari(6)) : 0 : ancho))) : cSuelo(alPixel(entre(ari(2) : 0 : alto)))
           : cTecho(alPixel(entre(%max(ari(1) : ari(6)) : 0 : ancho))) : cTecho(alPixel(entre(ari(4) : 0 : alto))));
    for i = 1 to 4;
      visto(i) = %int(g(G_REC + i));
    endfor;
    capa = pCapa;
  else;
    capa = capaDeGrupo();
  endif;
  datos = leeOperadores(pat : tam);
  if capa = *null or datos = *null;
    if directo;
      desapila();
    else;
      capaSuelta(capa);
    endif;
    libera(datos);
    return *null;
  endif;
  // el contenido del patron usa su propio camino, su capa y su matriz de partida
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
  antes = pCapa;
  koAnt = capaKo;
  suAnt = capaSuma;
  foAnt = pForma;
  scAnt = sinColor;
  copia(%addr(bAnt) : %addr(matBase) : 48);
  copia(%addr(col) : %addr(g) + base * 8 : 24);
  franjasVuelca();               // lo que espera, antes de cambiar de capa y de medidas
  if not directo;
    colaVuelca();
  endif;
  fonP = fondoPara;
  fon = pFondo;
  if not directo and not chica and mezcla;   // la celda es un grupo no aislado
    fondoDentro(capa : propio);
  endif;
  if conForma;
    forma = formaNueva();
  endif;
  pCapa = capa;
  capaKo = conForma;
  capaSuma = conForma;
  pForma = forma;
  sinColor = *off;
  moHay += 1;
  moPat(moHay) = pat;
  if directo;
    limpio = apila();
    if limpio;
      estadoInicial();
    endif;
  else;
    limpio = apilaLimpio(*off);
  endif;
  if limpio;
    lsDirecto = directo or unaAuna;
    if numero(dato(pat : '/PaintType') : 1) = 2;
      for i = 1 to 3;
        g(G_RELL + i) = col(i);
        g(G_TRAZ + i) = col(i);
      endfor;
      sinColor = *on;
    endif;
    if chica;
      celdilla(pat : %addr(m) : %addr(inv) : %addr(caja) : px1 : py1 : %addr(visto) : datos : tam : recursos : prof + 1);
    else;
      losas(pat : %addr(m) : %addr(caja) : px1 : py1 : %addr(visto) : i0 : i1 : j0 : j1 : datos : tam : recursos : prof + 1);
    endif;
    desapila();
  endif;
  lsDirecto = *off;
  moHay -= 1;
  if propio;
    libera(pFondo);
  endif;
  fondoPara = fonP;
  pFondo = fon;
  libera(datos);
  libera(pCx);
  libera(pCy);
  libera(pCm);
  pCx = gx;
  pCy = gy;
  pCm = gm;
  nCam = gn;
  capCam = gc;
  pCapa = antes;
  capaKo = koAnt;
  capaSuma = suAnt;
  pForma = foAnt;
  sinColor = scAnt;
  copia(%addr(matBase) : %addr(bAnt) : 48);
  if directo;                      // ya esta pintado
    desapila();
    return *null;
  endif;
  pFuForma = forma;
  return capa;
end-proc;

// Elige con que se pinta: color, patron de mosaico o sombreado
dcl-proc ponFuente;
  dcl-pi *n ind;
    base     int(10) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s bAn float(8) dim(6);
  dcl-s i   int(10);
  dcl-s hay ind;
  i = %int(g(base));
  if g(base + C_PAT) < 0 or i < 1 or i > baN;
    return eligeFuente(base : recursos : prof);
  endif;
  copia(%addr(bAn) : %addr(matBase) : 48);
  copia(%addr(matBase) : pBases + aEnt64(i - 1) * 48 : 48);
  hay = eligeFuente(base : recursos : prof);
  copia(%addr(matBase) : %addr(bAn) : 48);
  return hay;
end-proc;

dcl-proc eligeFuente;
  dcl-pi *n ind;
    base     int(10) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s pat  int(20);
  dcl-s capa pointer inz(*null);
  dcl-s m    float(8) dim(6);
  dcl-s directo ind;
  dcl-s zona float(8);
  dcl-s gs int(20);
  dcl-s modo int(10);
  directo = teDirecto;           // lo que se dibuje dentro decide por su cuenta
  zona = teZona;
  teDirecto = *off;
  teZona = 0;
  pFuCapa = *null;
  pFuForma = *null;
  pat = g(base + C_PAT);
  if pat >= 0 and apuntando;
    noApto = *on;                // letras con un patron, dentro de otro
    return *off;
  endif;
  if pat >= 0;
    if numero(dato(pat : '/PatternType') : 0) = 2;
      m(1) = 1;
      m(4) = 1;
      numeros(dato(pat : '/Matrix') : %addr(m) : 6);
      multiplica(%addr(m) : %addr(matBase) : %addr(m));
      if not sombraPrepara(dato(pat : '/Shading') : %addr(m) : *on : recursos);
        return *off;
      endif;
      fuente = F_SOMBRA;
      if shTipo >= 4;
        fuente = F_CAPA;
      elseif sombraLisa();
        fuente = F_LISO;
        copiaColor(pTabla : %addr(m));
        fuR = m(1);
        fuG = m(2);
        fuB = m(3);
      endif;
      gs = dato(pat : '/ExtGState');
      if gs >= 0;
        modo = modoFusion(dato(gs : '/BM'));
        if modo <> 0 and not fundeSombra(modo);
          return *off;
        endif;
        fuAlfa = g(base + C_ALFA) * entre(numero(dato(gs : '/ca') : 1) : 0 : 1);
        return *on;
      endif;
    else;
      if directo;
        if teselasDirectas(pat : zona);
          fuente = F_TESELAS;
          fuAlfa = g(base + C_ALFA);
          return *on;
        endif;
      elseif not patronForma(pat : recursos);
        capa = teselas(pat : zona);
      endif;
      if capa = *null and pError = *null;
        capa = mosaico(pat : base : recursos : prof);
      endif;
      if capa = *null;
        return *off;
      endif;
      pFuCapa = capa;
      fuente = F_CAPA;
    endif;
  else;
    fuente = F_LISO;
    if g(base + C_ESP) = E_PATRON;
      return *off;               // espacio de patron sin patron elegido: no pinta
    endif;
    fuR = g(base + 1);
    fuG = g(base + 2);
    fuB = g(base + 3);
  endif;
  fuAlfa = g(base + C_ALFA);
  return *on;
end-proc;

// El sombreado se funde con el fondo en un grupo no aislado. Al pintar
// el camino se aplican despues su cobertura y el estado grafico exterior.
dcl-proc fundeSombra;
  dcl-pi *n ind;
    modo int(10) value;
  end-pi;
  dcl-s capa pointer;
  dcl-s antes pointer;
  dcl-s fonP pointer;
  dcl-s fon pointer;
  dcl-s propio ind inz(*off);
  dcl-s koAnt ind;
  dcl-s suAnt ind;
  dcl-s foAnt pointer;
  if not apilaLimpio(*on);
    return *off;
  endif;
  capa = capaDeGrupo();
  if capa = *null;
    desapila();
    return *off;
  endif;
  colaVuelca();
  g(G_FUSION) = modo;
  papelMira(c_sh);
  antes = pCapa;
  koAnt = capaKo;
  suAnt = capaSuma;
  foAnt = pForma;
  fonP = fondoPara;
  fon = pFondo;
  fondoDentro(capa : propio);
  pCapa = capa;
  capaKo = *off;
  capaSuma = *off;
  pForma = *null;
  fuAlfa = 1;
  if pError = *null;
    pintaTodo();
  endif;
  if propio;
    libera(pFondo);
  endif;
  fondoPara = fonP;
  pFondo = fon;
  pCapa = antes;
  capaKo = koAnt;
  capaSuma = suAnt;
  pForma = foAnt;
  desapila();
  quitaFuente();
  fuente = F_CAPA;
  pFuCapa = capa;
  return pError = *null;
end-proc;

dcl-proc quitaFuente;
  sueltaCapa(pFuCapa);
  pFuCapa = *null;
  libera(pFuForma);
  pFuForma = *null;
end-proc;

// Hay que llevar aparte la forma de este patron de mosaico?
dcl-proc patronForma;
  dcl-pi *n ind;
    pat      int(20) value;
    recursos int(20) value;
  end-pi;
  if not capaKo;
    return *off;
  endif;
  return usaOpacidad(%si(dato(pat : '/Resources') >= 0 : dato(pat : '/Resources') : recursos));
end-proc;

dcl-proc formaNueva;
  dcl-pi *n pointer;
  end-pi;
  dcl-s p pointer;
  p = reservaCeros(aEnt64(ancho) * alto : 4);
  if p = *null;
    falla('no hay memoria para la forma de un grupo');
  endif;
  return p;
end-proc;

// Lo que ve debajo un grupo no aislado que va a la capa de ahora: lo que hay en ella o, si es knockout, solo lo que habia al
// empezarla. Lo deja puesto para su capa; propio: hay que liberar pFondo
dcl-proc fondoDentro;
  dcl-pi *n;
    capa   pointer value;
    propio ind;
  end-pi;
  if not capaKo or capaSuma;
    pFondo = fondoDeGrupo(propio);
    fondoPara = capa;
  elseif fondoPara = pCapa;
    fondoPara = capa;
  endif;
end-proc;

// Un relleno con un patron de mosaico, o con una malla, solo necesita la parte del patron que cae en su camino: deja el
// recorte rectangular en eso, y el que habia en pRe
dcl-proc limitaPatron;
  dcl-pi *n;
    base int(10) value;
    pRe  pointer value;
    mas  float(8) value;         // lo que se sale del camino: medio trazo
  end-pi;
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  dcl-s i  int(20);
  dcl-s x  float(8);
  dcl-s y  float(8);
  dcl-s x0 float(8) inz(1e30);
  dcl-s x1 float(8) inz(-1e30);
  dcl-s y0 float(8) inz(1e30);
  dcl-s y1 float(8) inz(-1e30);
  copia(pRe : %addr(g) + G_REC * 8 : 32);
  teZona = (g(G_REC + 3) - g(G_REC + 1)) * (g(G_REC + 4) - g(G_REC + 2));
  if g(base + C_PAT) < 0;
    return;
  endif;
  if numero(dato(aInt(g(base + C_PAT)) : '/PatternType') : 0) <> 1;      // de los sombreados, solo las mallas
    x = numero(dato(dato(aInt(g(base + C_PAT)) : '/Shading') : '/ShadingType') : 0);
    if x < 4 or x = 5;
      return;
    endif;
  endif;
  for i = 1 to nCam;
    x = entre(cx(i) * g(1) + cy(i) * g(3) + g(5) : -1e9 : 1e9);      // como arista()
    y = entre(cx(i) * g(2) + cy(i) * g(4) + g(6) : -1e9 : 1e9);
    x0 = %min(x0 : x);
    x1 = %max(x1 : x);
    y0 = %min(y0 : y);
    y1 = %max(y1 : y);
  endfor;
  mas = %si(mas < 1e15 : %max(mas : 0.0) : 1e15);   // un grosor 0 por una matriz infinita es un NaN, y /LW puede ser negativo
  // con dos pixeles de mas, por los redondeos
  encoge(%max(cSuelo(x0 - mas) - 2 : 0) : %max(cSuelo(y0 - mas) - 2 : 0) : cTecho(x1 + mas) + 2 : cTecho(y1 + mas) + 2);
end-proc;

// Un relleno que cubre la pagina con un mosaico del que solo se ve una tesela: su contenido se dibuja directamente, como el
// de un formulario, y le valen los mismos atajos. *off si no es el caso, y no ha cambiado nada
dcl-proc patronSolo;
  dcl-pi *n ind;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s pat   int(20);
  dcl-s m     float(8) dim(6);
  dcl-s inv   float(8) dim(6);
  dcl-s bAnt  float(8) dim(6);
  dcl-s caja  float(8) dim(4);
  dcl-s x     float(8) dim(4);
  dcl-s y     float(8) dim(4);
  dcl-s cam   pointer dim(3);
  dcl-s num   int(20) dim(2);
  dcl-s cx    float(8) dim(1) based(pCx);
  dcl-s cy    float(8) dim(1) based(pCy);
  dcl-s cm    uns(3) dim(1) based(pCm);
  dcl-s datos pointer;
  dcl-s tam   int(20);
  dcl-s i     int(10);
  dcl-s px1   float(8);
  dcl-s py1   float(8);
  dcl-s u     float(8);
  dcl-s v     float(8);
  dcl-s u0    float(8) inz(1e30);
  dcl-s u1    float(8) inz(-1e30);
  dcl-s v0    float(8) inz(1e30);
  dcl-s v1    float(8) inz(-1e30);
  if g(G_RELL + C_PAT) < 0 or nCam < 4 or nCam > 5 or g(G_RELL + C_ALFA) <> 1 or g(G_FUSION) <> 0 or capaKo or sinColor
     or pRecorte(nivel) <> *null or pSuave(nivel) <> *null or moHay >= MAXMODIRECTO or fmNoCabe(prof)
     or g(G_REC + 1) > 0 or g(G_REC + 2) > 0 or g(G_REC + 3) < ancho or g(G_REC + 4) < alto;
    return *off;
  endif;
  pat = g(G_RELL + C_PAT);
  if numero(dato(pat : '/PatternType') : 0) <> 1 or numero(dato(pat : '/PaintType') : 1) <> 1;
    return *off;
  endif;
  for i = 1 to moHay;
    if moPat(i) = pat;
      cortes += 1;
      return *off;
    endif;
  endfor;
  for i = 1 to 4;
    if (cm(i) = 1) <> (i = 1) or cm(i) > 2;
      return *off;
    endif;
    x(i) = cx(i) * g(1) + cy(i) * g(3) + g(5);
    y(i) = cx(i) * g(2) + cy(i) * g(4) + g(6);
  endfor;
  if nCam = 5;
    if cm(5) <> 3 and (cm(5) <> 2 or cx(5) <> cx(1) or cy(5) <> cy(1));
      return *off;
    endif;
  endif;
  if not cuatroTapan(%addr(x) : %addr(y));
    return *off;
  endif;
  m(1) = 1;
  m(4) = 1;
  matrizPatron(pat : %addr(m));
  i = %int(g(G_RELL));
  if i >= 1 and i <= baN;
    multiplica(%addr(m) : pBases + aEnt64(i - 1) * 48 : %addr(m));
  else;
    multiplica(%addr(m) : %addr(matBase) : %addr(m));
  endif;
  px1 = %abs(numero(dato(pat : '/XStep') : 0));
  py1 = %abs(numero(dato(pat : '/YStep') : 0));
  if numeros(dato(pat : '/BBox') : %addr(caja) : 4) <> 4 or not (px1 > 0) or not (py1 > 0)
     or not invierte(%addr(m) : %addr(inv));
    return *off;
  endif;
  for i = 0 to 3;                      // la pagina, en el espacio del patron, con un pixel de sobra por dentro
    u = %si(%rem(i : 2) = 1 : ancho - 0.01 : 0.01);
    v = %si(i > 1 : alto - 0.01 : 0.01);
    x(i + 1) = inv(1) * u + inv(3) * v + inv(5);
    y(i + 1) = inv(2) * u + inv(4) * v + inv(6);
    u0 = %min(u0 : x(i + 1));
    u1 = %max(u1 : x(i + 1));
    v0 = %min(v0 : y(i + 1));
    v1 = %max(v1 : y(i + 1));
  endfor;
  u0 = cTecho((u0 - %max(caja(1) : caja(3))) / px1);
  u1 = cSuelo((u1 - %min(caja(1) : caja(3))) / px1);
  v0 = cTecho((v0 - %max(caja(2) : caja(4))) / py1);
  v1 = cSuelo((v1 - %min(caja(2) : caja(4))) / py1);
  if u0 <> u1 or v0 <> v1 or not (%abs(u0) < 1e8 and %abs(v0) < 1e8);
    return *off;
  endif;
  if fmMuyHondo(prof : 1);
    return *on;
  endif;
  datos = leeOperadores(pat : tam);
  if datos = *null;
    return *on;
  endif;
  if dato(pat : '/Resources') >= 0;
    recursos = dato(pat : '/Resources');
  endif;
  cam(1) = pCx;                        // el contenido usa su propio camino
  cam(2) = pCy;
  cam(3) = pCm;
  num(1) = nCam;
  num(2) = capCam;
  pCx = *null;
  pCy = *null;
  pCm = *null;
  nCam = 0;
  capCam = 0;
  copia(%addr(bAnt) : %addr(matBase) : 48);
  moHay += 1;
  moPat(moHay) = pat;
  if apilaLimpio(*off);
    m(5) = m(5) + u0 * px1 * m(1) + v0 * py1 * m(3);
    m(6) = m(6) + u0 * px1 * m(2) + v0 * py1 * m(4);
    copia(%addr(g) : %addr(m) : 48);
    copia(%addr(matBase) : %addr(m) : 48);
    reCelda = *on;
    recortaCaja(%addr(caja));
    reCelda = *off;
    contenido(datos : tam : recursos : prof + 1);
    desapila();
  endif;
  moHay -= 1;
  copia(%addr(matBase) : %addr(bAnt) : 48);
  libera(datos);
  libera(pCx);
  libera(pCy);
  libera(pCm);
  pCx = cam(1);
  pCy = cam(2);
  pCm = cam(3);
  nCam = num(1);
  capCam = num(2);
  return *on;
end-proc;

dcl-proc pintaCamino;
  dcl-pi *n;
    rellena  int(10) value;      // 0 no, 1 no nula, 2 par-impar, 3 no nula y es de letras: sin rayas de un pixel
    traza    ind value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s rec4 float(8) dim(4);
  dcl-s hay  ind;
  dcl-s par  ind;
  if oculto > 0 or nCam = 0;
    return;
  endif;
  if apuntando;
    apuntaCamino(rellena : traza);
    return;
  endif;
  if reEstado > 0;
    if rePinta(rellena : traza);
      return;
    endif;
  endif;
  if traza and rellena = 0;
    if franjaGuarda();             // se pinta luego, con las que vengan
      return;
    endif;
  endif;
  franjasVuelca();
  if rellena > 0 and not traza and g(G_RELL + C_PAT) >= 0;
    if patronSolo(recursos : prof);
      return;
    endif;
  endif;
  if rellena > 0 and traza and (not capaKo or capaSuma or g(G_AIS) = 1)
     and (g(G_TRAZ + C_ALFA) < 1 or (capaKo and g(G_RELL + C_ALFA) < 1) or g(G_FUSION) <> 0 or pSuave(nivel) <> *null);
    pintaJuntos(rellena : recursos : prof);
    return;
  endif;
  if rellena > 0;
    limitaPatron(G_RELL : %addr(rec4) : 0);
    teDirecto = not capaKo;
    moCaja = g(G_RELL + C_PAT) >= 0 and rellena < 3 and not capaKo and g(G_FUSION) = 0 and g(G_RELL + C_ALFA) = 1 and pSuave(nivel) = *null
             and reEstado = 0 and fondoPara <> pCapa;
    if moCaja and pRecorte(nivel) <> *null;
      moCaja = czCaja(nivel * 8 - 7) = 1;
    endif;
    hay = ponFuente(G_RELL : recursos : prof);
    teDirecto = *off;
    moCaja = *off;
    copia(%addr(g) + G_REC * 8 : %addr(rec4) : 32);
    if hay;
      if not caAristas();
        aristasRelleno();
      endif;
      par = rellena = 2;
      if ariRaya and rellena <> 3;
        if rayasFinas();
          par = *off;                // si no, donde se cruzan dos quedaria un hueco
        endif;
      elseif rellena <> 3 and not traza and fuente = F_LISO;      // un patron o un sombreado podria no tener nada en esa fila
        peloSolo();
      endif;
      if fuente = F_SOMBRA and shTipo = 1 and not shHayCaja;     // solo lo que ocupa el camino
        encoge(cSuelo(entre(ariX0 : 0 : ancho)) : cSuelo(entre(ariY0 : 0 : alto)) :
               cTecho(entre(ariX1 : 0 : ancho)) : cTecho(entre(ariY1 : 0 : alto)));
        pFuCapa = sombraCapa();
        copia(%addr(g) + G_REC * 8 : %addr(rec4) : 32);
        if pFuCapa <> *null;
          fuente = F_CAPA;
        endif;
      endif;
      empiezaFilas();
      rasteriza(par : 1);
      acabaFilas();
    endif;
    quitaFuente();
  endif;
  if traza;
    // los picos de las uniones en inglete salen mas que medio trazo; los remates cuadrados, 1,42 veces
    limitaPatron(G_TRAZ : %addr(rec4) : g(G_GROSOR) / 2 * %max(1.5 : %si(g(G_UNION) = 0 and nCam > 2 : g(G_INGLETE) : 1.5))
                 * (%abs(g(1)) + %abs(g(2)) + %abs(g(3)) + %abs(g(4))) + finoPix);
    hay = ponFuente(G_TRAZ : recursos : prof);
    copia(%addr(g) + G_REC * 8 : %addr(rec4) : 32);
    if hay;
      aristasTrazo();
      if not capaKo;                 // en un knockout es forma, no opacidad: va en pintaFila
        fuAlfa *= ciclo;
      endif;
      rasteriza(*off : 1);
      ciclo = 1;
    endif;
    quitaFuente();
  endif;
end-proc;

// Relleno y trazo de un mismo camino, si algo se transparenta: son un solo objeto, y donde se pisan manda el trazo.
// Van a una capa propia, como un grupo knockout, y se componen de una vez.
dcl-proc pintaJuntos;
  dcl-pi *n;
    rellena  int(10) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s capa  pointer;
  dcl-s antes pointer;
  dcl-s aRell float(8);
  dcl-s aTraz float(8);
  dcl-s x0    float(8);
  dcl-s y0    float(8);
  dcl-s x1    float(8);
  dcl-s y1    float(8);
  dcl-s r     float(8) dim(4);
  dcl-s koAnt ind;
  dcl-s suAnt ind;
  dcl-s foAnt pointer;
  dcl-s forma pointer inz(*null);
  capa = capaDeGrupo();
  if capa = *null;
    return;
  endif;
  koAnt = capaKo;                        // y entonces lleva su forma
  suAnt = capaSuma;
  foAnt = pForma;
  if koAnt;
    forma = formaNueva();
  endif;
  antes = pCapa;
  aRell = g(G_RELL + C_ALFA);
  aTraz = g(G_TRAZ + C_ALFA);
  pCapa = capa;
  capaKo = *on;
  capaSuma = *off;
  pForma = forma;
  if apilaLimpio(*on);
    g(G_AIS) = 0;                        // si no, por el trazo se veria el relleno
    g(G_RELL + C_ALFA) = aRell;
    g(G_TRAZ + C_ALFA) = aTraz;
    pintaCamino(rellena : *off : recursos : prof);
    x0 = ariX0;
    y0 = ariY0;
    x1 = ariX1;
    y1 = ariY1;
    pintaCamino(0 : *on : recursos : prof);
    x0 = %min(x0 : ariX0);
    y0 = %min(y0 : ariY0);
    x1 = %max(x1 : ariX1);
    y1 = %max(y1 : ariY1);
    desapila();
  endif;
  pCapa = antes;
  capaKo = koAnt;
  capaSuma = suAnt;
  pForma = foAnt;
  // solo hay algo en la caja del camino
  copia(%addr(r) : pG + G_REC * 8 : 32);
  g(G_REC + 1) = entre(cSuelo(x0) - 1 : r(1) : r(3));
  g(G_REC + 2) = entre(cSuelo(y0) - 1 : r(2) : r(4));
  g(G_REC + 3) = entre(cTecho(x1) + 1 : g(G_REC + 1) : r(3));
  g(G_REC + 4) = entre(cTecho(y1) + 1 : g(G_REC + 2) : r(4));
  fuente = F_CAPA;
  pFuCapa = capa;
  pFuForma = forma;
  fuAlfa = 1;
  pintaTodo();
  pFuCapa = *null;
  pFuForma = *null;
  libera(forma);
  capaSuelta(capa);
  copia(pG + G_REC * 8 : %addr(r) : 32);
end-proc;

dcl-proc recortaCaja;
  dcl-pi *n;
    pCaja pointer value;
  end-pi;
  dcl-s c float(8) dim(4) based(pCaja);
  nCam = 0;
  rectangulo(c(1) : c(2) : c(3) - c(1) : c(4) - c(2));
  aristasRelleno();
  recorta(*off : *null);
  nCam = 0;
end-proc;

dcl-s fnmRec int(20) inz(-1);        // la ultima fuente que se puso: sus recursos, su nombre y su sitio
dcl-s fnmNom uns(3) dim(64);
dcl-s fnmN   int(10);
dcl-s fnmFu  int(10);

// Fuente de ese nombre. Suele ser la misma de antes, y en los recursos puede haber cientos
dcl-proc fuenteNombre;
  dcl-pi *n int(10);
    recursos int(20) value;
    p        pointer value;
    n        int(10) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s i int(10);
  dcl-s f int(10);
  if recursos = fnmRec and n = fnmN and recursos >= 0;
    for i = 1 to n;
      if b(i) <> fnmNom(i);
        leave;
      endif;
    endfor;
    if i > n;
      return fnmFu;
    endif;
  endif;
  f = fuenteDe(recurso(recursos : '/Font' : p : 0 : n));
  fnmRec = -1;
  if f > 0 and n <= 64 and pError = *null;
    copia(%addr(fnmNom) : p : n);
    fnmRec = recursos;
    fnmN = n;
    fnmFu = f;
  endif;
  return f;
end-proc;

// ------------------------------------------------------------------ formularios y grupos

dcl-c MAXFMP 1100;
dcl-c MAXHONDO 1000;                // formularios, mosaicos y mascaras, unos dentro de otros; si antes no se gasta la pila
dcl-c PILAFORM 5242880;             // bytes de pila que pueden gastar: el hilo principal tiene 8 MB, y lo de dentro pide lo suyo
dcl-c MUYHONDO 40;                  // los de mas adentro se cuentan: si son muchisimos, es una bomba y se para la pagina
dcl-c MAXMUYH  10000;               // un grupo o una mascara valen por varios, segun los pixeles
dcl-s fmPila int(20) dim(MAXFMP);   // los formularios que se estan dibujando
dcl-s fmN    int(10);
dcl-s fmDeMas int(10);
dcl-s fmPie   int(20);              // la pila, al empezar la pagina

// Por donde va la pila de este hilo. Siempre desde aqui: un compilador que vigila la memoria puede tener las variables de cada
// procedimiento en otro sitio, y las de uno solo se pueden comparar
dcl-proc pilaVa aparte;
  dcl-pi *n int(20);
  end-pi;
  dcl-s p  pointer;
  dcl-s pN pointer;
  dcl-s n  int(20) based(pN);
  p = %addr(p);
  pN = %addr(p);
  return n;
end-proc;

// Demasiado adentro para dibujar otro formulario, mosaico o mascara?
dcl-proc fmNoCabe;
  dcl-pi *n ind;
    prof int(10) value;
  end-pi;
  return prof > MAXHONDO or fmN >= MAXFMP or %abs(fmPie - pilaVa()) > PILAFORM;
end-proc;

dcl-proc fmPeso;
  dcl-pi *n int(20);
  end-pi;
  return %min(%div(aEnt64(ancho) * alto : 20000) : 100);
end-proc;

dcl-proc fmMuyHondo;             // apunta n en esa cuenta, si se esta tan adentro. *on si ya son demasiados
  dcl-pi *n ind;
    prof int(10) value;
    n    int(20) value;
  end-pi;
  if prof <= MUYHONDO and fmN < MAXFMP;
    return *off;
  endif;
  fmDeMas += n;
  if fmDeMas > MAXMUYH;
    falla('formularios demasiado anidados');
    return *on;
  endif;
  return *off;
end-proc;

// Matriz, caja y contenido de un formulario, sobre la capa activa
dcl-proc interpretaForm;
  dcl-pi *n;
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s m     float(8) dim(6);
  dcl-s caja  float(8) dim(4);
  dcl-s bAnt  float(8) dim(6);
  dcl-s datos pointer;
  dcl-s tam   int(20);
  dcl-s i     int(10);
  dcl-s conCaja ind;
  dcl-s cabe  ind;
  cabe = not fmNoCabe(prof);
  if fmMuyHondo(prof : %si(cabe : 1 : 10));
    return;
  elseif not cabe;                 // ese no se dibuja, y lo demas si
    cortes += 1;
    falla('~formularios demasiado anidados');
    return;
  endif;
  for i = 1 to fmN;
    if fmPila(i) = xo;
      cortes += 1;
      return;                      // se llama a si mismo: no hay nada que pueda acabar de dibujarse
    endif;
  endfor;

  conCaja = numeros(dato(xo : '/BBox') : %addr(caja) : 4) = 4;
  if not conCaja and dato(xo : '/BBox') >= 0;
    falla('~formulario con una /BBox mal escrita');
    return;
  endif;
  if not apila();
    return;
  endif;
  if numeros(dato(xo : '/Matrix') : %addr(m) : 6) = 6;
    multiplica(%addr(m) : %addr(g) : %addr(g));
  endif;
  if conCaja;
    recortaCaja(%addr(caja));
  endif;
  fmN += 1;
  fmPila(fmN) = xo;
  datos = leeForm(xo : tam);
  if datos <> *null;
    if dato(xo : '/Resources') >= 0;
      recursos = dato(xo : '/Resources');
    endif;
    copia(%addr(bAnt) : %addr(matBase) : 48);
    copia(%addr(matBase) : %addr(g) : 48);
    if ptDentro;
      ptTinta(tam : 6);                      // leer un octeto cuesta mas o menos como dos puntos
    endif;
    contenido(datos : tam : recursos : prof + 1);
    copia(%addr(matBase) : %addr(bAnt) : 48);
    sueltaForm(datos);
  elseif sitioStream(xo : tam) < 0;
    pError = *null;                // un diccionario sin contenido: no dibuja nada
  endif;
  fmN -= 1;
  desapila();
end-proc;

// Donde va a caer un formulario, la pagina sigue en blanco? No basta con que se vea blanco: si el papel se pone al final (liVacio = 0),
// o si hay un recorte a medias, se dice que no. Lo que espera se pinta o pasa a la cola, y ahi se mira.
dcl-c PV_MAX 4194304;       // rellenos de la cola que se miran por pagina; a partir de ahi, con capa
dcl-s pvGasto int(20);
dcl-proc papelVirgen;
  dcl-pi *n ind;
    xo int(20) value;
  end-pi;
  dcl-s x0 int(10);
  dcl-s y0 int(10);
  dcl-s x1 int(10);
  dcl-s y1 int(10);
  dcl-s i  int(10);
  dcl-s n  int(10) inz(0);
  if pCapa <> liCapa or liVacio = 0 or capaKo or apuntando or apN > 0 or reEstado > 0;
    return *off;
  endif;
  franjasVuelca();
  gcVuelca();
  if not apila();
    return *off;
  endif;
  encogeForm(xo);
  x0 = %int(g(G_REC + 1));
  y0 = %int(g(G_REC + 2));
  x1 = %int(g(G_REC + 3));
  y1 = %int(g(G_REC + 4));
  desapila();
  for i = y0 + 1 to y1;
    if liB(i) > liA(i) and liA(i) < x1 and liB(i) > x0;
      return *off;
    endif;
  endfor;
  if pvGasto + quN > PV_MAX;
    return *off;
  endif;
  pvGasto += quN;
  for i = 1 to quN;                        // como en colaAparta
    n += %si(quXa(i) < x1 : 1 : 0) * %si(quXz(i) > x0 : 1 : 0) * %si(quY0(i) < y1 : 1 : 0) * %si(quY1(i) > y0 : 1 : 0);
  endfor;
  return n = 0;
end-proc;

// El contenido es un solo relleno o un solo trazo de un color liso, sin mas estado de transparencia que su /ca o su /CA? Entonces
// en la capa del grupo no hay nada que se pise. Ante la duda se dice que no: solo cuesta la capa.
dcl-c UR_MAX 4096;           // bytes del contenido
// Para tintas se admiten varios caminos y modos separables, pero los
// colores deben venir de k o K en el propio formulario.
dcl-proc caminosForm;
  dcl-pi *n ind;
    xo       int(20) value;
    recursos int(20) value;
    tintas   ind value;
  end-pi;
  dcl-s datos pointer;
  dcl-s b     uns(3) dim(1) based(datos);
  dcl-s tam   int(20);
  dcl-s pos   int(20) inz(0);
  dcl-s nomI  int(20) inz(0);
  dcl-s nomF  int(20) inz(0);
  dcl-s gs    int(20);
  dcl-s cl    int(20);
  dcl-s t     int(10);
  dcl-s i     int(10);
  dcl-s n     int(10) inz(0);
  dcl-s lista ind inz(*off);
  dcl-s vale  ind inz(*on);
  dcl-s modo  int(10);
  dcl-s mezcla ind inz(*off);
  dcl-s rell  ind dim(64);
  dcl-s traz  ind dim(64);
  dcl-s niv   int(10) inz(1);
  if g(G_RELL + C_PAT) >= 0 or g(G_TRAZ + C_PAT) >= 0 or g(G_RELL + C_ESP) = E_PATRON or g(G_TRAZ + C_ESP) = E_PATRON
     or sitioStream(xo : tam) < 0 or tam > UR_MAX;
    return *off;
  endif;
  datos = leeForm(xo : tam);
  if datos = *null;
    if not grave();
      pError = *null;                      // si se ve, ya fallara al dibujarlo
    endif;
    return *off;
  endif;
  if dato(xo : '/Resources') >= 0;
    recursos = dato(xo : '/Resources');
  endif;
  vale = tam <= UR_MAX;
  dow vale;
    t = pieza(datos : tam : pos);
    if t = T_FIN;
      leave;
    elseif t = T_NUMERO;
      iter;
    elseif t = T_ABREL or t = T_CIERRAL;   // la de unos guiones: dentro, solo numeros
      vale = lista = (t = T_CIERRAL);
      lista = t = T_ABREL;
      iter;
    elseif lista or (t <> T_NOMBRE and t <> T_PALABRA);
      vale = *off;
      leave;
    elseif t = T_NOMBRE;
      nomI = tkIni;
      nomF = tkFin;
      iter;
    endif;
    cl = 0;
    if tkFin - tkIni <= 7;
      for i = 1 to tkFin - tkIni;
        cl = cl * 256 + b(tkIni + i);
      endfor;
    endif;
    if cl = c_gs;
      gs = -1;
      if nomF > 0;
        gs = recurso(recursos : '/ExtGState' : datos : nomI : nomF);
      endif;
      modo = modoFusion(dato(gs : '/BM'));
      vale = modo <= %si(tintas : 11 : 0) and (dato(gs : '/SMask') < 0 or esNombre(dato(gs : '/SMask') : '/None'));
      if tintas;
        mezcla = mezcla or modo > 0 or numero(dato(gs : '/ca') : 1) <> 1 or numero(dato(gs : '/CA') : 1) <> 1;
      endif;
    elseif cl = c_sh or cl = c_cs or cl = c_CmaySmay or nomF > 0;
      vale = *off;                         // puede ser un patron
    elseif tintas and cl = c_q;
      if niv >= 64;
        vale = *off;
      else;
        rell(niv + 1) = rell(niv);
        traz(niv + 1) = traz(niv);
        niv += 1;
      endif;
    elseif tintas and cl = c_Qmay;
      niv -= 1;
      vale = niv >= 1;
    elseif tintas and cl = c_k;
      rell(niv) = *on;
    elseif tintas and cl = c_Kmay;
      traz(niv) = *on;
    elseif tintas and (cl = c_g or cl = c_Gmay or cl = c_rg or cl = c_RmayGmay or cl = c_sc or cl = c_scn
                       or cl = c_SmayCmay or cl = c_SmayCmayNmay);
      vale = *off;
    else;
      t = hoClase(cl);
      if t > 0;
        n += 1;
      endif;
      vale = t >= 0 and (tintas or n <= 1);
      if tintas and ((t = 1 and not rell(niv)) or (t = 2 and not traz(niv)));
        vale = *off;
      endif;
    endif;
    nomF = 0;
  enddo;
  sueltaForm(datos);
  return vale and %si(tintas : mezcla and niv = 1 and n > 1 : n = 1);
end-proc;

// En un grupo aislado los cuatro canales de tinta comparten el alfa.
// Los modos separables se aplican al complemento de cada tinta. Pasar
// a RGB despues de fundirlas (ISO 32000-1, 11.3.5).
dcl-proc juntaTintas;
  dcl-pi *n;
    pC pointer value;
    pK pointer value;
  end-pi;
  dcl-s c float(4) dim(1) based(pC);
  dcl-s k float(4) dim(1) based(pK);
  dcl-s x0 int(10);
  dcl-s x1 int(10);
  dcl-s y0 int(10);
  dcl-s y1 int(10);
  dcl-s i int(20);
  dcl-s x int(10);
  dcl-s y int(10);
  dcl-s j int(10);
  dcl-s t int(10);
  dcl-s cel int(10);
  dcl-s a float(8);
  dcl-s v float(8);
  dcl-s w float(4) dim(4);
  dcl-s rgb float(4) dim(4);
  x1 = ancho;
  y1 = alto;
  capaCaja(pC : x0 : y0 : x1 : y1);
  tintaPrepara();
  for y = y0 to y1 - 1;
    i = (aEnt64(y) * ancho + x0) * 4;
    for x = x0 to x1 - 1;
      a = c(i + 4);
      if a > 0;
        cel = 0;
        for j = 1 to 4;
          v = 4 * entre(1 - %si(j = 4 : k(i + 1) : c(i + j)) / a : 0 : 1);
          t = %min(3 : %int(v));
          cel = 4 * cel + t;
          w(j) = v - t;
        endfor;
        tintaColor(cel : w(1) : w(2) : w(3) : w(4) : %addr(rgb));
        for j = 1 to 3;
          c(i + j) = a * entre(rgb(j) : 0 : 1);
        endfor;
      endif;
      i += 4;
    endfor;
  endfor;
end-proc;

dcl-proc formulario;
  dcl-pi *n;
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s gr    int(20);
  dcl-s capa  pointer;
  dcl-s negra pointer inz(*null);
  dcl-s tintas ind inz(*off);
  dcl-s antes pointer;
  dcl-s koAnt ind;
  dcl-s ko    ind;
  dcl-s solo  ind;
  dcl-s gAnt  ind;
  dcl-s fonP  pointer;
  dcl-s fon   pointer;
  dcl-s propio ind;
  dcl-s simple ind;                      // se pone entero sobre lo que hay, sin mas
  dcl-s rec1  int(20);
  dcl-s suAnt ind;
  dcl-s foAnt pointer;
  dcl-s forma pointer inz(*null);
  dcl-s conForma ind inz(*off);          // la forma del grupo no es su opacidad, y hace falta
  gr = dato(xo : '/Group');
  if prEstado = PR_PUNTOS;
    if not ptColoca(xo : recursos : prof);
      prEstado = PR_NO;
    endif;
    return;
  endif;
  if prEstado <> PR_NADA;                  // en el de grupoPrimero solo valen grupos aislados
    prGrupos += 1;
    if not esNombre(dato(gr : '/S') : '/Transparency') or not esVerdad(dato(gr : '/I') : *off) or esVerdad(dato(gr : '/K') : *off);
      prEstado = PR_NO;
    elseif prEstado = PR_MIRA and not prCasa(xo);
      prEstado = PR_NO;
    endif;
    if prEstado <> PR_APUNTA;
      return;
    endif;
  endif;
  if oculto > 0 or not seVe(dato(xo : '/OC'));
    return;
  endif;
  if not esNombre(dato(gr : '/S') : '/Transparency');
    if grupoRepetido(xo : recursos : prof : *on : *off);
      return;
    endif;
    gcVuelca();
    formDirecto(xo : recursos : prof);
    return;
  endif;
  ko = esVerdad(dato(gr : '/K') : *off);
  solo = esVerdad(dato(gr : '/I') : *off);
  // multiplicar por el blanco del papel es lo mismo que Normal, y no hace falta tanta capa. Con un recorte de caja a medio pixel si:
  // sin ella, cada relleno pasaria por su cuenta por ese borde, y asomaria lo tapado
  if g(G_FUSION) = 1 and (pRecorte(nivel) = *null or czCaja(nivel * 8 - 7) = 0);
    if papelVirgen(xo) and (solo or ko or g(G_RELL + C_ALFA) < 1 or grupoSinMasc());
      quVeces += 1;                        // si va dentro de otro, ese no se puede repetir (rfGuarda): lo de debajo sera otra cosa
      g(G_FUSION) = 0;
      formulario(xo : recursos : prof);
      g(G_FUSION) = 1;
      return;
    endif;
  endif;
  rec1 = %si(dato(xo : '/Resources') >= 0 : dato(xo : '/Resources') : recursos);
  simple = not ko and (not capaKo or capaSuma) and g(G_FUSION) = 0 and pSuave(nivel) = *null and g(G_RELL + C_ALFA) = 1;
  if simple and not solo;
    grupoAqui(xo : recursos : prof);
    return;
  endif;
  if apuntando;
    noApto = *on;                          // y sin dibujarlo: sus texturas saldrian vacias, y se quedarian para luego
    return;
  endif;
  // un grupo con una sola cosa dentro es esa cosa, con su opacidad por la del grupo
  if not ko and not capaKo and g(G_FUSION) = 0 and pSuave(nivel) = *null and g(G_RELL + C_ALFA) > 0 and not (solo and guardando);
    if caminosForm(xo : recursos : *off);
      grupoAqui(xo : recursos : prof);
      return;
    endif;
  endif;
  gAnt = guardando;
  if solo and not ko and not capaKo and not guardando and prEstado = PR_NADA and not sinColor
     and esNombre(dato(gr : '/CS') : '/DeviceCMYK') and sustituto(E_CMYK : rec1) = E_CMYK;
    tintas = caminosForm(xo : rec1 : *on);
  endif;
  if solo and not ko and not tintas;
    if grupoRepetido(xo : recursos : prof : *off : *off);
      return;
    endif;
    if not guardando and peso(xo : recursos : 0) > MINPESO;
      ladoMinimo(xo);
      if not papelPesado();
        return;
      endif;
      if ptGrupo(xo : recursos : prof);
        return;
      endif;
      if not capaKo;
        if grupoPrimero(xo : recursos : prof);
          return;
        endif;
      endif;
      guardando = *on;
    endif;
    if simple and not guardando;           // aislado, pero si dentro nada se funde da igual lo que haya debajo
      if usaFusion(rec1 : 0) = UF_NO and grupoSinMasc();
        grupoAqui(xo : recursos : prof);
        return;
      endif;
    endif;
  endif;
  if prEstado <> PR_NADA;                  // en el de grupoPrimero, uno que no se puede colocar
    prEstado = PR_NO;
    return;
  endif;
  gcVuelca();
  if fmMuyHondo(prof : fmPeso());
    guardando = gAnt;
    return;
  endif;
  capa = capaDeGrupo();
  if capa = *null;
    guardando = gAnt;
    return;
  endif;
  antes = pCapa;
  koAnt = capaKo;
  fonP = fondoPara;
  fon = pFondo;
  suAnt = capaSuma;
  foAnt = pForma;
  propio = *off;
  if capaKo;
    conForma = usaOpacidad(rec1);
    if conForma;
      conForma = peso(xo : recursos : 0) <= MINPESO;     // con mas, solo se acaba a tiempo guardando los de dentro
    endif;
    if conForma;
      forma = formaNueva();
    endif;
  endif;
  if not solo;
    if usaFusion(rec1 : 0) > UF_NO;
      if apila();
        encogeForm(xo);                    // fuera no se mira: lo que espere alli, que siga
        colaAparta(g(G_REC + 1) : g(G_REC + 2) : g(G_REC + 3) : g(G_REC + 4));
        fondoDentro(capa : propio);
        colaJunta();
        desapila();
      endif;
    endif;
  endif;
  pCapa = capa;
  capaKo = ko or conForma;
  capaSuma = not ko;
  pForma = forma;
  if guardando and not ko and not koAnt;
    gcVirgen = capa;
  endif;
  if tintas;
    negra = capaDeGrupo();
    if negra <> *null;
      paseTintas = 1;
    endif;
  endif;
  if apilaLimpio(*on);
    interpretaForm(xo : recursos : prof);
    desapila();
  endif;
  if negra <> *null;
    franjasVuelca();
    pCapa = negra;
    paseTintas = 2;
    if pError = *null and apilaLimpio(*on);
      interpretaForm(xo : recursos : prof);
      desapila();
    endif;
    franjasVuelca();
    paseTintas = 0;
    pCapa = capa;
    if pError = *null;
      juntaTintas(capa : negra);
    endif;
    capaSuelta(negra);
  endif;
  guardando = gAnt;
  if propio;
    libera(pFondo);
  endif;
  fondoPara = fonP;
  pFondo = fon;
  pCapa = antes;
  capaKo = koAnt;
  capaSuma = suAnt;
  pForma = foAnt;
  if gcVirgen = capa and apila();
    encogeForm(xo);
    solo = gcDirecto(capa);
    desapila();
    if solo;
      capaSuelta(capa);
      return;
    endif;
  endif;
  gcVuelca();
  fuente = F_CAPA;
  pFuCapa = capa;
  if apila();
    encogeForm(xo);
    fuAlfa = g(G_RELL + C_ALFA);
    pFuForma = forma;
    pintaTodo();
    desapila();
  endif;
  pFuCapa = *null;
  pFuForma = *null;
  libera(forma);
  capaSuelta(capa);
end-proc;

dcl-proc grupoAqui;          // un grupo que es lo mismo que dibujarlo en la capa de ahora
  dcl-pi *n;
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s alfaT float(8);
  dcl-s alfaG float(8);
  gcVuelca();
  alfaT = g(G_TRAZ + C_ALFA);
  alfaG = grAlfa;
  grAlfa = g(G_RELL + C_ALFA);             // 1, o el de un grupo con una sola cosa
  g(G_TRAZ + C_ALFA) = grAlfa;             // al entrar en un grupo, el alfa vuelve a 1, y todo va por el del grupo
  formDirecto(xo : recursos : prof);
  g(G_TRAZ + C_ALFA) = alfaT;
  grAlfa = alfaG;
end-proc;

// Con un recorte de forma libre, el grupo pasa por la mascara una vez, no cada cosa suya: tiene que poder aplazarse
dcl-proc grupoSinMasc;
  dcl-pi *n ind;
  end-pi;
  if pRecorte(nivel) <> *null;
    if czCaja(nivel * 8 - 7) = 0;
      return apPide(1);
    endif;
  endif;
  return *on;
end-proc;

// Deja el recorte rectangular en lo que ocupa la /BBox de un formulario: fuera, su capa esta vacia
dcl-proc encogeForm;
  dcl-pi *n;
    xo int(20) value;
  end-pi;
  dcl-s m    float(8) dim(6);
  dcl-s caja float(8) dim(4);
  if numeros(dato(xo : '/BBox') : %addr(caja) : 4) <> 4;
    return;
  endif;
  if numeros(dato(xo : '/Matrix') : %addr(m) : 6) = 6;
    multiplica(%addr(m) : %addr(g) : %addr(g));
  endif;
  nCam = 0;
  rectangulo(caja(1) : caja(2) : caja(3) - caja(1) : caja(4) - caja(2));
  aristasRelleno();                // de paso, deja su extension en pixeles
  nCam = 0;
  if ariX1 >= ariX0;
    encoge(entre(cSuelo(ariX0) : 0 : ancho) : entre(cSuelo(ariY0) : 0 : alto) :
           entre(cTecho(ariX1) : 0 : ancho) : entre(cTecho(ariY1) : 0 : alto));
  endif;
end-proc;

// ------------------------------------------------------------------ interprete de contenido

// Imagen en linea: se reescribe como un XObject al final del buffer del fichero
dcl-proc enLinea;
  dcl-pi *n;
    pBuf     pointer value;
    tam      int(20) value;
    pos      int(20);
    recursos int(20) value;
  end-pi;
  dcl-s ini   int(20);
  dcl-s fin   int(20);
  dcl-s dic   int(20);
  dcl-s min1  int(20) inz(0);
  dcl-s t     int(10);
  dcl-s i     int(20);
  dcl-s pT    pointer;
  dcl-s gasto int(20);
  dcl-s letra ind;
  dcl-s visto int(20) dim(4) based(t3Num);
  ini = pos;
  gasto = eiGasto;
  letra = t3Dat <> *null and pBuf = t3Dat;
  if t3Dat <> *null and pBuf = t3Dat;    // la de un glifo Type3 ya visto
    if visto(2) = ini + 1;
      pos = visto(4);
      if visto(3) >= 0 and oculto = 0;
        pintaImagen(visto(3) : recursos);
      endif;
      return;
    endif;
  endif;
  dow *on;
    t = pieza(pBuf : tam : pos);
    if t = T_FIN;
      falla('~imagen en linea sin datos');
      return;
    endif;
    if t = T_PALABRA and esTexto(pBuf : tkIni : tkFin : 'ID');
      leave;
    endif;
  enddo;
  fin = tkIni;
  pos += 1;                      // el blanco que sigue a ID
  // primero solo el diccionario, para saber cuanto ocupan los datos sin filtro
  pT = reserva(fin - ini + 64);
  if pT = *null;
    return;
  endif;
  compon(pT : '<<');
  copia(pT + 2 : pBuf + ini : fin - ini);
  compon(pT + 2 + fin - ini : '>>');
  dic = anexa(pT : fin - ini + 4);
  libera(pT);
  if clave2(dic : '/Filter' : '/F') < 0;
    min1 = ocupaImagen(dic : recursos);
  endif;
  i = primerEi(pBuf : tam : pos + min1 : pos);
  if i < 0;
    falla('~imagen en linea sin EI');
    return;
  endif;
  if min1 = 0;
    min1 = finEnLinea(pBuf + pos : tam - pos : dic : i - pos : recursos);
    i = %si(min1 < 0 : i : pos + min1);
  endif;
  if i - pos + fin - ini > 2000000000;       // los largos de aqui abajo son de 32 bits
    falla('~imagen en linea demasiado grande');
    return;
  endif;
  pT = reserva(i - pos + fin - ini + 128);
  if pT = *null;
    falla('~no hay memoria para una imagen');
    return;
  endif;
  // con el diccionario y los datos juntos ya es un stream normal (con los nombres cortos)
  t = compon(pT : '<</Length %lld ' : i - pos);
  copia(pT + t : pBuf + ini : fin - ini);
  t += %int(fin - ini);
  compon(pT + t : '>>stream%c' : 10);
  t += 9;
  copia(pT + t : pBuf + pos : i - pos);
  t += %int(i - pos);
  compon(pT + t : '%cendstream' : 10);
  t += 10;
  pos = i + 2;
  dic = anexa(pT : t);
  libera(pT);
  eiDic = %si(eiDat = *null : -1 : dic);
  if t3Dat <> *null and pBuf = t3Dat;
    if visto(2) = 0;
      visto(2) = ini + 1;
      visto(3) = dic;
      visto(4) = pos;
    endif;
  endif;
  if dic >= 0 and oculto = 0;
    pintaImagen(dic : recursos);
  endif;
  eiSuelta();
  eiLetra = eiLetra or letra and (eiGasto > gasto or eiGasto > EI_TOPE);
end-proc;

// El contenido se puede ir leyendo mientras se descomprime (flatepar.rpgle), si lo ultimo de /Contents es un stream Flate
// grande. Mientras tanto contenido() no se acerca a menos de TUB_MARGEN del final de lo que hay, y si algo no cabe en eso,
// o si hace falta mirar mas alla, espera a que este todo.
dcl-c TUB_MARGEN 65536;
dcl-c TUB_SIN    4611686018427387904;
dcl-s tubDic  int(20);        // ese stream
dcl-s tubIni  pointer;        // lo que va delante de el, y cuanto es
dcl-s tubNIni int(20);
dcl-s tubPos  int(20);        // donde empieza, si no se sabia cuanto iba a ir delante: antes de el no hay nada
dcl-s tubBuf  pointer;        // el contenido entero, cuando ya esta
dcl-s tubTam  int(20);

// *off si no es el caso. delante: lo que ya se ha unido, que se queda aqui
dcl-proc tuboEmpieza;
  dcl-pi *n ind;
    dic     int(20) value;
    delante pointer value;
    n       int(20) value;
  end-pi;
  dcl-s ini int(20);
  dcl-s tam int(20);
  dcl-s d   int(20);
  ini = sitioStream(dic : tam);
  if ini < 0 or not mapeado or n > tam * 3;      // copiar lo de delante cuesta menos que copiar luego lo que salga
    return *off;
  endif;
  if not soloFlate(dic : tam : d);
    return *off;
  endif;
  if numero(dato(d : '/Predictor') : 1) > 1;
    return *off;
  endif;
  if not fpEmpieza(pPdf + ini : tam : n : FP_TROZO1);
    return *off;
  endif;
  if delante <> *null;
    copia(fpTodo : delante : n);
  endif;
  tubDic = dic;
  tubIni = delante;
  tubNIni = n;
  tubPos = 0;
  tubBuf = *null;
  meTuVez = *off;
  return *on;
end-proc;

// Lo mismo cuando lo de delante, desde el elemento q de /Contents, aun esta por leer y es poco al lado de lo ultimo: se lee aqui
// mientras los demas hilos van con el grande, y se deja pegado a el. Si no cabe en el sitio que se le guarda, o algo no va, se
// tira todo y se hace por el otro camino.
dcl-c TUB_SOLAPA 8388608;     // desde cuantos bytes, comprimido, compensa
dcl-proc tuboSolapa;
  dcl-pi *n ind;
    q int(20) value;
  end-pi;
  dcl-s i     int(20);
  dcl-s v     int(20);
  dcl-s n     int(20);
  dcl-s d     int(20);
  dcl-s cual  int(20) dim(16);
  dcl-s cuantos int(10) inz(0);
  dcl-s suma  int(20) inz(0);           // lo que ocupa comprimido lo de delante
  dcl-s ult   int(20) inz(0);
  dcl-s sitio int(20);
  dcl-s tam   int(20) inz(0);
  dcl-s todo  pointer;
  dcl-s parte pointer;
  dcl-s b     uns(3) dim(1) based(todo);
  if not mapeado or numHilos < 2;
    return *off;
  endif;
  dow *on;
    i = q;
    if pieza(pPdf : nPdf : i) = T_CIERRAL;
      leave;
    endif;
    v = valor(q);
    if v < 0 or cuantos = 16;
      return *off;
    endif;
    if not saltaValor(q) or daPixeles(v) or sitioStream(v : n) < 0;
      return *off;
    endif;
    cuantos += 1;
    cual(cuantos) = v;
    suma += ult;
    ult = n;
  enddo;
  if cuantos < 2 or ult < TUB_SOLAPA or suma > %div(ult : 16);
    return *off;
  endif;
  if not soloFlate(cual(cuantos) : ult : d);
    return *off;
  endif;
  sitio = suma * 16 + 1048576;
  todo = reserva(sitio);
  if todo = *null;
    return *off;
  endif;
  if not tuboEmpieza(cual(cuantos) : *null : sitio);
    libera(todo);
    return *off;
  endif;
  for i = 1 to cuantos - 1;
    parte = leeOperadores(cual(i) : n);
    if parte = *null or tam + n + 1 > sitio;
      libera(parte);
      libera(todo);
      libera(fpTermina(n));
      return *off;
    endif;
    copia(todo + tam : parte : n);
    tam += n + 1;
    b(tam) = 10;
    libera(parte);
  endfor;
  tubPos = sitio - tam;
  copia(fpTodo + tubPos : todo : tam);
  tubIni = todo;
  tubNIni = tam;
  return *on;
end-proc;

// Espera a que este todo el contenido y dice donde esta. Si no sale entre hilos, en serie: el principio sera el mismo
dcl-proc tuboAcaba;
  dcl-pi *n;
    pBuf pointer;
    tam  int(20);
  end-pi;
  dcl-s p pointer;
  dcl-s n int(20);
  dcl-s b uns(3) dim(1) based(pBuf);
  pBuf = fpTermina(n);
  if pBuf = *null;
    p = leeStream(tubDic : n);
    if p <> *null;
      pBuf = reserva(tubPos + tubNIni + n + 1);
    endif;
    if pBuf = *null;
      falla('no hay memoria para el contenido');
      libera(p);
      tam = 0;
      return;
    endif;
    copia(pBuf + tubPos : tubIni : tubNIni);
    copia(pBuf + tubPos + tubNIni : p : n);
    libera(p);
  endif;
  tam = tubPos + tubNIni + n + 1;
  b(tam) = 10;
  tubBuf = pBuf;
  tubTam = tam;
  if meTu;                       // puede haber cambiado de sitio, pero es lo mismo
    meBuf = pBuf;
  endif;
end-proc;

// Las marcas que han abierto y cerrado masa() o menudo() por el camino, que no ocultan nada
dcl-proc marcasMas;
  dcl-pi *n;
    n      int(10);
    pMarca pointer value;
  end-pi;
  dcl-s marca uns(3) dim(1024) based(pMarca);
  dcl-s t int(10);
  dcl-s i int(10);
  if meMaB = 0 and meMaN = 0;
    return;
  endif;
  t = %max(n + meMaB : 0);
  n = t + meMaN - meMaB;
  for i = t + 1 to %min(n : 1024);
    marca(i) = 0;
  endfor;
  meMaB = 0;
  meMaN = 0;
end-proc;

// Donde se cierra la lista que hay abierta en pos, o -1 si antes viene otra lista o un operador que las usa
dcl-proc listaAcaba;
  dcl-pi *n int(20);
    pBuf pointer value;
    tam  int(20) value;
    pos  int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(pBuf);
  dcl-s t int(10);
  dcl-s fin int(20) inz(-1);
  dcl-s a int(20);                 // la palabra que se estaba mirando
  dcl-s z int(20);
  a = tkIni;
  z = tkFin;
  tam = %min(tam : pos + 65536);
  dow *on;
    t = pieza(pBuf : tam : pos);
    if t = T_CIERRAL;
      fin = pos;
      leave;
    elseif t = T_FIN or t = T_ABREL or pos >= tam;
      leave;
    elseif t = T_PALABRA;
      if tkFin - tkIni = 1 and b(tkIni + 1) = 100 or tkFin - tkIni = 2 and (b(tkIni + 1) = 84 and b(tkIni + 2) = 74 or b(tkIni + 1) = 69 and b(tkIni + 2) = 84);
        leave;                     // d, TJ, ET
      endif;
    endif;
  enddo;
  tkIni = a;
  tkFin = z;
  return fin;
end-proc;

// «W f» o «W* f*»: el mismo camino recorta y se rellena. Si se rellena con su borde suavizado y lo de dentro pasa luego por la
// mascara, en el borde asoma el relleno por debajo de lo que lo tapa. Aqui se recorta antes, se aplaza el recorte
// (aplaza.rpgle) y se rellena toda su caja: el borde pasa por la mascara una vez, al acabar el nivel. *off si no se ha hecho
// nada: porque no se puede, porque dentro no se pinta nada mas o porque es de recortes.rpgle.
dcl-proc recortaRellena;
  dcl-pi *n ind;
    par      ind value;
    pBuf     pointer value;
    tam      int(20) value;
    pos      int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s m  float(8) dim(6);
  dcl-s c  float(8) dim(4);
  dcl-s v  float(8);
  dcl-s area  float(8);
  dcl-s gasto float(8);
  v = aEnt64(ancho) * alto;
  if not apVale() or apN >= AP_MAX - 1 or nMias >= MAXMASC or apRell > AP_PRONTO * v     // recorta() puede aplazar otro antes
     or (g(G_RELL + C_PAT) < 0 and g(G_RELL + C_ESP) = E_PATRON);
    return *off;
  endif;
  if apSigue(pBuf : tam : pos : nivel : *off) = 0;
    return *off;
  endif;
  aristasRelleno();
  // las rayas sin ancho se rellenan, pero no dejan ver nada; y los de lados rectos van bien como estan
  if nAri = 0 or ariRaya or esCaja();
    return *off;
  endif;
  c(1) = %max(cSuelo(entre(ariX0 : 0 : ancho)) : g(G_REC + 1));      // como encoge()
  c(2) = %max(cSuelo(entre(ariY0 : 0 : alto)) : g(G_REC + 2));
  c(3) = %min(cTecho(entre(ariX1 : 0 : ancho)) : g(G_REC + 3));
  c(4) = %min(cTecho(entre(ariY1 : 0 : alto)) : g(G_REC + 4));
  area = (c(3) - c(1)) * (c(4) - c(2));
  if c(3) <= c(1) or c(4) <= c(2) or apVivo + area > %max(v : %min(2 * v : 1.0 * AP_RELLV));
    return *off;
  endif;
  if not reNoVer and nAri <= RE_MAX;
    reBuf = pBuf;
    rePos = pos;
    reTam = tam;
    if reVienen();
      return *off;
    endif;
  endif;
  reCierra();
  if pRecorte(nivel) <> *null and czCaja(nivel * 8 - 7) = 0;
    apCuenta(czDueno(nivel)) = apCuenta(czDueno(nivel)) + 2;     // lo que el relleno y lo de dentro ya no le piden al de fuera
  endif;
  recorta(par : *null);
  if pError <> *null;
    return *on;
  endif;
  gasto = apGasto;
  apAplaza();                      // si no queda memoria, la caja se rellena a traves de la mascara
  apRell += apGasto - gasto + v / AP_RELL + %si(g(G_RELL + C_PAT) >= 0 : area : 0);     // un patron cuesta mas en la caja que en el camino
  apGasto = gasto;
  copia(%addr(m) : %addr(g) : 48);
  g(1) = 1;                        // la caja esta en pixeles
  g(2) = 0;
  g(3) = 0;
  g(4) = 1;
  g(5) = 0;
  g(6) = 0;
  nCam = 0;
  rectangulo(g(G_REC + 1) : g(G_REC + 2) : g(G_REC + 3) - g(G_REC + 1) : g(G_REC + 4) - g(G_REC + 2));
  pintaCamino(1 : *off : recursos : prof);
  copia(%addr(g) : %addr(m) : 48);
  return *on;
end-proc;

dcl-c MAXNUM 40;

dcl-proc contenido;
  dcl-pi *n;
    pBuf     pointer value;
    tam      int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s num    float(8) dim(MAXNUM);
  dcl-s nNum   int(10) inz(0);
  dcl-s nomIni int(20) inz(0);     // ultimo nombre
  dcl-s nomFin int(20) inz(0);
  dcl-s prIni  int(20) inz(0);     // primer nombre
  dcl-s prFin  int(20) inz(0);
  dcl-s pos    int(20) inz(0);
  dcl-s suelo  int(10);
  dcl-s i      int(10);
  dcl-s t      int(10);
  dcl-s cl     int(20);
  dcl-s b      uns(3) dim(1) based(pBuf);
  dcl-s corte  int(10) inz(0);     // W pendiente: 1 no nula, 2 par-impar
  dcl-s cajaGlifo float(8) dim(5);
  dcl-s hecho  ind;
  dcl-s marca  uns(3) dim(1024);    // por cada BMC/BDC abierto, si oculta
  dcl-s nMarca int(10) inz(0);
  dcl-s tapa   ind;
  dcl-s ocIni  int(10);
  dcl-s base   int(10);
  dcl-s v      int(20);
  dcl-s caIni  int(20) inz(0);     // ultima cadena
  dcl-s caFin  int(20) inz(0);
  dcl-s lista  int(20) inz(-1);    // detras del ultimo [
  dcl-s liFin  int(20) inz(0);     // donde se cierra: 0 no se ha mirado; -1 no se sabe, o ya esta cerrada
  dcl-s seguidas int(10) inz(0);   // trazos y rellenos sencillos
  dcl-s vez    int(20) inz(65536); // desde donde probar con menudo()
  dcl-s enTex  ind inz(*off);
  dcl-s largo  int(20) inz(CA_MIN);
  dcl-s hoja   ind;                // de una en una, a texturas (grupos.rpgle)
  dcl-s pinta  int(10) inz(0);
  dcl-s suya   ind inz(*off);      // lo pinta el grupo que se esta apuntando (puntos.rpgle)
  dcl-s lim    int(20) inz(TUB_SIN);  // hasta donde se puede leer sin mirar si ya se ha descomprimido
  dcl-s antes  int(20);
  dcl-s deEsp  int(20);               // el espacio, como lo dicen los recursos
  dcl-s teAnt  float(8) dim(12);
  dcl-s coAnt  pointer dim(3);
  dcl-s foAnt  int(10);
  dcl-s nuAnt  int(20);
  dcl-s caAnt  int(20);
  dcl-s haAnt  ind;
  dcl-s eiAnt  int(20) dim(3);
  dcl-s eiBuf  pointer;
  dcl-s qDeMas int(20) inz(0);
  dcl-s txAnt  pointer dim(7);
  dcl-s txAntI ind dim(5);
  // lo de dentro (la celda de un patron, una mascara suave puesta entre BT y ET) lleva su propio texto
  copia(%addr(teAnt) : %addr(mTm) : 48);
  copia(%addr(teAnt) + 48 : %addr(mTlm) : 48);
  textoEmpieza();                // hay quien escribe texto sin su BT
  foAnt = fA;
  coAnt(1) = rCx;
  coAnt(2) = rCy;
  coAnt(3) = rCm;
  nuAnt = rN;
  caAnt = rCap;
  haAnt = rHay;
  rCx = *null;
  rCy = *null;
  rCm = *null;
  rN = 0;
  rCap = 0;
  rHay = *off;
  txAnt(6) = txCapa;                  // y el de fuera puede estar a medias en su capa (objtexto.rpgle)
  for i = 1 to 5;
    txAnt(i) = txP(i);
  endfor;
  txAntI(1) = txEn;
  txAntI(2) = txTodo;
  txAntI(3) = txKo;
  txAntI(4) = txSuma;
  txAntI(5) = txHay;
  txAnt(7) = txForma;                 // esa mide lo que la capa de fuera, y esto puede ir en una textura o en una tesela
  txForma = *null;
  txCapa = *null;
  txEn = *off;
  hoja = hoToca;
  hoToca = *off;
  suelo = nivel;
  ocIni = oculto;
  msNoBuf = *null;                    // la memoria de otro contenido puede ser la de este
  eiBuf = eiNoBuf;                    // y al volver al de fuera, lo que se sabia de el
  eiAnt(1) = eiNoTam;
  eiAnt(2) = eiNoPos;
  eiAnt(3) = eiPegado;
  eiNoBuf = *null;
  nCam = 0;
  cuTope = CU_TOPE;
  cuGasta = 0;
  taSigue = 0;
  if prof = 0 and fpVivo and pBuf = fpTodo;
    lim = -1;
    pos = tubPos;
    vez = pos + 65536;
  elseif prof = 0;
    if tam >= ME_ADEL;
      meCapasDe(recursos : *null : 0);
    endif;
    meAdelanta(pBuf : tam);
  endif;
  dow pError = *null;
    if pos > lim;
      tam = fpHueco + fpEspera(pos - fpHueco + 2 * TUB_MARGEN);
      lim = tam - TUB_MARGEN;
      if pos > lim;                  // no va a salir mas
        tuboAcaba(pBuf : tam);
        lim = TUB_SIN;
        iter;
      endif;
    endif;
    antes = pos;
    t = pieza(pBuf : tam : pos);
    if pos >= tam and lim < TUB_SIN;  // algo larguisimo, que sigue en lo que aun no ha salido
      tuboAcaba(pBuf : tam);
      lim = TUB_SIN;
      pos = antes;
      iter;
    endif;
    if t = T_FIN;
      leave;
    elseif t = T_NUMERO;
      if nNum = MAXNUM;
        for i = 1 to MAXNUM - 1;
          num(i) = num(i + 1);
        endfor;
        nNum -= 1;
      endif;
      nNum += 1;
      num(nNum) = tkNum;
      iter;
    elseif t = T_NOMBRE;
      if prFin = 0;
        prIni = tkIni;
        prFin = tkFin;
      endif;
      nomIni = tkIni;
      nomFin = tkFin;
      iter;
    elseif t = T_CADENA;
      caIni = tkIni;
      caFin = tkFin;
      iter;
    elseif t = T_ABREL;
      lista = pos;
      liFin = 0;
      iter;
    elseif t = T_CIERRAL;
      liFin = -1;
      iter;
    elseif t <> T_PALABRA;
      iter;
    endif;
    cl = 0;
    if tkFin - tkIni <= 7;
      for i = 1 to tkFin - tkIni;
        cl = cl * 256 + b(tkIni + i);
      endfor;
    endif;

    if lista >= 0 and liFin >= 0;    // una palabra dentro de una lista: si luego se cierra, no es un operador
      if liFin = 0;
        liFin = listaAcaba(pBuf : tam : pos);
      endif;
      if pos <= liFin;
        iter;
      endif;
    endif;

    if txN > 0 or txCapa <> *null;   // un objeto de texto a medias
      if not txSigue(cl);
        txCierra(recursos : prof);
      endif;
    endif;

    if reEstado > 0;               // recortes seguidos sin aplicar todavia (recortes.rpgle)
      if not reNeutro(cl);
        reCierra();
      endif;
    endif;
    if frN > 0 and not franjaSigue(cl);
      franjasVuelca();
    endif;
    if (gcN > 0 or gcVirgen <> *null or prEstado <> PR_NADA) and not (prEstado = PR_PUNTOS and not apPinta(cl)) and cl <> c_q and cl <> c_Qmay and cl <> c_cm and cl <> c_gs and cl <> c_Dmayo;
      if prEstado = PR_PUNTOS;
        suya = ptPinta(cl : recursos);
      endif;
      if prEstado <> PR_NADA;
        prEstado = PR_NO;        // pinta algo, y el de grupoPrimero solo puede colocar
        leave;
      endif;
      gcVuelca();                // grupos ya dibujados que esperan (grupos.rpgle): van debajo
    endif;

    if not papelTapa;
      if apPinta(cl);
        papelMira(cl);
        if papelPide;
          leave;
        endif;
      endif;
    endif;

    if pRecorte(nivel) <> *null and oculto = 0 and txCapa = *null;
      if (corte > 0 and not esMio(nivel)) or apPinta(cl);
        apMira(pBuf : tam : pos : cl : suelo);
      endif;
    endif;

    if hoja;
      pinta = hoClase(cl);
      if pinta < 0;
        hoMal = *on;
        leave;
      endif;
    endif;

    // --- caminos
    if cl = c_m and nNum >= 2;
      punto(num(nNum - 1) : num(nNum) : 1);
    elseif cl = c_l and nNum >= 2;
      sigue();
      punto(num(nNum - 1) : num(nNum) : 2);
    elseif cl = c_c and nNum >= 6;
      curva(num(nNum - 5) : num(nNum - 4) : num(nNum - 3) : num(nNum - 2) : num(nNum - 1) : num(nNum));
    elseif cl = c_v and nNum >= 4;
      sigue();
      curva(camX : camY : num(nNum - 3) : num(nNum - 2) : num(nNum - 1) : num(nNum));
    elseif cl = c_y and nNum >= 4;
      curva(num(nNum - 3) : num(nNum - 2) : num(nNum - 1) : num(nNum) : num(nNum - 1) : num(nNum));
    elseif cl = c_h;
      cierraCamino();
    elseif cl = c_re and nNum >= 4;
      rectangulo(num(nNum - 3) : num(nNum - 2) : num(nNum - 1) : num(nNum));
    elseif cl = c_Wmay;
      corte = 1;
    elseif cl = c_Wmayast;
      corte = 2;
    elseif cl = c_f or cl = c_Fmay or cl = c_fast or cl = c_Smay or cl = c_s or cl = c_Bmay or cl = c_Bmayast
           or cl = c_b or cl = c_bast or cl = c_n;
      if cl = c_s or cl = c_b or cl = c_bast;
        cierraCamino();
      endif;
      t = 0;
      if cl = c_f or cl = c_Fmay or cl = c_Bmay or cl = c_b;
        t = 1;
      elseif cl = c_fast or cl = c_Bmayast or cl = c_bast;
        t = 2;
      endif;
      hecho = *off;
      if corte > 0 and corte = t and nCam > 2 and (cl = c_f or cl = c_Fmay or cl = c_fast) and not hoja;
        hecho = recortaRellena(corte = 2 : pBuf : tam : pos : recursos : prof);
      endif;
      if cl <> c_n and not hecho;
        if cajaGlifo(5) = -nivel and t > 0 and nCam > 0 and oculto = 0 and g(G_RELL + C_ALFA) = 1;
          cajaGlifo(5) = nivel;            // la caja del glifo ha recibido un relleno
        endif;
        pintaCamino(t : cl <> c_f and cl <> c_Fmay and cl <> c_fast : recursos : prof);
      endif;
      if hecho or (corte > 0 and nCam = 0);       // sin camino no hay recorte: ni PDFium ni Poppler hacen caso
        corte = 0;
      elseif corte > 0;
        aristasRelleno();
        reBuf = pBuf;
        rePos = pos;
        reTam = tam;
        if apuntando or not reRecorta(corte = 2);
          recorta(corte = 2 : %si(enTipo3 > 0 and pBuf = t3Dat : %addr(cajaGlifo) : *null));
        endif;
        corte = 0;
      elseif (cl = c_Smay or cl = c_f) and nCam <= 5 and reEstado = 0 and not apuntando and not hoja;
        seguidas += 1;
        if seguidas = 16;            // quiza vengan millones
          seguidas = 0;
          if lim < TUB_SIN;
            meCapasDe(recursos : *null : 0);
          elseif tam - pos >= 262144;    // en lo pequeno no compensa: si hay capas, sigue el camino general
            meCapasDe(recursos : pBuf : tam);
          endif;
          msOc = meOcRe = recursos;
          masa(pBuf : tam : pos : cl = c_Smay);
          if pos - antes > 65536;    // vinieron: igual detras hay mas, y menudo() querria antes todo el contenido
            vez = %max(vez : pos + 65536);
          endif;
          marcasMas(nMarca : %addr(marca));
        endif;
      endif;
      nCam = 0;
      largo = CA_MIN;
      cuTope = CU_TOPE;
      cuGasta = 0;

    // --- estado
    elseif cl = c_q;
      if qDeMas > 0 or not apilaQ(suelo);
        qDeMas += 1;                 // no caben: se cuentan, para que cuadren sus Q
        avisa('demasiados q anidados');
      endif;
    elseif cl = c_Qmay;
      if qDeMas > 0;
        qDeMas -= 1;
      elseif nivel > suelo;
        if cajaGlifo(5) = -nivel;
          cajaGlifo(5) = 0;                // se quito sin pintar
        endif;
        desapilaQ();
      endif;
    elseif cl = c_cm and nNum >= 6;
      multiplica(%addr(num) + (nNum - 6) * 8 : %addr(g) : %addr(g));
    elseif cl = c_w and nNum >= 1;
      g(G_GROSOR) = %abs(num(nNum));
    elseif cl = c_Jmay and nNum >= 1;
      g(G_REMATE) = entre(num(nNum) : 0 : 3);
    elseif cl = c_j and nNum >= 1;
      g(G_UNION) = num(nNum);
    elseif cl = c_Mmay and nNum >= 1;
      g(G_INGLETE) = num(nNum);
    elseif cl = c_d and nNum >= 1;
      if nNum = MAXNUM and lista >= 0;     // no caben todos: se vuelven a leer
        guionLee(pBuf : pos : lista : num(nNum));
      else;
        ponGuion(%addr(num) : nNum - 1 : num(nNum));
      endif;
    elseif cl = c_ri or cl = c_i;
      nNum = 0;
    elseif cl = c_gs;
      v = recurso(recursos : '/ExtGState' : pBuf : nomIni : nomFin);
      if v >= 0 and nivel > suelo and lim = TUB_SIN and nCam = 0 and corte = 0;
        if dato(v : '/SMask') >= 0;
          if not esNombre(dato(v : '/SMask') : '/None');
            gsSobra = gsMascaraSobra(pBuf : tam : pos : recursos);
          endif;
        endif;
      endif;
      if txN > 0 and dato(v : '/SMask') >= 0;
        txVuelca(*off : recursos : prof);
      endif;
      aplicaGs(v : recursos : prof);
      gsSobra = *off;

    // --- color
    elseif cl = c_g or cl = c_Gmay or cl = c_rg or cl = c_RmayGmay or cl = c_k or cl = c_Kmay;
      base = G_RELL;
      if cl = c_Gmay or cl = c_RmayGmay or cl = c_Kmay;
        base = G_TRAZ;
      endif;
      if not sinColor;
        v = E_RGB;
        if cl = c_g or cl = c_Gmay;
          v = E_GRIS;
        elseif cl = c_k or cl = c_Kmay;
          v = E_CMYK;
        endif;
        ponDispositivo(base : v : recursos : %addr(num) : nNum);
      endif;
    elseif cl = c_cs or cl = c_CmaySmay;
      base = G_RELL;
      if cl = c_CmaySmay;
        base = G_TRAZ;
      endif;
      if not sinColor;
        v = espacioNombre(pBuf : nomIni : nomFin);
        deEsp = -1;
        if v = E_NADA;
          deEsp = recurso(recursos : '/ColorSpace' : pBuf : nomIni : nomFin);
          v = espacio(deEsp : -1);
          if v = E_NADA;
            v = espacioCorto(pBuf : nomIni : nomFin);
          elseif deDisp;
            v = sustituto(v : recursos);
          endif;
        else;
          v = sustituto(v : recursos);
        endif;
        if v = E_NADA;                // PDFium se queda con el que hubiera
          avisa('un espacio de color que no esta o mal escrito');
        else;
          ponEspacio(base : v);
        endif;
        if v = E_CMYK and esNombre(elemento(deEsp : 1) : '/ICCBased');   // empieza sin tinta, no en negro
          for i = 1 to 4;
            num(i) = 0;
          endfor;
          ponColor(base : %addr(num) : 4);
        endif;
      endif;
    elseif cl = c_sc or cl = c_scn or cl = c_SmayCmay or cl = c_SmayCmayNmay;
      base = G_RELL;
      if cl = c_SmayCmay or cl = c_SmayCmayNmay;
        base = G_TRAZ;
      endif;
      if sinColor;
        nNum = 0;
      elseif nomFin > 0;
        v = patronEsp(base);
        g(base + C_ESP) = v;
        if nNum > 0 and v >= 0;    // patron sin color: el color va en el espacio de debajo
          g(base + C_ESP) = espacio(elemento(v : 2) : recursos);
          ponColor(base : %addr(num) : nNum);
          g(base + C_ESP) = v;
        endif;
        g(base + C_PAT) = recurso(recursos : '/Pattern' : pBuf : nomIni : nomFin);
        g(base) = baseApunta();
        if g(base + C_PAT) < 0;
          avisa('un patron que no esta en el PDF');
          patronNada(base : v);            // no pinta nada, hasta que se elija otro color
        elseif v >= 0;
          if numero(dato(aInt(g(base + C_PAT)) : '/PaintType') : 0) = 2 and sinMarca(elemento(v : 2) : recursos);
            patronNada(base : v);
          endif;
        endif;
      elseif nNum > 0;           // sin numeros no dice nada
        deHay(recursos);
        ponColor(base : %addr(num) : nNum);
      endif;

    // --- lo demas que pinta
    elseif cl = c_sh;
      if oculto = 0;
        fuAlfa = g(G_RELL + C_ALFA);
        if sombraPrepara(recurso(recursos : '/Shading' : pBuf : nomIni : nomFin) : %addr(g) : *off : recursos);
          if not sombraHilos() and not sombraAparte() and not sombraEntera();
            fuente = F_SOMBRA;
            if shTipo >= 4;
              fuente = F_CAPA;
            endif;
            pintaTodo();
          endif;
          quitaFuente();
        endif;
      endif;
    elseif cl = c_Dmayo;
      v = recurso(recursos : '/XObject' : pBuf : nomIni : nomFin);
      if not esNombre(dato(v : '/Subtype') : '/Form');
        if prEstado = PR_PUNTOS;
          suya = ptPinta(cl : recursos);
        endif;
        if prEstado <> PR_NADA;
          prEstado = PR_NO;
          leave;
        endif;
        gcVuelca();
      endif;
      if v < 0;
        nNum = 0;                // no esta en el PDF: no hay nada que dibujar
      elseif esNombre(dato(v : '/Subtype') : '/Form');
        formulario(v : recursos : prof);
      elseif esNombre(dato(v : '/Subtype') : '/PS');
        nNum = 0;                // solo para imprimir en PostScript
      elseif not esNombre(dato(v : '/Subtype') : '/Image');
        falla('~XObject no soportado');
      elseif oculto = 0 and seVe(dato(v : '/OC'));
        tapa = *off;
        if not papelTapa;
          tapa = papelImagen(v);
        endif;
        if pError = *null;
          pintaImagen(v : recursos);
          papelTapa = papelTapa or (tapa and imPuesta);
          papelYa();
        endif;
      endif;
    elseif cl = c_BmayImay;
      if lim < TUB_SIN;
        tuboAcaba(pBuf : tam);
        lim = TUB_SIN;
      endif;
      enLinea(pBuf : tam : pos : recursos);

    // --- marcas y compatibilidad
    elseif cl = c_BmayMmayCmay or cl = c_BmayDmayCmay;
      nMarca += 1;                         // las que no caben se cuentan, y se ven
      if nMarca <= 1024;
        marca(nMarca) = 0;
      endif;
      if cl = c_BmayDmayCmay and esTexto(pBuf : prIni : prFin : '/OC') and nMarca <= 1024;
        if not seVe(recurso(recursos : '/Properties' : pBuf : nomIni : nomFin));
          marca(nMarca) = 1;
          oculto += 1;
        endif;
      endif;
    elseif cl = c_EmayMmayCmay;
      if nMarca > 0;
        oculto -= %si(nMarca <= 1024 : marca(%min(nMarca : 1024)) : 0);
        nMarca -= 1;
      endif;
    elseif cl = c_MmayPmay or cl = c_DmayPmay;
      nNum = 0;

    // --- texto
    elseif cl = c_BmayTmay;
      textoEmpieza();
      enTex = *on;
      txEn = not hoja;
      txTodo = txMira(pBuf : tam : pos : recursos);
    elseif cl = c_EmayTmay;
      textoAcaba();
      enTex = *off;
      txEn = *off;
    elseif cl = c_Tmayc and nNum >= 1;
      g(G_TC) = num(nNum);
    elseif cl = c_Tmayw and nNum >= 1;
      g(G_TW) = num(nNum);
    elseif cl = c_Tmayz and nNum >= 1;
      g(G_TZ) = num(nNum) / 100;
    elseif cl = c_TmayLmay and nNum >= 1;
      g(G_TL) = num(nNum);
    elseif cl = c_Tmayr and nNum >= 1;
      g(G_TR) = num(nNum);
    elseif cl = c_Tmays and nNum >= 1;
      g(G_TS) = num(nNum);
    elseif cl = c_Tmayf and nNum >= 1;
      g(G_TFS) = num(nNum);
      g(G_TF) = fuenteNombre(recursos : pBuf + nomIni : %int(nomFin - nomIni));
    elseif cl = c_Tmayd and nNum >= 2;
      textoMueve(num(nNum - 1) : num(nNum));
    elseif cl = c_TmayDmay and nNum >= 2;
      g(G_TL) = -num(nNum);
      textoMueve(num(nNum - 1) : num(nNum));
    elseif cl = c_Tmaym and nNum >= 6;
      copia(%addr(mTm) : %addr(num) + (nNum - 6) * 8 : 48);
      copia(%addr(mTlm) : %addr(mTm) : 48);
    elseif cl = c_Tmayast;
      textoMueve(0 : -g(G_TL));
    elseif cl = c_Tmayj;
      muestraPieza(pBuf : caIni : caFin : recursos : prof);
    elseif cl = c_comilla or cl = c_comillas;
      if cl = c_comillas and nNum >= 2;
        g(G_TW) = num(nNum - 1);
        g(G_TC) = num(nNum);
      endif;
      textoMueve(0 : -g(G_TL));
      muestraPieza(pBuf : caIni : caFin : recursos : prof);
    elseif cl = c_TmayJmay;
      if lista >= 0;
        muestraLista(pBuf : tam : lista : recursos : prof);
      endif;
    elseif cl = c_d0;
      nNum = 0;
    elseif cl = c_d1;
      if enTipo3 > 0 and not sinColor;      // el color es el del texto, tambien el de los trazos
        copia(pG + G_TRAZ * 8 - 8 : pG + G_RELL * 8 - 8 : 56);      // con la matriz de su patron
        sinColor = *on;
      endif;
    endif;                       // lo que no es un operador se salta, como hacen todos
    if pError <> *null;
      perdona();
    endif;
    if suya;
      suya = *off;
      ptPintado();
    endif;
    if pinta > 0;
      hoGuarda(pinta = 2);
      pinta = 0;
      if hoMal;
        leave;
      endif;
    endif;
    nNum = 0;
    nomFin = 0;
    nomIni = 0;
    prFin = 0;
    prIni = 0;
    caFin = 0;
    caIni = 0;
    lista = -1;
    if lim < TUB_SIN;                 // lo que sigue mira hacia delante sin limite: solo con todo el contenido
      if pos >= vez and nCam = 0 and corte = 0 and not enTex and reEstado = 0 and not apuntando;
        if hoja or deHay(recursos) or not menudoVale(suelo);
          vez = pos + 65536;
        else;
          meCapasDe(recursos : *null : 0);
          meTuEmpieza(pBuf : pos);
          tuboAcaba(pBuf : tam);
          lim = TUB_SIN;
        endif;
      elseif (nCam >= largo and not apuntando) or reEstado = 2;
        tuboAcaba(pBuf : tam);
        lim = TUB_SIN;
      endif;
    endif;
    if pos >= vez and nCam = 0 and corte = 0 and not enTex and reEstado = 0 and not apuntando and not hoja and prEstado = PR_NADA;
      if deHay(recursos);        // los atajos no miran los recursos para rg y g
        vez = TUB_SIN;
      else;
        vez = menudo(pBuf : tam : pos : recursos : suelo);
        marcasMas(nMarca : %addr(marca));
      endif;
    endif;
    if nCam >= largo and not apuntando;              // un camino larguisimo: lo que falta, entre todos (camino.rpgle)
      largo = caLee(pBuf : tam : pos);
    endif;
    if reEstado = 2 and pos >= taSigue and nCam = 0 and corte = 0;    // muchos recortes seguidos (tandas.rpgle)
      if deHay(recursos);
        taSigue = TUB_SIN;
      else;
        taLee(pBuf : tam : pos);
      endif;
    endif;
  enddo;
  txCierra(recursos : prof);
  txEn = txAntI(1);
  txTodo = txAntI(2);
  txKo = txAntI(3);
  txSuma = txAntI(4);
  txHay = txAntI(5);
  for i = 1 to 5;
    txP(i) = txAnt(i);
  endfor;
  txCapa = txAnt(6);
  txForma = txAnt(7);
  if prof = 0 and (meHay > 0 or meTu);
    meEspera();                  // no ha hecho falta
    meLibera();
  endif;
  reCierra();
  franjasVuelca();
  if gcVirgen = *null or gcCapa <> gcVirgen;     // si no, las espera formulario()
    gcVuelca();
  endif;
  dow nivel > suelo;
    desapila();
  enddo;
  libera(rCx);
  libera(rCy);
  libera(rCm);
  rCx = coAnt(1);
  rCy = coAnt(2);
  rCm = coAnt(3);
  rN = nuAnt;
  rCap = caAnt;
  rHay = haAnt;
  copia(%addr(mTm) : %addr(teAnt) : 48);
  copia(%addr(mTlm) : %addr(teAnt) + 48 : 48);
  if foAnt > 0;
    elige(foAnt);
  endif;
  oculto = ocIni;
  nCam = 0;
  cuTope = CU_TOPE;
  cuGasta = 0;
  eiNoBuf = eiBuf;
  eiNoTam = eiAnt(1);
  eiNoPos = eiAnt(2);
  eiPegado = eiAnt(3);
end-proc;

// ------------------------------------------------------------------ anotaciones
dcl-s pgVuelta int(10);      // /Rotate de la pagina, de 0 a 270
dcl-proc anotaciones;
  dcl-pi *n;
    lista int(20) value;
  end-pi;
  dcl-s an    int(20);
  dcl-s ap    int(20);
  dcl-s i     int(10) inz(0);
  dcl-s marcas int(10);
  dcl-s rec1  float(8) dim(4);
  dcl-s caja  float(8) dim(4);
  dcl-s m     float(8) dim(6);
  dcl-s c     float(8) dim(4);
  dcl-s k     int(10);
  dcl-s x     float(8);
  dcl-s y     float(8);
  dcl-s u     float(8);
  dcl-s v     float(8);
  dcl-s q     int(20);
  dcl-s sig   int(20);
  dcl-s r     float(8) dim(6);
  dcl-s inventa ind;
  if not esLista(lista);
    return;
  endif;
  sig = lista;
  siHechas = 0;
  siLeidas = 0;
  pieza(pPdf : nPdf : sig);
  dow i < 1000000;
    perdona();                   // una que no se lee no se lleva a las demas
    if pError <> *null;
      leave;
    endif;
    i += 1;
    q = sig;
    if pieza(pPdf : nPdf : q) = T_CIERRAL;
      leave;
    endif;
    an = valor(sig);
    if not saltaValor(sig);
      leave;
    endif;
    if an < 0;
      iter;                      // una que ya no esta en el fichero: las demas, si
    endif;
    marcas = %int(aInt(numero(dato(an : '/F') : 0)));
    if %bitand(marcas : 34) <> 0 or esNombre(dato(an : '/Subtype') : '/Popup')
       or not seVe(dato(an : '/OC'));
      iter;                      // oculta, o no se ve en pantalla
    endif;
    ap = dato(dato(an : '/AP') : '/N');
    inventa = ap < 0 or siLeFalta(an : ap);
    if inventa;
      if numeros(dato(an : '/Rect') : %addr(rec1) : 4) <> 4;
        iter;
      endif;
      ap = siInventa(an : %addr(rec1));
    endif;
    if ap >= 0 and dato(ap : '/BBox') < 0 and dato(an : '/AS') >= 0;
      q = dato(an : '/AS');
      pieza(pPdf : nPdf : q);
      k = %int(tkFin - tkIni);
      q = tkIni;                 // dato() cambia tkIni: hay que guardarlo antes
      ap = recurso(dato(an : '/AP') : '/N' : pPdf : q : q + k);
    endif;
    if ap < 0 or numeros(dato(ap : '/BBox') : %addr(caja) : 4) <> 4
       or (not inventa and numeros(dato(an : '/Rect') : %addr(rec1) : 4) <> 4);
      iter;
    endif;
    m(1) = 1;
    m(2) = 0;
    m(3) = 0;
    m(4) = 1;
    m(5) = 0;
    m(6) = 0;
    numeros(dato(ap : '/Matrix') : %addr(m) : 6);
    c(1) = 1e30;
    c(2) = 1e30;
    c(3) = -1e30;
    c(4) = -1e30;
    for k = 0 to 3;
      x = caja(1 + 2 * %rem(k : 2));
      y = caja(2 + 2 * %div(k : 2));
      u = x * m(1) + y * m(3) + m(5);
      v = x * m(2) + y * m(4) + m(6);
      c(1) = %min(c(1) : u);
      c(2) = %min(c(2) : v);
      c(3) = %max(c(3) : u);
      c(4) = %max(c(4) : v);
    endfor;
    if not (c(3) > c(1)) or not (c(4) > c(2));
      iter;
    endif;
    m(1) = %abs(rec1(3) - rec1(1)) / (c(3) - c(1));
    m(4) = %abs(rec1(4) - rec1(2)) / (c(4) - c(2));
    m(2) = 0;
    m(3) = 0;
    m(5) = %min(rec1(1) : rec1(3)) - c(1) * m(1);
    m(6) = %min(rec1(2) : rec1(4)) - c(2) * m(4);
    if %bitand(marcas : 16) <> 0 and pgVuelta <> 0;    // NoRotate: derecha en pantalla, sin mover su esquina de arriba
      x = %min(rec1(1) : rec1(3));
      y = %max(rec1(2) : rec1(4));
      r(1) = %si(pgVuelta = 180 : -1 : 0);
      r(2) = %si(pgVuelta = 90 : 1 : %si(pgVuelta = 270 : -1 : 0));
      r(3) = -r(2);
      r(4) = r(1);
      r(5) = x - x * r(1) - y * r(3);
      r(6) = y - x * r(2) - y * r(4);
      multiplica(%addr(m) : %addr(r) : %addr(m));
    endif;
    perdona();                   // algo suyo que no se lee (/F, /OC...) no quita que se dibuje
    if apila();
      multiplica(%addr(m) : %addr(g) : %addr(g));
      if inventa;
        x = entre(numero(dato(an : '/CA') : 1) : 0 : 1);
        g(G_RELL + C_ALFA) = x;
        g(G_TRAZ + C_ALFA) = x;
        g(G_FUSION) = %si(esNombre(dato(an : '/Subtype') : '/Highlight') : 1 : 0);
      endif;
      formulario(ap : %si(inventa : siRec : -1) : 0);
      desapila();
      perdona();
    endif;
  enddo;
end-proc;

// Un stream que acaba en un filtro de imagen da pixeles, no operadores: entre los trozos de un contenido no dice nada
dcl-proc daPixeles;
  dcl-pi *n ind;
    dic int(20) value;
  end-pi;
  dcl-s f int(20);
  dcl-s u int(20);
  dcl-s i int(10);
  f = dato(dic : '/Filter');
  if f < 0;
    return *off;
  endif;
  if esLista(f);
    u = -1;
    for i = 1 to 16;
      if elemento(f : i) < 0;
        leave;
      endif;
      u = elemento(f : i);
    endfor;
    f = u;
  endif;
  return f >= 0 and (esNombre(f : '/JBIG2Decode') or esNombre(f : '/CCITTFaxDecode') or esNombre(f : '/CCF')
         or esNombre(f : '/DCTDecode') or esNombre(f : '/DCT') or esNombre(f : '/JPXDecode'));
end-proc;

// Une los trozos de /Contents (separados por un salto de linea)
dcl-proc leeContenido;
  dcl-pi *n pointer;
    pos int(20) value;
    tam int(20);
  end-pi;
  dcl-s q     int(20);
  dcl-s v     int(20);
  dcl-s ini   int(20);
  dcl-s todo  pointer;
  dcl-s parte pointer;
  dcl-s p     pointer;
  dcl-s n     int(20);
  dcl-s cap   int(20) inz(1);
  dcl-s b     uns(3) dim(1) based(todo);
  dcl-s dePega ind inz(*off);          // algun trozo no era contenido
  dcl-s vAnt  int(20) inz(-1);         // el trozo anterior, y donde ha quedado
  dcl-s iAnt  int(20) inz(0);
  dcl-c MAXTODO 4294967296;
  tam = 0;
  todo = reserva(1);
  if pos < 0;
    return todo;
  endif;
  q = pos;
  if pieza(pPdf : nPdf : q) = T_ABRED;
    if tuboEmpieza(pos : todo : 0);
      return fpTodo;
    endif;
    libera(todo);
    return leeOperadores(pos : tam);
  endif;
  if tkFin - tkIni <> 1;               // ni un stream ni una lista: no dice nada
    return todo;
  endif;
  if tuboSolapa(q);
    libera(todo);
    return fpTodo;
  endif;
  dow *on;
    if tam > MAXTODO;
      falla('contenido demasiado grande');
      return *null;
    endif;
    v = q;
    if pieza(pPdf : nPdf : v) = T_CIERRAL;
      if dePega and tam = 0;
        falla('~/Contents sin nada que se pueda leer');
      endif;
      return todo;
    endif;
    v = valor(q);
    if not saltaValor(q);
      return todo;                     // la lista no acaba bien: vale lo leido
    endif;
    if v < 0;
      iter;                            // un trozo que no esta en el fichero
    endif;
    if daPixeles(v);
      dePega = *on;
      iter;
    endif;
    if v = vAnt;                       // el mismo otra vez: se copia
      n = tam - iAnt;
      if tam + n > cap;
        cap = (tam + n) * 2;
        p = amplia(todo : cap);
        if p = *null;
          falla('no hay memoria para el contenido');
          return *null;
        endif;
        todo = p;
      endif;
      copia(todo + tam : todo + iAnt : n);
      iAnt = tam;
      tam += n;
      iter;
    endif;
    vAnt = v;
    iAnt = tam;
    ini = q;
    if pieza(pPdf : nPdf : ini) = T_CIERRAL;
      if tuboEmpieza(v : todo : tam);
        return fpTodo;
      endif;
    endif;
    ini = sitioStream(v : n);          // si es enorme, se descomprime con sitio delante para los anteriores
    parte = *null;
    if ini >= 0 and tam <= n;
      parte = streamHilos(v : ini : n : tam);
    endif;
    if parte <> *null;
      copia(parte : todo : tam);
      libera(todo);
      todo = amplia(parte : tam + n + 1);
      if todo = *null;
        falla('no hay memoria para el contenido');
        return *null;
      endif;
      tam += n + 1;
      cap = tam;
      b(tam) = 10;
      iter;
    endif;
    parte = leeOperadores(v : n);
    if parte = *null;
      perdona();
      if pError <> *null;
        return *null;
      endif;
      iter;                            // los demas trozos, si
    endif;
    if tam = 0 and n >= 1048576;   // el primero, si es grande, se queda donde esta, con sitio para los demas
      libera(todo);
      cap = (n + 1) * 2;
      todo = amplia(parte : cap);
      if todo = *null;
        falla('no hay memoria para el contenido');
        return *null;
      endif;
      tam = n + 1;
      b(tam) = 10;
      iter;
    endif;
    if tam + n + 1 > cap;          // al doble, para no copiarlo todo con cada trozo
      cap = (tam + n + 1) * 2;
      p = amplia(todo : cap);
      if p = *null;
        falla('no hay memoria para el contenido');
        return *null;
      endif;
      todo = p;
    endif;
    copia(todo + tam : parte : n);
    tam += n + 1;
    b(tam) = 10;
    libera(parte);
  enddo;
  return todo;
end-proc;


dcl-s pImCabe pointer;       // sitio para pImagen, y cuanto
dcl-s imCabe  int(20);

// La pagina es un grupo aislado: empieza transparente, y el papel se pone al final (ISO 32000-1, 11.4.7). Donde no hay nada
// pintado, los modos de fusion no actuan. Solo se nota si algo se funde sin que la pagina haya pintado antes su fondo, y es
// raro: se empieza sobre blanco, salvo que la pagina avise (papelPronto), y si pasa eso (papelMira) la capa pasa a ser transparente
// (lienzo.rpgle). Si ya habia algo mezclado con el blanco, se vuelve a empezar.
dcl-s papelAparte ind;       // ya es transparente
dcl-s papelTapa   ind;       // algo opaco cubre toda la pagina: el papel no se ve
dcl-s papelPide   ind;

// Antes de un operador que pinta
dcl-proc papelMira;
  dcl-pi *n;
    cl int(20) value;
  end-pi;
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  dcl-s cm uns(3) dim(1) based(pCm);
  dcl-s i  int(20);
  dcl-s x  float(8);
  dcl-s y  float(8);
  dcl-s px float(8) dim(4);
  dcl-s py float(8) dim(4);
  dcl-s n  int(10) inz(0);
  dcl-s vuelto ind inz(*off);
  if oculto > 0 or apuntando;
    return;
  endif;
  if g(G_FUSION) > 1;        // con Multiply da lo mismo que haya un blanco o que no haya nada
    if papelAparte;
      return;
    endif;
    if pCapa = liCapa or (fondoPara = pCapa and pFondo <> *null);
      papelQuita();
    endif;
    return;
  endif;
  if pCapa <> liCapa or nCam < 4 or nCam > 6 or not (cl = c_f or cl = c_Fmay or cl = c_fast)
     or g(G_RELL + C_ALFA) <> 1 or g(G_RELL + C_PAT) >= 0 or g(G_RELL + C_ESP) = E_PATRON or capaKo
     or apN > 0 or reEstado > 0          // un recorte que aun no se ha aplicado
     or pRecorte(nivel) <> *null or pSuave(nivel) <> *null
     or g(G_REC + 1) > 0 or g(G_REC + 2) > 0 or g(G_REC + 3) < ancho or g(G_REC + 4) < alto;
    return;
  endif;
  // cuatro lados rectos que contienen la pagina
  for i = 1 to nCam;
    if cm(i) = 3;
      iter;
    endif;
    if cm(i) > 3 or (cm(i) = 1 and i > 1);
      return;
    endif;
    x = cx(i) * g(1) + cy(i) * g(3) + g(5);
    y = cx(i) * g(2) + cy(i) * g(4) + g(6);
    if n > 0;
      if x = px(n) and y = py(n);
        iter;
      elseif x = px(1) and y = py(1);
        vuelto = *on;                    // de vuelta al principio: ya no puede haber mas
        iter;
      endif;
    endif;
    if n = 4 or vuelto;
      return;
    endif;
    n += 1;
    px(n) = x;
    py(n) = y;
  endfor;
  papelTapa = n = 4 and cuatroTapan(%addr(px) : %addr(py));
  papelYa();
end-proc;

// Si algo ha tapado la pagina entera, el papel se puede poner ya, y lo demas va como en una pagina corriente
dcl-proc papelYa;
  if papelTapa and liVacio = 0;
    liPapel();
  endif;
end-proc;

// Hay en los estados graficos de la pagina alguna fusion que se note con el papel? No hace falta acertar: si no se ve aqui, ya lo
// vera papelMira. Mirar tambien en los formularios costaba mas de lo que ahorraba.
dcl-proc papelPronto;
  dcl-pi *n ind;
  end-pi;
  dcl-s q int(20);
  dcl-s v int(20);
  dcl-s i int(10);
  q = dato(pgRecursos : '/ExtGState');
  if q < 0;
    return *off;
  endif;
  if pieza(pPdf : nPdf : q) <> T_ABRED;
    return *off;
  endif;
  for i = 1 to 100;
    if pieza(pPdf : nPdf : q) <> T_NOMBRE;
      leave;
    endif;
    v = dato(valor(q) : '/BM');
    if v >= 0;
      if modoFusion(v) > 1;
        return *on;
      endif;
    endif;
    if not saltaValor(q);
      leave;
    endif;
  endfor;
  return *off;
end-proc;

dcl-proc papelQuita;
  if liQuitaPapel();
    papelAparte = *on;
    return;
  endif;
  papelPide = *on;
  falla('hay que poner el papel al final');
end-proc;

// La pagina entera cae dentro de esos cuatro puntos, seguidos? Si giran todos hacia el mismo lado, es convexo
dcl-proc cuatroTapan;
  dcl-pi *n ind;
    pX pointer value;
    pY pointer value;
  end-pi;
  dcl-s x  float(8) dim(4) based(pX);
  dcl-s y  float(8) dim(4) based(pY);
  dcl-s i  int(10);
  dcl-s j  int(10);
  dcl-s k  int(10);
  dcl-s s  float(8);
  dcl-s dx float(8);
  dcl-s dy float(8);
  dcl-s v  float(8);
  s = (x(2) - x(1)) * (y(3) - y(2)) - (y(2) - y(1)) * (x(3) - x(2));
  if not (%abs(s) > 0);
    return *off;
  endif;
  s = %si(s > 0 : 1 : -1);
  for i = 1 to 4;
    j = %rem(i : 4) + 1;
    k = %rem(j : 4) + 1;
    dx = x(j) - x(i);
    dy = y(j) - y(i);
    if not (s * (dx * (y(k) - y(j)) - dy * (x(k) - x(j))) > 0);
      return *off;
    endif;
    v = %min(0 : s * dx * alto) + %min(0 : -s * dy * ancho) + s * (dy * x(i) - dx * y(i));      // la esquina peor
    if not (v >= -0.001 * (%abs(dx) + %abs(dy)));
      return *off;
    endif;
  endfor;
  return *on;
end-proc;

// Antes de un grupo que cuesta: si luego puede fundirse algo con el papel, mejor pasar ya a la capa transparente que dibujarlo
// dos veces. *off si hay que volver a empezar.
dcl-proc papelPesado;
  dcl-pi *n ind;
  end-pi;
  if pCapa <> liCapa or papelAparte or papelTapa;
    return *on;
  endif;
  if usaFusion(pgRecursos : 0) = UF_SI;
    papelQuita();
  endif;
  return pError = *null;
end-proc;

// Una imagen en la pagina, antes de pintarla: tapara la pagina, y el papel no se vera? Si no, y es enorme y luego puede
// fundirse algo, mejor pasar ya a la capa transparente que descomprimirla dos veces.
dcl-proc papelImagen;
  dcl-pi *n ind;
    im int(20) value;
  end-pi;
  dcl-s x float(8) dim(4);
  dcl-s y float(8) dim(4);
  if pCapa <> liCapa or oculto > 0 or apuntando;
    return *off;
  endif;
  if g(G_RELL + C_ALFA) = 1 and g(G_FUSION) <= 1 and not capaKo and apN = 0 and reEstado = 0 and pRecorte(nivel) = *null and pSuave(nivel) = *null
     and g(G_REC + 1) <= 0 and g(G_REC + 2) <= 0 and g(G_REC + 3) >= ancho and g(G_REC + 4) >= alto;
    x(1) = g(5);
    y(1) = g(6);
    x(2) = g(5) + g(1);
    y(2) = g(6) + g(2);
    x(3) = g(5) + g(1) + g(3);
    y(3) = g(6) + g(2) + g(4);
    x(4) = g(5) + g(3);
    y(4) = g(6) + g(4);
    if cuatroTapan(%addr(x) : %addr(y));
      if dato(im : '/SMask') < 0 and dato(im : '/Mask') < 0 and not esVerdad(dato(im : '/ImageMask') : *off)
         and dato(im : '/SMaskInData') < 0;
        return *on;
      endif;
    endif;
  endif;
  if numero(dato(im : '/Width') : 0) * numero(dato(im : '/Height') : 0) >= GZMINPIX and not papelAparte and usaFusion(pgRecursos : 0) = UF_SI;
    papelQuita();
  endif;
  return *off;
end-proc;

// Dibuja la pagina en pImagen, que vale hasta la siguiente. *off si hay error.
dcl-proc dibuja;
  dcl-pi *n ind;
    cual int(20) value;
    lado int(10) value;
  end-pi;
  dcl-s bien ind;
  dcl-s vez  int(10);
  papelAparte = *off;
  fmPie = pilaVa();
  for vez = 1 to 3;
    papelPide = *off;
    fuPide = *off;
    bien = dibujaUna(cual : lado);
    if fuPide;
      vaciaFuentes();
    elseif papelPide;
      papelAparte = *on;
    else;
      leave;
    endif;
    pError = *null;
  endfor;
  return bien;
end-proc;

dcl-proc dibujaUna;
  dcl-pi *n ind;
    cual int(20) value;
    lado int(10) value;
  end-pi;
  dcl-s caja  float(8) dim(4);
  dcl-s corte float(8) dim(4);
  dcl-s x     int(20);
  dcl-s i     int(20);
  dcl-s tam   int(20);
  dcl-s datos pointer;
  dcl-s giro  int(10);
  dcl-s t     float(8);
  dcl-s sx    float(8);
  dcl-s sy    float(8);
  dcl-s uu    float(8);
  dcl-s nueva ind;
  biAcaba();
  pImagen = *null;
  fuPagina();
  fGasto = 0;
  tiGasto = 0;
  ufEmpieza();
  contornosDePagina();
  eiPagina();
  liberaPendiente();
  if not fpVivo;
    fpSuelta(0);
  endif;
  if not buscaPagina(cual);
    falla('no encuentro la pagina');
    return *off;
  endif;
  if pgCaja >= 0 and numeros(pgCaja : %addr(caja) : 4) <> 4;
    pgCaja = -1;
  endif;
  if pgCaja < 0 or caja(1) = caja(3) or caja(2) = caja(4);    // no la hay, o esta vacia: tamano carta
    caja(1) = 0;
    caja(2) = 0;
    caja(3) = 612;
    caja(4) = 792;
  endif;
  if pgCorte >= 0 and numeros(pgCorte : %addr(corte) : 4) = 4;
    for i = 1 to 2;
      t = %max(%min(caja(i) : caja(i + 2)) : %min(corte(i) : corte(i + 2)));
      caja(i + 2) = %min(%max(caja(i) : caja(i + 2)) : %max(corte(i) : corte(i + 2)));
      caja(i) = t;
    endfor;
    if pgCaja >= 0 and (caja(3) <= caja(1) or caja(4) <= caja(2));
      numeros(pgCaja : %addr(caja) : 4);
    endif;
  endif;
  for i = 1 to 2;
    if caja(i) > caja(i + 2);
      t = caja(i);
      caja(i) = caja(i + 2);
      caja(i + 2) = t;
    endif;
  endfor;
  giro = %rem(aInt(numero(pgGiro : 0)) : 360);
  if giro < 0;
    giro += 360;
  endif;
  giro -= %rem(giro : 90);             // tiene que ser multiplo de 90
  pgVuelta = giro;
  ptAncho = caja(3) - caja(1);
  ptAlto = caja(4) - caja(2);
  if giro = 90 or giro = 270;
    t = ptAncho;
    ptAncho = ptAlto;
    ptAlto = t;
  endif;
  if not (ptAncho > 0 and ptAlto > 0 and ptAncho < 1000000000.0 and ptAlto < 1000000000.0);
    falla('pagina sin tamano');
    return *off;
  endif;
  if ptAncho >= ptAlto;
    ancho = lado;
    alto = %int(lado * ptAlto / ptAncho + 0.5);
  else;
    alto = lado;
    ancho = %int(lado * ptAncho / ptAlto + 0.5);
  endif;
  ancho = %max(ancho : 1);
  alto = %max(alto : 1);
  // la misma escala a lo ancho y a lo alto: el lado menor se redondea a pixeles, y ajustarlo deformaba el dibujo
  sx = lado / %max(ptAncho : ptAlto);
  sy = sx;

  nivel = 1;
  pG = %addr(estados);
  pRecorte(1) = *null;
  pSuave(1) = *null;
  esMio(1) = *off;
  suaveMio(1) = *off;
  nMias = 0;
  apEstrena();
  capaKo = *off;
  grAlfa = 1;
  pvGasto = 0;
  fmDeMas = 0;
  sinColor = *off;
  oculto = 0;
  for i = 1 to NE;
    g(i) = 0;
  endfor;
  estadoInicial();
  if giro = 0;
    g(1) = sx;
    g(4) = -sy;
    g(5) = -caja(1) * sx;
    g(6) = caja(4) * sy;
  elseif giro = 90;
    g(2) = sy;
    g(3) = sx;
    g(5) = -caja(2) * sx;
    g(6) = -caja(1) * sy;
  elseif giro = 180;
    g(1) = -sx;
    g(4) = sy;
    g(5) = caja(3) * sx;
    g(6) = -caja(2) * sy;
  else;
    g(2) = -sy;
    g(3) = -sx;
    g(5) = caja(4) * sx;
    g(6) = caja(3) * sy;
  endif;
  copia(%addr(pgBase) : %addr(g) : 48);
  pgCruza = giro = 90 or giro = 270;
  pgEsq(1) = %si(giro < 180 : caja(1) : caja(3));
  pgEsq(2) = %si(giro = 0 or giro = 270 : caja(4) : caja(2));
  pgHacia(1) = %si(giro < 180 : 1 : -1);
  pgHacia(2) = %si(giro = 0 or giro = 270 : -1 : 1);
  pgPuntos = %max(ptAncho : ptAlto);
  pgPix = lado;
  uu = numero(dato(pgPos : '/UserUnit') : 1);
  ptAncho *= uu;
  ptAlto *= uu;
  g(G_REC + 1) = 0;
  g(G_REC + 2) = 0;
  g(G_REC + 3) = ancho;
  g(G_REC + 4) = alto;

  copia(%addr(matBase) : %addr(g) : 48);
  meFallos = 0;
  meSalto = 65536;

  tam = ancho;
  tam = tam * alto;
  nueva = tam * 3 > imCabe;            // la de la pagina anterior vale
  if nueva;
    libera(pImCabe);
    imCabe = tam * 3;
    pImCabe = reserva(imCabe);
  endif;
  pImagen = pImCabe;
  if pImagen = *null;
    imCabe = 0;
  elseif nueva;
    biEmpieza();
  endif;
  capasFuera(CA_GRANDE);
  vaciaTexturas();
  msGasto = 0;
  soGasto = 0;
  vaciaLosas();
  vaciaCeldillas();
  vaciaGuiones();
  baN = 0;
  pCapa = liNueva();
  quN = 0;
  quNAri = 0;
  frN = 0;                             // si la de antes acabo en un error
  frIni = 0;
  coLibre = *off;
  for i = 1 to %div(alto - 1 : FILASB) + 1;
    quHecho(i) = 0;
  endfor;
  msNoBuf = *null;
  foGasto = 0;
  libera(pCob);
  libera(pFila);
  pCob = reservaCeros(ancho + 2 : 4);
  pFila = reservaCeros(ancho + 2 : 16);
  if pImagen = *null or pCapa = *null or pCob = *null or pFila = *null;
    biRecoge();
    falla('no hay memoria para la imagen');
    return *off;
  endif;
  papelTapa = *off;
  datos = leeContenido(dato(pgPos : '/Contents') : x);
  perdona();
  papelAparte = papelAparte or papelPronto();
  if papelAparte;
    liVacio = 0;
  endif;
  if datos <> *null;
    tubDic = %si(fpVivo : tubDic : -1);
    if apila();                  // lo que deje cambiado el contenido no va con las anotaciones
      contenido(datos : x : pgRecursos : 0);
      perdona();
      desapila();
    endif;
    if tubDic < 0;
      liberaLuego(datos : x);
    else;
      if fpVivo;                     // se ha dejado a medias, por un error
        tubBuf = fpTermina(tubTam);
      endif;
      liberaLuego(tubBuf : tubTam);
      libera(tubIni);
      tubDic = -1;
    endif;
  endif;
  if liVacio = 0;
    franjasVuelca();
    gcVuelca();
    if pError = *null;
      liPapel();
    endif;
  endif;
  perdona();
  papelTapa = *on;                     // las anotaciones se ponen con el papel ya debajo, como en PDFium
  if pError = *null;
    anotaciones(dato(pgPos : '/Annots'));
  endif;
  perdona();                           // sin esto, lo ya pintado no pasaba a bytes y salia lo que hubiera en la memoria
  biRecoge();
  if pError = *null;
    if not colaAcaba();
      obra(OB_BYTES : 0 : alto : liPorPasar() : 16);
    endif;
  endif;
  dow nivel > 1;
    desapila();
  enddo;
  desapila();
  liAcaba();
  pCapa = *null;
  perdona();
  return pError = *null;
end-proc;
