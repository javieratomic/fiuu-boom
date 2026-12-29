**FREE
// Fiuu-Boom: imagenes comprimidas con JPEG (DCTDecode) y CCITT (CCITTFaxDecode).

// ------------------------------------------------------------------ CCITT, grupos 3 y 4
dcl-s faxTab  uns(5) dim(16384);        // por 13 bits de codigo: cuantos ocupa (0 = no existe)
dcl-s faxCar  int(10) dim(16384);       // y su carrera
dcl-s faxT    int(10);
dcl-s faxHay  ind;

dcl-s bxP     pointer;                  // lector de bits
dcl-s bxN     int(20);                  // en bits
dcl-s bxPos   int(20);

dcl-proc bxMira;                        // los n bits que vienen (ceros si se acaban)
  dcl-pi *n int(10);
    n int(10) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(bxP);
  dcl-s v uns(20) inz(0);
  dcl-s i int(20);
  dcl-s k int(10);
  i = %shr(bxPos : 3);
  if (i + 8) * 8 <= bxN;
    return %int(%shr(%shl(grande8(bxP + i) : %bitand(bxPos : 7)) : 64 - n));
  endif;
  for k = 0 to 4;
    v = v * 256;
    if (i + k) * 8 < bxN;
      v += b(i + k + 1);
    endif;
  endfor;
  return %int(%bitand(%shr(v : 40 - n - %rem(bxPos : 8)) : %shl(1 : n) - 1));
end-proc;

dcl-proc faxEmpieza;
  dcl-pi *n;
    t int(10) value;
  end-pi;
  faxT = t;
end-proc;

dcl-proc faxAnade;
  dcl-pi *n;
    linea1 pointer value options(*string);
  end-pi;
  dcl-s b   uns(3) dim(1) based(linea1);
  dcl-s i   int(10) inz(1);
  dcl-s run int(10);
  dcl-s cod int(10);
  dcl-s l   int(10);
  dcl-s k   int(10);
  dow b(i) <> 0;
    run = 0;
    dow b(i) <> 58;                     // carrera:codigo
      run = run * 10 + b(i) - 48;
      i += 1;
    enddo;
    i += 1;
    cod = 0;
    l = 0;
    dow b(i) = 48 or b(i) = 49;
      cod = cod * 2 + b(i) - 48;
      l += 1;
      i += 1;
    enddo;
    if b(i) = 32;
      i += 1;
    endif;
    for k = cod * %shl(1 : 13 - l) to (cod + 1) * %shl(1 : 13 - l) - 1;
      faxTab((faxT - 1) * 8192 + k + 1) = l;
      faxCar((faxT - 1) * 8192 + k + 1) = run;
    endfor;
  enddo;
end-proc;

dcl-proc faxCarrera;                    // carrera entera de un color (0 blanco, 1 negro); -1 = error
  dcl-pi *n int(20);
    color int(10) value;
  end-pi;
  dcl-s total int(20) inz(0);
  dcl-s i     int(10);
  dow bxPos < bxN;
    i = color * 8192 + bxMira(13) + 1;
    if faxTab(i) = 0;
      return -1;
    endif;
    bxPos += faxTab(i);
    total += faxCar(i);
    if faxCar(i) < 64;
      return total;
    endif;
  enddo;
  return -1;
end-proc;

dcl-s faxEol ind;                       // /EndOfLine true: puede haber relleno delante de cada EOL
dcl-s faxTope int(10);

dcl-proc fFax;
  dcl-pi *n;
    e     pointer value;
    n     int(20) value;
    parms int(20) value;
  end-pi;
  faxEol = esVerdad(dato(parms : '/EndOfLine') : *off);
  faxTope = 0;                           // sin /Rows, no hacen falta mas filas que las de la imagen
  if dato(parms : '/Rows') < 0;
    faxTope = %int(entre(numero(clave2(jbDic : '/Height' : '/H') : 0) : 0 : 1000000));
  endif;
  faxDescifra(e : n : %int(entre(numero(dato(parms : '/K') : 0) : -1 : 1))
              : %int(entre(numero(dato(parms : '/Columns') : 1728) : 1 : 1000000))
              : %int(entre(numero(dato(parms : '/Rows') : 0) : 0 : 1000000))
              : esVerdad(dato(parms : '/BlackIs1') : *off) : esVerdad(dato(parms : '/EncodedByteAlign') : *off));
  faxTope = 0;
end-proc;

// Apunta un cambio de color en a. Si el anterior era en el mismo sitio, entre los dos no hay nada y se van los dos: asi
// siempre crecen, y no pasan de uno por columna y otro al final. Devuelve cuantos hay
dcl-proc faxCambio;
  dcl-pi *n int(20);
    pAct pointer value;
    n    int(20) value;
    a    int(20) value;
  end-pi;
  dcl-s act int(20) dim(1) based(pAct);
  if n > 0;
    if act(n) = a;
      return n - 1;
    endif;
  endif;
  act(n + 1) = a;
  return n + 1;
end-proc;

