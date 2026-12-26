**FREE
// Fiuu-Boom: muchos recortes seguidos en el mismo nivel de estado, con rellenos lisos que cubren todo
// lo que dejan ver. En vez de intersecar mascaras de 8 bits (que redondean en cada paso) y repintar la
// pagina, se guardan los recortes y se aplican por bandas de filas, repartidas entre hilos. De cada linea
// de muestreo se lleva la lista de tramos que siguen vivos. Un relleno que lo cubre todo solo cambia el
// color pendiente; cuando un recorte deja fuera un trozo de tramo, ese trozo se queda ya con el color
// que tenia. Cualquier otra cosa (texto, otro relleno, un Q que cierra el nivel...) llama a reCierra, que
// deja la capa y la mascara como si se hubiera hecho paso a paso, y se sigue por el camino general.

dcl-c RE_MIN   8;                // a partir de cuantos recortes seguidos se guardan
dcl-c RE_VER   16384;            // letras que se miran por delante, como mucho
dcl-c RE_LOTE  4096;             // recortes por tanda
dcl-c RE_ARI   400000;           // y aristas
dcl-c RE_MAX   20000;            // aristas de un recorte: con mas, por el camino general
dcl-c RE_FILAS 8;                // filas de pixeles por banda
dcl-c RE_LIN   128;              // y lineas: RE_FILAS * SUB
dcl-c RE_TOCAN 16;               // aristas de un lado que se miran a la vez en una banda
dcl-c RE_GRUPO 32;               // recortes que prepara un hilo de una vez

dcl-s reEstado int(10);          // 0 nada; 1 contando (se recorta como siempre); 2 guardando
dcl-s reNivel  int(10);
dcl-s reVirgen ind;              // antes del primero no se habia pintado nada en la pagina
dcl-s reTotal  int(20);
dcl-s reBuf    pointer;          // por donde va el contenido, y hasta donde se puede leer
dcl-s rePos    int(20);
dcl-s reTam    int(20);
dcl-s reAntes  ind;              // se guardan sin haber llegado a RE_MIN (reVienen)
dcl-s reNoVer  ind;              // en esta pagina ya no ha servido: no se mira mas
dcl-s reCaja   float(8) dim(4);  // el recorte rectangular antes del primero
dcl-s reHay    ind;              // hay color pendiente
dcl-s reR      float(8);
dcl-s reG      float(8);
dcl-s reB      float(8);
dcl-s pReA     pointer;          // aristas de la tanda, como en pAri
dcl-s nReA     int(20);
dcl-s capReA   int(20);
dcl-s pReC     pointer;          // recortes: primera arista, cuantas, par-impar, si hay color, r, g y b
dcl-s nReC     int(20);
dcl-s reNBan   int(10);
dcl-s pReBan   pointer;          // por banda: sus tramos (pointer) y sus cuentas (pointer)
dcl-s pReOrd   pointer;          // en que orden se hacen las bandas, en int(10), o *null: como van
dcl-s reMal    ind;

// La tanda que se esta aplicando mientras se lee la siguiente
dcl-s reHilo   int(20);
dcl-s reAndando ind;
dcl-s pReWA    pointer;          // sus aristas
dcl-s capReWA  int(20);
dcl-s pReWC    pointer;          // y sus recortes
dcl-s nReW     int(20);
dcl-s pReRec   pointer;          // los recortes que se estan aplicando
dcl-s pReGru   pointer;          // por grupo, 8 numeros: indices y aristas por bandas (pointer), lo que cabe en
                                 // cada uno y cuantos recortes son (int(20))

// Lo que ocupa la cuenta de una banda: tramos de cada linea y, detras, esto
dcl-c RB_CAP   129;              // tramos que caben por linea
dcl-c RB_EMPE  130;              // ya se le ha hecho sitio al color en la capa
dcl-c RB_VIVA  131;              // queda algun tramo

// ------------------------------------------------------------------ guardar

// Operadores que no pintan ni miran la capa ni la mascara (o que ya avisan ellos)
dcl-proc reNeutro;
  dcl-pi *n ind;
    cl int(20) value;
  end-pi;
  if cl = c_Qmay;
    return nivel > reNivel;
  endif;
  return cl = c_l or cl = c_c or cl = c_v or cl = c_y or cl = c_m or cl = c_h or cl = c_re or cl = c_n
    or cl = c_f or cl = c_fast or cl = c_Wmay or cl = c_Wmayast or cl = c_rg or cl = c_g or cl = c_k
    or cl = c_cs or cl = c_sc or cl = c_scn or cl = c_CmaySmay or cl = c_SmayCmay or cl = c_SmayCmayNmay
    or cl = c_Fmay or cl = c_q or cl = c_cm or cl = c_ri or cl = c_i or cl = c_w or cl = c_Jmay or cl = c_j
    or cl = c_Mmay or cl = c_d or cl = c_Gmay or cl = c_RmayGmay or cl = c_Kmay
    or cl = c_BmayMmayCmay or cl = c_BmayDmayCmay or cl = c_EmayMmayCmay or cl = c_MmayPmay or cl = c_DmayPmay;
end-proc;

// Apunta las aristas que hay como un recorte mas. Lo que cae a la derecha, encima o debajo de lo vivo sobra.
dcl-proc reApunta;
  dcl-pi *n ind;
    parImpar ind value;
  end-pi;
  dcl-s a float(8) dim(1) based(pAri);
  dcl-s b float(8) dim(1) based(pReA);
  dcl-s c float(8) dim(1) based(pReC);
  dcl-s i int(20);
  dcl-s k int(10);
  dcl-s p pointer;
  dcl-s n int(20);
  dcl-s x1 float(8);
  dcl-s y0 float(8);
  dcl-s y1 float(8);
  if pReC = *null;
    pReC = reserva(RE_LOTE * 64);
  endif;
  if nReA + nAri > capReA;
    n = (nReA + nAri) * 2 + 4096;
    p = amplia(pReA : n * 40);
    if p <> *null;
      pReA = p;
      capReA = n;
    endif;
  endif;
  if pReC = *null or nReA + nAri > capReA;
    return *off;
  endif;
  y0 = g(G_REC + 2);
  x1 = g(G_REC + 3);
  y1 = g(G_REC + 4);
  n = nReA;
  for i = 0 to nAri - 1;
    if a(i * 5 + 4) > y0 and a(i * 5 + 2) < y1 and (a(i * 5 + 1) < x1 or a(i * 5 + 3) < x1);
      for k = 1 to 5;
        b(n * 5 + k) = a(i * 5 + k);
      endfor;
      n += 1;
    endif;
  endfor;
  c(nReC * 8 + 1) = nReA;
  c(nReC * 8 + 2) = n - nReA;
  c(nReC * 8 + 3) = %si(parImpar : 1 : 0);
  c(nReC * 8 + 4) = %si(reHay : 1 : 0);
  c(nReC * 8 + 5) = reR;
  c(nReC * 8 + 6) = reG;
  c(nReC * 8 + 7) = reB;
  nReC += 1;
  nReA = n;
  return *on;
end-proc;

// Sigue la pagina en blanco, sin nada a medias?
dcl-proc reBlanca;
  dcl-pi *n ind;
  end-pi;
  dcl-s y int(10);
  dcl-s n int(10) inz(0);
  if pCapa <> liCapa or quN > 0 or frN > 0 or gcN > 0;
    return *off;
  endif;
  for y = 1 to alto;
    n += %si(liB(y) > liA(y) : 1 : 0);
  endfor;
  return n = 0;
end-proc;

// Los primeros recortes se han pintado como siempre, y donde sus bordes caen en los mismos pixeles unos colores han
// tapado a otros de mas. Si la pagina estaba en blanco, se deja como estaba y se vuelven a hacer con los demas; si no,
// se quedan sin color, que ya esta puesto.
dcl-proc reRepasa;
  dcl-s c float(8) dim(1) based(pReC);
  dcl-s i int(20);
  if reVirgen and pCapa = liCapa;
    for i = 1 to alto;
      liA(i) = 0;
      liB(i) = 0;
      liC(i) = 0;
      liD(i) = 0;
    endfor;
    return;
  endif;
  for i = 0 to nReC - 1;
    c(i * 8 + 4) = 0;
  endfor;
  reHay = *off;
end-proc;

// Extremos de un camino: ninguno aun, y con un punto mas
dcl-proc reExtremos;
  dcl-pi *n;
    pC pointer value;
  end-pi;
  dcl-s c float(8) dim(4) based(pC);
  c(1) = 1e300;
  c(2) = 1e300;
  c(3) = -1e300;
  c(4) = -1e300;
end-proc;

dcl-proc reEstira;
  dcl-pi *n;
    pC pointer value;
    pM pointer value;
    x  float(8) value;
    y  float(8) value;
  end-pi;
  dcl-s c float(8) dim(4) based(pC);
  dcl-s m float(8) dim(6) based(pM);
  dcl-s u float(8);
  dcl-s v float(8);
  u = m(1) * x + m(3) * y + m(5);
  v = m(2) * x + m(4) * y + m(6);
  c(1) = %min(c(1) : u);
  c(2) = %min(c(2) : v);
  c(3) = %max(c(3) : u);
  c(4) = %max(c(4) : v);
end-proc;

