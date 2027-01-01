**FREE
// Fiuu-Boom: grupos de transparencia repetidos. Un grupo aislado no ve lo que tiene debajo, asi que
// su dibujo solo depende de su contenido, del estado que hereda y de su tamano: si una pagina repite
// grupos dentro de grupos hasta no poder dibujarlos uno a uno, cada uno se dibuja una vez por tamano,
// en una textura de su /BBox, y las demas veces se coloca con su matriz.
// Un formulario corriente (una hoja) que se repite dentro de esas texturas no es un grupo: lo que pinta se funde pieza a
// pieza. Si son pocas y sencillas, cada una se guarda en una textura propia, y al repetirlo se colocan una tras otra, con
// la opacidad y el modo de fusion de cada vez.
// El primer grupo, y todo lo demas, se dibuja como siempre, en la pagina. Salvo si va girado y no lleva mas que grupos de
// grupos, cada uno la mitad que el que lo lleva: ver grupoPrimero.
// Las medidas (lados en potencias de dos, cuatro muestras por lado, copias interpoladas) son las mismas con que la arena calculaba su
// respuesta hasta el 28-12-2026, y a proposito: con tantas fusiones una encima de otra, el color medio depende de ellas. La de ahora
// funde punto a punto, y con estas medidas se queda mas cerca de ella que con las de antes. No se mira que documento es.
// Los que llevan dentro modos de fusion no lineales van antes por puntos.rpgle, que tambien lo hace asi, y aqui solo si alli no se puede.

dcl-c MINPESO   1000;        // formularios que tiene que abarcar un grupo para guardar los de dentro
dcl-c MINTEX    128;
dcl-c MINHONDO  64;          // si lo mas hondo no llega a un pixel: ver ladoMinimo
dcl-c MINSOMBRA 512;         // de una hoja con sombreados, que se calculan en un punto por texel: luego se reduce
dcl-c MAXTEX    4096;
dcl-c TEXELS    1.25;         // por texel de la textura en que se coloca, si la pagina lleva pocas muestras: con uno justo, borroso
dcl-c MAXTEXTOT 40000000;    // texeles en total
dcl-c TOPETEX      256;
dcl-c NMIP      13;

dcl-s guardando ind;         // dentro de un grupo que repite mucho
dcl-s ladoMin   float(8) inz(MINTEX);   // de una textura, en lo que se esta dibujando
dcl-s texeles   float(8) inz(1);   // por texel, en esta pagina: 1 o TEXELS (ver muestrasLado)
dcl-c PR_NADA   0;
dcl-c PR_MIRA   1;           // que lleva? No se dibuja
dcl-c PR_APUNTA 2;           // se apunta lo que coloca
dcl-c PR_NO     3;           // no vale
dcl-c PR_PUNTOS 4;           // se apunta para puntos.rpgle
dcl-c PR_VECES  8;
dcl-c PR_NIVELES 4;          // grupos dentro de grupos que tiene que llevar
dcl-s prEstado  int(10);     // si lo que se interpreta es el contenido del de grupoPrimero
dcl-s prGrupos  int(10);     // los que coloca
dcl-s prAncho   float(8);    // lo que mide
dcl-s prAlto    float(8);
dcl-s prDentro  ind;         // se esta dibujando el, o alguno de los que lleva
dcl-s prTirada  int(20);     // el ultimo que hizo una textura enorme y se tiro, y el que la conserva
dcl-s prQueda   int(20);
dcl-s prMedias  int(20);     // texeles de las que estan a medias: en txTotal solo cuentan las acabadas
dcl-s prRinde   ind;         // ha faltado sitio o memoria: se deja a medias, con un error que solo ve grupoPrimero

// ------------------------------------------------------------------ contenidos ya descomprimidos
// Los primeros formularios pequenos de la pagina se guardan, por si se repiten.
dcl-c TOPEFORM 64;
dcl-c MAXFORM  1048576;
dcl-s hayForms int(10);
dcl-s fcXo     int(20) dim(TOPEFORM);
dcl-s fcDatos  pointer dim(TOPEFORM);
dcl-s fcTam    int(20) dim(TOPEFORM);

dcl-proc leeForm;            // como leeStream, pero se devuelve con sueltaForm
  dcl-pi *n pointer;
    xo  int(20) value;
    tam int(20);
  end-pi;
  dcl-s i     int(10);
  dcl-s datos pointer;
  for i = 1 to hayForms;
    if fcXo(i) = xo;
      tam = fcTam(i);
      return fcDatos(i);
    endif;
  endfor;
  datos = leeOperadores(xo : tam);
  if datos <> *null and tam <= MAXFORM and hayForms < TOPEFORM;
    hayForms += 1;
    fcXo(hayForms) = xo;
    fcDatos(hayForms) = datos;
    fcTam(hayForms) = tam;
  endif;
  return datos;
end-proc;

dcl-proc sueltaForm;
  dcl-pi *n;
    datos pointer value;
  end-pi;
  dcl-s i int(10);
  for i = 1 to hayForms;
    if fcDatos(i) = datos;
      return;
    endif;
  endfor;
  libera(datos);
end-proc;

// ------------------------------------------------------------------ cuanto abarca un formulario
dcl-c TOPEPESO 512;
dcl-s hayPesos   int(10);
dcl-s pesoXo   int(20) dim(TOPEPESO);
dcl-s pesoVal  float(8) dim(TOPEPESO);
dcl-s pesoNiv  int(10) dim(TOPEPESO);    // cuantos grupos aislados lleva, uno dentro de otro
dcl-s pesoHondo int(10);                 // los del ultimo que se ha pesado

// Formularios que se dibujan al dibujar xo, el incluido. Es una estimacion: solo sirve para elegir.
dcl-proc peso;
  dcl-pi *n float(8);
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s i     int(10);
  dcl-s mio   int(10);
  dcl-s datos pointer;
  dcl-s tam   int(20);
  dcl-s b     uns(3) dim(1) based(datos);
  dcl-s pos   int(20);
  dcl-s ini   int(20);
  dcl-s fin   int(20);
  dcl-s v     int(20);
  dcl-s total float(8) inz(1);
  dcl-s niv   int(10) inz(0);
  dcl-s suyo  int(10) inz(0);
  if esVerdad(dato(dato(xo : '/Group') : '/I') : *off);
    suyo = 1;
  endif;
  pesoHondo = suyo;
  for i = 1 to hayPesos;
    if pesoXo(i) = xo;
      pesoHondo = pesoNiv(i);
      return pesoVal(i);
    endif;
  endfor;
  if dato(xo : '/Resources') >= 0;
    recursos = dato(xo : '/Resources');
  endif;
  if prof > 20 or hayPesos >= TOPEPESO or dato(recursos : '/XObject') < 0;
    return 1;
  endif;
  hayPesos += 1;
  mio = hayPesos;
  pesoXo(mio) = xo;
  pesoNiv(mio) = suyo;
  pesoVal(mio) = 1;              // si se llama a si mismo, no se sigue
  datos = leeForm(xo : tam);
  if datos = *null;
    if not grave();
      pError = *null;            // si se ve, ya fallara al dibujarlo
    endif;
    return 1;
  endif;
  // Se buscan los «Do» sin leer lo demas, y de ahi hacia atras su nombre
  for pos = 3 to tam - 1;
    if b(pos + 1) <> 111;
      iter;
    endif;
    if b(pos) <> 68 or not esBlanco(b(pos - 1));
      iter;
    endif;
    if pos + 1 < tam;
      if not esBlanco(b(pos + 2)) and not esDelim(b(pos + 2));
        iter;
      endif;
    endif;
    fin = pos - 2;
    dow fin > 0 and esBlanco(b(%max(fin : 1)));
      fin -= 1;
    enddo;
    ini = fin;
    dow ini > 0 and fin - ini < 250 and not esBlanco(b(%max(ini : 1))) and b(%max(ini : 1)) <> 47;
      ini -= 1;
    enddo;
    if ini < 1;
      iter;
    endif;
    if b(ini) = 47;
      v = recurso(recursos : '/XObject' : datos : ini - 1 : fin);
      if v >= 0 and esNombre(dato(v : '/Subtype') : '/Form');
        total += peso(v : recursos : prof + 1);
        niv = %int(%max(niv : pesoHondo));
      endif;
    endif;
  endfor;
  sueltaForm(datos);
  total = %min(total : 1e30);
  pesoVal(mio) = total;
  pesoHondo = niv + suyo;
  pesoNiv(mio) = pesoHondo;
  return total;
end-proc;

// ------------------------------------------------------------------ texturas
// Cada nivel es una imagen r g b a (multiplicados por a) de 16 bits, con un borde de un texel
// transparente alrededor; el siguiente mide la mitad.
dcl-s nTex     int(10);
dcl-s txTotal  int(20);
dcl-s txXo     int(20) dim(TOPETEX);
dcl-s txRec    int(20) dim(TOPETEX);
dcl-s txAncho  int(10) dim(TOPETEX);
dcl-s txAlto   int(10) dim(TOPETEX);
dcl-s txTinta  ind dim(TOPETEX);             // sinColor
dcl-s txEstado pointer dim(TOPETEX);         // estado que heredo
dcl-s txMip    pointer dim(3328);         // TOPETEX x NMIP
dcl-s txBloq  pointer dim(TOPETEX);         // la misma, como la lee puntos.rpgle, o *null
dcl-s txPartes int(10) dim(TOPETEX);         // texturas de este dibujo, contando esta: 1 si es un grupo, 0 si no es la primera
dcl-s txTrazo  ind dim(TOPETEX);             // la pieza es un trazo: su opacidad es /CA

dcl-c MAXPARTES 4;                           // piezas de una hoja
dcl-s hoDentro ind;                          // se esta dibujando una hoja: lo que lleven sus patrones no se guarda
dcl-s hoToca   ind;                          // el contenido que se va a interpretar es el de una hoja
dcl-s hoMal    ind;                          // no vale: hay que dibujarla cada vez
dcl-s hoPrim   int(10);                      // sus texturas: primera y cuantas
dcl-s hoN      int(10);
dcl-s hoXo     int(20);
dcl-s hoRec    int(20);
dcl-s hoNo     int(20) dim(TOPETEX);         // las que no valen
dcl-s nHoNo    int(10);

