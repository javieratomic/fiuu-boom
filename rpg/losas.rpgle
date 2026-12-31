**FREE
// Fiuu-Boom: las teselas de un patron de mosaico, una a una pero en su sitio justo. Cada tesela se
// dibuja en un lienzo del tamano de su /BBox, no en uno como la pagina, y se guarda: el dibujo solo
// depende del patron y de en que parte de un pixel cae su origen, asi que la siguiente que caiga igual
// (en este relleno o en otro de la pagina) solo se copia.
//
// Eso vale si las teselas se ponen unas sobre otras sin mas. Si algo de dentro funde con el fondo, o si
// la tesela es grande, se dibuja directamente sobre un recorte de la capa que luego se devuelve.

dcl-c LS_PATRONES 1024;
dcl-c LS_HUECOS   65536;         // potencia de 2
dcl-c LS_LLENO    49152;
dcl-c LS_BYTES    134217728;     // lo que se guarda, como mucho
dcl-c LS_COPIA    300000;        // desde estos ya no se guarda
dcl-c LS_GRANDE   100000;        // pixeles de una tesela que se dibuja ya en su sitio
dcl-c LS_PARTES   1048576;       // partes de pixel que se distinguen

dcl-s lsN      int(10);                      // patrones vistos
dcl-s lsPat    int(20) dim(LS_PATRONES);
dcl-s lsRec    int(20) dim(LS_PATRONES);
dcl-s lsM      float(8) dim(4096);           // la parte lineal de su matriz: 4 por patron
dcl-s lsColor  float(8) dim(3072);           // y el color, si va dentro
dcl-s lsForma  ind dim(LS_PATRONES);         // detras de cada una va su forma, un float(4) por pixel
dcl-s lsHay    int(10);
dcl-s lsTotal  int(20);
dcl-s lsClave  int(20) dim(LS_HUECOS);       // 0, hueco libre
dcl-s lsDatos  pointer dim(LS_HUECOS);       // *null: solo se ha dibujado lo que asomaba
dcl-s lsX      int(10) dim(LS_HUECOS);       // sitio y tamano, desde el pixel del origen
dcl-s lsY      int(10) dim(LS_HUECOS);
dcl-s lsW      int(10) dim(LS_HUECOS);
dcl-s lsH      int(10) dim(LS_HUECOS);

dcl-proc vaciaLosas;             // entre paginas
  dcl-s i int(10);
  if lsHay > 0;
    for i = 1 to LS_HUECOS;
      if lsClave(i) <> 0;
        libera(lsDatos(i));
        lsClave(i) = 0;
      endif;
    endfor;
  endif;
  lsHay = 0;
  lsTotal = 0;
  lsN = 0;
end-proc;

dcl-c SF_TOPE 20000;             // diccionarios de recursos que se miran, como mucho
dcl-s sfMirados int(10);

// ¿Se pinta todo con fusion normal? Se mira en los recursos, sin interpretar nada.
dcl-proc sinFundir;
  dcl-pi *n ind;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s q   int(20);
  dcl-s v   int(20);
  dcl-s bm  int(20);
  dcl-s cual int(10);
  if prof = 0;
    sfMirados = 0;
  endif;
  sfMirados += 1;
  if prof > 4 or sfMirados > SF_TOPE;       // con muchos nombres por nivel, son su producto
    return *off;
  endif;
  for cual = 1 to 4;
    if cual = 1;
      q = dato(recursos : '/ExtGState');
    elseif cual = 2;
      q = dato(recursos : '/XObject');
    elseif cual = 3;
      q = dato(recursos : '/Font');
    else;
      q = dato(recursos : '/Pattern');
    endif;
    if q < 0;
      iter;
    endif;
    if pieza(pPdf : nPdf : q) <> T_ABRED;
      return *off;
    endif;
    dow pieza(pPdf : nPdf : q) = T_NOMBRE;
      v = valor(q);
      if not saltaValor(q);
        return *off;
      endif;
      if cual = 1;
        bm = dato(v : '/BM');
        if bm >= 0 and not esNombre(bm : '/Normal');
          return *off;
        endif;
      elseif cual = 2 and not esNombre(dato(v : '/Subtype') : '/Image');
        if not sinFundir(dato(v : '/Resources') : prof + 1);
          return *off;
        endif;
      elseif cual = 3 and esNombre(dato(v : '/Subtype') : '/Type3');
        return *off;
      elseif cual = 4 and usaFusion(dato(v : '/Resources') : 0) > UF_NO;
        return *off;
      endif;
    enddo;
  endfor;
  return *on;
