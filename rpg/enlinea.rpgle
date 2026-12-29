**FREE
// Fiuu-Boom: donde acaban los datos de una imagen en linea con filtros (ISO 32000-2, 8.9.7). Entre ellos puede haber un EI
// que no es el suyo. Manda el primer filtro, que es el de lo que esta escrito: se recorre hasta su final.

dcl-c EI_TOPE 67108864;       // lo que se recorre en balde entre todas las de la pagina. De ahi en adelante, al primer EI
dcl-c EI_UNA  67108864;       // lo que se descomprime de una para saber donde acaba
dcl-c EI_LZW  65536;          // bytes de una LZW corta: lo que sale es, como mucho, mil veces mas
dcl-s eiGasto int(20);
dcl-s eiLetra ind;            // alguna de un glifo ha gastado, o se ha quedado sin mirar: en la pagina siguiente se mira otra vez

// Para saber donde acaba una Flate, una LZW o una CCITT hay que descomprimirla. Lo que sale se guarda para dibujarla (aplica), y asi no
// cuesta nada: solo es gasto si luego no se usa
dcl-s eiDat   pointer;
dcl-s eiTam   int(20);
dcl-s eiDebe  int(20);        // lo que se ha apuntado de esa en eiGasto
dcl-s eiDic   int(20) inz(-1);       // el stream que se ha hecho con ella

dcl-s eiNoBuf pointer;        // en ese contenido, desde donde no hay ningun EI: no se busca otra vez con cada BI
dcl-s eiNoTam int(20);
dcl-s eiNoPos int(20);
dcl-s eiPegado int(20);       // y desde donde no lo hay con un blanco delante

// El primer EI de un contenido desde ahi, o -1. Los datos empiezan en pos; si desde ya es su final, no hace falta el blanco
dcl-proc primerEi;
  dcl-pi *n int(20);
    pBuf  pointer value;
    tam   int(20) value;
    desde int(20) value;
    pos   int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(pBuf);
  dcl-s i int(20);
  if pBuf <> eiNoBuf or tam <> eiNoTam;
    eiNoBuf = pBuf;
    eiNoTam = tam;
    eiNoPos = tam;
    eiPegado = tam;
  endif;
  if desde >= eiNoPos;
    return -1;
  endif;
  i = %si(desde >= eiPegado : tam : desde);
  dow i + 2 <= tam;
    if b(i + 1) = 69 and b(i + 2) = 73 and (i + 2 = tam or esBlanco(b(%min(i + 3 : tam))));
      if i = pos or esBlanco(b(%max(i : 1))) or desde > pos;
        return i;
      endif;
    endif;
    i += 1;
  enddo;
  eiPegado = %min(eiPegado : desde);
  i = desde;                     // hay quien pega EI a los datos
  dow i + 2 <= tam;
    if b(i + 1) = 69 and b(i + 2) = 73 and (i + 2 = tam or esBlanco(b(%min(i + 3 : tam))));
      return i;
    endif;
    i += 1;
  enddo;
  eiNoPos = %min(eiNoPos : desde);
  return -1;
end-proc;

// Bytes de una imagen, ya sin filtros
dcl-proc ocupaImagen;
  dcl-pi *n int(20);
    dic      int(20) value;
    recursos int(20) value;
  end-pi;
  dcl-s n int(20);
  n = %max(1 : espComp(espacioImagen(dic : recursos)));
  n = n * %int(entre(numero(clave2(dic : '/BitsPerComponent' : '/BPC') : 1) : 1 : 16));
  return %div(%int(entre(numero(clave2(dic : '/Width' : '/W') : 0) : 0 : 1000000)) * n + 7 : 8)
         * %int(entre(numero(clave2(dic : '/Height' : '/H') : 0) : 0 : 100000));
end-proc;

// Todos dejan en i los bytes que han recorrido, y dicen si alli acaban los datos. cabe: lo que ocupan ya sin filtro; si se llega a
// eso, falta la marca, y sin mirarlo se podria tomar por suya la de otra imagen
dcl-proc finRachas;
  dcl-pi *n ind;
    e    pointer value;
    n    int(20) value;
    cabe int(20) value;
    i    int(20);
  end-pi;
  dcl-s b uns(3) dim(1) based(e);
  dcl-s l int(10);
  i = 0;
  dow i < n;
    l = b(i + 1);
    if l <> 128 and cabe <= 0;
      return *on;
    endif;
    i += 1;
    if l = 128;
      return *on;
    endif;
    cabe -= %si(l < 128 : l + 1 : 257 - l);
    i += %si(l < 128 : l + 1 : 1);
  enddo;
  return *off;
