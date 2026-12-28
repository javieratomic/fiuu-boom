**FREE
// Fiuu-Boom: sombreados. Los de funcion (tipo 1) con una funcion PostScript van repartidos
// entre hilos y, si tiene rondas, por su ruta rapida; el resto, por lotes en pintaFila.

dcl-c MAXHILOS 64;

dcl-s shTipo   int(10);
dcl-s shInv    float(8) dim(6);  // de pixeles al espacio del sombreado
dcl-s shInvD   float(8) dim(4);  // y a su dominio (tipo 1), desde donde diga alDominio: lo que da la columna del pixel y lo que da la fila
dcl-s sdEsq    float(8) dim(2);  // para cada una, lo que vale en la esquina de arriba a la izquierda,
dcl-s sdHacia  float(8) dim(2);  // hacia donde crece, 1 o -1,
dcl-s sdOri    float(8) dim(2);  // y donde cae el origen del dominio, que se resta antes
dcl-s sdPuntos float(8);         // cuanto miden sdPix pixeles
dcl-s sdPix    float(8);
dcl-s pgBase   float(8) dim(6);  // de la pagina a sus pixeles, sin nada mas
dcl-s pgCruza  ind;              // esta echada: su x va con las filas
dcl-s pgEsq    float(8) dim(2);  // x e y de su esquina de arriba a la izquierda, tal como se ve
dcl-s pgHacia  float(8) dim(2);  // 1 o -1: hacia donde crecen desde ahi
dcl-s pgPuntos float(8);         // el lado mayor, en puntos y en pixeles
dcl-s pgPix    float(8);
dcl-s shDom    float(8) dim(4);
dcl-s shBorde  float(8) dim(4);  // lo mismo con una holgura: un pixel justo en el borde es de dentro, lo deje donde lo deje el redondeo
dcl-s shRango  float(8) dim(8);
dcl-s shComp   int(10);
dcl-s shEsp    int(20);
dcl-s shFn     int(20);
dcl-s shPos    float(8) dim(6);  // /Coords
dcl-s shAntes  ind;              // /Extend
dcl-s shDespues ind;
dcl-s shCaja   float(8) dim(4);
dcl-s shHayCaja ind;
dcl-s shFondo  float(8) dim(3);
dcl-s shHayFondo ind;
dcl-s pTabla   pointer;          // 1024 colores a lo largo del eje: r, g y b, en float(8)
dcl-s pLote    pointer;          // sitio para un lote

dcl-s cierre   int(20) dim(16);
dcl-s sigTanda int(20);
dcl-s numPix   int(20);
dcl-s finPix   int(20);          // hasta donde dan los hilos: lo de detras se lo ha quedado la grafica
dcl-s soListo  ind;              // «cierre» ya esta iniciado

// Los ultimos ejes de colores calculados: funcion (mas 1), espacio y dominio
dcl-c MAXEJES 16;
dcl-s ejFn    int(20) dim(MAXEJES);
dcl-s ejEsp   int(20) dim(MAXEJES);
dcl-s ejA     float(8) dim(MAXEJES);
dcl-s ejB     float(8) dim(MAXEJES);
dcl-s pEjes   pointer;
dcl-s ejToca  int(10);

// El punto del dominio (tipo 1) que cae en un sitio de la capa, en pixeles. Si no hay nada entre el sombreado y la pagina
// se pasa primero a puntos de ella, que no redondea la escala; si hay otra matriz ya va junta con la escala, y se parte de
// los pixeles. El origen se resta antes y cada pixel sale solo de sus numeros, sin ir sumando: hay funciones en que el
// ultimo bit cambia el color. Las cuentas van de una en una para que no se fundan producto y suma.
dcl-proc enDominio inline;
  dcl-pi *n;
    cx float(8) value;
    cy float(8) value;
    u  float(8);
    v  float(8);
  end-pi;
  dcl-s a float(8);
  dcl-s b float(8);
  dcl-s x float(8);
  dcl-s y float(8);
  x = desdeOrigen(cx : sdPuntos : sdPix : sdHacia(1) : sdEsq(1) : sdOri(1));
  y = desdeOrigen(cy : sdPuntos : sdPix : sdHacia(2) : sdEsq(2) : sdOri(2));
  a = shInvD(1) * x;
  b = shInvD(3) * y;
  u = a + b;
  a = shInvD(2) * x;
  b = shInvD(4) * y;
  v = a + b;
end-proc;

dcl-proc desdeOrigen inline;
  dcl-pi *n float(8);
    c      float(8) value;
    puntos float(8) value;
    pix    float(8) value;
    hacia  float(8) value;
    esq    float(8) value;
    ori    float(8) value;
  end-pi;
  c = c * puntos;
  c = c / pix;
  c = c * hacia;
  c = esq + c;
  return c - ori;
end-proc;

// shInvD y lo que le sigue, con la matriz pM que lleva del dominio al espacio del sombreado y pE, la de ese espacio a pixeles
dcl-proc alDominio;
  dcl-pi *n ind;
    pM pointer value;
    pE pointer value;
  end-pi;
  dcl-s e float(8) dim(6) based(pE);
  dcl-s m float(8) dim(6);
  dcl-s x float(8);
  dcl-s y float(8);
  dcl-s a float(8);
  dcl-s b float(8);
  dcl-s c float(8);
  dcl-s d float(8);
  dcl-s l float(8);
  dcl-s u float(8);
  dcl-s p float(8);
  dcl-s i int(10);
  dcl-s k int(10);
  dcl-s cambia ind;
  dcl-s directo ind inz(*on);           // no hay nada entre el sombreado y la pagina
  for i = 1 to 6;
    directo = directo and e(i) = pgBase(i);
  endfor;
  if directo;
    copia(%addr(m) : pM : 48);
    sdPuntos = pgPuntos;
    sdPix = pgPix;
  else;
    multiplica(pM : pE : %addr(m));
    sdPuntos = 1;
    sdPix = 1;
  endif;
  // la inversa, por eliminacion y con el pivote mayor
  cambia = %abs(m(2)) > %abs(m(1));
  a = %si(cambia : m(2) : m(1));
  c = %si(cambia : m(4) : m(3));
  b = %si(cambia : m(1) : m(2));
  d = %si(cambia : m(3) : m(4));
  if a = 0;
    return *off;
  endif;
  a = 1 / a;
  l = b * a;
  p = l * c;
  u = d - p;
  if u = 0;
    return *off;
  endif;
  u = 1 / u;
  for i = 1 to 2;
    x = %si((i = 1) = cambia : 0 : 1);
    y = 1 - x;
    p = l * x;
    y = y - p;
    y = y * u;
    p = c * y;
    x = x - p;
    k = %si(directo and pgCruza : 3 - i : i);          // con la pagina echada, su x va con las filas
    shInvD(2 * k - 1) = x * a;
    shInvD(2 * k) = y;
    sdOri(k) = m(4 + i);
    sdEsq(k) = %si(directo : pgEsq(i) : 0);
    sdHacia(k) = %si(directo : pgHacia(i) : 1);
  endfor;
  return *on;
end-proc;

