**FREE
// Fiuu-Boom: bandas con muchisimas tiras mas finas que un pixel (agujas, pelos), por lineas y en bits.
// Las aristas vienen casi siempre de dos en dos: los dos lados de una tira, uno de subida y otro de bajada, seguidos en
// el camino o con otra en medio (fiEmpareja). Cada pareja cubre, de cada linea de muestreo, lo que cae entre las dos: se
// marca en un mapa de bits. Las aristas sin pareja se cruzan ordenadas, linea a linea.
// Las vueltas de un punto son las de las sueltas mas las tiras que lo tapan, todas del mismo signo; si las
// sueltas no dan nunca el signo contrario, es distinto de cero justo donde hay marca o donde lo son las
// sueltas. Si alguna vez lo dan, o hay demasiadas sueltas, se devuelve *off y lo hace raDensa.
// Con tiras tan finas importa mas saber cuanto cubre cada una de una linea que tener muchas lineas: se marcan FI_SUBL
// de las SUB de cada fila, a FI_PTS puntos por pixel, y lo que se pierde se corrige con el area de cada tira y con las
// SUB lineas de lo suelto.
// Mapa: numeros de 64 puntos, por columnas: los FI_COL de las lineas de la banda, seguidos, y FI_PAL columnas de esas
// por pixel. Una tira que baja casi recta los tiene en unas pocas lineas de cache.

dcl-c FI_SUBL  16;               // lineas que se marcan de cada fila: 4, 8 o 16
dcl-c FI_LOG   9;                // de esto salen las siguientes: 7, 8 o 9
dcl-c FI_PTS   %shl(1 : FI_LOG);        // puntos por pixel en cada linea
dcl-c FI_PAL   %shl(1 : FI_LOG - 6);    // numeros de 64 bits por pixel y linea
dcl-c FI_BITQ  (32 - FI_LOG);           // de la coma fija (2^32 por pixel) a puntos
dcl-c FI_MEDIO %shl(1 : 31 - FI_LOG);   // y medio punto
dcl-c FI_LINPT %shl(1 : 22 - FI_LOG);   // un punto de una de las SUB lineas, en partes de fiResto (2^26 por pixel)
dcl-c FI_LLENO (FI_SUBL * FI_PTS);      // puntos por pixel
dcl-c FI_PESO  (FI_LINPT * %div(16 : FI_SUBL));  // un punto marcado, en partes de fiResto
dcl-c FI_COL   (16 * FI_SUBL);
dcl-c FI_BLOQ  (FI_COL * FI_PAL);
dcl-c FI_ANCHO (FI_BLOQ + 56);   // y, detras de los mapas, siete cuentas de 16 filas de int(10) por columna
dcl-c FI_UNO   65536;            // una celda (1/64 de pixel), en la coma fija de fiResto; en lo demas es PASOX
dcl-c FI_DEPRISA 2e16;           // avance por linea con el que las cuentas de fiTira podrian no caber
dcl-c FI_TUMBA 1073741824;       // avance por linea de una tira casi horizontal: 4 pixeles por cada uno que baja
dcl-c FI_LINEA 4294967296;       // una linea, en la coma fija de fiResto
dcl-c FI_MEDIA 2147483648;       // y media
dcl-c FI_NUNCA 4611686018427387904;
dcl-c FI_TOPE  200000;           // cruces de aristas sueltas en una banda
dcl-c FI_TRABAJO 8589934592;     // aristas y puntos por linea, sumados en todas las filas y pasadas
dcl-c FI_JUNTAS 131072;          // tiras que se guardan para marcarlas por zonas
dcl-c FI_LOGZ  3;                // y pixeles de cada una (si no salen mas de 256)
dcl-c FI_ZONA  %shl(1 : FI_LOGZ);
dcl-c FI_SITIO (FI_TOPE * 4 + 1024 + FI_JUNTAS * 48);
dcl-c FI_TROZO 16384;            // aristas que empareja un hilo de una vez
dcl-c FI_LARGAS 65536;           // sueltas largas que se buscan del reves

dcl-s pFiPar   pointer;          // por arista, en int(3): 0 suelta; 1 o 2, su pareja esta a esa distancia (mas 2, si es igual a otra), y negativo
dcl-s pFiCla   pointer;          // y en uns(10), una clave de sus coordenadas si es la primera de una pareja, o 0
dcl-s pFiTab   pointer;          // para buscar las iguales: 16 tablas de fiHuecos
dcl-s fiHuecos int(20);
dcl-s pFiLar   pointer;          // las sueltas largas, y detras, las de tiras que son una de ellas del reves
dcl-s nFiLar   int(20);
dcl-s nFiRev   int(20);
dcl-s pFiTul   pointer;          // para buscar las sueltas largas: su numero, mas uno, por la clave
dcl-s fiTulM   int(20);
dcl-s fiCriba  uns(20) dim(1024); // un bit por cada clave de la y de arriba
dcl-s fiMas    int(20);          // si el lado izquierdo es de bajada; 9, pareja de una de antes
dcl-s fiMenos  int(20);          // cuantas hay de cada signo
dcl-s fiSigno  int(10);          // el de las que se usan
dcl-s fiPri    int(10) dim(257); // cuantas lineas marcadas hay antes de cada una de las de la banda
dcl-s fiLin    int(10) dim(256); // que linea es cada marcada
dcl-s fiFase   int(10) dim(256); // redondeo horizontal comun a todas las aristas de una misma linea
dcl-s fiCrece  float(4) dim(257); // cuanto crece la union si crece el area, segun lo que hay de una en la otra (1/256)
dcl-s fiVale   int(10) dim(256); // lo que cuenta un punto de una linea en lo que falta por marcar: 1, y si es de las
                                 // marcadas, menos lo que vale su marca

// Si unas tiras repartidas al azar, a l capas, cubren una parte del pixel, por cada area dan (1 - e^-l) / l de union, y
// una mas anade e^-l: de lo primero sale l, y de ahi lo segundo. Asi vale tambien para un pixel a medio llenar por
// muchas, como la orilla de una zona tupida.
dcl-proc fiPrepara;
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s n int(10) inz(0);
  dcl-s p int(10);
  dcl-s l float(8) inz(0.001);
  dcl-s e float(8);
  if fiPri(257) > 0;
    return;                      // ya esta
  endif;
  p = %div(16 : FI_SUBL);
  for i = 0 to 255;
    fiPri(i + 1) = n;
    j = %bitand(i : 15);
    // Desfasar menos de medio punto a cada lado: 16 abscisas distintas y simetricas
    // en vez de perder o ganar la misma fraccion de una tira vertical en todas las lineas.
    fiFase(i + 1) = (2 * %rem(j * 7 + 3 : 16) + 1) * %div(FI_MEDIO : 16);
    fiVale(i + 1) = 1;
    // una de cada p, repartidas igual hacia arriba que hacia abajo
    if %rem(j : p) = %si(j < 8 : %div(p - 1 : 2) : %div(p : 2));
      fiVale(i + 1) = 1 - p;
      fiLin(n + 1) = i;
      n += 1;
    endif;
  endfor;
  fiPri(257) = n;
  fiCrece(257) = 1;
  dow l < 300;                   // con estos pasos no se salta ninguna
    e = cPotencia(2.718281828459045 : -l);
    fiCrece(%int((1 - e) / l * 256) + 1) = e;
    l *= 1.005;
  enddo;
end-proc;

