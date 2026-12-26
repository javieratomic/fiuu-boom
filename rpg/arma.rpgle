**FREE
// Fiuu-Boom: programas de los glifos TrueType. Casi todas las fuentes los traen solo para que las letras pequenas caigan bien en los
// pixeles, y no se ejecutan: aqui se dibuja con el contorno tal cual. Pero hay fuentes chinas y japonesas hechas de trozos (un
// trazo, un remate) que no estan en su sitio hasta que el programa los coloca y los estira. Se conocen porque llevan una
// biblioteca entera de funciones en fpgm: de 12 KB en adelante, cuando las corrientes no llegan a 5.
//
// Se ejecutan como si cada unidad de la fuente fuera un pixel: asi se coloca todo y no se redondea nada que se vea. Las
// coordenadas van en enteros, 64 por unidad, como dice la especificacion de TrueType; los vectores, en float(8).

dcl-c AM_MIN    8192;        // bytes de fpgm desde los que se ejecutan
dcl-c AM_PT     4096;        // puntos de un glifo
dcl-c AM_PILA   16384;
dcl-c AM_LLAMA  64;          // llamadas anidadas
dcl-c AM_FUN    4096;        // funciones
dcl-c AM_TOPE   400000;      // instrucciones por glifo, contando los puntos que mueve cada una
dcl-c AM_CVT    16384;
dcl-c AM_MEM    16384;

dcl-s amDe     int(10) inz(-1);        // de que fuente es lo que hay preparado
dcl-s amVale   ind;
dcl-s amUpm    int(10);
dcl-s amMal    ind;
dcl-s amPasos  int(20);
dcl-s amPila   int(10) dim(AM_PILA);
dcl-s amP      int(10);                // cuantos hay en la pila
dcl-s amFunI   int(20) dim(AM_FUN);    // donde empieza cada funcion, y donde acaba su programa
dcl-s amFunF   int(20) dim(AM_FUN);
dcl-s amNCvt   int(10);
dcl-s amCvt0   int(10) dim(AM_CVT);    // como los deja prep, y los de este glifo
dcl-s amCvt    int(10) dim(AM_CVT);
dcl-s amMem0   int(10) dim(AM_MEM);
dcl-s amMem    int(10) dim(AM_MEM);
// Los puntos de las dos zonas: la 0 (sin dibujar) en los primeros AM_PT, y la 1 detras. Donde estaban, donde estan y si se han movido
dcl-s amOx     int(10) dim(8192);
dcl-s amOy     int(10) dim(8192);
dcl-s amX      int(10) dim(8192);
dcl-s amY      int(10) dim(8192);
dcl-s amToca   uns(3) dim(8192);       // 1 en x, 2 en y
dcl-s amMar    uns(3) dim(8192);       // el bit 1: esta en la curva
dcl-s amFin    int(10) dim(AM_PT);     // ultimo punto de cada contorno, contado en la zona 1
dcl-s amNC     int(10);                // contornos y puntos leidos
dcl-s amNP     int(10);
dcl-s amBase   int(10);                // el glifo que se ejecuta: su primer punto y su primer contorno, dentro de la zona 1
dcl-s amBaseC  int(10);
dcl-s amHay    int(10);                // cuantos puntos tiene, con los cuatro de las medidas

// Estado grafico: lo que prep deja puesto vale para todos los glifos
dcl-s amMinD   float(8) dim(8);        // distancia minima, corte del cvt, corte y valor de la anchura unica, voltea, y redondeo: periodo, fase y umbral
dcl-s amGs0    float(8) dim(8);
dcl-c AG_MIN   1;
dcl-c AG_CORTE 2;
dcl-c AG_SCOR  3;
dcl-c AG_SVAL  4;
dcl-c AG_VOLT  5;
dcl-s amNo     int(10);                // INSTCTRL: 1 si prep dice que no se ejecuten los glifos, 2 si no vale lo que deja puesto
dcl-s amPx     float(8);               // vectores de proyeccion, libertad y el doble
dcl-s amPy     float(8);
dcl-s amFx     float(8);
dcl-s amFy     float(8);
dcl-s amDx     float(8);
dcl-s amDy     float(8);
dcl-s amR0     int(10);                // puntos de referencia y zonas
dcl-s amR1     int(10);
dcl-s amR2     int(10);
dcl-s amZ0     int(10);
dcl-s amZ1     int(10);
dcl-s amZ2     int(10);
dcl-s amBucle  int(10);
dcl-s amRed    int(10);                // redondeo: 0 no, 1 a la rejilla, 2 a la mitad, 3 a las dos, 4 abajo, 5 arriba, 6 a medida
dcl-s amPer    float(8);
dcl-s amFase   float(8);
dcl-s amUmb    float(8);

dcl-proc amSaca;             // de la pila; si no queda, 0
  dcl-pi *n int(10);
  end-pi;
  if amP < 1;
    return 0;
  endif;
  amP -= 1;
  return amPila(amP + 1);
end-proc;

dcl-proc amPon;
  dcl-pi *n;
    v int(20) value;
  end-pi;
  if amP >= AM_PILA;
    amMal = *on;
    return;
  endif;
  amP += 1;
  amPila(amP) = v;
end-proc;

dcl-proc amSitio;            // donde esta el punto p de la zona z, o el 0 (que es de nadie) si no existe
  dcl-pi *n int(10);
    z int(10) value;
    p int(10) value;
  end-pi;
  if z = 0;
    if p < 0 or p >= AM_PT - 1;
      amMal = *on;
      return 1;
    endif;
    return p + 1;
  endif;
  if p < 0 or p >= amHay;
    amMal = *on;
    return 1;
  endif;
  return AM_PT + amBase + p + 1;
end-proc;

dcl-proc amEntero;           // al mas cercano
  dcl-pi *n int(10);
    v float(8) value;
  end-pi;
  return %int(cSuelo(entre(v : -1e9 : 1e9) + 0.5));
end-proc;

dcl-proc amProy;             // a lo largo del vector de proyeccion
  dcl-pi *n int(10);
    x float(8) value;
    y float(8) value;
  end-pi;
  return amEntero(x * amPx + y * amPy);
end-proc;