end-proc;

dcl-proc finHexa;
  dcl-pi *n ind;
    e pointer value;
    n int(20) value;
    i int(20);
  end-pi;
  dcl-s b uns(3) dim(1) based(e);
  dcl-s c int(10);
  i = 0;
  dow i < n;
    i += 1;
    c = b(i);
    if c = 62;
      return *on;
    elseif hexa(c) < 0 and not esBlanco(c);
      return *off;
    endif;
  enddo;
  return *off;
end-proc;

dcl-proc finAscii85;
  dcl-pi *n ind;
    e    pointer value;
    n    int(20) value;
    cabe int(20) value;
    i    int(20);
  end-pi;
  dcl-s b uns(3) dim(1) based(e);
  dcl-s k int(20) inz(0);        // quintos de cuatro bytes
  dcl-s c int(10);
  i = 0;
  dow i < n;
    i += 1;
    c = b(i);
    if c = 126;
      dow i < n and esBlanco(b(i + 1));        // la marca es ~>, y puede ir partida
        i += 1;
      enddo;
      if i < n and b(i + 1) = 62;
        i += 1;
      endif;
      return *on;
    elseif c = 68 and i > 2 and i < n and b(%max(i - 1 : 1)) = 73 and esBlanco(b(%max(i - 2 : 1))) and esBlanco(b(%min(i + 1 : n)));
      return *off;                   // el ID de otra imagen: a esta le falta la marca
    elseif c >= 33 and c <= 117 or c = 122;
      k += %si(c = 122 : 5 : 1);
      if %div(k : 5) * 4 >= cabe + 4;
        return *off;
      endif;
    elseif not esBlanco(c);
      return *off;
    endif;
  enddo;
  return *off;
end-proc;

// Los codigos de fLzw(), sin lo que valen: solo importa cuantos bits ocupa cada uno
dcl-proc finLzw;
  dcl-pi *n ind;
    e      pointer value;
    n      int(20) value;
    pronto int(10) value;
    i      int(20);
  end-pi;
  dcl-s b      uns(3) dim(1) based(e);
  dcl-s bits   uns(20) inz(0);
  dcl-s nb     int(10) inz(0);
  dcl-s ancho9 int(10) inz(9);
  dcl-s sig    int(10) inz(258);
  dcl-s cod    int(10);
  dcl-s hay    ind inz(*off);
  i = 0;
  dow *on;
    dow nb < ancho9;
      if i >= n;
        return *off;
      endif;
      bits = %bitand(bits * 256 + b(i + 1) : 4294967295);
      nb += 8;
      i += 1;
    enddo;
    cod = %bitand(%shr(bits : nb - ancho9) : %shl(1 : ancho9) - 1);
    nb -= ancho9;
    if cod = 257;
      return *on;
    elseif cod = 256;
      ancho9 = 9;
      sig = 258;
      hay = *off;
      iter;
    elseif cod > 255 and (not hay or cod > sig);
      return *off;
    endif;
    if hay and sig < 4096;
      sig += 1;
    endif;
    hay = *on;
    if sig + pronto >= 2048;
      ancho9 = 12;
    elseif sig + pronto >= 1024;
      ancho9 = 11;
    elseif sig + pronto >= 512;
      ancho9 = 10;
    endif;
  enddo;
  return *off;
end-proc;

// Como fJpg(): los segmentos se saltan enteros, y en los datos de un barrido se busca el siguiente marcador
dcl-proc finJpeg;
  dcl-pi *n ind;
    e pointer value;
    n int(20) value;
    i int(20);
  end-pi;
  dcl-s b uns(3) dim(1) based(e);
  dcl-s m int(10);
  i = 0;
  if n < 4 or b(1) <> 255 or b(2) <> 216;
    return *off;
  endif;
  i = 2;
  dow i + 2 <= n;
    if b(i + 1) <> 255 or b(i + 2) = 0 or b(i + 2) = 255;
      i += 1;
      iter;
    endif;
    m = b(i + 2);
    i += 2;
    if m = 216;                     // empieza otro JPEG: a este le falta el final
      return *off;
    elseif m = 217;
      return *on;
    elseif m <> 1 and (m < 208 or m > 216) and i + 2 <= n;
      i += %max(b(i + 1) * 256 + b(i + 2) : 2);
    endif;
  enddo;
  i = %min(i : n);
  return *off;