// Vienen detras de este, en el mismo nivel, bastantes recortes como para guardarlos desde el primero? Si no, se pintaria
// media docena de veces la pagina para nada. Solo se mira por encima, y poco. Los rellenos de en medio han de poder cubrir
// lo que deja ver el primero (los extremos de su camino, en pixeles): con otro habria que dejarlo ya.
dcl-proc reVienen;
  dcl-pi *n ind;
  end-pi;
  dcl-s b    uns(3) dim(1) based(reBuf);
  dcl-s i    int(20);
  dcl-s tope int(20);
  dcl-s t    int(10);
  dcl-s cl   int(20);
  dcl-s j    int(20);
  dcl-s n    int(10) inz(1);
  dcl-s niv  int(10) inz(0);
  dcl-s num  float(8) dim(6);      // los ultimos seis numeros
  dcl-s nNum int(10) inz(0);
  dcl-s m    float(8) dim(6);
  dcl-s c    float(8) dim(4);      // de donde a donde va el camino, y lo que hay que cubrir
  dcl-s v    float(8) dim(4);
  dcl-s w    ind inz(*off);        // hay un recorte pendiente
  dcl-s otra ind inz(*off);        // en un nivel de mas arriba, con otra matriz
  if reBuf = *null;
    return *off;
  endif;
  copia(%addr(m) : %addr(g) : 48);
  v(1) = %max(g(G_REC + 1) : ariX0);
  v(2) = %max(g(G_REC + 2) : ariY0);
  v(3) = %min(g(G_REC + 3) : ariX1);
  v(4) = %min(g(G_REC + 4) : ariY1);
  reExtremos(%addr(c));
  i = rePos;
  tope = %min(reTam : rePos + RE_VER);
  dow i < tope and n < RE_MIN;
    t = pieza(reBuf : tope : i);
    if t = T_FIN or t = T_NOMBRE and tkFin >= tope;
      leave;
    elseif t = T_NUMERO;
      for j = 1 to 5;
        num(j) = num(j + 1);
      endfor;
      num(6) = tkNum;
      nNum += 1;
    elseif t = T_PALABRA;
      if tkFin >= tope or tkFin - tkIni > 7;
        leave;
      endif;
      cl = 0;
      for j = 1 to tkFin - tkIni;
        cl = cl * 256 + b(tkIni + j);
      endfor;
      if cl = c_q;
        niv += 1;
      elseif cl = c_Qmay;
        niv -= 1;
        if niv < 0;
          leave;
        endif;
        otra = otra and niv > 0;
      elseif not reNeutro(cl);
        leave;
      elseif cl = c_f or cl = c_Fmay or cl = c_fast;
        if w or otra or c(1) > v(1) + 0.0001 or c(2) > v(2) + 0.0001 or c(3) < v(3) - 0.0001 or c(4) < v(4) - 0.0001;
          leave;
        endif;
        reExtremos(%addr(c));
      elseif cl = c_n;
        reExtremos(%addr(c));
        w = *off;
      elseif cl = c_Wmay or cl = c_Wmayast;
        w = *on;
        n += %si(niv = 0 : 1 : 0);
      elseif cl = c_cm and nNum >= 6;
        if niv = 0;
          multiplica(%addr(num) : %addr(m) : %addr(m));
        endif;
        otra = niv > 0;
      elseif cl = c_re and nNum >= 4;
        reEstira(%addr(c) : %addr(m) : num(3) : num(4));
        reEstira(%addr(c) : %addr(m) : num(3) + num(5) : num(4));
        reEstira(%addr(c) : %addr(m) : num(3) : num(4) + num(6));
        reEstira(%addr(c) : %addr(m) : num(3) + num(5) : num(4) + num(6));
      elseif cl = c_m or cl = c_l or cl = c_c or cl = c_v or cl = c_y;
        j = %si(cl = c_c : 1 : %si(cl = c_v or cl = c_y : 3 : 5));
        for j = %max(j : 7 - nNum) to 5 by 2;
          reEstira(%addr(c) : %addr(m) : num(j) : num(j + 1));
        endfor;
      endif;
      nNum = 0;
    endif;
  enddo;
  return n >= RE_MIN;
end-proc;

// Un recorte con las aristas que hay. *on si queda guardado; si no, hay que hacerlo como siempre.
dcl-proc reRecorta;
  dcl-pi *n ind;
    parImpar ind value;
  end-pi;
  dcl-s i int(10);
  if reEstado > 0 and (nivel <> reNivel or nAri > RE_MAX);
    reCierra();
  endif;
  if reEstado = 0;
    if nAri = 0 or nAri > RE_MAX or esCaja() or g(G_REC + 3) <= g(G_REC + 1) or g(G_REC + 4) <= g(G_REC + 2);
      return *off;
    endif;
    if not apPide(AP_VECES);
      return *off;
    endif;
    reEstado = 1;
    reNivel = nivel;
    reTotal = 0;
    reHay = *off;
    reTaN = 0;
    reVirgen = reBlanca();
    nReA = 0;
    nReC = 0;
    for i = 1 to 4;
      reCaja(i) = g(G_REC + i);
    endfor;
  endif;
  if not reApunta(parImpar);
    if reEstado = 2;
      falla('no hay memoria para los recortes');
    endif;
    reEstado = 0;
    return *off;
  endif;
  reTotal += 1;
  if reEstado = 1;
    if nReA > RE_ARI;
      reEstado = 0;
    endif;
    if reEstado = 0;
      return *off;
    elseif reTotal < RE_MIN;
      reAntes = reTotal = 1 and not reNoVer and reVienen();
      if not reAntes;
        return *off;
      endif;
    endif;
    if not reEmpieza();
      reEstado = 0;
      return *off;
    endif;
    if not recorteSuyo();        // reAcaba la llenara
      reSuelta();
      reEstado = 0;
      return *off;
    endif;
    czApunta(*off);
    czFalta(nivel) = *off;
    reRepasa();
    reEstado = 2;
  endif;
  encoge(cSuelo(entre(ariX0 : 0 : ancho)) : cSuelo(entre(ariY0 : 0 : alto)) :
         cTecho(entre(ariX1 : 0 : ancho)) : cTecho(entre(ariY1 : 0 : alto)));
  if nReA > RE_ARI or nReC >= RE_LOTE;
    reAplica();
  endif;
  return *on;
end-proc;

// ------------------------------------------------------------------ rellenos que lo cubren todo

// Con la pagina girada o inclinada, el relleno que lo tapa todo ya no es una caja derecha. Se comprueba una vez que ese
// poligono cubre lo vivo, y se apunta: como lo vivo solo mengua, valen luego el mismo y cualquiera que lo contenga.
dcl-c RE_LADOS 64;
dcl-s reTaN   int(10);           // lados del apuntado; 0, ninguno
dcl-s reTaA   float(8) dim(320);
dcl-s reTaY0  float(8);
dcl-s reTaY1  float(8);
dcl-s reFracaso int(10);         // veces que no ha salido en esta pagina
dcl-s rePasa   int(20);          // rellenos que faltan para volver a probar: cada vez el doble

dcl-proc reFalla;
  reFracaso = %min(reFracaso + 1 : 40);
  rePasa = 1;
  rePasa = %shl(rePasa : reFracaso) - 2;
end-proc;

// Hacia donde queda el poligono de las n aristas de pA en cada una: 1 a su derecha, -1 a su izquierda. *off si no es convexo
// o da mas de una vuelta.
dcl-proc reConvexo;
  dcl-pi *n ind;
    pA pointer value;
    n  int(20) value;
    pH pointer value;            // int(10), una por arista
  end-pi;
  dcl-s a  float(8) dim(1) based(pA);
  dcl-s h  int(10) dim(1) based(pH);
  dcl-s i  int(20);
  dcl-s j  int(20);
  dcl-s k  int(10);
  dcl-s dx float(8);
  dcl-s x  float(8);
  dcl-s y0 float(8) inz(1e30);
  dcl-s y1 float(8) inz(-1e30);
  dcl-s hi float(8) inz(0);
  dcl-s hd float(8) inz(0);
  dcl-s s  float(8) inz(0);
  if n < 2 or n > RE_LADOS;
    return *off;
  endif;
  for i = 0 to n - 1;
    y0 = %min(y0 : a(i * 5 + 2));
    y1 = %max(y1 : a(i * 5 + 4));
  endfor;
  for i = 0 to n - 1;
    h(i + 1) = 0;
    dx = (a(i * 5 + 3) - a(i * 5 + 1)) / (a(i * 5 + 4) - a(i * 5 + 2));
    if not (%abs(dx) < 1e6);
      return *off;
    endif;
    for j = 0 to n - 1;
      for k = 1 to 3 by 2;
        x = a(j * 5 + k) - (a(i * 5 + 1) + (a(j * 5 + k + 1) - a(i * 5 + 2)) * dx);
        if %abs(x) > 0.000001 * (1 + %abs(dx));
          if h(i + 1) <> %si(x > 0 : 1 : -1) and h(i + 1) <> 0;
            return *off;
          endif;
          h(i + 1) = %si(x > 0 : 1 : -1);
        endif;
      endfor;
    endfor;
    if h(i + 1) = 0 or (s <> 0 and a(i * 5 + 5) * h(i + 1) <> s);
      return *off;
    endif;
    s = a(i * 5 + 5) * h(i + 1);
    if h(i + 1) > 0;
      hi += a(i * 5 + 4) - a(i * 5 + 2);
    else;
      hd += a(i * 5 + 4) - a(i * 5 + 2);
    endif;
  endfor;
  return %abs(hi - (y1 - y0)) < 0.000001 and %abs(hd - (y1 - y0)) < 0.000001;
end-proc;

// El poligono de esas aristas, que va de y0 a y1, es el apuntado o lo contiene? Lo llaman tambien los hilos de taLee.
dcl-proc reTapa;
  dcl-pi *n ind;
    pA pointer value;
    n  int(20) value;
    y0 float(8) value;
    y1 float(8) value;
  end-pi;
  dcl-s a  float(8) dim(1) based(pA);
  dcl-s h  int(10) dim(RE_LADOS);
  dcl-s i  int(20);
  dcl-s j  int(20);
  dcl-s k  int(10);
  dcl-s dx float(8);
  dcl-s x  float(8);
  dcl-s mal int(10) inz(0);
  if reTaN = 0 or n < 2 or n > RE_LADOS;
    return *off;
  endif;
  if n = reTaN;
    for i = 1 to 5 * n;
      mal += %si(%abs(a(i) - reTaA(i)) < 0.000001 : 0 : 1);
    endfor;
    if mal = 0;
      return *on;
    endif;
  endif;
  if y0 > reTaY0 + 0.000001 or y1 < reTaY1 - 0.000001;
    return *off;
  endif;
  if not reConvexo(pA : n : %addr(h));
    return *off;
  endif;
  for i = 0 to n - 1;
    dx = (a(i * 5 + 3) - a(i * 5 + 1)) / (a(i * 5 + 4) - a(i * 5 + 2));
    for j = 0 to reTaN - 1;
      for k = 1 to 3 by 2;
        x = reTaA(j * 5 + k) - (a(i * 5 + 1) + (reTaA(j * 5 + k + 1) - a(i * 5 + 2)) * dx);
        if x * h(i + 1) < -0.000001 * (1 + %abs(dx));
          return *off;
        endif;
      endfor;
    endfor;
  endfor;
  return *on;
end-proc;

// La mascara del recorte aplazado k, si es de esta capa: lo que alguna no deja ver da igual. O *null. Solo esta escrita
// en su rectangulo (apX0, apY0, apX1 y apY1): fuera no deja ver nada
dcl-proc reVelo;
  dcl-pi *n pointer;
    k int(10) value;
  end-pi;
  return %si(apCapa(k) = pCapa : apMasc(k) : *null);
end-proc;

