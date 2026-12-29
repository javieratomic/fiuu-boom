**FREE
// fiuufirma: lo que se hace con la clave privada: firmar con RSA, por el teorema chino (RFC 8017, 5.1.2), y con ECDSA y el numero de un
// solo uso calculado (RFC 6979). Ni los saltos ni las direcciones dependen de lo que vale la clave. Antes de dar una firma se comprueba
// con la clave publica: una cuenta de RSA equivocada, por el teorema chino, descubre los primos.

dcl-c PV_PRIMO 256;            // cifras de un primo, como mucho
dcl-c PV_CURVA 2;              // pvClase es la de x5Clase: 1 RSA, 2 P-256, 3 P-384
dcl-s pvClase  int(10);        // 0, ninguna
dcl-s pvP      uns(10) dim(256);
dcl-s pvQ      uns(10) dim(256);
dcl-s pvDp     uns(10) dim(256);
dcl-s pvDq     uns(10) dim(256);
dcl-s pvQi     uns(10) dim(256);
dcl-s pvNP     int(10);        // cifras de cada primo
dcl-s pvNQ     int(10);
dcl-s pvN      uns(3) dim(RSA_MAX);      // la publica: modulo y exponente
dcl-s pvNN     int(20);
dcl-s pvE      uns(3) dim(8);
dcl-s pvNE     int(20);
dcl-s pvD      uns(10) dim(12);          // y en una curva, la privada y el punto (04 X Y)
dcl-s pvPunto  uns(3) dim(97);

dcl-proc pvOlvida;
  pvClase = 0;
  olvida(%addr(pvP) : 1024);
  olvida(%addr(pvQ) : 1024);
  olvida(%addr(pvDp) : 1024);
  olvida(%addr(pvDq) : 1024);
  olvida(%addr(pvQi) : 1024);
  olvida(%addr(pvD) : 48);
end-proc;

dcl-proc pvLimpia aparte;      // y lo que las cuentas hayan dejado en la pila, debajo de quien llama
  dcl-s a uns(3) dim(262144);
  olvida(%addr(a) : 262144);
end-proc;

dcl-proc gnProducto;           // r = a * b, con nA + nB cifras. r no puede ser ninguno de los dos
  dcl-pi *n;
    pR pointer value;
    pA pointer value;
    nA int(10) value;
    pB pointer value;
    nB int(10) value;
  end-pi;
  dcl-s r uns(10) dim(1) based(pR);
  dcl-s a uns(10) dim(1) based(pA);
  dcl-s b uns(10) dim(1) based(pB);
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s x uns(20);
  dcl-s y uns(20);
  dcl-s c uns(20);
  for i = 1 to nA + nB;
    r(i) = 0;
  endfor;
  for i = 1 to nB;
    y = b(i);
    c = 0;
    for j = 1 to nA;
      x = a(j) * y + r(i + j - 1) + c;
      r(i + j - 1) = %bitand(x : GN_32);
      c = %shr(x : 32);
    endfor;
    r(i + nA) = c;
  endfor;
end-proc;

// Apunta una clave RSA. Cada numero, sus bytes sin ceros delante. *off si no es de las que valen, o si p por q no es n
dcl-proc pvRsa;
  dcl-pi *n ind;
    p   pointer value;
    pos pointer value;         // ocho parejas de principio y fin en p: n, e, d, p, q, dp, dq, qinv
  end-pi;
  dcl-s v uns(3) dim(1) based(p);
  dcl-s i int(20) dim(16) based(pos);
  dcl-s x uns(10) dim(GN_TOPE);
  dcl-s y uns(10) dim(GN_TOPE);
  dcl-s n int(10);
  dcl-s bien ind;
  pvOlvida();
  pvNN = i(2) - i(1);
  pvNE = i(4) - i(3);
  if rsaBits(p + i(1) : pvNN : p + i(3) : pvNE) = 0;
    return *off;
  endif;
  pvNP = %int(%min(%div(i(8) - i(7) + 3 : 4) : PV_PRIMO + 1));
  pvNQ = %int(%min(%div(i(10) - i(9) + 3 : 4) : PV_PRIMO + 1));
  n = %int(%div(pvNN + 3 : 4));
  if pvNP < 2 or pvNQ < 2 or pvNP > PV_PRIMO or pvNQ > PV_PRIMO or pvNP + pvNQ < n;
    return *off;
  endif;
  copia(%addr(pvN) : p + i(1) : pvNN);
  copia(%addr(pvE) : p + i(3) : pvNE);
  bien = gnLee(%addr(pvP) : pvNP : p + i(7) : i(8) - i(7));
  bien = gnLee(%addr(pvQ) : pvNQ : p + i(9) : i(10) - i(9)) and bien;
  bien = gnLee(%addr(pvDp) : pvNP : p + i(11) : i(12) - i(11)) and bien;
  bien = gnLee(%addr(pvDq) : pvNQ : p + i(13) : i(14) - i(13)) and bien;
  bien = gnLee(%addr(pvQi) : pvNP : p + i(15) : i(16) - i(15)) and bien;
  if bien;
    gnProducto(%addr(x) : %addr(pvP) : pvNP : %addr(pvQ) : pvNQ);
    gnLee(%addr(y) : pvNP + pvNQ : %addr(pvN) : pvNN);
    bien = gnIgual(%addr(x) : %addr(y) : pvNP + pvNQ);
  endif;
  if not bien;
    pvOlvida();
    return *off;
  endif;
  pvClase = 1;
  return *on;
