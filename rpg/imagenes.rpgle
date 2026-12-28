**FREE
// Fiuu-Boom: imagenes deprisa. Las de un componente pasan por una tabla de 256 colores y las de RGB
// y CMYK de 8 bits van directas; reducirlas al pintar suma muestras enteras; y las ultimas usadas se
// guardan ya convertidas. Lo que no cubre esto lo hace imagen.rpgle, con el mismo resultado.

dcl-s imPaso  int(10) inz(3);     // bytes por pixel de pImRgb: 3, o 1 si es gris

// ------------------------------------------------------------------ las ultimas imagenes
dcl-c MAXIM    256;
dcl-c MAXIMTAM 268435456;         // lo que ocupan entre todas, como mucho

dcl-s giIm    int(20) dim(MAXIM);      // su diccionario + 1; 0 = sitio libre
dcl-s giRec   int(20) dim(MAXIM);      // y los recursos con los que se leyo
dcl-s giRgb   pointer dim(MAXIM);
dcl-s giA     pointer dim(MAXIM);
dcl-s giMed   int(20) dim(1280);       // 5 por imagen: imW imH imAW imAH imPaso
dcl-s giVez   int(20) dim(MAXIM);      // cuando se uso
dcl-s giReloj int(20);
dcl-s giPxW   float(8) dim(MAXIM);     // si se redujo al leerla (JPEG 2000), para que tamano: a uno mayor no vale
dcl-s giPxH   float(8) dim(MAXIM);
dcl-s imPart  ind;                     // la que se esta pintando, reducida, y para que tamano
dcl-s imTopeW float(8);
dcl-s imTopeH float(8);
dcl-s giBits  ind dim(MAXIM);          // esta en bits (directa.rpgle)
dcl-s giGris  ind dim(MAXIM);
dcl-s giTono  int(10) dim(1536);       // 6 por imagen

dcl-c GI_GORDA 1342177280;
dcl-s giGorda int(20) dim(16);         // las ultimas que no cabian

dcl-proc imOcupa;
  dcl-pi *n int(20);
    i int(10) value;
  end-pi;
  dcl-s n int(20) inz(0);
  if giBits(i);
    return %div(giMed(i * 5 - %si(giRgb(i) = *null : 2 : 4)) + 7 : 8) * giMed(i * 5 - %si(giRgb(i) = *null : 1 : 3));
  endif;
  if giRgb(i) <> *null;
    n = giMed(i * 5 - 4) * giMed(i * 5 - 3) * giMed(i * 5);
  endif;
  if giA(i) <> *null;
    n += giMed(i * 5 - 2) * giMed(i * 5 - 1);
  endif;
  return n;
end-proc;

// Los recursos con los que se guarda una imagen. Si no los mira (su color no es un nombre que haya que buscar), los mismos para
// todas las paginas: un membrete no se lee en cada una
dcl-proc imRecursos;
  dcl-pi *n int(20);
    im       int(20) value;
    recursos int(20) value;
  end-pi;
  dcl-s e int(20);
  dcl-s q int(20);
  if im >= nFich;                      // en linea
    return recursos;
  endif;
  e = clave2(im : '/ColorSpace' : '/CS');
  if e < 0;
    return -2;
  elseif esLista(e);
    return %si(elemento(e : 2) >= 0 : -2 : recursos);
  endif;
  q = e;
  if pieza(pPdf : nPdf : q) = T_NOMBRE;
    if espacioNombre(pPdf : tkIni : tkFin) <> E_NADA;
      return -2;
    endif;
  endif;
  return recursos;
end-proc;

// Saca de la reserva una imagen ya convertida. Pasa a ser de quien la pide.
dcl-proc imGuardada;
  dcl-pi *n ind;
    im       int(20) value;
    recursos int(20) value;
  end-pi;
  dcl-s i int(10);
  recursos = imRecursos(im : recursos);
  for i = 1 to MAXIM;
    if giIm(i) = im + 1 and giRec(i) = recursos and (giPxW(i) = 0 or (giPxW(i) >= imPxW and giPxH(i) >= imPxH));
      imPart = giPxW(i) > 0;
      imTopeW = giPxW(i);
      imTopeH = giPxH(i);
      pImRgb = giRgb(i);
      pImA = giA(i);
      imW = giMed(i * 5 - 4);
      imH = giMed(i * 5 - 3);
      imAW = giMed(i * 5 - 2);
      imAH = giMed(i * 5 - 1);
      imPaso = %int(giMed(i * 5));
      diBits = giBits(i);
      diGris = giGris(i);
      copia(%addr(diTono) : %addr(giTono) + (i - 1) * 24 : 24);
      giIm(i) = 0;
      return *on;
    endif;
  endfor;
  return *off;
end-proc;

// Una que no va derecha y ya esta guardada para este mismo tamano: no hay que volver a descomprimirla (gzCarga)
dcl-proc imEspera;
  dcl-pi *n ind;
    im       int(20) value;
    recursos int(20) value;
  end-pi;
  dcl-s i int(10);
  if imInv(2) = 0 and imInv(3) = 0 and not gzMuchas(im);
    return *off;
  endif;
  recursos = imRecursos(im : recursos);
  for i = 1 to MAXIM;
    if giIm(i) = im + 1 and giRec(i) = recursos and (giPxW(i) = 0 or (giPxW(i) = imPxW and giPxH(i) = imPxH));
      return *on;
    endif;
  endfor;
  return *off;
