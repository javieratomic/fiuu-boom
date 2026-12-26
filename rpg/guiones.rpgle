**FREE
// Fiuu-Boom: guiones mas finos que el muestreo y guiones fuera de la pagina.

// ------------------------------------------------------------------ patrones largos
// Hasta 16 numeros van en el estado. Los mas largos, aqui, y en el estado solo el sitio: un «q» no los copia. Dos
// iguales comparten sitio, asi que comparar dos estados sigue valiendo. Entre paginas se sueltan si ya son muchos.
dcl-c GU_CORTO 16;
dcl-c GU_CASAS 4096;
dcl-c GU_TODOS 33554432;               // numeros guardados en una pagina, como mucho: 256 MB
dcl-c GU_QUEDAN 1048576;               // y los que pueden quedar para la siguiente
dcl-s pGu    pointer;                  // de cada uno: suma, sus numeros, y lo que suman los de delante de cada numero
dcl-s nGu    int(20);
dcl-s capGu  int(20);
dcl-s guDe   int(20) dim(GU_CASAS);    // por la huella: su sitio, mas uno, y cuantos numeros son
dcl-s guNum  int(20) dim(GU_CASAS);
dcl-c GU_GS   256;
dcl-s guGsPos int(20) dim(GU_GS);      // los ultimos largos de un estado grafico: su lista (mas 1), su sitio y cuantos son
dcl-s guGsDe  int(20) dim(GU_GS);
dcl-s guGsN   int(10) dim(GU_GS);

dcl-proc vaciaGuiones;                 // entre paginas
  dcl-s i int(10);
  dcl-s p pointer;
  dcl-s e float(8) dim(NE) based(p);
  if nGu <= GU_QUEDAN;
    return;
  endif;
  libera(pGu);
  pGu = *null;
  nGu = 0;
  capGu = 0;
  for i = 1 to GU_CASAS;
    guDe(i) = 0;
  endfor;
  for i = 1 to GU_GS;
    guGsPos(i) = 0;
  endfor;
  for i = 1 to RF_MAX;                 // los formularios guardados (cola.rpgle) llevan el sitio en su estado
    p = rfDatos(i);
    if p <> *null;
      if e(G_NGUION) > GU_CORTO;
        e(1) = 1e300;                  // ya no se parece a ninguno
      endif;
    endif;
  endfor;
end-proc;

dcl-proc guionDe;                      // el numero k del patron puesto
  dcl-pi *n float(8);
    k int(10) value;
  end-pi;
  dcl-s p float(8) dim(1) based(pGu);
  if g(G_NGUION) > GU_CORTO;
    return p(%int(g(G_GUION + 1)) + k + 1);
  endif;
  return g(G_GUION + k);
end-proc;

dcl-proc guionSuma;
  dcl-pi *n float(8);
  end-pi;
  dcl-s p float(8) dim(1) based(pGu);
  dcl-s i int(10);
  dcl-s t float(8) inz(0);
  if g(G_NGUION) > GU_CORTO;
    return p(%int(g(G_GUION + 1)) + 1);
  endif;
  for i = 1 to %int(g(G_NGUION));
    t += g(G_GUION + i);
  endfor;
  return t;
end-proc;

// Por donde empieza el patron en una fase f, menor que su suma (o que dos, si es impar): el numero k y lo que le
// queda. *off si toca hueco. Uno de longitud cero que cae justo en la fase se ve.
dcl-proc guionEmpieza;
  dcl-pi *n ind;
    f     float(8) value;
    k     int(10);
    resto float(8);
  end-pi;
  dcl-s pC pointer;
  dcl-s c  float(8) dim(1) based(pC);
  dcl-s pinta ind inz(*on);
  dcl-s nd int(10);
  dcl-s n  int(10) inz(0);
  dcl-s a  int(10);
  dcl-s z  int(10);
  dcl-s m  int(10);
  nd = %int(g(G_NGUION));
  k = 1;
  if nd > GU_CORTO;
    if f >= guionSuma();
      f -= guionSuma();
      pinta = %rem(nd : 2) = 0;
    endif;
    pC = pGu + (%int(g(G_GUION + 1)) + 1 + %int(g(G_NGUION))) * 8;
    a = 1;                               // el primero que no empieza antes de f
    z = nd + 1;
    dow a < z;
      m = %div(a + z : 2);
      if c(m) >= f;
        z = m;
      else;
        a = m + 1;
      endif;
    enddo;
    if a > nd;
      a = nd;
    elseif c(a) > f and a > 1;
      a -= 1;
    endif;
    k = a;
    resto = %max(guionDe(k) - (f - c(k)) : 0.0);
    return pinta = (%rem(k : 2) = 1);
  endif;
  dow f > guionDe(k) or (f = guionDe(k) and f > 0);
    f -= guionDe(k);
    pinta = not pinta;
    k = %rem(k : nd) + 1;
    n += 1;
    if n > 2 * nd + 2;
      leave;
    endif;
  enddo;
  resto = guionDe(k) - f;
  return pinta;
end-proc;