// Cubre el poligono que hay en pAri todo lo vivo, linea a linea? Si es asi, queda apuntado.
dcl-proc reVivo;
  dcl-pi *n ind;
  end-pi;
  dcl-s a  float(8) dim(1) based(pAri);
  dcl-s ba pointer dim(1) based(pReBan);
  dcl-s pV pointer;
  dcl-s v  float(8) dim(1) based(pV);
  dcl-s pN pointer;
  dcl-s n  int(10) dim(1) based(pN);
  dcl-s h  int(10) dim(RE_LADOS);
  dcl-s b  int(10);
  dcl-s k  int(10);
  dcl-s i  int(20);
  dcl-s z  int(20);
  dcl-s y  float(8);
  dcl-s x  float(8);
  dcl-s x0 float(8);
  dcl-s x1 float(8);
  dcl-s pM pointer;
  dcl-s mk uns(3) dim(1) based(pM);
  dcl-s m0 int(10) inz(0);       // de donde a donde deja ver la fila del todo; el borde, lo mezcla
  dcl-s m1 int(10);
  dcl-s hay   ind inz(*off);     // queda algo vivo, y se ha podido mirar algo
  dcl-s visto ind inz(*off);
  m1 = ancho;
  if not reConvexo(pAri : nAri : %addr(h));
    reFalla();
    return *off;
  endif;
  reAplica();
  reEspera();
  if pError <> *null;
    return *off;
  endif;
  for b = 0 to reNBan - 1;
    pV = ba(b * 2 + 1);
    pN = ba(b * 2 + 2);
    for k = 0 to RE_LIN - 1;
      if %rem(k : SUB) = 0 and reCaja(2) + b * RE_FILAS + %div(k : SUB) < alto;
        m0 = 0;
        m1 = ancho;
        for i = 1 to apN;
          pM = reVelo(%int(i));
          if pM <> *null;
            m0 = %max(m0 : apX0(i));
            z = aEnt64(%int(reCaja(2))) + b * RE_FILAS + %div(k : SUB);
            m1 = %si(z >= apY0(i) and z < apY1(i) : %min(m1 : apX1(i)) : 0);
            pM += z * ancho;
            dow m0 < m1 and mk(%min(m0 : ancho - 1) + 1) < 255;
              m0 += 1;
            enddo;
            dow m1 > m0 and mk(%max(m1 : 1)) < 255;
              m1 -= 1;
            enddo;
          endif;
        endfor;
      endif;
      hay = hay or n(k + 1) > 0;
      if n(k + 1) > 0 and m0 < m1;
        visto = *on;
        y = reCaja(2) + (b * RE_LIN + k + 0.5) * INVSUB;
        x0 = 1e30;
        x1 = -1e30;
        for i = 0 to nAri - 1;
          if a(i * 5 + 2) <= y and a(i * 5 + 4) > y;
            x = a(i * 5 + 1) + (y - a(i * 5 + 2)) * (a(i * 5 + 3) - a(i * 5 + 1)) / (a(i * 5 + 4) - a(i * 5 + 2));
            x0 = %min(x0 : x);
            x1 = %max(x1 : x);
          endif;
        endfor;
        z = aEnt64(k) * n(RB_CAP);
        // un 255 de la mascara puede ser un 254,5: en una linea, 0,03 de pixel
        if %max(v(z * 2 + 1) + 0.0001 : m0 + 0.04) < x0 or %min(v((z + n(k + 1) - 1) * 2 + 2) - 0.0001 : m1 - 0.04) > x1;
          reFalla();
          return *off;
        endif;
      endif;
    endfor;
  endfor;
  if hay and not visto;          // todo lo que se ve es borde de alguna: no se sabe
    reFalla();
    return *off;
  endif;
  reTaN = %int(nAri);
  copia(%addr(reTaA) : pAri : nAri * 40);
  reTaY0 = ariY0;
  reTaY1 = ariY1;
  return *on;
end-proc;

// La cobertura de lo vivo en la fila y de la pagina, sin lo que no deja ver un recorte aplazado, en pC
dcl-proc reFilaViva;
  dcl-pi *n;
    y  int(20) value;
    pC pointer value;
  end-pi;
  dcl-s ba  pointer dim(1) based(pReBan);
  dcl-s cob float(4) dim(1) based(pC);
  dcl-s pM  pointer;
  dcl-s mk  uns(3) dim(1) based(pM);
  dcl-s f   int(10);
  dcl-s b   int(10);
  dcl-s x   int(10);
  dcl-s dentro ind;
  if y < reCaja(2) or y >= reCaja(4);
    for x = 1 to ancho;
      cob(x) = 0;
    endfor;
    return;
  endif;
  f = %int(y - reCaja(2));
  b = %div(f : RE_FILAS);
  reCubre(ba(b * 2 + 1) : ba(b * 2 + 2) : f - b * RE_FILAS : pC);
  for f = 1 to apN;
    pM = reVelo(f);
    if pM <> *null;
      pM += y * ancho;
      dentro = y >= apY0(f) and y < apY1(f);
      for x = 1 to ancho;
        cob(x) = %si(dentro and x > apX0(f) and x <= apX1(f) and mk(x) = 255 : cob(x) : 0);
      endfor;
    endif;
  endfor;
end-proc;

// Si todo lo vivo es ahora de un solo color y opaco, ese es el pendiente. No se miran los pixeles pegados al borde: por ahi
// ha pasado el de recortes anteriores.
dcl-proc reLiso;
  dcl-pi *n ind;
  end-pi;
  dcl-s pC  pointer;
  dcl-s p0  pointer;             // la fila de antes, esta y la siguiente
  dcl-s p1  pointer;
  dcl-s p2  pointer;
  dcl-s c0  float(4) dim(1) based(p0);
  dcl-s c1  float(4) dim(1) based(p1);
  dcl-s c2  float(4) dim(1) based(p2);
  dcl-s pD  pointer;
  dcl-s d   float(4) dim(1) based(pD);
  dcl-s x   int(10);
  dcl-s y   int(20);
  dcl-s mal int(10) inz(0);
  dcl-s hay ind inz(*off);
  reAplica();
  reEspera();
  pC = reserva((ancho * 4 + 8) * 3);
  if pC = *null or pError <> *null;
    libera(pC);
    return *off;
  endif;
  p0 = pC;
  p1 = pC + ancho * 4 + 8;
  p2 = p1 + ancho * 4 + 8;
  y = %int(reCaja(2));
  reFilaViva(y - 1 : p0);
  reFilaViva(y : p1);
  for y = %int(reCaja(2)) to %int(reCaja(4)) - 1;
    reFilaViva(y + 1 : p2);
    liVale(pCapa : %int(y) : 0 : ancho);
    pD = pCapa + y * ancho * 16;
    for x = 2 to ancho - 1;
      if c1(x) > 0.999 and c1(x - 1) > 0.999 and c1(x + 1) > 0.999 and c0(x) > 0.999 and c2(x) > 0.999;
        if not hay;
          hay = *on;
          reR = d(4 * x - 3);
          reG = d(4 * x - 2);
          reB = d(4 * x - 1);
        endif;
        mal += %si(%abs(d(4 * x - 3) - reR) + %abs(d(4 * x - 2) - reG) + %abs(d(4 * x - 1) - reB) < 0.002
                   and d(4 * x) > 0.999 : 0 : 1);
      endif;
    endfor;
    if mal > 0;
      leave;
    endif;
    pD = p0;
    p0 = p1;
    p1 = p2;
    p2 = pD;
  endfor;
  libera(pC);
  if mal > 0 or not hay;
    reFalla();
    return *off;
  endif;
  reHay = *on;
  return *on;
end-proc;

// Un relleno o trazo del camino que hay. *on si es liso y cubre todo lo vivo: basta con apuntar el color. Si se
// transparenta o se funde, el que sale de ponerlo sobre el que hubiera, que ha de ser uno solo.
dcl-proc rePinta;
  dcl-pi *n ind;
    rellena int(10) value;
    traza   ind value;
  end-pi;
  dcl-s cubre ind;
  dcl-s i     int(10);
  dcl-s d     float(4) dim(4);
  dcl-s s     float(4) dim(4);
  if nivel = reNivel and rellena > 0 and not traza and g(G_RELL + C_PAT) < 0 and g(G_RELL + C_ESP) <> E_PATRON
     and not capaKo and pSuave(nivel) = *null and (g(G_FUSION) = 0 or fondoPara <> pCapa);
    aristasRelleno();
    cubre = esCaja() and ariX0 <= g(G_REC + 1) and ariX1 >= g(G_REC + 3)
            and ariY0 <= g(G_REC + 2) and ariY1 >= g(G_REC + 4);
    if cubre and g(G_RELL + C_ALFA) = 1 and g(G_FUSION) = 0;
      reR = g(G_RELL + 1);
      reG = g(G_RELL + 2);
      reB = g(G_RELL + 3);
      reHay = *on;
      return reEstado = 2;
    endif;
    if rePasa > 0;
      rePasa -= 1;
    elseif nAri >= 2 and nAri <= RE_LADOS;
      if reEstado = 1;             // se pinta como siempre, y se sigue contando
        reVirgen = *off;
        reHay = *off;
        return *off;
      endif;
      if not cubre;
        cubre = reTapa(pAri : nAri : ariY0 : ariY1);
      endif;
      if not cubre;
        cubre = reVivo();
      endif;
      if cubre and g(G_RELL + C_ALFA) = 1 and g(G_FUSION) = 0;
        reR = g(G_RELL + 1);
        reG = g(G_RELL + 2);
        reB = g(G_RELL + 3);
        reHay = *on;
        return *on;
      endif;
      if cubre and not reHay;
        cubre = reLiso();
      endif;
      if cubre;
        d(1) = reR;
        d(2) = reG;
        d(3) = reB;
        d(4) = 1;
        s(4) = g(G_RELL + C_ALFA);
        for i = 1 to 3;
          s(i) = g(G_RELL + i) * s(4);
        endfor;
        fundeFila(%addr(d) : %addr(s) : 1 : %int(g(G_FUSION)));
        reR = d(1);
        reG = d(2);
        reB = d(3);
        return *on;
      endif;
    endif;
  endif;
  reCierra();
  return *off;
end-proc;

// Una banda por cada RE_FILAS filas del recorte rectangular, viva entera
dcl-proc reEmpieza;
  dcl-pi *n ind;
  end-pi;
  dcl-s b  pointer dim(1) based(pReBan);
  dcl-s pV pointer;
  dcl-s v  float(8) dim(1) based(pV);
  dcl-s pN pointer;
  dcl-s n  int(10) dim(1) based(pN);
  dcl-s i  int(10);
  dcl-s k  int(10);
  reNBan = %int(%div(%int(reCaja(4) - reCaja(2)) + RE_FILAS - 1 : RE_FILAS));
  pReBan = reservaCeros(reNBan : 16);
  if pReGru = *null;
    pReGru = reservaCeros(%div(RE_LOTE : RE_GRUPO) : 64);
  endif;
  reMal = *off;
  if pReBan = *null or pReGru = *null;
    return *off;
  endif;
  for i = 0 to reNBan - 1;
    b(i * 2 + 1) = reserva(RE_LIN * 4 * 16);
    b(i * 2 + 2) = reservaCeros(RB_VIVA : 4);
    pV = b(i * 2 + 1);
    pN = b(i * 2 + 2);
    if pV = *null or pN = *null;
      reSuelta();
      return *off;
    endif;
    n(RB_CAP) = 4;
    n(RB_VIVA) = 1;
    for k = 0 to RE_LIN - 1;
      if i * RE_LIN + k < (reCaja(4) - reCaja(2)) * SUB;
        n(k + 1) = 1;
        v(k * 8 + 1) = reCaja(1);
        v(k * 8 + 2) = reCaja(3);
      endif;
    endfor;
  endfor;
  return *on;
