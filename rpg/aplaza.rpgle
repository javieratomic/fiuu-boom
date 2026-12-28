**FREE
// Fiuu-Boom: recortes aplazados. Un recorte que no es un rectangulo de pixeles es una mascara, y las vias rapidas no la miran:
// pintan de corrido, a veces a bytes. Cuando una de ellas la encuentra puesta y merece la pena, se guarda lo que hay
// donde la mascara no lo deja pasar todo, se quita la mascara y se sigue como si no estuviera. Al acabar el nivel de
// estado que la puso, se mezcla una sola vez: nuevo = viejo + (dibujado - viejo) x mascara, en los cuatro canales. Dentro
// sale lo mismo; en el borde, mejor: lo que se toca dentro del recorte no deja ver el fondo por las juntas.
//
// Solo cuesta por los pixeles del borde y de fuera, dentro de la caja del recorte, que se guardan por tramos y entre varios
// hilos. Aun asi, lo que no es pesado de por si (un relleno, una linea, un formulario) lo pide solo a la de AP_VECES con el
// mismo recorte, y con un tope por pagina; o ya con lo primero, si el contenido trae mas detras (apMira): pintar dos cosas
// con la mascara deja ver la de debajo en el borde.

dcl-c AP_MAX    32;          // aplazados a la vez, unos dentro de otros
dcl-c AP_VECES  8;
dcl-c AP_TOPE   16;          // paginas enteras que se pueden guardar en una
dcl-c AP_VIVO   6;           // y a la vez
dcl-c AP_JUNTOS 67108864;    // pixeles, 1 GB; si es mas, una pagina
dcl-c AP_PRONTO 4;           // y lo que se puede guardar sin esperar a las AP_VECES
dcl-c AP_RELL   125;         // los que tambien se rellenan (recortaRellena) tienen otras AP_PRONTO paginas, y cada uno gasta ademas una
                             // parte de estas: con miles de los menudos no compensa
dcl-c AP_RELLV  16777216;    // y lo que puede haber guardado a la vez con ellos: 256 MB; si es mas, una pagina
dcl-c AP_LEJOS  4096;        // bytes que se miran por delante
dcl-c AP_BLOQUE 16;          // pixeles que se miran de una vez

dcl-s apN      int(10);
dcl-s apNivel  int(10) dim(AP_MAX);     // el nivel que puso el recorte
dcl-s apCapa   pointer dim(AP_MAX);
dcl-s apMasc   pointer dim(AP_MAX);
dcl-s apTam    int(20) dim(AP_MAX);     // bytes de la mascara
dcl-s apSitio  int(20) dim(AP_MAX);     // bytes de lo que sigue
dcl-s apViejo  pointer dim(AP_MAX);     // lo que habia: los tramos de las filas, seguidos
dcl-s apFilas  pointer dim(AP_MAX);     // por fila, el primero de sus tramos y el primero de sus pixeles; y una fila de mas
dcl-s apTramos pointer dim(AP_MAX);     // de cada tramo, de donde a donde
dcl-s apVirgen pointer dim(AP_MAX);     // por fila, un 1 si estaba en blanco (lienzo.rpgle): lo que habia no se guarda; un 2 si es de
                                        // la pagina y tenia algo: se guarda sin tocarla (liLee), y lo que valia era esto
dcl-s apAntes  pointer dim(AP_MAX);     // su [liA, liB) de entonces
dcl-s apY0     int(10) dim(AP_MAX);
dcl-s apY1     int(10) dim(AP_MAX);
dcl-s apX0     int(10) dim(AP_MAX);
dcl-s apX1     int(10) dim(AP_MAX);
dcl-s apN1     int(20) dim(AP_MAX);     // cuantos pixeles son
dcl-s apVivo   float(8);                // los de todos los que siguen
dcl-s apGasto  float(8);                // y los de toda la pagina
dcl-s apRell   float(8);                // y con los que tambien se rellenan
dcl-s apSobra  pointer;                 // un sitio para pixeles que ya no hace falta: el siguiente no lo tiene que estrenar
dcl-s apCabe   int(20);
dcl-s apCuenta int(10) dim(MAXESTADO);  // las veces que se ha pedido, por el nivel que puso el recorte

dcl-proc apEstrena;          // empieza una pagina
  dow apN > 0;
    apSuelta();
  enddo;
  apVivo = 0;
  apGasto = 0;
  apRell = 0;
  reFracaso = 0;
  reNoVer = *off;
  rePasa = 0;
end-proc;