// Marca los puntos [q0, q1) de la linea marcada j
dcl-proc fiMarca;
  dcl-pi *n;
    pB pointer value;
    j  int(20) value;
    q0 int(20) value;
    q1 int(20) value;
  end-pi;
  dcl-s b  uns(20) dim(1) based(pB);
  dcl-s u  uns(20) inz(0);
  dcl-s i  int(20);
  dcl-s i1 int(20);
  dcl-s p  int(20);
  if q0 >= q1;
    return;
  endif;
  u = %bitnot(u);
  j += 1;
  i = %shr(q0 : 6);
  i1 = %shr(q1 - 1 : 6);
  p = i * FI_COL + j;
  if i = i1;
    b(p) = %bitor(b(p) : %shl(%shr(u : 64 - (q1 - q0)) : %bitand(q0 : 63)));
    return;
  endif;
  b(p) = %bitor(b(p) : %shl(u : %bitand(q0 : 63)));
  for i = i + 1 to i1 - 1;
    b(i * FI_COL + j) = u;
  endfor;
  p = i1 * FI_COL + j;
  b(p) = %bitor(b(p) : %shr(u : 63 - %bitand(q1 - 1 : 63)));
end-proc;

// En la fila f, todo lo que hay a la derecha del punto q cuenta w mas. Cada pixel lleva lo que cambia respecto al de
// su izquierda
dcl-proc fiEscalon;
  dcl-pi *n;
    pD pointer value;
    f  int(10) value;
    q  int(20) value;
    w  int(10) value;
  end-pi;
  dcl-s d int(10) dim(1) based(pD);
  dcl-s i int(20);
  dcl-s p int(10);
  i = %shr(q : FI_LOG) * 16 + f + 1;
  p = %int(%bitand(q : FI_PTS - 1));
  d(i) = d(i) + (FI_PTS - p) * w;
  d(i + 16) = d(i + 16) + p * w;
end-proc;

// Ordena n enteros
dcl-proc fiOrdena;
  dcl-pi *n;
    pK pointer value;
    n  int(10) value;
  end-pi;
  dcl-s c int(10) dim(1) based(pK);
  dcl-s h int(10) inz(1);
  dcl-s i int(10);
  dcl-s j int(10);
  dcl-s x int(10);
  dow h < n and n > 24;
    h = h * 3 + 1;
  enddo;
  if n <= 24;
    h = 4;
  endif;
  dow h > 1;
    h = %div(h : 3);
    for i = h + 1 to n;
      x = c(i);
      j = i;
      dow j > h;
        if c(j - h) <= x;
          leave;
        endif;
        c(j) = c(j - h);
        j -= h;
      enddo;
      c(j) = x;
    endfor;
  enddo;
end-proc;

// Las lineas marcadas de [ka, kb) de una tira estrecha que cae toda dentro, una a una
dcl-proc fiFilas;
  dcl-pi *n;
    xi  int(20) value;
    di  int(20) value;
    xd  int(20) value;
    dd  int(20) value;
    ka  int(10) value;
    kb  int(10) value;
    pB  pointer value;
    pR  pointer value;
  end-pi;
  dcl-s b   uns(20) dim(1) based(pB);
  dcl-s r   int(10) dim(1) based(pR);
  dcl-s m   uns(20);
  dcl-s uno uns(20) inz(1);
  dcl-s q0  int(20);
  dcl-s q1  int(20);
  dcl-s i   int(20);
  dcl-s l   int(20);
  dcl-s j   int(10);
  dcl-s jf  int(10);
  dcl-s n   int(10);
  dcl-s s   int(10);
  jf = fiPri(kb + 1) - 1;
  for j = fiPri(ka + 1) to jf;
    l = fiLin(j + 1);
    q0 = %shr(xi + l * di + fiFase(l + 1) : FI_BITQ);
    q1 = %shr(xd + l * dd + fiFase(l + 1) : FI_BITQ);
    n = %int(%max(0 : q1 - q0));           // en la punta, el redondeo puede cruzar los lados
    m = %shl(uno : n) - 1;
    s = %int(%bitand(q0 : 63));
    i = %shr(q0 : 6) * FI_COL + j + 1;
    b(i) = %bitor(b(i) : %shl(m : s));
    if s + n > 64;                         // lo que pasa al siguiente numero
      b(i + FI_COL) = %bitor(b(i + FI_COL) : %shr(m : 64 - s));
    endif;
    i = %shr(q0 + q1 : FI_LOG + 1) * 16 + %shr(l : 4) + 1;
    r(i) = r(i) - n * FI_PESO;
  endfor;
end-proc;

