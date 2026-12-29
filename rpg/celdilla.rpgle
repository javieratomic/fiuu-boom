**FREE
// Fiuu-Boom: mosaicos de celdas pequenas, de unos pixeles o de mucho menos que uno. Tesela a tesela serian demasiadas, y
// los bordes de cada una se notarian. Se dibuja una sola vez el trozo que se repite (un paso de ancho por uno de alto,
// con todo lo que cae en el, tambien lo de las teselas vecinas), ampliado, y cada pixel es la media de lo que
// cubre: con la tabla de sumas acumuladas, cualquier rectangulo sale de cuatro esquinas.

dcl-c CD_AMPLIA 8;               // puntos por pixel
dcl-c CD_MIN    64;              // lados del trozo ampliado
dcl-c CD_MAX    4096;
dcl-c CD_LADO   16.0;            // celda pequena: algun lado mide menos de estos pixeles...
dcl-c CD_JUNTA  64.0;            // ...o viene a medir esto por esto, y toca a la de al lado: tesela a tesela se notarian las juntas
dcl-c CD_MUCHAS 20000.0;         // y no tan pequena, si hay mas de estas

dcl-s pCdSuma pointer;           // (cdW + 1) x (cdH + 1) sumas de r g b y alfa, en float(8)
dcl-s pCdForma pointer;          // y las de su forma, si hay que llevarla (pForma): una por punto
dcl-s cdW     int(10);
dcl-s cdH     int(10);

// Las ultimas, por si otro relleno de la pagina usa el mismo patron
dcl-c CD_HUECOS 32;
dcl-c CD_GUARDA 1048576;         // puntos que tiene la mayor que se guarda
dcl-s cgSuma  pointer dim(CD_HUECOS);
dcl-s cgForma pointer dim(CD_HUECOS);
dcl-s cgPat   int(20) dim(CD_HUECOS);
dcl-s cgRec   int(20) dim(CD_HUECOS);
dcl-s cgW     int(10) dim(CD_HUECOS);
dcl-s cgH     int(10) dim(CD_HUECOS);
dcl-s cgFino  float(8) dim(CD_HUECOS);
dcl-s cgR     float(8) dim(CD_HUECOS);       // su color, si va dentro; -1 si se pone despues
dcl-s cgG     float(8) dim(CD_HUECOS);
dcl-s cgB     float(8) dim(CD_HUECOS);
dcl-s cgToca  int(10);

dcl-proc vaciaCeldillas;         // entre paginas
  dcl-s i int(10);
  for i = 1 to CD_HUECOS;
    libera(cgSuma(i));
    libera(cgForma(i));
    cgSuma(i) = *null;
    cgForma(i) = *null;
  endfor;
end-proc;

dcl-proc esCeldilla;
  dcl-pi *n ind;
    pM      pointer value;
    px1     float(8) value;
    py1     float(8) value;
    pCaja   pointer value;
    cuantas float(8) value;
  end-pi;
  dcl-s caja float(8) dim(4) based(pCaja);
  dcl-s junta ind;
  dcl-s m float(8) dim(6) based(pM);
  dcl-s a float(8);
  dcl-s b float(8);
  a = px1 * %sqrt(m(1) * m(1) + m(2) * m(2));
  b = py1 * %sqrt(m(3) * m(3) + m(4) * m(4));
  if cuantas < 16;
    return *off;                 // casi una sola: es un dibujo, no una trama
  endif;
  if %min(%max(a : b) : %max(g(G_REC + 3) - g(G_REC + 1) : g(G_REC + 4) - g(G_REC + 2))) > CD_MAX / 2.0 and cuantas <= MAXLOSAS;
    return *off;                 // el trozo quedaria con menos detalle que la pagina
  endif;
  junta = %abs(caja(3) - caja(1)) > px1 * 0.999 or %abs(caja(4) - caja(2)) > py1 * 0.999;
  return %min(a : b) < CD_LADO or (junta and a * b < CD_JUNTA * CD_JUNTA) or (cuantas > CD_MUCHAS and a * b < 1000);
end-proc;

