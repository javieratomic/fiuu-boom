**FREE
// Fiuu-Boom: rellenos lisos en espera. Un relleno corriente (de un color, sin mascara ni modo de fusion, sobre la capa de
// la pagina) no se pinta al leerlo: se apuntan sus aristas, y se pintan todos juntos, por bandas de filas entre
// los hilos, cuando algo distinto va a tocar la capa. En cada banda van en su orden, asi que sale lo mismo.
//
// Si al acabar la pagina no se ha pintado nada mas, la capa no llega a usarse: cada banda se compone en un sitio pequeno,
// que cabe en la cache, y pasa a bytes de una vez.
//
// Quien pinte en la capa de la pagina por su cuenta llama antes a colaVuelca(). Ya lo hacen por el pintaFila,
// liVale, liCaja y lanzaObreros.

dcl-c CO_MAX  4096;          // rellenos apuntados
dcl-c CO_ARI  262144;        // aristas entre todos
dcl-c CO_UNO  16384;         // y en uno solo

dcl-s quN     int(10);
dcl-s quNAri  int(20);
dcl-s pQuAri  pointer;       // como la tabla de raTabla, del camino entero: 32 bytes por arista
dcl-s quCapA  int(20);
dcl-s quIni   int(20) dim(CO_MAX);     // su primera arista, y cuantas
dcl-s quCua   int(10) dim(CO_MAX);
dcl-s quY0    int(10) dim(CO_MAX);
dcl-s quY1    int(10) dim(CO_MAX);
dcl-s quX0    int(10) dim(CO_MAX);     // recorte
dcl-s quX1    int(10) dim(CO_MAX);
dcl-s quPar   ind dim(CO_MAX);
dcl-s quR     float(4) dim(CO_MAX);
dcl-s quG     float(4) dim(CO_MAX);
dcl-s quB     float(4) dim(CO_MAX);
dcl-s quAlfa  float(4) dim(CO_MAX);
dcl-s quDirecto ind;                   // a bytes, sin pasar por la capa
dcl-s quMal   ind;

// Apunta el relleno de las aristas que hay, en las filas [y0, y1). *off si no es de los que valen.
dcl-proc colaPon;
  dcl-pi *n ind;
    y0  int(10) value;
    y1  int(10) value;
    par ind value;
  end-pi;
  dcl-s p pointer;
  dcl-s n int(20);
  if pCapa <> liCapa or fuente <> F_LISO or g(G_FUSION) <> 0 or capaKo or oculto > 0 or reEstado > 0
     or pRecorte(nivel) <> *null or pSuave(nivel) <> *null or nAri > CO_UNO;
    return *off;
  endif;
  if quN >= CO_MAX or quNAri + nAri > CO_ARI;
    colaVuelca();
  endif;
  if quNAri + nAri > quCapA;
    n = %min(2 * (quNAri + nAri) + 1024 : CO_ARI);
    p = amplia(pQuAri : n * 32);
    if p = *null;
      return *off;
    endif;
    pQuAri = p;
    quCapA = n;
  endif;
  n = raTabla(-1 : pQuAri + quNAri * 32 : y0 * SUB : y1 * SUB : g(G_REC + 3));
  if n = 0;
    return *on;
  endif;
  quN += 1;
  quIni(quN) = quNAri;
  quCua(quN) = %int(n);
  quNAri += n;
  quY0(quN) = y0;
  quY1(quN) = y1;
  quX0(quN) = %int(g(G_REC + 1));
  quX1(quN) = %int(g(G_REC + 3));
  quPar(quN) = par;
  quR(quN) = fuR;
  quG(quN) = fuG;
  quB(quN) = fuB;
  quAlfa(quN) = fuAlfa;
  return *on;
end-proc;

// Pinta en la capa lo apuntado
dcl-proc colaVuelca;
  if quN = 0;
    return;
  endif;
  quDirecto = *off;
  colaReparte();
end-proc;

// La pagina esta leida: si todo lo que tiene esta apuntado, la deja en pImagen. *off si hay que sacarla de la capa.
dcl-proc colaAcaba;
  dcl-pi *n ind;
  end-pi;
  dcl-s y int(10);
  if quN = 0;
    return *off;
  endif;
  for y = 1 to alto;
    if liB(y) > liA(y);
      return *off;
    endif;
  endfor;
  quDirecto = *on;
  colaReparte();
  return *on;
end-proc;