end-proc;

// em (pvNN bytes) elevado a la clave privada, en pS. *off si algo no cuadra: entonces pS no se puede dar a nadie
dcl-proc rsaPrivada;
  dcl-pi *n ind;
    pEm pointer value;
    pS  pointer value;
  end-pi;
  dcl-s mP uns(10) dim(1540);
  dcl-s mQ uns(10) dim(1540);
  dcl-s x  uns(10) dim(GN_TOPE);
  dcl-s a  uns(10) dim(GN_TOPE);
  dcl-s b  uns(10) dim(GN_TOPE);
  dcl-s h  uns(10) dim(GN_TOPE);
  dcl-s r  uns(10) dim(GN_TOPE);
  dcl-s c  uns(3) dim(RSA_MAX);
  dcl-s n  int(10);
  dcl-s bien ind;
  n = %int(%div(pvNN + 3 : 4));
  bien = gnModulo(%addr(mP) : %addr(pvP) : pvNP);
  bien = gnModulo(%addr(mQ) : %addr(pvQ) : pvNQ) and bien;
  if bien;
    gnLee(%addr(x) : n : pEm : pvNN);
    gnResto(%addr(a) : %addr(x) : n : %addr(mP));
    gnEntra(%addr(a) : %addr(a) : %addr(mP));
    gnEleva(%addr(a) : %addr(a) : %addr(pvDp) : pvNP : %addr(mP));
    gnSale(%addr(a) : %addr(a) : %addr(mP));
    gnResto(%addr(b) : %addr(x) : n : %addr(mQ));
    gnEntra(%addr(b) : %addr(b) : %addr(mQ));
    gnEleva(%addr(b) : %addr(b) : %addr(pvDq) : pvNQ : %addr(mQ));
    gnSale(%addr(b) : %addr(b) : %addr(mQ));
    gnResto(%addr(h) : %addr(b) : pvNQ : %addr(mP));       // h = qinv * (a - b) mod p
    gnRestaM(%addr(h) : %addr(a) : %addr(h) : %addr(mP));
    gnEntra(%addr(h) : %addr(h) : %addr(mP));
    gnPor(%addr(h) : %addr(h) : %addr(pvQi) : %addr(mP));
    gnProducto(%addr(r) : %addr(h) : pvNP : %addr(pvQ) : pvNQ);
    gnSuma(%addr(r) : %addr(r) : %addr(b) : pvNP + pvNQ);  // b tiene ceros detras: mide GN_TOPE
    gnEscribe(pS : pvNN : %addr(r) : pvNP + pvNQ);
    bien = rsaPublica(%addr(pvN) : pvNN : %addr(pvE) : pvNE : pS : pvNN : %addr(c));
    if bien;
      bien = iguales(%addr(c) : pEm : pvNN) = 0;
    endif;
  endif;
  olvida(%addr(mP) : 6160);
  olvida(%addr(mQ) : 6160);
  olvida(%addr(a) : 2048);
  olvida(%addr(b) : 2048);
  olvida(%addr(h) : 2048);
  if not bien;
    olvida(pS : pvNN);
    olvida(%addr(r) : 2048);
    olvida(%addr(c) : RSA_MAX);
  endif;
  return bien;
end-proc;

// ------------------------------------------------------------------ curvas
// Apunta la clave de la curva c, que son nB bytes, y calcula su punto. *off si no esta entre 1 y el orden
dcl-proc pvEc;
  dcl-pi *n ind;
    c  int(10) value;
    pB pointer value;
    nB int(20) value;
  end-pi;
  dcl-s a uns(10) dim(36);
  dcl-s z uns(10) dim(12);
  dcl-s n int(10);
  dcl-s l int(20);
  cvPrepara();
  pvOlvida();
  n = cvN(c);
  l = 4 * n;
  if not gnLee(%addr(pvD) : n : pB : nB) or gnCero(%addr(pvD) : n) or not gnMenor(%addr(pvD) : gnM(cvOrden(c)) : n);
    pvOlvida();
    return *off;
  endif;
  cvVeces(c : %addr(a) : %addr(pvD) : cvBase(c));
  gnInverso(%addr(z) : %addr(a) + 2 * l : cvCampo(c));
  gnPor(%addr(a) : %addr(a) : %addr(z) : cvCampo(c));
  gnPor(%addr(a) + l : %addr(a) + l : %addr(z) : cvCampo(c));
  gnSale(%addr(a) : %addr(a) : cvCampo(c));
  gnSale(%addr(a) + l : %addr(a) + l : cvCampo(c));
  pvPunto(1) = 4;
  gnEscribe(%addr(pvPunto) + 1 : l : %addr(a) : n);
  gnEscribe(%addr(pvPunto) + 1 + l : l : %addr(a) + l : n);
  olvida(%addr(a) : 144);
  olvida(%addr(z) : 48);
  pvClase = c + 1;
  return *on;
