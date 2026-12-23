**FREE
// Fiuu-Boom: el mapa cuadratico de orbita.rpgle cuando es todo lo que hace el bucle, quiza con su trampa de senos.
//
// Un lote de pixeles avanza a la par y salen de el los que acaban. Cada uno acaba de una de estas formas, y todas
// dan el estado exacto que daria la funcion:
//  - la guarda falla: se repasa el grupo desde el principio, parando donde toca. Solo se usa si el analisis ha visto
//    que el cuerpo, con la guarda fallada, lo deja todo como estaba;
//  - el estado se repite: se busca el periodo dando vueltas hasta volver al mismo sitio, bit a bit, y se dan las que
//    sobran de los ciclos enteros;
//  - ha dado todas las vueltas.
// Dentro de un grupo no se mira la guarda, solo al final. Vale porque de fuera del circulo no se vuelve: si
// r2 = x*x + y*y >= lim, el estado siguiente queda a distancia al menos m/2*r2 - |c| del origen, con m = min(k, 2), y
// eso es >= raiz(lim) y crece con r2 si lo es en el borde. coLejos guarda hasta que |c| se cumple (con margen para los
// redondeos); los pixeles con un c mayor van por el camino general.
//
// Lo que no encaje (una trampa, un c lejano, un valor raro) se devuelve en listas, para blEjecuta.

dcl-s coHay    ind dim(MAXSEG);
dcl-s coQuieto ind dim(MAXSEG);         // con la guarda fallada, y sin trampa, no cambia nada
dcl-s coLejos  float(8) dim(MAXSEG);    // el mayor |c|, al cuadrado
dcl-s coMemo   int(10) dim(MAXNOD);
dcl-s coEsc    int(10);                 // nodos: la guarda de escape y la otra, si la hay
dcl-s coOtra   int(10);

// ------------------------------------------------------------------ analisis

// El nodo i cuando la guarda de escape sale al reves de lo supuesto y la otra, como se supone. 0 = no se sabe
dcl-proc coFalla;
  dcl-pi *n int(10);
    i int(10) value;
  end-pi;
  dcl-s a int(10);
  dcl-s b int(10) inz(0);
  dcl-s n int(10);
  dcl-s pol int(10);
  if ndOp(i) <= N_ENT;
    return i;
  endif;
  if coMemo(i) > 0;
    return coMemo(i);
  endif;
  if ndOp(i) = N_SEL;
    n = esNGua;
    a = obSupon(ndA(i));
    if a = 0 or esNGua <> n;
      esNGua = n;
      return 0;
    endif;
    pol = esPol(ndA(i));
    if a = coEsc;
      pol = 1 - pol;
    elseif coOtra = 0 or coFalla(ndA(i)) <> coOtra;
      return 0;
    endif;
    a = coFalla(%si(pol = 1 : ndB(i) : ndC(i)));
  else;
    a = coFalla(ndA(i));
    if a = 0;
      return 0;
    endif;
    if ndB(i) > 0;
      b = coFalla(ndB(i));
      if b = 0;
        return 0;
      endif;
    endif;
    a = nodo(ndOp(i) : a : b : 0 : 0);
  endif;
  coMemo(i) = a;
  return a;
end-proc;

// Mira si con la guarda fallada no cambia nada. pCuerpo: los hond nodos del cuerpo, sin suponer; g: la guarda.
dcl-proc coMira;
  dcl-pi *n;
    s       int(10) value;
    hond    int(10) value;
    pCuerpo pointer value;
    g       int(10) value;
  end-pi;
  dcl-s cu int(10) dim(1) based(pCuerpo);
  dcl-s k  int(10);
  dcl-s a  int(10);
  coQuieto(s) = *off;
  if esNGua > 2;
    return;
  endif;
  coEsc = esGua(g);
  coOtra = 0;
  if esNGua = 2;
    coOtra = esGua(3 - g);
  endif;
  for k = 1 to MAXNOD;
    coMemo(k) = 0;
  endfor;
  for k = 1 to hond;
    a = coFalla(cu(k));
    if a = 0 or ndOp(a) <> N_ENT or ndA(a) <> k;
      return;
    endif;
  endfor;
  coQuieto(s) = *on;