dcl-proc vaciaTexturas;      // entre paginas
  dcl-s i int(10);
  ptVacia();
  for i = 1 to hayForms;
    libera(fcDatos(i));
  endfor;
  hayForms = 0;
  for i = 1 to nTex;
    libera(txBloq(i));
    txBloq(i) = *null;
    libera(txEstado(i));
  endfor;
  for i = 1 to nTex * NMIP;
    libera(txMip(i));
    txMip(i) = *null;
  endfor;
  nTex = 0;
  prTirada = 0;
  prQueda = 0;
  txTotal = 0;
  hayPesos = 0;
  nHoNo = 0;
  hoToca = *off;
  hoDentro = *off;
  guardando = *off;
  prEstado = PR_NADA;
  prDentro = *off;
  prMedias = 0;
  enTextura = *off;
  gcN = 0;
  gcVirgen = *null;
  gcSobre = *null;
  gcTex = *null;
  gzUnicaIni = -1;
  for i = 1 to 16;
    gzPix(i) = 0;
  endfor;
end-proc;

// Estados iguales, sin contar la matriz, el recorte, lo que se aplica al grupo entero ni de donde viene un patron heredado
dcl-proc mismoEstado;
  dcl-pi *n ind;
    pA pointer value;
  end-pi;
  dcl-s a float(8) dim(NE) based(pA);
  dcl-s i int(10);
  for i = 11 to NE;
    if a(i) <> g(i) and i <> G_FUSION and i <> G_RELL + C_ALFA and i <> G_TRAZ + C_ALFA and i <> G_RELL and i <> G_TRAZ;
      return *off;
    endif;
  endfor;
  return *on;
end-proc;

// Da de alta una textura del tamano de la capa activa, con su borde. Con el estado que heredo ya en g. *off si no cabe.
dcl-proc altaTextura;
  dcl-pi *n ind;
    tex  pointer value;
    xo   int(20) value;
    rec1 int(20) value;
    w    int(10) value;
    h    int(10) value;
  end-pi;
  dcl-s i int(10);
  if nTex >= TOPETEX;
    return *off;
  endif;
  i = nTex + 1;
  txEstado(i) = reserva(512);
  if txEstado(i) = *null;
    falla('no hay memoria para un grupo');
    return *off;
  endif;
  nTex = i;
  txMip((i - 1) * NMIP + 1) = tex;
  copia(txEstado(i) : %addr(g) : 512);
  txXo(i) = xo;
  txRec(i) = rec1;
  txAncho(i) = w;
  txAlto(i) = h;
  txTinta(i) = sinColor;
  txPartes(i) = 1;
  txTrazo(i) = *off;
  txTotal += aEnt64(w + 2) * (h + 2);
  return *on;
end-proc;

// Que hace un operador en una hoja: 0 nada que se vea, 1 pinta con /ca, 2 con /CA, -1 algo que aqui no vale
dcl-proc hoClase;
  dcl-pi *n int(10);
    cl int(20) value;
  end-pi;
  if cl = c_f or cl = c_Fmay or cl = c_fast or cl = c_sh;
    return 1;
  elseif cl = c_Smay or cl = c_s;
    return 2;
  elseif cl = c_m or cl = c_l or cl = c_c or cl = c_v or cl = c_y or cl = c_h or cl = c_re or cl = c_Wmay or cl = c_Wmayast
         or cl = c_n or cl = c_q or cl = c_Qmay or cl = c_cm or cl = c_w or cl = c_Jmay or cl = c_j or cl = c_Mmay or cl = c_d
         or cl = c_ri or cl = c_i or cl = c_g or cl = c_Gmay or cl = c_rg or cl = c_RmayGmay or cl = c_k or cl = c_Kmay
         or cl = c_cs or cl = c_CmaySmay or cl = c_sc or cl = c_scn or cl = c_SmayCmay or cl = c_SmayCmayNmay;
    return 0;
  endif;
  return -1;
end-proc;

// Se ha pintado una pieza en la capa: a su textura, y la capa, limpia otra vez
dcl-proc hoGuarda;
  dcl-pi *n;
    trazo ind value;
  end-pi;
  dcl-s tex pointer;
  dcl-s n   int(20);
  dcl-s i   int(20);
  dcl-s c   float(4) dim(1) based(pCapa);
  n = ancho;
  n = n * alto;
  franjasVuelca();
  if hoN >= MAXPARTES or reEstado = 2 or txTotal + n > MAXTEXTOT;
    hoMal = *on;
    return;
  endif;
  tex = reserva(n * 8);
  if tex = *null;
    hoMal = *on;
    return;
  endif;
  aTex(pCapa : tex : n);
  for i = 1 to n * 4;
    c(i) = 0;
  endfor;
  if not altaTextura(tex : hoXo : hoRec : ancho - 2 : alto - 2);
    libera(tex);
    hoMal = *on;
    return;
  endif;
  hoN += 1;
  txTrazo(nTex) = trazo;
  txPartes(nTex) = 0;
  txPartes(hoPrim) = hoN;
end-proc;

// La textura de xo, de ese tamano por lo menos; la dibuja si no esta. 0 si no se puede.
dcl-proc texturaDe;
  dcl-pi *n int(10);
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
    w        int(10) value;
    h        int(10) value;
    pCaja    pointer value;
    pMf      pointer value;      // su /Matrix
    hoja     ind value;          // no es un grupo
    primero  ind value;          // el de grupoPrimero
  end-pi;
  dcl-s caja  float(8) dim(4) based(pCaja);
  dcl-s capa  pointer;
  dcl-s tex   pointer;
  dcl-s antes pointer;
  dcl-s cobAn pointer;
  dcl-s filAn pointer;
  dcl-s wAn   int(10);
  dcl-s hAn   int(10);
  dcl-s koAn  ind;
  dcl-s enAn  ind;
  dcl-s viAn  pointer;
  dcl-s prAn  int(10);
  dcl-s bAn   float(8) dim(6);
  dcl-s m     float(8) dim(6);
  dcl-s t     float(8) dim(6);
  dcl-s rec1  int(20);
  dcl-s i     int(10);
  dcl-s n     int(20);
  rec1 = recursos;
  if dato(xo : '/Resources') >= 0;
    rec1 = -1;
  endif;
  for i = 1 to nTex;             // esa, o una algo mayor que ya este
    if txXo(i) = xo and txPartes(i) > 0 and txAncho(i) >= w and txAncho(i) <= 2 * w and txAlto(i) >= h and txAlto(i) <= 2 * h
       and txRec(i) = rec1 and txTinta(i) = sinColor;
      if mismoEstado(txEstado(i));
        return i;
      endif;
    endif;
  endfor;
  if gcN > 0;
    gcVuelca();                  // lo que espere aqui, antes de cambiar de capa
  endif;
  colaVuelca();                  // y los rellenos de la pagina, antes de cambiar de medidas
  n = w;
  n = (n + 2) * (h + 2);
  if nTex >= TOPETEX or txTotal + n > MAXTEXTOT or (prDentro and not hoja and txTotal + prMedias + n > MAXTEXTOT);
    if prDentro and not hoja;
      prRinde = *on;             // directo, en una capa de su tamano, costaria mas que todo en la pagina
      falla('no cabe un grupo');
    endif;
    return 0;
  endif;
  if not invierte(pMf : %addr(m));
    return 0;
  endif;
  // de la caja (con y hacia arriba) a la textura (con y hacia abajo)
  t(1) = w / (caja(3) - caja(1));
  t(4) = -h / (caja(4) - caja(2));
  t(5) = 1 - caja(1) * t(1);
  t(6) = 1 - caja(4) * t(4);
  multiplica(%addr(m) : %addr(t) : %addr(m));
  wAn = ancho;
  hAn = alto;
  antes = pCapa;
  cobAn = pCob;
  filAn = pFila;
  koAn = capaKo;
  enAn = enTextura;
  viAn = gcVirgen;
  prAn = prEstado;
  prMedias += n;
  copia(%addr(bAn) : %addr(matBase) : 48);
  ancho = w + 2;                 // con el borde
  alto = h + 2;
  capa = nuevaCapa();            // si solo hay colocaciones no se llega a estrenar
  if hoja;
    tex = capa;                  // las suyas las hace hoGuarda
    hoDentro = *on;
    hoToca = *on;
    hoMal = *off;
    hoPrim = nTex + 1;
    hoN = 0;
    hoXo = xo;
    hoRec = rec1;
  else;
    tex = reservaCeros(n : 8);
  endif;
  pCapa = capa;
  gcVirgen = capa;
  pCob = reservaCeros(ancho + 2 : 4);
  pFila = reservaCeros(ancho + 2 : 16);
  capaKo = *off;
  enTextura = *on;
  if pCob = *null or pFila = *null or capa = *null or tex = *null;
    prRinde = prDentro;
    falla('no hay memoria para un grupo');
  elseif apilaLimpio(*on);
    prEstado = %si(primero : PR_APUNTA : PR_NADA);
    g(G_REC + 1) = 1;
    g(G_REC + 2) = 1;
    g(G_REC + 3) = w + 1;
    g(G_REC + 4) = h + 1;
    copia(%addr(g) : %addr(m) : 48);
    g(G_RELL) = 0;               // la textura vale para varios sitios: un patron heredado, en el espacio del formulario
    g(G_TRAZ) = 0;
    interpretaForm(xo : recursos : prof);
    desapila();
    if hoja;
      hoMal = hoMal or hoToca or hoN = 0;
      hoToca = *off;
    elseif primero and (prEstado = PR_NO or gcN = 0 or gcCapa <> capa);
      prEstado = PR_NO;
      gcVuelca();                // se olvida lo apuntado
    elseif primero or (gcVirgen = capa and gcN > 0 and gcCapa = capa);
      prEstado = PR_NADA;
      gcTex = tex;
      gcVuelca();
      gcTex = *null;
    elseif pError = *null;
      gcVuelca();
      for i = 0 to alto - 1;
        aTex(capa + aEnt64(i) * ancho * 16 : tex + aEnt64(i) * ancho * 8 : ancho);
      endfor;
    endif;
  endif;
  primero = primero and prEstado = PR_NO;        // a partir de aqui, si no vale
  prEstado = prAn;
  prMedias -= n;
  libera(capa);
  libera(pCob);
  libera(pFila);
  ancho = wAn;
  alto = hAn;
  pCapa = antes;
  pCob = cobAn;
  pFila = filAn;
  capaKo = koAn;
  enTextura = enAn;
  gcVirgen = viAn;
  copia(%addr(matBase) : %addr(bAn) : 48);
  if hoja;
    hoDentro = *off;
    if hoMal or pError <> *null;
      dow nTex >= hoPrim;                    // lo que se llego a hacer no sirve
        texturaFuera();
      enddo;
      if nHoNo < TOPETEX;
        nHoNo += 1;
        hoNo(nHoNo) = xo;
      endif;
      return 0;
    endif;
    copia(txEstado(hoPrim) : %addr(g) : 512);  // el que heredo: hoGuarda apunta el de cuando pinta, con sus colores
    return hoPrim;
  endif;
  if pError <> *null or primero;
    libera(tex);
    return 0;
  endif;
  if not altaTextura(tex : xo : rec1 : w : h);
    libera(tex);
    return 0;
  endif;
  return nTex;