dcl-s faxMal ind;                       // no estaban todas las filas, o alguna venia rota
dcl-s faxFin ind;                       // han acabado donde toca: en la ultima fila o en su marca

dcl-proc faxDescifra;                   // lo mismo con los parametros ya leidos; bxPos queda donde acaban los datos
  dcl-pi *n;
    e      pointer value;
    n      int(20) value;
    k      int(10) value;
    col    int(20) value;
    filas  int(20) value;
    negro1 ind value;
    alinea ind value;
  end-pi;
  dcl-s fila   int(20);
  dcl-s pRef   pointer;
  dcl-s ref    int(20) dim(1) based(pRef);
  dcl-s pAct   pointer;
  dcl-s act    int(20) dim(1) based(pAct);
  dcl-s pTmp   pointer;
  dcl-s nRef   int(20) inz(0);
  dcl-s nAct   int(20);
  dcl-s y      int(20) inz(0);
  dcl-s a0     int(20);
  dcl-s b1     int(20);
  dcl-s b2     int(20);
  dcl-s r      int(20);
  dcl-s i      int(20);
  dcl-s x      int(20);
  dcl-s z      int(20);
  dcl-s c      int(10);
  dcl-s v      int(10);
  dcl-s nEol   int(10);
  dcl-s dos    ind;
  dcl-s mal    ind;
  dcl-s s      uns(3) dim(1) based(fSal);
  if not faxHay;
    faxHay = *on;
    tablasFax();
  endif;
  fila = %div(col + 7 : 8);
  fSal = *null;
  if %div(col * filas : 8) > 2 * MAXPIX;
    return;
  endif;
  fEmpieza(fila * (%min(filas : n * 8) + 64));     // una fila gasta algun bit; si faltan, crece
  pRef = reserva((col + 8) * 8);
  pAct = reserva((col + 8) * 8);
  bxP = e;
  bxN = n * 8;
  bxPos = 0;
  mal = pRef = *null or pAct = *null;
  faxFin = *off;
  dow not mal and fSal <> *null and (filas = 0 or y < filas) and (faxTope = 0 or y < faxTope) and bxPos < bxN;
    // finales de linea: seis seguidos (dos en grupo 4) acaban la imagen
    if y = 0 and k >= 0 and (bxMira(12) = 1 or bxMira(16) = 1);
      faxEol = *on;                     // los trae, aunque no lo diga
    endif;
    if alinea and (k < 0 or not faxEol or bxMira(11) <> 0);   // si lo que viene es el EOL, no
      bxPos = %div(bxPos + 7 : 8) * 8;
    endif;
    nEol = 0;
    dow bxPos < bxN;
      if bxMira(12) = 1;
        nEol += 1;
        bxPos += 12;
        if k > 0;
          dos = bxMira(1) = 0;
          bxPos += 1;
        endif;
      elseif k >= 0 and bxMira(12) = 0;
        bxPos += 1;                     // relleno
      else;
        leave;
      endif;
    enddo;
    if (k < 0 and nEol > 0) or nEol > 1 or bxPos >= bxN;
      faxFin = (k < 0 and nEol > 0) or nEol > 1;
      leave;
    endif;
    if k = 0;
      dos = *off;
    elseif k < 0;
      dos = *on;
    elseif nEol = 0;                    // grupo 3 de 2 dimensiones sin EOL: solo la marca
      dos = bxMira(1) = 0;
      bxPos += 1;
    endif;
    nAct = 0;
    a0 = 0;
    c = 0;
    if not dos;
      dow a0 < col;
        r = faxCarrera(c);
        if r < 0;
          mal = *on;
          leave;
        endif;
        a0 = %min(a0 + r : col);
        nAct = faxCambio(pAct : nAct : a0);
        c = 1 - c;
      enddo;
    else;
      i = 1;
      a0 = -1;
      dow a0 < col;
        // b1: primer cambio de la linea de arriba a la derecha de a0 y hacia el otro color
        i = %max(1 : i - 2);
        dow i <= nRef and (ref(i) <= a0 or %rem(i - 1 : 2) <> c);
          i += 1;
        enddo;
        b1 = col;
        b2 = col;
        if i <= nRef;
          b1 = ref(i);
          if i < nRef;
            b2 = ref(i + 1);
          endif;
        endif;
        v = bxMira(7);
        if v >= 64;                     // 1: V0
          bxPos += 1;
          r = 0;
        elseif v >= 48;                 // 011
          bxPos += 3;
          r = 1;
        elseif v >= 32;                 // 010
          bxPos += 3;
          r = -1;
        elseif v >= 16;                 // 001: horizontal
          bxPos += 3;
          a0 = %max(a0 : 0);
          r = faxCarrera(c);
          x = faxCarrera(1 - c);
          if r < 0 or x < 0;
            mal = *on;
            leave;
          endif;
          nAct = faxCambio(pAct : nAct : %min(a0 + r : col));
          a0 = %min(a0 + r + x : col);
          nAct = faxCambio(pAct : nAct : a0);
          iter;
        elseif v >= 8;                  // 0001: paso
          bxPos += 4;
          a0 = b2;
          iter;
        elseif v >= 6;                  // 000011
          bxPos += 6;
          r = 2;
        elseif v >= 4;
          bxPos += 6;
          r = -2;
        elseif v = 3;
          bxPos += 7;
          r = 3;
        elseif v = 2;
          bxPos += 7;
          r = -3;
        else;
          mal = *on;
          leave;
        endif;
        a0 = %max(%max(a0 : 0) : %min(b1 + r : col));
        nAct = faxCambio(pAct : nAct : a0);
        c = 1 - c;
      enddo;
    endif;
    if mal and nAct = 0;
      leave;
    endif;
    // pinta la fila: 1 = blanco, salvo con /BlackIs1
    x = fTam;
    if fTam + fila <= fCap;
      llena(fSal + fTam : 255 : fila);
      fTam += fila;
    else;
      for i = 1 to fila;
        fPon(255);
      endfor;
    endif;
    if fSal = *null;
      leave;
    endif;
    for i = 1 to nAct by 2;
      z = col;
      if i < nAct;
        z = act(i + 1);
      endif;
      r = act(i);
      if r < z;
        b1 = x + %shr(r : 3) + 1;             // el primer byte y el ultimo, y los bits de cada uno desde donde empieza y donde acaba
        b2 = x + %shr(z : 3) + 1;
        v = %shr(255 : %int(%bitand(r : 7)));
        c = %shr(255 : %int(%bitand(z : 7)));
        if b1 = b2;
          s(b1) = %bitand(s(b1) : 255 - v + c);
        else;
          s(b1) = %bitand(s(b1) : 255 - v);
          for r = b1 + 1 to b2 - 1;
            s(r) = 0;
          endfor;
          if c < 255;                         // si acaba justo, ese byte ya no es de la fila
            s(b2) = %bitand(s(b2) : c);
          endif;
        endif;
      endif;
    endfor;
    y += 1;
    pTmp = pRef;
    pRef = pAct;
    pAct = pTmp;
    nRef = nAct;
  enddo;
  faxMal = mal or y < filas;
  faxFin = faxFin or not mal and y > 0 and y = %max(filas : faxTope);
  dow fSal <> *null and y < filas;      // lo que falte, en blanco
    for i = 1 to fila;
      fPon(255);
    endfor;
    y += 1;
  enddo;
  if negro1 and fSal <> *null;
    for i = 1 to fTam;
      s(i) = 255 - s(i);
    endfor;
  endif;
  libera(pRef);
  libera(pAct);
