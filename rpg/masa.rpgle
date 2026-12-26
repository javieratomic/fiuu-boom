**FREE
// Fiuu-Boom: pinturas en masa. Un plano de CAD son millones de trazos y rellenos minimos del mismo color,
// uno detras de otro. Cada pintura opaca o con alfa deja pasar una parte (1 - f) de lo que hay debajo, y
// f es la misma cobertura del camino general; como el color no cambia, da igual el orden, asi que el
// contenido se reparte entre hilos, cada uno multiplica lo que deja pasar y al final se compone una vez.
// Aqui solo entran m, l, h, re, S, f y F con numeros sueltos; con cualquier otra cosa se vuelve al interprete
// general justo donde se dejo.

dcl-c MS_TROZO  262144;        // bytes de contenido por trozo
dcl-c MS_TROZOS 128;           // trozos que puede haber a medias
dcl-c MS_PUNTOS 100000;        // puntos y figuras que caben en un trozo
dcl-c MS_FIGS   30000;
dcl-c MS_HOLGURA 4096;         // hasta donde se busca el corte de un trozo
dcl-c MS_TABLA  1024;          // lineas de la tabla de un redondel pequeno
dcl-c MS_CORTO  0.015625;      // un tramo mas corto, en pixeles, es casi un punto
dcl-c MS_UNOS   72340172838076673;       // ocho bytes a 1
dcl-c MS_MOLDE  96;            // bytes de un molde, como mucho
dcl-c MS_LADOS  128;           // lados del redondel a izquierda o derecha
dcl-c MS_MEMO   536870912;     // memoria para lo que dejan pasar los hilos
dcl-c MS_COORD  100000000.0;   // en pixeles; mas lejos, camino general

// Figuras: 1 redondel (centro), 2 tramo (extremos y medio grosor), 3 rectangulo (esquinas), 3 + n poligono,
// 12 dos redondeles casi en el mismo sitio (un tramo muy corto con remate redondo)
dcl-c MF_PUNTO  1;
dcl-c MF_TRAMO  2;
dcl-c MF_CAJA   3;
dcl-c MF_CORTO  12;

dcl-s msFigs   pointer;        // MS_FIGS bytes por trozo
dcl-s msPuntos pointer;        // MS_PUNTOS parejas float(8) por trozo
dcl-s msDejan  pointer;        // por hilo: lo que deja pasar cada pixel, float(4); en reposo, todo 1
// Puntos mucho menores que un pixel, sembrados tan juntos que se pisan (el relleno de una zona en un plano): lo que tapan
// entre todos no es lo que sale de componerlos uno a uno, que en el borde de la zona se satura. Con msUne, ademas de lo que
// deja pasar, cada pixel lleva 64 muestras, cuatro en cada una de sus 16 lineas y de sus 16 columnas, y las que toca alguno
// quedan apuntadas (msMarca). Al final mandan ellas, salvo donde las dos cuentas casi coinciden: ver msCuenta.
dcl-s msUne    ind;
dcl-s msMarcas pointer;        // por hilo, uns(20) por pixel; en reposo, todo 0
dcl-s msMarPix int(20);        // cuantas hay, entre todos
dcl-s msLiM    uns(20) dim(16);          // las muestras de cada linea,
dcl-s msLiAn   uns(20) dim(17);          // las de las lineas anteriores a cada una
dcl-s msCo0    uns(20) dim(33);          // y las de las columnas anteriores: en un pixel, y en el siguiente a el
dcl-s msCo1    uns(20) dim(33);
dcl-s msGasto  int(20);        // pixeles compuestos de mas, por ser muchos para lo que habia pintado
dcl-c MS_GASTO 8;               // a partir de tantas veces la pagina ya no compensa
dcl-s msPix    int(20);        // pixeles de msDejan de cada hilo
dcl-s msHilos  int(10);        // hilos que caben en msDejan
dcl-s msIni    int(20) dim(MS_TROZOS);
dcl-s msFin    int(20) dim(MS_TROZOS);
dcl-s msLlega  int(20) dim(MS_TROZOS);   // donde acaba la ultima pintura entendida
dcl-s msCuantas int(10) dim(MS_TROZOS);
dcl-s msMarB   int(10) dim(MS_TROZOS);   // marcas (BMC, BDC y EMC) hasta msLlega: como meMarB y meMarN en menudo.rpgle
dcl-s msMarN   int(10) dim(MS_TROZOS);
dcl-s msOc     ind;              // se sabe que capas opcionales se ven (meCapasDe)
dcl-s msY0     int(10) dim(MAXHILOS);    // filas tocadas por cada hilo
dcl-s msY1     int(10) dim(MAXHILOS);
dcl-s msTurno  int(10) dim(MAXHILOS);
dcl-s msNuevo  ind dim(MAXHILOS);        // su parte de msDejan esta sin preparar
dcl-s msSig    int(10);          // filas que componer
dcl-s msTope   int(10);
// Cada hilo lee un trozo o pinta uno ya leido. El trozo t va en el hueco %rem(t : msHuecos) + 1. Solo se pinta lo que
// encaja con lo anterior. Todo esto, con msCierre echado.
dcl-s msHuecos int(10);
dcl-s msEstado int(10) dim(MS_TROZOS);   // 0 libre, 1 leyendo o pintando, 2 leido
dcl-s msLeidos int(10);          // ultimo trozo que se ha empezado a leer
dcl-s msValen  int(10);          // hasta que trozo encajan
dcl-s msPintados int(10);        // ultimo que se ha empezado a pintar
dcl-s msDesde  int(20);          // donde empieza el siguiente, o -1 si no se sabe hasta leer el anterior
dcl-s msHasta  int(20);          // donde acaba lo que encaja
dcl-s msPara   ind;              // detras de msHasta hay algo que no se entiende
dcl-s msAviso  int(20) dim(16);
dcl-s msTubo   ind;              // el contenido se esta descomprimiendo aun (flatepar.rpgle)
// Entonces los trozos de lectura salen de los de la descompresion, segun se colocan (msEncola): los de cada uno, que son
// una tanda, los lee un hilo, sin esperar a que esten en la salida. Lo siguiente cambia con fpCierre echado.
dcl-s msTandas ind;              // en ello
dcl-s msTanPri int(20);          // el primero que hay que leer,
dcl-s msTanPon int(20);          // el siguiente que encolar,
dcl-s msTanLee int(20);          // el siguiente que leer,
dcl-s msTanSue int(20);          // y el primero que no se ha soltado
dcl-s msTanFin int(20);          // donde acaba lo encolado
dcl-s msTanNo  ind;              // no se sabe donde cortar: aqui se para
dcl-s msTodo   ind;              // no hay nada mas que encolar (con msCierre)
dcl-s msEnObra int(10);          // hilos leyendo o pintando
dcl-s msFilas  pointer;          // una fila de cobertura por hilo
dcl-s msBuf    pointer;
dcl-s msBase   pointer dim(MS_TROZOS);   // donde estaria el principio del contenido, para cada trozo,
dcl-s msVe     int(20) dim(MS_TROZOS);   // y hasta donde se puede mirar
dcl-s msTam    int(20);
dcl-s msTrazos ind;            // se admiten trazos
dcl-s msRellenos ind;
dcl-s msCierre int(20) dim(16);
dcl-s msListo  ind;

// Redondel centrado en (0, 0), en pixeles: en cada linea va del mayor (izA + izB y) al menor (deA + deB y)
dcl-s msIzA    float(8) dim(MS_LADOS);
dcl-s msIzB    float(8) dim(MS_LADOS);
dcl-s msDeA    float(8) dim(MS_LADOS);
dcl-s msDeB    float(8) dim(MS_LADOS);
dcl-s msNIz    int(10);
dcl-s msNDe    int(10);
dcl-s msAlto0  float(8);       // de donde a donde llega en vertical (con lados impares no es simetrico)
dcl-s msAlto1  float(8);
dcl-s msP10    float(8) dim(20);
// El mismo redondel en tabla, si no llega a un pixel: de donde a donde va en cada altura desde msAlto0
dcl-s msHayTab ind;
dcl-s msTabIz  float(8) dim(MS_TABLA);
dcl-s msTabDe  float(8) dim(MS_TABLA);
dcl-s msTabEsc float(8);       // alturas por pixel
dcl-s msTabMin float(8);       // lo mas a la izquierda

// Se puede pintar en masa con el color de base?
dcl-proc msVale;
  dcl-pi *n ind;
    base int(10) value;
  end-pi;
  return g(base + C_PAT) < 0 and g(base + C_ESP) <> E_PATRON and g(G_FUSION) = 0 and not capaKo
         and oculto = 0;
end-proc;

// Los lados del mismo poligono que dibuja redondel(). *off si no se puede.
dcl-proc msRedondel;
  dcl-pi *n ind;
  end-pi;
  dcl-s esc float(8);
  dcl-s r   float(8);
  dcl-s n   int(10);
  dcl-s i   int(10);
  dcl-s u   float(8);
  dcl-s v   float(8);
  dcl-s ax  float(8);
  dcl-s ay  float(8);
  dcl-s bx  float(8);
  dcl-s by1 float(8);
  dcl-s a   float(8);
  dcl-s b   float(8);
  esc = %sqrt(%abs(g(1) * g(4) - g(2) * g(3)));
  if not (esc > 1e-9 and esc < 1e9);
    return *off;
  endif;
  medio = g(G_GROSOR) / 2;
  if medio * esc < 0.00001;
    medio = 0.5 * finoPix / esc;
  endif;
  msNIz = 0;
  msNDe = 0;
  msAlto0 = 0;
  msAlto1 = 0;
  msHayTab = *off;
  if g(G_REMATE) <> 1;
    return *on;
  endif;
  r = medio * (%abs(g(1)) + %abs(g(2)) + %abs(g(3)) + %abs(g(4)));
  if not (r < 10000);
    return *off;
  endif;
  n = 8 + %int(entre(%sqrt(entre(r : 0 : 1e8)) * 5 : 0 : 200));
  ax = medio * g(1);
  ay = medio * g(2);
  for i = 1 to n;
    u = medio * cCoseno(6.283185307179586 * i / n);
    v = medio * cSeno(6.283185307179586 * i / n);
    if i = n;
      u = medio;
      v = 0;
    endif;
    bx = u * g(1) + v * g(3);
    by1 = u * g(2) + v * g(4);
    msAlto0 = %min(msAlto0 : by1);
    msAlto1 = %max(msAlto1 : by1);
    if %abs(by1 - ay) > 1e-12 * r;
      b = (bx - ax) / (by1 - ay);
      a = ax - ay * b;
      if msNIz >= MS_LADOS or msNDe >= MS_LADOS;
        return *off;
      endif;
      if a < 0;
        msNIz += 1;
        msIzA(msNIz) = a;
        msIzB(msNIz) = b;
      else;
        msNDe += 1;
        msDeA(msNDe) = a;
        msDeB(msNDe) = b;
      endif;
    endif;
    ax = bx;
    ay = by1;
  endfor;
  if msNIz = 0 or msNDe = 0;
    return *off;
  endif;
  if msAlto1 - msAlto0 < 1 and msAlto1 - msAlto0 > 1e-6;
    msTabEsc = MS_TABLA / (msAlto1 - msAlto0);
    msTabMin = 0;
    r = 0;
    for i = 1 to MS_TABLA;
      v = msAlto0 + (i - 0.5) / msTabEsc;
      ax = -1e30;
      bx = 1e30;
      for n = 1 to msNIz;
        ax = %max(ax : msIzA(n) + msIzB(n) * v);
      endfor;
      for n = 1 to msNDe;
        bx = %min(bx : msDeA(n) + msDeB(n) * v);
      endfor;
      if not (ax < bx);
        ax = 1e30;
        bx = -1e30;
      else;
        msTabMin = %min(msTabMin : ax);
        r = %max(r : bx);
      endif;
      msTabIz(i) = ax;
      msTabDe(i) = bx;
    endfor;
    msHayTab = r - msTabMin < 1 - 2 * MS_CORTO;
  endif;
  return *on;
