**FREE
// Fiuu-Boom: Flate en paralelo. Un hilo puede empezar en medio de un stream: busca el comienzo de un bloque y
// descomprime sin conocer los 32 KB anteriores (la ventana), con marcas en lugar de los bytes que no sabe.
// Todo lo que asi se obtiene es una suposicion que hay que comprobar: solo vale si quien descomprime lo de
// antes llega justo a ese bit al acabar un bloque.

dcl-pr hiloEspera int(10) extproc('pthread_cond_wait');
  c      pointer value;
  m      pointer value;
end-pr;
dcl-pr hiloAvisaTodos int(10) extproc('pthread_cond_broadcast');
  c      pointer value;
end-pr;
dcl-pr avisoInicia int(10) extproc('pthread_cond_init');
  c      pointer value;
  atrib  pointer value;
end-pr;

dcl-c FZ_VENTANA 32768;

// Bit en el que esta el descompresor
dcl-proc fzBit;
  dcl-pi *n int(20);
    pE pointer value;
  end-pi;
  dcl-s e int(20) dim(64) based(pE);
  return e(FZ_POS) * 8 - e(FZ_NB);
end-proc;

dcl-proc fzPonBit;
  dcl-pi *n;
    pE  pointer value;
    bit int(20) value;
  end-pi;
  dcl-s e int(20) dim(64) based(pE);
  e(FZ_POS) = %shr(bit + 7 : 3);
  e(FZ_NB) = e(FZ_POS) * 8 - bit;
  e(FZ_BITS) = 0;
end-proc;

// Primer bit de [desde, hasta) donde puede empezar un bloque dinamico que no sea el ultimo; o -1. Exige que
// los tres codigos de su cabecera esten completos, y deja el descompresor dentro del bloque.
dcl-proc fzBusca;
  dcl-pi *n int(20);
    pE    pointer value;
    desde int(20) value;
    hasta int(20) value;
  end-pi;
  dcl-s e   int(20) dim(64) based(pE);
  dcl-s ep  pointer dim(64) based(pE);
  dcl-s pI  pointer;
  dcl-s bit int(20);
  dcl-s v   uns(20);
  dcl-s w   uns(20);
  dcl-s i   int(10);
  dcl-s l   int(10);
  dcl-s suma int(10);
  pI = ep(FZ_ENT);
  hasta = %min(hasta : (e(FZ_N) - 32) * 8);
  for bit = desde to hasta - 1;
    v = %shr(fzLee8(pI + %shr(bit : 3)) : %bitand(bit : 7));
    if %bitand(v : 7) <> 4 or %bitand(v : 240) = 240 or %bitand(v : 7680) = 7680;
      iter;                  // ni es dinamico, o tiene 287 codigos o mas, o 31 distancias o mas
    endif;
    // hasta 19 longitudes de 3 bits que tienen que dar un codigo completo
    w = %shr(fzLee8(pI + %shr(bit + 17 : 3)) : %bitand(bit + 17 : 7));
    suma = 0;
    for i = 1 to %int(%bitand(%shr(v : 13) : 15)) + 4;
      l = %bitand(w : 7);
      w = %shr(w : 3);
      if l > 0;
        suma += %shr(128 : l);
      endif;
    endfor;
    if suma <> 128;
      iter;
    endif;
    fzPonBit(pE : bit);
    e(FZ_EST) = 5;
    fzCabecera(pE);
    if e(FZ_EST) = 1;
      return bit;
    endif;
  endfor;
  return -1;
end-proc;

// Hay marcas en los ultimos n simbolos de una salida de 16 bits?
dcl-proc fzMarcas;
  dcl-pi *n ind;
    pS  pointer value;
    n   int(20) value;
  end-pi;
  dcl-s s uns(5) dim(1) based(pS);
  dcl-s o uns(5) inz(0);
  dcl-s i int(20);
  for i = 1 to n;
    o = %bitor(o : s(i));
  endfor;
  return o >= FZ_MARCA;
end-proc;

// ------------------------------------------------------------------ un stream entero, por trozos
// Cada hilo se lleva el siguiente trozo de FP_TROZO bytes, busca en el un comienzo de bloque y lo descomprime
// sin saber lo de antes. Cuando el trozo anterior dice donde acaba y cual es su ventana, si el bit coincide se
// cambian las marcas por sus bytes; si no, se repite desde el sitio bueno.
dcl-c FP_MIN    4194304;     // desde cuantos bytes compensa
dcl-c FP_TROZO  1048576;
dcl-c FP_MAX16  33554432;    // simbolos con marcas que caben por trozo
dcl-c FP_HILOS  64;