end-proc;

// El patron, con esa matriz y ese color (*null si el color se pone despues), o 0 si no cabe
dcl-proc patronLosa;
  dcl-pi *n int(10);
    pat      int(20) value;
    recursos int(20) value;
    pM       pointer value;
    pColor   pointer value;
  end-pi;
  dcl-s m float(8) dim(4) based(pM);
  dcl-s c float(8) dim(3) based(pColor);
  dcl-s t float(8) dim(3);
  dcl-s i int(10);
  if pColor <> *null;
    copia(%addr(t) : pColor : 24);
  endif;
  for i = 1 to lsN;
    if lsPat(i) = pat and lsRec(i) = recursos and lsM(4 * i - 3) = m(1) and lsM(4 * i - 2) = m(2)
       and lsM(4 * i - 1) = m(3) and lsM(4 * i) = m(4)
       and lsForma(i) = (pForma <> *null) and lsColor(3 * i - 2) = t(1) and lsColor(3 * i - 1) = t(2) and lsColor(3 * i) = t(3);
      return i;
    endif;
  endfor;
  if lsN >= LS_PATRONES;
    return 0;
  endif;
  lsN += 1;
  lsPat(lsN) = pat;
  lsRec(lsN) = recursos;
  lsForma(lsN) = pForma <> *null;
  copia(%addr(lsM) + (lsN - 1) * 32 : pM : 32);
  copia(%addr(lsColor) + (lsN - 1) * 24 : %addr(t) : 24);
  return lsN;
end-proc;

dcl-proc sitioLosa;              // hueco de esa clave, o el libre donde iria
  dcl-pi *n int(10);
    clave int(20) value;
  end-pi;
  dcl-s i int(10);
  i = %int(%bitand(%bitxor(clave * 40503 : %shr(clave : 17)) : LS_HUECOS - 1)) + 1;
  dow lsClave(i) <> 0 and lsClave(i) <> clave;
    i = %bitand(i : LS_HUECOS - 1) + 1;
  enddo;
  return i;
end-proc;

// ------------------------------------------------------------------ dibujar una

dcl-s lsDirecto ind;              // sin lienzo propio: hay un recorte puesto, con las medidas de la pagina
dcl-s ldDatos  pointer;          // contenido y lo demas, igual para todas las de un relleno
dcl-s ldTam    int(20);
dcl-s ldRec    int(20);
dcl-s ldProf   int(10);
dcl-s ldCaja   float(8) dim(4);
dcl-s ldM      float(8) dim(6);

// Dibuja una tesela en pLienzo, de w x h, con el origen en (x, y)
dcl-proc dibujaLosa;
  dcl-pi *n;
    pLienzo pointer value;
    w       int(10) value;
    h       int(10) value;
    x       float(8) value;
    y       float(8) value;
    pRe     pointer value;       // lo que se puede tocar, en int(10), o *null si es todo
  end-pi;
  dcl-s re    int(10) dim(4) based(pRe);
  dcl-s i     int(10);
  dcl-s wAn   int(10);
  dcl-s hAn   int(10);
  dcl-s antes pointer;
  dcl-s datos pointer;
  dcl-s tam   int(20);
  dcl-s rec1  int(20);
  dcl-s prof  int(10);
  dcl-s caja  float(8) dim(4);
  dcl-s m     float(8) dim(6);
  dcl-s direc ind;
  if not apila();
    return;
  endif;
  // dentro puede haber otro mosaico
  datos = ldDatos;
  tam = ldTam;
  rec1 = ldRec;
  prof = ldProf;
  copia(%addr(caja) : %addr(ldCaja) : 32);
  copia(%addr(m) : %addr(ldM) : 48);
  wAn = ancho;
  hAn = alto;
  antes = pCapa;
  ancho = w;
  alto = h;
  pCapa = pLienzo;
  copia(%addr(g) : %addr(m) : 32);
  g(5) = x;
  g(6) = y;
  g(G_REC + 1) = 0;
  g(G_REC + 2) = 0;
  g(G_REC + 3) = w;
  g(G_REC + 4) = h;
  if pRe <> *null;
    for i = 1 to 4;
      g(G_REC + i) = re(i);
    endfor;
  endif;
  copia(%addr(matBase) : %addr(g) : 48);
  reCelda = *on;
  recortaCaja(%addr(caja));
  reCelda = *off;
  direc = lsDirecto;
  lsDirecto = *off;
  contenido(datos : tam : rec1 : prof);
  lsDirecto = direc;
  desapila();
  ancho = wAn;
  alto = hAn;
  pCapa = antes;
  ldDatos = datos;
  ldTam = tam;
  ldRec = rec1;
  ldProf = prof;
  copia(%addr(ldCaja) : %addr(caja) : 32);
  copia(%addr(ldM) : %addr(m) : 48);