end-proc;

dcl-proc coAnaliza;                     // al final de obAnaliza
  dcl-pi *n;
    s int(10) value;
  end-pi;
  dcl-s k int(10);
  dcl-s m float(8);
  dcl-s r float(8);
  coHay(s) = *off;
  if not obHay(s) or not obCuad(s) or obNGua(s) > 0 or sgNCod(s + MAXSEG) > 0 or sgVeces(s) < 64
     or (obTr(s) = 0 and not coQuieto(s)) or not (obLim(s) > 0 and obLim(s) < 1000000.0);
    return;
  endif;
  for k = 1 to sgHond(s);
    if sgClase((s - 1) * 104 + k) = 2 and k <> obX(s) and k <> obY(s);
      return;
    endif;
  endfor;
  m = %min(obK(s) : 2) / 2;
  r = %sqrt(obLim(s));
  coLejos(s) = m * obLim(s) - r * 1.000000001;
  if 2 * m * r < 1.000001 or coLejos(s) <= 0 or obK(s) > 1000000.0;
    return;
  endif;
  coLejos(s) = coLejos(s) * coLejos(s) * 0.999999999;
  if obTr(s) > 0 and (%abs(obTrKa(s)) + %abs(obTrKb(s))) * r > 900000000.0;
    return;                             // los senos aproximados no llegan
  endif;
  coHay(s) = *on;
end-proc;

// ------------------------------------------------------------------ ejecucion

dcl-proc coPaso inline;                 // una vuelta de un pixel
  dcl-pi *n;
    forma int(10) value;
    x  float(8);
    y  float(8);
    cx float(8) value;
    cy float(8) value;
    k  float(8) value;
  end-pi;
  dcl-s xx float(8);
  dcl-s yy float(8);
  dcl-s p  float(8);
  dcl-s s  float(8);
  xx = x * x;
  yy = y * y;
  p = %si(%bitand(forma : 2) > 0 : %abs(x) : x) * %si(%bitand(forma : 4) > 0 : %abs(y) : y);
  p = p * k;
  s = xx - yy;
  if %bitand(forma : 1) > 0;
    s = %abs(s);
  endif;
  x = s + cx;
  y = p + cy;
end-proc;

dcl-proc coDentro inline;               // pasa la guarda?
  dcl-pi *n ind;
    forma int(10) value;
    x   float(8) value;
    y   float(8) value;
    lim float(8) value;
  end-pi;
  dcl-s xx float(8);
  dcl-s yy float(8);
  xx = x * x;
  yy = y * y;
  xx = xx + yy;
  return %si(%bitand(forma : 8) > 0 : xx <= lim : xx < lim);
end-proc;