end-proc;

// ------------------------------------------------------------------ JPEG, secuencial y progresivo
dcl-s jP      pointer;
dcl-s jN      int(20);
dcl-s jPos    int(20);
dcl-s jDep    uns(20);                  // deposito de bits
dcl-s jNb     int(10);
dcl-s jRell   int(10);                  // cuantos de ellos son relleno, porque ya no hay mas datos
dcl-s jW      int(20);
dcl-s jH      int(20);
dcl-s jNc     int(10);                  // componentes
dcl-s jId     int(10) dim(4);
dcl-s jMh     int(10) dim(4);           // muestreo
dcl-s jMv     int(10) dim(4);
dcl-s jCua    int(10) dim(4);
dcl-s jBw     int(20) dim(4);           // bloques por fila y por columna, con el relleno de las MCU
dcl-s jBh     int(20) dim(4);
dcl-s jCoef   pointer dim(4);           // int(5), 64 por bloque
dcl-s jPlano  pointer dim(4);           // muestras ya transformadas
dcl-s jPred   int(10) dim(4);
dcl-s jTd     int(10) dim(4);
dcl-s jTa     int(10) dim(4);
dcl-s jQ      int(10) dim(256);         // 4 tablas de 64
dcl-s jTab    pointer dim(8);           // tablas de Huffman (ver jCodigo)
dcl-s jTabG   pointer dim(8);           // las ultimas que se montaron: muchos JPEG llevan las mismas
dcl-s jTabR   int(20) dim(8);           // y el resumen de los datos de los que salieron
dcl-s jZig    int(10) dim(64);
dcl-s jHmax   int(10);
dcl-s jVmax   int(10);
dcl-s jEob    int(10);
dcl-s jMal    ind;
dcl-s jAdobe  int(10);                  // transformacion que dice Adobe, o -1

dcl-proc jByte;
  dcl-pi *n int(10);
    o int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(jP);
  if o < 0 or o >= jN;
    return 0;
  endif;
  return b(o + 1);
end-proc;

