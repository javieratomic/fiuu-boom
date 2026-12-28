**FREE
// Fiuu-Boom: JPEG 2000 (JPXDecode), segun ITU-T T.800: cajas de JP2, teselas, paquetes (tier 2), planos de bits con el
// decodificador MQ (tier 1), ondiculas 5/3 y 9/7 y color. Las teselas pequenas van por lotes: se leen los paquetes de
// todas, y los bloques de codigo y las ondiculas del lote se reparten entre hilos de una vez. Si la imagen se va a pintar
// pequena, se dejan sin abrir las resoluciones que sobran (jxSobra).

dcl-c JX_PAR   160;          // enteros por componente: parametros de codificacion y cuantizacion
dcl-c JX_CB    12;           // por bloque de codigo
dcl-c JX_BA    12;           // por banda
dcl-c JX_RE    12;           // por resolucion
dcl-c JX_PR    8;            // por precinto y banda
dcl-c JX_MAXN  16777216;     // bloques o precintos por tesela, como mucho
dcl-c JX_COMPS 64;
dcl-c JX_LOTE  64;           // teselas por lote, como mucho
dcl-c JX_CHICA 600000;       // muestras por componente de una tesela que va en lote
dcl-c JX_CABE  8000000;      // y todas las de un lote
dcl-c JX_SEGUIDOS 4;         // componentes que se escriben ya seguidos: con mas, dar esos saltos cuesta mas que juntarlos luego
dcl-c JX_TABLAS 1000000;     // y lo que ocupan sus tablas: si no caben en la cache, cada tesela las trae de la memoria
dcl-c JX_GUARDA 262144;      // bytes: el bloque de una tesela que pase de aqui no se guarda para otra

// Lo que dejan cargado para quien pinta la imagen
dcl-s jxHay    ind;          // la ultima imagen era JPEG 2000
dcl-s jxBits   int(10);      // y los bits de su primer componente
dcl-s jxIndice ind;          // el PDF ya le pone paleta: no se usa la de dentro
dcl-s jxPaleta ind;          // sus muestras son numeros de color, y entre dos no hay medias: se abre entera
dcl-s jxAlfa   pointer;      // canal de opacidad, si lo tiene (hay que liberarlo)
dcl-s imPxW    float(8);     // pixeles de la pagina que ocupa la imagen que se esta cargando; 0 = no se sabe
dcl-s imPxH    float(8);
dcl-s jxSobra  int(10);      // cuantas veces se puede partir por dos sin que se note, segun ese tamano
dcl-s jxQuita  int(10);      // y cuantas se ha partido

dcl-s jxE      pointer;      // datos
dcl-s jxN      int(20);
dcl-s jxX1     int(20);      // rejilla de referencia: imagen y teselas
dcl-s jxY1     int(20);
dcl-s jxX0     int(20);
dcl-s jxY0     int(20);
dcl-s jxTW     int(20);
dcl-s jxTH     int(20);
dcl-s jxTX0    int(20);
dcl-s jxTY0    int(20);
dcl-s jxNC     int(10);
dcl-s jxPre    int(10) dim(JX_COMPS);      // bits, con signo, y separacion de las muestras
dcl-s jxSig    int(10) dim(JX_COMPS);
dcl-s jxDX     int(10) dim(JX_COMPS);
dcl-s jxDY     int(10) dim(JX_COMPS);
dcl-s jxPlano  pointer dim(JX_COMPS);      // muestras de 8 bits de cada componente, ya enteros
dcl-s jxSimple ind;                        // el JP2 no trae paleta ni dice nada de los canales
dcl-s jxDirecto ind;                       // los componentes van seguidos en fSal desde el principio, sin planos: jxPlano apunta a
dcl-s jxPaso   int(10);                    // la primera de cada uno. Bytes de una muestra a la siguiente
dcl-s jxPW     int(20) dim(JX_COMPS);
dcl-s jxPH     int(20) dim(JX_COMPS);
dcl-s jxPX     int(20) dim(JX_COMPS);
dcl-s jxPY     int(20) dim(JX_COMPS);
dcl-s jxOrden  int(10) dim(8);             // de la tesela: sop+eph, progresion, capas, mct
dcl-s jxOrdenG int(10) dim(8);             // y de la cabecera general
dcl-s jxPar    pointer;                    // parametros por componente: los de la tesela
dcl-s jxParG   pointer;                    // y los generales
dcl-s jxPoc    int(10) dim(384);           // cambios de progresion: 6 numeros cada uno
dcl-s jxNPoc   int(10);
dcl-s jxNPocG  int(10);
dcl-s jxPocT   ind;                        // la tesela ya ha traido alguno

// La tesela que se esta leyendo
dcl-s jxD      pointer;                    // sus paquetes, seguidos
dcl-s jxCapD   int(20);
dcl-s jxDN     int(20);
dcl-s jxDP     int(20);
dcl-s jxBuf    int(10);                    // lector de bits de las cabeceras
dcl-s jxBN     int(10);
dcl-s jxCb     pointer;
dcl-s jxNCb    int(20);
dcl-s jxCapCb  int(20);
dcl-s jxPb     pointer;
dcl-s jxNPb    int(20);
dcl-s jxCapPb  int(20);
dcl-s jxNod    pointer;                    // nodos de los arboles de etiquetas: padre, valor, minimo
dcl-s jxNNod   int(20);
dcl-s jxCapNod int(20);
dcl-s jxTro    pointer;                    // trozos de datos: siguiente, donde, largo, pasadas, empieza segmento
dcl-s jxNTro   int(20);
dcl-s jxCapTro int(20);
dcl-s jxNR     int(10);                    // resoluciones por componente en las tablas: las del que mas tiene
dcl-s jxRe     pointer;                    // resoluciones: jxNR por componente
dcl-s jxBa     pointer;                    // bandas: 4 por resolucion (1 a 3)
dcl-s jxSte    pointer;                    // float(4): paso de cada banda
dcl-s jxMal    ind;

// Las teselas del lote, ya leidas: aqui solo leen los hilos. Lo que va por componente, seguido: el c de la tesela t en
// (t - 1) * JX_COMPS + c, los dos desde 1
dcl-s jzN      int(10);
dcl-s jzPar    pointer dim(JX_LOTE);
dcl-s jzRe     pointer dim(JX_LOTE);
dcl-s jzBa     pointer dim(JX_LOTE);
dcl-s jzSte    pointer dim(JX_LOTE);
dcl-s jzCb     pointer dim(JX_LOTE);
dcl-s jzTro    pointer dim(JX_LOTE);
dcl-s jzD      pointer dim(JX_LOTE);
dcl-s jzNR     int(10) dim(JX_LOTE);
// Esos bloques no se sueltan con la tesela: la que tenga luego ese numero escribe encima. Pedirlos cada vez costaba mas que
// leerla, si son miles y pequenas. Lo que cabe en cada uno: componentes por resoluciones, bloques, trozos y bytes
dcl-s jzCapR   int(20) dim(JX_LOTE);
dcl-s jzCapCb  int(20) dim(JX_LOTE);
dcl-s jzCapTro int(20) dim(JX_LOTE);
dcl-s jzCapD   int(20) dim(JX_LOTE);
dcl-s jzMezcla ind dim(JX_LOTE);           // los tres primeros componentes van mezclados
dcl-s jzCoef   pointer dim(4096);          // coeficientes: int(10) o float(4), en jxMont
dcl-s jxMont   pointer;                    // los de todo el lote. Se queda de una imagen a otra: estrenarlo cuesta mas que leer
dcl-s jxCapMo  int(20);                    // muchas de ellas. Sitio que tiene, y lo que lleva puesto, en muestras
dcl-s jxNMo    int(20);
dcl-s jxCeros  ind;                        // es de los que no se guardan: viene del sistema ya a cero
dcl-s jzCW     int(20) dim(4096);
dcl-s jzCH     int(20) dim(4096);
dcl-s jzFaltan int(10) dim(JX_LOTE);       // componentes por acabar, con su cierre
dcl-s jzCierre int(20) dim(16);
dcl-s jzMX     int(20) dim(4096);          // esquina de la tesela en el plano del componente
dcl-s jzMY     int(20) dim(4096);

// Trabajo repartido (filas.rpgle)
dcl-s jxTComp  int(10);                    // el primer componente de los que se reparten, y cuantas tareas tiene cada uno
dcl-s jxPor    int(20);
dcl-s jxTVan   int(10);                    // y cuantos componentes van juntos al sacar las muestras
dcl-s jxTRes   int(10);

// Tablas del decodificador MQ y de los contextos
dcl-s jxListo  ind;
dcl-s jxQe     uns(10) dim(94);
dcl-s jxNm     uns(3) dim(94);
dcl-s jxNl     uns(3) dim(94);
dcl-s jxZc     uns(3) dim(1024);           // contexto de significancia: 256 por orientacion
dcl-s jxSc     uns(3) dim(256);            // de signo: contexto y, en el bit 7, si se invierte

// ------------------------------------------------------------------ tablas

dcl-proc jxPrepara;
  dcl-s p   pointer;
  dcl-s c   uns(3) dim(1) based(p);
  dcl-s i   int(10);
  dcl-s j   int(10);
  dcl-s v   int(10);
  dcl-s q   int(10) dim(4);
  dcl-s k   int(10) inz(0);
  dcl-s hh  int(10);
  dcl-s vv  int(10);
  dcl-s dd  int(10);
  dcl-s o   int(10);
  dcl-s x   int(10);
  if jxListo;
    return;
  endif;
  jxListo = *on;
  // Qe, siguiente si acierta, siguiente si falla, y si cambia el simbolo mas probable (tabla C.2)
  p = '5601 01 01 1 3401 02 06 0 1801 03 09 0 0AC1 04 0C 0 0521 05 1D 0 0221 26 21 0 5601 07 06 1 5401 08 0E 0 ' +
      '4801 09 0E 0 3801 0A 0E 0 3001 0B 11 0 2401 0C 12 0 1C01 0D 14 0 1601 1D 15 0 5601 0F 0E 1 5401 10 0E 0 ' +
      '5101 11 0F 0 4801 12 10 0 3801 13 11 0 3401 14 12 0 3001 15 13 0 2801 16 13 0 2401 17 14 0 2201 18 15 0 ' +
      '1C01 19 16 0 1801 1A 17 0 1601 1B 18 0 1401 1C 19 0 1201 1D 1A 0 1101 1E 1B 0 0AC1 1F 1C 0 09C1 20 1D 0 ' +
      '08A1 21 1E 0 0521 22 1F 0 0441 23 20 0 02A1 24 21 0 0221 25 22 0 0141 26 23 0 0111 27 24 0 0085 28 25 0 ' +
      '0049 29 26 0 0025 2A 27 0 0015 2B 28 0 0009 2C 29 0 0005 2D 2A 0 0001 2D 2B 0 5601 2E 2E 0 ';
  for i = 0 to 46;
    for j = 1 to 4;
      v = 0;
      dow c(k + 1) <> 32;
        v = v * 16 + hexa(c(k + 1));
        k += 1;
      enddo;
      k += 1;
      q(j) = v;
    endfor;
    for j = 0 to 1;
      jxQe(2 * i + j + 1) = q(1);
      jxNm(2 * i + j + 1) = 2 * q(2) + j;
      jxNl(2 * i + j + 1) = 2 * q(3) + %bitxor(j : q(4));
    endfor;
  endfor;
  // vecinos: 1 NE, 2 SE, 4 SO, 8 NO, 16 N, 32 E, 64 S, 128 O
  for i = 0 to 255;
    dd = %bits(%bitand(i : 15));
    vv = %bits(%bitand(i : 80));
    hh = %bits(%bitand(i : 160));
    for o = 0 to 3;                        // 0 LL, 1 HL, 2 LH, 3 HH
      if o = 3;
        x = hh + vv;
        if dd >= 3;
          v = 8;
        elseif dd = 2;
          v = %si(x >= 1 : 7 : 6);
        elseif dd = 1;
          v = 3 + %min(x : 2);
        else;
          v = %min(x : 2);
        endif;
      else;
        j = %si(o = 1 : vv : hh);
        x = %si(o = 1 : hh : vv);
        if j = 2;
          v = 8;
        elseif j = 1;
          v = %si(x >= 1 : 7 : %si(dd >= 1 : 6 : 5));
        elseif x > 0;
          v = 2 + x;
        else;
          v = %min(dd : 2);
        endif;
      endif;
      jxZc(o * 256 + i + 1) = v;
    endfor;
    // signo: 1 N, 2 E, 4 S, 8 O significativos y, 16 veces mas, negativos
    vv = jxSigno(i : 1) + jxSigno(i : 4);
    hh = jxSigno(i : 2) + jxSigno(i : 8);
    vv = %max(-1 : %min(1 : vv));
    hh = %max(-1 : %min(1 : hh));
    x = 0;
    if hh < 0 or (hh = 0 and vv < 0);
      x = 128;
      hh = -hh;
      vv = -vv;
    endif;
    jxSc(i + 1) = x + %si(hh = 1 : 12 + vv : 9 + vv);
  endfor;
end-proc;

dcl-proc jxSigno;
  dcl-pi *n int(10);
    i int(10) value;
    b int(10) value;
  end-pi;
  if %bitand(i : b) = 0;
    return 0;
  endif;
  return %si(%bitand(i : 16 * b) <> 0 : -1 : 1);
end-proc;

// ------------------------------------------------------------------ utiles

dcl-proc jx1;                              // byte del fichero; fuera, 0
  dcl-pi *n int(20);
    o int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(jxE);
  if o < 0 or o >= jxN;
    return 0;
  endif;
  return b(o + 1);
end-proc;

dcl-proc jx2;
  dcl-pi *n int(20);
    o int(20) value;
  end-pi;
  return jx1(o) * 256 + jx1(o + 1);
end-proc;

dcl-proc jx4;
  dcl-pi *n int(20);
    o int(20) value;
  end-pi;
  return jx2(o) * 65536 + jx2(o + 2);
end-proc;

dcl-proc jxSube;                           // a / b hacia arriba, con a >= 0
  dcl-pi *n int(20);
    a int(20) value;
    b int(20) value;
  end-pi;
  return %div(a + b - 1 : b);
end-proc;

dcl-proc jxSube2;                          // a / 2^k hacia arriba, con cualquier signo
  dcl-pi *n int(20);
    a int(20) value;
    k int(10) value;
  end-pi;
  dcl-s uno int(20) inz(1);
  return %shr(a + %shl(uno : k) - 1 : k);
end-proc;

// Sitio para n elementos mas en una tabla que crece; *off si no hay memoria o son demasiados
dcl-proc jxCrece;
  dcl-pi *n ind;
    p    pointer;
    cap  int(20);
    hay  int(20) value;
    mas  int(20) value;
    tam  int(10) value;                    // bytes de cada elemento
  end-pi;
  dcl-s q pointer;
  dcl-s n int(20);
  if hay + mas <= cap;
    return *on;
  endif;
  if hay + mas > 4 * JX_MAXN;
    return *off;
  endif;
  n = %max(1024 : (hay + mas) * 2);
  q = amplia(p : n * tam);
  if q = *null;
    return *off;
  endif;
  p = q;
  cap = n;
  return *on;
end-proc;

// ------------------------------------------------------------------ cabeceras