// Una tira entre las lineas [ka, kb) de la banda: xi y xd, sus lados en la linea 0, y lo que avanzan por linea.
// pB: el mapa de la banda; fin: puntos por linea; pR: lo que falta por marcar, y pT, lo mismo por cambios.
dcl-proc fiTira;
  dcl-pi *n;
    xi  int(20) value;
    di  int(20) value;
    xd  int(20) value;
    dd  int(20) value;
    ka  int(10) value;
    kb  int(10) value;
    fin int(20) value;
    pB  pointer value;
    pR  pointer value;
    pT  pointer value;
  end-pi;
  dcl-s todos uns(20) inz(0);
  dcl-s pB1 pointer;
  dcl-s b1  uns(20) dim(1) based(pB1);
  dcl-s pR1 pointer;
  dcl-s r1  int(10) dim(1) based(pR1);
  dcl-s ux  uns(20);
  dcl-s uy  uns(20);
  dcl-s u0  uns(20);
  dcl-s u1  uns(20);
  dcl-s c   uns(20);
  dcl-s pasa uns(20);
  dcl-s avi uns(20) dim(FI_SUBL);
  dcl-s avd uns(20) dim(FI_SUBL);
  dcl-s mar uns(20) dim(FI_SUBL);          // de cada linea marcada: los puntos, en que numero caen,
  dcl-s col uns(20) dim(FI_SUBL);
  dcl-s med uns(20) dim(FI_SUBL);          // en que pixel esta su mitad, y cuantos son
  dcl-s cua uns(20) dim(FI_SUBL);
  dcl-s x   int(20);
  dcl-s y   int(20);
  dcl-s ya  int(20);
  dcl-s q0  int(20);
  dcl-s q1  int(20);
  dcl-s i   int(20);
  dcl-s l   int(20);
  dcl-s j   int(10);
  dcl-s jf  int(10);
  dcl-s f   int(10);
  dcl-s n   int(10);
  dcl-s plana ind;
  ya = xd + ka * dd;
  y = xd + (kb - 1) * dd;
  q1 = %max(ya : y);
  ya = ya - (xi + ka * di);
  y = y - (xi + (kb - 1) * di);
  q0 = %min(xi + ka * di : xi + (kb - 1) * di);
  if q1 <= 0 or q0 >= %shl(fin : FI_BITQ);
    return;                      // toda a un lado
  endif;
  x = %max(ya : y);              // lo mas ancha que es
  // casi horizontal: cada linea la corta a lo largo de muchos pixeles, pero de alto es fina y su area se sabe igual
  l = %min(%abs(di) : %abs(dd));
  plana = kb - ka > 1 and l > FI_TUMBA and x < %shr(l : 2)
          and q0 > -%shl(fin : FI_BITQ) and q1 < %shl(2 * fin : FI_BITQ);    // sin pasear lejos de la pagina
  if plana and (q0 < 0 or q1 >= %shl(fin - 1 : FI_BITQ) or x >= PASOX);
    fiAncha(xi : di : xd : dd : ka : kb : fin : pB : pT : *off);
    fiArea(xi : di : xd : dd : ka : kb : fin : pR);
    return;
  endif;
  // si se sale, o es ancha, o solo tiene una linea y el avance o la anchura son enormes, linea a linea
  if q0 < 0 or q1 >= %shl(fin - 1 : FI_BITQ) or x >= 4 * PASOX
     or kb - ka = 1 and (%abs(dd) >= %shl(fin : FI_BITQ) or %abs(dd - di) >= 2 * PASOX);
    fiAncha(xi : di : xd : dd : ka : kb : fin : pB : pT : *on);
    return;
  endif;
  if x >= PASOX;                 // de una celda a cuatro, en dos mitades: su area se apunta al pixel de su centro
    x = %shr(xi + xd : 1);
    y = %shr(di + dd : 1);
    fiTira(xi : di : x : y : ka : kb : fin : pB : pR : pT);
    fiTira(x : y : xd : dd : ka : kb : fin : pB : pR : pT);
    return;
  endif;
  // los lados no se cruzan (y el redondeo no los puede cruzar) si en las dos puntas estan en orden
  todos = %bitnot(todos);
  if xi + ka * di <= xd + ka * dd and xi + (kb - 1) * di <= xd + (kb - 1) * dd;
    // las filas enteras, sin mirar tablas: se van sumando los avances
    l = %shr(ka + 15 : 4);
    jf = %int(%shr(kb : 4)) - 1;
    x = xi + l * 16 * di;
    y = xd + l * 16 * dd;
    if l <= jf;
      if ka < l * 16;
        fiFilas(xi : di : xd : dd : ka : %int(l * 16) : pB : pR);
      endif;
      if jf * 16 + 16 < kb;
        fiFilas(xi : di : xd : dd : %int(jf * 16 + 16) : kb : pB : pR);
      endif;
      for j = 1 to FI_SUBL;                // lo que avanza cada lado hasta cada linea marcada de una fila
        avi(j) = fiLin(j) * di + fiFase(fiLin(j) + 1);
        avd(j) = fiLin(j) * dd + fiFase(fiLin(j) + 1);
      endfor;
      for f = %int(l) to jf;
        ux = x;                            // no son negativos: sin signo, un desplazamiento sirve para dos cosas
        uy = y;
        pasa = 0;
        c = 0;
        for j = 1 to FI_SUBL junto;
          u0 = %shr(ux + avi(j) : FI_BITQ);
          u1 = %shr(uy + avd(j) : FI_BITQ);
          pasa = %bitor(pasa : %bitxor(u0 : u1));
          mar(j) = %shl(todos : %bitand(u0 : 63)) - %shl(todos : %bitand(u1 : 63));
          col(j) = %shr(u0 : 6);
          med(j) = %shr(u0 + u1 : FI_LOG + 1);
          cua(j) = u1 - u0;
          c += u1 - u0;
        endfor;
        pB1 = pB + f * (FI_SUBL * 8);
        if pasa < 64;
          for j = 1 to FI_SUBL;
            b1(col(j) * FI_COL + j) = %bitor(b1(col(j) * FI_COL + j) : mar(j));
          endfor;
        else;                              // alguna pasa al siguiente numero
          for j = 1 to FI_SUBL;
            u0 = %shr(ux + avi(j) : FI_BITQ);
            u1 = %shr(uy + avd(j) : FI_BITQ);
            i = col(j) * FI_COL + j;
            if %bitxor(u0 : u1) < 64;
              b1(i) = %bitor(b1(i) : mar(j));
            else;
              b1(i) = %bitor(b1(i) : %shl(todos : %bitand(u0 : 63)));
              i += FI_COL;
              b1(i) = %bitor(b1(i) : %bitnot(%shl(todos : %bitand(u1 : 63))));
            endif;
          endfor;
        endif;
        pR1 = pR + f * 4;
        if med(1) = med(FI_SUBL);          // toda la fila, en el mismo pixel
          r1(med(1) * 16 + 1) = r1(med(1) * 16 + 1) - %int(c) * FI_PESO;
        else;
          for j = 1 to FI_SUBL;
            r1(med(j) * 16 + 1) = r1(med(j) * 16 + 1) - %int(cua(j)) * FI_PESO;
          endfor;
        endif;
        x += 16 * di;
        y += 16 * dd;
      endfor;
      fiArea(xi : di : xd : dd : ka : kb : fin : pR);
      return;
    endif;
  endif;
  fiFilas(xi : di : xd : dd : ka : kb : pB : pR);
  fiArea(xi : di : xd : dd : ka : kb : fin : pR);
end-proc;

// Apunta el area de una tira
dcl-proc fiArea;
  dcl-pi *n;
    xi  int(20) value;
    di  int(20) value;
    xd  int(20) value;
    dd  int(20) value;
    ka  int(10) value;
    kb  int(10) value;
    fin int(20) value;
    pR  pointer value;
  end-pi;
  // con menos decimales, exacta en mitad de la banda
  xi = %shr(xi + 128 * di + 512 : 10);
  di = %shr(di + 512 : 10);
  xi -= 128 * di;
  xd = %shr(xd + 128 * dd + 512 : 10);
  dd = %shr(dd + 512 : 10);
  xd -= 128 * dd;
  fiResto(%shr(xi + xd : 1) : %shr(di + dd : 1) : xd - xi : dd - di : ka : kb : fin : pR);
end-proc;

// Una tira de cualquier anchura, linea a linea: marca las que tocan, y en pT apunta lo que cuentan las otras (todas), o
// solo quita lo marcado, si su area va aparte
dcl-proc fiAncha;
  dcl-pi *n;
    xi  int(20) value;
    di  int(20) value;
    xd  int(20) value;
    dd  int(20) value;
    ka  int(10) value;
    kb  int(10) value;
    fin int(20) value;
    pB  pointer value;
    pT  pointer value;
    todas ind value;
  end-pi;
  dcl-s q0 int(20);
  dcl-s q1 int(20);
  dcl-s l  int(10);
  dcl-s v  int(10);
  dcl-s pTa pointer;
  pTa = pT + aEnt64(%shr(fin : FI_LOG) + 2) * 256;    // toda su area
  for l = ka to kb - 1;
    q0 = %shr(xi + l * di + fiFase(l + 1) : FI_BITQ);
    q1 = %shr(xd + l * dd + fiFase(l + 1) : FI_BITQ);
    q0 = %max(q0 : 0);
    q1 = %min(q1 : fin);
    if q0 < q1;
      if fiPri(l + 2) > fiPri(l + 1);
        fiMarca(pB : fiPri(l + 1) : q0 : q1);
      endif;
      v = fiVale(l + 1) - %si(todas : 0 : 1);
      fiEscalon(pT : %shr(l : 4) : q0 : v);
      fiEscalon(pT : %shr(l : 4) : q1 : -v);
      if todas;
        fiEscalon(pTa : %shr(l : 4) : q0 : 1);
        fiEscalon(pTa : %shr(l : 4) : q1 : -1);
      endif;
    endif;
  endfor;
end-proc;

