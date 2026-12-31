**FREE
// Fiuu-Boom: el barrido de un JPEG secuencial, entre varios hilos. Los codigos de Huffman van uno detras de otro y no se
// sabe donde empieza cada bloque sin leer los de antes. Pero quien empieza a leer por un sitio cualquiera acaba cayendo, a
// los pocos bloques, en los comienzos de verdad. Asi que:
//   1. los datos se parten en trozos; el primero se dibuja, y los demas se recorren apuntando donde empieza cada MCU;
//   2. desde donde acaba cada trozo se sigue leyendo hasta dar con un comienzo apuntado en el siguiente: desde ahi, lo
//      apuntado vale, y ya se sabe cuantas MCU hay delante y cuanto suman sus DC;
//      Si no se da con ninguno, el trozo se lee entero asi, y el siguiente se vuelve a mirar desde el final de verdad;
//   3. se dibuja cada trozo en su sitio.
// Con marcas de reinicio no hace falta: cada intervalo empieza donde dice la suya. Cada bloque pasa a muestras segun se
// lee, sin guardar los coeficientes. Si algo no cuadra (datos rotos o cortados), *off, y se hace como siempre.

dcl-c JP_TROZO 6000;         // bytes comprimidos por trozo, por lo menos
dcl-c JP_NUM   24;           // numeros por trozo:
dcl-c JP_INI   1;            // donde empieza y donde acaba, en bytes
dcl-c JP_FIN   2;
dcl-c JP_LISTA 3;            // sus MCU apuntadas: cuantas, y donde esta la primera, en JP_APU numeros cada una
dcl-c JP_N     4;
dcl-c JP_CASA  5;            // la primera que vale (-1, ninguna), y cuantas hay antes, desde el final del trozo anterior
dcl-c JP_ANTES 6;
dcl-c JP_BIT   7;            // desde donde se dibuja, que MCU es y cuantas son
dcl-c JP_MCU   8;
dcl-c JP_CUAN  9;
dcl-c JP_DC    10;           // 10-13: lo que suman las DC de JP_ANTES; luego, las que hay al empezar
dcl-c JP_SUMA  14;           // 14-17: las que hay al acabar el primer trozo
dcl-c JP_ACABA 18;           // el bit en el que acaba lo leido
dcl-c JP_APU   5;            // bit en el que empieza y lo que suman las DC de cada componente
dcl-c JP_TOPE  16777216;     // lo que se guarda para la siguiente, como mucho
dcl-c JP_BLOQUE 256;         // lo mas que ocupa un bloque: 64 codigos de 16 bits, con otros 16 cada uno
dcl-c JP_LISTAS 4294967296;  // y lo mas que se aparta para apuntar MCU, entre todos los trozos

dcl-s jpD     pointer;       // los datos sin los ceros de relleno ni las marcas
dcl-s jpCap   int(20);
dcl-s jpN     int(20);
dcl-s jpS     pointer;       // los trozos
dcl-s jpApu   pointer;       // y lo que apuntan
dcl-s jpNs    int(20);
dcl-s jpFase  int(10);       // 0: por marcas de reinicio
dcl-s jpNc    int(10);
dcl-s jpC     int(10) dim(4);           // componente de cada uno del barrido, y sus bloques en una MCU
dcl-s jpMh    int(10) dim(4);
dcl-s jpMv    int(10) dim(4);
dcl-s jpMx    int(20);
dcl-s jpTot   int(20);
dcl-s jpCada  int(20);
dcl-s jpMal   ind;
dcl-s jHecho  ind;           // los planos ya estan: no hay coeficientes
dcl-s jSerie  ind;           // este JPEG, como siempre
dcl-s jPlaG   pointer dim(4);           // sitio de los planos, y sus bytes
dcl-s jPlaT   int(20) dim(4);

// Lo que lleva cada lectura: 1 siguiente byte, 2 bits en el deposito, 3 el deposito, 4 algo va mal, 5-8 ultima DC, 9 final