// Parametros de codificacion (SPcod o SPcoc) desde q, para el componente c
dcl-proc jxCodifica;
  dcl-pi *n;
    q    int(20) value;
    c    int(10) value;
    conP ind value;                        // con tamanos de precinto
  end-pi;
  dcl-s p pointer;
  dcl-s a int(10) dim(JX_PAR) based(p);
  dcl-s i int(10);
  p = jxPar + c * JX_PAR * 4;
  a(1) = jx1(q);                           // niveles
  a(2) = %bitand(jx1(q + 1) : 15) + 2;     // lados del bloque de codigo
  a(3) = %bitand(jx1(q + 2) : 15) + 2;
  a(4) = jx1(q + 3);                       // estilo
  a(5) = jx1(q + 4);                       // 0 = 9/7, 1 = 5/3
  for i = 0 to 32;
    a(10 + i) = 255;
    if conP;
      a(10 + i) = jx1(q + 5 + i);
    endif;
  endfor;
  if a(1) > 32 or a(2) > 10 or a(3) > 10 or a(2) + a(3) > 12 or a(5) > 1 or %bitand(a(4) : 192) <> 0;
    jxMal = *on;
    a(1) = 0;
  endif;
end-proc;

dcl-proc jxCuantiza;                       // QCD o QCC: l bytes desde q, para el componente c
  dcl-pi *n;
    q int(20) value;
    l int(20) value;
    c int(10) value;
  end-pi;
  dcl-s p pointer;
  dcl-s a int(10) dim(JX_PAR) based(p);
  dcl-s i int(10);
  dcl-s n int(10);
  p = jxPar + c * JX_PAR * 4;
  a(7) = %bitand(jx1(q) : 31);
  a(8) = %shr(jx1(q) : 5);
  n = %si(a(7) = 0 : 1 : 2);
  for i = 0 to 96;                         // exponente * 2048 + mantisa
    a(43 + i) = 0;
    if 1 + (i + 1) * n <= l;
      a(43 + i) = %si(n = 1 : %shr(jx1(q + 1 + i) : 3) * 2048 : jx2(q + 1 + 2 * i));
    endif;
  endfor;
end-proc;

// Los marcadores desde q hasta el SOT o el SOD, que devuelve sin pasarlo; -1 si no llega
dcl-proc jxCabecera;
  dcl-pi *n int(20);
    q     int(20) value;
    tesela ind value;
  end-pi;
  dcl-s m  int(20);
  dcl-s l  int(20);
  dcl-s c  int(10);
  dcl-s w  int(10);
  dcl-s i  int(10);
  dcl-s p  pointer;
  dcl-s a  int(10) dim(JX_PAR) based(p);
  dcl-s nv int(10);
  nv = %si(tesela : 2 : 1);                // quien manda: lo de la tesela, y lo de un componente
  w = %si(jxNC < 257 : 1 : 2);
  dow q + 1 < jxN;
    m = jx2(q);
    if m = 65424 or m = 65427 or m = 65497;     // SOT, SOD, EOC
      return q;
    elseif m < 65280;
      return -1;
    endif;
    l = jx2(q + 2);
    if l < 2;
      return -1;
    endif;
    if m = 65362;                          // COD
      jxOrden(1) = jx1(q + 4);
      jxOrden(2) = jx1(q + 5);
      jxOrden(3) = jx2(q + 6);
      jxOrden(4) = jx1(q + 8);
      for c = 0 to jxNC - 1;
        p = jxPar + c * JX_PAR * 4;
        if a(150) < nv;
          jxCodifica(q + 9 : c : %bitand(jx1(q + 4) : 1) <> 0);
        endif;
      endfor;
    elseif m = 65363;                      // COC
      c = jx1(q + 4);
      if w = 2;
        c = jx2(q + 4);
      endif;
      if c < jxNC;
        jxCodifica(q + 5 + w : c : %bitand(jx1(q + 4 + w) : 1) <> 0);
        p = jxPar + c * JX_PAR * 4;
        a(150) = nv;
      endif;
    elseif m = 65372;                      // QCD
      for c = 0 to jxNC - 1;
        p = jxPar + c * JX_PAR * 4;
        if a(151) < nv;
          jxCuantiza(q + 4 : l - 2 : c);
        endif;
      endfor;
    elseif m = 65373;                      // QCC
      c = jx1(q + 4);
      if w = 2;
        c = jx2(q + 4);
      endif;
      if c < jxNC;
        jxCuantiza(q + 4 + w : l - 2 - w : c);
        p = jxPar + c * JX_PAR * 4;
        a(151) = nv;
      endif;
    elseif m = 65374;                      // RGN: region de interes, por desplazamiento
      c = jx1(q + 4);
      if w = 2;
        c = jx2(q + 4);
      endif;
      if c < jxNC;
        p = jxPar + c * JX_PAR * 4;
        a(9) = jx1(q + 5 + w);
      endif;
    elseif m = 65375;                      // POC
      if tesela and not jxPocT;
        jxPocT = *on;
        jxNPoc = 0;                        // las de la tesela, en todos sus trozos, sustituyen a las generales
      endif;
      for i = 0 to %int(%div(l - 2 : 5 + 2 * w)) - 1;
        if jxNPoc < 64;
          c = 4 + i * (5 + 2 * w);
          jxPoc(jxNPoc * 6 + 1) = jx1(q + c);
          jxPoc(jxNPoc * 6 + 2) = %si(w = 1 : jx1(q + c + 1) : jx2(q + c + 1));
          jxPoc(jxNPoc * 6 + 3) = jx2(q + c + 1 + w);
          jxPoc(jxNPoc * 6 + 4) = jx1(q + c + 3 + w);
          jxPoc(jxNPoc * 6 + 5) = %si(w = 1 : jx1(q + c + 4 + w) : jx2(q + c + 4 + w));
          if jxPoc(jxNPoc * 6 + 5) = 0;
            jxPoc(jxNPoc * 6 + 5) = 256;
          endif;
          jxPoc(jxNPoc * 6 + 6) = jx1(q + c + 4 + 2 * w);
          jxNPoc += 1;
        endif;
      endfor;
    elseif m = 65376 or m = 65377;         // PPM, PPT: cabeceras de paquete aparte
      jxMal = *on;
    endif;
    q += 2 + l;
  enddo;
  return -1;
end-proc;

// ------------------------------------------------------------------ paquetes (tier 2)

dcl-proc jxBit;                            // un bit de la cabecera de un paquete; tras un FF van 7
  dcl-pi *n int(10);
  end-pi;
  dcl-s b uns(3) dim(1) based(jxD);
  if jxBN = 0;
    jxBN = %si(jxBuf = 255 : 7 : 8);
    jxBuf = 0;
    if jxDP < jxDN;
      jxBuf = b(jxDP + 1);
    endif;
    jxDP += 1;
  endif;
  jxBN -= 1;
  return %bitand(%shr(jxBuf : jxBN) : 1);
end-proc;

dcl-proc jxBitsN;
  dcl-pi *n int(20);
    n int(10) value;
  end-pi;
  dcl-s v int(20) inz(0);
  dcl-s i int(10);
  for i = 1 to n;
    v = v * 2 + jxBit();
  endfor;
  return v;
end-proc;

// Crea un arbol de etiquetas de w x h hojas. Devuelve el primer nodo, o -1
dcl-proc jxArbol;
  dcl-pi *n int(20);
    w int(20) value;
    h int(20) value;
  end-pi;
  dcl-s n   int(10) dim(1) based(jxNod);
  dcl-s ini int(20);
  dcl-s o   int(20);
  dcl-s sig int(20);
  dcl-s x   int(20);
  dcl-s y   int(20);
  ini = jxNNod;
  dow *on;
    if not jxCrece(jxNod : jxCapNod : jxNNod : w * h : 12);
      return -1;
    endif;
    o = jxNNod;
    jxNNod += w * h;
    sig = jxNNod;
    for y = 0 to h - 1;
      for x = 0 to w - 1;
        n(3 * (o + y * w + x) + 1) = %int(sig + %div(y : 2) * %div(w + 1 : 2) + %div(x : 2));
        n(3 * (o + y * w + x) + 2) = 99999;
        n(3 * (o + y * w + x) + 3) = 0;
      endfor;
    endfor;
    if w * h <= 1;
      n(3 * o + 1) = -1;
      return ini;
    endif;
    w = %div(w + 1 : 2);
    h = %div(h + 1 : 2);
  enddo;
  return ini;
end-proc;

// Es el valor de esa hoja menor que el tope?
dcl-proc jxEtiqueta;
  dcl-pi *n ind;
    hoja int(20) value;
    tope int(10) value;
  end-pi;
  dcl-s n    int(10) dim(1) based(jxNod);
  dcl-s pila int(20) dim(40);
  dcl-s k    int(10) inz(0);
  dcl-s min1 int(10) inz(0);
  dcl-s o    int(20);
  o = hoja;
  dow o >= 0 and k < 40;
    k += 1;
    pila(k) = o;
    o = n(3 * o + 1);
  enddo;
  dow k > 0;
    o = 3 * pila(k);
    min1 = %max(min1 : n(o + 3));
    dow min1 < tope and min1 < n(o + 2);
      if jxBit() = 1;
        n(o + 2) = min1;
      else;
        min1 += 1;
      endif;
    enddo;
    n(o + 3) = min1;
    k -= 1;
  enddo;
  return n(3 * hoja + 2) < tope;
end-proc;

// Un paquete: la capa cual de un precinto. *off si se acaban los datos o no se entiende
dcl-proc jxPaquete;
  dcl-pi *n ind;
    c    int(10) value;
    r    int(10) value;
    k    int(20) value;                    // precinto dentro de la resolucion
    capa int(10) value;
  end-pi;
  dcl-s pR  pointer;
  dcl-s re  int(10) dim(JX_RE) based(pR);
  dcl-s pP  pointer;
  dcl-s pb  int(10) dim(JX_PR) based(pP);
  dcl-s pC  pointer;
  dcl-s cb  int(10) dim(JX_CB) based(pC);
  dcl-s tr  int(10) dim(1) based(jxTro);
  dcl-s d   uns(3) dim(1) based(jxD);
  dcl-s pA  pointer;
  dcl-s a   int(10) dim(JX_PAR) based(pA);
  dcl-s b   int(10);
  dcl-s i   int(20);
  dcl-s hay ind;
  dcl-s pas int(10);
  dcl-s tot int(10);
  dcl-s tope1 int(10);
  dcl-s m   int(10);
  dcl-s l   int(20);
  dcl-s lb  int(10);
  dcl-s ini int(20);
  dcl-s nue int(10);
  pR = jxRe + (c * jxNR + r) * JX_RE * 4;
  pA = jxPar + c * JX_PAR * 4;
  if jxDP >= jxDN;
    return *off;
  endif;
  if jxDP + 6 <= jxDN and d(jxDP + 1) = 255 and d(jxDP + 2) = 145;    // SOP
    jxDP += 6;
  endif;
  jxBuf = 0;
  jxBN = 0;
  ini = jxNTro;
  if jxBit() = 1;
    for b = 0 to re(8) - 1;
      pP = jxPb + (re(7) + k * re(8) + b) * JX_PR * 4;
      for i = 0 to pb(1) * pb(2) - 1;
        pC = jxCb + (pb(3) + i) * JX_CB * 4;
        if cb(12) = 0;
          hay = jxEtiqueta(pb(4) + i : capa + 1);
        else;
          hay = jxBit() = 1;
        endif;
        if not hay;
          iter;
        endif;
        if cb(12) = 0;
          cb(12) = 1;
          m = 1;
          dow not jxEtiqueta(pb(5) + i : m) and m < 100;
            m += 1;
          enddo;
          cb(7) = m - 1;
          cb(6) = 3;
        endif;
        pas = 1;                           // cuantas pasadas trae
        if jxBit() = 1;
          pas = 2;
          if jxBit() = 1;
            pas = 3 + %int(jxBitsN(2));
            if pas = 6;
              pas = 6 + %int(jxBitsN(5));
              if pas = 37;
                pas = 37 + %int(jxBitsN(7));
              endif;
            endif;
          endif;
        endif;
        dow jxBit() = 1 and cb(6) < 40;
          cb(6) = cb(6) + 1;
        enddo;
        if jxDP > jxDN + 8 or cb(6) >= 40;
          return *off;
        endif;
        dow pas > 0;                       // un largo por cada segmento
          tot = cb(5);
          tope1 = 100000;
          nue = 0;
          if %bitand(a(4) : 4) <> 0;       // cada pasada acaba su segmento
            tope1 = 1;
            nue = 1;
          elseif %bitand(a(4) : 1) <> 0;   // 10 pasadas, y luego por turnos 2 sin comprimir y 1 comprimida
            if tot < 10;
              tope1 = 10 - tot;
            else;
              m = %rem(tot - 10 : 3);
              tope1 = %si(m = 2 : 1 : 2 - m);
              nue = %si(m = 1 : 0 : 1);
            endif;
          endif;
          m = %min(pas : tope1);
          lb = cb(6);
          l = m;
          dow l > 1;
            lb += 1;
            l = %shr(l : 1);
          enddo;
          l = jxBitsN(lb);
          if l > jxDN or not jxCrece(jxTro : jxCapTro : jxNTro : 1 : 24);
            return *off;
          endif;
          tr(6 * jxNTro + 1) = -1;
          tr(6 * jxNTro + 2) = 0;
          tr(6 * jxNTro + 3) = l;
          tr(6 * jxNTro + 4) = m;
          tr(6 * jxNTro + 5) = nue;
          tr(6 * jxNTro + 6) = %int(pb(3) + i);
          jxNTro += 1;
          cb(5) = cb(5) + m;
          pas -= m;
        enddo;
      endfor;
    endfor;
  endif;
  if jxBuf = 255;                          // la cabecera no acaba en FF: le sigue un byte de relleno
    jxDP += 1;
  endif;
  if jxDP + 2 <= jxDN and d(%min(jxDP + 1 : jxDN)) = 255 and d(%min(jxDP + 2 : jxDN)) = 146;    // EPH
    jxDP += 2;
  endif;
  for i = ini to jxNTro - 1;               // y detras, los datos en el mismo orden
    pC = jxCb + tr(6 * i + 6) * JX_CB * 4;
    l = %max(0 : %min(tr(6 * i + 3) : jxDN - jxDP));
    tr(6 * i + 2) = %int(%min(jxDP : jxDN));
    jxDP += tr(6 * i + 3);
    tr(6 * i + 3) = l;
    cb(11) = cb(11) + l + 2;
    if cb(9) >= 0;
      tr(6 * cb(9) + 1) = %int(i);
    else;
      cb(8) = %int(i);
    endif;
    cb(9) = %int(i);
  endfor;
  return *on;
end-proc;

// El paquete de esa capa, si no se ha leido ya con otra progresion
dcl-proc jxToca;
  dcl-pi *n ind;
    c    int(10) value;
    r    int(10) value;
    k    int(20) value;
    capa int(10) value;
  end-pi;
  dcl-s pR pointer;
  dcl-s re int(10) dim(JX_RE) based(pR);
  dcl-s pP pointer;
  dcl-s pb int(10) dim(JX_PR) based(pP);
  pR = jxRe + (c * jxNR + r) * JX_RE * 4;
  if k < 0 or k >= re(5) * re(6);
    return *on;
  endif;
  pP = jxPb + (re(7) + k * re(8)) * JX_PR * 4;
  if pb(6) <> capa;
    return *on;
  endif;
  pb(6) = capa + 1;
  return jxPaquete(c : r : k : capa);
end-proc;