// La suma desde la esquina hasta (u, v), en puntos del trozo ampliado, que se repite sin fin. u, v >= 0
dcl-proc cdHasta;
  dcl-pi *n;
    u  float(8) value;
    v  float(8) value;
    por float(8) value;          // lo que suma en pR
    pR pointer value;
  end-pi;
  dcl-s r  float(8) dim(4) based(pR);
  dcl-s a  float(8);
  dcl-s b  float(8);
  a = cSuelo(u / cdW);
  b = cSuelo(v / cdH);
  u -= a * cdW;
  v -= b * cdH;
  if a > 0 and b > 0;
    cdEn(cdW : cdH : por * a * b : pR);
  endif;
  if a > 0;
    cdEn(cdW : v : por * a : pR);
  endif;
  if b > 0;
    cdEn(u : cdH : por * b : pR);
  endif;
  cdEn(u : v : por : pR);
end-proc;

dcl-proc cdEn;                   // lo mismo, dentro del trozo
  dcl-pi *n;
    u   float(8) value;
    v   float(8) value;
    por float(8) value;
    pR  pointer value;
  end-pi;
  dcl-s r  float(8) dim(4) based(pR);
  dcl-s x  int(10);
  dcl-s y  int(10);
  dcl-s c  int(10);
  dcl-s fx float(8);
  dcl-s fy float(8);
  dcl-s p1 pointer;
  dcl-s p2 pointer;
  dcl-s s1 float(8) dim(8) based(p1);
  dcl-s s2 float(8) dim(8) based(p2);
  x = %int(entre(u : 0 : cdW - 1));
  y = %int(entre(v : 0 : cdH - 1));
  fx = u - x;
  fy = v - y;
  p1 = pCdSuma + (aEnt64(y) * (cdW + 1) + x) * 32;
  p2 = p1 + aEnt64(cdW + 1) * 32;
  for c = 1 to 4;
    r(c) = r(c) + por * ((1 - fy) * (s1(c) * (1 - fx) + s1(c + 4) * fx) + fy * (s2(c) * (1 - fx) + s2(c + 4) * fx));
  endfor;
end-proc;

dcl-proc cdCaja;                 // la media del rectangulo de centro (u, v) y lados du x dv, sumada a pR
  dcl-pi *n;
    u  float(8) value;
    v  float(8) value;
    du float(8) value;
    dv float(8) value;
    por float(8) value;
    pR pointer value;
  end-pi;
  dcl-s f float(8);
  u -= du / 2;
  v -= dv / 2;
  u -= cSuelo(u / cdW) * cdW;
  v -= cSuelo(v / cdH) * cdH;
  f = por / (du * dv);
  cdHasta(u + du : v + dv : f : pR);
  cdHasta(u : v + dv : -f : pR);
  cdHasta(u + du : v : -f : pR);
  cdHasta(u : v : f : pR);
end-proc;

// La forma de esa misma media
dcl-proc cfCaja;
  dcl-pi *n float(8);
    u  float(8) value;
    v  float(8) value;
    du float(8) value;
    dv float(8) value;
  end-pi;
  u -= du / 2;
  v -= dv / 2;
  u -= cSuelo(u / cdW) * cdW;
  v -= cSuelo(v / cdH) * cdH;
  return (cfHasta(u + du : v + dv) - cfHasta(u : v + dv) - cfHasta(u + du : v) + cfHasta(u : v)) / (du * dv);
end-proc;

dcl-proc cfHasta;                // como cdHasta
  dcl-pi *n float(8);
    u float(8) value;
    v float(8) value;
  end-pi;
  dcl-s a float(8);
  dcl-s b float(8);
  a = cSuelo(u / cdW);
  b = cSuelo(v / cdH);
  u -= a * cdW;
  v -= b * cdH;
  return a * b * cfEn(cdW : cdH) + a * cfEn(cdW : v) + b * cfEn(u : cdH) + cfEn(u : v);
end-proc;

dcl-proc cfEn;                   // como cdEn
  dcl-pi *n float(8);
    u float(8) value;
    v float(8) value;
  end-pi;
  dcl-s x  int(10);
  dcl-s y  int(10);
  dcl-s fx float(8);
  dcl-s fy float(8);
  dcl-s p1 pointer;
  dcl-s p2 pointer;
  dcl-s s1 float(8) dim(2) based(p1);
  dcl-s s2 float(8) dim(2) based(p2);
  x = %int(entre(u : 0 : cdW - 1));
  y = %int(entre(v : 0 : cdH - 1));
  fx = u - x;
  fy = v - y;
  p1 = pCdForma + (aEnt64(y) * (cdW + 1) + x) * 8;
  p2 = p1 + aEnt64(cdW + 1) * 8;
  return (1 - fy) * (s1(1) * (1 - fx) + s1(2) * fx) + fy * (s2(1) * (1 - fx) + s2(2) * fx);