dcl-proc jLlena;
  dcl-s b int(10);
  dcl-s p pointer;
  dcl-s d uns(3) dim(4) based(p);
  dcl-s v uns(20);
  if jNb <= 32 and jPos + 4 <= jN;      // 4 bytes de una vez, si ninguno es 255
    p = jP + jPos;
    v = d(1);
    v = %shl(v : 8) + d(2);
    v = %shl(v : 8) + d(3);
    v = %shl(v : 8) + d(4);
    if %bitand(%bitand(4278124286 - v : v) : 2155905152) = 0;
      jDep = %shl(jDep : 32) + v;
      jPos += 4;
      jNb += 32;
      return;
    endif;
  endif;
  dow jNb <= 48;
    b = 0;
    if jPos < jN;
      b = jByte(jPos);
      if b = 255;
        if jByte(jPos + 1) = 0;
          jPos += 2;
        else;
          b = 0;                        // un marcador: se espera ahi, dando ceros
          jRell += 8;
        endif;
      else;
        jPos += 1;
      endif;
    else;
      jRell += 8;
    endif;
    jDep = jDep * 256 + b;
    jNb += 8;
  enddo;
end-proc;

dcl-proc jBits;
  dcl-pi *n int(10);
    n int(10) value;
  end-pi;
  if n = 0;
    return 0;
  endif;
  if jNb < n;
    jLlena();
  endif;
  jNb -= n;
  return %int(%bitand(%shr(jDep : jNb) : %shl(1 : n) - 1));
end-proc;

dcl-proc jSigno;                        // numero de n bits con el signo de JPEG
  dcl-pi *n int(10);
    n int(10) value;
  end-pi;
  dcl-s v int(10);
  if n = 0;
    return 0;
  endif;
  v = jBits(n);
  if v < %shl(1 : n - 1);
    v = v - %shl(1 : n) + 1;
  endif;
  return v;
end-proc;

// Una tabla de Huffman: por los 9 primeros bits, largo * 256 + simbolo de los codigos que caben en ellos; y para los demas,
// por largo, hasta donde llegan los suyos (de 16 bits, puestos a la izquierda) y donde esta el simbolo del primero, menos el.
// Es pequena: hacerla no cuesta nada, y hay paginas con docenas de JPEG.
dcl-c JT_LIM  1024;
dcl-c JT_OFF  1088;
dcl-c JT_SIM  1152;
dcl-c JT_CABE 5248;

dcl-proc jCodigo inline;                // el que empieza en los 16 bits de v: largo * 256 + simbolo, o 0
  dcl-pi *n int(10);
    pT pointer value;
    v  int(10) value;
  end-pi;
  dcl-s h   uns(5) dim(512) based(pT);
  dcl-s pL  pointer;
  dcl-s lim int(10) dim(16) based(pL);
  dcl-s pO  pointer;
  dcl-s off int(10) dim(16) based(pO);
  dcl-s pS  pointer;
  dcl-s sim uns(3) dim(4096) based(pS);
  dcl-s l   int(10);
  if h(%shr(v : 7) + 1) <> 0;
    return h(%shr(v : 7) + 1);
  endif;
  pL = pT + JT_LIM;
  pO = pT + JT_OFF;
  pS = pT + JT_SIM;
  for l = 10 to 16;
    if v < lim(l);
      return l * 256 + sim(off(l) + %shr(v : 16 - l) + 1);
    endif;
  endfor;
  return 0;
end-proc;

dcl-proc jSimbolo;
  dcl-pi *n int(10);
    t int(10) value;                    // tabla, desde 1
  end-pi;
  dcl-s pT pointer;
  dcl-s v  int(10);
  pT = jTab(t);
  if pT = *null;
    jMal = *on;
    return 0;
  endif;
  if jNb < 16;
    jLlena();
  endif;
  v = jCodigo(pT : %int(%bitand(%shr(jDep : jNb - 16) : 65535)));
  if v = 0;                             // no existe: se gasta, y vale por un 0
    jMal = *on;
    if jNb < 17;
      jLlena();
    endif;
    jNb -= 17;                          // los que gasta libjpeg
    return 0;
  endif;
  jNb -= %shr(v : 8);
  return %bitand(v : 255);
end-proc;