end-proc;

// ------------------------------------------------------------------ lectura
// Apunta la figura que pinta ch (S, f o F) con el camino de nv puntos. *off si hay que dejarsela al general.
dcl-proc msApunta;
  dcl-pi *n ind;
    ch   int(10) value;
    nv   int(10) value;
    cerrado ind value;
    pX   pointer value;          // en unidades de usuario
    pY   pointer value;
    pF   pointer value;
    pP   pointer value;
    rem1 int(10) value;
    nF   int(10);
    nPun int(10);
  end-pi;
  dcl-s px1  float(8) dim(8) based(pX);
  dcl-s py1  float(8) dim(8) based(pY);
  dcl-s fig  uns(3) dim(1) based(pF);
  dcl-s p    float(8) dim(1) based(pP);
  dcl-s qx   float(8) dim(8);          // en pixeles
  dcl-s qy   float(8) dim(8);
  dcl-s ux   float(8);
  dcl-s uy   float(8);
  dcl-s l    float(8) inz(0);
  dcl-s x0   float(8);
  dcl-s x1   float(8);
  dcl-s y0   float(8);
  dcl-s y1   float(8);
  dcl-s raya ind;
  dcl-s k    int(10);
  dcl-s n    int(10);
  if nF >= MS_FIGS or nPun + 8 > MS_PUNTOS;
    return *off;
  endif;
  n = 2 * nPun;
  if ch = 83;                          // S
    if not msTrazos or nv <> 2 or cerrado;
      return *off;
    endif;
    x0 = px1(1) * g(1) + py1(1) * g(3) + g(5);
    y0 = px1(1) * g(2) + py1(1) * g(4) + g(6);
    x1 = px1(2) * g(1) + py1(2) * g(3) + g(5);
    y1 = px1(2) * g(2) + py1(2) * g(4) + g(6);
    if not (%abs(x0) < MS_COORD and %abs(y0) < MS_COORD and %abs(x1) < MS_COORD and %abs(y1) < MS_COORD);
      return *off;
    endif;
    p(n + 1) = x0;
    p(n + 2) = y0;
    ux = px1(2) - px1(1);
    uy = py1(2) - py1(1);
    if ux = 0 and uy = 0;
      if rem1 = 1;                     // longitud cero: solo se ve con remate redondo
        nF += 1;
        fig(nF) = MF_PUNTO;
        nPun += 1;
      endif;
      return *on;
    endif;
    nF += 1;
    p(n + 3) = x1;
    p(n + 4) = y1;
    if rem1 = 1 and msHayTab and %abs(x1 - x0) < MS_CORTO and %abs(y1 - y0) < MS_CORTO;
      fig(nF) = MF_CORTO;
      nPun += 2;
      return *on;
    endif;
    l = %sqrt(ux * ux + uy * uy);
    ux = ux / l * medio;
    uy = uy / l * medio;
    if rem1 = 2;                       // el remate cuadrado es un tramo mas largo
      p(n + 1) = x0 - (ux * g(1) + uy * g(3));
      p(n + 2) = y0 - (ux * g(2) + uy * g(4));
      p(n + 3) = x1 + (ux * g(1) + uy * g(3));
      p(n + 4) = y1 + (ux * g(2) + uy * g(4));
    endif;
    fig(nF) = MF_TRAMO;
    p(n + 5) = ux * g(3) - uy * g(1);
    p(n + 6) = ux * g(4) - uy * g(2);
    nPun += 3;
    return *on;
  endif;
  if not msRellenos;
    return *off;
  endif;
  for k = 1 to 8;
    qx(k) = px1(k) * g(1) + py1(k) * g(3) + g(5);
    qy(k) = px1(k) * g(2) + py1(k) * g(4) + g(6);
  endfor;
  x0 = qx(1);
  x1 = qx(1);
  y0 = qy(1);
  y1 = qy(1);
  for k = 1 to nv;
    x0 = %min(x0 : qx(k));
    x1 = %max(x1 : qx(k));
    y0 = %min(y0 : qy(k));
    y1 = %max(y1 : qy(k));
    l = %max(l : %max(%abs(qx(k)) : %abs(qy(k))));
  endfor;
  if not (l < MS_COORD);
    return *off;
  endif;
  nF += 1;
  raya = esRaya(x0 : y0 : x1 : y1);
  if raya;
    rayaEngorda(x0 : y0 : x1 : y1);
  endif;
  if raya or nv = 4 and ((qx(1) = qx(2) and qy(2) = qy(3) and qx(3) = qx(4) and qy(4) = qy(1))
                 or (qy(1) = qy(2) and qx(2) = qx(3) and qy(3) = qy(4) and qx(4) = qx(1)));
    fig(nF) = MF_CAJA;
    p(n + 1) = x0;
    p(n + 2) = y0;
    p(n + 3) = x1;
    p(n + 4) = y1;
    nPun += 2;
    return *on;
  endif;
  fig(nF) = MF_CAJA + nv;
  for k = 1 to nv;
    p(n + 2 * k - 1) = qx(k);
    p(n + 2 * k) = qy(k);
  endfor;
  nPun += nv;
  return *on;
end-proc;

dcl-proc msRe;                 // esquinas de «x y ancho alto re»
  dcl-pi *n;
    pN pointer value;
    pX pointer value;
    pY pointer value;
  end-pi;
  dcl-s num float(8) dim(4) based(pN);
  dcl-s px1 float(8) dim(4) based(pX);
  dcl-s py1 float(8) dim(4) based(pY);
  px1(1) = num(1);
  py1(1) = num(2);
  px1(2) = num(1) + num(3);
  py1(2) = num(2);
  px1(3) = num(1) + num(3);
  py1(3) = num(2) + num(4);
  px1(4) = num(1);
  py1(4) = num(2) + num(4);
end-proc;

// Entiende las pinturas del trozo c y apunta sus figuras, ya en pixeles
// Entre pintura y pintura puede haber contenido marcado, que no pinta. Si en i empieza uno de sus operadores, con lo suyo,
// devuelve donde acaba; si no, -1
dcl-proc msSaltaMarca;
  dcl-pi *n int(20);
    pB  pointer value;
    i   int(20) value;
    n   int(20) value;
    maB int(10);
    maN int(10);
  end-pi;
  dcl-s b   uns(3) dim(1) based(pB);
  dcl-s c   int(10);
  dcl-s cl  int(20);
  dcl-s nom int(10) inz(0);          // nombres y diccionarios que lleva
  dcl-s oc  ind inz(*off);
  dcl-s ini int(20) inz(0);
  dcl-s prof int(10);
  dcl-s k   int(10);
  n = %min(n : i + 4096);
  dow i + 4 < n;
    c = b(i + 1);
    if esBlanco(c);
      i += 1;
    elseif c = 47;
      nom += 1;
      ini = i;
      i += 1;
      dow i < n and not esBlanco(b(i + 1)) and not esDelim(b(i + 1));
        i += 1;
      enddo;
      if nom = 1;
        oc = esTexto(pB : ini : i : '/OC');
      elseif nom > 2;
        return -1;
      elseif oc;
        if not msOc;
          return -1;
        elseif not meCapaVista(pB : ini : i);
          return -1;
        endif;
      endif;
    elseif c = 60 and b(i + 2) = 60 and nom = 1 and not oc;
      nom = 2;
      prof = 0;
      dow i + 1 < n;
        if b(i + 1) = 60 and b(i + 2) = 60;
          prof += 1;
          i += 1;
        elseif b(i + 1) = 62 and b(i + 2) = 62;
          prof -= 1;
          i += 1;
        elseif b(i + 1) = 40 or b(i + 1) = 37 or b(i + 1) = 60;     // con cadenas, que lo lea otro
          return -1;
        endif;
        i += 1;
        if prof = 0;
          leave;
        endif;
      enddo;
      if prof <> 0;
        return -1;
      endif;
    else;
      cl = 0;
      k = 0;
      dow i < n and k < 4 and not esBlanco(b(i + 1)) and not esDelim(b(i + 1));
        cl = cl * 256 + b(i + 1);
        i += 1;
        k += 1;
      enddo;
      if i >= n or k = 0 or k = 4;
        return -1;
      endif;
      if cl = c_EmayMmayCmay and nom = 0;
        maN -= 1;
        maB = %min(maB : maN);
        return i;
      elseif cl = c_BmayMmayCmay and nom = 1 or cl = c_BmayDmayCmay and nom = 2;
        maN += 1;
        return i;
      elseif cl = c_MmayPmay and nom = 1 or cl = c_DmayPmay and nom = 2;
        return i;
      endif;
      return -1;
    endif;
  enddo;
  return -1;
end-proc;

