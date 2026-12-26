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
  dcl-s e    int(20) dim(64) based(pE);
  dcl-s ep   pointer dim(64) based(pE);
  dcl-s pI   pointer;
  dcl-s bit  int(20);
  dcl-s q    int(20);
  dcl-s v    uns(20);
  dcl-s w    uns(20);
  dcl-s c    uns(20);
  dcl-s x    uns(20);
  pI = ep(FZ_ENT);
  hasta = %min(hasta : (e(FZ_N) - 32) * 8);
  for q = %bitand(desde : -8) to hasta - 1 by 48;
    // De 48 en 48: en c, un 1 en cada bit donde pone 0, 0, 1 (no es el ultimo, y dinamico), y detras no hay 287 codigos
    // o mas ni 31 distancias o mas
    v = fzLee8(pI + %shr(q : 3));
    x = %bitand(v : %shr(v : 1));
    x = %bitand(x : %shr(x : 2));            // cuatro unos seguidos desde cada bit
    c = %bitand(%shr(v : 2) : %bitnot(%bitor(%bitor(v : %shr(v : 1)) : %bitor(%shr(x : 4) : %shr(x : 9)))));
    c = %bitand(c : %shl(fzUno : 48) - 1);
    if q < desde;
      c = %bitand(c : %bitnot(%shl(fzUno : desde - q) - 1));
    endif;
    dow c <> 0;
      bit = q + %ceros(c);
      c = %bitand(c : c - 1);
      if bit >= hasta;
        return -1;
      endif;
      // hasta 19 longitudes de 3 bits que tienen que dar un codigo completo: de cuatro en cuatro, por tabla
      v = %shr(fzLee8(pI + %shr(bit + 13 : 3)) : %bitand(bit + 13 : 7));
      w = %bitand(%shr(v : 4) : %shl(fzUno : 3 * %bitand(v : 15) + 12) - 1);
      if %bitand(v : 15) > 12;               // no han cabido todos los bits en la lectura
        w = %shr(fzLee8(pI + %shr(bit + 17 : 3)) : %bitand(bit + 17 : 7));
        w = %bitand(w : %shl(fzUno : 3 * %bitand(v : 15) + 12) - 1);
      endif;
      if fzHueco(%bitand(w : 4095) + 1) + fzHueco(%bitand(%shr(w : 12) : 4095) + 1)
         + fzHueco(%bitand(%shr(w : 24) : 4095) + 1) + fzHueco(%bitand(%shr(w : 36) : 4095) + 1)
         + fzHueco(%shr(w : 48) + 1) <> 128;
        iter;
      endif;
      fzPonBit(pE : bit);
      e(FZ_EST) = 5;
      fzCabecera(pE);
      if e(FZ_EST) = 1;
        return bit;
      endif;
    enddo;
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

// ------------------------------------------------------------------ la entrada, por trozos
// En un fichero mapeado, la entrada de cada hilo no se lee del mapa: se trae a un trozo de memoria suyo, siempre el mismo, y
// FZ_ENT apunta a donde estaria el byte 0. Asi no hay que estrenar una pagina de memoria cada 16 KB (ver mapaLee), y si el
// fichero no esta en la cache del sistema se le pide de cientos en cientos de KB.
dcl-c FZ_HOLGURA 4096;       // bytes que tiene que haber por delante: cabe la cabecera de un bloque

// Que haya entrada por delante de donde va el descompresor. En FZ_MEM caben pieza + FZ_HOLGURA + 128 bytes
dcl-proc fzTrae;
  dcl-pi *n;
    pE    pointer value;
    sitio int(20) value;     // donde empieza el stream en el fichero
    pieza int(20) value;     // cuanto se trae
  end-pi;
  dcl-s e    int(20) dim(64) based(pE);
  dcl-s ep   pointer dim(64) based(pE);
  dcl-s de   int(20);
  dcl-s hay  int(20) inz(0);
  dcl-s n    int(20);
  if ep(FZ_MEM) = *null
     or (e(FZ_POS) >= e(FZ_DESDE) + 16 or e(FZ_DESDE) = 0) and (e(FZ_VISTO) - e(FZ_POS) >= FZ_HOLGURA or e(FZ_VISTO) = e(FZ_N));
    return;
  endif;
  de = %max(e(FZ_POS) - 64 : 0);             // los bits que quedan en el deposito se pueden volver a leer
  if de >= e(FZ_DESDE) and de < e(FZ_VISTO);
    hay = e(FZ_VISTO) - de;
    if hay > FZ_HOLGURA + 64;
      hay = 0;
    else;
      copia(ep(FZ_MEM) : ep(FZ_MEM) + de - e(FZ_DESDE) : hay);
    endif;
  endif;
  n = %min(pieza : e(FZ_N) - de - hay);
  if n > 0;
    mapaLee(pPdf : sitio + de + hay : ep(FZ_MEM) + hay : n);
  endif;
  e(FZ_DESDE) = de;
  e(FZ_VISTO) = de + hay + n;
  ep(FZ_ENT) = ep(FZ_MEM) - de;
end-proc;