dcl-proc jHuffman;                      // segmento DHT en [o, fin)
  dcl-pi *n;
    o   int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s pT  pointer;
  dcl-s h   uns(5) dim(512) based(pT);
  dcl-s pL  pointer;
  dcl-s lim int(10) dim(16) based(pL);
  dcl-s pO  pointer;
  dcl-s off int(10) dim(16) based(pO);
  dcl-s pS  pointer;
  dcl-s sim uns(3) dim(4096) based(pS);
  dcl-s n   int(10);
  dcl-s t   int(10);
  dcl-s l   int(10);
  dcl-s i   int(10);
  dcl-s k   int(10);
  dcl-s cod int(10);
  dcl-s ult int(10);
  dcl-s v   int(10);
  dcl-s q   int(20);
  dcl-s r   int(20);
  dow o + 17 <= fin;
    t = jByte(o);
    t = %bitand(%shr(t : 4) : 1) * 4 + %bitand(t : 3) + 1;
    if jTabG(t) = *null;
      jTabG(t) = reserva(JT_CABE);
      if jTabG(t) = *null;
        jMal = *on;
        return;
      endif;
    endif;
    jTab(t) = jTabG(t);
    pT = jTab(t);
    q = o + 17;
    for l = 1 to 16;
      q += jByte(o + l);
    endfor;
    if q <= jN;
      r = resumen(jP + o + 1 : q - o - 1);
      if r = jTabR(t);                  // la misma de antes
        o = q;
        iter;
      endif;
    endif;
    jTabR(t) = 0;
    q = o + 17;
    cod = 0;
    ult = 0;
    n = 0;
    pL = pT + JT_LIM;
    pO = pT + JT_OFF;
    pS = pT + JT_SIM;
    for k = 1 to 512;
      h(k) = 0;
    endfor;
    for l = 1 to 16;
      off(l) = n - cod;
      for i = 1 to jByte(o + l);
        if (cod + 1) * %shl(1 : 16 - l) > 65536;       // no caben: valen los que hay
          for k = l to 16;
            lim(k) = ult;
          endfor;
          return;
        endif;
        v = jByte(q);
        ult = (cod + 1) * %shl(1 : 16 - l);
        n += 1;
        sim(n) = v;
        if l <= 9;
          for k = cod * %shl(1 : 9 - l) + 1 to (cod + 1) * %shl(1 : 9 - l);
            h(k) = l * 256 + v;
          endfor;
        endif;
        q += 1;
        cod += 1;
      endfor;
      lim(l) = ult;
      cod *= 2;
    endfor;
    if q <= jN;
      jTabR(t) = r;
    endif;
    o = q;
  enddo;
end-proc;

dcl-c MAXJPG 1200000000;                // muestras: se guardan todos los coeficientes, a dos bytes

dcl-proc jMarco;                        // SOF
  dcl-pi *n ind;
    o int(20) value;
  end-pi;
  dcl-s c   int(10);
  dcl-s mx  int(20);
  dcl-s my  int(20);
  jH = jByte(o + 1) * 256 + jByte(o + 2);
  jW = jByte(o + 3) * 256 + jByte(o + 4);
  jNc = jByte(o + 5);
  if jByte(o) <> 8 or jW < 1 or jH < 1 or jW * jH * %max(jNc : 1) > MAXJPG or jNc < 1 or jNc > 4;
    return *off;
  endif;
  jHmax = 1;
  jVmax = 1;
  for c = 1 to jNc;
    jId(c) = jByte(o + 3 + 3 * c);
    jMh(c) = %shr(jByte(o + 4 + 3 * c) : 4);
    jMv(c) = %bitand(jByte(o + 4 + 3 * c) : 15);
    jCua(c) = %bitand(jByte(o + 5 + 3 * c) : 3);
    if jMh(c) < 1 or jMh(c) > 4 or jMv(c) < 1 or jMv(c) > 4;
      return *off;
    endif;
    jHmax = %max(jHmax : jMh(c));
    jVmax = %max(jVmax : jMv(c));
  endfor;
  mx = %div(jW + 8 * jHmax - 1 : 8 * jHmax);
  my = %div(jH + 8 * jVmax - 1 : 8 * jVmax);
  for c = 1 to jNc;
    jBw(c) = mx * jMh(c);
    jBh(c) = my * jMv(c);
  endfor;
  return *on;
end-proc;

dcl-proc jBloque;                       // un bloque de un barrido
  dcl-pi *n;
    c    int(10) value;
    pB   pointer value;
    ss   int(10) value;
    se   int(10) value;
    ah   int(10) value;
    al   int(10) value;
    prog ind value;
  end-pi;
  dcl-s b int(5) dim(64) based(pB);
  dcl-s k int(10);
  dcl-s s int(10);
  dcl-s r int(10);
  dcl-s z int(10);
  dcl-s v int(10);
  dcl-s p1 int(10);
  if ss = 0 and se = 63 and not prog;    // lo corriente
    s = jSimbolo(jTd(c));
    jPred(c) = jPred(c) + jSigno(%min(s : 15));
    b(1) = jPred(c);
    jBloqueAc(jTa(c) : pB);
    return;
  endif;
  p1 = %shl(1 : al);
  k = ss;
  if ss = 0;
    if ah = 0;
      s = jSimbolo(jTd(c));
      jPred(c) = jPred(c) + jSigno(%min(s : 15));
      b(1) = jPred(c) * p1;
    elseif jBits(1) = 1;
      b(1) = %bitor(b(1) : p1);
    endif;
    k = 1;
    if prog;
      return;
    endif;
  endif;
  if ah = 0;
    if jEob > 0;
      jEob -= 1;
      return;
    endif;
    dow k <= se and not jMal;
      s = jSimbolo(jTa(c) + 4);
      r = %shr(s : 4);
      s = %bitand(s : 15);
      if s = 0;
        if r < 15;
          if prog;
            jEob = %shl(1 : r) - 1 + jBits(r);
          endif;
          return;
        endif;
        k += 16;
        iter;
      endif;
      k += r;
      if k > 63;
        jSigno(s);
        jMal = *on;
        return;
      endif;
      b(jZig(k + 1)) = jSigno(s) * p1;
      k += 1;
    enddo;
    return;
  endif;
  // refinamiento de los coeficientes AC
  if jEob = 0;
    dow k <= se and not jMal;
      s = jSimbolo(jTa(c) + 4);
      r = %shr(s : 4);
      s = %bitand(s : 15);
      v = 0;
      if s = 0;
        if r < 15;
          jEob = %shl(1 : r) + jBits(r);
          leave;
        endif;
      elseif jBits(1) = 1;
        v = p1;
      else;
        v = -p1;
      endif;
      dow k <= se;
        z = jZig(k + 1);
        if b(z) <> 0;
          jRefina(pB : z : p1);
        else;
          if r = 0;
            if v <> 0;
              b(z) = v;
            endif;
            k += 1;
            leave;
          endif;
          r -= 1;
        endif;
        k += 1;
      enddo;
    enddo;
  endif;
  if jEob > 0;
    dow k <= se;
      z = jZig(k + 1);
      if b(z) <> 0;
        jRefina(pB : z : p1);
      endif;
      k += 1;
    enddo;
    jEob -= 1;
  endif;