// El area de una tira, en cada pixel (pR: 16 filas por columna; 2^26 por pixel). c y dc: su centro en la linea 0 y lo
// que avanza; w y dw, su anchura.
// Las lineas van en enteros: un M1 solo hace una comparacion de coma flotante por ciclo, y aqui hay varias por trozo.
dcl-proc fiResto;
  dcl-pi *n;
    c   int(20) value;
    dc  int(20) value;
    w   int(20) value;
    dw  int(20) value;
    ka  int(10) value;
    kb  int(10) value;
    fin int(20) value;
    pR  pointer value;
  end-pi;
  dcl-s r   int(10) dim(1) based(pR);
  dcl-s pAr pointer;
  dcl-s ra  int(10) dim(1) based(pAr);
  dcl-s f   int(10);
  dcl-s p   int(10);
  dcl-s s   int(10);
  dcl-s tope int(10);
  dcl-s van int(20);                 // en una tira muy tumbada, la anchura en la linea 0 puede ser enorme
  dcl-s v   int(20);
  dcl-s i   int(20);
  dcl-s salta ind;
  dcl-s t   int(20);
  dcl-s tf  int(20);
  dcl-s tr  int(20);
  dcl-s tb  int(20) inz(FI_NUNCA);
  dcl-s cor int(20) inz(0);
  dcl-s u   float(8);                // t, en lineas
  dcl-s fw  float(8);
  dcl-s fdw float(8);
  pAr = pR + aEnt64(%shr(fin : FI_LOG) + 2) * 256;
  fw = w;
  fdw = dw * 0.5;
  tope = %int(%shr(fin : FI_LOG)) - 1;
  // de trozo en trozo de su centro: hasta que cambia de fila (tr) o de columna (tb)
  t = ka * FI_LINEA - FI_MEDIA;
  tf = kb * FI_LINEA - FI_MEDIA;
  f = %shr(ka : 4);
  tr = (f * 16 + 15) * FI_LINEA + FI_MEDIA;
  p = %int(%shr(c + ka * dc - %shr(dc : 1) : 22));
  s = %si(dc < 0 : -1 : 1);
  if dc <> 0;
    cor = 4194304.0 * 4294967296.0 / %abs(dc);       // no es 0: dc no llega a 2^45
    tb = ((p + %si(dc > 0 : 1 : 0)) * 4194304.0 - c) / dc * 4294967296.0;
  endif;
  u = ka - 0.5;
  van = u * (fw + u * fdw);
  dow t < tf;
    salta = tb <= tr;
    t = %min(%si(salta : tb : tr) : tf);
    u = t;
    u *= 0.00000000023283064365386962890625;
    v = u * (fw + u * fdw);
    if p >= 0 and p <= tope;
      i = p * 16 + f + 1;
      r(i) = r(i) + %int(v - van);
      ra(i) = ra(i) + %shr(%int(v - van) : 6);
    endif;
    van = v;
    p += %si(salta : s : 0);
    tb += %si(salta : cor : 0);
    f += %si(salta : 0 : 1);
    tr += %si(salta : 0 : 16 * FI_LINEA);
  enddo;
end-proc;

// El mapa de una banda no cabe en la cache, y las tiras seguidas del camino van barriendolo de lado a lado una vez y otra:
// se guardan unas cuantas y se marcan por zonas, todas las de una y luego las de la siguiente. pZ: la primera tira de cada
// zona, mas uno, y detras las tiras, de 48 bytes.
dcl-proc fiGuarda;
  dcl-pi *n;
    pZ  pointer value;
    n   int(10) value;
    xi  int(20) value;
    di  int(20) value;
    xd  int(20) value;
    dd  int(20) value;
    ka  int(10) value;
    kb  int(10) value;
    fin int(20) value;
  end-pi;
  dcl-s z  int(10) dim(256) based(pZ);
  dcl-s pX pointer;
  dcl-s x  int(20) dim(4) based(pX);
  dcl-s e  int(10) dim(12) based(pX);
  dcl-s k  int(20);
  pX = pZ + 1024 + aEnt64(n) * 48;
  x(1) = xi;
  x(2) = di;
  x(3) = xd;
  x(4) = dd;
  e(9) = ka;
  e(10) = kb;
  k = %shr(xi + %shr(ka + kb : 1) * di : 32);          // el pixel por donde anda
  k = %div(k : FI_ZONA * (%shr(fin : FI_LOG + 8 + FI_LOGZ) + 1));
  k = %max(0 : %min(255 : k)) + 1;
  e(11) = z(k);
  z(k) = n + 1;
end-proc;

dcl-proc fiMarcan;             // marca las guardadas y vacia las zonas
  dcl-pi *n;
    pZ  pointer value;
    fin int(20) value;
    pB  pointer value;
    pR  pointer value;
    pT  pointer value;
  end-pi;
  dcl-s z  int(10) dim(256) based(pZ);
  dcl-s pX pointer;
  dcl-s x  int(20) dim(4) based(pX);
  dcl-s e  int(10) dim(12) based(pX);
  dcl-s k  int(10);
  dcl-s n  int(10);
  for k = 1 to 256;
    n = z(k);
    z(k) = 0;
    dow n > 0;
      pX = pZ + 1024 + aEnt64(n - 1) * 48;
      n = e(11);
      fiTira(x(1) : x(2) : x(3) : x(4) : e(9) : e(10) : fin : pB : pR : pT);
    enddo;
  endfor;
end-proc;

dcl-proc fiBorra;              // no ha podido ser: el mapa, a cero
  dcl-pi *n ind;
    pB pointer value;
    n  int(20) value;
  end-pi;
  dcl-s b uns(20) dim(1) based(pB);
  dcl-s i int(20);
  for i = 1 to n;
    b(i) = 0;
  endfor;
  return *off;
end-proc;

// Lo que separa los extremos de dos aristas; si son del mismo sentido, muchisimo
dcl-proc fiLejos;
  dcl-pi *n float(8);
    i int(20) value;
    j int(20) value;
  end-pi;
  dcl-s a float(8) dim(1) based(pAri);
  if a(i * 5 + 5) = a(j * 5 + 5);
    return 1e30;
  endif;
  return %abs(a(j * 5 + 1) - a(i * 5 + 1)) + %abs(a(j * 5 + 2) - a(i * 5 + 2))
         + %abs(a(j * 5 + 3) - a(i * 5 + 3)) + %abs(a(j * 5 + 4) - a(i * 5 + 4));
end-proc;

