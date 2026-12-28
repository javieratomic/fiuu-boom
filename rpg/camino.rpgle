**FREE
// Fiuu-Boom: caminos de muchisimos puntos, leidos y pasados a aristas entre todos los hilos.
// caLee: lo que falta de un camino que ya va por miles de puntos se parte en trozos, y cada hilo lee el suyo con
// los operadores de construir caminos, numeros y blancos, y nada mas: al llegar a otra cosa se para. Cada trozo
// empieza detras de un «x y l» o un «x y m», que dicen donde esta el lapiz; lo unico que puede no saber es donde
// empezo el subcamino, y eso se rellena al juntarlos. Valen los trozos seguidos hasta el primero que se para, y
// por ahi sigue el interprete normal, asi que el camino sale igual que leido de corrido.

dcl-c CA_MIN   8192;             // puntos que ha de llevar el camino
dcl-c CA_TROZO 65536;            // bytes de cada trozo, como poco
dcl-c CA_MAXT  64;               // trozos
dcl-c CA_TANDA 67108864;         // y bytes de todos, como mucho: los puntos estan un momento dos veces
dcl-c CA_PUNTOS 32768;           // puntos de cada trozo, al sacar las aristas
dcl-c CA_CERCA 4096;             // hasta donde se busca el principio de un trozo
dcl-c CA_NUM   -2;               // caPieza: un numero
dcl-c CA_INI   64;               // en la marca de un punto: es el principio del subcamino, que no se sabe

dcl-s caBuf   pointer;
dcl-s caIni   int(20) dim(65);   // cada trozo: donde empieza, y donde se ha parado
dcl-s caFin   int(20) dim(65);
dcl-s caBien  ind dim(65);       // ha llegado al final
dcl-s caPt    pointer dim(65);   // puntos: x, y y marca, en float(8)
dcl-s caGas   int(20) dim(65);   // de ellos, los de curvas de muchos trozos
dcl-s caPoco  int(10);           // trozos de una curva, si entre todas pasan de caGasto en el trozo
dcl-s caGasto int(20);
dcl-s caN     int(20) dim(65);
dcl-s caPri   int(20) dim(65);   // donde van sus puntos en el camino
dcl-s caX     float(8) dim(65);  // el lapiz al empezar
dcl-s caY     float(8) dim(65);
dcl-s caIx    float(8) dim(65);  // el principio del subcamino al empezar y, luego, al acabar
dcl-s caIy    float(8) dim(65);
dcl-s caSabe  ind dim(65);       // si se sabe
dcl-s caCerr  ind dim(65);       // el ultimo punto cerraba
dcl-s caPot   float(8) dim(16);
dcl-s caTipo  uns(3) dim(256);   // 1 blanco, 2 delimitador, 3 cifra

dcl-proc caPrepara;
  dcl-s i int(10);
  if caPot(1) = 1;
    return;
  endif;
  for i = 0 to 255;
    caTipo(i + 1) = %si(esBlanco(i) : 1 : %si(esDelim(i) : 2 : %si(i >= 48 and i <= 57 : 3 : 0)));
  endfor;
  caPot(1) = 1;
  for i = 2 to 16;
    caPot(i) = caPot(i - 1) * 10;
  endfor;
end-proc;

// Sitio para empezar el trozo k, de pos en adelante: detras de un «x y l» o un «x y m» que siga a otro operador
dcl-proc caEmpieza;
  dcl-pi *n ind;
    k   int(10) value;
    pos int(20) value;
    tam int(20) value;
  end-pi;
  dcl-s b  uns(3) dim(1) based(caBuf);
  dcl-s t  int(10);
  dcl-s n  int(10) inz(-1000000);  // numeros desde el ultimo operador
  dcl-s x  float(8) inz(0);
  dcl-s y  float(8) inz(0);
  tam = %min(tam : pos + CA_CERCA);
  dow pos < tam and caTipo(b(pos + 1) + 1) <> 1;
    pos += 1;
  enddo;
  dow *on;
    t = pieza(caBuf : tam : pos);
    if t = T_NUMERO;
      x = y;
      y = tkNum;
      n += 1;
    elseif t = T_PALABRA and pos < tam;
      if n >= 2 and tkFin - tkIni = 1 and (b(tkIni + 1) = 108 or b(tkIni + 1) = 109);
        caIni(k) = pos;
        caX(k) = x;
        caY(k) = y;
        caIx(k) = x;
        caIy(k) = y;
        caSabe(k) = b(tkIni + 1) = 109;
        caCerr(k) = *off;
        return *on;
      endif;
      n = 0;
    else;
      return *off;
    endif;
  enddo;
  return *off;
