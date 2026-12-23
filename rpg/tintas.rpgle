**FREE
// Fiuu-Boom: de CMYK a pantalla, y los ultimos colores puestos.

// Tinta a pantalla: interpola entre 81 mezclas (nada, media y entera de cada tinta) de una
// imprenta corriente. Los colores de la rejilla se han medido en lo que dibuja PDFium.
// En cada una de las 16 celdas de la rejilla el color es un polinomio de c, m, y, k (de grado uno en
// cada tinta): 16 coeficientes por canal, en el orden de los bits c m y k. Asi se evalua plegando a la
// mitad cuatro veces, con los cuatro canales (el cuarto sobra) a la par.
dcl-s tinta  float(4) dim(1024);        // celda (16) x coeficiente (16) x canal (4)
dcl-s tintaHay ind;

dcl-proc tintaPrepara;
  dcl-s pTab pointer;
  dcl-s tab  uns(3) dim(486) based(pTab);
  dcl-s p    float(8) dim(16);
  dcl-s ce   int(10);
  dcl-s e    int(10);
  dcl-s k    int(10);
  dcl-s n    int(10);
  dcl-s b    int(10);
  dcl-s c    int(10);
  if tintaHay;
    return;
  endif;
  pTab = 'FFFFFF939598231F20FFF79A96915B1E1B01FFF101968D00191A00F499C28F5973230007F6977A905645200000F7931D9055'
       + '001B0000ED028C8D0052150000EE10598B012F150000EE1D238B02021700006BCFF63C7B9300152280CA9C47785C0015048B'
       + 'C63E4B75200013008781BD4F4A7200000D8E807C524A47000000937F3A53491700000090268F560054000000932B60560534'
       + '000000962E33550D0E00000000AEEF00699100042400A99D00665D00040600A54F00652E0004000072BC00407100000F0170'
       + '7E004049000000016F45003F220000002E3092110658000001343464130F38000000363539161317000000';
  for ce = 0 to 15;
    for c = 0 to 2;
      for e = 0 to 15;                  // el color en las 16 esquinas de la celda
        n = 0;
        for k = 3 downto 0;
          n = n * 3 + %bitand(%shr(ce : k) : 1) + %bitand(%shr(e : k) : 1);
        endfor;
        n = (n * 3 + c) * 2;
        p(e + 1) = (hexa(tab(n + 1)) * 16 + hexa(tab(n + 2))) / 255.0;
      endfor;
      for k = 0 to 3;                   // y sus diferencias en cada tinta
        b = %shl(1 : k);
        for e = 0 to 15;
          if %bitand(e : b) <> 0;
            p(e + 1) = p(e + 1) - p(e - b + 1);
          endif;
        endfor;
      endfor;
      for e = 0 to 15;
        tinta(ce * 64 + e * 4 + c + 1) = p(e + 1);
      endfor;
    endfor;
  endfor;
  tintaHay = *on;
end-proc;

// Color (r g b y uno de relleno, en float(4)) en una celda, con lo que hay de cada tinta en ella (0 a 1)
dcl-proc tintaColor;
  dcl-pi *n;
    celda int(10) value;
    wc    float(4) value;
    wm    float(4) value;
    wy    float(4) value;
    wk    float(4) value;
    pR    pointer value;
  end-pi;
  dcl-s pP pointer;
  dcl-s p  float(4) dim(64) based(pP);
  dcl-s a  float(4) dim(32);
  dcl-s r  float(4) dim(4) based(pR);
  dcl-s i  int(10);
  pP = %addr(tinta) + celda * 256;
  for i = 1 to 32;
    a(i) = p(i) + wc * p(i + 32);
  endfor;
  for i = 1 to 16;
    a(i) = a(i) + wm * a(i + 16);
  endfor;
  for i = 1 to 8;
    a(i) = a(i) + wy * a(i + 8);
  endfor;
  for i = 1 to 4;
    r(i) = a(i) + wk * a(i + 4);
  endfor;
end-proc;

dcl-proc cmykUno;
  dcl-pi *n;
    pIn  pointer value;      // c, m, y, k separados TANDA numeros
    pRgb pointer value;
  end-pi;
  dcl-s ent  float(8) dim(1) based(pIn);
  dcl-s sal  float(8) dim(1) based(pRgb);
  dcl-s w    float(4) dim(4);
  dcl-s r    float(4) dim(4);
  dcl-s u    float(8);
  dcl-s k    int(10);
  dcl-s i    int(10);
  dcl-s ce   int(10) inz(0);
  if not tintaHay;
    tintaPrepara();
  endif;
  for k = 1 to 4;
    u = entre(ent((k - 1) * TANDA + 1) : 0 : 1) * 2;
    i = %min(%int(u) : 1);
    w(k) = u - i;
    ce = ce * 2 + i;
  endfor;
  tintaColor(ce : w(1) : w(2) : w(3) : w(4) : %addr(r));
  for k = 1 to 3;
    sal((k - 1) * TANDA + 1) = %min(%max(r(k) : 0) : 1);
  endfor;