dcl-proc colaReparte;
  dcl-s y0   int(10);
  dcl-s y1   int(10) inz(0);
  dcl-s i    int(10);
  dcl-s n    int(10);
  dcl-s pesa float(8) inz(0);
  y0 = alto;
  for i = 1 to quN;
    y0 = %min(y0 : quY0(i));
    y1 = %max(y1 : quY1(i));
    pesa += (quY1(i) - quY0(i)) * (200.0 + quCua(i));
  endfor;
  if quDirecto;
    y0 = 0;
    y1 = alto;
    pesa += alto * (ancho / 2.0);
  endif;
  y0 = %div(y0 : FILASB) * FILASB;               // las bandas, siempre las mismas
  n = quN;
  quN = 0;                                       // lanzaObreros no tiene que volver aqui
  quHay = n;
  quMal = *off;
  lanzaObreros(%paddr(quObrero) : y0 : y1 : FILASB : %int(%min(pesa / 40000 + 1 : MAXREPARTO)));
  quObrero(*null);
  esperaObreros();
  quNAri = 0;
  if quMal;
    falla('no hay memoria para pintar');
  endif;
end-proc;
dcl-s quHay int(10);         // cuantos estan pintando los hilos

dcl-proc quObrero;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s pT  pointer inz(*null);        // aristas de la banda
  dcl-s cap int(20) inz(0);
  dcl-s pM  pointer inz(*null);        // lo que pide raExacta
  dcl-s capM int(20) inz(0);
  dcl-s pD  pointer;
  dcl-s pC  pointer;                   // cobertura de la banda
  dcl-s pB  pointer inz(*null);        // y sus colores, si no van a la capa
  dcl-s lim int(10) dim(32);
  dcl-s f   int(10);
  dcl-s z   int(10);
  dcl-s i   int(10);
  dcl-s y   int(10);
  dcl-s y0  int(10);
  dcl-s y1  int(10);
  dcl-s a   int(10);
  dcl-s b   int(10);
  dcl-s n   int(20);
  dcl-s pF  pointer;
  pD = reservaCeros(ancho + 3 : 8);
  pC = reservaCeros(aEnt64(ancho) * FILASB + 16 : 4);
  if quDirecto;
    pB = reserva(aEnt64(ancho) * FILASB * 16);
  endif;
  if pD = *null or pC = *null or (quDirecto and pB = *null);
    libera(pD);
    libera(pC);
    libera(pB);
    quMal = *on;
    return *null;
  endif;
  dow not quMal;
    f = siguienteFila();
    if f < 0;
      leave;
    endif;
    z = %min(f + FILASB : rpFin);
    if quDirecto;
      liBlanco(pB : 0 : (z - f) * ancho);
    endif;
    for i = 1 to quHay;
      y0 = %max(f : quY0(i));
      y1 = %min(z : quY1(i));
      if y0 >= y1;
        iter;
      endif;
      if quCua(i) > cap;
        cap = quCua(i) + 256;
        libera(pT);
        pT = reserva(cap * 32);
        if pT = *null;
          quMal = *on;
          leave;
        endif;
      endif;
      n = quTabla(i : pT : y0 * SUB : y1 * SUB);
      if n = 0;
        iter;
      endif;
      if RA_SITIO + (FILASB + ancho) * 4 + n * 204 + 32 > capM;
        capM = RA_SITIO + (FILASB + ancho) * 4 + (n + 64) * 204 + 32;
        libera(pM);
        pM = reserva(capM);
        if pM = *null;
          quMal = *on;
          leave;
        endif;
      endif;
      raExacta(pT : n : y0 : y1 : quPar(i) : pM : pD : pC : %addr(lim) : 0);
      for y = y0 to y1 - 1;
        pF = pC + aEnt64(y - y0) * ancho * 4;
        a = lim((y - y0) * 2 + 1);
        b = lim((y - y0) * 2 + 2);
        if b > a;
          quCompon(i : y : pF : %max(a : quX0(i)) : %min(b : quX1(i))
                   : %si(quDirecto : pB + aEnt64(y - f) * ancho * 16 : *null));
          quLimpia(pF : a : b);
        endif;
      endfor;
    endfor;
    if quDirecto and not quMal;
      quBytes(pB : pImagen + aEnt64(f) * ancho * 3 : aEnt64(z - f) * ancho);
    endif;
  enddo;
  libera(pT);
  libera(pM);
  libera(pD);
  libera(pC);
  libera(pB);
  return *null;
end-proc;