// Un hilo: por que bandas de la tanda pasa cada arista, al menos (de una que no pasa por ninguna, la primera es mayor), y
// cuales van de dos en dos: de distinto sentido, con los extremos juntos para lo largas que son y sin cruzarse
dcl-proc fiEmpareja;
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  dcl-s a   float(8) dim(1) based(pAri);
  dcl-s ban int(5) dim(1) based(pRaBan);
  dcl-s par int(3) dim(1) based(pFiPar);
  dcl-s cl  uns(10) dim(1) based(pFiCla);
  dcl-s b   int(20);
  dcl-s i   int(20);
  dcl-s i1  int(20);
  dcl-s j   int(20);
  dcl-s j2  int(20);
  dcl-s k   int(10);
  dcl-s p   int(10);
  dcl-s f0  float(8);
  dcl-s f1  float(8);
  dcl-s y0  float(8);
  dcl-s y1  float(8);
  dcl-s l   float(8);
  dcl-s c   float(8);
  dcl-s w0  float(8);
  dcl-s w1  float(8);
  dcl-s mas int(20) inz(0);
  dcl-s menos int(20) inz(0);
  f0 = raY0;
  f1 = raY1;
  dow *on;
    b = otraTarea();
    if b < 0;
      leave;
    endif;
    i1 = %min((b + 1) * FI_TROZO : nAri) - 1;
    for i = b * FI_TROZO to i1;
      y0 = a(i * 5 + 2);
      y1 = a(i * 5 + 4);
      if y1 > f0 and y0 < f1;
        ban(i * 2 + 1) = %int((%max(y0 : f0) - f0) / FILASB);
        ban(i * 2 + 2) = %int((%min(y1 : f1) - f0) / FILASB);
      else;
        ban(i * 2 + 1) = 1;
        ban(i * 2 + 2) = 0;
      endif;
    endfor;
    if pFiPar = *null;
      iter;
    endif;
    for i = b * FI_TROZO to i1;
      par(i + 1) = 0;
    endfor;
    if pFiCla <> *null;
      for i = b * FI_TROZO to i1;
        cl(i + 1) = 0;
      endfor;
    endif;
    for i = b * FI_TROZO to i1 - 1;
      if par(i + 1) <> 0;
        iter;
      endif;
      l = (%abs(a(i * 5 + 3) - a(i * 5 + 1)) + a(i * 5 + 4) - a(i * 5 + 2)) * 0.25;
      for k = 1 to %si(i + 2 <= i1 : 2 : 1);
        j = (i + k) * 5;
        j2 = (i + k) * 2;
        c = fiLejos(i : i + k);
        if c < l and c < 8 and par(i + k + 1) = 0;
          // si a esa le va mucho mejor con otra de despues, esta se queda sola
          if i + k + 1 <= i1 and fiLejos(i + k : %min(i + k + 1 : i1)) < c * 0.5
             or i + k + 2 <= i1 and fiLejos(i + k : %min(i + k + 2 : i1)) < c * 0.5;
            leave;
          endif;
          y0 = %max(a(j + 2) : a(i * 5 + 2));
          y1 = %min(a(j + 4) : a(i * 5 + 4));
          c = (a(j + 3) - a(j + 1)) / (a(j + 4) - a(j + 2));
          l = (a(i * 5 + 3) - a(i * 5 + 1)) / (a(i * 5 + 4) - a(i * 5 + 2));
          w0 = a(j + 1) - a(i * 5 + 1) + (y0 - a(j + 2)) * c - (y0 - a(i * 5 + 2)) * l;
          w1 = a(j + 1) - a(i * 5 + 1) + (y1 - a(j + 2)) * c - (y1 - a(i * 5 + 2)) * l;
          p = %int(a(i * 5 + 5));
          if w0 + w1 < 0;
            p = -p;
            w0 = -w0;
            w1 = -w1;
          endif;
          if y0 < y1 and w0 > -0.0000001 and w1 > -0.0000001;
            par(i + 1) = p * k;
            par(i + k + 1) = 9;
            if ban(j2 + 1) <= ban(j2 + 2);       // las bandas de la primera, las de las dos: raFina solo mira esas
              if ban(i * 2 + 1) > ban(i * 2 + 2);
                ban(i * 2 + 1) = ban(j2 + 1);
                ban(i * 2 + 2) = ban(j2 + 2);
              else;
                ban(i * 2 + 1) = %min(ban(i * 2 + 1) : ban(j2 + 1));
                ban(i * 2 + 2) = %max(ban(i * 2 + 2) : ban(j2 + 2));
              endif;
            endif;
            if pFiCla <> *null;
              cl(i + 1) = fiClave(i : i + k);
            endif;
            if p > 0;
              mas += 1;
            else;
              menos += 1;
            endif;
          endif;
          leave;
        endif;
      endfor;
    endfor;
    for i = b * FI_TROZO to i1;
      if par(i + 1) = 0 and nFiLar <= FI_LARGAS;
        if %abs(a(i * 5 + 3) - a(i * 5 + 1)) + a(i * 5 + 4) - a(i * 5 + 2) > 1;
          fiApunta(pFiLar : nFiLar : i);
        endif;
      endif;
    endfor;
  enddo;
  cierreEcha(%addr(reCierre));
  fiMas += mas;
  fiMenos += menos;
  cierreQuita(%addr(reCierre));
  return *null;
end-proc;

// Apunta una arista en una lista de FI_LARGAS; si no cabe, queda n en FI_LARGAS + 1
dcl-proc fiApunta;
  dcl-pi *n;
    pL pointer value;
    n  int(20);
    i  int(20) value;
  end-pi;
  dcl-s l int(10) dim(1) based(pL);
  cierreEcha(%addr(reCierre));
  if n < FI_LARGAS;
    l(n + 1) = %int(i);
  endif;
  n = %min(n + 1 : FI_LARGAS + 1);
  cierreQuita(%addr(reCierre));
end-proc;

// Donde esta en pFiTul la suelta con las mismas coordenadas que la arista i y el sentido s, o el hueco donde iria
dcl-proc fiHueco;
  dcl-pi *n int(20);
    i int(20) value;
    s float(8) value;
  end-pi;
  dcl-s a int(20) dim(1) based(pAri);
  dcl-s f float(8) dim(1) based(pAri);
  dcl-s t int(10) dim(1) based(pFiTul);
  dcl-s z uns(20) inz(0);
  dcl-s c int(10);
  dcl-s p int(20);
  dcl-s j int(20);
  for c = 1 to 4;
    z = %bitxor(z : a(i * 5 + c)) * 11400714819323198485;
    z = %bitxor(z : %shr(z : 32));
  endfor;
  p = %bitand(z : fiTulM);
  dow t(p + 1) <> 0;
    j = t(p + 1) - 1;
    if a(j * 5 + 1) = a(i * 5 + 1) and a(j * 5 + 2) = a(i * 5 + 2) and a(j * 5 + 3) = a(i * 5 + 3)
       and a(j * 5 + 4) = a(i * 5 + 4) and f(j * 5 + 5) = s;
      leave;
    endif;
    p = %bitand(p + 1 : fiTulM);
  enddo;
  return p;
end-proc;

// Un hilo: que lados de las tiras son una suelta larga recorrida al reves
dcl-proc fiReveses;
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  dcl-s a   uns(20) dim(1) based(pAri);
  dcl-s f   float(8) dim(1) based(pAri);
  dcl-s par int(3) dim(1) based(pFiPar);
  dcl-s t   int(10) dim(1) based(pFiTul);
  dcl-s z   uns(20);
  dcl-s uno uns(20) inz(1);
  dcl-s b   int(20);
  dcl-s i   int(20);
  dow *on;
    b = otraTarea();
    if b < 0;
      leave;
    endif;
    for i = b * FI_TROZO to %min((b + 1) * FI_TROZO : nAri) - 1;
      z = %shr(a(i * 5 + 2) * 11400714819323198485 : 48);
      if %bitand(fiCriba(%shr(z : 6) + 1) : %shl(uno : %bitand(z : 63))) <> 0;
        if par(i + 1) <> 0;
          if t(fiHueco(i : -f(i * 5 + 5)) + 1) <> 0;
            fiApunta(pFiLar + FI_LARGAS * 4 : nFiRev : i);
          endif;
        endif;
      endif;
    endfor;
  enddo;
  return *null;
end-proc;