// fzBusca, trayendo la entrada que haga falta
dcl-proc fzBuscaTrae;
  dcl-pi *n int(20);
    pE    pointer value;
    desde int(20) value;
    hasta int(20) value;
    sitio int(20) value;
    pieza int(20) value;
  end-pi;
  dcl-s e    int(20) dim(64) based(pE);
  dcl-s bit  int(20);
  dcl-s tope int(20);
  dow desde < hasta;
    fzPonBit(pE : desde);
    fzTrae(pE : sitio : pieza);
    tope = hasta;
    if e(FZ_VISTO) < e(FZ_N);
      tope = %min(hasta : (e(FZ_VISTO) - %shr(FZ_HOLGURA : 1)) * 8);
    endif;
    bit = fzBusca(pE : desde : tope);
    if bit >= 0;
      return bit;
    endif;
    desde = tope;
  enddo;
  return -1;
end-proc;

// ------------------------------------------------------------------ un stream entero, por trozos
// La entrada se parte en trozos, que los hilos cogen en orden. De cada uno se busca un comienzo de bloque y se
// descomprime sin saber lo de antes, en un sitio aparte; al acabar no se espera a nadie: se coge otra cosa. El frente es
// el primer trozo que aun no se sabe donde va. Cuando esta descomprimido, y empieza justo en el bit donde acabo el
// anterior, cualquier hilo pone en la salida sus ultimos 32 KB, que es todo lo que necesita el siguiente para avanzar
// el; lo demas, cambiando las marcas por sus bytes, se pasa luego sin prisa. Si el bit no coincide, o al trozo que toca le
// ha llegado ya el frente, se descomprime en bytes directamente en la salida, sin copias.
//
// Adivinar un trozo y luego pasarlo cuesta el doble que hacerlo cuando le toca, asi que solo compensa si no hay nada mejor.
// Mientras se descomprime se puede ir usando lo que ya esta (fpAsoma, fpEspera): quien lo usa hace de hilo mientras
// espera, y las pinturas en masa (masa.rpgle) las hacen estos mismos hilos, con preferencia sobre adivinar mas. Mientras
// duran, los trozos colocados no se pasan a la salida: se leen de una memoria de cada hilo, que ya esta en la cache, y la
// salida, que puede ocupar gigabytes, ni se estrena (msTanda). Alli solo quedan los ultimos 32 KB de cada trozo.
dcl-c FP_MIN    1048576;     // desde cuantos bytes compensa lanzar los hilos
dcl-c FP_TROZO1 131072;      // bytes de entrada por trozo: que lo que sale, con marcas, quepa en la cache. Los primeros 32 KB
dcl-c FP_TROZO2 262144;      // de cada uno van con marcas y luego se pasan: si nadie los usa hasta el final y hay
dcl-c FP_GRANDE 33554432;    // muchos trozos (el stream ocupa esto), mejor mas largos
dcl-c FP_MAXSIM 33554432;    // simbolos que caben sin saber lo de antes: lo que crece mas se hace directamente
dcl-c FP_HILOS  64;
dcl-c FP_PIEZA  65536;       // lo que se trae de la entrada cuando ya se ha pasado del final del trozo

dcl-s fpEnt   pointer;
dcl-s fpN     int(20);
dcl-s fpSitio int(20);       // donde esta en el fichero, o -1: entonces se lee donde esta
dcl-s fpNoEnt pointer;       // el ultimo que no ha salido: si se vuelve a pedir, directamente en serie
dcl-s fpNoN   int(20);
dcl-s fpNum   int(20);       // trozos
dcl-s fpTrozo int(20);       // y lo que ocupan
dcl-s fpToca  int(20);       // el siguiente que repartir
dcl-s fpFrente int(20);      // el primero que no esta en su sitio
dcl-s fpAvanza ind;          // un hilo se ocupa del frente
dcl-s fpFin   ind;           // el frente ha llegado al final del stream
dcl-s fpMal   ind;
dcl-s fpVivo  ind;           // hay uno a medias
dcl-s fpSeguido int(20);     // primer trozo que no esta entero en la salida,
dcl-s fpHay   int(20);       // y bytes de salida que hay hasta el
dcl-s fpCambio int(20);      // cuenta lo que pasa, para no dormirse con algo que hacer
dcl-s fpMasa  ind;           // hay pinturas en masa sobre esta salida, y cuantas veces ha habido
dcl-s fpMasas int(20);
dcl-s fpTodo  pointer;       // la salida, con su hueco delante
dcl-s fpHueco int(20);
dcl-s fpIds   int(20) dim(FP_HILOS);
dcl-s fpNum1  int(20) dim(FP_HILOS);  // el numero de cada hilo
dcl-s fpLanzados int(10);
dcl-s fpBit   int(20);       // donde acaba el ultimo trozo colocado
dcl-s fpSuma  int(20);       // salida hasta el frente
dcl-s fpSal   pointer;
dcl-s fpCap   int(20);
dcl-s fpPend  int(20);       // primer trozo que podria estar colocado y sin pasar
dcl-s fpCierre int(20) dim(16);
dcl-s fpAviso  int(20) dim(16);