end-proc;

dcl-proc caPunto;                // devuelve cuantos hay ya
  dcl-pi *n int(20);
    p pointer value;
    n int(20) value;
    x float(8) value;
    y float(8) value;
    m int(10) value;
  end-pi;
  dcl-s c float(8) dim(1) based(p);
  c(n * 3 + 1) = x;
  c(n * 3 + 2) = y;
  c(n * 3 + 3) = m;
  return n + 1;
end-proc;

// La pieza que hay en i, que queda detras: 0 si se acaba en z; CA_NUM, un numero (en val, igual que lo lee
// pieza()); si es > 0, un operador de hasta 7 letras, empaquetado como en contenido(); y -1, cualquier otra cosa,
// o un numero raro
dcl-proc caPieza;
  dcl-pi *n int(20);
    i   int(20);
    z   int(20) value;
    val float(8);
  end-pi;
  dcl-s b   uns(3) dim(1) based(caBuf);
  dcl-s p   int(20);
  dcl-s j   int(20);
  dcl-s v   int(20) inz(0);
  dcl-s c   int(10) inz(0);
  dcl-s ci  int(20);
  dcl-s neg ind;
  p = i;
  dow p < z;
    c = b(p + 1);
    if caTipo(c + 1) <> 1;
      leave;
    endif;
    p += 1;
  enddo;
  i = p;
  if p >= z;
    return 0;
  endif;
  if caTipo(c + 1) = 3 or c = 45 or c = 46 or c = 43;
    neg = c = 45;
    if c = 45 or c = 43;
      p += 1;
    endif;
    j = p;
    dow p < z;
      c = b(p + 1);
      if caTipo(c + 1) <> 3;
        leave;
      endif;
      v = v * 10 + c - 48;
      p += 1;
    enddo;
    ci = p - j;
    j = p;
    if p < z and c = 46;
      p += 1;
      j = p;
      dow p < z;
        c = b(p + 1);
        if caTipo(c + 1) <> 3;
          leave;
        endif;
        v = v * 10 + c - 48;
        p += 1;
      enddo;
      ci += p - j;
    endif;
    // con mas de 15 cifras, o pegado a otra cosa, que lo lea el otro
    if ci = 0 or ci > 15 or p >= z or caTipo(c + 1) <> 1;
      return -1;
    endif;
    val = v / caPot(%int(p - j) + 1);
    if neg;
      val = -val;
    endif;
    i = p;
    return CA_NUM;
  endif;
  j = p;
  dow p < z;
    c = b(p + 1);
    if caTipo(c + 1) = 1 or caTipo(c + 1) = 2;
      leave;
    endif;
    v = v * 256 + c;
    p += 1;
  enddo;
  if p = j or p - j > 7;
    return -1;
  endif;
  i = p;
  return v;
end-proc;