end-proc;

// El nivel m (0 es la textura entera) de la textura i, con la media de 2 x 2 del anterior
dcl-proc mipDe;
  dcl-pi *n pointer;
    i int(10) value;
    m int(10) value;
  end-pi;
  dcl-s k  int(10);
  dcl-s w  int(20);
  dcl-s h  int(20);
  dcl-s x  int(20);
  dcl-s y  int(20);
  dcl-s c  int(10);
  dcl-s pO pointer;
  dcl-s pD pointer;
  dcl-s pA pointer;
  dcl-s pB pointer;
  dcl-s a  uns(5) dim(1) based(pA);
  dcl-s b  uns(5) dim(1) based(pB);
  dcl-s d  uns(5) dim(1) based(pD);
  dcl-s antes int(20);           // ancho del anterior
  k = (i - 1) * NMIP + m + 1;
  if m = 0 or txMip(k) <> *null;
    return txMip(k);
  endif;
  pO = mipDe(i : m - 1);
  w = %shr(txAncho(i) : m);
  h = %shr(txAlto(i) : m);
  if pO = *null or w < 1 or h < 1;
    return *null;
  endif;
  txMip(k) = reservaCeros((w + 2) * (h + 2) : 8);
  antes = %shr(txAncho(i) : m - 1);
  if txMip(k) = *null;
    return *null;
  endif;
  for y = 0 to h - 1;
    pA = pO + ((2 * y + 1) * (antes + 2) + 1) * 8;
    pB = pA + (antes + 2) * 8;
    pD = txMip(k) + ((y + 1) * (w + 2) + 1) * 8;
    for x = 0 to w - 1;
      for c = 1 to 4;
        d(4 * x + c) = %shr(a(8 * x + c) + a(8 * x + 4 + c) + b(8 * x + c) + b(8 * x + 4 + c) + 2 : 2);
      endfor;
    endfor;
  endfor;
  return txMip(k);
end-proc;

dcl-proc aTex;                 // n pixeles de una capa, a 16 bits
  dcl-pi *n;
    pO pointer value;
    pD pointer value;
    n  int(20) value;
  end-pi;
  dcl-s o float(4) dim(1) based(pO);
  dcl-s d uns(5) dim(1) based(pD);
  dcl-s i int(20);
  dcl-s x float(4);
  dcl-s cero float(4) inz(0);
  dcl-s uno  float(4) inz(1);
  dcl-s esc  float(4) inz(65535);
  dcl-s mm   float(4) inz(0.5);
  for i = 1 to n * 4;
    x = %min(%max(o(i) : cero) : uno);
    d(i) = %int(x * esc + mm);
  endfor;
end-proc;

// ------------------------------------------------------------------ colocar una textura

// Las colocaciones seguidas en una misma capa se apuntan, y se hacen todas juntas (gcVuelca) antes de pintar ahi otra
// cosa. Asi cada fila se compone entera de una vez, y en la pagina con varias muestras por pixel: fundir los colores
// medios de dos dibujos con mucho detalle no da el color medio de fundirlos.
// Con cuatro por lado, cada grupo se dibuja con un texel por muestra, como si se fundiera todo en una pagina cuatro veces
// mayor. Antes, el 1,25 de TEXELS se acumulaba en cada nivel, y lo mas hondo se fundia a otra escala que la pagina: con
// fusiones que no son lineales, eso cambia el color medio. No hay un limite al que se llegue pronto: contra una malla de
// ocho por lado, el fractal a 1008 px se aleja 1,36 niveles con tres y 1,25; 1,41 con cuatro y 1,25; 1,32 con cuatro y uno.
// Con infinitos puntos, en nueve trozos: 4,35, 4,08 y 4,72. De la respuesta de la arena: 0,60, 0,75 y 0,29.
dcl-c TOPECO   64;
dcl-c MUESTRASG 4;           // por lado, en las capas que no son una textura
dcl-c PIXELESG  4194304;     // en una capa mayor, el pixel ya es pequeno: dos por lado
dcl-c GCLOSA 64;
dcl-s enTextura ind;         // pCapa es una textura: su detalle ya es el que hace falta
dcl-s gcN     int(10);
dcl-s gcCapa  pointer;       // donde van todas
dcl-s gcAncho int(10);
dcl-s gcS     int(10);       // muestras por lado
dcl-s gcX0    int(10);       // lo que abarcan
dcl-s gcX1    int(10);
dcl-s gcMip   pointer dim(TOPECO);
dcl-s gcW     int(10) dim(TOPECO);       // tamano sin el borde
dcl-s gcH     int(10) dim(TOPECO);
dcl-s gcInv   float(8) dim(384);         // de pixeles a texeles, 6 por colocacion
dcl-s gcModo  int(10) dim(TOPECO);
dcl-s gcAlfa  float(4) dim(TOPECO);
dcl-s gcCaja  int(10) dim(256);          // x0 y0 x1 y1
dcl-s gcRec   pointer dim(TOPECO);
dcl-s gcSua   pointer dim(TOPECO);
dcl-s gcSuelta pointer dim(TOPECO);      // mascaras suaves y recortes que ya no son de nadie
dcl-s gcTam    int(20) dim(TOPECO);      // bytes del recorte, o 0 si es una mascara suave
dcl-s gcNSuelta int(10);
// Si en la capa de un grupo solo hay colocaciones, no hace falta la capa: cada fila se compone y se funde con lo de debajo
dcl-s gcVirgen pointer;                  // capa en la que aun no se ha pintado nada, o *null
dcl-s gcTex    pointer;                  // *null, o la textura que se llena con ellas
dcl-s gcSobre  pointer;                  // *null, o donde va el resultado, y como
dcl-s gcSoModo int(10);
dcl-s gcSoAlfa float(4);
dcl-s gcSoRec  pointer;
dcl-s gcSoSua  pointer;

// Recorta [a, z) a las x en que  0 <= c + d * (x + 0.5) < fin
dcl-proc tramoDentro;
  dcl-pi *n;
    c   float(8) value;
    d   float(8) value;
    fin float(8) value;
    a   int(10);
    z   int(10);
  end-pi;
  dcl-s x0 float(8);
  dcl-s x1 float(8);
  dcl-s t  float(8);
  if %abs(d) < 1e-12;
    if c < 0 or c >= fin;
      z = a;
    endif;
    return;
  endif;
  x0 = -c / d - 0.5;
  x1 = (fin - c) / d - 0.5;
  if x0 > x1;
    t = x0;
    x0 = x1;
    x1 = t;
  endif;
  a = %int(entre(cTecho(x0) : a : z));
  z = %int(entre(cSuelo(x1) + 1 : a : z));
end-proc;

// Muestras por lado en la capa activa, que no es una textura
dcl-proc muestrasLado;
  dcl-pi *n int(10);
  end-pi;
  if aEnt64(ancho) * alto > PIXELESG;
    return 2;
  endif;
  return MUESTRASG;
end-proc;