dcl-proc amDoble;            // y del doble
  dcl-pi *n int(10);
    x float(8) value;
    y float(8) value;
  end-pi;
  return amEntero(x * amDx + y * amDy);
end-proc;

dcl-proc amCur;              // proyeccion de donde esta un punto
  dcl-pi *n int(10);
    i int(10) value;
  end-pi;
  return amProy(amX(i) : amY(i));
end-proc;

dcl-proc amResta;            // de donde estan i y j
  dcl-pi *n int(10);
    i int(10) value;
    j int(10) value;
  end-pi;
  return amProy(aEnt64(amX(i)) - amX(j) : aEnt64(amY(i)) - amY(j));
end-proc;

dcl-proc amRestaO;           // de donde estaban
  dcl-pi *n int(10);
    i int(10) value;
    j int(10) value;
  end-pi;
  return amDoble(aEnt64(amOx(i)) - amOx(j) : aEnt64(amOy(i)) - amOy(j));
end-proc;

dcl-proc amFP;               // libertad por proyeccion
  dcl-pi *n float(8);
  end-pi;
  dcl-s v float(8);
  v = amFx * amPx + amFy * amPy;
  return %si(%abs(v) < 0.0625 : 1.0 : v);
end-proc;

dcl-proc amMueve;            // el punto i, d a lo largo de la proyeccion
  dcl-pi *n;
    i int(10) value;
    d int(10) value;
  end-pi;
  dcl-s v float(8);
  v = d / amFP();
  if amFx <> 0;
    amX(i) = amEntero(amX(i) + v * amFx);
    amToca(i) = %bitor(amToca(i) : 1);
  endif;
  if amFy <> 0;
    amY(i) = amEntero(amY(i) + v * amFy);
    amToca(i) = %bitor(amToca(i) : 2);
  endif;
end-proc;

dcl-proc amCopiaO;           // un punto sin dibujar nace donde esta
  dcl-pi *n;
    i int(10) value;
  end-pi;
  amX(i) = amOx(i);
  amY(i) = amOy(i);
end-proc;

dcl-proc amRedondea;
  dcl-pi *n int(10);
    d int(10) value;
  end-pi;
  dcl-s a float(8);
  dcl-s v float(8);
  if amRed = 0;
    return d;
  endif;
  a = %abs(d + 0.0);
  if amRed = 1;
    v = cSuelo((a + 32) / 64) * 64;
  elseif amRed = 2;
    v = cSuelo(a / 64) * 64 + 32;
  elseif amRed = 3;
    v = cSuelo((a + 16) / 32) * 32;
  elseif amRed = 4;
    v = cSuelo(a / 64) * 64;
  elseif amRed = 5;
    v = cTecho(a / 64) * 64;
  else;
    v = cSuelo((a - amFase + amUmb) / amPer) * amPer + amFase;
    if v < 0;
      v = amFase;
    endif;
  endif;
  return amEntero(%si(d < 0 : -v : v));
end-proc;

dcl-proc amMedida;           // SROUND y S45ROUND
  dcl-pi *n;
    n   int(10) value;
    per float(8) value;
  end-pi;
  dcl-s k int(10);
  k = %bitand(%shr(n : 6) : 3);
  amPer = per * %si(k = 0 : 0.5 : %si(k = 2 : 2.0 : 1.0));
  amFase = amPer * %bitand(%shr(n : 4) : 3) / 4;
  k = %bitand(n : 15);
  amUmb = %si(k = 0 : amPer - 1 : (k - 4) * amPer / 8);
  amRed = 6;
end-proc;

dcl-proc amUnitario;         // el vector (x, y), de largo uno; si es nulo, el eje x. giro: su perpendicular
  dcl-pi *n;
    x    float(8) value;
    y    float(8) value;
    giro ind value;
    ux   float(8);
    uy   float(8);
  end-pi;
  dcl-s l float(8);
  if x = 0 and y = 0;
    x = 1;
    giro = *off;
  endif;
  l = %sqrt(x * x + y * y);
  // 14 bits, como en la especificacion: asi lo que es casi un eje lo es del todo
  ux = cSuelo(x / l * 16384 + 0.5) / 16384;
  uy = cSuelo(y / l * 16384 + 0.5) / 16384;
  if giro;
    l = uy;
    uy = ux;
    ux = -l;
  endif;
end-proc;

dcl-proc amEjes;             // lo que cambia de un programa a otro
  amPx = 1;
  amPy = 0;
  amFx = 1;
  amFy = 0;
  amDx = 1;
  amDy = 0;
  amR0 = 0;
  amR1 = 0;
  amR2 = 0;
  amZ0 = 1;
  amZ1 = 1;
  amZ2 = 1;
  amBucle = 1;
  amRed = 1;
end-proc;

dcl-proc amInicial;
  amMinD(AG_MIN) = 64;
  amMinD(AG_CORTE) = 68;               // 17/16 de pixel
  amMinD(AG_SCOR) = 0;
  amMinD(AG_SVAL) = 0;
  amMinD(AG_VOLT) = 1;
end-proc;

dcl-proc amLargo;            // bytes de la instruccion que hay en p
  dcl-pi *n int(20);
    p int(20) value;
  end-pi;
  dcl-s o int(20);
  o = fb(p);
  if o = 64;                           // NPUSHB, NPUSHW, PUSHB y PUSHW
    return 2 + fb(p + 1);
  elseif o = 65;
    return 2 + 2 * fb(p + 1);
  elseif o >= 176 and o <= 183;
    return o - 174;
  elseif o >= 184 and o <= 191;
    return 2 * (o - 183) + 1;
  endif;
  return 1;
end-proc;

dcl-proc amSalta;            // desde detras de un IF o un ELSE hasta detras de su EIF, o de su ELSE
  dcl-pi *n int(20);
    p    int(20) value;
    fin  int(20) value;
    sino ind value;
  end-pi;
  dcl-s o int(20);
  dcl-s n int(10) inz(1);
  dow p < fin;
    o = fb(p);
    p += amLargo(p);
    amPasos += 1;
    if o = 88;
      n += 1;
    elseif o = 89;
      n -= 1;
      if n = 0;
        return p;
      endif;
    elseif o = 27 and n = 1 and sino;
      return p;
    endif;
  enddo;
  return fin;
end-proc;

