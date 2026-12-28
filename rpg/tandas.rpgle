**FREE
// Fiuu-Boom: muchisimos recortes seguidos (recortes.rpgle), leidos entre todos los hilos. Lo que sigue en el
// contenido se parte en trozos que empiezan detras de un camino terminado, y cada hilo saca del suyo los recortes con
// sus aristas y el color que tenian debajo. Solo se entiende lo que repite una lista asi: caminos, W, n, rellenos
// lisos que cubren todo lo vivo, colores RGB y grises, y operadores que no hacen nada. En cuanto aparece otra cosa el
// trozo se para, y por ahi sigue el interprete normal. El color con el que empieza un trozo no se sabe hasta juntarlos.

dcl-c TA_BYTES 2097152;          // contenido de cada vez
dcl-c TA_TROZO 16384;            // y de cada trozo, como poco
dcl-c TA_PUNTOS 4096;            // puntos de un camino; con mas, por el camino general
dcl-c TA_REC   8;                // numeros por recorte, como en pReC; el cuarto: 0 sin color, 1 con color, 2 con el
                                 // que hubiera pendiente al empezar el trozo, y 3 con el de rellenar que hubiera

dcl-s taA     pointer dim(65);   // aristas, y recortes
dcl-s taC     pointer dim(65);
dcl-s taCapA  int(20) dim(65);   // y lo que cabe
dcl-s taCapC  int(20) dim(65);
dcl-s taNA    int(20) dim(65);
dcl-s taNC    int(20) dim(65);
dcl-s taCaja  float(8) dim(260); // 4 por trozo: en lo que se queda el recorte rectangular
dcl-s taFinal float(8) dim(520); // 8 por trozo: como acaban el color pendiente (cual, r, g, b) y el de rellenar
dcl-s taEsp   int(20) dim(65);   // y su espacio
dcl-s taRec   pointer;           // todos los recortes de esta vez, en orden
dcl-s taCapR  int(20);
dcl-s taSigue int(20);           // hasta que se llegue aqui no se prueba
dcl-s taSalto int(20);           // cuanto se espera si no ha cundido: cada vez el doble

// Donde puede empezar el trozo k, de pos en adelante: detras de un «n» o un «f»
dcl-proc taEmpieza;
  dcl-pi *n ind;
    k   int(10) value;
    pos int(20) value;
    tam int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(caBuf);
  dcl-s t int(10);
  dcl-s c int(10);
  tam = %min(tam : pos + CA_CERCA);
  dow pos < tam and caTipo(b(pos + 1) + 1) <> 1;
    pos += 1;
  enddo;
  dow *on;
    t = pieza(caBuf : tam : pos);
    if t = T_FIN or pos >= tam;
      return *off;
    elseif t = T_PALABRA and tkFin - tkIni = 1;
      c = b(tkIni + 1);
      if c = c_n or c = c_f;
        caIni(k) = pos;
        return *on;
      endif;
    endif;
  enddo;
  return *off;
end-proc;

// Las aristas del camino de n puntos de pP (x, y y marca), en pA, que ha de tener sitio para n + 1; y sus limites
dcl-proc taAristas;
  dcl-pi *n int(20);
    pP pointer value;
    n  int(20) value;
    pA pointer value;
    pL pointer value;
  end-pi;
  dcl-s c  float(8) dim(1) based(pP);
  dcl-s a  float(8) dim(1) based(pA);
  dcl-s l  float(8) dim(4) based(pL);
  dcl-s i  int(20);
  dcl-s m  int(20) inz(0);
  dcl-s x  float(8);
  dcl-s y  float(8);
  dcl-s xa float(8) inz(0);
  dcl-s ya float(8) inz(0);
  dcl-s xi float(8) inz(0);
  dcl-s yi float(8) inz(0);
  dcl-s x1 float(8);
  dcl-s y1 float(8);
  l(1) = 1e30;
  l(2) = 1e30;
  l(3) = -1e30;
  l(4) = -1e30;
  for i = 0 to n;
    x = xi;
    y = yi;
    if i < n;
      x = caPixel(c(i * 3 + 1) : c(i * 3 + 2) : 1);
      y = caPixel(c(i * 3 + 1) : c(i * 3 + 2) : 2);
      l(1) = %min(l(1) : x);
      l(2) = %min(l(2) : y);
      l(3) = %max(l(3) : x);
      l(4) = %max(l(4) : y);
    endif;
    x1 = x;
    y1 = y;
    if i < n and c(%min(i : n - 1) * 3 + 3) = 1;
      x1 = xi;
      y1 = yi;
      xi = x;
      yi = y;
    endif;
    if i > 0 and ya <> y1;
      a(m * 5 + 1) = %si(ya < y1 : xa : x1);
      a(m * 5 + 2) = %min(ya : y1);
      a(m * 5 + 3) = %si(ya < y1 : x1 : xa);
      a(m * 5 + 4) = %max(ya : y1);
      a(m * 5 + 5) = %si(ya < y1 : 1 : -1);
      m += 1;
    endif;
    xa = x;
    ya = y;
  endfor;
  return m;