dcl-proc colocaTextura;
  dcl-pi *n ind;
    i     int(10) value;
    pM    pointer value;         // de la textura a pixeles
  end-pi;
  dcl-s m   float(8) dim(6) based(pM);
  dcl-s inv float(8) dim(6);
  dcl-s esc float(8);
  dcl-s mip int(10) inz(0);
  dcl-s y0  float(8) inz(1e30);
  dcl-s y1  float(8) inz(-1e30);
  dcl-s y   float(8);
  dcl-s x0  float(8) inz(1e30);
  dcl-s x1  float(8) inz(-1e30);
  dcl-s x   float(8);
  dcl-s k   int(10);
  dcl-s c   int(10) dim(4);
  dcl-s p   pointer;
  dcl-s s   int(10);
  if not invierte(pM : %addr(inv));
    return *on;                  // aplastada: no se ve
  endif;
  // que una muestra no salte mas de dos texeles
  s = 1;
  if not enTextura;
    s = muestrasLado();
  endif;
  esc = %sqrt(%abs(inv(1) * inv(4) - inv(2) * inv(3))) / s;
  dow esc >= 1.999 and mip < NMIP - 1 and %shr(txAncho(i) : mip) > 1 and %shr(txAlto(i) : mip) > 1;
    esc = esc / 2;
    mip += 1;
  enddo;
  p = mipDe(i : mip);
  if p = *null;
    falla('no hay memoria para un grupo');
    return *off;
  endif;
  for k = 0 to 3;
    x = m(5);
    y = m(6);
    if k = 1 or k = 3;
      x += m(1) * txAncho(i);
      y += m(2) * txAncho(i);
    endif;
    if k > 1;
      x += m(3) * txAlto(i);
      y += m(4) * txAlto(i);
    endif;
    x0 = %min(x0 : x);
    x1 = %max(x1 : x);
    y0 = %min(y0 : y);
    y1 = %max(y1 : y);
  endfor;
  c(1) = %int(entre(cSuelo(x0) - 1 : g(G_REC + 1) : g(G_REC + 3)));
  c(2) = %int(entre(cSuelo(y0) - 1 : g(G_REC + 2) : g(G_REC + 4)));
  c(3) = %int(entre(cTecho(x1) + 1 : g(G_REC + 1) : g(G_REC + 3)));
  c(4) = %int(entre(cTecho(y1) + 1 : g(G_REC + 2) : g(G_REC + 4)));
  if c(2) >= c(4) or c(1) >= c(3);
    return *on;
  endif;
  if gcN > 0 and (gcN = TOPECO or gcCapa <> pCapa);
    gcVuelca();
  endif;
  gcN += 1;
  gcCapa = pCapa;
  gcAncho = ancho;
  gcS = s;
  gcMip(gcN) = p;
  gcW(gcN) = %shr(txAncho(i) : mip);
  gcH(gcN) = %shr(txAlto(i) : mip);
  for k = 1 to 6;
    gcInv(6 * gcN - 6 + k) = inv(k) / %shl(1 : mip);
  endfor;
  for k = 1 to 4;
    gcCaja(4 * gcN - 4 + k) = c(k);
  endfor;
  gcModo(gcN) = %int(g(G_FUSION));
  gcAlfa(gcN) = g(%si(txTrazo(i) : G_TRAZ : G_RELL) + C_ALFA);
  czEntera();
  gcRec(gcN) = pRecorte(nivel);
  gcSua(gcN) = pSuave(nivel);
  return pError = *null;
end-proc;

// Hace las colocaciones apuntadas
dcl-proc gcVuelca;
  dcl-s i  int(10);
  dcl-s k  int(10);
  dcl-s y0 int(10);
  dcl-s y1 int(10);
  dcl-s n  int(20) inz(0);
  gcVirgen = *null;
  if gcN = 0;
    return;
  endif;
  if prEstado <> PR_NADA;        // hay que dejarlas ya en su sitio, y el de grupoPrimero solo las lleva a su textura
    prEstado = PR_NO;
    gcOlvida();
    return;
  endif;
  gcX0 = gcCaja(1);
  y0 = gcCaja(2);
  gcX1 = gcCaja(3);
  y1 = gcCaja(4);
  for i = 1 to gcN;
    k = 4 * i - 4;
    gcX0 = %min(gcX0 : gcCaja(k + 1));
    y0 = %min(y0 : gcCaja(k + 2));
    gcX1 = %max(gcX1 : gcCaja(k + 3));
    y1 = %max(y1 : gcCaja(k + 4));
    n += aEnt64(gcCaja(k + 3) - gcCaja(k + 1)) * (gcCaja(k + 4) - gcCaja(k + 2)) * gcS * gcS;
  endfor;
  if gcCapa = liCapa or gcSobre = liCapa;
    colaVuelca();
  endif;
  if pError = *null;
    lanzaObreros(%paddr(colocador) : y0 : y1 : 8 : %int(%min(%div(n : 20000) + 1 : MAXREPARTO)));
    colocador(*null);
    esperaObreros();
  endif;
  gcOlvida();
end-proc;

dcl-proc gcOlvida;                       // las colocaciones apuntadas, y las mascaras que solo ellas usaban
  dcl-s i int(10);
  gcN = 0;
  for i = 1 to gcNSuelta;
    if gcTam(i) > 0;
      recorteSuelta(gcSuelta(i) : gcTam(i));
    else;
      suaveSuelta(gcSuelta(i));
    endif;
  endfor;
  gcNSuelta = 0;
end-proc;

// Hace las colocaciones apuntadas para la capa de un grupo, que sigue virgen, directamente sobre pCapa, con el recorte,
// la fusion y demas de ahora. *off si no es el caso.
dcl-proc gcDirecto;
  dcl-pi *n ind;
    capa pointer value;
  end-pi;
  dcl-s i int(10);
  dcl-s k int(10);
  if gcVirgen <> capa or gcN = 0 or capaKo or gcCapa <> capa or pError <> *null;
    return *off;
  endif;
  for i = 1 to gcN;
    k = 4 * i - 4;
    gcCaja(k + 1) = %int(%max(gcCaja(k + 1) : g(G_REC + 1)));
    gcCaja(k + 2) = %int(%max(gcCaja(k + 2) : g(G_REC + 2)));
    gcCaja(k + 3) = %int(%max(gcCaja(k + 1) : %min(gcCaja(k + 3) : g(G_REC + 3))));
    gcCaja(k + 4) = %int(%max(gcCaja(k + 2) : %min(gcCaja(k + 4) : g(G_REC + 4))));
  endfor;
  gcSobre = pCapa;
  gcSoModo = %int(g(G_FUSION));
  gcSoAlfa = g(G_RELL + C_ALFA);
  czEntera();
  gcSoRec = pRecorte(nivel);
  gcSoSua = pSuave(nivel);
  gcVuelca();
  gcSobre = *null;
  return *on;
end-proc;

// Una mascara suave (tam = 0) o un recorte de tam bytes que ya no hacen falta, salvo quiza a las colocaciones que esperan
dcl-proc sueltaMascara;
  dcl-pi *n;
    p   pointer value;
    tam int(20) value;
  end-pi;
  dcl-s i int(10);
  if ptGuarda(p : tam);
    return;
  endif;
  for i = 1 to gcN;
    if p <> *null and (gcSua(i) = p or gcRec(i) = p);
      if gcNSuelta < TOPECO;
        gcNSuelta += 1;
        gcSuelta(gcNSuelta) = p;
        gcTam(gcNSuelta) = tam;
        return;
      endif;
      gcVuelca();
      leave;
    endif;
  endfor;
  if tam > 0;
    recorteSuelta(p : tam);
  else;
    suaveSuelta(p);
  endif;
end-proc;

dcl-proc colocador;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s pF pointer;
  dcl-s y  int(10);
  dcl-s f  int(10);
  dcl-s a  int(10);
  dcl-s z  int(10);
  // cuanto se ve de cada pixel, la fila compuesta (con sus muestras), la que se coloca y las sumas
  pF = reserva(aEnt64(%min(gcX1 - gcX0 : GCLOSA)) * (4 + 32 * gcS + 16) + 256);
  if pF = *null;
    falla('no hay memoria para un hilo');
    return *null;
  endif;
  dow *on;
    f = siguienteFila();
    if f < 0;
      leave;
    endif;
    // por losas, para que lo que se lee de cada textura siga en la cache de una fila a la siguiente
    a = gcX0;
    dow a < gcX1;
      z = %min(a + GCLOSA : gcX1);
      for y = f to %min(f + rpGrano : rpFin) - 1;
        colocaFila(y : a : z : pF);
      endfor;
      a = z;
    enddo;
  enddo;
  libera(pF);
  return *null;
end-proc;

dcl-proc aEnt64;
  dcl-pi *n int(20);
    n int(20) value;
  end-pi;
  return n;
end-proc;