dcl-proc msLee;
  dcl-pi *n;
    c int(10) value;
  end-pi;
  dcl-s pB   pointer;
  dcl-s b    uns(3) dim(1) based(pB);
  dcl-s pF   pointer;
  dcl-s pP   pointer;
  dcl-s num  float(8) dim(8);
  dcl-s px1  float(8) dim(8);          // camino, en unidades de usuario
  dcl-s py1  float(8) dim(8);
  dcl-s nn   int(10) inz(0);
  dcl-s nv   int(10) inz(0);
  dcl-s cerrado ind inz(*off);
  dcl-s nF   int(10) inz(0);
  dcl-s nPun int(10) inz(0);
  dcl-s t    int(20);
  dcl-s i    int(20);
  dcl-s n    int(20);
  dcl-s hasta int(20);
  dcl-s ch   int(10);
  dcl-s sig  int(10);
  dcl-s val  int(20);
  dcl-s dec  int(10);
  dcl-s cif  int(10);
  dcl-s punto ind;
  dcl-s neg  ind;
  dcl-s v    float(8);
  dcl-s k    int(10);
  dcl-s j    int(10);
  dcl-s l    int(20);
  dcl-s rem1 int(10);
  dcl-s ini  int(20) inz(-1);          // donde empezo esta pintura
  dcl-s q0   int(20);
  dcl-s q1   int(20);
  dcl-s nNum int(10) inz(0);           // sus numeros
  dcl-s vale ind inz(*on);             // sirve de molde
  dcl-s re   ind;
  dcl-s recta ind;                     // pueden ser cajas, y la matriz no las gira
  dcl-s caja ind;
  dcl-s m1   float(8);                 // la matriz
  dcl-s m2   float(8);
  dcl-s m3   float(8);
  dcl-s m4   float(8);
  dcl-s m5   float(8);
  dcl-s m6   float(8);
  dcl-s xa   float(8);
  dcl-s xb   float(8);
  dcl-s ya   float(8);
  dcl-s yb   float(8);
  dcl-s w1   float(8);
  dcl-s fig  uns(3) dim(1) based(pF);
  dcl-s p    float(8) dim(1) based(pP);
  dcl-s moIni int(10) dim(8);          // de donde a donde van las cifras de cada uno
  dcl-s moFin int(10) dim(8);
  dcl-s moS  int(10) dim(8);           // signo
  dcl-s moM  uns(20) dim(8);           // los bytes que son suyos, de los ocho que acaban con el
  dcl-s moB  uns(3) dim(MS_MOLDE);     // lo que tiene que haber y cuanto puede pasarse
  dcl-s moT  uns(3) dim(MS_MOLDE);
  dcl-s pM   pointer;
  dcl-s m    uns(3) dim(32) based(pM);
  dcl-s pO   pointer;
  dcl-s o    uns(3) dim(32) based(pO);
  dcl-s pQ   pointer;
  dcl-s q    uns(3) dim(32) based(pQ);
  dcl-s dif  uns(3);
  dcl-s mal  uns(3);
  dcl-s w    uns(20);
  dcl-s maB  int(10) inz(0);           // marcas hasta aqui, y hasta llega
  dcl-s maN  int(10) inz(0);
  dcl-s maB1 int(10) inz(0);
  dcl-s maN1 int(10) inz(0);
  dcl-s llega int(20);                 // msLlega(c), que esta pegado a los de otros hilos: solo al acabar
  pB = msBase(c);
  i = msIni(c);
  hasta = msFin(c);
  n = %min(msVe(c) : hasta + MS_TROZO);
  llega = i;
  t = c - 1;
  pF = msFigs + t * MS_FIGS;
  pP = msPuntos + t * MS_PUNTOS * 16;
  rem1 = %int(g(G_REMATE));
  m1 = g(1);
  m2 = g(2);
  m3 = g(3);
  m4 = g(4);
  m5 = g(5);
  m6 = g(6);
  dow i < n;
    ch = b(i + 1);
    if ch <= 32;
      if ch = 32 or (ch >= 9 and ch <= 13 and ch <> 11) or ch = 0;
        i += 1;
        iter;
      endif;
      leave;
    endif;
    if ini < 0;
      if ch = 47 or ch = 69;
        l = msSaltaMarca(pB : i : n : maB : maN);
        if l < 0;
          leave;
        endif;
        i = l;
        iter;
      endif;
      ini = i;
    endif;
    if ch < 58;                        // un numero
      neg = ch = 45;
      if neg or ch = 43;
        i += 1;
      endif;
      val = 0;
      cif = 0;
      dec = 0;
      punto = *off;
      q0 = i;
      q1 = -1;
      dow i < n;
        ch = b(i + 1);
        if ch >= 48 and ch <= 57;
          val = val * 10 + (ch - 48);
          cif += 1;
          dec += %si(punto : 1 : 0);
          if cif > 18;
            leave;
          endif;
        elseif ch = 46 and not punto;
          punto = *on;
          q1 = i;
        else;
          leave;
        endif;
        i += 1;
      enddo;
      if cif = 0 or cif > 18 or val >= 1000000000000000 or nn >= 4;
        leave;
      endif;
      if i < n and ch <> 32 and not ((ch >= 9 and ch <= 13 and ch <> 11) or ch = 0);
        leave;
      endif;
      if q1 < 0;
        q1 = i;
      endif;
      if nNum < 8;                     // para el molde: hasta siete cifras y, tras el punto, solo ceros
        moIni(nNum + 1) = %int(q0 - ini);
        moFin(nNum + 1) = %int(q1 - ini);
        moS(nNum + 1) = %si(neg : -1 : 1);
      endif;
      nNum += 1;
      if q1 = q0 or q1 - q0 > 7;
        vale = *off;
      endif;
      v = val;
      if dec > 0;
        v = v / msP10(dec + 1);
        dow q1 < i;
          vale = vale and (b(q1 + 1) = 48 or b(q1 + 1) = 46);
          q1 += 1;
        enddo;
      endif;
      nn += 1;
      num(nn) = %si(neg : -v : v);
      iter;
    endif;
    i += 1;
    if ch = 114 and i < n;             // re
      if b(i + 1) <> 101;
        leave;
      endif;
      i += 1;
    endif;
    if i < n;
      sig = b(i + 1);
      if not (sig = 32 or (sig >= 9 and sig <= 13 and sig <> 11) or sig = 0);
        leave;
      endif;
    endif;
    if ch = 109 or ch = 108;           // m, l
      if nn <> 2 or cerrado or (ch = 109) <> (nv = 0) or nv >= 8;
        leave;
      endif;
      nv += 1;
      px1(nv) = num(1);
      py1(nv) = num(2);
      nn = 0;
      iter;
    elseif ch = 114;
      if nn <> 4 or nv > 0;
        leave;
      endif;
      msRe(%addr(num) : %addr(px1) : %addr(py1));
      nv = 4;
      cerrado = *on;
      nn = 0;
      iter;
    elseif ch = 104;                   // h
      if nn > 0 or nv = 0 or cerrado;
        leave;
      endif;
      cerrado = *on;
      iter;
    endif;
    if nn > 0 or nv < 2;
      leave;
    endif;
    if (ch <> 83 and ch <> 102 and ch <> 70)
       or not msApunta(ch : nv : cerrado : %addr(px1) : %addr(py1) : pF : pP : rem1 : nF : nPun);
      leave;
    endif;
    llega = i;
    maB1 = maB;
    maN1 = maN;
    if i >= hasta;
      leave;
    endif;
    // Lo que viene suele estar escrito igual, con otras cifras. Con esta pintura se hace un molde y, mientras
    // encaje, se sabe donde esta cada numero sin buscarlo.
    k = %int(i - ini);                 // donde acaba el operador
    dow i < n and b(i + 1) <= 32 and b(i + 1) <> 11 and (b(i + 1) = 0 or b(i + 1) >= 9) and i - ini < MS_MOLDE;
      if b(i + 1) > 13 and b(i + 1) < 32;
        leave;
      endif;
      i += 1;
    enddo;
    l = i - ini;
    if vale and nNum <= 8 and l <= MS_MOLDE and l > k and ini >= 8;
      for j = 1 to MS_MOLDE;
        moB(j) = 0;
        moT(j) = 255;
      endfor;
      for j = 1 to l;
        moB(j) = b(ini + j);
        moT(j) = 0;
      endfor;
      for j = 1 to nNum;
        for sig = moIni(j) + 1 to moFin(j);
          moB(sig) = 48;               // aqui va una cifra
          moT(sig) = 9;
        endfor;
        w = 0;
        moM(j) = %bitnot(w);
        moM(j) = %shl(moM(j) : 8 * (8 - moFin(j) + moIni(j)));
      endfor;
      re = nNum = 4 and nv = 4;
      recta = nv = 4 and ch <> 83 and msRellenos and m2 = 0 and m3 = 0;
      dow i + MS_MOLDE <= n;
        mal = 0;
        for sig = 0 to l - 1 by 32;
          pM = pB + i + sig;
          pO = %addr(moB) + sig;
          pQ = %addr(moT) + sig;
          for j = 1 to 32;
            dif = m(j) - o(j);
            mal = %bitor(mal : %si(dif > q(j) : 1 : 0));
          endfor;
        endfor;
        if mal <> 0;
          leave;
        endif;
        for j = 1 to nNum;
          copia(%addr(w) : pB + i + moFin(j) - 8 : 8);
          w = %bitand(%bitxor(w : MS_UNOS * 48) : moM(j));
          w = %shr(w * 2561 : 8);
          w = %shr(%bitand(w : 71777214294589695) * 6553601 : 16);
          num(j) = %int(%shr(%bitand(w : 281470681808895) * 42949672960001 : 32)) * moS(j);
        endfor;
        caja = recta;
        if caja and re;                // una caja: lo que haria msApunta, sin rodeos
          xb = (num(1) + num(3)) * m1 + m5;
          yb = (num(2) + num(4)) * m4 + m6;
        elseif caja;                   // o escrita con sus cuatro esquinas
          caja = (num(1) = num(3) and num(4) = num(6) and num(5) = num(7) and num(8) = num(2))
                 or (num(2) = num(4) and num(3) = num(5) and num(6) = num(8) and num(7) = num(1));
          xb = num(5) * m1 + m5;
          yb = num(6) * m4 + m6;
        endif;
        if caja;
          xa = num(1) * m1 + m5;
          ya = num(2) * m4 + m6;
          if %abs(xa) < MS_COORD and %abs(xb) < MS_COORD and %abs(ya) < MS_COORD and %abs(yb) < MS_COORD
             and nF < MS_FIGS and nPun + 8 <= MS_PUNTOS;
            v = %abs(xb - xa);
            w1 = %abs(yb - ya);
            if not ((v < 0.02 or w1 < 0.02) and (v > 0.5 or w1 > 0.5));
              nF += 1;
              fig(nF) = MF_CAJA;
              p(2 * nPun + 1) = %min(xa : xb);
              p(2 * nPun + 2) = %min(ya : yb);
              p(2 * nPun + 3) = %max(xa : xb);
              p(2 * nPun + 4) = %max(ya : yb);
              nPun += 2;
              llega = i + k;
              i += l;
              if llega >= hasta;
                leave;
              endif;
              iter;
            endif;
          endif;
        endif;
        if re;
          msRe(%addr(num) : %addr(px1) : %addr(py1));
        else;
          for j = 1 to 4;              // nNum es 2 nv
            px1(j) = num(2 * j - 1);
            py1(j) = num(2 * j);
          endfor;
        endif;
        if not msApunta(ch : nv : cerrado : %addr(px1) : %addr(py1) : pF : pP : rem1 : nF : nPun);
          leave;
        endif;
        llega = i + k;
        i += l;
        if llega >= hasta;
          leave;
        endif;
      enddo;
      if llega >= hasta;
        leave;
      endif;
    endif;
    nNum = 0;
    vale = *on;
    ini = -1;
    nv = 0;
    cerrado = *off;
  enddo;
  msCuantas(c) = nF;
  msLlega(c) = llega;
  msMarB(c) = maB1;
  msMarN(c) = maN1;
end-proc;

// ------------------------------------------------------------------ dibujo
// Primera linea de muestreo que no queda por encima de y, dentro de [a, b]
dcl-proc msLinea;
  dcl-pi *n int(10);
    y float(8) value;
    a int(10) value;
    b int(10) value;
  end-pi;
  dcl-s v float(8);
  dcl-s i int(10);
  v = y * SUB - 0.5;
  if v <= a;
    return a;
  elseif v > b;
    return b;
  endif;
  i = %int(v);
  if i < v;
    i += 1;
  endif;
  return i;
end-proc;

// Como sumaTramo, con la fila de cada hilo
dcl-proc msTramo;
  dcl-pi *n;
    pC   pointer value;
    a    float(8) value;
    b    float(8) value;
    an   int(10) value;
    peso float(4) value;         // INVSUB por cada linea igual
    cA   int(10);
    cB   int(10);
  end-pi;
  dcl-s c  float(4) dim(1) based(pC);
  dcl-s ia int(10);
  dcl-s ib int(10);
  dcl-s i  int(10);
  a = %max(a : 0.0);
  b = %min(b : an);
  if not (b > a);
    return;
  endif;
  ia = %int(a);
  ib = %int(b);
  cA = %min(cA : ia);
  cB = %max(cB : %min(ib + 1 : an));
  if ia = ib;
    c(ia + 1) = c(ia + 1) + (b - a) * peso;
    return;
  endif;
  c(ia + 1) = c(ia + 1) + (ia + 1 - a) * peso;
  for i = ia + 2 to ib;
    c(i) = c(i) + peso;
  endfor;
  if ib < an;
    c(ib + 1) = c(ib + 1) + (b - ib) * peso;
  endif;
