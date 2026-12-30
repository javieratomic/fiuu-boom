**FREE
// Fiuu-Boom: lo que se guarda de las fuentes para no repetirlo: los glifos por su nombre y los
// procedimientos de las Type3, ya descomprimidos.

// ------------------------------------------------------------------ de nombre a numero
// Una tabla es una lista de huecos (potencia de dos): el resumen del nombre (0 = libre) y su numero;
// delante, cuantos huecos son.

dcl-proc tnNueva;            // para n nombres como mucho
  dcl-pi *n pointer;
    n int(20) value;
  end-pi;
  dcl-s p pointer;
  dcl-s t int(20) dim(1) based(p);
  dcl-s h int(20) inz(64);
  dow h < 2 * n;
    h *= 2;
  enddo;
  p = reservaCeros(h * 2 + 1 : 8);
  if p <> *null;
    t(1) = h;
  endif;
  return p;
end-proc;

dcl-proc tnHueco;            // el de ese resumen, o el libre donde iria
  dcl-pi *n int(20);
    p  pointer value;
    cl int(20) value;
  end-pi;
  dcl-s t int(20) dim(1) based(p);
  dcl-s i int(20);
  i = %bitand(%shr(cl : 7) : t(1) - 1);
  dow t(2 * i + 2) <> 0 and t(2 * i + 2) <> cl;
    i = %bitand(i + 1 : t(1) - 1);
  enddo;
  return 2 * i + 2;
end-proc;

dcl-proc tnPon;              // si el nombre ya esta, vale el primero
  dcl-pi *n;
    p  pointer value;
    cl int(20) value;
    v  int(20) value;
  end-pi;
  dcl-s t int(20) dim(1) based(p);
  dcl-s i int(20);
  i = tnHueco(p : cl);
  if t(i) = 0;
    t(i) = cl;
    t(i + 1) = v;
  endif;
end-proc;

dcl-proc tnBusca;            // -1 si no esta
  dcl-pi *n int(20);
    p  pointer value;
    cl int(20) value;
  end-pi;
  dcl-s t int(20) dim(1) based(p);
  dcl-s i int(20);
  if p = *null;
    return -1;
  endif;
  i = tnHueco(p : cl);
  if t(i) = 0;
    return -1;
  endif;
  return t(i + 1);
end-proc;

dcl-proc resumenC;           // resumen de una cadena de C
  dcl-pi *n int(20);
    p pointer value;
  end-pi;
  return resumen(p : largoC(p));
end-proc;

dcl-s foNom   pointer dim(MAXFU);       // glifos por nombre de cada fuente
dcl-s foDatN  pointer dim(MAXFU);       // y de que programa salieron
dcl-s tnMac   pointer;                  // codigos de MacRoman por nombre

// Tabla de nombres de la fuente activa, o *null si no tiene
dcl-proc nombresDe;
  dcl-pi *n pointer;
  end-pi;
  if foDatN(fA) = pFt;
    return foNom(fA);
  endif;
  foNom(fA) = *null;                    // sin soltarla: la de antes puede ser tambien de otra fuente
  foDatN(fA) = pFt;
  if foTipo(fA) = FU_CFF;
    foNom(fA) = nombresCff();
  elseif foTipo(fA) = FU_T1;
    foNom(fA) = nombresT1();
  elseif foTipo(fA) = FU_TT;
    foNom(fA) = nombresTt();
  endif;
  return foNom(fA);
end-proc;