// Deja listo un sombreado. pM: matriz de su espacio a pixeles.
dcl-proc sombraPrepara;
  dcl-pi *n ind;
    sh       int(20) value;
    pM       pointer value;
    esPatron ind value;
    recursos int(20) value;
  end-pi;
  dcl-s m   float(8) dim(6);
  dcl-s c   float(8) dim(MAXCOMP);
  dcl-s t   float(8) dim(1) based(pLote);
  dcl-s n   int(10);
  dcl-s i   int(10);
  dcl-s k   int(10);
  shTipo = entero(dato(sh : '/ShadingType') : 0);
  if sinMarca(dato(sh : '/ColorSpace') : recursos);
    return *off;                  // la tinta /None no deja marca
  endif;
  if shTipo >= 4 and shTipo <= 7;
    pFuCapa = mallaCapa(sh : pM : esPatron : recursos);
    return pFuCapa <> *null;
  endif;
  if shTipo < 1 or shTipo > 3;
    falla('~tipo de sombreado no soportado');
    return *off;
  endif;
  if not invierte(pM : %addr(shInv));
    return *off;                  // aplastado: no ocupa nada
  endif;
  if pTabla = *null;
    pTabla = reserva(3 * BYTESV);
    pLote = reserva((MAXCOMP + 8) * BYTESV);
  endif;
  if pTabla = *null or pLote = *null;
    falla('no hay memoria para un sombreado');
    return *off;
  endif;
  shEsp = espacio(dato(sh : '/ColorSpace') : recursos);
  shComp = espComp(shEsp);
  shFn = dato(sh : '/Function');
  if shComp < 1 or shFn < 0;
    falla('~sombreado mal escrito');
    return *off;
  endif;
  k = numeros(dato(shFn : '/Domain') : %addr(c) : 4);
  if k > 0 and k <> 2 * %si(shTipo = 1 : 2 : 1);
    return *off;                  // una funcion de otras tantas variables no le da color a ningun punto
  endif;
  shHayCaja = numeros(dato(sh : '/BBox') : %addr(shCaja) : 4) = 4;
  n = numeros(dato(sh : '/Background') : %addr(c) : MAXCOMP);
  shHayFondo = esPatron and n = shComp;
  if shHayFondo;
    for k = 1 to n;
      for i = 1 to TANDA;
        t((k - 1) * TANDA + i) = c(k);
      endfor;
    endfor;
    if not aRgb(shEsp : pLote : pTabla : 0);
      return *off;
    endif;
    copiaColor(pTabla : %addr(shFondo));
  endif;
  shDom(1) = 0;
  shDom(2) = 1;
  shDom(3) = 0;
  shDom(4) = 1;
  if shTipo = 1;
    numeros(dato(sh : '/Domain') : %addr(shDom) : 4);
    m(1) = 1;
    m(4) = 1;
    if dato(sh : '/Matrix') >= 0;
      if numeros(dato(sh : '/Matrix') : %addr(m) : 6) <> 6;
        falla('~/Matrix mal escrita');
        return *off;
      endif;
    endif;
    for i = 0 to 1;
      shBorde(2 * i + 1) = shDom(2 * i + 1) - 1e-12 * %abs(shDom(2 * i + 2) - shDom(2 * i + 1));
      shBorde(2 * i + 2) = shDom(2 * i + 2) + 1e-12 * %abs(shDom(2 * i + 2) - shDom(2 * i + 1));
    endfor;
    multiplica(%addr(m) : pM : %addr(c));
    return invierte(%addr(c) : %addr(shInvD)) and alDominio(%addr(m) : pM);
  endif;
  numeros(dato(sh : '/Domain') : %addr(shDom) : 2);
  if numeros(dato(sh : '/Coords') : %addr(shPos) : 6) < 2 * shTipo;
    falla('~/Coords mal escrito');
    return *off;
  endif;
  shAntes = esVerdad(elemento(dato(sh : '/Extend') : 1) : *off);
  shDespues = esVerdad(elemento(dato(sh : '/Extend') : 2) : *off);
  for k = 1 to MAXEJES;                 // la misma pagina suele repetir unos pocos
    if ejFn(k) = shFn + 1 and ejEsp(k) = shEsp and ejA(k) = shDom(1) and ejB(k) = shDom(2);
      copia(pTabla : pEjes + (k - 1) * 3 * BYTESV : 3 * BYTESV);
      return *on;
    endif;
  endfor;
  for i = 1 to TANDA;
    t(i) = shDom(1) + (i - 1) / 1023.0 * (shDom(2) - shDom(1));
  endfor;
  n = fnColor(shFn : pLote : pLote + BYTESV);
  if n < shComp;
    falla('~la funcion del sombreado no da todos los colores');
    return *off;
  endif;
  if not aRgb(shEsp : pLote + BYTESV : pTabla : 0);
    return *off;
  endif;
  if pEjes = *null;
    pEjes = reserva(MAXEJES * 3 * BYTESV);
  endif;
  if pEjes <> *null and pError = *null;
    ejToca = %rem(ejToca : MAXEJES) + 1;
    ejFn(ejToca) = shFn + 1;
    ejEsp(ejToca) = shEsp;
    ejA(ejToca) = shDom(1);
    ejB(ejToca) = shDom(2);
    copia(pEjes + (ejToca - 1) * 3 * BYTESV : pTabla : 3 * BYTESV);
  endif;
  return *on;
end-proc;

// ¿El sombreado preparado, de tipo 2 o 3, es de un solo color en todas partes? Lo son los de muchos programas que
// llevan la transparencia de un degradado en una mascara suave
dcl-proc sombraLisa;
  dcl-pi *n ind;
  end-pi;
  dcl-s tab float(8) dim(3072) based(pTabla);
  dcl-s dx  float(8);
  dcl-s dy  float(8);
  dcl-s dr  float(8);
  dcl-s i   int(10);
  dcl-s k   int(10);
  if shTipo < 2 or shTipo > 3 or shHayCaja or not shAntes or not shDespues;
    return *off;
  endif;
  for k = 0 to 2;
    for i = 2 to TANDA;
      if tab(k * TANDA + i) <> tab(k * TANDA + 1);
        return *off;
      endif;
    endfor;
  endfor;
  if shTipo = 2;
    return shPos(3) <> shPos(1) or shPos(4) <> shPos(2);
  endif;
  dx = shPos(4) - shPos(1);              // un circulo dentro del otro, o hay sitios sin pintar
  dy = shPos(5) - shPos(2);
  dr = shPos(6) - shPos(3);
  return shPos(3) >= 0 and shPos(6) >= 0 and (dx * dx + dy * dy) * 1.000001 < dr * dr;
end-proc;

dcl-proc copiaColor;
  dcl-pi *n;
    pT pointer value;
    pC pointer value;
  end-pi;
  dcl-s t float(8) dim(1) based(pT);
  dcl-s c float(8) dim(3) based(pC);
  c(1) = t(1);
  c(2) = t(TANDA + 1);
  c(3) = t(2 * TANDA + 1);
end-proc;

dcl-proc esVerdad;
  dcl-pi *n ind;
    pos     int(20) value;
    defecto ind value;
  end-pi;
  dcl-s q int(20);
  if pos < 0;
    return defecto;
  endif;
  q = pos;
  if pieza(pPdf : nPdf : q) <> T_PALABRA;
    return defecto;
  endif;
  return esTexto(pPdf : tkIni : tkFin : 'true');
end-proc;

// Color del sombreado activo en n pixeles seguidos, a pFil. Los de tipo 2 y 3, desde varios hilos si hace falta
dcl-proc sombraLote;
  dcl-pi *n;
    x0 int(10) value;
    y  int(10) value;
    n  int(10) value;
    pFil pointer value;
  end-pi;
  dcl-s k int(10);
  dcl-s m int(10);
  if shTipo > 1 and not shHayCaja and not shHayFondo;      // lo corriente
    k = 0;
    dow k < n;
      m = %min(128 : n - k);
      sombraEje(x0 + k : y : m : pFil);
      k += m;
    enddo;
    return;
  endif;
  sombraRara(x0 : y : n : pFil);
end-proc;

// Un eje o unos circulos, sin mas, en 128 pixeles como mucho: los tramos suelen ser cortos, y las tablas se ponen a cero
// en cada uno
dcl-proc sombraEje;
  dcl-pi *n;
    x0 int(10) value;
    y  int(10) value;
    n  int(10) value;
    pFil pointer value;
  end-pi;
  dcl-s fil  float(4) dim(1) based(pFil);
  dcl-s tab  float(8) dim(3072) based(pTabla);
  dcl-s us   float(8) dim(128);
  dcl-s vs   float(8) dim(128);
  dcl-s pinta float(4) dim(128);
  dcl-s q    float(4);
  dcl-s p    float(8);
  dcl-s cx   float(8);
  dcl-s cy   float(8);
  dcl-s i    int(10);
  dcl-s o    int(10);
  dcl-s vez  int(10);
  cy = y + 0.5;
  for i = 1 to n;
    cx = x0 + i - 0.5;
    us(i) = shInv(1) * cx + shInv(3) * cy + shInv(5);
    vs(i) = shInv(2) * cx + shInv(4) * cy + shInv(6);
  endfor;
  sitioEje(%addr(us) : %addr(vs) : %addr(pinta) : n);
  for i = 1 to n;
    o = (x0 + i - 1) * 4;
    vez = %min(%int(us(i)) : 1022);
    p = us(i) - vez;
    q = pinta(i);
    fil(o + 1) = (tab(vez + 1) + (tab(vez + 2) - tab(vez + 1)) * p) * q;
    fil(o + 2) = (tab(TANDA + vez + 1) + (tab(TANDA + vez + 2) - tab(TANDA + vez + 1)) * p) * q;
    fil(o + 3) = (tab(2 * TANDA + vez + 1) + (tab(2 * TANDA + vez + 2) - tab(2 * TANDA + vez + 1)) * p) * q;
    fil(o + 4) = q;
  endfor;
end-proc;

