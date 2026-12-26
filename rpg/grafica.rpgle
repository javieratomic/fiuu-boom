**FREE
// Fiuu-Boom: las rondas de ps.rpgle, a medias entre el procesador y la grafica.
//
// Los hilos de siempre cogen pixeles por el principio; un hilo mas, el que habla con la grafica, coge trozos por el
// final. Antes y despues de las rondas manda el interprete de siempre: la grafica solo recibe x e y enteros y los
// devuelve, y sus cuentas son enteras y exactas, asi que da lo mismo quien haga cada pixel. Mientras la grafica se
// prepara, los demas ya van dibujando. Cuando no quedan pixeles sin dar, los hilos libres hacen tambien los que tiene
// ella a medias: si tarda, falla o se cuelga, nadie la espera, y lo que devuelva tarde se tira.
//
// metal_$SO.rpgle es quien habla con la grafica: gpAbre, gpMemoria, gpManda y gpEspera. Donde no la hay, HAY_GRAFICA es 0.

dcl-c GR_CUENTAS 20000000000;   // rondas por pixeles para que valga la pena
dcl-c GR_TROZO   65536;         // pixeles de cada encargo, como mucho
dcl-c GR_MINTROZO 4096;
dcl-c GR_PLAZAS  2;             // encargos a la vez: mientras hace uno, aqui se prepara el otro
dcl-c GR_DATOS   24;            // enteros por tramo de rondas: clase, donde empieza, cuantas, modulo, inverso, y las
                                // cuentas de entrada (6) y de salida (8)
dcl-c GR_MAXTRAMOS 64;
dcl-c GR_LLANAS  500;          // rondas mod p sin plegar, que alli son lentas: pocas

dcl-s grCond  int(20) dim(16);  // se avisa cuando cambia algo de lo que sigue, que se toca con «cierre» echado
dcl-s grVive  ind;              // el hilo existe
dcl-s grOrden int(10);          // 0 = espera, 1 = a trabajar
dcl-s grFin   ind;              // la pagina ya no le necesita
dcl-s grDentro ind;             // esta usando el programa o la pagina: no se puede soltar nada
dcl-s grHubo  ind;              // se ha llegado a crear: el proceso acaba sin despedirse de Metal
dcl-s grEst   int(10) dim(GR_PLAZAS);   // 0 libre, 1 en la grafica, 2 pasandolo a la pagina
dcl-s grBase  int(20) dim(GR_PLAZAS);   // que pixeles son
dcl-s grCuan  int(10) dim(GR_PLAZAS);
dcl-s grRobo  int(10) dim(GR_PLAZAS);   // los que ha empezado ya otro hilo, por si acaso
dcl-s grFalta int(10) dim(GR_PLAZAS);   // y los que esos hilos aun no han acabado

// Se va a leer una funcion de tipo 4. Si parece de las de rondas y es larga, la grafica se va preparando ya
dcl-proc grPide;
  dcl-pi *n;
    pBuf pointer value;
    n    int(20) value;
    pix  int(20) value;
  end-pi;
  dcl-s i    int(10);
  dcl-s id   int(20);
  if HAY_GRAFICA = 0 or grVive or pix < GR_TROZO or numHilos < 2 or not tzParece(pBuf : n);
    return;
  endif;
  if not grHubo;
    condInicia(%addr(grCond) : *null);
  endif;
  grOrden = 0;
  grFin = *off;
  grDentro = *off;
  for i = 1 to GR_PLAZAS;
    grEst(i) = 0;
  endfor;
  grHubo = *on;
  grVive = *on;
  if hiloCrear(%addr(id) : %paddr(grafico) : *null) <> 0;
    grVive = *off;
    return;
  endif;
  hiloSuelta(id);
end-proc;

// Reparte las rondas en tramos: 1, plegadas; 2, binarias que cambian x e y por turnos; 3, las demas mod p, de una en
// una. Deja en grTr la clase, la primera ronda y la siguiente a la ultima. *off si la grafica no las sabe hacer.
dcl-s grTr     int(10) dim(192);
dcl-s grTramos int(10);