end-proc;

// De un paso muy largo, solo hace falta lo que se ve: si es menos que el paso, deja en ini y largo ese trozo, sin
// repeticion. c0, cx y cy: la coordenada del patron en el pixel (0, 0) y lo que cambia con cada uno.
dcl-proc cdVentana;
  dcl-pi *n ind;
    paso   float(8) value;
    c0     float(8) value;
    cx     float(8) value;
    cy     float(8) value;
    pVisto pointer value;
    ini    float(8);
    largo  float(8);
  end-pi;
  dcl-s r  int(10) dim(4) based(pVisto);
  dcl-s z0 float(8);
  dcl-s z1 float(8);
  z0 = c0 + %min(cx * (r(1) - 2) : cx * (r(3) + 2)) + %min(cy * (r(2) - 2) : cy * (r(4) + 2));
  z1 = c0 + %max(cx * (r(1) - 2) : cx * (r(3) + 2)) + %max(cy * (r(2) - 2) : cy * (r(4) + 2));
  if not (z1 - z0 < paso * 0.9) or not (z1 > z0);
    return *off;
  endif;
  ini = z0;
  largo = z1 - z0;
  return *on;
end-proc;

// Deja en pCdSuma las sumas del trozo que se repite, de w x h puntos, con el estado de partida del patron ya puesto
dcl-proc trozoSuma;
  dcl-pi *n;
    pat      int(20) value;
    pMt      pointer value;      // del patron al trozo
    pCaja    pointer value;
    px1      float(8) value;
    py1      float(8) value;
    w        int(10) value;
    h        int(10) value;
    fino     float(8) value;
    datos    pointer value;
    tam      int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s caja  float(8) dim(4) based(pCaja);
  dcl-s capa  pointer;
  dcl-s trozo pointer;
  dcl-s forma pointer inz(*null);
  dcl-s foAnt pointer;
  dcl-s pS    pointer;
  dcl-s pO    pointer;
  dcl-s ac    float(8) dim(4);
  dcl-s todo  int(10) dim(4);
  dcl-s wAn   int(10);
  dcl-s hAn   int(10);
  dcl-s fiAn  float(8);
  dcl-s cobAn pointer;
  dcl-s filAn pointer;
  dcl-s mt    float(8) dim(6) based(pMt);
  dcl-s u0    float(8);
  dcl-s u1    float(8);
  dcl-s v0    float(8);
  dcl-s v1    float(8);
  dcl-s x     int(10);
  dcl-s y     int(10);
  pCdSuma = *null;
  pCdForma = *null;
  // las que tocan el trozo
  u0 = cTecho((-mt(5) / mt(1) - %max(caja(1) : caja(3))) / px1 - 1e-9);
  u1 = cSuelo(((w - mt(5)) / mt(1) - %min(caja(1) : caja(3))) / px1 + 1e-9);
  v0 = cTecho((-mt(6) / mt(4) - %max(caja(2) : caja(4))) / py1 - 1e-9);
  v1 = cSuelo(((h - mt(6)) / mt(4) - %min(caja(2) : caja(4))) / py1 + 1e-9);
  if not ((u1 - u0 + 1) * (v1 - v0 + 1) <= MAXTESELAS) or %abs(u0) > 1e8 or %abs(v0) > 1e8;
    falla('~patron con demasiadas teselas unas encima de otras: no soportado');
    return;
  endif;
  trozo = reservaCeros(aEnt64(w) * h : 16);
  foAnt = pForma;
  if foAnt <> *null;
    forma = reservaCeros(aEnt64(w) * h : 4);
  endif;
  if trozo = *null or (foAnt <> *null and forma = *null);
    falla('no hay memoria para un patron');
    libera(trozo);
    libera(forma);
    return;
  endif;
  todo(3) = w;
  todo(4) = h;
  capa = pCapa;
  wAn = ancho;
  hAn = alto;
  fiAn = finoPix;
  pCapa = trozo;
  pForma = forma;
  ancho = w;
  alto = h;
  finoPix = fino;
  cobAn = pCob;                  // las filas de trabajo, del ancho de la capa
  filAn = pFila;
  pCob = reservaCeros(ancho + 2 : 4);
  pFila = reservaCeros(ancho + 2 : 16);
  if pCob = *null or pFila = *null;
    falla('no hay memoria para un patron');
  else;
    losas(pat : pMt : pCaja : px1 : py1 : %addr(todo) : %int(u0) : %int(u1) : %int(v0) : %int(v1) : datos : tam : recursos : prof);
  endif;
  libera(pCob);
  libera(pFila);
  pCob = cobAn;
  pFila = filAn;
  pCapa = capa;
  pForma = foAnt;
  ancho = wAn;
  alto = hAn;
  finoPix = fiAn;
  if pError = *null;
    pCdSuma = reservaCeros(aEnt64(w + 1) * (h + 1) : 32);
    pCdForma = *null;
    if forma <> *null;
      pCdForma = reservaCeros(aEnt64(w + 1) * (h + 1) : 8);
    endif;
    if pCdSuma = *null or (forma <> *null and pCdForma = *null);
      falla('no hay memoria para un patron');
      libera(pCdSuma);
      libera(pCdForma);
      pCdSuma = *null;
      pCdForma = *null;
    endif;
  else;
    pCdSuma = *null;             // las de un mosaico de dentro
    pCdForma = *null;
  endif;
  if pCdSuma = *null;
    libera(trozo);
    libera(forma);
    return;
  endif;
  for y = 0 to h - 1;
    pO = trozo + aEnt64(y) * w * 16;
    pS = pCdSuma + (aEnt64(y + 1) * (w + 1) + 1) * 32;
    ac(1) = 0;
    ac(2) = 0;
    ac(3) = 0;
    ac(4) = 0;
    for x = 1 to w;
      sumaPunto(pS : pS - aEnt64(w + 1) * 32 : %addr(ac) : pO);
      pO = pO + 16;
      pS = pS + 32;
    endfor;
    if forma <> *null;
      sumaForma(pCdForma + aEnt64(y + 1) * (w + 1) * 8 : w : forma + aEnt64(y) * w * 4);
    endif;
  endfor;
  libera(trozo);
  libera(forma);