end-proc;

// Guarda la imagen recien pintada, si cabe, y deja pImRgb y pImA vacios
dcl-proc imGuarda;
  dcl-pi *n;
    im       int(20) value;
    recursos int(20) value;
  end-pi;
  dcl-s i     int(10);
  dcl-s s     int(10);
  dcl-s total int(20) inz(0);
  dcl-s propia int(10);
  dcl-s queda ind inz(*off);
  if pError <> *null or (pImRgb = *null and pImA = *null);
    return;
  endif;
  giReloj += 1;
  s = 1;
  for i = 1 to MAXIM;                  // un sitio libre, o el que hace mas que no se usa
    if giIm(i) = 0;
      giVez(i) = 0;
    endif;
    if giVez(i) < giVez(s);
      s = i;
    endif;
  endfor;
  imTira(s);
  giIm(s) = im + 1;
  giRec(s) = imRecursos(im : recursos);
  giRgb(s) = pImRgb;
  giA(s) = pImA;
  giMed(s * 5 - 4) = imW;
  giMed(s * 5 - 3) = imH;
  giMed(s * 5 - 2) = imAW;
  giMed(s * 5 - 1) = imAH;
  giMed(s * 5) = imPaso;
  giPxW(s) = %si(imPart : imTopeW : 0);
  giPxH(s) = %si(imPart : imTopeH : 0);
  giBits(s) = diBits;
  giGris(s) = diGris;
  copia(%addr(giTono) + (s - 1) * 24 : %addr(diTono) : 24);
  giVez(s) = giReloj;
  pImRgb = *null;
  pImA = *null;
  for i = 1 to MAXIM;
    if giIm(i) <> 0;
      total += imOcupa(i);
    endif;
  endfor;
  propia = s;
  if imOcupa(s) > MAXIMTAM and im < nFich;      // no cabe ni sola: la segunda vez que se lee, se queda hasta que venga otra
    i = %int(%rem(im : 16)) + 1;
    if giGorda(i) = im + 1 and imOcupa(s) <= GI_GORDA;
      queda = *on;
    endif;
    giGorda(i) = im + 1;
  endif;
  dow total > MAXIMTAM;                // primero las mas viejas; puede que la propia
    s = 0;
    for i = 1 to MAXIM;
      if giIm(i) <> 0;
        if s = 0 or giVez(i) < giVez(%max(s : 1));
          s = i;
        endif;
      endif;
    endfor;
    if s = 0 or s = propia and queda;
      return;
    endif;
    total -= imOcupa(s);
    imTira(s);
  enddo;
end-proc;

dcl-proc imTira;
  dcl-pi *n;
    i int(10) value;
  end-pi;
  if giIm(i) = 0;
    return;
  endif;
  libera(giRgb(i));
  libera(giA(i));
  giIm(i) = 0;
end-proc;

// ------------------------------------------------------------------ convertir