dcl-proc ponGuion;
  dcl-pi *n;
    lista pointer value;         // float(8)
    n     int(10) value;
    fase  float(8) value;
  end-pi;
  dcl-s d float(8) dim(1) based(lista);
  dcl-s e uns(20) dim(1) based(lista);
  dcl-s p float(8) dim(1) based(pGu);
  dcl-s q pointer;
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s h uns(20) inz(0);
  dcl-s tam int(20);
  dcl-s total float(8) inz(0);
  g(G_FASE) = fase;
  g(G_NGUION) = 0;
  for i = 1 to n;
    if not (d(i) >= 0);
      return;
    endif;
    total += d(i);
    h = %bitxor(h : e(i));
    h = %bitxor(h : %shr(h : 32)) * 1000003;
  endfor;
  if not (total > 0);
    return;
  endif;
  if n <= GU_CORTO;
    for i = 1 to n;
      g(G_GUION + i) = d(i);
    endfor;
    g(G_NGUION) = n;
    return;
  endif;
  tam = n;
  tam *= 8;
  i = %int(%bitand(%shr(h : 20) : GU_CASAS - 1)) + 1;
  if guDe(i) = 0 or guNum(i) <> n or compara(pGu + guDe(i) * 8 : lista : tam) <> 0;
    if nGu + 2 * n + 1 > GU_TODOS;
      falla('~demasiados guiones');
      return;
    endif;
    if nGu + 2 * n + 1 > capGu;
      capGu = 2 * (nGu + 2 * n + 1);
      q = amplia(pGu : capGu * 8);
      if q = *null;
        capGu = nGu;
        falla('no hay memoria para los guiones');
        return;
      endif;
      pGu = q;
    endif;
    p(nGu + 1) = total;
    copia(pGu + (nGu + 1) * 8 : lista : tam);
    guDe(i) = nGu + 1;
    guNum(i) = n;
    nGu += n + 1;
    total = 0;
    for j = 1 to n;
      p(nGu + j) = total;
      total += d(j);
    endfor;
    nGu += n;
  endif;
  guionLargo(guDe(i) - 1 : n);
end-proc;

dcl-proc guionLargo;
  dcl-pi *n;
    sitio int(20) value;
    n     int(10) value;
  end-pi;
  dcl-s i int(10);
  g(G_GUION + 1) = sitio;
  for i = 2 to GU_CORTO;
    g(G_GUION + i) = 0;
  endfor;
  g(G_NGUION) = n;
end-proc;

// Un patron con mas numeros de los que guarda contenido(): de pos, detras del [, al ]
dcl-proc guionLee;
  dcl-pi *n;
    pBuf pointer value;
    fin  int(20) value;
    pos  int(20) value;
    fase float(8) value;
  end-pi;
  dcl-s pT  pointer;
  dcl-s t   float(8) dim(1) based(pT);
  dcl-s q   pointer;
  dcl-s n   int(10) inz(0);
  dcl-s cap int(20) inz(0);
  dcl-s c   int(10);
  pT = *null;
  dow *on;
    c = pieza(pBuf : fin : pos);
    if c <> T_NUMERO or n >= 100000000;
      leave;
    endif;
    if n >= cap;
      cap = 2 * cap + 256;
      q = amplia(pT : cap * 8);
      if q = *null;
        falla('no hay memoria para los guiones');
        leave;
      endif;
      pT = q;
    endif;
    n += 1;
    t(n) = tkNum;
  enddo;
  ponGuion(pT : n : fase);
  libera(pT);
end-proc;

// El de un estado grafico: lista es un objeto del PDF
dcl-proc guionGs;
  dcl-pi *n;
    lista int(20) value;
    fase  float(8) value;
  end-pi;
  dcl-s d   float(8) dim(GU_CORTO);
  dcl-s pT  pointer;
  dcl-s n   int(10);
  dcl-s cap int(20) inz(1024);
  dcl-s u   uns(20);
  dcl-s s   int(10);
  if lista < 0;
    return;
  endif;
  u = lista;
  s = %int(%shr(u * 11400714819323198485 : 56)) + 1;       // los 8 bits de arriba: GU_GS sitios
  if guGsPos(s) = lista + 1;
    g(G_FASE) = fase;
    guionLargo(guGsDe(s) : guGsN(s));
    return;
  endif;
  n = numeros(lista : %addr(d) : GU_CORTO);
  if n <= GU_CORTO;
    if n >= 0;
      ponGuion(%addr(d) : n : fase);
    endif;
    return;
  endif;
  dow cap < 100000000;
    pT = reserva(cap * 8);
    if pT = *null;
      falla('no hay memoria para los guiones');
      return;
    endif;
    n = numeros(lista : pT : %int(cap));
    if n <= cap;
      if n >= 0;
        ponGuion(pT : n : fase);
        if g(G_NGUION) = n;
          guGsPos(s) = lista + 1;
          guGsDe(s) = g(G_GUION + 1);
          guGsN(s) = n;
        endif;
      endif;
      libera(pT);
      return;
    endif;
    libera(pT);
    cap *= 8;
  enddo;
end-proc;

dcl-s ciclo float(8) inz(1);   // parte del trazo que tapan los guiones, si van promediados

