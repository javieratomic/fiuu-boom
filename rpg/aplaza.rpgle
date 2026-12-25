**FREE
// Fiuu-Boom: recortes aplazados. Un recorte que no es un rectangulo de pixeles es una mascara, y las vias rapidas no la miran:
// pintan de corrido, a veces a bytes. Cuando una de ellas la encuentra puesta y merece la pena, se guarda lo que hay
// donde la mascara no lo deja pasar todo, se quita la mascara y se sigue como si no estuviera. Al acabar el nivel de
// estado que la puso, se mezcla una sola vez: nuevo = viejo + (dibujado - viejo) x mascara, en los cuatro canales. Dentro
// sale lo mismo; en el borde, mejor: lo que se toca dentro del recorte no deja ver el fondo por las juntas.
//
// Solo cuesta por los pixeles del borde y de fuera, dentro de la caja del recorte. Aun asi, lo que no es pesado de por si
// (un relleno, una linea, un formulario) lo pide solo a la de AP_VECES con el mismo recorte, y con un tope por pagina; o ya
// con lo primero, si el contenido trae mas detras (apMira): pintar dos cosas con la mascara deja ver la de debajo en el borde.

dcl-c AP_MAX    32;          // aplazados a la vez, unos dentro de otros
dcl-c AP_VECES  8;
dcl-c AP_TOPE   16;          // paginas enteras que se pueden guardar en una
dcl-c AP_VIVO   6;           // y a la vez
dcl-c AP_PRONTO 4;           // y lo que se puede guardar sin esperar a las AP_VECES
dcl-c AP_LEJOS  4096;        // bytes que se miran por delante
dcl-c AP_BLOQUE 16;          // pixeles que se miran de una vez

dcl-s apN      int(10);
dcl-s apNivel  int(10) dim(AP_MAX);     // el nivel que puso el recorte
dcl-s apCapa   pointer dim(AP_MAX);
dcl-s apMasc   pointer dim(AP_MAX);
dcl-s apTam    int(20) dim(AP_MAX);     // bytes de la mascara
dcl-s apViejo  pointer dim(AP_MAX);     // lo que habia: los trozos de las filas, seguidos
dcl-s apFilas  pointer dim(AP_MAX);     // por fila: de donde a donde
dcl-s apY0     int(10) dim(AP_MAX);
dcl-s apY1     int(10) dim(AP_MAX);
dcl-s apN1     int(20) dim(AP_MAX);     // cuantos pixeles son
dcl-s apVivo   float(8);                // los de todos los que siguen
dcl-s apGasto  float(8);                // y los de toda la pagina
dcl-s apCuenta int(10) dim(MAXESTADO);  // las veces que se ha pedido, por el nivel que puso el recorte

dcl-proc apEstrena;          // empieza una pagina
  dow apN > 0;
    apSuelta();
  enddo;
  apVivo = 0;
  apGasto = 0;
end-proc;

dcl-proc apSuelta;
  libera(apViejo(apN));
  libera(apFilas(apN));
  apVivo -= apN1(apN);
  apN -= 1;
end-proc;

// El nivel que puso la mascara de ahora, si se puede aplazar; si no, 0
dcl-proc apDueno;
  dcl-pi *n int(10);
  end-pi;
  dcl-s k int(10);
  if pRecorte(nivel) = *null or capaKo or enTextura or apuntando or oculto > 0 or reEstado > 0 or apN >= AP_MAX
     or g(G_REC + 3) <= g(G_REC + 1) or g(G_REC + 4) <= g(G_REC + 2);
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

// Lo primero que se hace con un recorte de forma libre (cl, que acaba en pos): si antes de que se quite el recorte se pinta
// algo mas, se aplaza ya. Solo se mira en este contenido; si no se ve el final, es que hay mas.
dcl-proc apMira;
  dcl-pi *n;
    pBuf  pointer value;
    tam   int(20) value;
    pos   int(20) value;
    cl    int(20) value;
    suelo int(10) value;
  end-pi;
  dcl-s b    uns(3) dim(1) based(pBuf);
  dcl-s fin  int(20);
  dcl-s prof int(10);
  dcl-s i    int(10);
  dcl-s t    int(10);
  dcl-s k    int(10);
  dcl-s tk   int(20) dim(2);
  dcl-s re   int(10);
  dcl-s mas  ind inz(*on);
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
  prof = nivel;
  tk(1) = tkIni;
  tk(2) = tkFin;
  fin = %min(tam : pos + AP_LEJOS);
  dow pos < fin;
    t = pieza(pBuf : tam : pos);
    if t = T_FIN;
      mas = *off;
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
          mas = *off;
          leave;
        endif;
      elseif apPinta(cl);
        leave;
      elseif (cl = c_Wmay or cl = c_Wmayast) and re = 1 and prof = reNivel;    // una ristra de recortes: es de recortes.rpgle
        apCuenta(k) = 0;
        mas = *off;
        leave;
      endif;
    endif;
  enddo;
  tkIni = tk(1);
  tkFin = tk(2);
  if mas;
    if re > 0;
      reCierra();
    endif;
    apAplaza();
  endif;
end-proc;