// Un tramo recorrido de ida y de vuelta no encierra nada. Si la vuelta ha quedado de lado de una tira y la ida suelta,
// la tira se marcaria y las sueltas darian el signo contrario, que echa a perder la banda: se quitan las dos, y el otro
// lado de esa tira queda suelto. Por orden, para que no dependa de los hilos.
dcl-proc fiAnula;
  dcl-s a   uns(20) dim(1) based(pAri);
  dcl-s f   float(8) dim(1) based(pAri);
  dcl-s par int(3) dim(1) based(pFiPar);
  dcl-s cl  uns(10) dim(1) based(pFiCla);
  dcl-s l   int(10) dim(1) based(pFiLar);
  dcl-s t   int(10) dim(1) based(pFiTul);
  dcl-s z   uns(20);
  dcl-s uno uns(20) inz(1);
  dcl-s i   int(20);
  dcl-s j   int(20);
  dcl-s o   int(20);
  dcl-s n   int(20);
  dcl-s p   int(20);
  if nFiLar = 0 or nFiLar > FI_LARGAS;
    return;
  endif;
  n = 1024;
  dow n < nFiLar * 4;
    n *= 2;
  enddo;
  fiTulM = n - 1;
  pFiTul = reservaCeros(n : 4);
  if pFiTul = *null;
    return;
  endif;
  for i = 1 to 1024;
    fiCriba(i) = 0;
  endfor;
  fiOrdena(pFiLar : %int(nFiLar));
  for n = 1 to nFiLar;
    i = l(n);
    p = fiHueco(i : f(i * 5 + 5));
    if t(p + 1) = 0;             // de varias iguales, basta una
      t(p + 1) = %int(i + 1);
      z = %shr(a(i * 5 + 2) * 11400714819323198485 : 48);
      fiCriba(%shr(z : 6) + 1) = %bitor(fiCriba(%shr(z : 6) + 1) : %shl(uno : %bitand(z : 63)));
    endif;
  endfor;
  nFiRev = 0;
  reparte(%paddr(fiReveses) : %div(nAri + FI_TROZO - 1 : FI_TROZO));
  if reSig < reTope;
    fiReveses(*null);
  endif;
  if nFiRev <= FI_LARGAS;
    fiOrdena(pFiLar + FI_LARGAS * 4 : %int(nFiRev));
    for n = 1 to nFiRev;
      i = l(FI_LARGAS + n);
      j = t(fiHueco(i : -f(i * 5 + 5)) + 1) - 1;
      if par(j + 1) <> 0;        // ya se ha ido con otra
        iter;
      endif;
      par(j + 1) = 9;
      if par(i + 1) <> 0;        // si es 0, su pareja se ha quitado antes
        o = i;
        if par(i + 1) <> 9;
          o = i + %abs(par(i + 1));
        elseif i > 0 and %abs(par(%max(i : 1))) = 1;
          o = i - 1;
        elseif i > 1 and %abs(par(%max(i - 1 : 1))) = 2;
          o = i - 2;
        endif;
        if pFiCla <> *null;
          cl(%min(i : o) + 1) = 0;
        endif;
        par(o + 1) = 0;
      endif;
      par(i + 1) = 9;
    endfor;
  endif;
  libera(pFiTul);
end-proc;

// Una clave de los dos lados de una tira, que no es 0
dcl-proc fiClave;
  dcl-pi *n uns(10);
    i int(20) value;
    j int(20) value;
  end-pi;
  dcl-s a int(20) dim(1) based(pAri);
  dcl-s z uns(20) inz(0);
  dcl-s c int(10);
  for c = 1 to 4;
    z = %bitxor(z : a(i * 5 + c)) * 11400714819323198485;
    z = %bitxor(z : %shr(z : 32));
    z = %bitxor(z : a(j * 5 + c)) * 11400714819323198485;
    z = %bitxor(z : %shr(z : 32));
  endfor;
  return %bitor(%bitand(z : 4294967295) : 1);
end-proc;

// Una tira igual a otra no marca nada nuevo: se apuntan las repetidas, esten donde esten en el camino, y de ellas solo
// cuenta lo que sobresale un lado del otro, que cierra con las aristas de las puntas. Un hilo: las tiras que tienen en
// la clave el numero de su tarea, en su parte de la tabla; que dos son iguales se mira en las coordenadas.
dcl-proc fiRepetidas;
  dcl-pi *n pointer;
    nada pointer value;
  end-pi;
  dcl-s a   int(20) dim(1) based(pAri);
  dcl-s par int(3) dim(1) based(pFiPar);
  dcl-s cl  uns(10) dim(1) based(pFiCla);
  dcl-s pH  pointer;
  dcl-s h   int(10) dim(1) based(pH);      // la primera de cada clave, mas uno
  dcl-s z   uns(10);
  dcl-s p   int(20);
  dcl-s b   int(20);
  dcl-s i   int(20);
  dcl-s j   int(20);
  dcl-s q   int(20);
  dcl-s c   int(10);
  dcl-s dif int(20);
  dow *on;
    b = otraTarea();
    if b < 0;
      leave;
    endif;
    pH = pFiTab + b * fiHuecos * 4;
    for i = 0 to nAri - 1;
      z = cl(i + 1);
      if z = 0 or %shr(z : 28) <> b;
        iter;
      endif;
      j = i + %abs(par(i + 1));
      p = %bitand(%shr(z : 1) : fiHuecos - 1);
      dow h(p + 1) <> 0;
        q = h(p + 1) - 1;
        if cl(q + 1) = z;
          dif = par(q + 1) - par(i + 1);
          for c = 1 to 5;
            dif = %bitor(dif : %bitor(%bitxor(a(q * 5 + c) : a(i * 5 + c))
                                      : %bitxor(a((q + j - i) * 5 + c) : a(j * 5 + c))));
          endfor;
          if dif = 0;
            par(i + 1) = par(i + 1) + %si(par(i + 1) > 0 : 2 : -2);
            leave;
          endif;
        endif;
        p = %bitand(p + 1 : fiHuecos - 1);
      enddo;
      if h(p + 1) = 0;
        h(p + 1) = %int(i + 1);
      endif;
    endfor;
  enddo;
  return *null;
end-proc;

// Reparte las n tiras entre las tareas de fiRepetidas. Cada una tiene en la tabla sitio para el cuadruple de las que le
// tocan; si las claves salieran tan mal que no cupieran, la tabla daria vueltas sin fin: por eso se cuentan antes.
dcl-proc fiBuscaRepetidas;
  dcl-pi *n;
    n int(20) value;
  end-pi;
  dcl-s cl  uns(10) dim(1) based(pFiCla);
  dcl-s cu  int(20) dim(16);
  dcl-s i   int(20);
  dcl-s mal ind inz(*off);
  if pFiCla = *null;
    return;
  endif;
  fiHuecos = 64;
  dow fiHuecos * 4 < n;
    fiHuecos *= 2;
  enddo;
  for i = 1 to nAri;
    if cl(i) <> 0;
      cu(%shr(cl(i) : 28) + 1) = cu(%shr(cl(i) : 28) + 1) + 1;
    endif;
  endfor;
  for i = 1 to 16;
    mal = mal or cu(i) >= fiHuecos;
  endfor;
  pFiTab = reservaCeros(16 * fiHuecos : 4);
  if mal or pFiTab = *null;
    libera(pFiTab);
    return;                      // se marcan otra vez, y ya esta
  endif;
  reparte(%paddr(fiRepetidas) : 16);
  if reSig < reTope;
    fiRepetidas(*null);
  endif;
  libera(pFiTab);
end-proc;

// Lineas [ka, kb) de la banda (desde l0, y no mas de n) que cruza la arista i, y su recta: x en la linea 0 y lo que
// avanza por linea; todo desde la columna xa.
dcl-proc fiArista;
  dcl-pi *n;
    i   int(20) value;
    l0  float(8) value;
    n   int(10) value;
    xa  int(10) value;
    ka  int(10);
    kb  int(10);
    x   int(20);
    d   int(20);
  end-pi;
  dcl-s a  float(8) dim(1) based(pAri);
  dcl-s y0 float(8);
  dcl-s y1 float(8);
  dcl-s dx float(8);
  dcl-s k  float(8);
  y0 = (a(i * 5 + 2)) * SUB - 0.5 - l0;
  y1 = (a(i * 5 + 4)) * SUB - 0.5 - l0;
  ka = 0;
  if y0 > 0;
    ka = %int(cTecho(%min(y0 : n)));
  endif;
  kb = n;
  if y1 < n;
    kb = %int(cTecho(%max(y1 : 0)));
  endif;
  dx = (a(i * 5 + 3) - a(i * 5 + 1)) / (y1 - y0);
  k = ka;                        // si solo cruza una linea, el avance no importa y podria no caber
  x = %max(%min(a(i * 5 + 1) - xa + (k - y0) * dx : TOPEDX) : -TOPEDX) * 4294967296.0;
  d = %si(kb - ka > 1 : %max(-TOPEDX : %min(TOPEDX : dx)) : 0) * 4294967296.0;
  x = x - ka * d;