// Si el periodo de los guiones, ya en pixeles, no llega a la distancia entre dos lineas de muestreo,
// dibujarlos uno a uno no aporta nada: el trazo entero con la cobertura media exacta es lo mismo.
// Devuelve esa cobertura, o -1 si hay que dibujar los guiones. En cada subcamino el patron vuelve a empezar: la media solo
// vale en los que tienen muchos guiones, y uno mas corto que el primero va entero.
dcl-c GU_PERIODO 64;             // periodos que tiene un subcamino para no contar como corto
dcl-c GU_POCOS   100000;         // si hay cortos, periodos que se dibujan siempre,
dcl-c GU_MUCHOS  1000000;        // y si son mas de una parte de cada 256
dcl-proc cicloGuion;
  dcl-pi *n float(8);
  end-pi;
  dcl-s cx    float(8) dim(1) based(pCx);
  dcl-s cy    float(8) dim(1) based(pCy);
  dcl-s cm    uns(3) dim(1) based(pCm);
  dcl-s nd    int(10);
  dcl-s i     int(20);
  dcl-s k     int(10);
  dcl-s j     int(10);
  dcl-s n     int(10) inz(1);
  dcl-s total float(8) inz(0);
  dcl-s largo float(8) inz(0);
  dcl-s suma  float(8) inz(0);
  dcl-s det   float(8);
  dcl-s f     float(8);
  dcl-s esc   float(8);
  dcl-s m     float(8);
  dcl-s t     float(8);
  dcl-s dx    float(8);
  dcl-s dy    float(8);
  dcl-s l     float(8) inz(0);       // lo que lleva el subcamino, y lo que suman los cortos
  dcl-s cortos float(8) inz(0);
  nd = %int(g(G_NGUION));
  if nd = 0;
    return -1;
  endif;
  total = guionSuma();
  if %rem(nd : 2) = 1;
    total *= 2;                      // con un numero impar, guiones y huecos se turnan
  endif;
  det = %abs(g(1) * g(4) - g(2) * g(3));
  f = g(1) * g(1) + g(2) * g(2) + g(3) * g(3) + g(4) * g(4);
  esc = %sqrt((f + %sqrt(%max(f * f - 4 * det * det : 0.0))) / 2);   // lo mas que estira la matriz
  if not (total > 0 and total * esc < INVSUB);
    return -1;
  endif;
  for i = 2 to nCam;
    if cm(i) = 1;
      largo += l;
      cortos += %si(l < GU_PERIODO * total : l : 0.0);
      l = 0;
    else;
      dx = cx(i) - cx(i - 1);
      dy = cy(i) - cy(i - 1);
      l += %sqrt(dx * dx + dy * dy);
    endif;
  endfor;
  largo += l;
  cortos += %si(l < GU_PERIODO * total : l : 0.0);
  if largo < GU_PERIODO * total;     // cuatro guiones: importa donde caen
    return -1;
  endif;
  if cortos > 0;
    l = largo / total * %si(g(G_REMATE) = 1 : 16 : 1);   // un remate redondo son muchos lados
    if l <= GU_POCOS or (l <= GU_MUCHOS and cortos * 256 > largo);
      return -1;
    endif;
  endif;
  // Los remates alargan cada guion: el cuadrado, medio grosor por punta; el redondo, segun la distancia al eje
  m = g(G_GROSOR) / 2;
  if m * %sqrt(det) < 0.00001 and det > 0;
    m = 0.5 * finoPix / %sqrt(det);
  endif;
  if g(G_REMATE) = 1;
    n = %si(nd > GU_CORTO : 8 : 64); // solo con el redondo cambia de una distancia a otra
  endif;
  for j = 1 to n;
    t = 0;
    if g(G_REMATE) = 1;
      t = (j - 0.5) / n;
      t = 2 * m * %sqrt(1 - t * t);
    elseif g(G_REMATE) = 2;
      t = 2 * m;
    endif;
    for i = 1 to nd * (1 + %rem(nd : 2));
      k = %rem(i - 1 : nd) + 1;
      if %rem(i : 2) = 1;
        suma += guionDe(k);
      else;
        suma += %min(t : guionDe(k));
      endif;
    endfor;
  endfor;
  return %min(suma / (n * total) : 1.0);
end-proc;

// Hasta que hueco tapan los remates en un trazo gordisimo, o -1 si no se mira. Los cuadrados, dos veces medio grosor. De
// los redondos asoma en cada borde una muesca de menos de g*g / 4r: se deja si no llega a la sesentaicuatroava parte de un
// pixel, mas la cienmilesima del radio (el poligono de redondel() ya se aparta diez veces eso). Sin esto, un trazo mucho
// mayor que la pagina con guiones cortos son cientos de miles de redondeles, unos sobre otros.
dcl-proc guionTapa;
  dcl-pi *n float(8);
  end-pi;
  dcl-s s float(8);
  s = %abs(g(1)) + %abs(g(2)) + %abs(g(3)) + %abs(g(4));
  if not (medio * s >= 64 and s > 0);
    return -1;
  endif;
  if g(G_REMATE) = 2;
    return 2 * medio;
  elseif g(G_REMATE) = 1;
    return %sqrt(medio / (16 * s) + 0.00004 * medio * medio);
  endif;
  return -1;
end-proc;

