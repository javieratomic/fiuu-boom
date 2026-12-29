**FREE
// Para firmas.py: prueba a mano la aritmetica de fiuufirma. Lee de la entrada una orden por linea, con sus datos en hexadecimal
// ("-" es una cadena vacia), y escribe una linea por respuesta. No se reparte con el programa.
ctl-opt main(main);

/copy base.rpgle
/copy sistema_$SO.rpgle
/copy flate.rpgle
/copy inflahilos.rpgle
/copy infla.rpgle
/copy pdf.rpgle
/copy filtros.rpgle
/copy brotlidic.rpgle
/copy brotli.rpgle
/copy xref.rpgle
/copy arbol.rpgle
/copy cifra.rpgle
/copy tablas.rpgle
/copy sinpintar.rpgle
/copy grandes.rpgle
/copy resumen.rpgle
/copy rsa.rpgle
/copy curvas.rpgle
/copy der.rpgle
/copy pbe.rpgle
/copy privada.rpgle
/copy json.rpgle

dcl-pr leeCaracter int(10) extproc('getchar');
end-pr;

dcl-c PR_TOPE 8388608;
dcl-s prLinea pointer;
dcl-s prD pointer dim(12);     // los datos, ya en bytes
dcl-s prN int(20) dim(12);

dcl-proc prLee;                // una linea: su orden queda en prD(1), con un cero detras. Devuelve cuantos trozos hay, o -1 al final
  dcl-pi *n int(10);
  end-pi;
  dcl-s b uns(3) dim(1) based(prLinea);
  dcl-s c int(10);
  dcl-s n int(20) inz(0);
  dcl-s i int(20);
  dcl-s j int(20);
  dcl-s k int(10) inz(0);
  dow *on;
    c = leeCaracter();
    if c = 10 or c < 0 or n >= PR_TOPE - 2;
      leave;
    endif;
    if c <> 13;
      n += 1;
      b(n) = c;
    endif;
  enddo;
  if c < 0 and n = 0;
    return -1;
  endif;
  b(n + 1) = 0;
  i = 0;
  dow i < n and k < 12;
    j = i;
    dow j < n and b(j + 1) <> 32;
      j += 1;
    enddo;
    k += 1;
    prD(k) = prLinea + i;
    prN(k) = 0;
    b(j + 1) = 0;
    if k > 1 and b(i + 1) <> 45;
      dow 2 * prN(k) + 1 < j - i;
        prN(k) += 1;
        b(i + prN(k)) = hexa(b(i + 2 * prN(k) - 1)) * 16 + hexa(b(i + 2 * prN(k)));
      enddo;
    endif;
    i = j + 1;
  enddo;
  return k;
end-proc;

dcl-proc prOrden;
  dcl-pi *n ind;
    texto pointer value options(*string);
  end-pi;
  return largoC(prD(1)) = largoC(texto) and iguales(prD(1) : texto : largoC(texto)) = 0;
end-proc;

dcl-proc prCual;               // un numero corto, en dos bytes
  dcl-pi *n int(10);
    k int(10) value;
  end-pi;
  dcl-s p pointer;
  dcl-s b uns(3) dim(2) based(p);
  p = prD(k);
  return b(1) * 256 + b(2);
end-proc;

