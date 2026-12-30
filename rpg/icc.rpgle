**FREE
// Fiuu-Boom: perfiles ICC (ICC.1:2010) de los espacios /ICCBased: grises con su curva, RGB de matriz y curvas,
// y tablas de color (mft1, mft2 y mAB), tambien las de grises. Los que dan lo mismo que sRGB, y los que no se
// entienden, siguen siendo el espacio de dispositivo con esos componentes.

dcl-c MAXIC   256;
dcl-c IC_MAXTAM 33554432;     // un perfil no ocupa esto ni de lejos
dcl-c IC_NADA  1;            // como el de dispositivo
dcl-c IC_GRIS  2;
dcl-c IC_MATRIZ 3;
dcl-c IC_TABLA 4;

dcl-s icPos   int(20) dim(MAXIC);       // el stream + 1
dcl-s icTipo  int(10) dim(MAXIC);
dcl-s icDat   pointer dim(MAXIC);       // el perfil entero
dcl-s icTam   int(20) dim(MAXIC);
dcl-s icEt    int(20) dim(1024);        // 4 por perfil: donde empiezan sus curvas o su tabla
dcl-s icMat   float(8) dim(2304);       // 9 por perfil: de lineal del perfil a lineal de sRGB
dcl-s icRej   pointer dim(MAXIC);       // la tabla ya pasada a RGB, float(4), para las imagenes
dcl-s icN     int(10) dim(MAXIC);
dcl-s icUlt   int(10);
dcl-c IC_TODOS 134217728;    // bytes de los guardados, desde los que se sueltan los mas viejos
dcl-s icPesan int(20);

// Del perfil abierto; fuera de el, ceros
dcl-s pIc     pointer;
dcl-s nIc     int(20);

dcl-proc icByte;
  dcl-pi *n int(10);
    o int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(pIc);
  if o < 0 or o >= nIc;
    return 0;
  endif;
  return b(o + 1);
end-proc;

dcl-proc ic16;
  dcl-pi *n int(10);
    o int(20) value;
  end-pi;
  return icByte(o) * 256 + icByte(o + 1);
end-proc;

dcl-proc ic32;
  dcl-pi *n int(20);
    o int(20) value;
  end-pi;
  dcl-s v int(20);
  v = ic16(o);
  return v * 65536 + ic16(o + 2);
end-proc;

dcl-proc icFijo;             // s15Fixed16
  dcl-pi *n float(8);
    o int(20) value;
  end-pi;
  dcl-s v int(20);
  v = ic32(o);
  if v >= 2147483648;
    v -= 4294967296;
  endif;
  return v / 65536.0;
end-proc;

// Donde empieza una etiqueta (4 letras, como numero); -1 si no esta y -2 si esta y no se puede leer. La que se sale del
// perfil, o del tamano que dice su cabecera, es como si no estuviera. Si cabe, su tamano no dice cuanto ocupa: los hay
// que declaran de menos con los datos enteros, y esos se miden contra el final del perfil
dcl-proc icMarca;
  dcl-pi *n int(20);
    m int(20) value;
  end-pi;
  dcl-s i int(20);
  dcl-s o int(20);
  dcl-s t int(20);
  for i = 0 to %min(ic32(128) : 200) - 1;
    if ic32(132 + 12 * i) = m;
      o = ic32(136 + 12 * i);
      t = ic32(140 + 12 * i);
      if o < 128 or t = 0 or o + t > %min(ic32(0) : nIc);
        return -1;
      endif;
      return %si(t >= 8 and o + 12 <= nIc : o : -2);
    endif;
  endfor;
  return -1;
end-proc;

// Muestras seguidas de 8 o 16 bits, de 0 a 1, interpoladas
dcl-proc icTramo;
  dcl-pi *n float(8);
    o  int(20) value;
    n  int(20) value;
    by int(10) value;
    x  float(8) value;
  end-pi;
  dcl-s i int(20);
  dcl-s f float(8);
  dcl-s a float(8);
  dcl-s b float(8);
  x = %min(%max(x : 0) : 1) * (n - 1);
  i = %int(%min(x : %max(n - 2 : 0) + 0.0));
  f = x - i;
  if by = 1;
    a = icByte(o + i) / 255.0;
    b = icByte(o + i + 1) / 255.0;
  else;
    a = ic16(o + 2 * i) / 65535.0;
    b = ic16(o + 2 * i + 2) / 65535.0;
  endif;
  return a + f * (b - a);