// Tramo [t0, t1] de una recta (punto y direccion unitaria de usuario) que puede tocar el recorte
dcl-proc tramoVisible;
  dcl-pi *n;
    x  float(8) value;
    y  float(8) value;
    ux float(8) value;
    uy float(8) value;
    l  float(8) value;
    t0 float(8);
    t1 float(8);
  end-pi;
  dcl-s p   float(8);
  dcl-s d   float(8);
  dcl-s a   float(8);
  dcl-s b   float(8);
  dcl-s mar float(8);
  dcl-s i   int(10);
  t0 = 0;
  t1 = l;
  mar = 2 + 1.5 * medio * %max(%abs(g(1)) + %abs(g(3)) : %abs(g(2)) + %abs(g(4)));
  for i = 1 to 2;
    p = x * g(i) + y * g(i + 2) + g(i + 4);
    d = ux * g(i) + uy * g(i + 2);
    a = g(G_REC + i) - mar - p;
    b = g(G_REC + i + 2) + mar - p;
    if %abs(d) < 1e-12;
      if a > 0 or b < 0;
        t1 = 0;
      endif;
    elseif d > 0;
      t0 = %max(t0 : a / d);
      t1 = %min(t1 : b / d);
    else;
      t0 = %max(t0 : b / d);
      t1 = %min(t1 : a / d);
    endif;
  endfor;
  if t1 < t0;
    t0 = l;
    t1 = l;
  endif;
end-proc;

// ------------------------------------------------------------------ franjas
// Un trazo de un solo tramo recto es un paralelogramo. No se pinta al leerlo: se guarda, y se pintan todos juntos,
// por bandas entre los hilos, cuando llega un operador que puede tocar la capa. La cobertura es el area exacta.
// Los seguidos del mismo color se juntan antes de tocar la capa. Si ademas son paralelos y no se pisan, la parte de
// pixel que tapan entre todos es la suma de las de cada uno: asi, donde se tocan dos no asoma el fondo, que es
// lo que pasa al componerlos uno a uno.
dcl-c FR_MAX  4096;
dcl-c FR_BAN  16;              // filas por banda
dcl-c FR_HILOS 64;
dcl-c FR_POCO 2000;            // filas pintadas para que compense repartir

// Las que van a la capa de la pagina sin mas se quedan aqui, y a la cola solo va donde estan (cola.rpgle). Las guardadas y aun sin
// repartir son las frN que siguen a la frIni.
dcl-c FR_TODAS 32768;
dcl-s frIni   int(10);
dcl-s frN     int(10);
dcl-s frCapa  pointer;         // la capa en la que van
dcl-s frX     float(8) dim(131072);     // cuatro esquinas de cada una, en pixeles
dcl-s frY     float(8) dim(131072);
dcl-s frPen   float(8) dim(131072);     // lo que avanza en x cada lado por fila
dcl-s frAlto0 float(8) dim(FR_TODAS);
dcl-s frAlto1 float(8) dim(FR_TODAS);
dcl-s frAlfa  float(8) dim(FR_TODAS);
dcl-s frTinta float(8) dim(98304);     // r g b
dcl-s frCaja  int(10) dim(262144);     // y el de bordes a medias, como en czCaja, o un 0
dcl-s frRec   int(10) dim(131072);     // recorte rectangular
dcl-s frModo  int(10);                 // con que fusion, y a traves de que mascara suave (o *null)
dcl-s frSua   pointer;
dcl-s frGru   int(10) dim(4097);       // primera de cada grupo del mismo color
dcl-s frSuma  ind dim(FR_MAX);         // el grupo se suma
dcl-s frNGru  int(10);
dcl-s frOrd   int(10) dim(FR_TODAS);
dcl-s frDis   float(8) dim(FR_TODAS);    // distancia al centro de la primera del grupo
dcl-s frMed   float(8) dim(FR_TODAS);    // medio grosor, en pixeles
dcl-s frFilas pointer;                 // por hilo, dos filas de cobertura y una de color
dcl-s frSig   int(10);                 // siguiente banda
dcl-s frCierre int(20) dim(16);
dcl-s frListo ind;
dcl-s frTurno int(10);          // hilos que han entrado

// Operadores que no tocan lo pintado (los que pintan un camino lo miran ellos)
dcl-proc franjaSigue;
  dcl-pi *n ind;
    cl int(20) value;
  end-pi;
  return cl = c_m or cl = c_l or cl = c_d or cl = c_Smay or cl = c_s or cl = c_w or cl = c_q or cl = c_Qmay or cl = c_cm
         or cl = c_h or cl = c_re or cl = c_n or cl = c_Jmay or cl = c_j or cl = c_Mmay or cl = c_ri or cl = c_i
         or cl = c_gs or cl = c_g or cl = c_Gmay or cl = c_rg or cl = c_RmayGmay or cl = c_k or cl = c_Kmay
         or cl = c_cs or cl = c_CmaySmay or cl = c_sc or cl = c_scn or cl = c_SmayCmay or cl = c_SmayCmayNmay
         or cl = c_BmayMmayCmay or cl = c_BmayDmayCmay or cl = c_EmayMmayCmay or cl = c_MmayPmay or cl = c_DmayPmay;
end-proc;

