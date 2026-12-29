**FREE
// fiuufirma: enteros grandes. Un numero son n cifras de 32 bits (uns(10)), la de menos peso delante; cuantas son lo sabe quien
// llama. Salvo donde se dice, el camino y las direcciones no dependen de lo que valen: sirve para claves privadas.
//
// Un modulo se prepara una vez con gnModulo: cuantas cifras, el inverso de Montgomery, el modulo, R al cuadrado y R. Los
// numeros "de Montgomery" son x * R mod m, con R = 2 elevado a 32n.

dcl-c GN_TOPE  512;           // cifras como mucho: 16384 bits
dcl-c GN_BYTES 6160;          // lo que ocupa un modulo preparado: 2 + 3 * GN_TOPE cifras, y sobra
dcl-c GN_32    4294967295;

// Borra de la memoria. Con qsort de cero elementos por medio, el compilador no puede saber que ya no se lee, y no se lo salta
dcl-pr gnOrdena extproc('qsort');
  p     pointer value;
  n     int(20) value;
  tam   int(20) value;
  como  pointer value;
end-pr;
dcl-proc gnNada;
  dcl-pi *n int(10);
    a pointer value;
    b pointer value;
  end-pi;
  return 0;
end-proc;
dcl-proc olvida aparte;
  dcl-pi *n;
    p pointer value;
    n int(20) value;
  end-pi;
  if p <> *null and n > 0;
    llena(p : 0 : n);
    gnOrdena(p : 0 : 1 : %paddr(gnNada));
  endif;
end-proc;

// nB bytes, el de mas peso delante, a n cifras. *off si no cabe
dcl-proc gnLee;
  dcl-pi *n ind;
    pR pointer value;
    n  int(10) value;
    pB pointer value;
    nB int(20) value;
  end-pi;
  dcl-s r uns(10) dim(1) based(pR);
  dcl-s b uns(3) dim(1) based(pB);
  dcl-s i int(20);
  dcl-s j int(20);
  dcl-s x uns(10);
  dcl-s sobra uns(10) inz(0);
  for i = 1 to n;
    r(i) = 0;
  endfor;
  for i = 0 to nB - 1;
    x = b(nB - i);
    j = %shr(i : 2);
    if j < n;
      r(j + 1) = %bitor(r(j + 1) : %shl(x : 8 * %bitand(i : 3)));
    else;
      sobra = %bitor(sobra : x);
    endif;
  endfor;
  return sobra = 0;
end-proc;

// Y al reves: los nB bytes de menos peso
dcl-proc gnEscribe;
  dcl-pi *n;
    pB pointer value;
    nB int(20) value;
    pR pointer value;
    n  int(10) value;
  end-pi;
  dcl-s r uns(10) dim(1) based(pR);
  dcl-s b uns(3) dim(1) based(pB);
  dcl-s i int(20);
  dcl-s j int(20);
  for i = 0 to nB - 1;
    j = %shr(i : 2);
    b(nB - i) = 0;
    if j < n;
      b(nB - i) = %bitand(%shr(r(j + 1) : 8 * %bitand(i : 3)) : 255);
    endif;
  endfor;
end-proc;

dcl-proc gnHexa;               // de un texto en hexadecimal, para las constantes de las curvas
  dcl-pi *n;
    pR    pointer value;
    n     int(10) value;
    texto pointer value options(*string);
  end-pi;
  dcl-s r uns(10) dim(1) based(pR);
  dcl-s t uns(3) dim(1) based(texto);
  dcl-s i int(20);
  dcl-s l int(20);
  dcl-s x uns(10);
  l = largoC(texto);
  for i = 1 to n;
    r(i) = 0;
  endfor;
  for i = 0 to %min(l : 8 * n) - 1;
    x = hexa(t(l - i));
    r(%shr(i : 3) + 1) = %bitor(r(%shr(i : 3) + 1) : %shl(x : 4 * %bitand(i : 7)));
  endfor;
end-proc;

// Cuantos bits hace falta para p (0 si es cero). Para numeros publicos
dcl-proc gnBits;
  dcl-pi *n int(10);
    pA pointer value;
    n  int(10) value;
  end-pi;
  dcl-s a uns(10) dim(1) based(pA);
  dcl-s x uns(20);
  dow n > 0;
    if a(n) <> 0;
      x = a(n);
      return n * 32 - (%delante(x) - 32);
    endif;
    n -= 1;
  enddo;
  return 0;
end-proc;