dcl-proc grReparte;
  dcl-pi *n ind;
  end-pi;
  dcl-s dest int(10) dim(1) based(pDest);
  dcl-s tipo int(10) dim(1) based(pTipo);
  dcl-s coA  int(10) dim(1) based(pCoefA);
  dcl-s coB  int(10) dim(1) based(pCoefB);
  dcl-s mod  int(10) dim(1) based(pMod);
  dcl-s r    int(10) inz(1);
  dcl-s c    int(10);
  dcl-s ini  int(10);
  dcl-s llanas int(10) inz(0);
  grTramos = 0;
  if nRondas > 1000000 or pgCual = *null;       // cada encargo tiene que ser corto
    return *off;
  endif;
  dow r <= nRondas;
    ini = r;
    if tipo(r) <> 0;
      c = 2;
      if mod(r) > 32768;                // hace falta un bit para decir que ronda es
        return *off;
      endif;
      dow r <= nRondas;
        if tipo(r) = 0 or mod(r) <> mod(ini) or (coA(r) <> 0 and coB(r) <> 0);
          leave;
        endif;
        if r > ini and dest(r) = dest(%max(r - 1 : 1));
          leave;
        endif;
        r += 1;
      enddo;
      if r = ini;
        return *off;
      endif;
    elseif pgFin(r) > 0;
      c = 1;
      r = pgFin(r);
    else;
      c = 3;
      dow r <= nRondas;
        if tipo(r) <> 0 or mod(r) <> mod(ini) or pgFin(r) > 0;
          leave;
        endif;
        r += 1;
      enddo;
      llanas += r - ini;
    endif;
    if grTramos >= GR_MAXTRAMOS or llanas > GR_LLANAS;
      return *off;
    endif;
    grTr(grTramos * 3 + 1) = c;
    grTr(grTramos * 3 + 2) = ini;
    grTr(grTramos * 3 + 3) = r;
    grTramos += 1;
  enddo;
  return *on;
end-proc;

// Escribe los tramos y sus numeros donde los lee la grafica: delante, cuantos tramos y los GR_DATOS enteros de cada
// uno; detras, desde GR_CABEZA, cuatro enteros de 16 bits por cada dos pasos plegados (s y k), por cada dos rondas
// binarias (factor y clave; en el bit de mas arriba, si es cuadratica y si es xor) o por cada ronda suelta
// (variable, a, b y clave).
dcl-c GR_CABEZA 8192;

