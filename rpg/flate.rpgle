**FREE
// Fiuu-Boom: descompresor Flate (RFC 1950 y 1951), con todas las lecturas y escrituras acotadas.
//
// Todo el estado va en un bloque de memoria (pE), asi que puede haber uno por hilo. Dos tablas de
// 1024 entradas por bloque de datos: la de literales y longitudes resuelve de una vez un literal
// o una longitud con su distancia; los codigos que no caben se leen bit a bit.

dcl-c MAXSALIDA 2147483648;   // 2 GB: freno para las bombas de descompresion. Solo si la entrada es muy grande, 4 GB

// Estado: enteros y punteros de 8 bytes
dcl-c FZ_ENT  1;              // entrada
dcl-c FZ_SAL  2;              // salida: la ventana son los FZ_TAM simbolos que ya hay
dcl-c FZ_N    3;              // bytes de entrada
dcl-c FZ_POS  4;              // proximo byte que cargar en el deposito
dcl-c FZ_BITS 5;              // deposito de bits
dcl-c FZ_NB   6;
dcl-c FZ_TAM  7;              // simbolos de salida
dcl-c FZ_TOPE 8;              // parar al pasar de aqui; tiene que haber sitio para FZ_MARGEN mas
dcl-c FZ_EST  9;              // 0 toca una cabecera, 1 en un bloque, 2 en uno sin comprimir, 3 fin, 4 roto
dcl-c FZ_ULT  10;             // es el ultimo bloque
dcl-c FZ_CRUDO 11;            // lo que queda del bloque sin comprimir
dcl-c FZ_VISTO 12;            // bytes de entrada a mano: FZ_N, salvo que se vaya trayendo por trozos (fzTrae):
dcl-c FZ_MEM   13;            // a que memoria,
dcl-c FZ_DESDE 14;            // y que byte del stream hay al principio de ella

dcl-c FZ_MARGEN 640;            // dos copias de 258 en una vuelta del bucle, y lo que se escribe de mas (hasta 32)
dcl-c FZ_LT   10;             // bits de las tablas
dcl-c FZ_NT   1024;
dcl-c FZ_CORTO 3000;          // con menos bytes que estos por delante no compensa juntar longitudes y distancias
dcl-c FZ_TABL 512;            // sitio de cada tabla en el estado, en bytes
dcl-c FZ_TABD 33280;
dcl-c FZ_CL   49664;          // codigos en orden: 16 cuentas y los simbolos
dcl-c FZ_CD   50944;
dcl-c FZ_LON  52224;          // longitudes de los codigos del bloque
dcl-c FZ_BYTES 53760;
dcl-c FZ_MARCA 32768;         // en salidas de 16 bits, simbolo que aun no se sabe

dcl-s fzUno  uns(20) inz(1);
dcl-s fzLong uns(10) dim(29);  // longitud * 16 + bits extra
dcl-s fzDist uns(10) dim(30);  // distancia * 256 + bits extra * 16
dcl-s fzOrden int(10) dim(19);
dcl-s fzHueco uns(5) dim(4096); // lo que ocupan cuatro codigos de longitudes de 3 bits, en 128 partes
dcl-s fzMasca uns(20) dim(7);  // para copiar de menos de ocho mas atras: que bytes se repiten,
dcl-s fzVeces uns(20) dim(7);  // por cuanto se multiplican para llenar los ocho,
dcl-s fzPaso  int(20) dim(7);  // y cuanto se avanza cada vez