end-proc;

dcl-proc eiSuelta;
  libera(eiDat);
  eiDat = *null;
  eiDic = -1;
end-proc;

dcl-proc eiQueda;                      // n bytes ya sin filtro
  dcl-pi *n;
    p pointer value;
    n int(20) value;
  end-pi;
  eiSuelta();
  eiDat = p;
  eiTam = n;
  eiDebe = %shr(n : 2);
  eiGasto += eiDebe;
end-proc;

dcl-proc eiUsa;                        // los de ese stream, si son de aplicarle su primer filtro. Pasan a ser de quien los pide
  dcl-pi *n pointer;
    tam int(20);
  end-pi;
  dcl-s p pointer;
  p = eiDat;
  tam = eiTam;
  eiDat = *null;
  eiDic = -1;
  eiGasto -= eiDebe;
  return p;
end-proc;

// Al empezar una pagina: que no dependa de lo que gastaron las de antes
dcl-proc eiPagina;
  dcl-s i int(10);
  if eiLetra;
    for i = 1 to nFu;
      t3Olvida(i);
    endfor;
  endif;
  if eiGasto > EI_TOPE;                // una mascara guardada puede llevar alguna cortada
    suaveTira();
  endif;
  eiSuelta();
  eiLetra = *off;
  eiGasto = 0;
end-proc;

// Sin la suma de detras, que no todos la ponen. Primero, con lo que hay hasta cerca, que casi siempre es todo; si no acaba ahi, se
// sigue. Devuelve el sitio de su EI, o -1 si vale el de cerca
dcl-proc finFlate;
  dcl-pi *n int(20);
    entrada pointer value;
    n       int(20) value;
    cerca   int(20) value;
  end-pi;
  dcl-s pE pointer;
  dcl-s e  int(20) dim(64) based(pE);
  dcl-s ep pointer dim(64) based(pE);
  dcl-s pA pointer inz(*null);         // como estaba al llegar a cerca
  dcl-s epA pointer dim(64) based(pA);
  dcl-s q  int(20) inz(-1);
  dcl-s i  int(20);
  dcl-s tam int(20);
  dcl-s cap int(20);
  if not fzZlib(entrada : %min(n : cerca));
    return -1;
  endif;
  fzPrepara();
  pE = tomaBloque();
  cap = %max(%min(cerca * 32 : 65536) : %min(cerca * 8 : EI_UNA)) + 2 * FZ_MARGEN;
  if pE = *null;
    return -1;
  endif;
  fzEstrena(pE : entrada : n : 16);
  e(FZ_VISTO) = cerca;
  ep(FZ_SAL) = reserva(cap);
  if ep(FZ_SAL) = *null;
    dejaBloque(pE);
    return -1;
  endif;
  e(FZ_TOPE) = cap - FZ_MARGEN;
  eiSigue(pE : cap);
  if e(FZ_EST) < 3 and e(FZ_TAM) <= e(FZ_TOPE);        // le hace falta mas
    pA = tomaBloque();
    if pA <> *null;
      copia(pA : pE : FZ_BYTES);
      e(FZ_VISTO) = n;
      eiSigue(pE : cap);
    endif;
  endif;
  if e(FZ_EST) = 3;
    i = %shr(e(FZ_POS) * 8 - e(FZ_NB) + 7 : 3);
    if i <= n;
      q = aquiEi(entrada : n : i + 4);
      if q < 0;
        q = aquiEi(entrada : n : i);
      endif;
    endif;
  endif;
  if pA <> *null and q < 0;            // no es de ahi: lo que hay hasta cerca, como si no hubiera mas
    if e(FZ_EST) <> 3 or i > cerca;
      tam = e(FZ_TAM);
      eiGasto += %max(%min(e(FZ_POS) : n) - cerca : 0);
      epA(FZ_SAL) = ep(FZ_SAL);        // puede haber cambiado de sitio
      copia(pE : pA : FZ_BYTES);
      eiGasto += %shr(%max(tam - e(FZ_TAM) : 0) : 2);
      e(FZ_TOPE) = cap - FZ_MARGEN;
      e(FZ_N) = cerca;
      e(FZ_VISTO) = cerca;
      eiSigue(pE : cap);
    endif;
  endif;
  if e(FZ_EST) = 3 or e(FZ_EST) = 4 and e(FZ_TAM) > 0;
    eiQueda(ep(FZ_SAL) : e(FZ_TAM));
  else;
    eiGasto += %shr(e(FZ_TAM) : 2);
    libera(ep(FZ_SAL));
  endif;
  dejaBloque(pE);
  dejaBloque(pA);
  return q;