dcl-proc jpLlena inline;     // con 32 bits o menos en el deposito, que haya mas de 32; al acabarse los datos, ceros
  dcl-pi *n;
    dep uns(20);
    nb  int(10);
    pos int(20);
    fin int(20) value;
  end-pi;
  dcl-s p pointer;
  dcl-s d uns(3) dim(4) based(p);
  dcl-s v uns(20);
  p = jpD + pos;
  if pos + 4 <= fin;
    v = d(1);
    v = %shl(v : 8) + d(2);
    v = %shl(v : 8) + d(3);
    v = %shl(v : 8) + d(4);
    dep = %shl(dep : 32) + v;
    pos += 4;
    nb += 32;
    return;
  endif;
  dow nb <= 48;
    dep = %shl(dep : 8);
    if pos < fin;
      dep = dep + d(1);
    endif;
    p += 1;
    pos += 1;
    nb += 8;
  enddo;
end-proc;

// Un bloque del componente c del barrido, con las cuentas de jBloque y jBloqueAc.
// *on si se escribio algun AC. Una carrera de 16 ceros avanza k, pero no escribe ninguno.
// Si se va a dibujar, los AC de pB deben estar a cero al entrar. La DC se escribe siempre.
dcl-proc jpBloque;
  dcl-pi *n ind;
    pE pointer value;
    c  int(10) value;
    pB pointer value;
  end-pi;
  dcl-s e   int(20) dim(9) based(pE);
  dcl-s b   int(5) dim(64) based(pB);
  dcl-s pH  pointer;
  dcl-s pR  pointer;
  dcl-s rap int(10) dim(1024) based(pR);
  dcl-s dep uns(20);
  dcl-s nb  int(10);
  dcl-s pos int(20);
  dcl-s fin int(20);
  dcl-s k   int(10) inz(1);
  dcl-s v   int(10);
  dcl-s s   int(10);
  dcl-s t   int(10) inz(0);
  dcl-s ac  ind inz(*off);
  pos = e(1);
  nb = %int(e(2));
  dep = e(3);
  fin = e(9);
  pH = jTab(jTd(jpC(c)));
  if nb < 16;
    jpLlena(dep : nb : pos : fin);
  endif;
  v = jCodigo(pH : %int(%bitand(%shr(dep : nb - 16) : 65535)));
  if v = 0;
    e(4) = 1;
    return *off;
  endif;
  nb -= %shr(v : 8);
  s = %min(%bitand(v : 255) : 15);
  if s > 0;
    if nb < s;
      jpLlena(dep : nb : pos : fin);
    endif;
    nb -= s;
    t = %int(%bitand(%shr(dep : nb) : %shl(1 : s) - 1));
    if t < %shl(1 : s - 1);
      t = t - %shl(1 : s) + 1;
    endif;
  endif;
  e(4 + c) = e(4 + c) + t;
  b(1) = e(4 + c);
  pH = jTab(jTa(jpC(c)) + 4);
  pR = %addr(jRap) + (jTa(jpC(c)) - 1) * 4096;
  dow k < 64;
    if nb < 16;
      jpLlena(dep : nb : pos : fin);
    endif;
    v = rap(%int(%bitand(%shr(dep : nb - 10) : 1023)) + 1);
    if v <> 0;
      nb -= %bitand(v : 255);
      k += %bitand(%shr(v : 8) : 255);
      if k > 63;
        if %bitand(%shr(v : 8) : 255) < 64;
          e(4) = 1;
        endif;
        leave;
      endif;
      b(jZig(k + 1)) = %shr(v : 16);
      ac = *on;
      k += 1;
      iter;
    endif;
    v = jCodigo(pH : %int(%bitand(%shr(dep : nb - 16) : 65535)));
    if v = 0;
      e(4) = 1;
      leave;
    endif;
    nb -= %shr(v : 8);
    s = %bitand(v : 15);
    v = %bitand(v : 255);
    if s = 0;
      if v < 240;                       // fin de bloque
        leave;
      endif;
      k += 16;
      iter;
    endif;
    k += %shr(v : 4);
    if k > 63;
      e(4) = 1;
      leave;
    endif;
    if nb < s;
      jpLlena(dep : nb : pos : fin);
    endif;
    nb -= s;
    t = %int(%bitand(%shr(dep : nb) : %shl(1 : s) - 1));
    if t < %shl(1 : s - 1);
      t = t - %shl(1 : s) + 1;
    endif;
    b(jZig(k + 1)) = t;
    ac = *on;
    k += 1;
  enddo;
  e(1) = pos;
  e(2) = nb;
  e(3) = dep;
  return ac;