dcl-s fpEnt   pointer;
dcl-s fpN     int(20);
dcl-s fpNum   int(20);       // trozos
dcl-s fpToca  int(20);       // el siguiente que repartir
dcl-s fpUlt   int(20);       // en cual acaba el stream (0 mientras no se sabe)
dcl-s fpMal   ind;
dcl-s fpSuma  int(20);       // salida que llevan los trozos terminados
dcl-s fpFase  int(10);       // 1 descomprimir, 2 juntar
dcl-s fpSal   pointer;
dcl-s fpCierre int(20) dim(16);
dcl-s fpAviso  int(20) dim(16);
// por trozo: 1 hecho, 2 bit en el que acaba, 3 bytes con marcas resueltas, 4 bytes detras, 5 sitio en la salida;
// y punteros: 6 su ventana final, 7 los primeros, 8 los de detras
dcl-s pFpT    pointer;
dcl-c FP_CAMPOS 8;

dcl-proc fpFalla;
  cierreEcha(%addr(fpCierre));
  fpMal = *on;
  hiloAvisaTodos(%addr(fpAviso));
  cierreQuita(%addr(fpCierre));
end-proc;

// Descomprime con 8 bits desde donde esta pE hasta el primer final de bloque a partir del bit fin. En la salida ya
// esta la ventana (base bytes). *off si no se puede.
dcl-proc fpOcho;
  dcl-pi *n ind;
    pE   pointer value;
    base int(20) value;
    fin  int(20) value;
    cap  int(20) value;      // lo que hay reservado
  end-pi;
  dcl-s e  int(20) dim(64) based(pE);
  dcl-s ep pointer dim(64) based(pE);
  dcl-s p  pointer;
  dow e(FZ_EST) < 3 and not (e(FZ_EST) = 0 and fzBit(pE) >= fin);
    if e(FZ_TAM) > cap - 131072;
      cap *= 2;
      if fpMal or cap > 2 * fzMaximo(fpN);
        return *off;
      endif;
      p = amplia(ep(FZ_SAL) : cap);
      if p = *null;
        return *off;
      endif;
      ep(FZ_SAL) = p;
    endif;
    e(FZ_TOPE) = cap - FZ_MARGEN;
    fzSigue(pE);
  enddo;
  if e(FZ_EST) = 4;
    return *off;
  endif;
  p = amplia(ep(FZ_SAL) : e(FZ_TAM) + 1);    // devuelve lo que sobra
  if p <> *null;
    ep(FZ_SAL) = p;
  endif;
  return *on;
end-proc;

// Cambia n simbolos de 16 bits por bytes. pT, con 65536: los primeros 256, ellos mismos; desde FZ_MARCA, la ventana
dcl-proc fpResuelve;
  dcl-pi *n;
    pS pointer value;
    pD pointer value;
    n  int(20) value;
    pT pointer value;
  end-pi;
  dcl-s s uns(5) dim(1) based(pS);
  dcl-s d uns(3) dim(1) based(pD);
  dcl-s t uns(3) dim(1) based(pT);
  dcl-s i int(20);
  for i = 1 to n;
    d(i) = t(s(i) + 1);
  endfor;
end-proc;

