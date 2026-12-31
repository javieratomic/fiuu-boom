**FREE
// Fiuu-Boom: CMaps predefinidos (los datos, en cmaps.rpgle) y fuentes que no vienen en el PDF: las Type0, las de
// simbolos y las familias corrientes que trae el sistema. Un CID se pasa a Unicode dandole la vuelta al CMap UTF-16
// de su coleccion, y el Unicode, a glifo con el cmap de la fuente del sistema.

dcl-c CO_GB1    1;
dcl-c CO_CNS1   2;
dcl-c CO_JAPAN1 3;
dcl-c CO_KOREA1 4;

dcl-s cmBlob  pointer dim(4);         // los CMaps de cada coleccion, ya descomprimidos
dcl-s cmTam   int(20) dim(4);
dcl-s cmPos   int(20);                // por donde va cmNum
dcl-s cmCual  pointer;
dcl-s cuTab   pointer dim(4);         // uns(10) dim(65536): Unicode de cada CID

dcl-s foUni   pointer dim(MAXFU);     // Unicode de cada CID, si la fuente es del sistema
dcl-s foUniT  ind dim(MAXFU);         // con las anchuras del PDF, estirando las letras
dcl-s foEnt   pointer dim(MAXFU);     // OpenType con CFF del sistema: el fichero entero y su cmap
dcl-s foEntN  int(20) dim(MAXFU);
dcl-s foCm    int(20) dim(MAXFU);
dcl-s foHm    int(20) dim(MAXFU);     // y donde estan sus anchuras, cuantas son, y las unidades
dcl-s foHmN   int(10) dim(MAXFU);
dcl-s foHmU   int(10) dim(MAXFU);
dcl-s foRe    int(10) dim(MAXFU);     // sus letras que falten, de otra (deReserva): 1 si, + 2 con serifa, + 4 negrita; 0 no
dcl-s foReU   pointer dim(MAXFU);     // uns(10) dim(256): en una simple, las que le faltan, por su codigo; o *null
dcl-s foReC   int(10) dim(MAXFU);     // de que coleccion toma las chinas, mas dos; 0, sin mirar
dcl-s reFu    int(10) dim(648);       // las de reserva ya cargadas; 0, sin probar, y -1, no la hay
dcl-s foTab   pointer dim(MAXFU);     // uns(5): CID de cada codigo de 2 bytes, y detras los de 1
dcl-s foEsp   int(10) dim(MAXFU);     // cuantos espacios de codigos tiene el CMap
dcl-s foEspL  int(10) dim(MAXFU);     // y cuantos de tres o cuatro bytes
dcl-s foNot   ind dim(MAXFU);         // tiene notdefrange
dcl-s foLar   pointer dim(16384);     // dos por fuente: sus tramos de espacio y de cid de tres y cuatro bytes, en orden (cmLargos)
dcl-s foLarN  int(10) dim(16384);     // y cuantos son; -1, no se han apuntado
dcl-s foEnc   int(20) dim(MAXFU);     // donde esta su /Encoding, mas uno, si ya se leyo; 0 = no

// ------------------------------------------------------------------ CMaps predefinidos

dcl-proc cmNum;                       // numero de 7 bits por byte, los bajos primero
  dcl-pi *n int(20);
  end-pi;
  dcl-s b uns(3) dim(1) based(cmCual);
  dcl-s v int(20) inz(0);
  dcl-s k int(10) inz(0);
  dow b(cmPos + 1) >= 128;
    v += %shl(aEnt64(%bitand(b(cmPos + 1) : 127)) : k);
    k += 7;
    cmPos += 1;
  enddo;
  v += %shl(aEnt64(b(cmPos + 1)) : k);
  cmPos += 1;
  return v;
end-proc;

dcl-proc cmAbre;                      // deja listos los de una coleccion
  dcl-pi *n ind;
    col int(10) value;
  end-pi;
  dcl-s p pointer;
  dcl-s c uns(3) dim(1) based(p);
  dcl-s n int(20);
  dcl-s i int(20);
  if cmBlob(col) = *null;
    n = largoC(cmDatos(col));
    p = reserva(n + 1);
    if p = *null;
      return *off;
    endif;
    copia(p : cmDatos(col) : n);
    for i = 1 to n;
      if c(i) >= 118 and c(i) <= 120;     // v w x: los tres que no caben en un literal
        c(i) = %si(c(i) = 118 : 34 : %si(c(i) = 119 : 39 : 92));
      endif;
    endfor;
    fAscii85(p : n);
    libera(p);
    p = fSal;
    if p = *null;
      return *off;
    endif;
    cmBlob(col) = descomprime(p : fTam : cmTam(col));
    libera(p);
  endif;
  return cmBlob(col) <> *null;
end-proc;