dcl-proc sombraRara;                    // con caja o fondo, y los de tipo 1
  dcl-pi *n;
    x0 int(10) value;
    y  int(10) value;
    n  int(10) value;
    pFil pointer value;
  end-pi;
  dcl-s fil  float(4) dim(1) based(pFil);
  dcl-s tab  float(8) dim(3072) based(pTabla);
  dcl-s t    float(8) dim(1) based(pLote);
  dcl-s hay  uns(3) dim(TANDA);
  dcl-s i    int(10);
  dcl-s o    int(10);
  dcl-s k    int(10);
  dcl-s cx   float(8);
  dcl-s cy   float(8);
  dcl-s u    float(8);
  dcl-s v    float(8);
  dcl-s s    float(8);
  dcl-s dx   float(8);
  dcl-s dy   float(8);
  dcl-s dr   float(8);
  dcl-s a    float(8);
  dcl-s b    float(8);
  dcl-s c    float(8);
  dcl-s s2   float(8);
  dcl-s vale ind;
  dcl-s vez  int(10);
  dcl-s p    float(8);
  dcl-s mal  uns(3) dim(TANDA);
  cy = y + 0.5;
  if shTipo = 1;
    for i = 1 to n;                      // si no se llega a pintar, que no quede lo de antes
      fil((x0 + i) * 4) = 0;
    endfor;
    for i = 1 to TANDA;
      cx = x0 + i - 0.5;
      enDominio(cx : cy : u : v);
      hay(i) = u >= shBorde(1) and u <= shBorde(2) and v >= shBorde(3) and v <= shBorde(4) and i <= n;
      t(i) = entre(u : shDom(1) : shDom(2));
      t(TANDA + i) = entre(v : shDom(3) : shDom(4));
      mal(i) = %si(hay(i) <> 0 : 0 : 1);
    endfor;
    fnMal = %addr(mal);                  // donde la funcion falle no se pinta, y en lo demas si
    lote = n;                            // y no la tanda entera, que el tramo puede ser de cuatro pixeles
    k = fnColor(shFn : pLote : pLote + 2 * BYTESV);
    lote = TANDA;
    fnMal = *null;
    if k < shComp;
      falla('~la funcion del sombreado no da todos los colores');
      return;
    endif;
    for i = 1 to n;
      hay(i) = mal(i) = 0;
    endfor;
    lote = n;
    k = %si(aRgb(shEsp : pLote + 2 * BYTESV : pTabla : 0) : 1 : 0);
    lote = TANDA;
    if k = 0;
      return;
    endif;
  endif;
  dx = shPos(4) - shPos(1);
  dy = shPos(5) - shPos(2);
  dr = shPos(6) - shPos(3);
  if shTipo = 2;
    dx = shPos(3) - shPos(1);
    dy = shPos(4) - shPos(2);
  endif;
  a = dx * dx + dy * dy - dr * dr;
  for i = 1 to n;
    cx = x0 + i - 0.5;
    u = shInv(1) * cx + shInv(3) * cy + shInv(5);
    v = shInv(2) * cx + shInv(4) * cy + shInv(6);
    vale = *on;
    s = 0;
    if shTipo = 1;
      vale = hay(i) <> 0;
    elseif shTipo = 2;
      vale = dx * dx + dy * dy > 0;      // un eje sin largo no pinta nada
      if vale;
        s = ((u - shPos(1)) * dx + (v - shPos(2)) * dy) / (dx * dx + dy * dy);
        vale = (s >= 0 or shAntes) and (s <= 1 or shDespues);
      endif;
    else;
      // el mayor s con radio no negativo cuyo circulo pasa por el punto
      b = (u - shPos(1)) * dx + (v - shPos(2)) * dy + shPos(3) * dr;
      c = (u - shPos(1)) * (u - shPos(1)) + (v - shPos(2)) * (v - shPos(2)) - shPos(3) * shPos(3);
      vale = *off;
      if %abs(a) <= 1e-12 * (dx * dx + dy * dy + dr * dr);
        if b <> 0;
          s = c / (2 * b);
          vale = radioVale(s : dr);
        endif;
      elseif b * b - a * c >= 0;
        p = %sqrt(b * b - a * c);
        s = %max((b + p) / a : (b - p) / a);
        s2 = %min((b + p) / a : (b - p) / a);
        vale = radioVale(s : dr);
        if not vale;
          s = s2;
          vale = radioVale(s : dr);
        endif;
      endif;
    endif;
    if vale and shHayCaja;
      vale = u >= %min(shCaja(1) : shCaja(3)) and u <= %max(shCaja(1) : shCaja(3))
             and v >= %min(shCaja(2) : shCaja(4)) and v <= %max(shCaja(2) : shCaja(4));
    endif;
    o = (x0 + i - 1) * 4;
    fil(o + 4) = 1;
    if vale and shTipo = 1;
      for k = 1 to 3;
        fil(o + k) = tab((k - 1) * TANDA + i);
      endfor;
    elseif vale;
      p = entre(s : 0 : 1) * 1023;
      vez = %min(%int(p) : 1022);
      p = p - vez;
      for k = 1 to 3;
        fil(o + k) = tab((k - 1) * TANDA + vez + 1) * (1 - p) + tab((k - 1) * TANDA + vez + 2) * p;
      endfor;
    elseif shHayFondo;
      for k = 1 to 3;
        fil(o + k) = shFondo(k);
      endfor;
    else;
      for k = 1 to 4;                    // el color tambien: lo que hubiera ahi podria no ser ni un numero
        fil(o + k) = 0;
      endfor;
    endif;
  endfor;
end-proc;

dcl-proc radioVale;
  dcl-pi *n ind;
    s  float(8) value;
    dr float(8) value;
  end-pi;
  return shPos(3) + s * dr >= 0 and (s >= 0 or shAntes) and (s <= 1 or shDespues);
end-proc;

// ------------------------------------------------------------------ tipo 1 con hilos

dcl-c SO_LOTE 4;                    // tandas que lleva a la vez un hilo cuando hay bucles, o rondas

dcl-s soX0 int(10);                 // el rectangulo que se pinta; sus pixeles se cuentan seguidos, por filas
dcl-s soY0 int(10);
dcl-s soAnc  int(10);

// Puntos del dominio de la tanda que empieza en el pixel base, en pX y pY. Devuelve cuantos hay que pintar.
dcl-proc puntosTanda;
  dcl-pi *n int(10);
    base    int(20) value;
    cuantos int(10) value;
    pX      pointer value;
    pY      pointer value;
    pDentro pointer value;
  end-pi;
  dcl-s x      float(8) dim(TANDA) based(pX);
  dcl-s y      float(8) dim(TANDA) based(pY);
  dcl-s dentro uns(3) dim(TANDA) based(pDentro);
  dcl-s i      int(10);
  dcl-s j      int(10);
  dcl-s col    int(10);
  dcl-s hay    int(10) inz(0);
  dcl-s si     int(20);
  dcl-s cx     float(8);
  dcl-s cy     float(8);
  dcl-s u      float(8);
  dcl-s v      float(8);
  dcl-s a      float(8);
  dcl-s b      float(8);
  dcl-s malY   int(20);
  dcl-s puntos float(8);                // aqui al lado, que las del modulo se vuelven a leer en cada pixel
  dcl-s pix    float(8);
  dcl-s hacia  float(8);
  dcl-s esq    float(8);
  dcl-s ori    float(8);
  dcl-s mu     float(8);
  dcl-s mv     float(8);
  dcl-s u0     float(8);
  dcl-s u1     float(8);
  dcl-s v0     float(8);
  dcl-s v1     float(8);
  dcl-s x0     float(8);
  dcl-s x1     float(8);
  dcl-s b0     float(8);
  dcl-s b1     float(8);
  dcl-s b2     float(8);
  dcl-s b3     float(8);
  puntos = sdPuntos;
  pix = sdPix;
  hacia = sdHacia(1);
  esq = sdEsq(1);
  ori = sdOri(1);
  mu = shInvD(1);
  mv = shInvD(2);
  u0 = shDom(1);
  u1 = shDom(2);
  v0 = shDom(3);
  v1 = shDom(4);
  b0 = shBorde(1);
  b1 = shBorde(2);
  b2 = shBorde(3);
  b3 = shBorde(4);
  x0 = g(G_REC + 1);
  x1 = g(G_REC + 3);
  i = 1;
  dow i <= TANDA;                       // por trozos de fila
    col = %rem(base + i - 1 : soAnc);
    cy = soY0 + %div(base + i - 1 : soAnc) + 0.5;
    malY = %si(cy >= g(G_REC + 2) and cy < g(G_REC + 4) : 0 : 1);
    cy = desdeOrigen(cy : puntos : pix : sdHacia(2) : sdEsq(2) : sdOri(2));
    a = shInvD(3) * cy;
    b = shInvD(4) * cy;
    for j = i to %min(TANDA : i + soAnc - col - 1);
      cx = soX0 + col + (j - i) + 0.5;
      si = %bitand(%bitand(cx >= x0 : cx < x1) : %bitand(j <= cuantos : malY = 0));
      cx = desdeOrigen(cx : puntos : pix : hacia : esq : ori);
      u = mu * cx;
      v = mv * cx;
      u = u + a;
      v = v + b;
      si = %bitand(si : %bitand(%bitand(u >= b0 : u <= b1) : %bitand(v >= b2 : v <= b3)));
      dentro(j) = si;
      hay += si;
      u = %si(u > u0 : u : u0);
      v = %si(v > v0 : v : v0);
      u = %si(u < u1 : u : u1);
      v = %si(v < v1 : v : v1);
      x(j) = %si(si = 1 : u : u0);
      y(j) = %si(si = 1 : v : v0);
    endfor;
    i += soAnc - col;
  enddo;
  return hay;
end-proc;

// Caen en el dominio, con holgura, todos los pixeles del recorte? Basta con los de las esquinas: el dominio, visto en
// la pagina, es un paralelogramo
dcl-proc cubreRecorte;
  dcl-pi *n ind;
  end-pi;
  dcl-s i  int(10);
  dcl-s cx float(8);
  dcl-s cy float(8);
  dcl-s u  float(8);
  dcl-s v  float(8);
  dcl-s mx float(8);
  dcl-s my float(8);
  dcl-s si ind inz(*on);
  mx = (shDom(2) - shDom(1)) * 0.000001;
  my = (shDom(4) - shDom(3)) * 0.000001;
  for i = 1 to 4;
    si = si and g(G_REC + i) = cSuelo(g(G_REC + i));
  endfor;
  for i = 0 to 3;
    cx = %si(%bitand(i : 1) = 0 : g(G_REC + 1) + 0.5 : g(G_REC + 3) - 0.5);
    cy = %si(i < 2 : g(G_REC + 2) + 0.5 : g(G_REC + 4) - 0.5);
    enDominio(cx : cy : u : v);
    si = si and u >= shDom(1) + mx and u <= shDom(2) - mx and v >= shDom(3) + my and v <= shDom(4) - my;
  endfor;
  return si and mx > 0 and my > 0;
