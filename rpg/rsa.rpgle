**FREE
// fiuufirma: RSA (RFC 8017), PKCS#1 v1.5 y PSS.

dcl-c RSA_MAX 2048;            // bytes del modulo, como mucho

// Lo que va delante del resumen en PKCS#1 v1.5: su DigestInfo. Devuelve cuantos bytes son. Sin el NULL de los parametros, si se pide:
// la norma manda ponerlo al firmar, y admitir las dos formas al comprobar
dcl-proc rsaInfo;
  dcl-pi *n int(10);
    cual int(10) value;
    nulo ind value;
    pB   pointer value;        // 20 bytes
  end-pi;
  dcl-s b uns(3) dim(20) based(pB);
  dcl-s i int(10) inz(0);
  dcl-s nO int(10);            // el largo del OID
  dcl-s nN int(10);
  dcl-s h int(10);
  h = rsTam(cual);
  nO = %si(cual = 1 : 5 : 9);
  nN = %si(nulo : 2 : 0);
  b(1) = 48;
  b(2) = 2 + 2 + nO + nN + 2 + h;
  b(3) = 48;
  b(4) = 2 + nO + nN;
  b(5) = 6;
  b(6) = nO;
  if cual = 1;                 // 1.3.14.3.2.26
    b(7) = 43;
    b(8) = 14;
    b(9) = 3;
    b(10) = 2;
    b(11) = 26;
  else;                        // 2.16.840.1.101.3.4.2.x
    b(7) = 96;
    b(8) = 134;
    b(9) = 72;
    b(10) = 1;
    b(11) = 101;
    b(12) = 3;
    b(13) = 4;
    b(14) = 2;
    b(15) = %si(cual = 256 : 1 : %si(cual = 384 : 2 : 3));
  endif;
  i = 6 + nO;
  if nulo;
    b(i + 1) = 5;
    b(i + 2) = 0;
    i += 2;
  endif;
  b(i + 1) = 4;
  b(i + 2) = h;
  return i + 2;
end-proc;

// EMSA-PKCS1-v1_5: k bytes en pEm. *off si no cabe
dcl-proc rsaRellena;
  dcl-pi *n ind;
    cual int(10) value;
    nulo ind value;
    pH   pointer value;
    pEm  pointer value;
    k    int(10) value;
  end-pi;
  dcl-s em uns(3) dim(1) based(pEm);
  dcl-s t  uns(3) dim(20);
  dcl-s nT int(10);
  dcl-s h  int(10);
  h = rsTam(cual);
  nT = rsaInfo(cual : nulo : %addr(t));
  if h = 0 or k < nT + h + 11;
    return *off;
  endif;
  llena(pEm : 255 : k);
  em(1) = 0;
  em(2) = 1;
  em(k - nT - h) = 0;
  copia(pEm + k - nT - h : %addr(t) : nT);
  copia(pEm + k - h : pH : h);
  return *on;
end-proc;

// EMSA-PSS-VERIFY. em son los k bytes del numero; sal es el largo de la sal, o -1 si da igual
dcl-proc pssMira;
  dcl-pi *n ind;
    cual int(10) value;
    mg   int(10) value;        // el resumen de MGF1
    pH   pointer value;
    sal  int(10) value;
    pEm  pointer value;
    k    int(10) value;
    bits int(10) value;        // los del modulo
  end-pi;
  dcl-s em uns(3) dim(1) based(pEm);
  dcl-s e  uns(20) dim(32);
  dcl-s c  uns(3) dim(8);
  dcl-s r  uns(3) dim(64);
  dcl-s h  int(10);
  dcl-s n  int(10);            // emLen
  dcl-s db int(10);
  dcl-s i  int(10);
  h = rsTam(cual);
  if h = 0 or rsTam(mg) = 0;
    return *off;
  endif;
  bits -= 1;
  n = %div(bits + 7 : 8);
  if n < k;                    // con 8m + 1 bits, el primer byte sobra y ha de ser cero
    if em(1) <> 0;
      return *off;
    endif;
    pEm += k - n;
  endif;
  if n < h + %max(sal : 0) + 2;
    return *off;
  endif;
  if em(n) <> 188 or %shr(em(1) : 8 - (8 * n - bits)) <> 0;
    return *off;
  endif;
  db = n - h - 1;
  mgf1(mg : pEm + db : h : pEm : db);
  em(1) = %bitand(em(1) : %shr(255 : 8 * n - bits));
  i = 1;
  dow i < db and em(i) = 0;
    i += 1;
  enddo;
  if em(i) <> 1;
    return *off;
  endif;
  if sal >= 0 and db - i <> sal;
    return *off;
  endif;
  rsEmpieza(%addr(e) : cual);
  rsMas(%addr(e) : %addr(c) : 8);
  rsMas(%addr(e) : pH : h);
  rsMas(%addr(e) : pEm + i : db - i);
  rsAcaba(%addr(e) : %addr(r));
  return iguales(%addr(r) : pEm + db : h) = 0;