// Precinto de la resolucion r del componente c que empieza en (x, y) de la rejilla; -1 si no empieza ninguno
dcl-proc jxPrecinto;
  dcl-pi *n int(20);
    c  int(10) value;
    r  int(10) value;
    x  int(20) value;
    y  int(20) value;
    x0 int(20) value;                      // esquina de la tesela
    y0 int(20) value;
  end-pi;
  dcl-s pR pointer;
  dcl-s re int(10) dim(JX_RE) based(pR);
  dcl-s pA pointer;
  dcl-s a  int(10) dim(JX_PAR) based(pA);
  dcl-s d  int(10);
  dcl-s uno int(20) inz(1);
  dcl-s px int(20);
  dcl-s py int(20);
  pA = jxPar + c * JX_PAR * 4;
  if r > a(1);
    return -1;
  endif;
  pR = jxRe + (c * jxNR + r) * JX_RE * 4;
  if re(5) = 0 or re(6) = 0;
    return -1;
  endif;
  d = a(1) - r;
  if %rem(y : jxDY(c + 1) * %shl(uno : re(10) + d)) <> 0
     and not (y = y0 and %rem(%shl(uno * re(2) : d) : %shl(uno : re(10) + d)) <> 0);
    return -1;
  endif;
  if %rem(x : jxDX(c + 1) * %shl(uno : re(9) + d)) <> 0
     and not (x = x0 and %rem(%shl(uno * re(1) : d) : %shl(uno : re(9) + d)) <> 0);
    return -1;
  endif;
  px = %shr(jxSube(x : jxDX(c + 1) * %shl(uno : d)) : re(9)) - %shr(re(1) : re(9));
  py = %shr(jxSube(y : jxDY(c + 1) * %shl(uno : d)) : re(10)) - %shr(re(2) : re(10));
  if px < 0 or py < 0 or px >= re(5) or py >= re(6);
    return -1;
  endif;
  return py * re(5) + px;
end-proc;

dcl-s jxPasX int(20);                      // separacion minima de los precintos, en la rejilla
dcl-s jxPasY int(20);

dcl-proc jxPasos;                          // de los componentes [c0, c1) y las resoluciones [r0, r1)
  dcl-pi *n;
    c0 int(10) value;
    c1 int(10) value;
    r0 int(10) value;
    r1 int(10) value;
  end-pi;
  dcl-s pR pointer;
  dcl-s re int(10) dim(JX_RE) based(pR);
  dcl-s pA pointer;
  dcl-s a  int(10) dim(JX_PAR) based(pA);
  dcl-s c  int(10);
  dcl-s r  int(10);
  dcl-s uno int(20) inz(1);
  jxPasX = %shl(uno : 40);
  jxPasY = %shl(uno : 40);
  for c = c0 to c1 - 1;
    pA = jxPar + c * JX_PAR * 4;
    for r = r0 to %min(r1 - 1 : a(1));
      pR = jxRe + (c * jxNR + r) * JX_RE * 4;
      jxPasX = %min(jxPasX : jxDX(c + 1) * %shl(uno : %min(re(9) + a(1) - r : 34)));
      jxPasY = %min(jxPasY : jxDY(c + 1) * %shl(uno : %min(re(10) + a(1) - r : 34)));
    endfor;
  endfor;
end-proc;

dcl-c JX_VUELTAS 400000000;
dcl-s jxVueltas int(20);                   // las dadas en toda la imagen buscando paquetes, los haya o no

// Lee los paquetes de una progresion: resoluciones [r0, r1), componentes [c0, c1), capas hasta l1
dcl-proc jxProgresa;
  dcl-pi *n ind;
    r0 int(10) value;
    c0 int(10) value;
    l1 int(10) value;
    r1 int(10) value;
    c1 int(10) value;
    ord int(10) value;
    x0 int(20) value;                      // la tesela
    y0 int(20) value;
    x1 int(20) value;
    y1 int(20) value;
  end-pi;
  dcl-s pR pointer;
  dcl-s re int(10) dim(JX_RE) based(pR);
  dcl-s c  int(10);
  dcl-s r  int(10);
  dcl-s l  int(10);
  dcl-s k  int(20);
  dcl-s x  int(20);
  dcl-s y  int(20);
  dcl-s a1 int(10);                        // los dos bucles de fuera
  dcl-s a2 int(10);
  dcl-s n1 int(10);
  dcl-s n2 int(10);
  dcl-s i1 int(10);
  dcl-s i2 int(10);
  if r0 >= r1 or c0 >= c1;
    return *on;
  endif;
  if ord <= 1;                              // capa-resolucion o resolucion-capa, componente, precinto
    n1 = %si(ord = 0 : l1 : r1);
    n2 = %si(ord = 0 : r1 : l1);
    for a1 = %si(ord = 0 : 0 : r0) to n1 - 1;
      for a2 = %si(ord = 0 : r0 : 0) to n2 - 1;
        l = %si(ord = 0 : a1 : a2);
        r = %si(ord = 0 : a2 : a1);
        jxVueltas += c1 - c0;
        if jxVueltas > JX_VUELTAS;
          jxMal = *on;
          return *off;
        endif;
        for c = c0 to c1 - 1;
          pR = jxRe + (c * jxNR + r) * JX_RE * 4;
          for k = 0 to re(5) * re(6) - 1;
            if not jxToca(c : r : k : l);
              return *off;
            endif;
          endfor;
        endfor;
      endfor;
    endfor;
    return *on;
  endif;
  // por posicion: 2 resolucion-posicion-componente, 3 posicion-componente-resolucion, 4 componente-posicion-resolucion
  n1 = %si(ord = 2 : r1 : %si(ord = 4 : c1 : 1));
  for a1 = %si(ord = 2 : r0 : %si(ord = 4 : c0 : 0)) to n1 - 1;
    jxPasos(%si(ord = 4 : a1 : c0) : %si(ord = 4 : a1 + 1 : c1) : %si(ord = 2 : a1 : r0) : %si(ord = 2 : a1 + 1 : r1));
    y = y0;
    dow y < y1;
      x = x0;
      dow x < x1;
        i1 = %si(ord = 4 : a1 : c0);
        n2 = %si(ord = 4 : a1 + 1 : c1);
        for c = i1 to n2 - 1;
          i2 = %si(ord = 2 : a1 : r0);
          a2 = %si(ord = 2 : a1 + 1 : r1);
          for r = i2 to a2 - 1;
            jxVueltas += 1;
            if jxVueltas > JX_VUELTAS;
              jxMal = *on;
              return *off;
            endif;
            k = jxPrecinto(c : r : x : y : x0 : y0);
            if k >= 0;
              for l = 0 to l1 - 1;
                if not jxToca(c : r : k : l);
                  return *off;
                endif;
              endfor;
            endif;
          endfor;
        endfor;
        x += jxPasX - %rem(x : jxPasX);
      enddo;
      y += jxPasY - %rem(y : jxPasY);
    enddo;
  endfor;
  return *on;
end-proc;

// Resoluciones, bandas, precintos y bloques del componente c de la tesela [x0, x1) x [y0, y1)
dcl-proc jxMonta;
  dcl-pi *n ind;
    c  int(10) value;
    x0 int(20) value;
    y0 int(20) value;
    x1 int(20) value;
    y1 int(20) value;
  end-pi;
  dcl-s pA  pointer;
  dcl-s a   int(10) dim(JX_PAR) based(pA);
  dcl-s pR  pointer;
  dcl-s re  int(10) dim(JX_RE) based(pR);
  dcl-s pB  pointer;
  dcl-s ba  int(10) dim(JX_BA) based(pB);
  dcl-s pP  pointer;
  dcl-s pb1 int(10) dim(JX_PR) based(pP);
  dcl-s pC  pointer;
  dcl-s cb  int(10) dim(JX_CB) based(pC);
  dcl-s st  float(4) dim(1) based(jxSte);
  dcl-s r   int(10);
  dcl-s b   int(10);
  dcl-s nb  int(10);
  dcl-s o   int(10);
  dcl-s ox  int(20);
  dcl-s oy  int(20);
  dcl-s v   int(10);
  dcl-s e   int(10);
  dcl-s xc  int(10);
  dcl-s yc  int(10);
  dcl-s u   int(10);
  dcl-s px  int(20);
  dcl-s py  int(20);
  dcl-s p0  int(20);
  dcl-s q0  int(20);
  dcl-s ax  int(20);
  dcl-s ay  int(20);
  dcl-s bx  int(20);
  dcl-s by1 int(20);
  dcl-s i   int(20);
  dcl-s j   int(20);
  dcl-s i0  int(20);
  dcl-s j0  int(20);
  dcl-s w   int(20);
  dcl-s h   int(20);
  dcl-s lx  int(20) inz(0);                // ancho y alto de la resolucion anterior
  dcl-s ly  int(20) inz(0);
  dcl-s uno int(20) inz(1);
  pA = jxPar + c * JX_PAR * 4;
  x0 = jxSube(x0 : jxDX(c + 1));
  x1 = jxSube(x1 : jxDX(c + 1));
  y0 = jxSube(y0 : jxDY(c + 1));
  y1 = jxSube(y1 : jxDY(c + 1));
  for r = a(1) + 1 to jxNR - 1;            // las que pudo dejar otra tesela
    pR = jxRe + (c * jxNR + r) * JX_RE * 4;
    re(5) = 0;
    re(6) = 0;
  endfor;
  for r = 0 to a(1);
    pR = jxRe + (c * jxNR + r) * JX_RE * 4;
    re(1) = jxSube2(x0 : a(1) - r);
    re(2) = jxSube2(y0 : a(1) - r);
    re(3) = jxSube2(x1 : a(1) - r);
    re(4) = jxSube2(y1 : a(1) - r);
    re(9) = %bitand(a(10 + r) : 15);
    re(10) = %shr(a(10 + r) : 4);
    if r > 0 and (re(9) = 0 or re(10) = 0);
      return *off;
    endif;
    re(5) = 0;
    re(6) = 0;
    if re(3) > re(1) and re(4) > re(2);
      re(5) = jxSube2(re(3) : re(9)) - %shr(re(1) : re(9));
      re(6) = jxSube2(re(4) : re(10)) - %shr(re(2) : re(10));
    endif;
    re(7) = %int(jxNPb);
    re(8) = %si(r = 0 : 1 : 3);
    nb = %si(r = 0 : a(1) : a(1) - r + 1);
    for b = 0 to re(8) - 1;
      pB = jxBa + ((c * jxNR + r) * 4 + b) * JX_BA * 4;
      o = %si(r = 0 : 0 : b + 1);          // 0 LL, 1 HL, 2 LH, 3 HH
      ox = 0;
      oy = 0;
      if nb > 0;
        ox = %bitand(o : 1) * %shl(uno : nb - 1);
        oy = %shr(o : 1) * %shl(uno : nb - 1);
      endif;
      ba(1) = jxSube2(x0 - ox : nb);
      ba(2) = jxSube2(y0 - oy : nb);
      ba(3) = jxSube2(x1 - ox : nb);
      ba(4) = jxSube2(y1 - oy : nb);
      ba(5) = o;
      ba(6) = %si(%bitand(o : 1) = 1 : lx : 0);       // donde caen sus coeficientes
      ba(7) = %si(%shr(o : 1) = 1 : ly : 0);
      v = %si(r = 0 : 0 : 3 * r - 2 + b);
      if a(7) = 1;                         // derivado del de LL
        e = %shr(a(43) : 11) - %si(r = 0 : 0 : r - 1);
        v = %bitand(a(43) : 2047);
      else;
        e = %shr(a(43 + v) : 11);
        v = %bitand(a(43 + v) : 2047);
      endif;
      ba(8) = a(8) + e - 1;                // planos de bits
      ba(9) = c;
      // los valores llevan un bit de fraccion
      st((c * jxNR + r) * 4 + b + 1) = 0.5 * (1 + v / 2048.0)
        * cPotencia(2 : jxPre(c + 1) + %si(o = 0 : 0 : %si(o = 3 : 2 : 1)) - e);
    endfor;
    lx = re(3) - re(1);
    ly = re(4) - re(2);
    w = re(5);
    h = re(6);
    if w * h > JX_MAXN or jxNPb + w * h * re(8) > JX_MAXN
       or not jxCrece(jxPb : jxCapPb : jxNPb : w * h * re(8) : JX_PR * 4);
      return *off;
    endif;
    u = %si(r = 0 : 0 : 1);
    xc = %min(a(2) : re(9) - u);
    yc = %min(a(3) : re(10) - u);
    p0 = %shr(re(1) : re(9));
    q0 = %shr(re(2) : re(10));
    for py = 0 to h - 1;
      for px = 0 to w - 1;
        for b = 0 to re(8) - 1;
          pB = jxBa + ((c * jxNR + r) * 4 + b) * JX_BA * 4;
          pP = jxPb + jxNPb * JX_PR * 4;
          jxNPb += 1;
          ax = %max(ba(1) : %shl(p0 + px : re(9) - u));
          bx = %min(ba(3) : %shl(p0 + px + 1 : re(9) - u));
          ay = %max(ba(2) : %shl(q0 + py : re(10) - u));
          by1 = %min(ba(4) : %shl(q0 + py + 1 : re(10) - u));
          pb1(1) = 0;
          pb1(2) = 0;
          pb1(3) = %int(jxNCb);
          pb1(6) = 0;
          if bx > ax and by1 > ay;
            i0 = %shr(ax : xc);
            j0 = %shr(ay : yc);
            pb1(1) = jxSube2(bx : xc) - i0;
            pb1(2) = jxSube2(by1 : yc) - j0;
          endif;
          i = pb1(1);
          i *= pb1(2);
          if i = 0;
            iter;
          endif;
          if jxNCb + i > JX_MAXN or not jxCrece(jxCb : jxCapCb : jxNCb : i : JX_CB * 4);
            return *off;
          endif;
          pb1(4) = %int(jxArbol(pb1(1) : pb1(2)));
          pb1(5) = %int(jxArbol(pb1(1) : pb1(2)));
          if pb1(4) < 0 or pb1(5) < 0;
            return *off;
          endif;
          for j = 0 to pb1(2) - 1;
            for i = 0 to pb1(1) - 1;
              pC = jxCb + jxNCb * JX_CB * 4;
              jxNCb += 1;
              cb(1) = %max(ax : %shl(i0 + i : xc)) - ba(1) + ba(6);
              cb(2) = %max(ay : %shl(j0 + j : yc)) - ba(2) + ba(7);
              cb(3) = %min(bx : %shl(i0 + i + 1 : xc)) - %max(ax : %shl(i0 + i : xc));
              cb(4) = %min(by1 : %shl(j0 + j + 1 : yc)) - %max(ay : %shl(j0 + j : yc));
              cb(5) = 0;
              cb(6) = 3;
              cb(7) = 0;
              cb(8) = -1;
              cb(9) = -1;
              cb(10) = (c * jxNR + r) * 4 + b;
              cb(11) = 0;
              cb(12) = 0;
            endfor;
          endfor;
        endfor;
      endfor;
    endfor;
  endfor;
  return *on;
end-proc;

// ------------------------------------------------------------------ planos de bits (tier 1)
dcl-c JF_SIG 4096;                         // de cada muestra, ademas de sus vecinos: ya es distinta de cero,
dcl-c JF_REF 8192;                         // ya se ha refinado, y ya se ha visto en este plano
dcl-c JF_VIS 16384;

dcl-proc jxMqByte inline;                  // BYTEIN
  dcl-pi *n;
    c  uns(10);
    ct int(10);
    bp int(20);
    pD pointer value;
  end-pi;
  dcl-s d uns(3) dim(1) based(pD);
  if d(bp + 1) = 255;
    if d(bp + 2) > 143;                    // un marcador: se acabo, y siguen unos
      c += 65280;
      ct = 8;
    else;
      bp += 1;
      c += %shl(d(bp + 1) : 9);
      ct = 7;
    endif;
  else;
    bp += 1;
    c += %shl(d(bp + 1) : 8);
    ct = 8;
  endif;