end-proc;

dcl-proc eiSigue;                      // hasta que acabe, falte entrada o salga demasiado. cap: lo que cabe
  dcl-pi *n;
    pE  pointer value;
    cap int(20);
  end-pi;
  dcl-s e  int(20) dim(64) based(pE);
  dcl-s ep pointer dim(64) based(pE);
  dcl-s p  pointer;
  dcl-s n  int(20);
  dow e(FZ_EST) < 3;
    fzSigue(pE);
    if e(FZ_EST) < 3 and e(FZ_TAM) > e(FZ_TOPE);
      if cap >= EI_UNA;
        leave;
      endif;
      n = %min(cap * 16 : EI_UNA);
      p = amplia(ep(FZ_SAL) : n);
      if p = *null;
        leave;
      endif;
      cap = n;
      ep(FZ_SAL) = p;
      e(FZ_TOPE) = cap - FZ_MARGEN;
    elseif e(FZ_EST) = 1 or e(FZ_EST) = 2;
      leave;                           // se ha parado por la entrada
    endif;
  enddo;
end-proc;

// Una CCITT con lo que hay en n bytes: en fSal, lo que sale. Acaba en su ultima fila, y detras puede traer su marca: seis finales de
// linea, o dos en el grupo 4. entera: no le faltan datos; y devuelve donde esta el EI que lleva detras, o -1
dcl-proc faxHasta;
  dcl-pi *n int(20);
    e   pointer value;
    n   int(20) value;
    mas int(20) value;                 // los que se pueden mirar para buscar el EI
    dic int(20) value;
    d   int(20) value;                 // sus /DecodeParms
    entera ind;
  end-pi;
  dcl-s antes int(20);
  dcl-s q     int(20);
  dcl-s k     int(10);
  antes = jbDic;
  jbDic = dic;                         // de ahi saca fFax() el /Height
  fFax(e : n : d);
  jbDic = antes;
  entera = faxFin and bxPos <= bxN;
  if not entera;
    return -1;
  endif;
  q = aquiEi(e : mas : %shr(bxPos + 7 : 3));
  if q >= 0;
    return q;
  endif;
  k = %int(entre(numero(dato(d : '/K') : 0) : -1 : 1));
  if esVerdad(dato(d : '/EncodedByteAlign') : *off);
    bxPos = %shr(bxPos + 7 : 3) * 8;
  endif;
  dow bxPos < bxN;
    if bxMira(12) = 1;
      bxPos += %si(k > 0 : 13 : 12);
    elseif k >= 0 and bxMira(12) = 0;
      bxPos += 1;                      // relleno
    else;
      leave;
    endif;
  enddo;
  return aquiEi(e : mas : %min(%shr(bxPos + 7 : 3) : n));
end-proc;

dcl-proc finFax;                       // como finFlate()
  dcl-pi *n int(20);
    e     pointer value;
    n     int(20) value;
    cerca int(20) value;
    dic   int(20) value;
    d     int(20) value;
  end-pi;
  dcl-s filas int(20);
  dcl-s q     int(20);
  dcl-s p     pointer;
  dcl-s tam   int(20);
  dcl-s entera ind;
  filas = numero(dato(d : '/Rows') : 0);
  if filas <= 0;
    filas = numero(clave2(dic : '/Height' : '/H') : 0);
  endif;
  if not (filas > 0) or not (filas * %int(entre(numero(dato(d : '/Columns') : 1728) : 1 : 1000000)) / 8.0 < EI_UNA);
    return -1;
  endif;
  q = faxHasta(e : cerca : n : dic : d : entera);
  if fSal = *null;
    return -1;
  endif;
  if not entera;
    p = fSal;
    tam = fTam;
    q = faxHasta(e : n : n : dic : d : entera);
    if q >= 0;
      libera(p);
    else;
      eiGasto += %shr(fTam : 2) + %max(%min(%shr(bxPos : 3) : n) - cerca : 0);
      libera(fSal);
      fSal = p;
      fTam = tam;
    endif;
  endif;
  eiQueda(fSal : fTam);
  fSal = *null;
  return q;
