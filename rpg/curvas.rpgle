**FREE
// fiuufirma: ECDSA con las curvas P-256 y P-384 (FIPS 186-5, SP 800-186, SEC 1).
// Un punto son tres coordenadas homogeneas (x, y, z), de Montgomery y seguidas. La suma es la completa de Renes, Costello y Batina
// (2015, algoritmo 4, a = -3): vale para cualquier par de puntos, tambien iguales o el infinito, y no hay casos aparte.

dcl-c CV_P256 1;
dcl-c CV_P384 2;
dcl-c CV_PUNTO 144;            // bytes de un punto, el mayor

dcl-s cvN   int(10) dim(2);    // cifras
dcl-s cvP   uns(10) dim(80);   // modulos preparados del campo: 40 cifras cada uno
dcl-s cvQ   uns(10) dim(80);   // y del orden
dcl-s cvB   uns(10) dim(24);   // b, de Montgomery
dcl-s cvG   uns(10) dim(72);   // el generador
dcl-s cvHay ind;

dcl-proc cvPrepara;
  dcl-s x uns(10) dim(12);
  if cvHay;
    return;
  endif;
  cvHay = *on;
  cvN(1) = 8;
  cvN(2) = 12;
  gnHexa(%addr(x) : 8 : 'FFFFFFFF00000001000000000000000000000000FFFFFFFFFFFFFFFFFFFFFFFF');
  gnModulo(%addr(cvP) : %addr(x) : 8);
  gnHexa(%addr(x) : 8 : 'FFFFFFFF00000000FFFFFFFFFFFFFFFFBCE6FAADA7179E84F3B9CAC2FC632551');
  gnModulo(%addr(cvQ) : %addr(x) : 8);
  gnHexa(%addr(cvB) : 8 : '5AC635D8AA3A93E7B3EBBD55769886BC651D06B0CC53B0F63BCE3C3E27D2604B');
  gnHexa(%addr(cvG) : 8 : '6B17D1F2E12C4247F8BCE6E563A440F277037D812DEB33A0F4A13945D898C296');
  gnHexa(%addr(cvG) + 32 : 8 : '4FE342E2FE1A7F9B8EE7EB4A7C0F9E162BCE33576B315ECECBB6406837BF51F5');
  gnHexa(%addr(x) : 12 : 'FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFE'
                       + 'FFFFFFFF0000000000000000FFFFFFFF');
  gnModulo(%addr(cvP) + 160 : %addr(x) : 12);
  gnHexa(%addr(x) : 12 : 'FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFC7634D81F4372DDF'
                       + '581A0DB248B0A77AECEC196ACCC52973');
  gnModulo(%addr(cvQ) + 160 : %addr(x) : 12);
  gnHexa(%addr(cvB) + 48 : 12 : 'B3312FA7E23EE7E4988E056BE3F82D19181D9C6EFE8141120314088F5013875A'
                              + 'C656398D8A2ED19D2A85C8EDD3EC2AEF');
  gnHexa(%addr(cvG) + 144 : 12 : 'AA87CA22BE8B05378EB1C71EF320AD746E1D3B628BA79B9859F741E082542A38'
                               + '5502F25DBF55296C3A545E3872760AB7');
  gnHexa(%addr(cvG) + 192 : 12 : '3617DE4A96262C6F5D9E98BF9292DC29F8F41DBD289A147CE9DA3113B5F0B8C0'
                               + '0A60B1CE1D7E819D7A431D7C90EA0E5F');
  gnEntra(%addr(cvB) : %addr(cvB) : %addr(cvP));
  gnEntra(%addr(cvG) : %addr(cvG) : %addr(cvP));
  gnEntra(%addr(cvG) + 32 : %addr(cvG) + 32 : %addr(cvP));
  copia(%addr(cvG) + 64 : gnUno(%addr(cvP)) : 32);
  gnEntra(%addr(cvB) + 48 : %addr(cvB) + 48 : %addr(cvP) + 160);
  gnEntra(%addr(cvG) + 144 : %addr(cvG) + 144 : %addr(cvP) + 160);
  gnEntra(%addr(cvG) + 192 : %addr(cvG) + 192 : %addr(cvP) + 160);
  copia(%addr(cvG) + 240 : gnUno(%addr(cvP) + 160) : 48);
end-proc;