end-proc;

dcl-proc jxMq inline;                      // una decision, con el contexto cx
  dcl-pi *n int(10);
    a  uns(10);
    c  uns(10);
    ct int(10);
    bp int(20);
    pD pointer value;
    pS pointer value;
    cx int(10) value;
  end-pi;
  dcl-s st uns(3) dim(19) based(pS);
  dcl-s s  int(10);
  dcl-s q  uns(10);
  dcl-s v  int(10);
  s = st(cx + 1);
  q = jxQe(s + 1);
  v = %bitand(s : 1);
  a -= q;
  if %shr(c : 16) < q;
    if a < q;
      s = jxNm(s + 1);
    else;
      v = 1 - v;
      s = jxNl(s + 1);
    endif;
    a = q;
  else;
    c -= %shl(q : 16);
    if a >= 32768;
      return v;
    endif;
    if a < q;
      v = 1 - v;
      s = jxNl(s + 1);
    else;
      s = jxNm(s + 1);
    endif;
  endif;
  st(cx + 1) = s;
  dow a < 32768;
    if ct = 0;
      jxMqByte(c : ct : bp : pD);
    endif;
    a = a + a;
    c = c + c;
    ct -= 1;
  enddo;
  return v;
end-proc;

dcl-proc jxCrudo inline;                   // un bit sin comprimir; tras un FF van 7
  dcl-pi *n int(10);
    c  uns(10);
    ct int(10);
    bp int(20);
    pD pointer value;
  end-pi;
  dcl-s d uns(3) dim(1) based(pD);
  if ct = 0;
    if c = 255;
      if d(bp + 1) > 143;
        ct = 8;
      else;
        c = d(bp + 1);
        bp += 1;
        ct = 7;
      endif;
    else;
      c = d(bp + 1);
      bp += 1;
      ct = 8;
    endif;
  endif;
  ct -= 1;
  return %bitand(%shr(c : ct) : 1);
end-proc;

// Las banderas van por franjas de cuatro filas, y en cada una por columnas: las cuatro de una columna se leen de un golpe.
// La muestra k (0 a 3) de la columna que empieza en o pasa a ser distinta de cero: su signo, su valor, y se avisa a los vecinos
dcl-proc jxNace inline;
  dcl-pi *n;
    a  uns(10);
    c  uns(10);
    ct int(10);
    bp int(20);
    pD pointer value;
    pS pointer value;
    pF pointer value;
    pV pointer value;                      // su valor
    o  int(20) value;
    k  int(20) value;
    fr int(20) value;                      // de una franja a la siguiente
    f0 int(10) value;                      // sus vecinos
    val int(10) value;
    causal ind value;
    crudo ind value;
  end-pi;
  dcl-s f  uns(5) dim(1) based(pF);
  dcl-s vv int(10) dim(1) based(pV);
  dcl-s s  int(10);
  dcl-s x  int(10);
  dcl-s u  int(20);
  if crudo;
    s = jxCrudo(c : ct : bp : pD);
  else;
    x = jxSc(%bitand(%shr(f0 : 4) : 255) + 1);
    s = %bitxor(jxMq(a : c : ct : bp : pD : pS : %bitand(x : 127)) : %shr(x : 7));
  endif;
  vv(1) = %si(s = 1 : -val : val);
  if k > 0 or not causal;                  // con causal, la franja de arriba no mira esta
    u = %si(k = 0 : o - fr + 3 : o + k - 1);
    f(u - 3) = %bitor(f(u - 3) : 2);                       // al NO de esta le queda al SE
    f(u + 1) = %bitor(f(u + 1) : 64 + s * 1024);
    f(u + 5) = %bitor(f(u + 5) : 4);
  endif;
  u = o + k;
  f(u - 3) = %bitor(f(u - 3) : 32 + s * 512);
  f(u + 1) = %bitor(f(u + 1) : JF_SIG);
  f(u + 5) = %bitor(f(u + 5) : 128 + s * 2048);
  u = %si(k = 3 : o + fr : u + 1);
  f(u - 3) = %bitor(f(u - 3) : 1);
  f(u + 1) = %bitor(f(u + 1) : 16 + s * 256);
  f(u + 5) = %bitor(f(u + 5) : 8);
end-proc;

dcl-c JF_CUATRO 281479271743489;           // un 1 en cada una de las cuatro

dcl-proc jxPasaSig inline;                 // pasada de propagacion
  dcl-pi *n;
    a  uns(10);
    c  uns(10);
    ct int(10);
    bp int(20);
    pD pointer value;
    pS pointer value;
    pF pointer value;
    pV pointer value;
    w  int(20) value;
    h  int(20) value;
    val int(10) value;
    ori int(10) value;
    causal ind value;
    crudo ind value;
  end-pi;
  dcl-s f  uns(5) dim(1) based(pF);
  dcl-s pQ pointer;
  dcl-s q  uns(20) based(pQ);
  dcl-s y0 int(20);
  dcl-s x  int(20);
  dcl-s o  int(20);
  dcl-s k  int(20);
  dcl-s n  int(20);
  dcl-s f0 int(10);
  dcl-s b  int(10);
  for y0 = 0 to h - 1 by 4;
    n = %min(4 : h - y0);
    for x = 0 to w - 1;
      o = (y0 + 4) * (w + 2) + 4 * x + 4;
      pQ = pF + 2 * o;
      if %bitand(q : 255 * JF_CUATRO) = 0; // nada alrededor
        iter;
      endif;
      for k = 0 to n - 1;
        f0 = f(o + k + 1);
        if %bitand(f0 : 255) <> 0 and %bitand(f0 : JF_SIG) = 0;
          if crudo;
            b = jxCrudo(c : ct : bp : pD);
          else;
            b = jxMq(a : c : ct : bp : pD : pS : jxZc(ori * 256 + %bitand(f0 : 255) + 1));
          endif;
          if b = 1;
            jxNace(a : c : ct : bp : pD : pS : pF : pV + ((y0 + k) * w + x) * 4 : o : k : 4 * (w + 2) : f0 : val : causal : crudo);
          endif;
          f(o + k + 1) = %bitor(f(o + k + 1) : JF_VIS);
        endif;
      endfor;
    endfor;
  endfor;
end-proc;

dcl-proc jxPasaRef inline;                 // pasada de refinamiento
  dcl-pi *n;
    a  uns(10);
    c  uns(10);
    ct int(10);
    bp int(20);
    pD pointer value;
    pS pointer value;
    pF pointer value;
    pV pointer value;
    w  int(20) value;
    h  int(20) value;
    medio int(10) value;
    crudo ind value;
  end-pi;
  dcl-s f  uns(5) dim(1) based(pF);
  dcl-s v  int(10) dim(1) based(pV);
  dcl-s pQ pointer;
  dcl-s q  uns(20) based(pQ);
  dcl-s m  uns(20);
  dcl-s y0 int(20);
  dcl-s x  int(20);
  dcl-s o  int(20);
  dcl-s k  int(20);
  dcl-s f0 int(10);
  dcl-s b  int(10);
  for y0 = 0 to h - 1 by 4;
    for x = 0 to w - 1;
      o = (y0 + 4) * (w + 2) + 4 * x + 4;
      pQ = pF + 2 * o;
      m = %bitand(%shr(%bitand(q : %bitxor(%shr(q : 2) : JF_SIG * JF_CUATRO)) : 12) : JF_CUATRO);
      dow m <> 0;                          // las que ya eran distintas de cero antes de este plano
        k = %shr(%ceros(m) : 4);
        m = %bitand(m : m - 1);
        f0 = f(o + k + 1);
        if crudo;
          b = jxCrudo(c : ct : bp : pD);
        else;
          b = jxMq(a : c : ct : bp : pD : pS :
                   %si(%bitand(f0 : JF_REF) <> 0 : 16 : %si(%bitand(f0 : 255) <> 0 : 15 : 14)));
        endif;
        f(o + k + 1) = %bitor(f0 : JF_REF);
        k = (y0 + k) * w + x + 1;
        v(k) = v(k) + %si((b = 1) = (v(k) >= 0) : medio : -medio);
      enddo;
    endfor;
  endfor;
end-proc;

dcl-proc jxPasaLim inline;                 // pasada de limpieza
  dcl-pi *n;
    a  uns(10);
    c  uns(10);
    ct int(10);
    bp int(20);
    pD pointer value;
    pS pointer value;
    pF pointer value;
    pV pointer value;
    w  int(20) value;
    h  int(20) value;
    val int(10) value;
    ori int(10) value;
    causal ind value;
  end-pi;
  dcl-s f  uns(5) dim(1) based(pF);
  dcl-s pQ pointer;
  dcl-s q  uns(20) based(pQ);
  dcl-s y0 int(20);
  dcl-s x  int(20);
  dcl-s o  int(20);
  dcl-s k  int(20);
  dcl-s n  int(20);
  dcl-s f0 int(10);
  dcl-s b  int(10);
  dcl-s sig1 ind;                          // la primera del tramo ya se sabe que es distinta de cero
  for y0 = 0 to h - 1 by 4;
    n = %min(4 : h - y0);
    for x = 0 to w - 1;
      o = (y0 + 4) * (w + 2) + 4 * x + 4;
      pQ = pF + 2 * o;
      k = 0;
      sig1 = *off;
      if n = 4;
        if %bitand(q : (255 + JF_SIG + JF_VIS) * JF_CUATRO) = 0;    // cuatro sin nada alrededor: todas cero, o cual es la primera
          if jxMq(a : c : ct : bp : pD : pS : 17) = 0;
            iter;
          endif;
          k = jxMq(a : c : ct : bp : pD : pS : 18);
          k = 2 * k + jxMq(a : c : ct : bp : pD : pS : 18);
          sig1 = *on;
        endif;
      endif;
      dow k < n;
        f0 = f(o + k + 1);
        if sig1;
          b = 1;
        elseif %bitand(f0 : JF_SIG + JF_VIS) = 0;
          b = jxMq(a : c : ct : bp : pD : pS : jxZc(ori * 256 + %bitand(f0 : 255) + 1));
        else;
          b = 0;
        endif;
        sig1 = *off;
        if b = 1;
          jxNace(a : c : ct : bp : pD : pS : pF : pV + ((y0 + k) * w + x) * 4 : o : k : 4 * (w + 2) : f0 : val : causal : *off);
        endif;
        k += 1;
      enddo;
      q = %bitand(q : (65535 - JF_VIS) * JF_CUATRO);
    endfor;
  endfor;
end-proc;

dcl-proc jxContextos inline;               // estados iniciales
  dcl-pi *n;
    pS pointer value;
  end-pi;
  dcl-s st uns(3) dim(19) based(pS);
  dcl-s i  int(10);
  for i = 1 to 19;
    st(i) = 0;
  endfor;
  st(1) = 8;
  st(18) = 6;
  st(19) = 92;
end-proc;

dcl-c JX_ZONA 12352;                       // banderas con su marco: tres franjas de 1026 columnas como mucho

dcl-proc jxVacio;                          // un bloque sin datos: sus coeficientes, a cero
  dcl-pi *n;
    t1 int(10) value;
    i  int(20) value;
  end-pi;
  dcl-s cb int(10) dim(1) based(jzCb(t1));
  dcl-s ba int(10) dim(1) based(jzBa(t1));
  dcl-s y  int(20);
  dcl-s m  int(10);
  if jxCeros;
    return;
  endif;
  i *= JX_CB;
  m = (t1 - 1) * JX_COMPS + ba(cb(i + 10) * JX_BA + 9) + 1;
  for y = 0 to cb(i + 4) - 1;
    llena(jzCoef(m) + ((cb(i + 2) + y) * jzCW(m) + cb(i + 1)) * 4 : 0 : cb(i + 3) * 4);
  endfor;
end-proc;

// Decodifica un bloque de codigo y deja sus coeficientes en su sitio. pZ: banderas, valores y contextos
dcl-proc jxBloque;
  dcl-pi *n;
    t1 int(10) value;                      // tesela del lote
    i  int(20) value;
    pZ pointer value;
  end-pi;
  dcl-s pC pointer;
  dcl-s cb int(10) dim(JX_CB) based(pC);
  dcl-s pB pointer;
  dcl-s ba int(10) dim(JX_BA) based(pB);
  dcl-s pA pointer;
  dcl-s ap int(10) dim(JX_PAR) based(pA);
  dcl-s pTr pointer;
  dcl-s tr int(10) dim(1) based(pTr);
  dcl-s pDa pointer;
  dcl-s pSt pointer;
  dcl-s st1 float(4) dim(1) based(pSt);
  dcl-s f  uns(5) dim(1) based(pZ);
  dcl-s pV pointer;
  dcl-s v  int(10) dim(1) based(pV);
  dcl-s pS pointer;
  dcl-s pD pointer;
  dcl-s d  uns(3) dim(1) based(pD);
  dcl-s pO pointer;
  dcl-s en int(10) dim(1) based(pO);
  dcl-s re1 float(4) dim(1) based(pO);
  dcl-s w  int(20);
  dcl-s h  int(20);
  dcl-s a  uns(10) inz(0);
  dcl-s c  uns(10) inz(0);
  dcl-s ct int(10) inz(0);
  dcl-s bp int(20) inz(0);
  dcl-s n  int(20) inz(0);
  dcl-s t  int(20);
  dcl-s u  int(20);
  dcl-s q  int(20);
  dcl-s pas int(10);
  dcl-s tipo int(10) inz(2);               // 0 propagacion, 1 refinamiento, 2 limpieza
  dcl-s pl int(10);                        // plano de bits, mas uno
  dcl-s num int(10) inz(0);
  dcl-s est int(10);
  dcl-s causal ind;
  dcl-s crudo ind;
  dcl-s val int(10);
  dcl-s x  int(20);
  dcl-s y  int(20);
  dcl-s k  int(20);
  dcl-s paso float(4);
  dcl-s roi int(10);
  dcl-s m  int(10);
  pTr = jzTro(t1);
  pDa = jzD(t1);
  pSt = jzSte(t1);
  pC = jzCb(t1) + i * JX_CB * 4;
  if cb(5) = 0 or cb(8) < 0;
    jxVacio(t1 : i);
    return;
  endif;
  w = cb(3);
  h = cb(4);
  pB = jzBa(t1) + cb(10) * JX_BA * 4;
  pA = jzPar(t1) + ba(9) * JX_PAR * 4;
  est = ap(4);
  roi = ap(9);
  causal = %bitand(est : 8) <> 0;
  pl = ba(8) + roi - cb(7);
  if pl < 1 or pl > 30;
    jxVacio(t1 : i);
    return;
  endif;
  pV = pZ + JX_ZONA * 2;
  pS = pV + 16384;
  for k = 1 to (w + 2) * %bitand(h + 11 : -4);
    f(k) = 0;
  endfor;
  for k = 1 to w * h;
    v(k) = 0;
  endfor;
  jxContextos(pS);
  pD = reserva(cb(11) + 16);
  if pD = *null;
    jxMal = *on;
    return;
  endif;
  t = cb(8);
  dow t >= 0 and pl > 0;
    // un segmento: los trozos seguidos hasta el que empieza otro
    n = 0;
    pas = 0;
    u = t;
    dow u >= 0 and (u = t or tr(6 * %max(u : 0) + 5) = 0);
      q = tr(6 * u + 3);
      if q > 0;
        copia(pD + n : pDa + tr(6 * u + 2) : q);
        n += q;
      endif;
      pas += tr(6 * u + 4);
      u = tr(6 * u + 1);
    enddo;
    t = u;
    d(n + 1) = 255;
    d(n + 2) = 255;
    crudo = %bitand(est : 1) <> 0 and num >= 10 and tipo <> 2;
    bp = 0;
    if crudo;
      c = 0;
      ct = 0;
    else;                                  // INITDEC
      c = %shl(d(1) : 16);
      jxMqByte(c : ct : bp : pD);
      c = %shl(c : 7);
      ct -= 7;
      a = 32768;
    endif;
    dow pas > 0 and pl > 0;
      val = %shl(1 : pl);
      if tipo = 0;
        if crudo;
          jxPasaSig(a : c : ct : bp : pD : pS : pZ : pV : w : h : val + %shr(val : 1) : ba(5) : causal : *on);
        else;
          jxPasaSig(a : c : ct : bp : pD : pS : pZ : pV : w : h : val + %shr(val : 1) : ba(5) : causal : *off);
        endif;
      elseif tipo = 1;
        if crudo;
          jxPasaRef(a : c : ct : bp : pD : pS : pZ : pV : w : h : %shr(val : 1) : *on);
        else;
          jxPasaRef(a : c : ct : bp : pD : pS : pZ : pV : w : h : %shr(val : 1) : *off);
        endif;
      else;
        jxPasaLim(a : c : ct : bp : pD : pS : pZ : pV : w : h : val + %shr(val : 1) : ba(5) : causal);
        if %bitand(est : 32) <> 0;         // cuatro bits de control
          for m = 1 to 4;
            jxMq(a : c : ct : bp : pD : pS : 18);
          endfor;
        endif;
      endif;
      if %bitand(est : 2) <> 0;
        jxContextos(pS);
      endif;
      num += 1;
      pas -= 1;
      tipo += 1;
      if tipo = 3;
        tipo = 0;
        pl -= 1;
      endif;
    enddo;
  enddo;
  libera(pD);
  if roi > 0 and roi < 30;                 // lo de la region de interes va subido
    for k = 1 to w * h;
      if %abs(v(k)) >= %shl(2 : roi);
        v(k) = %si(v(k) < 0 : -%shr(-v(k) : roi) : %shr(v(k) : roi));
      endif;
    endfor;
  endif;
  paso = st1(cb(10) + 1);
  m = (t1 - 1) * JX_COMPS + ba(9) + 1;
  for y = 0 to h - 1;
    pO = jzCoef(m) + ((cb(2) + y) * jzCW(m) + cb(1)) * 4;
    pV = pZ + JX_ZONA * 2 + y * w * 4;
    if ap(5) = 1;
      for x = 1 to w;
        en(x) = %div(v(x) : 2);
      endfor;
    else;
      for x = 1 to w;
        re1(x) = v(x) * paso;
      endfor;
    endif;
  endfor;