// Anade a la fuente activa los tramos del CMap i (desde 1) de una coleccion, y antes los del CMap en que se basa
dcl-proc cmCarga;
  dcl-pi *n;
    col int(10) value;
    i   int(10) value;
  end-pi;
  dcl-s b    uns(3) dim(1) based(cmCual);
  dcl-s k    int(10);
  dcl-s n    int(20);
  dcl-s j    int(20);
  dcl-s q    int(10);
  dcl-s ini  int(20);
  dcl-s l1   int(20);
  dcl-s l2   int(20);
  dcl-s l3   int(20);
  dcl-s a    int(20);
  dcl-s z    int(20);
  dcl-s d    int(20);
  cmCual = cmBlob(col);
  cmPos = 0;
  for k = 2 to i;
    n = cmNum();
    cmPos += n;
  endfor;
  cmNum();
  foVert(fA) = foVert(fA) or b(cmPos + 1) = 1;
  k = b(cmPos + 2);
  if k > 0 and k < i;
    ini = cmPos;
    cmCarga(col : k);
    cmPos = ini;
  endif;
  cmPos += 2;
  n = cmNum();
  for j = 1 to n;
    l1 = cmNum();
    a = cmNum();
    z = cmNum();
    tramo5(1 : l1 : a : z : 0);
  endfor;
  for q = 0 to 2;                     // codigos de 1, 2 y 4 bytes: primero todos los comienzos, luego los largos y los CID
    n = cmNum();
    l1 = cmPos;
    for j = 1 to n;
      cmNum();
    endfor;
    l2 = cmPos;
    for j = 1 to n;
      cmNum();
    endfor;
    l3 = cmPos;
    z = 0;
    d = 0;
    for j = 1 to n;
      cmPos = l1;
      a = z + cmNum();
      l1 = cmPos;
      cmPos = l2;
      z = a + cmNum();
      l2 = cmPos;
      cmPos = l3;
      ini = cmNum();
      l3 = cmPos;
      if %bitand(ini : 1) = 1;
        d -= %shr(ini : 1) + 1;
      else;
        d += %shr(ini : 1);
      endif;
      tramo5(2 : %shl(1 : q) : a : z : d);
      d += z - a;
    endfor;
    cmPos = l3;
  endfor;
end-proc;

// Que numero hace un nombre en la lista de una coleccion; 0 = no esta
dcl-proc cmNumero;
  dcl-pi *n int(10);
    col int(10) value;
    pB  pointer value;                // el nombre, en [ini, fin)
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s p pointer;
  dcl-s c uns(3) dim(1) based(p);
  dcl-s b uns(3) dim(1) based(pB);
  dcl-s i int(20) inz(0);
  dcl-s j int(20);
  dcl-s k int(10) inz(1);
  p = cmNombres(col);
  dow c(i + 1) <> 0;
    j = 0;
    dow ini + j < fin and c(i + j + 1) = b(ini + j + 1);
      j += 1;
    enddo;
    if ini + j = fin and (c(i + j + 1) = 32 or c(i + j + 1) = 0);
      return k;
    endif;
    dow c(i + 1) <> 0 and c(i + 1) <> 32;
      i += 1;
    enddo;
    if c(i + 1) = 32;
      i += 1;
    endif;
    k += 1;
  enddo;
  return 0;
end-proc;

dcl-proc cmPredefinido;               // carga en la fuente activa el que se llama asi
  dcl-pi *n ind;
    en int(20) value;
  end-pi;
  dcl-s q   int(20);
  dcl-s ini int(20);
  dcl-s fin int(20);
  dcl-s col int(10);
  dcl-s i   int(10);
  if en < 0;
    return *off;
  endif;
  q = en;
  if pieza(pPdf : nPdf : q) <> T_NOMBRE;
    return *off;
  endif;
  ini = tkIni + 1;
  fin = tkFin;
  for col = 1 to 4;
    i = cmNumero(col : pPdf : ini : fin);
    if i > 0;
      if not cmAbre(col);
        return *off;
      endif;
      cmCarga(col : i);
      return *on;
    endif;
  endfor;
  return *off;
end-proc;

// Los tramos de ese tipo de tres y cuatro bytes, aparte y en orden, para buscarlos por mitades (tramoLargo): del mismo largo, por
// donde empiezan. Si alguno se pisa con otro manda el ultimo escrito, y se quedan sin apuntar
dcl-proc cmLargos;
  dcl-pi *n;
    tipo int(10) value;
  end-pi;
  dcl-s p  pointer;
  dcl-s r  int(20) dim(1) based(p);
  dcl-s pL pointer;
  dcl-s l  int(20) dim(1) based(pL);
  dcl-s t  int(20) dim(5);
  dcl-s i  int(20);
  dcl-s j  int(20);
  dcl-s h  int(20) inz(1);
  dcl-s n  int(20) inz(0);
  dcl-s k  int(10);
  p = foCmap(fA);
  k = (fA - 1) * 2 + tipo;
  foLarN(k) = -1;
  for i = 0 to foCmapN(fA) - 1;
    n += %si(r(i * 5 + 1) = tipo and r(i * 5 + 2) > 2 : 1 : 0);
  endfor;
  if n = 0;
    foLarN(k) = 0;
    return;
  endif;
  pL = reserva(n * 40);
  if pL = *null;
    return;
  endif;
  j = 0;
  for i = 0 to foCmapN(fA) - 1;
    if r(i * 5 + 1) = tipo and r(i * 5 + 2) > 2;
      copia(pL + j * 40 : p + i * 40 : 40);
      l(j * 5 + 1) = r(i * 5 + 2) * 4294967296 + r(i * 5 + 3);     // delante, el largo y el principio: por eso se ordena
      j += 1;
    endif;
  endfor;
  dow h < n / 9;
    h = h * 3 + 1;
  enddo;
  dow h > 0;                             // Shell
    for i = h to n - 1;
      if l(i * 5 + 1) < l((i - h) * 5 + 1);
        copia(%addr(t) : pL + i * 40 : 40);
        j = i;
        dow j >= h and l(%max(j - h : 0) * 5 + 1) > t(1);
          copia(pL + j * 40 : pL + (j - h) * 40 : 40);
          j -= h;
        enddo;
        copia(pL + j * 40 : %addr(t) : 40);
      endif;
    endfor;
    h = %div(h : 3);
  enddo;
  for i = 0 to n - 1;
    if l(i * 5 + 4) < l(i * 5 + 3) or i > 0 and l(%max(i - 1 : 0) * 5 + 2) = l(i * 5 + 2) and l(%max(i - 1 : 0) * 5 + 4) >= l(i * 5 + 3);
      libera(pL);
      return;
    endif;
  endfor;
  foLar(k) = pL;
  foLarN(k) = %int(n);