// Por trozo: estado, bits en los que empieza y acaba, si es el ultimo del stream, simbolos con marcas, bytes detras, sitio
// en la salida, y sitio de trabajo que ocupa (0 si ninguno). Para masa.rpgle: de donde a donde hay que leer, contando el
// hueco, y numero y cuenta de sus trozos de lectura
dcl-c FP_CAMPOS 12;
dcl-c FP_NADA   0;
dcl-c FP_LISTO  1;           // descomprimido, a falta de saber lo de antes
dcl-c FP_NOSALE 2;           // hay que hacerlo directamente
dcl-c FP_PUESTO 3;           // se sabe donde va: falta pasarlo
dcl-c FP_HECHO  4;
dcl-c FP_PASANDO 5;
dcl-c FP_COGIDO 6;           // alguien lo esta adivinando
dcl-c FP_LEYENDO 7;          // las pinturas en masa lo estan leyendo sin pasarlo,
dcl-c FP_LEIDO  8;           // o ya lo han leido, y se guarda hasta saber si vale
dcl-c FP_LEJOS  3;           // con otra cosa que hacer, se adivina a estos trozos del frente, para que no lo alcance
dcl-s pFpT    pointer;

// Sitios de trabajo: salida de 16 bits, con las marcas delante, y de 8
dcl-s fpUsa   ind dim(128);
dcl-s fpP16   pointer dim(128);
dcl-s fpC16   int(20) dim(128);
dcl-s fpP8    pointer dim(128);
dcl-s fpC8    int(20) dim(128);
dcl-s fpSitios int(10);

dcl-proc uns8 inline;
  dcl-pi *n uns(20);
    v uns(20) value;
  end-pi;
  return v;
end-proc;

// Cambia n simbolos de 16 bits por bytes. pT, con 65536: los primeros 256, ellos mismos; desde FZ_MARCA, la ventana
dcl-proc fpResuelve;
  dcl-pi *n;
    pS pointer value;
    pD pointer value;
    n  int(20) value;
    pT pointer value;
  end-pi;
  dcl-s s uns(5) dim(128) based(pS);
  dcl-s d uns(3) dim(128) based(pD);
  dcl-s t uns(3) dim(1) based(pT);
  dcl-s w uns(20);
  dcl-s x uns(20);
  dcl-s i int(20);
  dcl-s o uns(5);
  dow n >= 128;                              // con menos, clang despliega estos bucles sin vectores
    o = 0;
    for i = 1 to 128;
      o = %bitor(o : s(i));
    endfor;
    if o < FZ_MARCA;                          // lo normal, pasados los primeros bloques
      for i = 1 to 128;
        d(i) = s(i);
      endfor;
    else;
      for i = 0 to 15;                        // de ocho en ocho: una lectura cada cuatro y una escritura
        w = fzLee8(pS + 16 * i);
        x = fzLee8(pS + 16 * i + 8);
        w = %bitor(%bitor(t(%bitand(w : 65535) + 1) : %shl(uns8(t(%bitand(%shr(w : 16) : 65535) + 1)) : 8))
            : %bitor(%shl(uns8(t(%bitand(%shr(w : 32) : 65535) + 1)) : 16) : %shl(uns8(t(%shr(w : 48) + 1)) : 24)));
        x = %bitor(%bitor(t(%bitand(x : 65535) + 1) : %shl(uns8(t(%bitand(%shr(x : 16) : 65535) + 1)) : 8))
            : %bitor(%shl(uns8(t(%bitand(%shr(x : 32) : 65535) + 1)) : 16) : %shl(uns8(t(%shr(x : 48) + 1)) : 24)));
        w = %bitor(w : %shl(x : 32));
        copia(pD + 8 * i : %addr(w) : 8);
      endfor;
    endif;
    pS += 256;
    pD += 128;
    n -= 128;
  enddo;
  for i = 1 to n;
    d(i) = t(s(i) + 1);
  endfor;
end-proc;

// Sitio para mas simbolos en la salida de pE, de ancho1 bytes cada uno. *off si ya son demasiados.
dcl-proc fpCrece;
  dcl-pi *n ind;
    pE     pointer value;
    cap    int(20);
    ancho1 int(10) value;
  end-pi;
  dcl-s ep pointer dim(64) based(pE);
  dcl-s p  pointer;
  if cap * 2 > FP_MAXSIM;
    return *off;
  endif;
  p = amplia(ep(FZ_SAL) : cap * 2 * ancho1);
  if p = *null;
    return *off;
  endif;
  ep(FZ_SAL) = p;
  cap *= 2;
  return *on;
end-proc;

// pE va a empezar en otro sitio: que no cuente con lo que hay en la memoria de entrada del hilo, que comparten dos
dcl-proc fpEstrena;
  dcl-pi *n;
    pE pointer value;
    pM pointer;
  end-pi;
  dcl-s e  int(20) dim(64) based(pE);
  dcl-s ep pointer dim(64) based(pE);
  if fpSitio >= 0 and pM = *null;
    pM = reserva(fpTrozo + FP_PIEZA + FZ_HOLGURA + 128);
  endif;
  if pM <> *null;                            // si no, del mapa
    ep(FZ_MEM) = pM;
    e(FZ_DESDE) = 0;
    e(FZ_VISTO) = 0;
  endif;
