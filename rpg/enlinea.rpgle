**FREE
// Fiuu-Boom: donde acaban los datos de una imagen en linea con filtros (ISO 32000-2, 8.9.7). Entre ellos puede haber un EI
// que no es el suyo. Manda el primer filtro, que es el de lo que esta escrito: se recorre hasta su final, sin guardar lo que sale.

dcl-c EI_TOPE 67108864;       // lo que se recorre en balde entre todas las imagenes. De ahi en adelante, al primer EI
dcl-c EI_UNA  67108864;       // lo que se descomprime de una para saber donde acaba
dcl-s eiGasto int(20);

dcl-s eiNoBuf pointer;        // en ese contenido, desde donde no hay ningun EI: no se busca otra vez con cada BI
dcl-s eiNoTam int(20);
dcl-s eiNoPos int(20);
dcl-s eiPegado int(20);       // y desde donde no lo hay con un blanco delante
dcl-s eiDuda ind;             // el que ha dado primerEi() puede no ser el de la imagen

// Lo que sigue al EI que hay en i, es texto? Entre datos comprimidos no puede serlo por casualidad
dcl-proc sigueTexto;
  dcl-pi *n ind;
    pBuf pointer value;
    tam  int(20) value;
    i    int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(pBuf);
  dcl-s j int(20);
  for j = i + 3 to %min(i + 26 : tam);
    if not esBlanco(b(j)) and (b(j) < 32 or b(j) > 126);
      return *off;
    endif;
  endfor;
  return *on;
end-proc;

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
  eiDuda = desde >= eiPegado;
  i = %si(desde >= eiPegado : tam : desde);
  dow i + 2 <= tam;
    if b(i + 1) = 69 and b(i + 2) = 73 and (i + 2 = tam or esBlanco(b(%min(i + 3 : tam))));
      if i = pos or esBlanco(b(%max(i : 1))) or desde > pos;
        eiDuda = eiDuda or not sigueTexto(pBuf : tam : i);
        return i;
      endif;
      eiDuda = eiDuda or sigueTexto(pBuf : tam : i);      // quiza sea ese, pegado a los datos
    endif;
    i += 1;
  enddo;
  eiDuda = *on;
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

// Sin la suma de detras, que no todos la ponen. En la memoria de la salida solo queda lo ultimo, que es la ventana
dcl-proc finFlate;
  dcl-pi *n ind;
    entrada pointer value;
    n       int(20) value;
    i       int(20);
  end-pi;
  dcl-s pE pointer;
  dcl-s e  int(20) dim(64) based(pE);
  dcl-s ep pointer dim(64) based(pE);
  dcl-s pS pointer;
  dcl-s k  int(20);
  dcl-s sale int(20) inz(0);
  dcl-s bien ind inz(*off);
  i = 0;
  if not fzZlib(entrada : n);
    return *off;
  endif;
  fzPrepara();
  pE = tomaBloque();
  pS = tomaBloque();
  if pE <> *null and pS <> *null;
    fzEstrena(pE : entrada : n : 16);
    ep(FZ_SAL) = pS;
    e(FZ_TOPE) = BLOQUE - FZ_MARGEN;
    dow e(FZ_EST) < 3 and sale < EI_UNA;
      fzSigue(pE);
      if e(FZ_EST) < 3 and e(FZ_TAM) > e(FZ_TOPE);
        k = e(FZ_TAM) - FZ_VENTANA;
        fzBaja(pS : 0 : k : FZ_VENTANA);
        e(FZ_TAM) = FZ_VENTANA;
        sale += k;
      endif;
    enddo;
    eiGasto += %shr(sale : 2);
    i = %shr(e(FZ_POS) * 8 - e(FZ_NB) + 7 : 3);
    bien = e(FZ_EST) = 3 and i <= n;
    i = %min(i : n);
  endif;
  dejaBloque(pE);
  dejaBloque(pS);
  return bien;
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
  dcl-s b    uns(3) dim(3) based(e);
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
  if esNombre(f : '/FlateDecode') or esNombre(f : '/Fl');
    if not eiDuda and n > 2;                  // recorrerlo cuesta tanto como leerlo: solo si puede hacer falta
      if %bitand(b(3) : 6) <> 0;              // si empieza sin comprimir, dentro puede haber texto
        return -1;
      endif;
    endif;
    bien = finFlate(e : cerca : i);           // casi siempre es ese, y con poco por delante cuesta menos
    if not bien;
      bien = finFlate(e : n : i);
    endif;
    if bien;
      q = aquiEi(e : n : i + 4);
    endif;
  elseif esNombre(f : '/LZWDecode') or esNombre(f : '/LZW');
    if not eiDuda;
      return -1;
    endif;
    d = clave2(dic : '/DecodeParms' : '/DP');
    if esLista(d);
      d = elemento(d : 1);
    endif;
    bien = finLzw(e : n : entero(dato(d : '/EarlyChange') : 1) : i);
  elseif esNombre(f : '/RunLengthDecode') or esNombre(f : '/RL');
    bien = finRachas(e : n : cabe : i);
  elseif esNombre(f : '/ASCIIHexDecode') or esNombre(f : '/AHx');
    bien = finHexa(e : n : i);
  elseif esNombre(f : '/ASCII85Decode') or esNombre(f : '/A85');
    bien = finAscii85(e : n : cabe : i);
  elseif esNombre(f : '/DCTDecode') or esNombre(f : '/DCT');
    bien = finJpeg(e : n : i);
  endif;
  if bien and q < 0;
    q = aquiEi(e : n : i);
  endif;
  if q < 0;
    eiGasto += %max(%min(i : n) - cerca : 0);
  endif;
  return q;
end-proc;