end-proc;

// Con muchos tramos, el CID de cada codigo de 1 y 2 bytes se apunta en una tabla
dcl-proc cmTabla;
  dcl-s p  pointer;
  dcl-s r  int(20) dim(1) based(p);
  dcl-s pT pointer;
  dcl-s t  uns(5) dim(65792) based(pT);
  dcl-s i  int(20);
  dcl-s k  int(10);
  dcl-s c  int(20);
  dcl-s o  int(20);
  dcl-s z  int(20);
  dcl-s pS pointer;
  dcl-s sig int(10) dim(65793) based(pS);  // el siguiente sitio que quizas este libre; el mismo, si lo esta
  dcl-s pV pointer;
  dcl-s va ind dim(65792) based(pV);
  if foCmapN(fA) < 32;
    return;
  endif;
  cmLargos(1);
  cmLargos(2);
  pT = reservaCeros(65792 : 3);
  if pT = *null;
    return;
  endif;
  pV = pT + 131584;                    // y si el codigo cae en algun espacio de los de uno o dos bytes
  pS = reserva(65793 * 4);
  if pS = *null;
    libera(pT);
    return;
  endif;
  for i = 1 to 65793;
    sig(i) = i;
  endfor;
  p = foCmap(fA);
  for i = 0 to foCmapN(fA) - 1;
    if r(i * 5 + 1) = 1 and r(i * 5 + 2) = 1;
      for c = %bitand(r(i * 5 + 3) : 255) to %bitand(r(i * 5 + 4) : 255);
        va(65536 + c + 1) = *on;
      endfor;
    elseif r(i * 5 + 1) = 1 and r(i * 5 + 2) = 2;
      o = %bitand(r(i * 5 + 3) : 255);
      z = %bitand(r(i * 5 + 4) : 255) - o + 1;
      if z > 0;
        for c = %bitand(%shr(r(i * 5 + 3) : 8) : 255) to %bitand(%shr(r(i * 5 + 4) : 8) : 255);
          llena(pV + c * 256 + o : 1 : z);
        endfor;
      endif;
    endif;
  endfor;
  for k = 2 to %si(foNot(fA) : 3 : 2);
  for i = foCmapN(fA) - 1 downto 0;    // manda el ultimo: de atras adelante, cada codigo se escribe una vez
    if r(i * 5 + 1) = k and r(i * 5 + 2) <= 2 and r(i * 5 + 3) >= 0;
      o = 1 + %si(r(i * 5 + 2) = 1 : 65536 : 0);
      c = o + r(i * 5 + 3);
      z = o + %min(r(i * 5 + 4) : %si(o = 1 : 65535 : 255));
      dow c <= z;
        if sig(c) = c;
          t(c) = %bitand(r(i * 5 + 5) + %si(k = 2 : c - o - r(i * 5 + 3) : 0) : 65535);
          sig(c) = c + 1;
          c += 1;
        else;
          sig(c) = sig(sig(c));        // se acorta el camino para la proxima
          c = sig(c);
        endif;
      enddo;
    endif;
  endfor;
  endfor;
  libera(pS);
  foTab(fA) = pT;
end-proc;

// ------------------------------------------------------------------ de CID a Unicode

dcl-proc cuPon;                       // los tramos del CMap UTF-16 cargado, al reves
  dcl-pi *n;
    pU    pointer value;
    raros ind value;                  // solo los que comparten CID con otro mas corriente, que van despues
  end-pi;
  dcl-s u  uns(10) dim(65536) based(pU);
  dcl-s p  pointer;
  dcl-s r  int(20) dim(1) based(p);
  dcl-s i  int(20);
  dcl-s c  int(20);
  dcl-s v  int(20);
  dcl-s d  int(20);
  p = foCmap(fA);
  for i = 0 to foCmapN(fA) - 1;
    if r(i * 5 + 1) = 2 and r(i * 5 + 2) >= 2;
      for c = r(i * 5 + 3) to r(i * 5 + 4);
        d = r(i * 5 + 5) + c - r(i * 5 + 3);
        v = c;
        if r(i * 5 + 2) = 4;
          v = 65536 + %shl(%bitand(%shr(c : 16) : 1023) : 10) + %bitand(c : 1023);
        endif;
        if d > 0 and d < 65536;
          if u(d + 1) = 0 and raros = ((v >= 11904 and v <= 12255) or (v >= 63744 and v <= 64255) or v = 160 or v = 173
                                      or v = 699 or v = 700);     // las comillas que son letras
            u(d + 1) = v;
          endif;
        endif;
      endfor;
    endif;
  endfor;
end-proc;

dcl-proc cuCarga;                     // el CMap de ese nombre, en lugar del que tenga la fuente activa
  dcl-pi *n;
    col int(10) value;
    nom pointer value options(*string);
  end-pi;
  libera(foCmap(fA));
  apCm = *null;
  foCmap(fA) = *null;
  foCmapN(fA) = 0;
  cmCarga(col : cmNumero(col : nom : 0 : largoC(nom)));
end-proc;