end-proc;

dcl-proc jpPon;              // a leer desde ese bit, con las DC a cero
  dcl-pi *n;
    pE  pointer value;
    bit int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s e   int(20) dim(9) based(pE);
  dcl-s dep uns(20) inz(0);
  dcl-s nb  int(10) inz(0);
  dcl-s pos int(20);
  dcl-s i   int(10);
  pos = %shr(bit : 3);
  jpLlena(dep : nb : pos : fin);
  e(1) = pos;
  e(2) = nb - %bitand(bit : 7);
  e(3) = dep;
  for i = 4 to 8;
    e(i) = 0;
  endfor;
  e(9) = fin;
end-proc;

dcl-proc jpMcu;              // la lee sin dibujarla
  dcl-pi *n;
    pE pointer value;
    pB pointer value;
  end-pi;
  dcl-s e int(20) dim(9) based(pE);
  dcl-s i int(10);
  dcl-s k int(10);
  for i = 1 to jpNc;
    for k = 1 to jpMh(i) * jpMv(i);
      jpBloque(pE : i : pB);
      if e(4) <> 0;
        return;
      endif;
    endfor;
  endfor;
end-proc;

// Lee y dibuja las MCU [m, m + n), o hasta la primera que empieza pasado el bit tope. Devuelve cuantas
dcl-proc jpDibuja;
  dcl-pi *n int(20);
    pE   pointer value;
    m    int(20) value;
    n    int(20) value;
    tope int(20) value;
  end-pi;
  dcl-s e  int(20) dim(9) based(pE);
  dcl-s b  int(20) dim(16);             // 64 int(5), a cero al entrar y tras cada bloque con AC
  dcl-s ac ind;
  dcl-s i  int(10);
  dcl-s c  int(10);
  dcl-s h  int(10);
  dcl-s v  int(10);
  dcl-s x  int(20);
  dcl-s y  int(20);
  dcl-s q  int(20);
  dcl-s k  int(10);
  dcl-s paso int(20);
  y = %div(m : jpMx);
  x = m - y * jpMx;
  for q = 0 to n - 1;
    if e(1) * 8 - e(2) >= tope;
      return q;
    endif;
    for i = 1 to jpNc;
      c = jpC(i);
      paso = jBw(c) * 8;
      for v = 0 to jpMv(i) - 1;
        for h = 0 to jpMh(i) - 1;
          ac = jpBloque(pE : i : %addr(b));
          if e(4) <> 0;
            return q;
          endif;
          jBloqueCoseno(%addr(b) : %addr(jQ) + jCua(c) * 256
                        : jPlano(c) + (y * jpMv(i) + v) * 8 * paso + (x * jpMh(i) + h) * 8 : paso : ac);
          if ac;
            for k = 1 to 16;
              b(k) = 0;
            endfor;
          endif;
        endfor;
      endfor;
    endfor;
    x += 1;
    if x = jpMx;
      x = 0;
      y += 1;
    endif;
  endfor;
  return n;
end-proc;

dcl-proc jpTrabaja;          // los trozos [s0, s1), en la fase que toca. Lo llama cada hilo de fiReparte
  dcl-pi *n;
    s0 int(20) value;
    s1 int(20) value;
  end-pi;
  dcl-s s int(20);
  for s = s0 to s1 - 1;
    if jpFase = 0;
      jpIntervalo(s);
    elseif jpFase = 1 and s = 0;
      jpPrimero();
    elseif jpFase = 1;
      jpRecorre(s);
    elseif jpFase = 2;
      jpCasa(s + 1);
    else;
      jpResto(s + 1);
    endif;
    if jpMal;
      return;
    endif;
  endfor;
end-proc;