dcl-proc fzPrepara;
  dcl-s i int(10);
  dcl-s b int(10);
  dcl-s x int(10);
  if fzOrden(1) <> 0;
    return;
  endif;
  b = 3;
  for i = 1 to 28;
    x = %si(i > 8 : %div(i - 5 : 4) : 0);
    fzLong(i) = b * 16 + x;
    b += %shl(1 : x);
  endfor;
  fzLong(29) = 258 * 16;
  for i = 1 to 256;
    fzLit8(i) = i - 1;
    fzLit16(i) = i - 1;
  endfor;
  b = 1;
  for i = 1 to 30;
    x = %si(i > 4 : %div(i - 3 : 2) : 0);
    fzDist(i) = b * 256 + x * 16;
    b += %shl(1 : x);
  endfor;
  for i = 1 to 7;
    fzMasca(i) = %shl(fzUno : 8 * i) - 1;
    fzVeces(i) = 0;
    for x = 0 to 7 by i;
      fzVeces(i) += %shl(fzUno : 8 * x);
    endfor;
    fzPaso(i) = i * %div(8 : i);
  endfor;
  for i = 0 to 4095;
    x = 0;
    for b = 0 to 9 by 3;
      if %bitand(%shr(i : b) : 7) > 0;
        x += %shr(128 : %bitand(%shr(i : b) : 7));
      endif;
    endfor;
    fzHueco(i + 1) = x;
  endfor;
  fzOrden(2) = 17;
  fzOrden(3) = 18;
  fzOrden(4) = 0;
  for i = 0 to 6;
    fzOrden(5 + 2 * i) = 8 + i;
    fzOrden(6 + 2 * i) = 7 - i;
  endfor;
  fzOrden(19) = 15;
  fzOrden(1) = 16;
end-proc;

dcl-proc fzLee8;             // ocho bytes seguidos (las dos arquitecturas van con el menor delante)
  dcl-pi *n uns(20);
    p pointer value;
  end-pi;
  dcl-s v uns(20);
  copia(%addr(v) : p : 8);
  return v;
end-proc;

// Simbolo * 16 + longitud del codigo con el que empiezan los bits, o -1. Los codigos, de fzOrdena.
dcl-proc fzLento;
  dcl-pi *n int(10);
    pE    pointer value;
    donde int(10) value;     // FZ_CL o FZ_CD
    bits  uns(20) value;
  end-pi;
  dcl-s pC  pointer;
  dcl-s c   int(10) dim(320) based(pC);
  dcl-s l   int(10);
  dcl-s cod int(10) inz(0);
  dcl-s pri int(10) inz(0);
  dcl-s i   int(10) inz(0);
  dcl-s ini int(10) inz(1);
  pC = pE + donde;
  cod = 2 * fzInvierte(%int(%bitand(bits : FZ_NT - 1)) : FZ_LT);
  if cod >= c(320);                          // casi siempre: no cabe en la tabla
    ini = FZ_LT + 1;
    pri = c(320);
    i = c(319);
    bits = %shr(bits : FZ_LT);
  else;
    cod = 0;
  endif;
  for l = ini to 15;
    cod += %bitand(bits : 1);
    bits = %shr(bits : 1);
    if cod - pri < c(l + 1);
      return c(17 + i + cod - pri) * 16 + l;
    endif;
    i += c(l + 1);
    pri = (pri + c(l + 1)) * 2;
    cod *= 2;
  endfor;
  return -1;
end-proc;

// Pone en orden los codigos de pL (n longitudes). Devuelve lo que sobra del espacio de codigos,
// en 32768 partes: 0 si es completo, negativo si no caben.
dcl-proc fzOrdena;
  dcl-pi *n int(10);
    pL pointer value;
    n  int(10) value;
    pC pointer value;
  end-pi;
  dcl-s lon uns(3) dim(1) based(pL);
  dcl-s c   int(10) dim(320) based(pC);
  dcl-s sig int(10) dim(17);
  dcl-s i   int(10);
  dcl-s l   int(10);
  dcl-s sobra int(10) inz(32768);
  for i = 1 to 16;
    c(i) = 0;
  endfor;
  for i = 1 to n;
    c(lon(i) + 1) += 1;
  endfor;
  c(1) = 0;
  sig(1) = 0;
  sig(2) = 0;
  for l = 1 to 15;
    sobra -= c(l + 1) * %shr(32768 : l);
    sig(l + 2) = sig(l + 1) + c(l + 1);
    if l = FZ_LT;                            // para que fzLento empiece por los que no caben en la tabla
      c(319) = sig(l + 2);
      c(320) = %shr(32768 - sobra : 14 - FZ_LT);
    endif;
  endfor;
  for i = 1 to n;
    l = lon(i);
    if l > 0;
      c(17 + sig(l + 1)) = i - 1;
      sig(l + 1) += 1;
    endif;
  endfor;
  return sobra;
end-proc;