end-proc;

// Que haya entrada por delante, si puede ser hasta un poco mas alla del final del trozo k
dcl-proc fpTrae;
  dcl-pi *n;
    pE pointer value;
    k  int(20) value;
  end-pi;
  dcl-s e  int(20) dim(64) based(pE);
  if fpSitio >= 0;
    fzTrae(pE : fpSitio : %max(FP_PIEZA : %min(k * fpTrozo + %div(FP_PIEZA : 2) - e(FZ_POS) : fpTrozo + FP_PIEZA)));
  endif;
end-proc;

// Descomprime el trozo k sin conocer lo de antes, en el sitio de trabajo z. *off si no ha podido.
dcl-proc fpAdivina;
  dcl-pi *n ind;
    k    int(20) value;
    z    int(10) value;
    pE16 pointer value;
    pE8  pointer value;
    pM   pointer;            // la memoria de entrada del hilo
  end-pi;
  dcl-s pT  pointer;
  dcl-s t   int(20) dim(FP_CAMPOS) based(pT);
  dcl-s e   int(20) dim(64) based(pE16);
  dcl-s ep  pointer dim(64) based(pE16);
  dcl-s e8  int(20) dim(64) based(pE8);
  dcl-s ep8 pointer dim(64) based(pE8);
  dcl-s w   uns(5) dim(1) based(ep(FZ_SAL));
  dcl-s b   uns(3) dim(1) based(ep8(FZ_SAL));
  dcl-s i   int(20);
  dcl-s o   int(20);
  dcl-s bit int(20);
  dcl-s fin int(20);
  dcl-s mirado int(20);
  pT = pFpT + (k - 1) * FP_CAMPOS * 8;
  if fpP16(z) = *null;
    fpC16(z) = fpTrozo * 8;
    fpP16(z) = reserva(fpC16(z) * 2);
    if fpP16(z) = *null;
      return *off;
    endif;
    ep(FZ_SAL) = fpP16(z);
    for i = 1 to FZ_VENTANA;
      w(i) = FZ_MARCA + i - 1;
    endfor;
  endif;
  ep(FZ_SAL) = fpP16(z);
  bit = (k - 1) * fpTrozo * 8;
  fin = bit + fpTrozo * 8;
  fpEstrena(pE16 : pM);
  dow *on;
    bit = fzBuscaTrae(pE16 : bit : fin : fpSitio : fpTrozo + %div(FP_PIEZA : 2));
    if bit < 0;
      return *off;
    endif;
    e(FZ_TAM) = FZ_VENTANA;
    mirado = FZ_VENTANA;
    dow e(FZ_EST) < 3;
      if e(FZ_EST) = 0;
        if fpMal or fpFin;
          return *off;
        elseif fzBit(pE16) >= fin;
          leave;
        elseif e(FZ_TAM) - mirado >= FZ_VENTANA;
          mirado = e(FZ_TAM);
          if not fzMarcas(ep(FZ_SAL) + (mirado - FZ_VENTANA) * 2 : FZ_VENTANA);
            leave;                           // de aqui en adelante, en bytes
          endif;
        endif;
      endif;
      if e(FZ_TAM) > fpC16(z) - 131072;
        if not fpCrece(pE16 : fpC16(z) : 2);
          return *off;
        endif;
        fpP16(z) = ep(FZ_SAL);
      endif;
      e(FZ_TOPE) = fpC16(z) - FZ_MARGEN;
      fpTrae(pE16 : k);
      if e(FZ_EST) = 0;
        fzCabecera(pE16);
      endif;
      if e(FZ_EST) = 1;
        fzBloque16(pE16);
      elseif e(FZ_EST) = 2;
        fzCrudo16(pE16);
      endif;
    enddo;
    if e(FZ_EST) <> 4;
      leave;
    endif;
    bit += 1;                                // no era un bloque
  enddo;
  t(2) = bit;
  t(3) = fzBit(pE16);
  t(4) = e(FZ_EST);
  t(5) = e(FZ_TAM) - FZ_VENTANA;
  t(6) = 0;
  if t(3) >= fin or t(4) = 3;
    return *on;
  endif;
  if fpP8(z) = *null;
    fpC8(z) = fpTrozo * 8;
    fpP8(z) = reserva(fpC8(z));
    if fpP8(z) = *null;
      return *off;
    endif;
  endif;
  ep8(FZ_SAL) = fpP8(z);
  o = e(FZ_TAM) - FZ_VENTANA;
  for i = 1 to FZ_VENTANA;
    b(i) = w(o + i);
  endfor;
  e8(FZ_TAM) = FZ_VENTANA;
  e8(FZ_EST) = 0;
  fzPonBit(pE8 : t(3));
  ep8(FZ_ENT) = ep(FZ_ENT);                  // con la entrada que ya se ha traido
  ep8(FZ_MEM) = ep(FZ_MEM);
  e8(FZ_DESDE) = e(FZ_DESDE);
  e8(FZ_VISTO) = e(FZ_VISTO);
  dow e8(FZ_EST) < 3 and not (e8(FZ_EST) = 0 and fzBit(pE8) >= fin);
    if e8(FZ_TAM) > fpC8(z) - 131072;
      if not fpCrece(pE8 : fpC8(z) : 1);
        return *off;
      endif;
      fpP8(z) = ep8(FZ_SAL);
    endif;
    e8(FZ_TOPE) = fpC8(z) - FZ_MARGEN;
    fpTrae(pE8 : k);
    fzSigue(pE8);
    if fpMal or fpFin;
      return *off;
    endif;
  enddo;
  t(3) = fzBit(pE8);
  t(4) = e8(FZ_EST);
  t(6) = e8(FZ_TAM) - FZ_VENTANA;
  return t(4) <> 4;