// IUP: los puntos que nadie ha movido se acomodan entre los movidos de su contorno
dcl-proc amAcomoda;
  dcl-pi *n;
    enX ind value;
  end-pi;
  dcl-s c   int(10);
  dcl-s a   int(10);
  dcl-s z   int(10);
  dcl-s i   int(10);
  dcl-s pri int(10);
  dcl-s ult int(10);
  dcl-s bit int(10);
  bit = %si(enX : 1 : 2);
  a = 0;
  for c = amBaseC + 1 to amNC;
    z = amFin(c) - amBase;
    if z >= amHay;
      return;
    endif;
    pri = -1;
    for i = a to z;
      if %bitand(amToca(amSitio(1 : i)) : bit) <> 0;
        if pri < 0;
          pri = i;
        else;
          amEntreDos(enX : ult + 1 : i - 1 : ult : i);
        endif;
        ult = i;
      endif;
    endfor;
    if pri >= 0;
      amEntreDos(enX : ult + 1 : z : ult : pri);
      amEntreDos(enX : a : pri - 1 : ult : pri);
    endif;
    a = z + 1;
  endfor;
end-proc;

dcl-proc amEntreDos;         // los de a a z, entre los movidos p y q (si son el mismo, se mueven con el)
  dcl-pi *n;
    enX ind value;
    a   int(10) value;
    z   int(10) value;
    p   int(10) value;
    q   int(10) value;
  end-pi;
  dcl-s i  int(10);
  dcl-s k  int(10);
  dcl-s o  float(8);
  dcl-s v  float(8);
  dcl-s o1 float(8);
  dcl-s o2 float(8);
  dcl-s c1 float(8);
  dcl-s c2 float(8);
  p = amSitio(1 : p);
  q = amSitio(1 : q);
  o1 = %si(enX : amOx(p) : amOy(p));
  o2 = %si(enX : amOx(q) : amOy(q));
  c1 = %si(enX : amX(p) : amY(p));
  c2 = %si(enX : amX(q) : amY(q));
  if o1 > o2;
    v = o1;
    o1 = o2;
    o2 = v;
    v = c1;
    c1 = c2;
    c2 = v;
  endif;
  for i = a to z;
    k = amSitio(1 : i);
    o = %si(enX : amOx(k) : amOy(k));
    if o <= o1;
      v = o + c1 - o1;
    elseif o >= o2;
      v = o + c2 - o2;
    else;
      v = c1 + (o - o1) * (c2 - c1) / (o2 - o1);
    endif;
    if enX;
      amX(k) = amEntero(v);
    else;
      amY(k) = amEntero(v);
    endif;
  endfor;
end-proc;

