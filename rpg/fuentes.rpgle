**FREE
// Fiuu-Boom: programas de fuente (TrueType, CFF, Type 1) y sus contornos.
// Toda lectura pasa por fb(), que da 0 fuera de los datos: una fuente rota sale mal, no se sale.

dcl-c MAXFU  8192;       // entre todas las paginas
dcl-c FU_TT  1;
dcl-c FU_CFF 2;
dcl-c FU_T1  3;
dcl-c FU_T3  4;

// ------------------------------------------------------------------ nombres de glifos
dcl-c NAGL 16384;
dcl-s aglCl  int(20) dim(NAGL);         // resumen del nombre (0 = libre)
dcl-s aglUni int(10) dim(NAGL);
dcl-s aglPen int(20);                   // nombre a la espera de su codigo
dcl-s nomTab pointer dim(1500);         // 1-391: CFF; luego Standard, MacRoman y WinAnsi (256 cada una) y post (258)
dcl-s nomIr  int(10);
dcl-s nomHay ind;
dcl-s aglPocos ind;                      // ya estan los nombres corrientes
dcl-s aglHay ind;

dcl-proc resumen;                       // resumen de n bytes (FNV), nunca 0
  dcl-pi *n int(20);
    p pointer value;
    n int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s h uns(20) inz(1469598103934665603);
  dcl-s i int(20);
  for i = 1 to n;
    h = %bitxor(h : b(i)) * 1099511628211;
  endfor;
  return %bitor(%shr(h : 2) : 1);
end-proc;

dcl-proc largoC;
  dcl-pi *n int(20);
    p pointer value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s n int(20) inz(0);
  if p = *null;
    return 0;
  endif;
  dow b(n + 1) <> 0;
    n += 1;
  enddo;
  return n;
end-proc;

dcl-proc aglSitio;
  dcl-pi *n int(10);
    cl int(20) value;
  end-pi;
  dcl-s i int(10);
  i = %int(%bitand(%shr(cl : 7) : NAGL - 1)) + 1;
  dow aglCl(i) <> 0 and aglCl(i) <> cl;
    i = %rem(i : NAGL) + 1;
  enddo;
  return i;
end-proc;

dcl-proc aglAnade;
  dcl-pi *n;
    linea1 pointer value options(*string);
  end-pi;
  dcl-s b   uns(3) dim(1) based(linea1);
  dcl-s i   int(20) inz(0);
  dcl-s ini int(20);
  dcl-s j   int(20);
  dcl-s u   int(10);
  dcl-s s   int(10);
  dow b(i + 1) <> 0;
    ini = i;
    dow b(i + 1) <> 0 and b(i + 1) <> 32;
      i += 1;
    enddo;
    if aglPen = 0;
      aglPen = resumen(linea1 + ini : i - ini);
    else;
      u = 0;
      for j = ini + 1 to i;
        u = u * 16 + hexa(b(j));
      endfor;
      s = aglSitio(aglPen);
      aglCl(s) = aglPen;
      aglUni(s) = u;
      aglPen = 0;
    endif;
    if b(i + 1) = 32;
      i += 1;
    endif;
  enddo;
end-proc;

dcl-proc nomEmpieza;
  dcl-pi *n;
    t int(10) value;
  end-pi;
  nomIr = 0;
  if t > 1;
    nomIr = 391 + (t - 2) * 256;
  endif;
end-proc;

dcl-proc nomAnade;                      // cada palabra se copia a una cadena propia
  dcl-pi *n;
    linea1 pointer value options(*string);
  end-pi;
  dcl-s p   pointer;
  dcl-s b   uns(3) dim(1) based(p);
  dcl-s n   int(20);
  dcl-s i   int(20) inz(1);
  n = largoC(linea1);
  p = reserva(n + 1);
  if p = *null;
    return;
  endif;
  copia(p : linea1 : n + 1);
  dow i <= n and nomIr < 1500;
    nomIr += 1;
    nomTab(nomIr) = p + i - 1;
    dow b(i) <> 32 and b(i) <> 0;
      i += 1;
    enddo;
    b(i) = 0;
    i += 1;
  enddo;
end-proc;

dcl-proc nombresListos;
  if not nomHay;
    nomHay = *on;
    tablasNombres();
  endif;
end-proc;

dcl-proc nombreEn;                      // t: 2 Standard, 3 MacRoman, 4 WinAnsi
  dcl-pi *n pointer;
    t int(10) value;
    c int(10) value;
  end-pi;
  dcl-s p pointer;
  dcl-s b uns(3) dim(2) based(p);
  p = nomTab(391 + (t - 2) * 256 + c + 1);
  if p = *null;
    return *null;
  endif;
  if b(1) = 45 and b(2) = 0;
    return *null;
  endif;
  return p;
end-proc;

dcl-proc aUnicode;                      // de nombre de glifo a Unicode, o 0
  dcl-pi *n int(10);
    nom pointer value;
  end-pi;
  dcl-s b uns(3) dim(1) based(nom);
  dcl-s n int(20);
  dcl-s i int(20);
  dcl-s u int(10) inz(0);
  dcl-s s int(10);
  dcl-s de int(20) inz(0);
  n = largoC(nom);
  for i = 2 to n;                       // "a.alt" es una "a"
    if b(i) = 46;
      n = i - 1;
      leave;
    endif;
  endfor;
  if not aglPocos;
    aglPocos = *on;
    aglComunes();
  endif;
  s = aglSitio(resumen(nom : n));
  if aglCl(s) = 0 and not aglHay;       // no es de los corrientes: hace falta la lista entera
    aglHay = *on;
    tablaAgl();
    s = aglSitio(resumen(nom : n));
  endif;
  if aglCl(s) <> 0;
    return aglUni(s);
  endif;
  if n >= 7 and b(1) = 117 and b(2) = 110 and b(3) = 105;
    de = 3;                             // uniXXXX
    n = 7;
  elseif n >= 5 and n <= 7 and b(1) = 117;
    de = 1;                             // uXXXX
  endif;
  if de = 0;
    return 0;
  endif;
  for i = de + 1 to n;
    if hexa(b(i)) < 0;
      return 0;
    endif;
    u = u * 16 + hexa(b(i));
  endfor;
  return u;
end-proc;

// Al reves: de Unicode a los nombres de la lista
dcl-s inTab pointer inz(*null);          // el primero de cada letra
dcl-s inSig int(10) dim(NAGL);           // y el siguiente de la misma, o 0

dcl-proc aglDe;                          // sitio del primer nombre de esa letra, o 0
  dcl-pi *n int(10);
    u int(10) value;
  end-pi;
  dcl-s i int(10);
  dcl-s k int(20);
  dcl-s v int(20);
  if inTab = *null;
    if not aglPocos;
      aglPocos = *on;
      aglComunes();
    endif;
    if not aglHay;
      aglHay = *on;
      tablaAgl();
    endif;
    inTab = tnNueva(NAGL);
    if inTab = *null;
      return 0;
    endif;
    for i = 1 to NAGL;
      v = aglUni(i);
      if aglCl(i) <> 0 and v > 0;
        k = tnBusca(inTab : resumen(%addr(v) : 8));
        if k < 0;
          tnPon(inTab : resumen(%addr(v) : 8) : i);
        else;
          inSig(i) = inSig(k);
          inSig(k) = i;
        endif;
      endif;
    endfor;
  endif;
  v = u;
  return %int(%max(tnBusca(inTab : resumen(%addr(v) : 8)) : 0));
end-proc;

// ------------------------------------------------------------------ datos de la fuente activa
dcl-s foPos   int(20) dim(MAXFU);       // posicion + 2 del diccionario; 0 = libre
dcl-s foTipo  int(10) dim(MAXFU);
dcl-s foMal   pointer dim(MAXFU);           // por que no se pudo cargar; *null si se pudo
dcl-s foCid   ind dim(MAXFU);           // Type0
dcl-s foDat   pointer dim(MAXFU);
dcl-s foTam   int(20) dim(MAXFU);
dcl-s foMat   float(8) dim(49152);      // 6 por fuente: de unidades de glifo a 1 em
dcl-s foGid   pointer dim(MAXFU);       // int(10) dim(256): glifo de cada codigo (simples)
dcl-s foAncho pointer dim(MAXFU);       // float(8): anchura por codigo (256) o por CID (65536)
dcl-s foDw    float(8) dim(MAXFU);
dcl-s foVert  ind dim(MAXFU);
dcl-s foVy    float(8) dim(MAXFU);      // /DW2
dcl-s foW1    float(8) dim(MAXFU);
dcl-s foVer   pointer dim(MAXFU);          // /W2: w1, vx y vy de cada CID, sobre lo que tendria sin ella; o *null
dcl-s foMapa  pointer dim(MAXFU);       // /CIDToGIDMap
dcl-s foMapaN int(20) dim(MAXFU);
dcl-s foCmap  pointer dim(MAXFU);       // tramos del CMap: tipo, bytes, desde, hasta, cid
dcl-s foCmapN int(10) dim(MAXFU);
dcl-s foDic   int(20) dim(MAXFU);
dcl-s foNG    int(10) dim(MAXFU);
dcl-s foHmtx  int(20) dim(MAXFU);       // TrueType: cuanto ocupa su hmtx
// Tablas: TrueType usa glyf loca hmtx post cmaps; CFF, sus indices
dcl-s foT     int(20) dim(131072);      // 16 por fuente
dcl-s nFu     int(10);

dcl-c X_GLYF 1;
dcl-c X_LOCA 2;
dcl-c X_LOCL 3;                         // loca de 4 bytes
dcl-c X_HMTX 4;
dcl-c X_NHM  5;
dcl-c X_POST 6;
dcl-c X_C31  7;
dcl-c X_C30  8;
dcl-c X_C10  9;
dcl-c X_COT  10;
dcl-c X_CHS  1;                         // CFF: CharStrings, subrutinas, charset, FD, cadenas
dcl-c X_GSU  2;
dcl-c X_LSU  3;
dcl-c X_CST  4;
dcl-c X_FDS  5;
dcl-c X_FDA  6;
dcl-c X_STR  7;
dcl-c X_ROS  8;
dcl-c X_ENC  9;
dcl-c X_T1N  11;                        // Type 1: cuantos glifos y subrutinas
dcl-c X_T1S  12;
dcl-c X_GLFL 11;                        // TrueType: cuanto ocupan glyf y loca
dcl-c X_LOCN 12;
dcl-c X_DEFW 13;                        // CFF: /defaultWidthX y /nominalWidthX
dcl-c X_NOMW 14;
dcl-c X_PIS  15;                        // TrueType: puede que haga falta ejecutar sus instrucciones (pistas.rpgle)
dcl-c X_DIR  16;                        // y donde esta su directorio: en una coleccion, el de la cara elegida

dcl-s fA      int(10);                  // fuente activa
dcl-s pFt     pointer;
dcl-s nFt     int(20);

dcl-proc elige;
  dcl-pi *n;
    f int(10) value;
  end-pi;
  fA = f;
  pFt = foDat(f);
  nFt = foTam(f);
end-proc;

dcl-proc ft;                            // dato i de la fuente activa
  dcl-pi *n int(20);
    i int(10) value;
  end-pi;
  return foT((fA - 1) * 16 + i);
end-proc;

dcl-proc ponFt;
  dcl-pi *n;
    i int(10) value;
    v int(20) value;
  end-pi;
  foT((fA - 1) * 16 + i) = v;
end-proc;

dcl-proc fb;                            // byte
  dcl-pi *n int(20);
    o int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(pFt);
  if o < 0 or o >= nFt;
    return 0;
  endif;
  return b(o + 1);
end-proc;

dcl-proc fw;                            // 2 bytes sin signo
  dcl-pi *n int(20);
    o int(20) value;
  end-pi;
  return fb(o) * 256 + fb(o + 1);
end-proc;

dcl-proc fs;                            // 2 bytes con signo
  dcl-pi *n int(20);
    o int(20) value;
  end-pi;
  dcl-s v int(20);
  v = fw(o);
  if v >= 32768;
    v -= 65536;
  endif;
  return v;
end-proc;

dcl-proc fl;                            // 4 bytes
  dcl-pi *n int(20);
    o int(20) value;
  end-pi;
  return fw(o) * 65536 + fw(o + 2);
end-proc;

// ------------------------------------------------------------------ contorno: pasa por matG
dcl-s matG    float(8) dim(6);          // de unidades de glifo a usuario
dcl-s gX      float(8);
dcl-s gY      float(8);
dcl-s gAbierto ind;
dcl-s gPasos  int(10);                  // freno para programas de glifo sin fin

dcl-proc gCierra;
  if gAbierto;
    cierraCamino();
  endif;
  gAbierto = *off;
end-proc;

dcl-proc gMueve;
  dcl-pi *n;
    x float(8) value;
    y float(8) value;
  end-pi;
  gCierra();
  gX = x;
  gY = y;
end-proc;

dcl-proc gEmpieza;
  if not gAbierto;
    punto(gX * matG(1) + gY * matG(3) + matG(5) : gX * matG(2) + gY * matG(4) + matG(6) : 1);
    gAbierto = *on;
  endif;
end-proc;

dcl-proc gLinea;
  dcl-pi *n;
    x float(8) value;
    y float(8) value;
  end-pi;
  gEmpieza();
  punto(x * matG(1) + y * matG(3) + matG(5) : x * matG(2) + y * matG(4) + matG(6) : 2);
  gX = x;
  gY = y;
end-proc;