end-proc;

// Lo que hace falta para llenar la capa, que solo leen los hilos
dcl-s cdUx     float(8);         // un pixel a la derecha o abajo, en puntos del trozo; y el (0, 0)
dcl-s cdUy     float(8);
dcl-s cdVx     float(8);
dcl-s cdVy     float(8);
dcl-s cdU0     float(8);
dcl-s cdV0     float(8);
dcl-s cdDu     float(8);         // lados de la caja
dcl-s cdDv     float(8);
dcl-s cdPartes int(10);          // cajas por lado de cada pixel: 3 si esta girado
dcl-s cdLisa   ind;              // un solo color
dcl-s cdTinte  float(8) dim(4);
dcl-s cdX0     int(10);
dcl-s cdX1     int(10);

dcl-proc cdFilas;                // hilo
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s pO pointer;
  dcl-s o  float(4) dim(4) based(pO);
  dcl-s pF pointer;
  dcl-s fo float(4) dim(1) based(pF);
  dcl-s af float(8) inz(0);
  dcl-s ac float(8) dim(4);
  dcl-s u  float(8);
  dcl-s v  float(8);
  dcl-s f  int(10);
  dcl-s i  int(10);
  dcl-s j  int(10);
  dcl-s c  int(10);
  dcl-s x  int(10);
  dcl-s y  int(10);
  if cdLisa;
    cdEn(cdW : cdH : 1.0 / cdW / cdH : %addr(ac));
    if pCdForma <> *null;
      af = cfEn(cdW : cdH) / cdW / cdH;
    endif;
  endif;
  dow *on;
    f = siguienteFila();
    if f < 0;
      leave;
    endif;
    for y = f to %min(f + rpGrano : rpFin) - 1;
      capaMarca(pCapa : y : cdX0 : cdX1);
      pO = pCapa + (aEnt64(y) * ancho + cdX0) * 16;
      if pCdForma <> *null;
        pF = pForma + aEnt64(y) * ancho * 4;
        for x = cdX0 to cdX1 - 1;
          if not cdLisa;
            af = 0;
            for i = 1 to cdPartes;
              for j = 1 to cdPartes;
                u = x + (i - 0.5) / cdPartes;
                v = y + (j - 0.5) / cdPartes;
                af += cfCaja(u * cdUx + v * cdVx + cdU0 : u * cdUy + v * cdVy + cdV0 : cdDu : cdDv) / (cdPartes * cdPartes);
              endfor;
            endfor;
          endif;
          fo(x + 1) = entre(af : 0 : 1);
        endfor;
      endif;
      for x = cdX0 to cdX1 - 1;
        if not cdLisa;
          ac(1) = 0;
          ac(2) = 0;
          ac(3) = 0;
          ac(4) = 0;
          for i = 1 to cdPartes;
            for j = 1 to cdPartes;
              u = x + (i - 0.5) / cdPartes;
              v = y + (j - 0.5) / cdPartes;
              cdCaja(u * cdUx + v * cdVx + cdU0 : u * cdUy + v * cdVy + cdV0 : cdDu : cdDv : 1.0 / (cdPartes * cdPartes)
                     : %addr(ac));
            endfor;
          endfor;
        endif;
        for c = 1 to 4;
          o(c) = entre(ac(c) : 0 : 1) * cdTinte(c);
        endfor;
        pO = pO + 16;
      endfor;
    endfor;
  enddo;
  return *null;