dcl-proc fzInvierte;         // los l bits de c, del reves
  dcl-pi *n int(10);
    c int(10) value;
    l int(10) value;
  end-pi;
  dcl-s r int(10);
  r = %bitor(%shr(%bitand(c : 43690) : 1) : %shl(%bitand(c : 21845) : 1));
  r = %bitor(%shr(%bitand(r : 52428) : 2) : %shl(%bitand(r : 13107) : 2));
  r = %bitor(%shr(%bitand(r : 61680) : 4) : %shl(%bitand(r : 3855) : 4));
  r = %bitor(%shr(r : 8) : %shl(%bitand(r : 255) : 8));
  return %shr(r : 16 - l);
end-proc;

// Tablas del bloque, a partir de los codigos ya ordenados. Una entrada de la de literales:
//   0-5 bits que gasta; 6-9 los de los codigos; 10-13 bits extra de la distancia;
//   14-15 tipo (0 lento, 1 literal, 2 longitud y distancia, 3 longitud); 16-31 distancia; 32... longitud o literal
// Al pasar a codigos de un bit mas, la tabla que ya hay se repite, y solo se ponen los nuevos.
dcl-proc fzTablas;
  dcl-pi *n;
    pE pointer value;
  end-pi;
  dcl-s pT   pointer;
  dcl-s tab  uns(20) dim(FZ_NT) based(pT);
  dcl-s pD   pointer;
  dcl-s tabD uns(10) dim(FZ_NT) based(pD);
  dcl-s pC   pointer;
  dcl-s c    int(10) dim(320) based(pC);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s l    int(10);
  dcl-s k    int(10);
  dcl-s s    int(10);
  dcl-s v    int(10);
  dcl-s x    int(10);
  dcl-s m    int(10);
  dcl-s paso int(10);
  dcl-s cod  int(10);
  dcl-s rev  int(10);
  dcl-s d    uns(10);
  dcl-s dl   uns(20);
  dcl-s dx   uns(20);
  dcl-s e    uns(20);
  dcl-s e2   uns(20);
  dcl-s f    uns(20);
  dcl-s est  int(20) dim(64) based(pE);
  dcl-s corto ind;
  corto = est(FZ_VISTO) - est(FZ_POS) < FZ_CORTO;
  pT = pE + FZ_TABL;
  pD = pE + FZ_TABD;
  tab(1) = 0;
  tabD(1) = 0;
  pC = pE + FZ_CD;
  cod = 0;
  k = 17;
  for l = 1 to FZ_LT;
    paso = %shl(1 : l - 1);
    copia(pD + paso * 4 : pD : paso * 4);
    for i = 1 to c(l + 1);
      s = c(k);
      k += 1;
      if s < 30;
        tabD(fzInvierte(cod : l) + 1) = fzDist(s + 1) + l;
      endif;
      cod += 1;
    endfor;
    cod *= 2;
  endfor;
  pC = pE + FZ_CL;
  cod = 0;
  k = 17;
  for l = 1 to FZ_LT;
    paso = %shl(1 : l - 1);
    copia(pT + paso * 8 : pT : paso * 8);
    for i = 1 to c(l + 1);
      e = c(k);
      k += 1;
      // el fin de bloque es lento, y en los de longitud da igual lo que se ponga: se cambia luego
      tab(fzInvierte(cod : l) + 1) = %si(e < 256 : %shl(e : 32) + 16384 + l : 0);
      cod += 1;
    endfor;
    cod *= 2;
  endfor;
  cod = 0;
  k = 17;
  for l = 1 to FZ_LT;
    paso = %shl(1 : l);
    for i = 1 to c(l + 1);
      s = c(k);
      k += 1;
      cod += 1;
      if s > 256 and s < 286;
        rev = fzInvierte(cod - 1 : l);
        x = %bitand(fzLong(s - 256) : 15);
        m = l + x;
        if m <= FZ_LT;
          for v = 0 to %shl(1 : x) - 1;
            e = %shr(fzLong(s - 256) : 4) + v;
            e = %shl(e : 32) + 49152 + m;                 // solo la longitud
            if corto;
              for j = rev + v * paso + 1 to FZ_NT by %shl(1 : m);
                tab(j) = e;
              endfor;
              iter;
            endif;
            e2 = %bitxor(e : 16384) + m * 64;             // y con la distancia, si cabe
            for j = 0 to %shr(FZ_NT : m) - 1;
              d = tabD(j + 1);
              dl = %bitand(d : 15);
              dx = %bitand(%shr(d : 4) : 15);
              f = %shr(d : 8);
              f = e2 + dl * 65 + dx * 1025 + f * 65536;
              tab(rev + v * paso + %shl(j : m) + 1) = %si(dl = 0 or dl > FZ_LT - m : e : f);
            endfor;
          endfor;
        endif;
      endif;
    endfor;
    cod *= 2;
  endfor;