dcl-proc jpIntervalo;        // entre dos marcas de reinicio
  dcl-pi *n;
    s int(20) value;
  end-pi;
  dcl-s z int(20) dim(1) based(jpS);
  dcl-s e int(20) dim(9);
  dcl-s n int(20);
  n = %min(jpCada : jpTot - s * jpCada);
  jpPon(%addr(e) : z(s * JP_NUM + JP_INI) * 8 : z(s * JP_NUM + JP_FIN));
  if jpDibuja(%addr(e) : s * jpCada : n : 9000000000000000000) < n or e(1) * 8 - e(2) > e(9) * 8;
    jpMal = *on;
  endif;
end-proc;

dcl-proc jpPrimero;
  dcl-s z int(20) dim(1) based(jpS);
  dcl-s e int(20) dim(9);
  dcl-s i int(10);
  dcl-s tope int(20) inz(9000000000000000000);
  if jpNs > 1;
    tope = z(JP_FIN) * 8;
  endif;
  jpPon(%addr(e) : 0 : jpN);
  z(JP_CUAN) = jpDibuja(%addr(e) : 0 : jpTot : tope);
  z(JP_ACABA) = e(1) * 8 - e(2);
  for i = 1 to 4;
    z(JP_SUMA + i - 1) = e(4 + i);
  endfor;
  if e(4) <> 0 or z(JP_ACABA) > jpN * 8;
    jpMal = *on;
  endif;
end-proc;

dcl-proc jpRecorre;          // apunta donde empiezan las MCU desde un sitio cualquiera
  dcl-pi *n;
    s int(20) value;
  end-pi;
  dcl-s pZ  pointer;
  dcl-s z   int(20) dim(JP_NUM) based(pZ);
  dcl-s pL  pointer;
  dcl-s l   int(20) dim(JP_APU) based(pL);
  dcl-s e   int(20) dim(9);
  dcl-s b   int(20) dim(16);
  dcl-s cap int(20);
  dcl-s n   int(20) inz(0);
  dcl-s bit int(20);
  dcl-s tope int(20);
  dcl-s i   int(10);
  pZ = jpS + s * JP_NUM * 8;
  tope = z(JP_FIN) * 8;
  cap = z(JP_N);
  bit = z(JP_INI) * 8;
  jpPon(%addr(e) : bit : jpN);
  dow *on;
    if n >= cap;
      n = 0;                           // MCU de poquisimos bits: no compensa
      leave;
    endif;
    bit = e(1) * 8 - e(2);
    if bit > jpN * 8;                  // la ultima no estaba entera
      leave;
    endif;
    pL = jpApu + (z(JP_LISTA) + n * JP_APU) * 8;
    l(1) = bit;
    for i = 1 to 4;
      l(1 + i) = e(4 + i);
    endfor;
    n += 1;
    if bit >= tope;
      leave;
    endif;
    jpMcu(%addr(e) : %addr(b));
    if e(4) <> 0;
      if s = jpNs - 1 and bit > tope - 64;       // los bits que sobran al final
        leave;
      endif;
      n = 0;                           // no era un comienzo: un poco mas alla
      jpPon(%addr(e) : %max(bit + 1 : e(1) * 8 - e(2)) : jpN);
    endif;
  enddo;
  z(JP_N) = n;
  if n > 0;
    pL = jpApu + (z(JP_LISTA) + (n - 1) * JP_APU) * 8;
    z(JP_ACABA) = l(1);
  endif;
end-proc;