dcl-proc gCurva;
  dcl-pi *n;
    x1 float(8) value;
    y1 float(8) value;
    x2 float(8) value;
    y2 float(8) value;
    x3 float(8) value;
    y3 float(8) value;
  end-pi;
  gEmpieza();
  curva(x1 * matG(1) + y1 * matG(3) + matG(5) : x1 * matG(2) + y1 * matG(4) + matG(6) :
        x2 * matG(1) + y2 * matG(3) + matG(5) : x2 * matG(2) + y2 * matG(4) + matG(6) :
        x3 * matG(1) + y3 * matG(3) + matG(5) : x3 * matG(2) + y3 * matG(4) + matG(6));
  gX = x3;
  gY = y3;
end-proc;

dcl-proc gCuad;                         // cuadratica
  dcl-pi *n;
    x1 float(8) value;
    y1 float(8) value;
    x2 float(8) value;
    y2 float(8) value;
  end-pi;
  gCurva(gX + (x1 - gX) * 2 / 3 : gY + (y1 - gY) * 2 / 3 :
         x2 + (x1 - x2) * 2 / 3 : y2 + (y1 - y2) * 2 / 3 : x2 : y2);
end-proc;

// ------------------------------------------------------------------ TrueType
dcl-proc ttTabla;
  dcl-pi *n int(20);
    dir   int(20) value;
    cual  int(20) value;                // las 4 letras, empaquetadas
    largo int(20);
  end-pi;
  dcl-s i int(20);
  for i = 0 to fw(dir + 4) - 1;
    if fl(dir + 12 + i * 16) = cual;
      largo = fl(dir + 12 + i * 16 + 12);
      if fl(dir + 12 + i * 16 + 8) + %si(cual = clave('hmtx') : 0 : largo) > nFt;   // no cabe: como FreeType, sin ella
        leave;
      endif;
      return fl(dir + 12 + i * 16 + 8);
    endif;
  endfor;
  largo = 0;
  return 0;
end-proc;

dcl-s ttEstilo int(10) inz(-1);         // cual se quiere de una coleccion: 1 negrita, 2 cursiva, 3 las dos; -1 la primera

dcl-s ttPeso   int(10) inz(0);          // o la de peso mas parecido: 400 normal, 700 negrita; 0, da igual
dcl-s ttPesoYa int(10) inz(0);          // el de la que se ha abierto asi
dcl-s foGorda  ind dim(MAXFU);          // negrita que el sistema no tiene: se engordan sus letras

dcl-proc ttPesoDe;                      // peso de la fuente cuyo directorio esta ahi
  dcl-pi *n int(10);
    dir int(20) value;
  end-pi;
  dcl-s t int(20);
  dcl-s l int(20);
  dcl-s p int(20) inz(0);
  t = ttTabla(dir : clave('OS/2') : l);
  if t > 0;
    p = fw(t + 4);
  endif;
  if p < 100 or p > 1000;               // no lo dice, o en otra escala
    t = ttTabla(dir : clave('head') : l);
    p = 400;
    if t > 0;
      p += 300 * %bitand(fw(t + 44) : 1);
    endif;
  endif;
  return %int(p);
end-proc;

dcl-proc ttCara;                        // donde empieza esa fuente de la coleccion; si no esta, la primera
  dcl-pi *n int(20);
  end-pi;
  dcl-s i int(20);
  dcl-s d int(20);
  dcl-s t int(20);
  dcl-s l int(20);
  if ttEstilo >= 0;
    for i = 0 to %min(fl(8) : 64) - 1;
      d = fl(12 + 4 * i);
      t = ttTabla(d : clave('head') : l);
      if t > 0 and %bitand(fw(t + 44) : 3) = ttEstilo;     // macStyle
        return d;
      endif;
    endfor;
  elseif ttPeso > 0;
    t = fl(12);
    l = 10000;
    for i = 0 to %min(fl(8) : 64) - 1;
      d = %abs(ttPesoDe(fl(12 + 4 * i)) - ttPeso);
      if d < l;
        l = d;
        t = fl(12 + 4 * i);
      endif;
    endfor;
    return t;
  endif;
  return fl(12);
end-proc;

dcl-proc ttLocaVa;                      // se entiende loca con ese formato (0 corto): los sitios suben, y el ultimo cabe en glyf
  dcl-pi *n ind;
    f int(20) value;
  end-pi;
  dcl-s i int(20);
  dcl-s v int(20);
  dcl-s u int(20) inz(0);
  for i = 0 to foNG(fA);
    if f = 0;
      v = 2 * fw(ft(X_LOCA) + 2 * i);
    else;
      v = fl(ft(X_LOCA) + 4 * i);
    endif;
    if v < u;
      return *off;
    endif;
    u = v;
  endfor;
  return u > 0 and u <= ft(X_GLFL);
end-proc;

// Cuanto ocupa loca. Si el directorio dice menos de lo que piden los glifos de maxp, como FreeType: lo que piden, si cabe hasta la
// tabla que venga detras, o hasta el final
dcl-proc ttLoca;
  dcl-pi *n int(20);
    dir int(20) value;
    l   int(20) value;
  end-pi;
  dcl-s a    int(20);
  dcl-s o    int(20);
  dcl-s i    int(20);
  dcl-s pide int(20);
  dcl-s cabe int(20) inz(-1);
  a = ft(X_LOCA);
  pide = (foNG(fA) + 1) * %si(ft(X_LOCL) <> 0 : 4 : 2);
  if a <= 0 or l >= pide;
    return l;
  endif;
  for i = 0 to fw(dir + 4) - 1;
    o = fl(dir + 12 + i * 16 + 8) - a;
    if o > 0 and (cabe < 0 or o < cabe);
      cabe = o;
    endif;
  endfor;
  if cabe < 0;
    cabe = nFt - a;
  endif;
  return %si(pide <= cabe and a + pide <= nFt : pide : l);
end-proc;

dcl-s ttCmUni int(20);                  // cmap de Unicode de la ultima OpenType con CFF, en el fichero entero
dcl-proc ttAbre;
  dcl-pi *n ind;
  end-pi;
  dcl-s dir int(20) inz(0);
  dcl-s t   int(20);
  dcl-s l   int(20);
  dcl-s i   int(20);
  dcl-s pl  int(20);
  dcl-s en  int(20);
  dcl-s lc  int(20);
  dcl-s upm float(8);
  if fl(0) = clave('ttcf');
    dir = ttCara();
  endif;
  ponFt(X_DIR : dir);
  if ttPeso > 0;
    ttPesoYa = ttPesoDe(dir);
  endif;
  t = ttTabla(dir : clave('head') : l);
  upm = 1000;
  if t > 0;
    upm = fw(t + 18);
    if upm < 16 or upm > 16384;         // fuera de lo que admite la norma: como FreeType, no vale, y va la de reserva
      return *off;
    endif;
    ponFt(X_LOCL : fw(t + 50));
  endif;
  foMat((fA - 1) * 6 + 1) = 1 / upm;
  foMat((fA - 1) * 6 + 4) = 1 / upm;
  t = ttTabla(dir : clave('maxp') : l);
  foNG(fA) = %int(fw(t + 4));
  i = t;
  ponFt(X_GLYF : ttTabla(dir : clave('glyf') : l));
  ponFt(X_GLFL : l);
  ponFt(X_LOCA : ttTabla(dir : clave('loca') : l));
  if i > 0;
    pl = 1 - %min(ft(X_LOCL) : 1);      // head puede mentir con el formato: si por lo que ocupa parece el otro, y el suyo no va
    if ft(X_LOCA) > 0 and l <> (foNG(fA) + 1) * (4 - 2 * pl) and l >= (foNG(fA) + 1) * (2 + 2 * pl);
      if not ttLocaVa(1 - pl) and ttLocaVa(pl);
        ponFt(X_LOCL : pl);
      endif;
    endif;
    l = ttLoca(dir : l);
    foNG(fA) = %int(%max(foNG(fA) : %min(%div(l : %si(ft(X_LOCL) <> 0 : 4 : 2)) - 1 : 65535)));     // y maxp, con cuantos hay
  endif;
  ponFt(X_LOCN : l);
  if i = 0;                             // sin maxp, los que digan los sitios
    foNG(fA) = %int(%div(l : 2 + 2 * ft(X_LOCL))) - 1;
  endif;
  t = ttTabla(dir : clave('hhea') : l);
  if t > 0;
    ponFt(X_NHM : fw(t + 34));
  endif;
  i = ttTabla(dir : clave('hmtx') : l);
  ponFt(X_HMTX : %si(t = 0 : 0 : i));
  foHmtx(fA) = %si(l > nFt - i : %bitand(nFt - i : -4) : l);     // cortada: lo que haya
  ponFt(X_POST : ttTabla(dir : clave('post') : l));
  ttTabla(dir : clave('fpgm') : l);
  ponFt(X_PIS : %si(l >= TI_MINPROG : 1 : 0));
  t = ttTabla(dir : clave('cmap') : l);
  if t > 0 and fw(t + 2) * 8 + 4 <= l;
    lc = l;
    for i = 0 to %min(fw(t + 2) : 200) - 1;
      pl = fw(t + 4 + i * 8);
      en = fw(t + 6 + i * 8);
      l = t + fl(t + 8 + i * 8);
      if l >= t + lc;                   // fuera de la tabla no hay mas que basura
        iter;
      elseif pl = 3 and (en = 1 or en = 10);
        ponFt(X_C31 : l);
      elseif pl = 3 and en = 0;
        ponFt(X_C30 : l);
      elseif pl = 1 and (en = 0 or ft(X_C10) = 0);
        ponFt(X_C10 : l);
      elseif pl = 0 and en <> 5;        // la 5 es la de las variantes: no lleva de codigo a glifo
        ponFt(X_COT : l);
      elseif pl <> 0 and pl <> 3 and ft(X_COT) = 0;     // de otra plataforma: si no hay mas
        ponFt(X_COT : l);
      endif;
    endfor;
  endif;
  t = ttTabla(dir : clave('CFF ') : l);
  if ft(X_GLYF) = 0 and t > 0;          // OpenType con contornos CFF
    ttCmUni = %si(ft(X_C31) > 0 : ft(X_C31) : ft(X_COT));
    ponFt(X_LSU : 0);
    pFt = pFt + t;
    nFt = %max(0 : %min(l : nFt - t));
    foDat(fA) = pFt;
    foTam(fA) = nFt;
    foTipo(fA) = FU_CFF;
    return cffAbre();
  endif;
  return ft(X_GLYF) > 0 and ft(X_LOCA) > 0;
end-proc;

dcl-proc ttCmap;                        // glifo de un codigo en una subtabla
  dcl-pi *n int(10);
    t int(20) value;
    c int(20) value;
  end-pi;
  dcl-s f  int(20);
  dcl-s n  int(20);
  dcl-s a  int(20);
  dcl-s b  int(20);
  dcl-s m  int(20);
  dcl-s r  int(20);
  dcl-s g1 int(20);
  if t <= 0 or c < 0;
    return 0;
  endif;
  f = fw(t);
  if f = 0;
    if c < 256;
      return %int(fb(t + 6 + c));
    endif;
  elseif f = 6;
    if c >= fw(t + 6) and c < fw(t + 6) + fw(t + 8);
      return %int(fw(t + 10 + 2 * (c - fw(t + 6))));
    endif;
  elseif f = 10;
    if c >= fl(t + 12) and c < fl(t + 12) + fl(t + 16);
      return %int(fw(t + 20 + 2 * (c - fl(t + 12))));
    endif;
  elseif f = 2 and c < 65536;           // de uno y dos bytes: el primero dice con que tramo va el segundo
    n = fw(t + 6 + 2 * %shr(c : 8));    // ocho veces cual
    if c < 256;
      n = 0;
      if fw(t + 6 + 2 * c) <> 0;        // es de los que piden otro
        return 0;
      endif;
    elseif n = 0;
      return 0;
    endif;
    a = t + 518 + n;                    // primero, cuantos, desplazamiento y donde
    b = %bitand(c : 255) - fw(a);
    if b >= 0 and b < fw(a + 2);
      g1 = fw(a + 6 + fw(a + 6) + 2 * b);
      if g1 > 0;
        return %int(%bitand(g1 + fw(a + 4) : 65535));
      endif;
    endif;
  elseif f = 4 and c < 65536;
    n = %div(fw(t + 6) : 2);
    a = 0;
    b = n;
    dow a < b;                          // primer tramo que acaba en c o despues
      m = %div(a + b : 2);
      if fw(t + 14 + 2 * m) < c;
        a = m + 1;
      else;
        b = m;
      endif;
    enddo;
    if a < n and fw(t + 16 + 2 * n + 2 * a) <= c;
      r = fw(t + 16 + 6 * n + 2 * a);
      if r = 0;
        return %int(%bitand(c + fw(t + 16 + 4 * n + 2 * a) : 65535));
      endif;
      g1 = fw(t + 16 + 6 * n + 2 * a + r + 2 * (c - fw(t + 16 + 2 * n + 2 * a)));
      if g1 > 0;
        return %int(%bitand(g1 + fw(t + 16 + 4 * n + 2 * a) : 65535));
      endif;
    endif;
  elseif f = 12 or f = 13 or f = 8;
    if f = 8;
      t += 8192;                        // delante, un bit por cada 65536
    endif;
    a = 0;
    b = %min(fl(t + 12) : %div(nFt : 12));
    dow a < b;
      m = %div(a + b : 2);
      if fl(t + 16 + 12 * m + 4) < c;
        a = m + 1;
      else;
        b = m;
      endif;
    enddo;
    if a < fl(t + 12) and fl(t + 16 + 12 * a) <= c;
      if f = 13;                        // todo el tramo, al mismo
        return %int(%bitand(fl(t + 16 + 12 * a + 8) : 16777215));
      endif;
      return %int(%bitand(fl(t + 16 + 12 * a + 8) + c - fl(t + 16 + 12 * a) : 16777215));
    endif;
  endif;
  return 0;
end-proc;