end-proc;

// Apunta el tramo [a, b) en las lineas [k0, k1) de una fila de pixeles, que empieza en pM
dcl-proc msMarca;
  dcl-pi *n;
    pM  pointer value;
    k0  int(10) value;
    k1  int(10) value;
    a   float(8) value;
    b   float(8) value;
  end-pi;
  dcl-s m  uns(20) dim(1) based(pM);
  dcl-s f  uns(20);
  dcl-s i0 int(10);
  dcl-s i1 int(10);
  dcl-s p0 int(10);
  dcl-s p1 int(10);
  dcl-s x  int(10);
  a = %max(a : 0.0);
  b = %min(b : ancho);
  if not (b > a) or k1 <= k0;
    return;
  endif;
  i0 = %int(a * 16 + 0.5);
  i1 = %int(b * 16 + 0.5);
  if i1 <= i0;
    return;
  endif;
  f = %bitand(msLiAn(k1 + 1) : %bitnot(msLiAn(k0 + 1)));
  p0 = %shr(i0 : 4);
  p1 = %shr(i1 - 1 : 4);
  i0 = i0 - p0 * 16;
  i1 = i1 - p1 * 16;
  if p0 = p1;
    m(p0 + 1) = %bitor(m(p0 + 1) : %bitand(f : %bitand(msCo0(i1 + 1) : %bitnot(msCo0(i0 + 1)))));
    return;
  endif;
  m(p0 + 1) = %bitor(m(p0 + 1) : %bitand(f : %bitnot(msCo0(i0 + 1))));
  for x = p0 + 2 to p1;
    m(x) = %bitor(m(x) : f);
  endfor;
  m(p1 + 1) = %bitor(m(p1 + 1) : %bitand(f : msCo0(i1 + 1)));
end-proc;

// Las tablas de msMarca, y sitio para las marcas de todos los hilos. *off si no lo hay
dcl-proc msPreparaMarcas;
  dcl-pi *n ind;
  end-pi;
  dcl-s n   int(20);
  dcl-s uno uns(20) inz(1);
  dcl-s b   uns(20);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s k   int(10);
  dcl-s x   int(10);
  n = msPix * msHilos;
  if msMarcas <> *null and msMarPix = n;
    return *on;
  endif;
  libera(msMarcas);
  msMarcas = *null;
  if n * 8 > MS_MEMO;
    return *off;
  endif;
  msMarcas = reservaCeros(n : 8);
  if msMarcas = *null;
    return *off;
  endif;
  msMarPix = n;
  if msLiM(1) <> 0;
    return *on;
  endif;
  for k = 0 to 15;
    for j = %bitand(k : 1) to 7 by 2;
      b = %shl(uno : %shr(k : 1) * 8 + j);
      msLiM(k + 1) = %bitor(msLiM(k + 1) : b);
      x = 2 * j + %bitand(%shr(k : 1) : 1);
      for i = x + 1 to 32;
        msCo0(i + 1) = %bitor(msCo0(i + 1) : b);
      endfor;
      for i = x + 17 to 32;
        msCo1(i + 1) = %bitor(msCo1(i + 1) : b);
      endfor;
    endfor;
    msLiAn(k + 2) = %bitor(msLiAn(k + 1) : msLiM(k + 1));
  endfor;
  return *on;
end-proc;

// Las figuras del trozo c son todas menores que un pixel, y van de muchas en muchas en el mismo?
dcl-proc msTupido;
  dcl-pi *n ind;
    c int(10) value;
  end-pi;
  dcl-s pF  pointer;
  dcl-s fig uns(3) dim(1) based(pF);
  dcl-s pP  pointer;
  dcl-s p   float(8) dim(4) based(pP);
  dcl-s i   int(10);
  dcl-s x   int(10);
  dcl-s y   int(10);
  dcl-s ax  int(10) inz(-1);
  dcl-s ay  int(10) inz(-1);
  dcl-s cambios int(10) inz(0);
  dcl-s t   int(20);
  t = c - 1;
  pF = msFigs + t * MS_FIGS;
  pP = msPuntos + t * MS_PUNTOS * 16;
  if msCuantas(c) < 64;
    return *off;
  endif;
  for i = 1 to msCuantas(c);
    if fig(i) = MF_CAJA;
      if p(3) - p(1) >= 1 or p(4) - p(2) >= 1;
        return *off;
      endif;
    elseif not msHayTab or (fig(i) <> MF_PUNTO and fig(i) <> MF_CORTO);
      return *off;
    endif;
    x = %int(p(1));
    y = %int(p(2));
    if x <> ax or y <> ay;
      cambios += 1;
      ax = x;
      ay = y;
    endif;
    pP = pP + %si(fig(i) = MF_PUNTO : 16 : 32);
  endfor;
  return msCuantas(c) >= 4 * cambios;
end-proc;

// Corrige lo que deja pasar una fila de pixeles (pA) con sus marcas (pM), que quedan a cero. Las marcas van de 1/64 en
// 1/64: si las dos cuentas se parecen, o hay una sola figura o no se pisan, y la buena es la otra.
dcl-proc msCuenta;
  dcl-pi *n;
    pA pointer value;
    pM pointer value;
    pR pointer value;            // el recorte, o *null
  end-pi;
  dcl-s a   float(4) dim(1) based(pA);
  dcl-s m   uns(20) dim(1) based(pM);
  dcl-s rec uns(3) dim(1) based(pR);
  dcl-s x   int(10);
  dcl-s u   float(4);
  dcl-s f   float(4);
  for x = 1 to ancho;
    if a(x) < 1;
      f = 1 - a(x);
      u = %bits(m(x)) * 0.015625;
      if pR <> *null;
        u = u * rec(x) / 255;
      endif;
      if f > 0.98 or %abs(f - u) > 0.1;
        a(x) = 1 - u;
      endif;
    endif;
    m(x) = 0;
  endfor;
end-proc;

// Acaba la fila: pD son los pixeles de la capa (directo) o lo que deja pasar el hilo
dcl-proc msFila;
  dcl-pi *n;
    pC     pointer value;
    pT     pointer value;
    directo ind value;
    y      int(20) value;
    cA     int(10);
    cB     int(10);
  end-pi;
  dcl-s c   float(4) dim(1) based(pC);
  dcl-s pD  pointer;
  dcl-s d   float(4) dim(1) based(pD);
  dcl-s pR  pointer;
  dcl-s rec uns(3) dim(1) based(pR);
  dcl-s a   int(10);
  dcl-s z   int(10);
  dcl-s x   int(10);
  dcl-s i   int(10);
  dcl-s f   float(4);
  dcl-s al  float(4);
  dcl-s pS  pointer inz(*null);
  dcl-s su  float(4) dim(1) based(pS);
  if pSuave(nivel) <> *null;
    pS = pSuave(nivel) + y * ancho * 4;
  endif;
  a = %max(cA : %int(g(G_REC + 1)));
  z = %min(cB : %int(g(G_REC + 3)));
  al = fuAlfa;
  pR = *null;
  if pRecorte(nivel) <> *null;
    pR = pRecorte(nivel) + y * ancho;
    al = al / 255;
  endif;
  pD = pT + y * ancho * %si(directo : 16 : 4);
  for x = a + 1 to z;
    f = %min(c(x) : 1) * al;
    if pR <> *null;
      f = f * rec(x);
    endif;
    if pS <> *null;
      f = f * su(x);
    endif;
    if directo;
      i = (x - 1) * 4;
      d(i + 1) = d(i + 1) * (1 - f) + f * fuR;
      d(i + 2) = d(i + 2) * (1 - f) + f * fuG;
      d(i + 3) = d(i + 3) * (1 - f) + f * fuB;
      d(i + 4) = d(i + 4) + f - d(i + 4) * f;
    else;
      f = d(x) * (1 - f);
      d(x) = %si(f < 1e-20 : 0 : f);   // sin llegar a los numeros desnormalizados
    endif;
  endfor;
  for x = cA + 1 to cB;
    c(x) = 0;
  endfor;
  cA = ancho;
  cB = 0;
end-proc;

// Pinta dos pixeles seguidos de la fila y, desde la columna x (de 0 en adelante), que cubren c0 y c1
dcl-proc msPar;
  dcl-pi *n;
    pT      pointer value;
    directo ind value;
    y       int(20) value;
    x       int(20) value;
    c0      float(8) value;
    c1      float(8) value;
    al      float(8) value;
  end-pi;
  dcl-s pD pointer;
  dcl-s d  float(4) dim(8) based(pD);
  dcl-s pR pointer;
  dcl-s rec uns(3) dim(2) based(pR);
  dcl-s f  float(4);
  dcl-s v  float(4);
  dcl-s i  int(10);
  dcl-s pS pointer;
  dcl-s su float(4) dim(2) based(pS);
  pD = pT + (y * ancho + x) * %si(directo : 16 : 4);
  if pSuave(nivel) <> *null;
    pS = pSuave(nivel) + (y * ancho + x) * 4;
    c0 = c0 * su(1);
    if c1 > 0;
      c1 = c1 * su(2);
    endif;
  endif;
  if pRecorte(nivel) <> *null;
    pR = pRecorte(nivel) + y * ancho + x;
    c0 = c0 * rec(1) / 255;
    if c1 > 0;
      c1 = c1 * rec(2) / 255;
    endif;
  endif;
  f = c0 * al;
  if directo;
    for i = 0 to 4 by 4;
      if f > 0;
        d(i + 1) = d(i + 1) * (1 - f) + f * fuR;
        d(i + 2) = d(i + 2) * (1 - f) + f * fuG;
        d(i + 3) = d(i + 3) * (1 - f) + f * fuB;
        d(i + 4) = d(i + 4) + f - d(i + 4) * f;
      endif;
      f = c1 * al;
    endfor;
    return;
  endif;
  v = d(1) * (1 - f);
  d(1) = %si(v < 1e-20 : 0 : v);
  if c1 > 0;
    f = c1 * al;
    v = d(2) * (1 - f);
    d(2) = %si(v < 1e-20 : 0 : v);
  endif;
end-proc;

// Lo que tapa una figura menor que un pixel en los cuatro que puede tocar, sin saltos: lo que sale 0 no cambia nada.
// En pD, lo que deja pasar el hilo desde el primero.
dcl-proc msCuatro inline;
  dcl-pi *n;
    pD  pointer value;
    pR  pointer value;           // el recorte, o *null
    c00 float(8) value;
    c01 float(8) value;
    c10 float(8) value;
    c11 float(8) value;
    al  float(8) value;
  end-pi;
  dcl-s d float(4) dim(1) based(pD);
  dcl-s rec uns(3) dim(1) based(pR);
  dcl-s f float(4) dim(4);
  dcl-s v float(4) dim(4);
  dcl-s i int(10);
  if pR <> *null;
    c00 = c00 * rec(1) / 255;
    c01 = c01 * rec(2) / 255;
    c10 = c10 * rec(ancho + 1) / 255;
    c11 = c11 * rec(ancho + 2) / 255;
  endif;
  f(1) = c00 * al;
  f(2) = c01 * al;
  f(3) = c10 * al;
  f(4) = c11 * al;
  v(1) = d(1);
  v(2) = d(2);
  v(3) = d(ancho + 1);
  v(4) = d(ancho + 2);
  for i = 1 to 4;
    v(i) = v(i) * (1 - f(i));
    v(i) = %si(v(i) < 1e-20 : 0 : v(i));
  endfor;
  d(1) = v(1);
  d(2) = v(2);
  d(ancho + 1) = v(3);
  d(ancho + 2) = v(4);