end-proc;

// Coloca el trozo del frente. Deja la ventana del siguiente en la salida, y devuelve en que estado queda el trozo.
dcl-proc fpColoca;
  dcl-pi *n int(20);
    k    int(20) value;
    pE8  pointer value;
    pTab pointer value;      // para fpResuelve
    pM   pointer;            // la memoria de entrada del hilo
  end-pi;
  dcl-s pT  pointer;
  dcl-s t   int(20) dim(FP_CAMPOS) based(pT);
  dcl-s e8  int(20) dim(64) based(pE8);
  dcl-s ep8 pointer dim(64) based(pE8);
  dcl-s n   int(20);
  dcl-s c   int(20);
  pT = pFpT + (k - 1) * FP_CAMPOS * 8;
  n = t(5) + t(6);
  if t(1) = FP_LISTO and t(2) = fpBit and fpSuma >= FZ_VENTANA and n >= FZ_VENTANA;
    if fpSuma + n > fpCap - FZ_MARGEN;
      return FP_NOSALE;                      // no cabe
    endif;
    t(7) = fpSuma;
    c = %min(t(6) : FZ_VENTANA);
    if c > 0;
      copia(fpSal + fpSuma + n - c : fpP8(t(8)) + FZ_VENTANA + t(6) - c : c);
    endif;
    if c < FZ_VENTANA;
      copia(pTab + FZ_MARCA : fpSal + fpSuma - FZ_VENTANA : FZ_VENTANA);
      fpResuelve(fpP16(t(8)) + (c + t(5)) * 2 : fpSal + fpSuma + n - FZ_VENTANA : FZ_VENTANA - c : pTab);
    endif;
    return FP_PUESTO;
  endif;
  // directamente en su sitio
  t(7) = fpSuma;
  ep8(FZ_SAL) = fpSal;
  e8(FZ_TAM) = fpSuma;
  e8(FZ_TOPE) = fpCap - FZ_MARGEN;
  e8(FZ_EST) = 0;
  fzPonBit(pE8 : fpBit);
  fpEstrena(pE8 : pM);
  dow e8(FZ_EST) < 3 and not (e8(FZ_EST) = 0 and fzBit(pE8) >= k * fpTrozo * 8);
    fpTrae(pE8 : k);
    fzSigue(pE8);
    if e8(FZ_TAM) > e8(FZ_TOPE);
      return FP_NOSALE;                      // no cabe
    endif;
  enddo;
  if e8(FZ_EST) = 4;
    return FP_NOSALE;
  endif;
  t(3) = fzBit(pE8);
  t(4) = e8(FZ_EST);
  t(5) = 0;
  t(6) = e8(FZ_TAM) - fpSuma;
  return FP_HECHO;
end-proc;

// Pasa a pD los n primeros bytes de un trozo ya colocado. A la salida le falta todo menos sus ultimos 32 KB
dcl-proc fpPasa;
  dcl-pi *n;
    k    int(20) value;
    pTab pointer value;
    pD   pointer value;      // donde: la salida, u otro sitio
    n    int(20) value;      // cuanto
  end-pi;
  dcl-s pT pointer;
  dcl-s t  int(20) dim(FP_CAMPOS) based(pT);
  pT = pFpT + (k - 1) * FP_CAMPOS * 8;
  copia(pTab + FZ_MARCA : fpSal + t(7) - FZ_VENTANA : FZ_VENTANA);
  fpResuelve(fpP16(t(8)) + FZ_VENTANA * 2 : pD : %min(n : t(5)) : pTab);
  if n > t(5);
    copia(pD + t(5) : fpP8(t(8)) + FZ_VENTANA : n - t(5));
  endif;
end-proc;

// Avisa de que ha cambiado algo. Con fpCierre echado.
dcl-proc fpAvisa;
  fpCambio += 1;
  hiloAvisaTodos(%addr(fpAviso));
end-proc;

// Ya no va a salir nada mas? Con fpCierre echado.
dcl-proc fpAcabado;
  dcl-pi *n ind;
  end-pi;
  return (fpFin or fpMal) and not fpAvanza and fpSeguido >= fpFrente;
end-proc;