end-proc;

// Llena la capa del patron en el rectangulo pVisto. Como losas, con el estado de partida del patron ya puesto.
dcl-proc celdilla;
  dcl-pi *n;
    pat      int(20) value;
    pM       pointer value;
    pInv     pointer value;
    pCaja    pointer value;
    px1      float(8) value;
    py1      float(8) value;
    pVisto   pointer value;
    datos    pointer value;
    tam      int(20) value;
    recursos int(20) value;
    prof     int(10) value;
  end-pi;
  dcl-s tinte float(8) dim(4);       // en cdTinte no: el dibujo de la celda puede llevar otra dentro
  dcl-s m     float(8) dim(6) based(pM);
  dcl-s inv   float(8) dim(6) based(pInv);
  dcl-s caja  float(8) dim(4) based(pCaja);
  dcl-s r     int(10) dim(4) based(pVisto);
  dcl-s mt    float(8) dim(6);
  dcl-s color float(8) dim(3);
  dcl-s largo float(8);          // lo que mide el trozo, y donde empieza
  dcl-s alta  float(8);
  dcl-s x0    float(8);
  dcl-s y0    float(8);
  dcl-s fino  float(8);
  dcl-s w     int(10);
  dcl-s h     int(10);
  dcl-s a     float(8);
  dcl-s b     float(8);
  dcl-s i     int(10);
  dcl-s c     int(10);
  dcl-s suya  ind;               // las sumas no se guardan
  largo = px1;
  alta = py1;
  x0 = %min(caja(1) : caja(3));
  y0 = %min(caja(2) : caja(4));
  suya = *off;
  if px1 * %sqrt(m(1) * m(1) + m(2) * m(2)) * CD_AMPLIA > CD_MAX;
    suya = cdVentana(px1 : inv(5) : inv(1) : inv(3) : pVisto : x0 : largo);
  endif;
  if py1 * %sqrt(m(3) * m(3) + m(4) * m(4)) * CD_AMPLIA > CD_MAX;
    suya = cdVentana(py1 : inv(6) : inv(2) : inv(4) : pVisto : y0 : alta) or suya;
  endif;
  a = largo * %sqrt(m(1) * m(1) + m(2) * m(2));
  b = alta * %sqrt(m(3) * m(3) + m(4) * m(4));
  w = %int(entre(cTecho(a * CD_AMPLIA) : CD_MIN : CD_MAX));
  h = %int(entre(cTecho(b * CD_AMPLIA) : CD_MIN : CD_MAX));
  fino = entre(%sqrt((w / a) * (h / b)) : 1 : %max(w : h));      // lo mas fino que se ve es un pixel de los de fuera
  mt(1) = w / largo;
  mt(4) = h / alta;
  mt(5) = -x0 * mt(1);
  mt(6) = -y0 * mt(4);
  for c = 1 to 3;
    tinte(c) = 1;
    color(c) = 0;
  endfor;
  tinte(4) = 1;
  if sinColor;
    copia(%addr(color) : %addr(g) + G_RELL * 8 : 24);
    if dato(recursos : '/XObject') < 0 and dato(recursos : '/Shading') < 0 and dato(recursos : '/Pattern') < 0;
      for c = 1 to 3;            // de un solo color: en blanco, y se tine al ponerla
        tinte(c) = color(c);
        color(c) = -1;
        g(G_RELL + c) = 1;
        g(G_TRAZ + c) = 1;
      endfor;
    endif;
  endif;
  pCdSuma = *null;
  pCdForma = *null;
  for i = 1 to %si(suya : 0 : CD_HUECOS);
    if cgSuma(i) <> *null and cgPat(i) = pat and cgRec(i) = recursos and cgW(i) = w and cgH(i) = h and cgFino(i) = fino
       and cgR(i) = color(1) and cgG(i) = color(2) and cgB(i) = color(3) and (cgForma(i) = *null) = (pForma = *null);
      pCdSuma = cgSuma(i);
      pCdForma = cgForma(i);
      leave;
    endif;
  endfor;
  if pCdSuma = *null;
    trozoSuma(pat : %addr(mt) : pCaja : px1 : py1 : w : h : fino : datos : tam : recursos : prof);
    if pCdSuma = *null;
      return;
    endif;
    suya = suya or aEnt64(w) * h > CD_GUARDA;
    if not suya;
      cgToca = %rem(cgToca : CD_HUECOS) + 1;
      libera(cgSuma(cgToca));
      libera(cgForma(cgToca));
      cgSuma(cgToca) = pCdSuma;
      cgForma(cgToca) = pCdForma;
      cgPat(cgToca) = pat;
      cgRec(cgToca) = recursos;
      cgW(cgToca) = w;
      cgH(cgToca) = h;
      cgFino(cgToca) = fino;
      cgR(cgToca) = color(1);
      cgG(cgToca) = color(2);
      cgB(cgToca) = color(3);
    endif;
  endif;
  copia(%addr(cdTinte) : %addr(tinte) : 32);
  cdW = w;
  cdH = h;
  // un pixel, en puntos del trozo
  cdUx = inv(1) * mt(1);
  cdUy = inv(2) * mt(4);
  cdVx = inv(3) * mt(1);
  cdVy = inv(4) * mt(4);
  cdU0 = inv(5) * mt(1) + mt(5);
  cdV0 = inv(6) * mt(4) + mt(6);
  cdPartes = %si(%min(%abs(cdUx) : %abs(cdVx)) < 0.001 * %max(%abs(cdUx) : %abs(cdVx)) : 1 : 3);
  cdDu = %max((%abs(cdUx) + %abs(cdVx)) / cdPartes : 1e-9);
  cdDv = %max((%abs(cdUy) + %abs(cdVy)) / cdPartes : 1e-9);
  // tan pequena que da igual donde caiga?
  cdLisa = cdDu * cdPartes > 16.0 * w and cdDv * cdPartes > 16.0 * h;
  cdX0 = r(1);
  cdX1 = r(3);
  lanzaObreros(%paddr(cdFilas) : r(2) : r(4) : 8 : %int(%min(aEnt64(r(4) - r(2)) * (r(3) - r(1)) / 20000 + 1 : MAXREPARTO)));
  cdFilas(*null);
  esperaObreros();
  if suya;
    libera(pCdSuma);
    libera(pCdForma);
  endif;
  pCdSuma = *null;
  pCdForma = *null;
