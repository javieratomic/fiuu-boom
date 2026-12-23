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
  libera(foNom(fA));
  foNom(fA) = *null;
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
        sid = i;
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

dcl-proc nombresTt;                     // la tabla post de una TrueType, si es del formato 2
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
  if t = 0 or fl(t) <> 131072 or t >= nFt;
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

// ------------------------------------------------------------------ glifos de Type3
// Por codigo: donde esta su programa descomprimido y 4 numeros: su largo, y donde empieza (+ 1), que
// valor es y donde acaba la primera imagen en linea que lleva

dcl-s foT3p   pointer dim(MAXFU);       // pointer dim(256)
dcl-s foT3n   pointer dim(MAXFU);       // int(20) dim(1024)
dcl-s t3Dat   pointer;                  // programa que se esta interpretando y sus numeros
dcl-s t3Num   pointer;
dcl-s t3Total int(20);
dcl-c MAXT3   1073741824;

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
      falla('no hay memoria para una fuente');
      return *null;
    endif;
  endif;
  pP = foT3p(f);
  pN = foT3n(f);
  if pro(c + 1) = *null;
    compon(%addr(texto1) : '/%.250s' : nom);
    v = dato(dato(foDic(f) : '/CharProcs') : %addr(texto1));
    if v < 0;
      return *null;
    endif;
    pro(c + 1) = leeStream(v : tam);
    num(4 * c + 1) = tam;
    t3Total += tam;
    if t3Total > MAXT3;
      falla('programas de glifo demasiado grandes');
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
dcl-c MAXCONP  60000;        // puntos guardados; al pasarse se empieza de cero

dcl-s coClave float(8) dim(40960);      // 10 por contorno: fuente, glifo + 1, matG 1-4 y g 1-4
dcl-s coIni   int(10) dim(MAXCON);      // primer punto y cuantos
dcl-s coN     int(10) dim(MAXCON);
dcl-s pCoX    pointer;                  // float(8)
dcl-s pCoY    pointer;
dcl-s pCoM    pointer;                  // uns(3)
dcl-s nCo     int(10);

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
  dcl-s v   float(8) dim(10) based(pV);
  dcl-s s   int(10);
  dcl-s i   int(10);
  dcl-s n   int(20);
  dcl-s tx  float(8);
  dcl-s ty  float(8);
  dcl-s igual ind inz(*on);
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
  cla(1) = fA;
  cla(2) = gid + 1;
  for i = 1 to 4;
    cla(i + 2) = matG(i);
    cla(i + 6) = g(i);
  endfor;
  s = %int(%bitand(%shr(resumen(%addr(cla) : 80) : 17) : MAXCON - 1));
  pV = %addr(coClave) + s * 80;
  for i = 1 to 10;
    igual = igual and v(i) = cla(i);
  endfor;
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
        nCo = 0;
        for i = 1 to MAXCON * 10;
          coClave(i) = 0;
        endfor;
      endif;
      copia(pV : %addr(cla) : 80);
      coIni(s + 1) = nCo;
      coN(s + 1) = %int(n);
      if n > 0;
        copia(pCoX + nCo * 8 : pCx : n * 8);
        copia(pCoY + nCo * 8 : pCy : n * 8);
        copia(pCoM + nCo : pCm : n);
      endif;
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