end-proc;

// Los colores de una tanda, de la pila a la capa
dcl-proc ponTanda;
  dcl-pi *n;
    base    int(20) value;
    cuantos int(10) value;
    todos   ind value;
    pV      pointer value;
    pIdx    pointer value;
    pDentro pointer value;
  end-pi;
  dcl-s dentro uns(3) dim(TANDA) based(pDentro);
  dcl-s junto4 float(4) dim(4096);
  dcl-s pD     pointer;
  dcl-s i      int(10);
  dcl-s j      int(10);
  dcl-s z      int(10);
  if soBytes;
    colorTanda(%addr(junto4) : pV : pIdx);
    i = 0;
    dow i < cuantos;                    // por trozos de fila
      z = %min(cuantos : i + soAnc - %rem(base + i : soAnc));
      liPasa(sitioByte(base + i) : %addr(junto4) + i * 16 : z - i);
      i = z;
    enddo;
    return;
  endif;
  if todos and (soAnc = ancho or pSoSitio <> *null);
    colorTanda(sitioPixel(base) : pV : pIdx);
    return;
  endif;
  colorTanda(%addr(junto4) : pV : pIdx);
  i = 0;
  dow i < cuantos;                      // por trozos de fila
    pD = sitioPixel(base + i) - i * 16;
    z = %min(cuantos : i + soAnc - %rem(base + i : soAnc));
    for j = i to z - 1;
      if dentro(j + 1) <> 0;
        copia(pD + j * 16 : %addr(junto4) + j * 16 : 16);
      endif;
    endfor;
    i = z;
  enddo;
end-proc;

// Un sombreado opaco que lo tapa todo se deja ya en bytes: la capa, cinco veces mayor, ni se estrena (ver liEnBytes)
dcl-s soBytes ind;

dcl-proc sitioByte;                     // como sitioPixel, en los bytes de la pagina
  dcl-pi *n pointer;
    n int(20) value;
  end-pi;
  dcl-s y int(20);
  y = soY0 + %div(n : soAnc);
  return pImagen + (y * ancho + soX0 + %rem(n : soAnc)) * 3;
end-proc;

dcl-proc sitioPixel;                    // donde esta en la capa el pixel n del rectangulo que se pinta
  dcl-pi *n pointer;
    n int(20) value;
  end-pi;
  dcl-s y int(20);
  if pSoSitio <> *null;
    return pSoSitio + n * 16;
  endif;
  y = soY0 + %div(n : soAnc);
  return pCapa + (y * ancho + soX0 + %rem(n : soAnc)) * 16;
end-proc;

// Los TANDA colores que hay en la pila, pasados a r, g, b y alfa
dcl-proc colorTanda;
  dcl-pi *n;
    pDes pointer value;
    pV   pointer value;
    pIdx pointer value;
  end-pi;
  dcl-s img   float(4) dim(4096) based(pDes);
  dcl-s color float(4) dim(3072);
  dcl-s pA    pointer;
  dcl-s a     float(8) dim(TANDA) based(pA);
  dcl-s c     int(10);
  dcl-s n     int(10);
  dcl-s i     int(10);
  dcl-s u     float(8);
  dcl-s lo    float(8);
  dcl-s hi    float(8);
  if soCrudo;                           // sin pasar a r, g y b: lo hace despues sombraColor
    for c = 1 to 4;
      n = %min(c : shComp);
      pA = hueco(pV : pIdx : n);
      lo = %max(shRango(2 * n - 1) : 0);
      hi = %min(shRango(2 * n) : 1);
      for i = 1 to TANDA;
        img(4 * i - 4 + c) = %min(%max(a(i) : lo) : hi);
      endfor;
    endfor;
    return;
  endif;
  for c = 1 to 3;
    n = %min(c : shComp);
    pA = hueco(pV : pIdx : n);
    lo = shRango(2 * n - 1);
    hi = shRango(2 * n);
    for i = 1 to TANDA;
      u = %max(lo : %min(hi : a(i)));
      color((c - 1) * TANDA + i) = %min(%max(u : 0) : 1);      // en este orden, un NaN queda en 0
    endfor;
  endfor;
  for i = 1 to TANDA;
    img(4 * i - 3) = color(i);
    img(4 * i - 2) = color(TANDA + i);
    img(4 * i - 1) = color(2 * TANDA + i);
    img(4 * i) = 1;
  endfor;
end-proc;

// Lo que va detras del ultimo bucle suele ser la paleta, que solo lee el contador de vueltas. Si es asi, se calcula
// una vez para cada valor que puede tener, con el interprete de siempre, y cada pixel mira el suyo.
dcl-s taHueco int(10);                  // el contador; 0 = no hay tabla
dcl-s taMin   float(8);                 // su menor valor
dcl-s taNum   int(10);
dcl-s pTaCol  pointer;                  // r, g, b y alfa, en float(4), por valor
dcl-s pTaByte pointer;                  // y en bytes, detras: r, g, b

dcl-proc tablaAnaliza;                  // que hueco es ese contador, o 0
  dcl-pi *n int(10);
  end-pi;
  dcl-s usa  int(10) dim(MAXNOD);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s k    int(10) inz(0);
  dcl-s hond int(10);
  if nPlan < 2;
    return 0;
  endif;
  if plSeg(nPlan) > 0 or plSeg(nPlan - 1) = 0;
    return 0;
  endif;
  hond = sgHond(plSeg(nPlan - 1));
  blEntradas(hond);
  if not blRango(plIni(nPlan) : plFin(nPlan) : 0);
    return 0;
  endif;
  if blN <> shComp;
    return 0;
  endif;
  for i = 1 to blN;
    usa(blP(i)) = 1;
  endfor;
  for i = nNd downto 1;
    if usa(i) = 0 or ndOp(i) = N_CTE;
      iter;
    elseif ndOp(i) = N_ENT;
      if k > 0;
        return 0;
      endif;
      k = ndA(i);
      iter;
    endif;
    usa(ndA(i)) = 1;
    if ndB(i) > 0;
      usa(ndB(i)) = 1;
    endif;
    if ndC(i) > 0;
      usa(ndC(i)) = 1;
    endif;
  endfor;
  if k = 0;
    return 0;
  endif;
  for j = 1 to nPlan - 1;               // contador en todos los bucles
    if plSeg(j) > 0;
      if not obHay(plSeg(j)) or sgHond(plSeg(j)) <> hond or sgClase((plSeg(j) - 1) * 104 + k) <> 1;
        return 0;
      endif;
    elseif j > 1;
      return 0;
    endif;
  endfor;
  return k;
end-proc;

dcl-proc tablaPrepara;
  dcl-s idx   int(10) dim(128);
  dcl-s tip   int(10) dim(128);
  dcl-s dentro uns(3) dim(TANDA);
  dcl-s mal   uns(3) dim(TANDA);        // aqui todos tienen que valer
  dcl-s pV    pointer;
  dcl-s pA    pointer;
  dcl-s a     float(8) dim(TANDA) based(pA);
  dcl-s nPila int(10);
  dcl-s i     int(10);
  dcl-s j     int(10);
  dcl-s k     int(10);
  dcl-s base  int(10);
  dcl-s v0    float(8);
  dcl-s lo    float(8);
  dcl-s hi    float(8);
  dcl-s u     float(8);
  dcl-s bien  ind;
  taHueco = 0;
  k = tablaAnaliza();
  if k = 0;
    return;
  endif;
  pV = tomaBloque();
  if pV = *null;
    return;
  endif;
  base = 0;
  taNum = TANDA;
  bien = *on;
  dow bien and base < taNum;
    // la pila, como llega a la paleta: lo de antes de los bucles, con una tanda cualquiera, y encima el contador
    for i = 1 to MAXPILA;
      idx(i) = i;
      tip(i) = 0;
    endfor;
    puntosTanda(0 : TANDA : pV : pV + BYTESV : %addr(dentro));
    nPila = 2;
    tip(1) = TV_REAL;
    tip(2) = TV_REAL;
    for j = 1 to nPlan - 1;
      if plSeg(j) = 0;
        bien = bien and psEjecuta(pV : %addr(idx) : %addr(tip) : nPila : plIni(j) : plFin(j) : %addr(mal));
      else;
        for i = 1 to sgHond(plSeg(j));
          if sgClase((plSeg(j) - 1) * 104 + i) > 0;
            tip(i) = sgTipo((plSeg(j) - 1) * 104 + i);
          endif;
        endfor;
      endif;
    endfor;
    if not bien;
      leave;
    endif;
    pA = hueco(pV : %addr(idx) : k);
    if base = 0;
      v0 = a(1);
      for i = 1 to TANDA;
        bien = bien and a(i) = v0;
      endfor;
      lo = 0;
      hi = 0;
      for j = 1 to nPlan - 1;
        if plSeg(j) > 0;
          u = obDelta((plSeg(j) - 1) * 104 + k) * sgVeces(plSeg(j));
          lo += %min(u : 0);
          hi += %max(u : 0);
        endif;
      endfor;
      if not bien or not (%abs(v0) < 1000000.0) or v0 <> cSuelo(v0) or not (hi - lo < numPix / 8);
        bien = *off;
        leave;
      endif;
      taMin = v0 + lo;
      taNum = %int(hi - lo) + 1;
      pTaCol = reserva((taNum + TANDA) * 19);
      pTaByte = pTaCol + aEnt64(taNum + TANDA) * 16;
      if pTaCol = *null;
        bien = *off;
        leave;
      endif;
    endif;
    for i = 1 to TANDA;
      a(i) = taMin + %min(base + i : taNum) - 1;
    endfor;
    bien = psEjecuta(pV : %addr(idx) : %addr(tip) : nPila : plIni(nPlan) : plFin(nPlan) : %addr(mal)) and nPila = shComp
           and psVivos(%addr(mal)) = TANDA;
    if bien;
      colorTanda(pTaCol + base * 16 : pV : %addr(idx));
    endif;
    base += TANDA;
  enddo;
  dejaBloque(pV);
  if bien;
    liPasa(pTaByte : pTaCol : taNum);
    taHueco = k;
  else;
    libera(pTaCol);
    pTaCol = *null;
    pError = *null;                     // puede fallar con un valor que no salga en la pagina: que lo vea quien pinta
  endif;