end-proc;

// Los codigos AC de hasta 10 bits, con su valor si cabe en ellos: valor * 65536 + ceros * 256 + bits que
// gasta. El fin de bloque vale como 64 ceros; 0 es que hay que ir por el camino largo.
dcl-s jRap int(10) dim(4096);           // 4 tablas de 1024

dcl-proc jRapida;
  dcl-pi *n;
    t int(10) value;                    // tabla AC, desde 1
  end-pi;
  dcl-s pT pointer;
  dcl-s i  int(10);
  dcl-s e  int(10);
  dcl-s l  int(10);
  dcl-s r  int(10);
  dcl-s s  int(10);
  dcl-s v  int(10);
  pT = jTab(t + 4);
  for i = 0 to 1023;
    e = 0;
    if pT <> *null;
      v = jCodigo(pT : i * 64);
      l = %shr(v : 8);
      r = %bitand(%shr(v : 4) : 15);
      s = %bitand(v : 15);
      if v = 0 or l > 10;
        e = 0;
      elseif s = 0;
        if r = 0;
          e = 64 * 256 + l;
        endif;
      elseif l + s <= 10;
        v = %bitand(%shr(i : 10 - l - s) : %shl(1 : s) - 1);
        if v < %shl(1 : s - 1);
          v = v - %shl(1 : s) + 1;
        endif;
        e = v * 65536 + r * 256 + l + s;
      endif;
    endif;
    jRap((t - 1) * 1024 + i + 1) = e;
  endfor;
end-proc;

// Los coeficientes AC de un bloque de un JPEG secuencial
dcl-proc jBloqueAc;
  dcl-pi *n;
    t  int(10) value;                   // tabla AC, desde 1
    pB pointer value;
  end-pi;
  dcl-s b   int(5) dim(64) based(pB);
  dcl-s pR  pointer;
  dcl-s rap int(10) dim(1024) based(pR);
  dcl-s k   int(10) inz(1);
  dcl-s e   int(10);
  dcl-s s   int(10);
  dcl-s dep uns(20);                    // copia de jDep y jNb
  dcl-s nb  int(10);
  pR = %addr(jRap) + (t - 1) * 4096;
  dep = jDep;
  nb = jNb;
  dow k < 64;
    if nb < 16;
      jDep = dep;
      jNb = nb;
      jLlena();
      dep = jDep;
      nb = jNb;
    endif;
    e = rap(%int(%bitand(%shr(dep : nb - 10) : 1023)) + 1);
    if e <> 0;
      nb -= %bitand(e : 255);
      k += %bitand(%shr(e : 8) : 255);
      if k > 63;
        if %bitand(%shr(e : 8) : 255) < 64;
          jMal = *on;
        endif;
        leave;
      endif;
      b(jZig(k + 1)) = %shr(e : 16);
      k += 1;
      iter;
    endif;
    jDep = dep;
    jNb = nb;
    s = jSimbolo(t + 4);
    if %bitand(s : 15) = 0;
      if s < 240;                       // fin de bloque
        return;
      endif;
      k += 16;
    else;
      k += %shr(s : 4);
      if k > 63;
        jSigno(%bitand(s : 15));
        jMal = *on;
        return;
      endif;
      b(jZig(k + 1)) = jSigno(%bitand(s : 15));
      k += 1;
    endif;
    dep = jDep;
    nb = jNb;
  enddo;
  jDep = dep;
  jNb = nb;
end-proc;

dcl-proc jRefina;
  dcl-pi *n;
    pB pointer value;
    z  int(10) value;
    p1 int(10) value;
  end-pi;
  dcl-s b int(5) dim(64) based(pB);
  dcl-s a int(10);
  if jBits(1) = 0;
    return;
  endif;
  a = b(z);
  if a > 0 and %bitand(a : p1) = 0;
    b(z) = a + p1;
  elseif a < 0 and %bitand(-a : p1) = 0;
    b(z) = a - p1;
  endif;
end-proc;