end-proc;

// La clave publica (n, e) sirve? Los dos, bytes con el de mas peso delante y sin ceros por delante. Devuelve los bits de n, o 0
dcl-proc rsaBits;
  dcl-pi *n int(10);
    pN pointer value;
    nN int(20) value;
    pE pointer value;
    nE int(20) value;
  end-pi;
  dcl-s n uns(3) dim(1) based(pN);
  dcl-s e uns(3) dim(1) based(pE);
  dcl-s x uns(20);
  if nN < 64 or nN > RSA_MAX or nE < 1 or nE > 8;         // con e mas largo no hay certificados, solo trabajo
    return 0;
  endif;
  if n(1) = 0 or %bitand(n(nN) : 1) = 0 or %bitand(e(nE) : 1) = 0 or nE = 1 and e(1) = 1;
    return 0;
  endif;
  x = n(1);
  return %int(nN * 8 - (%delante(x) - 56));
end-proc;

// Hace la cuenta publica: s elevado a e mod n, en pEm (nN bytes). *off si s no es un numero de los que valen
dcl-proc rsaPublica;
  dcl-pi *n ind;
    pN  pointer value;
    nN  int(20) value;
    pE  pointer value;
    nE  int(20) value;
    pS  pointer value;
    nS  int(20) value;
    pEm pointer value;
  end-pi;
  dcl-s mo uns(10) dim(1540);
  dcl-s a  uns(10) dim(GN_TOPE);
  dcl-s x  uns(10) dim(GN_TOPE);
  dcl-s e  uns(10) dim(2);
  dcl-s n  int(10);
  if rsaBits(pN : nN : pE : nE) = 0 or nS <> nN;
    return *off;
  endif;
  n = %int(%div(nN + 3 : 4));
  gnLee(%addr(a) : n : pN : nN);
  if not gnModulo(%addr(mo) : %addr(a) : n);
    return *off;
  endif;
  gnLee(%addr(x) : n : pS : nS);
  if not gnMenor(%addr(x) : %addr(a) : n);
    return *off;
  endif;
  gnLee(%addr(e) : 2 : pE : nE);
  gnEntra(%addr(x) : %addr(x) : %addr(mo));
  gnEleva(%addr(x) : %addr(x) : %addr(e) : %si(nE > 4 : 2 : 1) : %addr(mo));
  gnSale(%addr(x) : %addr(x) : %addr(mo));
  gnEscribe(pEm : nN : %addr(x) : n);
  return *on;
end-proc;

// Es S la firma v1.5 de ese resumen? Se compara el bloque entero, que es lo que evita las firmas falsificadas con e = 3
dcl-proc rsaMira;
  dcl-pi *n ind;
    cual int(10) value;
    pH   pointer value;
    pN   pointer value;
    nN   int(20) value;
    pE   pointer value;
    nE   int(20) value;
    pS   pointer value;
    nS   int(20) value;
  end-pi;
  dcl-s em uns(3) dim(RSA_MAX);
  dcl-s x  uns(3) dim(RSA_MAX);
  if not rsaPublica(pN : nN : pE : nE : pS : nS : %addr(em));
    return *off;
  endif;
  if rsaRellena(cual : *on : pH : %addr(x) : %int(nN));
    if iguales(%addr(x) : %addr(em) : nN) = 0;
      return *on;
    endif;
  endif;
  if rsaRellena(cual : *off : pH : %addr(x) : %int(nN));
    return iguales(%addr(x) : %addr(em) : nN) = 0;
  endif;
  return *off;
end-proc;

dcl-proc rsaMiraPss;
  dcl-pi *n ind;
    cual int(10) value;
    mg   int(10) value;
    sal  int(10) value;
    pH   pointer value;
    pN   pointer value;
    nN   int(20) value;
    pE   pointer value;
    nE   int(20) value;
    pS   pointer value;
    nS   int(20) value;
  end-pi;
  dcl-s em uns(3) dim(RSA_MAX);
  if not rsaPublica(pN : nN : pE : nE : pS : nS : %addr(em));
    return *off;
  endif;
  return pssMira(cual : mg : pH : sal : %addr(em) : %int(nN) : rsaBits(pN : nN : pE : nE));
end-proc;