end-proc;

dcl-proc icCurva;            // curv o para
  dcl-pi *n float(8);
    o int(20) value;
    x float(8) value;
  end-pi;
  dcl-s n int(20);
  dcl-s t int(10);
  dcl-s p float(8) dim(7);
  dcl-s i int(10);
  if o < 0;
    return x;
  endif;
  x = %min(%max(x : 0) : 1);
  if ic32(o) = 1668641398;             // curv
    n = ic32(o + 8);
    if n = 0;
      return x;
    elseif n = 1;
      return cPotencia(x : ic16(o + 12) / 256.0);
    endif;
    if o + 12 + 2 * n > nIc;
      return x;
    endif;
    return icTramo(o + 12 : n : 2 : x);
  elseif ic32(o) <> 1885434465;        // para
    return x;
  endif;
  t = ic16(o + 8);
  for i = 1 to 7;
    p(i) = icFijo(o + 8 + 4 * i);
  endfor;
  if t = 0;
    return cPotencia(x : p(1));
  elseif t = 1 or t = 2;
    if x * p(2) + p(3) < 0;
      return %si(t = 2 : p(4) : 0.0);
    endif;
    return cPotencia(x * p(2) + p(3) : p(1)) + %si(t = 2 : p(4) : 0.0);
  elseif t = 3 or t = 4;
    if x < p(5);
      return x * p(4) + %si(t = 4 : p(7) : 0.0);
    endif;
    return cPotencia(%max(x * p(2) + p(3) : 0) : p(1)) + %si(t = 4 : p(6) : 0.0);
  endif;
  return x;
end-proc;

dcl-proc icLargo;            // lo que ocupa una curva, hasta la siguiente
  dcl-pi *n int(20);
    o int(20) value;
  end-pi;
  dcl-s n int(20);
  if ic32(o) = 1668641398;
    n = 12 + 2 * ic32(o + 8);
  else;
    n = 12 + 4 * %si(ic16(o + 8) = 0 : 1 : %si(ic16(o + 8) = 4 : 7 : ic16(o + 8) + 2));
  endif;
  return %div(n + 3 : 4) * 4;
end-proc;

dcl-proc icCaben;            // estan enteras las n curvas seguidas que empiezan en o?
  dcl-pi *n ind;
    o int(20) value;
    n int(10) value;
  end-pi;
  dcl-s i int(10);
  dcl-s j int(10);
  for i = 1 to n;
    if o < 0 or o + 12 > nIc or (ic32(o) <> 1668641398 and (ic32(o) <> 1885434465 or ic16(o + 8) > 4));
      return *off;
    endif;
    j = %si(ic32(o) = 1668641398 : %rem(ic32(o + 8) : 2) * 2 : 0);     // lo que la redondea a cuatro puede faltar
    o += icLargo(o);
    if o - j > nIc;
      return *off;
    endif;
  endfor;
  return *on;
end-proc;

dcl-proc icEntera;           // esta entera la tabla de n componentes que empieza en o? De un solo punto por lado no es una tabla
  dcl-pi *n ind;
    o int(20) value;
    n int(10) value;
  end-pi;
  dcl-s t   int(20);
  dcl-s c   int(20);
  dcl-s i   int(10);
  dcl-s by  int(10);
  dcl-s mem float(8);
  t = ic32(o);
  if t <> 1832993312;                  // mft1 y mft2: las curvas de entrada, la tabla y las de salida
    by = %si(t = 1835430961 : 1 : 2);
    if icByte(o + 10) < 2 or (by = 2 and (ic16(o + 48) < 2 or ic16(o + 50) < 2));
      return *off;
    endif;
    mem = 3;
    for i = 1 to n;
      mem = mem * icByte(o + 10);
    endfor;
    return mem * by + %si(by = 1 : 48 + 256 * (n + 3) : 52 + 2 * (n * ic16(o + 48) + 3 * ic16(o + 50))) <= nIc - o;
  endif;
  c = ic32(o + 24);
  if c > 0;
    by = icByte(o + c + 16);
    mem = 3 * by;
    for i = 1 to n;
      if icByte(o + c + i - 1) < 2;
        return *off;
      endif;
      mem = mem * icByte(o + c + i - 1);
    endfor;
    if (by <> 1 and by <> 2) or c + 20 + mem > nIc - o;
      return *off;
    endif;
  elseif n <> 3;
    return *off;
  endif;
  return (ic32(o + 28) = 0 or icCaben(o + ic32(o + 28) : n)) and (c = 0 or ic32(o + 20) = 0 or icCaben(o + ic32(o + 20) : 3))
         and (ic32(o + 16) = 0 or ic32(o + 16) + 48 <= nIc - o) and (ic32(o + 12) = 0 or icCaben(o + ic32(o + 12) : 3));