// Lo que hace un hilo, el numero h: con hasta = 0, trabajar mientras quede algo; con mas, hasta que haya esos bytes de
// salida; y con -1, hasta que se acaben las pinturas en masa.
dcl-proc fpTrabaja;
  dcl-pi *n;
    h     int(10) value;
    hasta int(20) value;
  end-pi;
  dcl-s pE16 pointer;
  dcl-s pE8  pointer;
  dcl-s pTab pointer;
  dcl-s tab  uns(3) dim(65536) based(pTab);
  dcl-s pT   pointer;
  dcl-s t    int(20) dim(FP_CAMPOS) based(pT);
  dcl-s k    int(20);
  dcl-s est  int(20);
  dcl-s antes int(20);
  dcl-s cual int(20);
  dcl-s z    int(10);
  dcl-s r    int(10);
  dcl-s bien ind;
  dcl-s adivina ind;
  dcl-s pL   pointer inz(*null);  // para msTanda
  dcl-s capL int(20) inz(0);
  dcl-s pM   pointer inz(*null);  // entrada traida del fichero
  pTab = reserva(65536);
  pE16 = fzNuevo(fpEnt : fpN : 16);
  pE8 = fzNuevo(fpEnt : fpN : 16);
  bien = pTab <> *null and pE16 <> *null and pE8 <> *null;
  if bien;
    for k = 0 to 255;
      tab(k + 1) = k;
    endfor;
  endif;
  cierreEcha(%addr(fpCierre));
  if not bien;
    fpMal = *on;
    fpAvisa();
  endif;
  dow bien;
    if hasta < 0 and not fpMasa or hasta > 0 and fpHay >= hasta or hasta >= 0 and not fpMasa and fpAcabado();
      leave;
    endif;
    antes = fpCambio;
    // 1: que avance el frente
    if not fpAvanza and not fpFin and not fpMal;
      k = fpFrente;
      if k > fpNum;
        fpMal = *on;                         // se acaba la entrada y el stream no
        fpAvisa();
        iter;
      endif;
      pT = pFpT + (k - 1) * FP_CAMPOS * 8;
      if t(1) <> FP_COGIDO;
        fpAvanza = *on;
        cierreQuita(%addr(fpCierre));
        est = fpColoca(k : pE8 : pTab : pM);
        cierreEcha(%addr(fpCierre));
        fpAvanza = *off;
        if est = FP_NOSALE;
          fpMal = *on;
          fpAvisa();
          iter;
        endif;
        fpBit = t(3);
        fpSuma += t(5) + t(6);
        fpFin = t(4) = 3;
        t(1) = est;
        if est = FP_HECHO and t(8) > 0;
          fpUsa(t(8)) = *off;
          t(8) = 0;
        endif;
        fpFrente = k + 1;
        fpAvanzaHay();
        fpAvisa();
        iter;
      endif;
    endif;
    // 2: usar lo que ya hay
    if fpMasa;
      msEncola();
      cual = fpMasas;
      cierreQuita(%addr(fpCierre));
      r = msHaz(h : *off);
      cierreEcha(%addr(fpCierre));
      if r <> 0;
        if r < 0 and cual = fpMasas and fpMasa;
          msRemata();
          fpMasa = *off;
        endif;
        fpAvisa();
        iter;
      endif;
    endif;
    if fpMasa;
      msSuelta();
      if msCogeTanda(k);
        cierreQuita(%addr(fpCierre));
        msTanda(h : k : pTab : pL : capL);
        cierreEcha(%addr(fpCierre));
        fpAvisa();
        iter;
      endif;
    endif;
    // 3: pasar lo que ya tiene sitio
    k = %si(fpMasa : fpFrente : fpPend);
    dow k < fpFrente;
      pT = pFpT + (k - 1) * FP_CAMPOS * 8;
      if t(1) = FP_PUESTO;
        leave;
      endif;
      k += 1;
    enddo;
    if not fpMasa;
      fpPend = k;
    endif;
    if k < fpFrente;
      t(1) = FP_PASANDO;
      cierreQuita(%addr(fpCierre));
      fpPasa(k : pTab : fpSal + t(7) : t(5) + t(6) - FZ_VENTANA);
      cierreEcha(%addr(fpCierre));
      t(1) = FP_HECHO;
      fpUsa(t(8)) = *off;
      fpAvanzaHay();
      fpAvisa();
      iter;
    endif;
    if meTu;                                 // quien va a usar la salida la va mirando (menudo.rpgle)
      r = meTuCoge();
      if r > 0;
        cierreQuita(%addr(fpCierre));
        meTuMira(r);
        cierreEcha(%addr(fpCierre));
        iter;
      endif;
    endif;
    // 4: otro trozo, si hay donde
    k = %max(fpToca : fpFrente + %si(fpMasa : FP_LEJOS : 0));
    z = 1;
    dow z <= fpSitios and fpUsa(%min(z : fpSitios));
      z += 1;
    enddo;
    adivina = not fpFin and not fpMal and k <= fpNum and z <= fpSitios;
    if adivina;
      pT = pFpT + (k - 1) * FP_CAMPOS * 8;
      adivina = t(1) = FP_NADA and not (k = fpFrente and fpAvanza);
      fpToca = k + 1;
      if not adivina;
        iter;
      endif;
      fpUsa(z) = *on;
      t(1) = FP_COGIDO;
      t(8) = z;
      cierreQuita(%addr(fpCierre));
      bien = fpAdivina(k : z : pE16 : pE8 : pM);
      cierreEcha(%addr(fpCierre));
      t(1) = %si(bien : FP_LISTO : FP_NOSALE);
      bien = *on;
      fpAvisa();
      iter;
    endif;
    if antes = fpCambio;
      hiloEspera(%addr(fpAviso) : %addr(fpCierre));
    endif;
  enddo;
  cierreQuita(%addr(fpCierre));
  libera(pE16);
  libera(pE8);
  libera(pL);
  libera(pM);
  libera(pTab);