dcl-proc apSuelta;
  if apSitio(apN) > apCabe and apSitio(apN) <= aEnt64(ancho) * alto * 16;
    libera(apSobra);
    apSobra = apViejo(apN);
    apCabe = apSitio(apN);
  else;
    libera(apViejo(apN));
  endif;
  libera(apFilas(apN));
  libera(apTramos(apN));
  libera(apVirgen(apN));
  libera(apAntes(apN));
  apVivo -= apN1(apN);
  apN -= 1;
end-proc;

dcl-proc apVale;             // aqui se puede aplazar un recorte?
  dcl-pi *n ind;
  end-pi;
  return not (capaKo or enTextura or apuntando or oculto > 0 or reEstado > 1 or apN >= AP_MAX
              or g(G_REC + 3) <= g(G_REC + 1) or g(G_REC + 4) <= g(G_REC + 2));
end-proc;

// El nivel que puso la mascara de ahora, si se puede aplazar; si no, 0
dcl-proc apDueno;
  dcl-pi *n int(10);
  end-pi;
  dcl-s k int(10);
  if pRecorte(nivel) = *null or not apVale();
    return 0;
  endif;
  k = nivel;
  dow k > 1 and not esMio(k);
    k -= 1;
  enddo;
  if not esMio(k) or pRecorte(k) <> pRecorte(nivel);
    return 0;
  endif;
  return k;
end-proc;

// Algo sencillo iria mejor sin mascara. *on si ya no la hay.
dcl-proc apPide;
  dcl-pi *n ind;
    veces int(10) value;
  end-pi;
  dcl-s k int(10);
  if pRecorte(nivel) = *null;
    return *on;
  endif;
  k = apDueno();
  if k = 0;
    return *off;
  endif;
  apCuenta(k) = apCuenta(k) + 1;
  if apCuenta(k) < veces or apGasto > AP_TOPE * aEnt64(ancho) * alto;
    return *off;
  endif;
  return apAplaza();
end-proc;

// Pinta algo ese operador?
dcl-proc apPinta;
  dcl-pi *n ind;
    cl int(20) value;
  end-pi;
  return cl = c_f or cl = c_fast or cl = c_Fmay or cl = c_Smay or cl = c_s or cl = c_Bmay or cl = c_Bmayast or cl = c_b
         or cl = c_bast or cl = c_sh or cl = c_Dmayo or cl = c_Tmayj or cl = c_TmayJmay or cl = c_comilla or cl = c_comillas
         or cl = c_BmayImay;
end-proc;

// Se pinta algo mas, detras de pos, antes de que se acabe el nivel k? Solo se mira en este contenido; si no se ve el final,
// es que si. Con ristra, -1 si lo que viene es otro recorte en el nivel de recortes.rpgle.
dcl-proc apSigue;
  dcl-pi *n int(10);
    pBuf   pointer value;
    tam    int(20) value;
    pos    int(20) value;
    k      int(10) value;
    ristra ind value;
  end-pi;
  dcl-s b    uns(3) dim(1) based(pBuf);
  dcl-s fin  int(20);
  dcl-s prof int(10);
  dcl-s i    int(10);
  dcl-s t    int(10);
  dcl-s cl   int(20);
  dcl-s tk   int(20) dim(2);
  dcl-s que  int(10) inz(1);
  prof = nivel;
  tk(1) = tkIni;
  tk(2) = tkFin;
  fin = %min(tam : pos + AP_LEJOS);
  dow pos < fin;
    t = pieza(pBuf : tam : pos);
    if t = T_FIN;
      que = 0;
      leave;
    elseif t = T_PALABRA;
      cl = 0;
      if tkFin - tkIni <= 7;
        for i = 1 to tkFin - tkIni;
          cl = cl * 256 + b(tkIni + i);
        endfor;
      endif;
      if cl = c_q;
        prof += 1;
      elseif cl = c_Qmay;
        prof -= 1;
        if prof < k;
          que = 0;
          leave;
        endif;
      elseif apPinta(cl);
        leave;
      elseif (cl = c_Wmay or cl = c_Wmayast) and ristra and prof = reNivel;
        que = -1;
        leave;
      endif;
    endif;
  enddo;
  tkIni = tk(1);
  tkFin = tk(2);
  return que;
end-proc;