// Los pixeles [a, z) de la fila que la mascara no deja pasar enteros, contando desde el primero de la caja
dcl-proc apBordes;
  dcl-pi *n;
    pR pointer value;
    n  int(10) value;
    a  int(10);
    z  int(10);
  end-pi;
  dcl-s r uns(3) dim(1) based(pR);
  a = 0;
  dow a + AP_BLOQUE <= n and apLleno(pR + a);
    a += AP_BLOQUE;
  enddo;
  dow a < n and r(%min(a : n - 1) + 1) = 255;
    a += 1;
  enddo;
  z = n;
  dow z - AP_BLOQUE >= a and apLleno(pR + z - AP_BLOQUE);
    z -= AP_BLOQUE;
  enddo;
  dow z > a and r(%max(z : 1)) = 255;
    z -= 1;
  enddo;
end-proc;

dcl-proc apLleno inline;     // AP_BLOQUE pixeles que lo dejan pasar todo?
  dcl-pi *n ind;
    pR pointer value;
  end-pi;
  dcl-s r uns(3) dim(AP_BLOQUE) based(pR);
  dcl-s t int(10) inz(255);
  dcl-s i int(10);
  for i = 1 to AP_BLOQUE;
    t = %bitand(t : r(i));
  endfor;
  return t = 255;
end-proc;

// Quita la mascara de ahora, hasta que se acabe el nivel que la puso. *off si no se puede.
dcl-proc apAplaza;
  dcl-pi *n ind;
  end-pi;
  dcl-s pF pointer;
  dcl-s f  int(10) dim(1) based(pF);
  dcl-s pC pointer;
  dcl-s gd float(8) dim(NE) based(pC);
  dcl-s p  pointer;
  dcl-s k  int(10);
  dcl-s i  int(10);
  dcl-s y  int(10);
  dcl-s y0 int(10);
  dcl-s y1 int(10);
  dcl-s x0 int(10);
  dcl-s w  int(10);
  dcl-s a  int(10);
  dcl-s z  int(10);
  dcl-s n  int(20) inz(0);
  k = apDueno();
  if k = 0;
    return *off;
  endif;
  pC = %addr(estados) + aEnt64(k - 1) * 512;       // lo que se pinte hasta entonces no se sale de aqui
  x0 = %int(gd(G_REC + 1));
  y0 = %int(gd(G_REC + 2));
  w = %int(gd(G_REC + 3)) - x0;
  y1 = %int(gd(G_REC + 4));
  pF = reserva(aEnt64(y1 - y0) * 8);
  if pF = *null;
    return *off;
  endif;
  for y = 0 to y1 - y0 - 1;
    apBordes(pRecorte(k) + aEnt64(y0 + y) * ancho + x0 : w : a : z);
    f(2 * y + 1) = x0 + a;
    f(2 * y + 2) = x0 + z;
    n += z - a;
  endfor;
  p = *null;
  if apVivo + n <= AP_VIVO * aEnt64(ancho) * alto;
    p = reserva((n + 1) * 16);
  endif;
  if p = *null;
    libera(pF);
    return *off;
  endif;
  apN += 1;
  apNivel(apN) = k;
  apCapa(apN) = pCapa;
  apMasc(apN) = pRecorte(k);
  apTam(apN) = tamMio(k);
  apViejo(apN) = p;
  apN1(apN) = n;
  apVivo += n;
  apFilas(apN) = pF;
  apY0(apN) = y0;
  apY1(apN) = y1;
  apGasto += n + aEnt64(w) * (y1 - y0) / 16.0;
  esMio(k) = *off;                                 // pasa a ser de aqui; sigue contando en nMias
  tamMio(k) = 0;
  gcVuelca();                                      // lo que espera, con su mascara, va debajo
  franjasVuelca();
  if pCapa = liCapa;
    colaVuelca();
  endif;
  for y = y0 to y1 - 1;
    a = f(2 * (y - y0) + 1);
    z = f(2 * (y - y0) + 2);
    if z > a;
      liVale(pCapa : y : a : z);
      copia(p : pCapa + (aEnt64(y) * ancho + a) * 16 : aEnt64(z - a) * 16);
      p += aEnt64(z - a) * 16;
    endif;
  endfor;
  for i = k to nivel;
    pRecorte(i) = *null;
  endfor;
  return *on;
end-proc;

// Se acaba el nivel del ultimo aplazado: se mezcla con lo que habia
dcl-proc apCierra;
  dcl-s pF pointer;
  dcl-s f  int(10) dim(1) based(pF);
  dcl-s p  pointer;
  dcl-s y  int(10);
  dcl-s a  int(10);
  dcl-s z  int(10);
  if reEstado > 0;
    reCierra();
  endif;
  franjasVuelca();
  gcVuelca();
  if apCapa(apN) = liCapa;
    colaVuelca();
  endif;
  pF = apFilas(apN);
  p = apViejo(apN);
  if pError = *null;
    for y = apY0(apN) to apY1(apN) - 1;
      a = f(2 * (y - apY0(apN)) + 1);
      z = f(2 * (y - apY0(apN)) + 2);
      if z > a;
        liVale(apCapa(apN) : y : a : z);
        apMezcla(apCapa(apN) + (aEnt64(y) * ancho + a) * 16 : p : apMasc(apN) + aEnt64(y) * ancho + a : z - a);
        p += aEnt64(z - a) * 16;
      endif;
    endfor;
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