end-proc;

dcl-proc reSuelta;
  dcl-s b pointer dim(1) based(pReBan);
  dcl-s i int(10);
  if pReBan <> *null;
    for i = 1 to reNBan * 2;
      libera(b(i));
    endfor;
  endif;
  libera(pReBan);
  pReBan = *null;
  libera(pReOrd);
  pReOrd = *null;
end-proc;

// ------------------------------------------------------------------ preparar una tanda
// Deja en el grupo q los nR recortes que hay en pC desde el r0, con sus aristas en pA, partidos por bandas: juntos
// los de cada banda, en su orden, y sin perder el de las aristas de cada camino. Una arista en una banda son 16
// bytes, que son muchas y van de un hilo a otro: x en su primera linea, en float(8); avance por linea, en float(4); y,
// en un entero, primera linea y final (contadas en la banda) y si es de subida.
dcl-proc reGrupo;
  dcl-pi *n;
    q  int(20) value;
    pA pointer value;
    pC pointer value;
    r0 int(20) value;
    nR int(20) value;
  end-pi;
  dcl-s a  float(8) dim(1) based(pA);
  dcl-s c  float(8) dim(1) based(pC);
  dcl-s gr pointer dim(1) based(pReGru);
  dcl-s ca int(20) dim(1) based(pReGru);
  dcl-s pI pointer;
  dcl-s ix int(10) dim(1) based(pI);
  dcl-s pE pointer;
  dcl-s e  int(10) dim(1) based(pE);
  dcl-s t  float(8) dim(1) based(pE);
  dcl-s pB pointer;
  dcl-s ex float(8) dim(1) based(pB);
  dcl-s ed float(4) dim(1) based(pB);
  dcl-s ek int(10) dim(1) based(pB);
  dcl-s r  int(20);
  dcl-s i  int(20);
  dcl-s i0 int(20);
  dcl-s n  int(20);
  dcl-s f  int(20);
  dcl-s s  int(20);
  dcl-s b  int(10);
  dcl-s k0 int(10);
  dcl-s k1 int(10);
  dcl-s m0 int(10);
  dcl-s tope float(8);
  dcl-s y0 float(8);
  dcl-s dx float(8);
  ca(q * 8 + 5) = nR;
  if nR = 0;
    return;
  endif;
  tope = (reCaja(4) - reCaja(2)) * SUB;
  i0 = c(r0 * 8 + 1);
  n = c((r0 + nR - 1) * 8 + 1) + c((r0 + nR - 1) * 8 + 2) - i0;
  pE = reserva(n * 32 + 32);     // aqui, 32: x, avance, primera linea, final y sentido
  n = nR * reNBan + 3;
  if n > ca(q * 8 + 3);
    libera(gr(q * 8 + 1));
    gr(q * 8 + 1) = reserva(n * 4);
    ca(q * 8 + 3) = n;
  endif;
  pI = gr(q * 8 + 1);
  if pI = *null or pE = *null;
    libera(pE);
    ca(q * 8 + 3) = 0;
    reMal = *on;
    return;
  endif;
  for i = 1 to n;
    ix(i) = 0;
  endfor;
  // primera linea y final de cada arista, y cuantas tiene cada recorte en cada banda
  s = 0;
  for r = 0 to nR - 1;
    f = r + 2;
    for i = c((r0 + r) * 8 + 1) - i0 to c((r0 + r) * 8 + 1) + c((r0 + r) * 8 + 2) - i0 - 1;
      k0 = %int(cTecho(%max(0 : %min(tope : (a((i + i0) * 5 + 2) - reCaja(2)) * SUB - 0.5))));
      k1 = %int(cTecho(%max(0 : %min(tope : (a((i + i0) * 5 + 4) - reCaja(2)) * SUB - 0.5))));
      e(i * 8 + 5) = k0;
      e(i * 8 + 6) = k1;
      if k0 < k1;
        y0 = a((i + i0) * 5 + 2);
        dx = (a((i + i0) * 5 + 3) - a((i + i0) * 5 + 1)) / (a((i + i0) * 5 + 4) - y0);
        t(i * 4 + 1) = a((i + i0) * 5 + 1) + (reCaja(2) + (k0 + 0.5) * INVSUB - y0) * dx;
        t(i * 4 + 2) = dx * INVSUB;
        e(i * 8 + 7) = %int(a((i + i0) * 5 + 5));
        for b = %shr(k0 : 7) to %shr(k1 - 1 : 7);
          ix(f + b * nR + 1) = ix(f + b * nR + 1) + 1;
          s += 1;
        endfor;
      endif;
    endfor;
  endfor;
  if s > ca(q * 8 + 4) or gr(q * 8 + 2) = *null;
    libera(gr(q * 8 + 2));
    ca(q * 8 + 4) = s + %shr(s : 2);
    gr(q * 8 + 2) = reserva(ca(q * 8 + 4) * 16 + 32);
  endif;
  pB = gr(q * 8 + 2);
  if pB = *null;
    libera(pE);
    ca(q * 8 + 4) = 0;
    reMal = *on;
    return;
  endif;
  // ix pasa a decir donde empieza cada uno; al repartir, avanza hasta donde acaba
  s = 0;
  for i = 1 to n;
    s += ix(i);
    ix(i) = %int(s);
  endfor;
  for r = 0 to nR - 1;
    f = r + 2;
    for i = c((r0 + r) * 8 + 1) - i0 to c((r0 + r) * 8 + 1) + c((r0 + r) * 8 + 2) - i0 - 1;
      k0 = e(i * 8 + 5);
      k1 = e(i * 8 + 6);
      if k0 < k1;
        for b = %shr(k0 : 7) to %shr(k1 - 1 : 7);
          s = ix(f + b * nR);
          ix(f + b * nR) = %int(s + 1);
          m0 = %max(k0 : b * RE_LIN);
          ex(s * 2 + 1) = t(i * 4 + 1) + (m0 - k0) * t(i * 4 + 2);
          ed(s * 4 + 3) = t(i * 4 + 2);
          ek(s * 4 + 4) = m0 - b * RE_LIN + %shl(%min(k1 - b * RE_LIN : RE_LIN) : 8) + %shl(%si(e(i * 8 + 7) > 0 : 1 : 0) : 16);
        endfor;
      endif;
    endfor;
  endfor;
  libera(pE);
end-proc;

// Las m aristas de un recorte en una banda, de como las deja reGrupo (pB) a 32 bytes: x en su primera linea y avance,
// en float(8); primera linea, final y sentido, en int(10)
dcl-proc reTrae;
  dcl-pi *n;
    pB pointer value;
    m  int(10) value;
    pE pointer value;
  end-pi;
  dcl-s ex float(8) dim(1) based(pB);
  dcl-s ed float(4) dim(1) based(pB);
  dcl-s ek int(10) dim(1) based(pB);
  dcl-s t  float(8) dim(1) based(pE);
  dcl-s e  int(10) dim(1) based(pE);
  dcl-s i  int(20);
  dcl-s k  int(10);
  for i = 0 to m - 1;
    k = ek(i * 4 + 4);
    t(i * 4 + 1) = ex(i * 2 + 1);
    t(i * 4 + 2) = ed(i * 4 + 3);
    e(i * 8 + 5) = %bitand(k : 255);
    e(i * 8 + 6) = %bitand(%shr(k : 8) : 255);
    e(i * 8 + 7) = %shr(k : 16) * 2 - 1;
  endfor;
end-proc;

dcl-proc rePrepara;              // un hilo: grupos de RE_GRUPO recortes
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  dcl-s q int(20);
  dow not reMal;
    q = otraTarea();
    if q < 0;
      leave;
    endif;
    reGrupo(q : pReWA : pReWC : q * RE_GRUPO : %min(RE_GRUPO : nReW - q * RE_GRUPO));
  enddo;
  return *null;
end-proc;

// ------------------------------------------------------------------ aplicar una tanda a una banda

// El trozo [p, q) de una linea se queda con este color
dcl-proc reMuere;
  dcl-pi *n;
    pD pointer value;            // fila de la capa
    p  float(8) value;
    q  float(8) value;
    r1 float(4) value;
    g1 float(4) value;
    b1 float(4) value;
  end-pi;
  dcl-s d  float(4) dim(1) based(pD);
  dcl-s ia int(10);
  dcl-s ib int(10);
  dcl-s i  int(10);
  dcl-s w  float(4);
  if not (q > p);
    return;
  endif;
  ia = %int(p);
  ib = %int(q);
  for i = ia to ib;
    if i < ancho;
      w = (%min(q : i + 1) - %max(p : i)) * INVSUB;
      d(4 * i + 1) = d(4 * i + 1) + r1 * w;
      d(4 * i + 2) = d(4 * i + 2) + g1 * w;
      d(4 * i + 3) = d(4 * i + 3) + b1 * w;
      d(4 * i + 4) = d(4 * i + 4) + w;
    endif;
  endfor;
end-proc;

// Cobertura de la fila f de la banda, en pC (que se pone a cero antes)
dcl-proc reCubre;
  dcl-pi *n;
    pV pointer value;
    pN pointer value;
    f  int(10) value;
    pC pointer value;
  end-pi;
  dcl-s v   float(8) dim(1) based(pV);
  dcl-s n   int(10) dim(1) based(pN);
  dcl-s cob float(4) dim(1) based(pC);
  dcl-s lim int(10) dim(3);
  dcl-s k   int(10);
  dcl-s j   int(10);
  dcl-s i   int(20);
  for k = 1 to ancho;
    cob(k) = 0;
  endfor;
  for k = f * SUB to f * SUB + SUB - 1;
    for j = 0 to n(k + 1) - 1;
      i = k * n(RB_CAP) + j;
      raTramo(pC : v(i * 2 + 1) : v(i * 2 + 2) : INVSUB : %addr(lim) : *null);
    endfor;
  endfor;
end-proc;