dcl-proc cuUnicode;                   // tabla de una coleccion; *null si no hay memoria
  dcl-pi *n pointer;
    col int(10) value;
  end-pi;
  dcl-s pU   pointer;
  dcl-s u    uns(10) dim(65536) based(pU);
  dcl-s aP   pointer;
  dcl-s aN   int(10);
  dcl-s aV   ind;
  dcl-s aE   int(10);
  dcl-s aL   int(10);
  dcl-s p    pointer;
  dcl-s r    int(20) dim(1) based(p);
  dcl-s i    int(20);
  dcl-s c    int(20);
  dcl-s d    int(20);
  if cuTab(col) <> *null;
    return cuTab(col);
  endif;
  pU = reservaCeros(65536 : 4);
  if pU = *null or not cmAbre(col);
    return *null;
  endif;
  aP = foCmap(fA);
  aN = foCmapN(fA);
  aV = foVert(fA);
  aE = foEsp(fA);
  aL = foEspL(fA);
  foCmap(fA) = *null;
  if col = CO_GB1;
    cuCarga(col : 'UniGB-UTF16-V');
  elseif col = CO_CNS1;
    cuCarga(col : 'UniCNS-UTF16-V');
  elseif col = CO_JAPAN1;
    cuCarga(col : 'UniJIS-UTF16-V');
  else;
    cuCarga(col : 'UniKS-UTF16-V');
  endif;
  cuPon(pU : *off);
  cuPon(pU : *on);
  if col = CO_JAPAN1;                  // las comillas anchas y alguna mas solo salen en el de dos bytes
    cuCarga(col : 'UniJIS-UCS2-H');
    cuPon(pU : *off);
    cuPon(pU : *on);
  endif;
  // las letras latinas estrechas no salen en UTF-16: son las de un byte de las codificaciones de siempre
  if col = CO_GB1;
    cuCarga(col : 'GBK-EUC-H');
  elseif col = CO_CNS1;
    cuCarga(col : 'ETen-B5-H');
  elseif col = CO_JAPAN1;
    cuCarga(col : '90ms-RKSJ-H');
  else;
    cuCarga(col : 'KSCms-UHC-HW-H');
  endif;
  p = foCmap(fA);
  for i = 0 to foCmapN(fA) - 1;
    if r(i * 5 + 1) = 2 and r(i * 5 + 2) = 1;
      for c = r(i * 5 + 3) to %min(r(i * 5 + 4) : 126);
        d = r(i * 5 + 5) + c - r(i * 5 + 3);
        if c >= 32 and d > 0 and d < 65536;
          if u(d + 1) = 0;
            u(d + 1) = %si(c = 92 and col = CO_JAPAN1 : 165 : c);
          endif;
        endif;
      endfor;
    endif;
  endfor;
  libera(foCmap(fA));
  apCm = *null;
  foCmap(fA) = aP;
  foCmapN(fA) = aN;
  foVert(fA) = aV;
  foEsp(fA) = aE;
  foEspL(fA) = aL;
  cuTab(col) = pU;
  return pU;
end-proc;

// Tabla de un /ToUnicode: el primer caracter de cada codigo
dcl-proc cuDelPdf;
  dcl-pi *n pointer;
    tu int(20) value;
  end-pi;
  dcl-s pU   pointer;
  dcl-s u    uns(10) dim(65536) based(pU);
  dcl-s p    pointer;
  dcl-s tam  int(20);
  dcl-s q    int(20) inz(0);
  dcl-s t    int(10);
  dcl-s modo int(10) inz(0);          // 1 bfrange, 2 bfchar
  dcl-s a    int(20);
  dcl-s z    int(20);
  dcl-s n    int(20);
  dcl-s c    int(20);
  dcl-s v    int(20);
  dcl-s hay  ind inz(*off);
  dcl-s puestos int(20) inz(0);
  if not esNombre(tu : '/Identity-H') and dato(tu : '/Length') < 0;
    return *null;
  endif;
  pU = reservaCeros(65536 : 4);
  if pU = *null;
    return *null;
  endif;
  if esNombre(tu : '/Identity-H');    // los codigos ya son Unicode
    for c = 1 to 65535;
      u(c + 1) = c;
    endfor;
    return pU;
  endif;
  p = leeStream(tu : tam);
  if p = *null;
    pError = *null;                   // sin el se dibuja igual
    libera(pU);
    return *null;
  endif;
  dow *on;
    t = pieza(p : tam : q);
    if t = T_FIN;
      leave;
    elseif t = T_PALABRA;
      modo = 0;
      if esTexto(p : tkIni : tkFin : 'beginbfrange');
        modo = 1;
      elseif esTexto(p : tkIni : tkFin : 'beginbfchar');
        modo = 2;
      endif;
    elseif t = T_CADENA and modo > 0;
      hay = *on;
      a = codigoHex(p : n);
      z = a;
      if modo = 1;
        if pieza(p : tam : q) <> T_CADENA;
          leave;
        endif;
        z = codigoHex(p : n);
      endif;
      t = pieza(p : tam : q);
      if t = T_CADENA;
        v = cuPrimero(p);
        for c = %max(a : 0) to %min(z : 65535);
          u(c + 1) = v + c - a;
        endfor;
        puestos += %max(%min(z : 65535) - %max(a : 0) : 0);
        if puestos > 20000000;        // la tabla entera cientos de veces: no es de verdad
          leave;
        endif;
      elseif t = T_ABREL;
        c = a;
        dow pieza(p : tam : q) = T_CADENA;
          if c >= 0 and c <= %min(z : 65535);
            u(c + 1) = cuPrimero(p);
          endif;
          c += 1;
        enddo;
      endif;
    endif;
  enddo;
  libera(p);
  if not hay;                         // no dice nada
    libera(pU);
    return *null;
  endif;
  return pU;
end-proc;

dcl-proc cuDeSiempre;                 // los 98 primeros glifos de casi cualquier TrueType: el ASCII desde el 3
  dcl-pi *n pointer;
  end-pi;
  dcl-s pU pointer;
  dcl-s u  uns(10) dim(65536) based(pU);
  dcl-s c  int(20);
  pU = reservaCeros(65536 : 4);
  if pU <> *null;
    for c = 3 to 97;
      u(c + 1) = c + 29;
    endfor;
  endif;
  return pU;
end-proc;