// Un hilo: lee trozos
dcl-proc caHilo;
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  dcl-s num  float(8) dim(40);
  dcl-s cu   float(8) dim(804);
  dcl-s nNum int(10);
  dcl-s k    int(10);
  dcl-s i    int(20);
  dcl-s j    int(20);
  dcl-s z    int(20);
  dcl-s n    int(20);
  dcl-s cap  int(20);
  dcl-s p    pointer;
  dcl-s q    pointer;
  dcl-s c    int(10);
  dcl-s op   int(20);
  dcl-s x    float(8);
  dcl-s y    float(8);
  dcl-s x1   float(8);
  dcl-s y1   float(8);
  dcl-s ix   float(8);
  dcl-s iy   float(8);
  dcl-s mi   int(10);            // CA_INI si no se sabe donde empezo el subcamino
  dcl-s cerr ind;
  dcl-s fin  int(20);            // hasta donde vale lo leido, y sus puntos
  dcl-s hay  int(20);
  dcl-s gasta int(20);           // puntos de curvas de muchos trozos
  dcl-s tope int(20);            // puntos que se admiten: de sobra, salvo que sea todo curvas de cientos cada una
  dow *on;
    k = %int(otraTarea()) + 1;
    if k < 1;
      leave;
    endif;
    i = caIni(k);
    z = caIni(k + 1);
    tope = %min(%div(MAXCAMINO : reTope) : %max(%div(MAXCAMINO : 4 * reTope) : %div(z - i : 2)));
    caFin(k) = i;
    caBien(k) = *off;
    caN(k) = 0;
    caGas(k) = 0;
    n = 0;
    fin = i;
    hay = 0;
    cap = %div(z - i : 24) + 1024;
    p = reserva(cap * 24);
    caPt(k) = p;
    if p = *null;
      iter;
    endif;
    x = caX(k);
    y = caY(k);
    ix = caIx(k);
    iy = caIy(k);
    mi = %si(caSabe(k) : 0 : CA_INI);
    cerr = caCerr(k);
    nNum = 0;
    gasta = 0;
    dow *on;
      op = caPieza(i : z : x1);
      if op = CA_NUM and nNum < 40;
        nNum += 1;
        num(nNum) = x1;
        iter;
      elseif op <= 0;
        caBien(k) = op = 0 and nNum = 0;
        leave;
      endif;
      if n + 410 > cap;
        if n > tope;             // que siga el interprete normal, que sabe cuando parar
          leave;
        endif;
        cap = cap * 2 + 410;
        q = amplia(p : cap * 24);
        if q = *null;
          leave;
        endif;
        p = q;
        caPt(k) = p;
      endif;
      if op = c_m and nNum >= 2;                              // m
        x = num(nNum - 1);
        y = num(nNum);
        ix = x;
        iy = y;
        mi = 0;
        n = caPunto(p : n : x : y : 1);
        cerr = *off;
      elseif (op = c_l and nNum >= 2) or (op = c_c and nNum >= 6) or ((op = c_v or op = c_y) and nNum >= 4);
        if cerr;                                              // l c v y
          if mi <> 0 and op <> c_l;
            leave;                                            // la curva saldria de no se sabe donde
          endif;
          n = caPunto(p : n : ix : iy : 1 + mi);
          x = ix;
          y = iy;
          cerr = *off;
        endif;
        if op = c_l;
          x = num(nNum - 1);
          y = num(nNum);
          n = caPunto(p : n : x : y : 2);
        else;
          x1 = num(nNum - 3);
          y1 = num(nNum - 2);
          c = %si(gasta > caGasto : caPoco : CU_TOPE);
          if op = c_c;
            c = curvaPuntos(x : y : num(nNum - 5) : num(nNum - 4) : x1 : y1 : num(nNum - 1) : num(nNum) : %addr(cu) : c);
          elseif op = c_v;
            c = curvaPuntos(x : y : x : y : x1 : y1 : num(nNum - 1) : num(nNum) : %addr(cu) : c);
          else;
            c = curvaPuntos(x : y : x1 : y1 : num(nNum - 1) : num(nNum) : num(nNum - 1) : num(nNum) : %addr(cu) : c);
          endif;
          gasta += %si(c > CU_POCOS : c : 0);
          for j = 1 to c;
            n = caPunto(p : n : cu(j * 2 - 1) : cu(j * 2) : 2);
          endfor;
          x = num(nNum - 1);
          y = num(nNum);
        endif;
      elseif op = c_h;                                        // h
        if not cerr;
          n = caPunto(p : n : ix : iy : 3 + mi);
          x = ix;
          y = iy;
          cerr = *on;
        endif;
      elseif op = c_re and nNum >= 4;                          // re
        x = num(nNum - 3);
        y = num(nNum - 2);
        n = caPunto(p : n : x : y : 1);
        n = caPunto(p : n : x + num(nNum - 1) : y : 2);
        n = caPunto(p : n : x + num(nNum - 1) : y + num(nNum) : 2);
        n = caPunto(p : n : x : y + num(nNum) : 2);
        n = caPunto(p : n : x : y : 3);
        ix = x;
        iy = y;
        mi = 0;
        cerr = *on;
      else;
        leave;
      endif;
      nNum = 0;
      fin = i;
      hay = n;
    enddo;
    caFin(k) = fin;              // al final: varios hilos escribiendo aqui a la vez se estorban
    caN(k) = hay;
    caGas(k) = gasta;
    caIx(k) = ix;
    caIy(k) = iy;
    caSabe(k) = mi = 0;
  enddo;
  return *null;
