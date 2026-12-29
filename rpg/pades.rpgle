**FREE
// fiuufirma: la firma que se mete en el PDF: un SignedData de CMS (RFC 5652) en DER, con lo que pide PAdES (ETSI EN 319 142-1):
// contentType, messageDigest y signing-certificate-v2 (RFC 5035), y sin signing-time, que ahi no se admite: la hora va en /M.
//
// El DER se escribe de atras adelante, y asi, al poner cada cabecera, ya se sabe lo que mide lo de dentro.

dcl-s pDw pointer;             // lo escrito es [iDw, nDw)
dcl-s nDw int(20);
dcl-s iDw int(20);
dcl-s dwMal ind;               // no ha cabido

dcl-proc dwPon;
  dcl-pi *n;
    p pointer value;
    n int(20) value;
  end-pi;
  if n > iDw;
    dwMal = *on;
    return;
  endif;
  iDw -= n;
  if n > 0;
    copia(pDw + iDw : p : n);
  endif;
end-proc;

dcl-proc dwByte;
  dcl-pi *n;
    c int(10) value;
  end-pi;
  dcl-s b uns(3) dim(1);
  b(1) = c;
  dwPon(%addr(b) : 1);
end-proc;

dcl-proc dwCabeza;             // la cabecera de lo que hay desde iDw hasta fin
  dcl-pi *n;
    tag int(10) value;
    fin int(20) value;
  end-pi;
  dcl-s n int(20);
  dcl-s k int(10) inz(0);
  n = fin - iDw;
  if n < 128;
    dwByte(%int(n));
  else;
    dow n > 0;
      dwByte(%int(%bitand(n : 255)));
      n = %shr(n : 8);
      k += 1;
    enddo;
    dwByte(128 + k);
  endif;
  dwByte(tag);
end-proc;

dcl-proc dwHexa;               // bytes escritos en hexadecimal: los OID, con su cabecera
  dcl-pi *n;
    texto pointer value options(*string);
  end-pi;
  dcl-s t uns(3) dim(1) based(texto);
  dcl-s i int(20);
  for i = %div(largoC(texto) : 2) downto 1;
    dwByte(hexa(t(2 * i - 1)) * 16 + hexa(t(2 * i)));
  endfor;
end-proc;

dcl-proc dwNatural;            // un INTEGER, de n bytes sin signo
  dcl-pi *n;
    p pointer value;
    n int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s fin int(20);
  dow n > 1 and b(1) = 0;
    p += 1;
    n -= 1;
  enddo;
  fin = iDw;
  dwPon(p : n);
  if b(1) > 127;
    dwByte(0);
  endif;
  dwCabeza(DR_ENTERO : fin);
end-proc;

dcl-proc dwResumen;            // el AlgorithmIdentifier del resumen
  dcl-pi *n;
    cual int(10) value;
  end-pi;
  dwHexa(%si(cual = 256 : '300B0609608648016503040201' : '300B0609608648016503040202'));
end-proc;

dcl-proc paMenor;              // va a delante de b, en el orden que DER pide en un SET OF?
  dcl-pi *n ind;
    pA pointer value;
    nA int(20) value;
    pB pointer value;
    nB int(20) value;
  end-pi;
  dcl-s a uns(3) dim(1) based(pA);
  dcl-s b uns(3) dim(1) based(pB);
  dcl-s i int(20);
  for i = 1 to %min(nA : nB);
    if a(i) <> b(i);
      return a(i) < b(i);
    endif;
  endfor;
  return nA < nB;
end-proc;

dcl-proc paResumen;            // el resumen con el que se firma: el que da tantos bits como la clave
  dcl-pi *n int(10);
  end-pi;
  return %si(pvClase = 3 : 384 : 256);
end-proc;

// Los certificados que van dentro: el que firma y los que lo avalan, si vienen en el .p12. Quedan en paLista, en el orden de DER
dcl-s paLista int(10) dim(X5_MAX);
dcl-s paN     int(10);
dcl-s paHasta ind;             // la cadena acaba en uno que se firma a si mismo
dcl-proc paCadena;
  dcl-pi *n;
    quien int(10) value;
  end-pi;
  dcl-s esta ind dim(X5_MAX);
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s k int(10);
  dcl-s cambia ind inz(*on);
  esta(quien) = *on;
  paHasta = *off;
  dow cambia;                            // si hay dos con la misma clave y el mismo nombre, van los dos
    cambia = *off;
    for k = 1 to nX5;
      if not esta(k);
        iter;
      endif;
      if drIgual(x5P(k) : x5EmI(k) : x5EmF(k) : x5P(k) : x5SuI(k) : x5SuF(k));
        paHasta = *on;
        iter;
      endif;
      for j = 1 to nX5;
        if not esta(j) and drIgual(x5P(k) : x5EmI(k) : x5EmF(k) : x5P(j) : x5SuI(j) : x5SuF(j));
          if x5Firmado(k : j) <> FI_MALA;
            esta(j) = *on;
            cambia = *on;
          endif;
        endif;
      endfor;
    endfor;
  enddo;
  paN = 0;
  for k = 1 to nX5;
    if esta(k);
      for i = 1 to paN;                  // repetidos, no
        j = paLista(i);
        if drIgual(x5P(k) : x5Ini(k) : x5Fin(k) : x5P(j) : x5Ini(j) : x5Fin(j));
          esta(k) = *off;
        endif;
      endfor;
    endif;
    if esta(k);
      paN += 1;
      i = paN;
      dow i > 1;
        j = paLista(%max(i - 1 : 1));
        if not paMenor(x5P(k) + x5Ini(k) : x5Fin(k) - x5Ini(k) : x5P(j) + x5Ini(j) : x5Fin(j) - x5Ini(j));
          leave;
        endif;
        paLista(i) = j;
        i -= 1;
      enddo;
      paLista(i) = k;
    endif;
  endfor;