// Guarda el trazo del camino actual. *off si no es de los que valen.
dcl-proc franjaGuarda;
  dcl-pi *n ind;
  end-pi;
  dcl-s cx   float(8) dim(2) based(pCx);
  dcl-s cy   float(8) dim(2) based(pCy);
  dcl-s cm   uns(3) dim(2) based(pCm);
  dcl-s al   float(8);
  dcl-s esc  float(8);
  dcl-s m    float(8);
  dcl-s l    float(8);
  dcl-s ux   float(8);
  dcl-s uy   float(8);
  dcl-s x    float(8);
  dcl-s y    float(8);
  dcl-s i    int(10);
  dcl-s k    int(10);
  dcl-s sx   int(10);
  dcl-s sy   int(10);
  dcl-s q    float(8);
  dcl-s n    int(10);
  dcl-s caja ind;                    // a traves de un recorte de bordes a medias, de los de czCaja
  if nCam <> 2 or capaKo or g(G_TRAZ + C_PAT) >= 0 or g(G_TRAZ + C_ESP) = E_PATRON
     or g(G_REMATE) = 1;
    return *off;
  endif;
  if cm(2) <> 2;
    return *off;
  endif;
  caja = pRecorte(nivel) <> *null and pCapa = liCapa and g(G_FUSION) = 0 and pSuave(nivel) = *null;
  if caja;
    caja = czCaja(nivel * 8 - 7) = 1;
  endif;
  if caja;                           // los primeros, por muestreo, como los demas trazos a traves de una mascara
    apCuenta(czDueno(nivel)) = apCuenta(czDueno(nivel)) + 1;
    if apCuenta(czDueno(nivel)) < AP_VECES;
      return *off;
    endif;
  elseif not apPide(AP_VECES);
    return *off;
  endif;
  al = 1;
  if g(G_NGUION) > 0;
    al = cicloGuion();
    if al < 0;
      return *off;
    endif;
  endif;
  al *= g(G_TRAZ + C_ALFA);
  esc = %sqrt(%abs(g(1) * g(4) - g(2) * g(3)));
  ux = cx(2) - cx(1);
  uy = cy(2) - cy(1);
  l = %sqrt(ux * ux + uy * uy);
  if not (l > 0 and l < 1e15 and esc > 1e-9 and esc < 1e9);
    return *off;
  endif;
  ux = ux / l;
  uy = uy / l;
  m = g(G_GROSOR) / 2;
  if m * esc < 0.00001;
    m = 0.5 * finoPix / esc;                   // como en aristasTrazo
  endif;
  if frN > 0 and (frN >= FR_MAX or frCapa <> pCapa or frModo <> g(G_FUSION) or frSua <> pSuave(nivel));
    franjasVuelca();
  endif;
  if frN = 0 and quN = 0;
    frIni = 0;
  elseif frIni + frN >= FR_TODAS;
    franjasVuelca();
    coLibre = *off;
    colaVuelca();
    frIni = 0;
  endif;
  q = %si(g(G_REMATE) = 2 : m : 0);
  k = 4 * (frIni + frN);
  for i = 1 to 4;                    // las esquinas, en redondo
    sx = %si(i = 1 or i = 4 : 1 : 2);
    sy = %si(i <= 2 : -1 : 1);
    l = (2 * sx - 3) * q;
    x = cx(sx) + ux * l - uy * m * sy;
    y = cy(sx) + uy * l + ux * m * sy;
    frX(k + i) = x * g(1) + y * g(3) + g(5);
    frY(k + i) = x * g(2) + y * g(4) + g(6);
    if not (%abs(frX(k + i)) < 1e7 and %abs(frY(k + i)) < 1e7);
      return *off;
    endif;
    frRec(k + i) = %int(g(G_REC + i));
  endfor;
  for i = 1 to 4;
    sx = %rem(i : 4) + 1;
    frPen(k + i) = 0;
    if frY(k + sx) <> frY(k + i);
      frPen(k + i) = (frX(k + sx) - frX(k + i)) / (frY(k + sx) - frY(k + i));
    endif;
  endfor;
  frN += 1;
  frCapa = pCapa;
  frModo = %int(g(G_FUSION));
  frSua = pSuave(nivel);
  n = frIni + frN;
  frAlfa(n) = al;
  frCaja(8 * n - 7) = 0;
  if caja;
    copia(%addr(frCaja) + (n - 1) * 32 : %addr(czCaja) + (nivel - 1) * 32 : 32);
  endif;
  frAlto0(n) = %min(%min(frY(k + 1) : frY(k + 2)) : %min(frY(k + 3) : frY(k + 4)));
  frAlto1(n) = %max(%max(frY(k + 1) : frY(k + 2)) : %max(frY(k + 3) : frY(k + 4)));
  for i = 1 to 3;
    frTinta(3 * n - 3 + i) = g(G_TRAZ + i);
  endfor;
  return *on;
end-proc;