dcl-proc nombresCff;
  dcl-pi *n pointer;
  end-pi;
  dcl-s p   pointer;
  dcl-s i   int(20);
  dcl-s o   int(20);
  dcl-s l   int(20);
  dcl-s sid int(20) inz(0);
  dcl-s cst int(20);
  dcl-s f   int(20);
  dcl-s tr  int(20);                    // tramo del charset
  dcl-s que int(20) inz(0);             // cuantos quedan en el
  p = tnNueva(foNG(fA));
  if p = *null;
    return *null;
  endif;
  cst = ft(X_CST);
  f = fb(cst);
  tr = cst + 1;
  for i = 0 to foNG(fA) - 1;
    if i > 0;                           // como cffSid(i), pero siguiendo los tramos
      if cst <= 2;
        sid = cffSid(i);
      elseif f = 0;
        sid = fw(cst + 1 + 2 * (i - 1));
      elseif que > 0;
        sid += 1;
        que -= 1;
      elseif tr < nFt;
        sid = fw(tr);
        que = fb(tr + 2);
        tr += 3;
        if f = 2;
          que = que * 256 + fb(tr);
          tr += 1;
        endif;
      else;
        sid = 0;
      endif;
    endif;
    if sid < 391;
      tnPon(p : resumenC(nomTab(sid + 1)) : i);
    else;
      o = ixDato(ft(X_STR) : sid - 391 : l);
      if o > 0 and l > 0;
        tnPon(p : resumen(pFt + o : l) : i);
      endif;
    endif;
  endfor;
  return p;
end-proc;

dcl-proc nombresT1;
  dcl-pi *n pointer;
  end-pi;
  dcl-s p   pointer;
  dcl-s pG1 pointer;
  dcl-s gl  int(20) dim(1) based(pG1);
  dcl-s i   int(20);
  p = tnNueva(foNG(fA));
  pG1 = foT1g(fA);
  if p = *null or pG1 = *null;
    return p;
  endif;
  for i = 0 to foNG(fA) - 1;
    tnPon(p : resumen(pFt + gl(i * 4 + 1) : gl(i * 4 + 2)) : i);
  endfor;
  return p;
end-proc;

dcl-proc nombresTt;                     // la tabla post de una TrueType, si lleva nombres
  dcl-pi *n pointer;
  end-pi;
  dcl-s p   pointer;
  dcl-s pG1 pointer;
  dcl-s gl  int(10) dim(1) based(pG1);  // primer glifo + 1 que usa cada nombre propio
  dcl-s t   int(20);
  dcl-s n   int(20);
  dcl-s i   int(20);
  dcl-s k   int(20);
  dcl-s o   int(20);
  dcl-s l   int(20);
  t = ft(X_POST);
  if t = 0 or t >= nFt;
    return *null;
  endif;
  if fl(t) = 65536 or fl(t) = 163840;   // 1: los 258 de Mac, en su orden; 2.5: los mismos, y a cuanto esta cada uno
    p = tnNueva(258);
    n = %min(foNG(fA) : %si(fl(t) = 65536 : 258 : 65535));
    for i = 0 to n - 1;
      k = i;
      if fl(t) = 163840;
        l = fb(t + 34 + i);
        k += l - %si(l > 127 : 256 : 0);
      endif;
      if p <> *null and k >= 0 and k < 258;
        tnPon(p : resumenC(nomTab(1160 + k)) : i);
      endif;
    endfor;
    return p;
  elseif fl(t) <> 131072;
    return *null;
  endif;
  n = fw(t + 32);
  p = tnNueva(n);
  pG1 = reservaCeros(n + 1 : 4);
  if p = *null or pG1 = *null;
    libera(pG1);
    return p;
  endif;
  for i = 0 to n - 1;                   // los 258 primeros nombres no estan en la fuente
    k = fw(t + 34 + 2 * i);
    if k < 258;
      tnPon(p : resumenC(nomTab(1160 + k)) : i);
    elseif k - 258 < n;
      if gl(k - 257) = 0;
        gl(k - 257) = i + 1;
      endif;
    endif;
  endfor;
  k = 0;
  o = t + 34 + 2 * n;
  dow o < nFt and k < n;
    l = fb(o);
    if o + 1 + l <= nFt and l > 0 and gl(k + 1) > 0;
      tnPon(p : resumen(pFt + o + 1 : l) : gl(k + 1) - 1);
    endif;
    o += 1 + l;
    k += 1;
  enddo;
  libera(pG1);
  return p;
end-proc;