dcl-proc jBarrido;                      // SOS en o; deja jPos detras de sus datos
  dcl-pi *n;
    o     int(20) value;
    largo int(20) value;
    cada  int(20) value;                // intervalo de reinicio
    prog  ind value;
  end-pi;
  dcl-s nc  int(10);
  dcl-s cs  int(10) dim(4);
  dcl-s c   int(10);
  dcl-s i   int(10);
  dcl-s ss  int(10);
  dcl-s se  int(10);
  dcl-s ah  int(10);
  dcl-s al  int(10);
  dcl-s mx  int(20);
  dcl-s my  int(20);
  dcl-s x   int(20);
  dcl-s y   int(20);
  dcl-s h   int(10);
  dcl-s v   int(10);
  dcl-s van int(20) inz(0);
  dcl-s q   int(20);
  nc = jByte(o);
  if nc < 1 or nc > 4;
    jMal = *on;
    return;
  endif;
  for i = 1 to nc;
    cs(i) = 0;
    for c = 1 to jNc;
      if jId(c) = jByte(o + 2 * i - 1);
        cs(i) = c;
      endif;
    endfor;
    if cs(i) = 0;
      jMal = *on;
      return;
    endif;
    jTd(cs(i)) = %bitand(%shr(jByte(o + 2 * i) : 4) : 3) + 1;
    jTa(cs(i)) = %bitand(jByte(o + 2 * i) : 3) + 1;
  endfor;
  ss = 0;
  se = 63;
  ah = 0;
  al = 0;
  if prog;
    ss = %min(jByte(o + 2 * nc + 1) : 63);
    se = %min(jByte(o + 2 * nc + 2) : 63);
    ah = %shr(jByte(o + 2 * nc + 3) : 4);
    al = %min(%bitand(jByte(o + 2 * nc + 3) : 15) : 13);
  endif;
  if not prog;
    for i = 1 to nc;
      jRapida(jTa(cs(i)));
    endfor;
    if not jSerie;
      if jpBarrido(o + largo : nc : %addr(cs) : cada);
        return;
      endif;
    endif;
  endif;
  for c = 1 to jNc;
    if jCoef(c) = *null;
      jCoef(c) = reservaCeros(jBw(c) * jBh(c) : 128);
      if jCoef(c) = *null;
        jMal = *on;
        jPos = o + largo;
        return;
      endif;
    endif;
  endfor;
  jPos = o + largo;
  jDep = 0;
  jNb = 0;
  jRell = 0;
  jEob = 0;
  for c = 1 to 4;
    jPred(c) = 0;
  endfor;
  c = cs(1);
  if nc = 1;                            // un componente: sus bloques de verdad, sin relleno
    mx = %div(%div(jW * jMh(c) + jHmax - 1 : jHmax) + 7 : 8);
    my = %div(%div(jH * jMv(c) + jVmax - 1 : jVmax) + 7 : 8);
  else;
    mx = %div(jBw(1) : jMh(1));
    my = %div(jBh(1) : jMv(1));
  endif;
  for y = 0 to my - 1;
    for x = 0 to mx - 1;
      if cada > 0 and van = cada;
        // reinicio: se busca el marcador
        van = 0;
        jNb = 0;
        jRell = 0;
        jDep = 0;
        jEob = 0;
        jMal = *off;
        q = jPos;
        dow q < jN - 1 and not (jByte(q) = 255 and jByte(q + 1) >= 208 and jByte(q + 1) <= 215);
          if jByte(q) = 255 and jByte(q + 1) <> 0 and jByte(q + 1) <> 255;
            return;                     // otro marcador: se acabo el barrido
          endif;
          q += 1;
        enddo;
        jPos = q + 2;
        for i = 1 to 4;
          jPred(i) = 0;
        endfor;
      endif;
      van += 1;
      if jMal;                          // con un codigo malo se sigue, como todos: lo de detras suele salir, con otro color
        jMal = jNb <= jRell;
      endif;
      if jMal and cada = 0;
        return;
      endif;
      if not jMal;
        if nc = 1;
          jBloque(c : jCoef(c) + (y * jBw(c) + x) * 128 : ss : se : ah : al : prog);
        else;
          for i = 1 to nc;
            c = cs(i);
            for v = 0 to jMv(c) - 1;
              for h = 0 to jMh(c) - 1;
                jBloque(c : jCoef(c) + ((y * jMv(c) + v) * jBw(c) + x * jMh(c) + h) * 128
                        : ss : se : ah : al : prog);
              endfor;
            endfor;
          endfor;
        endif;
      endif;
    endfor;
    if jPos >= jN and jNb <= 0;
      return;
    endif;
  endfor;
end-proc;

dcl-proc jPrepara;
  dcl-s i int(10);
  dcl-s x int(10) inz(0);
  dcl-s y int(10) inz(0);
  for i = 1 to 64;                      // recorrido en zigzag
    jZig(i) = y * 8 + x + 1;
    if %rem(x + y : 2) = 0;
      if x = 7;
        y += 1;
      elseif y = 0;
        x += 1;
      else;
        x += 1;
        y -= 1;
      endif;
    elseif y = 7;
      x += 1;
    elseif x = 0;
      y += 1;
    else;
      x -= 1;
      y += 1;
    endif;
  endfor;