dcl-proc ttPorNombre;                   // busca en post
  dcl-pi *n int(10);
    nom pointer value;
  end-pi;
  return %int(%max(tnBusca(nombresDe() : resumenC(nom)) : 0));
end-proc;

dcl-proc ttAncho;                       // avance en em
  dcl-pi *n float(8);
    gid int(10) value;
  end-pi;
  dcl-s i int(20);
  if ft(X_HMTX) = 0 or ft(X_NHM) = 0;
    return 0;
  endif;
  i = %min(gid : ft(X_NHM) - 1);
  return fw(ft(X_HMTX) + 4 * i) * foMat((fA - 1) * 6 + 1);
end-proc;

// Avance y margen izquierdo de un glifo, en sus unidades. Lo que cae fuera de la tabla, como en FreeType: sin margen
dcl-proc ttHmtx;
  dcl-pi *n;
    gid int(20) value;
    av  int(20);
    mar int(20);
  end-pi;
  dcl-s t int(20);
  dcl-s l int(20);
  dcl-s n int(20);
  dcl-s i int(20);
  av = 0;
  mar = 0;
  t = ft(X_HMTX);
  l = foHmtx(fA);
  n = ft(X_NHM);
  if t = 0 or n = 0;
    return;
  endif;
  i = %min(gid : n - 1);
  if 4 * i + %si(gid > i : 2 : 4) > l;
    return;
  endif;
  av = fw(t + 4 * i);
  if gid > i;
    i = 2 * (n + gid);                  // tras los pares, solo margenes
    if i + 2 <= l;
      mar = fs(t + i);
    endif;
  else;
    mar = fs(t + 4 * i + 2);
  endif;
end-proc;

dcl-s pTtX  pointer;                    // puntos del glifo que se lee, ya con sus matrices: solo si alguna pieza va por puntos
dcl-s pTtY  pointer;
dcl-s ttPn  int(20);
dcl-s ttCap int(20);
dcl-s ttApunta ind;
dcl-s ttMalo  ind;                      // un compuesto sin sentido

dcl-proc ttPunto;                       // guarda un punto. *off si no hay sitio
  dcl-pi *n ind;
    x float(8) value;
    y float(8) value;
  end-pi;
  dcl-s vx float(8) dim(1) based(pTtX);
  dcl-s vy float(8) dim(1) based(pTtY);
  dcl-s p  pointer;
  if ttPn >= ttCap;
    p = amplia(pTtX : (2 * ttCap + 1024) * 8);
    if p = *null;
      return *off;
    endif;
    pTtX = p;
    p = amplia(pTtY : (2 * ttCap + 1024) * 8);
    if p = *null;
      return *off;
    endif;
    pTtY = p;
    ttCap = 2 * ttCap + 1024;
  endif;
  ttPn += 1;
  vx(ttPn) = x;
  vy(ttPn) = y;
  return *on;
end-proc;

dcl-proc ttPieza;                       // cuanto ocupa una pieza de un compuesto, por sus marcas
  dcl-pi *n int(20);
    fla int(20) value;
  end-pi;
  return 6 + %si(%bitand(fla : 1) <> 0 : 2 : 0) + %si(%bitand(fla : 8) <> 0 : 2 : 0) + %si(%bitand(fla : 72) = 64 : 4 : 0)
         + %si(%bitand(fla : 200) = 128 : 8 : 0);
end-proc;

// Alguna pieza de este compuesto va por puntos y no por distancias? Lleva apagada la marca 2
dcl-proc ttPorPuntos;
  dcl-pi *n ind;
    o int(20) value;                    // la primera pieza
  end-pi;
  dcl-s fla int(20) inz(32);
  dcl-s i   int(10);
  for i = 1 to 2000;
    if %bitand(fla : 32) = 0 or o >= nFt;
      return *off;
    endif;
    fla = fw(o);
    if %bitand(fla : 2) = 0;
      return *on;
    endif;
    o += ttPieza(fla);
  endfor;
  return *off;
end-proc;

dcl-s ttPp float(8);                    // donde empieza el ultimo glifo leido: su xMin menos su margen

// Corre lo que se ha anadido al camino desde el punto n0: x e y, en unidades del glifo
dcl-proc ttDesplaza;
  dcl-pi *n;
    n0 int(20) value;
    x  float(8) value;
    y  float(8) value;
  end-pi;
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  dcl-s i  int(20);
  if x = 0 and y = 0;
    return;
  endif;
  for i = n0 + 1 to nCam;
    cx(i) = cx(i) + x * matG(1) + y * matG(3);
    cy(i) = cy(i) + x * matG(2) + y * matG(4);
  endfor;
end-proc;

// De donde a donde va un glifo en el fichero, segun loca. *off si no tiene dibujo
dcl-proc ttSitio;
  dcl-pi *n ind;
    gid int(20) value;
    o   int(20);
    z   int(20);
  end-pi;
  dcl-s a int(20);
  dcl-s n int(20);
  a = ft(X_LOCA);
  if ft(X_LOCL) <> 0;
    n = %div(ft(X_LOCN) : 4);
    o = fl(a + 4 * gid);
    z = fl(a + 4 * gid + 4);
  else;
    n = %div(ft(X_LOCN) : 2);
    o = 2 * fw(a + 2 * gid);
    z = 2 * fw(a + 2 * gid + 2);
  endif;
  a = ft(X_GLFL);
  if gid >= n - 1 or o > a or z = o;
    return *off;
  endif;
  if z > a and gid < n - 2;             // como FreeType: solo al ultimo se le perdona pasarse
    return *off;
  endif;
  if z < o or z > a;                    // si acaba antes de empezar, la tabla miente: hasta donde llegue glyf
    z = a;
  endif;
  o += ft(X_GLYF);
  z += ft(X_GLYF);
  return *on;
end-proc;

dcl-c MAXPT 20000;

dcl-proc ttGlifo;
  dcl-pi *n;
    gid  int(20) value;
    pM   pointer value;                 // matriz de este componente
    prof int(10) value;
  end-pi;
  dcl-s mm   float(8) dim(6) based(pM);
  dcl-s m    float(8) dim(6);
  dcl-s o    int(20);
  dcl-s nc   int(20);
  dcl-s np   int(20);
  dcl-s fla  int(20);
  dcl-s g2   int(20);
  dcl-s pB   pointer;
  dcl-s mar  uns(3) dim(1) based(pB);
  dcl-s pX   pointer;
  dcl-s x    float(8) dim(1) based(pX);
  dcl-s pY   pointer;
  dcl-s y    float(8) dim(1) based(pY);
  dcl-s i    int(20);
  dcl-s j    int(20);
  dcl-s k    int(20);
  dcl-s q    int(20);
  dcl-s f    int(20);
  dcl-s v    float(8);
  dcl-s w    float(8);
  dcl-s lim  int(20);
  dcl-s pp   float(8);
  dcl-s n0   int(20);                   // puntos guardados y del camino antes del glifo, y antes de la pieza
  dcl-s n1   int(20);
  dcl-s c1   int(20);
  dcl-s vx   float(8) dim(1) based(pTtX);
  dcl-s vy   float(8) dim(1) based(pTtY);
  gPasos += 1;
  if gPasos > 2000;
    return;
  endif;
  ttMalo = *on;                         // si algo no cuadra, ni el ni el compuesto que lo lleve: como FreeType, sin letra
  if gid < 0 or gid >= foNG(fA) or prof > 8;
    return;
  endif;
  if not ttSitio(gid : o : lim);
    ttMalo = *off;
    return;
  endif;
  if o + 10 > lim;
    return;
  endif;
  nc = fs(o);
  ttHmtx(gid : i : j);
  ttPp = %si(ft(X_HMTX) = 0 : 0 : fs(o + 2) - j);
  if nc < 0;                            // compuesto
    ttMalo = *off;
    o += 10;
    ttApunta = ttApunta or ttPorPuntos(o);
    n0 = ttPn;
    dow *on;
      fla = fw(o);
      if o + ttPieza(fla) > lim;        // la pieza no cabe
        ttMalo = *on;
        return;
      endif;
      g2 = fw(o + 2);
      i = fb(o + 4);                    // si va por puntos: este de lo que ya hay, con el j de la pieza
      j = fb(o + 5);
      if %bitand(fla : 1) <> 0;
        i = fw(o + 4);
        j = fw(o + 6);
      endif;
      o += 4;
      v = 0;
      w = 0;
      if %bitand(fla : 1) <> 0;
        if %bitand(fla : 2) <> 0;
          v = fs(o);
          w = fs(o + 2);
        endif;
        o += 4;
      else;
        if %bitand(fla : 2) <> 0;
          v = fb(o);
          w = fb(o + 1);
          if v > 127;
            v -= 256;
          endif;
          if w > 127;
            w -= 256;
          endif;
        endif;
        o += 2;
      endif;
      m(1) = 1;
      m(2) = 0;
      m(3) = 0;
      m(4) = 1;
      if %bitand(fla : 8) <> 0;
        m(1) = fs(o) / 16384.0;
        m(4) = m(1);
        o += 2;
      elseif %bitand(fla : 64) <> 0;
        m(1) = fs(o) / 16384.0;
        m(4) = fs(o + 2) / 16384.0;
        o += 4;
      elseif %bitand(fla : 128) <> 0;
        m(1) = fs(o) / 16384.0;
        m(2) = fs(o + 2) / 16384.0;
        m(3) = fs(o + 4) / 16384.0;
        m(4) = fs(o + 6) / 16384.0;
        o += 8;
      endif;
      if %bitand(fla : 2050) = 2050;    // la distancia, en la escala de la pieza
        v *= %sqrt(m(1) * m(1) + m(3) * m(3));
        w *= %sqrt(m(2) * m(2) + m(4) * m(4));
      endif;
      m(5) = v;
      m(6) = w;
      multiplica(%addr(m) : pM : %addr(m));
      pp = ttPp;
      n1 = ttPn;
      c1 = nCam;
      ttGlifo(g2 : %addr(m) : prof + 1);
      if ttMalo;
        return;
      endif;
      if %bitand(fla : 512) = 0;        // las medidas son las suyas, no las de la pieza
        ttPp = pp;
      endif;
      if %bitand(fla : 2) = 0;
        if n0 + i >= n1 or n1 + j >= ttPn;
          ttMalo = *on;                 // no existen
          return;
        endif;
        v = vx(n0 + i + 1) - vx(n1 + j + 1);
        w = vy(n0 + i + 1) - vy(n1 + j + 1);
        ttDesplaza(c1 : v : w);
        for i = n1 + 1 to ttPn;
          vx(i) = vx(i) + v;
          vy(i) = vy(i) + w;
        endfor;
      endif;
      if %bitand(fla : 32) = 0 or gPasos > 2000;
        leave;
      endif;
    enddo;
    return;
  endif;
  if nc = 0;
    ttMalo = *off;
    return;
  endif;
  np = fw(o + 10 + 2 * (nc - 1)) + 1;
  if np > MAXPT or o + 12 + 2 * nc > lim;
    return;
  endif;
  for j = 1 to nc - 1;                  // los contornos, en orden
    if fw(o + 10 + 2 * j) < fw(o + 8 + 2 * j);
      return;
    endif;
  endfor;
  gPasos += %int(%div(np : 64));        // un compuesto de miles de piezas enormes: entre todas, unos 128.000 puntos
  pB = reservaCeros(np + 9 : 17);
  if pB = *null;
    return;
  endif;
  pX = pB + (%div(np : 8) + 1) * 8;
  pY = pX + np * 8;
  q = o + 10 + 2 * nc;
  q += 2 + fw(q);                       // se saltan las instrucciones
  i = 1;
  dow i <= np;
    if q >= lim;
      libera(pB);
      return;
    endif;
    f = fb(q);
    q += 1;
    k = 1;
    if %bitand(f : 8) <> 0;
      k = 1 + fb(q);
      q += 1;
      if i + k > np + 1;                // mas marcas que puntos: esta roto
        libera(pB);
        return;
      endif;
    endif;
    dow k > 0;
      mar(i) = f;
      i += 1;
      k -= 1;
    enddo;
  enddo;
  v = 0;
  for i = 1 to np;
    if %bitand(mar(i) : 2) <> 0;
      if %bitand(mar(i) : 16) <> 0;
        v += fb(q);
      else;
        v -= fb(q);
      endif;
      q += 1;
    elseif %bitand(mar(i) : 16) = 0;
      v += fs(q);
      q += 2;
    endif;
    x(i) = v;
  endfor;
  v = 0;
  for i = 1 to np;
    if %bitand(mar(i) : 4) <> 0;
      if %bitand(mar(i) : 32) <> 0;
        v += fb(q);
      else;
        v -= fb(q);
      endif;
      q += 1;
    elseif %bitand(mar(i) : 32) = 0;
      v += fs(q);
      q += 2;
    endif;
    y(i) = v;
  endfor;
  if q > lim;                           // lo que se sale de su sitio esta roto, y no se dibuja: saldria cualquier cosa
    libera(pB);
    return;
  endif;
  for i = 1 to np;
    v = x(i) * mm(1) + y(i) * mm(3) + mm(5);
    y(i) = x(i) * mm(2) + y(i) * mm(4) + mm(6);
    x(i) = v;
    if ttApunta;
      if not ttPunto(v : y(i));
        libera(pB);
        return;
      endif;
    endif;
  endfor;
  ttMalo = *off;
  i = 1;
  for j = 0 to nc - 1;
    k = fw(o + 10 + 2 * j) + 1;
    if k > np;
      leave;
    endif;
    if k >= i;                          // puede no tener ningun punto
      ttContorno(pB : pX : pY : i : k);
      i = k + 1;
    endif;
  endfor;
  libera(pB);
end-proc;