dcl-proc codigoMac;                     // codigo de MacRoman de un nombre, o -1
  dcl-pi *n int(10);
    nom pointer value;
  end-pi;
  dcl-s i int(10);
  if tnMac = *null;
    tnMac = tnNueva(256);
    if tnMac = *null;
      return -1;
    endif;
    for i = 0 to 255;
      if nombreEn(3 : i) <> *null;
        tnPon(tnMac : resumenC(nombreEn(3 : i)) : i);
      endif;
    endfor;
  endif;
  return %int(tnBusca(tnMac : resumenC(nom)));
end-proc;

// Los nombres de las codificaciones corrientes, aparte: casi nunca hace falta la lista entera, de 4200
dcl-proc aglComunes;
  // MacRoman los nombra, pero no son de la lista
  aglAnade('NUL 0 HT 0 LF 0 CR 0 DLE 0 DC1 0 DC2 0 DC3 0 DC4 0 RS 0 US 0 DEL 0 nbspace A0');
  aglAnade('space 20 exclam 21 quotedbl 22 numbersign 23 dollar 24 percent 25 ampersand 26 quoteright 2019');
  aglAnade('parenleft 28 parenright 29 asterisk 2A plus 2B comma 2C hyphen 2D period 2E slash 2F zero 30 one 31');
  aglAnade('two 32 three 33 four 34 five 35 six 36 seven 37 eight 38 nine 39 colon 3A semicolon 3B less 3C');
  aglAnade('equal 3D greater 3E question 3F at 40 A 41 B 42 C 43 D 44 E 45 F 46 G 47 H 48 I 49 J 4A K 4B L 4C');
  aglAnade('M 4D N 4E O 4F P 50 Q 51 R 52 S 53 T 54 U 55 V 56 W 57 X 58 Y 59 Z 5A bracketleft 5B backslash 5C');
  aglAnade('bracketright 5D asciicircum 5E underscore 5F quoteleft 2018 a 61 b 62 c 63 d 64 e 65 f 66 g 67 h 68');
  aglAnade('i 69 j 6A k 6B l 6C m 6D n 6E o 6F p 70 q 71 r 72 s 73 t 74 u 75 v 76 w 77 x 78 y 79 z 7A');
  aglAnade('braceleft 7B bar 7C braceright 7D asciitilde 7E exclamdown A1 cent A2 sterling A3 fraction 2044');
  aglAnade('yen A5 florin 192 section A7 currency A4 quotesingle 27 quotedblleft 201C guillemotleft AB');
  aglAnade('guilsinglleft 2039 guilsinglright 203A fi FB01 fl FB02 endash 2013 dagger 2020 daggerdbl 2021');
  aglAnade('periodcentered B7 paragraph B6 bullet 2022 quotesinglbase 201A quotedblbase 201E quotedblright 201D');
  aglAnade('guillemotright BB ellipsis 2026 perthousand 2030 questiondown BF grave 60 acute B4 circumflex 2C6');
  aglAnade('tilde 2DC macron AF breve 2D8 dotaccent 2D9 dieresis A8 ring 2DA cedilla B8 hungarumlaut 2DD');
  aglAnade('ogonek 2DB caron 2C7 emdash 2014 AE C6 ordfeminine AA Lslash 141 Oslash D8 OE 152 ordmasculine BA');
  aglAnade('ae E6 dotlessi 131 lslash 142 oslash F8 oe 153 germandbls DF Eth D0 eth F0 Scaron 160 scaron 161');
  aglAnade('Yacute DD yacute FD Thorn DE thorn FE Zcaron 17D zcaron 17E onehalf BD onequarter BC onesuperior B9');
  aglAnade('threequarters BE threesuperior B3 twosuperior B2 brokenbar A6 minus 2212 multiply D7 Adieresis C4');
  aglAnade('Aring C5 Ccedilla C7 Eacute C9 Ntilde D1 Odieresis D6 Udieresis DC aacute E1 agrave E0');
  aglAnade('acircumflex E2 adieresis E4 atilde E3 aring E5 ccedilla E7 eacute E9 egrave E8 ecircumflex EA');
  aglAnade('edieresis EB iacute ED igrave EC icircumflex EE idieresis EF ntilde F1 oacute F3 ograve F2');
  aglAnade('ocircumflex F4 odieresis F6 otilde F5 uacute FA ugrave F9 ucircumflex FB udieresis FC degree B0');
  aglAnade('registered AE copyright A9 trademark 2122 notequal 2260 infinity 221E plusminus B1 lessequal 2264');
  aglAnade('greaterequal 2265 mu B5 partialdiff 2202 summation 2211 product 220F pi 3C0 integral 222B Omega 2126');
  aglAnade('logicalnot AC radical 221A approxequal 2248 Delta 2206 nbspace A0 Agrave C0 Atilde C3 Otilde D5');
  aglAnade('divide F7 lozenge 25CA ydieresis FF Ydieresis 178 Acircumflex C2 Ecircumflex CA Aacute C1');
  aglAnade('Edieresis CB Egrave C8 Iacute CD Icircumflex CE Idieresis CF Igrave CC Oacute D3 Ocircumflex D4');
  aglAnade('apple F8FF Ograve D2 Uacute DA Ucircumflex DB Ugrave D9 Euro 20AC nonbreakingspace A0 franc 20A3');
  aglAnade('Gbreve 11E gbreve 11F Idotaccent 130 Scedilla 15E scedilla 15F Cacute 106 cacute 107 Ccaron 10C');
  aglAnade('ccaron 10D dcroat 111 f_f FB00 f_i FB01 f_l FB02 f_f_i FB03 f_f_l FB04');