// Ejecuta el programa [ini, fin) de la fuente activa. Si algo no cuadra deja amMal
dcl-proc amCorre;
  dcl-pi *n;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s p   int(20);
  dcl-s o   int(10);
  dcl-s n   int(10);
  dcl-s k   int(10);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s a   int(10);
  dcl-s b   int(10);
  dcl-s c   int(10);
  dcl-s d   int(10);
  dcl-s e   int(10);
  dcl-s t   int(10);
  dcl-s l   int(20);
  dcl-s u   float(8);
  dcl-s v   float(8);
  dcl-s w   float(8);
  dcl-s q   float(8);
  dcl-s nLl int(10) inz(0);            // llamadas abiertas: a donde vuelve, su final, cuantas veces faltan y que funcion es
  dcl-s llP int(20) dim(AM_LLAMA);
  dcl-s llF int(20) dim(AM_LLAMA);
  dcl-s llN int(10) dim(AM_LLAMA);
  dcl-s llC int(10) dim(AM_LLAMA);
  p = ini;
  dow p < fin and not amMal;
    amPasos += 1;
    if amPasos > AM_TOPE;
      amMal = *on;
      return;
    endif;
    o = %int(fb(p));
    l = p + amLargo(p);                // la siguiente
    if o >= 224;                     // MIRP
      n = amSaca();
      a = amSaca();
      if n < 0 or n >= amNCvt;
        amMal = *on;
        return;
      endif;
      d = amCvt(n + 1);
      i = amSitio(amZ1 : a);
      j = amSitio(amZ0 : amR0);
      if %abs(d - amMinD(AG_SVAL)) < amMinD(AG_SCOR);
        d = %int(%si(d >= 0 : amMinD(AG_SVAL) : -amMinD(AG_SVAL)));
      endif;
      if amZ1 = 0;
        amOx(i) = amOx(j) + amEntero(d * amFx);
        amOy(i) = amOy(j) + amEntero(d * amFy);
        amCopiaO(i);
      endif;
      b = amRestaO(i : j);
      c = amResta(i : j);
      if amMinD(AG_VOLT) <> 0 and ((b < 0 and d > 0) or (b > 0 and d < 0) or (b < 0 and d = 0));
        d = -d;
      endif;
      if %bitand(o : 4) <> 0;
        if amZ0 = amZ1 and %abs(d - b) > amMinD(AG_CORTE);
          d = b;
        endif;
        d = amRedondea(d);
      endif;
      if %bitand(o : 8) <> 0;
        if b >= 0;
          d = %max(d : %int(amMinD(AG_MIN)));
        else;
          d = %min(d : -%int(amMinD(AG_MIN)));
        endif;
      endif;
      amMueve(i : d - c);
      amR1 = amR0;
      amR2 = a;
      if %bitand(o : 16) <> 0;
        amR0 = a;
      endif;
    elseif o >= 192;                     // MDRP
      a = amSaca();
      i = amSitio(amZ1 : a);
      j = amSitio(amZ0 : amR0);
      b = amRestaO(i : j);
      if %abs(b - amMinD(AG_SVAL)) < amMinD(AG_SCOR);
        b = %int(%si(b >= 0 : amMinD(AG_SVAL) : -amMinD(AG_SVAL)));
      endif;
      d = b;
      if %bitand(o : 4) <> 0;
        d = amRedondea(d);
      endif;
      if %bitand(o : 8) <> 0;
        if b >= 0;
          d = %max(d : %int(amMinD(AG_MIN)));
        else;
          d = %min(d : -%int(amMinD(AG_MIN)));
        endif;
      endif;
      amMueve(i : d - amResta(i : j));
      amR1 = amR0;
      amR2 = a;
      if %bitand(o : 16) <> 0;
        amR0 = a;
      endif;
    elseif o >= 184;                     // PUSHW
      for k = 0 to o - 184;
        amPon(fs(p + 1 + 2 * k));
      endfor;
    elseif o >= 176;                     // PUSHB
      for k = 0 to o - 176;
        amPon(fb(p + 1 + k));
      endfor;
    elseif o = 64;
      for k = 0 to %int(fb(p + 1)) - 1;
        amPon(fb(p + 2 + k));
      endfor;
    elseif o = 65;
      for k = 0 to %int(fb(p + 1)) - 1;
        amPon(fs(p + 2 + 2 * k));
      endfor;
    elseif o <= 5;                       // SVTCA, SPVTCA, SFVTCA
      u = %bitand(o : 1);
      if o < 4;
        amPx = u;
        amPy = 1 - u;
        amDx = u;
        amDy = 1 - u;
      endif;
      if o < 2 or o > 3;
        amFx = u;
        amFy = 1 - u;
      endif;
    elseif o <= 9;                       // SPVTL, SFVTL
      a = amSaca();
      b = amSaca();
      i = amSitio(amZ1 : b);
      j = amSitio(amZ2 : a);
      amUnitario(amX(i) - amX(j) : amY(i) - amY(j) : %bitand(o : 1) = 1 : u : v);
      if o <= 7;
        amPx = u;
        amPy = v;
        amDx = u;
        amDy = v;
      else;
        amFx = u;
        amFy = v;
      endif;
    elseif o = 10 or o = 11;             // SPVFS, SFVFS
      b = amSaca();
      a = amSaca();
      a = %int(%rem(a + 32768 + 65536 : 65536)) - 32768;
      b = %int(%rem(b + 32768 + 65536 : 65536)) - 32768;
      amUnitario(a : b : *off : u : v);
      if o = 10;
        amPx = u;
        amPy = v;
        amDx = u;
        amDy = v;
      else;
        amFx = u;
        amFy = v;
      endif;
    elseif o = 12;                       // GPV, GFV
      amPon(amEntero(amPx * 16384));
      amPon(amEntero(amPy * 16384));
    elseif o = 13;
      amPon(amEntero(amFx * 16384));
      amPon(amEntero(amFy * 16384));
    elseif o = 14;                       // SFVTPV
      amFx = amPx;
      amFy = amPy;
    elseif o = 15;                       // ISECT
      e = amSitio(amZ0 : amSaca());
      d = amSitio(amZ0 : amSaca());
      c = amSitio(amZ1 : amSaca());
      b = amSitio(amZ1 : amSaca());
      i = amSitio(amZ2 : amSaca());
      u = amX(c) - amX(b);
      v = amY(c) - amY(b);
      w = amX(e) - amX(d);
      q = amY(e) - amY(d);
      if %abs(u * q - v * w) > 0.03 * %abs(u * w + v * q);
        q = ((amX(d) - amX(b)) * q - (amY(d) - amY(b)) * w) / (u * q - v * w);
        amX(i) = amEntero(amX(b) + u * q);
        amY(i) = amEntero(amY(b) + v * q);
      else;                            // casi paralelas: el medio de los cuatro
        amX(i) = amEntero((amX(b) + amX(c) + amX(d) + 0.0 + amX(e)) / 4);
        amY(i) = amEntero((amY(b) + amY(c) + amY(d) + 0.0 + amY(e)) / 4);
      endif;
      amToca(i) = 3;
    elseif o = 16;
      amR0 = amSaca();
    elseif o = 17;
      amR1 = amSaca();
    elseif o = 18;
      amR2 = amSaca();
    elseif o >= 19 and o <= 22;          // SZP0, SZP1, SZP2, SZPS
      n = amSaca();
      if n < 0 or n > 1;
        amMal = *on;
        return;
      endif;
      if o = 19 or o = 22;
        amZ0 = n;
      endif;
      if o = 20 or o = 22;
        amZ1 = n;
      endif;
      if o = 21 or o = 22;
        amZ2 = n;
      endif;
    elseif o = 23;                       // SLOOP
      amBucle = %min(%max(amSaca() : 0) : 65535);
    elseif o = 24;                       // RTG, RTHG
      amRed = 1;
    elseif o = 25;
      amRed = 2;
    elseif o = 61;                       // RTDG
      amRed = 3;
    elseif o = 125;                      // RDTG, RUTG, ROFF
      amRed = 4;
    elseif o = 124;
      amRed = 5;
    elseif o = 122;
      amRed = 0;
    elseif o = 118;
      amMedida(amSaca() : 64);
    elseif o = 119;
      amMedida(amSaca() : 45.254833995939045);
    elseif o = 26;                       // SMD, SCVTCI, SSWCI, SSW
      amMinD(AG_MIN) = amSaca();
    elseif o = 29;
      amMinD(AG_CORTE) = amSaca();
    elseif o = 30;
      amMinD(AG_SCOR) = amSaca();
    elseif o = 31;
      amMinD(AG_SVAL) = amSaca() * 64.0;
    elseif o = 27;                       // ELSE: se viene de la otra rama
      l = amSalta(l : fin : *off);
    elseif o = 88;                       // IF
      if amSaca() = 0;
        l = amSalta(l : fin : *on);
      endif;
    elseif o = 89;
    elseif o = 28;                       // JMPR, JROT, JROF
      l = p + amSaca();
    elseif o = 120 or o = 121;
      a = amSaca();
      b = amSaca();
      if (a <> 0) = (o = 120);
        l = p + b;
      endif;
    elseif o = 32;                       // la pila
      a = amSaca();
      amPon(a);
      amPon(a);
    elseif o = 33;
      a = amSaca();
    elseif o = 34;
      amP = 0;
    elseif o = 35;
      a = amSaca();
      b = amSaca();
      amPon(a);
      amPon(b);
    elseif o = 36;
      amPon(amP);
    elseif o = 37 or o = 38;             // CINDEX, MINDEX
      k = amSaca();
      if k < 1 or k > amP;
        amMal = *on;
        return;
      endif;
      a = amPila(amP - k + 1);
      if o = 37;
        amPon(a);
      else;
        for i = amP - k + 1 to amP - 1;
          amPila(i) = amPila(i + 1);
        endfor;
        amPila(amP) = a;
        amPasos += k;
      endif;
    elseif o = 138;                      // ROLL
      a = amSaca();
      b = amSaca();
      c = amSaca();
      amPon(b);
      amPon(a);
      amPon(c);
    elseif o = 39;                       // ALIGNPTS
      j = amSitio(amZ0 : amSaca());
      i = amSitio(amZ1 : amSaca());
      d = %int(%div(amResta(j : i) : 2));
      amMueve(i : d);
      amMueve(j : -d);
    elseif o = 41;                       // UTP
      i = amSitio(amZ0 : amSaca());
      if amFx <> 0;
        amToca(i) = %bitand(amToca(i) : 254);
      endif;
      if amFy <> 0;
        amToca(i) = %bitand(amToca(i) : 253);
      endif;
    elseif o = 42 or o = 43;             // LOOPCALL, CALL
      k = amSaca();
      n = 1;
      if o = 42;
        n = amSaca();
      endif;
      if k < 0 or k >= AM_FUN or nLl >= AM_LLAMA;
        amMal = *on;
        return;
      endif;
      if amFunF(k + 1) = 0;
        amMal = *on;
        return;
      endif;
      if n > 0;
        nLl += 1;
        llP(nLl) = l;
        llF(nLl) = fin;
        llN(nLl) = n;
        llC(nLl) = k + 1;
        l = amFunI(k + 1);
        fin = amFunF(k + 1);
      endif;
    elseif o = 44 or o = 137;            // FDEF; IDEF no hace falta: son instrucciones que no hay
      k = amSaca();
      if o = 44;
        if k < 0 or k >= AM_FUN;
          amMal = *on;
          return;
        endif;
        amFunI(k + 1) = l;
        amFunF(k + 1) = fin;
      endif;
      dow l < fin;
        k = %int(fb(l));
        l += amLargo(l);
        amPasos += 1;
        if k = 45;
          leave;
        endif;
      enddo;
    elseif o = 45;                       // ENDF
      if nLl = 0;
        amMal = *on;
        return;
      endif;
      llN(nLl) -= 1;
      if llN(nLl) > 0;
        l = amFunI(llC(nLl));
      else;
        l = llP(nLl);
        fin = llF(nLl);
        nLl -= 1;
      endif;
    elseif o = 46 or o = 47;             // MDAP
      a = amSaca();
      i = amSitio(amZ0 : a);
      d = 0;
      if o = 47;
        d = amCur(i);
        d = amRedondea(d) - d;
      endif;
      amMueve(i : d);
      amR0 = a;
      amR1 = a;
    elseif o = 48 or o = 49;             // IUP
      amAcomoda(o = 49);
      amPasos += amHay;
    elseif o >= 50 and o <= 55;          // SHP, SHC, SHZ
      if %bitand(o : 1) = 1;
        t = amZ0;
        j = amSitio(amZ0 : amR1);
      else;
        t = amZ1;
        j = amSitio(amZ1 : amR2);
      endif;
      v = amProy(amX(j) - amOx(j) : amY(j) - amOy(j)) / amFP();
      if o < 52;
        dow amBucle > 0 and not amMal;
          amCorreP(amSitio(amZ2 : amSaca()) : v * amFx : v * amFy : *on);
          amBucle -= 1;
          amPasos += 1;
        enddo;
        amBucle = 1;
      else;
        a = 0;
        b = %si(amZ2 = 1 : amHay - 4 : AM_PT - 8) - 1;
        k = amSaca();
        if o < 54;
          if k < 0 or amBaseC + k + 1 > amNC;
            amMal = *on;
            return;
          endif;
          if k > 0;
            a = amFin(amBaseC + k) - amBase + 1;
          endif;
          b = amFin(amBaseC + k + 1) - amBase;
        endif;
        amPasos += %max(0 : b - a);
        for k = a to b;
          i = amSitio(amZ2 : k);
          if i <> j;
            amCorreP(i : v * amFx : v * amFy : o < 54);
          endif;
        endfor;
      endif;
    elseif o = 56;                       // SHPIX
      d = amSaca();
      dow amBucle > 0 and not amMal;
        amCorreP(amSitio(amZ2 : amSaca()) : d * amFx : d * amFy : *on);
        amBucle -= 1;
        amPasos += 1;
      enddo;
      amBucle = 1;
    elseif o = 57;                       // IP
      i = amSitio(amZ0 : amR1);
      j = amSitio(amZ1 : amR2);
      u = amRestaO(j : i);
      v = amResta(j : i);
      dow amBucle > 0 and not amMal;
        k = amSitio(amZ2 : amSaca());
        w = amRestaO(k : i);
        if u <> 0;
          w = w * v / u;
        endif;
        amMueve(k : amEntero(w) - amResta(k : i));
        amBucle -= 1;
        amPasos += 1;
      enddo;
      amBucle = 1;
    elseif o = 58 or o = 59;             // MSIRP
      d = amSaca();
      a = amSaca();
      i = amSitio(amZ1 : a);
      j = amSitio(amZ0 : amR0);
      if amZ1 = 0;
        v = d / amFP();
        amOx(i) = amOx(j) + amEntero(v * amFx);
        amOy(i) = amOy(j) + amEntero(v * amFy);
        amCopiaO(i);
      endif;
      amMueve(i : d - amResta(i : j));
      amR1 = amR0;
      amR2 = a;
      if o = 59;
        amR0 = a;
      endif;
    elseif o = 60;                       // ALIGNRP
      j = amSitio(amZ0 : amR0);
      dow amBucle > 0 and not amMal;
        i = amSitio(amZ1 : amSaca());
        amMueve(i : -amResta(i : j));
        amBucle -= 1;
        amPasos += 1;
      enddo;
      amBucle = 1;
    elseif o = 62 or o = 63;             // MIAP
      n = amSaca();
      a = amSaca();
      if n < 0 or n >= amNCvt;
        amMal = *on;
        return;
      endif;
      i = amSitio(amZ0 : a);
      d = amCvt(n + 1);
      if amZ0 = 0;
        amOx(i) = amEntero(d * amFx);
        amOy(i) = amEntero(d * amFy);
        amCopiaO(i);
      endif;
      b = amCur(i);
      if o = 63;
        if %abs(d - b) > amMinD(AG_CORTE);
          d = b;
        endif;
        d = amRedondea(d);
      endif;
      amMueve(i : d - b);
      amR0 = a;
      amR1 = a;
    elseif o = 66;                       // WS, RS
      a = amSaca();
      k = amSaca();
      if k < 0 or k >= AM_MEM;
        amMal = *on;
        return;
      endif;
      amMem(k + 1) = a;
    elseif o = 67;
      k = amSaca();
      amPon(%si(k >= 0 and k < AM_MEM : amMem(%max(%min(k : AM_MEM - 1) : 0) + 1) : 0));
    elseif o = 68 or o = 112;            // WCVTP, WCVTF
      a = amSaca();
      n = amSaca();
      if n < 0 or n >= amNCvt;
        amMal = *on;
        return;
      endif;
      amCvt(n + 1) = a * %si(o = 112 : 64 : 1);
    elseif o = 69;                       // RCVT
      n = amSaca();
      amPon(%si(n >= 0 and n < amNCvt : amCvt(%max(%min(n : AM_CVT - 1) : 0) + 1) : 0));
    elseif o = 70;                       // GC
      amPon(amCur(amSitio(amZ2 : amSaca())));
    elseif o = 71;
      i = amSitio(amZ2 : amSaca());
      amPon(amDoble(amOx(i) : amOy(i)));
    elseif o = 72;                       // SCFS
      d = amSaca();
      i = amSitio(amZ2 : amSaca());
      amMueve(i : d - amCur(i));
      if amZ2 = 0;
        amOx(i) = amX(i);
        amOy(i) = amY(i);
      endif;
    elseif o = 73 or o = 74;             // MD
      j = amSitio(amZ1 : amSaca());
      i = amSitio(amZ0 : amSaca());
      amPon(%si(o = 73 : amResta(i : j) : amRestaO(i : j)));
    elseif o = 75 or o = 76;             // MPPEM, MPS
      amPon(%si(o = 75 : amUpm : amUpm * 64));
    elseif o = 77;                       // FLIPON, FLIPOFF
      amMinD(AG_VOLT) = 1;
    elseif o = 78;
      amMinD(AG_VOLT) = 0;
    elseif o >= 80 and o <= 85;          // comparaciones
      b = amSaca();
      a = amSaca();
      if o = 80;
        k = %si(a < b : 1 : 0);
      elseif o = 81;
        k = %si(a <= b : 1 : 0);
      elseif o = 82;
        k = %si(a > b : 1 : 0);
      elseif o = 83;
        k = %si(a >= b : 1 : 0);
      elseif o = 84;
        k = %si(a = b : 1 : 0);
      else;
        k = %si(a <> b : 1 : 0);
      endif;
      amPon(k);
    elseif o = 86 or o = 87;             // ODD, EVEN
      a = %bitand(%shr(amRedondea(amSaca()) : 6) : 1);
      amPon(%si(o = 86 : a : 1 - a));
    elseif o = 90;                       // AND, OR, NOT
      b = amSaca();
      a = amSaca();
      amPon(%si(a <> 0 and b <> 0 : 1 : 0));
    elseif o = 91;
      b = amSaca();
      a = amSaca();
      amPon(%si(a <> 0 or b <> 0 : 1 : 0));
    elseif o = 92;
      amPon(%si(amSaca() = 0 : 1 : 0));
    elseif o = 93 or o = 113 or o = 114 or (o >= 115 and o <= 117);     // DELTAP y DELTAC: retoques de tamanos pequenos
      n = amSaca();
      amP = %max(0 : amP - 2 * %max(0 : %min(n : AM_PILA)));
    elseif o = 94 or o = 95 or o = 126 or o = 127 or o = 133 or o = 141 or o = 79;   // SDB, SDS, SANGW, AA, SCANCTRL, SCANTYPE, DEBUG
      a = amSaca();
    elseif o = 96;                       // cuentas
      b = amSaca();
      amPon(aEnt64(amSaca()) + b);
    elseif o = 97;
      b = amSaca();
      amPon(aEnt64(amSaca()) - b);
    elseif o = 98;
      b = amSaca();
      a = amSaca();
      if b = 0;
        amMal = *on;
        return;
      endif;
      amPon(%div(aEnt64(a) * 64 : b));
    elseif o = 99;
      b = amSaca();
      amPon(amEntero(amSaca() * (b / 64.0)));
    elseif o = 100;
      amPon(%abs(amSaca()));
    elseif o = 101;
      amPon(-amSaca());
    elseif o = 102;
      amPon(%bitand(amSaca() : -64));
    elseif o = 103;
      amPon(%bitand(amSaca() + 63 : -64));
    elseif o >= 104 and o <= 107;        // ROUND
      amPon(amRedondea(amSaca()));
    elseif o >= 108 and o <= 111;        // NROUND: tal cual
    elseif o = 128;                      // FLIPPT, FLIPRGON, FLIPRGOFF
      dow amBucle > 0 and not amMal;
        i = amSitio(1 : amSaca());
        amMar(i) = %bitxor(amMar(i) : 1);
        amBucle -= 1;
        amPasos += 1;
      enddo;
      amBucle = 1;
    elseif o = 129 or o = 130;
      b = amSaca();
      a = amSaca();
      if a < 0 or b >= amHay;
        amMal = *on;
        return;
      endif;
      amPasos += %max(0 : b - a);
      for k = a to b;
        i = amSitio(1 : k);
        amMar(i) = %bitor(%bitand(amMar(i) : 254) : 130 - o);
      endfor;
    elseif o = 134 or o = 135;           // SDPVTL
      a = amSaca();
      b = amSaca();
      i = amSitio(amZ1 : b);
      j = amSitio(amZ2 : a);
      amUnitario(amOx(i) - amOx(j) : amOy(i) - amOy(j) : o = 135 : amDx : amDy);
      amUnitario(amX(i) - amX(j) : amY(i) - amY(j) : o = 135 : amPx : amPy);
    elseif o = 136;                      // GETINFO: la version
      a = amSaca();
      amPon(%si(%bitand(a : 1) = 1 : 35 : 0));
    elseif o = 139;                      // MAX, MIN
      b = amSaca();
      amPon(%max(amSaca() : b));
    elseif o = 140;
      b = amSaca();
      amPon(%min(amSaca() : b));
    elseif o = 142;                      // INSTCTRL
      k = amSaca();
      a = amSaca();
      if k = 1 or k = 2;
        amNo = %bitor(%bitand(amNo : 3 - k) : %si(a <> 0 : k : 0));
      endif;
    else;                              // no existe
      amMal = *on;
      return;
    endif;
    if l < 0;
      amMal = *on;
      return;
    endif;
    p = l;
  enddo;