end-proc;

// Lee la cabecera del bloque que toca y prepara sus tablas
dcl-proc fzCabecera;
  dcl-pi *n;
    pE pointer value;
  end-pi;
  dcl-s e    int(20) dim(64) based(pE);
  dcl-s ep   pointer dim(64) based(pE);
  dcl-s pI   pointer;
  dcl-s ent  uns(3) dim(1) based(pI);
  dcl-s pL   pointer;
  dcl-s lon  uns(3) dim(640) based(pL);
  dcl-s lc   uns(3) dim(19);
  dcl-s tc   uns(3) dim(128);
  dcl-s cc   int(10) dim(320);
  dcl-s n    int(20);
  dcl-s pos  int(20);
  dcl-s nb   int(20);
  dcl-s bits uns(20);
  dcl-s b    uns(20);
  dcl-s i    int(10);
  dcl-s j    int(10);
  dcl-s l    int(10);
  dcl-s s    int(10);
  dcl-s k    int(10);
  dcl-s cod  int(10);
  dcl-s nLit int(10);
  dcl-s nDis int(10);
  dcl-s nCod int(10);
  dcl-s rep  int(10);
  dcl-s val  uns(3);
  dcl-s tipo int(10);
  pI = ep(FZ_ENT);
  pL = pE + FZ_LON;
  n = e(FZ_N);
  // el bit en el que empieza, y desde ahi el deposito
  pos = e(FZ_POS) * 8 - e(FZ_NB);
  nb = %bitand(pos : 7);
  pos = %shr(pos : 3);
  bits = 0;
  if pos + 3 <= n;
    bits = ent(pos + 1) + %shl(ent(pos + 2) : 8) + %shl(ent(pos + 3) : 16);
  elseif pos < n;
    bits = ent(pos + 1);
    if pos + 2 <= n;
      bits += %shl(ent(pos + 2) : 8);
    endif;
  endif;
  bits = %shr(bits : nb);
  e(FZ_ULT) = %bitand(bits : 1);
  tipo = %bitand(%shr(bits : 1) : 3);
  if tipo = 0;                               // sin comprimir: en el byte siguiente, la cuenta
    pos += %shr(nb + 10 : 3);
    if pos + 4 > n;
      e(FZ_EST) = 4;
      return;
    endif;
    i = ent(pos + 1) + ent(pos + 2) * 256;
    if i + ent(pos + 3) + ent(pos + 4) * 256 <> 65535 or pos + 4 + i > n;
      e(FZ_EST) = 4;
      return;
    endif;
    e(FZ_CRUDO) = i;
    e(FZ_POS) = pos + 4;
    e(FZ_NB) = 0;
    e(FZ_BITS) = 0;
    e(FZ_EST) = 2;
    return;
  endif;
  if tipo = 3;
    e(FZ_EST) = 4;
    return;
  endif;
  if tipo = 1;
    for i = 1 to 288;
      lon(i) = %si(i > 144 : %si(i > 256 : %si(i > 280 : 8 : 7) : 9) : 8);
    endfor;
    fzOrdena(pL : 288 : pE + FZ_CL);
    for i = 1 to 32;
      lon(i) = 5;
    endfor;
    fzOrdena(pL : 32 : pE + FZ_CD);
    fzTablas(pE);
    pos = pos * 8 + nb + 3;
    e(FZ_POS) = %shr(pos + 7 : 3);
    e(FZ_NB) = e(FZ_POS) * 8 - pos;
    if e(FZ_POS) > n;
      e(FZ_EST) = 4;
      return;
    endif;
    e(FZ_BITS) = 0;
    if e(FZ_NB) > 0;
      e(FZ_BITS) = %shr(ent(e(FZ_POS)) : 8 - e(FZ_NB));
    endif;
    e(FZ_EST) = 1;
    return;
  endif;
  // dinamico: longitudes de los codigos con los que se escriben las longitudes
  bits = 0;
  k = %int(nb);
  nb = 0;
  dow nb <= 48;
    b = 0;
    if pos < n;
      b = ent(pos + 1);
    endif;
    pos += 1;
    bits = %bitor(bits : %shl(b : nb));
    nb += 8;
  enddo;
  bits = %shr(bits : k + 3);
  nb -= k + 3;
  nLit = %bitand(bits : 31) + 257;
  nDis = %bitand(%shr(bits : 5) : 31) + 1;
  nCod = %bitand(%shr(bits : 10) : 15) + 4;
  bits = %shr(bits : 14);
  nb -= 14;
  if nLit > 286;
    e(FZ_EST) = 4;
    return;
  endif;
  for i = 1 to nCod;
    if nb < 3;
      dow nb <= 48;
        b = 0;
        if pos < n;
          b = ent(pos + 1);
        endif;
        pos += 1;
        bits = %bitor(bits : %shl(b : nb));
        nb += 8;
      enddo;
    endif;
    lc(fzOrden(i) + 1) = %bitand(bits : 7);
    bits = %shr(bits : 3);
    nb -= 3;
  endfor;
  if fzOrdena(%addr(lc) : 19 : %addr(cc)) < 0;
    e(FZ_EST) = 4;
    return;
  endif;
  cod = 0;
  k = 17;
  for l = 1 to 7;
    for i = 1 to cc(l + 1);
      for j = fzInvierte(cod : l) + 1 to 128 by %shl(1 : l);
        tc(j) = cc(k) * 8 + l;
      endfor;
      k += 1;
      cod += 1;
    endfor;
    cod *= 2;
  endfor;
  i = 0;
  dow i < nLit + nDis;
    if nb < 14;
      dow nb <= 48;
        b = 0;
        if pos < n;
          b = ent(pos + 1);
        endif;
        pos += 1;
        bits = %bitor(bits : %shl(b : nb));
        nb += 8;
      enddo;
    endif;
    s = tc(%bitand(bits : 127) + 1);
    l = %bitand(s : 7);
    s = %shr(s : 3);
    if l = 0;
      e(FZ_EST) = 4;
      return;
    endif;
    bits = %shr(bits : l);
    nb -= l;
    if s < 16;
      i += 1;
      lon(i) = s;
      iter;
    endif;
    val = 0;
    if s = 16;
      if i = 0;
        e(FZ_EST) = 4;
        return;
      endif;
      val = lon(i);
      l = 2;
      rep = 3 + %bitand(bits : 3);
    elseif s = 17;
      l = 3;
      rep = 3 + %bitand(bits : 7);
    else;
      l = 7;
      rep = 11 + %bitand(bits : 127);
    endif;
    bits = %shr(bits : l);
    nb -= l;
    if i + rep > nLit + nDis;
      e(FZ_EST) = 4;
      return;
    endif;
    for j = 1 to rep;
      lon(i + j) = val;
    endfor;
    i += rep;
  enddo;
  if pos * 8 - nb > n * 8;
    e(FZ_EST) = 4;
    return;
  endif;
  i = fzOrdena(pL : nLit : pE + FZ_CL);
  j = fzOrdena(pL + nLit : nDis : pE + FZ_CD);
  if i < 0 or j < 0 or (e(FZ_EST) = 5 and (i <> 0 or lon(257) = 0 or (j <> 0 and nDis > 1)));
    e(FZ_EST) = 4;
    return;
  endif;
  fzTablas(pE);
  e(FZ_POS) = pos;
  e(FZ_NB) = nb;
  e(FZ_BITS) = %bitand(bits : %shl(fzUno : nb) - 1);
  e(FZ_EST) = 1;