dcl-proc cvCampo;              // el modulo del campo
  dcl-pi *n pointer;
    c int(10) value;
  end-pi;
  return %addr(cvP) + 160 * (c - 1);
end-proc;

dcl-proc cvOrden;              // y el del orden
  dcl-pi *n pointer;
    c int(10) value;
  end-pi;
  return %addr(cvQ) + 160 * (c - 1);
end-proc;

dcl-proc cvBase;               // el generador
  dcl-pi *n pointer;
    c int(10) value;
  end-pi;
  return %addr(cvG) + 144 * (c - 1);
end-proc;

dcl-proc cvSuma;               // r = a + b. r puede ser cualquiera de los dos
  dcl-pi *n;
    c  int(10) value;
    pR pointer value;
    pA pointer value;
    pB pointer value;
  end-pi;
  dcl-s t  uns(10) dim(96);    // ocho numeros: t0 a t4, x3, y3 y z3
  dcl-s l  int(20);
  dcl-s m  pointer;
  dcl-s b  pointer;
  dcl-s x1 pointer;
  dcl-s y1 pointer;
  dcl-s z1 pointer;
  dcl-s x2 pointer;
  dcl-s y2 pointer;
  dcl-s z2 pointer;
  dcl-s t0 pointer;
  dcl-s t1 pointer;
  dcl-s t2 pointer;
  dcl-s t3 pointer;
  dcl-s t4 pointer;
  dcl-s x3 pointer;
  dcl-s y3 pointer;
  dcl-s z3 pointer;
  l = 4 * cvN(c);
  m = cvCampo(c);
  b = %addr(cvB) + 48 * (c - 1);
  x1 = pA;
  y1 = pA + l;
  z1 = pA + 2 * l;
  x2 = pB;
  y2 = pB + l;
  z2 = pB + 2 * l;
  t0 = %addr(t);
  t1 = t0 + 48;
  t2 = t0 + 96;
  t3 = t0 + 144;
  t4 = t0 + 192;
  x3 = t0 + 240;
  y3 = t0 + 288;
  z3 = t0 + 336;
  gnPor(t0 : x1 : x2 : m);
  gnPor(t1 : y1 : y2 : m);
  gnPor(t2 : z1 : z2 : m);
  gnSumaM(t3 : x1 : y1 : m);
  gnSumaM(t4 : x2 : y2 : m);
  gnPor(t3 : t3 : t4 : m);
  gnSumaM(t4 : t0 : t1 : m);
  gnRestaM(t3 : t3 : t4 : m);
  gnSumaM(t4 : y1 : z1 : m);
  gnSumaM(x3 : y2 : z2 : m);
  gnPor(t4 : t4 : x3 : m);
  gnSumaM(x3 : t1 : t2 : m);
  gnRestaM(t4 : t4 : x3 : m);
  gnSumaM(x3 : x1 : z1 : m);
  gnSumaM(y3 : x2 : z2 : m);
  gnPor(x3 : x3 : y3 : m);
  gnSumaM(y3 : t0 : t2 : m);
  gnRestaM(y3 : x3 : y3 : m);
  gnPor(z3 : b : t2 : m);
  gnRestaM(x3 : y3 : z3 : m);
  gnSumaM(z3 : x3 : x3 : m);
  gnSumaM(x3 : x3 : z3 : m);
  gnRestaM(z3 : t1 : x3 : m);
  gnSumaM(x3 : t1 : x3 : m);
  gnPor(y3 : b : y3 : m);
  gnSumaM(t1 : t2 : t2 : m);
  gnSumaM(t2 : t1 : t2 : m);
  gnRestaM(y3 : y3 : t2 : m);
  gnRestaM(y3 : y3 : t0 : m);
  gnSumaM(t1 : y3 : y3 : m);
  gnSumaM(y3 : t1 : y3 : m);
  gnSumaM(t1 : t0 : t0 : m);
  gnSumaM(t0 : t1 : t0 : m);
  gnRestaM(t0 : t0 : t2 : m);
  gnPor(t1 : t4 : y3 : m);
  gnPor(t2 : t0 : y3 : m);
  gnPor(y3 : x3 : z3 : m);
  gnSumaM(y3 : y3 : t2 : m);
  gnPor(x3 : t3 : x3 : m);
  gnRestaM(x3 : x3 : t1 : m);
  gnPor(z3 : t4 : z3 : m);
  gnPor(t1 : t3 : t0 : m);
  gnSumaM(z3 : z3 : t1 : m);
  copia(pR : x3 : l);
  copia(pR + l : y3 : l);
  copia(pR + 2 * l : z3 : l);