dcl-proc gnCero;                // vale cero?
  dcl-pi *n ind;
    pA pointer value;
    n  int(10) value;
  end-pi;
  dcl-s a uns(10) dim(1) based(pA);
  dcl-s i int(10);
  dcl-s x uns(10) inz(0);
  for i = 1 to n;
    x = %bitor(x : a(i));
  endfor;
  return x = 0;
end-proc;

dcl-proc gnIgual;
  dcl-pi *n ind;
    pA pointer value;
    pB pointer value;
    n  int(10) value;
  end-pi;
  dcl-s a uns(10) dim(1) based(pA);
  dcl-s b uns(10) dim(1) based(pB);
  dcl-s i int(10);
  dcl-s x uns(10) inz(0);
  for i = 1 to n;
    x = %bitor(x : %bitxor(a(i) : b(i)));
  endfor;
  return x = 0;
end-proc;

dcl-proc gnSuma;                // r = a + b, y lo que se lleva. r puede ser a o b
  dcl-pi *n uns(10);
    pR pointer value;
    pA pointer value;
    pB pointer value;
    n  int(10) value;
  end-pi;
  dcl-s r uns(10) dim(1) based(pR);
  dcl-s a uns(10) dim(1) based(pA);
  dcl-s b uns(10) dim(1) based(pB);
  dcl-s i int(10);
  dcl-s x uns(20) inz(0);
  for i = 1 to n;
    x += a(i);
    x += b(i);
    r(i) = %bitand(x : GN_32);
    x = %shr(x : 32);
  endfor;
  return x;
end-proc;

dcl-proc gnResta;               // r = a - b, y 1 si b es mayor. r puede ser a o b
  dcl-pi *n uns(10);
    pR pointer value;
    pA pointer value;
    pB pointer value;
    n  int(10) value;
  end-pi;
  dcl-s r uns(10) dim(1) based(pR);
  dcl-s a uns(10) dim(1) based(pA);
  dcl-s b uns(10) dim(1) based(pB);
  dcl-s i int(10);
  dcl-s x uns(20);
  dcl-s c uns(20) inz(0);
  for i = 1 to n;
    x = a(i);
    x = x - b(i) - c;
    r(i) = %bitand(x : GN_32);
    c = %shr(x : 63);
  endfor;
  return c;
end-proc;

dcl-proc gnMenor;               // a < b?
  dcl-pi *n ind;
    pA pointer value;
    pB pointer value;
    n  int(10) value;
  end-pi;
  dcl-s a uns(10) dim(1) based(pA);
  dcl-s b uns(10) dim(1) based(pB);
  dcl-s i int(10);
  dcl-s x uns(20);
  dcl-s c uns(20) inz(0);
  for i = 1 to n;
    x = a(i);
    x = x - b(i) - c;
    c = %shr(x : 63);
  endfor;
  return c = 1;
end-proc;

dcl-proc gnElige;               // r = a si cual es 1, o b si es 0
  dcl-pi *n;
    pR   pointer value;
    pA   pointer value;
    pB   pointer value;
    n    int(10) value;
    cual uns(10) value;
  end-pi;
  dcl-s r uns(10) dim(1) based(pR);
  dcl-s a uns(10) dim(1) based(pA);
  dcl-s b uns(10) dim(1) based(pB);
  dcl-s i int(10);
  dcl-s m uns(10);
  m = 0;
  m = m - cual;
  for i = 1 to n;
    r(i) = %bitor(%bitand(a(i) : m) : %bitand(b(i) : %bitnot(m)));
  endfor;
end-proc;

// ------------------------------------------------------------------ con un modulo preparado
dcl-proc gnM;                   // el modulo
  dcl-pi *n pointer;
    pMo pointer value;
  end-pi;
  return pMo + 8;
end-proc;

dcl-proc gnUno;                 // el 1 de Montgomery
  dcl-pi *n pointer;
    pMo pointer value;
  end-pi;
  dcl-s mo uns(10) dim(1) based(pMo);
  dcl-s n int(20);
  n = mo(1);
  return pMo + 8 + 8 * n;
end-proc;