// Pasa los datos de una imagen a pImRgb (y a pImA los que quita /Mask). Devuelve 1 si lo ha hecho,
// 0 si no es de las faciles y -1 si hay un error. Los datos siguen siendo de quien llama, salvo que
// devuelva 2: ya eran asi y se los queda pImRgb.
dcl-proc imConvierte;
  dcl-pi *n int(10);
    datos pointer value;
    tam   int(20) value;
    esp   int(20) value;
    n     int(10) value;
    bits  int(10) value;
    pDec  pointer value;
    pCla  pointer value;
    nCla  int(10) value;
  end-pi;
  dcl-s dec   float(8) dim(64) based(pDec);
  dcl-s tab   uns(3) dim(1024);
  dcl-s lin   uns(3) dim(1024);
  dcl-s cel   int(10) dim(1024);
  dcl-s pes   float(4) dim(1024);
  dcl-s pF    pointer;
  dcl-s pR    pointer;
  dcl-s r     uns(3) dim(1) based(pR);
  dcl-s fila  int(20);
  dcl-s hay   int(20);                 // filas con datos
  dcl-s x     int(20);
  dcl-s y     int(20);
  dcl-s c     int(10);
  dcl-s i     int(10);
  dcl-s q     float(8);
  dcl-s gris  ind inz(*on);
  dcl-s igual ind inz(*on);
  if (n = 3 or n = 4) and bits = 8 and nCla = 0 and esp >= 0 and not esLab(esp);
    return icImagen(datos : tam : esp : n : pDec);
  endif;
  if (n <> 1 or bits > 8) and ((n <> 3 or esp <> E_RGB) and esp <> E_CMYK or bits <> 8 or nCla > 0);
    return 0;
  endif;
  fila = %div(imW * n * bits + 7 : 8);
  hay = %min(imH : %div(tam : fila));  // si faltan datos, el resto queda en negro
  if n = 1;
    if not imPaleta(esp : bits : pDec : pCla : nCla : %addr(tab));
      return -1;
    endif;
    for i = 0 to %shl(1 : bits) - 1;
      if tab(4 * i + 1) <> tab(4 * i + 2) or tab(4 * i + 1) <> tab(4 * i + 3);
        gris = *off;
      endif;
      igual = igual and tab(4 * i + 1) = i;
    endfor;
    imPaso = %si(gris : 1 : 3);
    if diBitsSi and bits = 1 and nCla = 0 and hay = imH;
      diEnBits(%addr(tab));
      pImRgb = datos;
      return 2;
    endif;
  else;
    imPaso = 3;
    for c = 0 to n - 1;
      for i = 0 to 255;
        q = entre(dec(2 * c + 1) + i * (dec(2 * c + 2) - dec(2 * c + 1)) / 255 : 0 : 1);
        lin(c * 256 + i + 1) = %int(q * 255 + 0.5);
        igual = igual and lin(c * 256 + i + 1) = i;
        cel(c * 256 + i + 1) = %min(%int(q * 4) : 3);
        pes(c * 256 + i + 1) = q * 4 - cel(c * 256 + i + 1);
      endfor;
    endfor;
  endif;
  if hay = imH and nCla = 0 and igual and (n = 3 or (n = 1 and bits = 8 and gris));
    pImRgb = datos;
    return 2;
  endif;
  pImRgb = reserva(imW * imH * imPaso);
  if nCla > 0;
    imAW = imW;
    imAH = imH;
    pImA = reservaCeros(imW * imH : 1);
  endif;
  if pImRgb = *null or (nCla > 0 and pImA = *null);
    falla('~no hay memoria para una imagen');
    return -1;
  endif;
  if n = 4;
    fiDatos = datos;
    fiFila = fila;
    fiA = %addr(cel);
    fiB = %addr(pes);
    tintaPrepara();
    fiReparte(FI_CMYK : hay : 16 : hay * imW * 4);
  elseif n = 1 and nCla = 0;
    fiDatos = datos;
    fiFila = fila;
    fiComp = bits;
    fiA = %addr(tab);
    fiB = pImRgb;
    fiAncho = imW;
    fiPaso = imPaso;
    fiReparte(FI_INDICE : hay : 16 : hay * imW);
  elseif n = 3 and not igual;
    fiDatos = datos;
    fiFila = fila;
    fiA = %addr(lin);
    fiB = pImRgb;
    fiAncho = imW;
    fiReparte(FI_LINEAL : hay : 16 : hay * imW * 3);
  endif;
  for y = 0 to hay - 1;
    if n = 4 or (n = 1 and nCla = 0) or (n = 3 and not igual);
      leave;
    endif;
    pF = datos + y * fila;
    pR = pImRgb + y * imW * imPaso;
    if n = 1;
      imIndices(pF : bits : %addr(tab) : pR : imW : imPaso);
      if nCla > 0;
        imOpaca(pF : bits : %addr(tab) : pImA + y * imW);
      endif;
    else;
      copia(pR : pF : fila);
    endif;
  endfor;
  pR = pImRgb + hay * imW * imPaso;
  for x = 1 to (imH - hay) * imW * imPaso;
    r(x) = 0;
  endfor;
  return 1;
end-proc;

// Una fila de tres componentes, cada uno por su tabla de 256
dcl-proc imLineal;
  dcl-pi *n;
    pF   pointer value;
    pTab pointer value;
    pR   pointer value;
    n    int(20) value;
  end-pi;
  dcl-s f   uns(3) dim(1) based(pF);
  dcl-s lin uns(3) dim(768) based(pTab);
  dcl-s r   uns(3) dim(1) based(pR);
  dcl-s x   int(20);
  for x = 0 to n - 1;
    r(3 * x + 1) = lin(f(3 * x + 1) + 1);
    r(3 * x + 2) = lin(f(3 * x + 2) + 257);
    r(3 * x + 3) = lin(f(3 * x + 3) + 513);
  endfor;
end-proc;

// Color de cada valor de una imagen de un componente: r g b y opacidad (0 si lo quita /Mask)
dcl-proc imPaleta;
  dcl-pi *n ind;
    esp  int(20) value;
    bits int(10) value;
    pDec pointer value;
    pCla pointer value;
    nCla int(10) value;
    pTab pointer value;
  end-pi;
  dcl-s dec float(8) dim(2) based(pDec);
  dcl-s cla float(8) dim(2) based(pCla);
  dcl-s tab uns(3) dim(1024) based(pTab);
  dcl-s pT  pointer;
  dcl-s t   float(8) dim(1) based(pT);
  dcl-s i   int(10);
  dcl-s c   int(10);
  dcl-s m   int(10);
  dcl-s bien ind;
  pT = reserva((MAXCOMP + 3) * BYTESV);
  if pT = *null;
    falla('~no hay memoria para una imagen');
    return *off;
  endif;
  m = %shl(1 : bits) - 1;
  for i = 0 to TANDA - 1;
    t(i + 1) = dec(1) + %min(i : m) * (dec(2) - dec(1)) / m;
  endfor;
  bien = aRgb(esp : pT : pT + MAXCOMP * BYTESV : 0);
  for i = 0 to m;
    for c = 0 to 2;
      tab(4 * i + c + 1) = %int(t((MAXCOMP + c) * TANDA + i + 1) * 255 + 0.5);
    endfor;
    tab(4 * i + 4) = 255;
    if nCla > 0;
      if i >= cla(1) and i <= cla(2);
        tab(4 * i + 4) = 0;
      endif;
    endif;
  endfor;
  libera(pT);
  return bien;