end-proc;

// Una fila de n pixeles CMYK de 8 bits a RGB. pCel y pPes: celda y peso de cada valor de cada tinta.
dcl-proc cmykFila;
  dcl-pi *n;
    pF   pointer value;
    pCel pointer value;
    pPes pointer value;
    pR   pointer value;
    n    int(20) value;
  end-pi;
  dcl-s f   uns(3) dim(1) based(pF);
  dcl-s f4  uns(10) dim(1) based(pF);
  dcl-s cel int(10) dim(1024) based(pCel);
  dcl-s pes float(4) dim(1024) based(pPes);
  dcl-s r   uns(3) dim(1) based(pR);
  dcl-s c   float(4) dim(4);
  dcl-s x   int(20);
  dcl-s k   int(10);
  dcl-s c1  int(10);
  dcl-s m1  int(10);
  dcl-s y1  int(10);
  dcl-s k1  int(10);
  dcl-s v   float(4);
  tintaPrepara();
  for x = 0 to n - 1;
    if x > 0 and f4(x + 1) = f4(%max(x : 1));    // igual que el de al lado
      for k = 1 to 3;
        r(3 * x + k) = r(3 * x + k - 3);
      endfor;
      iter;
    endif;
    c1 = f(4 * x + 1) + 1;
    m1 = f(4 * x + 2) + 257;
    y1 = f(4 * x + 3) + 513;
    k1 = f(4 * x + 4) + 769;
    tintaColor(((cel(c1) * 2 + cel(m1)) * 2 + cel(y1)) * 2 + cel(k1) : pes(c1) : pes(m1) : pes(y1) : pes(k1) : %addr(c));
    for k = 1 to 3;
      v = c(k) * 255;
      r(3 * x + k) = %int(%min(%max(v + 0.5 : 0) : 255));
    endfor;
  endfor;
end-proc;

// ------------------------------------------------------------------ los ultimos colores
// Poner un color cuesta una funcion y una conversion; los documentos repiten unos pocos.
dcl-c MAXCOL 256;
dcl-c MAXCV  8;              // con mas componentes no se guardan

dcl-s cvEsp  int(20) dim(MAXCOL);       // espacio
dcl-s cvN    int(10) dim(MAXCOL);       // componentes; 0 = libre
dcl-s cvVal  float(8) dim(2048);        // MAXCV por color
dcl-s cvRgb  float(8) dim(768);
dcl-s pColor pointer;                   // sitio para convertir uno

dcl-proc colorSitio;
  dcl-pi *n int(10);
    e  int(20) value;
    pC pointer value;
    n  int(10) value;
  end-pi;
  dcl-s h int(20);
  h = resumen(pC : n * 8);
  h = %bitxor(h : e * 2654435761);
  return %int(%bitand(%bitxor(%shr(h : 13) : %shr(h : 40)) : MAXCOL - 1));
end-proc;

dcl-proc colorVisto;         // si esta guardado, lo copia a pRgb
  dcl-pi *n ind;
    e    int(20) value;
    pC   pointer value;
    n    int(10) value;
    pRgb pointer value;
  end-pi;
  dcl-s c uns(20) dim(1) based(pC);
  dcl-s p pointer;
  dcl-s v uns(20) dim(MAXCV) based(p);
  dcl-s s int(10);
  dcl-s i int(10);
  if n > MAXCV;
    return *off;
  endif;
  s = colorSitio(e : pC : n);
  if cvN(s + 1) <> n or cvEsp(s + 1) <> e;
    return *off;
  endif;
  p = %addr(cvVal) + s * MAXCV * 8;
  for i = 1 to n;
    if v(i) <> c(i);
      return *off;
    endif;
  endfor;
  copia(pRgb : %addr(cvRgb) + s * 24 : 24);
  return *on;
end-proc;

dcl-proc colorApunta;
  dcl-pi *n;
    e    int(20) value;
    pC   pointer value;
    n    int(10) value;
    pRgb pointer value;
  end-pi;
  dcl-s s int(10);
  if n > MAXCV or pError <> *null;
    return;
  endif;
  s = colorSitio(e : pC : n);
  cvEsp(s + 1) = e;
  cvN(s + 1) = n;
  copia(%addr(cvVal) + s * MAXCV * 8 : pC : n * 8);
  copia(%addr(cvRgb) + s * 24 : pRgb : 24);
end-proc;