// Un trozo, sin conocer lo de antes. Deja en pE16 los simbolos con marcas y, si la ventana se limpia, sigue en pE8.
// Devuelve el bit en el que empieza, o -1 si no ha podido.
dcl-proc fpAdivina;
  dcl-pi *n int(20);
    k    int(20) value;
    pE16 pointer value;
    pE8  pointer value;
    cap  int(20);            // simbolos que caben en la salida de pE16
  end-pi;
  dcl-s e   int(20) dim(64) based(pE16);
  dcl-s ep  pointer dim(64) based(pE16);
  dcl-s e8  int(20) dim(64) based(pE8);
  dcl-s ep8 pointer dim(64) based(pE8);
  dcl-s w   uns(5) dim(1) based(ep(FZ_SAL));
  dcl-s b   uns(3) dim(1) based(ep8(FZ_SAL));
  dcl-s i   int(20);
  dcl-s o   int(20);
  dcl-s ini int(20);
  dcl-s bit int(20);
  dcl-s fin int(20);
  dcl-s mirado int(20);
  dcl-s p   pointer;
  ini = (k - 1) * FP_TROZO * 8;
  fin = ini + FP_TROZO * 8;
  dow *on;
    bit = fzBusca(pE16 : ini : fin);
    if bit < 0;
      return -1;
    endif;
    for i = 1 to FZ_VENTANA;
      w(i) = FZ_MARCA + i - 1;
    endfor;
    e(FZ_TAM) = FZ_VENTANA;
    mirado = FZ_VENTANA;
    dow e(FZ_EST) < 3;
      if e(FZ_EST) = 0;
        if fzBit(pE16) >= fin or fpMal;
          return bit;
        endif;
        if e(FZ_TAM) - mirado >= FZ_VENTANA;
          mirado = e(FZ_TAM);
          if not fzMarcas(ep(FZ_SAL) + (mirado - FZ_VENTANA) * 2 : FZ_VENTANA);
            // de aqui en adelante, en bytes
            ep8(FZ_SAL) = reserva(FP_TROZO * 8);
            if ep8(FZ_SAL) = *null;
              return -1;
            endif;
            o = mirado - FZ_VENTANA;
            for i = 1 to FZ_VENTANA;
              b(i) = w(o + i);
            endfor;
            e8(FZ_TAM) = FZ_VENTANA;
            e8(FZ_EST) = 0;
            fzPonBit(pE8 : fzBit(pE16));
            if not fpOcho(pE8 : FZ_VENTANA : fin : FP_TROZO * 8);
              return -1;
            endif;
            return bit;
          endif;
        endif;
      endif;
      if e(FZ_TAM) > cap - 131072;
        if cap >= FP_MAX16;
          return -1;
        endif;
        p = amplia(ep(FZ_SAL) : cap * 4);
        if p = *null;
          return -1;
        endif;
        cap *= 2;
        ep(FZ_SAL) = p;
      endif;
      e(FZ_TOPE) = cap - FZ_MARGEN;
      if e(FZ_EST) = 0;
        fzCabecera(pE16);
      endif;
      if e(FZ_EST) = 1;
        fzBloque16(pE16);
      elseif e(FZ_EST) = 2;
        fzCrudo16(pE16);
      endif;
    enddo;
    if e(FZ_EST) = 3;
      return bit;
    endif;
    ini = bit + 1;           // no era un bloque
  enddo;
  return -1;
end-proc;