end-proc;

// Hasta donde esta la salida sin huecos. Con fpCierre echado.
dcl-proc fpAvanzaHay;
  dcl-s pT pointer;
  dcl-s t  int(20) dim(FP_CAMPOS) based(pT);
  dow fpSeguido < fpFrente;
    pT = pFpT + (fpSeguido - 1) * FP_CAMPOS * 8;
    if t(1) <> FP_HECHO;
      return;
    endif;
    fpHay = t(7) + t(5) + t(6);
    fpSeguido += 1;
  enddo;
end-proc;

dcl-proc fpHilo;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s h int(20) based(arg);
  fpTrabaja(%int(h) : 0);
  return *null;
end-proc;

// Libera los sitios de trabajo de mas de esos simbolos. Los demas valen para el siguiente stream de la pagina.
dcl-proc fpSuelta;
  dcl-pi *n;
    tope int(20) value;
  end-pi;
  dcl-s i int(10);
  for i = 1 to 128;
    if fpC16(i) > tope or fpC8(i) > tope;
      libera(fpP16(i));
      libera(fpP8(i));
      fpP16(i) = *null;
      fpP8(i) = *null;
      fpC16(i) = 0;
      fpC8(i) = 0;
    endif;
  endfor;
end-proc;

// Cuanto crece, a ojo, lo que hay en n bytes de Flate: con los primeros 16 KB, o lo que de el primer mega de salida
dcl-c FP_PRUEBA 1048576;
dcl-proc fpInfla;
  dcl-pi *n int(20);
    entrada pointer value;
    n       int(20) value;
  end-pi;
  dcl-s pE  pointer;
  dcl-s p   pointer;
  dcl-s e   int(20) dim(64) based(pE);
  dcl-s ep  pointer dim(64) based(pE);
  dcl-s v   int(20) inz(0);
  pE = tomaBloque();
  p = reserva(FP_PRUEBA + 2 * FZ_MARGEN);
  if pE <> *null and p <> *null;
    fzEstrena(pE : entrada : %min(n : 16384) : 16);
    ep(FZ_SAL) = p;
    e(FZ_TOPE) = FP_PRUEBA;
    dow e(FZ_EST) < 3 and e(FZ_TAM) <= FP_PRUEBA;
      fzSigue(pE);
    enddo;
    v = %div(e(FZ_TAM) : %max(%min(e(FZ_POS) : 16384) : 64));
  endif;
  dejaBloque(pE);
  libera(p);
  return v;
end-proc;

// ¿Son casi iguales los bytes de Flate en todo el stream? Lo que se repite sin parar da siempre los mismos codigos. Se miran
// 16 sitios de 64 bytes, que en unos datos corrientes tienen unos 50 distintos.
dcl-proc fpMonotono;
  dcl-pi *n ind;
    entrada pointer value;
    n       int(20) value;             // al menos FP_MIN
  end-pi;
  dcl-s b    uns(3) dim(1) based(entrada);
  dcl-s hay  uns(3) dim(256);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s c    int(10);
  dcl-s dis  int(10);
  dcl-s igu  int(10) inz(0);
  dcl-s o    int(20);
  for i = 1 to 16;
    for j = 1 to 256;
      hay(j) = 0;
    endfor;
    dis = 0;
    o = %div(n : 17) * i;
    for j = 1 to 64;
      c = b(o + j);
      if hay(c + 1) = 0;
        hay(c + 1) = 1;
        dis += 1;
      endif;
    endfor;
    if dis <= 16;
      igu += 1;
    endif;
  endfor;
  return igu >= 14;
end-proc;