end-proc;

/copy flatebucle.rpgle $T=8 $D=3 $B=1
/copy flatebucle.rpgle $T=16 $D=5 $B=2

// Sigue descomprimiendo: vuelve al acabar un bloque (estado 0 o 3), con la salida llena (pasa de FZ_TOPE) o rota (4)
dcl-proc fzSigue;
  dcl-pi *n;
    pE pointer value;
  end-pi;
  dcl-s e int(20) dim(64) based(pE);
  if e(FZ_EST) = 0;
    fzCabecera(pE);
  endif;
  if e(FZ_EST) = 1;
    fzBloque8(pE);
  elseif e(FZ_EST) = 2;
    fzCrudo8(pE);
  endif;
end-proc;

// Estado nuevo para n bytes de Flate que empiezan en el bit dado (hay que liberarlo), o *null
dcl-proc fzNuevo;
  dcl-pi *n pointer;
    entrada pointer value;
    n       int(20) value;
    bit     int(20) value;
  end-pi;
  dcl-s pE pointer;
  pE = reserva(FZ_BYTES);
  if pE <> *null;
    fzEstrena(pE : entrada : n : bit);
  endif;
  return pE;
end-proc;

dcl-proc fzEstrena;          // lo mismo, en memoria que ya se tiene
  dcl-pi *n;
    pE      pointer value;
    entrada pointer value;
    n       int(20) value;
    bit     int(20) value;
  end-pi;
  dcl-s e  int(20) dim(64) based(pE);
  dcl-s ep pointer dim(64) based(pE);
  dcl-s i  int(10);
  for i = 1 to 64;
    e(i) = 0;
  endfor;
  ep(FZ_ENT) = entrada;
  e(FZ_N) = n;
  e(FZ_VISTO) = n;
  e(FZ_POS) = %shr(bit + 7 : 3);
  e(FZ_NB) = e(FZ_POS) * 8 - bit;            // la cabecera vuelve a cargar los bits