end-proc;

// Lo que deja el ultimo JPEG leido, para la imagen que lo usa
dcl-s fJpeg   ind;

dcl-c JMAXBAR 1000;           // barridos de un JPEG: los de verdad no pasan de cien, y cada uno recorre la imagen entera

dcl-proc fJpg;
  dcl-pi *n;
    e     pointer value;
    n     int(20) value;
    parms int(20) value;
  end-pi;
  dcl-s o     int(20) inz(0);
  dcl-s m     int(10);
  dcl-s l     int(20);
  dcl-s c     int(10);
  dcl-s i     int(20);
  dcl-s q     int(20);
  dcl-s x     int(20);
  dcl-s cada  int(20) inz(0);
  dcl-s prog  ind inz(*off);
  dcl-s hay   ind inz(*off);
  dcl-s barr  int(10) inz(0);
  dcl-s transf int(10);
  fSal = *null;
  jP = e;
  jN = n;
  jMal = *off;
  jAdobe = -1;
  jNc = 0;
  for i = 1 to 256;
    jQ(i) = 1;
  endfor;
  jPrepara();
  jHecho = *off;
  jSerie = *off;
  dow o < jN - 1;
    if jByte(o) <> 255 or jByte(o + 1) = 0 or jByte(o + 1) = 255;
      o += 1;
      iter;
    endif;
    m = jByte(o + 1);
    o += 2;
    if m = 217;                         // EOI
      leave;
    elseif m = 216 or (m >= 208 and m <= 215) or m = 1;
      iter;
    endif;
    if jHecho and (m = 218 or m = 219);  // otro barrido, u otras tablas para los de antes: con coeficientes
      jHecho = *off;
      jSerie = *on;
      hay = *off;
      jNc = 0;
      jAdobe = -1;
      cada = 0;
      for i = 1 to 256;
        jQ(i) = 1;
      endfor;
      for i = 1 to 8;
        jTab(i) = *null;
      endfor;
      o = 0;
      iter;
    endif;
    l = jByte(o) * 256 + jByte(o + 1);
    if m = 219;                         // DQT
      q = o + 2;
      dow q < o + l and q < jN;
        c = %bitand(jByte(q) : 3) * 64;
        x = %shr(jByte(q) : 4);
        q += 1;
        for i = 1 to 64;
          if x = 0;
            jQ(c + jZig(i)) = jByte(q);
            q += 1;
          else;
            jQ(c + jZig(i)) = jByte(q) * 256 + jByte(q + 1);
            q += 2;
          endif;
        endfor;
      enddo;
    elseif m = 196;
      jHuffman(o + 2 : o + l);
    elseif m = 192 or m = 193 or m = 194;
      if hay;
        leave;
      endif;
      prog = m = 194;
      hay = jMarco(o + 2);
      if not hay;
        leave;
      endif;
    elseif m = 195 or (m >= 197 and m <= 207 and m <> 200 and m <> 204);
      falla('~JPEG sin perdida o aritmetico: no soportado');
      leave;
    elseif m = 221;
      cada = jByte(o + 2) * 256 + jByte(o + 3);
    elseif m = 238 and l >= 14;
      if jByte(o + 2) = 65 and jByte(o + 3) = 100 and jByte(o + 4) = 111;    // Adobe
        jAdobe = jByte(o + 13);
      endif;
    elseif m = 218;
      if not hay or barr >= JMAXBAR;     // con los que hay se queda
        leave;
      endif;
      barr += 1;
      jPos = o + %max(l : 2);          // un barrido roto puede volver sin moverlo
      jBarrido(o + 2 : l - 2 : cada : prog);
      jMal = *off;
      o = %max(jPos : o + 2);
      iter;
    endif;
    o += %max(l : 2);
  enddo;
  if hay;
    for c = 1 to jNc;
      if not jHecho;
        jTransforma(c);
      endif;
    endfor;
    if not jMal;
      fEmpieza(jW * jH * jNc);
    endif;
  endif;
  if fSal <> *null;
    transf = 0;
    if jNc = 3;
      transf = 1;
      if jId(1) = 82 and jId(2) = 71 and jId(3) = 66 and jAdobe < 0;         // «RGB»
        transf = 0;
      endif;
    endif;
    transf = entero(dato(parms : '/ColorTransform') : transf);
    if jAdobe >= 0;
      transf = jAdobe;
    endif;
    if not jJunta(transf <> 0);
      falla('~no hay memoria para un JPEG');
    endif;
  endif;
  if fSal <> *null;
    fTam = jW * jH * jNc;
    fJpeg = *on;
  endif;
  for c = 1 to 4;
    libera(jCoef(c));
    jCoef(c) = *null;
  endfor;
  jpAcaba();
  for c = 1 to 8;
    jTab(c) = *null;
  endfor;
end-proc;