// Prepara el modulo de n cifras que hay en pN. *off si es par o cero. n no puede pasar de GN_TOPE
dcl-proc gnModulo;
  dcl-pi *n ind;
    pMo pointer value;          // GN_BYTES
    pN  pointer value;
    n   int(10) value;
  end-pi;
  dcl-s mo  uns(10) dim(1) based(pMo);
  dcl-s m   uns(10) dim(1) based(pN);
  dcl-s pR2 pointer;
  dcl-s r2  uns(10) dim(1) based(pR2);
  dcl-s i   int(10);
  dcl-s k   uns(10) inz(1);
  if n < 1 or n > GN_TOPE;
    return *off;
  endif;
  if %bitand(m(1) : 1) = 0;
    return *off;
  endif;
  if n = 1 and m(1) = 1;
    return *off;
  endif;
  for i = 1 to 5;               // Newton: cada vuelta dobla los bits buenos del inverso
    k = k * (2 - m(1) * k);
  endfor;
  mo(1) = n;
  mo(2) = 0;
  mo(2) = mo(2) - k;
  copia(pMo + 8 : pN : 4 * n);
  pR2 = pMo + 8 + 4 * n;
  for i = 1 to n;               // 1, doblado 32n veces, es R; y otras tantas, R al cuadrado
    r2(i) = 0;
  endfor;
  r2(1) = 1;
  for i = 1 to 64 * n;
    gnSumaM(pR2 : pR2 : pR2 : pMo);
    if i = 32 * n;
      copia(pR2 + 4 * n : pR2 : 4 * n);
    endif;
  endfor;
  return *on;
end-proc;

dcl-proc gnSumaM;               // r = a + b mod m
  dcl-pi *n;
    pR  pointer value;
    pA  pointer value;
    pB  pointer value;
    pMo pointer value;
  end-pi;
  dcl-s mo uns(10) dim(1) based(pMo);
  dcl-s t  uns(10) dim(GN_TOPE);
  dcl-s n  int(10);
  dcl-s c  uns(10);
  dcl-s b  uns(10);
  n = mo(1);
  c = gnSuma(pR : pA : pB : n);
  b = gnResta(%addr(t) : pR : pMo + 8 : n);
  gnElige(pR : %addr(t) : pR : n : %bitor(c : %bitxor(b : 1)));
end-proc;

dcl-proc gnRestaM;              // r = a - b mod m
  dcl-pi *n;
    pR  pointer value;
    pA  pointer value;
    pB  pointer value;
    pMo pointer value;
  end-pi;
  dcl-s mo uns(10) dim(1) based(pMo);
  dcl-s t  uns(10) dim(GN_TOPE);
  dcl-s n  int(10);
  dcl-s b  uns(10);
  n = mo(1);
  b = gnResta(pR : pA : pB : n);
  gnSuma(%addr(t) : pR : pMo + 8 : n);
  gnElige(pR : %addr(t) : pR : n : b);
end-proc;

// r = a * b / R mod m (Montgomery). r puede ser a o b. Uno de los dos, al menos, menor que m
dcl-proc gnPor;
  dcl-pi *n;
    pR  pointer value;
    pA  pointer value;
    pB  pointer value;
    pMo pointer value;
  end-pi;
  dcl-s mo uns(10) dim(1) based(pMo);
  dcl-s a  uns(10) dim(1) based(pA);
  dcl-s b  uns(10) dim(1) based(pB);
  dcl-s pM pointer;
  dcl-s m  uns(10) dim(1) based(pM);
  dcl-s t  uns(10) dim(514);
  dcl-s n  int(10);
  dcl-s i  int(10);
  dcl-s j  int(10);
  dcl-s k  uns(10);
  dcl-s bi uns(20);
  dcl-s q  uns(20);
  dcl-s x  uns(20);
  dcl-s c  uns(20);
  n = mo(1);
  k = mo(2);
  pM = pMo + 8;
  for i = 1 to n;
    bi = b(i);
    c = 0;
    for j = 1 to n;
      x = a(j) * bi + t(j) + c;
      t(j) = %bitand(x : GN_32);
      c = %shr(x : 32);
    endfor;
    x = c + t(n + 1);
    t(n + 1) = %bitand(x : GN_32);
    t(n + 2) = %shr(x : 32);
    q = t(1) * k;
    x = q * m(1) + t(1);
    c = %shr(x : 32);
    for j = 2 to n;
      x = q * m(j) + t(j) + c;
      t(j - 1) = %bitand(x : GN_32);
      c = %shr(x : 32);
    endfor;
    x = c + t(n + 1);
    t(n) = %bitand(x : GN_32);
    t(n + 1) = t(n + 2) + %shr(x : 32);
  endfor;
  k = gnResta(pR : %addr(t) : pM : n);
  gnElige(pR : pR : %addr(t) : n : %bitor(t(n + 1) : %bitxor(k : 1)));
end-proc;

dcl-proc gnEntra;               // a la forma de Montgomery
  dcl-pi *n;
    pR  pointer value;
    pA  pointer value;
    pMo pointer value;
  end-pi;
  dcl-s mo uns(10) dim(1) based(pMo);
  dcl-s n int(20);
  n = mo(1);
  gnPor(pR : pA : pMo + 8 + 4 * n : pMo);