end-proc;

// Un color por una tabla (etiqueta en o), a XYZ relativo a D50
dcl-proc icTabla;
  dcl-pi *n;
    o  int(20) value;
    pE pointer value;        // hasta 4 entradas
    pX pointer value;
  end-pi;
  dcl-s e  float(8) dim(4) based(pE);
  dcl-s xx float(8) dim(3) based(pX);
  dcl-s v  float(8) dim(4);
  dcl-s s  float(8) dim(3);
  dcl-s r  float(8) dim(3);
  dcl-s k0 int(20) dim(4);
  dcl-s fr float(8) dim(4);
  dcl-s sa int(20) dim(4);
  dcl-s la int(20) dim(4);
  dcl-s t  int(20);
  dcl-s n  int(10);
  dcl-s ne int(20);
  dcl-s ns int(20);
  dcl-s by int(10) inz(2);
  dcl-s q  int(20);
  dcl-s c  int(20);
  dcl-s i  int(10);
  dcl-s j  int(10);
  dcl-s p  float(8);
  dcl-s u  float(8);
  t = ic32(o);
  n = icByte(o + 8);
  if t = 1832993312;                   // mAB: curvas A, tabla, curvas M, matriz y curvas B
    q = ic32(o + 28);
    for i = 1 to n;
      v(i) = %min(%max(e(i) : 0) : 1);
      if q > 0;
        v(i) = icCurva(o + q : v(i));
        q += icLargo(o + q);
      endif;
    endfor;
    c = ic32(o + 24);
    by = icByte(o + c + 16);
    for i = 1 to n;
      la(i) = icByte(o + c + i - 1);
    endfor;
    c = %si(c > 0 : o + c + 20 : 0);
  else;                                // mft1 y mft2
    ne = 256;
    ns = 256;
    q = o + 48;
    if t = 1835430961;
      by = 1;
    else;
      ne = ic16(o + 48);
      ns = ic16(o + 50);
      q = o + 52;
    endif;
    for i = 1 to n;
      v(i) = icTramo(q + (i - 1) * ne * by : ne : by : e(i));
      la(i) = icByte(o + 10);
    endfor;
    c = q + n * ne * by;
  endif;
  if c > 0;
    q = 3 * by;                        // el ultimo componente es el que mas corre
    for i = n downto 1;
      sa(i) = q;
      q *= la(i);
      u = %min(%max(v(i) : 0) : 1) * (la(i) - 1);
      k0(i) = %min(%int(u) : %max(la(i) - 2 : 0));
      fr(i) = u - k0(i);
    endfor;
    for i = 1 to 3;
      s(i) = 0;
    endfor;
    for j = 0 to %shl(1 : n) - 1;
      p = 1;
      q = c;
      for i = 1 to n;
        if %bitand(%shr(j : i - 1) : 1) = 1;
          p = p * fr(i);
          q += (k0(i) + 1) * sa(i);
        else;
          p = p * (1 - fr(i));
          q += k0(i) * sa(i);
        endif;
      endfor;
      if p > 0;
        for i = 1 to 3;
          s(i) = s(i) + p * %si(by = 1 : icByte(q + i - 1) / 255.0 : ic16(q + 2 * i - 2) / 65535.0);
        endfor;
      endif;
    endfor;
  else;
    for i = 1 to 3;
      s(i) = v(i);
    endfor;
  endif;
  if t = 1832993312;
    q = ic32(o + 20);
    if q > 0 and ic32(o + 24) > 0;
      for i = 1 to 3;
        s(i) = icCurva(o + q : s(i));
        q += icLargo(o + q);
      endfor;
    endif;
    q = ic32(o + 16);
    if q > 0;
      for i = 1 to 3;
        r(i) = icFijo(o + q + 32 + 4 * i);
        for j = 1 to 3;
          r(i) = r(i) + icFijo(o + q + 12 * (i - 1) + 4 * (j - 1)) * s(j);
        endfor;
      endfor;
      copia(%addr(s) : %addr(r) : 24);
    endif;
    q = ic32(o + 12);
    if q > 0;
      for i = 1 to 3;
        s(i) = icCurva(o + q : s(i));
        q += icLargo(o + q);
      endfor;
    endif;
  else;
    ne = 3 * by;                       // las curvas de salida van detras de la tabla
    for i = 1 to n;
      ne *= la(i);
    endfor;
    q = c + ne;
    for i = 1 to 3;
      s(i) = icTramo(q + (i - 1) * ns * by : ns : by : s(i));
    endfor;
  endif;
  if ic32(20) = 1482250784;            // XYZ
    for i = 1 to 3;
      xx(i) = s(i) * 65535 / 32768;
    endfor;
    return;
  endif;
  if t = 1835430962;                   // mft2 usa la escala antigua de 16 bits
    u = 65535 / 65280.0;
    for i = 1 to 3;
      s(i) = s(i) * u;
    endfor;
  endif;
  u = (s(1) * 100 + 16) / 116;
  xx(1) = labInv(u + (s(2) * 255 - 128) / 500) * 0.9642;
  xx(2) = labInv(u);
  xx(3) = labInv(u - (s(3) * 255 - 128) / 200) * 0.8249;