end-proc;

// Un punto o un tramo muy corto, con todos sus pixeles entre las columnas rA y rB?
dcl-proc msChico;
  dcl-pi *n ind;
    f   int(10) value;
    pP  pointer value;
    rA  int(10) value;
    rB  int(10) value;
  end-pi;
  dcl-s p float(8) dim(4) based(pP);
  dcl-s a float(8);
  a = p(1) + msTabMin;
  if f = MF_CORTO;
    a = %min(a : p(3) + msTabMin);
  endif;
  return a >= rA and a < rB - 2;
end-proc;

// Pinta las figuras del trozo c. En pT, la capa (directo) o lo que deja pasar este hilo; pC, una fila a cero
dcl-proc msPinta;
  dcl-pi *n;
    c       int(10) value;
    pT      pointer value;
    pC      pointer value;
    pM      pointer value;       // las marcas de este hilo, si msUne
    directo ind value;
    fila0   int(10);
    fila1   int(10);
  end-pi;
  dcl-s pF   pointer;
  dcl-s fig  uns(3) dim(1) based(pF);
  dcl-s pP   pointer;
  dcl-s p    float(8) dim(1) based(pP);
  dcl-s nF   int(10);
  dcl-s i    int(10);
  dcl-s k    int(10);
  dcl-s j    int(10);
  dcl-s f    int(10);
  dcl-s s    int(10);
  dcl-s sA   int(10);
  dcl-s sB   int(10);
  dcl-s lMin int(10);
  dcl-s lMax int(10);
  dcl-s cA   int(10);
  dcl-s cB   int(10);
  dcl-s y    int(10);
  dcl-s y0   float(8);
  dcl-s y1   float(8);
  dcl-s yy   float(8);
  dcl-s a    float(8);
  dcl-s b    float(8);
  dcl-s x    float(8);
  dcl-s redondo ind;
  dcl-s nT   int(10);
  dcl-s ta   float(8) dim(3);        // tramos de una linea
  dcl-s tb   float(8) dim(3);
  dcl-s l1   float(8) dim(8);
  dcl-s r1   float(8) dim(8);
  dcl-s l2   float(8) dim(8);
  dcl-s r2   float(8) dim(8);
  dcl-s vx   float(8) dim(8);
  dcl-s vy   float(8) dim(8);
  dcl-s hx   float(8) dim(8);        // cortes y sentidos de un poligono
  dcl-s hs   int(10) dim(8);
  dcl-s nv   int(10);
  dcl-s nh   int(10);
  dcl-s v    int(10);
  dcl-s w    float(8);
  dcl-s t    int(20);
  dcl-s hayDos ind;
  dcl-s al   float(8);
  dcl-s rA   int(10);                // lados del recorte
  dcl-s rB   int(10);
  dcl-s x2   float(8);
  dcl-s y2   float(8);
  dcl-s fin  float(8);
  dcl-s c0   float(8);
  dcl-s c1   float(8);
  dcl-s cuatro ind;                  // se puede con msCuatro
  dcl-s pR   pointer;
  dcl-s une  ind;
  dcl-s i0   int(10);
  dcl-s i1   int(10);
  dcl-s m0   uns(20);                // marcas de los dos pixeles de un punto
  dcl-s m1   uns(20);
  dcl-s pMi  pointer;
  dcl-s mi   uns(20) dim(2) based(pMi);
  dcl-s filaM int(20);
  t = c - 1;
  pF = msFigs + t * MS_FIGS;
  pP = msPuntos + t * MS_PUNTOS * 16;
  nF = msCuantas(c);
  redondo = g(G_REMATE) = 1;
  al = fuAlfa * INVSUB;
  rA = %int(g(G_REC + 1));
  rB = %int(g(G_REC + 3));
  lMin = %int(g(G_REC + 2)) * SUB;
  lMax = %int(g(G_REC + 4)) * SUB;
  cA = ancho;
  cB = 0;
  cuatro = not directo and pSuave(nivel) = *null;
  une = msUne and not directo;
  filaM = aEnt64(ancho) * 8;
  pR = pRecorte(nivel);
  for i = 1 to nF;
    f = fig(i);
    if f = MF_CAJA;
      sA = msLinea(p(2) : lMin : lMax);
      sB = msLinea(p(4) : lMin : lMax);
      a = p(1);
      b = p(3);
      pP = pP + 32;
      y = %shr(sA : 4);
      if cuatro and sA >= lMin and sB <= (y + 2) * SUB and (y + 2) * SUB <= lMax and a >= rA and b < rB - 1
         and %int(b) - %int(a) <= 1;
        x = %min(b : %int(a) + 1);
        s = %min(sB : (y + 1) * SUB);
        t = y;
        t = t * ancho + %int(a);
        fila0 = %min(fila0 : y);
        fila1 = %max(fila1 : %min(y + 1 : alto - 1));
        msCuatro(pT + t * 4 : %si(pR = *null : pR : pR + t) : (s - sA) * (x - a) : (s - sA) * (b - x) : (sB - s) * (x - a) : (sB - s) * (b - x) : al);
        if une;
          msMarca(pM + y * filaM : sA - y * SUB : s - y * SUB : a : b);
          msMarca(pM + (y + 1) * filaM : 0 : sB - s : a : b);
        endif;
        iter;
      endif;
      dow sA < sB;
        y = %div(sA : SUB);
        s = %min(sB : (y + 1) * SUB);
        fila0 = %min(fila0 : y);
        fila1 = %max(fila1 : y);
        if une;
          msMarca(pM + y * filaM : sA - y * SUB : s - y * SUB : a : b);
        endif;
        if a >= rA and b < rB and %int(b) - %int(a) <= 1;    // cabe en dos pixeles
          x = %min(b : %int(a) + 1);
          msPar(pT : directo : y : %int(a) : (s - sA) * (x - a) : (s - sA) * (b - x) : al);
        else;
          msTramo(pC : a : b : ancho : (s - sA) * INVSUB : cA : cB);
          msFila(pC : pT : directo : y : cA : cB);
        endif;
        sA = s;
      enddo;
    elseif msHayTab and (f = MF_PUNTO or f = MF_CORTO) and msChico(f : pP : rA : rB);
      // un punto que no llega a un pixel, o un tramo que es casi un punto: dos pixeles y la tabla
      x = p(1);
      y0 = p(2) + msAlto0;
      y1 = p(2) + msAlto1;
      x2 = x;
      y2 = y0;
      if f = MF_CORTO;
        x2 = p(3);
        y2 = p(4) + msAlto0;
        y1 = %max(y1 : p(4) + msAlto1);
      endif;
      pP = pP + %si(f = MF_CORTO : 32 : 16);
      sA = msLinea(%min(y0 : y2) : lMin : lMax);
      sB = msLinea(y1 : lMin : lMax);
      j = %int(%min(x : x2) + msTabMin);
      fin = j + 1;
      dow sA < sB;
        y = %div(sA : SUB);
        s = %min(sB : (y + 1) * SUB);
        fila0 = %min(fila0 : y);
        fila1 = %max(fila1 : y);
        c0 = 0;
        c1 = 0;
        m0 = 0;
        m1 = 0;
        for k = sA to s - 1;
          yy = (k + 0.5) * INVSUB;
          a = 1e30;
          b = -1e30;
          w = (yy - y0) * msTabEsc;
          if w >= 0 and w < MS_TABLA;
            v = %int(w) + 1;
            a = x + msTabIz(v);
            b = x + msTabDe(v);
          endif;
          if f = MF_CORTO;
            w = (yy - y2) * msTabEsc;
            if w >= 0 and w < MS_TABLA;
              v = %int(w) + 1;
              a = %min(a : x2 + msTabIz(v));
              b = %max(b : x2 + msTabDe(v));
            endif;
          endif;
          if a < b;
            c1 += %max(b - fin : 0.0) - %max(a - fin : 0.0);
            c0 += b - a;
            if une;
              i0 = %int(%max(a - j : 0.0) * 16 + 0.5) + 1;
              i1 = %int(%min(b - j : 2.0) * 16 + 0.5) + 1;
              if i0 < i1;
                m0 = %bitor(m0 : %bitand(msLiM(%bitand(k : 15) + 1) : %bitand(msCo0(i1) : %bitnot(msCo0(i0)))));
                m1 = %bitor(m1 : %bitand(msLiM(%bitand(k : 15) + 1) : %bitand(msCo1(i1) : %bitnot(msCo1(i0)))));
              endif;
            endif;
          endif;
        endfor;
        if une;
          pMi = pM + y * filaM + j * 8;
          mi(1) = %bitor(mi(1) : m0);
          mi(2) = %bitor(mi(2) : m1);
        endif;
        msPar(pT : directo : y : j : c0 - c1 : c1 : al);
        sA = s;
      enddo;
    elseif f <= MF_TRAMO or f = MF_CORTO;
      vx(1) = p(1);
      vy(1) = p(2);
      y0 = vy(1);
      y1 = vy(1);
      hayDos = f <> MF_PUNTO;
      if f = MF_CORTO;
        vx(2) = p(3);
        vy(2) = p(4);
        vx(3) = p(3);
        vy(3) = p(4);
        vx(4) = p(1);
        vy(4) = p(2);
      elseif hayDos;
        vx(2) = p(3) + p(5);         // las cuatro esquinas del tramo
        vy(2) = p(4) + p(6);
        vx(3) = p(3) - p(5);
        vy(3) = p(4) - p(6);
        vx(4) = p(1) - p(5);
        vy(4) = p(2) - p(6);
        vx(1) = p(1) + p(5);
        vy(1) = p(2) + p(6);
        y0 = %min(%min(vy(1) : vy(2)) : %min(vy(3) : vy(4)));
        y1 = %max(%max(vy(1) : vy(2)) : %max(vy(3) : vy(4)));
      endif;
      if redondo;
        y0 = %min(y0 : p(2) + msAlto0);
        y1 = %max(y1 : p(2) + msAlto1);
        if hayDos;
          y0 = %min(y0 : p(4) + msAlto0);
          y1 = %max(y1 : p(4) + msAlto1);
        endif;
      endif;
      sA = msLinea(y0 : lMin : lMax);
      sB = msLinea(y1 : lMin : lMax);
      dow sA < sB;                   // de ocho en ocho lineas
        y = %div(sA : SUB);
        nv = %min(%min(sB : (y + 1) * SUB) - sA : 8);
        if redondo;
          msLados(sA : p(2) : %addr(l1) : %addr(r1));
          if hayDos;
            msLados(sA : p(4) : %addr(l2) : %addr(r2));
          endif;
        endif;
        for j = 1 to nv;
          nT = 0;
          yy = (sA + j - 0.5) * INVSUB;
          if redondo;
            if l1(j) < r1(j) and yy >= p(2) + msAlto0 and yy < p(2) + msAlto1;
              nT = 1;
              ta(1) = p(1) + l1(j);
              tb(1) = p(1) + r1(j);
            endif;
            if hayDos;
              if l2(j) < r2(j) and yy >= p(4) + msAlto0 and yy < p(4) + msAlto1;
                nT += 1;
                ta(nT) = p(3) + l2(j);
                tb(nT) = p(3) + r2(j);
              endif;
            endif;
          endif;
          if hayDos;
            a = 1e30;
            b = -1e30;
            for k = 1 to 4;
              v = %rem(k : 4) + 1;
              if (vy(k) <= yy) <> (vy(v) <= yy);
                x = vx(k) + (yy - vy(k)) * ((vx(v) - vx(k)) / (vy(v) - vy(k)));
                a = %min(a : x);
                b = %max(b : x);
              endif;
            endfor;
            if a < b;
              nT += 1;
              ta(nT) = a;
              tb(nT) = b;
            endif;
            msJunta(nT : %addr(ta) : %addr(tb));
          endif;
          for k = 1 to nT;
            msTramo(pC : ta(k) : tb(k) : ancho : INVSUB : cA : cB);
            if une;
              v = sA + j - 1 - y * SUB;
              msMarca(pM + y * filaM : v : v + 1 : ta(k) : tb(k));
            endif;
          endfor;
        endfor;
        sA += nv;
        if %rem(sA : SUB) = 0 or sA = sB;
          fila0 = %min(fila0 : y);
          fila1 = %max(fila1 : y);
          msFila(pC : pT : directo : y : cA : cB);
        endif;
      enddo;
      pP = pP + %si(f = MF_CORTO : 32 : %si(hayDos : 48 : 16));
    else;
      nv = f - MF_CAJA;
      y0 = p(2);
      y1 = p(2);
      for k = 1 to nv;
        vx(k) = p(2 * k - 1);
        vy(k) = p(2 * k);
        y0 = %min(y0 : vy(k));
        y1 = %max(y1 : vy(k));
      endfor;
      pP = pP + nv * 16;
      sA = msLinea(y0 : lMin : lMax);
      sB = msLinea(y1 : lMin : lMax);
      dow sA < sB;
        yy = (sA + 0.5) * INVSUB;
        nh = 0;
        for k = 1 to nv;
          v = %rem(k : nv) + 1;
          if (vy(k) <= yy) <> (vy(v) <= yy);
            x = vx(k) + (yy - vy(k)) * ((vx(v) - vx(k)) / (vy(v) - vy(k)));
            s = %si(vy(k) <= yy : 1 : -1);
            j = nh;
            dow j > 0 and hx(%max(j : 1)) > x;
              hx(j + 1) = hx(j);
              hs(j + 1) = hs(j);
              j -= 1;
            enddo;
            hx(j + 1) = x;
            hs(j + 1) = s;
            nh += 1;
          endif;
        endfor;
        v = 0;
        for k = 1 to nh;
          if v <> 0;
            msTramo(pC : w : hx(k) : ancho : INVSUB : cA : cB);
            if une;
              y = %shr(sA : 4);
              msMarca(pM + y * filaM : sA - y * SUB : sA - y * SUB + 1 : w : hx(k));
            endif;
          endif;
          w = hx(k);
          v += hs(k);
        endfor;
        sA += 1;
        if %rem(sA : SUB) = 0 or sA = sB;
          y = %div(sA - 1 : SUB);
          fila0 = %min(fila0 : y);
          fila1 = %max(fila1 : y);
          msFila(pC : pT : directo : y : cA : cB);
        endif;
      enddo;
    endif;
  endfor;