end-proc;

// Una fila de n valores de 1, 2, 4 u 8 bits, por la tabla; salen 3 bytes de cada uno, o solo el primero
dcl-proc imIndices;
  dcl-pi *n;
    pF   pointer value;
    bits int(10) value;
    pTab pointer value;
    pR   pointer value;
    n    int(20) value;
    paso int(10) value;
  end-pi;
  dcl-s f   uns(3) dim(1) based(pF);
  dcl-s tab uns(3) dim(1024) based(pTab);
  dcl-s r   uns(3) dim(1) based(pR);
  dcl-s x   int(20);
  dcl-s v   int(10);
  dcl-s k   int(10);
  dcl-s c0  int(10);
  dcl-s c1  int(10);
  if bits = 1 and paso = 1;          // de 8 en 8 pixeles
    c0 = tab(1);
    c1 = %bitxor(tab(5) : c0);
    for x = 0 to %div(n : 8) - 1;
      v = f(x + 1);
      for k = 0 to 7;
        r(8 * x + k + 1) = %bitxor(c0 : %bitand(-%bitand(%shr(v : 7 - k) : 1) : c1));
      endfor;
    endfor;
    for x = %div(n : 8) * 8 to n - 1;
      r(x + 1) = tab(4 * muestra(pF : x : 1) + 1);
    endfor;
  elseif bits = 8 and paso = 1;
    for x = 1 to n;
      r(x) = tab(4 * f(x) + 1);
    endfor;
  elseif bits = 8;
    for x = 0 to n - 1;
      v = 4 * f(x + 1);
      r(3 * x + 1) = tab(v + 1);
      r(3 * x + 2) = tab(v + 2);
      r(3 * x + 3) = tab(v + 3);
    endfor;
  elseif paso = 1;
    for x = 0 to n - 1;
      v = muestra(pF : x : bits);
      r(x + 1) = tab(4 * v + 1);
    endfor;
  else;
    for x = 0 to n - 1;
      v = 4 * muestra(pF : x : bits);
      r(3 * x + 1) = tab(v + 1);
      r(3 * x + 2) = tab(v + 2);
      r(3 * x + 3) = tab(v + 3);
    endfor;
  endif;
end-proc;

dcl-proc imOpaca;            // lo que quita /Mask
  dcl-pi *n;
    pF   pointer value;
    bits int(10) value;
    pTab pointer value;
    pO   pointer value;
  end-pi;
  dcl-s tab uns(3) dim(1024) based(pTab);
  dcl-s o   uns(3) dim(1) based(pO);
  dcl-s x   int(20);
  for x = 0 to imW - 1;
    o(x + 1) = tab(4 * muestra(pF : x : bits) + 4);
  endfor;
end-proc;

// Opacidad de una mascara de 8 bits o menos en pImA (la reserva quien llama, a cero): de los valores
// extremos de /Decode; en las de estampar pinta el 0
dcl-proc imMascara;
  dcl-pi *n;
    datos   pointer value;
    tam     int(20) value;
    bits    int(10) value;
    pDec    pointer value;
    estampa ind value;
  end-pi;
  dcl-s tab  uns(3) dim(1024);
  dcl-s fila int(20);
  dcl-s y    int(20);
  imTablaMascara(bits : pDec : estampa : %addr(tab));
  fila = %div(imAW * bits + 7 : 8);
  y = %min(imAH : %div(tam : fila));
  fiDatos = datos;
  fiFila = fila;
  fiComp = bits;
  fiA = %addr(tab);
  fiB = pImA;
  fiAncho = imAW;
  fiPaso = 1;
  fiReparte(FI_INDICE : y : 16 : y * imAW);
end-proc;

dcl-proc imTablaMascara;               // la opacidad de cada valor
  dcl-pi *n;
    bits    int(10) value;
    pDec    pointer value;
    estampa ind value;
    pTab    pointer value;
  end-pi;
  dcl-s dec  float(8) dim(2) based(pDec);
  dcl-s tab  uns(3) dim(1024) based(pTab);
  dcl-s i    int(10);
  dcl-s m    int(10);
  dcl-s v    float(8);
  m = %shl(1 : bits) - 1;
  for i = 0 to m;
    v = dec(1) + i * (dec(2) - dec(1)) / m;
    if estampa;
      v = 1 - v;
    endif;
    tab(4 * i + 1) = %int(entre(v : 0 : 1) * 255 + 0.5);
  endfor;
end-proc;

// ------------------------------------------------------------------ pintar

dcl-c MAXMUE  16;            // muestras por pixel y lado, como en imagenFila
dcl-s pSitX   pointer;       // byte de cada muestra de la fila, sin lo que pone la y: int(20)
dcl-s pSitA   pointer;       // lo mismo en la opacidad
dcl-s nSit    int(10);
dcl-s sitDe   float(8) dim(10);  // con que se han calculado
dcl-s pSuma   pointer;       // sumas por columna de la imagen, uns(5)
dcl-s nSuma   int(20);

dcl-s sitX0 int(10);          // pixeles que tienen sitio
dcl-s sitX1 int(10);