end-proc;

dcl-proc pvHmac;               // k = HMAC(k, v | con lo que se pida detras)
  dcl-pi *n;
    cual int(10) value;
    pK   pointer value;
    pV   pointer value;
    byte int(10) value;        // -1, nada
    pX   pointer value;
    nX   int(20) value;
    pSal pointer value;
  end-pi;
  dcl-s e uns(20) dim(64);
  dcl-s c uns(3) dim(1);
  hmEmpieza(%addr(e) : cual : pK : rsTam(cual));
  rsMas(%addr(e) : pV : rsTam(cual));
  if byte >= 0;
    c(1) = byte;
    rsMas(%addr(e) : %addr(c) : 1);
  endif;
  rsMas(%addr(e) : pX : nX);
  hmAcaba(%addr(e) : pSal);
end-proc;

// Firma el resumen H (SHA-256 con P-256 y SHA-384 con P-384: tantos bits como el orden). r y s, 4 * cvN bytes cada uno
dcl-proc ecdsaPrivada;
  dcl-pi *n ind;
    pH pointer value;
    p1 pointer value;
    p2 pointer value;
  end-pi;
  dcl-s c  int(10);
  dcl-s cual int(10);
  dcl-s n  int(10);
  dcl-s l  int(20);
  dcl-s o  pointer;
  dcl-s x  uns(3) dim(96);     // la clave y el resumen, como los quiere la norma
  dcl-s k  uns(3) dim(64);
  dcl-s v  uns(3) dim(64);
  dcl-s z  uns(10) dim(12);
  dcl-s r  uns(10) dim(12);
  dcl-s s  uns(10) dim(12);
  dcl-s u  uns(10) dim(12);
  dcl-s w  uns(10) dim(12);
  dcl-s a  uns(10) dim(36);
  dcl-s i  int(10);
  dcl-s vez int(10);
  dcl-s bien ind inz(*off);
  c = pvClase - 1;
  cual = %si(c = CV_P256 : 256 : 384);
  n = cvN(c);
  l = 4 * n;
  o = cvOrden(c);
  cvResumen(c : %addr(z) : pH : %int(l));
  gnEscribe(%addr(x) : l : %addr(pvD) : n);
  gnEscribe(%addr(x) + l : l : %addr(z) : n);
  for i = 1 to %int(l);
    v(i) = 1;
  endfor;
  pvHmac(cual : %addr(k) : %addr(v) : 0 : %addr(x) : 2 * l : %addr(k));
  pvHmac(cual : %addr(k) : %addr(v) : -1 : *null : 0 : %addr(v));
  pvHmac(cual : %addr(k) : %addr(v) : 1 : %addr(x) : 2 * l : %addr(k));
  pvHmac(cual : %addr(k) : %addr(v) : -1 : *null : 0 : %addr(v));
  for vez = 1 to 64;                     // casi siempre sale a la primera
    pvHmac(cual : %addr(k) : %addr(v) : -1 : *null : 0 : %addr(v));
    gnLee(%addr(u) : n : %addr(v) : l);
    if not gnCero(%addr(u) : n) and gnMenor(%addr(u) : gnM(o) : n);
      cvVeces(c : %addr(a) : %addr(u) : cvBase(c));
      cvEquis(c : %addr(r) : %addr(a));
      gnResto(%addr(r) : %addr(r) : n : o);
      gnEntra(%addr(w) : %addr(pvD) : o);          // s = (z + r * d) / u
      gnPor(%addr(w) : %addr(w) : %addr(r) : o);
      gnSumaM(%addr(w) : %addr(w) : %addr(z) : o);
      gnEntra(%addr(u) : %addr(u) : o);
      gnInverso(%addr(u) : %addr(u) : o);
      gnPor(%addr(s) : %addr(u) : %addr(w) : o);
      if not gnCero(%addr(r) : n) and not gnCero(%addr(s) : n);
        bien = *on;
        leave;
      endif;
    endif;
    pvHmac(cual : %addr(k) : %addr(v) : 0 : *null : 0 : %addr(k));
    pvHmac(cual : %addr(k) : %addr(v) : -1 : *null : 0 : %addr(v));
  endfor;
  olvida(%addr(x) : 96);
  olvida(%addr(k) : 64);
  olvida(%addr(v) : 64);
  olvida(%addr(u) : 48);
  olvida(%addr(w) : 48);
  olvida(%addr(a) : 144);
  if not bien;
    return *off;
  endif;
  gnEscribe(p1 : l : %addr(r) : n);
  gnEscribe(p2 : l : %addr(s) : n);
  if not cvPunto(c : %addr(a) : %addr(pvPunto) : 2 * l + 1);
    return *off;
  endif;
  return ecdsaMira(c : %addr(a) : pH : %int(l) : p1 : l : p2 : l);
end-proc;