end-proc;

// r = k * p, con k corriente (no de Montgomery). De cuatro en cuatro bits y mirando toda la tabla, como gnEleva
dcl-proc cvVeces;
  dcl-pi *n;
    c  int(10) value;
    pR pointer value;
    pK pointer value;
    pP pointer value;
  end-pi;
  dcl-s k   uns(10) dim(1) based(pK);
  dcl-s tab uns(10) dim(576);  // 16 puntos
  dcl-s r   uns(10) dim(36);
  dcl-s x   uns(10) dim(36);
  dcl-s n   int(10);
  dcl-s l   int(20);
  dcl-s i   int(10);
  dcl-s s   int(10);
  dcl-s j   int(20);
  dcl-s v   uns(10);
  dcl-s d   uns(10);
  n = cvN(c);
  l = 12 * n;
  copia(%addr(tab) + 4 * n : gnUno(cvCampo(c)) : 4 * n);        // el infinito es (0, 1, 0)
  copia(%addr(tab) + l : pP : l);
  for j = 2 to 15;
    cvSuma(c : %addr(tab) + l * j : %addr(tab) + l * (j - 1) : pP);
  endfor;
  copia(%addr(r) : %addr(tab) : l);
  for i = n downto 1;
    for s = 28 downto 0 by 4;
      cvSuma(c : %addr(r) : %addr(r) : %addr(r));
      cvSuma(c : %addr(r) : %addr(r) : %addr(r));
      cvSuma(c : %addr(r) : %addr(r) : %addr(r));
      cvSuma(c : %addr(r) : %addr(r) : %addr(r));
      v = %bitand(%shr(k(i) : s) : 15);
      for j = 0 to 15;
        d = j;
        d = %bitxor(d : v);
        d = %shr(d - 1 : 31);
        gnElige(%addr(x) : %addr(tab) + l * j : %addr(x) : 3 * n : d);
      endfor;
      cvSuma(c : %addr(r) : %addr(r) : %addr(x));
    endfor;
  endfor;
  copia(pR : %addr(r) : l);
  olvida(%addr(r) : 144);
  olvida(%addr(x) : 144);
end-proc;

// La x de un punto, corriente. *off si es el infinito
dcl-proc cvEquis;
  dcl-pi *n ind;
    c  int(10) value;
    pX pointer value;
    pP pointer value;
  end-pi;
  dcl-s z uns(10) dim(12);
  dcl-s l int(20);
  l = 4 * cvN(c);
  if gnCero(pP + 2 * l : cvN(c));
    return *off;
  endif;
  gnInverso(%addr(z) : pP + 2 * l : cvCampo(c));
  gnPor(%addr(z) : %addr(z) : pP : cvCampo(c));
  gnSale(pX : %addr(z) : cvCampo(c));
  return *on;
end-proc;