dcl-proc cuPrimero;                   // primer caracter UTF-16 de la ultima cadena <...>
  dcl-pi *n int(20);
    pBuf pointer value;
  end-pi;
  dcl-s nb int(20);
  dcl-s v  int(20);
  v = codigoHex(pBuf : nb);
  if nb >= 4;
    if %shr(v : 26) = 54;
      return 65536 + %shl(%bitand(%shr(v : 16) : 1023) : 10) + %bitand(v : 1023);
    endif;
    return %shr(v : 8 * (nb - 2));
  endif;
  return v;
end-proc;

// ------------------------------------------------------------------ fuentes del sistema

// Los ficheros de fuente del sistema ya leidos: dos fuentes del PDF que acaban en la misma no lo leen dos veces
dcl-c MAXFUFICH 16;
dcl-s ffRuta int(20) dim(MAXFUFICH);  // resumen de la ruta
dcl-s ffDat  pointer dim(MAXFUFICH);
dcl-s ffTam  int(20) dim(MAXFUFICH);
dcl-s nFf    int(10);

dcl-proc fuSistema;                   // carga ese fichero en la fuente activa
  dcl-pi *n ind;
    ruta pointer value;
  end-pi;
  dcl-s i   int(10);
  dcl-s p   pointer;
  dcl-s tam int(20);
  dcl-s cap int(20);
  if ruta = *null;
    return *off;
  endif;
  p = *null;
  for i = 1 to nFf;
    if ffRuta(i) = resumenC(ruta);
      p = ffDat(i);
      tam = ffTam(i);
    endif;
  endfor;
  if p = *null;
    p = mapaAbre(ruta : tam : cap);
    if p = *null;
      p = leeFichero(ruta : tam);
    endif;
    if p = *null;
      return *off;
    endif;
    if nFf < MAXFUFICH;
      nFf += 1;
      ffRuta(nFf) = resumenC(ruta);
      ffDat(nFf) = p;
      ffTam(nFf) = tam;
    endif;
  endif;
  foGorda(fA) = *off;
  for i = 1 to 16;                    // nada de la incrustada, si la habia y no valia
    ponFt(i : 0);
  endfor;
  for i = 1 to 6;
    foMat((fA - 1) * 6 + i) = 0;
  endfor;
  foDat(fA) = p;
  foTam(fA) = tam;
  foTipo(fA) = FU_TT;
  elige(fA);
  if not ttAbre();
    return *off;
  endif;
  if foTipo(fA) = FU_CFF;
    foEnt(fA) = p;
    foEntN(fA) = tam;
    foCm(fA) = ttCmUni;
    sisAnchuras();
  endif;
  return *on;
end-proc;

dcl-proc sisAnchuras;                 // las de una OpenType con CFF, que solo tiene a mano su CFF
  dcl-s aP  pointer;
  dcl-s aN  int(20);
  dcl-s dir int(20);
  dcl-s l   int(20);
  dcl-s h   int(20);
  dcl-s c   int(20);
  aP = pFt;
  aN = nFt;
  pFt = foEnt(fA);
  nFt = foEntN(fA);
  foHm(fA) = 0;
  dir = ttCara();
  h = ttTabla(dir : clave('hhea') : l);
  c = ttTabla(dir : clave('head') : l);
  if h > 0 and c > 0;
    foHmN(fA) = %int(fw(h + 34));
    foHmU(fA) = %int(fw(c + 18));
    if foHmN(fA) > 0 and foHmU(fA) > 0;
      foHm(fA) = ttTabla(dir : clave('hmtx') : l);
    endif;
  endif;
  pFt = aP;
  nFt = aN;
end-proc;

dcl-proc sisAncho;                    // avance, en em, de un glifo de una fuente del sistema; 0, no se sabe
  dcl-pi *n float(8);
    gid int(10) value;
  end-pi;
  dcl-s aP pointer;
  dcl-s aN int(20);
  dcl-s w  float(8);
  if foTipo(fA) = FU_TT;
    return ttAncho(gid);
  elseif foTipo(fA) <> FU_CFF or foEnt(fA) = *null or foHm(fA) <= 0;
    return 0;
  endif;
  aP = pFt;
  aN = nFt;
  pFt = foEnt(fA);
  nFt = foEntN(fA);
  w = fw(foHm(fA) + 4 * %min(gid : foHmN(fA) - 1)) / (foHmU(fA) * 1.0);
  pFt = aP;
  nFt = aN;
  return w;
end-proc;

dcl-proc gidUnicode;                  // glifo de un Unicode en la fuente del sistema activa, o 0
  dcl-pi *n int(10);
    u int(20) value;
  end-pi;
  dcl-s aP  pointer;
  dcl-s aN  int(20);
  dcl-s gid int(10);
  if u <= 0;
    return 0;
  endif;
  if foTipo(fA) = FU_CFF;
    aP = pFt;
    aN = nFt;
    pFt = foEnt(fA);
    nFt = foEntN(fA);
    gid = ttCmap(foCm(fA) : u);
    pFt = aP;
    nFt = aN;
    return gid;
  endif;
  gid = ttCmap(ft(X_C31) : u);
  if gid = 0;
    gid = ttCmap(ft(X_COT) : u);
  endif;
  return gid;
end-proc;

// La misma, con el peso que se pide; si el sistema no tiene la negrita, se engorda
dcl-proc fuConPeso;
  dcl-pi *n ind;
    ruta  pointer value;
    negra ind value;
  end-pi;
  dcl-s hay ind;
  if ruta = *null;
    return *off;
  endif;
  ttPeso = %si(negra : 700 : 400);
  hay = fuSistema(ruta);
  ttPeso = 0;
  foGorda(fA) = hay and negra and ttPesoYa < 500;
  return hay;