dcl-proc ttContorno;                    // puntos [a, b]
  dcl-pi *n;
    pB pointer value;
    pX pointer value;
    pY pointer value;
    a  int(20) value;
    b  int(20) value;
  end-pi;
  dcl-s mar uns(3) dim(1) based(pB);
  dcl-s x   float(8) dim(1) based(pX);
  dcl-s y   float(8) dim(1) based(pY);
  dcl-s n   int(20);
  dcl-s i   int(20);
  dcl-s k   int(20);
  dcl-s ini int(20) inz(-1);
  dcl-s sx  float(8);
  dcl-s sy  float(8);
  dcl-s cx  float(8);
  dcl-s cy  float(8);
  dcl-s hay ind inz(*off);
  n = b - a + 1;
  if n < 2;
    return;
  endif;
  for i = 0 to n - 1;
    if %bitand(mar(a + i) : 1) <> 0;
      ini = i;
      leave;
    endif;
  endfor;
  if ini >= 0;
    sx = x(a + ini);
    sy = y(a + ini);
  else;                                 // todos fuera: empieza a medio camino de dos
    sx = (x(a) + x(b)) / 2;
    sy = (y(a) + y(b)) / 2;
  endif;
  gMueve(sx : sy);
  gEmpieza();
  for i = 1 to n;
    k = a + %rem(ini + i + n : n);
    if %bitand(mar(k) : 1) <> 0;
      if hay;
        gCuad(cx : cy : x(k) : y(k));
      else;
        gLinea(x(k) : y(k));
      endif;
      hay = *off;
    else;
      if hay;
        gCuad(cx : cy : (cx + x(k)) / 2 : (cy + y(k)) / 2);
      endif;
      cx = x(k);
      cy = y(k);
      hay = *on;
    endif;
  endfor;
  if hay;
    gCuad(cx : cy : sx : sy);
  endif;
  gCierra();
end-proc;

// ------------------------------------------------------------------ CFF
dcl-proc ixN;                           // cuantos elementos tiene un INDEX
  dcl-pi *n int(20);
    o int(20) value;
  end-pi;
  if o <= 0;
    return 0;
  endif;
  return fw(o);
end-proc;

dcl-proc ixOff;
  dcl-pi *n int(20);
    o int(20) value;
    i int(20) value;
  end-pi;
  dcl-s t int(20);
  dcl-s k int(20);
  dcl-s v int(20) inz(0);
  t = fb(o + 2);
  for k = 0 to %min(t : 4) - 1;
    v = v * 256 + fb(o + 3 + i * t + k);
  endfor;
  return v;
end-proc;

dcl-proc ixDato;                        // posicion y largo del elemento i (desde 0)
  dcl-pi *n int(20);
    o int(20) value;
    i int(20) value;
    l int(20);
  end-pi;
  dcl-s base int(20);
  dcl-s a    int(20);
  l = 0;
  if i < 0 or i >= ixN(o);
    return 0;
  endif;
  base = o + 2 + (fw(o) + 1) * fb(o + 2);
  a = ixOff(o : i);
  l = ixOff(o : i + 1) - a;
  if a < 1 or l < 0 or base + a + l > nFt;
    l = 0;
    return 0;
  endif;
  return base + a;
end-proc;

dcl-proc ixFin;
  dcl-pi *n int(20);
    o int(20) value;
  end-pi;
  if fw(o) = 0;
    return o + 2;
  endif;
  return o + 2 + (fw(o) + 1) * fb(o + 2) + ixOff(o : fw(o));
end-proc;

// Operando i (desde 1) de un operador en un DICT; los de dos bytes, 1200 + el segundo
dcl-proc dicCff;
  dcl-pi *n float(8);
    o    int(20) value;
    l    int(20) value;
    cual int(10) value;
    i    int(10) value;
    def  float(8) value;
  end-pi;
  dcl-s pila float(8) dim(64);
  dcl-s n    int(10) inz(0);
  dcl-s q    int(20);
  dcl-s b    int(20);
  dcl-s v    float(8);
  dcl-s op1  int(20);
  q = o;
  dow q < o + l;
    b = fb(q);
    q += 1;
    if b <= 21;
      op1 = b;
      if b = 12;
        op1 = 1200 + fb(q);
        q += 1;
      endif;
      if op1 = cual;
        if i <= n;
          return pila(i);
        endif;
        return def;
      endif;
      n = 0;
      iter;
    endif;
    v = 0;
    if b = 28;
      v = fs(q);
      q += 2;
    elseif b = 29;
      v = fl(q);
      if v >= 2147483648;
        v -= 4294967296;
      endif;
      q += 4;
    elseif b = 30;
      v = realCff(q);
    elseif b >= 32 and b <= 246;
      v = b - 139;
    elseif b >= 247 and b <= 250;
      v = (b - 247) * 256 + fb(q) + 108;
      q += 1;
    elseif b >= 251 and b <= 254;
      v = -(b - 251) * 256 - fb(q) - 108;
      q += 1;
    endif;
    if n < 64;
      n += 1;
      pila(n) = v;
    endif;
  enddo;
  return def;
end-proc;

dcl-proc dicEnt;                        // lo mismo, en un entero: puede venir como real, de cualquier tamano
  dcl-pi *n int(10);
    o    int(20) value;
    l    int(20) value;
    cual int(10) value;
    i    int(10) value;
    def  int(10) value;
  end-pi;
  return %int(entre(dicCff(o : l : cual : i : def) : -2147483647 : 2147483647));
end-proc;

dcl-proc realCff;
  dcl-pi *n float(8);
    q int(20);
  end-pi;
  dcl-s m   float(8) inz(0);
  dcl-s e   int(10) inz(0);
  dcl-s dec int(10) inz(0);
  dcl-s neg ind inz(*off);
  dcl-s fase int(10) inz(0);            // 0 entero, 1 decimales, 2 exponente, 3 exponente negativo
  dcl-s k   int(10);
  dcl-s c   int(20);
  dow q < nFt;
    for k = 1 to 2;
      c = %shr(fb(q) : 4);
      if k = 2;
        c = %bitand(fb(q) : 15);
      endif;
      if c = 15;
        q += 1;
        if fase = 3;
          e = -e;
        endif;
        m = m * cPotencia(10 : entre(e - dec : -300 : 300));
        if neg;
          m = -m;
        endif;
        return m;
      elseif c < 10;
        if fase < 2;
          m = m * 10 + c;
          if fase = 1;
            dec += 1;
          endif;
        else;
          e = %min(e * 10 + %int(c) : 10000);
        endif;
      elseif c = 10;
        fase = 1;
      elseif c = 11;
        fase = 2;
      elseif c = 12;
        fase = 3;
      elseif c = 14;
        neg = *on;
      endif;
    endfor;
    q += 1;
  enddo;
  return m;
end-proc;

dcl-proc cffMatriz;                     // /FontMatrix de un diccionario. *off si no la trae, o si es de ceros
  dcl-pi *n ind;
    o  int(20) value;
    l  int(20) value;
    pM pointer value;
  end-pi;
  dcl-s m float(8) dim(6) based(pM);
  dcl-s i int(10);
  for i = 1 to 6;
    m(i) = dicCff(o : l : 1207 : i : 0);
  endfor;
  return m(1) <> 0 or m(2) <> 0;
end-proc;

dcl-proc cffAbre;
  dcl-pi *n ind;
  end-pi;
  dcl-s nom  int(20);
  dcl-s top  int(20);
  dcl-s o    int(20);
  dcl-s l    int(20);
  dcl-s pr   int(20);
  dcl-s su   int(20);
  dcl-s i    int(10);
  dcl-s m    float(8) dim(6);
  dcl-s em   float(8);
  nom = fb(2);
  top = ixFin(nom);
  ponFt(X_STR : ixFin(top));
  ponFt(X_GSU : ixFin(ft(X_STR)));
  o = ixDato(top : 0 : l);
  if o = 0;
    return *off;
  endif;
  ponFt(X_CHS : dicEnt(o : l : 17 : 1 : 0));
  ponFt(X_CST : dicEnt(o : l : 15 : 1 : 0));
  ponFt(X_ENC : dicEnt(o : l : 16 : 1 : 0));
  ponFt(X_ROS : dicCff(o : l : 1230 : 3 : -1) >= 0);
  ponFt(X_FDA : dicEnt(o : l : 1236 : 1 : 0));
  ponFt(X_FDS : dicEnt(o : l : 1237 : 1 : 0));
  em = foMat((fA - 1) * 6 + 1);         // dentro de una OpenType, la de head
  if cffMatriz(o : l : %addr(m));
    copia(%addr(foMat) + (fA - 1) * 48 : %addr(m) : 48);
  elseif em = 0;
    foMat((fA - 1) * 6 + 1) = 0.001;
    foMat((fA - 1) * 6 + 4) = 0.001;
  endif;
  if ft(X_FDA) > 0;                     // la matriz de verdad puede estar en el FD: aqui la del primero
    pr = ixDato(ft(X_FDA) : 0 : su);
    if pr > 0 and cffMatriz(pr : su : %addr(m));
      if dicCff(o : l : 1207 : 1 : 0) <> 0 or dicCff(o : l : 1207 : 2 : 0) <> 0;
        multiplica(%addr(m) : %addr(foMat) + (fA - 1) * 48 : %addr(m));
      endif;
      copia(%addr(foMat) + (fA - 1) * 48 : %addr(m) : 48);
    endif;
  endif;
  pr = dicEnt(o : l : 18 : 2 : 0);
  su = dicEnt(pr : %int(entre(dicCff(o : l : 18 : 1 : 0) : 0 : 100000)) : 19 : 1 : 0);
  if pr > 0 and su > 0;
    ponFt(X_LSU : pr + su);
  endif;
  su = %int(entre(dicCff(o : l : 18 : 1 : 0) : 0 : 100000));
  ponFt(X_DEFW : %int(entre(dicCff(pr : su : 20 : 1 : 0) : -100000 : 100000)));
  ponFt(X_NOMW : %int(entre(dicCff(pr : su : 21 : 1 : 0) : -100000 : 100000)));
  foNG(fA) = %int(ixN(ft(X_CHS)));
  return foNG(fA) > 0;
end-proc;

// Los Expert (Adobe Technical Note 5176, apendices B y C): versalitas, cifras antiguas, fracciones... cual: 0, de codigo a SID;
// 1 y 2, de glifo a SID con el charset Expert o el ExpertSubset. 0 si no hay
dcl-proc exTramo inline;
  dcl-pi *n int(20);
    x int(20) value;
    a int(20) value;
    n int(20) value;
    s int(20) value;
  end-pi;
  return %si(x >= a and x < a + n : s + x - a : 0);
end-proc;

dcl-proc cffExpert;
  dcl-pi *n int(20);
    cual int(20) value;
    x    int(20) value;
  end-pi;
  if cual = 0;
    return exTramo(x : 32 : 1 : 1) + exTramo(x : 33 : 2 : 229) + exTramo(x : 36 : 8 : 231) + exTramo(x : 44 : 3 : 13)
         + exTramo(x : 47 : 1 : 99) + exTramo(x : 48 : 10 : 239) + exTramo(x : 58 : 2 : 27) + exTramo(x : 60 : 4 : 249)
         + exTramo(x : 65 : 5 : 253) + exTramo(x : 73 : 1 : 258) + exTramo(x : 76 : 4 : 259) + exTramo(x : 82 : 3 : 263)
         + exTramo(x : 86 : 1 : 266) + exTramo(x : 87 : 2 : 109) + exTramo(x : 89 : 3 : 267) + exTramo(x : 93 : 34 : 270)
         + exTramo(x : 161 : 3 : 304) + exTramo(x : 166 : 5 : 307) + exTramo(x : 172 : 1 : 312) + exTramo(x : 175 : 1 : 313)
         + exTramo(x : 178 : 2 : 314) + exTramo(x : 182 : 3 : 316) + exTramo(x : 188 : 1 : 158) + exTramo(x : 189 : 1 : 155)
         + exTramo(x : 190 : 1 : 163) + exTramo(x : 191 : 7 : 319) + exTramo(x : 200 : 1 : 326) + exTramo(x : 201 : 1 : 150)
         + exTramo(x : 202 : 1 : 164) + exTramo(x : 203 : 1 : 169) + exTramo(x : 204 : 52 : 327);
  elseif cual = 1;
    return exTramo(x : 0 : 2 : 0) + exTramo(x : 2 : 10 : 229) + exTramo(x : 12 : 3 : 13) + exTramo(x : 15 : 1 : 99)
         + exTramo(x : 16 : 10 : 239) + exTramo(x : 26 : 2 : 27) + exTramo(x : 28 : 18 : 249) + exTramo(x : 46 : 2 : 109)
         + exTramo(x : 48 : 52 : 267) + exTramo(x : 100 : 1 : 158) + exTramo(x : 101 : 1 : 155) + exTramo(x : 102 : 1 : 163)
         + exTramo(x : 103 : 8 : 319) + exTramo(x : 111 : 1 : 150) + exTramo(x : 112 : 1 : 164) + exTramo(x : 113 : 1 : 169)
         + exTramo(x : 114 : 52 : 327);
  endif;
  return exTramo(x : 0 : 2 : 0) + exTramo(x : 2 : 2 : 231) + exTramo(x : 4 : 4 : 235) + exTramo(x : 8 : 3 : 13)
       + exTramo(x : 11 : 1 : 99) + exTramo(x : 12 : 10 : 239) + exTramo(x : 22 : 2 : 27) + exTramo(x : 24 : 3 : 249)
       + exTramo(x : 27 : 14 : 253) + exTramo(x : 41 : 2 : 109) + exTramo(x : 43 : 4 : 267) + exTramo(x : 47 : 1 : 272)
       + exTramo(x : 48 : 3 : 300) + exTramo(x : 51 : 1 : 305) + exTramo(x : 52 : 2 : 314) + exTramo(x : 54 : 1 : 158)
       + exTramo(x : 55 : 1 : 155) + exTramo(x : 56 : 1 : 163) + exTramo(x : 57 : 7 : 320) + exTramo(x : 64 : 1 : 150)
       + exTramo(x : 65 : 1 : 164) + exTramo(x : 66 : 1 : 169) + exTramo(x : 67 : 20 : 327);