end-proc;

// Un color del perfil k a sRGB, de 0 a 1
dcl-proc icColor;
  dcl-pi *n;
    k  int(10) value;
    pE pointer value;
    pS pointer value;
  end-pi;
  dcl-s e float(8) dim(4) based(pE);
  dcl-s s float(8) dim(3) based(pS);
  dcl-s x float(8) dim(3);
  dcl-s i int(10);
  dcl-s o int(10);
  pIc = icDat(k);
  nIc = icTam(k);
  o = (k - 1) * 9;
  if icTipo(k) = IC_GRIS;
    s(1) = gammaSrgb(icCurva(icEt(4 * k - 3) : e(1)));
    s(2) = s(1);
    s(3) = s(1);
    return;
  endif;
  if icTipo(k) = IC_MATRIZ;
    for i = 1 to 3;
      x(i) = icCurva(icEt(4 * k - 4 + i) : e(i));
    endfor;
  else;
    icTabla(icEt(4 * k - 3) : pE : %addr(x));
  endif;
  for i = 1 to 3;
    s(i) = gammaSrgb(icMat(o + 3 * i - 2) * x(1) + icMat(o + 3 * i - 1) * x(2) + icMat(o + 3 * i) * x(3));
  endfor;
end-proc;

dcl-proc icAbre;             // mira de que clase es el perfil k y lo deja listo
  dcl-pi *n int(10);
    k int(10) value;
  end-pi;
  dcl-s xy  float(8) dim(9);           // primarios, por columnas
  dcl-s aS  float(8) dim(9);           // de XYZ con blanco D50 a sRGB lineal
  dcl-s e   float(8) dim(4);
  dcl-s s   float(8) dim(3);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s c   int(10);
  dcl-s o   int(20);
  dcl-s t   int(20);
  dcl-s n   int(10);
  dcl-s mem float(8);
  n = icN(k);
  pIc = icDat(k);
  nIc = icTam(k);
  if nIc < 144 or ic32(36) <> 1633907568;                  // acsp
    return IC_NADA;
  endif;
  o = ic32(16);
  if o <> %si(n = 1 : 1196573017 : %si(n = 3 : 1380401696 : 1129142603));   // GRAY, RGB o CMYK
    return IC_NADA;
  endif;
  if ic32(20) <> 1482250784 and ic32(20) <> 1281450528;    // XYZ o Lab
    return IC_NADA;
  endif;
  aS(1) = 3.1338561;
  aS(2) = -1.6168667;
  aS(3) = -0.4906146;
  aS(4) = -0.9787684;
  aS(5) = 1.9161415;
  aS(6) = 0.0334540;
  aS(7) = 0.0719453;
  aS(8) = -0.2289914;
  aS(9) = 1.4052427;
  if n = 1 and icMarca(1093812784) = -1;                   // sin A2B0, que va antes que la curva
    icEt(4 * k - 3) = icMarca(1800688195);                 // kTRC
    icTipo(k) = IC_GRIS;
    if icEt(4 * k - 3) < 0 or ic32(20) <> 1482250784 or not icCaben(%max(icEt(4 * k - 3) : 0) : 1);
      return IC_NADA;
    endif;
  else;
    o = icMarca(1093812784);                               // A2B0
    if o <> -1;
      t = ic32(o);
      if icByte(o + 8) <> n or icByte(o + 9) <> 3 or (t <> 1832993312 and t <> 1835430961 and t <> 1835430962);
        return IC_NADA;
      endif;
      if not icEntera(o : n);
        return IC_NADA;
      endif;
      icTipo(k) = IC_TABLA;
      icEt(4 * k - 3) = o;
      copia(%addr(icMat) + (k - 1) * 72 : %addr(aS) : 72);
    elseif n = 3;
      for j = 1 to 3;
        icEt(4 * k - 4 + j) = icMarca(%si(j = 1 : 1918128707 : %si(j = 2 : 1733579331 : 1649693251)));       // rTRC gTRC bTRC
        if icEt(4 * k - 4 + j) < 0 or not icCaben(%max(icEt(4 * k - 4 + j) : 0) : 1);
          return IC_NADA;
        endif;
        o = icMarca(%si(j = 1 : 1918392666 : %si(j = 2 : 1733843290 : 1649957210)));    // rXYZ gXYZ bXYZ
        if o < 0 or o + 20 > nIc;
          return IC_NADA;
        endif;
        for i = 0 to 2;
          xy(3 * i + j) = icFijo(o + 8 + 4 * i);
        endfor;
      endfor;
      for i = 0 to 2;
        for j = 1 to 3;
          mem = 0;
          for c = 0 to 2;
            mem += aS(3 * i + c + 1) * xy(3 * c + j);
          endfor;
          icMat((k - 1) * 9 + 3 * i + j) = mem;
        endfor;
      endfor;
      icTipo(k) = IC_MATRIZ;
    else;
      return IC_NADA;
    endif;
  endif;
  if n = 4;
    return icTipo(k);
  endif;
  mem = 0;                                                 // cuanto se aparta de sRGB, en 125 colores
  for i = 0 to 124;
    e(1) = %rem(i : 5) / 4.0;
    e(2) = %rem(%div(i : 5) : 5) / 4.0;
    e(3) = %div(i : 25) / 4.0;
    icColor(k : %addr(e) : %addr(s));
    for j = 1 to 3;
      mem = %max(mem : %abs(s(j) - e(%si(n = 1 : 1 : j))));
    endfor;
  endfor;
  if not (mem > 0.012);
    return IC_NADA;
  endif;
  return icTipo(k);