end-proc;

// ------------------------------------------------------------------ ondiculas
// Bajas y altas, cada una seguida. Cada paso cambia las de un tipo con sus dos vecinas del otro: las de indices
// i - 1 e i (sig = 0) o i e i + 1 (sig = 1); fuera, la del borde.

dcl-proc jxPasoE;                          // 5/3: t -= (o1 + o2 + 2) / 4, o t += (o1 + o2) / 2
  dcl-pi *n;
    pT pointer value;
    p1 pointer value;
    p2 pointer value;
    n  int(20) value;
    alta ind value;
  end-pi;
  dcl-s t  int(10) dim(1) based(pT);
  dcl-s o1 int(10) dim(1) based(p1);
  dcl-s o2 int(10) dim(1) based(p2);
  dcl-s i  int(20);
  if alta;
    for i = 1 to n;
      t(i) = t(i) + %shr(o1(i) + o2(i) : 1);
    endfor;
  else;
    for i = 1 to n;
      t(i) = t(i) - %shr(o1(i) + o2(i) + 2 : 2);
    endfor;
  endif;
end-proc;

dcl-proc jxPasoR;                          // 9/7: t -= k (o1 + o2)
  dcl-pi *n;
    pT pointer value;
    p1 pointer value;
    p2 pointer value;
    n  int(20) value;
    k  float(4) value;
  end-pi;
  dcl-s t  float(4) dim(1) based(pT);
  dcl-s o1 float(4) dim(1) based(p1);
  dcl-s o2 float(4) dim(1) based(p2);
  dcl-s i  int(20);
  for i = 1 to n;
    t(i) = t(i) - k * (o1(i) + o2(i));
  endfor;
end-proc;

dcl-proc jxPorK;
  dcl-pi *n;
    pT pointer value;
    n  int(20) value;
    k  float(4) value;
  end-pi;
  dcl-s t float(4) dim(1) based(pT);
  dcl-s i int(20);
  for i = 1 to n;
    t(i) = t(i) * k;
  endfor;
end-proc;

// Un paso entero dentro de una fila. paso: 0 bajas y 1 altas de 5/3; si no, 9/7 con ese factor
dcl-proc jxPasoFila;
  dcl-pi *n;
    pT  pointer value;
    nt  int(20) value;
    pO  pointer value;
    no  int(20) value;
    sig int(20) value;
    ent ind value;
    alta ind value;
    k   float(4) value;
  end-pi;
  dcl-s i  int(20);
  dcl-s i0 int(20);
  dcl-s i1 int(20);
  i0 = 1 - sig;                            // las de en medio tienen las dos vecinas
  i1 = %min(nt : no - sig);
  if ent;
    jxPasoE(pT + i0 * 4 : pO + (i0 + sig - 1) * 4 : pO + (i0 + sig) * 4 : i1 - i0 : alta);
  else;
    jxPasoR(pT + i0 * 4 : pO + (i0 + sig - 1) * 4 : pO + (i0 + sig) * 4 : i1 - i0 : k);
  endif;
  for i = 0 to nt - 1;
    if i >= i0 and i < i1;
      i = i1 - 1;
      iter;
    endif;
    if ent;
      jxPasoE(pT + i * 4 : pO + %max(0 : %min(no - 1 : i + sig - 1)) * 4 : pO + %max(0 : %min(no - 1 : i + sig)) * 4 : 1 : alta);
    else;
      jxPasoR(pT + i * 4 : pO + %max(0 : %min(no - 1 : i + sig - 1)) * 4 : pO + %max(0 : %min(no - 1 : i + sig)) * 4 : 1 : k);
    endif;
  endfor;
end-proc;

dcl-c JX_ALFA  -1.586134342059924;
dcl-c JX_BETA  -0.052980118572961;
dcl-c JX_GAMMA 0.882911075530934;
dcl-c JX_DELTA 0.443506852043971;
dcl-c JX_K     1.230174104914001;

// Filas [y0, y1) de la resolucion res del componente comp: junta bajas y altas a lo ancho
dcl-proc jxAncho;
  dcl-pi *n;
    t1 int(10) value;
    comp int(10) value;
    res int(10) value;
    y0 int(20) value;
    y1 int(20) value;
  end-pi;
  dcl-s pR  pointer;
  dcl-s re  int(10) dim(JX_RE) based(pR);
  dcl-s pA  pointer;
  dcl-s a   int(10) dim(JX_PAR) based(pA);
  dcl-s pT  pointer;
  dcl-s t   int(10) dim(1) based(pT);
  dcl-s pB  pointer;
  dcl-s b   int(10) dim(1) based(pB);
  dcl-s f   float(4) dim(1) based(pB);
  dcl-s pH  pointer;
  dcl-s h   int(10) dim(1) based(pH);
  dcl-s w   int(20);
  dcl-s nb  int(20);
  dcl-s nh  int(20);
  dcl-s m   int(10);
  dcl-s cas int(20);                       // empieza en impar: la primera es alta
  dcl-s y   int(20);
  dcl-s i   int(20);
  m = (t1 - 1) * JX_COMPS + comp + 1;
  pA = jzPar(t1) + comp * JX_PAR * 4;
  pR = jzRe(t1) + (comp * jzNR(t1) + res) * JX_RE * 4;
  w = re(3) - re(1);
  cas = %bitand(re(1) : 1);
  pR -= JX_RE * 4;
  nb = re(3) - re(1);
  nh = w - nb;
  pT = reserva((w + 2) * 4);
  if pT = *null;
    jxMal = *on;
    return;
  endif;
  for y = y0 to y1 - 1;
    pB = jzCoef(m) + y * jzCW(m) * 4;
    pH = pB + nb * 4;
    if w = 1;
      if cas = 1;
        if a(5) = 1;
          b(1) = %shr(b(1) : 1);
        else;
          f(1) = f(1) * 0.5;
        endif;
      endif;
      iter;
    endif;
    jxSube1(pB : nb : pH : nh : cas : a(5) = 1);
    for i = 0 to nb - 1;
      t(2 * i + 1 + cas) = b(i + 1);
    endfor;
    for i = 0 to nh - 1;
      t(2 * i + 2 - cas) = h(i + 1);
    endfor;
    copia(pB : pT : w * 4);
  endfor;
  libera(pT);
end-proc;

dcl-proc jxSube1;                          // los pasos de una fila con bajas en pB y altas en pH
  dcl-pi *n;
    pB  pointer value;
    nb  int(20) value;
    pH  pointer value;
    nh  int(20) value;
    cas int(20) value;
    ent ind value;
  end-pi;
  if ent;
    jxPasoFila(pB : nb : pH : nh : cas : *on : *off : 0);
    jxPasoFila(pH : nh : pB : nb : 1 - cas : *on : *on : 0);
    return;
  endif;
  jxPorK(pB : nb : JX_K);
  jxPorK(pH : nh : 1 / JX_K);
  jxPasoFila(pB : nb : pH : nh : cas : *off : *off : JX_DELTA);
  jxPasoFila(pH : nh : pB : nb : 1 - cas : *off : *off : JX_GAMMA);
  jxPasoFila(pB : nb : pH : nh : cas : *off : *off : JX_BETA);
  jxPasoFila(pH : nh : pB : nb : 1 - cas : *off : *off : JX_ALFA);
end-proc;

// Lo mismo a lo alto, por tiras de columnas: el paso es entre filas enteras
dcl-proc jxPasoTira;
  dcl-pi *n;
    pT  pointer value;                     // primera fila de las que cambian, y cuantas
    nt  int(20) value;
    pO  pointer value;
    no  int(20) value;
    sig int(20) value;
    fila int(20) value;                    // bytes de una a otra
    n   int(20) value;                     // columnas
    ent ind value;
    alta ind value;
    k   float(4) value;
  end-pi;
  dcl-s i int(20);
  dcl-s a int(20);
  dcl-s b int(20);
  for i = 0 to nt - 1;
    a = %max(0 : %min(no - 1 : i + sig - 1));
    b = %max(0 : %min(no - 1 : i + sig));
    if ent;
      jxPasoE(pT + i * fila : pO + a * fila : pO + b * fila : n : alta);
    else;
      jxPasoR(pT + i * fila : pO + a * fila : pO + b * fila : n : k);
    endif;
  endfor;
end-proc;

dcl-c JX_TIRA 128;                         // columnas por tira

dcl-proc jxAlto;                           // tiras [a0, a1)
  dcl-pi *n;
    t1 int(10) value;
    comp int(10) value;
    res int(10) value;
    a0 int(20) value;
    a1 int(20) value;
  end-pi;
  dcl-s pR  pointer;
  dcl-s re  int(10) dim(JX_RE) based(pR);
  dcl-s pA  pointer;
  dcl-s a   int(10) dim(JX_PAR) based(pA);
  dcl-s pT  pointer;
  dcl-s pB  pointer;
  dcl-s pH  pointer;
  dcl-s b   int(10) dim(1) based(pB);
  dcl-s f   float(4) dim(1) based(pB);
  dcl-s w   int(20);
  dcl-s h   int(20);
  dcl-s nb  int(20);
  dcl-s nh  int(20);
  dcl-s m   int(10);
  dcl-s cas int(20);
  dcl-s fila int(20);
  dcl-s i   int(20);
  dcl-s n   int(20);
  dcl-s t   int(20);
  m = (t1 - 1) * JX_COMPS + comp + 1;
  pA = jzPar(t1) + comp * JX_PAR * 4;
  pR = jzRe(t1) + (comp * jzNR(t1) + res) * JX_RE * 4;
  w = re(3) - re(1);
  h = re(4) - re(2);
  cas = %bitand(re(2) : 1);
  pR -= JX_RE * 4;
  nb = re(4) - re(2);
  nh = h - nb;
  fila = jzCW(m) * 4;
  pT = reserva(h * JX_TIRA * 4 + 4);
  if pT = *null;
    jxMal = *on;
    return;
  endif;
  for t = a0 to a1 - 1;
    pB = jzCoef(m) + t * JX_TIRA * 4;
    pH = pB + nb * fila;
    n = %min(JX_TIRA : w - t * JX_TIRA);
    if h = 1;
      if cas = 1;
        for i = 1 to n;
          if a(5) = 1;
            b(i) = %shr(b(i) : 1);
          else;
            f(i) = f(i) * 0.5;
          endif;
        endfor;
      endif;
      iter;
    endif;
    if a(5) = 1;
      jxPasoTira(pB : nb : pH : nh : cas : fila : n : *on : *off : 0);
      jxPasoTira(pH : nh : pB : nb : 1 - cas : fila : n : *on : *on : 0);
    else;
      for i = 0 to h - 1;
        jxPorK(pB + i * fila : n : %si(i < nb : JX_K : 1 / JX_K));
      endfor;
      jxPasoTira(pB : nb : pH : nh : cas : fila : n : *off : *off : JX_DELTA);
      jxPasoTira(pH : nh : pB : nb : 1 - cas : fila : n : *off : *off : JX_GAMMA);
      jxPasoTira(pB : nb : pH : nh : cas : fila : n : *off : *off : JX_BETA);
      jxPasoTira(pH : nh : pB : nb : 1 - cas : fila : n : *off : *off : JX_ALFA);
    endif;
    for i = 0 to h - 1;
      copia(pT + (%si(i < nb : 2 * i + cas : 2 * (i - nb) + 1 - cas)) * n * 4 : pB + i * fila : n * 4);
    endfor;
    for i = 0 to h - 1;
      copia(pB + i * fila : pT + i * n * 4 : n * 4);
    endfor;
  endfor;
  libera(pT);
end-proc;

// ------------------------------------------------------------------ trabajo repartido
dcl-c JX_BLOQUES 1;
dcl-c JX_ANCHO   2;
dcl-c JX_ALTO    3;
dcl-c JX_COLOR   4;
dcl-c JX_MUESTRA 5;
dcl-c JX_JUNTA   6;
dcl-c JX_ONDAS   7;                        // un componente entero de una tesela del lote, y quien haga el ultimo, el color
dcl-c JX_TRES    8;                        // color y muestras a la vez, a su sitio en fSal
dcl-s jxQue     int(10);
dcl-s jxLista   pointer;                   // los bloques que hay que decodificar: tesela del lote y cual