end-proc;

// Un hilo: lleva los puntos de cada trozo a su sitio. caX y caY dicen ahora donde empezo el subcamino.
dcl-proc caJunta;
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  dcl-s k  int(10);
  dcl-s i  int(20);
  dcl-s o  int(20);
  dcl-s m  int(10);
  dcl-s p  pointer;
  dcl-s c  float(8) dim(1) based(p);
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  dcl-s cm uns(3) dim(1) based(pCm);
  dow *on;
    k = %int(otraTarea()) + 1;
    if k < 1;
      leave;
    endif;
    p = caPt(k);
    o = caPri(k);
    for i = 0 to caN(k) - 1;
      m = %int(c(i * 3 + 3));
      cx(o + i + 1) = %si(m >= CA_INI : caX(k) : c(i * 3 + 1));
      cy(o + i + 1) = %si(m >= CA_INI : caY(k) : c(i * 3 + 2));
      cm(o + i + 1) = %bitand(m : 3);
    endfor;
    libera(p);
    caPt(k) = *null;
  enddo;
  return *null;
end-proc;

// Lee entre todos los hilos lo que sigue del camino; pos queda detras de lo leido. Devuelve con cuantos puntos
// merece la pena volver a llamar.
dcl-proc caLee;
  dcl-pi *n int(20);
    pBuf pointer value;
    tam  int(20) value;
    pos  int(20);
  end-pi;
  dcl-s cm uns(3) dim(1) based(pCm);
  dcl-s a  pointer;
  dcl-s b  pointer;
  dcl-s c  pointer;
  dcl-s n  int(20);
  dcl-s k  int(10);
  dcl-s nT int(10) inz(1);       // trozos, y cuantos valen
  dcl-s nV int(10);
  dcl-s todo ind;
  // unas cuatro veces lo ya leido, por si el camino se acaba enseguida
  n = %min(%min(tam - pos : nCam * 96) : CA_TANDA);
  if n < 4 * CA_TROZO or numHilos < 2 or nCam = 0 or reAndando;
    return %max(nCam : CA_MIN) * 2;
  endif;
  caPrepara();
  caBuf = pBuf;
  tam = pos + n;
  n = %div(n : %min(CA_MAXT : %div(n : CA_TROZO))) + 1;
  caIni(1) = pos;
  caX(1) = camX;
  caY(1) = camY;
  caIx(1) = iniX;
  caIy(1) = iniY;
  caSabe(1) = *on;
  caCerr(1) = cm(nCam) = 3;
  for k = 1 to CA_MAXT;
    if pos + k * n >= tam;
      leave;
    endif;
    if caEmpieza(nT + 1 : pos + k * n : tam);
      if caIni(nT + 1) > caIni(nT);
        nT += 1;
      endif;
    endif;
  endfor;
  nT -= 1;                       // lo que va detras del ultimo principio, para la proxima vez
  if nT < 2;
    return nCam * 2;
  endif;
  // las curvas, enteras, hasta que las de muchos trozos sumen demasiado: entonces, que en lo que se va a leer no salgan muchos mas
  // de veinte millones de puntos
  caPoco = %int(%max(%min(400000000.0 / (tam - pos) : CU_TOPE) : CU_POCOS));
  caGasto = %si(cuGasta > CU_MUCHOS : 0 : %div(CU_MUCHOS : nT));
  reparte(%paddr(caHilo) : nT);
  if reSig < reTope;
    caHilo(*null);
  endif;
  n = nCam;
  nV = 0;
  todo = *on;
  dow nV < nT and todo;
    nV += 1;
    caPri(nV) = n;
    n += caN(nV);
    cuGasta += caGas(nV);
    todo = caBien(nV);
    caX(nV) = iniX;              // donde empezo el subcamino con el que se encuentra el trozo
    caY(nV) = iniY;
    if caSabe(nV);
      iniX = caIx(nV);
      iniY = caIy(nV);
    endif;
  enddo;
  for k = nV + 1 to nT;
    libera(caPt(k));
    caPt(k) = *null;
  endfor;
  if n > MAXCAMINO;
    falla('~camino con demasiados puntos');
    for k = 1 to nV;
      libera(caPt(k));
      caPt(k) = *null;
    endfor;
    nCam = 0;                    // se tira, como en punto()
    capCam = 0;
    cuTope = 0;
    return CA_MIN;
  endif;
  if n > capCam;
    capCam = %min(n + %div(n : 2) : MAXCAMINO);
    a = amplia(pCx : capCam * 8);
    pCx = %si(a = *null : pCx : a);
    b = amplia(pCy : capCam * 8);
    pCy = %si(b = *null : pCy : b);
    c = amplia(pCm : capCam);
    pCm = %si(c = *null : pCm : c);
    if a = *null or b = *null or c = *null;
      falla('no hay memoria para el camino');
      capCam = 0;
      nCam = 0;
      for k = 1 to nV;
        libera(caPt(k));
      endfor;
      return CA_MIN;
    endif;
  endif;
  reparte(%paddr(caJunta) : nV);
  if reSig < reTope;
    caJunta(*null);
  endif;
  pos = caFin(nV);
  caLapiz(n);
  return %si(todo : nCam : nCam * 4);