end-proc;

// Los colores de una tanda, de la tabla a la capa. *off, sin acabar, si alguno no esta en ella
dcl-proc ponTabla;
  dcl-pi *n ind;
    base    int(20) value;
    cuantos int(10) value;
    pA      pointer value;
    pDentro pointer value;
  end-pi;
  dcl-s a      float(8) dim(TANDA) based(pA);
  dcl-s dentro uns(3) dim(TANDA) based(pDentro);
  dcl-s cual   int(10) dim(TANDA);
  dcl-s malos  int(10) inz(0);
  dcl-s tope   float(8);
  dcl-s p      float(8);
  dcl-s i      int(10);
  dcl-s j      int(10);
  dcl-s z      int(10);
  dcl-s pD     pointer;
  dcl-s pB     pointer;
  dcl-s by     uns(3) dim(1) based(pB);
  dcl-s tb     uns(3) dim(1) based(pTaByte);
  tope = taNum - 1;
  for i = 1 to TANDA;
    p = a(i) - taMin;
    p = %si(p >= 0 and p <= tope : p : -1.0);
    cual(i) = %int(p);
    malos += %si(cual(i) = p and p >= 0 : 0 : 1);
  endfor;
  if malos > 0;
    return *off;
  endif;
  i = 0;
  dow i < cuantos and soBytes;
    pB = sitioByte(base + i) - i * 3;
    z = %min(cuantos : i + soAnc - %rem(base + i : soAnc));
    for j = i to z - 1;
      by(3 * j + 1) = tb(3 * cual(j + 1) + 1);
      by(3 * j + 2) = tb(3 * cual(j + 1) + 2);
      by(3 * j + 3) = tb(3 * cual(j + 1) + 3);
    endfor;
    i = z;
  enddo;
  dow i < cuantos;                      // por trozos de fila
    pD = sitioPixel(base + i) - i * 16;
    z = %min(cuantos : i + soAnc - %rem(base + i : soAnc));
    for j = i to z - 1;
      if dentro(j + 1) <> 0;
        copia(pD + j * 16 : pTaCol + cual(j + 1) * 16 : 16);
      endif;
    endfor;
    i = z;
  enddo;
  return *on;
end-proc;

// La funcion entera en una tanda, como psEjecuta, pero por los bucles reconocidos si los hay
dcl-proc soEjecuta;
  dcl-pi *n ind;
    pV   pointer value;
    pIdx pointer value;
    pTip pointer value;
    n    int(10);
    pMal pointer value;
  end-pi;
  dcl-s tip int(10) dim(1) based(pTip);
  dcl-s tab pointer dim(MAXPILA);
  dcl-s c   int(10);
  dcl-s i   int(10);
  if nPlan = 0;
    return psEjecuta(pV : pIdx : pTip : n : 1 : nOps + 1 : pMal);
  endif;
  for c = 1 to nPlan;
    if plSeg(c) = 0;
      if not psEjecuta(pV : pIdx : pTip : n : plIni(c) : plFin(c) : pMal);
        return *off;
      endif;
      iter;
    endif;
    if n <> sgHond(plSeg(c));
      return *off;                      // el bucle no se reconocio para una pila asi
    endif;
    for i = 1 to sgHond(plSeg(c));
      tab(i) = hueco(pV : pIdx : i);
      if sgClase((plSeg(c) - 1) * 104 + i) > 0;
        tip(i) = sgTipo((plSeg(c) - 1) * 104 + i);
      endif;
    endfor;
    if not blEjecuta(plSeg(c) : %addr(tab) : 1);
      return *off;                      // sin memoria
    endif;
  endfor;
  return *on;
end-proc;

// Una tanda en que no todos los puntos hacen lo mismo, desde el principio (ver psTodos). Deja los colores en los shComp
// primeros sitios de su pila, que empieza en el hueco sitio + 1, y en pMal, donde no los hay. Con rondas, que pueden ser
// miles, solo se repite por vueltas lo de detras de ellas. sigue y falla1: como en psTodos. Devuelve lo que ha costado, con lo de quien llama
dcl-proc sueltaTanda;
  dcl-pi *n int(20);
    base    int(20) value;
    cuantos int(10) value;
    pV      pointer value;
    pIdx    pointer value;
    sitio   int(10) value;
    pMal    pointer value;
    sigue   ind value;
    falla1  ind value;
  end-pi;
  dcl-s idx int(10) dim(1) based(pIdx);
  dcl-s mal uns(3) dim(TANDA) based(pMal);
  dcl-s ent int(10) dim(MAXPILA);       // la pila de las entradas
  dcl-s tip int(10) dim(PS_TIPOS);
  dcl-s dentro uns(3) dim(TANDA);
  dcl-s pE  pointer;
  dcl-s n   int(10) inz(2);
  dcl-s i   int(10);
  dcl-s gasto int(20);
  pE = tomaBloque();
  if pE = *null;
    falla('no hay memoria para un sombreado');
    return 0;
  endif;
  for i = 1 to MAXPILA;
    idx(i) = sitio + i;
    ent(i) = i;
  endfor;
  puntosTanda(base : cuantos : pE : pE + BYTESV : %addr(dentro));
  for i = 1 to %si(sigue : 0 : TANDA);
    mal(i) = 1 - dentro(i);
  endfor;
  if nRondas >= 8;
    tip(1) = TV_REAL;
    tip(2) = TV_REAL;
    psEjecuta(pE : %addr(ent) : %addr(tip) : n : 1 : psIni : pMal);
    psHazRondas(pE : %addr(ent) : %addr(tip) : %addr(n) : 1 : cuantos);
    gasto = 2 * soFijo + psTodos(psFin : n : TV_INT : pE : %addr(ent) : shComp : pV + sitio * BYTESV : pMal : *off : sigue
                                 : falla1);
  else;
    gasto = psTodos(1 : 2 : TV_REAL : pE : %addr(ent) : shComp : pV + sitio * BYTESV : pMal : nPlan > 0 : sigue : falla1);
  endif;
  dejaBloque(pE);
  return gasto;
end-proc;

// Se sabe, sin ejecutar nada, que la funcion da color en todos los puntos? (ver psSegura)
dcl-proc soSegura;
  dcl-pi *n ind;
  end-pi;
  dcl-s n int(10) inz(2);
  dcl-s i int(10);
  if nPlan = 0 and nRondas >= 8;
    return psSegura(nSalida : psFin : nOps + 1) >= shComp;
  elseif nPlan = 0;
    return psSegura(2 : 1 : nOps + 1) >= shComp;
  endif;
  for i = 1 to nPlan;
    if plSeg(i) = 0;
      n = psSegura(n : plIni(i) : plFin(i));
    elseif n <> sgHond(plSeg(i));
      n = -1;
    endif;
    if n < 0;
      return *off;
    endif;
  endfor;
  return n >= shComp;
end-proc;

// Lo que gastan los hilos en un sombreado, si falla en algun punto (ver SO_TOPE). Cuando podria pasarse de lo que queda, se
// pinta en un sitio aparte: si al final falla y se pasa, da igual hasta donde haya llegado cada hilo, porque se tira.
dcl-s soSana  ind;                      // lo que ha dicho soSegura del que se pinta
dcl-s soLleva int(20);                  // lo que siguen se toca con «cierre» echado
dcl-s soTandas int(20);
dcl-s soMas   int(20);                  // de eso, lo que se cobra aunque no falle
dcl-s soFallo ind;
dcl-s soFijo  int(20);                  // lo de cada tanda que no es psPeso: las rondas, y lo de antes de ellas
dcl-s pSoSitio pointer inz(*null);      // el sitio aparte: 4 float(4) por pixel, seguidos