// El primer color de una banda tapa lo que habia debajo de lo vivo
dcl-proc reEstrena;
  dcl-pi *n;
    b  int(10) value;
    pV pointer value;
    pN pointer value;
    pC pointer value;
  end-pi;
  dcl-s n   int(10) dim(1) based(pN);
  dcl-s cob float(4) dim(1) based(pC);
  dcl-s pD  pointer;
  dcl-s d   float(4) dim(1) based(pD);
  dcl-s f   int(10);
  dcl-s i   int(10);
  dcl-s w   float(4);
  dcl-s y   int(20);
  n(RB_EMPE) = 1;
  for f = 0 to RE_FILAS - 1;
    y = %int(reCaja(2)) + b * RE_FILAS + f;
    if y >= reCaja(4);
      leave;
    endif;
    reCubre(pV : pN : f : pC);
    liVale(pCapa : %int(y) : 0 : ancho);
    pD = pCapa + y * ancho * 16;
    for i = 0 to ancho - 1;
      w = 1 - %min(cob(i + 1) : 1);
      d(4 * i + 1) = d(4 * i + 1) * w;
      d(4 * i + 2) = d(4 * i + 2) * w;
      d(4 * i + 3) = d(4 * i + 3) * w;
      d(4 * i + 4) = d(4 * i + 4) * w;
    endfor;
  endfor;
end-proc;

// Lo vivo de la banda queda, en la linea k, entre li(1) y li(2), y tambien entre las rectas li(3) + k * li(4) y
// li(5) + k * li(6). Asi un lado curvo o en cuesta que pasa cerca se descarta sin mirarlo linea a linea. Si despues
// se pierde algo mas, las cotas siguen valiendo. Devuelve si queda algo vivo.
dcl-proc reCotas;
  dcl-pi *n ind;
    pI   pointer value;
    pD   pointer value;
    pNum pointer value;          // 0, 1, 2...
    pL   pointer value;
  end-pi;
  dcl-s iz  float(8) dim(1) based(pI);
  dcl-s de  float(8) dim(1) based(pD);
  dcl-s num float(8) dim(1) based(pNum);
  dcl-s li  float(8) dim(6) based(pL);
  dcl-s w   float(8) dim(32);    // de ocho en ocho: el menor o el mayor de cada cuenta
  dcl-s k   int(10);
  dcl-s j   int(10);
  dcl-s u   int(10) inz(RE_LIN); // primera linea viva y ultima
  dcl-s v   int(10) inz(1);
  for j = 1 to 6;
    li(j) = 0;
  endfor;
  li(1) = 1e30;
  li(2) = -1e30;
  dow v <= RE_LIN and iz(%min(v : RE_LIN)) >= de(%min(v : RE_LIN));
    v += 1;
  enddo;
  if v > RE_LIN;
    return *off;
  endif;
  dow iz(u) >= de(u);
    u -= 1;
  enddo;
  if u > v;
    li(4) = (iz(u) - iz(v)) / (u - v);
    li(6) = (de(u) - de(v)) / (u - v);
  endif;
  for j = 1 to 16;
    w(j) = 1e30;
    w(j + 16) = -1e30;
  endfor;
  for k = 0 to RE_LIN - 8 by 8;
    for j = 1 to 8;
      w(j) = %min(w(j) : iz(k + j));
      w(j + 8) = %min(w(j + 8) : iz(k + j) - num(k + j) * li(4));
      w(j + 16) = %max(w(j + 16) : de(k + j));
      w(j + 24) = %max(w(j + 24) : de(k + j) - num(k + j) * li(6));
    endfor;
  endfor;
  li(3) = 1e30;
  li(5) = -1e30;
  for j = 1 to 8;
    li(1) = %min(li(1) : w(j));
    li(3) = %min(li(3) : w(j + 8));
    li(2) = %max(li(2) : w(j + 16));
    li(5) = %max(li(5) : w(j + 24));
  endfor;
  li(3) = li(3) - 0.000001;      // que el redondeo no diga que no toca lo que toca
  li(5) = li(5) + 0.000001;
  return *on;
end-proc;

// ¿Ninguna de estas m aristas toca lo vivo de la banda, segun sus cotas (reCotas), y queda dentro? 1: si; 0: no
// toca pero queda fuera; -1: hay que mirarlo linea a linea; 2 o 3: solo lo tocan las que se dejan en pT, y son el
// lado izquierdo del recorte (2) o el derecho (3), sin nada mas en medio (reUnLado). Las de la izquierda tienen que
// entrar y salir por los bordes de la banda, cada una donde acaba la anterior: asi el numero de vueltas es igual en
// todas las lineas. (Si el camino cruza de lado a lado entre dos lineas, la cadena se rompe y se nota.)
dcl-proc reFacil;
  dcl-pi *n int(10);
    pE pointer value;
    m  int(10) value;
    pL pointer value;
    parImpar ind value;
    pT pointer value;            // sitio para RE_TOCAN numeros de arista
    nT int(10);                  // y cuantas son
  end-pi;
  dcl-s li float(8) dim(6) based(pL);
  dcl-s tocan int(10) dim(RE_TOCAN) based(pT);
  dcl-s s  int(10) inz(0);       // el sentido de las que tocan
  dcl-s t  float(8) dim(1) based(pE);
  dcl-s e  int(10) dim(1) based(pE);
  dcl-s i  int(10);
  dcl-s x  float(8);
  dcl-s z  float(8);
  dcl-s de int(10);
  dcl-s a  int(10);
  dcl-s pri int(10) inz(-1);
  dcl-s ult int(10) inz(-1);
  dcl-s v  int(10) inz(0);
  nT = 0;
  for i = 0 to m - 1;
    x = t(i * 4 + 1);
    z = x + (e(i * 8 + 6) - e(i * 8 + 5) - 1) * t(i * 4 + 2);
    if %max(x : z) <= li(1) or (x <= li(3) + e(i * 8 + 5) * li(4) and z <= li(3) + (e(i * 8 + 6) - 1) * li(4));
      de = e(i * 8 + 5);
      a = e(i * 8 + 6);
      if e(i * 8 + 7) < 0;
        a = de;
        de = e(i * 8 + 6);
      endif;
      if pri < 0;
        pri = de;
      elseif de <> ult and (%rem(de : RE_LIN) <> 0 or %rem(ult : RE_LIN) <> 0);
        return -1;
      endif;
      ult = a;
      v += a - de;
    elseif not (%min(x : z) >= li(2) or (x >= li(5) + e(i * 8 + 5) * li(6) and z >= li(5) + (e(i * 8 + 6) - 1) * li(6)));
      if nT >= RE_TOCAN or (nT > 0 and e(i * 8 + 7) <> s);
        return -1;
      endif;
      nT += 1;
      tocan(nT) = i;
      s = e(i * 8 + 7);
    endif;
  endfor;
  if pri <> ult and (%rem(pri : RE_LIN) <> 0 or %rem(ult : RE_LIN) <> 0);
    return -1;
  endif;
  v = %div(v : RE_LIN);
  s += v;                        // vueltas a la derecha de las que tocan
  if parImpar;
    v = %bitand(v : 1);
    s = %bitand(s : 1);
  endif;
  if nT > 0 and (v = 0 or s = 0);
    return %si(v = s : -1 : %si(v = 0 : 2 : 3));
  elseif nT > 1;                 // puede que dos vayan juntas y se salga al pasar la segunda
    return -1;
  endif;
  return %si(v <> 0 : 1 : 0);
end-proc;

// Sitio para que quepan mk tramos por linea en la banda b. *off si no hay memoria.
dcl-proc reEnsancha;
  dcl-pi *n ind;
    b  int(10) value;
    mk int(20) value;
  end-pi;
  dcl-s ba pointer dim(1) based(pReBan);
  dcl-s pN pointer;
  dcl-s n  int(10) dim(1) based(pN);
  dcl-s pT pointer;
  dcl-s k  int(10);
  dcl-s z  int(20);
  pN = ba(b * 2 + 2);
  pT = reserva(mk * RE_LIN * 16);
  if pT = *null;
    reMal = *on;
    return *off;
  endif;
  z = n(RB_CAP);
  for k = 0 to RE_LIN - 1;
    copia(pT + k * mk * 16 : ba(b * 2 + 1) + k * z * 16 : n(k + 1) * 16);
  endfor;
  libera(ba(b * 2 + 1));
  ba(b * 2 + 1) = pT;
  n(RB_CAP) = %int(mk);
  return *on;
end-proc;

// Los n0 tramos vivos de una linea (pV) por los de dentro de un recorte con esos n cortes: lo que queda va a
// pU y lo que no, a la capa si hay color. Devuelve cuantos quedan.
dcl-proc reLinea;
  dcl-pi *n int(10);
    pV pointer value;
    n0 int(10) value;
    pX pointer value;
    pS pointer value;
    n  int(10) value;
    parImpar ind value;
    pU pointer value;
    pD pointer value;            // *null si no hay color
    r1 float(4) value;
    g1 float(4) value;
    b1 float(4) value;
  end-pi;
  dcl-s v  float(8) dim(1) based(pV);
  dcl-s nu float(8) dim(1) based(pU);
  dcl-s cx float(8) dim(1) based(pX);
  dcl-s cs int(10) dim(1) based(pS);
  dcl-s u  int(10) inz(0);       // tramos que quedan
  dcl-s i  int(10) inz(1);       // siguiente corte
  dcl-s w  int(10) inz(0);       // vueltas
  dcl-s m  int(10) inz(-1);
  dcl-s j  int(10);
  dcl-s x0 float(8) inz(-1e30);  // tramo del recorte; vacio al empezar
  dcl-s x1 float(8) inz(-1e30);
  dcl-s s0 float(8);
  dcl-s s1 float(8);
  if parImpar;
    m = 1;
  endif;
  raOrdena(pX : pS : n : *off);
  for j = 0 to n0 - 1;
    s0 = v(j * 2 + 1);
    s1 = v(j * 2 + 2);
    dow s0 < s1;
      dow x1 <= s0 and x1 < 1e29;        // el siguiente tramo del recorte
        dow i <= n and %bitand(w : m) = 0;
          w += cs(i);
          i += 1;
        enddo;
        if %bitand(w : m) = 0;
          x0 = 1e30;
          x1 = 1e30;
          leave;
        endif;
        x0 = cx(i - 1);
        dow i <= n and %bitand(w : m) <> 0;
          w += cs(i);
          i += 1;
        enddo;
        x1 = cx(i - 1);
        if %bitand(w : m) <> 0;
          x1 = 1e30;                     // le faltan las aristas de la derecha, que sobraban
        endif;
      enddo;
      if x0 > s0;
        if pD <> *null;
          reMuere(pD : s0 : %min(x0 : s1) : r1 : g1 : b1);
        endif;
        s0 = %min(x0 : s1);
      endif;
      if s0 < s1;
        nu(u * 2 + 1) = s0;
        s0 = %min(x1 : s1);
        nu(u * 2 + 2) = s0;
        u += 1;
      endif;
    enddo;
  endfor;
  return u;
end-proc;

// Suma a un pixel de la fila tanto de este color
dcl-proc rePixel;
  dcl-pi *n;
    pD pointer value;
    i  int(10) value;
    x  float(8) value;
    r1 float(4) value;
    g1 float(4) value;
    b1 float(4) value;
  end-pi;
  dcl-s d float(4) dim(1) based(pD);
  dcl-s w float(4);
  if i >= 0 and i < ancho;
    w = x * INVSUB;
    d(4 * i + 1) = d(4 * i + 1) + r1 * w;
    d(4 * i + 2) = d(4 * i + 2) + g1 * w;
    d(4 * i + 3) = d(4 * i + 3) + b1 * w;
    d(4 * i + 4) = d(4 * i + 4) + w;
  endif;