// Las n primeras vueltas de una tanda, en su sitio; el que falla la guarda se queda quieto. pC: cuantas da cada uno
dcl-proc coEmpieza inline;
  dcl-pi *n;
    forma int(10) value;                // con la igualdad de la guarda aparte, en igual
    igual ind value;
    pX  pointer value;
    pY  pointer value;
    pCx pointer value;
    pCy pointer value;
    pC  pointer value;
    k   float(8) value;
    lim float(8) value;
    n   int(10) value;
  end-pi;
  dcl-s ex float(8) dim(TANDA) based(pX);
  dcl-s ey float(8) dim(TANDA) based(pY);
  dcl-s cx float(8) dim(TANDA) based(pCx);
  dcl-s cy float(8) dim(TANDA) based(pCy);
  dcl-s c  float(8) dim(TANDA) based(pC);
  dcl-s x  float(8) dim(ANCHOB);
  dcl-s y  float(8) dim(ANCHOB);
  dcl-s da float(8) dim(ANCHOB);
  dcl-s xx float(8);
  dcl-s yy float(8);
  dcl-s s  float(8);
  dcl-s p  float(8);
  dcl-s d  float(8);
  dcl-s b  int(10);
  dcl-s i  int(10);
  dcl-s v  int(10);
  dcl-s u  int(10);
  for b = 0 to TANDA - ANCHOB by ANCHOB;
    for i = 1 to ANCHOB;
      x(i) = ex(b + i);
      y(i) = ey(b + i);
      da(i) = 0;
    endfor;
    v = 0;
    dow v < n;
      for u = v to %min(v + 4 : n) - 1;
        for i = 1 to ANCHOB;
          xx = x(i) * x(i);
          yy = y(i) * y(i);
          s = xx + yy;
          p = %si(%bitand(forma : 2) > 0 : %abs(x(i)) : x(i)) * %si(%bitand(forma : 4) > 0 : %abs(y(i)) : y(i));
          p = p * k;
          d = xx - yy;
          if %bitand(forma : 1) > 0;
            d = %abs(d);
          endif;
          d = d + cx(b + i);
          p = p + cy(b + i);
          if igual;
            x(i) = %si(s <= lim : d : x(i));
            y(i) = %si(s <= lim : p : y(i));
            da(i) = da(i) + %si(s <= lim : 1.0 : 0.0);
          else;
            x(i) = %si(s < lim : d : x(i));
            y(i) = %si(s < lim : p : y(i));
            da(i) = da(i) + %si(s < lim : 1.0 : 0.0);
          endif;
        endfor;
      endfor;
      v = u;
      s = 0;
      for i = 1 to ANCHOB;
        s = %si(da(i) > s : da(i) : s);
      endfor;
      if s < v;                         // ya estan todos quietos
        leave;
      endif;
    enddo;
    for i = 1 to ANCHOB;
      ex(b + i) = x(i);
      ey(b + i) = y(i);
      c(b + i) = da(i);
    endfor;
  endfor;
end-proc;

// n vueltas (par) de los pixeles [desde, hasta), de an en an. En ve, los que han pasado en alguna vuelta par por
// la x guardada en gx; en ma, los que al final no pasan la guarda.
dcl-proc coGira inline;
  dcl-pi *n;
    forma int(10) value;
    an    int(10) value;
    igual ind value;
    pX  pointer value;
    pY  pointer value;
    pCx pointer value;
    pCy pointer value;
    pGx pointer value;
    pNx pointer value;
    pNy pointer value;
    pVe pointer value;
    pMa pointer value;
    k   float(8) value;
    lim float(8) value;
    n   int(10) value;
    desde int(10) value;
    hasta int(10) value;
  end-pi;
  dcl-s ex float(8) dim(1) based(pX);
  dcl-s ey float(8) dim(1) based(pY);
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  dcl-s gx float(8) dim(1) based(pGx);
  dcl-s nx float(8) dim(1) based(pNx);
  dcl-s ny float(8) dim(1) based(pNy);
  dcl-s ve int(20) dim(1) based(pVe);
  dcl-s ma int(20) dim(1) based(pMa);
  dcl-s x  float(8) dim(ANCHOB);
  dcl-s y  float(8) dim(ANCHOB);
  dcl-s w  int(20) dim(ANCHOB);
  dcl-s xx float(8);
  dcl-s yy float(8);
  dcl-s s  float(8);
  dcl-s p  float(8);
  dcl-s b  int(10);
  dcl-s i  int(10);
  dcl-s v  int(10);
  dcl-s u  int(10);
  for b = desde to hasta - 1 by an;
    for i = 1 to an;
      x(i) = ex(b + i);
      y(i) = ey(b + i);
      w(i) = 0;
    endfor;
    for v = 2 to n by 2;
      for u = 1 to 2;
        for i = 1 to an;
          xx = x(i) * x(i);
          yy = y(i) * y(i);
          p = %si(%bitand(forma : 2) > 0 : %abs(x(i)) : x(i)) * %si(%bitand(forma : 4) > 0 : %abs(y(i)) : y(i));
          p = p * k;
          s = xx - yy;
          if %bitand(forma : 1) > 0;
            s = %abs(s);
          endif;
          x(i) = s + cx(b + i);
          y(i) = p + cy(b + i);
        endfor;
      endfor;
      for i = 1 to an;
        w(i) = %bitor(w(i) : %si(x(i) = gx(b + i) : -1 : 0));
      endfor;
    endfor;
    for i = 1 to an;
      nx(b + i) = x(i);
      ny(b + i) = y(i);
      ve(b + i) = w(i);
      xx = x(i) * x(i);
      yy = y(i) * y(i);
      s = xx + yy;
      if igual;
        ma(b + i) = %si(s <= lim : 0 : -1);
      else;
        ma(b + i) = %si(s < lim : 0 : -1);
      endif;
    endfor;
  endfor;