end-proc;

// Directamente sobre lo que hay en la capa, donde solo toca [x0, x1) x [y0, y1)
dcl-proc losaEncima;
  dcl-pi *n;
    x0 int(10) value;
    y0 int(10) value;
    x1 int(10) value;
    y1 int(10) value;
    tx float(8) value;
    ty float(8) value;
  end-pi;
  dcl-s p pointer;
  dcl-s w int(20);
  dcl-s y int(10);
  dcl-s fonP pointer;
  dcl-s fon  pointer;
  dcl-s f    pointer inz(*null);
  dcl-s fo   pointer inz(*null);       // la forma, igual
  dcl-s foAnt pointer;
  dcl-s re   int(10) dim(4);
  w = x1 - x0;
  if w <= 0 or y1 <= y0;
    return;
  endif;
  if lsDirecto or w * (y1 - y0) * 8 >= aEnt64(ancho) * alto or w * (y1 - y0) >= LS_GRANDE;      // copiar el trozo y devolverlo cuesta mas
    re(1) = x0;
    re(2) = y0;
    re(3) = x1;
    re(4) = y1;
    dibujaLosa(pCapa : ancho : alto : tx : ty : %addr(re));
    return;
  endif;
  p = reserva(w * (y1 - y0) * 16);
  if pForma <> *null;
    fo = reserva(w * (y1 - y0) * 4);
  endif;
  if p = *null or (pForma <> *null and fo = *null);
    falla('no hay memoria para un patron');
    libera(p);
    libera(fo);
    return;
  endif;
  for y = y0 to y1 - 1;
    liVale(pCapa : y : x0 : x1);
    copia(p + (y - y0) * w * 16 : pCapa + (aEnt64(y) * ancho + x0) * 16 : w * 16);
    if fo <> *null;
      copia(fo + (y - y0) * w * 4 : pForma + (aEnt64(y) * ancho + x0) * 4 : w * 4);
    endif;
  endfor;
  fonP = fondoPara;
  fon = pFondo;
  if fondoPara = pCapa and pFondo <> *null and w > 0 and y1 > y0;   // con su trozo de lo que hay debajo
    f = reserva(w * (y1 - y0) * 16);
    if f = *null;
      falla('no hay memoria para un patron');
      libera(p);
      libera(fo);
      return;
    endif;
    for y = y0 to y1 - 1;
      copia(f + (y - y0) * w * 16 : pFondo + (aEnt64(y) * ancho + x0) * 16 : w * 16);
    endfor;
    pFondo = f;
    fondoPara = p;
  endif;
  foAnt = pForma;
  pForma = fo;
  dibujaLosa(p : %int(w) : y1 - y0 : tx - x0 : ty - y0 : *null);
  pForma = foAnt;
  fondoPara = fonP;
  pFondo = fon;
  libera(f);
  for y = y0 to y1 - 1;
    copia(pCapa + (aEnt64(y) * ancho + x0) * 16 : p + (y - y0) * w * 16 : w * 16);
    if fo <> *null;
      copia(pForma + (aEnt64(y) * ancho + x0) * 4 : fo + (y - y0) * w * 4 : w * 4);
    endif;
  endfor;
  libera(p);
  libera(fo);
end-proc;

// ------------------------------------------------------------------ ponerlas