end-proc;

// Es buena la cabecera zlib?
dcl-proc fzZlib;
  dcl-pi *n ind;
    entrada pointer value;
    n       int(20) value;
  end-pi;
  dcl-s b uns(3) dim(2) based(entrada);
  if n < 2;
    return *off;
  endif;
  return %rem(b(1) * 256 + b(2) : 31) = 0 and %bitand(b(1) : 15) = 8 and %bitand(b(2) : 32) = 0;
end-proc;

dcl-proc fzMaximo;           // cuanto se deja crecer la salida de n bytes
  dcl-pi *n int(20);
    n int(20) value;
  end-pi;
  return %max(MAXSALIDA : %min(n * 32 : 2 * MAXSALIDA));
end-proc;

dcl-s inEspera int(20);       // bytes que se esperan del siguiente descomprime(), o 0

// En un contenido, millones de blancos seguidos valen lo que uno, y no hace falta guardarlos. *on: lo que da el siguiente
// descomprime(), y solo ese, es un contenido, y se quitan. Solo de los que no tienen delante un ID, que serian los datos de una imagen
// en linea, ni un parentesis sin cerrar, que serian letras.
dcl-s inBlancos ind;
dcl-c FZ_RACHA  1048576;     // los blancos seguidos que ya no se guardan
dcl-c FZ_APRIETA 2097152;    // con cuanta salida se mira

// Quita los blancos que sobran de los n bytes de p, menos de los ultimos 32 KB. Devuelve cuantos quedan
dcl-proc fzAprieta;
  dcl-pi *n int(20);
    p pointer value;
    n int(20) value;
  end-pi;
  dcl-s b    uns(3) dim(1) based(p);
  dcl-s fin  int(20);
  dcl-s de   int(20) inz(0);   // hasta donde se ha pasado,
  dcl-s o    int(20) inz(0);   // y donde ha quedado
  dcl-s a    int(20);
  dcl-s z    int(20);
  dcl-s k    int(20);
  dcl-s i    int(20);
  dcl-s c    uns(3);
  dcl-s par  int(20) inz(0);   // parentesis abiertos
  fin = n - FZ_VENTANA;
  k = %div(FZ_RACHA : 2);
  dow k < fin;                 // en una racha de esas cae siempre uno de estos sitios
    c = b(k + 1);
    if esBlanco(c);
      z = saltaIguales(p : k : fin);
      dow z < fin and b(%min(z : fin) + 1) = c;
        z += 1;
      enddo;
      if z - k >= %div(FZ_RACHA : 2);
        a = k;
        dow a > de and b(a) = c;
          a -= 1;
        enddo;
        for i = de + 1 to a;
          if b(i) = 68 and b(%max(i - 1 : 1)) = 73;         // un ID: de aqui en adelante no se toca nada
            leave;
          endif;
          if (b(i) = 40 or b(i) = 41) and b(%max(i - 1 : 1)) <> 92;
            par += %si(b(i) = 40 : 1 : -1);
          endif;
        endfor;
        if i <= a or par > 0;
          leave;
        endif;
        a += 16;                                    // de cada racha se dejan unos pocos
        o = fzBaja(p : o : de : a - de);
        de = z;
      endif;
      k = %max(k : z);
    endif;
    k = %div(k : %div(FZ_RACHA : 2)) * %div(FZ_RACHA : 2) + %div(FZ_RACHA : 2);
  enddo;
  return fzBaja(p : o : de : n - de);