end-proc;

// Lo mismo con la trampa: en ma, ademas, los que en alguna vuelta no quedan claramente fuera de ella (ver obSenos).
// ve apunta el estado entero, no solo la x, y si todos los de un bloque vuelven al guardado se deja ahi: ve lleva
// entonces en cuantas vueltas, con signo menos, volvio por primera vez cada uno; y 0 si no ha vuelto.
dcl-proc coGiraTr inline;
  dcl-pi *n;
    forma int(10) value;
    antes ind value;                    // la trampa se mira antes de la vuelta, o despues
    igual ind value;
    pX  pointer value;
    pY  pointer value;
    pCx pointer value;
    pCy pointer value;
    pGx pointer value;
    pGy pointer value;
    pNx pointer value;
    pNy pointer value;
    pVe pointer value;
    pMa pointer value;
    k   float(8) value;
    lim float(8) value;
    ka  float(8) value;                 // sen(ka*x) * sen(kb*y), por sg, contra u
    kb  float(8) value;
    sg  float(8) value;
    tu  float(8) value;
    n   int(10) value;
    hasta int(10) value;
  end-pi;
  dcl-c AN 8;
  dcl-s ex float(8) dim(1) based(pX);
  dcl-s ey float(8) dim(1) based(pY);
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  dcl-s gx float(8) dim(1) based(pGx);
  dcl-s gy float(8) dim(1) based(pGy);
  dcl-s nx float(8) dim(1) based(pNx);
  dcl-s ny float(8) dim(1) based(pNy);
  dcl-s ve int(20) dim(1) based(pVe);
  dcl-s ma int(20) dim(1) based(pMa);
  dcl-s x  float(8) dim(AN);
  dcl-s y  float(8) dim(AN);
  dcl-s m  float(8) dim(AN);            // el mayor producto de senos, con su signo
  dcl-s w  int(20) dim(AN);             // -1 desde que vuelve
  dcl-s c  int(20) dim(AN);             // vueltas en que ya habia vuelto, en negativo
  dcl-s xx float(8);
  dcl-s yy float(8);
  dcl-s s  float(8);
  dcl-s p  float(8);
  dcl-s b  int(10);
  dcl-s i  int(10);
  dcl-s v  int(10);
  dcl-s faltan int(20);
  dcl-s q  int(20);
  for b = 0 to hasta - 1 by AN;
    for i = 1 to AN;
      x(i) = ex(b + i);
      y(i) = ey(b + i);
      m(i) = -4;
      w(i) = 0;
      c(i) = 0;
    endfor;
    v = 0;
    faltan = 1;
    dow v < n and faltan <> 0;
      v += 1;
      if antes;
        for i = 1 to AN;
          s = sg * obSeno(x(i) * ka) * obSeno(y(i) * kb);
          if ES_ARM = 1;
            m(i) = cMayor(m(i) : s);
          else;
            m(i) = %si(s > m(i) : s : m(i));
          endif;
        endfor;
      endif;
      for i = 1 to AN;
        xx = x(i) * x(i);
        yy = y(i) * y(i);
        p = %si(%bitand(forma : 2) > 0 : %abs(x(i)) : x(i)) * %si(%bitand(forma : 4) > 0 : %abs(y(i)) : y(i));
        p = p * k;
        s = xx - yy;
        if %bitand(forma : 1) > 0;
          s = %abs(s);
        endif;
        x(i) = s + cx(b + i);
        y(i) = p + cy(b + i);
      endfor;
      if not antes;
        for i = 1 to AN;
          s = sg * obSeno(x(i) * ka) * obSeno(y(i) * kb);
          if ES_ARM = 1;
            m(i) = cMayor(m(i) : s);
          else;
            m(i) = %si(s > m(i) : s : m(i));
          endif;
        endfor;
      endif;
      faltan = 0;
      for i = 1 to AN;
        q = %bitand(%si(x(i) = gx(b + i) : -1 : 0) : %si(y(i) = gy(b + i) : -1 : 0));
        w(i) = %bitor(w(i) : q);
        c(i) = c(i) + w(i);
        faltan = %bitor(faltan : %bitnot(w(i)));
      endfor;
    enddo;
    for i = 1 to AN;
      nx(b + i) = x(i);
      ny(b + i) = y(i);
      ve(b + i) = %si(w(i) <> 0 : -(v + 1 + c(i)) : 0);
      xx = x(i) * x(i);
      yy = y(i) * y(i);
      s = xx + yy;
      if igual;
        ma(b + i) = %si(s <= lim : 0 : -1);
      else;
        ma(b + i) = %si(s < lim : 0 : -1);
      endif;
      ma(b + i) = %bitor(ma(b + i) : %si(m(i) < tu : 0 : -1));
    endfor;
  endfor;