end-proc;

dcl-proc sumaForma;              // una fila de pCdForma; delante esta la de encima
  dcl-pi *n;
    pS pointer value;
    w  int(10) value;
    pO pointer value;
  end-pi;
  dcl-s s  float(8) dim(1) based(pS);
  dcl-s pA pointer;
  dcl-s a  float(8) dim(1) based(pA);
  dcl-s o  float(4) dim(1) based(pO);
  dcl-s f  float(8) inz(0);
  dcl-s x  int(10);
  pA = pS - aEnt64(w + 1) * 8;
  for x = 1 to w;
    f += o(x);
    s(x + 1) = a(x + 1) + f;
  endfor;
end-proc;

dcl-proc sumaPunto;
  dcl-pi *n;
    pS pointer value;            // donde va la suma
    pA pointer value;            // la de encima
    pF pointer value;            // lo que va de fila
    pO pointer value;            // el color
  end-pi;
  dcl-s s float(8) dim(4) based(pS);
  dcl-s a float(8) dim(4) based(pA);
  dcl-s f float(8) dim(4) based(pF);
  dcl-s o float(4) dim(4) based(pO);
  dcl-s c int(10);
  for c = 1 to 4;
    f(c) = f(c) + o(c);
    s(c) = a(c) + f(c);
  endfor;
end-proc;