dcl-proc grTablas;
  dcl-pi *n ind;
  end-pi;
  dcl-s dest int(10) dim(1) based(pDest);
  dcl-s tipo int(10) dim(1) based(pTipo);
  dcl-s coA  int(10) dim(1) based(pCoefA);
  dcl-s coB  int(10) dim(1) based(pCoefB);
  dcl-s coC  int(10) dim(1) based(pCoefC);
  dcl-s mod  int(10) dim(1) based(pMod);
  dcl-s pM   pointer;
  dcl-s cab  int(10) dim(1) based(pM);
  dcl-s pQ   pointer;
  dcl-s q    uns(5) dim(1) based(pQ);
  dcl-s pTs  pointer;
  dcl-s ts   int(5) dim(1) based(pTs);
  dcl-s pTk  pointer;
  dcl-s tk   int(5) dim(1) based(pTk);
  dcl-s dat  int(10) dim(PG_DATOS);
  dcl-s h    int(10);
  dcl-s d    int(10);
  dcl-s r    int(10);
  dcl-s fin  int(10);
  dcl-s n    int(10) inz(0);            // enteros de 16 bits escritos
  dcl-s i    int(10);
  dcl-s m    int(10);
  dcl-s pasos int(10);
  dcl-s tam  int(20);
  tam = nRondas + 32 * GR_MAXTRAMOS;
  pM = gpMemoria(GR_CABEZA + tam * 8);
  pTs = reservaCeros(nRondas + 1 : 2);
  pTk = reservaCeros(nRondas + 1 : 2);
  if pM = *null or pTs = *null or pTk = *null;
    libera(pTs);
    libera(pTk);
    return *off;
  endif;
  pQ = pM + GR_CABEZA;
  cab(1) = grTramos;
  for h = 0 to grTramos - 1;
    d = 1 + h * GR_DATOS;
    r = grTr(h * 3 + 2);
    fin = grTr(h * 3 + 3);
    m = mod(r);
    cab(d + 1) = grTr(h * 3 + 1);
    cab(d + 2) = %div(n : 4);
    cab(d + 4) = m;
    if grTr(h * 3 + 1) = 1;
      pasos = 0;
      pgPliega(r : fin : %addr(dat) : pasos : pTs : pTk : 65536 : 0);
      cab(d + 3) = dat(3);
      cab(d + 5) = p16Inverso(m);
      for i = 1 to 14;
        cab(d + 5 + i) = dat(3 + i);
      endfor;
      for i = 2 to pasos;
        q(n + 1) = p16Centra(ts(i) : m);
        q(n + 2) = p16Centra(tk(i) : m);
        n += 2;
      endfor;
    elseif grTr(h * 3 + 1) = 2;
      cab(d + 3) = fin - r;
      cab(d + 5) = dest(r);
      for i = r to fin - 1;
        q(n + 1) = %si(coA(i) <> 0 : 32768 : %bitand(coB(i) : m - 1));
        q(n + 2) = %bitand(coC(i) : m - 1) + %si(tipo(i) = 2 : 32768 : 0);
        n += 2;
      endfor;
      dow %rem(cab(d + 3) : 8) <> 0;    // hasta un multiplo de ocho, con rondas que no hacen nada
        q(n + 1) = 0;
        q(n + 2) = 0;
        n += 2;
        cab(d + 3) += 1;
      enddo;
    else;
      cab(d + 3) = fin - r;
      for i = r to fin - 1;
        q(n + 1) = dest(i);
        q(n + 2) = coA(i);
        q(n + 3) = %rem(coB(i) : m);
        q(n + 4) = %rem(coC(i) : m);
        n += 4;
      endfor;
    endif;
    dow %rem(n : 4) <> 0;
      q(n + 1) = 0;
      n += 1;
    enddo;
  endfor;
  libera(pTs);
  libera(pTk);
  return *on;
end-proc;

// Lo de antes de las rondas: x e y de n pixeles desde base, donde los lee la grafica
dcl-proc grAntes;
  dcl-pi *n ind;
    base int(20) value;
    n    int(10) value;
    pXY  pointer value;
    pV   pointer value;
  end-pi;
  dcl-s xy   uns(5) dim(1) based(pXY);
  dcl-s idx  int(10) dim(128);
  dcl-s tip  int(10) dim(128);
  dcl-s dentro uns(3) dim(TANDA);
  dcl-s mal  uns(3) dim(TANDA);
  dcl-s pA   pointer;
  dcl-s a    float(8) dim(TANDA) based(pA);
  dcl-s nPila int(10);
  dcl-s o    int(10);
  dcl-s i    int(10);
  dcl-s c    int(10);
  dcl-s z    int(10);
  for o = 0 to n - 1 by TANDA;
    for i = 1 to 128;
      idx(i) = i;
      tip(i) = TV_REAL;
    endfor;
    nPila = 2;
    z = %min(TANDA : n - o);
    puntosTanda(base + o : z : pV : pV + BYTESV : %addr(dentro));
    if not psEjecuta(pV : %addr(idx) : %addr(tip) : nPila : 1 : psIni : %addr(mal));
      return *off;
    endif;
    for c = 1 to 2;
      pA = hueco(pV : %addr(idx) : c);
      for i = 1 to z;
        xy((o + i) * 2 - 2 + c) = %int(a(i));
      endfor;
    endfor;
  endfor;
  return *on;
end-proc;