end-proc;

// Detras de un diccionario sencillo que empieza en i, o -1
dcl-proc taDiccionario;
  dcl-pi *n int(20);
    i int(20) value;
    z int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(caBuf);
  dcl-s enCad ind inz(*off);
  z = %min(z : i + 256) - 1;
  if i >= z or b(i + 1) <> 60 or b(%min(i + 1 : z) + 1) <> 60;
    return -1;
  endif;
  i += 2;
  dow i < z;
    if b(i + 1) = 92 or (not enCad and b(i + 1) = 60) or (enCad and b(i + 1) = 40);
      return -1;
    elseif b(i + 1) = 40;
      enCad = *on;
    elseif b(i + 1) = 41;
      enCad = *off;
    elseif not enCad and b(i + 1) = 62;
      return %si(b(i + 2) = 62 : i + 2 : -1);
    endif;
    i += 1;
  enddo;
  return -1;
end-proc;

dcl-proc taSuelta;
  dcl-s k int(10);
  for k = 1 to 65;
    libera(taA(k));
    libera(taC(k));
    taA(k) = *null;
    taC(k) = *null;
    taCapA(k) = 0;
    taCapC(k) = 0;
  endfor;
end-proc;

// Un hilo: lee trozos
dcl-proc taHilo;
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  dcl-s b    uns(3) dim(1) based(caBuf);
  dcl-s num  float(8) dim(40);
  dcl-s cu   float(8) dim(804);
  dcl-s lim  float(8) dim(4);
  dcl-s cj   float(8) dim(4);      // en lo que se va quedando el recorte rectangular: vale lo de hasta caFin
  dcl-s nNum int(10);
  dcl-s pP   pointer;              // el camino
  dcl-s pF   pointer;              // aristas de un relleno
  dcl-s af   float(8) dim(1) based(pF);
  dcl-s pA   pointer;
  dcl-s a    float(8) dim(1) based(pA);
  dcl-s pC   pointer;
  dcl-s c    float(8) dim(1) based(pC);
  dcl-s p    pointer;
  dcl-s nP   int(20);
  dcl-s nA   int(20);
  dcl-s nC   int(20);
  dcl-s capA int(20);
  dcl-s capC int(20);
  dcl-s k    int(10);
  dcl-s i    int(20);
  dcl-s j    int(20);
  dcl-s z    int(20);
  dcl-s n    int(20);
  dcl-s m    int(20);
  dcl-s op   int(20);
  dcl-s val  float(8);
  dcl-s x    float(8);
  dcl-s y    float(8);
  dcl-s x1   float(8);
  dcl-s y1   float(8);
  dcl-s ix   float(8);
  dcl-s iy   float(8);
  dcl-s cerr ind;
  dcl-s corte int(10);
  dcl-s marcas int(10);
  dcl-s enQ  ind;
  dcl-s nomIni int(20);
  dcl-s nomFin int(20);
  dcl-s esp  int(20);              // color de rellenar: espacio (E_NADA: el del principio), r, g y b
  dcl-s r1   float(8);
  dcl-s g1   float(8);
  dcl-s b1   float(8);
  dcl-s espQ int(20);
  dcl-s rQ   float(8);
  dcl-s gQ   float(8);
  dcl-s bQ   float(8);
  dcl-s cual int(10);              // color pendiente, como el cuarto numero de un recorte
  dcl-s pr   float(8);
  dcl-s pg1  float(8);
  dcl-s pb1  float(8);
  pP = reserva(TA_PUNTOS * 24 + 24);
  pF = reserva(TA_PUNTOS * 40 + 40);
  dow *on;
    k = %int(otraTarea()) + 1;
    if k < 1;
      leave;
    endif;
    i = caIni(k);
    z = caIni(k + 1);
    caFin(k) = i;
    caBien(k) = *off;
    taNA(k) = 0;
    taNC(k) = 0;
    capA = %div(z - i : 20) + TA_PUNTOS + 1;
    capC = %div(z - i : 60) + 16;
    if capA > taCapA(k);         // los de la vez anterior suelen valer
      libera(taA(k));
      taA(k) = reserva(capA * 40);
      taCapA(k) = capA;
    endif;
    if capC > taCapC(k);
      libera(taC(k));
      taC(k) = reserva(capC * TA_REC * 8);
      taCapC(k) = capC;
    endif;
    pA = taA(k);
    pC = taC(k);
    capA = taCapA(k);
    capC = taCapC(k);
    nA = 0;
    nC = 0;
    nP = 0;
    nNum = 0;
    corte = 0;
    marcas = 0;
    enQ = *off;
    cerr = *off;
    nomFin = 0;
    esp = E_NADA;
    r1 = 0;
    g1 = 0;
    b1 = 0;
    cual = 2;
    pr = 0;
    pg1 = 0;
    pb1 = 0;
    for m = 1 to 4;
      cj(m) = g(G_REC + m);
      taCaja(k * 4 - 4 + m) = cj(m);
    endfor;
    dow pA <> *null and pC <> *null and pP <> *null and pF <> *null;
      op = caPieza(i : z : val);
      if op = CA_NUM and nNum < 40;
        nNum += 1;
        num(nNum) = val;
        iter;
      elseif op = 0;
        caBien(k) = nNum = 0 and nomFin = 0 and nP = 0 and corte = 0 and marcas = 0 and not enQ;
        leave;
      elseif op < 0;
        if i + 1 < z and b(i + 1) = 47;                          // un nombre
          nomIni = i;
          i += 1;
          dow i < z and caTipo(b(%min(i : z - 1) + 1) + 1) <> 1 and caTipo(b(%min(i : z - 1) + 1) + 1) <> 2;
            i += 1;
          enddo;
          nomFin = i;
          iter;
        endif;
        i = %si(nomFin > 0 : taDiccionario(i : z) : -1);
        if i < 0;
          leave;
        endif;
        op = caPieza(i : z : val);                               // solo se espera en un BDC
        if op <> c_BmayDmayCmay;
          leave;
        endif;
      endif;

      // --- caminos, como en caHilo pero sabiendo siempre donde empieza el subcamino
      if (op = c_m and nNum >= 2) or (op = c_re and nNum >= 4) or (nP > 0 and
         ((op = c_l and nNum >= 2) or (op = c_c and nNum >= 6) or ((op = c_v or op = c_y) and nNum >= 4)));
        if nP + 410 > TA_PUNTOS;
          leave;
        endif;
        if cerr and op <> c_m and op <> c_re;
          nP = caPunto(pP : nP : ix : iy : 1);
          x = ix;
          y = iy;
        endif;
        cerr = *off;
        if op = c_m;
          x = num(nNum - 1);
          y = num(nNum);
          ix = x;
          iy = y;
          nP = caPunto(pP : nP : x : y : 1);
        elseif op = c_re;
          x = num(nNum - 3);
          y = num(nNum - 2);
          nP = caPunto(pP : nP : x : y : 1);
          nP = caPunto(pP : nP : x + num(nNum - 1) : y : 2);
          nP = caPunto(pP : nP : x + num(nNum - 1) : y + num(nNum) : 2);
          nP = caPunto(pP : nP : x : y + num(nNum) : 2);
          nP = caPunto(pP : nP : x : y : 3);
          ix = x;
          iy = y;
          cerr = *on;
        elseif op = c_l;
          x = num(nNum - 1);
          y = num(nNum);
          nP = caPunto(pP : nP : x : y : 2);
        else;
          x1 = num(nNum - 3);
          y1 = num(nNum - 2);
          if op = c_c;
            n = curvaPuntos(x : y : num(nNum - 5) : num(nNum - 4) : x1 : y1 : num(nNum - 1) : num(nNum) : %addr(cu) : cuTope);
          elseif op = c_v;
            n = curvaPuntos(x : y : x : y : x1 : y1 : num(nNum - 1) : num(nNum) : %addr(cu) : cuTope);
          else;
            n = curvaPuntos(x : y : x1 : y1 : num(nNum - 1) : num(nNum) : num(nNum - 1) : num(nNum) : %addr(cu) : cuTope);
          endif;
          for j = 1 to n;
            nP = caPunto(pP : nP : cu(j * 2 - 1) : cu(j * 2) : 2);
          endfor;
          x = num(nNum - 1);
          y = num(nNum);
        endif;
      elseif op = c_h and nP > 0;
        if not cerr;
          nP = caPunto(pP : nP : ix : iy : 3);
          x = ix;
          y = iy;
          cerr = *on;
        endif;
      elseif op = c_Wmay;
        corte = 1;
      elseif op = c_Wmayast;
        corte = 2;

      // --- lo que acaba un camino
      elseif op = c_n or op = c_f or op = c_Fmay or op = c_fast;
        if op <> c_n and nP > 0;
          if nP > 64;
            leave;
          endif;
          m = taAristas(pP : nP : pF : %addr(lim));              // tiene que taparlo todo, como en rePinta
          if m < 2;
            leave;
          endif;
          if m > 2 or af(1) <> af(3) or af(6) <> af(8) or af(2) <> af(7) or af(4) <> af(9) or af(5) = af(10)
             or lim(1) > g(G_REC + 1) or lim(3) < g(G_REC + 3) or lim(2) > g(G_REC + 2) or lim(4) < g(G_REC + 4);
            if not reTapa(pF : m : lim(2) : lim(4));
              leave;
            endif;
          endif;
          cual = %si(esp = E_NADA : 3 : 1);
          pr = r1;
          pg1 = g1;
          pb1 = b1;
        endif;
        if corte > 0;
          if enQ or nC >= RE_LOTE or nC >= capC;                 // el Q lo quitaria
            leave;
          endif;
          if nA + nP + 1 > capA;
            capA = (nA + nP + 1) * 2;
            p = amplia(pA : capA * 40);
            if p = *null;
              capA = 0;
              leave;
            endif;
            pA = p;
            taA(k) = p;
            taCapA(k) = capA;
          endif;
          m = taAristas(pP : nP : pA + nA * 40 : %addr(lim));
          if m > RE_MAX;
            leave;
          endif;
          c(nC * TA_REC + 1) = nA;
          c(nC * TA_REC + 3) = corte - 1;
          c(nC * TA_REC + 4) = cual;
          c(nC * TA_REC + 5) = pr;
          c(nC * TA_REC + 6) = pg1;
          c(nC * TA_REC + 7) = pb1;
          n = nA;                                                // sobra lo mismo que en reApunta
          for j = nA to nA + m - 1;
            if a(j * 5 + 4) > g(G_REC + 2) and a(j * 5 + 2) < g(G_REC + 4)
               and (a(j * 5 + 1) < g(G_REC + 3) or a(j * 5 + 3) < g(G_REC + 3));
              if n < j;
                copia(pA + n * 40 : pA + j * 40 : 40);
              endif;
              n += 1;
            endif;
          endfor;
          c(nC * TA_REC + 2) = n - nA;
          nA = n;
          nC += 1;
          cj(1) = %max(cj(1) : cSuelo(entre(lim(1) : 0 : ancho)));
          cj(2) = %max(cj(2) : cSuelo(entre(lim(2) : 0 : alto)));
          cj(3) = %min(cj(3) : cTecho(entre(lim(3) : 0 : ancho)));
          cj(4) = %min(cj(4) : cTecho(entre(lim(4) : 0 : alto)));
          corte = 0;
        endif;
        nP = 0;
        cerr = *off;

      // --- color
      elseif op = c_rg and nNum >= 3 or op = c_g and nNum >= 1
             or (op = c_sc or op = c_scn) and nomFin = 0 and (esp = E_RGB and nNum >= 3 or esp = E_GRIS and nNum >= 1);
        if op = c_rg;
          esp = E_RGB;
        elseif op = c_g;
          esp = E_GRIS;
        endif;
        // como ponColor: los tres primeros, aunque sobren
        r1 = entre(num(1) : 0 : 1);
        g1 = r1;
        b1 = r1;
        if esp = E_RGB;
          g1 = entre(num(2) : 0 : 1);
          b1 = entre(num(3) : 0 : 1);
        endif;
      elseif op = c_cs and nomFin > 0;
        n = espacioNombre(caBuf : nomIni : nomFin);
        if n <> E_RGB and n <> E_GRIS;
          leave;
        endif;
        esp = n;
        r1 = 0;
        g1 = 0;
        b1 = 0;

      // --- lo que no hace nada
      elseif op = c_cm and nNum >= 6;
        if num(nNum - 5) <> 1 or num(nNum - 4) <> 0 or num(nNum - 3) <> 0 or num(nNum - 2) <> 1 or num(nNum - 1) <> 0
           or num(nNum) <> 0;
          leave;
        endif;
      elseif op = c_q and not enQ;
        enQ = *on;
        espQ = esp;
        rQ = r1;
        gQ = g1;
        bQ = b1;
      elseif op = c_Qmay and enQ;
        enQ = *off;
        esp = espQ;
        r1 = rQ;
        g1 = gQ;
        b1 = bQ;
      elseif op = c_BmayMmayCmay or op = c_BmayDmayCmay and nomFin > 0;
        if op = c_BmayDmayCmay and esTexto(caBuf : nomIni : nomFin : '/OC') or marcas > 100;
          leave;
        endif;
        marcas += 1;
      elseif op = c_EmayMmayCmay and marcas > 0;
        marcas -= 1;
      elseif op <> c_ri and op <> c_i;
        leave;
      endif;
      nNum = 0;
      nomFin = 0;
      if nP = 0 and corte = 0 and marcas = 0 and not enQ;        // hasta aqui vale todo
        caFin(k) = i;
        taNA(k) = nA;
        taNC(k) = nC;
        taFinal(k * 8 - 7) = cual;
        taFinal(k * 8 - 6) = pr;
        taFinal(k * 8 - 5) = pg1;
        taFinal(k * 8 - 4) = pb1;
        taFinal(k * 8 - 3) = r1;
        taFinal(k * 8 - 2) = g1;
        taFinal(k * 8 - 1) = b1;
        taEsp(k) = esp;
        for m = 1 to 4;
          taCaja(k * 4 - 4 + m) = cj(m);
        endfor;
      endif;
    enddo;
    reGrupo(k - 1 : taA(k) : taC(k) : 0 : taNC(k));
  enddo;
  libera(pP);
  libera(pF);
  return *null;