// Son paralelas y no se pisan las franjas [a, z]?
dcl-proc franjasSueltas;
  dcl-pi *n ind;
    a int(10) value;
    z int(10) value;
  end-pi;
  dcl-s nx  float(8);                // normal a la primera
  dcl-s ny  float(8);
  dcl-s vx  float(8);
  dcl-s vy  float(8);
  dcl-s l   float(8);
  dcl-s lejos float(8);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s k   int(10);
  dcl-s h   int(10) inz(1);
  dcl-s n   int(10);
  dcl-s v   int(10);
  if a = z;
    return *on;
  endif;
  lejos = ancho + alto;
  for i = a to z;
    k = 4 * i - 4;
    vx = frX(k + 2) - frX(k + 1);
    vy = frY(k + 2) - frY(k + 1);
    l = %sqrt(vx * vx + vy * vy);
    if not (l > 1);
      return *off;
    endif;
    vx = vx / l;
    vy = vy / l;
    if i = a;
      nx = -vy;
      ny = vx;
    elseif %abs(vx * nx + vy * ny) * lejos > 0.001;
      return *off;
    endif;
    // distancias desde el centro de la pagina, que es donde se tienen que comparar
    l = (ancho / 2.0 - frX(k + 1)) * vx + (alto / 2.0 - frY(k + 1)) * vy;
    frDis(i) = (frX(k + 1) + l * vx - ancho / 2.0) * nx + (frY(k + 1) + l * vy - alto / 2.0) * ny;
    l = (ancho / 2.0 - frX(k + 4)) * vx + (alto / 2.0 - frY(k + 4)) * vy;
    l = (frX(k + 4) + l * vx - ancho / 2.0) * nx + (frY(k + 4) + l * vy - alto / 2.0) * ny;
    frMed(i) = %abs(l - frDis(i)) / 2;
    frDis(i) = (l + frDis(i)) / 2;
    frOrd(i) = i;
  endfor;
  n = z - a + 1;
  dow h < n;
    h = h * 3 + 1;
  enddo;
  dow h > 1;
    h = %div(h : 3);
    for i = a + h to z;
      v = frOrd(i);
      j = i;
      dow j - h >= a and frDis(frOrd(%max(j - h : a))) > frDis(v);
        frOrd(j) = frOrd(j - h);
        j -= h;
      enddo;
      frOrd(j) = v;
    endfor;
  enddo;
  for i = a + 1 to z;
    if frDis(frOrd(i)) - frMed(frOrd(i)) < frDis(frOrd(i - 1)) + frMed(frOrd(i - 1)) - 0.002;
      return *off;
    endif;
  endfor;
  return *on;
end-proc;

// Con una fusion o una mascara suave, donde se cruzan dos franjas del mismo color se nota cada una: las que se pisan, de una en una
dcl-proc franjasSepara;
  dcl-s gru  int(10) dim(4097);
  dcl-s suma ind dim(FR_MAX);
  dcl-s m    int(10);
  dcl-s i    int(10);
  dcl-s j    int(10);
  m = frNGru;
  copia(%addr(gru) : %addr(frGru) : (m + 1) * 4);
  for i = 1 to m;
    suma(i) = frSuma(i);
  endfor;
  frNGru = 0;
  for i = 1 to m;
    for j = gru(i) to %si(suma(i) : gru(i) : gru(i + 1) - 1);
      frNGru += 1;
      frGru(frNGru) = j;
      frSuma(frNGru) = *on;
    endfor;
  endfor;
  frGru(frNGru + 1) = gru(m + 1);
end-proc;

// Pinta todo lo guardado
dcl-proc franjasVuelca;
  dcl-s n    int(10);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s igual ind;
  dcl-s filas float(8) inz(0);
  n = frIni + frN;
  if frN = 0;
    return;
  endif;
  if not frListo;
    frListo = *on;
    cierreInicia(%addr(frCierre) : *null);
  endif;
  frNGru = 0;
  for i = frIni + 1 to n;
    igual = i > frIni + 1;
    if igual;
      for j = 1 to 3;
        igual = igual and frTinta(3 * i - 3 + j) = frTinta(3 * i - 6 + j);
      endfor;
      for j = 1 to 4;
        igual = igual and frRec(4 * i - 4 + j) = frRec(4 * i - 8 + j);
      endfor;
      igual = igual and frCaja(8 * i - 7) = frCaja(8 * i - 15);
      if igual and frCaja(8 * i - 7) = 1;
        igual = compara(%addr(frCaja) + aEnt64(i - 1) * 32 : %addr(frCaja) + aEnt64(i - 2) * 32 : 32) = 0;
      endif;
    endif;
    if not igual;
      frNGru += 1;
      frGru(frNGru) = i;
    endif;
    filas += %max(%min(frAlto1(i) : alto) - %max(frAlto0(i) : 0.0) : 0.0);
  endfor;
  frGru(frNGru + 1) = n + 1;
  for i = 1 to frNGru;
    frSuma(i) = franjasSueltas(frGru(i) : frGru(i + 1) - 1);
  endfor;
  if frModo <> 0 or frSua <> *null;
    franjasSepara();
  endif;
  if frCapa = liCapa and frModo = 0 and frSua = *null;
    for i = 1 to frNGru;
      colaFranjas(frGru(i) : frGru(i + 1) - frGru(i) : frSuma(i));
    endfor;
    frIni = n;
    frN = 0;
    return;
  endif;
  if frCapa = liCapa;
    coLibre = *off;
    colaVuelca();                    // los rellenos que esperan van debajo
  endif;
  n = 1;
  if filas > FR_POCO;
    n = %max(1 : %min(%min(numHilos : FR_HILOS) : %div(alto + FR_BAN - 1 : FR_BAN)));
  endif;
  i = ancho + 16;
  frFilas = reservaCeros(6 * n * i : 4);
  if frFilas = *null;
    falla('no hay memoria para los trazos');
    frN = 0;
    return;
  endif;
  frSig = 0;
  frTurno = 0;
  if n > 1 and cuadrillaToma(%paddr(franjasHilo) : *null : n - 1);
    franjasHilo(*null);
    cuadrillaDeja();
  else;
    franjasHilo(*null);
  endif;
  libera(frFilas);
  frFilas = *null;
  frN = 0;