end-proc;

// Una china, japonesa o coreana: la de esa coleccion o, si el sistema no la tiene, la de otra, que comparten casi todo
dcl-proc fuCjk;
  dcl-pi *n ind;
    col   int(10) value;
    serif ind value;
    negra ind value;
  end-pi;
  dcl-s i int(10);
  dcl-s j int(10);
  for j = 0 to 4;
    for i = 1 to 8;
      if fuConPeso(rutaCjk(%si(j = 0 : col : j) : serif : negra : i) : negra);
        return *on;
      endif;
    endfor;
  endfor;
  return *off;
end-proc;

// Escritura de una letra, por los bloques de Unicode: las de rutaEscritura, desde ES_HANGUL las que van por fuCjk, y 0 otra
dcl-c ES_HANGUL 24;
dcl-c ES_KANA   25;
dcl-c ES_HAN    26;
dcl-proc escritura;
  dcl-pi *n int(10);
    u int(20) value;
  end-pi;
  if u < 1328;                         // latinas, griegas y cirilicas: las tiene cualquiera
    return 0;
  elseif u < 1424;
    return 16;                         // armenio
  elseif u < 1536 or u >= 64285 and u < 64336;
    return 22;                         // hebreo
  elseif u < 1792 or u >= 1872 and u < 1920 or u >= 2208 and u < 2304 or u >= 64336 and u < 65024 or u >= 65136 and u < 65279;
    return 23;                         // arabe
  elseif u < 2304;
    return 0;
  elseif u < 3584;                     // las diez de la India y Ceilan, de 128 en 128
    return %int(%div(u - 2304 : 128)) + 1;
  elseif u < 3712;
    return 11;                         // tailandes
  elseif u < 3840;
    return 12;                         // lao
  elseif u < 4096;
    return 13;                         // tibetano
  elseif u < 4256 or u >= 43616 and u < 43648;
    return 14;                         // birmano
  elseif u < 4352 or u >= 7312 and u < 7360 or u >= 11520 and u < 11568;
    return 15;                         // georgiano
  elseif u < 4608 or u >= 12592 and u < 12688 or u >= 44032 and u < 55216;
    return ES_HANGUL;
  elseif u < 5024 or u >= 11648 and u < 11744;
    return 17;                         // etiope
  elseif u < 5120;
    return 19;                         // cheroqui
  elseif u < 5760;
    return 20;                         // silabas de Canada
  elseif u >= 6016 and u < 6144 or u >= 6624 and u < 6656;
    return 18;                         // jemer
  elseif u >= 6144 and u < 6320;
    return 21;                         // mongol
  elseif u >= 43232 and u < 43264 or u >= 7376 and u < 7424;
    return 1;                          // mas devanagari
  elseif u >= 12352 and u < 12544;
    return ES_KANA;
  elseif u >= 65382 and u < 65440;
    return ES_KANA;
  elseif u >= 11904 and u < 12352 or u >= 12688 and u < 40960 or u >= 65072 and u < 65104 or u >= 65280 and u < 65520 or
         u >= 63744 and u < 64256 or u >= 131072 and u < 205744;
    return ES_HAN;
  endif;
  return 0;
end-proc;

// De que coleccion son las letras chinas de la fuente f: con kana, japonesa; con hangul, coreana. -1, no tiene de ninguna
dcl-proc coleccionDe;
  dcl-pi *n int(10);
    f int(10) value;
  end-pi;
  dcl-s pU pointer;
  dcl-s u  uns(10) dim(65536) based(pU);
  dcl-s i  int(20);
  dcl-s k  int(10);
  dcl-s han int(20) inz(0);
  dcl-s cor int(20) inz(0);
  if foReC(f) = 0;
    pU = %si(foCid(f) : foUni(f) : foReU(f));
    for i = 1 to %si(foCid(f) : 65536 : 256);
      if u(i) >= 4352;
        k = escritura(u(i));
        if k = ES_KANA;
          leave;
        endif;
        cor += %si(k = ES_HANGUL : 1 : 0);
        han += %si(k = ES_HAN : 1 : 0);
      endif;
    endfor;
    foReC(f) = 2 + %si(k = ES_KANA : CO_JAPAN1 : %si(cor > han : CO_KOREA1 : %si(han > 0 : CO_GB1 : -1)));
  endif;
  return foReC(f) - 2;
end-proc;

// La letra u, que la fuente f no tiene, en otra del sistema que si: queda activa, y devuelve el glifo; 0, ninguna, y sigue la que
// estaba. Las demas letras no cambian de fuente. Cada una de reserva ocupa un sitio como si fuera del PDF, y es de todas
dcl-proc deReserva;
  dcl-pi *n int(10);
    f int(10) value;
    u int(20) value;
  end-pi;
  dcl-s k     int(10);
  dcl-s col   int(10);
  dcl-s i     int(10);
  dcl-s s     int(10);
  dcl-s gid   int(10);
  dcl-s hay   ind;
  dcl-s serif ind;
  dcl-s negra ind;
  dcl-s antes int(10);
  antes = fA;
  serif = %bitand(foRe(f) : 2) <> 0;
  negra = %bitand(foRe(f) : 4) <> 0;
  k = escritura(u);
  if k = ES_HAN or k = 0 and u >= 8448 and u < 11904;      // un simbolo, solo si es de una fuente china, japonesa o coreana
    col = coleccionDe(f);
    if col < 0;
      return 0;
    endif;
    k = ES_HAN;
  elseif k = ES_KANA;
    col = CO_JAPAN1;
  elseif k = ES_HANGUL;
    col = CO_KOREA1;
  elseif k = 0;
    return 0;
  endif;
  for i = 1 to 6;
    if k >= ES_HANGUL;
      if i > 4;
        leave;
      endif;
      s = 23 + %si(i = 1 : col : %si(i <= col : i - 1 : i));       // la suya y, despues, las otras tres
    else;
      s = k;
    endif;
    s = (s - 1) * 24 + %si(serif and k >= ES_HANGUL : 12 : 0) + %si(negra : 6 : 0) + %si(k >= ES_HANGUL : 1 : i);
    if reFu(s) = 0;
      if nFu >= MAXFU;
        fuFalta();
        leave;
      endif;
      nFu += 1;
      foPos(nFu) = -1;                 // de ningun diccionario
      foDic(nFu) = -1;
      elige(nFu);
      if k >= ES_HANGUL;
        hay = fuCjk(%div(s - 1 : 24) - 22 : serif : negra);
      else;
        hay = fuConPeso(rutaEscritura(k : negra : i) : negra);
      endif;
      reFu(s) = %si(hay : nFu : -1);
    endif;
    if reFu(s) > 0;
      elige(reFu(s));
      gid = gidUnicode(u);
      if gid > 0;
        return gid;
      endif;
    endif;
  endfor;
  elige(antes);
  return 0;