end-proc;

dcl-proc amCorreP;           // mueve un punto (dx, dy), sin proyectar
  dcl-pi *n;
    i    int(10) value;
    dx   float(8) value;
    dy   float(8) value;
    toca ind value;
  end-pi;
  if amFx <> 0;
    amX(i) = amEntero(amX(i) + dx);
    amToca(i) = %bitor(amToca(i) : %si(toca : 1 : 0));
  endif;
  if amFy <> 0;
    amY(i) = amEntero(amY(i) + dy);
    amToca(i) = %bitor(amToca(i) : %si(toca : 2 : 0));
  endif;
end-proc;

// Hay que ejecutar los programas de la fuente activa? La primera vez, y al cambiar de fuente, corre fpgm y prep
dcl-proc amPrepara;
  dcl-pi *n ind;
  end-pi;
  dcl-s t int(20);
  dcl-s l int(20);
  dcl-s i int(10);
  if ft(X_FPGM) = 0;
    return *off;
  endif;
  if amDe = fA;
    return amVale;
  endif;
  amDe = fA;
  amVale = *off;
  amMal = *off;
  amPasos = 0;
  amNo = 0;
  t = ttTabla(0 : clave('head') : l);
  amUpm = %int(fw(t + 18));
  if t = 0 or amUpm < 16 or amUpm > 16384;
    return *off;
  endif;
  t = ttTabla(0 : clave('cvt ') : l);
  amNCvt = %int(%min(%div(l : 2) : AM_CVT));
  for i = 1 to amNCvt;
    amCvt(i) = %int(fs(t + 2 * (i - 1))) * 64;
  endfor;
  for i = 1 to AM_MEM;
    amMem(i) = 0;
  endfor;
  for i = 1 to AM_FUN;
    amFunF(i) = 0;
  endfor;
  for i = 1 to AM_PT;
    amOx(i) = 0;
    amOy(i) = 0;
    amX(i) = 0;
    amY(i) = 0;
    amToca(i) = 0;
  endfor;
  amHay = 0;
  amBase = 0;
  amP = 0;
  amInicial();
  amEjes();
  t = ttTabla(0 : clave('fpgm') : l);
  amCorre(t : %min(t + l : nFt));
  amP = 0;
  amEjes();
  t = ttTabla(0 : clave('prep') : l);
  if t > 0 and not amMal;
    amCorre(t : %min(t + l : nFt));
  endif;
  if %bitand(amNo : 2) <> 0;
    amInicial();
  endif;
  copia(%addr(amGs0) : %addr(amMinD) : 64);
  copia(%addr(amCvt0) : %addr(amCvt) : aEnt64(amNCvt) * 4);
  copia(%addr(amMem0) : %addr(amMem) : AM_MEM * 4);
  amVale = not amMal and %bitand(amNo : 1) = 0;
  return amVale;