// Las aristas del relleno i que cruzan alguna linea de [l0, l1), para raExacta. Devuelve cuantas.
dcl-proc quTabla;
  dcl-pi *n int(20);
    i  int(10) value;
    pT pointer value;
    l0 int(10) value;
    l1 int(10) value;
  end-pi;
  dcl-s pO pointer;
  dcl-s o  float(8) dim(4) based(pO);
  dcl-s oe int(10) dim(8) based(pO);
  dcl-s t  float(8) dim(4) based(pT);
  dcl-s e  int(10) dim(8) based(pT);
  dcl-s k  int(10);
  dcl-s k0 int(10);
  dcl-s k1 int(10);
  dcl-s n  int(20) inz(0);
  pO = pQuAri + quIni(i) * 32;
  for k = 1 to quCua(i);
    k0 = %max(oe(5) : l0);
    k1 = %min(oe(6) : l1);
    if k0 < k1;
      t(1) = o(1) + (k0 - oe(5)) * o(2);
      t(2) = o(2);
      e(5) = k0;
      e(6) = k1;
      e(7) = oe(7);
      pT += 32;
      n += 1;
    endif;
    pO += 32;
  endfor;
  return n;
end-proc;

dcl-proc quLimpia;
  dcl-pi *n;
    pF pointer value;
    a  int(10) value;
    z  int(10) value;
  end-pi;
  dcl-s c float(4) dim(1) based(pF);
  dcl-s x int(10);
  for x = a + 1 to z;
    c(x) = 0;
  endfor;
end-proc;

// Los pixeles [a, z) de la fila y del relleno i, con la cobertura de pF. Las cuentas son las de pintaNormal.
// pO: donde esta la fila, o *null si es en la capa.
dcl-proc quCompon;
  dcl-pi *n;
    i  int(10) value;
    y  int(10) value;
    pF pointer value;
    a  int(10) value;
    z  int(10) value;
    pO pointer value;
  end-pi;
  dcl-s c  float(4) dim(1) based(pF);
  dcl-s pP pointer;
  dcl-s p  float(4) dim(16) based(pP);
  dcl-s pB pointer;
  dcl-s d  float(4) dim(64) based(pB);
  dcl-s s  float(4) dim(4);
  dcl-s x  int(10);
  dcl-s k  int(10);
  dcl-s f  float(4);
  dcl-s me float(4);
  dcl-s al float(4);
  al = quAlfa(i);
  s(1) = quR(i);
  s(2) = quG(i);
  s(3) = quB(i);
  s(4) = 1;
  if pO = *null;
    if s(1) = 1 and s(2) = 1 and s(3) = 1;       // blanco sobre blanco, como en liPrepara
      a = %max(a : liA(y + 1));
      z = %min(z : liB(y + 1));
    endif;
    if z <= a;
      return;
    endif;
    liFila(y : a : z);
    pO = liCapa + aEnt64(y) * ancho * 16;
  endif;
  x = a;
  dow x + 16 <= z;
    pP = pF + x * 4;
    pB = pO + x * 16;
    me = UNO;
    for k = 1 to 16;
      me = %min(me : p(k));
    endfor;
    if me >= UNO and al = UNO;                   // dentro: el color y ya esta
      for k = 0 to 15;
        d(4 * k + 1) = s(1);
        d(4 * k + 2) = s(2);
        d(4 * k + 3) = s(3);
        d(4 * k + 4) = s(4);
      endfor;
    else;
      for k = 0 to 15;
        f = %min(p(k + 1) : UNO) * al;
        d(4 * k + 1) = d(4 * k + 1) * (UNO - f) + s(1) * f;
        d(4 * k + 2) = d(4 * k + 2) * (UNO - f) + s(2) * f;
        d(4 * k + 3) = d(4 * k + 3) * (UNO - f) + s(3) * f;
        d(4 * k + 4) = d(4 * k + 4) * (UNO - f) + f;
      endfor;
    endif;
    x += 16;
  enddo;
  pB = pO + x * 16;
  for x = x + 1 to z;
    f = %min(c(x) : UNO) * al;
    d(1) = d(1) * (UNO - f) + s(1) * f;
    d(2) = d(2) * (UNO - f) + s(2) * f;
    d(3) = d(3) * (UNO - f) + s(3) * f;
    d(4) = d(4) * (UNO - f) + f;
    pB += 16;
  endfor;
end-proc;

// n pixeles a bytes, como liBytes
dcl-proc quBytes;
  dcl-pi *n;
    pO pointer value;
    pD pointer value;
    n  int(20) value;
  end-pi;
  dcl-s c float(4) dim(1) based(pO);
  dcl-s d uns(3) dim(1) based(pD);
  dcl-s i int(20);
  dcl-s m float(4) inz(0.5);
  for i = 0 to n - 1;
    d(3 * i + 1) = %int(c(4 * i + 1) * 255 + m);
    d(3 * i + 2) = %int(c(4 * i + 2) * 255 + m);
    d(3 * i + 3) = %int(c(4 * i + 3) * 255 + m);
  endfor;
end-proc;