end-proc;

// En una fuente simple, las letras que nombra su /Encoding y la del sistema no tiene
dcl-proc porNombres;
  dcl-pi *n;
    dic  int(20) value;
    pNom pointer value;
  end-pi;
  dcl-s nom pointer dim(256) based(pNom);
  dcl-s pU  pointer;
  dcl-s u   uns(10) dim(256) based(pU);
  dcl-s i   int(10);
  dcl-s c   int(20);
  for i = 1 to 256;
    if nom(i) <> *null;
      c = aUnicode(nom(i));
      if c >= 1328 and gidUnicode(c) = 0;
        if pU = *null;
          pU = reservaCeros(256 : 4);
          if pU = *null;
            return;
          endif;
          foReU(fA) = pU;
          foRe(fA) = 1 + %si(negrita(dic) : 4 : 0);
        endif;
        u(i) = c;
      endif;
    endif;
  endfor;
end-proc;

dcl-proc negrita;                      // el PDF dice que esa fuente lo es
  dcl-pi *n ind;
    dic int(20) value;
  end-pi;
  dcl-s nom int(20);
  nom = dato(dic : '/BaseFont');
  return contiene(nom : 'Bold') or contiene(nom : 'bold') or contiene(nom : 'Black')
         or %bitand(aInt(numero(dato(dato(dic : '/FontDescriptor') : '/Flags') : 0)) : 262144) <> 0;
end-proc;

// Una Type0 sin programa: letras del sistema, por su Unicode. dic es la fuente; des, su CIDFont
dcl-proc cidSistema;
  dcl-pi *n ind;
    dic int(20) value;
    des int(20) value;
  end-pi;
  dcl-s nom  int(20);
  dcl-s p    pointer;
  dcl-s tam  int(20);
  dcl-s col  int(10) inz(0);
  dcl-s marcas int(20);
  dcl-s serif ind;
  dcl-s negra ind;
  nom = dato(des : '/BaseFont');
  if nom < 0;
    nom = dato(dic : '/BaseFont');
  endif;
  p = leeCadena(dato(dato(des : '/CIDSystemInfo') : '/Ordering') : tam);
  if p <> *null;
    if esTexto(p : 0 : tam : 'GB1');
      col = CO_GB1;
    elseif esTexto(p : 0 : tam : 'CNS1');
      col = CO_CNS1;
    elseif esTexto(p : 0 : tam : 'Japan1');
      col = CO_JAPAN1;
    elseif esTexto(p : 0 : tam : 'Korea1');
      col = CO_KOREA1;
    endif;
    libera(p);
  endif;
  marcas = aInt(numero(dato(dato(des : '/FontDescriptor') : '/Flags') : 0));
  serif = contiene(nom : 'Min') or contiene(nom : 'Ryumin') or contiene(nom : 'Song') or contiene(nom : 'Sun')
          or contiene(nom : 'Ming') or contiene(nom : 'Batang') or contiene(nom : 'Myeongjo')
          or (%bitand(marcas : 2) <> 0 and not contiene(nom : 'Goth'));
  negra = negrita(des) or contiene(nom : 'Bold');
  if col = 0;                         // la propia fuente, o una parecida; los codigos los explica /ToUnicode
    if not sustituta(des);
      return *off;
    endif;
    foUni(fA) = cuDelPdf(dato(dic : '/ToUnicode'));
    if foUni(fA) <> *null;
      foRe(fA) = 1 + %si(serif : 2 : 0) + %si(negra : 4 : 0);
    endif;
    foUniT(fA) = *on;
    if foUni(fA) = *null and familiaPropia(nom) = 0 and not contiene(nom : 'Arial')
       and not contiene(nom : 'TimesNewRoman') and not contiene(nom : 'Times New Roman')
       and not contiene(nom : 'CourierNew') and not contiene(nom : 'Courier New');
      // los codigos son numeros de glifo de una fuente que no se tiene; casi todas empiezan igual, con el ASCII desde el 3
      if contiene(nom : 'Calibri') or contiene(nom : 'Cambria') or contiene(nom : 'Candara') or contiene(nom : 'Consolas')
         or contiene(nom : 'Constantia') or contiene(nom : 'Corbel');
        return *off;
      endif;
      foUni(fA) = cuDeSiempre();
      return foUni(fA) <> *null;
    endif;
    return *on;
  endif;
  if fuCjk(col : serif : negra);
    foUni(fA) = cuUnicode(col);
    foUniT(fA) = *on;                  // las letras latinas no miden lo mismo
    return foUni(fA) <> *null;
  endif;
  falla('~fuente china, japonesa o coreana sin incrustar, y no encuentro una del sistema');
  return *off;