end-proc;

// El sitio de un perfil, leyendolo si hace falta; 0 si es como el espacio de dispositivo
dcl-proc icDe;
  dcl-pi *n int(10);
    st int(20) value;
    n  int(10) value;
  end-pi;
  dcl-s k int(10);
  dcl-s i int(10);
  dcl-s jh ind;
  dcl-s fj ind;
  if st < 0;
    return 0;
  endif;
  for k = 1 to MAXIC;
    if icPos(k) = st + 1 and icN(k) = n;
      return %si(icTipo(k) = IC_NADA : 0 : k);
    endif;
  endfor;
  if pError <> *null;
    return 0;
  endif;
  icUlt = %rem(icUlt : MAXIC) + 1;
  k = icUlt;
  if icDat(k) <> *null;
    icPesan -= icTam(k);
  endif;
  libera(icDat(k));
  libera(icRej(k));
  icDat(k) = *null;
  icRej(k) = *null;
  icPos(k) = 0;
  i = k;
  jh = jxHay;                          // se puede estar a mitad de una imagen
  fj = fJpeg;
  dow icPesan > IC_TODOS;              // los mas viejos, que son los que siguen: uno de treinta megas se comprime a nada
    i = %rem(i : MAXIC) + 1;
    if i = k;
      leave;
    endif;
    if icDat(i) <> *null;
      icPesan -= icTam(i);
      libera(icDat(i));
      libera(icRej(i));
      icDat(i) = *null;
      icRej(i) = *null;
      icPos(i) = 0;
    endif;
  enddo;
  icDat(k) = leeStream(st : icTam(k));
  jxHay = jh;
  fJpeg = fj;
  pError = *null;                      // un perfil roto no estropea la pagina
  icN(k) = n;
  icTipo(k) = IC_NADA;
  if icDat(k) <> *null and icTam(k) <= IC_MAXTAM;
    icTipo(k) = icAbre(k);
  endif;
  icPos(k) = st + 1;
  if icTipo(k) = IC_NADA;
    libera(icDat(k));
    icDat(k) = *null;
    return 0;
  endif;
  icPesan += icTam(k);
  return k;