// Los pixeles [x0, x1) de una fila de la capa: todas las colocaciones que la tocan, muestra a muestra, y luego la media
dcl-proc colocaFila;
  dcl-pi *n;
    y  int(10) value;
    x0 int(10) value;
    x1 int(10) value;
    pF pointer value;
  end-pi;
  dcl-s w   int(20);
  dcl-s mu  float(4) dim(1) based(pF);
  dcl-s pB  pointer;
  dcl-s b   float(4) dim(1) based(pB);
  dcl-s pS  pointer;
  dcl-s pA  pointer;
  dcl-s ac  float(4) dim(1) based(pA);
  dcl-s pD  pointer;
  dcl-s d   float(4) dim(1) based(pD);
  dcl-s i   int(20);
  dcl-s j   int(10);
  dcl-s k   int(10);
  dcl-s hay int(10) inz(0);
  dcl-s esc float(4);
  dcl-s cero float(4) inz(0);
  dcl-s suma float(4) inz(0);
  for i = 1 to gcN;
    if y >= gcCaja(4 * i - 2) and y < gcCaja(4 * i);
      hay += 1;
    endif;
  endfor;
  if hay = 0;
    return;
  endif;
  w = x1 - x0;
  pD = gcCapa + (aEnt64(y) * gcAncho + x0) * 16;
  if gcTex <> *null;
    pB = pF + w * 4 + 64;
    pS = pB + w * 16 + 64;
    for i = 1 to w * 4;
      b(i) = cero;
    endfor;
    for i = 1 to gcN;
      if y >= gcCaja(4 * i - 2) and y < gcCaja(4 * i);
        colocaUna(%int(i) : y : 0 : x0 : x1 : pB : pS : pF);
      endif;
    endfor;
    aTex(pB : gcTex + (aEnt64(y) * gcAncho + x0) * 8 : w);
    return;
  endif;
  if gcSobre = *null;
    liVale(gcCapa : y : x0 : x1);
  endif;
  if gcS = 1 and gcSobre = *null;
    for i = 1 to gcN;
      if y >= gcCaja(4 * i - 2) and y < gcCaja(4 * i);
        colocaUna(%int(i) : y : 0 : x0 : x1 : pD : pF + w * 4 : pF);
      endif;
    endfor;
    return;
  endif;
  pB = pF + w * 4 + 64;
  pS = pB + w * gcS * 16 + 64;
  pA = pS + w * gcS * 16 + 64;
  for i = 1 to w * 4;
    ac(i) = cero;
  endfor;
  if gcSobre = *null;                        // si no, la capa no se ha estrenado
    for i = 1 to w * 4;
      suma += %abs(d(i));
    endfor;
  endif;
  for j = 0 to gcS - 1;
    for i = 1 to w * gcS * 4;
      b(i) = cero;
    endfor;
    if suma > cero;                          // ya habia algo en la capa
      for i = 0 to w - 1;
        for k = 0 to gcS - 1;
          copia(pB + (i * gcS + k) * 16 : pD + i * 16 : 16);
        endfor;
      endfor;
    endif;
    for i = 1 to gcN;
      if y >= gcCaja(4 * i - 2) and y < gcCaja(4 * i);
        colocaUna(%int(i) : y : j : x0 : x1 : pB : pS : pF);
      endif;
    endfor;
    if gcS = 2;
      for i = 0 to w - 1;
        ac(4 * i + 1) = ac(4 * i + 1) + (b(8 * i + 1) + b(8 * i + 5));
        ac(4 * i + 2) = ac(4 * i + 2) + (b(8 * i + 2) + b(8 * i + 6));
        ac(4 * i + 3) = ac(4 * i + 3) + (b(8 * i + 3) + b(8 * i + 7));
        ac(4 * i + 4) = ac(4 * i + 4) + (b(8 * i + 4) + b(8 * i + 8));
      endfor;
    elseif gcS = 4;
      for i = 0 to w - 1;
        ac(4 * i + 1) = ac(4 * i + 1) + (b(16 * i + 1) + b(16 * i + 5) + b(16 * i + 9) + b(16 * i + 13));
        ac(4 * i + 2) = ac(4 * i + 2) + (b(16 * i + 2) + b(16 * i + 6) + b(16 * i + 10) + b(16 * i + 14));
        ac(4 * i + 3) = ac(4 * i + 3) + (b(16 * i + 3) + b(16 * i + 7) + b(16 * i + 11) + b(16 * i + 15));
        ac(4 * i + 4) = ac(4 * i + 4) + (b(16 * i + 4) + b(16 * i + 8) + b(16 * i + 12) + b(16 * i + 16));
      endfor;
    else;
      for i = 0 to w - 1;
        for k = 0 to gcS - 1;
          ac(4 * i + 1) = ac(4 * i + 1) + b(4 * (i * gcS + k) + 1);
          ac(4 * i + 2) = ac(4 * i + 2) + b(4 * (i * gcS + k) + 2);
          ac(4 * i + 3) = ac(4 * i + 3) + b(4 * (i * gcS + k) + 3);
          ac(4 * i + 4) = ac(4 * i + 4) + b(4 * (i * gcS + k) + 4);
        endfor;
      endfor;
    endif;
  endfor;
  esc = 1.0 / (gcS * gcS);
  if gcSobre <> *null;
    liVale(gcSobre : y : x0 : x1);
    cuantoDe(y : x0 : %int(w) : pF : gcSoRec : gcSoSua);
    for i = 0 to w - 1;
      esc = mu(i + 1) * gcSoAlfa / (gcS * gcS);
      ac(4 * i + 1) = ac(4 * i + 1) * esc;
      ac(4 * i + 2) = ac(4 * i + 2) * esc;
      ac(4 * i + 3) = ac(4 * i + 3) * esc;
      ac(4 * i + 4) = ac(4 * i + 4) * esc;
    endfor;
    fundeFila(gcSobre + (aEnt64(y) * gcAncho + x0) * 16 : pA : %int(w) : gcSoModo);
    return;
  endif;
  for i = 1 to w * 4;
    d(i) = ac(i) * esc;
  endfor;
end-proc;

// Lo que dejan ver un recorte y una mascara suave (o *null) de los n pixeles de la fila y desde x
dcl-proc cuantoDe;
  dcl-pi *n;
    y   int(10) value;
    x   int(10) value;
    n   int(10) value;
    pMu pointer value;
    pR  pointer value;
    pV  pointer value;
  end-pi;
  dcl-s mu  float(4) dim(1) based(pMu);
  dcl-s rec uns(3) dim(1) based(pR);
  dcl-s sua float(4) dim(1) based(pV);
  dcl-s esc float(4) inz(0.00392156862745098);
  dcl-s i   int(20);
  if pR = *null;
    for i = 1 to n;
      mu(i) = 1;
    endfor;
  else;
    pR = pR + aEnt64(y) * gcAncho + x;
    for i = 1 to n;
      mu(i) = rec(i) * esc;
    endfor;
  endif;
  if pV <> *null;
    pV = pV + (aEnt64(y) * gcAncho + x) * 4;
    for i = 1 to n;
      mu(i) = mu(i) * sua(i);
    endfor;
  endif;
end-proc;

// La fila de muestras sub (de 0 a gcS - 1) de la fila y, entre los pixeles x0 y x1, de la colocacion c, sobre pB (que empieza en x0)
dcl-proc colocaUna;
  dcl-pi *n;
    c   int(10) value;
    y   int(10) value;
    sub int(10) value;
    x0  int(10) value;
    x1  int(10) value;
    pB  pointer value;
    pS  pointer value;
    pMu pointer value;
  end-pi;
  dcl-s mu  float(4) dim(1) based(pMu);
  dcl-s s   float(4) dim(1) based(pS);
  dcl-s pT  pointer;
  dcl-s pU  pointer;
  dcl-s v0  uns(5) dim(1) based(pT);
  dcl-s v1  uns(5) dim(1) based(pU);
  dcl-s pI  pointer;
  dcl-s inv float(8) dim(6) based(pI);
  dcl-s a   int(10);
  dcl-s z   int(10);
  dcl-s n   int(20);
  dcl-s i   int(20);
  dcl-s u1  int(20);
  dcl-s v1f int(20);
  dcl-s du1 int(20);
  dcl-s dv1 int(20);
  dcl-s topeU int(20);
  dcl-s topeV int(20);
  dcl-s inversa int(20);
  dcl-s quant float(4) inz(0.00000095367431640625);
  dcl-s o   int(20);
  dcl-s fil int(20);
  dcl-s mip pointer;
  dcl-s cy  float(8);
  dcl-s bu  float(8);
  dcl-s bv  float(8);
  dcl-s du  float(8);
  dcl-s dv  float(8);
  dcl-s fu  float(4);
  dcl-s fv  float(4);
  dcl-s w0  float(4);
  dcl-s w1  float(4);
  dcl-s w2  float(4);
  dcl-s w3  float(4);
  dcl-s r1  float(4);
  dcl-s r2  float(4);
  dcl-s r3  float(4);
  dcl-s r4  float(4);
  dcl-s m   float(4);
  dcl-s alfa float(4);
  dcl-s k   int(10);
  dcl-s ku  int(20) dim(8);
  dcl-s kv  int(20) dim(8);
  dcl-s p0  float(4) dim(8);
  dcl-s p1  float(4) dim(8);
  dcl-s p2  float(4) dim(8);
  dcl-s p3  float(4) dim(8);
  pI = %addr(gcInv) + (c - 1) * 48;
  mip = gcMip(c);
  // en muestras; sitio en la textura con borde: el centro del texel (0, 0) esta en 1
  cy = y + (sub + 0.5) / gcS;
  du = inv(1) / gcS;
  dv = inv(2) / gcS;
  bu = inv(3) * cy + inv(5) + 0.5;
  bv = inv(4) * cy + inv(6) + 0.5;
  a = %max(gcCaja(4 * c - 3) : x0) * gcS;
  z = %min(gcCaja(4 * c - 1) : x1) * gcS;
  if a >= z;
    return;
  endif;
  tramoDentro(bu : du : gcW(c) + 1 : a : z);
  tramoDentro(bv : dv : gcH(c) + 1 : a : z);
  n = z - a;
  if n <= 0;
    return;
  endif;
  alfa = gcAlfa(c) / 65535;
  // coordenadas con 32 bits de fraccion; en una recta basta con mirar los extremos
  fil = (gcW(c) + 2) * 8;
  // (si el avance no cabe en la textura, solo hay una muestra)
  du1 = entre(du : -1000000 : 1000000) * 4294967296.0;
  dv1 = entre(dv : -1000000 : 1000000) * 4294967296.0;
  u1 = entre(bu + du * (a + 0.5) : -1 : 1000000) * 4294967296.0;
  v1f = entre(bv + dv * (a + 0.5) : -1 : 1000000) * 4294967296.0;
  topeU = %shl(aEnt64(gcW(c) + 1) : 32);
  topeV = %shl(aEnt64(gcH(c) + 1) : 32);
  u1 = %min(%max(u1 : 0) : topeU - 1);
  v1f = %min(%max(v1f : 0) : topeV - 1);
  dow n > 1 and (u1 + du1 * (n - 1) < 0 or u1 + du1 * (n - 1) >= topeU
                 or v1f + dv1 * (n - 1) < 0 or v1f + dv1 * (n - 1) >= topeV);
    n -= 1;
  enddo;
  for k = 1 to 8;
    ku(k) = du1 * (k - 1);
    kv(k) = dv1 * (k - 1);
  endfor;
  for i = 0 to n - 1 by 8;                   // los pesos, de ocho en ocho
    for k = 1 to 8 junto;
      fu = %int(%bitand(%shr(u1 + ku(k) : 12) : 1048575)) * quant;
      fv = %int(%bitand(%shr(v1f + kv(k) : 12) : 1048575)) * quant;
      w3 = fu * fv * alfa;
      w2 = fv * alfa - w3;
      p3(k) = w3;
      p2(k) = w2;
      p1(k) = fu * alfa - w3;
      p0(k) = alfa - fu * alfa - w2;
    endfor;
    for k = 1 to %int(%min(n - i : 8));
      pT = mip + %shr(v1f : 32) * fil + %shr(u1 : 32) * 8;
      pU = pT + fil;
      u1 += du1;
      v1f += dv1;
      w0 = p0(k);
      w1 = p1(k);
      w2 = p2(k);
      w3 = p3(k);
      r1 = v0(1) * w0 + v0(5) * w1 + v1(1) * w2 + v1(5) * w3;
      r2 = v0(2) * w0 + v0(6) * w1 + v1(2) * w2 + v1(6) * w3;
      r3 = v0(3) * w0 + v0(7) * w1 + v1(3) * w2 + v1(7) * w3;
      r4 = v0(4) * w0 + v0(8) * w1 + v1(4) * w2 + v1(8) * w3;
      s(4 * (i + k) - 3) = r1;               // en cuatro pasos: asi clang las lleva juntas
      s(4 * (i + k) - 2) = r2;
      s(4 * (i + k) - 1) = r3;
      s(4 * (i + k)) = r4;
    endfor;
  endfor;
  if gcRec(c) <> *null or gcSua(c) <> *null;
    o = %div(a : gcS);
    z = %div(a + %int(n) - 1 : gcS) + 1;
    cuantoDe(y : %int(o) : %int(z - o) : pMu + (o - x0) * 4 : gcRec(c) : gcSua(c));
    inversa = %div(4294967296 : gcS) + 1;    // el pixel de cada muestra, a + i entre gcS, sin dividir
    for i = 0 to n - 1;
      m = mu(%shr((a + i) * inversa : 32) - x0 + 1);
      s(4 * i + 1) = s(4 * i + 1) * m;
      s(4 * i + 2) = s(4 * i + 2) * m;
      s(4 * i + 3) = s(4 * i + 3) * m;
      s(4 * i + 4) = s(4 * i + 4) * m;
    endfor;
  endif;
  fundeFila(pB + (a - aEnt64(x0) * gcS) * 16 : pS : %int(n) : gcModo(c));