dcl-proc soEmpieza;
  if not soListo;
    cierreInicia(%addr(cierre) : *null);
    soListo = *on;
  endif;
  soLleva = 0;
  soTandas = 0;
  soMas = 0;
  soFallo = *off;
  soPara = *off;
end-proc;

dcl-proc soApunta;                      // con «cierre» echado
  dcl-pi *n;
    tandas int(10) value;
    n   int(20) value;
    mas int(20) value;
    mal ind value;
  end-pi;
  soTandas += tandas;
  soLleva += n;
  soMas += mas;
  soFallo = soFallo or mal;
  soPara = soFallo and soLleva > soResto;
end-proc;

dcl-proc soAcaba;
  if soPara;                            // cuanto de mas, depende de los hilos: se acabo
    psGasta(SO_TOPE : 1);
  else;
    psGasta(%si(soFallo : soLleva : soMas) : soTandas);
  endif;
end-proc;

// Lo que cuesta el programa del sombreado, y si puede pasarse de lo que queda
dcl-proc soArriesga;
  dcl-pi *n ind;
  end-pi;
  dcl-s i  int(10);
  dcl-s p  int(20);
  dcl-s q  int(20);
  dcl-s todo int(20);
  soFijo = 0;
  if nPlan = 0 and nRondas >= 8;
    psPesa(1 : psIni : p : q);
    psPesa(psFin : nOps + 1 : psPeso : psPunto);
    soFijo = p + %div(psFin - psIni : 25);
  else;
    psPesa(1 : nOps + 1 : psPeso : psPunto);
    todo = psPeso;
    if nPlan > 0;                       // un bucle reconocido va mucho mas deprisa
      psPeso = 0;
      for i = 1 to nPlan;
        if plSeg(i) = 0;
          psPesa(plIni(i) : plFin(i) : p : q);
          psPeso += p;
        endif;
      endfor;
      psPeso += %div(%max(0 : todo - psPeso) : 25) + 1;
    endif;
  endif;
  psReserva(*off : %div(numPix : TANDA));
  return (%div(numPix : TANDA) + 1) * (2 * soFijo + (SU_VUELTAS + 1) * psPeso + psPunto) > soResto;
end-proc;

// Del sitio aparte a la capa. Con soCrudo la capa esta recien hecha y va todo; si no, los puntos con color
dcl-proc soPasa;
  dcl-s i   int(20);
  dcl-s n   int(20);
  dcl-s pD  pointer;
  dcl-s pO  pointer;
  dcl-s o   float(4) dim(4) based(pO);
  dcl-s pA  pointer;
  pA = pSoSitio;
  pSoSitio = *null;                     // sitioPixel vuelve a ser el de la capa
  n = 0;
  dow n < numPix;
    pD = sitioPixel(n);
    if soCrudo;
      copia(pD : pA + n * 16 : aEnt64(soAnc) * 16);
    else;
      for i = 0 to soAnc - 1;
        pO = pA + (n + i) * 16;
        if o(4) <> 0;
          copia(pD + i * 16 : pO : 16);
        endif;
      endfor;
    endif;
    n += soAnc;
  enddo;
  pSoSitio = pA;
end-proc;

// Un hilo pintando el sombreado
dcl-proc pintor;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s idx   int(10) dim(512);         // SO_LOTE tandas: de cada una, 128
  dcl-s tip   int(10) dim(512);
  dcl-s tab   pointer dim(512);
  dcl-s dentro uns(3) dim(4096);
  dcl-s mal   uns(3) dim(4096);         // ver psVivos
  dcl-s pD    pointer;
  dcl-s d     float(4) dim(4) based(pD);
  dcl-s sana  ind dim(SO_LOTE);         // *off: no se puede seguir con ella (ver psEjecuta)
  dcl-s bases int(20) dim(SO_LOTE);
  dcl-s hay   int(10) dim(SO_LOTE);
  dcl-s cuan  int(10) dim(SO_LOTE);
  dcl-s nPila int(10) dim(SO_LOTE);
  dcl-s nT    int(10);
  dcl-s pV    pointer;
  dcl-s base  int(20);
  dcl-s fin   int(20);
  dcl-s cuantos int(10);
  dcl-s t     int(10);
  dcl-s i     int(10);
  dcl-s c     int(10);
  dcl-s o     int(10);
  dcl-s lotes int(10);
  dcl-s queda int(20);
  dcl-s plaza int(10) inz(0);           // si lo que hace lo tiene tambien la grafica, donde
  dcl-s robados int(10) inz(0);
  dcl-s eran  uns(3) dim(TANDA);
  dcl-s muere ind;
  dcl-s coste int(20);                  // de una tanda
  dcl-s gasto int(20) inz(0);           // y de las que no se han apuntado aun
  dcl-s mas   int(20) inz(0);
  dcl-s hechas int(10) inz(0);
  dcl-s fallo ind inz(*off);
  // con rondas, cuatro tandas caben de sobra en la L1 de un ARM64 (64 o 128 KB), y en la de un x86-64, justas
  lotes = %si(nPlan > 0 or (nRondas >= 8 and ES_ARM = 1) : SO_LOTE : 1);
  if lotes > 1;
    pV = reserva(lotes * MAXPILA * BYTESV);
  else;
    pV = tomaBloque();
  endif;
  if pV = *null;
    return *null;                       // que lo hagan los demas; sombraHilos mira si queda algo
  endif;
  dow not grave();                      // donde la funcion falle no se pinta, y en lo demas si, vaya con quien vaya cada punto
    cierreEcha(%addr(cierre));
    if plaza > 0;
      grFalta(plaza) -= robados;        // hecho lo que tenia a medias la grafica
      plaza = 0;
    endif;
    if gasto > 0;
      soApunta(hechas : gasto : mas : fallo);
      hechas = 0;
      gasto = 0;
      mas = 0;
    endif;
    if soPara;
      cierreQuita(%addr(cierre));
      leave;
    endif;
    base = sigTanda;
    fin = base + TANDA;
    if lotes > 1 and finPix - base > 2 * SO_LOTE * TANDA * numHilos;       // al final, de una en una
      fin = base + SO_LOTE * TANDA;
    endif;
    if nPlan = 0 and nRondas >= 8;
      // trozos cada vez mas pequenos, para que nadie espere al ultimo de un nucleo lento (cuatro veces mas lento), y
      // antes si la grafica tambien va comiendo
      queda = %div(finPix - base : %si(grVive : 12 : 4) * numHilos);
      fin = base + %si(queda >= lotes * TANDA : lotes * TANDA : %si(queda >= TANDA or not soSana : TANDA : %div(TANDA : 4)));
    endif;
    if base < finPix;
      fin = %min(fin : finPix);
      sigTanda = fin;
    else;
      plaza = grRoba(base : fin);
      robados = fin - base;
      if plaza = 0;
        base = numPix;
      endif;
    endif;
    cierreQuita(%addr(cierre));
    if base >= numPix;
      leave;
    endif;
    nT = 0;
    dow base < fin and base < numPix;
      o = nT * 128;
      for i = 1 to MAXPILA;
        idx(o + i) = nT * MAXPILA + i;
      endfor;
      cuantos = %min(TANDA : %min(fin : numPix) - base);
      cuan(nT + 1) = cuantos;
      hay(nT + 1) = puntosTanda(base : cuantos : pV + (idx(o + 1) - 1) * BYTESV : pV + (idx(o + 2) - 1) * BYTESV
                                : %addr(dentro) + nT * TANDA);
      if hay(nT + 1) > 0;
        nT += 1;
        bases(nT) = base;
        nPila(nT) = 2;
        tip(o + 1) = TV_REAL;
        tip(o + 2) = TV_REAL;
        sana(nT) = *on;
        for i = (nT - 1) * TANDA + 1 to nT * TANDA;
          mal(i) = 1 - dentro(i);
        endfor;
        for i = 1 to %si(psPronto : cuantos : 0);
          mal((nT - 1) * TANDA + i) = 0;                       // con prisa, todos cuentan (ver SO_TOPE)
        endfor;
      endif;
      base += TANDA;
    enddo;
    if nT = 0;
      iter;
    endif;
    if nPlan > 0;
      for c = 1 to nPlan;
        if c = nPlan and taHueco > 0;
          for t = 0 to nT - 1;          // hecha: nPila = 0
            if not sana(t + 1) or psVivos(%addr(mal) + t * TANDA) < %si(psPronto : cuan(t + 1) : hay(t + 1));
              iter;
            endif;
            if ponTabla(bases(t + 1) : %min(TANDA : numPix - bases(t + 1)) : hueco(pV : %addr(idx) + t * 512 : taHueco)
                        : %addr(dentro) + t * TANDA);
              nPila(t + 1) = 0;
            endif;
          endfor;
        endif;
        if plSeg(c) > 0;
          for t = 0 to nT - 1;
            sana(t + 1) = sana(t + 1) and nPila(t + 1) = sgHond(plSeg(c));
            for i = 1 to sgHond(plSeg(c));
              tab(t * 128 + i) = hueco(pV : %addr(idx) + t * 512 : i);
              if sgClase((plSeg(c) - 1) * 104 + i) > 0;
                tip(t * 128 + i) = sgTipo((plSeg(c) - 1) * 104 + i);
              endif;
            endfor;
          endfor;
          if not blEjecuta(plSeg(c) : %addr(tab) : nT);
            leave;                      // sin memoria
          endif;
        else;
          for t = 0 to nT - 1;
            if not sana(t + 1) or (nPila(t + 1) = 0 and c = nPlan and taHueco > 0);
              iter;
            endif;
            sana(t + 1) = psEjecuta(pV : %addr(idx) + t * 512 : %addr(tip) + t * 512 : nPila(t + 1) : plIni(c) : plFin(c)
                                    : %si(soSana : *null : %addr(mal) + t * TANDA));
          endfor;
        endif;
      endfor;
    elseif nRondas >= 8;
      for t = 0 to nT - 1;
        psEjecuta(pV : %addr(idx) + t * 512 : %addr(tip) + t * 512 : nPila(t + 1) : 1 : psIni : %addr(mal) + t * TANDA);
      endfor;                           // eso no falla: son cuentas seguidas, sin ramas (ver psRondas)
      psHazRondas(pV : %addr(idx) : %addr(tip) : %addr(nPila) : nT : %si(nT = 1 : cuan(1) : nT * TANDA));
      for t = 0 to nT - 1;
        sana(t + 1) = psEjecuta(pV : %addr(idx) + t * 512 : %addr(tip) + t * 512 : nPila(t + 1) : psFin : nOps + 1
                                : %si(soSana : *null : %addr(mal) + t * TANDA));
      endfor;
    else;
      sana(1) = psEjecuta(pV : %addr(idx) : %addr(tip) : nPila(1) : 1 : nOps + 1 : %si(soSana : *null : %addr(mal)));
    endif;
    if grave();
      leave;
    endif;
    for t = 0 to nT - 1;
      if soPara;
        leave;
      endif;
      if sana(t + 1) and nPila(t + 1) = 0 and taHueco > 0;
        iter;                           // ya esta en la pagina
      endif;
      if sana(t + 1) and nPila(t + 1) < shComp;
        sana(t + 1) = psMueren(%addr(mal) + t * TANDA);        // devuelve menos de lo que dice /Range
      endif;
      sana(t + 1) = sana(t + 1) or psVivos(%addr(mal) + t * TANDA) = 0;
      coste = soFijo + psPeso;
      if psQuedan(%addr(mal) + t * TANDA) or not sana(t + 1);
        for i = 1 to TANDA;
          eran(i) = %si(psPronto and i <= cuan(t + 1) : 0 : 1 - dentro(t * TANDA + i));
        endfor;
        muere = psMuere(%addr(mal) + t * TANDA : %addr(eran));
        if psPronto and muere;          // no se va a pintar
          fallo = *on;
          gasto += coste;
          leave;
        endif;
        coste = sueltaTanda(bases(t + 1) : cuan(t + 1) : pV : %addr(idx) + t * 512 : t * MAXPILA : %addr(mal) + t * TANDA
                            : not sana(t + 1) or psPocos(%addr(mal) + t * TANDA) : muere);
        nPila(t + 1) = shComp;
      endif;
      if not soSana;
        hechas += 1;
        gasto += coste;
        mas += %si(coste > 2 * soFijo + psPeso + psPunto : coste : 0);
      endif;
      c = psVivos(%addr(mal) + t * TANDA);
      if c < %si(psPronto : cuan(t + 1) : hay(t + 1));
        fallo = *on;
        if psPronto;                    // los demas, que lo dejen
          leave;
        endif;
        avisa('una funcion que falla en algunos puntos');
        for i = 1 to cuan(t + 1);
          if soCrudo and dentro(t * TANDA + i) <> 0 and mal(t * TANDA + i) <> 0;
            pD = sitioPixel(bases(t + 1) + i - 1);
            d(1) = SO_FALLA;
          endif;
          dentro(t * TANDA + i) = 1 - mal(t * TANDA + i);
        endfor;
      endif;
      if c = 0;
        iter;
      endif;
      // si sobran valores, los de arriba
      ponTanda(bases(t + 1) : cuan(t + 1) : hay(t + 1) = TANDA and c = TANDA : pV : %addr(idx) + t * 512 + (nPila(t + 1) - shComp) * 4
               : %addr(dentro) + t * TANDA);
    endfor;
  enddo;
  if lotes > 1;
    libera(pV);
  else;
    dejaBloque(pV);
  endif;
  return *null;