dcl-proc fpTrozo;
  dcl-pi *n;
    k    int(20) value;
    pE16 pointer value;
    pE8  pointer value;
    cap  int(20);
    pTab pointer value;      // para fpResuelve
  end-pi;
  dcl-s e   int(20) dim(64) based(pE16);
  dcl-s ep  pointer dim(64) based(pE16);
  dcl-s e8  int(20) dim(64) based(pE8);
  dcl-s ep8 pointer dim(64) based(pE8);
  dcl-s pT  pointer;
  dcl-s t   int(20) dim(FP_CAMPOS) based(pT);
  dcl-s tp  pointer dim(FP_CAMPOS) based(pT);
  dcl-s pA  pointer;
  dcl-s a   int(20) dim(FP_CAMPOS) based(pA);
  dcl-s ap  pointer dim(FP_CAMPOS) based(pA);
  dcl-s bit int(20) inz(-1);
  dcl-s pV  pointer;
  dcl-s n16 int(20) inz(0);
  dcl-s n8  int(20) inz(0);
  dcl-s fin int(20);
  dcl-s est int(20);
  dcl-s listo ind;
  pT = pFpT + (k - 1) * FP_CAMPOS * 8;
  pA = pT - FP_CAMPOS * 8;
  ep8(FZ_SAL) = *null;
  e8(FZ_TAM) = 0;
  if k > 1;
    cierreEcha(%addr(fpCierre));
    listo = a(1) <> 0;
    cierreQuita(%addr(fpCierre));
    if not listo;
      bit = fpAdivina(k : pE16 : pE8 : cap);
    endif;
    cierreEcha(%addr(fpCierre));
    dow a(1) = 0 and not fpMal and fpUlt = 0;
      hiloEspera(%addr(fpAviso) : %addr(fpCierre));
    enddo;
    listo = a(1) <> 0;
    cierreQuita(%addr(fpCierre));
    if not listo;            // el stream ya se ha acabado, o algo ha fallado
      libera(ep8(FZ_SAL));
      return;
    endif;
  endif;
  pV = reserva(FZ_VENTANA);
  if pV = *null;
    libera(ep8(FZ_SAL));
    fpFalla();
    return;
  endif;
  tp(6) = pV;
  if k > 1 and bit >= 0 and bit = a(%si(k > 1 : 2 : 1));
    // ha acertado: la ventana del siguiente es lo primero
    copia(pTab + FZ_MARCA : ap(6) : FZ_VENTANA);
    n16 = e(FZ_TAM) - FZ_VENTANA;
    fin = fzBit(pE16);
    est = e(FZ_EST);
    if ep8(FZ_SAL) <> *null;
      n8 = e8(FZ_TAM) - FZ_VENTANA;
      fin = fzBit(pE8);
      est = e8(FZ_EST);
      copia(pV : ep8(FZ_SAL) + n8 : FZ_VENTANA);
    else;
      fpResuelve(ep(FZ_SAL) + n16 * 2 : pV : FZ_VENTANA : pTab);
    endif;
  else;
    libera(ep8(FZ_SAL));
    ep8(FZ_SAL) = reserva(FP_TROZO * 8);
    if ep8(FZ_SAL) = *null;
      fpFalla();
      return;
    endif;
    e8(FZ_EST) = 0;
    if k > 1;
      copia(ep8(FZ_SAL) : ap(6) : FZ_VENTANA);
      e8(FZ_TAM) = FZ_VENTANA;
      fzPonBit(pE8 : a(2));
    else;
      e8(FZ_TAM) = 0;
      fzPonBit(pE8 : 16);
    endif;
    if not fpOcho(pE8 : 0 : k * FP_TROZO * 8 : FP_TROZO * 8);
      libera(ep8(FZ_SAL));
      fpFalla();
      return;
    endif;
    n8 = e8(FZ_TAM) - %si(k > 1 : FZ_VENTANA : 0);
    if e8(FZ_TAM) >= FZ_VENTANA;
      copia(pV : ep8(FZ_SAL) + e8(FZ_TAM) - FZ_VENTANA : FZ_VENTANA);
    elseif e8(FZ_EST) <> 3;
      libera(ep8(FZ_SAL));
      fpFalla();
      return;
    endif;
    fin = fzBit(pE8);
    est = e8(FZ_EST);
  endif;
  t(2) = fin;
  t(3) = n16;
  t(4) = n8;
  tp(8) = ep8(FZ_SAL);
  cierreEcha(%addr(fpCierre));
  t(5) = fpSuma;
  fpSuma += n16 + n8;
  t(1) = 1;
  if est = 3;
    fpUlt = k;
  elseif k = fpNum or fpSuma > fzMaximo(fpN);
    fpMal = *on;             // se acaba la entrada y el stream no, o es demasiado grande
  endif;
  hiloAvisaTodos(%addr(fpAviso));
  cierreQuita(%addr(fpCierre));
  if fpSal <> *null;         // directamente a su sitio
    if not fpMal;
      fpJunta(k : ep(FZ_SAL) + FZ_VENTANA * 2 : pTab);
    endif;
  elseif n16 > 0;
    tp(7) = reserva(n16);
    if tp(7) = *null;
      fpFalla();
      return;
    endif;
    fpResuelve(ep(FZ_SAL) + FZ_VENTANA * 2 : tp(7) : n16 : pTab);
  endif;
end-proc;

// Pone un trozo en su sitio de la salida
dcl-proc fpJunta;
  dcl-pi *n;
    k    int(20) value;
    p16  pointer value;      // los que tienen marcas, o *null si ya se resolvieron
    pTab pointer value;
  end-pi;
  dcl-s pT pointer;
  dcl-s t  int(20) dim(FP_CAMPOS) based(pT);
  dcl-s tp pointer dim(FP_CAMPOS) based(pT);
  pT = pFpT + (k - 1) * FP_CAMPOS * 8;
  if t(3) > 0;
    if p16 <> *null;
      fpResuelve(p16 : fpSal + t(5) : t(3) : pTab);
    else;
      copia(fpSal + t(5) : tp(7) : t(3));
    endif;
  endif;
  if t(4) > 0;
    copia(fpSal + t(5) + t(3) : tp(8) + %si(k > 1 : FZ_VENTANA : 0) : t(4));
  endif;
  libera(tp(7));
  libera(tp(8));
  tp(7) = *null;
  tp(8) = *null;