end-proc;

dcl-proc gnSale;                // y de vuelta
  dcl-pi *n;
    pR  pointer value;
    pA  pointer value;
    pMo pointer value;
  end-pi;
  dcl-s uno uns(10) dim(GN_TOPE);
  uno(1) = 1;
  gnPor(pR : pA : %addr(uno) : pMo);
end-proc;

// r = a mod m, con a de nA cifras. El modulo, de dos cifras o mas
dcl-proc gnResto;
  dcl-pi *n;
    pR  pointer value;
    pA  pointer value;
    nA  int(10) value;
    pMo pointer value;
  end-pi;
  dcl-s mo uns(10) dim(1) based(pMo);
  dcl-s a  uns(10) dim(1) based(pA);
  dcl-s r  uns(10) dim(GN_TOPE);
  dcl-s b  uns(10) dim(GN_TOPE);
  dcl-s x  uns(10) dim(GN_TOPE);
  dcl-s i  int(10);
  dcl-s n  int(20);
  n = mo(1);
  b(2) = 1;                     // 2 elevado a 32, de Montgomery: multiplicar por el corre una cifra
  gnEntra(%addr(b) : %addr(b) : pMo);
  for i = nA downto 1;
    gnPor(%addr(r) : %addr(r) : %addr(b) : pMo);
    x(1) = a(i);
    gnSumaM(%addr(r) : %addr(r) : %addr(x) : pMo);
  endfor;
  copia(pR : %addr(r) : 4 * n);
  olvida(%addr(r) : 4 * n);
  olvida(%addr(x) : 4);
end-proc;

// r = a elevado a e mod m, con a y r de Montgomery y e de nE cifras. De cuatro en cuatro bits, mirando siempre toda la tabla: solo se
// nota nE
dcl-proc gnEleva;
  dcl-pi *n;
    pR  pointer value;
    pA  pointer value;
    pE  pointer value;
    nE  int(10) value;
    pMo pointer value;
  end-pi;
  dcl-s mo  uns(10) dim(1) based(pMo);
  dcl-s e   uns(10) dim(1) based(pE);
  dcl-s tab uns(10) dim(8192);           // 16 potencias
  dcl-s r   uns(10) dim(GN_TOPE);
  dcl-s x   uns(10) dim(GN_TOPE);
  dcl-s n   int(20);
  dcl-s i   int(10);
  dcl-s j   int(20);
  dcl-s k   int(10);
  dcl-s v   uns(10);
  dcl-s d   uns(10);
  n = mo(1);
  copia(%addr(tab) : gnUno(pMo) : 4 * n);
  copia(%addr(tab) + 4 * n : pA : 4 * n);
  for j = 2 to 15;
    gnPor(%addr(tab) + 4 * n * j : %addr(tab) + 4 * n * (j - 1) : pA : pMo);
  endfor;
  copia(%addr(r) : gnUno(pMo) : 4 * n);
  for i = nE downto 1;
    for k = 28 downto 0 by 4;
      gnPor(%addr(r) : %addr(r) : %addr(r) : pMo);
      gnPor(%addr(r) : %addr(r) : %addr(r) : pMo);
      gnPor(%addr(r) : %addr(r) : %addr(r) : pMo);
      gnPor(%addr(r) : %addr(r) : %addr(r) : pMo);
      v = %bitand(%shr(e(i) : k) : 15);
      for j = 0 to 15;
        d = j;
        d = %bitxor(d : v);
        d = %shr(d - 1 : 31);            // 1 solo si es la suya
        gnElige(%addr(x) : %addr(tab) + 4 * n * j : %addr(x) : %int(n) : d);
      endfor;
      gnPor(%addr(r) : %addr(r) : %addr(x) : pMo);
    endfor;
  endfor;
  copia(pR : %addr(r) : 4 * n);
  olvida(%addr(tab) : 64 * n);
  olvida(%addr(r) : 4 * n);
  olvida(%addr(x) : 4 * n);
end-proc;

// r = 1 / a mod m, con m primo (Fermat); a y r, de Montgomery
dcl-proc gnInverso;
  dcl-pi *n;
    pR  pointer value;
    pA  pointer value;
    pMo pointer value;
  end-pi;
  dcl-s mo  uns(10) dim(1) based(pMo);
  dcl-s e   uns(10) dim(GN_TOPE);
  dcl-s dos uns(10) dim(GN_TOPE);
  dos(1) = 2;
  gnResta(%addr(e) : pMo + 8 : %addr(dos) : %int(mo(1)));
  gnEleva(pR : pA : %addr(e) : %int(mo(1)) : pMo);
end-proc;