end-proc;

dcl-proc cffSid;                        // SID (o CID) de un glifo segun el charset
  dcl-pi *n int(20);
    gid int(20) value;
  end-pi;
  dcl-s o int(20);
  dcl-s f int(20);
  dcl-s k int(20) inz(1);
  dcl-s n int(20);
  o = ft(X_CST);
  if gid = 0;
    return 0;
  endif;
  if o = 1 or o = 2;
    return cffExpert(o : gid);
  elseif o <= 0;
    return gid;                         // ISOAdobe
  endif;
  f = fb(o);
  o += 1;
  if f = 0;
    return fw(o + 2 * (gid - 1));
  endif;
  dow k < foNG(fA) and o < nFt;
    n = fb(o + 2);
    if f = 2;
      n = fw(o + 2);
    endif;
    if gid <= k + n;
      return fw(o) + gid - k;
    endif;
    k += n + 1;
    o += 3 + (f = 2);
  enddo;
  return 0;
end-proc;

dcl-proc cffPorCid;
  dcl-pi *n int(10);
    cid int(20) value;
  end-pi;
  dcl-s o int(20);
  dcl-s f int(20);
  dcl-s k int(20) inz(1);
  dcl-s n int(20);
  o = ft(X_CST);
  if cid = 0 or o <= 2;
    return %int(cid);
  endif;
  f = fb(o);
  o += 1;
  dow k < foNG(fA) and o < nFt;
    n = 0;
    if f = 1;
      n = fb(o + 2);
    elseif f = 2;
      n = fw(o + 2);
    endif;
    if cid >= fw(o) and cid <= fw(o) + n;
      return %int(k + cid - fw(o));
    endif;
    k += n + 1;
    o += 2 + f;
  enddo;
  return 0;
end-proc;

// Deja apuntado el glifo de cada CID de una CFF por CID, como un /CIDToGIDMap: buscarlo por el charset en cada letra es
// recorrerlo entero. Se hace con la primera letra, que hay documentos con miles de fuentes
dcl-proc cffMapa;
  dcl-s pM pointer;
  dcl-s m  uns(3) dim(1) based(pM);
  dcl-s o  int(20);
  dcl-s f  int(20);
  dcl-s k  int(20) inz(1);
  dcl-s n  int(20);
  dcl-s c  int(20);
  dcl-s i  int(20);
  dcl-s v  int(20);
  o = ft(X_CST);
  if o <= 2;
    return;
  endif;
  pM = reservaCeros(65536 : 2);
  if pM = *null;
    return;
  endif;
  f = fb(o);
  o += 1;
  dow k < foNG(fA) and o < nFt;
    n = 0;
    if f = 1;
      n = fb(o + 2);
    elseif f = 2;
      n = fw(o + 2);
    endif;
    c = fw(o);
    for i = c to %min(c + n : 65535);
      if m(2 * i + 1) = 0 and m(2 * i + 2) = 0 and i > 0;       // repetido, vale el primero
        v = %min(k + i - c : 65535);
        m(2 * i + 1) = %shr(v : 8);
        m(2 * i + 2) = %bitand(v : 255);
      endif;
    endfor;
    k += n + 1;
    o += 2 + f;
  enddo;
  foMapa(fA) = pM;
  foMapaN(fA) = 65536;
end-proc;

// El primer glifo de ese SID, o -1: de una pasada por el charset
dcl-proc cffPorSid;
  dcl-pi *n int(10);
    sid int(20) value;
  end-pi;
  dcl-s i int(20);
  if sid <= 0;
    return -1;
  elseif ft(X_CST) = 1 or ft(X_CST) = 2;
    for i = 1 to %min(foNG(fA) - 1 : 165);     // no tienen mas
      if cffExpert(ft(X_CST) : i) = sid;
        return %int(i);
      endif;
    endfor;
    return -1;
  endif;
  i = cffPorCid(sid);
  return %si(i > 0 and i < foNG(fA) : %int(i) : -1);
end-proc;

dcl-proc cffPorNombre;                  // glifo por su nombre, o -1
  dcl-pi *n int(10);
    nom pointer value;
  end-pi;
  if nom = *null;
    return -1;
  endif;
  return %int(tnBusca(nombresDe() : resumenC(nom)));
end-proc;

dcl-proc cffCodigo;                     // glifo de un codigo por la codificacion de la propia fuente
  dcl-pi *n int(10);
    c int(10) value;
  end-pi;
  dcl-s o int(20);
  dcl-s f int(20);
  dcl-s n int(20);
  dcl-s i int(20);
  dcl-s g1 int(20) inz(1);
  o = ft(X_ENC);
  if o = 1;                              // la Expert
    return cffPorSid(cffExpert(0 : c));
  elseif o <= 0;
    return cffPorNombre(nombreEn(2 : c));
  endif;
  f = %bitand(fb(o) : 127);
  n = fb(o + 1);
  o += 2;
  for i = 0 to n - 1;
    if f = 0;
      if fb(o + i) = c;
        return %int(i + 1);
      endif;
    else;
      if c >= fb(o + 2 * i) and c <= fb(o + 2 * i) + fb(o + 2 * i + 1);
        return %int(g1 + c - fb(o + 2 * i));
      endif;
      g1 += fb(o + 2 * i + 1) + 1;
    endif;
  endfor;
  if fb(ft(X_ENC)) >= 128;               // suplementos: codigo y nombre (SID)
    o += n * (1 + f);
    for i = 0 to fb(o) - 1;
      if fb(o + 1 + 3 * i) = c;
        g1 = cffPorSid(fw(o + 2 + 3 * i));
        if g1 > 0;
          return %int(g1);
        endif;
      endif;
    endfor;
  endif;
  return -1;
end-proc;

dcl-s cPila float(8) dim(64);           // pila del interprete de glifos
dcl-s cN    int(10);
dcl-s cGuarda float(8) dim(32);         // lo que un glifo se guarda con put
dcl-s cGuardo ind;                      // y si alguno lo ha hecho
dcl-s cGira float(8) dim(64);
dcl-s cPis  int(10);                    // pistas (hints) vistas
dcl-s cFin  ind;
dcl-s cPieza ind;                       // se dibuja una pieza de una letra con acento
dcl-s cLsu  int(20);                    // subrutinas locales de este glifo
dcl-s cAnch ind;                        // ya paso la anchura
dcl-s cAncho float(8);                  // la que dice el programa del ultimo glifo, en sus unidades

dcl-proc cEntero;                       // un numero que hace de indice puede salir de una cuenta: 13 * (107 / 13) no da 107 justo
  dcl-pi *n int(10);
    v float(8) value;
  end-pi;
  return %int(v + %si(v < 0 : -0.001 : 0.001));
end-proc;

// Las cuentas de un glifo de tipo 2: 12 y el codigo. *off si no es ninguna, o si le faltan numeros. Lo que sale no pasa de lo que
// cabe en un numero de los suyos
dcl-proc cCuenta;
  dcl-pi *n ind;
    b int(10) value;
  end-pi;
  dcl-s v float(8);
  dcl-s w float(8);
  dcl-s k int(10);
  dcl-s n int(10);
  dcl-s i int(10);
  if b = 23 and cN < 60;                 // random: uno cualquiera entre 0 y 1, y siempre el mismo
    cN += 1;
    cPila(cN) = 0.5;
    return *on;
  endif;
  if cN < 1;
    return *off;
  endif;
  v = cPila(cN);
  if b = 20 and cN >= 2;                 // put
    k = cEntero(entre(v : -1 : 32));
    if k >= 0 and k < 32;
      cGuarda(k + 1) = cPila(cN - 1);
      cGuardo = *on;
    endif;
    cN -= 2;
    return *on;
  elseif b = 30 and cN >= 2;             // roll: gira los n de arriba k sitios hacia arriba
    n = cEntero(entre(cPila(cN - 1) : 0 : 64));
    k = cEntero(v);
    cN -= 2;
    if n > cN;
      return *off;
    endif;
    if n > 1;
      k = %rem(%rem(k : n) + n : n);
      for i = 0 to n - 1;
        cGira(%rem(i + k : n) + 1) = cPila(cN - n + 1 + i);
      endfor;
      for i = 1 to n;
        cPila(cN - n + i) = cGira(i);
      endfor;
    endif;
    return *on;
  elseif b = 22 and cN >= 4;             // ifelse: a b c d deja a si c <= d, y si no, b
    if cPila(cN - 1) > v + 0.00001;    // menos de lo que distingue un 16.16
      cPila(cN - 3) = cPila(cN - 2);
    endif;
    cN -= 3;
    return *on;
  endif;
  if b = 18;                             // drop
    cN -= 1;
    return *on;
  elseif b = 27;                         // dup
    if cN >= 60;
      return *off;
    endif;
    cN += 1;
  elseif b = 9;                          // abs
    v = %abs(v);
  elseif b = 14;                         // neg
    v = -v;
  elseif b = 26;                         // sqrt
    v = %sqrt(%max(0.0 : v));
  elseif b = 5;                          // not
    v = %si(v = 0 : 1 : 0);
  elseif b = 21;                         // get
    k = cEntero(entre(v : -1 : 32));
    v = 0;
    if k >= 0 and k < 32;
      v = cGuarda(k + 1);
    endif;
  elseif b = 29 and cN >= 2;             // index
    k = cN - 1 - cEntero(entre(v : 0 : cN - 2));
    v = cPila(k);
  elseif cN >= 2 and (b = 3 or b = 4 or b = 10 or b = 11 or b = 12 or b = 15 or b = 24 or b = 28);
    w = cPila(cN - 1);
    if b = 28;                           // exch
      cPila(cN - 1) = v;
      v = w;
    else;
      cN -= 1;
      if b = 10;                         // add
        v = w + v;
      elseif b = 11;                     // sub
        v = w - v;
      elseif b = 24;                     // mul
        v = w * v;
      elseif b = 3;                      // and
        v = %si(w <> 0 and v <> 0 : 1 : 0);
      elseif b = 4;                      // or
        v = %si(w <> 0 or v <> 0 : 1 : 0);
      elseif b = 15;                     // eq
        v = %si(%abs(w - v) < 0.00001 : 1 : 0);
      elseif v <> 0;                     // div
        v = w / v;
      endif;
    endif;
  else;
    return *off;
  endif;
  cPila(cN) = entre(v : -32768 : 32767);
  return *on;
end-proc;

dcl-proc cLimpia;                       // quita la anchura, si va delante de los n que tocan
  dcl-pi *n;
    n int(10) value;
  end-pi;
  dcl-s i int(10);
  if not cAnch and cN > n;
    cAncho = cPila(1) + ft(X_NOMW);
    for i = 1 to cN - 1;
      cPila(i) = cPila(i + 1);
    endfor;
    cN -= 1;
  endif;
  cAnch = *on;
end-proc;

dcl-proc cRel;                          // curva con incrementos
  dcl-pi *n;
    a float(8) value;
    b float(8) value;
    c float(8) value;
    d float(8) value;
    e float(8) value;
    f float(8) value;
  end-pi;
  dcl-s x1 float(8);
  dcl-s y1 float(8);
  x1 = gX + a;
  y1 = gY + b;
  gCurva(x1 : y1 : x1 + c : y1 + d : x1 + c + e : y1 + d + f);
end-proc;

dcl-s cRoto ind;                        // el programa no se entiende: el glifo no se dibuja, que saldria cualquier cosa