// Donde cae cada muestra de una fila de la pagina entera
dcl-proc preparaSitios;
  dcl-pi *n ind;
    nx     int(10) value;
    girada ind value;
  end-pi;
  dcl-s sx  int(20) dim(1) based(pSitX);
  dcl-s sa  int(20) dim(1) based(pSitA);
  dcl-s de  float(8) dim(10);
  dcl-s m   float(8);
  dcl-s n   float(8);
  dcl-s u   float(8);
  dcl-s x0  float(8);                  // de donde a donde llega la imagen
  dcl-s x1  float(8);
  dcl-s x   int(10);
  dcl-s i   int(10);
  dcl-s igual ind inz(*on);
  m = %si(girada : imInv(2) : imInv(1));
  n = %si(girada : imInv(6) : imInv(5));
  de(1) = m;
  de(2) = n;
  de(3) = imW;
  de(4) = imH;
  de(5) = imAW;
  de(6) = imAH;
  de(7) = imPaso;
  de(8) = nx;
  de(9) = ancho;
  de(10) = %si(girada : 1 : 2);
  for i = 1 to 10;
    igual = igual and de(i) = sitDe(i);
  endfor;
  if igual;
    return *on;
  endif;
  if ancho * nx > nSit;
    libera(pSitX);
    libera(pSitA);
    nSit = 0;
    sitDe(8) = 0;                       // si no hay memoria, que no se crea que ya estan
    pSitX = reserva(ancho * nx * 8);
    pSitA = reserva(ancho * nx * 8);
    if pSitX = *null or pSitA = *null;
      return *off;
    endif;
    nSit = ancho * nx;
  endif;
  x0 = %min(-n / m : (1 - n) / m);
  x1 = %max(-n / m : (1 - n) / m);
  for x = 1 to ancho * nx;             // fuera de ahi no se mira, pero que no quede nada de otra
    sx(x) = 0;
    sa(x) = 0;
  endfor;
  sitX0 = %int(entre(x0 - 2 : 0 : ancho));
  sitX1 = %int(entre(x1 + 2 : 0 : ancho));
  for x = sitX0 to sitX1 - 1;
    for i = 1 to nx;
      u = m * (x + (i - 0.5) / nx) + n;
      if girada;
        u = entre(1 - u : 0 : 0.999999999);
        sx(x * nx + i) = imPaso * imW * %int(u * imH);
        sa(x * nx + i) = imAW * %int(u * imAH);
      else;
        u = entre(u : 0 : 0.999999999);
        sx(x * nx + i) = imPaso * %int(u * imW);
        sa(x * nx + i) = %int(u * imAW);
      endif;
    endfor;
  endfor;
  copia(%addr(sitDe) : %addr(de) : 80);
  return *on;
end-proc;

// Fila de una imagen puesta recta o girada 90 grados: el sitio de cada muestra es un salto que solo
// depende de la x mas otro que solo depende de la y. *off si no es asi.
dcl-proc filaRecta;
  dcl-pi *n ind;
    y  int(10) value;
    a  int(10) value;
    z  int(10) value;
    nx int(10) value;
    ny int(10) value;
  end-pi;
  dcl-s yo    int(20) dim(MAXMUE);     // salto de cada fila de muestras
  dcl-s ya    int(20) dim(MAXMUE);
  dcl-s pS    pointer;
  dcl-s s     int(20) dim(1) based(pS);
  dcl-s su    uns(5) dim(1) based(pSuma);
  dcl-s pDe   pointer;
  dcl-s girada ind;
  dcl-s t     int(10);
  dcl-s j     int(10);
  dcl-s x     int(10);
  dcl-s i     int(10);
  dcl-s c     int(20);
  dcl-s c0    int(20);
  dcl-s c1    int(20);
  dcl-s cy    float(8);
  dcl-s v     float(8);
  dcl-s r     uns(10);
  dcl-s gg    uns(10);
  dcl-s b     uns(10);
  girada = imInv(1) = 0 and imInv(4) = 0;
  if not girada and (imInv(2) <> 0 or imInv(3) <> 0);
    return *off;
  endif;
  if not preparaSitios(nx : girada);
    return *off;
  endif;
  // la fila puede traer pixeles de mas a los lados, sin cobertura: ahi no hay imagen
  for x = a to z - 1;
    if x < sitX0 or x >= sitX1;
      ponSuma(x : 1 : 0 : 0 : 0 : 1);
    endif;
  endfor;
  a = %max(a : sitX0);
  z = %min(z : sitX1);
  if z <= a;
    return *on;
  endif;
  for j = 1 to ny;
    cy = y + (j - 0.5) / ny;
    if girada;
      v = entre(imInv(3) * cy + imInv(5) : 0 : 0.999999999);
      yo(j) = imPaso * %int(v * imW);
      ya(j) = %int(v * imAW);
    else;
      v = entre(1 - (imInv(4) * cy + imInv(6)) : 0 : 0.999999999);
      yo(j) = imPaso * imW * %int(v * imH);
      ya(j) = imAW * %int(v * imAH);
    endif;
  endfor;
  if pImRgb <> *null and pImA <> *null;
    if not girada and imAW = imW and imAH = imH;
      if filaMedida(a : z : nx : ny : %addr(ya) : pFila : *null);
        return *on;
      endif;
    endif;
    filaConOpacidad(a : z : nx : ny : %addr(yo) : %addr(ya) : pFila);
    return *on;
  endif;
  t = imPaso;
  pS = pSitX;
  pDe = pImRgb;
  if pImRgb = *null;                   // de estampar: solo opacidad
    t = 1;
    pS = pSitA;
    pDe = pImA;
    copia(%addr(yo) : %addr(ya) : MAXMUE * 8);
  endif;
  c0 = %min(s(a * nx + 1) : s(z * nx));
  c1 = %max(s(a * nx + 1) : s(z * nx)) + t;
  if girada or (c1 - c0) > (z - a) * 8 * nx;
    for x = a to z - 1;                // salteadas: de una en una
      r = 0;
      gg = 0;
      b = 0;
      for j = 1 to ny;
        r += sumaDe(pDe + yo(j) : pS + x * 8 * nx : nx);
        if t = 3;
          gg += sumaDe(pDe + yo(j) + 1 : pS + x * 8 * nx : nx);
          b += sumaDe(pDe + yo(j) + 2 : pS + x * 8 * nx : nx);
        endif;
      endfor;
      ponSuma(x : t : r : gg : b : nx * ny);
    endfor;
    return *on;
  endif;
  if c1 - c0 > nSuma;
    libera(pSuma);
    nSuma = 0;
    pSuma = reserva((c1 - c0) * 2 + 64);
    if pSuma = *null;
      return *off;
    endif;
    nSuma = c1 - c0;
  endif;
  for j = 1 to ny;                     // todas las filas de una vez, y luego las columnas de cada pixel
    sumaFila(pDe + yo(j) + c0 : c1 - c0 : j = 1);
  endfor;
  for x = a to z - 1;
    r = 0;
    gg = 0;
    b = 0;
    if t = 1;
      for i = 1 to nx;
        r += su(s(x * nx + i) - c0 + 1);
      endfor;
    else;
      for i = 1 to nx;
        c = s(x * nx + i) - c0;
        r += su(c + 1);
        gg += su(c + 2);
        b += su(c + 3);
      endfor;
    endif;
    ponSuma(x : t : r : gg : b : nx * ny);
  endfor;
  return *on;