dcl-proc main;
  dcl-pi *n int(10);
    argc int(10) value;
    argv pointer value;
  end-pi;
  dcl-s r  uns(3) dim(4096);
  dcl-s e  uns(20) dim(64);
  dcl-s x  uns(10) dim(1024);
  dcl-s y  uns(10) dim(1024);
  dcl-s z  uns(10) dim(1024);
  dcl-s mo uns(10) dim(1540);
  dcl-s c  int(10);
  dcl-s n  int(10);
  dcl-s i  int(20);
  dcl-s si ind;
  dcl-s nR int(20);
  dcl-s po int(20) dim(16);
  prLinea = reserva(PR_TOPE);
  piPrepara();
  cvPrepara();
  dow prLee() > 0;
    nR = 0;
    si = *on;
    if prOrden('resumen');               // cual, datos; de una vez, y a trozos
      c = prCual(2);
      rsDe(c : prD(3) : prN(3) : %addr(r));
      rsEmpieza(%addr(e) : c);
      i = 0;
      n = 1;
      dow i < prN(3);
        rsMas(%addr(e) : prD(3) + i : %min(n : prN(3) - i));
        i += n;
        n = %rem(n * 5 + 3 : 211);
      enddo;
      rsAcaba(%addr(e) : %addr(r) + 1024);
      nR = rsTam(c);
      si = iguales(%addr(r) : %addr(r) + 1024 : nR) = 0;
    elseif prOrden('hmac');              // cual, clave, datos
      c = prCual(2);
      hmEmpieza(%addr(e) : c : prD(3) : prN(3));
      rsMas(%addr(e) : prD(4) : prN(4));
      hmAcaba(%addr(e) : %addr(r));
      nR = rsTam(c);
    elseif prOrden('eleva');             // a, e, m
      n = %int(%div(prN(4) + 3 : 4));
      gnLee(%addr(x) : n : prD(4) : prN(4));
      si = gnModulo(%addr(mo) : %addr(x) : n);
      gnLee(%addr(x) : n : prD(2) : prN(2));
      gnLee(%addr(y) : n : prD(3) : prN(3));
      gnEntra(%addr(x) : %addr(x) : %addr(mo));
      gnEleva(%addr(z) : %addr(x) : %addr(y) : n : %addr(mo));
      gnSale(%addr(z) : %addr(z) : %addr(mo));
      nR = prN(4);
      gnEscribe(%addr(r) : nR : %addr(z) : n);
    elseif prOrden('resto');             // a, m
      n = %int(%div(prN(3) + 3 : 4));
      gnLee(%addr(x) : n : prD(3) : prN(3));
      si = gnModulo(%addr(mo) : %addr(x) : n);
      gnLee(%addr(x) : 1024 : prD(2) : prN(2));
      gnResto(%addr(z) : %addr(x) : %int(%div(prN(2) + 3 : 4)) : %addr(mo));
      nR = prN(3);
      gnEscribe(%addr(r) : nR : %addr(z) : n);
    elseif prOrden('inverso');           // a, m primo
      n = %int(%div(prN(3) + 3 : 4));
      gnLee(%addr(x) : n : prD(3) : prN(3));
      si = gnModulo(%addr(mo) : %addr(x) : n);
      gnLee(%addr(x) : n : prD(2) : prN(2));
      gnEntra(%addr(x) : %addr(x) : %addr(mo));
      gnInverso(%addr(z) : %addr(x) : %addr(mo));
      gnSale(%addr(z) : %addr(z) : %addr(mo));
      nR = prN(3);
      gnEscribe(%addr(r) : nR : %addr(z) : n);
    elseif prOrden('veces');             // curva, k, punto o - para el generador: la x
      c = prCual(2);
      gnLee(%addr(x) : cvN(c) : prD(3) : prN(3));
      if prN(4) > 0;
        si = cvPunto(c : %addr(y) : prD(4) : prN(4));
      else;
        copia(%addr(y) : cvBase(c) : 12 * cvN(c));
      endif;
      if si;
        cvVeces(c : %addr(z) : %addr(x) : %addr(y));
        si = cvEquis(c : %addr(x) : %addr(z));
      endif;
      nR = %si(si : 4 * cvN(c) : 0);
      gnEscribe(%addr(r) : nR : %addr(x) : cvN(c));
    elseif prOrden('ecdsa');             // curva, punto, resumen, r, s
      c = prCual(2);
      si = cvPunto(c : %addr(y) : prD(3) : prN(3));
      if si;
        si = ecdsaMira(c : %addr(y) : prD(4) : %int(prN(4)) : prD(5) : prN(5) : prD(6) : prN(6));
      endif;
    elseif prOrden('rsa');               // cual, resumen, n, e, firma
      si = rsaMira(prCual(2) : prD(3) : prD(4) : prN(4) : prD(5) : prN(5) : prD(6) : prN(6));
    elseif prOrden('pss');               // cual, mgf, sal, resumen, n, e, firma
      si = rsaMiraPss(prCual(2) : prCual(3) : prCual(4) : prD(5) : prD(6) : prN(6) : prD(7) : prN(7) : prD(8) : prN(8));
    elseif prOrden('pbkdf2');            // cual, contrasena, sal, vueltas, largo
      nR = prCual(6);
      pbkdf2(prCual(2) : prD(3) : prN(3) : prD(4) : prN(4) : prCual(5) : %addr(r) : %int(nR));
    elseif prOrden('kdf12');             // cual, id, contrasena, sal, vueltas, largo
      nR = prCual(7);
      si = kdf12(prCual(2) : prCual(3) : prD(4) : prN(4) : prD(5) : prN(5) : prCual(6) : %addr(r) : %int(nR));
    elseif prOrden('des3') or prOrden('rc2') or prOrden('aes');    // clave, vector inicial, datos
      if prOrden('des3');
        des3Descifra(prD(2) : %int(prN(2)) : prD(3) : prD(4) : prN(4));
      elseif prOrden('rc2');
        rc2Descifra(prD(2) : %int(prN(2)) : prD(3) : prD(4) : prN(4));
      else;
        aesClave(prD(2) : %int(prN(2)) : *off);
        aesCbc(prD(4) : prN(4) : prD(3) : *off);
      endif;
      nR = prN(4);
      copia(%addr(r) : prD(4) : nR);
    elseif prOrden('firmaec');           // curva, clave, resumen: r y s
      c = prCual(2);
      si = pvEc(c : prD(3) : prN(3));
      nR = 8 * cvN(c);
      if si;
        si = ecdsaPrivada(prD(4) : %addr(r) : %addr(r) + 4 * cvN(c));
      endif;
    elseif prOrden('puntoec');           // curva, clave
      c = prCual(2);
      si = pvEc(c : prD(3) : prN(3));
      nR = 8 * cvN(c) + 1;
      copia(%addr(r) : %addr(pvPunto) : nR);
    elseif prOrden('firmarsa');          // n, e, d, p, q, dp, dq, qinv, bloque
      for n = 1 to 8;
        po(2 * n - 1) = prD(n + 1) - prD(2);
        po(2 * n) = po(2 * n - 1) + prN(n + 1);
      endfor;
      si = pvRsa(prD(2) : %addr(po));
      nR = prN(2);
      if si;
        si = rsaPrivada(prD(10) : %addr(r));
      endif;
      pvLimpia();
    elseif prOrden('fecha');             // una del PDF
      jsFecha(fePdf(prD(2) : prN(2) : si));
      jsPon(' ');
    else;
      si = *off;
    endif;
    jsPon(%si(si : 'si ' : 'no '));
    jsHexa(%addr(r) : 0 : %si(si : nR : 0));
    jsSale();
  enddo;
  return 0;
end-proc;