// Empieza a descomprimir todo el stream (con su cabecera zlib, ya comprobada), dejando hueco1 bytes libres delante.
// *off si no compensa. Solo puede haber uno a la vez, y hay que terminarlo con fpTermina.
dcl-proc fpEmpieza;
  dcl-pi *n ind;
    entrada pointer value;
    n       int(20) value;
    hueco1  int(20) value;
    trozo   int(20) value;
  end-pi;
  dcl-s i  int(20);
  dcl-s nh int(10);
  dcl-s infla int(20);
  if n < FP_MIN or numHilos < 2 or fpVivo or (entrada = fpNoEnt and n = fpNoN);
    return *off;
  endif;
  fzPrepara();
  if not fzZlib(entrada : n);
    return *off;
  endif;
  infla = fpInfla(entrada : n);
  if infla > 200;
    if fpMonotono(entrada : n);              // casi todo es lo mismo repetido: copiarlo de corrido es lo mas rapido
      return *off;
    endif;
    infla = 0;                               // solo lo es el principio: el margen de una pagina escaneada, por ejemplo
  endif;
  fpEnt = entrada;
  fpN = n;
  fpSitio = -1;
  if MAPA_LEE = 1 and mapeado;
    fpSitio = entrada - pPdf;
    if fpSitio < 0 or fpSitio + n > nFich;
      fpSitio = -1;
    endif;
  endif;
  nh = %int(%min(numHilos : FP_HILOS));
  fpTrozo = trozo;
  fpNum = %div(n + fpTrozo - 1 : fpTrozo);
  nh = %int(%min(nh : fpNum));
  fpToca = 1;
  fpFrente = 1;
  fpPend = 1;
  fpSeguido = 1;
  fpHay = 0;
  fpAvanza = *off;
  fpFin = *off;
  fpMal = *off;
  fpMasa = *off;
  fpBit = 16;
  fpSuma = 0;
  fpSitios = %min(4 * nh : 128);             // mientras un nucleo lento tiene el del frente, los demas siguen
  for i = 1 to fpSitios;
    fpUsa(i) = *off;
  endfor;
  pFpT = reservaCeros(fpNum : FP_CAMPOS * 8);
  // sitio de sobra: el sistema solo da la memoria que se usa. Si hace falta mas, en serie
  fpCap = %min(fzMaximo(n) : n * %si(infla < 40 : 64 : 2 * infla)) + FZ_MARGEN;
  fpHueco = hueco1;
  fpTodo = reserva(hueco1 + fpCap);
  if pFpT = *null or fpTodo = *null;
    libera(pFpT);
    libera(fpTodo);
    return *off;
  endif;
  fpSal = fpTodo + hueco1;
  cierreInicia(%addr(fpCierre) : *null);
  avisoInicia(%addr(fpAviso) : *null);
  fpVivo = *on;
  fpLanzados = 0;
  for i = 2 to nh;
    fpNum1(i) = i;
    if hiloCrear(%addr(fpIds(fpLanzados + 1)) : %paddr(fpHilo) : %addr(fpNum1(i))) <> 0;
      leave;
    endif;
    fpLanzados += 1;
  endfor;
  return *on;
end-proc;

// Espera a que haya n bytes de salida, trabajando mientras. Devuelve los que hay: menos solo si no van a salir mas
dcl-proc fpEspera;
  dcl-pi *n int(20);
    n int(20) value;
  end-pi;
  dcl-s k int(20);
  if n > 0;
    fpTrabaja(1 : n);
  endif;
  cierreEcha(%addr(fpCierre));
  k = fpHay;
  cierreQuita(%addr(fpCierre));
  return k;
end-proc;

// Pinta en masa con todos los hilos lo que va saliendo, hasta que no se pueda mas (ver msHaz). *off si ya ha salido todo:
// entonces puede no quedar ningun hilo aqui.
dcl-proc fpPintaMasa;
  dcl-pi *n ind;
  end-pi;
  cierreEcha(%addr(fpCierre));
  if fpAcabado();
    cierreQuita(%addr(fpCierre));
    return *off;
  endif;
  fpMasa = *on;
  fpMasas += 1;
  msEstrenaTandas();
  fpAvisa();
  cierreQuita(%addr(fpCierre));
  fpTrabaja(1 : -1);
  return *on;
end-proc;

// Los bytes que hay ya, y si no van a salir mas
dcl-proc fpAsoma;
  dcl-pi *n int(20);
    acabado ind;
  end-pi;
  dcl-s k int(20);
  cierreEcha(%addr(fpCierre));
  k = fpHay;
  acabado = fpAcabado();
  cierreQuita(%addr(fpCierre));
  return k;
end-proc;

// Acaba y devuelve la salida (con su hueco delante) y su tamano, o *null si no ha salido: hay que hacerlo en serie, y lo
// que ya se habia dado por bueno sera igual.
dcl-proc fpTermina;
  dcl-pi *n pointer;
    tam int(20);
  end-pi;
  dcl-s i int(20);
  fpTrabaja(1 : 0);
  for i = 1 to fpLanzados;
    hiloEsperar(fpIds(i) : *null);
  endfor;
  fpSuelta(fpTrozo * 16);
  libera(pFpT);
  fpVivo = *off;
  if fpMal;
    fpNoEnt = fpEnt;
    fpNoN = fpN;
    libera(fpTodo);
    return *null;
  endif;
  tam = fpSuma;
  return sueltaSobra(fpTodo : fpHueco + tam + 1);
end-proc;

// Todo el stream de una vez. *null si no compensa o no sale: hay que hacerlo en serie.
dcl-proc descomprimeHilos;
  dcl-pi *n pointer;
    entrada pointer value;
    n       int(20) value;
    tam     int(20);
    hueco1  int(20) value;
  end-pi;
  if not fpEmpieza(entrada : n : hueco1 : %si(n >= FP_GRANDE : FP_TROZO2 : FP_TROZO1));
    return *null;
  endif;
  return fpTermina(tam);
end-proc;