end-proc;

// Sitios de un bloque de trabajo: arrays de 4096 numeros, sin alinear unos con otros para que quepan a la vez en la
// memoria rapida
dcl-c CO_X  0;
dcl-c CO_Y  33856;
dcl-c CO_NX 67712;
dcl-c CO_NY 101568;
dcl-c CO_CX 135424;
dcl-c CO_CY 169280;
dcl-c CO_GX 203136;                     // estado guardado
dcl-c CO_GY 236992;
dcl-c CO_VE 270848;
dcl-c CO_MA 304704;
dcl-c CO_C  338560;

// n vueltas de los pixeles [0, nV) de un lote con la rutina de su forma; o, si n es negativo, las -n primeras de
// una tanda (en pNx y pNy van entonces cx y cy, y en pB, donde dejar las cuentas).
dcl-proc coGrupo;
  dcl-pi *n;
    s  int(10) value;
    pX pointer value;
    pY pointer value;
    pNx pointer value;
    pNy pointer value;
    pB pointer value;
    n  int(10) value;
    nV int(10) value;
  end-pi;
  dcl-s igual ind;
  dcl-s enteros int(10);
  dcl-s ka float(8);
  dcl-s kb float(8);
  dcl-s sg float(8);
  igual = %bitand(obForma(s) : 8) > 0;
  enteros = 0;
  if %rem(nV : ANCHOB) = 0 or %rem(nV : ANCHOB) > 8;
    enteros = %div(nV + ANCHOB - 1 : ANCHOB) * ANCHOB;
  else;
    enteros = nV - %rem(nV : ANCHOB);
  endif;
  if obTr(s) > 0;
    sg = %si(obTrMas(s) : -1 : 1);
    ka = %si(obTrA(s) = obX(s) : obTrKa(s) : obTrKb(s));
    kb = %si(obTrA(s) = obX(s) : obTrKb(s) : obTrKa(s));
  endif;
/copy coforma.rpgle $F=0
/copy coforma.rpgle $F=1
/copy coforma.rpgle $F=2
/copy coforma.rpgle $F=3
/copy coforma.rpgle $F=4
/copy coforma.rpgle $F=5
/copy coforma.rpgle $F=6
/copy coforma.rpgle $F=7
end-proc;