end-proc;

dcl-proc paTope;               // bytes que no pasara de medir la firma
  dcl-pi *n int(20);
    quien int(10) value;
  end-pi;
  dcl-s n int(20) inz(1024);
  dcl-s i int(10);
  for i = 1 to paN;
    n += x5Fin(paLista(i)) - x5Ini(paLista(i));
  endfor;
  return n + x5EmF(quien) - x5EmI(quien) + x5SeF(quien) - x5SeI(quien) + %si(pvClase = 1 : pvNN : 128);
end-proc;

// La firma del resumen pH (paResumen) con la clave puesta y el certificado quien, en [iDw, nDw) de pDw. *off si algo sale mal
dcl-proc paFirma;
  dcl-pi *n ind;
    pH    pointer value;
    quien int(10) value;
  end-pi;
  dcl-s at  uns(3) dim(512);             // los atributos firmados, escritos como SET
  dcl-s h   uns(3) dim(64);
  dcl-s em  uns(3) dim(RSA_MAX);
  dcl-s s   uns(3) dim(RSA_MAX);
  dcl-s nAt int(20);
  dcl-s cual int(10);
  dcl-s l   int(20);
  dcl-s i   int(10);
  dcl-s k   int(10);
  dcl-s f0  int(20);                     // donde acaba cada cosa que esta a medias
  dcl-s f1  int(20);
  dcl-s f2  int(20);
  dcl-s f3  int(20);
  dcl-s bien ind;
  cual = paResumen();
  dwMal = *off;
  iDw = nDw;
  // los tres atributos; en DER van de menor a mayor, y como empiezan por su largo, el del resumen es el ultimo salvo con SHA-256
  rsDe(256 : x5P(quien) + x5Ini(quien) : x5Fin(quien) - x5Ini(quien) : %addr(h));
  f0 = iDw;
  for i = 1 to 2;
    if (i = 1) = (cual = 256);
      f1 = iDw;                          // signing-certificate-v2: el SHA-256 del certificado. El algoritmo no se pone, que es el de fabrica
      dwPon(%addr(h) : 32);
      dwCabeza(DR_OCTETOS : f1);
      dwCabeza(DR_LISTA : f1);
      dwCabeza(DR_LISTA : f1);
      dwCabeza(DR_LISTA : f1);
      dwCabeza(DR_BOLSA : f1);
      dwHexa('060B2A864886F70D010910022F');
      dwCabeza(DR_LISTA : f1);
    else;
      f1 = iDw;
      dwPon(pH : rsTam(cual));
      dwCabeza(DR_OCTETOS : f1);
      dwCabeza(DR_BOLSA : f1);
      dwHexa('06092A864886F70D010904');
      dwCabeza(DR_LISTA : f1);
    endif;
  endfor;
  dwHexa('301806092A864886F70D010903310B06092A864886F70D010701');
  dwCabeza(DR_BOLSA : f0);
  nAt = f0 - iDw;
  if dwMal or nAt > 512;
    return *off;
  endif;
  copia(%addr(at) : pDw + iDw : nAt);
  iDw = nDw;
  // la firma sobre ellos
  rsDe(cual : %addr(at) : nAt : %addr(h));
  if pvClase = 1;
    l = pvNN;
    bien = rsaRellena(cual : *on : %addr(h) : %addr(em) : %int(l));
    if bien;
      bien = rsaPrivada(%addr(em) : %addr(s));
    endif;
  else;
    l = 4 * cvN(pvClase - 1);
    bien = ecdsaPrivada(%addr(h) : %addr(s) : %addr(s) + l);
  endif;
  pvLimpia();
  if not bien;
    return *off;
  endif;
  // y todo lo demas
  f0 = iDw;
  if pvClase = 1;
    dwPon(%addr(s) : l);
  else;
    dwNatural(%addr(s) + l : l);
    dwNatural(%addr(s) : l);
    dwCabeza(DR_LISTA : f0);
  endif;
  dwCabeza(DR_OCTETOS : f0);
  dwHexa(%si(pvClase = 1 : '300D06092A864886F70D0101010500' : %si(cual = 256 : '300A06082A8648CE3D040302' : '300A06082A8648CE3D040303')));
  at(1) = 160;
  dwPon(%addr(at) : nAt);
  dwResumen(cual);
  f3 = iDw;
  dwPon(x5P(quien) + x5SeI(quien) : x5SeF(quien) - x5SeI(quien));
  dwCabeza(DR_ENTERO : f3);
  dwPon(x5P(quien) + x5EmI(quien) : x5EmF(quien) - x5EmI(quien));
  dwCabeza(DR_LISTA : f3);
  dwHexa('020101');
  dwCabeza(DR_LISTA : f0);
  dwCabeza(DR_BOLSA : f0);
  f1 = iDw;
  for i = paN downto 1;
    k = paLista(i);
    dwPon(x5P(k) + x5Ini(k) : x5Fin(k) - x5Ini(k));
  endfor;
  dwCabeza(160 : f1);
  dwHexa('300B06092A864886F70D010701');
  f2 = iDw;
  dwResumen(cual);
  dwCabeza(DR_BOLSA : f2);
  dwHexa('020101');
  dwCabeza(DR_LISTA : f0);
  dwCabeza(160 : f0);
  dwHexa('06092A864886F70D010702');
  dwCabeza(DR_LISTA : f0);
  return not dwMal;
end-proc;