end-proc;

// ------------------------------------------------------------------ glifos de Type3
// Por codigo: donde esta su programa descomprimido y 4 numeros: su largo, y donde empieza (+ 1), que
// valor es y donde acaba la primera imagen en linea que lleva

dcl-s foT3p   pointer dim(MAXFU);       // pointer dim(256)
dcl-s foT3n   pointer dim(MAXFU);       // int(20) dim(1024)
dcl-s foT3m   pointer dim(MAXFU);       // lo que hace falta en cada letra: su /FontMatrix y donde esta su /Resources (o -1)
dcl-s t3Dat   pointer;                  // programa que se esta interpretando y sus numeros
dcl-s t3Num   pointer;
dcl-s t3Total int(20);
dcl-c MAXT3   1073741824;

// Lo que hace falta de la Type3 activa en cada letra, o *null. Buscarlo cada vez en un diccionario con cientos de anchuras
// costaba mas que dibujarla.
dcl-proc t3Fija;
  dcl-pi *n pointer;
  end-pi;
  dcl-s p pointer;
  dcl-s v float(8) dim(6) based(p);
  dcl-s pR pointer;
  dcl-s r int(20) based(pR);
  if foT3m(fA) = *null;
    p = reservaCeros(7 : 8);
    if p = *null;
      falla('no hay memoria para una fuente');
      return *null;
    endif;
    v(1) = 0.001;
    v(4) = 0.001;
    numeros(dato(foDic(fA) : '/FontMatrix') : p : 6);
    pR = p + 48;
    r = dato(foDic(fA) : '/Resources');
    foT3m(fA) = p;
  endif;
  return foT3m(fA);
end-proc;

dcl-proc t3Olvida;                      // lo que se vio de las imagenes en linea de esa fuente
  dcl-pi *n;
    f int(10) value;
  end-pi;
  dcl-s pN  pointer;
  dcl-s num int(20) dim(1024) based(pN);
  dcl-s c   int(10);
  pN = foT3n(f);
  if pN = *null;
    return;
  endif;
  for c = 0 to 255;
    num(4 * c + 2) = 0;
  endfor;
end-proc;