end-proc;

// Como reparte(), pero con los hilos de siempre (reparto.rpgle), que se llama muchas veces y crearlos a cada vez
// cuesta; el que llama tambien trabaja. Solo desde el hilo principal.
dcl-proc taReparte;
  dcl-pi *n;
    proc pointer value;
    n    int(20) value;
  end-pi;
  reSig = 0;
  reTope = n;
  cierreInicia(%addr(reCierre) : *null);
  lanzaObreros(proc : 0 : 1 : 1 : numHilos);
  haceObra(*null);
  esperaObreros();
end-proc;

// Con una tanda de recortes en marcha y sin ningun camino empezado, lee de aqui en adelante mientras cunda
dcl-proc taLee;
  dcl-pi *n;
    pBuf pointer value;
    tam  int(20) value;
    pos  int(20);
  end-pi;
  dcl-s c   float(8) dim(1) based(taRec);
  dcl-s a   pointer;
  dcl-s n   int(20);
  dcl-s z   int(20);
  dcl-s i   int(20);
  dcl-s j   int(20);
  dcl-s k   int(10);
  dcl-s nT  int(10);
  dcl-s ini int(20);
  dcl-s f   float(8);
  dcl-s bien ind;
  taSalto = %max(taSalto : CA_TROZO);
  taSigue = pos + 16 * CA_TROZO;
  if numHilos < 2 or tam - pos < 8 * CA_TROZO or sinColor or oculto > 0 or nivel <> reNivel or g(G_RELL + C_PAT) >= 0
     or g(G_RELL + C_ESP) = E_PATRON or g(G_RELL + C_ALFA) <> 1 or g(G_FUSION) <> 0 or capaKo
     or pSuave(nivel) <> *null;
    return;
  endif;
  caPrepara();
  caBuf = pBuf;
  bien = *on;
  dow bien and tam - pos >= 8 * CA_TROZO and pError = *null;
    ini = pos;
    z = %min(tam : pos + TA_BYTES);
    n = %max(1 : %min(CA_MAXT : %div(z - pos : TA_TROZO)));       // trozos: los ultimos, la mitad que la media,
    caIni(1) = pos;
    nT = 1;
    for k = 1 to %int(n);        // para que no haya que esperar mucho a un nucleo lento
      f = k;
      f = f / n;
      i = pos + %int((z - pos) * (1.5 - f / 2) * f);
      if i >= z;
        leave;
      endif;
      if taEmpieza(nT + 1 : i : tam);
        if caIni(nT + 1) > caIni(nT);
          nT += 1;
        endif;
      endif;
    endfor;
    nT -= 1;
    if nT < 2;
      leave;
    endif;
    if nReC > 0;                 // primero, los que ya habia
      reAplica();
    endif;
    reEspera();
    nReW = 0;
    taReparte(%paddr(taHilo) : nT);
    for k = 1 to nT;
      if caFin(k) = caIni(k) or pError <> *null;
        bien = *off;
        leave;
      endif;
      if nReW + taNC(k) > taCapR;
        n = (nReW + taNC(k)) * 2 + 4096;
        a = amplia(taRec : n * 64);
        if a = *null;
          falla('no hay memoria para los recortes');
          leave;
        endif;
        taRec = a;
        taCapR = n;
      endif;
      copia(taRec + nReW * 64 : taC(k) : taNC(k) * 64);
      for i = nReW to nReW + taNC(k) - 1;
        j = %int(c(i * 8 + 4));
        if j = 2;
          c(i * 8 + 4) = %si(reHay : 1 : 0);
          c(i * 8 + 5) = reR;
          c(i * 8 + 6) = reG;
          c(i * 8 + 7) = reB;
        elseif j = 3;
          c(i * 8 + 4) = 1;
          c(i * 8 + 5) = g(G_RELL + 1);
          c(i * 8 + 6) = g(G_RELL + 2);
          c(i * 8 + 7) = g(G_RELL + 3);
        endif;
      endfor;
      nReW += taNC(k);
      if taFinal(k * 8 - 7) = 1;
        reHay = *on;
        reR = taFinal(k * 8 - 6);
        reG = taFinal(k * 8 - 5);
        reB = taFinal(k * 8 - 4);
      elseif taFinal(k * 8 - 7) = 3;
        reHay = *on;
        reR = g(G_RELL + 1);
        reG = g(G_RELL + 2);
        reB = g(G_RELL + 3);
      endif;
      if taEsp(k) <> E_NADA;
        g(G_RELL + C_ESP) = taEsp(k);
        g(G_RELL + C_PAT) = -1;
        g(G_RELL + 1) = taFinal(k * 8 - 3);
        g(G_RELL + 2) = taFinal(k * 8 - 2);
        g(G_RELL + 3) = taFinal(k * 8 - 1);
      endif;
      encoge(taCaja(k * 4 - 3) : taCaja(k * 4 - 2) : taCaja(k * 4 - 1) : taCaja(k * 4));
      pos = caFin(k);
      if not caBien(k);
        bien = *off;
        leave;
      endif;
    endfor;
    pReRec = taRec;
    if nReW > 0 and pError = *null;
      reReparto();
      taReparte(%paddr(reBanda) : reNBan);
    endif;
    if (pos - ini) * 2 >= z - ini;
      taSalto = CA_TROZO;
    else;
      taSalto = %min(taSalto * 2 : 67108864);
    endif;
    taSigue = pos + taSalto;
  enddo;
  reEspera();
  taSuelta();
end-proc;