end-proc;

dcl-proc caLapiz;                // el camino tiene n puntos: el lapiz, en el ultimo
  dcl-pi *n;
    n int(20) value;
  end-pi;
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  nCam = n;
  camX = cx(n);
  camY = cy(n);
end-proc;

// ------------------------------------------------------------------ aristas
// Lo que saca cada trozo de CA_PUNTOS puntos: donde empieza el subcamino con el que se encuentra, sus aristas,
// los limites de todo y los del subcamino que lleva a medias al empezar y al acabar, y si hay alguna raya fina
dcl-s pCaT    pointer;           // 16 numeros por trozo, en float(8)
dcl-s caRaya  ind;

dcl-proc caSaca;
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  dcl-s cx  float(8) dim(1) based(pCx);
  dcl-s cy  float(8) dim(1) based(pCy);
  dcl-s cm  uns(3) dim(1) based(pCm);
  dcl-s a   float(8) dim(1) based(pAri);
  dcl-s t   float(8) dim(1) based(pCaT);
  dcl-s k   int(20);
  dcl-s i   int(20);
  dcl-s i1  int(20);
  dcl-s n   int(20);
  dcl-s x   float(8);            // este punto, el anterior, el primero del subcamino y al que va la arista
  dcl-s y   float(8);
  dcl-s xa  float(8);
  dcl-s ya  float(8);
  dcl-s xi  float(8);
  dcl-s yi  float(8);
  dcl-s x1  float(8);
  dcl-s y1  float(8);
  dcl-s lx0 float(8);            // limites de todo, y del subcamino
  dcl-s ly0 float(8);
  dcl-s lx1 float(8);
  dcl-s ly1 float(8);
  dcl-s sx0 float(8);
  dcl-s sy0 float(8);
  dcl-s sx1 float(8);
  dcl-s sy1 float(8);
  dcl-s corta ind;               // ha empezado algun subcamino
  dow *on;
    k = otraTarea();
    if k < 0;
      leave;
    endif;
    i = k * CA_PUNTOS + 1;       // el punto i saca su arista a la posicion i - 1, o antes
    i1 = %min(i + CA_PUNTOS - 1 : nCam + 1);
    n = i - 1;
    xa = caPixel(cx(%max(i - 1 : 1)) : cy(%max(i - 1 : 1)) : 1);
    ya = caPixel(cx(%max(i - 1 : 1)) : cy(%max(i - 1 : 1)) : 2);
    xi = caPixel(cx(%int(t(k * 16 + 1))) : cy(%int(t(k * 16 + 1))) : 1);
    yi = caPixel(cx(%int(t(k * 16 + 1))) : cy(%int(t(k * 16 + 1))) : 2);
    lx0 = 1e30;
    ly0 = 1e30;
    lx1 = -1e30;
    ly1 = -1e30;
    sx0 = 1e30;
    sy0 = 1e30;
    sx1 = -1e30;
    sy1 = -1e30;
    corta = *off;
    for i = i to i1;
      if i > nCam;               // tras el ultimo, solo cerrar
        x = xi;
        y = yi;
        x1 = xi;
        y1 = yi;
      else;
        x = caPixel(cx(i) : cy(i) : 1);
        y = caPixel(cx(i) : cy(i) : 2);
        x1 = x;
        y1 = y;
        if cm(i) = 1;
          x1 = xi;
          y1 = yi;
        endif;
      endif;
      if i > 1 and ya <> y1;
        a(n * 5 + 1) = %si(ya < y1 : xa : x1);
        a(n * 5 + 2) = %min(ya : y1);
        a(n * 5 + 3) = %si(ya < y1 : x1 : xa);
        a(n * 5 + 4) = %max(ya : y1);
        a(n * 5 + 5) = %si(ya < y1 : 1 : -1);
        n += 1;
      endif;
      if i <= nCam;
        if cm(i) = 1;
          if not corta;
            t(k * 16 + 3) = sx0;
            t(k * 16 + 4) = sy0;
            t(k * 16 + 5) = sx1;
            t(k * 16 + 6) = sy1;
            corta = *on;
          elseif esRaya(sx0 : sy0 : sx1 : sy1);
            caRaya = *on;
          endif;
          xi = x;
          yi = y;
          lx0 = %min(lx0 : sx0);
          ly0 = %min(ly0 : sy0);
          lx1 = %max(lx1 : sx1);
          ly1 = %max(ly1 : sy1);
          sx0 = 1e30;
          sy0 = 1e30;
          sx1 = -1e30;
          sy1 = -1e30;
        endif;
        sx0 = %min(sx0 : x);
        sy0 = %min(sy0 : y);
        sx1 = %max(sx1 : x);
        sy1 = %max(sy1 : y);
      endif;
      xa = x;
      ya = y;
    endfor;
    t(k * 16 + 2) = n - k * CA_PUNTOS;
    t(k * 16 + 7) = sx0;
    t(k * 16 + 8) = sy0;
    t(k * 16 + 9) = sx1;
    t(k * 16 + 10) = sy1;
    t(k * 16 + 11) = %min(lx0 : sx0);
    t(k * 16 + 12) = %min(ly0 : sy0);
    t(k * 16 + 13) = %max(lx1 : sx1);
    t(k * 16 + 14) = %max(ly1 : sy1);
    t(k * 16 + 15) = %si(corta : 1 : 0);
  enddo;
  return *null;