end-proc;

// Lee el glifo gid detras de lo que hay en la zona 1 y ejecuta su programa. *off si algo no sale
dcl-proc amGlifo;
  dcl-pi *n ind;
    gid  int(20) value;
    prof int(10) value;
  end-pi;
  dcl-s o   int(20);
  dcl-s z   int(20);
  dcl-s nc  int(20);
  dcl-s np  int(20);
  dcl-s q   int(20);
  dcl-s pro int(20);                   // el programa y su largo
  dcl-s tam int(20) inz(0);
  dcl-s i   int(20);
  dcl-s k   int(20);
  dcl-s f   int(20);
  dcl-s fla int(20);
  dcl-s b0  int(10);
  dcl-s c0  int(10);
  dcl-s b1  int(10);
  dcl-s v   int(20);
  dcl-s w   int(20);
  dcl-s m   float(8) dim(4);
  dcl-s x   float(8);
  dcl-s y   float(8);
  gPasos += 1;
  if gid < 0 or gid >= foNG(fA) or prof > 8 or gPasos > 500;
    return *off;
  endif;
  if ft(X_LOCL) <> 0;
    o = fl(ft(X_LOCA) + 4 * gid);
    z = fl(ft(X_LOCA) + 4 * gid + 4);
  else;
    o = 2 * fw(ft(X_LOCA) + 2 * gid);
    z = 2 * fw(ft(X_LOCA) + 2 * gid + 2);
  endif;
  if z = o;
    return *on;
  endif;
  o += ft(X_GLYF);
  nc = fs(o);
  b0 = amNP;
  c0 = amNC;
  if nc < 0;                           // compuesto
    q = o + 10;
    dow *on;
      fla = fw(q);
      b1 = amNP;
      if not amGlifo(fw(q + 2) : prof + 1);
        return *off;
      endif;
      q += 4;
      if %bitand(fla : 1) <> 0;
        v = fs(q);
        w = fs(q + 2);
        q += 4;
      else;
        v = fb(q);
        w = fb(q + 1);
        v -= %si(v > 127 : 256 : 0);
        w -= %si(w > 127 : 256 : 0);
        q += 2;
      endif;
      m(1) = 1;
      m(2) = 0;
      m(3) = 0;
      m(4) = 1;
      if %bitand(fla : 8) <> 0;
        m(1) = fs(q) / 16384.0;
        m(4) = m(1);
        q += 2;
      elseif %bitand(fla : 64) <> 0;
        m(1) = fs(q) / 16384.0;
        m(4) = fs(q + 2) / 16384.0;
        q += 4;
      elseif %bitand(fla : 128) <> 0;
        m(1) = fs(q) / 16384.0;
        m(2) = fs(q + 2) / 16384.0;
        m(3) = fs(q + 4) / 16384.0;
        m(4) = fs(q + 6) / 16384.0;
        q += 8;
      endif;
      if %bitand(fla : 200) <> 0;
        for i = AM_PT + b1 + 1 to AM_PT + amNP;
          x = amX(i);
          y = amY(i);
          amX(i) = amEntero(x * m(1) + y * m(3));
          amY(i) = amEntero(x * m(2) + y * m(4));
        endfor;
      endif;
      if %bitand(fla : 2) <> 0;        // un desplazamiento, o dos puntos que tienen que caer juntos
        v *= 64;
        w *= 64;
      else;
        v = %bitand(v : 65535);
        w = %bitand(w : 65535);
        if v >= b1 - b0 or w >= amNP - b1;
          return *off;
        endif;
        k = AM_PT + b1 + w + 1;
        i = AM_PT + b0 + v + 1;
        v = amX(i) - amX(k);
        w = amY(i) - amY(k);
      endif;
      for i = AM_PT + b1 + 1 to AM_PT + amNP;
        amX(i) = amX(i) + v;
        amY(i) = amY(i) + w;
      endfor;
      if %bitand(fla : 32) = 0 or q >= nFt;
        leave;
      endif;
    enddo;
    if %bitand(fla : 256) <> 0;
      tam = fw(q);
      pro = q + 2;
    endif;
    np = amNP - b0;
  elseif nc = 0;
    return *on;
  else;
    np = fw(o + 10 + 2 * (nc - 1)) + 1;
    if b0 + np + 4 > AM_PT or c0 + nc > AM_PT;
      return *off;
    endif;
    for i = 0 to nc - 1;
      k = fw(o + 10 + 2 * i);
      if k >= np or (i > 0 and b0 + k < amFin(c0 + %max(i : 1)));
        return *off;
      endif;
      amFin(c0 + i + 1) = b0 + %int(k);
    endfor;
    q = o + 10 + 2 * nc;
    tam = fw(q);
    pro = q + 2;
    q = pro + tam;
    i = 1;
    dow i <= np;
      f = fb(q);
      q += 1;
      k = 1;
      if %bitand(f : 8) <> 0;
        k = 1 + fb(q);
        q += 1;
      endif;
      dow k > 0 and i <= np;
        amMar(AM_PT + b0 + i) = f;
        i += 1;
        k -= 1;
      enddo;
    enddo;
    v = 0;
    for i = AM_PT + b0 + 1 to AM_PT + b0 + np;
      f = amMar(i);
      if %bitand(f : 2) <> 0;
        v += %si(%bitand(f : 16) <> 0 : fb(q) : -fb(q));
        q += 1;
      elseif %bitand(f : 16) = 0;
        v += fs(q);
        q += 2;
      endif;
      amX(i) = v * 64;
    endfor;
    v = 0;
    for i = AM_PT + b0 + 1 to AM_PT + b0 + np;
      f = amMar(i);
      if %bitand(f : 4) <> 0;
        v += %si(%bitand(f : 32) <> 0 : fb(q) : -fb(q));
        q += 1;
      elseif %bitand(f : 32) = 0;
        v += fs(q);
        q += 2;
      endif;
      amY(i) = v * 64;
    endfor;
    amNP = b0 + %int(np);
    amNC = c0 + %int(nc);
  endif;
  if tam <= 0;
    return *on;
  endif;
  if amNP + 4 > AM_PT;
    return *off;
  endif;
  // detras, los cuatro puntos de las medidas: el origen, el avance, y arriba y abajo
  for i = AM_PT + amNP + 1 to AM_PT + amNP + 4;
    amX(i) = 0;
    amY(i) = 0;
  endfor;
  k = %min(gid : %max(ft(X_NHM) : 1) - 1);
  if ft(X_HMTX) > 0;
    v = fs(ft(X_HMTX) + 4 * k + 2);
    if gid > k;
      v = fs(ft(X_HMTX) + 4 * (k + 1) + 2 * (gid - k - 1));
    endif;
    v = fs(o + 2) - v;
    amX(AM_PT + amNP + 1) = v * 64;
    amX(AM_PT + amNP + 2) = (v + fw(ft(X_HMTX) + 4 * k)) * 64;
  endif;
  amBase = b0;
  amBaseC = c0;
  amHay = %int(np) + 4;
  for i = AM_PT + b0 + 1 to AM_PT + b0 + amHay;
    amOx(i) = amX(i);
    amOy(i) = amY(i);
    amToca(i) = 0;
  endfor;
  copia(%addr(amMinD) : %addr(amGs0) : 64);
  copia(%addr(amCvt) : %addr(amCvt0) : aEnt64(amNCvt) * 4);
  copia(%addr(amMem) : %addr(amMem0) : AM_MEM * 4);
  amP = 0;
  amEjes();
  amMal = *off;
  amCorre(pro : %min(pro + tam : nFt));
  return not amMal;