end-proc;

dcl-proc sumaDe;             // n muestras de una fila
  dcl-pi *n int(10);
    pF pointer value;
    pS pointer value;
    n  int(10) value;
  end-pi;
  dcl-s f uns(3) dim(1) based(pF);
  dcl-s s int(20) dim(1) based(pS);
  dcl-s i int(10);
  dcl-s r int(10) inz(0);
  for i = 1 to n;
    r += f(s(i) + 1);
  endfor;
  return r;
end-proc;

dcl-proc sumaFila;           // una fila de bytes, a las sumas por columna (16 x 255 cabe de sobra)
  dcl-pi *n;
    pF     pointer value;
    n      int(20) value;
    prim   ind value;
  end-pi;
  dcl-s f  uns(3) dim(1) based(pF);
  dcl-s su uns(5) dim(1) based(pSuma);
  dcl-s i  int(20);
  if prim;
    for i = 1 to n;
      su(i) = f(i);
    endfor;
  else;
    for i = 1 to n;
      su(i) = su(i) + f(i);
    endfor;
  endif;
end-proc;

// Color de un pixel a partir de la suma de sus n muestras
dcl-proc ponSuma;
  dcl-pi *n;
    x  int(10) value;
    t  int(10) value;
    r  uns(10) value;
    gg uns(10) value;
    b  uns(10) value;
    n  int(10) value;
  end-pi;
  dcl-s fil float(4) dim(1) based(pFila);
  dcl-s inv float(4);
  inv = 1.0 / (n * 255);
  if pImRgb = *null;
    fil(4 * x + 1) = fuR;
    fil(4 * x + 2) = fuG;
    fil(4 * x + 3) = fuB;
    fil(4 * x + 4) = r * inv;
    return;
  endif;
  if t = 1;
    gg = r;
    b = r;
  endif;
  fil(4 * x + 1) = r * inv;
  fil(4 * x + 2) = gg * inv;
  fil(4 * x + 3) = b * inv;
  fil(4 * x + 4) = 1;
end-proc;

// Imagen con opacidad: cada muestra pesa lo que tapa
dcl-proc filaConOpacidad;
  dcl-pi *n;
    a  int(10) value;
    z  int(10) value;
    nx int(10) value;
    ny int(10) value;
    pYo pointer value;
    pYa pointer value;
    pFil pointer value;
  end-pi;
  dcl-s fil float(4) dim(1) based(pFil);
  dcl-s sx  int(20) dim(1) based(pSitX);
  dcl-s sa  int(20) dim(1) based(pSitA);
  dcl-s yo  int(20) dim(MAXMUE) based(pYo);
  dcl-s ya  int(20) dim(MAXMUE) based(pYa);
  dcl-s rgb uns(3) dim(1) based(pImRgb);
  dcl-s op  uns(3) dim(1) based(pImA);
  dcl-s x   int(10);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s c   int(20);
  dcl-s c2  int(10);
  dcl-s c3  int(10);
  dcl-s q   uns(10);
  dcl-s al  uns(10);
  dcl-s r   uns(10);
  dcl-s gg  uns(10);
  dcl-s b   uns(10);
  dcl-s inv float(8);
  c2 = %div(imPaso : 2) + 1;
  c3 = imPaso;
  for x = a to z - 1;
    al = 0;
    r = 0;
    gg = 0;
    b = 0;
    for j = 1 to ny;
      for i = 1 to nx;
        q = op(sa(x * nx + i) + ya(j) + 1);
        if q > 0;
          c = sx(x * nx + i) + yo(j);
          al += q;
          r += q * rgb(c + 1);
          gg += q * rgb(c + c2);
          b += q * rgb(c + c3);
        endif;
      endfor;
    endfor;
    fil(4 * x + 4) = al / (255.0 * nx * ny);
    if al > 0;
      inv = 1 / (255.0 * al);
      fil(4 * x + 1) = r * inv;
      fil(4 * x + 2) = gg * inv;
      fil(4 * x + 3) = b * inv;
    endif;
  endfor;