end-proc;

dcl-proc icOlvida;                     // los que no se han podido leer
  dcl-s k int(10);
  for k = 1 to MAXIC;
    if icTipo(k) = IC_NADA;
      icPos(k) = 0;
    endif;
  endfor;
end-proc;

// La tabla de un perfil pasada a RGB en una rejilla igual en todos los ejes: 17 por lado con 4 tintas, 33 con 3
dcl-proc icRejilla;
  dcl-pi *n ind;
    k int(10) value;
  end-pi;
  dcl-s pR pointer;
  dcl-s r float(4) dim(1) based(pR);
  dcl-s e float(8) dim(4);
  dcl-s s float(8) dim(3);
  dcl-s la int(10);
  dcl-s n int(20) inz(1);
  dcl-s i int(20);
  dcl-s v int(20);
  dcl-s c int(10);
  if icRej(k) <> *null;
    return *on;
  endif;
  la = %si(icN(k) = 4 : 17 : 33);
  for c = 1 to icN(k);
    n *= la;
  endfor;
  pR = reserva(n * 16);
  if pR = *null;
    return *off;
  endif;
  for i = 0 to n - 1;
    v = i;
    for c = icN(k) downto 1;
      e(c) = %rem(v : la) / (la - 1.0);
      v = %div(v : la);
    endfor;
    icColor(k : %addr(e) : %addr(s));
    for c = 1 to 3;
      r(4 * i + c) = s(c);
    endfor;
    r(4 * i + 4) = 0;
  endfor;
  icRej(k) = pR;
  return *on;
end-proc;

// Un lote de colores de un perfil a RGB
dcl-proc icLote;
  dcl-pi *n;
    k    int(10) value;
    pIn  pointer value;
    pRgb pointer value;
  end-pi;
  dcl-s ent float(8) dim(1) based(pIn);
  dcl-s sal float(8) dim(1) based(pRgb);
  dcl-s pR  pointer;
  dcl-s r   float(4) dim(1) based(pR);
  dcl-s e   float(8) dim(4);
  dcl-s s   float(8) dim(3);
  dcl-s f   float(8) dim(4);
  dcl-s sa  int(20) dim(4);
  dcl-s n   int(10);
  dcl-s la  int(10);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s c   int(10);
  dcl-s o   int(20);
  dcl-s q   int(20);
  dcl-s p   float(8);
  dcl-s u   float(8);
  dcl-s igual ind;
  n = icN(k);
  if lote > 256 and icTipo(k) = IC_TABLA and n > 1;
    if icRejilla(k);
      pR = icRej(k);
    endif;
  endif;
  la = %si(n = 4 : 17 : 33);
  q = 4;
  for c = n downto 1;
    sa(c) = q;
    q *= la;
  endfor;
  for i = 1 to lote;
    igual = i > 1;
    for c = 1 to n;
      u = %min(%max(ent((c - 1) * TANDA + i) : 0) : 1);
      igual = igual and u = e(c);
      e(c) = u;
    endfor;
    if not igual;                      // si no, el mismo de antes
      if pR = *null;
        icColor(k : %addr(e) : %addr(s));
      else;
        o = 0;
        for c = 1 to n;
          u = e(c) * (la - 1);
          q = %min(%int(u) : la - 2);
          f(c) = u - q;
          o += q * sa(c);
        endfor;
        for c = 1 to 3;
          s(c) = 0;
        endfor;
        for j = 0 to %shl(1 : n) - 1;
          p = 1;
          q = o;
          for c = 1 to n;
            if %bitand(%shr(j : c - 1) : 1) = 1;
              p = p * f(c);
              q += sa(c);
            else;
              p = p * (1 - f(c));
            endif;
          endfor;
          if p > 0;
            for c = 1 to 3;
              s(c) = s(c) + p * r(q + c);
            endfor;
          endif;
        endfor;
      endif;
    endif;
    for c = 1 to 3;
      sal((c - 1) * TANDA + i) = s(c);
    endfor;
  endfor;