// Lo primero que se hace con un recorte de forma libre (cl, que acaba en pos): si antes de que se quite el recorte se pinta
// algo mas, se aplaza ya.
dcl-proc apMira;
  dcl-pi *n;
    pBuf  pointer value;
    tam   int(20) value;
    pos   int(20) value;
    cl    int(20) value;
    suelo int(10) value;
  end-pi;
  dcl-s k   int(10);
  dcl-s re  int(10);
  dcl-s que int(10);
  if czCaja(nivel * 8 - 7) = 1 or reEstado = 2;    // los de lados rectos van bien como estan
    return;
  endif;
  re = reEstado;                   // si solo esta contando recortes, no hay nada a medias
  reEstado = 0;
  k = apDueno();
  reEstado = re;
  if k <= suelo;
    return;
  endif;
  if apCuenta(k) > 0 or apGasto > AP_PRONTO * aEnt64(ancho) * alto;
    return;
  endif;
  apCuenta(k) = 1;
  if cl = c_BmayImay;              // detras va la imagen, no operadores
    return;
  endif;
  que = apSigue(pBuf : tam : pos : k : re = 1);
  if que < 0;                      // una ristra de recortes: es de recortes.rpgle
    apCuenta(k) = 0;
  elseif que > 0;
    if re > 0;
      reCierra();
    endif;
    apAplaza();
  endif;
end-proc;

// Lo que se hace por filas y entre hilos, con el ultimo aplazado
dcl-c AP_CUENTA 1;           // cuantos tramos tiene cada fila, y cuantos pixeles
dcl-c AP_GUARDA 2;           // apunta los tramos y guarda lo que hay debajo
dcl-c AP_MEZCLA 3;
dcl-s apObra int(10);

dcl-proc apReparte;
  dcl-pi *n;
    cual int(10) value;
    n    int(20) value;      // pixeles que se miran o se copian
  end-pi;
  apObra = cual;
  lanzaObreros(%paddr(apObrero) : apY0(apN) : apY1(apN) : 16 : %int(%min(%div(n : %si(cual = AP_CUENTA : 400000 : 30000)) + 1 : MAXREPARTO)));
  apObrero(*null);
  esperaObreros();
end-proc;

dcl-proc apObrero;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s y int(10);
  dcl-s f int(10);
  f = siguienteFila();
  dow f >= 0;
    for y = f to %min(f + rpGrano : rpFin) - 1;
      if apObra = AP_MEZCLA;
        apFilaMezcla(y);
      else;
        apFila(y);
      endif;
    endfor;
    f = siguienteFila();
  enddo;
  return *null;
end-proc;

// Los tramos de una fila que la mascara no deja pasar enteros, de bloque en bloque
dcl-proc apFila;
  dcl-pi *n;
    y int(10) value;
  end-pi;
  dcl-s pF pointer;
  dcl-s f  int(20) dim(2) based(pF);
  dcl-s pT pointer;
  dcl-s t  int(10) dim(2) based(pT);
  dcl-s pR pointer;
  dcl-s p  pointer;
  dcl-s x  int(10);
  dcl-s z  int(10);
  dcl-s a  int(10) inz(-1);
  dcl-s nT int(20) inz(0);
  dcl-s nP int(20) inz(0);
  dcl-s no ind;
  dcl-s vir uns(3) dim(1) based(apVirgen(apN));
  dcl-s blanca ind;
  dcl-s lee ind inz(*off);
  dcl-s pAn pointer;
  dcl-s an  int(10) dim(2) based(pAn);
  pF = apFilas(apN) + aEnt64(y - apY0(apN)) * 16;
  if apObra = AP_GUARDA;
    pT = apTramos(apN) + f(1) * 8;
    p = apViejo(apN) + f(2) * 16;
    blanca = *off;
    if apCapa(apN) = liCapa;
      blanca = liB(y + 1) <= liA(y + 1);
      lee = not blanca;                  // hacer que valga un tramo lejos de lo pintado es blanquear la fila de uno a otro
      pAn = apAntes(apN) + aEnt64(y - apY0(apN)) * 8;
      an(1) = liA(y + 1);
      an(2) = liB(y + 1);
    endif;
    vir(y - apY0(apN) + 1) = %si(blanca : 1 : %si(lee : 2 : 0));
  endif;
  pR = apMasc(apN) + aEnt64(y) * ancho;
  x = apX0(apN);
  dow x < apX1(apN) or a >= 0;
    z = %min(x + AP_BLOQUE : apX1(apN));
    no = x < z;
    if no;
      no = not apLleno(pR + x : z - x);
    endif;
    if no and a < 0;
      a = x;
    elseif not no and a >= 0;            // se acaba un tramo
      nT += 1;
      nP += x - a;
      if apObra = AP_GUARDA;
        t(1) = a;
        t(2) = x;
        pT += 8;
        if lee;
          liLee(y : a : x : p - aEnt64(a) * 16);
        elseif not blanca;
          liVale(apCapa(apN) : y : a : x);
          copia(p : apCapa(apN) + (aEnt64(y) * ancho + a) * 16 : aEnt64(x - a) * 16);
        endif;
        p += aEnt64(x - a) * 16;
      endif;
      a = -1;
    endif;
    x = z;
  enddo;
  if apObra = AP_CUENTA;
    f(1) = nT;
    f(2) = nP;
  endif;