end-proc;

// Lo mismo si la opacidad mide lo que la imagen: se suma columna a columna, y luego las de cada pixel.
// *off si no compensa o no hay memoria.
dcl-s pMedida pointer;                 // cuatro sumas por columna: opacidad, y r g b por ella
dcl-s nMedida int(20);

dcl-proc filaMedida;
  dcl-pi *n ind;
    a  int(10) value;
    z  int(10) value;
    nx int(10) value;
    ny int(10) value;
    pYa pointer value;
    pFil pointer value;
    pSu  pointer value;                // sitio para las sumas de imAW columnas; *null: pMedida
  end-pi;
  dcl-s fil float(4) dim(1) based(pFil);
  dcl-s sa  int(20) dim(1) based(pSitA);
  dcl-s ya  int(20) dim(MAXMUE) based(pYa);
  dcl-s su  uns(10) dim(1) based(pSu);
  dcl-s x   int(10);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s c0  int(20);
  dcl-s c1  int(20);
  dcl-s n   int(20);
  dcl-s c   int(20);
  dcl-s al  uns(10);
  dcl-s r   uns(10);
  dcl-s gg  uns(10);
  dcl-s b   uns(10);
  dcl-s inv float(8);
  c0 = %min(sa(a * nx + 1) : sa(z * nx));
  c1 = %max(sa(a * nx + 1) : sa(z * nx)) + 1;
  n = c1 - c0;
  if n > (z - a) * 4 * nx or z - a < 8;
    return *off;
  endif;
  if pSu = *null and n > nMedida;
    libera(pMedida);
    nMedida = 0;
    pMedida = reserva(n * 16);
    if pMedida = *null;
      return *off;
    endif;
    nMedida = n;
  endif;
  if pSu = *null;
    pSu = pMedida;
  endif;
  for c = 1 to n * 4;
    su(c) = 0;
  endfor;
  for j = 1 to ny;
    sumaMedida(pImA + ya(j) + c0 : pImRgb + (ya(j) + c0) * imPaso : pSu : pSu + n * 4 : pSu + n * 8
               : pSu + n * 12 : n);
  endfor;
  for x = a to z - 1;
    al = 0;
    r = 0;
    gg = 0;
    b = 0;
    for i = 1 to nx;
      c = sa(x * nx + i) - c0 + 1;
      al += su(c);
      r += su(n + c);
      gg += su(2 * n + c);
      b += su(3 * n + c);
    endfor;
    fil(4 * x + 4) = al / (255.0 * nx * ny);
    if al > 0;
      if imPaso = 1;
        gg = r;
        b = r;
      endif;
      inv = 1 / (255.0 * al);
      fil(4 * x + 1) = r * inv;
      fil(4 * x + 2) = gg * inv;
      fil(4 * x + 3) = b * inv;
    endif;
  endfor;
  return *on;
end-proc;

dcl-proc sumaMedida;
  dcl-pi *n;
    pO  pointer value;
    pC  pointer value;
    pA  pointer value;
    pR  pointer value;
    pG1 pointer value;
    pB  pointer value;
    n   int(20) value;
  end-pi;
  dcl-s o   uns(3) dim(1) based(pO);
  dcl-s c   uns(3) dim(1) based(pC);
  dcl-s sA  uns(10) dim(1) based(pA);
  dcl-s sR  uns(10) dim(1) based(pR);
  dcl-s sG  uns(10) dim(1) based(pG1);
  dcl-s sB  uns(10) dim(1) based(pB);
  dcl-s i   int(20);
  if imPaso = 1;
    for i = 1 to n;
      sA(i) = sA(i) + o(i);
      sR(i) = sR(i) + o(i) * c(i);
    endfor;
    return;
  endif;
  for i = 0 to n - 1;
    sA(i + 1) = sA(i + 1) + o(i + 1);
    sR(i + 1) = sR(i + 1) + o(i + 1) * c(3 * i + 1);
    sG(i + 1) = sG(i + 1) + o(i + 1) * c(3 * i + 2);
    sB(i + 1) = sB(i + 1) + o(i + 1) * c(3 * i + 3);
  endfor;
end-proc;