// Programa del glifo c de la fuente Type3 activa. Se queda guardado: no hay que liberarlo.
dcl-proc t3Programa;
  dcl-pi *n pointer;
    c   int(10) value;
    nom pointer value;
    tam int(20);
  end-pi;
  dcl-s pP  pointer;
  dcl-s pro pointer dim(256) based(pP);
  dcl-s pN  pointer;
  dcl-s num int(20) dim(1024) based(pN);
  dcl-s texto1 char(1) dim(300);
  dcl-s f   int(10);
  dcl-s v   int(20);
  f = fA;
  if foT3p(f) = *null;
    foT3p(f) = reservaCeros(256 : 8);
    foT3n(f) = reservaCeros(1024 : 8);
    if foT3p(f) = *null or foT3n(f) = *null;
      falla('~no hay memoria para una fuente');
      return *null;
    endif;
  endif;
  pP = foT3p(f);
  pN = foT3n(f);
  if num(4 * c + 1) = -2;              // ya se busco, y no esta
    return *null;
  elseif num(4 * c + 1) < 0;           // ya se intento, y no se lee
    falla('~una letra Type 3 que no se lee');
    return *null;
  endif;
  if pro(c + 1) = *null;
    compon(%addr(texto1) : '/%.250s' : nom);
    v = dato(dato(foDic(f) : '/CharProcs') : %addr(texto1));
    if v < 0;
      num(4 * c + 1) = -2;
      return *null;
    endif;
    pro(c + 1) = leeOperadores(v : tam);
    if pro(c + 1) = *null;
      num(4 * c + 1) = -1;
      return *null;
    endif;
    num(4 * c + 1) = tam;
    t3Total += tam;
    if t3Total > MAXT3;                // los que no caben no se dibujan, y lo demas si
      t3Total -= tam;
      libera(pro(c + 1));
      pro(c + 1) = *null;
      if fuFalta();
        return *null;
      endif;
      num(4 * c + 1) = -1;
      falla('~programas de glifo demasiado grandes');
      return *null;
    endif;
  endif;
  tam = num(4 * c + 1);
  t3Dat = pro(c + 1);
  t3Num = pN + c * 32;
  return pro(c + 1);
end-proc;

// ------------------------------------------------------------------ contornos ya hechos
// El contorno de un glifo con su matriz y la de la pagina, en unidades de usuario y sin la posicion:
// la misma letra en otro sitio es el mismo camino, movido.
dcl-c MAXCON   4096;         // potencia de dos
dcl-c MAXCONP  600000;       // puntos guardados; al pasarse se empieza de cero

dcl-s coClave float(8) dim(40960);      // 10 por contorno: fuente, glifo + 1, matG 1-4 y g 1-4
dcl-s coIni   int(10) dim(MAXCON);      // primer punto y cuantos
dcl-s coN     int(10) dim(MAXCON);
dcl-s pCoX    pointer;                  // float(8)
dcl-s pCoY    pointer;
dcl-s pCoM    pointer;                  // uns(3)
dcl-s coPag   ind dim(MAXCON);          // solo vale en esta pagina: se hizo ya sin instrucciones que gastar
dcl-s coHayPag ind;                     // hay alguno de esos
dcl-s nCo     int(10);
dcl-s coVez   int(20);                  // las veces que se ha empezado de cero, o que se ha quitado alguno
dcl-s coCaja  float(8) dim(16384);      // de cada uno, x0 y0 x1 y1

// El sitio que le toca a un glifo, su clave y si es el que esta guardado ahi
dcl-proc contornoSitio;
  dcl-pi *n int(10);
    gid   int(10) value;
    pCla  pointer value;
    igual ind;
  end-pi;
  dcl-s cla  float(8) dim(10) based(pCla);
  dcl-s bits uns(20) dim(10) based(pCla);
  dcl-s h    uns(20) inz(0);
  dcl-s pV   pointer;
  dcl-s v    float(8) dim(10) based(pV);
  dcl-s s    int(10);
  dcl-s i    int(10);
  cla(1) = fA;
  cla(2) = gid + 1;
  for i = 1 to 4;
    cla(i + 2) = matG(i);
    cla(i + 6) = g(i);
  endfor;
  for i = 1 to 10;
    h = %bitxor(h : bits(i)) * 5871781006564002453;
    h = %bitxor(h : %shr(h : 32));
  endfor;
  s = %int(%bitand(h : MAXCON - 1));
  pV = %addr(coClave) + s * 80;
  igual = *on;
  for i = 1 to 10;
    igual = igual and v(i) = cla(i);
  endfor;
  return s;
end-proc;

dcl-proc contornosFuera;
  dcl-s i int(10);
  nCo = 0;
  coVez += 1;
  for i = 1 to MAXCON * 10;
    coClave(i) = 0;
  endfor;