end-proc;

dcl-proc apFilaMezcla;
  dcl-pi *n;
    y int(10) value;
  end-pi;
  dcl-s pF pointer;
  dcl-s f  int(20) dim(4) based(pF);
  dcl-s pT pointer;
  dcl-s t  int(10) dim(2) based(pT);
  dcl-s p  pointer;
  dcl-s i  int(20);
  dcl-s o  int(20);
  dcl-s vir uns(3) dim(1) based(apVirgen(apN));
  dcl-s pAn pointer;
  dcl-s an  int(10) dim(2) based(pAn);
  pF = apFilas(apN) + aEnt64(y - apY0(apN)) * 16;
  pT = apTramos(apN) + f(1) * 8;
  p = apViejo(apN) + f(2) * 16;
  if vir(y - apY0(apN) + 1) = 1;
    for i = f(1) to f(3) - 1;            // solo donde se ha pintado algo
      if t(1) < liB(y + 1) and t(2) > liA(y + 1);
        o = aEnt64(y) * ancho + t(1);
        liBlanco(p : 0 : t(2) - t(1));
        liVale(apCapa(apN) : y : t(1) : t(2));
        apMezcla(apCapa(apN) + o * 16 : p : apMasc(apN) + o : t(2) - t(1));
      endif;
      p += aEnt64(t(2) - t(1)) * 16;
      pT += 8;
    endfor;
    return;
  endif;
  pAn = apAntes(apN) + aEnt64(y - apY0(apN)) * 8;
  for i = f(1) to f(3) - 1;
    if vir(y - apY0(apN) + 1) = 2;
      if t(1) >= liB(y + 1) or t(2) <= liA(y + 1);         // ni habia nada ni lo hay
        p += aEnt64(t(2) - t(1)) * 16;
        pT += 8;
        iter;
      endif;
      if t(1) < an(1);                   // lo que entonces no valia: el blanco de ahora, como en las virgenes
        liBlanco(p : 0 : %min(t(2) : an(1)) - t(1));
      endif;
      if t(2) > an(2);
        liBlanco(p : %max(t(1) : an(2)) - t(1) : t(2) - t(1));
      endif;
    endif;
    o = aEnt64(y) * ancho + t(1);
    liVale(apCapa(apN) : y : t(1) : t(2));
    apMezcla(apCapa(apN) + o * 16 : p : apMasc(apN) + o : t(2) - t(1));
    p += aEnt64(t(2) - t(1)) * 16;
    pT += 8;
  endfor;
end-proc;

dcl-proc apLleno;            // n pixeles, AP_BLOQUE como mucho, que lo dejan pasar todo?
  dcl-pi *n ind;
    pR pointer value;
    n  int(10) value;
  end-pi;
  dcl-s r uns(3) dim(AP_BLOQUE) based(pR);
  dcl-s t int(10) inz(255);
  dcl-s i int(10);
  if n = AP_BLOQUE;                      // lo normal: con el largo fijo va de una vez
    for i = 1 to AP_BLOQUE;
      t = %bitand(t : r(i));
    endfor;
  else;
    for i = 1 to n;
      t = %bitand(t : r(i));
    endfor;
  endif;
  return t = 255;
end-proc;