end-proc;

dcl-s icGr    pointer;                 // la rejilla de la imagen que se esta pasando a RGB
dcl-s icGo    int(20) dim(1024);       // de cada valor de cada componente: su sitio en ella
dcl-s icGp    float(4) dim(1024);      // y cuanto pesa el siguiente
dcl-s icGs    int(20) dim(4);          // lo que hay de uno al siguiente

// Una fila de una imagen de 3 o 4 componentes de 8 bits, por la rejilla
dcl-proc icFila;
  dcl-pi *n;
    pF pointer value;
    pR pointer value;
    n  int(10) value;
  end-pi;
  dcl-s f uns(3) dim(1) based(pF);
  dcl-s r uns(3) dim(1) based(pR);
  dcl-s p1 pointer;
  dcl-s p2 pointer;
  dcl-s a1 float(4) dim(4) based(p1);
  dcl-s a2 float(4) dim(4) based(p2);
  dcl-s a float(4) dim(32);
  dcl-s x int(20);
  dcl-s o int(20);
  dcl-s c int(10);
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s w float(4);
  dcl-s igual ind;
  for x = 0 to imW - 1;
    o = 0;
    igual = x > 0;
    for c = 1 to n;
      i = f(x * n + c);
      if x > 0;
        igual = igual and i = f(x * n + c - n);
      endif;
      o += icGo((c - 1) * 256 + i + 1);
    endfor;
    if igual;
      for c = 1 to 3;
        r(3 * x + c) = r(3 * x + c - 3);
      endfor;
      iter;
    endif;
    w = icGp((n - 1) * 256 + f(x * n + n) + 1);          // el ultimo componente: vecinos seguidos
    for j = 0 to %shl(1 : n - 1) - 1;
      p1 = icGr + (o + %bitand(j : 1) * icGs(1) + %bitand(%shr(j : 1) : 1) * icGs(2)
           + %si(n = 4 : %bitand(%shr(j : 2) : 1) * icGs(3) : 0)) * 4;
      p2 = p1 + 16;
      for c = 1 to 4;
        a(4 * j + c) = a1(c) + w * (a2(c) - a1(c));
      endfor;
    endfor;
    if n = 4;
      w = icGp(512 + f(x * n + 3) + 1);
      for j = 1 to 16;
        a(j) = a(j) + w * (a(j + 16) - a(j));
      endfor;
    endif;
    w = icGp(256 + f(x * n + 2) + 1);
    for j = 1 to 8;
      a(j) = a(j) + w * (a(j + 8) - a(j));
    endfor;
    w = icGp(f(x * n + 1) + 1);
    for c = 1 to 3;
      r(3 * x + c) = %int(%min(%max((a(c) + w * (a(c + 4) - a(c))) * 255 + 0.5 : 0) : 255));
    endfor;
  endfor;
end-proc;

// Una imagen de 3 o 4 componentes de 8 bits con su perfil, a pImRgb: 1 si lo ha hecho, 0 si no es de esas, -1 si hay un error
dcl-s icLi  float(4) dim(768);          // curvas de una imagen de 8 bits, su matriz por 4096 y, de lineal a 8 bits, ya redondeado
dcl-s icM   float(4) dim(9);
dcl-s icGa  uns(3) dim(4097);