end-proc;

// Compone n pixeles (r g b a, multiplicados por a) sobre los de pD. En un grupo normal:
//   r = s (1 - ab) + d (1 - as) + as ab B(d / ab, s / as)
dcl-proc fundeFila;
  dcl-pi *n;
    pD   pointer value;
    pS   pointer value;
    n    int(10) value;
    modo int(10) value;
  end-pi;
  dcl-s d   float(4) dim(1) based(pD);
  dcl-s s   float(4) dim(1) based(pS);
  dcl-s i   int(20);
  dcl-s k   int(10);
  dcl-s o   int(20);
  dcl-s sa  float(4);
  dcl-s da  float(4);
  dcl-s r   float(4);
  dcl-s gg  float(4);
  dcl-s b   float(4);
  dcl-s l   float(4);
  dcl-s mn  float(4);
  dcl-s mx  float(4);
  dcl-s f1  float(4);
  dcl-s f2  float(4);
  dcl-s tope float(4);
  dcl-s cb  float(8) dim(3);
  dcl-s cs  float(8) dim(3);
  dcl-s cr  float(8) dim(3);
  dcl-s pr  float(4) inz(0.3);
  dcl-s pg1 float(4) inz(0.59);
  dcl-s pb1 float(4) inz(0.11);
  dcl-s nada float(4) inz(1e-30);
  if modo <> 0 and fondoPara = pCapa and pFondo <> *null and pD >= pCapa;
    i = ancho;
    if pD - pCapa < i * alto * 16;       // un grupo no aislado: se funde tambien con lo que hay debajo
      fundeSobre(pD : pFondo + (pD - pCapa) : pS : n : modo);
      return;
    endif;
  endif;
  if modo = 0;
    for i = 0 to n - 1;
      sa = 1 - s(4 * i + 4);
      d(4 * i + 1) = d(4 * i + 1) * sa + s(4 * i + 1);
      d(4 * i + 2) = d(4 * i + 2) * sa + s(4 * i + 2);
      d(4 * i + 3) = d(4 * i + 3) * sa + s(4 * i + 3);
      d(4 * i + 4) = d(4 * i + 4) * sa + s(4 * i + 4);
    endfor;
  elseif modo = 1;
    for i = 0 to n - 1;
      sa = 1 - s(4 * i + 4);
      da = 1 - d(4 * i + 4);
      d(4 * i + 1) = s(4 * i + 1) * da + d(4 * i + 1) * (sa + s(4 * i + 1));
      d(4 * i + 2) = s(4 * i + 2) * da + d(4 * i + 2) * (sa + s(4 * i + 2));
      d(4 * i + 3) = s(4 * i + 3) * da + d(4 * i + 3) * (sa + s(4 * i + 3));
      d(4 * i + 4) = d(4 * i + 4) * sa + s(4 * i + 4);
    endfor;
  elseif modo = 2;
    for i = 1 to 4 * n;
      d(i) = d(i) + s(i) * (1 - d(i));       // asi, lo que ya es 1 se queda en 1
    endfor;
  elseif modo = 10;
    for i = 0 to n - 1;
      sa = s(4 * i + 4);
      da = d(4 * i + 4);
      r = d(4 * i + 1) * sa - s(4 * i + 1) * da;
      gg = d(4 * i + 2) * sa - s(4 * i + 2) * da;
      b = d(4 * i + 3) * sa - s(4 * i + 3) * da;
      d(4 * i + 1) = s(4 * i + 1) * (1 - da) + d(4 * i + 1) * (1 - sa) + %max(r : -r);
      d(4 * i + 2) = s(4 * i + 2) * (1 - da) + d(4 * i + 2) * (1 - sa) + %max(gg : -gg);
      d(4 * i + 3) = s(4 * i + 3) * (1 - da) + d(4 * i + 3) * (1 - sa) + %max(b : -b);
      d(4 * i + 4) = da + sa * (1 - da);
    endfor;
  elseif modo = 15;
    // la luminosidad de s con el color de d, todo por as ab: el recorte de color es contra as ab
    for i = 0 to n - 1;
      sa = s(4 * i + 4);
      da = d(4 * i + 4);
      tope = sa * da;
      r = d(4 * i + 1) * sa;
      gg = d(4 * i + 2) * sa;
      b = d(4 * i + 3) * sa;
      l = (s(4 * i + 1) * pr + s(4 * i + 2) * pg1 + s(4 * i + 3) * pb1) * da;
      f1 = l - (r * pr + gg * pg1 + b * pb1);
      r = r + f1;
      gg = gg + f1;
      b = b + f1;
      mn = %min(r : gg);
      mn = %min(mn : b);
      mx = %max(r : gg);
      mx = %max(mx : b);
      f1 = %si(mn < 0 : l : 1);
      f2 = %si(mn < 0 : l - mn : 1);
      f1 = f1 / %max(f2 : nada);
      f2 = %si(mx > tope : tope - l : 1);
      mx = %si(mx > tope : mx - l : 1);
      f2 = f2 / %max(mx : nada);
      f1 = f1 * f2;
      r = l + (r - l) * f1;
      gg = l + (gg - l) * f1;
      b = l + (b - l) * f1;
      d(4 * i + 1) = s(4 * i + 1) * (1 - da) + d(4 * i + 1) * (1 - sa) + r;
      d(4 * i + 2) = s(4 * i + 2) * (1 - da) + d(4 * i + 2) * (1 - sa) + gg;
      d(4 * i + 3) = s(4 * i + 3) * (1 - da) + d(4 * i + 3) * (1 - sa) + b;
      d(4 * i + 4) = da + sa * (1 - da);
    endfor;
  else;
    tope = 1 - FU_NADA;
    for i = 0 to n - 1;
      o = 4 * i;
      sa = s(o + 4);
      da = d(o + 4);
      if da > tope;                    // opaco: ver FU_NADA
        da = 1;
      endif;
      if sa > 0;
        for k = 1 to 3;
          cs(k) = s(o + k) / sa;
          cb(k) = 0;
          if da > 0;
            cb(k) = d(o + k) / da;
          endif;
        endfor;
        fundeTres(modo : %addr(cb) : %addr(cs) : %addr(cr));
        for k = 1 to 3;
          d(o + k) = s(o + k) * (1 - da) + d(o + k) * (1 - sa) + sa * da * cr(k);
        endfor;
        d(o + 4) = da + sa * (1 - da);
      endif;
    endfor;
  endif;
end-proc;

// ------------------------------------------------------------------ entrada

// El menor de 4, 5, 6 o 7 por una potencia de dos que no se queda corto. La del de grupoPrimero, una potencia de dos: lo de dentro
// mide la mitad, la cuarta parte..., y tambien le sale una, justo del tamano en que se va a ver.
dcl-proc ladoTextura;
  dcl-pi *n float(8);
    x       float(8) value;
    primero ind value;
  end-pi;
  dcl-s p float(8);
  p = ladoMin;
  dow p * 2 <= x * 0.999 and p <= MAXTEX;
    p *= 2;
  enddo;
  if p < x * 0.999;
    p = p * %si(primero : 2 : 1 + cTecho((x * 0.999 / p - 1) * 4) / 4);
  endif;
  return p;
end-proc;

// La caja de un formulario, su /Matrix y la que lo lleva de su espacio a los pixeles. *off si no se puede guardar en una textura.
dcl-proc medidasForm;
  dcl-pi *n ind;
    xo    int(20) value;
    pCaja pointer value;
    pMf   pointer value;
    pM    pointer value;
  end-pi;
  dcl-s caja float(8) dim(4) based(pCaja);
  dcl-s mf   float(8) dim(6) based(pMf);
  dcl-s x    float(8);
  dcl-s i    int(10);
  if numeros(dato(xo : '/BBox') : pCaja : 4) <> 4;
    return *off;
  endif;
  for i = 1 to 2;
    if caja(i) > caja(i + 2);
      x = caja(i);
      caja(i) = caja(i + 2);
      caja(i + 2) = x;
    endif;
  endfor;
  llena(pMf : 0 : 48);
  mf(1) = 1;
  mf(4) = 1;
  if dato(xo : '/Matrix') >= 0;
    if numeros(dato(xo : '/Matrix') : pMf : 6) <> 6;
      return *off;
    endif;
  endif;
  multiplica(pMf : %addr(g) : pM);
  return caja(3) - caja(1) > 1e-6 and caja(4) - caja(2) > 1e-6;
end-proc;