dcl-proc jxTrabaja;                        // lo llama cada hilo de fiReparte
  dcl-pi *n;
    a int(20) value;
    b int(20) value;
  end-pi;
  dcl-s p pointer;
  dcl-s l int(10) dim(1) based(jxLista);
  dcl-s i int(20);
  dcl-s c int(10);
  dcl-s ultimo ind;
  if jxQue = JX_BLOQUES;
    p = reserva(JX_ZONA * 2 + 16384 + 64);
    if p = *null;
      jxMal = *on;
      return;
    endif;
    for i = a to b - 1;
      jxBloque(l(2 * i + 1) : l(2 * i + 2) : p);
    endfor;
    libera(p);
  elseif jxQue = JX_ONDAS;
    for i = a to b - 1;
      c = %int(%div(i : jxNC)) + 1;
      jxOndas(c : %int(%rem(i : jxNC)));
      cierreEcha(%addr(jzCierre));
      jzFaltan(c) = jzFaltan(c) - 1;
      ultimo = jzFaltan(c) = 0;
      cierreQuita(%addr(jzCierre));
      if ultimo;
        jxAcaba(c);
      endif;
    endfor;
  elseif jxQue = JX_COLOR;
    jxColorFilas(1 : a : b);
  elseif jxQue = JX_TRES;
    jxLasTres(1 : a : b);
  elseif jxQue = JX_JUNTA;
    jxJunta(a : b);
  elseif jxQue = JX_MUESTRA;               // por filas, con todos los componentes: si van seguidos, los hilos no se pisan
    for c = jxTComp to jxTComp + jxTVan - 1;
      jxMuestras(1 : c : a : b);
    endfor;
  else;
    dow a < b;                             // las tareas de un componente detras de las del anterior
      c = %int(%div(a : jxPor));
      i = aEnt64(c) * jxPor;
      if jxQue = JX_ANCHO;
        jxAncho(1 : jxTComp + c : jxTRes : a - i : %min(b - i : jxPor));
      else;
        jxAlto(1 : jxTComp + c : jxTRes : a - i : %min(b - i : jxPor));
      endif;
      a = i + jxPor;
    enddo;
  endif;
end-proc;

dcl-proc jxAcaba;                          // de los coeficientes de una tesela a sus muestras
  dcl-pi *n;
    t1 int(10) value;
  end-pi;
  dcl-s c int(10);
  dcl-s m int(10);
  m = (t1 - 1) * JX_COMPS + 1;
  if jxLasTresVale(t1);
    jxLasTres(t1 : 0 : jzCH(m));
    return;
  endif;
  if jzMezcla(t1);
    jxColorFilas(t1 : 0 : jzCH(m));
  endif;
  for c = 0 to jxNC - 1;
    jxMuestras(t1 : c : 0 : jzCH(m + c));
  endfor;
end-proc;

dcl-proc jxOndas;                          // todas las resoluciones de un componente
  dcl-pi *n;
    t1 int(10) value;
    c  int(10) value;
  end-pi;
  dcl-s pA pointer;
  dcl-s a  int(10) dim(JX_PAR) based(pA);
  dcl-s pR pointer;
  dcl-s re int(10) dim(JX_RE) based(pR);
  dcl-s r  int(10);
  pA = jzPar(t1) + c * JX_PAR * 4;
  for r = 1 to a(1) - jxQuita;
    pR = jzRe(t1) + (c * jzNR(t1) + r) * JX_RE * 4;
    if re(3) > re(1) and re(4) > re(2);
      jxAncho(t1 : c : r : 0 : re(4) - re(2));
      jxAlto(t1 : c : r : 0 : jxSube(re(3) - re(1) : JX_TIRA));
    endif;
  endfor;
end-proc;

dcl-proc jxHaz;
  dcl-pi *n;
    que   int(10) value;
    n     int(20) value;
    grano int(20) value;
    pesa  int(20) value;
  end-pi;
  if n < 1;
    return;
  endif;
  jxQue = que;
  fiReparte(FI_JPX : n : grano : pesa);
end-proc;

// ------------------------------------------------------------------ de coeficientes a muestras

dcl-proc jxColorFilas;                     // deshace la mezcla de los tres primeros componentes
  dcl-pi *n;
    t1 int(10) value;
    y0 int(20) value;
    y1 int(20) value;
  end-pi;
  dcl-s pA pointer;
  dcl-s a  int(10) dim(JX_PAR) based(pA);
  dcl-s p1 pointer;
  dcl-s p2 pointer;
  dcl-s p3 pointer;
  dcl-s i1 int(10) dim(1) based(p1);
  dcl-s i2 int(10) dim(1) based(p2);
  dcl-s i3 int(10) dim(1) based(p3);
  dcl-s f1 float(4) dim(1) based(p1);
  dcl-s f2 float(4) dim(1) based(p2);
  dcl-s f3 float(4) dim(1) based(p3);
  dcl-s y  int(20);
  dcl-s x  int(20);
  dcl-s v  int(10);
  dcl-s r  float(4);
  dcl-s g1 float(4);
  dcl-s b  float(4);
  dcl-s k1 float(4) inz(1.402);
  dcl-s k2 float(4) inz(0.344136);
  dcl-s k3 float(4) inz(0.714136);
  dcl-s k4 float(4) inz(1.772);
  dcl-s n  int(20);
  dcl-s m  int(10);
  m = (t1 - 1) * JX_COMPS;
  n = jzCW(m + 1);
  pA = jzPar(t1);
  for y = y0 to y1 - 1;
    p1 = jzCoef(m + 1) + y * n * 4;
    p2 = jzCoef(m + 2) + y * n * 4;
    p3 = jzCoef(m + 3) + y * n * 4;
    if a(5) = 1;
      for x = 1 to n;
        v = i1(x) - %shr(i2(x) + i3(x) : 2);
        i1(x) = i3(x) + v;
        i3(x) = i2(x) + v;
        i2(x) = v;
      endfor;
    else;
      for x = 1 to n;
        r = f1(x) + k1 * f3(x);
        g1 = f1(x) - k2 * f2(x) - k3 * f3(x);
        b = f1(x) + k4 * f2(x);
        f1(x) = r;
        f2(x) = g1;
        f3(x) = b;
      endfor;
    endif;
  endfor;
end-proc;

dcl-proc jxMuestras;                       // filas de la tesela al plano de 8 bits de su componente
  dcl-pi *n;
    t1 int(10) value;
    comp int(10) value;
    y0 int(20) value;
    y1 int(20) value;
  end-pi;
  dcl-s pA pointer;
  dcl-s a  int(10) dim(JX_PAR) based(pA);
  dcl-s p  pointer;
  dcl-s en int(10) dim(1) based(p);
  dcl-s re float(4) dim(1) based(p);
  dcl-s pO pointer;
  dcl-s o  uns(3) dim(1) based(pO);
  dcl-s c  int(10);
  dcl-s m  int(10);
  dcl-s y  int(20);
  dcl-s x  int(20);
  dcl-s mas int(10);
  dcl-s top int(10);
  dcl-s baja int(10);
  dcl-s esc float(4);
  dcl-s masF float(4);
  dcl-s v  int(10);
  dcl-s q  float(4);
  dcl-s n  int(20);
  c = comp + 1;
  m = (t1 - 1) * JX_COMPS + c;
  n = jzCW(m);
  pA = jzPar(t1) + comp * JX_PAR * 4;
  // las que tienen signo, igual: se suben a [0, 2^bits)
  mas = %shl(1 : jxPre(c) - 1);
  top = %shl(2 : jxPre(c) - 1) - 1;
  baja = %max(0 : jxPre(c) - 8);
  esc = 255.0 / %max(1 : top);
  masF = mas;
  for y = y0 to y1 - 1;
    p = jzCoef(m) + y * n * 4;
    pO = jxPlano(c) + ((jzMY(m) + y) * jxPW(c) + jzMX(m)) * jxPaso;
    if a(5) = 1 and jxPre(c) >= 8;
      for x = 0 to n - 1;
        v = %max(0 : %min(top : en(x + 1) + mas));
        o(x * jxPaso + 1) = %shr(v : baja);
      endfor;
    elseif a(5) = 1;
      for x = 0 to n - 1;
        v = %max(0 : %min(top : en(x + 1) + mas));
        o(x * jxPaso + 1) = %int(v * esc + 0.5);
      endfor;
    elseif jxPaso = 1;
      for x = 1 to n;
        q = (re(x) + masF) * esc + 0.5;
        o(x) = %int(%max(0 : %min(255 : q)));
      endfor;
    else;
      for x = 0 to n - 1;
        q = (re(x + 1) + masF) * esc + 0.5;
        o(x * jxPaso + 1) = %int(%max(0 : %min(255 : q)));
      endfor;
    endif;
  endfor;
end-proc;

dcl-proc jxLasTresVale;                       // lo de casi siempre: tres mezclados con la 9/7, de los mismos bits, y nada mas
  dcl-pi *n ind;
    t1 int(10) value;
  end-pi;
  dcl-s a int(10) dim(1) based(jzPar(t1));
  return jxDirecto and jxNC = 3 and jzMezcla(t1) and a(5) = 0 and a(JX_PAR + 5) = 0 and a(2 * JX_PAR + 5) = 0
     and jxPre(1) = jxPre(2) and jxPre(1) = jxPre(3);
end-proc;

dcl-proc jxLasTres;                           // jxColorFilas y jxMuestras en una pasada, con las mismas cuentas
  dcl-pi *n;
    t1 int(10) value;
    y0 int(20) value;
    y1 int(20) value;
  end-pi;
  dcl-s p1 pointer;
  dcl-s p2 pointer;
  dcl-s p3 pointer;
  dcl-s f1 float(4) dim(1) based(p1);
  dcl-s f2 float(4) dim(1) based(p2);
  dcl-s f3 float(4) dim(1) based(p3);
  dcl-s pO pointer;
  dcl-s o  uns(3) dim(1) based(pO);
  dcl-s r  float(4);
  dcl-s g1 float(4);
  dcl-s b  float(4);
  dcl-s k1 float(4) inz(1.402);
  dcl-s k2 float(4) inz(0.344136);
  dcl-s k3 float(4) inz(0.714136);
  dcl-s k4 float(4) inz(1.772);
  dcl-s esc float(4);
  dcl-s mas float(4);
  dcl-s n  int(20);
  dcl-s m  int(10);
  dcl-s x  int(20);
  dcl-s y  int(20);
  m = (t1 - 1) * JX_COMPS + 1;
  n = jzCW(m);
  mas = %shl(1 : jxPre(1) - 1);
  esc = 255.0 / %max(1 : %shl(2 : jxPre(1) - 1) - 1);
  for y = y0 to y1 - 1;
    p1 = jzCoef(m) + y * n * 4;
    p2 = jzCoef(m + 1) + y * n * 4;
    p3 = jzCoef(m + 2) + y * n * 4;
    pO = fSal + ((jzMY(m) + y) * jxPW(1) + jzMX(m)) * 3;
    for x = 0 to n - 1;
      r = f1(x + 1) + k1 * f3(x + 1);
      g1 = f1(x + 1) - k2 * f2(x + 1) - k3 * f3(x + 1);
      b = f1(x + 1) + k4 * f2(x + 1);
      r = (r + mas) * esc + 0.5;
      g1 = (g1 + mas) * esc + 0.5;
      b = (b + mas) * esc + 0.5;
      o(3 * x + 1) = %int(%max(0 : %min(255 : r)));
      o(3 * x + 2) = %int(%max(0 : %min(255 : g1)));
      o(3 * x + 3) = %int(%max(0 : %min(255 : b)));
    endfor;
  endfor;
end-proc;

// ------------------------------------------------------------------ las teselas

// Lee los paquetes de una tesela y la pone la ultima del lote. *off si no se puede
dcl-proc jxTesela;
  dcl-pi *n ind;
    x0 int(20) value;
    y0 int(20) value;
    x1 int(20) value;
    y1 int(20) value;
  end-pi;
  dcl-s pA   pointer;
  dcl-s a    int(10) dim(JX_PAR) based(pA);
  dcl-s pR   pointer;
  dcl-s re   int(10) dim(JX_RE) based(pR);
  dcl-s c    int(10);
  dcl-s i    int(20);
  dcl-s niv  int(10);
  dcl-s m    int(10);
  dcl-s pV   pointer;
  dcl-s n    int(20);
  jxNCb = 0;
  jxNPb = 0;
  jxNNod = 0;
  jxNTro = 0;
  jzN += 1;
  jxCb = jzCb(jzN);                        // los bloques y los trozos, donde los tuvo la anterior con este numero
  jxCapCb = jzCapCb(jzN);
  jxTro = jzTro(jzN);
  jxCapTro = jzCapTro(jzN);
  jzCb(jzN) = *null;
  jzCapCb(jzN) = 0;
  jzTro(jzN) = *null;
  jzCapTro(jzN) = 0;
  niv = 0;
  for c = 0 to jxNC - 1;
    pA = jxPar + c * JX_PAR * 4;
    niv = %max(niv : a(1));
  endfor;
  jxNR = niv + 1;
  jzNR(jzN) = jxNR;
  if jxNC * jxNR > jzCapR(jzN);            // sin ceros: jxMonta escribe todo lo que luego se lee
    jzCapR(jzN) = 0;
    libera(jzRe(jzN));
    libera(jzBa(jzN));
    libera(jzSte(jzN));
    jzRe(jzN) = reserva(jxNC * jxNR * JX_RE * 4);
    jzBa(jzN) = reserva(jxNC * jxNR * JX_BA * 16);
    jzSte(jzN) = reserva(jxNC * jxNR * 16);
    if jzRe(jzN) = *null or jzBa(jzN) = *null or jzSte(jzN) = *null;
      return *off;
    endif;
    jzCapR(jzN) = jxNC * jxNR;
  endif;
  jxRe = jzRe(jzN);
  jxBa = jzBa(jzN);
  jxSte = jzSte(jzN);
  for c = 0 to jxNC - 1;
    if not jxMonta(c : x0 : y0 : x1 : y1);
      return *off;
    endif;
  endfor;
  jxDP = 0;
  if jxNPoc = 0;
    jxProgresa(0 : 0 : jxOrden(3) : niv + 1 : jxNC : jxOrden(2) : x0 : y0 : x1 : y1);
  else;
    for i = 0 to jxNPoc - 1;
      if not jxProgresa(jxPoc(6 * i + 1) : jxPoc(6 * i + 2) : %min(jxPoc(6 * i + 3) : jxOrden(3)) :
                        %min(jxPoc(6 * i + 4) : niv + 1) : %min(jxPoc(6 * i + 5) : jxNC) : jxPoc(6 * i + 6) :
                        x0 : y0 : x1 : y1);
        leave;
      endif;
    endfor;
  endif;
  // sitio para los coeficientes de las resoluciones que se usan
  for c = 0 to jxNC - 1;
    m = (jzN - 1) * JX_COMPS + c + 1;
    pA = jxPar + c * JX_PAR * 4;
    pR = jxRe + (c * jxNR + a(1) - jxQuita) * JX_RE * 4;
    jzCW(m) = re(3) - re(1);
    jzCH(m) = re(4) - re(2);
    jzMX(m) = re(1) - jxPX(c + 1);
    jzMY(m) = re(2) - jxPY(c + 1);
    if jzMX(m) < 0 or jzMY(m) < 0 or jzMX(m) + jzCW(m) > jxPW(c + 1) or jzMY(m) + jzCH(m) > jxPH(c + 1);
      return *off;
    endif;
    jxNMo += jzCW(m) * jzCH(m) + 16;
  endfor;
  m = (jzN - 1) * JX_COMPS;
  jzMezcla(jzN) = jxOrden(4) = 1 and jxNC >= 3;
  if jzMezcla(jzN);
    jzMezcla(jzN) = jzCW(m + 1) = jzCW(m + 2) and jzCW(m + 1) = jzCW(m + 3) and jzCH(m + 1) = jzCH(m + 2) and jzCH(m + 1) = jzCH(m + 3);
  endif;
  jzCb(jzN) = jxCb;                        // pueden haber crecido
  jzCapCb(jzN) = jxCapCb;
  jzTro(jzN) = jxTro;
  jzCapTro(jzN) = jxCapTro;
  jxCb = *null;
  jxCapCb = 0;
  jxTro = *null;
  jxCapTro = 0;
  pV = jzPar(jzN);                         // y los que tenia, para leer la siguiente
  jzPar(jzN) = jxPar;
  jxPar = pV;
  pV = jzD(jzN);
  jzD(jzN) = jxD;
  jxD = pV;
  n = jzCapD(jzN);
  jzCapD(jzN) = jxCapD;
  jxCapD = n;
  return jxListaMas();