end-proc;

dcl-proc fpHilo;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s pE16 pointer inz(*null);
  dcl-s pE8  pointer inz(*null);
  dcl-s ep   pointer dim(64) based(pE16);
  dcl-s cap  int(20) inz(4194304);
  dcl-s k    int(20);
  dcl-s pTab pointer inz(*null);
  dcl-s tab  uns(3) dim(65536) based(pTab);
  if fpFase = 1;
    pTab = reservaCeros(65536 : 1);
    pE16 = fzNuevo(fpEnt : fpN : 16);
    pE8 = fzNuevo(fpEnt : fpN : 16);
    if pE16 <> *null;
      ep(FZ_SAL) = reserva(cap * 2);
    endif;
    if pE16 = *null or pE8 = *null or pTab = *null;
      fpFalla();
    elseif ep(FZ_SAL) = *null;
      fpFalla();
    else;
      for k = 0 to 255;
        tab(k + 1) = k;
      endfor;
    endif;
  endif;
  dow *on;
    cierreEcha(%addr(fpCierre));
    k = fpToca;
    fpToca += 1;
    if fpMal or k > fpNum or (fpUlt > 0 and k > fpUlt);
      k = 0;
    endif;
    cierreQuita(%addr(fpCierre));
    if k = 0;
      leave;
    endif;
    if fpFase = 1;
      fpTrozo(k : pE16 : pE8 : cap : pTab);
    else;
      fpJunta(k : *null : *null);
    endif;
  enddo;
  if pE16 <> *null;
    libera(ep(FZ_SAL));
  endif;
  libera(pE16);
  libera(pE8);
  libera(pTab);
  return *null;
end-proc;

dcl-proc fpReparte;          // lanza los hilos de una fase y espera
  dcl-pi *n;
    fase int(10) value;
  end-pi;
  dcl-s ids int(20) dim(FP_HILOS);
  dcl-s hay int(10) inz(0);
  dcl-s i   int(10);
  fpFase = fase;
  fpToca = 1;
  for i = 2 to %min(numHilos : %min(FP_HILOS : fpNum));
    if hiloCrear(%addr(ids(hay + 1)) : *null : %paddr(fpHilo) : *null) <> 0;
      leave;
    endif;
    hay += 1;
  endfor;
  fpHilo(*null);
  for i = 1 to hay;
    hiloEsperar(ids(i) : *null);
  endfor;
end-proc;

// Todo el stream (con su cabecera zlib, ya comprobada). *null si hay que hacerlo en serie.
dcl-proc fpTodo;
  dcl-pi *n pointer;
    entrada pointer value;
    n       int(20) value;
    tam     int(20);
  end-pi;
  dcl-s i   int(20);
  dcl-s pT  pointer;
  dcl-s tp  pointer dim(FP_CAMPOS) based(pT);
  dcl-s p   pointer inz(*null);
  fpEnt = entrada;
  fpN = n;
  fpNum = %div(n + FP_TROZO - 1 : FP_TROZO);
  fpUlt = 0;
  fpMal = *off;
  fpSuma = 0;
  pFpT = reservaCeros(fpNum : FP_CAMPOS * 8);
  if pFpT = *null;
    return *null;
  endif;
  cierreInicia(%addr(fpCierre) : *null);
  avisoInicia(%addr(fpAviso) : *null);
  // sitio de sobra: el sistema solo da la memoria que se usa. Si no quiere, se junta todo al final.
  fpSal = reserva(fzMaximo(n) + 1);
  fpReparte(1);
  if fpMal or fpUlt = 0;
    libera(fpSal);
    fpSal = *null;
  elseif fpSal <> *null;
    p = amplia(fpSal : fpSuma + 1);          // devuelve lo que sobra
    if p = *null;
      p = fpSal;
    endif;
    tam = fpSuma;
  else;
    fpSal = reserva(fpSuma + 1);
    if fpSal <> *null;
      fpNum = fpUlt;
      fpReparte(2);
      tam = fpSuma;
    endif;
    p = fpSal;
  endif;
  fpNum = %div(n + FP_TROZO - 1 : FP_TROZO);
  for i = 1 to fpNum;
    pT = pFpT + (i - 1) * FP_CAMPOS * 8;
    libera(tp(6));
    libera(tp(7));
    libera(tp(8));
  endfor;
  libera(pFpT);
  return p;
end-proc;