end-proc;

dcl-proc caPixel;                // la x (1) o la y (2) de un punto, en pixeles, como en arista()
  dcl-pi *n float(8);
    x float(8) value;
    y float(8) value;
    k int(10) value;
  end-pi;
  return entre(x * g(k) + y * g(k + 2) + g(k + 4) : -1e9 : 1e9);
end-proc;

// Las aristas del camino para rellenarlo, entre todos los hilos. *off si no compensa.
dcl-proc caAristas;
  dcl-pi *n ind;
  end-pi;
  dcl-s cm  uns(3) dim(1) based(pCm);
  dcl-s t   float(8) dim(1) based(pCaT);
  dcl-s p   pointer;
  dcl-s nT  int(20);
  dcl-s k   int(20);
  dcl-s i   int(20);
  dcl-s j   int(20);
  dcl-s ini int(20) inz(1);
  dcl-s u   int(20);             // ultimo trozo que aun tiene aristas
  dcl-s x0  float(8) inz(1e30);
  dcl-s y0  float(8) inz(1e30);
  dcl-s x1  float(8) inz(-1e30);
  dcl-s y1  float(8) inz(-1e30);
  if nCam < 2 * CA_PUNTOS or numHilos < 2 or nCam > AR_MUCHAS;     // con tantos, aristasRelleno solo guarda las que se ven
    return *off;
  endif;
  nT = %div(nCam + CA_PUNTOS : CA_PUNTOS);     // el punto nCam + 1 es el cierre
  if nCam + 1 > capAri;
    p = reserva((nCam + 1) * 40);
    if p = *null;
      return *off;
    endif;
    libera(pAri);
    pAri = p;
    capAri = nCam + 1;
  endif;
  pCaT = reserva(nT * 128);
  if pCaT = *null;
    return *off;
  endif;
  for k = 0 to nT - 1;
    t(k * 16 + 1) = ini;
    for i = k * CA_PUNTOS + 1 to %min((k + 1) * CA_PUNTOS : nCam);
      ini = %si(cm(i) = 1 : i : ini);
    endfor;
  endfor;
  caRaya = *off;
  reparte(%paddr(caSaca) : nT);
  if reSig < reTope;
    caSaca(*null);
  endif;
  // los huecos que dejan las horizontales, con las ultimas
  ariEmpieza();
  u = nT - 1;
  for k = 0 to nT - 1;
    dow k < u and t(k * 16 + 2) < CA_PUNTOS;
      if t(u * 16 + 2) = 0;
        u -= 1;
        iter;
      endif;
      j = CA_PUNTOS - t(k * 16 + 2);
      j = %min(j : t(u * 16 + 2));
      i = k * CA_PUNTOS + t(k * 16 + 2);
      t(u * 16 + 2) = t(u * 16 + 2) - j;
      copia(pAri + i * 40 : pAri + (u * CA_PUNTOS + %int(t(u * 16 + 2))) * 40 : j * 40);
      t(k * 16 + 2) = t(k * 16 + 2) + j;
    enddo;
    nAri += t(k * 16 + 2);
    ariX0 = %min(ariX0 : t(k * 16 + 11));
    ariY0 = %min(ariY0 : t(k * 16 + 12));
    ariX1 = %max(ariX1 : t(k * 16 + 13));
    ariY1 = %max(ariY1 : t(k * 16 + 14));
    // los subcaminos que pasan de un trozo a otro
    if t(k * 16 + 15) = 1;
      caRaya = caRaya or esRaya(%min(x0 : t(k * 16 + 3)) : %min(y0 : t(k * 16 + 4)) :
                                %max(x1 : t(k * 16 + 5)) : %max(y1 : t(k * 16 + 6)));
      x0 = 1e30;
      y0 = 1e30;
      x1 = -1e30;
      y1 = -1e30;
    endif;
    x0 = %min(x0 : t(k * 16 + 7));
    y0 = %min(y0 : t(k * 16 + 8));
    x1 = %max(x1 : t(k * 16 + 9));
    y1 = %max(y1 : t(k * 16 + 10));
  endfor;
  ariRaya = caRaya or esRaya(x0 : y0 : x1 : y1);
  libera(pCaT);
  pCaT = *null;
  return *on;
end-proc;