end-proc;

// Tramos del redondel, respecto a su centro, en ocho lineas seguidas desde s
dcl-proc msLados;
  dcl-pi *n;
    s   int(10) value;
    y   float(8) value;
    pL  pointer value;
    pR1 pointer value;
  end-pi;
  dcl-s l  float(8) dim(8) based(pL);
  dcl-s r  float(8) dim(8) based(pR1);
  dcl-s ll float(8) dim(8);
  dcl-s rr float(8) dim(8);
  dcl-s yy float(8) dim(8);
  dcl-s a  float(8);
  dcl-s b  float(8);
  dcl-s i  int(10);
  dcl-s j  int(10);
  for j = 1 to 8;
    yy(j) = (s + j - 0.5) * INVSUB - y;
    ll(j) = -1e30;
    rr(j) = 1e30;
  endfor;
  for i = 1 to msNIz;
    a = msIzA(i);
    b = msIzB(i);
    for j = 1 to 8;
      ll(j) = %max(ll(j) : a + b * yy(j));
    endfor;
  endfor;
  for i = 1 to msNDe;
    a = msDeA(i);
    b = msDeB(i);
    for j = 1 to 8;
      rr(j) = %min(rr(j) : a + b * yy(j));
    endfor;
  endfor;
  for j = 1 to 8;
    l(j) = ll(j);
    r(j) = rr(j);
  endfor;
end-proc;

// Ordena hasta tres tramos y junta los que se tocan
dcl-proc msJunta;
  dcl-pi *n;
    n  int(10);
    pA pointer value;
    pB pointer value;
  end-pi;
  dcl-s a float(8) dim(3) based(pA);
  dcl-s b float(8) dim(3) based(pB);
  dcl-s x float(8);
  dcl-s z float(8);
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s m int(10) inz(1);
  for i = 2 to n;
    x = a(i);
    z = b(i);
    j = i;
    dow j > 1 and a(%max(j - 1 : 1)) > x;
      a(j) = a(j - 1);
      b(j) = b(j - 1);
      j -= 1;
    enddo;
    a(j) = x;
    b(j) = z;
  endfor;
  for i = 2 to n;
    if a(i) <= b(m);
      b(m) = %max(b(m) : b(i));
    else;
      m += 1;
      a(m) = a(i);
      b(m) = b(i);
    endif;
  endfor;
  n = %min(n : m);
end-proc;

// ------------------------------------------------------------------ reparto
dcl-proc msCoge;                 // siguiente trozo, o 0
  dcl-pi *n int(10);
  end-pi;
  dcl-s c int(10) inz(0);
  cierreEcha(%addr(msCierre));
  if msSig <= msTope;
    c = msSig;
    msSig += 1;
  endif;
  cierreQuita(%addr(msCierre));
  return c;
end-proc;

// Siguiente trozo que leer, o 0 si no lo hay (aun) o no hay hueco. Con msCierre echado.
dcl-proc msToma;
  dcl-pi *n int(10);
  end-pi;
  dcl-s h int(10);
  dcl-s q int(20);
  h = %rem(msLeidos + 1 : msHuecos) + 1;
  if msPara or msDesde < 0 or msEstado(h) <> 0;
    return 0;
  endif;
  if msTandas or msDesde >= msTam;
    return 0;
  endif;
  msLeidos += 1;
  msEstado(h) = 1;
  msIni(h) = msDesde;
  msFin(h) = msTam;
  msBase(h) = msBuf;
  msVe(h) = msTam;
  if msDesde + 2 * MS_TROZO < msTam;
    q = msCorte(msBuf : msDesde + MS_TROZO : msTam);
    msFin(h) = %si(q < 0 : msDesde + MS_TROZO : q);
    msDesde = q;
  else;
    msDesde = msTam;
  endif;
  return msLeidos;
end-proc;

dcl-proc msSumaMarcas;       // las del trozo que hay en ese hueco, a las que lleva esta llamada
  dcl-pi *n;
    h int(10) value;
  end-pi;
  meMaB = %min(meMaB : meMaN + msMarB(h));
  meMaN += msMarN(h);
end-proc;

// El trozo t ya esta leido: mira hasta donde encajan. Con msCierre echado.
dcl-proc msEncaja;
  dcl-pi *n;
    t int(10) value;
  end-pi;
  dcl-s h int(10);
  msEstado(%rem(t : msHuecos) + 1) = 2;
  dow not msPara and msValen < msLeidos and msValen - msPintados < msHuecos;   // mas alla, el hueco es de otro
    h = %rem(msValen + 1 : msHuecos) + 1;
    if msEstado(h) <> 2;
      leave;
    endif;
    msValen += 1;
    msHasta = msLlega(h);
    msSumaMarcas(h);
    if msDesde < 0 and msValen = msLeidos and msHasta >= msFin(h);
      msDesde = msHasta;               // no se encontro donde cortarlo
    elseif msHasta <> msFin(h);
      msPara = *on;                    // lo que haya leido de mas se tira
    endif;
  enddo;
end-proc;

// La primera vez que se usa la parte de msDejan del hilo h: todo pasa
dcl-proc msEstrena;
  dcl-pi *n;
    h int(10) value;
  end-pi;
  dcl-s pT pointer;
  dcl-s d  float(4) dim(1) based(pT);
  dcl-s t  int(20);
  if msNuevo(h);
    t = h - 1;
    pT = msDejan + t * msPix * 4;
    for t = 1 to msPix;
      d(t) = 1;
    endfor;
    msNuevo(h) = *off;
  endif;
end-proc;

// Pinta el siguiente trozo leido, si lo hay. Con msCierre echado, que se quita mientras.
dcl-proc msPintaUno;
  dcl-pi *n ind;
    h int(10) value;
  end-pi;
  dcl-s c  int(10);
  dcl-s t  int(20);
  dcl-s pT pointer;
  dcl-s y0 int(10);
  dcl-s y1 int(10);
  if msPintados >= msValen or h > msHilos;
    return *off;
  endif;
  msPintados += 1;
  msEnObra += 1;
  c = %rem(msPintados : msHuecos) + 1;
  msEstado(c) = 1;
  cierreQuita(%addr(msCierre));
  t = h - 1;
  pT = msDejan + t * msPix * 4;
  msEstrena(h);
  y0 = msY0(h);                          // aparte: los de cada hilo estan pegados, y se tocan con cada figura
  y1 = msY1(h);
  msPinta(c : pT : msFilas + t * (ancho + 16) * 4 : %si(msUne : msMarcas + t * msPix * 8 : *null) : *off : y0 : y1);
  msY0(h) = y0;
  msY1(h) = y1;
  cierreEcha(%addr(msCierre));
  msEstado(c) = 0;
  msEnObra -= 1;
  hiloAvisaTodos(%addr(msAviso));
  return *on;
end-proc;

// ------------------------------------------------------------------ tandas: leer lo que se va descomprimiendo
// Al empezar en msHasta. Con fpCierre echado, como todas menos msTanda.
dcl-proc msEstrenaTandas;
  dcl-s pT pointer;
  dcl-s t  int(20) dim(FP_CAMPOS) based(pT);
  msTanPri = 1;
  dow msTanPri < fpFrente;
    pT = pFpT + (msTanPri - 1) * FP_CAMPOS * 8;
    if fpHueco + t(7) + t(5) + t(6) > msHasta;
      leave;
    endif;
    msTanPri += 1;
  enddo;
  msTanPon = msTanPri;
  msTanLee = msTanPri;
  msTanSue = msTanPri;
  msTanFin = msHasta;
  msTanNo = *off;
  msTodo = *off;
  msTandas = *on;
  msEncola();
end-proc;