// Quita la mascara de ahora, hasta que se acabe el nivel que la puso. *off si no se puede.
dcl-proc apAplaza;
  dcl-pi *n ind;
  end-pi;
  dcl-s pF pointer;
  dcl-s f  int(20) dim(1) based(pF);
  dcl-s pC pointer;
  dcl-s gd float(8) dim(NE) based(pC);
  dcl-s p  pointer inz(*null);
  dcl-s pT pointer inz(*null);
  dcl-s k  int(10);
  dcl-s i  int(10);
  dcl-s h  int(10);
  dcl-s nT int(20) inz(0);
  dcl-s nP int(20) inz(0);
  dcl-s v  int(20);
  dcl-s u  int(20);
  dcl-s area int(20);
  dcl-s cabe int(20);
  k = apDueno();
  if k = 0;
    return *off;
  endif;
  pC = %addr(estados) + aEnt64(k - 1) * 512;       // lo que se pinte hasta entonces no se sale de aqui
  h = %int(gd(G_REC + 4)) - %int(gd(G_REC + 2));
  pF = reserva(aEnt64(h + 1) * 16);
  if pF = *null;
    return *off;
  endif;
  czEntera();
  gcVuelca();                                      // lo que espera, con su mascara, va debajo
  franjasVuelca();
  if pCapa = liCapa;
    colaVuelca();
  endif;
  apN += 1;                                        // de momento, para los hilos
  apX0(apN) = %int(gd(G_REC + 1));
  apY0(apN) = %int(gd(G_REC + 2));
  apX1(apN) = %int(gd(G_REC + 3));
  apY1(apN) = apY0(apN) + h;
  apMasc(apN) = pRecorte(k);
  apFilas(apN) = pF;
  area = aEnt64(apX1(apN) - apX0(apN)) * h;
  apReparte(AP_CUENTA : area);
  for i = 0 to h - 1;                              // de cuantos a donde empiezan
    v = f(2 * i + 1);
    u = f(2 * i + 2);
    f(2 * i + 1) = nT;
    f(2 * i + 2) = nP;
    nT += v;
    nP += u;
  endfor;
  f(2 * h + 1) = nT;
  f(2 * h + 2) = nP;
  cabe = (nP + 1) * 16;
  v = aEnt64(ancho) * alto;
  if apVivo + nP <= %max(v : %min(AP_VIVO * v : AP_JUNTOS));
    pT = reserva((nT + 1) * 8);
    if apCabe >= cabe;
      p = apSobra;
      cabe = apCabe;
      apSobra = *null;
      apCabe = 0;
    else;
      p = reserva(cabe);
    endif;
  endif;
  apVirgen(apN) = reserva(h + 1);
  apAntes(apN) = reserva(aEnt64(h + 1) * 8);
  if p = *null or pT = *null or apVirgen(apN) = *null or apAntes(apN) = *null;
    libera(apVirgen(apN));
    libera(apAntes(apN));
    libera(pF);
    libera(pT);
    libera(p);
    apN -= 1;
    return *off;
  endif;
  reEstado = 0;                                    // si se estaban contando recortes, estos ya se quedan aqui
  apNivel(apN) = k;
  apCapa(apN) = pCapa;
  apTam(apN) = tamMio(k);
  apTramos(apN) = pT;
  apViejo(apN) = p;
  apSitio(apN) = cabe;
  apN1(apN) = nP;
  apVivo += nP;
  apGasto += nP + area / 16.0;
  esMio(k) = *off;                                 // pasa a ser de aqui; sigue contando en nMias
  tamMio(k) = 0;
  apReparte(AP_GUARDA : nP);
  for i = k to nivel;
    pRecorte(i) = *null;
  endfor;
  return *on;
end-proc;

// Se acaba el nivel del ultimo aplazado: se mezcla con lo que habia
dcl-proc apCierra;
  if reEstado > 0;
    reCierra();
  endif;
  franjasVuelca();
  gcVuelca();
  if apCapa(apN) = liCapa;
    colaVuelca();
  endif;
  if pError = *null;
    apReparte(AP_MEZCLA : apN1(apN));
  endif;
  recorteSuelta(apMasc(apN) : apTam(apN));
  nMias -= 1;
  apSuelta();
end-proc;

dcl-proc apMezcla;           // n pixeles: d = v + (d - v) x mascara
  dcl-pi *n;
    pD pointer value;
    pV pointer value;
    pR pointer value;
    n  int(10) value;
  end-pi;
  dcl-s d float(4) dim(4) based(pD);
  dcl-s v float(4) dim(4) based(pV);
  dcl-s r uns(3) dim(AP_BLOQUE) based(pR);
  dcl-s i int(10) inz(0);
  dcl-s j int(10);
  dcl-s k int(10);
  dcl-s m int(10);
  dcl-s o int(10);
  dcl-s t int(10);
  dcl-s f float(4);
  dow i < n;
    m = %min(AP_BLOQUE : n - i);
    o = 0;
    t = 255;
    for j = 1 to m;
      o = %bitor(o : r(j));
      t = %bitand(t : r(j));
    endfor;
    if o = 0;
      copia(pD : pV : m * 16);
    elseif t < 255;
      for j = 1 to m;
        f = r(j) * ENTRE255;
        if r(j) < 255;
          for k = 1 to 4;
            d(k) = v(k) + (d(k) - v(k)) * f;
          endfor;
        endif;
        pD += 16;
        pV += 16;
      endfor;
      pD -= m * 16;
      pV -= m * 16;
    endif;
    pD += m * 16;
    pV += m * 16;
    pR += m;
    i += m;
  enddo;
end-proc;