end-proc;

// ------------------------------------------------------------------ simbolos
dcl-s siNom  pointer dim(448);        // nombre de cada codigo desde el 32: Symbol y ZapfDingbats
dcl-s siHay  ind;

dcl-proc siListos;
  dcl-s p pointer;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s c int(10);
  dcl-s i int(10);
  dcl-s k int(10);
  if siHay;
    return;
  endif;
  siHay = *on;
  aUnicode('space');                  // pone en marcha la lista de nombres
  cmDingbats();
  for c = 1 to 2;
    k = %int(largoC(cmSimbolos(c)));
    p = reserva(k + 1);
    if p = *null;
      return;
    endif;
    copia(p : cmSimbolos(c) : k + 1);
    i = 0;
    for k = 1 to 224;
      siNom((c - 1) * 224 + k) = %si(b(i + 1) = 45 : *null : p + i);
      dow b(i + 1) <> 32 and b(i + 1) <> 0;
        i += 1;
      enddo;
      if b(i + 1) = 0;
        leave;
      endif;
      b(i + 1) = 0;
      i += 1;
    endfor;
  endfor;
end-proc;

dcl-proc claseSimbolos;               // 1 Symbol, 2 ZapfDingbats, 3 Wingdings, 4 Webdings; 0 = una de letras
  dcl-pi *n int(10);
    nom int(20) value;
  end-pi;
  if contiene(nom : 'Wingdings');
    return 3;
  elseif contiene(nom : 'Webdings');
    return 4;
  elseif contiene(nom : 'Dingbats');
    return 2;
  elseif contiene(nom : 'Symbol') and not contiene(nom : 'UISymbol') and not contiene(nom : 'UI Symbol');
    return 1;
  endif;
  return 0;
end-proc;

// Carga una fuente de simbolos y apunta en pGi el glifo de cada codigo. pNom: los nombres de /Differences
dcl-proc simbolos;
  dcl-pi *n ind;
    clase int(10) value;
    pNom  pointer value;
    pGi   pointer value;
  end-pi;
  dcl-s nom pointer dim(256) based(pNom);
  dcl-s gi  int(10) dim(256) based(pGi);
  dcl-s i   int(10);
  dcl-s c   int(10);
  dcl-s j   int(10);
  dcl-s k   int(10);
  dcl-s n   pointer;
  dcl-s u   int(10);
  dcl-s gid int(10);
  for i = 1 to 4;
    if fuSistema(rutaSimbolos(clase : i));
      leave;
    endif;
  endfor;
  if i > 4;
    falla('~fuente de simbolos sin incrustar, y no encuentro una del sistema');
    return *off;
  endif;
  siListos();
  for c = 0 to 255;
    n = nom(c + 1);
    gid = 0;
    if n = *null and clase <= 2 and c >= 32;
      n = siNom((clase - 1) * 224 + c - 31);
    endif;
    if n <> *null and i = 1 and clase = 1 and foTipo(fA) = FU_CFF;
      // Standard Symbols PS lleva la codificacion de Symbol, no Unicode. El nombre
      // del glifo tambien resuelve los cambios de codigo de /Differences.
      gid = %max(0 : cffPorNombre(n));
    endif;
    if gid = 0 and n <> *null;
      u = aUnicode(n);
      gid = gidUnicode(u);
      if gid = 0 and (u = 8710 or u = 8486 or u = 181);       // Delta, Omega y mu, como letras griegas
        gid = gidUnicode(%si(u = 8710 : 916 : %si(u = 8486 : 937 : 956)));
      endif;
      if gid = 0 and foTipo(fA) = FU_TT;
        gid = ttPorNombre(n);
      endif;
    endif;
    if gid = 0 and foTipo(fA) = FU_TT and i = 1;                 // la de verdad: el codigo es el suyo
      j = c;
      if n <> *null and nom(c + 1) <> *null;                     // y si se cambia, el que tiene ese nombre
        j = -1;
        if clase <= 2;
          for k = 1 to 224;
            if siNom((clase - 1) * 224 + k) <> *null;
              if resumenC(siNom((clase - 1) * 224 + k)) = resumenC(n);
                j = k + 31;
                leave;
              endif;
            endif;
          endfor;
        endif;
      endif;
      if j >= 0;
        gid = ttCmap(ft(X_C30) : 61440 + j);
        if gid = 0;
          gid = ttCmap(ft(X_C30) : j);
        endif;
        if gid = 0 and ft(X_C30) = 0;
          gid = ttCmap(ft(X_C10) : j);
        endif;
      endif;
    endif;
    gi(c + 1) = %si(gid = 0 : -1 : gid);
  endfor;
  return *on;
end-proc;

// Familias corrientes que no son Arial, Times ni Courier: 0 = ninguna
dcl-proc familiaPropia;
  dcl-pi *n int(10);
    nom int(20) value;
  end-pi;
  if contiene(nom : 'Georgia');
    return 1;
  elseif contiene(nom : 'Verdana');
    return 2;
  elseif contiene(nom : 'Trebuchet');
    return 3;
  elseif contiene(nom : 'Impact');
    return 4;
  elseif contiene(nom : 'ArialBlack') or contiene(nom : 'Arial Black') or contiene(nom : 'Arial-Black');
    return 5;
  elseif contiene(nom : 'ArialNarrow') or contiene(nom : 'Arial Narrow') or contiene(nom : 'Arial-Narrow');
    return 6;
  elseif contiene(nom : 'ComicSans') or contiene(nom : 'Comic Sans');
    return 7;
  elseif contiene(nom : 'Tahoma');
    return 8;
  endif;
  return 0;
end-proc;