// Dibuja el grupo aislado xo, o la hoja, desde sus texturas. *off si hay que dibujarlo como siempre.
dcl-proc grupoRepetido;
  dcl-pi *n ind;
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
    hoja     ind value;
    primero  ind value;
  end-pi;
  dcl-s caja float(8) dim(4);
  dcl-s mf   float(8) dim(6);
  dcl-s m    float(8) dim(6);
  dcl-s t    float(8) dim(6);
  dcl-s x    float(8);
  dcl-s w    float(8);
  dcl-s h    float(8);
  dcl-s i    int(10);
  dcl-s k    int(10);
  if not guardando or capaKo or hoDentro or apuntando or (enTipo3 > 0 and sinColor) or (fondoPara = pCapa and pFondo <> *null);
    return *off;
  endif;
  if hoja;
    if not enTextura or prEstado <> PR_NADA;
      return *off;               // en la pagina se dibuja con todo su detalle
    endif;
    for i = 1 to nHoNo;
      if hoNo(i) = xo;
        return *off;
      endif;
    endfor;
  endif;
  if not medidasForm(xo : %addr(caja) : %addr(mf) : %addr(m));
    return *off;
  endif;
  x = texeles;
  if not enTextura;
    x = muestrasLado();
    if txTotal > MAXTEXTOT / 2 and not (primero and prQueda = xo);
      x = 2;                     // que quepan las que falten
    endif;
    texeles = %si(x >= 4 : 1 : TEXELS);
  endif;
  dow *on;
    w = ladoTextura(%sqrt(m(1) * m(1) + m(2) * m(2)) * (caja(3) - caja(1)) * x : primero);
    h = ladoTextura(%sqrt(m(3) * m(3) + m(4) * m(4)) * (caja(4) - caja(2)) * x : primero);
    if w <= MAXTEX and h <= MAXTEX;
      leave;
    endif;
    if x <= 2;
      return *off;               // muy ampliado: se dibuja en la pagina, y los de dentro ya caben
    endif;
    x = 2;
    texeles = TEXELS;
  enddo;
  if hoja and txTotal <= MAXTEXTOT / 4 and nHoNo < TOPETEX and hoSombra(xo : recursos);
    dow w < MINSOMBRA and h < MINSOMBRA;
      w = w * 2;
      h = h * 2;
    enddo;
  endif;
  i = texturaDe(xo : recursos : prof : %int(w) : %int(h) : %addr(caja) : %addr(mf) : hoja : primero);
  if pError <> *null;
    return *on;
  elseif i = 0;
    return *off;
  endif;
  nCam = 0;
  w = txAncho(i);
  h = txAlto(i);
  // de la textura a la caja, y de ahi a los pixeles
  t(1) = (caja(3) - caja(1)) / w;
  t(4) = -(caja(4) - caja(2)) / h;
  t(5) = caja(1);
  t(6) = caja(4);
  multiplica(%addr(t) : %addr(m) : %addr(m));
  for k = i to i + txPartes(i) - 1;
    if not colocaTextura(k : %addr(m));
      return *on;                // sin memoria
    endif;
  endfor;
  return *on;
end-proc;

dcl-proc hoSombra;                       // puede llevar sombreados? Los de sus patrones cuentan
  dcl-pi *n ind;
    xo       int(20) value;
    recursos int(20) value;
  end-pi;
  if dato(xo : '/Resources') >= 0;
    recursos = dato(xo : '/Resources');
  endif;
  return dato(recursos : '/Shading') >= 0 or dato(recursos : '/Pattern') >= 0;
end-proc;

// El primer grupo que repite mucho, dibujado en su propia textura, como los que lleva dentro, y colocado entero. Solo si va
// girado: derecho, los de dentro ya se funden sobre su rejilla, que es la de la pagina. Y solo si no hace mas que colocar grupos
// aislados: lo que pinte el mismo, con todo su detalle. Colocarlo entero lo remuestrea una vez mas, y solo se gana si a cambio
// casan los de dentro: con varios grupos uno dentro de otro (PR_NIVELES), y copias de la mitad de lado, la cuarta parte...
// *off si hay que dibujarlo como siempre.
dcl-proc grupoPrimero;
  dcl-pi *n ind;
    xo       int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s caja  float(8) dim(4);
  dcl-s mf    float(8) dim(6);
  dcl-s m     float(8) dim(6);
  dcl-s w     float(8);
  dcl-s h     float(8);
  dcl-s hecho ind inz(*off);
  dcl-s i     int(10);
  dcl-s antes int(10);
  dcl-s habia int(10);
  dcl-s malas int(10);
  if pesoHondo < PR_NIVELES or enTextura or prEstado <> PR_NADA or muestrasLado() < MUESTRASG or (txTotal > MAXTEXTOT / 2 and prQueda <> xo)
     or not medidasForm(xo : %addr(caja) : %addr(mf) : %addr(m));
    return *off;
  endif;
  w = (caja(3) - caja(1)) * MUESTRASG;               // en muestras
  h = (caja(4) - caja(2)) * MUESTRASG;
  if %min(%abs(m(1)) : %abs(m(2))) * w < 1 and %min(%abs(m(3)) : %abs(m(4))) * h < 1;
    return *off;                                     // de lado a lado no se desvia ni una
  endif;
  texeles = 1;
  if ladoTextura(%sqrt(m(1) * m(1) + m(2) * m(2)) * w : *on) > MAXTEX or ladoTextura(%sqrt(m(3) * m(3) + m(4) * m(4)) * h : *on) > MAXTEX;
    return *off;
  endif;
  gcVuelca();
  prEstado = PR_MIRA;
  prGrupos = 0;
  prAncho = %sqrt(m(1) * m(1) + m(2) * m(2)) * (caja(3) - caja(1));
  prAlto = %sqrt(m(3) * m(3) + m(4) * m(4)) * (caja(4) - caja(2));
  oculto += 1;
  if apilaLimpio(*on);
    interpretaForm(xo : recursos : prof);
    desapila();
  endif;
  oculto -= 1;
  hecho = prEstado = PR_MIRA and prGrupos > 0 and prGrupos <= TOPECO and pError = *null;
  prEstado = PR_NADA;
  if not hecho;
    return pError <> *null;
  endif;
  guardando = *on;
  prDentro = *on;
  prRinde = *off;
  habia = nTex;
  malas = nHoNo;
  for i = 1 to PR_VECES;         // si se ha parado al hacer la de uno de dentro, a la siguiente ya la encuentra
    antes = nTex;
    hecho = grupoRepetido(xo : recursos : prof : *off : *on);
    if prRinde;
      pError = *null;
      hecho = *off;
      nHoNo = malas;
      gcVirgen = *null;
      gcOlvida();
      leave;
    elseif hecho or nTex = antes;
      leave;
    endif;
  endfor;
  prDentro = *off;
  guardando = *off;
  if hecho and pError = *null;
    gcVuelca();
    if txXo(nTex) = xo and aEnt64(txAncho(nTex)) * txAlto(nTex) > MAXTEXTOT / 16;
      if prTirada = xo;          // pero si el mismo vuelve, hacerla cada vez cuesta mucho mas
        prQueda = xo;
      else;
        prTirada = xo;
        texturaFuera();          // tan grande no se queda: quitaria el sitio a otras
      endif;
    endif;
  elseif not hecho and txTotal > MAXTEXTOT / 2;
    dow nTex > habia;            // para nada: que no quiten calidad a las que vienen
      texturaFuera();
    enddo;
  endif;
  return hecho;
end-proc;

// El formulario xo, dentro del de grupoPrimero: mide la mitad, la cuarta parte... o algo menos, y casa con su textura?
dcl-proc prCasa;
  dcl-pi *n ind;
    xo int(20) value;
  end-pi;
  dcl-s caja float(8) dim(4);
  dcl-s mf   float(8) dim(6);
  dcl-s m    float(8) dim(6);
  return medidasForm(xo : %addr(caja) : %addr(mf) : %addr(m))
         and prMitad(%sqrt(m(1) * m(1) + m(2) * m(2)) * (caja(3) - caja(1)) / prAncho)
         and prMitad(%sqrt(m(3) * m(3) + m(4) * m(4)) * (caja(4) - caja(2)) / prAlto);
end-proc;

// Al empezar con el grupo xo, que repite mucho y ya se ha pesado. Una textura mayor de lo que hace falta le saca mas detalle a lo
// pequeno; si lo que hay al final de tantos grupos, cada uno la mitad que el que lo lleva, no llega a un pixel, sobra.
dcl-proc ladoMinimo;
  dcl-pi *n;
    xo int(20) value;
  end-pi;
  dcl-s caja float(8) dim(4);
  dcl-s mf   float(8) dim(6);
  dcl-s m    float(8) dim(6);
  dcl-s x    float(8);
  dcl-s i    int(10);
  ladoMin = MINTEX;
  if not medidasForm(xo : %addr(caja) : %addr(mf) : %addr(m));
    return;
  endif;
  x = %max(%sqrt(m(1) * m(1) + m(2) * m(2)) * (caja(3) - caja(1)) : %sqrt(m(3) * m(3) + m(4) * m(4)) * (caja(4) - caja(2)));
  for i = 1 to pesoHondo;
    x = x / 2;
  endfor;
  if x < 1;
    ladoMin = MINHONDO;
  endif;
end-proc;

dcl-proc prMitad;
  dcl-pi *n ind;
    x float(8) value;
  end-pi;
  dcl-s i int(10);
  for i = 1 to 12;
    if x > 0.5005;               // como en ladoTextura
      leave;
    endif;
    x *= 2;
  endfor;
  return x > 0.876 and x < 1.001;
end-proc;

dcl-proc texturaFuera;           // la ultima
  dcl-s k int(10);
  for k = (nTex - 1) * NMIP + 1 to nTex * NMIP;
    libera(txMip(k));
    txMip(k) = *null;
  endfor;
  libera(txBloq(nTex));
  txBloq(nTex) = *null;
  libera(txEstado(nTex));
  txTotal -= aEnt64(txAncho(nTex) + 2) * (txAlto(nTex) + 2);
  nTex -= 1;
end-proc;

// ------------------------------------------------------------------ grupos no aislados
// Lo que se pinta dentro con un modo de fusion se funde con el grupo puesto encima de lo que ya habia debajo de el,
// pero en la capa del grupo solo queda lo suyo. Los que no usan modos de fusion dan igual que aislados.
dcl-s fondoPara pointer;                 // capa del grupo, y lo que tiene debajo
dcl-s pFondo    pointer;