end-proc;

// El contorno del glifo con su programa ejecutado. *off, sin dibujar nada, si no es de esas fuentes o algo no sale
dcl-proc amContorno;
  dcl-pi *n ind;
    gid int(20) value;
  end-pi;
  dcl-s pB pointer;
  dcl-s x  float(8) dim(1) based(pB);
  dcl-s i  int(20);
  dcl-s a  int(20);
  if not amPrepara();
    return *off;
  endif;
  amNP = 0;
  amNC = 0;
  amPasos = 0;
  gPasos = 0;
  if not amGlifo(gid : 0);
    gPasos = 0;
    if amPasos > AM_TOPE;              // uno que no acaba: que no haga perder el tiempo en los demas
      amVale = *off;
    endif;
    return *off;
  endif;
  pB = reserva(aEnt64(amNP + 1) * 16);
  if pB = *null;
    return *off;
  endif;
  for i = 1 to amNP;
    x(i) = amX(AM_PT + i) / 64.0;
    x(amNP + i) = amY(AM_PT + i) / 64.0;
  endfor;
  a = 1;
  for i = 1 to amNC;
    ttContorno(%addr(amMar) + AM_PT : pB : pB + aEnt64(amNP) * 8 : a : amFin(i) + 1);
    a = amFin(i) + 2;
  endfor;
  libera(pB);
  return *on;
end-proc;