// Pone el estado x, y y suma v vueltas a los contadores del pixel p del lote
dcl-proc coDeja;
  dcl-pi *n;
    s    int(10) value;
    pTab pointer value;
    p    int(10) value;
    x    float(8) value;
    y    float(8) value;
    v    int(10) value;
  end-pi;
  dcl-s pA pointer;
  dcl-s a  float(8) dim(1) based(pA);
  dcl-s k  int(10);
  pA = blCelda(pTab : obX(s) : p);
  a(1) = x;
  pA = blCelda(pTab : obY(s) : p);
  a(1) = y;
  if v > 0;
    for k = 1 to sgHond(s);
      if sgClase((s - 1) * 104 + k) = 1;
        pA = blCelda(pTab : k : p);
        a(1) = a(1) + obDelta((s - 1) * 104 + k) * v;
      endif;
    endfor;
  endif;
end-proc;

// El bucle s sobre un lote de nT tandas. Los pixeles que no se hacen aqui salen en dos listas: los que no han
// empezado, y los que se han quedado a falta de fal2 grupos de POR_VEZ vueltas. *off = no se ha tocado nada.
dcl-proc coBucle;
  dcl-pi *n ind;
    s     int(10) value;
    pTab  pointer value;
    nT    int(10) value;
    pLis  pointer value;
    n1    int(10);
    pLis2 pointer value;
    pFal2 pointer value;
    n2    int(10);
  end-pi;
  dcl-s lis  int(10) dim(1) based(pLis);
  dcl-s lis2 int(10) dim(1) based(pLis2);
  dcl-s fal2 int(10) dim(1) based(pFal2);
  dcl-s quien int(10) dim(4104);        // que pixel es cada uno de los que siguen
  dcl-s pB  pointer;
  dcl-s pX  pointer;
  dcl-s pY  pointer;
  dcl-s pNx pointer;
  dcl-s pNy pointer;
  dcl-s x   float(8) dim(4096) based(pX);
  dcl-s y   float(8) dim(4096) based(pY);
  dcl-s nx  float(8) dim(4096) based(pNx);
  dcl-s ny  float(8) dim(4096) based(pNy);
  dcl-s cx  float(8) dim(4096) based(pB + CO_CX);
  dcl-s cy  float(8) dim(4096) based(pB + CO_CY);
  dcl-s gx  float(8) dim(4096) based(pB + CO_GX);
  dcl-s gy  float(8) dim(4096) based(pB + CO_GY);
  dcl-s ve  int(20) dim(4096) based(pB + CO_VE);
  dcl-s ma  int(20) dim(4096) based(pB + CO_MA);
  dcl-s c   float(8) dim(4096) based(pB + CO_C);
  dcl-s pA1 pointer;
  dcl-s pA2 pointer;
  dcl-s pA3 pointer;
  dcl-s pA4 pointer;
  dcl-s a1  float(8) dim(TANDA) based(pA1);
  dcl-s a2  float(8) dim(TANDA) based(pA2);
  dcl-s a3  float(8) dim(TANDA) based(pA3);
  dcl-s a4  float(8) dim(TANDA) based(pA4);
  dcl-s nV  int(10) inz(0);
  dcl-s todas int(10);                  // vueltas del bucle
  dcl-s ini int(10) inz(0);             // las que se dan al empezar: ya estan en los contadores
  dcl-s e   int(10);                    // las dadas
  dcl-s n   int(10);
  dcl-s marca int(10);                  // las que llevaba el estado guardado
  dcl-s f   int(10);
  dcl-s k   float(8);
  dcl-s lim float(8);
  dcl-s u   float(8);
  dcl-s v   float(8);
  dcl-s lejos float(8);
  dcl-s forma int(10);
  dcl-s dt  float(8);
  dcl-s malos int(20) inz(0);
  dcl-s flag int(20);
  dcl-s t   int(10);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s l   int(10);
  dcl-s b   int(10);
  dcl-s o   int(10);
  dcl-s p   int(10);
  dcl-s r   int(10);
  dcl-s sale ind;
  n1 = 0;
  n2 = 0;
  if not obEnteros(s : pTab : nT);
    return *off;
  endif;
  for t = 0 to nT - 1;                  // ningun numero raro ni enorme
    pA1 = blCelda(pTab : obX(s) : t * TANDA + 1);
    pA2 = blCelda(pTab : obY(s) : t * TANDA + 1);
    pA3 = blCelda(pTab : obCx(s) : t * TANDA + 1);
    pA4 = blCelda(pTab : obCy(s) : t * TANDA + 1);
    for i = 1 to TANDA;
      u = %abs(a1(i)) + %abs(a2(i));
      v = %abs(a3(i)) + %abs(a4(i));
      u = u + v;
      malos += %si(u < 1000000.0 : 0 : 1);
    endfor;
  endfor;
  if malos > 0;
    return *off;
  endif;
  pB = tomaBloque();
  if pB = *null;
    return *off;
  endif;
  forma = obForma(s);
  k = obK(s);
  lim = obLim(s);
  todas = sgVeces(s);
  n = 16 + %rem(todas : POR_VEZ);
  for t = 0 to nT - 1;
    o = t * TANDA;
    pA1 = blCelda(pTab : obX(s) : o + 1);
    pA2 = blCelda(pTab : obY(s) : o + 1);
    pA3 = blCelda(pTab : obCx(s) : o + 1);
    pA4 = blCelda(pTab : obCy(s) : o + 1);
    if obTr(s) = 0;
      coGrupo(s : pA1 : pA2 : pA3 : pA4 : pB + CO_C : -n : 0);
      ini = n;
      pX = pB + CO_C;
      for l = 1 to sgHond(s);
        if sgClase((s - 1) * 104 + l) = 1;
          pY = blCelda(pTab : l : o + 1);
          dt = obDelta((s - 1) * 104 + l);
          for i = 1 to TANDA;
            y(i) = y(i) + x(i) * dt;
          endfor;
        endif;
      endfor;
      for i = 1 to TANDA;               // siguen los que las han dado todas
        ma(i) = %si(c(i) = n : 1 : 0);
      endfor;
    else;
      // los que ya no pasan la guarda se quedan como estan, si no caen en la trampa
      for i = 1 to TANDA;
        ve(i) = 0;
      endfor;
      if coQuieto(s) and obTr(s) = 1;
        obTandaSenos(pB + CO_VE : pTab : s : o);
      endif;
      for i = 1 to TANDA;
        u = a1(i) * a1(i);
        v = a2(i) * a2(i);
        u = u + v;
        ma(i) = %si(%si(%bitand(forma : 8) > 0 : u <= lim : u < lim) : 1 : 0);
      endfor;
      for i = 1 to TANDA;
        lis(n1 + 1) = o + i;
        n1 += %si(ma(i) = 0 and (ve(i) <> 0 or not coQuieto(s) or obTr(s) = 2) : 1 : 0);
      endfor;
    endif;
    pX = pB + CO_X;
    pY = pB + CO_Y;
    for i = 1 to TANDA;
      if ma(i) = 0;
        iter;
      endif;
      u = a3(i) * a3(i);
      v = a4(i) * a4(i);
      lejos = u + v;
      if lejos < coLejos(s);
        nV += 1;
        quien(nV) = o + i;
        x(nV) = a1(i);
        y(nV) = a2(i);
        cx(nV) = a3(i);
        cy(nV) = a4(i);
      elseif ini > 0;
        n2 += 1;
        lis2(n2) = o + i;
        fal2(n2) = %div(todas - ini : POR_VEZ);
      else;
        n1 += 1;
        lis(n1) = o + i;
      endif;
    endfor;
  endfor;
  pX = pB + CO_X;
  pY = pB + CO_Y;
  pNx = pB + CO_NX;
  pNy = pB + CO_NY;
  e = ini;
  marca = e;
  copia(pB + CO_GX : pX : nV * 8);
  copia(pB + CO_GY : pY : nV * 8);
  dow nV > 0 and e < todas;
    if e > 0 or obTr(s) = 0;
      n = %min(%si(e < 256 : 16 : 32) : todas - e);
    endif;
    for l = nV + 1 to %bitand(nV + ANCHOB - 1 : -ANCHOB);      // carriles de relleno
      x(l) = x(nV);
      y(l) = y(nV);
      cx(l) = cx(nV);
      cy(l) = cy(nV);
      gx(l) = gx(nV);
      gy(l) = gy(nV);
    endfor;
    coGrupo(s : pX : pY : pNx : pNy : pB : n : nV);
    for b = %div(nV - 1 : 8) * 8 downto 0 by 8;
      flag = 0;
      for i = 1 to 8;
        flag = %bitor(flag : %bitor(ve(b + i) : ma(b + i)));
      endfor;
      if flag = 0;
        iter;
      endif;
      for l = %min(b + 8 : nV) downto b + 1;       // del ultimo al primero: el hueco se tapa con el ultimo, ya visto
        sale = *off;
        if ma(l) <> 0;
          sale = *on;
          u = x(l);
          v = y(l);
          i = 0;
          if obTr(s) = 0;               // se escapa en este grupo: donde?
            dow i < n and coDentro(forma : u : v : lim);
              coPaso(forma : u : v : cx(l) : cy(l) : k);
              i += 1;
            enddo;
          endif;
          if obTr(s) = 0 and not coDentro(forma : u : v : lim);
            coDeja(s : pTab : quien(l) : u : v : e - ini + i);
          else;
            coDeja(s : pTab : quien(l) : x(l) : y(l) : e - ini);
            if e > 0;
              n2 += 1;
              lis2(n2) = quien(l);
              fal2(n2) = %div(todas - e : POR_VEZ);
            else;
              n1 += 1;
              lis(n1) = quien(l);
            endif;
          endif;
        elseif ve(l) <> 0;
          // vueltas para volver al mismo sitio, como mucho las dadas desde que se guardo; y las que falten
          u = nx(l);
          v = ny(l);
          r = todas - e;
          p = 0;
          if obTr(s) > 0;
            p = -ve(l) + e - marca;
            u = gx(l);
            v = gy(l);
            r = todas - marca;
          else;
            r = r - n;
            i = 0;
            dow p = 0 and i < e + n - marca;
              coPaso(forma : u : v : cx(l) : cy(l) : k);
              i += 1;
              if u = nx(l) and v = ny(l);
                p = i;
              endif;
            enddo;
          endif;
          if p > 0;
            sale = *on;
            for i = 1 to %rem(r : p);
              coPaso(forma : u : v : cx(l) : cy(l) : k);
            endfor;
            coDeja(s : pTab : quien(l) : u : v : todas - ini);
          endif;
        endif;
        if sale;
          if l < nV;
            nx(l) = nx(nV);
            ny(l) = ny(nV);
            cx(l) = cx(nV);
            cy(l) = cy(nV);
            gx(l) = gx(nV);
            gy(l) = gy(nV);
            quien(l) = quien(nV);
          endif;
          nV -= 1;
        endif;
      endfor;
    endfor;
    pA1 = pX;
    pX = pNx;
    pNx = pA1;
    pA1 = pY;
    pY = pNy;
    pNy = pA1;
    e += n;
    if e - marca >= %max(16 : %div(e : 8));
      marca = e;
      copia(pB + CO_GX : pX : nV * 8);
      copia(pB + CO_GY : pY : nV * 8);
    endif;
  enddo;
  for l = 1 to nV;
    coDeja(s : pTab : quien(l) : x(l) : y(l) : todas - ini);
  endfor;
  dejaBloque(pB);
  return *on;
end-proc;

// Pone en pMal los pixeles de la tanda que empieza en o que no quedan claramente fuera de la trampa
dcl-proc obTandaSenos;
  dcl-pi *n;
    pMal pointer value;
    pTab pointer value;
    s    int(10) value;
    o    int(10) value;
  end-pi;
  dcl-s b int(10);
  for b = 0 to TANDA - LAN by LAN;
    obSenos(pMal + b * 8 : blCelda(pTab : obTrA(s) : o + b + 1) : obTrKa(s)
            : blCelda(pTab : obTrB(s) : o + b + 1) : obTrKb(s) : obTrU(s) : obTrMas(s) : LAN);
  endfor;
end-proc;