end-proc;

dcl-proc fiSuelta;               // apunta el trozo [ka, kb) de una arista sin pareja
  dcl-pi *n int(20);
    pE pointer value;
    n  int(20) value;
    ka int(10) value;
    kb int(10) value;
    xi int(20) value;
    d  int(20) value;
    s  int(10) value;
  end-pi;
  dcl-s x  int(20) dim(1) based(pE);
  dcl-s e  int(10) dim(1) based(pE);
  if ka >= kb;
    return n;
  endif;
  x(n * 4 + 1) = xi;
  x(n * 4 + 2) = d;
  e(n * 8 + 5) = ka;
  e(n * 8 + 6) = kb;
  e(n * 8 + 7) = s;
  return n + 1;
end-proc;

// Filas [y0, y1) entre las columnas [xa, xb): la banda ba de la tanda. pE: 32 bytes por arista de las que pasan
// por ella (y 64 mas); pB: FI_ANCHO * (xb - xa + 2) numeros de 64 bits a cero, que se dejan a cero; pK: FI_SITIO
// bytes. *off si no se puede asi.
dcl-proc raFina;
  dcl-pi *n ind;
    ba   int(10) value;
    pE   pointer value;
    y0   int(10) value;
    y1   int(10) value;
    xa   int(10) value;
    xb   int(10) value;
    pB   pointer value;
    pK   pointer value;
    pSal pointer value;
    pLim pointer value;
  end-pi;
  dcl-s coste int(20);
  dcl-s pasadas int(10);
  dcl-s paso int(10);
  dcl-s fase float(8);
  // Mas lineas para las tiras casi horizontales, sin ampliar el mapa ni el tope de trabajo.
  coste = (nAri + aEnt64(xb - xa) * FI_PTS) * (raY1 - raY0);
  pasadas = %int(%min(4 : %max(1 : %div(FI_TRABAJO : %max(1 : coste)))));
  for paso = 0 to pasadas - 1;
    fase = (paso + 0.5) / pasadas - 0.5;
    if not fiBanda(ba : pE : y0 : y1 : xa : xb : pB : pK : pSal : pLim : fase : paso);
      if paso > 0;
        llena(pSal : 0 : aEnt64(y1 - y0) * ancho * 4);   // la via general parte de cero
      endif;
      return *off;
    endif;
  endfor;
  return *on;
end-proc;