// Un punto escrito como 04 X Y, o comprimido, 02 X o 03 X (SEC 1, 2.3.4). *off si no es de la curva
dcl-proc cvPunto;
  dcl-pi *n ind;
    c  int(10) value;
    pR pointer value;
    pB pointer value;
    nB int(20) value;
  end-pi;
  dcl-s b  uns(3) dim(1) based(pB);
  dcl-s l  int(20);
  dcl-s n  int(10);
  dcl-s i  int(10);
  dcl-s m  pointer;
  dcl-s u  uns(10) dim(12);
  dcl-s v  uns(10) dim(12);
  dcl-s y  uns(10) dim(12);
  dcl-s corto ind;
  cvPrepara();
  n = cvN(c);
  l = 4 * n;
  m = cvCampo(c);
  if nB <> l + 1 and nB <> 2 * l + 1;
    return *off;
  endif;
  corto = nB = l + 1;                    // comprimido: la x, y si la y es par o impar
  if corto and b(1) <> 2 and b(1) <> 3 or not corto and b(1) <> 4;
    return *off;
  endif;
  gnLee(pR : n : pB + 1 : l);
  if not gnMenor(pR : gnM(m) : n);
    return *off;
  endif;
  gnEntra(pR : pR : m);
  if not corto;
    gnLee(pR + l : n : pB + 1 + l : l);
    if not gnMenor(pR + l : gnM(m) : n);
      return *off;
    endif;
    gnEntra(pR + l : pR + l : m);
  endif;
  copia(pR + 2 * l : gnUno(m) : l);
  gnPor(%addr(u) : pR : pR : m);         // y2 = x3 - 3x + b
  gnPor(%addr(u) : %addr(u) : pR : m);
  gnRestaM(%addr(u) : %addr(u) : pR : m);
  gnRestaM(%addr(u) : %addr(u) : pR : m);
  gnRestaM(%addr(u) : %addr(u) : pR : m);
  gnSumaM(%addr(u) : %addr(u) : %addr(cvB) + 48 * (c - 1) : m);
  if corto;                              // los dos modulos dan 3 entre 4: la raiz es elevar a (p + 1) / 4
    y(1) = 1;
    gnSuma(%addr(v) : gnM(m) : %addr(y) : n);
    for i = 1 to n;
      v(i) = %bitor(%shr(v(i) : 2) : %si(i < n : %shl(v(%min(i + 1 : n)) : 30) : 0));
    endfor;
    gnEleva(pR + l : %addr(u) : %addr(v) : n : m);
    gnSale(%addr(y) : pR + l : m);
    if %bitand(y(1) : 1) <> b(1) - 2;
      for i = 1 to n;
        v(i) = 0;
      endfor;
      gnRestaM(pR + l : %addr(v) : pR + l : m);
    endif;
  endif;
  gnPor(%addr(v) : pR + l : pR + l : m);
  return gnIgual(%addr(u) : %addr(v) : n);
end-proc;

// El resumen, como numero menor que el orden: sus bits de delante, los que quepan
dcl-proc cvResumen;
  dcl-pi *n;
    c  int(10) value;
    pR pointer value;
    pH pointer value;
    nH int(10) value;
  end-pi;
  dcl-s x uns(10) dim(12);
  gnLee(%addr(x) : cvN(c) : pH : %min(nH : 4 * cvN(c)));
  gnResto(pR : %addr(x) : cvN(c) : cvOrden(c));
end-proc;

// Es (r, s) la firma del resumen H con la clave Q? r y s, bytes con el de mas peso delante
dcl-proc ecdsaMira;
  dcl-pi *n ind;
    c  int(10) value;
    pQ pointer value;          // el punto, ya leido
    pH pointer value;
    nH int(10) value;
    p1 pointer value;
    n1 int(20) value;
    p2 pointer value;
    n2 int(20) value;
  end-pi;
  dcl-s r  uns(10) dim(12);
  dcl-s s  uns(10) dim(12);
  dcl-s z  uns(10) dim(12);
  dcl-s w  uns(10) dim(12);
  dcl-s u1 uns(10) dim(12);
  dcl-s u2 uns(10) dim(12);
  dcl-s a  uns(10) dim(36);
  dcl-s b  uns(10) dim(36);
  dcl-s n  int(10);
  dcl-s o  pointer;
  cvPrepara();
  n = cvN(c);
  o = cvOrden(c);
  if not gnLee(%addr(r) : n : p1 : n1) or not gnLee(%addr(s) : n : p2 : n2);
    return *off;
  endif;
  if gnCero(%addr(r) : n) or gnCero(%addr(s) : n) or not gnMenor(%addr(r) : gnM(o) : n) or not gnMenor(%addr(s) : gnM(o) : n);
    return *off;
  endif;
  cvResumen(c : %addr(z) : pH : nH);
  gnEntra(%addr(w) : %addr(s) : o);
  gnInverso(%addr(w) : %addr(w) : o);
  gnPor(%addr(u1) : %addr(z) : %addr(w) : o);     // corriente por de Montgomery: corriente
  gnPor(%addr(u2) : %addr(r) : %addr(w) : o);
  cvVeces(c : %addr(a) : %addr(u1) : cvBase(c));
  cvVeces(c : %addr(b) : %addr(u2) : pQ);
  cvSuma(c : %addr(a) : %addr(a) : %addr(b));
  if not cvEquis(c : %addr(z) : %addr(a));
    return *off;
  endif;
  gnResto(%addr(z) : %addr(z) : n : o);
  return gnIgual(%addr(z) : %addr(r) : n);
end-proc;