end-proc;

dcl-proc franjasHilo;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s h   int(10);
  dcl-s pA  pointer;
  dcl-s pB  pointer;
  dcl-s t   int(20);
  dcl-s y0  int(10);
  dcl-s y1  int(10);
  dcl-s y   int(10);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s n   int(10);
  dcl-s r   int(10);
  dcl-s cA  int(10);
  dcl-s cB  int(10);
  dcl-s act int(10) dim(FR_MAX);     // las que tocan la banda, grupo a grupo
  dcl-s ini int(10) dim(4097);       // la primera de cada grupo
  dcl-s pL  pointer;                 // la fila de color
  dcl-s aqui ind;                    // esta fila no pasa por la capa
  dcl-s a   int(10);
  dcl-s z   int(10);
  cierreEcha(%addr(frCierre));
  h = frTurno;
  frTurno += 1;
  cierreQuita(%addr(frCierre));
  t = 6 * h;
  pA = frFilas + t * (ancho + 16) * 4;
  pB = pA + (ancho + 16) * 4;
  pL = pB + (ancho + 16) * 4;
  dow *on;
    cierreEcha(%addr(frCierre));
    y0 = frSig;
    frSig += FR_BAN;
    cierreQuita(%addr(frCierre));
    if y0 >= alto;
      return *null;
    endif;
    y1 = %min(y0 + FR_BAN : alto);
    n = 0;
    for i = 1 to frNGru;
      ini(i) = n + 1;
      for j = frGru(i) to frGru(i + 1) - 1;
        if frAlto0(j) < y1 and frAlto1(j) > y0;
          n += 1;
          act(n) = j;
        endif;
      endfor;
    endfor;
    ini(frNGru + 1) = n + 1;
    for y = y0 to y1 - 1;
      // en una fila de la pagina que sigue en blanco se compone aparte, y se deja ya en bytes (ver liEnBytes)
      aqui = frCapa = liCapa and liB(y + 1) <= liA(y + 1) and liVacio = 1;
      if aqui;
        liBlanco(pL : 0 : ancho);
      endif;
      a = ancho;
      z = 0;
      for i = 1 to frNGru;
        r = 4 * frGru(i) - 4;
        if ini(i) = ini(i + 1) or y < frRec(r + 2) or y >= frRec(r + 4);
          iter;
        endif;
        cA = ancho;
        cB = 0;
        for j = ini(i) to ini(i + 1) - 1;
          franjaFila(act(j) : y : %si(frSuma(i) : pA : pB) : frSuma(i) : pA : cA : cB);
        endfor;
        if not aqui;
          liVale(frCapa : y : cA : cB);
        endif;
        franjaCompon(frGru(i) : %si(aqui : pL : frCapa + aEnt64(y) * ancho * 16) : pA : cA : cB : y : frModo : frSua);
        a = %min(a : cA);
        z = %max(z : cB);
      endfor;
      if aqui and z > a;
        liCallado = *on;                 // van mezclados con el blanco
        liEnBytes(y : a : z : 0 : 0.00392156862745098);
        liPasa(pImagen + (aEnt64(y) * ancho + a) * 3 : pL + a * 16 : z - a);
      endif;
    endfor;
  enddo;
end-proc;