end-proc;

dcl-s jxNLis  int(20);                     // bloques en la lista, sitio que hay, y bytes de todos
dcl-s jxCapLis int(20);
dcl-s jxPesan int(20);

dcl-proc jxListaMas;                       // los bloques de la ultima tesela del lote
  dcl-pi *n ind;
  end-pi;
  dcl-s cb   int(10) dim(1) based(jzCb(jzN));
  dcl-s li   int(10) dim(1) based(jxLista);
  dcl-s pA   pointer;
  dcl-s a    int(10) dim(JX_PAR) based(pA);
  dcl-s i    int(20);
  dcl-s c    int(10);
  dcl-s r    int(10);
  if not jxCrece(jxLista : jxCapLis : jxNLis : jxNCb : 8);
    return *off;
  endif;
  for i = 0 to jxNCb - 1;
    r = %shr(cb(i * JX_CB + 10) : 2);
    c = %div(r : jxNR);
    r -= c * jxNR;
    pA = jzPar(jzN) + c * JX_PAR * 4;
    if r <= a(1) - jxQuita;                // tambien los que no traen nada: hay que dejar sus ceros
      li(2 * jxNLis + 1) = jzN;
      li(2 * jxNLis + 2) = %int(i);
      jxNLis += 1;
      jxPesan += cb(i * JX_CB + 11);
    endif;
  endfor;
  return *on;
end-proc;

dcl-proc jzSuelta;                         // vacia el lote
  dcl-s t int(10);
  for t = 1 to jzN;
    if jzCapCb(t) * JX_CB * 4 > JX_GUARDA;
      libera(jzCb(t));
      jzCb(t) = *null;
      jzCapCb(t) = 0;
    endif;
    if jzCapTro(t) * 24 > JX_GUARDA;
      libera(jzTro(t));
      jzTro(t) = *null;
      jzCapTro(t) = 0;
    endif;
    if jzCapD(t) > JX_GUARDA;
      libera(jzD(t));
      jzD(t) = *null;
      jzCapD(t) = 0;
    endif;
  endfor;
  jzN = 0;
  jxNLis = 0;
  jxPesan = 0;
  jxNMo = 0;
  if jxCeros;                              // las muy grandes no se guardan
    libera(jxMont);
    jxMont = *null;
    jxCapMo = 0;
  endif;
end-proc;

// De los bloques a las muestras de las teselas del lote, y lo vacia
dcl-proc jxLoteHaz;
  dcl-s pA   pointer;
  dcl-s a    int(10) dim(JX_PAR) based(pA);
  dcl-s pR   pointer;
  dcl-s re   int(10) dim(JX_RE) based(pR);
  dcl-s c    int(10);
  dcl-s r    int(10);
  dcl-s i    int(20);
  dcl-s n    int(20);
  dcl-s niv  int(10);
  dcl-s juntos ind;
  dcl-s k    int(10);
  jxCeros = jxNMo > JX_CABE + 100000;      // nunca cabe en lo que hay: se estrena
  if jxNMo > jxCapMo;
    libera(jxMont);
    jxCapMo = jxNMo;
    if jxCeros;
      jxMont = reservaCeros(jxCapMo : 4);
    else;
      jxMont = reserva(jxCapMo * 4);
    endif;
    if jxMont = *null;
      jxCapMo = 0;
      jxMal = *on;
      return;
    endif;
  endif;
  n = 0;
  for i = 0 to jzN * JX_COMPS - 1;
    if %rem(i : JX_COMPS) < jxNC;
      jzCoef(i + 1) = jxMont + n * 4;
      n += jzCW(i + 1) * jzCH(i + 1) + 16;
    endif;
  endfor;
  jxHaz(JX_BLOQUES : jxNLis : %max(1 : %min(8 : %div(jxNLis : 64))) : jxPesan * 150);
  if jzN > 1;
    for c = 1 to jzN;
      jzFaltan(c) = jxNC;
    endfor;
    cierreInicia(%addr(jzCierre) : *null);
    jxHaz(JX_ONDAS : jzN * jxNC : 1 : n * 11);
    jzSuelta();
    return;
  endif;
  // si todos los componentes miden lo mismo, a la vez: son muchos repartos pequenos, y cada uno tiene su espera
  pA = jzPar(1);
  niv = a(1);
  juntos = jxNC > 1;
  for c = 1 to jxNC - 1;
    pA = jzPar(1) + c * JX_PAR * 4;
    juntos = juntos and a(1) = niv;
    for r = 0 to %min(niv : a(1));
      pR = jzRe(1) + r * JX_RE * 4;
      i = re(3) - re(1);
      n = re(4) - re(2);
      pR = jzRe(1) + (c * jzNR(1) + r) * JX_RE * 4;
      juntos = juntos and re(3) - re(1) = i and re(4) - re(2) = n;
    endfor;
  endfor;
  k = %si(juntos : jxNC : 1);
  for c = 0 to jxNC - 1 by k;
    pA = jzPar(1) + c * JX_PAR * 4;
    jxTComp = c;
    for r = 1 to a(1) - jxQuita;
      pR = jzRe(1) + (c * jzNR(1) + r) * JX_RE * 4;
      jxTRes = r;
      i = re(3) - re(1);
      n = re(4) - re(2);
      if i > 0 and n > 0;
        jxPor = n;
        jxHaz(JX_ANCHO : n * k : 16 : i * n * k * 3);
        jxPor = jxSube(i : JX_TIRA);
        jxHaz(JX_ALTO : jxPor * k : 1 : i * n * k * 3);
      endif;
    endfor;
  endfor;
  if jxLasTresVale(1);
    jxHaz(JX_TRES : jzCH(1) : 16 : jzCW(1) * jzCH(1) * 9);
    jzSuelta();
    return;
  endif;
  if jzMezcla(1);
    jxHaz(JX_COLOR : jzCH(1) : 16 : jzCW(1) * jzCH(1) * 3);
  endif;
  for c = 0 to jxNC - 1 by k;
    jxTComp = c;
    jxTVan = k;
    n = jzCH(c + 1);
    jxHaz(JX_MUESTRA : n : 16 : jzCW(c + 1) * n * k * 2);
  endfor;
  jzSuelta();
end-proc;

// Lee todas las teselas. e: donde empieza el codestream
dcl-proc jxCorriente;
  dcl-pi *n ind;
    e int(20) value;
  end-pi;
  dcl-s q    int(20);
  dcl-s l    int(20);
  dcl-s fin  int(20);
  dcl-s c    int(10);
  dcl-s nx   int(20);
  dcl-s ny   int(20);
  dcl-s t    int(20);
  dcl-s pPt  pointer;                      // por tesela: primer y ultimo trozo
  dcl-s pt   int(20) dim(1) based(pPt);
  dcl-s pTp  pointer;                      // por trozo: siguiente, donde y hasta donde
  dcl-s tp   int(20) dim(1) based(pTp);
  dcl-s cap  int(20) inz(0);
  dcl-s n    int(20) inz(0);
  dcl-s i    int(20);
  dcl-s x0   int(20);
  dcl-s y0   int(20);
  dcl-s x1   int(20);
  dcl-s y1   int(20);
  dcl-s pA   pointer;
  dcl-s a    int(10) dim(JX_PAR) based(pA);
  dcl-s bien ind inz(*on);
  dcl-s niv  int(10) inz(32);
  dcl-s alguna ind inz(*off);
  dcl-s llevan int(20) inz(0);             // muestras del lote
  dcl-s tablas int(20) inz(0);             // y bytes de sus tablas
  dcl-s nt   int(20);
  dcl-s igual ind;                         // todos los componentes miden lo mismo
  dcl-s poc  int(10) dim(384);
  if jx2(e) <> 65359 or jx2(e + 2) <> 65361;      // SOC, SIZ
    return *off;
  endif;
  q = e + 4;
  jxX1 = jx4(q + 4);
  jxY1 = jx4(q + 8);
  jxX0 = jx4(q + 12);
  jxY0 = jx4(q + 16);
  jxTW = jx4(q + 20);
  jxTH = jx4(q + 24);
  jxTX0 = jx4(q + 28);
  jxTY0 = jx4(q + 32);
  jxNC = %int(jx2(q + 36));
  if jxNC < 1 or jxNC > JX_COMPS or jxX1 <= jxX0 or jxY1 <= jxY0 or jxTW < 1 or jxTH < 1
     or jxTX0 > jxX0 or jxTY0 > jxY0 or jxTX0 + jxTW <= jxX0 or jxTY0 + jxTH <= jxY0
     or jxX1 > 2000000000 or jxY1 > 2000000000 or (jxX1 - jxX0) * (jxY1 - jxY0) > MAXPIX;
    return *off;
  endif;
  for c = 1 to jxNC;
    jxPre(c) = %int(%bitand(jx1(q + 35 + 3 * c) : 127)) + 1;
    jxSig(c) = %int(%shr(jx1(q + 35 + 3 * c) : 7));
    jxDX(c) = %int(jx1(q + 36 + 3 * c));
    jxDY(c) = %int(jx1(q + 37 + 3 * c));
    if jxPre(c) > 24 or jxDX(c) < 1 or jxDY(c) < 1;
      return *off;
    endif;
  endfor;
  jxSobra = 0;                             // dos muestras por pixel, como poco, a lo ancho y a lo alto
  dow imPxW > 0 and imPxH > 0 and jxSobra < 16
      and not jxPaleta and (jxX1 - jxX0) / (%shl(4 : jxSobra) * 1.0) >= imPxW and (jxY1 - jxY0) / (%shl(4 : jxSobra) * 1.0) >= imPxH;
    jxSobra += 1;
  enddo;
  nx = jxSube(jxX1 - jxTX0 : jxTW);
  ny = jxSube(jxY1 - jxTY0 : jxTH);
  if nx * ny > 65535;
    return *off;
  endif;
  jxParG = reservaCeros(jxNC : JX_PAR * 4);
  jxPar = jxParG;
  pPt = reservaCeros(nx * ny : 16);
  if jxPar = *null or pPt = *null;
    libera(pPt);
    return *off;
  endif;
  q = jxCabecera(q + jx2(q) : *off);
  if q < 0 or jxMal;
    libera(pPt);
    return *off;
  endif;
  jxNPocG = jxNPoc;
  copia(%addr(poc) : %addr(jxPoc) : 1536);
  copia(%addr(jxOrdenG) : %addr(jxOrden) : 32);
  // que trozos tiene cada tesela
  dow jx2(q) = 65424 and q + 12 <= jxN;
    t = jx2(q + 4);
    l = jx4(q + 6);
    fin = q + l;
    if l = 0 or fin > jxN;                 // el ultimo, hasta el final
      fin = jxN;
    endif;
    if l > 0 and l < 14;
      leave;
    endif;
    if t < nx * ny;
      if not jxCrece(pTp : cap : n : 1 : 24);
        bien = *off;
        leave;
      endif;
      tp(3 * n + 1) = 0;
      tp(3 * n + 2) = q + 12;
      tp(3 * n + 3) = fin;
      n += 1;
      if pt(2 * t + 1) = 0;
        pt(2 * t + 1) = n;
      else;
        tp(3 * (pt(2 * t + 2) - 1) + 1) = n;
      endif;
      pt(2 * t + 2) = n;
    endif;
    q = fin;
  enddo;
  jxPar = reserva(jxNC * JX_PAR * 4);
  if jxPar = *null;
    bien = *off;
  endif;
  // primero las cabeceras de todas: ninguna puede tener menos niveles de los que se quitan
  for c = 0 to jxNC - 1;
    pA = jxParG + c * JX_PAR * 4;
    niv = %min(niv : a(1));
  endfor;
  for t = 0 to nx * ny - 1;
    i = pt(2 * t + 1);
    dow bien and i > 0 and jxSobra > 0;
      copia(jxPar : jxParG : jxNC * JX_PAR * 4);
      jxCabecera(tp(3 * i - 1) : *on);
      for c = 0 to jxNC - 1;
        pA = jxPar + c * JX_PAR * 4;
        niv = %min(niv : a(1));
      endfor;
      i = tp(3 * i - 2);
    enddo;
  endfor;
  jxQuita = %max(0 : %min(jxSobra : niv));
  jxPaso = 1;
  igual = jxSimple;
  // cada muestra son cinco bytes, y luego uno por pixel y canal: con las medidas ya reducidas, cuatro canales del tope
  if %shr((jxX1 - jxX0) * (jxY1 - jxY0) : 2 * jxQuita) * jxNC > 4 * aEnt64(MAXPIX);
    bien = *off;
  endif;
  for c = 1 to jxNC;
    if not bien;
      leave;
    endif;
    jxPX(c) = jxSube2(jxSube(jxX0 : jxDX(c)) : jxQuita);
    jxPY(c) = jxSube2(jxSube(jxY0 : jxDY(c)) : jxQuita);
    jxPW(c) = jxSube2(jxSube(jxX1 : jxDX(c)) : jxQuita) - jxPX(c);
    jxPH(c) = jxSube2(jxSube(jxY1 : jxDY(c)) : jxQuita) - jxPY(c);
    igual = igual and jxPW(c) = jxPW(1) and jxPH(c) = jxPH(1);
  endfor;
  jxDirecto = bien and igual and jxNC <= JX_SEGUIDOS and jxPW(1) * jxPH(1) > 0 and jxPW(1) * jxPH(1) <= MAXPIX;
  if jxDirecto;
    jxPaso = jxNC;
    fSal = reservaCeros(jxPW(1) * jxPH(1) * jxNC + 1 : 1);
    bien = fSal <> *null;
  endif;
  for c = 1 to jxNC;
    if not bien;
      leave;
    endif;
    if jxDirecto;
      jxPlano(c) = fSal + c - 1;
    else;
      jxPlano(c) = reservaCeros(jxPW(c) * jxPH(c) + 1 : 1);
      bien = jxPlano(c) <> *null;
    endif;
  endfor;
  for t = 0 to nx * ny - 1;
    if not bien;
      leave;
    endif;
    if pt(2 * t + 1) = 0;
      iter;                                // no ha llegado: se queda en negro
    endif;
    if jxPar = *null;                      // el de antes se lo ha quedado el lote
      jxPar = reserva(jxNC * JX_PAR * 4);
      if jxPar = *null;
        bien = *off;
        leave;
      endif;
    endif;
    copia(jxPar : jxParG : jxNC * JX_PAR * 4);
    copia(%addr(jxOrden) : %addr(jxOrdenG) : 32);
    copia(%addr(jxPoc) : %addr(poc) : 1536);
    jxNPoc = jxNPocG;
    jxPocT = *off;
    l = 0;
    i = pt(2 * t + 1);
    dow i > 0;
      l += tp(3 * i) - tp(3 * i - 1);
      i = tp(3 * i - 2);
    enddo;
    if jxD = *null or l + 16 > jxCapD;
      libera(jxD);
      jxCapD = l + 16;
      jxD = reserva(jxCapD);
    endif;
    jxDN = 0;
    if jxD = *null or l > 2000000000;
      bien = *off;
      leave;
    endif;
    i = pt(2 * t + 1);
    dow i > 0;
      q = jxCabecera(tp(3 * i - 1) : *on);
      if q >= 0 and jx2(q) = 65427 and q + 2 < tp(3 * i);
        copia(jxD + jxDN : jxE + q + 2 : tp(3 * i) - q - 2);
        jxDN += tp(3 * i) - q - 2;
      endif;
      i = tp(3 * i - 2);
    enddo;
    x0 = %max(jxTX0 + %rem(t : nx) * jxTW : jxX0);
    y0 = %max(jxTY0 + %div(t : nx) * jxTH : jxY0);
    x1 = %min(jxTX0 + (%rem(t : nx) + 1) * jxTW : jxX1);
    y1 = %min(jxTY0 + (%div(t : nx) + 1) * jxTH : jxY1);
    if jxMal;
      bien = *off;
    elseif x1 > x0 and y1 > y0;
      // cuantas muestras tiene, y si no caben con las de antes, van esas
      l = 0;
      nt = 0;
      for c = 1 to jxNC;
        pA = jxPar + (c - 1) * JX_PAR * 4;
        nt = %max(nt : a(1) + 1);
        l += %shr(%div(x1 - x0 : jxDX(c)) * %div(y1 - y0 : jxDY(c)) : 2 * jxQuita);
      endfor;
      nt = jxNC * (JX_PAR * 4 + nt * (JX_RE * 4 + JX_BA * 16 + 16));
      if jzN > 0 and (jzN = JX_LOTE or l + llevan > JX_CABE or nt + tablas > JX_TABLAS or l > aEnt64(JX_CHICA) * jxNC);
        jxLoteHaz();
        llevan = 0;
        tablas = 0;
      endif;
      llevan += l;
      tablas += nt;
      bien = not jxMal;
      if bien;
        bien = jxTesela(x0 : y0 : x1 : y1);
      endif;
      if bien and l > aEnt64(JX_CHICA) * jxNC;           // las grandes, solas: se reparten por filas
        jxLoteHaz();
        llevan = 0;
        tablas = 0;
      endif;
    endif;
    alguna = *on;
  endfor;
  if bien and jzN > 0;
    jxLoteHaz();
  endif;
  bien = bien and not jxMal;
  libera(pPt);
  libera(pTp);
  return bien and alguna;