dcl-proc cffPrograma;
  dcl-pi *n;
    o    int(20) value;
    l    int(20) value;
    prof int(10) value;
  end-pi;
  dcl-s q  int(20);
  dcl-s b  int(20);
  dcl-s i  int(10);
  dcl-s n  int(20);
  dcl-s s  int(20);
  dcl-s z  int(20);
  dcl-s hor ind;
  dcl-s x  float(8);
  dcl-s y  float(8);
  dcl-s an float(8);
  dcl-s roto ind;
  if prof > 10;
    cFin = *on;
    return;
  endif;
  q = o;
  dow q < o + l and not cFin;
    gPasos += 1;
    if gPasos > 200000;
      cFin = *on;
      return;
    endif;
    b = fb(q);
    q += 1;
    if b >= 32 or b = 28;
      cRoto = cRoto or %abs(gX) > 32767 or %abs(gY) > 32767;
      if cN >= 60;
        cN = 0;
      endif;
      cN += 1;
      cRoto = cRoto or cN > 48;         // no caben mas (CFF, apendice B): son datos cualesquiera
      if b = 28;
        cPila(cN) = fs(q);
        q += 2;
      elseif b <= 246;
        cPila(cN) = b - 139;
      elseif b <= 250;
        cPila(cN) = (b - 247) * 256 + fb(q) + 108;
        q += 1;
      elseif b <= 254;
        cPila(cN) = -(b - 251) * 256 - fb(q) - 108;
        q += 1;
      else;
        cPila(cN) = fs(q) + fw(q + 2) / 65536.0;
        q += 4;
      endif;
      iter;
    endif;
    if b = 1 or b = 3 or b = 18 or b = 23 or b = 19 or b = 20;
      if %rem(cN : 2) = 1;
        cLimpia(%int(cN) - 1);
      endif;
      cAnch = *on;
      cPis += %div(cN : 2);
      cN = 0;
      if b = 19 or b = 20;
        q += %div(cPis + 7 : 8);
      endif;
    elseif b = 21;                      // rmoveto; hay fuentes que repiten la anchura delante: valen los ultimos
      cLimpia(2);
      if cN >= 2;
        gMueve(gX + cPila(cN - 1) : gY + cPila(cN));
      else;
        cRoto = *on;
      endif;
      cN = 0;
    elseif b = 22;
      cLimpia(1);
      if cN >= 1;
        gMueve(gX + cPila(cN) : gY);
      else;
        cRoto = *on;
      endif;
      cN = 0;
    elseif b = 4;
      cLimpia(1);
      if cN >= 1;
        gMueve(gX : gY + cPila(cN));
      else;
        cRoto = *on;
      endif;
      cN = 0;
    elseif b = 5;                       // rlineto
      cRoto = cRoto or %rem(cN : 2) = 1;
      for i = 1 to cN - 1 by 2;
        gLinea(gX + cPila(i) : gY + cPila(i + 1));
      endfor;
      cN = 0;
    elseif b = 6 or b = 7;              // hlineto, vlineto
      hor = b = 6;
      for i = 1 to cN;
        if hor;
          gLinea(gX + cPila(i) : gY);
        else;
          gLinea(gX : gY + cPila(i));
        endif;
        hor = not hor;
      endfor;
      cN = 0;
    elseif b = 8 or b = 24;             // rrcurveto, rcurveline
      i = 1;
      dow i + 5 <= cN;
        cRel(cPila(i) : cPila(i + 1) : cPila(i + 2) : cPila(i + 3) : cPila(i + 4) : cPila(i + 5));
        i += 6;
      enddo;
      if b = 24 and i + 1 <= cN;
        gLinea(gX + cPila(i) : gY + cPila(i + 1));
      endif;
      cN = 0;
    elseif b = 25;                      // rlinecurve
      i = 1;
      dow i + 7 <= cN;
        gLinea(gX + cPila(i) : gY + cPila(i + 1));
        i += 2;
      enddo;
      if i + 5 <= cN;
        cRel(cPila(i) : cPila(i + 1) : cPila(i + 2) : cPila(i + 3) : cPila(i + 4) : cPila(i + 5));
      endif;
      cN = 0;
    elseif b = 26 or b = 27;            // vvcurveto, hhcurveto
      i = 1;
      x = 0;
      if %rem(cN : 4) = 1;
        x = cPila(1);
        i = 2;
      endif;
      dow i + 3 <= cN;
        if b = 26;
          cRel(x : cPila(i) : cPila(i + 1) : cPila(i + 2) : 0 : cPila(i + 3));
        else;
          cRel(cPila(i) : x : cPila(i + 1) : cPila(i + 2) : cPila(i + 3) : 0);
        endif;
        x = 0;
        i += 4;
      enddo;
      cN = 0;
    elseif b = 30 or b = 31;            // vhcurveto, hvcurveto
      hor = b = 31;
      i = 1;
      dow i + 3 <= cN;
        y = 0;
        if cN - i = 4;
          y = cPila(cN);
        endif;
        if hor;
          cRel(cPila(i) : 0 : cPila(i + 1) : cPila(i + 2) : y : cPila(i + 3));
        else;
          cRel(0 : cPila(i) : cPila(i + 1) : cPila(i + 2) : cPila(i + 3) : y);
        endif;
        hor = not hor;
        i += 4;
      enddo;
      cN = 0;
    elseif b = 10 or b = 29;            // callsubr, callgsubr
      if cN < 1;
        cRoto = *on;
        return;
      endif;
      s = cLsu;
      if b = 29;
        s = ft(X_GSU);
      endif;
      n = ixN(s);
      z = 107;
      if n >= 33900;
        z = 32768;
      elseif n >= 1240;
        z = 1131;
      endif;
      z += cEntero(cPila(cN));
      cN -= 1;
      s = ixDato(s : z : n);
      if s > 0;
        cffPrograma(s : n : prof + 1);
      else;
        cRoto = *on;
      endif;
    elseif b = 11;
      return;
    elseif b = 14;                      // endchar, quiza con acento (como seac)
      if cN = 4;
        cAnch = *on;                    // solo las del acento: la anchura es la corriente
      endif;
      cLimpia(0);
      if cN >= 4;
        x = cPila(cN - 3);
        y = cPila(cN - 2);
        n = cEntero(entre(cPila(cN - 1) : 0 : 255));
        z = cEntero(entre(cPila(cN) : 0 : 255));
        cN = 0;
        gCierra();
        if not cPieza;                  // las piezas no llevan otras
          an = cAncho;                  // la suya: las piezas traen otra
          roto = cRoto;
          cPieza = *on;
          cffLetra(%int(n) : 0 : 0);
          cffLetra(%int(z) : x : y);
          cPieza = *off;
          cRoto = roto;
          cAncho = an;
        endif;
      endif;
      gCierra();
      cFin = *on;
    elseif b = 12;
      b = fb(q);
      q += 1;
      if cCuenta(%int(b));               // lo que sale se queda en la pila
        iter;
      endif;
      if b = 35 and cN >= 13;           // flex
        cRel(cPila(1) : cPila(2) : cPila(3) : cPila(4) : cPila(5) : cPila(6));
        cRel(cPila(7) : cPila(8) : cPila(9) : cPila(10) : cPila(11) : cPila(12));
      elseif b = 34 and cN >= 7;        // hflex
        cRel(cPila(1) : 0 : cPila(2) : cPila(3) : cPila(4) : 0);
        cRel(cPila(5) : 0 : cPila(6) : -cPila(3) : cPila(7) : 0);
      elseif b = 36 and cN >= 9;        // hflex1
        cRel(cPila(1) : cPila(2) : cPila(3) : cPila(4) : cPila(5) : 0);
        cRel(cPila(6) : 0 : cPila(7) : cPila(8) : cPila(9) : -(cPila(2) + cPila(4) + cPila(8)));
      elseif b = 37 and cN >= 11;       // flex1
        x = cPila(1) + cPila(3) + cPila(5) + cPila(7) + cPila(9);
        y = cPila(2) + cPila(4) + cPila(6) + cPila(8) + cPila(10);
        cRel(cPila(1) : cPila(2) : cPila(3) : cPila(4) : cPila(5) : cPila(6));
        if %abs(x) > %abs(y);
          cRel(cPila(7) : cPila(8) : cPila(9) : cPila(10) : cPila(11) : -y);
        else;
          cRel(cPila(7) : cPila(8) : cPila(9) : cPila(10) : -x : cPila(11));
        endif;
      endif;
      cN = 0;
    else;
      cN = 0;
    endif;
  enddo;
end-proc;

dcl-proc cffLetra;                      // una letra de StandardEncoding, desplazada
  dcl-pi *n;
    c    int(10) value;
    x    float(8) value;
    y    float(8) value;
  end-pi;
  dcl-s gid int(10);
  gid = cffPorNombre(nombreEn(2 : c));
  if gid > 0;
    cffGlifo(gid : x : y);
  endif;
end-proc;

// En una CFF por CID, las subrutinas de cada FD: cuales son sale de dos diccionarios, que se leen una vez. Detras, si no todos los
// FD tienen la misma /FontMatrix, lo que va de la de cada uno a la del primero, que es la de la fuente
dcl-s foFd pointer dim(MAXFU);
dcl-s cGiro pointer;                    // la del FD de este glifo, o *null

dcl-proc fdGiros;                       // la apunta en pV; *off si son todas iguales
  dcl-pi *n ind;
    pV pointer value;
  end-pi;
  dcl-s m   float(8) dim(6);
  dcl-s m0  float(8) dim(6);
  dcl-s v   float(8) dim(6);
  dcl-s o   int(20);
  dcl-s l   int(20);
  dcl-s i   int(20);
  dcl-s k   int(20);
  dcl-s hay ind inz(*off);
  for i = 0 to %min(ixN(ft(X_FDA)) : 256) - 1;
    o = ixDato(ft(X_FDA) : i : l);
    if o = 0 or not cffMatriz(o : l : %addr(m));
      o = ixDato(ixFin(fb(2)) : 0 : l); // sin ella: la de arriba, o la corriente; con las dos, se multiplican
      for k = 1 to 6;
        m(k) = %si(k = 1 or k = 4 : %si(dicCff(o : l : 1207 : 1 : 0) <> 0 or dicCff(o : l : 1207 : 2 : 0) <> 0 : 1.0 : 0.001) : 0.0);
      endfor;
    endif;
    if i = 0;
      copia(%addr(m0) : %addr(m) : 48);
      if not invierte(%addr(m) : %addr(v));
        return *off;
      endif;
    endif;
    for k = 1 to 6;
      hay = hay or m(k) <> m0(k);
    endfor;
    multiplica(%addr(m) : %addr(v) : pV + i * 48);
  endfor;
  return hay;
end-proc;

dcl-proc fdDe;                          // el FD de un glifo, segun /FDSelect
  dcl-pi *n int(20);
    gid   int(20) value;
    orden ind value;                    // los tramos van de menor a mayor
  end-pi;
  dcl-s s int(20);
  dcl-s i int(20) inz(0);
  dcl-s n int(20);
  dcl-s m int(20);
  s = ft(X_FDS);
  if fb(s) = 0;
    return fb(s + 1 + gid);
  elseif fb(s) <> 3;
    return 0;
  endif;
  n = fw(s + 1);
  if orden;                             // por mitades: el ultimo que no empieza despues de el
    dow n - i > 1;
      m = %div(i + n : 2);
      if fw(s + 3 + 3 * m) <= gid;
        i = m;
      else;
        n = m;
      endif;
    enddo;
  endif;
  for i = i to n - 1;
    if gid >= fw(s + 3 + 3 * i) and gid < fw(s + 6 + 3 * i);
      return fb(s + 5 + 3 * i);
    endif;
  endfor;
  return 0;
end-proc;

dcl-proc fdEnOrden;
  dcl-pi *n ind;
  end-pi;
  dcl-s s int(20);
  dcl-s i int(20);
  s = ft(X_FDS);
  if fb(s) = 3;
    for i = 1 to fw(s + 1) - 1;
      if fw(s + 3 + 3 * i) < fw(s + 3 * i);
        return *off;
      endif;
    endfor;
  endif;
  return *on;
end-proc;

dcl-proc fdSubrutinas;                  // las del FD de un glifo; 0 si no tiene
  dcl-pi *n int(20);
    gid int(20) value;
  end-pi;
  dcl-s p   pointer;
  dcl-s sub int(20) dim(258) based(p);  // la primera, 1 si /FDSelect va en orden y 2 si no; luego, por FD, donde estan + 1; y si
                                        // detras van las matrices
  dcl-s pV  pointer;
  dcl-s gir ind;
  dcl-s fd  int(20);
  dcl-s o   int(20);
  dcl-s l   int(20);
  dcl-s pr  int(20);
  dcl-s su  int(20) inz(0);
  p = foFd(fA);
  if p = *null;
    gir = ixN(ft(X_FDA)) > 1;
    if gir;
      pV = reservaCeros(256 : 48);
      gir = pV <> *null;
    endif;
    if gir;
      gir = fdGiros(pV);
    endif;
    p = reservaCeros(%si(gir : 258 + 1536 : 258) : 8);
    if p = *null;
      libera(pV);
      falla('~no hay memoria para una fuente');
      return 0;
    endif;
    if gir;
      sub(258) = 1;
      copia(p + 258 * 8 : pV : 256 * 48);
    endif;
    libera(pV);
    foFd(fA) = p;
    sub(1) = %si(fdEnOrden() : 1 : 2);
  endif;
  fd = fdDe(gid : sub(1) = 1);
  if sub(258) > 0 and fd < ixN(ft(X_FDA));
    cGiro = p + 258 * 8 + fd * 48;
  endif;
  if sub(fd + 2) = 0;
    o = ixDato(ft(X_FDA) : fd : l);
    if o > 0;
      pr = dicEnt(o : l : 18 : 2 : 0);
      su = dicEnt(pr : %int(entre(dicCff(o : l : 18 : 1 : 0) : 0 : 100000)) : 19 : 1 : 0);
      su = %si(pr > 0 and su > 0 : pr + su : 0);
    endif;
    sub(fd + 2) = su + 1;
  endif;
  return sub(fd + 2) - 1;
end-proc;

dcl-proc cffGlifo;
  dcl-pi *n;
    gid  int(10) value;
    x    float(8) value;
    y    float(8) value;
  end-pi;
  dcl-s o  int(20);
  dcl-s l  int(20);
  dcl-s n0 int(20);
  dcl-s m  float(8) dim(6);
  cGiro = *null;
  cLsu = ft(X_LSU);
  if ft(X_FDA) > 0;                     // cada glifo, con las subrutinas de su FD
    cLsu = fdSubrutinas(gid);
  endif;
  o = ixDato(ft(X_CHS) : gid : l);
  if o = 0;
    return;
  endif;
  cN = 0;
  cPis = 0;
  cFin = *off;
  cAnch = *off;
  cRoto = *off;
  if cGuardo;               // cada glifo empieza sin nada guardado
    llena(%addr(cGuarda) : 0 : 256);
    cGuardo = *off;
  endif;
  n0 = nCam;
  if cGiro <> *null;                    // su FD lleva otra matriz que el primero
    copia(%addr(m) : %addr(matG) : 48);
    multiplica(cGiro : %addr(matG) : %addr(matG));
  endif;
  gMueve(x : y);
  cffPrograma(o : l : 0);
  gCierra();
  if cGiro <> *null;
    copia(%addr(matG) : %addr(m) : 48);
  endif;
  if cRoto;
    nCam = n0;
  endif;
end-proc;