end-proc;

// Los trozos [a, b) de las SUB lineas de una fila (pA y pB; a <= b) se quedan con este color
dcl-proc reLado;
  dcl-pi *n;
    pD pointer value;            // fila de la capa
    pA pointer value;
    pB pointer value;
    r1 float(4) value;
    g1 float(4) value;
    b1 float(4) value;
  end-pi;
  dcl-s a float(8) dim(1) based(pA);
  dcl-s b float(8) dim(1) based(pB);
  dcl-s w float(8) dim(8);       // en total, el menor a y el mayor b, doblando por la mitad
  dcl-s m float(8) dim(8);
  dcl-s x float(8) dim(8);
  dcl-s j int(10);
  dcl-s p int(10);
  dcl-s q int(10);
  dcl-s y float(8);
  dcl-s s float(8);
  dcl-s antes float(8) inz(0);
  for j = 1 to 8;
    w(j) = (b(j) - a(j)) + (b(j + 8) - a(j + 8));
    m(j) = %min(a(j) : a(j + 8));
    x(j) = %max(b(j) : b(j + 8));
  endfor;
  for j = 1 to 4;
    w(j) = w(j) + w(j + 4);
    m(j) = %min(m(j) : m(j + 4));
    x(j) = %max(x(j) : x(j + 4));
  endfor;
  w(1) = w(1) + w(2) + (w(3) + w(4));
  if not (w(1) > 0);
    return;
  endif;
  p = %int(%min(%min(m(1) : m(2)) : %min(m(3) : m(4))));
  q = %int(%max(%max(x(1) : x(2)) : %max(x(3) : x(4))));
  if q - p > 6;                  // muy tumbado: linea a linea
    for j = 1 to SUB;
      reMuere(pD : a(j) : b(j) : r1 : g1 : b1);
    endfor;
    return;
  endif;
  for p = p to q - 1;            // lo que cae a la izquierda del final de cada pixel, menos lo de los anteriores
    y = p + 1;
    for j = 1 to 8;
      m(j) = (%min(b(j) : y) - %min(a(j) : y)) + (%min(b(j + 8) : y) - %min(a(j + 8) : y));
    endfor;
    s = (m(1) + m(2)) + (m(3) + m(4)) + ((m(5) + m(6)) + (m(7) + m(8)));
    rePixel(pD : p : s - antes : r1 : g1 : b1);
    antes = s;
  endfor;
  rePixel(pD : q : w(1) - antes : r1 : g1 : b1);
end-proc;

// Lo mas corriente: en cada linea un solo tramo vivo [iz, de), y el recorte solo lo toca por un lado, con esas nT
// aristas. Por la izquierda, la linea que no cruza ninguna se pierde entera; por la derecha, se queda como estaba.
// Devuelve lo mismo que reSimple.
dcl-proc reUnLado;
  dcl-pi *n int(10);
    pE   pointer value;
    pT   pointer value;
    nT   int(10) value;
    izquierdo ind value;
    pNum pointer value;
    pI   pointer value;
    pD   pointer value;
    pCap pointer value;          // primera fila de la banda en la capa, o *null si no hay color
    r1   float(4) value;
    g1   float(4) value;
    b1   float(4) value;
  end-pi;
  dcl-s t   float(8) dim(1) based(pE);
  dcl-s e   int(10) dim(1) based(pE);
  dcl-s tocan int(10) dim(1) based(pT);
  dcl-s num float(8) dim(1) based(pNum);
  dcl-s iz  float(8) dim(1) based(pI);
  dcl-s de  float(8) dim(1) based(pD);
  dcl-s l   float(8) dim(RE_LIN);
  dcl-s nu  float(8) dim(SUB);   // el lado nuevo de una fila
  dcl-s c1  int(20) inz(0);
  dcl-s c2  int(20) inz(0);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s k   int(10);
  dcl-s f   int(10);
  dcl-s x   float(8);
  dcl-s dx  float(8);
  dcl-s pF  pointer;
  dcl-s vive ind;
  for k = 1 to RE_LIN;
    l(k) = 1e30;
  endfor;
  for j = 1 to nT;
    i = tocan(j);
    dx = t(i * 4 + 2);
    x = t(i * 4 + 1) - e(i * 8 + 5) * dx;
    c2 += e(i * 8 + 6) - e(i * 8 + 5);
    for k = e(i * 8 + 5) + 1 to e(i * 8 + 6);
      l(k) = x + num(k) * dx;
    endfor;
  endfor;
  if nT > 1;
    for k = 1 to RE_LIN;
      c1 += %si(l(k) < 1e30 : 1 : 0);
    endfor;
    if c1 <> c2;
      return -1;                 // dos en la misma linea
    endif;
  endif;
  c1 = 0;
  if izquierdo;
    for k = 1 to RE_LIN;
      c1 += %si(l(k) > iz(k) : 1 : 0);
    endfor;
  else;
    for k = 1 to RE_LIN;
      c1 += %si(l(k) < de(k) : 1 : 0);
    endfor;
  endif;
  if c1 = 0;
    return 0;
  endif;
  for f = 0 to RE_LIN - SUB by SUB;
    c1 = 0;
    if izquierdo;
      for k = 1 to SUB;
        nu(k) = %max(iz(f + k) : l(f + k));
        c1 += %si(nu(k) < de(f + k) : 0 : 1);
      endfor;
    else;
      for k = 1 to SUB;
        nu(k) = %min(de(f + k) : l(f + k));
        c1 += %si(iz(f + k) < nu(k) : 0 : 1);
      endfor;
    endif;
    if pCap <> *null;
      pF = pCap + %shr(f : 4) * ancho * 16;
    endif;
    if c1 = 0;
      if izquierdo;
        if pCap <> *null;
          reLado(pF : pI + f * 8 : %addr(nu) : r1 : g1 : b1);
        endif;
        copia(pI + f * 8 : %addr(nu) : SUB * 8);
      else;
        if pCap <> *null;
          reLado(pF : %addr(nu) : pD + f * 8 : r1 : g1 : b1);
        endif;
        copia(pD + f * 8 : %addr(nu) : SUB * 8);
      endif;
      iter;
    endif;
    for k = f + 1 to f + SUB;    // alguna linea se pierde entera, o ya no estaba
      if iz(k) < de(k);
        x = nu(k - f);
        if izquierdo;
          vive = x < de(k);
          if pCap <> *null;
            reMuere(pF : iz(k) : %min(x : de(k)) : r1 : g1 : b1);
          endif;
          iz(k) = x;
        else;
          vive = iz(k) < x;
          if pCap <> *null;
            reMuere(pF : %max(x : iz(k)) : de(k) : r1 : g1 : b1);
          endif;
          de(k) = x;
        endif;
        if not vive;
          iz(k) = 1e30;
          de(k) = -1e30;
        endif;
      endif;
    endfor;
  endfor;
  return 1;
end-proc;

// Lo normal: en cada linea, un solo tramo vivo [iz, de) y el recorte, uno solo tambien, con un lado de subida y otro
// de bajada (o ninguno; el de la derecha puede faltar, porque sobraba). Los lados se apuntan linea a linea, y
// recortar es quedarse con el mayor de la izquierda y el menor de la derecha. Lo que se pierde va a la capa si hay color.
// Devuelve 0 si no cambia nada, 1 si si y -1 si no es lo normal (y entonces no ha tocado nada).
dcl-proc reSimple;
  dcl-pi *n int(10);
    pE   pointer value;
    m    int(10) value;
    pNum pointer value;          // 0, 1, 2...
    pI   pointer value;
    pD   pointer value;
    pCap pointer value;          // primera fila de la banda en la capa, o *null si no hay color
    r1   float(4) value;
    g1   float(4) value;
    b1   float(4) value;
  end-pi;
  dcl-s t   float(8) dim(1) based(pE);
  dcl-s e   int(10) dim(1) based(pE);
  dcl-s num float(8) dim(1) based(pNum);
  dcl-s iz  float(8) dim(1) based(pI);
  dcl-s de  float(8) dim(1) based(pD);
  dcl-s su  float(8) dim(RE_LIN);
  dcl-s ba  float(8) dim(RE_LIN);
  dcl-s pL  pointer;
  dcl-s l   float(8) dim(1) based(pL);
  dcl-s pR  pointer;
  dcl-s r   float(8) dim(1) based(pR);
  dcl-s nSu int(20) inz(0);      // lineas que cruzan las de subida y las de bajada
  dcl-s nBa int(20) inz(0);
  dcl-s c1  int(20) inz(0);
  dcl-s c2  int(20) inz(0);
  dcl-s c3  int(20) inz(0);
  dcl-s c4  int(20) inz(0);
  dcl-s i   int(10);
  dcl-s k   int(10);
  dcl-s f   int(10);
  dcl-s x   float(8);
  dcl-s dx  float(8);
  dcl-s pF  pointer;
  dcl-s i1  int(10);             // el pixel de cada lado, o -1, y lo que lleva
  dcl-s i2  int(10);
  dcl-s w1  float(8) inz(0);
  dcl-s w2  float(8) inz(0);
  dcl-s nl  float(8) dim(SUB);   // los lados nuevos de una fila
  dcl-s nr  float(8) dim(SUB);
  dcl-s vive ind;
  for k = 1 to RE_LIN;
    su(k) = 1e30;
    ba(k) = 1e30;
  endfor;
  for i = 0 to m - 1;
    dx = t(i * 4 + 2);
    x = t(i * 4 + 1) - e(i * 8 + 5) * dx;
    if e(i * 8 + 7) > 0;
      nSu += e(i * 8 + 6) - e(i * 8 + 5);
      for k = e(i * 8 + 5) + 1 to e(i * 8 + 6);
        su(k) = x + num(k) * dx;
      endfor;
    else;
      nBa += e(i * 8 + 6) - e(i * 8 + 5);
      for k = e(i * 8 + 5) + 1 to e(i * 8 + 6);
        ba(k) = x + num(k) * dx;
      endfor;
    endif;
  endfor;
  for k = 1 to RE_LIN;
    c1 += %si(su(k) < 1e30 : 1 : 0);
    c2 += %si(ba(k) < 1e30 : 1 : 0);
    c3 += %si(su(k) <= ba(k) : 0 : 1);
    c4 += %si(ba(k) <= su(k) : 0 : 1);
  endfor;
  if c1 <> nSu or c2 <> nBa or (c3 <> 0 and c4 <> 0);
    return -1;                   // dos lados iguales en una linea, o que se cruzan
  endif;
  pL = %si(c3 = 0 : %addr(su) : %addr(ba));
  pR = %si(c3 = 0 : %addr(ba) : %addr(su));
  c3 = 0;                        // lineas en las que corta por cada lado
  c4 = 0;
  for k = 1 to RE_LIN;
    c3 += %si(l(k) > iz(k) : 1 : 0);
    c4 += %si(r(k) < de(k) : 1 : 0);
  endfor;
  if c3 + c4 = 0;
    return 0;
  endif;
  if pCap = *null;
    for k = 1 to RE_LIN;
      iz(k) = %max(iz(k) : l(k));
      de(k) = %min(de(k) : r(k));
      vive = iz(k) < de(k);
      iz(k) = %si(vive : iz(k) : 1e30);
      de(k) = %si(vive : de(k) : -1e30);
    endfor;
    return 1;
  endif;
  // Por filas. En cada lado, lo que se pierde de una linea a otra suele caer en el mismo pixel: se va juntando
  for f = 0 to RE_FILAS - 1;
    pF = pCap + f * ancho * 16;
    c1 = 0;
    for k = 1 to SUB;
      nl(k) = %max(iz(f * SUB + k) : l(f * SUB + k));
      nr(k) = %min(de(f * SUB + k) : r(f * SUB + k));
      c1 += %si(nl(k) < nr(k) : 0 : 1);
    endfor;
    if c1 = 0;                   // ninguna linea se pierde entera
      if c3 > 0;
        reLado(pF : pI + f * SUB * 8 : %addr(nl) : r1 : g1 : b1);
        copia(pI + f * SUB * 8 : %addr(nl) : SUB * 8);
      endif;
      if c4 > 0;
        reLado(pF : %addr(nr) : pD + f * SUB * 8 : r1 : g1 : b1);
        copia(pD + f * SUB * 8 : %addr(nr) : SUB * 8);
      endif;
      iter;
    endif;
    i1 = -1;
    i2 = -1;
    for k = f * SUB + 1 to f * SUB + SUB;
      if l(k) > iz(k) or r(k) < de(k);
        if %max(l(k) : iz(k)) >= %min(r(k) : de(k));   // la linea entera
          reMuere(pF : iz(k) : de(k) : r1 : g1 : b1);
          iz(k) = 1e30;
          de(k) = -1e30;
          iter;
        endif;
        if l(k) > iz(k);
          i = %int(iz(k));
          if i <> %int(l(k));
            reMuere(pF : iz(k) : l(k) : r1 : g1 : b1);
          else;
            if i <> i1;
              rePixel(pF : i1 : w1 : r1 : g1 : b1);
              i1 = i;
              w1 = 0;
            endif;
            w1 += l(k) - iz(k);
          endif;
          iz(k) = l(k);
        endif;
        if r(k) < de(k);
          i = %int(r(k));
          if i <> %int(de(k));
            reMuere(pF : r(k) : de(k) : r1 : g1 : b1);
          else;
            if i <> i2;
              rePixel(pF : i2 : w2 : r1 : g1 : b1);
              i2 = i;
              w2 = 0;
            endif;
            w2 += de(k) - r(k);
          endif;
          de(k) = r(k);
        endif;
      endif;
    endfor;
    rePixel(pF : i1 : w1 : r1 : g1 : b1);
    rePixel(pF : i2 : w2 : r1 : g1 : b1);
  endfor;
  return 1;