dcl-proc fiBanda;
  dcl-pi *n ind;
    ba   int(10) value;
    pE   pointer value;
    y0   int(10) value;
    y1   int(10) value;
    xa   int(10) value;
    xb   int(10) value;
    pB   pointer value;
    pK   pointer value;
    pSal pointer value;
    pLim pointer value;
    fase float(8) value;
    paso int(10) value;
  end-pi;
  dcl-s a    float(8) dim(1) based(pAri);
  dcl-s ban  int(5) dim(1) based(pRaBan);
  dcl-s par  int(3) dim(1) based(pFiPar);
  dcl-s x    int(20) dim(1) based(pE);      // lo suelto: x en la linea 0 y avance; primera linea, final
  dcl-s e    int(10) dim(1) based(pE);      // y sentido
  dcl-s b    uns(20) dim(1) based(pB);
  dcl-s c    int(10) dim(1) based(pK);
  dcl-s pC   pointer;
  dcl-s pR   pointer;                       // por pixel, lo que las tiras tendrian que marcar de mas (fiResto)
  dcl-s r    int(10) dim(1) based(pR);
  dcl-s pT   pointer;                       // lo mismo de las anchas, por cambios (fiEscalon)
  dcl-s rt   int(10) dim(1) based(pT);
  dcl-s pS   pointer;                       // y de lo suelto
  dcl-s rs   int(10) dim(1) based(pS);
  dcl-s pM   pointer;                       // y lo que ha marcado lo suelto
  dcl-s rm   int(10) dim(1) based(pM);
  dcl-s pA   pointer;                       // y el area de las tiras (2^20 por pixel)
  dcl-s ra   int(10) dim(1) based(pA);
  dcl-s pN   pointer;                       // y los puntos marcados
  dcl-s rn   int(10) dim(1) based(pN);
  dcl-s pTa  pointer;                       // y el de las anchas, por cambios
  dcl-s rta  int(10) dim(1) based(pTa);
  dcl-s sta  int(10);
  dcl-s f    float(4);
  dcl-s st   int(10);
  dcl-s ss   int(10);
  dcl-s sm   int(10);
  dcl-s cs   float(4);
  dcl-s am   float(4);
  dcl-s cre  float(4);
  dcl-s vf   float(8);
  dcl-s uu   float(4);                      // lo que tapan las tiras
  dcl-s u    float(4);
  dcl-s cob  float(4) dim(1) based(pC);
  dcl-s lims int(10) dim(1) based(pLim);
  dcl-s cu   int(10) dim(258);
  dcl-s nS   int(20) inz(0);
  dcl-s fin  int(20);
  dcl-s i    int(20);
  dcl-s j    int(20);
  dcl-s q    int(20);
  dcl-s x1   int(20);
  dcl-s d1   int(20);
  dcl-s x2   int(20);
  dcl-s d2   int(20);
  dcl-s w1   int(20);
  dcl-s l0   float(8);
  dcl-s nL   int(10);
  dcl-s a1   int(10);
  dcl-s b1   int(10);
  dcl-s a2   int(10);
  dcl-s b2   int(10);
  dcl-s s    int(10);
  dcl-s k    int(10);
  dcl-s l    int(10);
  dcl-s v    int(10);
  dcl-s n    int(20);
  dcl-s igual ind;
  dcl-s pZ   pointer;                       // tiras por marcar
  dcl-s z    int(10) dim(1) based(pZ);
  dcl-s nT   int(10) inz(0);
  pZ = pK + FI_TOPE * 4;
  for l = 1 to 256;
    z(l) = 0;
  endfor;
  pR = pB + aEnt64(xb - xa + 2) * FI_BLOQ * 8;
  pT = pR + aEnt64(xb - xa + 2) * 64;
  pS = pT + aEnt64(xb - xa + 2) * 64;
  pM = pS + aEnt64(xb - xa + 2) * 64;
  pA = pM + aEnt64(xb - xa + 2) * 64;
  pTa = pA + aEnt64(xb - xa + 2) * 64;
  pN = pTa + aEnt64(xb - xa + 2) * 64;
  l0 = y0 * SUB + fase;
  nL = (y1 - y0) * SUB;
  fin = (xb - xa) * FI_PTS;
  for i = 0 to nAri - 1;
    if ban(i * 2 + 1) > ba or ban(i * 2 + 2) < ba;     // primero esto, que va por rachas y se acierta
      iter;
    endif;
    k = par(i + 1);
    if k = 9;
      iter;
    endif;
    if k = 0;
      fiArista(i : l0 : nL : xa : a1 : b1 : x1 : d1);
      nS = fiSuelta(pE : nS : a1 : b1 : x1 : d1 : %int(a(i * 5 + 5)));
      iter;
    endif;
    k = %abs(k);
    igual = k > 2;
    j = i + k - %si(igual : 2 : 0);
    if igual and a(i * 5 + 2) <= y0 and a(j * 5 + 2) <= y0 and a(i * 5 + 4) >= y1 and a(j * 5 + 4) >= y1;
      iter;                      // pasan las dos de parte a parte: no sobresale nada
    endif;
    fiArista(i : l0 : nL : xa : a1 : b1 : x1 : d1);
    fiArista(j : l0 : nL : xa : a2 : b2 : x2 : d2);
    s = %int(a(i * 5 + 5));
    k = %si(par(i + 1) < 0 : -1 : 1);
    if k <> fiSigno or %max(a1 : a2) >= %min(b1 : b2)
       or %max(%abs(d1) : %abs(d2)) > FI_DEPRISA;
      nS = fiSuelta(pE : nS : a1 : b1 : x1 : d1 : s);
      nS = fiSuelta(pE : nS : a2 : b2 : x2 : d2 : -s);
      iter;
    endif;
    if igual;
      // ya esta marcada
    else;
      if nT = FI_JUNTAS;
        fiMarcan(pZ : fin : pB : pR : pT);
        nT = 0;
      endif;
      if s = k;                  // el de subida, a la izquierda si el signo es positivo
        fiGuarda(pZ : nT : x1 : d1 : x2 : d2 : %max(a1 : a2) : %min(b1 : b2) : fin);
      else;
        fiGuarda(pZ : nT : x2 : d2 : x1 : d1 : %max(a1 : a2) : %min(b1 : b2) : fin);
      endif;
      nT += 1;
    endif;
    // lo que sobresale una de otra, por arriba y por abajo
    if a1 <> a2;
      nS = fiSuelta(pE : nS : a1 : %min(a2 : b1) : x1 : d1 : s);
      nS = fiSuelta(pE : nS : a2 : %min(a1 : b2) : x2 : d2 : -s);
    endif;
    if b1 <> b2;
      nS = fiSuelta(pE : nS : %max(b2 : a1) : b1 : x1 : d1 : s);
      nS = fiSuelta(pE : nS : %max(b1 : a2) : b2 : x2 : d2 : -s);
    endif;
  endfor;
  if nT > 0;
    fiMarcan(pZ : fin : pB : pR : pT);
  endif;
  // cruces sueltos de cada linea: donde caen y su sentido, juntos en un entero
  n = 0;
  for i = 0 to nS - 1;
    n += e(i * 8 + 6) - e(i * 8 + 5);
    if n > FI_TOPE;
      return fiBorra(pB : (xb - xa + 2) * FI_ANCHO);
    endif;
    for l = e(i * 8 + 5) + 2 to e(i * 8 + 6) + 1;
      cu(l) = cu(l) + 1;
    endfor;
  endfor;
  for l = 2 to 257;              // donde empieza cada linea (la primera, en cu(1))
    cu(l) = cu(l) + cu(l - 1);
  endfor;
  for i = 0 to nS - 1;
    x1 = x(i * 4 + 1);
    d1 = x(i * 4 + 2);
    for l = e(i * 8 + 5) to e(i * 8 + 6) - 1;
      q = %shr(x1 + l * d1 + fiFase(l + 1) : FI_BITQ);
      q = %max(0 : %min(fin : q));
      cu(l + 1) = cu(l + 1) + 1;
      c(cu(l + 1)) = %int(q * 4 + e(i * 8 + 7) + 1);
    endfor;
  endfor;
  j = 0;                         // ahora cu(l + 1) dice donde acaba
  for l = 0 to nL - 1;
    n = cu(l + 1) - j;
    if n > 0;
      fiOrdena(pK + j * 4 : %int(n));
      v = 0;
      for i = 1 to n;
        v += %bitand(c(j + i) : 3) - 1;
        if v <> 0;
          q = %shr(c(j + i) : 2);
          w1 = fin;
          if i < n;
            w1 = %shr(c(j + i + 1) : 2);
          endif;
          if q < w1;
            if v * fiSigno < 0;
              return fiBorra(pB : (xb - xa + 2) * FI_ANCHO);
            endif;
            k = %shr(l : 4);
            fiEscalon(pS : k : q : fiVale(l + 1));
            fiEscalon(pS : k : w1 : -fiVale(l + 1));
            if fiPri(l + 2) > fiPri(l + 1);
              fiMarca(pB : fiPri(l + 1) : q : w1);
              fiEscalon(pM : k : q : 1);
              fiEscalon(pM : k : w1 : -1);
            endif;
          endif;
        endif;
      endfor;
      j = cu(l + 1);
    endif;
  endfor;
  // lo marcado en cada pixel, por columnas, que es como esta en el mapa
  j = 0;
  for i = 0 to xb - xa - 1;
    for k = 1 to 16;
      rn(i * 16 + k) = 0;
    endfor;
    for q = 1 to FI_PAL;
      for k = 1 to 16;
        n = 0;
        for l = 1 to FI_SUBL;
          n += %bits(b(j + l));
          b(j + l) = 0;
        endfor;
        rn(i * 16 + k) = rn(i * 16 + k) + %int(n);
        j += FI_SUBL;
      endfor;
    endfor;
  endfor;
  for k = 0 to y1 - y0 - 1;
    pC = pSal + k * ancho * 4;
    st = 0;
    sta = 0;
    ss = 0;
    sm = 0;
    q = k + 1;
    for i = xa + 1 to xb;
      st += rt(q);
      sta += rta(q);
      rta(q) = 0;
      ss += rs(q);
      sm += rm(q);
      rt(q) = 0;
      rs(q) = 0;
      rm(q) = 0;
      u = rn(q);
      rn(q) = 0;
      u = u / FI_LLENO;
      vf = r(q) + st * 1.0 * FI_LINPT;     // en un monton de miles de anchas no cabe en un entero
      r(q) = 0;
      if vf <> 0 or ss <> 0;
        // De lo que falta o sobra de las tiras se ve lo que no tapa nada, o bastante menos si, por lo marcado (am), estan
        // amontonadas (fiCrece; f, lo que deja ver lo suelto); de lo suelto, lo que no tapan las tiras
        am = (ra(q) * 64.0 + sta * 1.0 * FI_LINPT - vf) * 0.000000014901161193847656;
        cre = 1 - u;
        cs = ss * FI_LINPT;
        if sm < FI_LLENO;
          f = sm;
          f = 1 - f / FI_LLENO;
          cs = cs * cre / f;
          uu = 1 - cre / f;
          if uu > 0 and am > 0;
            cre = %min(cre : 2 * f * fiCrece(%si(am <= uu : 257 : %int(uu / am * 256) + 1)));
          elseif am > 0;         // donde ya esta lo suelto
            cre = cre * %max(0 : 1 - am);
          endif;
        elseif am > 0;           // lo suelto tapa todo lo marcado, y de las tiras no se sabe mas que el area
          cs = cs * cPotencia(2.718281828459045 : -am);
        endif;
        u = %max(0 : %min(1 : u + (cre * vf + cs) * 0.000000014901161193847656));
      endif;
      ra(q) = 0;
      if paso > 0;
        u = (cob(i) * paso + u) / (paso + 1);
      endif;
      cob(i) = u;
      q += 16;
    endfor;
    for i = 1 to 2;              // y las dos columnas de mas
      r(q) = 0;
      rt(q) = 0;
      rta(q) = 0;
      rs(q) = 0;
      rm(q) = 0;
      ra(q) = 0;
      q += 16;
    endfor;
    lims(k * 2 + 1) = xa;
    lims(k * 2 + 2) = xb;
  endfor;
  return *on;
end-proc;