end-proc;

// Una LZW, igual. Si es corta y se va a dibujar se descomprime; si no, solo se recorre
dcl-proc finLzwEi;
  dcl-pi *n int(20);
    e      pointer value;
    n      int(20) value;
    cerca  int(20) value;
    pronto int(10) value;
  end-pi;
  dcl-s i int(20);
  dcl-s q int(20) inz(-1);
  if oculto = 0 and cerca <= EI_LZW;
    fLzw(e : cerca : pronto);
    if fSal <> *null;
      eiQueda(fSal : fTam);
      fSal = *null;
      if lzFin > 0;
        return aquiEi(e : n : lzFin);
      endif;
    endif;
  endif;
  if finLzw(e : n : pronto : i);
    q = aquiEi(e : n : i);
  endif;
  if q < 0;
    eiGasto += %max(%min(i : n) - cerca : 0);
  else;
    eiSuelta();                        // lo guardado se queda corto
  endif;
  return q;
end-proc;

// Si en i, tras los blancos que haya, hay un EI: su sitio, o -1
dcl-proc aquiEi;
  dcl-pi *n int(20);
    p pointer value;
    n int(20) value;
    i int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s tope int(20);
  tope = %min(n : i + 256);          // con /L, todas pueden llevar al mismo mar de blancos
  dow i < tope and esBlanco(b(i + 1));
    i += 1;
  enddo;
  if i + 2 <= n and b(i + 1) = 69 and b(i + 2) = 73;
    if i + 2 = n or esBlanco(b(i + 3));
      return i;
    endif;
  endif;
  return -1;
end-proc;

// Donde esta el EI de la imagen dic, cuyos datos empiezan en e, con n bytes por delante; o -1, y vale el primero, que esta en cerca
dcl-proc finEnLinea;
  dcl-pi *n int(20);
    e     pointer value;
    n     int(20) value;
    dic   int(20) value;
    cerca int(20) value;
    recursos int(20) value;
  end-pi;
  dcl-s cabe int(20) inz(4611686018427387904);
  dcl-s f    int(20);
  dcl-s d    int(20);
  dcl-s i    int(20);
  dcl-s q    int(20) inz(-1);
  dcl-s bien ind inz(*off);
  dcl-s solo ind;
  i = %int(entre(numero(clave2(dic : '/Length' : '/L') : -1) : -1 : n));        // desde PDF 2.0 lo dice, y se cree si acierta
  if i >= 0;
    q = aquiEi(e : n : i);
    if q >= 0;
      return q;
    endif;
  endif;
  i = 0;
  if eiGasto > EI_TOPE;
    return -1;
  endif;
  f = clave2(dic : '/Filter' : '/F');
  solo = not esLista(f);
  if not solo;
    solo = elemento(f : 2) < 0;
    f = elemento(f : 1);
  endif;
  if solo and (esNombre(f : '/RunLengthDecode') or esNombre(f : '/RL') or esNombre(f : '/ASCII85Decode') or esNombre(f : '/A85'));
    cabe = ocupaImagen(dic : recursos);
  endif;
  d = clave2(dic : '/DecodeParms' : '/DP');
  if esLista(d);
    d = elemento(d : 1);
  endif;
  if esNombre(f : '/FlateDecode') or esNombre(f : '/Fl');
    return finFlate(e : n : cerca);
  elseif esNombre(f : '/LZWDecode') or esNombre(f : '/LZW');
    return finLzwEi(e : n : cerca : entero(dato(d : '/EarlyChange') : 1));
  elseif esNombre(f : '/RunLengthDecode') or esNombre(f : '/RL');
    bien = finRachas(e : n : cabe : i);
  elseif esNombre(f : '/ASCIIHexDecode') or esNombre(f : '/AHx');
    bien = finHexa(e : n : i);
  elseif esNombre(f : '/ASCII85Decode') or esNombre(f : '/A85');
    bien = finAscii85(e : n : cabe : i);
  elseif esNombre(f : '/DCTDecode') or esNombre(f : '/DCT');
    bien = finJpeg(e : n : i);
  elseif esNombre(f : '/CCITTFaxDecode') or esNombre(f : '/CCF');
    return finFax(e : n : cerca : dic : d);
  endif;
  if bien;
    q = aquiEi(e : n : i);
  endif;
  if q < 0;
    eiGasto += %max(%min(i : n) - cerca : 0);
  endif;
  return q;
end-proc;