// Encola los trozos de la descompresion que ya tienen sitio. Se cortan cerca del final, que ya esta en la salida
dcl-proc msEncola;
  dcl-s pT pointer;
  dcl-s t  int(20) dim(FP_CAMPOS) based(pT);
  dcl-s z  int(20);
  dcl-s q  int(20);
  cierreEcha(%addr(msCierre));
  dow msTandas and msTanPon < fpFrente and not msTanNo;
    pT = pFpT + (msTanPon - 1) * FP_CAMPOS * 8;
    z = fpHueco + t(7) + t(5) + t(6);
    q = z;
    if t(4) <> 3;
      q = msCorte(msBuf : %max(z - MS_HOLGURA : msTanFin) : z);
    endif;
    if q < 0;
      msTanNo = *on;
      leave;
    endif;
    t(9) = msTanFin;
    t(10) = q;
    t(11) = msLeidos;
    t(12) = %div(q - msTanFin + MS_TROZO - 1 : MS_TROZO);
    msLeidos += %int(t(12));
    msTanFin = q;
    msTanPon += 1;
  enddo;
  msTodo = msTanNo or (fpFin or fpMal) and msTanPon >= fpFrente;
  cierreQuita(%addr(msCierre));
end-proc;

// Suelta los sitios de lo que ya se sabe que vale
dcl-proc msSuelta;
  dcl-s pT pointer;
  dcl-s t  int(20) dim(FP_CAMPOS) based(pT);
  dcl-s v  int(20);
  cierreEcha(%addr(msCierre));
  v = msValen;
  if msPara;
    v = -1;
  endif;
  cierreQuita(%addr(msCierre));
  dow msTanSue < msTanLee;
    pT = pFpT + (msTanSue - 1) * FP_CAMPOS * 8;
    if t(1) = FP_LEIDO and t(11) + t(12) <= v;
      t(1) = FP_HECHO;
      fpUsa(t(8)) = *off;
      t(8) = 0;
      fpAvisa();
    endif;
    if t(1) <> FP_HECHO;
      leave;
    endif;
    msTanSue += 1;
  enddo;
end-proc;

// La siguiente tanda que leer, si la hay: el trozo k de la descompresion
dcl-proc msCogeTanda;
  dcl-pi *n ind;
    k int(20);
  end-pi;
  dcl-s pT pointer;
  dcl-s t  int(20) dim(FP_CAMPOS) based(pT);
  dcl-s hay ind;
  if msTanLee >= msTanPon;
    return *off;
  endif;
  k = msTanLee;
  pT = pFpT + (k - 1) * FP_CAMPOS * 8;
  if t(1) = FP_PASANDO;
    return *off;                       // de antes de empezar: enseguida esta en la salida
  endif;
  cierreEcha(%addr(msCierre));
  hay = not msPara;
  if hay;
    msEnObra += 1;
  endif;
  cierreQuita(%addr(msCierre));
  if hay;
    msTanLee += 1;
    if t(1) = FP_PUESTO;
      t(1) = FP_LEYENDO;
    endif;
  endif;
  return hay;
end-proc;

// Lee la tanda k. Si no esta en la salida, la pasa a pL (de capL bytes), con un poco de lo de antes
dcl-proc msTanda;
  dcl-pi *n;
    h    int(10) value;
    k    int(20) value;
    pTab pointer value;
    pL   pointer;
    capL int(20);
  end-pi;
  dcl-s pT pointer;
  dcl-s t  int(20) dim(FP_CAMPOS) based(pT);
  dcl-s pB pointer;
  dcl-s n  int(20);
  dcl-s z  int(20);
  dcl-s i  int(20);
  dcl-s q  int(20);
  dcl-s j  int(10);
  dcl-s c  int(10);
  dcl-s num int(10);
  dcl-s bien ind inz(*on);
  pT = pFpT + (k - 1) * FP_CAMPOS * 8;
  n = t(5) + t(6);
  z = fpHueco + t(7) + n;
  pB = msBuf;
  if t(1) = FP_LEYENDO and t(12) > 0;
    if capL < n + 2 * MS_HOLGURA;
      libera(pL);
      capL = n + %shr(n : 2) + 2 * MS_HOLGURA;
      pL = reserva(capL);
      if pL = *null;
        capL = 0;
        bien = *off;
      endif;
    endif;
    if bien;
      copia(pL : fpSal + t(7) - 2 * MS_HOLGURA : 2 * MS_HOLGURA);
      fpPasa(k : pTab : pL + 2 * MS_HOLGURA : n);
      pB = pL + 2 * MS_HOLGURA - fpHueco - t(7);
    endif;
  endif;
  i = t(9);
  for j = 1 to %int(t(12));
    if not bien;
      leave;
    endif;
    q = t(10);
    if j < t(12);
      q = msCorte(pB : t(9) + j * MS_TROZO : z);
      q = %si(q < 0 : -1 : %min(q : t(10)));
    endif;
    // su hueco, cuando se quede libre; mientras, se pinta
    num = %int(t(11)) + j;
    c = %rem(num : msHuecos) + 1;
    cierreEcha(%addr(msCierre));
    dow not msPara and (num - msHuecos > msPintados or msEstado(c) <> 0);
      if not msPintaUno(h);
        hiloEspera(%addr(msAviso) : %addr(msCierre));
      endif;
    enddo;
    bien = not msPara;
    if bien;
      msEstado(c) = 1;
    endif;
    cierreQuita(%addr(msCierre));
    if not bien;
      leave;
    endif;
    msBase(c) = pB;
    msVe(c) = z;
    msIni(c) = i;
    msFin(c) = %si(q < 0 : i + MS_TROZO : q);
    msCuantas(c) = 0;
    msLlega(c) = i;
    msMarB(c) = 0;
    msMarN(c) = 0;
    if i < msFin(c);
      msLee(c);
    endif;
    msFin(c) = q;                      // si no se sabe donde cortar, no encaja con lo que venga
    cierreEcha(%addr(msCierre));
    msEncaja(num);
    hiloAvisaTodos(%addr(msAviso));
    cierreQuita(%addr(msCierre));
    cierreEcha(%addr(fpCierre));       // quien no tenia que hacer puede pintarlo
    fpAvisa();
    cierreQuita(%addr(fpCierre));
    i = q;
    if q < 0;
      leave;
    endif;
  endfor;
  cierreEcha(%addr(fpCierre));
  if t(1) = FP_LEYENDO;
    t(1) = FP_LEIDO;
  endif;
  cierreQuita(%addr(fpCierre));
  cierreEcha(%addr(msCierre));
  if not bien;
    msPara = *on;
  endif;
  msEnObra -= 1;
  hiloAvisaTodos(%addr(msAviso));
  cierreQuita(%addr(msCierre));
end-proc;

// Se acabaron las tandas: lo que quede detras de msHasta tiene que ir a la salida
dcl-proc msRemata;
  dcl-s pT pointer;
  dcl-s t  int(20) dim(FP_CAMPOS) based(pT);
  dcl-s k  int(20);
  for k = msTanPri to msTanLee - 1;
    pT = pFpT + (k - 1) * FP_CAMPOS * 8;
    if t(1) = FP_LEIDO;
      t(1) = FP_PUESTO;
      if t(10) <= msHasta;
        t(1) = FP_HECHO;
        fpUsa(t(8)) = *off;
        t(8) = 0;
      endif;
    endif;
  endfor;
  fpPend = %min(fpPend : msTanPri);
  msTandas = *off;
  fpAvanzaHay();
end-proc;

// Hace una cosa: pinta un trozo ya leido o lee otro. Devuelve 1; 0 si ahora no hay nada que hacer, o -1 si ya se ha
// acabado. Con espera, solo -1 o 1. h: numero del hilo.
dcl-proc msHaz;
  dcl-pi *n int(10);
    h      int(10) value;
    espera ind value;
  end-pi;
  dcl-s c  int(10);
  if h > msHilos;
    return 0;
  endif;
  cierreEcha(%addr(msCierre));
  dow *on;
    if msPintaUno(h);
      cierreQuita(%addr(msCierre));
      return 1;
    endif;
    c = msToma();
    if c > 0;
      msEnObra += 1;
      cierreQuita(%addr(msCierre));
      msLee(%rem(c : msHuecos) + 1);
      cierreEcha(%addr(msCierre));
      msEncaja(c);
      leave;
    endif;
    if msEnObra = 0 and msPintados >= msValen and (msPara or %si(msTandas : msTodo and msPintados >= msLeidos : msDesde >= msTam));
      // ni queda ni va a quedar nada que pintar
      hiloAvisaTodos(%addr(msAviso));
      cierreQuita(%addr(msCierre));
      return -1;
    elseif not espera;
      cierreQuita(%addr(msCierre));
      return 0;
    endif;
    hiloEspera(%addr(msAviso) : %addr(msCierre));
  enddo;
  msEnObra -= 1;
  hiloAvisaTodos(%addr(msAviso));
  cierreQuita(%addr(msCierre));
  return 1;
end-proc;

dcl-proc msObrero;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s h  int(10) based(arg);
  dow msHaz(h : *on) > 0;
  enddo;
  return *null;
end-proc;

// Compone sobre la capa las filas que toca este turno, con lo que dejan pasar todos los hilos
dcl-proc msComponedor;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s y  int(10);
  dcl-s h  int(10);
  dcl-s x  int(10);
  dcl-s t  int(20);
  dcl-s u  int(20);
  dcl-s pA pointer;
  dcl-s a  float(4) dim(1) based(pA);
  dcl-s pB pointer;
  dcl-s b  float(4) dim(1) based(pB);
  dcl-s pD pointer;
  dcl-s d  float(4) dim(1) based(pD);
  dcl-s pM pointer;                    // las marcas
  dcl-s m  uns(20) dim(1) based(pM);
  dcl-s pN pointer;
  dcl-s n  uns(20) dim(1) based(pN);
  dcl-s v  float(4);
  dow *on;
    y = msCoge() - 1;
    if y < 0;
      return *null;
    endif;
    t = y;
    t *= ancho;
    pA = msDejan + t * 4;
    pM = %si(msUne : msMarcas + t * 8 : *null);
    for h = 2 to msHilos;
      if y >= msY0(h) and y <= msY1(h);
        u = h - 1;
        pB = pA + u * msPix * 4;
        for x = 1 to ancho;
          v = a(x) * b(x);
          a(x) = %si(v < 1e-20 : 0 : v);
          b(x) = 1;
        endfor;
        if msUne;
          pN = pM + u * msPix * 8;
          for x = 1 to ancho;
            m(x) = %bitor(m(x) : n(x));
            n(x) = 0;
          endfor;
        endif;
      endif;
    endfor;
    if msUne;
      msCuenta(pA : pM : %si(pRecorte(nivel) = *null : *null : pRecorte(nivel) + t));
    endif;
    liVale(pCapa : y : 0 : ancho);
    pD = pCapa + t * 16;
    for x = 1 to ancho;
      v = a(x);
      a(x) = 1;
      if v < 1;
        d(4 * x - 3) = d(4 * x - 3) * v + (1 - v) * fuR;
        d(4 * x - 2) = d(4 * x - 2) * v + (1 - v) * fuG;
        d(4 * x - 1) = d(4 * x - 1) * v + (1 - v) * fuB;
        d(4 * x) = d(4 * x) * v + (1 - v);
      endif;
    endfor;
  enddo;