// Y lo de despues: de x e y, a la pagina
dcl-proc grDespues;
  dcl-pi *n ind;
    base int(20) value;
    n    int(10) value;
    pXY  pointer value;
    pV   pointer value;
  end-pi;
  dcl-s xy   uns(5) dim(1) based(pXY);
  dcl-s idx  int(10) dim(128);
  dcl-s tip  int(10) dim(128);
  dcl-s dentro uns(3) dim(TANDA);
  dcl-s mal  uns(3) dim(TANDA);
  dcl-s pA   pointer;
  dcl-s a    float(8) dim(TANDA) based(pA);
  dcl-s nPila int(10);
  dcl-s hay  int(10);
  dcl-s o    int(10);
  dcl-s i    int(10);
  dcl-s c    int(10);
  dcl-s z    int(10);
  for o = 0 to n - 1 by TANDA;
    for i = 1 to 128;
      idx(i) = i;
      tip(i) = TV_INT;
    endfor;
    z = %min(TANDA : n - o);
    hay = puntosTanda(base + o : z : pV : pV + BYTESV : %addr(dentro));
    if hay = 0;
      iter;
    endif;
    nPila = nSalida;
    for c = 1 to nSalida;
      pA = hueco(pV : %addr(idx) : c);
      for i = 1 to z;
        a(i) = %int(xy((o + i) * 2 - 2 + vSalida(c)));
      endfor;
      for i = z + 1 to TANDA;
        a(i) = 0;
      endfor;
    endfor;
    for i = 1 to TANDA;
      mal(i) = 1 - dentro(i);
    endfor;
    if not psEjecuta(pV : %addr(idx) : %addr(tip) : nPila : psFin : nOps + 1 : %addr(mal));
      return *off;                      // que lo mire quien pinta
    endif;
    if nPila <> shComp or psVivos(%addr(mal)) < hay;
      return *off;
    endif;
    ponTanda(base + o : z : hay = TANDA : pV : %addr(idx) : %addr(dentro));
  endfor;
  return *on;
end-proc;

// Un trozo del final para la plaza i, o 0 si ya no compensa. Con «cierre» echado
dcl-proc grToma;
  dcl-pi *n int(10);
    i int(10) value;
  end-pi;
  dcl-s n int(20);
  n = finPix - sigTanda;
  if n < 2 * GR_MINTROZO or grFin or pError <> *null;
    return 0;
  endif;
  n = %max(GR_MINTROZO : %min(GR_TROZO : %div(n : 3)));
  finPix -= n;
  grBase(i) = finPix;
  grCuan(i) = n;
  grRobo(i) = 0;
  grFalta(i) = n;
  grEst(i) = 1;
  return n;
end-proc;

// El hilo que habla con la grafica. Mientras espera por ella no esta «dentro», y quien pinta puede irse sin el
dcl-proc grafico;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s bien  ind;
  dcl-s dado  int(10) dim(GR_PLAZAS);   // esta encargado y sin recoger
  dcl-s sig   int(10) inz(1);           // plaza del proximo encargo
  dcl-s toca  int(10) inz(1);           // y del mas viejo
  dcl-s n     int(10);
  dcl-s pV    pointer;
  dcl-s echado ind inz(*off);            // «cierre» lo tiene este hilo
  bien = gpAbre();
  cierreEcha(%addr(cierre));
  dow grOrden = 0 and not grFin;
    condEspera(%addr(grCond) : %addr(cierre));
  enddo;
  if not bien or grFin;
    grVive = *off;
    cierreQuita(%addr(cierre));
    return *null;
  endif;
  grDentro = *on;
  cierreQuita(%addr(cierre));
  pV = tomaBloque();
  bien = pV <> *null;
  if bien;
    bien = grTablas();
  endif;
  dow *on;
    if bien and dado(sig) = 0;
      cierreEcha(%addr(cierre));
      n = grToma(sig);
      cierreQuita(%addr(cierre));
      if n > 0;
        bien = grAntes(grBase(sig) : n : gpPixeles(sig) : pV);
        if bien;
          bien = gpManda(sig : n);
        endif;
        if bien;
          dado(sig) = 1;
          sig = %rem(sig : GR_PLAZAS) + 1;
          iter;
        endif;
      endif;                            // si algo falla, ese trozo se queda para los demas hilos
    endif;
    if dado(toca) = 0;
      leave;
    endif;
    cierreEcha(%addr(cierre));
    grDentro = *off;
    condAvisaTodos(%addr(grCond));
    cierreQuita(%addr(cierre));
    bien = gpEspera(toca) and bien;
    cierreEcha(%addr(cierre));
    if grFin;
      echado = *on;
      leave;
    endif;
    grDentro = *on;
    n = 0;
    if bien and grFalta(toca) > 0;
      n = grCuan(toca);
      grEst(toca) = 2;
    elseif bien;
      grEst(toca) = 0;
    endif;
    cierreQuita(%addr(cierre));
    if n > 0;
      bien = grDespues(grBase(toca) : n : gpPixeles(toca) : pV);
      cierreEcha(%addr(cierre));
      grEst(toca) = 0;
      if not bien;                      // que lo haga otro, a su manera, desde el principio
        grEst(toca) = 1;
        grRobo(toca) = 0;
        grFalta(toca) = grCuan(toca);
      endif;
      condAvisaTodos(%addr(grCond));
      cierreQuita(%addr(cierre));
    endif;
    dado(toca) = 0;
    toca = %rem(toca : GR_PLAZAS) + 1;
    if not bien;
      leave;
    endif;
  enddo;
  if not echado;
    cierreEcha(%addr(cierre));
  endif;
  grDentro = *off;
  condAvisaTodos(%addr(grCond));
  cierreQuita(%addr(cierre));
  dejaBloque(pV);
  for n = 1 to GR_PLAZAS;               // que no quede nada escribiendo en las plazas si vuelven a hacer falta
    if dado(n) = 1;
      gpEspera(n);
    endif;
  endfor;
  cierreEcha(%addr(cierre));
  grVive = *off;
  cierreQuita(%addr(cierre));
  return *null;