end-proc;

// Al empezar una pagina, fuera los que se quedaron sin colocar en la anterior: en esta puede haber para ellos
dcl-proc contornosDePagina;
  dcl-s i int(10);
  if not coHayPag;
    return;
  endif;
  coHayPag = *off;
  coVez += 1;                           // los formularios apuntados pueden llevar alguno
  for i = 1 to MAXCON;
    if coPag(i);
      coPag(i) = *off;
      coClave(10 * i - 9) = 0;
    endif;
  endfor;
end-proc;

// Anade al camino el contorno de un glifo de la fuente activa
dcl-proc contornoDe;
  dcl-pi *n;
    gid int(10) value;
  end-pi;
  dcl-s cx  float(8) dim(1) based(pCx);
  dcl-s cy  float(8) dim(1) based(pCy);
  dcl-s ox  float(8) dim(1) based(pCoX);
  dcl-s oy  float(8) dim(1) based(pCoY);
  dcl-s cla float(8) dim(10);
  dcl-s pV  pointer;
  dcl-s s   int(10);
  dcl-s i   int(10);
  dcl-s n   int(20);
  dcl-s tx  float(8);
  dcl-s ty  float(8);
  dcl-s igual ind;
  if nCam <> 0 or foTipo(fA) = FU_T3;   // varias letras en un camino: sin guardar
    contorno(gid);
    return;
  endif;
  if pCoX = *null;
    pCoX = reserva(MAXCONP * 8);
    pCoY = reserva(MAXCONP * 8);
    pCoM = reserva(MAXCONP);
    if pCoX = *null or pCoY = *null or pCoM = *null;
      pCoX = *null;
      contorno(gid);
      return;
    endif;
  endif;
  s = contornoSitio(gid : %addr(cla) : igual);
  pV = %addr(coClave) + s * 80;
  tx = matG(5);
  ty = matG(6);
  if igual;
    n = coN(s + 1);
    if n = 0;
      return;
    endif;
    if n > capCam;                      // punto() hace sitio de sobra
      igual = *off;
    endif;
  endif;
  if not igual;
    matG(5) = 0;
    matG(6) = 0;
    contorno(gid);
    matG(5) = tx;
    matG(6) = ty;
    n = nCam;
    if n < MAXCONP / 4 and pError = *null;
      if nCo + n > MAXCONP;
        colaSinLetras();
        contornosFuera();
      endif;
      coPag(s + 1) = tiAgota;
      coHayPag = coHayPag or tiAgota;
      copia(pV : %addr(cla) : 80);
      coIni(s + 1) = nCo;
      coN(s + 1) = %int(n);
      if n > 0;
        copia(pCoX + nCo * 8 : pCx : n * 8);
        copia(pCoY + nCo * 8 : pCy : n * 8);
        copia(pCoM + nCo : pCm : n);
      endif;
      coCaja(4 * s + 1) = 1e30;
      coCaja(4 * s + 2) = 1e30;
      coCaja(4 * s + 3) = -1e30;
      coCaja(4 * s + 4) = -1e30;
      for i = 1 to %int(n);
        coCaja(4 * s + 1) = %min(coCaja(4 * s + 1) : cx(i));
        coCaja(4 * s + 2) = %min(coCaja(4 * s + 2) : cy(i));
        coCaja(4 * s + 3) = %max(coCaja(4 * s + 3) : cx(i));
        coCaja(4 * s + 4) = %max(coCaja(4 * s + 4) : cy(i));
      endfor;
      nCo += %int(n);
    endif;
    for i = 1 to %int(n);
      cx(i) = cx(i) + tx;
      cy(i) = cy(i) + ty;
    endfor;
  else;
    copia(pCm : pCoM + coIni(s + 1) : n);
    for i = 1 to %int(n);
      cx(i) = ox(coIni(s + 1) + i) + tx;
      cy(i) = oy(coIni(s + 1) + i) + ty;
    endfor;
  endif;
  nCam = n;
  if n > 0;
    camX = cx(n);
    camY = cy(n);
  endif;
end-proc;