end-proc;

dcl-proc psSuelta;                      // el programa y sus rondas
  libera(pOp);
  libera(pVal);
  libera(pDest);
  libera(pTipo);
  libera(pCoefA);
  libera(pCoefB);
  libera(pCoefC);
  libera(pMod);
end-proc;

// Pinta el sombreado ya preparado si es de tipo 1 con funcion PostScript y no hay que componer.
// *off si no es el caso (y hay que ir por pintaTodo).
dcl-proc sombraHilos;
  dcl-pi *n ind;
  end-pi;
  dcl-s datos pointer;
  dcl-s tam   int(20);
  dcl-s i     int(10);
  dcl-s n     int(10);
  dcl-s bien  ind;
  dcl-s cubre ind;
  dcl-s segura ind;
  dcl-s aparte ind inz(*off);
  soCorto = *off;
  soNada = *off;
  if apuntando or shTipo <> 1 or shHayCaja or shHayFondo or (shEsp <> E_RGB and shEsp <> E_GRIS and not soCrudo) or fuAlfa <> 1
     or g(G_FUSION) <> 0 or capaKo or oculto > 0 or pSuave(nivel) <> *null;
    return *off;
  endif;
  if pRecorte(nivel) <> *null and apDueno() = 0;
    return *off;
  endif;
  datos = soFuncion(tam);
  if datos = *null;
    return *off;
  endif;
  if g(G_REC + 3) <= g(G_REC + 1) or g(G_REC + 4) <= g(G_REC + 2);
    libera(datos);
    return *on;                         // no se ve nada
  endif;
  soX0 = %int(g(G_REC + 1));
  soY0 = %int(g(G_REC + 2));
  soAnc = %int(cTecho(g(G_REC + 3))) - soX0;
  numPix = soAnc;
  numPix *= %int(cTecho(g(G_REC + 4))) - soY0;
  sigTanda = 0;
  finPix = numPix;
  soEmpieza();
  grPide(datos : tam : numPix);
  tzPide = *on;
  bien = psCompila(datos : tam : *on);
  tzPide = *off;
  if bien;
    psRondas(%addr(shDom));
    if nRondas < 8 and tzHecho;         // no lo eran: lo que venga detras quiere saber las lineas
      grAcaba();
      psSuelta();
      bien = psCompila(datos : tam : *on);
      if bien;
        psRondas(%addr(shDom));
      endif;
    endif;
  endif;
  if bien and pRecorte(nivel) <> *null;   // mirarla en cada punto sale mas caro que quitarla, si el programa es largo
    bien = nRondas >= 8 or nOps >= 200;
    soCorto = not bien;
    if bien;
      bien = apAplaza();
    endif;
    if not bien;
      psSuelta();
      nRondas = 0;
    endif;
  endif;
  if not bien;
    grAcaba();
    libera(datos);
    return *off;
  endif;
  libera(datos);
  pgPrepara();
  p16Prepara();
  nPlan = 0;
  if nRondas < 8;
    blAnaliza(2);
  endif;
  if nPlan = 0;                         // lo que va a leer psEjecuta
    psPon(1 : nOps + 1);
  endif;
  for i = 1 to nPlan;
    if plSeg(i) = 0;
      psPon(plIni(i) : plFin(i));
    endif;
  endfor;
  soBytes = *off;
  segura = soSegura();
  soSana = segura;
  psPronto = *off;
  if not segura;
    aparte = soArriesga();
  endif;
  cubre = segura and cubreRecorte();    // donde falle se tiene que ver lo de debajo
  if cubre;
    soBytes = pCapa = liCapa;
    if soBytes;
      colaVuelca();
      for i = soY0 to %int(g(G_REC + 4)) - 1;
        liEnBytes(i : soX0 : soX0 + soAnc : 0 : 0.00392156862745098);
      endfor;
    else;
      liCubre();
    endif;
  else;
    liCaja();
  endif;
  if aparte;
    pSoSitio = reservaCeros(numPix : 16);
    if pSoSitio = *null;
      falla('no hay memoria para un sombreado');
      sigTanda = numPix;
      aparte = *off;
    endif;
  endif;
  tablaPrepara();
  if segura;
    grLanza();
  else;
    grAcaba();                          // en la grafica no se lleva la cuenta
  endif;
  // los hilos que valgan la pena: crear uno cuesta como unas decenas de miles de pasos en una tanda
  n = %max(1 : %min(numHilos : MAXHILOS));
  if numPix / TANDA * nOps < 2000 * n;
    n = %int(numPix / TANDA * nOps / 2000) + 1;
  endif;
  if cuadrillaToma(%paddr(pintor) : *null : n - 1);        // los hilos que ya hay, y este
    pintor(*null);
    cuadrillaDeja();
  else;
    pintor(*null);
  endif;
  if not soPara and (sigTanda < finPix or grQueda());
    pintor(*null);
    if not soPara and (sigTanda < finPix or grQueda());
      falla('no hay memoria para pintar un sombreado');
    endif;
  endif;
  grAcaba();
  if not segura;
    soAcaba();
  endif;
  if soPara;
    avisa('un sombreado cuya funcion falla en algunos puntos, y ya van muchos');
    soNada = *on;
    soPara = *off;
  elseif aparte;
    soPasa();
  endif;
  libera(pSoSitio);
  pSoSitio = *null;
  psPronto = *off;
  libera(pTaCol);
  pTaCol = *null;
  taHueco = 0;
  psSuelta();
  p16Suelta();
  pgSuelta();
  nRondas = 0;
  return *on;