// Una imagen con /Matte viene ya mezclada con ese color: c' = m + a (c - m). Se deshace. Aqui, las de grises, RGB
// e indexadas (su /Matte va en el espacio de la tabla); las demas, en cargaImagen, antes de pasar a RGB.
dcl-proc imQuitaMatte;
  dcl-pi *n ind;
    matte int(20) value;
    esp   int(20) value;
    n     int(10) value;
  end-pi;
  dcl-s m   float(8) dim(MAXCOMP);
  dcl-s pT  pointer;
  dcl-s t   float(8) dim(1) based(pT);
  dcl-s k   int(10);
  dcl-s bien ind;
  if esIndexado(esp);
    esp = espacio(elemento(esp : 2) : -1);
    n = espComp(esp);
  endif;
  if n < 1 or numeros(matte : %addr(m) : MAXCOMP) <> n;
    return *on;                          // mal escrito: como si no estuviera
  endif;
  if esp <> E_RGB and esp <> E_GRIS;
    pT = reserva((MAXCOMP + 3) * BYTESV);
    if pT = *null;
      falla('~no hay memoria para una imagen');
      return *off;
    endif;
    for k = 1 to n;
      t((k - 1) * TANDA + 1) = m(k);
    endfor;
    lote = 1;
    bien = aRgb(esp : pT : pT + MAXCOMP * BYTESV : 0);
    lote = TANDA;
    for k = 1 to 3;
      m(k) = t((MAXCOMP + k - 1) * TANDA + 1);
    endfor;
    libera(pT);
    if not bien;
      return *off;
    endif;
    n = 3;
  endif;
  for k = n + 1 to 3;
    m(k) = m(1);
  endfor;
  for k = 1 to 3;
    imMatte(k) = m(k) * 255;
  endfor;
  fiReparte(FI_MATTE : imH : 16 : imW * imH * 5);
  return *on;
end-proc;

dcl-s imMatte float(8) dim(3);         // el /Matte, de 0 a 255

dcl-proc imMatteFilas;
  dcl-pi *n;
    y0 int(20) value;
    y1 int(20) value;
  end-pi;
  dcl-s c   uns(3) dim(1) based(pImRgb);
  dcl-s pA  pointer;
  dcl-s a   uns(3) dim(1) based(pA);
  dcl-s x   int(20);
  dcl-s y   int(20);
  dcl-s i   int(20);
  dcl-s w   int(20);
  dcl-s wA  int(20);
  dcl-s k   int(10);
  dcl-s o   int(10);
  dcl-s v   float(8);
  w = imW;
  wA = imAW;
  for y = y0 to y1 - 1;
    pA = pImA + %div(y * imAH : imH) * wA;
    for x = 0 to w - 1;
      if wA = w;
        o = a(x + 1);
      else;
        o = a(%div(x * wA : w) + 1);
      endif;
      if o > 0 and o < 255;
        i = (y * w + x) * imPaso;
        for k = 1 to imPaso;
          v = imMatte(k) + (c(i + k) - imMatte(k)) * 255 / o;
          c(i + k) = %int(entre(v : 0 : 255) + 0.5);
        endfor;
      endif;
    endfor;
  endfor;
end-proc;

// ------------------------------------------------------------------ mascara de estampar con un patron
dcl-s esFuente int(10);      // de donde sale el color: F_SOMBRA, F_CAPA o F_LISO
dcl-s pEsFila  pointer;      // otra fila, para lo que deja pasar la mascara
dcl-s esHondo  int(10);      // patrones pintados a traves de una mascara, uno dentro de otro

dcl-proc estampaPatron;
  dcl-pi *n;
    im       int(20) value;
    recursos int(20) value;
  end-pi;
  if esHondo > 3;
    cortes += 1;
    falla('~mascaras con patron demasiado anidadas');
    return;
  endif;
  // el patron puede llevar imagenes dentro: esta se guarda mientras tanto y se vuelve a coger
  imGuarda(im : recursos);
  esHondo += 1;
  if ponFuente(G_RELL : recursos : esHondo * 3);
    if invierte(%addr(g) : %addr(imInv)) and pError = *null and cargaImagen(im : recursos);
      libera(pEsFila);
      pEsFila = reservaCeros(ancho + 2 : 16);
      if pEsFila = *null;
        falla('~no hay memoria para una mascara');
      else;
        esFuente = fuente;
        fuente = F_ESTAMPA;
        nCam = 0;
        rectangulo(0 : 0 : 1 : 1);
        aristasRelleno();
        rasteriza(*off : 1);
        nCam = 0;
      endif;
    endif;
  endif;
  quitaFuente();
  esHondo -= 1;
end-proc;

// Color del patron en la fila, con la opacidad de la mascara
dcl-proc estampaFila;
  dcl-pi *n;
    y int(10) value;
    a int(10) value;
    z int(10) value;
  end-pi;
  dcl-s fil float(4) dim(1) based(pFila);
  dcl-s mas float(4) dim(1) based(pEsFila);
  dcl-s p   pointer;
  dcl-s x   int(10);
  p = pFila;
  pFila = pEsFila;
  imagenFila(y : a : z);
  pFila = p;
  fuente = esFuente;
  colorFila(y : a : z);
  fuente = F_ESTAMPA;
  for x = a + 1 to z;
    fil(4 * x) = fil(4 * x) * mas(4 * x);
  endfor;
end-proc;