dcl-proc jpCasa;             // sigue desde el final del trozo anterior hasta un comienzo apuntado en el s
  dcl-pi *n;
    s int(20) value;
  end-pi;
  dcl-s pZ  pointer;
  dcl-s z   int(20) dim(JP_NUM) based(pZ);
  dcl-s pA  pointer;
  dcl-s a   int(20) dim(JP_NUM) based(pA);
  dcl-s pL  pointer;
  dcl-s l   int(20) dim(1) based(pL);
  dcl-s e   int(20) dim(9);
  dcl-s b   int(20) dim(16);
  dcl-s bit int(20);
  dcl-s tope int(20);
  dcl-s i   int(20) inz(0);
  dcl-s m   int(20) inz(0);
  dcl-s k   int(10);
  dcl-s antes int(20) dim(4);
  pZ = jpS + s * JP_NUM * 8;
  pA = pZ - JP_NUM * 8;
  bit = a(JP_ACABA);
  z(JP_BIT) = bit;
  if bit = 0;                          // el de antes no dio con nada: ya se mirara
    return;
  endif;
  tope = z(JP_FIN) * 8;
  jpPon(%addr(e) : bit : jpN);
  pL = jpApu + z(JP_LISTA) * 8;
  dow *on;
    bit = e(1) * 8 - e(2);
    if bit > jpN * 8;                  // la ultima no estaba entera
      m -= 1;
      leave;
    endif;
    dow i < z(JP_N) and l(%max(%min(i : z(JP_N) - 1) : 0) * JP_APU + 1) < bit;
      i += 1;
    enddo;
    if i < z(JP_N) and l(%max(%min(i : z(JP_N) - 1) : 0) * JP_APU + 1) = bit;
      z(JP_CASA) = i;
      z(JP_ACABA) = l((z(JP_N) - 1) * JP_APU + 1);
      z(JP_ANTES) = m;
      for k = 1 to 4;
        z(JP_DC + k - 1) = e(4 + k);
      endfor;
      return;
    endif;
    if bit >= tope or m > jpTot;
      leave;
    endif;
    for k = 1 to 4;
      antes(k) = e(4 + k);
    endfor;
    jpMcu(%addr(e) : %addr(b));
    if e(4) <> 0;
      if s = jpNs - 1 and bit > tope - 64;       // los bits que sobran al final
        for k = 1 to 4;
          e(4 + k) = antes(k);
        endfor;
        leave;
      endif;
      z(JP_CASA) = -2;                 // lo de antes no valia, o los datos estan rotos
      return;
    endif;
    m += 1;
  enddo;
  z(JP_CASA) = -1;
  z(JP_ACABA) = bit;
  z(JP_ANTES) = m;
  for k = 1 to 4;
    z(JP_DC + k - 1) = e(4 + k);
  endfor;
end-proc;

dcl-proc jpResto;
  dcl-pi *n;
    s int(20) value;
  end-pi;
  dcl-s pZ pointer;
  dcl-s z  int(20) dim(JP_NUM) based(pZ);
  dcl-s e  int(20) dim(9);
  dcl-s k  int(10);
  pZ = jpS + s * JP_NUM * 8;
  if z(JP_CUAN) <= 0;
    return;
  endif;
  jpPon(%addr(e) : z(JP_BIT) : jpN);
  for k = 1 to 4;
    e(4 + k) = z(JP_DC + k - 1);
  endfor;
  if jpDibuja(%addr(e) : z(JP_MCU) : z(JP_CUAN) : 9000000000000000000) < z(JP_CUAN) or e(1) * 8 - e(2) > jpN * 8;
    jpMal = *on;
  endif;
end-proc;

// Copia los datos desde o sin los ceros que van detras de cada 255. Con marcas de reinicio, apunta cada intervalo, k como
// mucho. Devuelve cuantos hay y deja jPos en lo que los corta.
dcl-proc jpLimpia;
  dcl-pi *n int(20);
    o int(20) value;
    k int(20) value;
  end-pi;
  dcl-s z int(20) dim(1) based(jpS);
  dcl-s s int(20) inz(0);
  dcl-s p pointer;
  dcl-s q int(20);
  dcl-s m int(10);
  jpN = 0;
  z(JP_INI) = 0;
  dow *on;
    p = *null;
    if o < jN;
      p = buscaLetra(jP + o : 255 : jN - o);
    endif;
    q = jN;
    if p <> *null;
      q = p - jP;
    endif;
    if q > o;
      copia(jpD + jpN : jP + o : q - o);
      jpN += q - o;
    endif;
    o = q;
    m = jByte(o + 1);
    if o < jN and m = 0;               // uno de verdad
      copia(jpD + jpN : jP + o : 1);
      jpN += 1;
      o += 2;
      iter;
    endif;
    z(s * JP_NUM + JP_FIN) = jpN;
    s += 1;
    if o >= jN or s >= k or m < 208 or m > 215;
      leave;
    endif;
    o += 2;
    z(s * JP_NUM + JP_INI) = jpN;
  enddo;
  jPos = o;
  return s;