end-proc;

// Lanza el mismo trabajo en todos los hilos y espera. desde y hasta, los numeros que reparte msCoge.
dcl-proc msLanza;
  dcl-pi *n;
    componer ind value;          // o leer y pintar
    desde   int(10) value;
    hasta   int(10) value;
  end-pi;
  dcl-s ids int(20) dim(MAXHILOS);
  dcl-s hay int(10) inz(0);
  dcl-s trabajo pointer inz(%paddr(msObrero));
  if componer;
    trabajo = %paddr(msComponedor);
  endif;
  dcl-s i   int(10);
  msSig = desde;
  msTope = hasta;
  for i = 2 to %min(msHilos : hasta - desde + 1);
    if hiloCrear(%addr(ids(i)) : trabajo : %addr(msTurno(i))) <> 0;
      leave;
    endif;
    hay = i;
  endfor;
  if componer;
    msComponedor(%addr(msTurno(1)));
  else;
    msObrero(%addr(msTurno(1)));
  endif;
  for i = 2 to hay;
    hiloEsperar(ids(i) : *null);
  endfor;
end-proc;

// Memoria para repartir entre hilos; *off si no la hay (y se sigue con uno solo)
dcl-proc msReserva;
  dcl-pi *n ind;
  end-pi;
  dcl-s n int(20);
  dcl-s i int(20);
  n = ancho;
  n *= alto;
  if msDejan <> *null and msPix = n;
    return *on;
  endif;
  libera(msDejan);
  msDejan = *null;
  msHilos = %max(1 : %min(numHilos : MAXHILOS));
  if n * msHilos * 4 > MS_MEMO;
    msHilos = %int(%div(MS_MEMO : n * 4));
  endif;
  if msHilos < 2;
    return *off;
  endif;
  msPix = n;
  msDejan = reserva(n * msHilos * 4);
  if msDejan = *null;
    return *off;
  endif;
  for i = 1 to msHilos;
    msNuevo(i) = *on;                  // la prepara cada hilo
  endfor;
  return *on;
end-proc;

// Donde se puede cortar el contenido desde i: detras de una S o una f sueltas. -1 si no se encuentra cerca.
dcl-proc msCorte;
  dcl-pi *n int(20);
    pB  pointer value;
    i   int(20) value;
    tam int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(pB);
  dcl-s k int(20);
  for k = i to %min(i + MS_HOLGURA : tam - 2);
    if (b(k + 1) = 83 or b(k + 1) = 102) and esBlanco(b(k)) and esBlanco(b(k + 2));
      return k + 1;
    endif;
  endfor;
  return -1;
end-proc;

// Para esto hace falta la capa de la pagina, y estrenarla cuesta como pintar unos miles de cosas sueltas. Si no se ha usado aun,
// se mira antes si lo que viene es largo; si no, no se vuelve a mirar hasta que se pase.
dcl-c MS_AREA   300;           // pixeles de pagina por byte de contenido
dcl-s msNoAntes int(20);
dcl-s msNoBuf   pointer;

dcl-proc msCompensa;
  dcl-pi *n ind;
    pos int(20) value;
    tam int(20) value;
  end-pi;
  dcl-s falta int(20);
  dcl-s usado int(20) inz(0);
  dcl-s y     int(10);
  if pCapa <> liCapa;
    return *on;
  endif;
  if msNoBuf = msBuf and pos < msNoAntes;
    return *off;
  endif;
  for y = 1 to alto;
    usado += liB(y) - liA(y);
  endfor;
  falta = aEnt64(ancho) * alto - usado;
  if usado > falta;
    return *on;
  endif;
  falta = %min(%max(4096 : %div(falta : MS_AREA)) : 65536);
  if msTubo and tam - pos <= falta + MS_TROZO;
    tam = fpHueco + fpEspera(pos - fpHueco + falta + MS_TROZO + 1);
  endif;
  msTam = tam;
  msIni(1) = pos;
  msFin(1) = %min(pos + falta : tam);
  msBase(1) = msBuf;
  msVe(1) = tam;
  msLlega(1) = pos;
  if tam - pos >= falta;
    msLee(1);
  endif;
  if msLlega(1) >= msFin(1) and tam - pos >= falta;
    return *on;
  endif;
  msNoBuf = msBuf;
  msNoAntes = %si(tam - pos < falta : tam : msLlega(1));
  return *off;
end-proc;

// Pinta en masa desde pos todo lo que se pueda y deja pos detras. trazo: lo ultimo que se pinto fue un trazo.
dcl-proc masa;
  dcl-pi *n;
    pBuf  pointer value;
    tam   int(20) value;
    pos   int(20);
    trazo ind value;
  end-pi;
  dcl-s base  int(10) inz(G_RELL);
  dcl-s otra  int(10) inz(G_TRAZ);
  dcl-s vale  ind;
  dcl-s i     int(10);
  dcl-s y0    int(10) inz(alto);       // con msUne, filas pintadas y sin componer
  dcl-s y1    int(10) inz(-1);
  dcl-s figs  int(20) inz(0);
  dcl-s paso  int(20) inz(4096);
  dcl-s sigue1 ind inz(*on);
  dcl-s q     int(20);
  if trazo;
    base = G_TRAZ;
    otra = G_RELL;
  endif;
  if not msVale(base);
    return;
  endif;
  // la otra clase de pintura, solo si es del mismo color: entonces el orden da igual
  vale = msVale(otra) and g(base + 1) = g(otra + 1) and g(base + 2) = g(otra + 2) and g(base + 3) = g(otra + 3)
         and g(base + C_ALFA) = g(otra + C_ALFA);
  msTrazos = trazo or vale;
  msRellenos = not trazo or vale;
  if msTrazos;
    msTrazos = g(G_NGUION) = 0 and msRedondel();
  endif;
  if not msTrazos and not msRellenos;
    return;
  endif;
  if msFigs = *null;
    q = MS_TROZOS;
    msFigs = reserva(q * MS_FIGS);
    msPuntos = reserva(q * MS_PUNTOS * 16);
    if msFigs = *null or msPuntos = *null;
      falla('no hay memoria para pintar en masa');
      return;
    endif;
  endif;
  if not msListo;
    msListo = *on;
    cierreInicia(%addr(msCierre) : *null);
    avisoInicia(%addr(msAviso) : *null);
    msP10(1) = 1;
    for i = 2 to 20;
      msP10(i) = msP10(i - 1) * 10;
    endfor;
    for i = 1 to MAXHILOS;
      msTurno(i) = i;
    endfor;
  endif;
  msBuf = pBuf;
  msTubo = fpVivo and pBuf = fpTodo;
  if not msCompensa(pos : tam);
    return;
  endif;
  if pRecorte(nivel) <> *null;
    if czCaja(nivel * 8 - 7) = 0;      // con los de caja, como las que se pintan una a una
      apPide(1);
    endif;
  endif;
  czEntera();
  franjasVuelca();                 // lo guardado va debajo
  colaVuelca();
  fuR = g(base + 1);
  fuG = g(base + 2);
  fuB = g(base + 3);
  fuAlfa = g(base + C_ALFA);

  liCaja();
  dow sigue1 and (pos < tam or msTubo);
    if msTubo and tam - pos <= 3 * MS_TROZO;
      tam = fpHueco + fpEspera(pos - fpHueco + 3 * MS_TROZO + 1);
      if pos >= tam;
        leave;
      endif;
    endif;
    msTam = tam;
    if paso > MS_TROZO and tam - pos > 2 * MS_TROZO and msReserva();
      msReparte(pos : y0 : y1);
      msUne = *off;
      return;
    endif;
    msIni(1) = pos;
    msFin(1) = %min(pos + %min(paso : MS_TROZO) : tam);
    msBase(1) = msBuf;
    msVe(1) = tam;
    msLee(1);
    sigue1 = msLlega(1) >= msFin(1);
    if paso = 4096 and sigue1 and msFin(1) - pos >= paso and fuAlfa = 1 and pSuave(nivel) = *null and msGasto < MS_GASTO * aEnt64(ancho) * alto;
      if msTupido(1);
        msUne = msReserva() and msPreparaMarcas();
      endif;
    endif;
    pos = msLlega(1);
    msSumaMarcas(1);
    if msUne;
      msEstrena(1);
      msPinta(1 : msDejan : pCob : msMarcas : *off : y0 : y1);
      figs += msCuantas(1);
    else;
      msPinta(1 : pCapa : pCob : *null : *on : i : i);
    endif;
    paso = %min(paso * 4 : 4 * MS_TROZO);
  enddo;
  if msUne;
    msGasto += %max(0 : aEnt64(y1 - y0 + 1) * ancho - 200 * figs);
    for i = 1 to MAXHILOS;
      msY0(i) = alto;
      msY1(i) = -1;
    endfor;
    msCompone(y0 : y1);
    msUne = *off;
  endif;
end-proc;

// Compone las filas [y0, y1]
dcl-proc msCompone;
  dcl-pi *n;
    y0 int(10) value;
    y1 int(10) value;
  end-pi;
  if y1 < y0;
    return;
  endif;
  msEstrena(1);                        // sobre esta se juntan las demas
  if y1 - y0 >= 64;
    msLanza(*on : y0 + 1 : y1 + 1);
    return;
  endif;
  msSig = y0 + 1;
  msTope = y1 + 1;
  msComponedor(%addr(msTurno(1)));
end-proc;

// Lo mismo entre todos los hilos, desde pos. Con msUne, las filas [y0, y1] ya tienen algo pintado y sin componer
dcl-proc msReparte;
  dcl-pi *n;
    pos int(20);
    y0  int(10) value;
    y1  int(10) value;
  end-pi;
  dcl-s i  int(10);
  dcl-s hecho ind;
  for i = 1 to MAXHILOS;
    msY0(i) = alto;
    msY1(i) = -1;
  endfor;
  msFilas = reservaCeros(msHilos : (ancho + 16) * 4);
  if msFilas = *null;
    msCompone(y0 : y1);
    return;                            // sigue el interprete general
  endif;
  msY0(1) = y0;
  msY1(1) = y1;
  cierreEcha(%addr(msCierre));         // algun hilo puede estar mirando si aun queda algo de la vez anterior
  msHuecos = %min(4 * msHilos : MS_TROZOS);
  for i = 1 to msHuecos;
    msEstado(i) = 0;
  endfor;
  msLeidos = 0;
  msValen = 0;
  msPintados = 0;
  msDesde = pos;
  msHasta = pos;
  msPara = *off;
  msEnObra = 0;
  msTandas = msTubo;                   // que nadie lea por su cuenta
  msTodo = *off;
  cierreQuita(%addr(msCierre));
  hecho = *off;
  if msTubo;
    hecho = fpPintaMasa();
  endif;
  if not hecho;
    if msTubo;                         // ya habia salido todo
      msTam = fpHueco + fpAsoma(hecho);
      cierreEcha(%addr(msCierre));
      msTandas = *off;
      cierreQuita(%addr(msCierre));
    endif;
    msLanza(*off : 1 : msHilos);
  endif;
  libera(msFilas);
  pos = msHasta;
  y0 = alto;
  y1 = -1;
  for i = 1 to msHilos;
    y0 = %min(y0 : msY0(i));
    y1 = %max(y1 : msY1(i));
  endfor;
  msCompone(y0 : y1);
end-proc;