// Suma en pC el area de la franja i en cada pixel de la fila y, por su alfa. Si no se suman (suma), eso se
// junta despues con lo que ya tapaban las demas, que esta en pA. [cA, cB) es lo tocado.
dcl-proc franjaFila;
  dcl-pi *n;
    i    int(10) value;
    y    int(10) value;
    pC   pointer value;
    suma ind value;
    pA   pointer value;
    cA   int(10);
    cB   int(10);
  end-pi;
  dcl-s c   float(4) dim(1) based(pC);
  dcl-s a   float(4) dim(1) based(pA);
  dcl-s k   int(10);
  dcl-s j   int(10);
  dcl-s s   int(10);
  dcl-s x   int(10);
  dcl-s e   int(10) inz(0);
  dcl-s xx0 float(8) dim(4);         // lados que cortan la fila: de que x a que x, y su altura con signo
  dcl-s xx1 float(8) dim(4);
  dcl-s hh  float(8) dim(4);
  dcl-s x0  float(8);
  dcl-s y0  float(8);
  dcl-s x1  float(8);
  dcl-s y1  float(8);
  dcl-s ya  float(8);
  dcl-s yb  float(8);
  dcl-s m   float(8);
  dcl-s izq float(8) inz(1e30);
  dcl-s der float(8) inz(-1e30);
  dcl-s f   float(8);
  dcl-s ar  float(8) dim(9);
  dcl-s v   float(4);
  dcl-s p   int(10);
  dcl-s q   int(10);
  s = 4 * i - 4;
  for k = 1 to 4;
    j = %rem(k : 4) + 1;
    y0 = frY(s + k);
    y1 = frY(s + j);
    if y0 = y1 or %min(y0 : y1) >= y + 1 or %max(y0 : y1) <= y;
      iter;
    endif;
    x0 = frX(s + k);
    x1 = frX(s + j);
    m = frPen(s + k);
    f = %si(y0 < y1 : 1.0 : -1.0);
    ya = %max(%min(y0 : y1) : y);
    yb = %min(%max(y0 : y1) : y + 1);
    e += 1;
    x1 = x0 + (yb - y0) * m;
    x0 = x0 + (ya - y0) * m;
    xx0(e) = %min(x0 : x1);
    xx1(e) = %max(x0 : x1);
    hh(e) = f * (yb - ya);
    izq = %min(izq : xx0(e));
    der = %max(der : xx1(e));
  endfor;
  if e = 0 or izq >= frRec(s + 3) or der <= frRec(s + 1);
    return;
  endif;
  // con las esquinas en un sentido, el lado izquierdo baja; con el otro, sube
  f = (frX(s + 2) - frX(s + 1)) * (frY(s + 4) - frY(s + 1)) - (frY(s + 2) - frY(s + 1)) * (frX(s + 4) - frX(s + 1));
  f = %si(f > 0 : -frAlfa(i) : frAlfa(i));
  p = %int(%max(izq : frRec(s + 1)));
  q = %min(%int(%min(der : frRec(s + 3))) + 1 : frRec(s + 3));
  cA = %min(cA : p);
  cB = %max(cB : q);
  // el area de la franja a la izquierda de cada borde de pixel, de ocho en ocho; la de un pixel es la diferencia
  for k = 1 to e;
    if xx1(k) - xx0(k) < 0.001;
      xx0(k) = (xx0(k) + xx1(k)) / 2 - 0.0005;
      xx1(k) = xx0(k) + 0.001;
    endif;
    hh(k) = hh(k) * f / (2 * (xx1(k) - xx0(k)));
  endfor;
  for x = p to q - 1 by 8;
    for j = 1 to 9;
      ar(j) = 0;
    endfor;
    for k = 1 to e;
      x0 = xx0(k) - x + 1;
      x1 = xx1(k) - x + 1;
      m = hh(k);
      for j = 1 to 9;
        ar(j) = ar(j) + m * (%max(j - x0 : 0.0) * %max(j - x0 : 0.0) - %max(j - x1 : 0.0) * %max(j - x1 : 0.0));
      endfor;
    endfor;
    for j = 1 to 8;
      c(x + j) = c(x + j) + (ar(j + 1) - ar(j));
    endfor;
  endfor;
  if not suma;
    for j = p + 1 to q;
      v = %min(%max(c(j) : 0) : 1);
      a(j) = a(j) + v - a(j) * v;
    endfor;
    for j = p + 1 to q + 8;
      c(j) = 0;
    endfor;
  endif;
end-proc;

// Compone en pO, una fila de la capa, la de un grupo, con el color de la franja i, y la deja a cero
dcl-proc franjaCompon;
  dcl-pi *n;
    i  int(10) value;
    pO pointer value;
    pA pointer value;
    cA int(10) value;
    cB int(10) value;
    y  int(10) value;
    modo int(10) value;
    pSua pointer value;
  end-pi;
  dcl-s a  float(4) dim(1) based(pA);
  dcl-s pM pointer;
  dcl-s su float(4) dim(1) based(pM);
  dcl-s c  float(4) dim(4);
  dcl-s pD pointer;
  dcl-s d  float(4) dim(4) based(pD);
  dcl-s r  float(4);
  dcl-s g1 float(4);
  dcl-s b  float(4);
  dcl-s f  float(4);
  dcl-s x  int(10);
  r = frTinta(3 * i - 2);
  g1 = frTinta(3 * i - 1);
  b = frTinta(3 * i);
  pD = pO + cA * 16;
  if pSua <> *null;
    pM = pSua + aEnt64(y) * ancho * 4;
    for x = cA + 1 to cB;
      a(x) = %min(%max(a(x) : 0) : 1) * su(x);
    endfor;
  endif;
  for x = cA + 1 to cB;
    if modo <> 0;
      f = %min(%max(a(x) : 0) : 1);
      a(x) = 0;
      if f > 0;
        c(1) = r * f;
        c(2) = g1 * f;
        c(3) = b * f;
        c(4) = f;
        fundeFila(pD : %addr(c) : 1 : modo);
      endif;
      pD = pD + 16;
      iter;
    endif;
    f = %min(%max(a(x) : 0) : 1);
    a(x) = 0;
    d(1) = d(1) + (r - d(1)) * f;
    d(2) = d(2) + (g1 - d(2)) * f;
    d(3) = d(3) + (b - d(3)) * f;
    d(4) = d(4) + (1 - d(4)) * f;
    pD = pD + 16;
  endfor;
  for x = cB + 1 to cB + 8;          // franjaFila escribe de ocho en ocho
    a(x) = 0;
  endfor;
end-proc;