end-proc;

// Los tramos de una banda, tal y como los ha dejado reSimple
dcl-proc reGuarda;
  dcl-pi *n;
    pV pointer value;
    pN pointer value;
    pI pointer value;
    pD pointer value;
  end-pi;
  dcl-s v  float(8) dim(1) based(pV);
  dcl-s n  int(10) dim(1) based(pN);
  dcl-s iz float(8) dim(1) based(pI);
  dcl-s de float(8) dim(1) based(pD);
  dcl-s k  int(20);
  for k = 0 to RE_LIN - 1;
    n(k + 1) = %si(iz(k + 1) < de(k + 1) : 1 : 0);
    v(k * n(RB_CAP) * 2 + 1) = iz(k + 1);
    v(k * n(RB_CAP) * 2 + 2) = de(k + 1);
  endfor;
end-proc;

// Las bandas con mas aristas primero, como en raReparto. Despues de preparar los grupos.
dcl-proc reReparto;
  dcl-s gr pointer dim(1) based(pReGru);
  dcl-s ca int(20) dim(1) based(pReGru);
  dcl-s pI pointer;
  dcl-s ix int(10) dim(1) based(pI);
  dcl-s o  int(10) dim(1) based(pReOrd);
  dcl-s pP pointer;
  dcl-s p  float(8) dim(1) based(pP);
  dcl-s q  int(20) inz(0);
  dcl-s r  int(20) inz(0);
  dcl-s n  int(20);
  dcl-s b  int(20);
  if pReOrd = *null;
    pReOrd = reserva(reNBan * 4);
  endif;
  pP = reservaCeros(reNBan : 8);
  if pReOrd = *null or pP = *null or reMal;
    libera(pReOrd);
    libera(pP);
    pReOrd = *null;
    return;
  endif;
  dow r < nReW;
    pI = gr(q * 8 + 1);
    n = ca(q * 8 + 5);
    if n > 0 and %bitand(q : 3) = 0;                 // con uno de cada cuatro grupos basta
      for b = 0 to reNBan - 1;
        p(b + 1) = p(b + 1) - (ix((b + 1) * n + 1) - ix(b * n + 1));
      endfor;
    endif;
    r += n;
    q += 1;
  enddo;
  for b = 1 to reNBan;
    o(b) = %int(b) - 1;
  endfor;
  raOrdena(pP : pReOrd : reNBan : *off);
  libera(pP);
end-proc;