end-proc;

dcl-proc fzBaja;             // lleva n bytes de p + de a p + o, que esta antes o es lo mismo. Devuelve donde acaban
  dcl-pi *n int(20);
    p  pointer value;
    o  int(20) value;
    de int(20) value;
    n  int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s i int(20);
  if o < de;
    for i = 1 to n;
      b(o + i) = b(de + i);
    endfor;
  endif;
  return o + n;
end-proc;

// Descomprime n bytes. Devuelve la salida (hay que liberarla) y su tamano, o *null.
dcl-proc descomprime;
  dcl-pi *n pointer;
    entrada pointer value;
    n       int(20) value;
    tam     int(20);
  end-pi;
  dcl-s pE  pointer;
  dcl-s e   int(20) dim(64) based(pE);
  dcl-s ep  pointer dim(64) based(pE);
  dcl-s cap int(20);
  dcl-s tope int(20);
  dcl-s p   pointer;
  dcl-s aprieta ind;
  aprieta = inBlancos;
  inBlancos = *off;
  fzPrepara();
  tam = 0;
  if not fzZlib(entrada : n);
    return *null;
  endif;
  p = descomprimeHilos(entrada : n : tam : 0);
  if p <> *null;
    return p;                                // si no, en serie, que ademas aprovecha lo que haya antes de un error
  endif;
  tope = fzMaximo(n);
  pE = tomaBloque();                         // memoria ya estrenada: muchos streams son de unos pocos bytes
  if pE <> *null;
    fzEstrena(pE : entrada : n : 16);
  endif;
  cap = %max(%max(%min(n * 32 : 65536) : %min(n * 8 : 268435456)) : %min(inEspera : 1073741824)) + 2 * FZ_MARGEN;
  if aprieta;                                // que quepa en la cache, si casi todo se va a quitar
    cap = %min(cap : FZ_APRIETA + 2 * FZ_MARGEN);
  endif;
  p = reserva(cap);
  if pE = *null or p = *null;
    dejaBloque(pE);
    libera(p);
    return *null;
  endif;
  ep(FZ_SAL) = p;
  e(FZ_TOPE) = cap - FZ_MARGEN;
  dow e(FZ_EST) < 3;
    fzSigue(pE);
    if e(FZ_EST) < 3 and e(FZ_TAM) > e(FZ_TOPE);
      if aprieta and e(FZ_TAM) >= FZ_APRIETA;
        tam = e(FZ_TAM);
        e(FZ_TAM) = fzAprieta(ep(FZ_SAL) : tam);
        fGasto += tam - e(FZ_TAM);
        if e(FZ_TAM) <= %div(cap : 2);
          iter;
        endif;
      endif;
      if cap >= tope;
        falla('datos comprimidos demasiado grandes');
        leave;
      endif;
      // casi todo lo que no cupo es muy repetitivo: se crece de golpe, para copiar menos veces (lo que no se usa no se estrena)
      cap = %min(%max(cap * 2 : %min(cap * 16 : 67108864)) : tope);
      p = amplia(ep(FZ_SAL) : cap);
      if p = *null;
        falla('no hay memoria para descomprimir');
        leave;
      endif;
      ep(FZ_SAL) = p;
      e(FZ_TOPE) = cap - FZ_MARGEN;
    endif;
  enddo;
  p = ep(FZ_SAL);
  if aprieta and e(FZ_TAM) >= FZ_APRIETA;
    e(FZ_TAM) = fzAprieta(p : e(FZ_TAM));
  endif;
  tam = e(FZ_TAM);                           // de unos datos rotos vale lo que se pudo leer
  if e(FZ_EST) < 3 or (e(FZ_EST) = 4 and tam = 0);   // ni cortado ni vacio
    libera(p);
    p = *null;
  endif;
  dejaBloque(pE);
  return p;
end-proc;