dcl-s plP     pointer;           // la fila 0 de la capa en la tesela, y lo que mide de ancho
dcl-s plW     int(20);
dcl-s plTinte pointer;

dcl-proc losaForma;              // la forma de n pixeles de una, sobre la de la capa
  dcl-pi *n;
    pD pointer value;
    pO pointer value;
    n  int(10) value;
  end-pi;
  dcl-s d float(4) dim(1) based(pD);
  dcl-s o float(4) dim(1) based(pO);
  dcl-s k int(10);
  for k = 1 to n;
    d(k) = d(k) * (1 - o(k)) + o(k);
  endfor;
end-proc;

dcl-proc losaFila;               // una fila de ponLosa
  dcl-pi *n;
    y int(10) value;
  end-pi;
  dcl-s t  float(4) dim(4) based(plTinte);
  dcl-s pO pointer;
  dcl-s pD pointer;
  dcl-s o  float(4) dim(4) based(pO);
  dcl-s d  float(4) dim(4) based(pD);
  dcl-s s  float(4) dim(4);
  dcl-s q  float(4);
  dcl-s k  int(10);
  dcl-s c  int(10);
  liVale(pCapa : y : cpX0 : cpX1);
  pO = plP + aEnt64(y) * plW * 16;
  pD = pCapa + (aEnt64(y) * ancho + cpX0) * 16;
  for k = cpX0 to cpX1 - 1;
    q = 1 - o(4);
    for c = 1 to 4;
      s(c) = o(c);
    endfor;
    if plTinte <> *null;
      for c = 1 to 4;
        s(c) = s(c) * t(c);
      endfor;
    endif;
    for c = 1 to 4;
      d(c) = d(c) * q + s(c);
    endfor;
    pO = pO + 16;
    pD = pD + 16;
  endfor;
end-proc;

dcl-proc ponLosa;                // en la capa, con su esquina en (x, y) y dentro del recorte
  dcl-pi *n;
    p      pointer value;
    x      int(10) value;
    y      int(10) value;
    w      int(10) value;
    h      int(10) value;
    pRe    pointer value;        // x0 y0 x1 y1, en int(10)
    pTinte pointer value;        // r g b 1, en float(4), o *null
  end-pi;
  dcl-s r  int(10) dim(4) based(pRe);
  dcl-s t  float(4) dim(4) based(pTinte);
  dcl-s pO pointer;
  dcl-s pD pointer;
  dcl-s o  float(4) dim(4) based(pO);
  dcl-s d  float(4) dim(4) based(pD);
  dcl-s s  float(4) dim(4);
  dcl-s q  float(4);
  dcl-s a  int(10);
  dcl-s z  int(10);
  dcl-s i  int(10);
  dcl-s k  int(10);
  dcl-s c  int(10);
  dcl-s fin int(10);
  a = %max(x : r(1));
  z = %min(x + w : r(3));
  i = %max(y : r(2));
  fin = %min(y + h : r(4));
  if pForma <> *null and a < z;
    for k = i to fin - 1;
      losaForma(pForma + (aEnt64(k) * ancho + a) * 4 : p + aEnt64(w) * h * 16 + (aEnt64(k - y) * w + a - x) * 4 : z - a);
    endfor;
  endif;
  if a < z and aEnt64(z - a) * (fin - i) > 60000;          // grande: entre varios hilos
    plP = p + (a - x - aEnt64(y) * w) * 16;
    plW = w;
    plTinte = pTinte;
    cpX0 = a;
    cpX1 = z;
    obra(OB_LOSA : i : fin : z - a : 16);
    return;
  endif;
  for i = i to fin - 1;
    liVale(pCapa : i : a : z);
    pO = p + (aEnt64(i - y) * w + a - x) * 16;
    pD = pCapa + (aEnt64(i) * ancho + a) * 16;
    if pTinte = *null;
      for k = a to z - 1;
        q = 1 - o(4);
        for c = 1 to 4;
          d(c) = d(c) * q + o(c);
        endfor;
        pO = pO + 16;
        pD = pD + 16;
      endfor;
    else;
      for k = a to z - 1;
        q = 1 - o(4);
        for c = 1 to 4;
          s(c) = o(c) * t(c);
        endfor;
        for c = 1 to 4;
          d(c) = d(c) * q + s(c);
        endfor;
        pO = pO + 16;
        pD = pD + 16;
      endfor;
    endif;
  endfor;