end-proc;

// El programa del sombreado activo, y shRango. Si /Function es una lista, los de todas seguidos: cada una deja su valor
// debajo de los dos de entrada, que se copian para la siguiente. *null si alguna no es PostScript o no vale en todo
// el dominio.
dcl-proc soFuncion;
  dcl-pi *n pointer;
    tam int(20);
  end-pi;
  dcl-s dom   float(8) dim(4);
  dcl-s ran   float(8) dim(8);
  dcl-s pJ    pointer inz(*null);
  dcl-s datos pointer;
  dcl-s p     pointer;
  dcl-s b     uns(3) dim(1) based(datos);
  dcl-s fn    int(20);
  dcl-s i     int(10);
  dcl-s n     int(10) inz(1);
  dcl-s t     int(20);
  dcl-s a     int(20);
  dcl-s z     int(20);
  if esLista(shFn);
    n = shComp;
  endif;
  if n > 4 or shComp > 4;
    return *null;
  endif;
  tam = 0;
  for i = 1 to n;
    fn = shFn;
    if esLista(shFn);
      fn = elemento(shFn : i);
    endif;
    if fn < 0 or numero(dato(fn : '/FunctionType') : -1) <> 4
       or numeros(dato(fn : '/Range') : %addr(ran) : 8) <> %div(2 * shComp : n)
       or numeros(dato(fn : '/Domain') : %addr(dom) : 4) <> 4;
      libera(pJ);
      return *null;
    endif;
    copia(%addr(shRango) + (i - 1) * 16 : %addr(ran) : %div(2 * shComp : n) * 8);
    datos = *null;
    if dom(1) <= shDom(1) and dom(2) >= shDom(2) and dom(3) <= shDom(3) and dom(4) >= shDom(4);
      datos = leeStream(fn : t);
    endif;
    if datos = *null or not esLista(shFn);
      libera(pJ);
      tam = t;
      return datos;
    endif;
    a = 0;                              // de la primera llave a la ultima
    dow a < t and b(%min(a : t - 1) + 1) <> 123;
      if b(a + 1) = 37;
        dow a < t and b(%min(a : t - 1) + 1) <> 10 and b(%min(a : t - 1) + 1) <> 13;
          a += 1;
        enddo;
      else;
        a += 1;
      endif;
    enddo;
    z = t - 1;
    dow z > a and b(z + 1) <> 125;
      z -= 1;
    enddo;
    p = *null;
    if z > a;
      p = amplia(pJ : tam + (z - a) + 32);
    endif;
    if p = *null;
      libera(datos);
      libera(pJ);
      return *null;
    endif;
    pJ = p;
    if i = 1;
      copia(pJ : '{' : 1);
      tam = 1;
    endif;
    if i < n;
      copia(pJ + tam : ' 2 copy ' : 8);
      tam += 8;
    endif;
    copia(pJ + tam : datos + a + 1 : z - a - 1);
    tam += z - a - 1;
    if i < n;
      copia(pJ + tam : ' 3 1 roll ' : 10);
      tam += 10;
    else;
      copia(pJ + tam : ' }' : 2);
      tam += 2;
    endif;
    libera(datos);
  endfor;
  return pJ;
end-proc;

// ------------------------------------------------------------------ tipo 1 en una capa aparte

dcl-c SO_POCO 16384;                    // con menos pixeles, no compensa
dcl-s soCrudo ind;                      // las componentes, como salen de la funcion
dcl-c SO_FALLA -1;                      // y entonces, la primera de un punto en que falla
dcl-s soNada  ind;                      // no se ha pintado (ver SO_TOPE)
dcl-s soCorto ind;                      // sombraHilos no lo ha querido por ser sencillo y llevar mascara

// El sombreado activo, si es de los que sabe hacer sombraHilos salvo por como se compone (opacidad, fusion, mascara suave,
// /BBox, /Background) o por su espacio de color, en una capa nueva y dentro del recorte rectangular. Si no, *null.
dcl-proc sombraCapa;
  dcl-pi *n pointer;
  end-pi;
  dcl-s capa  pointer;
  dcl-s antes pointer;
  dcl-s ko    ind;
  dcl-s alfa  float(8);
  dcl-s caja  ind;
  dcl-s fondo ind;
  dcl-s fn    int(20);
  dcl-s bien  ind inz(*off);
  if apuntando or oculto > 0 or shTipo <> 1 or (g(G_REC + 3) - g(G_REC + 1)) * (g(G_REC + 4) - g(G_REC + 2)) < SO_POCO;
    return *null;
  endif;
  fn = shFn;
  if esLista(fn);
    fn = elemento(fn : 1);
  endif;
  if fn < 0 or numero(dato(fn : '/FunctionType') : -1) <> 4;
    return *null;
  endif;
  if shEsp <> E_RGB and shEsp <> E_GRIS and shEsp >= 0 and esNombre(elemento(shEsp : 1) : '/Lab');
    return *null;                       // no va de 0 a 1
  endif;
  capa = nuevaCapa();
  if capa = *null;
    return *null;
  endif;
  antes = pCapa;
  ko = capaKo;
  alfa = fuAlfa;
  caja = shHayCaja;
  fondo = shHayFondo;
  pCapa = capa;
  capaKo = *off;
  fuAlfa = 1;
  shHayCaja = *off;
  shHayFondo = *off;
  soCrudo = shEsp <> E_RGB and shEsp <> E_GRIS;
  if apilaLimpio(*on);
    bien = sombraHilos();
    if bien and (soCrudo or fondo) and pError = *null and not soNada;       // si no se pinta, tampoco el fondo
      sombraColor(fondo);
    endif;
    desapila();
  endif;
  soCrudo = *off;
  shHayCaja = caja;
  shHayFondo = fondo;
  fuAlfa = alfa;
  capaKo = ko;
  pCapa = antes;
  if not bien;
    libera(capa);
    return *null;
  endif;
  if pError <> *null;                  // a medias, no
    libera(capa);
    capa = nuevaCapa();
  endif;
  return capa;
end-proc;

// Los pixeles de la capa que deja sombraHilos con soCrudo, a r, g, b y opacidad; y el fondo, donde no llega el dominio
dcl-proc sombraColor;
  dcl-pi *n;
    fondo ind value;
  end-pi;
  dcl-s t   float(8) dim(1) based(pLote);
  dcl-s tab float(8) dim(3072) based(pTabla);
  dcl-s dentro uns(3) dim(TANDA);
  dcl-s base int(20) inz(0);
  dcl-s n   int(10);
  dcl-s i   int(10);
  dcl-s c   int(10);
  dcl-s pD  pointer;
  dcl-s d   float(4) dim(4) based(pD);
  dow base < numPix;
    n = %int(%min(TANDA : numPix - base));
    puntosTanda(base : n : pLote : pLote + BYTESV : %addr(dentro));
    if soCrudo;
      for i = 1 to n;
        pD = sitioPixel(base + i - 1);
        if d(1) = SO_FALLA;
          dentro(i) = 0;
          sinPunto(pD);
        endif;
        for c = 1 to shComp;
          t((c - 1) * TANDA + i) = d(c);
        endfor;
      endfor;
      if not aRgb(shEsp : pLote : pTabla : 0);
        return;
      endif;
    endif;
    for i = 1 to n;
      pD = sitioPixel(base + i - 1);
      if dentro(i) = 0 or (not soCrudo and d(4) = 0);      // fuera del dominio, o donde la funcion falla
        for c = 1 to 4;
          d(c) = %si(not fondo : 0 : %si(c = 4 : 1 : shFondo(%min(c : 3))));
        endfor;
      elseif soCrudo;
        d(1) = tab(i);
        d(2) = tab(TANDA + i);
        d(3) = tab(2 * TANDA + i);
        d(4) = 1;
      endif;
    endfor;
    base += TANDA;
  enddo;
end-proc;

// Lo mismo, y compuesto donde toca, para el operador sh. *off si no es el caso.
dcl-proc sombraAparte;
  dcl-pi *n ind;
  end-pi;
  dcl-s capa pointer;
  dcl-s caja ind;
  if soCorto;                           // una capa entera cuesta mas que mirar la mascara
    return *off;
  endif;
  capa = sombraCapa();
  if capa = *null;
    return *off;
  endif;
  caja = shHayCaja;
  if caja;
    if not apila();
      libera(capa);
      return *on;
    endif;
    recortaCaja(%addr(shCaja));
  endif;
  fuente = F_CAPA;
  pFuCapa = capa;
  pintaTodo();
  if caja;
    desapila();
  endif;
  return *on;
end-proc;