end-proc;

// El programa ya esta leido: que empiece la grafica, o que se vaya. Las rondas, si no hay de sobra, para el procesador
dcl-proc grLanza;
  dcl-s c float(8);
  if not grVive;
    return;
  endif;
  c = nRondas;
  if c * numPix >= GR_CUENTAS and numPix >= GR_TROZO and grReparte();
    cierreEcha(%addr(cierre));
    grOrden = 1;
    condAvisaTodos(%addr(grCond));
    cierreQuita(%addr(cierre));
  else;
    grAcaba();
  endif;
end-proc;

// Lo pintado ya esta, o casi: espera a que el hilo de la grafica suelte lo que use
dcl-proc grAcaba;
  dcl-s i int(10);
  if not grHubo;
    return;
  endif;
  cierreEcha(%addr(cierre));
  grFin = *on;
  condAvisaTodos(%addr(grCond));
  dow grDentro;
    condEspera(%addr(grCond) : %addr(cierre));
  enddo;
  for i = 1 to GR_PLAZAS;
    grEst(i) = 0;
  endfor;
  cierreQuita(%addr(cierre));
end-proc;

// Pixeles que tiene la grafica y que nadie mas ha empezado: hasta 256, y de que plaza. Con «cierre» echado
dcl-proc grRoba;
  dcl-pi *n int(10);
    base int(20);
    fin  int(20);
  end-pi;
  dcl-s i int(10);
  dcl-s k int(10) inz(0);
  if not grHubo;
    return 0;
  endif;
  for i = 1 to GR_PLAZAS;               // mejor los que mas tarde vaya a hacer ella
    if grEst(i) = 1 and grRobo(i) < grCuan(i);
      if k = 0;
        k = i;
      elseif grBase(i) < grBase(k);
        k = i;
      endif;
    endif;
  endfor;
  if k > 0;
    base = grBase(k) + grRobo(k);
    fin = %min(base + 256 : grBase(k) + grCuan(k));
    grRobo(k) += fin - base;
  endif;
  return k;
end-proc;

dcl-proc grQueda;                       // hay algo que la grafica no ha dado y nadie ha hecho?
  dcl-pi *n ind;
  end-pi;
  dcl-s i   int(10);
  dcl-s hay ind inz(*off);
  if not grHubo;
    return *off;
  endif;
  cierreEcha(%addr(cierre));
  for i = 1 to GR_PLAZAS;
    dow grEst(i) = 2;                   // lo esta pasando a la pagina: acaba enseguida
      condEspera(%addr(grCond) : %addr(cierre));
    enddo;
    hay = hay or (grEst(i) = 1 and grRobo(i) < grCuan(i));
  endfor;
  cierreQuita(%addr(cierre));
  return hay;
end-proc;