dcl-proc icFilaMat;                     // n pixeles
  dcl-pi *n;
    pD pointer value;
    pR pointer value;
    n  int(20) value;
  end-pi;
  dcl-s d uns(3) dim(1) based(pD);
  dcl-s r uns(3) dim(1) based(pR);
  dcl-s i int(20);
  dcl-s c int(10);
  dcl-s x float(4);
  dcl-s y float(4);
  dcl-s z float(4);
  dcl-s v float(4);
  for i = 0 to n - 1;
    x = icLi(d(3 * i + 1) + 1);
    y = icLi(d(3 * i + 2) + 257);
    z = icLi(d(3 * i + 3) + 513);
    for c = 0 to 2;
      v = icM(3 * c + 1) * x + icM(3 * c + 2) * y + icM(3 * c + 3) * z + 0.5;
      r(3 * i + c + 1) = icGa(%int(%min(%max(v : 0) : 4096)) + 1);
    endfor;
  endfor;
end-proc;

dcl-proc icImagen;
  dcl-pi *n int(10);
    datos pointer value;
    tam   int(20) value;
    esp   int(20) value;
    n     int(10) value;
    pDec  pointer value;
  end-pi;
  dcl-s dec float(8) dim(8) based(pDec);
  dcl-s k   int(10);
  dcl-s c   int(10);
  dcl-s i   int(20);
  dcl-s u   float(8);
  dcl-s j   int(10);
  if not esNombre(elemento(esp : 1) : '/ICCBased');
    return 0;
  endif;
  k = icDe(elemento(esp : 2) : n);
  if k = 0;
    return 0;
  endif;
  if icTipo(k) = IC_TABLA;
    if imW * imH < 1024 or not icRejilla(k);
      return 0;
    endif;
  endif;
  pImRgb = reservaCeros(imW * imH : 3);
  if pImRgb = *null;
    falla('~no hay memoria para una imagen');
    return -1;
  endif;
  imPaso = 3;
  if icTipo(k) = IC_TABLA;
    icGr = icRej(k);
    i = 4;
    for c = n downto 1;
      icGs(c) = i;
      i *= %si(n = 4 : 17 : 33);
    endfor;
    for c = 0 to n - 1;
      for i = 0 to 255;
        u = entre(dec(2 * c + 1) + i * (dec(2 * c + 2) - dec(2 * c + 1)) / 255 : 0 : 1) * %si(n = 4 : 16 : 32);
        j = %min(%int(u) : %si(n = 4 : 15 : 31));
        icGo(c * 256 + i + 1) = j * icGs(c + 1);
        icGp(c * 256 + i + 1) = u - j;
      endfor;
    endfor;
    fiDatos = datos;
    fiFila = imW * n;
    fiComp = n;
    i = %min(imH : %div(tam : imW * n));
    fiReparte(FI_ICC : i : 16 : i * imW * 8);
    return 1;
  endif;
  pIc = icDat(k);
  nIc = icTam(k);
  for c = 0 to 2;
    for i = 0 to 255;
      icLi(c * 256 + i + 1) = icCurva(icEt(4 * k - 3 + c) : entre(dec(2 * c + 1) + i * (dec(2 * c + 2) - dec(2 * c + 1)) / 255 : 0 : 1));
    endfor;
  endfor;
  for i = 1 to 9;
    icM(i) = icMat((k - 1) * 9 + i) * 4096;
  endfor;
  if icGa(4097) = 0;                   // es siempre la misma
    for i = 0 to 4096;
      icGa(i + 1) = %int(gammaSrgb(i / 4096.0) * 255 + 0.5);
    endfor;
  endif;
  fiDatos = datos;
  fiFila = imW * 3;
  fiAncho = imW;
  fiB = pImRgb;
  i = %min(imH : %div(tam : imW * 3));
  fiReparte(FI_MATRIZ : i : 16 : i * imW * 8);
  if i < imH;                          // la ultima, a medias
    icFilaMat(datos + i * imW * 3 : pImRgb + i * imW * 3 : %div(tam - i * imW * 3 : 3));
  endif;
  return 1;
end-proc;