end-proc;

dcl-proc jpPide;             // sitio para los planos. Se quedan para el JPEG siguiente
  dcl-pi *n ind;
    c int(10) value;
  end-pi;
  dcl-s n int(20);
  n = jBw(c) * jBh(c) * 64;
  if jPlaT(c) < n;
    libera(jPlaG(c));
    jPlaG(c) = reserva(n);
    jPlaT(c) = %si(jPlaG(c) = *null : 0 : n);
  endif;
  jPlano(c) = jPlaG(c);
  return jPlano(c) <> *null;
end-proc;

// El barrido de datos en o, con todos los componentes: los nc de pCs. *off si hay que hacerlo como siempre
dcl-proc jpBarrido;
  dcl-pi *n ind;
    o    int(20) value;
    nc   int(10) value;
    pCs  pointer value;
    cada int(20) value;
  end-pi;
  dcl-s cs int(10) dim(4) based(pCs);
  dcl-s z  int(20) dim(1) based(jpS);
  dcl-s i  int(10);
  dcl-s c  int(10);
  dcl-s k  int(20) inz(1);
  dcl-s s  int(20);
  dcl-s m  int(20);
  dcl-s n  int(20);
  dcl-s q  int(20);
  dcl-s pesa int(20);
  dcl-s bloques1 int(10) inz(0);
  dcl-s igual ind inz(*on);
  dcl-s su int(20) dim(4);
  dcl-s pL pointer;
  dcl-s l  int(20) dim(JP_APU) based(pL);
  dcl-s pA pointer;
  dcl-s a  int(20) dim(JP_APU) based(pA);
  if nc <> jNc;
    return *off;
  endif;
  pesa = 0;
  for i = 1 to nc;
    c = cs(i);
    for s = 1 to i - 1;
      if cs(s) = c;
        return *off;
      endif;
    endfor;
    if jTab(jTd(c)) = *null or jTab(jTa(c) + 4) = *null;
      return *off;
    endif;
    if not jpPide(c);
      return *off;
    endif;
    jpC(i) = c;
    jpMh(i) = %si(nc = 1 : 1 : jMh(c));
    jpMv(i) = %si(nc = 1 : 1 : jMv(c));
    bloques1 += jpMh(i) * jpMv(i);
    igual = igual and jTd(c) = jTd(cs(1)) and jTa(c) = jTa(cs(1));
    pesa += jBw(c) * jBh(c) * 128;
  endfor;
  jpNc = nc;
  c = cs(1);
  if nc = 1;                            // un componente: sus bloques de verdad, sin relleno
    jpMx = %div(%div(jW * jMh(c) + jHmax - 1 : jHmax) + 7 : 8);
    jpTot = jpMx * %div(%div(jH * jMv(c) + jVmax - 1 : jVmax) + 7 : 8);
  else;
    jpMx = %div(jBw(1) : jMh(1));
    jpTot = jpMx * %div(jBh(1) : jMv(1));
  endif;
  if jN - o < 1;
    return *off;
  endif;
  jpCada = cada;
  if cada > 0;
    k = %div(jpTot + cada - 1 : cada);
  endif;
  if k > jN - o;                        // ni una marca cabe por intervalo
    return *off;
  endif;
  if jN - o + 64 > jpCap;
    libera(jpD);
    jpCap = jN - o + 64;
    jpD = reserva(jpCap);
    if jpD = *null;
      jpCap = 0;
      return *off;
    endif;
  endif;
  jpS = reservaCeros(%max(k : 64) * JP_NUM : 8);
  if jpS = *null;
    return *off;
  endif;
  cosPrepara();
  jpMal = jpLimpia(o : k) < k;
  if not jpMal and cada > 0;
    jpFase = 0;
    fiReparte(FI_JPG : k : %max(1 : %div(k : 64)) : pesa);
  elseif not jpMal;
    jpN = %min(jpN : jpTot * bloques1 * JP_BLOQUE + 64);       // detras de la ultima MCU puede venir cualquier cosa
    s = %min(%int(%min(numHilos : MAXREPARTO)) * 2 : %div(jpN : JP_TROZO));
    if s < 3 or numHilos < 3 or (igual and bloques1 > 1);      // con las mismas tablas no se sabria de que componente es
      s = 1;
    endif;
    jpNs = s;
    q = %div(jpN : s);
    // una MCU con menos de 4 bits por bloque es casi lisa: si todas son asi, no caben
    m = %min(%div(q * 2 + 64 : bloques1) + 4 : jpTot + 1024);  // ni caben mas que las de la imagen, salvo leyendo a destiempo
    m = %min(m : %div(JP_LISTAS : s * JP_APU * 8));            // si a un trozo no le llega, se lee desde el final del anterior
    for i = 0 to %int(s) - 1;
      z(i * JP_NUM + JP_INI) = i * q;
      z(i * JP_NUM + JP_FIN) = %si(i = s - 1 : jpN : (i + 1) * q);
      z(i * JP_NUM + JP_LISTA) = i * m * JP_APU;
      z(i * JP_NUM + JP_N) = m;
    endfor;
    if s > 1;
      jpApu = reserva(s * m * JP_APU * 8);
      jpMal = jpApu = *null;
    endif;
    jpFase = 1;
    if s = 1;
      jpPrimero();
      jpMal = jpMal or z(JP_CUAN) < jpTot;
    elseif not jpMal;
      fiReparte(FI_JPG : s : 1 : pesa);
      jpFase = 2;
      if not jpMal;
        fiReparte(FI_JPG : s - 1 : 1 : pesa);
      endif;
      if not jpMal;                    // cuantas hay delante de cada trozo, y sus DC
        m = z(JP_CUAN);
        for i = 1 to 4;
          su(i) = z(JP_SUMA + i - 1);
        endfor;
        for k = 1 to s - 1;
          n = k * JP_NUM;
          if z(n + JP_BIT) <> z(n - JP_NUM + JP_ACABA);          // el anterior no acababa donde parecia
            jpCasa(k);
          endif;
          z(n + JP_MCU) = m;
          if z(n + JP_CASA) < 0;
            jpMal = jpMal or z(n + JP_CASA) < -1;
            q = z(n + JP_ANTES);
            z(n + JP_CUAN) = %max(0 : %min(q : jpTot - m));
            m += q;
            for i = 1 to 4;
              c = %int(z(n + JP_DC + i - 1));
              z(n + JP_DC + i - 1) = su(i);
              su(i) = su(i) + c;
            endfor;
            iter;
          endif;
          pL = jpApu + (z(n + JP_LISTA) + z(n + JP_CASA) * JP_APU) * 8;
          pA = jpApu + (z(n + JP_LISTA) + (z(n + JP_N) - 1) * JP_APU) * 8;
          q = z(n + JP_ANTES) + z(n + JP_N) - 1 - z(n + JP_CASA);
          z(n + JP_CUAN) = %max(0 : %min(q : jpTot - m));
          m += q;
          for i = 1 to 4;
            c = %int(z(n + JP_DC + i - 1));
            z(n + JP_DC + i - 1) = su(i);
            su(i) = su(i) + c + a(1 + i) - l(1 + i);
          endfor;
        endfor;
        jpMal = jpMal or m < jpTot;
      endif;
      if not jpMal;
        jpFase = 3;
        fiReparte(FI_JPG : s - 1 : 1 : pesa);
      endif;
    endif;
    libera(jpApu);
    jpApu = *null;
  endif;
  libera(jpS);
  jpS = *null;
  if jpCap > JP_TOPE;
    libera(jpD);
    jpD = *null;
    jpCap = 0;
  endif;
  jHecho = not jpMal;
  return jHecho;
end-proc;

dcl-proc jpAcaba;            // los planos se quedan si no son muy grandes
  dcl-s c int(10);
  dcl-s n int(20) inz(0);
  for c = 1 to 4;
    n += jPlaT(c);
  endfor;
  for c = 1 to 4;
    jPlano(c) = *null;
    if n > 4 * JP_TOPE;
      libera(jPlaG(c));
      jPlaG(c) = *null;
      jPlaT(c) = 0;
    endif;
  endfor;
end-proc;