end-proc;

// Todas las teselas [i0, i1] x [j0, j1] del patron en la capa activa; pRe es lo que se va a ver de ella.
// El estado es el de partida del patron, con su color si es de los que no llevan. Cada una esta a
// (px1, py1) unidades de la anterior.
dcl-proc losas;
  dcl-pi *n;
    pat      int(20) value;
    pM       pointer value;
    pCaja    pointer value;
    px1      float(8) value;
    py1      float(8) value;
    pRe      pointer value;
    i0       int(10) value;
    i1       int(10) value;
    j0       int(10) value;
    j1       int(10) value;
    datos    pointer value;
    tam      int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s m     float(8) dim(6) based(pM);
  dcl-s caja  float(8) dim(4) based(pCaja);
  dcl-s r     int(10) dim(4) based(pRe);
  dcl-s tinte float(4) dim(4);
  dcl-s uno   float(8) dim(3);
  dcl-s pTin  pointer inz(*null);
  dcl-s guarda ind;
  dcl-s pocas ind;
  dcl-s asoma ind;
  dcl-s foAnt pointer;
  dcl-s bytes int(20);           // por pixel
  dcl-s cual  int(10) inz(0);
  dcl-s clave int(20);
  dcl-s s     int(10);
  dcl-s i     int(10);
  dcl-s j     int(10);
  dcl-s k     int(10);
  dcl-s ox    int(10);
  dcl-s oy    int(10);
  dcl-s qx    int(20);
  dcl-s qy    int(20);
  dcl-s bx    int(10);
  dcl-s by1   int(10);
  dcl-s w     int(10);
  dcl-s h     int(10);
  dcl-s p     pointer;
  dcl-s x     float(8);
  dcl-s y     float(8);
  dcl-s tx    float(8);
  dcl-s ty    float(8);
  dcl-s x0    float(8) inz(1e30);
  dcl-s x1    float(8) inz(-1e30);
  dcl-s y0    float(8) inz(1e30);
  dcl-s y1    float(8) inz(-1e30);
  foAnt = pForma;
  bytes = %si(pForma = *null : 16 : 20);
  ldDatos = datos;
  ldTam = tam;
  ldRec = recursos;
  ldProf = prof;
  copia(%addr(ldCaja) : pCaja : 32);
  copia(%addr(ldM) : pM : 48);
  for k = 0 to 3;                // lo que ocupa una, desde su origen
    x = caja(%rem(k : 2) * 2 + 1) * m(1) + caja(%div(k : 2) * 2 + 2) * m(3);
    y = caja(%rem(k : 2) * 2 + 1) * m(2) + caja(%div(k : 2) * 2 + 2) * m(4);
    x0 = %min(x0 : x);
    x1 = %max(x1 : x);
    y0 = %min(y0 : y);
    y1 = %max(y1 : y);
  endfor;
  // las grandes, y las que son una sola, sin guardar nada
  guarda = not lsDirecto and (i0 < i1 or j0 < j1) and x1 - x0 + 3 < ancho and y1 - y0 + 3 < alto and (x1 - x0) * (y1 - y0) < LS_COPIA;
  if guarda;
    guarda = sinFundir(recursos : 0);
  endif;
  if guarda;
    if sinColor;                 // de un solo color: se dibuja en blanco y se tine al ponerla
      copia(%addr(uno) : %addr(g) + G_RELL * 8 : 24);
      if dato(recursos : '/XObject') < 0 and dato(recursos : '/Shading') < 0 and dato(recursos : '/Pattern') < 0;
        for k = 1 to 3;
          tinte(k) = uno(k);
          g(G_RELL + k) = 1;
          g(G_TRAZ + k) = 1;
          uno(k) = -1;
        endfor;
        tinte(4) = 1;
        pTin = %addr(tinte);
      endif;
    endif;
    cual = patronLosa(pat : recursos : pM : %addr(uno));
  elseif (aEnt64(i1 - i0) + 1) * (j1 - j0 + 1) > MAXTESELAS;
    falla('~patron con demasiadas teselas: todavia no soportado');
    return;
  endif;
  pocas = pTin = *null and (aEnt64(i1 - i0) + 1) * (j1 - j0 + 1) <= 16;
  for j = j0 to j1;
    for i = i0 to i1;
      if pError <> *null;
        return;
      endif;
      tx = m(5) + i * px1 * m(1) + j * py1 * m(3);
      ty = m(6) + i * px1 * m(2) + j * py1 * m(4);
      if not (tx + x1 > r(1) and tx + x0 < r(3) and ty + y1 > r(2) and ty + y0 < r(4));     // tampoco si es NaN
        iter;
      endif;
      if not guarda;
        losaEncima(%int(entre(cSuelo(tx + x0) - 1 : r(1) : r(3))) : %int(entre(cSuelo(ty + y0) - 1 : r(2) : r(4))) :
                   %int(entre(cTecho(tx + x1) + 1 : r(1) : r(3))) : %int(entre(cTecho(ty + y1) + 1 : r(2) : r(4))) :
                   tx : ty);
        iter;
      endif;
      ox = %int(cSuelo(tx));
      oy = %int(cSuelo(ty));
      qx = (tx - ox) * LS_PARTES + 0.5;
      qy = (ty - oy) * LS_PARTES + 0.5;
      s = 0;
      if cual > 0;
        clave = (cual * aEnt64(2097152) + qx) * 2097152 + qy;
        s = sitioLosa(clave);
        if lsClave(s) <> 0 and lsDatos(s) <> *null;
          ponLosa(lsDatos(s) : ox + lsX(s) : oy + lsY(s) : lsW(s) : lsH(s) : pRe : pTin);
          iter;
        endif;
      endif;
      // de una que apenas asoma se dibuja solo eso, pero leyendo todo su contenido: la segunda vez, en este relleno o en otro, se guarda
      asoma = pocas;
      if asoma and s > 0;
        asoma = lsClave(s) = 0 and lsHay < LS_LLENO;
      endif;
      if asoma and (%min(tx + x1 : r(3)) - %max(tx + x0 : r(1))) * (%min(ty + y1 : r(4)) - %max(ty + y0 : r(2))) * 8 < (x1 - x0) * (y1 - y0);
        if s > 0;
          lsClave(s) = clave;
          lsDatos(s) = *null;
          lsHay += 1;
        endif;
        losaEncima(%int(entre(cSuelo(tx + x0) - 1 : r(1) : r(3))) : %int(entre(cSuelo(ty + y0) - 1 : r(2) : r(4))) :
                   %int(entre(cTecho(tx + x1) + 1 : r(1) : r(3))) : %int(entre(cTecho(ty + y1) + 1 : r(2) : r(4))) :
                   tx : ty);
        iter;
      endif;
      x = qx / (LS_PARTES * 1.0);
      y = qy / (LS_PARTES * 1.0);
      bx = %int(cSuelo(x + x0));
      by1 = %int(cSuelo(y + y0));
      w = %int(cTecho(x + x1)) - bx + 1;
      h = %int(cTecho(y + y1)) - by1 + 1;
      p = reservaCeros(aEnt64(w) * h : bytes);
      if p = *null;
        falla('no hay memoria para un patron');
        return;
      endif;
      if foAnt <> *null;
        pForma = p + aEnt64(w) * h * 16;
      endif;
      dibujaLosa(p : w : h : x - bx : y - by1 : *null);
      pForma = foAnt;
      if pError <> *null;
        libera(p);
        return;
      endif;
      ponLosa(p : ox + bx : oy + by1 : w : h : pRe : pTin);
      if s > 0;
        s = sitioLosa(clave);    // dentro puede haber otro mosaico que haya guardado las suyas
      endif;
      if s = 0 or lsHay >= LS_LLENO or lsTotal + aEnt64(w) * h * bytes > LS_BYTES;
        libera(p);
        iter;
      endif;
      if lsClave(s) = 0;
        lsHay += 1;
      endif;
      lsClave(s) = clave;
      lsDatos(s) = p;
      lsX(s) = bx;
      lsY(s) = by1;
      lsW(s) = w;
      lsH(s) = h;
      lsTotal += aEnt64(w) * h * bytes;
    endfor;
  endfor;
end-proc;