end-proc;

// ------------------------------------------------------------------ la imagen entera

dcl-proc jxLimpia;
  dcl-s c int(10);
  for c = 1 to JX_COMPS;
    if not jxDirecto;
      libera(jxPlano(c));
    endif;
    jxPlano(c) = *null;
  endfor;
  jzSuelta();
  for c = 1 to JX_LOTE;                    // con las tablas van jxRe, jxBa y jxSte
    libera(jzPar(c));
    libera(jzRe(c));
    libera(jzBa(c));
    libera(jzSte(c));
    libera(jzCb(c));
    libera(jzTro(c));
    libera(jzD(c));
    jzPar(c) = *null;
    jzRe(c) = *null;
    jzBa(c) = *null;
    jzSte(c) = *null;
    jzCb(c) = *null;
    jzTro(c) = *null;
    jzD(c) = *null;
    jzCapR(c) = 0;
    jzCapCb(c) = 0;
    jzCapTro(c) = 0;
    jzCapD(c) = 0;
  endfor;
  if jxPar <> jxParG;
    libera(jxPar);
  endif;
  libera(jxParG);
  libera(jxD);
  libera(jxCb);
  libera(jxPb);
  libera(jxNod);
  libera(jxTro);
  libera(jxLista);
  jxPar = *null;
  jxParG = *null;
  jxRe = *null;
  jxBa = *null;
  jxSte = *null;
  jxD = *null;
  jxCb = *null;
  jxPb = *null;
  jxNod = *null;
  jxTro = *null;
  jxLista = *null;
  jxCapD = 0;
  jxCapCb = 0;
  jxCapPb = 0;
  jxCapNod = 0;
  jxCapTro = 0;
  jxCapLis = 0;
end-proc;

// Filtro JPXDecode: deja en fSal los componentes de color, de 8 bits y seguidos, y sus medidas en jW, jH y jNc
dcl-s jxSale int(10) dim(JX_COMPS);        // el componente de cada canal, y cuantos son
dcl-s jxNSal int(10);

dcl-proc jxJunta;                          // filas [y0, y1) de los planos a fSal
  dcl-pi *n;
    y0 int(20) value;
    y1 int(20) value;
  end-pi;
  dcl-s pO pointer;
  dcl-s o  uns(3) dim(1) based(pO);
  dcl-s p1 pointer;
  dcl-s p2 pointer;
  dcl-s p3 pointer;
  dcl-s s1 uns(3) dim(1) based(p1);
  dcl-s s2 uns(3) dim(1) based(p2);
  dcl-s s3 uns(3) dim(1) based(p3);
  dcl-s w  int(20);
  dcl-s y  int(20);
  dcl-s x  int(20);
  dcl-s i  int(10);
  w = jxPW(jxSale(1));
  for y = y0 to y1 - 1;
    pO = fSal + y * w * jxNSal;
    if jxNSal = 3;
      p1 = jxPlano(jxSale(1)) + y * w;
      p2 = jxPlano(jxSale(2)) + y * w;
      p3 = jxPlano(jxSale(3)) + y * w;
      for x = 0 to w - 1;
        o(3 * x + 1) = s1(x + 1);
        o(3 * x + 2) = s2(x + 1);
        o(3 * x + 3) = s3(x + 1);
      endfor;
      iter;
    endif;
    for i = 1 to jxNSal;
      p1 = jxPlano(jxSale(i)) + y * w;
      for x = 0 to w - 1;
        o(x * jxNSal + i) = s1(x + 1);
      endfor;
    endfor;
  endfor;
end-proc;

dcl-proc fJpx;
  dcl-pi *n;
    e pointer value;
    n int(20) value;
  end-pi;
  dcl-s q     int(20) inz(0);
  dcl-s l     int(20);
  dcl-s t     int(20);
  dcl-s cor   int(20) inz(-1);             // codestream
  dcl-s enu   int(20) inz(0);              // espacio de color de colr
  dcl-s pal   int(20) inz(-1);             // pclr
  dcl-s cma   int(20) inz(-1);             // cmap
  dcl-s nCma  int(20) inz(0);
  dcl-s cde   int(20) inz(-1);             // cdef
  dcl-s can   int(10) dim(JX_COMPS);       // de que componente sale cada canal, y por que columna de la paleta
  dcl-s col   int(10) dim(JX_COMPS);
  dcl-s nCan  int(10);
  dcl-s sale  int(10) dim(JX_COMPS);       // canales de color, en orden
  dcl-s nSal  int(10) inz(0);
  dcl-s alf   int(10) inz(-1);
  dcl-s i     int(10);
  dcl-s j     int(10);
  dcl-s w     int(20);
  dcl-s h     int(20);
  dcl-s x     int(20);
  dcl-s y     int(20);
  dcl-s c     int(10);
  dcl-s tab   uns(3) dim(1024);            // paleta de un canal
  dcl-s nPal  int(20);
  dcl-s nCol  int(20);
  dcl-s pO    pointer;
  dcl-s o     uns(3) dim(1) based(pO);
  dcl-s pI    pointer;
  dcl-s s     uns(3) dim(1) based(pI);
  dcl-s paso  int(10);
  dcl-s igual ind;
  dcl-s k     int(20);
  dcl-s v1    float(8);
  dcl-s v2    float(8);
  dcl-s v3    float(8);
  jxPrepara();
  fSal = *null;
  jxE = e;
  jxN = n;
  jxMal = *off;
  jxVueltas = 0;
  jxNPoc = 0;
  jxNPocG = 0;
  jxQuita = 0;
  jxDirecto = *off;
  libera(jxAlfa);
  jxAlfa = *null;
  if jx2(0) = 65359;
    cor = 0;
  else;
    dow q + 8 <= jxN;                      // cajas de JP2
      l = jx4(q);
      t = jx4(q + 4);
      i = 8;
      if l = 1;
        l = jx4(q + 8) * 4294967296 + jx4(q + 12);
        i = 16;
      elseif l = 0;
        l = jxN - q;
      endif;
      if t = clave('jp2h');                // dentro lleva otras
        q += i;
        iter;
      elseif t = clave('jp2c');
        cor = q + i;
        leave;
      endif;
      if l < i or l > jxN;
        leave;
      endif;
      if t = clave('colr') and enu = 0;
        enu = -1;
        if jx1(q + i) = 1;
          enu = jx4(q + i + 3);
        endif;
      elseif t = clave('pclr');
        pal = q + i;
      elseif t = clave('cmap');
        cma = q + i;
        nCma = %div(l - i : 4);
      elseif t = clave('cdef');
        cde = q + i;
      endif;
      q += l;
    enddo;
    if cor < 0;                            // cajas rotas: se busca el comienzo
      for q = 0 to jxN - 4;
        if jx4(q) = 4283432785;
          cor = q;
          leave;
        endif;
      endfor;
    endif;
  endif;
  jxPaleta = jxIndice or (pal >= 0 and cma >= 0);
  jxSimple = cde < 0 and (pal < 0 or cma < 0 or jxIndice);
  if cor >= 0;
    if not jxCorriente(cor);
      libera(fSal);                        // a medias
      fSal = *null;
    else;
      // canales: los componentes, o los que dice cmap si hay paleta
      nCan = jxNC;
      for i = 1 to jxNC;
        can(i) = i;
        col(i) = -1;
      endfor;
      nPal = 0;
      if pal >= 0 and cma >= 0 and not jxIndice;
        nPal = jx2(pal);
        nCol = jx1(pal + 2);
        nCan = %int(%min(nCma : JX_COMPS));
        for i = 1 to nCan;
          can(i) = %int(jx2(cma + 4 * i - 4)) + 1;
          col(i) = %si(jx1(cma + 4 * i - 2) = 1 : %int(jx1(cma + 4 * i - 1)) : -1);
          if can(i) > jxNC or col(i) >= nCol;
            can(i) = 1;
            col(i) = -1;
          endif;
        endfor;
      endif;
      for i = 1 to nCan;                   // cdef dice cual es la opacidad y el orden de los de color
        sale(i) = i;
      endfor;
      nSal = nCan;
      if cde >= 0;
        nSal = 0;
        for i = 1 to nCan;
          sale(i) = 0;
        endfor;
        for j = 0 to %int(%min(jx2(cde) : JX_COMPS)) - 1;
          i = %int(jx2(cde + 2 + 6 * j)) + 1;
          x = jx2(cde + 4 + 6 * j);
          y = jx2(cde + 6 + 6 * j);
          if i <= nCan;
            if x = 0 and y >= 1 and y <= nCan;
              sale(y) = i;
            elseif x = 1 or x = 2;
              alf = i;
            endif;
          endif;
        endfor;
        for i = 1 to nCan;
          if sale(i) > 0;
            nSal += 1;
            sale(nSal) = sale(i);
          endif;
        endfor;
      endif;
      if nSal > 4 and pal >= 0 and cma >= 0 and not jxIndice;      // una paleta que no se usa no quita canales
        nSal = 3;
      endif;
      w = jxPW(1);
      h = jxPH(1);
      for i = 2 to jxNC;                   // las medidas, del que tenga mas muestras
        w = %max(w : jxPW(i));
        h = %max(h : jxPH(i));
      endfor;
      if not jxDirecto and nSal > 0 and w * h * nSal > 0 and w * h <= MAXPIX;
        fSal = reserva(w * h * nSal + 1);
        if alf > 0;
          jxAlfa = reserva(w * h + 1);
        endif;
      endif;
      igual = fSal <> *null and alf < 1;  // lo corriente: cada canal, un componente entero, tal cual
      for i = 1 to nSal;
        if sale(i) < 1 or col(%max(sale(i) : 1)) >= 0 or jxPW(can(%max(sale(i) : 1))) <> w or jxPH(can(%max(sale(i) : 1))) <> h;
          igual = *off;
        else;
          jxSale(i) = can(sale(i));
        endif;
      endfor;
      if igual and not jxDirecto;
        jxNSal = nSal;
        jxHaz(JX_JUNTA : h : 16 : w * h * nSal);
      endif;
      for i = 1 to nSal + 1;
        if igual;
          leave;
        endif;
        pO = fSal + i - 1;
        paso = nSal;
        c = 0;
        if i <= nSal;
          c = sale(i);
        elseif alf > 0 and jxAlfa <> *null;
          pO = jxAlfa;
          paso = 1;
          c = alf;
        endif;
        if fSal = *null or c = 0;
          iter;
        endif;
        j = col(c);
        c = can(c);
        if j >= 0;                         // valores de esa columna de la paleta, a 8 bits
          x = 0;
          for k = 0 to nCol - 1;
            if k < j;
              x += %shr(%bitand(jx1(pal + 3 + k) : 127) + 8 : 3);
            endif;
          endfor;
          y = 0;
          for k = 0 to nCol - 1;
            y += %shr(%bitand(jx1(pal + 3 + k) : 127) + 8 : 3);
          endfor;
          for k = 0 to 255;
            q = k;
            if jxPre(c) < 8;               // el indice venia estirado a 8 bits
              q = %int(k * (%shl(1 : jxPre(c)) - 1) / 255.0 + 0.5);
            endif;
            q = %min(q : %max(nPal - 1 : 0));
            tab(k + 1) = jx1(pal + 3 + nCol + q * y + x);
          endfor;
        endif;
        for y = 0 to h - 1;
          if jxPW(c) < 1 or jxPH(c) < 1;   // un componente vacio vale cero
            for x = 0 to w - 1;
              o(x * paso + 1) = 0;
            endfor;
            pO += w * paso;
            iter;
          endif;
          pI = jxPlano(c) + %min(%div(y * jxPH(c) : h) : jxPH(c) - 1) * jxPW(c);
          if j >= 0;
            for x = 0 to w - 1;
              o(x * paso + 1) = tab(s(%div(x * jxPW(c) : w) + 1) + 1);
            endfor;
          elseif jxPW(c) = w;
            for x = 0 to w - 1;
              o(x * paso + 1) = s(x + 1);
            endfor;
          else;
            for x = 0 to w - 1;
              o(x * paso + 1) = s(%div(x * jxPW(c) : w) + 1);
            endfor;
          endif;
          pO += w * paso;
        endfor;
      endfor;
      if fSal <> *null and enu = 18 and nSal = 3;       // sYCC
        pO = fSal;
        for k = 0 to w * h - 1;
          v1 = o(3 * k + 1);
          v2 = o(3 * k + 2) - 128.0;
          v3 = o(3 * k + 3) - 128.0;
          o(3 * k + 1) = %int(entre(v1 + 1.402 * v3 : 0 : 255) + 0.5);
          o(3 * k + 2) = %int(entre(v1 - 0.344136 * v2 - 0.714136 * v3 : 0 : 255) + 0.5);
          o(3 * k + 3) = %int(entre(v1 + 1.772 * v2 : 0 : 255) + 0.5);
        endfor;
      endif;
      if fSal <> *null;
        jW = %int(w);
        jH = %int(h);
        jNc = nSal;
        fTam = w * h * nSal;
        fJpeg = *on;
        jxHay = *on;
        jxBits = jxPre(1);
        imPart = imPart or jxQuita > 0;
      endif;
    endif;
  endif;
  jxLimpia();
end-proc;