// ------------------------------------------------------------------ Type 1
// Tras abrirla, los programas de glifo quedan descifrados en su sitio. Dos tablas de 4 numeros
// por elemento: nombre (posicion y largo) y programa (posicion y largo).
dcl-s foT1g pointer dim(MAXFU);
dcl-s foT1s pointer dim(MAXFU);
dcl-s foT1e pointer dim(MAXFU);         // codificacion propia: puntero a nombre por codigo

dcl-proc descifra;
  dcl-pi *n;
    o int(20) value;
    n int(20) value;
    r int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(pFt);
  dcl-s i int(20);
  dcl-s c int(20);
  for i = o + 1 to %min(o + n : nFt);
    c = b(i);
    b(i) = %bitxor(c : %shr(r : 8));
    r = %bitand((c + r) * 52845 + 22719 : 65535);
  endfor;
end-proc;

dcl-proc t1Pieza;                       // siguiente pieza de texto; tkIni y tkFin
  dcl-pi *n int(10);
    q int(20);
  end-pi;
  return pieza(pFt : nFt : q);
end-proc;

dcl-proc t1Es;
  dcl-pi *n ind;
    texto pointer value options(*string);
  end-pi;
  return esTexto(pFt : tkIni : tkFin : texto);
end-proc;

dcl-proc t1Real;                        // un numero con exponente («4.88e-4»), que pieza() da como palabra; 0 si no lo es
  dcl-pi *n float(8);
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s i  int(20);
  dcl-s c  int(10);
  dcl-s v  float(8) inz(0);
  dcl-s de int(10) inz(0);               // cifras detras del punto
  dcl-s e  int(10) inz(0);
  dcl-s fase int(10) inz(0);             // 0 entero, 1 decimales, 2 exponente
  dcl-s menos ind dim(2);
  menos(1) = *off;
  menos(2) = *off;
  for i = ini to fin - 1;
    c = fb(i);
    if c >= 48 and c <= 57;
      if fase = 2;
        e = %min(e * 10 + c - 48 : 400);
      elseif i < ini + 60;
        v = v * 10 + c - 48;
        de += fase;
      endif;
    elseif c = 46 and fase = 0;
      fase = 1;
    elseif (c = 69 or c = 101) and fase < 2;
      fase = 2;
    elseif c = 45;
      menos(%si(fase = 2 : 2 : 1)) = *on;
    elseif c <> 43;
      return 0;
    endif;
  endfor;
  e = %si(menos(2) : -e : e) - de;
  dow e < 0;
    v /= 10;
    e += 1;
  enddo;
  dow e > 0 and v < 1e20;
    v *= 10;
    e -= 1;
  enddo;
  return %si(menos(1) : -v : v);
end-proc;

dcl-proc t1Eexec;                       // donde empieza el «eexec» de verdad: tras currentfile. Si no hay, el primero; o -1
  dcl-pi *n int(20);
  end-pi;
  dcl-s i int(20);
  dcl-s j int(20);
  dcl-s p int(20) inz(-1);
  for i = 0 to nFt - 7;
    if fb(i) = 101;
      if esTexto(pFt : i : i + 5 : 'eexec');
        if p < 0;
          p = i;
        endif;
        j = i;
        dow j > 0 and esBlanco(fb(j - 1));
          j -= 1;
        enddo;
        if j < i and j >= 11;
          if esTexto(pFt : j - 11 : j : 'currentfile');
            return i;
          endif;
        endif;
      endif;
    endif;
  endfor;
  return p;
end-proc;

dcl-proc t1Abre;
  dcl-pi *n ind;
  end-pi;
  dcl-s b    uns(3) dim(1) based(pFt);
  dcl-s nue  pointer;
  dcl-s c    uns(3) dim(1) based(nue);
  dcl-s i    int(20);
  dcl-s j    int(20);
  dcl-s k    int(20);
  dcl-s n    int(20);
  dcl-s q    int(20);
  dcl-s ini  int(20) inz(0);
  dcl-s hex1 ind;
  dcl-s t    int(10);
  dcl-s len4 int(20) inz(4);
  dcl-s pG1  pointer;
  dcl-s gl   int(20) dim(1) based(pG1);
  dcl-s pS1  pointer;
  dcl-s su   int(20) dim(1) based(pS1);
  dcl-s pE1  pointer;
  dcl-s en   pointer dim(256) based(pE1);
  dcl-s nG   int(10) inz(0);
  dcl-s nS   int(10) inz(0);
  dcl-s en2  ind inz(*off);             // ya en CharStrings
  dcl-s enSub ind inz(*off);
  dcl-s nomI int(20) inz(-1);
  dcl-s nomF int(20);
  dcl-s num1 int(20) inz(-1);
  dcl-s num2 int(20) inz(-1);
  dcl-s m    float(8);
  dcl-s pW   pointer;
  dcl-s pesos float(8) dim(17) based(pW);
  // un PFB lleva cabeceras de 6 bytes entre los trozos
  if fb(0) = 128;
    i = 0;
    j = 0;
    dow fb(i) = 128 and fb(i + 1) < 3;
      n = fb(i + 2) + fb(i + 3) * 256 + fb(i + 4) * 65536;
      for k = 1 to n;
        if i + 6 + k <= nFt;
          j += 1;
          b(j) = b(i + 6 + k);
        endif;
      endfor;
      i += 6 + n;
    enddo;
    nFt = j;
    foTam(fA) = nFt;
  endif;
  i = t1Eexec();
  if i < 0;
    return *off;
  endif;
  // parte clara: matriz y codificacion
  foMat((fA - 1) * 6 + 1) = 0.001;
  foMat((fA - 1) * 6 + 4) = 0.001;
  pE1 = reservaCeros(256 + 17 : 8);     // y detras, los pesos de una Multiple Master: cuantos y cuales
  if pE1 = *null;
    return *off;
  endif;
  foT1e(fA) = pE1;
  q = 0;
  dow q < i;
    t = t1Pieza(q);
    if t = T_FIN;
      leave;
    elseif t = T_NOMBRE and t1Es('/FontMatrix');
      if t1Pieza(q) = T_ABREL;
        for k = 1 to 6;
          m = 0;
          if t1Pieza(q) = T_NUMERO;
            m = tkNum;
          elseif tkFin > tkIni;
            m = t1Real(tkIni : tkFin);
            if m = 0;
              m = 0.001 * (k = 1 or k = 4);
            endif;
          endif;
          foMat((fA - 1) * 6 + %int(k)) = m;
        endfor;
      endif;
    elseif t = T_NOMBRE and t1Es('/WeightVector');
      pW = pE1 + 2048;
      if t1Pieza(q) = T_ABREL;
        for k = 1 to 16;
          t = t1Pieza(q);
          if t <> T_NUMERO and t <> T_PALABRA;
            leave;
          endif;
          pesos(k + 1) = %si(t = T_NUMERO : tkNum : t1Real(tkIni : tkFin));
          pesos(1) = k;
        endfor;
      endif;
    elseif t = T_NOMBRE and t1Es('/Encoding');
      t = t1Pieza(q);
      if t = T_PALABRA and t1Es('StandardEncoding');
        for k = 0 to 255;
          en(k + 1) = nombreEn(2 : %int(k));
        endfor;
      endif;
    elseif t = T_PALABRA and t1Es('dup');
      k = q;
      if t1Pieza(k) = T_NUMERO and tkEnt and tkNum >= 0 and tkNum < 256;
        n = tkNum;
        if t1Pieza(k) = T_NOMBRE;
          j = tkIni + 1;
          nue = reservaCeros(tkFin - tkIni + 1 : 1);
          if nue <> *null;
            copia(nue : pFt + j : tkFin - j);
            en(n + 1) = nue;
          endif;
          q = k;
        endif;
      endif;
    endif;
  enddo;
  // parte cifrada, en binario o en hexadecimal
  i += 5;
  dow i < nFt and esBlanco(fb(i));
    i += 1;
  enddo;
  hex1 = *on;
  for k = 0 to 3;
    if hexa(fb(i + k)) < 0;
      hex1 = *off;
    endif;
  endfor;
  if hex1;
    j = i;
    k = -1;
    for q = i to nFt - 1;
      n = hexa(fb(q));
      if n >= 0;
        if k < 0;
          k = n;
        else;
          j += 1;
          b(j) = k * 16 + n;
          k = -1;
        endif;
      endif;
    endfor;
    nFt = j;
    foTam(fA) = nFt;
  endif;
  descifra(i : nFt - i : 55665);
  ini = i + 4;
  pG1 = reservaCeros(65536 : 32);
  pS1 = reservaCeros(65536 : 16);
  if pG1 = *null or pS1 = *null;
    return *off;
  endif;
  foT1g(fA) = pG1;
  foT1s(fA) = pS1;
  q = ini;
  dow q < nFt;
    t = t1Pieza(q);
    if t = T_FIN;
      leave;
    elseif t = T_NOMBRE;
      if t1Es('/lenIV');
        t1Pieza(q);
        len4 = tkNum;
      elseif t1Es('/Subrs');
        enSub = *on;
      elseif t1Es('/CharStrings');
        en2 = *on;
        num1 = -1;
        num2 = -1;
        nomI = -1;
        iter;
      else;
        nomI = tkIni + 1;
        nomF = tkFin;
      endif;
      num1 = -1;
      num2 = -1;
    elseif t = T_NUMERO and tkEnt;
      num1 = num2;
      num2 = tkNum;
    elseif t = T_PALABRA;
      // «n RD » y n bytes; RD se llama de varias formas, pero va tras el numero y no es de estas
      if num2 >= 0 and num2 <= nFt - q - 1 and not t1Es('array') and not t1Es('dict')
         and not t1Es('def') and not t1Es('dup') and not t1Es('put') and not t1Es('ND')
         and ((en2 and nomI >= 0) or (not en2 and enSub and num1 >= 0 and num2 > 0));
        j = q + 1;
        n = num2;
        if len4 >= 0;
          descifra(j : n : 4330);
        endif;
        if en2 and nG < 65535;
          gl(nG * 4 + 1) = nomI;
          gl(nG * 4 + 2) = nomF - nomI;
          gl(nG * 4 + 3) = j + %max(len4 : 0);
          gl(nG * 4 + 4) = %max(0 : n - %max(len4 : 0));
          nG += 1;
          nomI = -1;
        elseif not en2 and num1 < 65536;
          if su(num1 * 2 + 1) = 0;      // si /Subrs viene dos veces (alta y baja resolucion), la primera
            su(num1 * 2 + 1) = j + %max(len4 : 0);
            su(num1 * 2 + 2) = %max(0 : n - %max(len4 : 0));
          endif;
          nS = %max(nS : %int(num1) + 1);
        endif;
        q = j + n;
      elseif en2 and t1Es('end') and nG > 0;
        if enSub;
          leave;
        endif;
        en2 = *off;                     // quiza vengan detras
      endif;
      num1 = -1;
      num2 = -1;
    endif;
  enddo;
  foNG(fA) = nG;
  ponFt(X_T1S : nS);
  nue = reserva(aEnt64(nG + 1) * 32);  // solo lo que hace falta: hay documentos con miles de fuentes
  if nue <> *null;
    copia(nue : pG1 : aEnt64(nG + 1) * 32);
    libera(pG1);
    foT1g(fA) = nue;
  endif;
  nue = reserva(aEnt64(nS + 1) * 16);
  if nue <> *null;
    copia(nue : pS1 : aEnt64(nS + 1) * 16);
    libera(pS1);
    foT1s(fA) = nue;
  endif;
  return nG > 0;
end-proc;

dcl-proc t1PorNombre;
  dcl-pi *n int(10);
    nom pointer value;
  end-pi;
  if nom = *null;
    return -1;
  endif;
  return %int(tnBusca(nombresDe() : resumenC(nom)));
end-proc;

dcl-s otra   float(8) dim(64);           // pila de PostScript de callothersubr
dcl-s otraN  int(10);
dcl-s flexN int(10);                    // puntos de flex reunidos; -1 = fuera de un flex
dcl-s flexP float(8) dim(16);
dcl-s t1Lsb float(8);
dcl-s t1Baja float(8);                  // la y de sbw

dcl-proc t1Punto;                       // un moveto dentro de un flex solo apunta
  dcl-pi *n;
    x float(8) value;
    y float(8) value;
  end-pi;
  if flexN >= 0;
    if flexN < 7;
      flexP(flexN * 2 + 1) = x;
      flexP(flexN * 2 + 2) = y;
      flexN += 1;
    endif;
    gX = x;
    gY = y;
    return;
  endif;
  gMueve(x : y);
end-proc;

// Multiple Master: r valores del primer diseno y, de cada uno, lo que cambia en los demas; con los pesos quedan r
dcl-proc t1Mezcla;
  dcl-pi *n;
    r int(10) value;
  end-pi;
  dcl-s pW pointer;
  dcl-s pesos float(8) dim(17) based(pW);
  dcl-s v float(8) dim(6);
  dcl-s m int(10);
  dcl-s i int(10);
  dcl-s j int(10);
  pW = foT1e(fA) + 2048;
  m = %int(pesos(1));
  if m < 2 or otraN <> r * m;            // sin pesos, el primero
    return;
  endif;
  for i = 1 to r;                        // el primero esta arriba del todo
    v(i) = otra(otraN + 1 - i);
    for j = 1 to m - 1;
      v(i) += pesos(j + 2) * otra(otraN + 1 - (r + (i - 1) * (m - 1) + j));
    endfor;
  endfor;
  otraN = r;
  for i = 1 to r;
    otra(r + 1 - i) = v(i);
  endfor;
end-proc;