// Un hilo: bandas enteras, cada una con todos los recortes de la tanda en su orden
dcl-proc reBanda;
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  dcl-s ba pointer dim(1) based(pReBan);
  dcl-s gr pointer dim(1) based(pReGru);
  dcl-s ca int(20) dim(1) based(pReGru);
  dcl-s ord int(10) dim(1) based(pReOrd);
  dcl-s rFin int(20);              // recortes hasta el final de este grupo
  dcl-s c  float(8) dim(1) based(pReRec);
  dcl-s pV pointer;                // tramos vivos: por linea, RB_CAP parejas
  dcl-s v  float(8) dim(1) based(pV);
  dcl-s pN pointer;
  dcl-s n  int(10) dim(1) based(pN);
  dcl-s pI pointer;
  dcl-s ix int(10) dim(1) based(pI);
  dcl-s pE pointer;
  dcl-s t  float(8) dim(1) based(pE);
  dcl-s e  int(10) dim(1) based(pE);
  dcl-s pX pointer;                // cortes de una linea, sus sentidos y los tramos que le quedan
  dcl-s cx float(8) dim(1) based(pX);
  dcl-s pS pointer;
  dcl-s cs int(10) dim(1) based(pS);
  dcl-s pU pointer;
  dcl-s nu float(8) dim(1) based(pU);
  dcl-s capX int(20) inz(0);
  dcl-s capU int(20) inz(0);
  dcl-s pC pointer;                // una fila de cobertura
  dcl-s pD pointer;
  dcl-s num  float(8) dim(RE_LIN); // 0, 1, 2...
  dcl-s izq  float(8) dim(RE_LIN); // entre donde y donde hay algo vivo en cada linea
  dcl-s der  float(8) dim(RE_LIN);
  dcl-s vu   float(8) dim(RE_LIN); // vueltas al llegar a izq
  dcl-s nd   float(8) dim(RE_LIN); // cortes entre izq y der, la x del ultimo y la suma de sus sentidos
  dcl-s xd   float(8) dim(RE_LIN);
  dcl-s vd   float(8) dim(RE_LIN);
  dcl-s b  int(10);
  dcl-s q  int(20);
  dcl-s r  int(20);
  dcl-s f  int(20);
  dcl-s o  int(20);
  dcl-s mk int(20);
  dcl-s m  int(10);
  dcl-s k  int(10);
  dcl-s i  int(10);
  dcl-s j  int(10);
  dcl-s u  int(10);
  dcl-s li float(8) dim(6);        // cotas de lo vivo: reCotas
  dcl-s vive ind;
  dcl-s tocan int(10) dim(RE_TOCAN);  // lo que dice reFacil
  dcl-s nT   int(10);
  dcl-s lado int(10);
  dcl-s x  float(8);
  dcl-s dx float(8);
  dcl-s s  float(8);
  dcl-s xb float(8);
  dcl-s r1 float(4);
  dcl-s g1 float(4);
  dcl-s b1 float(4);
  dcl-s color ind;
  dcl-s par   ind;
  dcl-s antes ind;
  dcl-s luego ind;
  dcl-s cambia ind;
  dcl-s unos   ind;                // ninguna linea tiene mas de un tramo: manda lo que digan izq y der
  dcl-s cambios int(10);
  dcl-s y0 int(20);
  pX = *null;
  pS = *null;
  pU = *null;
  pC = reserva(ancho * 4 + 8);
  pE = reserva(RE_MAX * 32 + 32);  // las aristas de un recorte
  if pC = *null or pE = *null;
    libera(pC);
    libera(pE);
    reMal = *on;
    return *null;
  endif;
  for k = 1 to RE_LIN;
    num(k) = k - 1;
  endfor;
  dow not reMal;
    b = %int(otraTarea());
    if b < 0;
      leave;
    endif;
    if pReOrd <> *null;
      b = ord(b + 1);
    endif;
    pV = ba(b * 2 + 1);
    pN = ba(b * 2 + 2);
    y0 = %int(reCaja(2)) + b * RE_FILAS;
    unos = *on;
    cambios = 0;
    for k = 0 to RE_LIN - 1;
      unos = unos and n(k + 1) <= 1;
      izq(k + 1) = 1e30;
      der(k + 1) = -1e30;
      if n(k + 1) > 0;
        o = k;
        o = o * n(RB_CAP);
        izq(k + 1) = v(o * 2 + 1);
        der(k + 1) = v((o + n(k + 1)) * 2);
      endif;
    endfor;
    vive = reCotas(%addr(izq) : %addr(der) : %addr(num) : %addr(li));
    q = -1;
    rFin = 0;
    for r = 0 to nReW - 1;
      if n(RB_VIVA) = 0;
        leave;
      endif;
      dow r >= rFin;             // el grupo siguiente
        q += 1;
        rFin += ca(q * 8 + 5);
        f = (b + 1) * ca(q * 8 + 5) - rFin + 1;
      enddo;
      pI = gr(q * 8 + 1);
      o = ix(f + r);
      m = ix(f + r + 1) - o;
      reTrae(gr(q * 8 + 2) + o * 16 : m : pE);
      par = c(r * 8 + 3) <> 0;
      k = reFacil(pE : m : %addr(li) : par : %addr(tocan) : nT);
      if k = 1;
        iter;
      endif;
      if k = 0;
        m = 0;                     // no queda nada
      endif;
      color = c(r * 8 + 4) <> 0;
      r1 = c(r * 8 + 5);
      g1 = c(r * 8 + 6);
      b1 = c(r * 8 + 7);
      if color and n(RB_EMPE) = 0;
        if unos;
          reGuarda(pV : pN : %addr(izq) : %addr(der));
        endif;
        reEstrena(b : pV : pN : pC);
      endif;
      if m > capX;
        capX = m * 2;
        libera(pX);
        libera(pS);
        pX = reserva(capX * 8);
        pS = reserva(capX * 4);
        if pX = *null or pS = *null;
          reMal = *on;
          leave;
        endif;
      endif;
      lado = k;
      if unos;
        k = -1;
        if lado >= 2;
          k = reUnLado(pE : %addr(tocan) : nT : lado = 2 : %addr(num) : %addr(izq) : %addr(der) :
                       %si(color : pCapa + y0 * ancho * 16 : *null) : r1 : g1 : b1);
        endif;
        if k < 0;
          k = reSimple(pE : m : %addr(num) : %addr(izq) : %addr(der) : %si(color : pCapa + y0 * ancho * 16 : *null) :
                       r1 : g1 : b1);
        endif;
        if k >= 0;
          cambios += k;
          if cambios >= 8 or m = 0;       // las cotas solo sirven para descartar: pueden ir algo atrasadas
            cambios = 0;
            vive = reCotas(%addr(izq) : %addr(der) : %addr(num) : %addr(li));
            n(RB_VIVA) = %si(vive : 1 : 0);
          endif;
          iter;
        endif;
        reGuarda(pV : pN : %addr(izq) : %addr(der));
      endif;
      for k = 1 to RE_LIN;
        vu(k) = 0;
        nd(k) = 0;
        xd(k) = 0;
        vd(k) = 0;
      endfor;
      for i = 0 to m - 1;
        dx = t(i * 4 + 2);
        x = t(i * 4 + 1) - e(i * 8 + 5) * dx;
        s = e(i * 8 + 7);
        for k = e(i * 8 + 5) + 1 to e(i * 8 + 6);
          xb = x + num(k) * dx;
          vu(k) = vu(k) + %si(xb <= izq(k) : s : 0);
          luego = %bitand(xb > izq(k) : xb < der(k));
          nd(k) = nd(k) + %si(luego : 1 : 0);
          vd(k) = vd(k) + %si(luego : s : 0);
          xd(k) = %si(luego : xb : xd(k));
        endfor;
      endfor;
      cambia = *off;
      for k = 0 to RE_LIN - 1;
        if n(k + 1) = 0;
          iter;
        endif;
        j = %int(vu(k + 1));
        i = j + %int(vd(k + 1));
        if par;
          j = %bitand(j : 1);
          i = %bitand(i : 1);
        endif;
        antes = j <> 0;
        luego = i <> 0;
        if nd(k + 1) = 0 and antes;
          iter;
        endif;
        cambia = *on;
        o = k;
        o = o * n(RB_CAP) * 2;
        liVale(pCapa : y0 + %shr(k : 4) : 0 : ancho);
        pD = pCapa + (y0 + %shr(k : 4)) * ancho * 16;
        if n(k + 1) = 1 and nd(k + 1) <= 1;
          if nd(k + 1) = 0;        // fuera entero
            if color;
              reMuere(pD : izq(k + 1) : der(k + 1) : r1 : g1 : b1);
            endif;
            n(k + 1) = 0;
            izq(k + 1) = 1e30;
            der(k + 1) = -1e30;
          elseif antes and not luego;
            if color;
              reMuere(pD : xd(k + 1) : der(k + 1) : r1 : g1 : b1);
            endif;
            der(k + 1) = xd(k + 1);
            v(o + 2) = xd(k + 1);
          elseif luego and not antes;
            if color;
              reMuere(pD : izq(k + 1) : xd(k + 1) : r1 : g1 : b1);
            endif;
            izq(k + 1) = xd(k + 1);
            v(o + 1) = xd(k + 1);
          elseif not antes;        // vueltas pares a los dos lados
            if color;
              reMuere(pD : izq(k + 1) : der(k + 1) : r1 : g1 : b1);
            endif;
            n(k + 1) = 0;
            izq(k + 1) = 1e30;
            der(k + 1) = -1e30;
          endif;
          iter;
        endif;
        // varios tramos o varios cortes: la linea entera, en orden
        u = 0;
        for i = 0 to m - 1;
          if e(i * 8 + 5) <= k and k < e(i * 8 + 6);
            u += 1;
            dx = t(i * 4 + 2);
            cx(u) = t(i * 4 + 1) - e(i * 8 + 5) * dx + num(k + 1) * dx;
            cs(u) = e(i * 8 + 7);
          endif;
        endfor;
        mk = n(k + 1) + %shr(u + 1 : 1);
        if mk > capU;
          capU = mk * 2;
          libera(pU);
          pU = reserva(capU * 16);
          if pU = *null;
            reMal = *on;
            leave;
          endif;
        endif;
        if not color;
          pD = *null;
        endif;
        u = reLinea(pV + o * 8 : n(k + 1) : pX : pS : u : par : pU : pD : r1 : g1 : b1);
        if u > n(RB_CAP);
          if not reEnsancha(b : 2 * u);
            leave;
          endif;
          pV = ba(b * 2 + 1);
          o = k;
          o = o * n(RB_CAP) * 2;
        endif;
        for i = 1 to u * 2;
          v(o + i) = nu(i);
        endfor;
        n(k + 1) = u;
        izq(k + 1) = 1e30;
        der(k + 1) = -1e30;
        if u > 0;
          izq(k + 1) = nu(1);
          der(k + 1) = nu(u * 2);
        endif;
      endfor;
      if reMal;
        leave;
      endif;
      unos = *on;
      for k = 1 to RE_LIN;
        unos = unos and n(k) <= 1;
      endfor;
      if cambia;
        vive = reCotas(%addr(izq) : %addr(der) : %addr(num) : %addr(li));
        n(RB_VIVA) = %si(vive : 1 : 0);
      endif;
    endfor;
    if unos;
      reGuarda(pV : pN : %addr(izq) : %addr(der));
      vive = reCotas(%addr(izq) : %addr(der) : %addr(num) : %addr(li));
      n(RB_VIVA) = %si(vive : 1 : 0);
    endif;
  enddo;
  libera(pX);
  libera(pS);
  libera(pU);
  libera(pC);
  libera(pE);
  return *null;
end-proc;

// Aplica la tanda pReWC, con todos los hilos
dcl-proc reCapataz;
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  reparte(%paddr(rePrepara) : %div(nReW + RE_GRUPO - 1 : RE_GRUPO));
  if reSig < reTope and not reMal;
    rePrepara(*null);
  endif;
  if not reMal;
    reReparto();
    reparte(%paddr(reBanda) : reNBan);
    if reSig < reTope and not reMal;
      reBanda(*null);
    endif;
  endif;
  return *null;
end-proc;

// Espera a que acabe la tanda que hubiera en marcha
dcl-proc reEspera;
  if reAndando;
    hiloEsperar(reHilo : *null);
    reAndando = *off;
  endif;
  if reMal;
    falla('no hay memoria para los recortes');
  endif;
end-proc;

// Pone en marcha los recortes guardados y deja sitio para seguir leyendo
dcl-proc reAplica;
  dcl-s p pointer;
  dcl-s n int(20);
  colaVuelca();
  reEspera();
  if nReC = 0 or pError <> *null;
    return;
  endif;
  p = pReA;
  pReA = pReWA;
  pReWA = p;
  n = capReA;
  capReA = capReWA;
  capReWA = n;
  p = pReC;
  pReC = pReWC;
  pReWC = p;
  pReRec = pReWC;
  nReW = nReC;
  nReA = 0;
  nReC = 0;
  if hiloCrear(%addr(reHilo) : %paddr(reCapataz) : *null) = 0;
    reAndando = *on;
  else;
    reCapataz(*null);
  endif;
end-proc;

// ------------------------------------------------------------------ acabar

// Lo que sigue vivo se queda con el ultimo color, y la mascara, con su cobertura
dcl-proc reAcaba;
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  dcl-s ba  pointer dim(1) based(pReBan);
  dcl-s pV  pointer;
  dcl-s v   float(8) dim(1) based(pV);
  dcl-s pN  pointer;
  dcl-s n   int(10) dim(1) based(pN);
  dcl-s pC  pointer;
  dcl-s cob float(4) dim(1) based(pC);
  dcl-s pR  pointer;
  dcl-s r   uns(3) dim(1) based(pR);
  dcl-s b   int(10);
  dcl-s f   int(10);
  dcl-s k   int(10);
  dcl-s j   int(10);
  dcl-s i   int(20);
  dcl-s y   int(20);
  pC = reserva(ancho * 4 + 8);
  if pC = *null;
    reMal = *on;
    return *null;
  endif;
  dow *on;
    b = %int(otraTarea());
    if b < 0;
      leave;
    endif;
    pV = ba(b * 2 + 1);
    pN = ba(b * 2 + 2);
    if reHay and n(RB_VIVA) = 1 and n(RB_EMPE) = 0;
      reEstrena(b : pV : pN : pC);
    endif;
    for f = 0 to RE_FILAS - 1;
      y = %int(reCaja(2)) + b * RE_FILAS + f;
      if y >= reCaja(4);
        leave;
      endif;
      if reHay;
        liVale(pCapa : %int(y) : 0 : ancho);
        for k = f * SUB to f * SUB + SUB - 1;
          for j = 0 to n(k + 1) - 1;
            i = k * n(RB_CAP) + j;
            reMuere(pCapa + y * ancho * 16 : v(i * 2 + 1) : v(i * 2 + 2) : reR : reG : reB);
          endfor;
        endfor;
      endif;
      reCubre(pV : pN : f : pC);
      pR = pRecorte(reNivel) + y * ancho;
      for k = 1 to ancho;
        r(k) = %int(255 * %min(cob(k) : 1) + 0.5);
      endfor;
    endfor;
  enddo;
  libera(pC);
  return *null;
end-proc;

// Deja la capa y la mascara al dia. Hay que llamarlo antes de cualquier cosa que las use.
dcl-proc reCierra;
  if reEstado = 2;
    reNoVer = reNoVer or (reAntes and reTotal < RE_MIN);
    if pError = *null;
      reAplica();
    endif;
    reEspera();
    if pError = *null;
      reparte(%paddr(reAcaba) : reNBan);
      if reSig < reTope and not reMal;
        reAcaba(*null);
      endif;
      reEspera();
    endif;
    reSuelta();
    czCaja(reNivel * 8 - 7) = 0;
    czFalta(reNivel) = *off;
  endif;
  reEstado = 0;
end-proc;