dcl-proc fundeSobre;                     // como fundeFila, con el fondo en pF
  dcl-pi *n;
    pD   pointer value;
    pF   pointer value;
    pS   pointer value;
    n    int(10) value;
    modo int(10) value;
  end-pi;
  dcl-s d  float(4) dim(1) based(pD);
  dcl-s f  float(4) dim(1) based(pF);
  dcl-s s  float(4) dim(1) based(pS);
  dcl-s i  int(20);
  dcl-s k  int(10);
  dcl-s sa float(8);
  dcl-s da float(8);
  dcl-s ub float(8);
  dcl-s cb float(8) dim(3);
  dcl-s cs float(8) dim(3);
  dcl-s cr float(8) dim(3);
  for i = 0 to n - 1;
    sa = s(4 * i + 4);
    if sa <= 0;
      iter;
    endif;
    da = d(4 * i + 4);
    ub = da + f(4 * i + 4) * (1 - da);
    if ub > 1 - FU_NADA;
      ub = 1;
    endif;
    for k = 1 to 3;
      cs(k) = s(4 * i + k) / sa;
      cr(k) = cs(k);
      if ub > 0;
        cb(k) = (d(4 * i + k) + f(4 * i + k) * (1 - da)) / ub;
      endif;
    endfor;
    if ub > 0;
      fundeTres(modo : %addr(cb) : %addr(cs) : %addr(cr));
    endif;
    for k = 1 to 3;
      d(4 * i + k) = d(4 * i + k) * (1 - sa) + sa * ((1 - ub) * cs(k) + ub * cr(k));
    endfor;
    d(4 * i + 4) = da + sa - da * sa;
  endfor;
end-proc;

dcl-c MAXUF 4096;                        // potencia de dos
dcl-c UF_NOMBRES 200000;                 // que se miran en una pagina
dcl-c UF_HONDO   200;
dcl-c UF_NO      0;
dcl-c UF_MULTI   1;           // solo /Multiply
dcl-c UF_SI      2;
dcl-c UF_MIRANDO 3;
dcl-c UF_DUDA    4;           // mas lo visto: falta lo de uno que se esta mirando
dcl-c MAXUF2 8192;                       // la segunda mitad, para usaOpacidad
dcl-s ufRe int(20) dim(MAXUF2);          // diccionario de recursos + 1 y lo que se vio en el
dcl-s ufQue int(10) dim(MAXUF2);
dcl-s ufDesde int(10);                   // 0, o MAXUF si lo que se busca es algo que se transparente
dcl-s ufN  int(10);
dcl-s ufCiclo ind;                       // se ha llegado a uno que se esta mirando

// Hay algo que se transparente en estos recursos? Si no, la forma de lo que pinten es su opacidad. Se mira como en usaFusion
dcl-proc usaOpacidad;
  dcl-pi *n ind;
    re int(20) value;
  end-pi;
  dcl-s si ind;
  ufDesde = MAXUF;
  si = usaFusion(re : 0) > UF_NO;
  ufDesde = 0;
  return si;
end-proc;

// Un mosaico puede fundir dentro de sus recursos y un sombreado en el propio patron.
dcl-proc fundePatron;
  dcl-pi *n ind;
    pat int(20) value;
  end-pi;
  if numero(dato(pat : '/PatternType') : 0) = 2;
    return modoFusion(dato(dato(pat : '/ExtGState') : '/BM')) <> 0;
  endif;
  return usaFusion(dato(pat : '/Resources') : 0) > UF_NO;
end-proc;

// Hay algun /BM que no sea /Normal en estos recursos, o en los de los formularios, mosaicos y letras Type3 que llevan? Si hay
// tantos que no se pueden mirar todos, se dice que si: solo cuesta tiempo. Devuelve UF_NO, UF_MULTI o UF_SI. En hondo, un 0
// Los recursos que se nombran en circulo quedan en duda hasta que acaba la consulta: se miran una vez, y no una por grupo
dcl-proc usaFusion;
  dcl-pi *n int(10);
    re    int(20) value;
    hondo int(10) value;
  end-pi;
  dcl-s q  int(20);
  dcl-s v  int(20);
  dcl-s s  int(10);
  dcl-s cual int(10);
  dcl-s si int(10) inz(UF_NO);
  dcl-s otra int(10);
  dcl-s gs ind;
  if re < 0;
    return UF_NO;
  endif;
  if hondo = 0;
    ufCiclo = *off;
  endif;
  s = %int(%bitand(%shr(re * 40503 : 7) : MAXUF - 1)) + 1 + ufDesde;
  if ufRe(s) = re + 1;
    if ufQue(s) = UF_MIRANDO;
      ufCiclo = *on;
      return UF_NO;
    elseif ufQue(s) >= UF_DUDA;
      ufCiclo = *on;
      return ufQue(s) - UF_DUDA;
    endif;
    return ufQue(s);
  endif;
  if hondo > UF_HONDO or ufN > UF_NOMBRES;
    return UF_SI;
  endif;
  ufCuesta(re);
  ufRe(s) = re + 1;
  ufQue(s) = UF_MIRANDO;
  for cual = 1 to 4;
    if cual = 1;
      q = dato(re : '/ExtGState');
    elseif cual = 2;
      q = dato(re : '/XObject');
    elseif cual = 3;
      q = dato(re : '/Pattern');
    else;
      q = dato(re : '/Font');
    endif;
    if q < 0;
      iter;
    endif;
    if pieza(pPdf : nPdf : q) <> T_ABRED;
      iter;
    endif;
    dow si < UF_SI and pieza(pPdf : nPdf : q) = T_NOMBRE;
      ufN += 1;
      v = valor(q);
      ufCuesta(v);
      gs = cual = 1;
      if cual = 3 and numero(dato(v : '/PatternType') : 0) = 2;
        gs = *on;
        v = dato(v : '/ExtGState');
      endif;
      if ufN > UF_NOMBRES;
        si = UF_SI;
      elseif gs and ufDesde > 0;
        if numero(dato(v : '/ca') : 1) <> 1 or numero(dato(v : '/CA') : 1) <> 1
           or (dato(v : '/SMask') >= 0 and not esNombre(dato(v : '/SMask') : '/None'));
          si = UF_SI;
        endif;
      elseif cual = 2 and ufDesde > 0 and esNombre(dato(v : '/Subtype') : '/Image');
        if imMascaraDe(v : '/SMask') >= 0 or numero(dato(v : '/SMaskInData') : 0) >= 1;
          si = UF_SI;
        endif;
      elseif gs;
        v = dato(v : '/BM');
        if esNombre(v : '/Multiply');
          si = UF_MULTI;
        elseif v >= 0 and not esNombre(v : '/Normal') and not esNombre(v : '/Compatible');
          si = UF_SI;
        endif;
      elseif (cual = 2 and esNombre(dato(v : '/Subtype') : '/Form')) or cual = 3
             or (cual = 4 and esNombre(dato(v : '/Subtype') : '/Type3'));
        otra = usaFusion(dato(v : '/Resources') : hondo + 1);      // sin ellos valen los de fuera, que son estos
        si = %max(si : otra);
      endif;
      if not saltaValor(q);
        leave;
      endif;
    enddo;
    if si = UF_SI;
      leave;
    endif;
  endfor;
  ufRe(s) = re + 1;                      // otro ha podido quitarle el sitio
  ufQue(s) = si;
  if si < UF_SI and ufCiclo and hondo > 0;
    ufQue(s) = UF_DUDA + si;             // lo que falta lo mira quien lo ha llamado
  elseif ufCiclo and hondo = 0;
    for s = 1 + ufDesde to MAXUF + ufDesde;     // si en todo lo mirado no hay nada mas, en ellos tampoco
      if ufQue(s) >= UF_DUDA;
        ufQue(s) -= UF_DUDA;
        if ufQue(s) <> si;
          ufRe(s) = 0;
        endif;
      endif;
    endfor;
  endif;
  return si;
end-proc;

dcl-proc ufCuesta;                       // un diccionario enorme cuenta por muchos nombres: se recorre entero al buscar en el
  dcl-pi *n;
    d int(20) value;
  end-pi;
  dcl-s q int(20);
  q = d;
  if d >= 0;
    saltaValor(q);                       // si no se cierra tambien: ha llegado hasta el final del fichero
    ufN += %div(%max(0 : q - d) : 32);
  endif;
end-proc;

dcl-proc ufEmpieza;                      // otra pagina
  if ufN > UF_NOMBRES;                   // lo que se dijo por no mirar mas no vale para esta
    llena(%addr(ufRe) : 0 : MAXUF2 * 8);
  endif;
  ufN = 0;
end-proc;

// Lo que ve debajo un grupo no aislado que se pinta sobre la capa activa. propio: hay que liberarlo
dcl-proc fondoDeGrupo;
  dcl-pi *n pointer;
    propio ind;
  end-pi;
  dcl-s p pointer;
  dcl-s d float(4) dim(1) based(p);
  dcl-s f float(4) dim(1) based(pFondo);
  dcl-s i int(20);
  dcl-s n int(20);
  dcl-s a float(4);
  propio = *off;
  if pCapa = liCapa;                     // en la de otro grupo, lo que no se ha tocado ya vale: es cero
    liCaja();
  endif;
  if fondoPara <> pCapa or pFondo = *null;
    return pCapa;
  endif;
  n = ancho;                             // dentro de otro que tampoco lo es: su capa sobre su fondo
  n = n * alto;
  p = reserva(n * 16);
  if p = *null;
    falla('no hay memoria para una capa');
    return *null;
  endif;
  copia(p : pCapa : n * 16);
  for i = 0 to n - 1;
    a = 1 - d(4 * i + 4);
    d(4 * i + 1) = d(4 * i + 1) + a * f(4 * i + 1);
    d(4 * i + 2) = d(4 * i + 2) + a * f(4 * i + 2);
    d(4 * i + 3) = d(4 * i + 3) + a * f(4 * i + 3);
    d(4 * i + 4) = d(4 * i + 4) + a * f(4 * i + 4);
  endfor;
  propio = *on;
  return p;
end-proc;