dcl-proc t1Programa;
  dcl-pi *n;
    o    int(20) value;
    l    int(20) value;
    prof int(10) value;
  end-pi;
  dcl-s pS1 pointer;
  dcl-s su  int(20) dim(1) based(pS1);
  dcl-s q   int(20);
  dcl-s b   int(20);
  dcl-s i   int(10);
  dcl-s n   int(20);
  dcl-s x   float(8);
  dcl-s y   float(8);
  dcl-s z   float(8);
  dcl-s x0  float(8);
  dcl-s y0  float(8);
  dcl-s an  float(8);
  pS1 = foT1s(fA);
  if prof > 12;
    cFin = *on;
    return;
  endif;
  q = o;
  dow q < o + l and not cFin;
    gPasos += 1;
    if gPasos > 200000;
      cFin = *on;
      return;
    endif;
    b = fb(q);
    q += 1;
    if b >= 32;
      if cN >= 60;
        cN = 0;
      endif;
      cN += 1;
      if b <= 246;
        cPila(cN) = b - 139;
      elseif b <= 250;
        cPila(cN) = (b - 247) * 256 + fb(q) + 108;
        q += 1;
      elseif b <= 254;
        cPila(cN) = -(b - 251) * 256 - fb(q) - 108;
        q += 1;
      else;
        x = fl(q);
        if x >= 2147483648.0;
          x -= 4294967296.0;
        endif;
        cPila(cN) = x;
        q += 4;
      endif;
      iter;
    endif;
    if b = 13 and cN >= 2;              // hsbw
      t1Lsb = cPila(1);
      t1Baja = 0;
      cAncho = cPila(2);
      gX += cPila(1);
    elseif b = 21 and cN >= 2;
      t1Punto(gX + cPila(cN - 1) : gY + cPila(cN));
    elseif b = 22 and cN >= 1;
      t1Punto(gX + cPila(cN) : gY);
    elseif b = 4 and cN >= 1;
      t1Punto(gX : gY + cPila(cN));
    elseif b = 5 and cN >= 2;
      gLinea(gX + cPila(1) : gY + cPila(2));
    elseif b = 6 and cN >= 1;
      gLinea(gX + cPila(1) : gY);
    elseif b = 7 and cN >= 1;
      gLinea(gX : gY + cPila(1));
    elseif b = 8 and cN >= 6;
      cRel(cPila(1) : cPila(2) : cPila(3) : cPila(4) : cPila(5) : cPila(6));
    elseif b = 30 and cN >= 4;
      cRel(0 : cPila(1) : cPila(2) : cPila(3) : cPila(4) : 0);
    elseif b = 31 and cN >= 4;
      cRel(cPila(1) : 0 : cPila(2) : cPila(3) : 0 : cPila(4));
    elseif b = 9;
      x = gX;
      y = gY;
      gCierra();
      gX = x;                           // en Type 1 cerrar no mueve el punto
      gY = y;
    elseif b = 10;                      // callsubr
      if cN < 1;
        return;
      endif;
      n = %int(entre(cPila(cN) : -1 : 70000));
      cN -= 1;
      if n >= 0 and n < ft(X_T1S);
        if su(n * 2 + 2) > 0;
          t1Programa(su(n * 2 + 1) : su(n * 2 + 2) : prof + 1);
        endif;
      endif;
      iter;
    elseif b = 11;
      return;
    elseif b = 14;
      gCierra();
      cFin = *on;
    elseif b = 12;
      b = fb(q);
      q += 1;
      if b = 12;                        // div
        if cN >= 2;
          if cPila(cN) <> 0;
            cPila(cN - 1) = cPila(cN - 1) / cPila(cN);
          endif;
          cN -= 1;
        endif;
        iter;
      elseif b = 16;                    // callothersubr
        if cN < 2;
          cN = 0;
          iter;
        endif;
        i = %int(entre(cPila(cN) : -1 : 1000));
        n = %int(entre(cPila(cN - 1) : 0 : cN - 2));
        cN -= 2;
        otraN = 0;
        dow n > 0;                      // los argumentos pasan a la otra pila
          otraN += 1;
          otra(otraN) = cPila(cN);
          cN -= 1;
          n -= 1;
        enddo;
        if i = 1;
          flexN = 0;
          flexP(15) = gX;
          flexP(16) = gY;
        elseif i = 0;
          if flexN >= 7;
            // el primer punto es la referencia; el camino sigue donde estaba al empezar
            gX = flexP(15);
            gY = flexP(16);
            gCurva(flexP(3) : flexP(4) : flexP(5) : flexP(6) : flexP(7) : flexP(8));
            gCurva(flexP(9) : flexP(10) : flexP(11) : flexP(12) : flexP(13) : flexP(14));
          endif;
          flexN = -1;
          otraN = 2;                     // devuelve el punto final: pop pop setcurrentpoint
          otra(1) = gY;
          otra(2) = gX;
        elseif i >= 14 and i <= 18;
          t1Mezcla(%si(i = 18 : 6 : i - 13));
        elseif i = 3 and otraN = 0;      // cambio de pistas: pop devuelve la subrutina que se le da, o la 3, que no hace nada
          otraN = 1;
          otra(1) = 3;
        endif;
        iter;
      elseif b = 17;                    // pop
        x = 0;
        if otraN > 0;
          x = otra(otraN);
          otraN -= 1;
        endif;
        cN = %min(cN : 60) + 1;
        cPila(cN) = x;
        iter;
      elseif b = 33;                    // setcurrentpoint: ya esta ahi
        cN = 0;
        iter;
      elseif b = 7 and cN >= 4;         // sbw
        t1Lsb = cPila(1);
        t1Baja = cPila(2);
        cAncho = cPila(3);
        gX += cPila(1);
        gY += cPila(2);
      elseif b = 6 and cN >= 5;         // seac: letra y acento de StandardEncoding
        z = cPila(1);
        x = cPila(2);
        y = cPila(3);
        i = %int(entre(cPila(4) : 0 : 255));
        n = %int(entre(cPila(5) : 0 : 255));
        x0 = gX - t1Lsb;
        y0 = gY - t1Baja;
        x += t1Lsb - z;
        if prof < 5;
          an = cAncho;                   // la suya: las piezas traen otra
          t1Glifo(t1PorNombre(nombreEn(2 : i)) : x0 : y0 : prof + 5);
          t1Glifo(t1PorNombre(nombreEn(2 : %int(n))) : x0 + x : y0 + y : prof + 5);
          cAncho = an;
        endif;
        cFin = *on;
      endif;
    endif;
    cN = 0;
  enddo;
end-proc;

dcl-proc t1Glifo;
  dcl-pi *n;
    gid  int(10) value;
    x    float(8) value;
    y    float(8) value;
    prof int(10) value;
  end-pi;
  dcl-s pG1 pointer;
  dcl-s gl  int(20) dim(1) based(pG1);
  if gid < 0 or gid >= foNG(fA);
    return;
  endif;
  pG1 = foT1g(fA);
  cN = 0;
  cFin = *off;
  otraN = 0;
  flexN = -1;
  gCierra();
  gX = x;
  gY = y;
  t1Programa(gl(gid * 4 + 3) : gl(gid * 4 + 4) : prof);
  gCierra();
end-proc;

// Contorno de un glifo de la fuente activa, por matG
dcl-proc contorno;
  dcl-pi *n;
    gid int(10) value;
  end-pi;
  dcl-s m float(8) dim(6);
  dcl-s n int(20);
  dcl-s n0 int(20);
  n0 = nCam;
  gAbierto = *off;
  tiAgota = *off;
  gPasos = 0;
  gX = 0;
  gY = 0;
  if foTipo(fA) = FU_TT;
    m(1) = 1;
    m(4) = 1;
    if ft(X_PIS) > 0;
      if tiGlifo(gid);
        if foGorda(fA);
          engorda(n0);
        endif;
        return;
      endif;
      gPasos = 0;
    endif;
    n = nCam;
    ttPp = 0;
    ttPn = 0;
    ttApunta = *off;
    ttMalo = *off;
    ttGlifo(gid : %addr(m) : 0);
    if ttMalo;
      nCam = n;
    else;
      ttDesplaza(n : -ttPp : 0);
    endif;
  elseif foTipo(fA) = FU_CFF;
    cPieza = *off;
    cffGlifo(gid : 0 : 0);
  elseif foTipo(fA) = FU_T1;
    t1Glifo(gid : 0 : 0 : 0);
  endif;
  gCierra();
  if foGorda(fA);
    engorda(n0);
  endif;
end-proc;

// Normal, en em y de largo 1, a la izquierda de un trozo de camino que mide (dx, dy) ya colocado
dcl-proc normalEm;
  dcl-pi *n;
    dx float(8) value;
    dy float(8) value;
    pE pointer value;
    de float(8) value;
    nx float(8);
    ny float(8);
  end-pi;
  dcl-s e float(8) dim(4) based(pE);
  dcl-s x float(8);
  dcl-s y float(8);
  dcl-s l float(8);
  x = (dx * e(4) - dy * e(3)) / de;
  y = (dy * e(1) - dx * e(2)) / de;
  l = %sqrt(x * x + y * y);
  nx = 0;
  ny = 0;
  if l > 0;
    nx = -y / l;
    ny = x / l;
  endif;
end-proc;

// El primer punto detras del i, sin pasar del j, que no esta en su sitio; si no lo hay, se queda el (x, y) que venia
dcl-proc siguienteOtro;
  dcl-pi *n ind;
    i int(20) value;
    j int(20) value;
    x float(8);
    y float(8);
  end-pi;
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  dcl-s k  int(20);
  for k = i + 1 to j;
    if cx(k) <> cx(i) or cy(k) <> cy(i);
      x = cx(k);
      y = cy(k);
      return *on;
    endif;
  endfor;
  return x <> cx(i) or y <> cy(i);
end-proc;

// Una negrita que no se tiene: el contorno anadido desde el punto n0 se separa de si mismo ENGORDE em hacia fuera. Fuera es a un
// lado o al otro segun de que mano sean los contornos de la fuente, y eso lo dice el area de todos juntos
dcl-c ENGORDE 0.015;
dcl-proc engorda;
  dcl-pi *n;
    n0 int(20) value;
  end-pi;
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  dcl-s cm uns(3) dim(1) based(pCm);
  dcl-s e  float(8) dim(4);            // de em a donde estan los puntos
  dcl-s de float(8);
  dcl-s ar float(8) inz(0);
  dcl-s i  int(20);
  dcl-s j  int(20);
  dcl-s a  int(20);                    // el subcamino va de a a z
  dcl-s z  int(20);
  dcl-s px float(8);                   // el punto de antes, este y el siguiente, donde estaban
  dcl-s py float(8);
  dcl-s x  float(8);
  dcl-s y  float(8);
  dcl-s x0 float(8);
  dcl-s y0 float(8);
  dcl-s ux float(8);                   // las normales de los dos lados
  dcl-s uy float(8);
  dcl-s vx float(8);
  dcl-s vy float(8);
  dcl-s sx float(8);
  dcl-s sy float(8);
  dcl-s f  float(8);
  for i = 1 to 4;
    e(i) = matG(i) / foMat((fA - 1) * 6 + 1);
  endfor;
  de = e(1) * e(4) - e(2) * e(3);
  if nCam < n0 + 3 or not (%abs(de) > 1e-12);
    return;
  endif;
  a = n0 + 1;
  for i = n0 + 1 to nCam;
    if cm(i) = 1;
      a = i;
    else;
      ar += (cx(i - 1) - cx(a)) * (cy(i) - cy(a)) - (cx(i) - cx(a)) * (cy(i - 1) - cy(a));
    endif;
  endfor;
  f = ENGORDE;
  if (ar < 0) = (de < 0);              // al reves que las agujas del reloj, en la letra: fuera queda a la derecha
    f = -f;
  endif;
  a = n0 + 1;
  dow a <= nCam;
    z = a;
    dow z < nCam and cm(%min(z + 1 : nCam)) <> 1;
      z += 1;
    enddo;
    x0 = cx(a);
    y0 = cy(a);
    j = z;                             // el ultimo que no es el primero
    dow j > a and cx(j) = x0 and cy(j) = y0;
      j -= 1;
    enddo;
    if j >= a + 2;
      px = cx(j);
      py = cy(j);
      sx = 0;
      sy = 0;
      normalEm(x0 - px : y0 - py : %addr(e) : de : ux : uy);
      for i = a to z;
        x = cx(i);
        y = cy(i);
        if i > j;                      // de vuelta en el primero
          cx(i) = cx(a);
          cy(i) = cy(a);
          iter;
        endif;
        if i = a or x <> px or y <> py;
          vx = 0;
          vy = 0;
          sx = x0;
          sy = y0;
          if siguienteOtro(i : j : sx : sy);
            normalEm(sx - x : sy - y : %addr(e) : de : vx : vy);
          endif;
          sx = ux + vx;
          sy = uy + vy;
          if 1 + ux * vx + uy * vy > 0.4;        // el pico entero
            sx = sx / (1 + ux * vx + uy * vy);
            sy = sy / (1 + ux * vx + uy * vy);
          endif;
          ux = vx;
          uy = vy;
        endif;
        px = x;
        py = y;
        cx(i) = x + f * (sx * e(1) + sy * e(3));
        cy(i) = y + f * (sx * e(2) + sy * e(4));
      endfor;
    endif;
    a = z + 1;
  enddo;
end-proc;

// Avance que dice el programa de un glifo CFF o Type 1, en em: para cuando el PDF no trae /Widths
dcl-proc anchoPropio;
  dcl-pi *n float(8);
    gid int(10) value;
  end-pi;
  cAncho = 0;
  if foTipo(fA) = FU_CFF;
    cAncho = ft(X_DEFW);
  endif;
  nCam = 0;
  contorno(gid);
  nCam = 0;
  return cAncho * foMat((fA - 1) * 6 + 1);
end-proc;
