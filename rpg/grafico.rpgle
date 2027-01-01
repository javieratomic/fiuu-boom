**FREE
// Fiuu-Boom: estado grafico, capas, caminos, rasterizador y composicion.

dcl-c MAXESTADO 65536;
dcl-c NE        64;          // numeros por nivel de estado

// Que hay en cada sitio del estado
dcl-c G_CTM     0;           // 1-6
dcl-c G_REC     6;           // 7-10: recorte rectangular x0 y0 x1 y1, en pixeles enteros
dcl-c G_GROSOR  11;
dcl-c G_REMATE  12;
dcl-c G_UNION   13;
dcl-c G_INGLETE 14;
dcl-c G_NGUION  15;
dcl-c G_FASE    16;
dcl-c G_GUION   16;          // 17-32; si son mas, en 17 el sitio donde estan (guiones.rpgle)
dcl-c G_FUSION  33;
dcl-c G_AIS     34;          // 1: la opacidad y la mascara suave son forma (/AIS); solo se nota en un knockout
dcl-c G_RELL    40;          // relleno: r g b espacio patron alfa, en 41-46; en 40, la matriz del patron (baseApunta)
dcl-c G_TRAZ    50;          // trazo: lo mismo, en 51-56 y 50
dcl-c C_ESP     4;
dcl-c C_PAT     5;
dcl-c C_ALFA    6;

dcl-s estados  float(8) dim(4194304);      // MAXESTADO * NE; solo ocupa lo que se usa
dcl-s nivel    int(10);
dcl-s pG       pointer;
dcl-s g        float(8) dim(NE) based(pG);
// Muchos q seguidos sin cambiar nada entre ellos se cuentan, sin gastar un nivel en cada uno. Los de menos adentro no: hay quien
// mira los niveles (menudo.rpgle, entre otros), y ahi no estorban
dcl-c Q_HONDO  512;
dcl-s qIguales int(20) dim(MAXESTADO);      // cuantos mas hay en este nivel, iguales al de debajo
dcl-s pRecorte pointer dim(MAXESTADO);      // mascara de recorte (uns(3) por pixel) o *null
dcl-s esMio    ind dim(MAXESTADO);          // la creo este nivel: la puede cambiar y la libera
dcl-c MAXMASC  512;          // tope habitual: cada una ocupa como la pagina
dcl-c REC_BYTES 536870912;   // para pasar de ese numero con recortes de un byte por pixel
dcl-s nMias    int(10);
dcl-s tamMio   int(20) dim(MAXESTADO);      // bytes de esa mascara, para poder reutilizarla
dcl-s pSuave   pointer dim(MAXESTADO);      // mascara suave (float(4) por pixel) o *null
dcl-s suaveMio ind dim(MAXESTADO);

// Un recorte de rectangulos derechos que no caen justo en pixeles (la /BBox de un formulario, un «re W n») solo se nota en
// las filas y columnas de los bordes. De cada nivel, ocho numeros: 1 si su mascara es asi; sus pixeles x0 y0 x1 y1; y lo que
// dejan pasar (de 0 a 255) la columna de la izquierda, las de dentro y la de la derecha, de ocho en ocho bits, en la fila de
// arriba, en las de dentro y en la de abajo.
dcl-s czCaja   int(10) dim(524288);   // MAXESTADO * 8
// Y como todas las filas de dentro son iguales, de esas mascaras solo se escriben tres filas: la de arriba, la siguiente y la de
// abajo. Quien las lea pide la fila con czFila(), o llama antes a czEntera() si la quiere entera.
dcl-s czDueno  int(10) dim(MAXESTADO);      // el nivel que puso la mascara
dcl-s czFalta  ind dim(MAXESTADO);          // y si esta sin las filas de dentro (en el del dueno)

dcl-s ancho    int(10);
dcl-s alto     int(10);
dcl-s pCapa    pointer;      // capa activa: r g b a en float(4), con r g b multiplicados por a
dcl-s capaKo   ind;          // la capa es un grupo knockout, o lleva su forma: todo pasa por el caso general de pintaFila
// Lo que quita un objeto de un grupo knockout es su forma, no su opacidad (ISO 32000, 11.4.6), y la de un grupo de dentro es la
// union de las de sus cosas: si alguna se transparenta, su capa la lleva aparte. Los dos solo valen con capaKo
dcl-s capaSuma ind;          // la capa lleva su forma, pero no es knockout: lo suyo se acumula
dcl-s pForma   pointer;      // forma de la capa activa, float(4) por pixel, o *null
dcl-s numHilos int(10);
// Dentro de un grupo que se pinta sin capa (grupoAqui, en pagina.rpgle), el del grupo: C_ALFA ya lo lleva multiplicado, y lo que se
// lee de un estado grafico (aplicaGs), el unico sitio donde cambia dentro de uno, se multiplica por el. Fuera, 1
dcl-s grAlfa   float(8) inz(1);

dcl-proc apila;
  dcl-pi *n ind;
  end-pi;
  if nivel >= MAXESTADO;
    falla('demasiados q anidados');
    return *off;
  endif;
  nivel += 1;
  copia(%addr(estados) + (nivel - 1) * 512 : %addr(estados) + (nivel - 2) * 512 : 512);
  pG = %addr(estados) + (nivel - 1) * 512;
  pRecorte(nivel) = pRecorte(nivel - 1);
  pSuave(nivel) = pSuave(nivel - 1);
  if pRecorte(nivel) <> *null;
    copia(%addr(czCaja) + (nivel - 1) * 32 : %addr(czCaja) + (nivel - 2) * 32 : 32);
    czDueno(nivel) = czDueno(nivel - 1);
  endif;
  esMio(nivel) = *off;
  suaveMio(nivel) = *off;
  qIguales(nivel) = 0;
  return *on;
end-proc;

// Un q del contenido que empezo en el nivel suelo. *off si no cabe
dcl-proc apilaQ;
  dcl-pi *n ind;
    suelo int(10) value;
  end-pi;
  dcl-s a uns(20) dim(NE) based(pG);          // los bits: un -0 no es un 0
  dcl-s p pointer;
  dcl-s b uns(20) dim(NE) based(p);
  dcl-s i int(10);
  if nivel > Q_HONDO and nivel > suelo and reEstado = 0;
    if not esMio(nivel) and not suaveMio(nivel) and pRecorte(nivel) = pRecorte(nivel - 1) and pSuave(nivel) = pSuave(nivel - 1)
       and (apN = 0 or apNivel(%max(apN : 1)) < nivel);
      p = pG - 512;
      i = 1;
      dow i <= NE;
        if a(i) <> b(i);
          leave;
        endif;
        i += 1;
      enddo;
      if i > NE;
        qIguales(nivel) = qIguales(nivel) + 1;
        return *on;
      endif;
    endif;
  endif;
  if nivel >= MAXESTADO - 512;                // lo que falta, para los demas
    return *off;
  endif;
  return apila();
end-proc;

// Y su Q
dcl-proc desapilaQ;
  dcl-s n int(20);
  n = qIguales(nivel);
  desapila();
  if n > 0;                                   // sigue en ese nivel, como estaba al entrar
    if apila();
      qIguales(nivel) = n - 1;
    endif;
  endif;
end-proc;

dcl-proc desapila;
  dow apN > 0 and apNivel(%max(apN : 1)) >= nivel;
    apCierra();                  // recortes aplazados de este nivel (aplaza.rpgle)
  enddo;
  if esMio(nivel);
    sueltaMascara(pRecorte(nivel) : tamMio(nivel));
    tamMio(nivel) = 0;
    nMias -= 1;
  endif;
  if suaveMio(nivel);
    if frN > 0;
      franjasVuelca();           // que aun la necesitan
    endif;
    sueltaMascara(pSuave(nivel) : 0);
    nMias -= 1;
  endif;
  esMio(nivel) = *off;
  suaveMio(nivel) = *off;
  if nivel > 1;
    nivel -= 1;
  endif;
  pG = %addr(estados) + (nivel - 1) * 512;
end-proc;

// La fila de la mascara del nivel k donde esta lo que deja pasar la fila y
dcl-proc czFila;
  dcl-pi *n int(20);
    k int(10) value;
    y int(10) value;
  end-pi;
  if czFalta(czDueno(k)) and y > czCaja(k * 8 - 5) and y < czCaja(k * 8 - 3) - 1;
    return czCaja(k * 8 - 5) + 1;
  endif;
  return y;
end-proc;

// Que la mascara de ahora tenga todas sus filas
dcl-proc czEntera;
  dcl-s y int(20);
  dcl-s a int(10);
  dcl-s n int(20);
  dcl-s p pointer;
  if pRecorte(nivel) = *null;
    return;
  endif;
  if not czFalta(czDueno(nivel));
    return;
  endif;
  a = czCaja(nivel * 8 - 6);
  n = czCaja(nivel * 8 - 4) - a;
  p = pRecorte(nivel) + (aEnt64(czCaja(nivel * 8 - 5)) + 1) * ancho + a;
  for y = 1 to czCaja(nivel * 8 - 3) - czCaja(nivel * 8 - 5) - 3;
    copia(p + y * ancho : p : n);
  endfor;
  czFalta(czDueno(nivel)) = *off;
end-proc;

dcl-proc nuevaCapa;
  dcl-pi *n pointer;
  end-pi;
  dcl-s n int(20);
  dcl-s p pointer;
  n = ancho;
  p = reservaCeros(n * alto : 16);
  if p = *null;
    falla('no hay memoria para una capa');
  endif;
  return p;
end-proc;

// La de un grupo suele quedarse casi entera sin tocar. Detras de sus pixeles lleva, por fila, de que columna a que columna se ha
// pintado (dos int(10)): fuera de ahi es transparente, y no hace falta ni leerla. Lo apunta capaMarca(), que llaman liVale,
// liPrepara, liCaja y liCubre. Cuando ya no hace falta se queda para la siguiente, que solo limpia lo tocado: devolverla y
// estrenar otra costaba mas que componerla.
dcl-c MAXCASUE 6;             // si caben en CA_TOPE: las mascaras y los grupos se anidan
dcl-c CA_TOPE  536870912;    // bytes de las que se guardan, entre todas
dcl-c CA_GRANDE 67108864;    // y de una que no se deja para una pagina de otro tamano
dcl-c MAXVIVA  16;
dcl-s caSue    pointer dim(MAXCASUE);
dcl-s nCaSue   int(10);
dcl-s caAncho  int(10);      // todas miden esto
dcl-s caAlto   int(10);
dcl-s caViva   pointer dim(MAXVIVA);   // las que se estan usando
dcl-c MAXMAS   256;
dcl-s caMas    pointer dim(MAXMAS);    // y las que no caben ahi: grupos unos dentro de otros
dcl-s nCaMas   int(10);
dcl-c CA_HONDAS 40;                    // tantas se admiten siempre; mas, si entre todas no pasan de estos bytes, contando
                                       // que cada una puede llevar ademas su fondo
dcl-c CA_TODAS 2147483648;
dcl-s nCaViva  int(10);

dcl-proc capaDeGrupo;
  dcl-pi *n pointer;
  end-pi;
  dcl-s n int(20);
  dcl-s p pointer;
  dcl-s libre ind;
  if not ptCabeCapa(nCaViva + nCaMas);
    return *null;
  endif;
  if nCaViva >= MAXVIVA;
    if nCaMas >= MAXMAS or MAXVIVA + nCaMas >= CA_HONDAS and aEnt64(MAXVIVA + nCaMas) * ancho * alto * 32 > CA_TODAS;
      cortes += 1;
      falla('~demasiados grupos anidados');
      return *null;
    endif;
    p = nuevaCapa();
    if p <> *null;
      nCaMas += 1;
      caMas(nCaMas) = p;
    endif;
    return p;
  endif;
  capasFuera(0);
  if nCaSue > 0;
    p = caSue(nCaSue);
    nCaSue -= 1;
    cpDe = p;
    libre = coLibre;
    coLibre = *on;                       // no toca la pagina
    obra(OB_CERO : 0 : alto : %int(%div(capaTocado(p) : %max(1 : alto))) + 1 : 16);
    coLibre = libre;
  else;
    n = ancho;
    p = reservaCeros((n * 16 + 8) * alto : 1);
    if p = *null;
      falla('no hay memoria para una capa');
      return p;
    endif;
  endif;
  nCaViva += 1;
  caViva(nCaViva) = p;
  return p;
end-proc;

dcl-proc capasFuera;         // las guardadas de otro tamano, si pasan de n bytes
  dcl-pi *n;
    n int(20) value;
  end-pi;
  if (caAncho <> ancho or caAlto <> alto) and aEnt64(caAncho) * caAlto * 16 > n;
    dow nCaSue > 0;
      libera(caSue(nCaSue));
      nCaSue -= 1;
    enddo;
  endif;
end-proc;

// Las mascaras suaves que se sueltan, igual: valen para otra de las mismas medidas. Delante de sus numeros llevan sus bytes, la caja
// fuera de la cual todo es cero, que es lo que hay que limpiar la vez siguiente (suaveFila), y el ancho y el alto: con los mismos
// bytes, una pagina de pie y otra apaisada no tienen las filas en el mismo sitio. Y detras, de que salio (SU_CLAVE): mientras su
// sitio no haga falta sigue hecha, y la misma mascara puesta miles de veces no se vuelve a dibujar.
dcl-c SU_CABE 192;
dcl-c SU_CLAVE 64;           // donde va eso: SU_NUM numeros, y si el primero es 0, no se sabe
dcl-c SU_NUM 15;
dcl-c SU_TOPE 134217728;     // bytes de las guardadas
dcl-c SU_MAX  16;            // y cuantas, si alguna se repite. Si no, dos
dcl-s suLibre pointer dim(SU_MAX);          // delante, la que hace mas que se solto
dcl-s suN     int(10);
dcl-s suVuelve ind;                // alguna se ha dibujado dos veces
dcl-s suVistas int(20) dim(256);   // resumen de las claves de las ultimas dibujadas
dcl-s suAntes int(10) dim(4);      // la caja de la ultima que se ha pedido: nada, si es nueva
dcl-s cortes  int(20);             // lo que se ha dejado sin dibujar por ir dentro de si mismo o demasiado hondo: en otro sitio puede salir

// Todo lo que decide una mascara. Donde se pide, solo si por eso le falta algo (cortes): entonces no vale para otro sitio, y va en el
// ultimo numero (suaveDonde). Con un 0, esta entera
dcl-proc suaveClave;
  dcl-pi *n;
    sm       int(20) value;
    recursos int(20) value;
    pC       pointer value;
  end-pi;
  dcl-s cla float(8) dim(SU_NUM) based(pC);
  dcl-s k   int(10);
  cla(1) = sm + 1;
  cla(2) = recursos;
  for k = 1 to 6;
    cla(2 + k) = g(k);
  endfor;
  for k = 1 to 4;
    cla(8 + k) = g(G_REC + k);
  endfor;
  cla(13) = grAlfa;
  cla(14) = %si(enTextura : 1 : 0) + %si(rehecho : 2 : 0);
  cla(15) = 0;
end-proc;

dcl-proc suaveDonde;               // dentro de que se esta: lo hondo que se va, y los formularios, patrones y letras que hay a medias
  dcl-pi *n float(8);
    prof int(10) value;
  end-pi;
  dcl-s v int(20) dim(7);
  v(1) = prof;
  v(2) = nMias;
  v(3) = nCaViva + nCaMas;
  v(4) = enTipo3;
  v(5) = esHondo;
  v(6) = resumen(%addr(fmPila) : fmN * 8);
  v(7) = resumen(%addr(moPat) : moHay * 8);
  return %bitand(resumen(%addr(v) : 56) : 4503599627370495) + 1;
end-proc;

dcl-proc suaveEsa;                 // esa mascara salio de esa clave: entera, o cortada en este mismo sitio
  dcl-pi *n ind;
    p    pointer value;
    pC   pointer value;
    prof int(10) value;
  end-pi;
  dcl-s cla float(8) dim(SU_NUM) based(p);
  p += SU_CLAVE;
  if compara(p : pC : (SU_NUM - 1) * 8) <> 0;
    return *off;
  elseif cla(SU_NUM) = 0;
    return *on;
  elseif cla(SU_NUM) <> suaveDonde(prof);
    return *off;
  endif;
  cortes += 1;                     // a lo que la lleva dentro tambien le falta
  return *on;
end-proc;

dcl-proc suaveTope;                // cuantas se guardan de n bytes
  dcl-pi *n int(10);
    n int(20) value;
  end-pi;
  return %int(%min(%si(suVuelve : SU_MAX : 2) : %div(SU_TOPE : n)));
end-proc;

dcl-proc suaveBytes;               // los de una que se esta usando
  dcl-pi *n int(20);
    p pointer value;
  end-pi;
  dcl-s t int(20) dim(1) based(p);
  if p = *null;
    return 0;
  endif;
  p -= SU_CABE;
  return t(1);
end-proc;

dcl-proc suaveSaca;                // quita la i de las guardadas
  dcl-pi *n pointer;
    i int(10) value;
  end-pi;
  dcl-s p pointer;
  p = suLibre(i);
  for i = i to suN - 1;
    suLibre(i) = suLibre(i + 1);
  endfor;
  suN -= 1;
  return p;
end-proc;

dcl-proc suaveVieja;               // la que menos falta hace: una que no se sabe de que es, o la mas vieja
  dcl-pi *n int(10);
  end-pi;
  dcl-s i int(10);
  dcl-s p pointer;
  dcl-s cla float(8) dim(1) based(p);
  for i = 1 to suN;
    p = suLibre(i) + SU_CLAVE;
    if cla(1) = 0;
      return i;
    endif;
  endfor;
  return 1;
end-proc;

dcl-proc suavePide;
  dcl-pi *n pointer;
    n int(20) value;         // bytes
  end-pi;
  dcl-s p pointer;
  dcl-s t int(20) dim(1) based(p);
  dcl-s c int(10) dim(8) based(p);
  dcl-s i int(10);
  if not ptCabe(n);
    return *null;
  endif;
  for i = suN downto 1;
    p = suLibre(i);
    if t(1) <> n or c(7) <> ancho or c(8) <> alto;
      libera(suaveSaca(i));
    endif;
  endfor;
  if suN > 0;
    i = suaveVieja();
    p = suLibre(i);
    if t(9) = 0 or suN >= suaveTope(n);        // en t(9), su clave: antes de pedir memoria, la que no se sabe de que es
      suaveSaca(i);
      copia(%addr(suAntes) : p + 8 : 16);
      llena(p + SU_CLAVE : 0 : SU_NUM * 8);
      return p + SU_CABE;
    endif;
  endif;
  llena(%addr(suAntes) : 0 : 16);
  p = reservaCeros(n + SU_CABE : 1);
  if p = *null;
    return p;
  endif;
  t(1) = n;
  c(7) = ancho;
  c(8) = alto;
  return p + SU_CABE;
end-proc;

dcl-proc suaveSuelta;
  dcl-pi *n;
    p pointer value;
  end-pi;
  dcl-s t int(20) dim(1) based(p);
  if p = *null;
    return;
  endif;
  p -= SU_CABE;
  if suaveTope(t(1)) < 1;
    libera(p);
    return;
  endif;
  dow suN >= suaveTope(t(1));
    libera(suaveSaca(suaveVieja()));
  enddo;
  suN += 1;
  suLibre(suN) = p;
end-proc;

dcl-proc suaveTira;                // ninguna guardada
  dow suN > 0;
    libera(suaveSaca(suN));
  enddo;
end-proc;

dcl-proc suaveBusca;               // una de las guardadas que salio de esa clave, o *null
  dcl-pi *n pointer;
    pC   pointer value;
    prof int(10) value;
  end-pi;
  dcl-s i int(10);
  dcl-s h int(20);
  dcl-s p pointer;
  dcl-s c int(10) dim(8) based(p);
  for i = suN downto 1;
    p = suLibre(i);
    if c(7) = ancho and c(8) = alto and suaveEsa(p : pC : prof);
      return suaveSaca(i) + SU_CABE;
    endif;
  endfor;
  h = resumen(pC : SU_NUM * 8);
  i = %int(%bitand(h : 255)) + 1;
  suVuelve = suVuelve or suVistas(i) = h;
  suVistas(i) = h;
  return *null;
end-proc;

dcl-proc capaTocado;         // pixeles tocados
  dcl-pi *n int(20);
    p pointer value;
  end-pi;
  dcl-s pV pointer;
  dcl-s v  int(10) dim(1) based(pV);
  dcl-s y  int(10);
  dcl-s n  int(20) inz(0);
  pV = p + aEnt64(ancho) * alto * 16;
  for y = 0 to alto - 1;
    n += v(2 * y + 2) - v(2 * y + 1);
  endfor;
  return n;
end-proc;

dcl-proc capaCero;           // limpia lo tocado de la fila y
  dcl-pi *n;
    p pointer value;
    y int(10) value;
  end-pi;
  dcl-s pV pointer;
  dcl-s v  int(10) dim(2) based(pV);
  pV = p + aEnt64(ancho) * alto * 16 + aEnt64(y) * 8;
  llena(p + (aEnt64(y) * ancho + v(1)) * 16 : 0 : aEnt64(v(2) - v(1)) * 16);
  v(1) = 0;
  v(2) = 0;
end-proc;

dcl-proc capaSuelta;         // la que salio de capaDeGrupo ya no hace falta
  dcl-pi *n;
    p  pointer value;
  end-pi;
  dcl-s i int(10);
  if p = *null;
    return;
  endif;
  for i = nCaViva downto 1;
    if caViva(i) = p;
      nCaViva -= 1;
      caViva(i) = caViva(nCaViva + 1);
      if nCaSue < MAXCASUE and aEnt64(nCaSue + 1) * ancho * alto * 16 <= CA_TOPE and (nCaSue = 0 or (caAncho = ancho and caAlto = alto));
        nCaSue += 1;
        caSue(nCaSue) = p;
        caAncho = ancho;
        caAlto = alto;
        return;
      endif;
      leave;
    endif;
  endfor;
  for i = nCaMas downto 1;
    if caMas(i) = p;
      caMas(i) = caMas(nCaMas);
      nCaMas -= 1;
      leave;
    endif;
  endfor;
  libera(p);
end-proc;

dcl-proc capaMarca;          // se van a pintar los pixeles [a, z) de la fila y. Vale entre hilos si cada fila es de uno
  dcl-pi *n;
    p pointer value;
    y int(10) value;
    a int(10) value;
    z int(10) value;
  end-pi;
  dcl-s i  int(10);
  dcl-s pV pointer;
  dcl-s v  int(10) dim(2) based(pV);
  for i = nCaViva downto 1;
    if caViva(i) = p;
      if z <= a;
        return;
      endif;
      pV = p + aEnt64(ancho) * alto * 16 + aEnt64(y) * 8;
      if v(2) <= v(1);
        v(1) = a;
        v(2) = z;
      else;
        v(1) = %min(v(1) : a);
        v(2) = %max(v(2) : z);
      endif;
      return;
    endif;
  endfor;
end-proc;

dcl-proc capaAcota;          // deja [a, z) en lo tocado de esa fila, si se sabe
  dcl-pi *n;
    p pointer value;
    y int(10) value;
    a int(10);
    z int(10);
  end-pi;
  dcl-s i  int(10);
  dcl-s pV pointer;
  dcl-s v  int(10) dim(2) based(pV);
  for i = nCaViva downto 1;
    if caViva(i) = p;
      pV = p + aEnt64(ancho) * alto * 16 + aEnt64(y) * 8;
      a = %max(a : v(1));
      z = %max(a : %min(z : v(2)));
      return;
    endif;
  endfor;
end-proc;

// Encoge la caja a lo tocado en la capa, si se sabe: lo demas es transparente. Puede quedar vacia
dcl-proc capaCaja;
  dcl-pi *n;
    p  pointer value;
    x0 int(10);
    y0 int(10);
    x1 int(10);
    y1 int(10);
  end-pi;
  dcl-s i  int(10);
  dcl-s y  int(10);
  dcl-s a  int(10);
  dcl-s z  int(10);
  dcl-s f0 int(10);
  dcl-s f1 int(10);
  dcl-s pV pointer;
  dcl-s v  int(10) dim(2) based(pV);
  for i = nCaViva downto 1;
    if caViva(i) = p;
      a = x1;
      z = x0;
      f0 = y1;
      f1 = y0;
      for y = y0 to y1 - 1;
        pV = p + aEnt64(ancho) * alto * 16 + aEnt64(y) * 8;
        if v(2) > v(1) and v(1) < x1 and v(2) > x0;
          a = %min(a : v(1));
          z = %max(z : v(2));
          f0 = %min(f0 : y);
          f1 = y + 1;
        endif;
      endfor;
      x0 = %max(x0 : a);
      x1 = %max(x0 : %min(x1 : z));
      y0 = %min(y1 : %max(y0 : f0));
      y1 = %max(y0 : %min(y1 : f1));
      return;
    endif;
  endfor;
end-proc;

// r = a x b (primero a, luego b), los tres en formato PDF
dcl-proc multiplica;
  dcl-pi *n;
    pA pointer value;
    pB pointer value;
    pR pointer value;
  end-pi;
  dcl-s a float(8) dim(6) based(pA);
  dcl-s b float(8) dim(6) based(pB);
  dcl-s t float(8) dim(6);
  t(1) = a(1) * b(1) + a(2) * b(3);
  t(2) = a(1) * b(2) + a(2) * b(4);
  t(3) = a(3) * b(1) + a(4) * b(3);
  t(4) = a(3) * b(2) + a(4) * b(4);
  t(5) = a(5) * b(1) + a(6) * b(3) + b(5);
  t(6) = a(5) * b(2) + a(6) * b(4) + b(6);
  copia(pR : %addr(t) : 48);
end-proc;

dcl-proc invierte;
  dcl-pi *n ind;
    pM pointer value;
    pR pointer value;
  end-pi;
  dcl-s m   float(8) dim(6) based(pM);
  dcl-s t   float(8) dim(6);
  dcl-s det float(8);
  det = m(1) * m(4) - m(2) * m(3);
  if not (%abs(det) > 1e-30 and %abs(det) < 1e30);
    return *off;
  endif;
  t(1) = m(4) / det;
  t(2) = -m(2) / det;
  t(3) = -m(3) / det;
  t(4) = m(1) / det;
  t(5) = (m(3) * m(6) - m(4) * m(5)) / det;
  t(6) = (m(2) * m(5) - m(1) * m(6)) / det;
  copia(pR : %addr(t) : 48);
  return *on;
end-proc;

// Numero metido en un rango (un NaN da el minimo)
dcl-proc entre;
  dcl-pi *n float(8);
    x float(8) value;
    a float(8) value;
    b float(8) value;
  end-pi;
  if x > a;
    if x < b;
      return x;
    endif;
    return b;
  endif;
  return a;
end-proc;

// ------------------------------------------------------------------ camino, en unidades de usuario
dcl-c CU_TOPE 400;           // trozos de una curva, como mucho (curva)
dcl-c CU_POCOS 16;
dcl-c CU_MUCHOS 16777216;    // puntos de curvas de mas trozos que esos que se admiten en un camino antes de recortarlas
dcl-s cuTope  int(10) inz(CU_TOPE);
dcl-s cuGasta int(20);       // los que lleva
dcl-c MAXCAMINO 200000000;   // puntos
dcl-s pCx     pointer;
dcl-s pCy     pointer;
dcl-s pCm     pointer;       // 1: empieza subcamino; 2: sigue; 3: sigue y lo cierra
dcl-s nCam    int(20);
dcl-s capCam  int(20);
dcl-s camX    float(8);      // punto actual
dcl-s camY    float(8);
dcl-s iniX    float(8);
dcl-s iniY    float(8);

dcl-proc punto;
  dcl-pi *n;
    x float(8) value;
    y float(8) value;
    m int(10) value;
  end-pi;
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  dcl-s cm uns(3) dim(1) based(pCm);
  dcl-s a  pointer;
  dcl-s b  pointer;
  dcl-s c  pointer;
  if nCam >= capCam;
    if capCam >= MAXCAMINO;
      falla('~camino con demasiados puntos');
      capCam = 0;
      nCam = 0;
      cuTope = 0;
    endif;
    if cuTope = 0;                 // el resto de uno que no ha cabido
      return;
    endif;
    capCam = %max(1024 : %min(capCam * 2 : MAXCAMINO));
    a = amplia(pCx : capCam * 8);
    pCx = %si(a = *null : pCx : a);
    b = amplia(pCy : capCam * 8);
    pCy = %si(b = *null : pCy : b);
    c = amplia(pCm : capCam);
    pCm = %si(c = *null : pCm : c);
    if a = *null or b = *null or c = *null;
      falla('no hay memoria para el camino');
      capCam = 0;
      nCam = 0;
      return;
    endif;
  endif;
  if m > 1 and nCam = 0;
    m = 1;
  endif;
  nCam += 1;
  cx(nCam) = x;
  cy(nCam) = y;
  cm(nCam) = m;
  camX = x;
  camY = y;
  if m = 1;
    iniX = x;
    iniY = y;
  endif;
end-proc;

dcl-proc cierraCamino;
  dcl-s cm uns(3) dim(1) based(pCm);
  if nCam = 0;
    return;
  endif;
  if cm(nCam) <> 3;
    punto(iniX : iniY : 3);
  endif;
end-proc;

// Tras cerrar, lo siguiente sale del principio del subcamino
dcl-proc sigue;
  dcl-s cm uns(3) dim(1) based(pCm);
  if nCam > 0 and cm(%max(nCam : 1)) = 3;
    punto(iniX : iniY : 1);
  endif;
end-proc;

// ¿El punto (x, y) esta en el segmento que va del origen a (dx, dy)?
dcl-proc enCuerda;
  dcl-pi *n ind;
    dx float(8) value;
    dy float(8) value;
    x  float(8) value;
    y  float(8) value;
  end-pi;
  dcl-s l float(8);
  dcl-s p float(8);
  l = dx * dx + dy * dy;
  p = x * dx + y * dy;
  return %abs(dx * y - dy * x) <= 1e-12 * l and p >= 0 and p <= l;
end-proc;

// Trozos de una curva, como mucho cuTope. En un camino de millones de curvas que se salen de la pagina serian cientos de puntos por
// cada una, y no se notan: ahi, menos (caLee, en camino.rpgle). Con 0, el camino no cabe: lo que falta de el se tira
dcl-proc curva;
  dcl-pi *n;
    x1 float(8) value;
    y1 float(8) value;
    x2 float(8) value;
    y2 float(8) value;
    x3 float(8) value;
    y3 float(8) value;
  end-pi;
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  dcl-s cm uns(3) dim(1) based(pCm);
  dcl-s x0 float(8);
  dcl-s y0 float(8);
  dcl-s cu float(8) dim(802) static;
  dcl-s n  int(10);
  dcl-s i  int(10);
  sigue();
  if nCam = 0;
    punto(x1 : y1 : 1);
  endif;
  x0 = camX;
  y0 = camY;
  if cuGasta > CU_MUCHOS and cuTope = CU_TOPE;
    cuTope = CU_POCOS;             // hasta que se acabe este camino: ver contenido()
  endif;
  n = curvaPuntos(x0 : y0 : x1 : y1 : x2 : y2 : x3 : y3 : %addr(cu) : cuTope);
  cuGasta += %si(n > CU_POCOS : n : 0);
  if nCam + n > capCam;
    for i = 1 to n;
      punto(cu(i * 2 - 1) : cu(i * 2) : 2);
    endfor;
    return;
  endif;
  for i = 1 to n;                // hay sitio para todos
    cx(nCam + i) = cu(i * 2 - 1);
    cy(nCam + i) = cu(i * 2);
    cm(nCam + i) = 2;
  endfor;
  nCam += n;
  camX = x3;
  camY = y3;
end-proc;

// Los puntos de una curva detras del primero, en p, que ha de tener sitio para 401 (x, y). Devuelve cuantos son.
dcl-proc curvaPuntos;
  dcl-pi *n int(10);
    x0 float(8) value;
    y0 float(8) value;
    x1 float(8) value;
    y1 float(8) value;
    x2 float(8) value;
    y2 float(8) value;
    x3 float(8) value;
    y3 float(8) value;
    p  pointer value;
    tope int(10) value;
  end-pi;
  dcl-s c  float(8) dim(1) based(p);
  dcl-s d  float(8);
  dcl-s dx float(8);
  dcl-s dy float(8);
  dcl-s t  float(8);
  dcl-s s  float(8);
  dcl-s z  float(8);
  dcl-s n  int(10);
  dcl-s i  int(10);
  // cuanto se separa de una recta, en pixeles, da cuantos trozos hacen falta
  dx = %abs(x0 - 2 * x1 + x2) + %abs(x1 - 2 * x2 + x3);
  dy = %abs(y0 - 2 * y1 + y2) + %abs(y1 - 2 * y2 + y3);
  d = dx * (%abs(g(1)) + %abs(g(2))) + dy * (%abs(g(3)) + %abs(g(4)));
  // (una textura de un grupo repetido lleva varios texeles por pixel)
  n = %int(entre(%sqrt(entre(d : 0 : 1e9) * %si(enTextura : 2 : 8)) : 0 : tope)) + 1;
  if n > 1;                      // si los puntos de control caen en la cuerda, es una recta
    if enCuerda(x3 - x0 : y3 - y0 : x1 - x0 : y1 - y0) and enCuerda(x3 - x0 : y3 - y0 : x2 - x0 : y2 - y0);
      n = 1;
    endif;
  endif;
  // Una cuerda se queda del lado de dentro de la curva, y todas del mismo: el dibujo encogeria. Con los puntos de en medio
  // algo mas afuera (un doceavo de la segunda derivada por el cuadrado del paso), lo que falta es lo que sobra.
  z = 0.5 / n / n;
  for i = 1 to n - 1;
    t = i / n;
    s = 1 - t;
    c(i * 2 - 1) = s * s * s * x0 + 3 * s * s * t * x1 + 3 * s * t * t * x2 + t * t * t * x3
                   - z * (s * (x0 - 2 * x1 + x2) + t * (x1 - 2 * x2 + x3));
    c(i * 2) = s * s * s * y0 + 3 * s * s * t * y1 + 3 * s * t * t * y2 + t * t * t * y3
               - z * (s * (y0 - 2 * y1 + y2) + t * (y1 - 2 * y2 + y3));
  endfor;
  c(n * 2 - 1) = x3;
  c(n * 2) = y3;
  return n;
end-proc;

dcl-proc rectangulo;
  dcl-pi *n;
    x float(8) value;
    y float(8) value;
    w float(8) value;
    h float(8) value;
  end-pi;
  punto(x : y : 1);
  punto(x + w : y : 2);
  punto(x + w : y + h : 2);
  punto(x : y + h : 2);
  punto(x : y : 3);
end-proc;

// ------------------------------------------------------------------ aristas, en pixeles
dcl-s pAri   pointer;        // x0 y0 x1 y1 (y0 < y1) y sentido: 5 numeros por arista
dcl-s nAri   int(20);
dcl-s capAri int(20);
dcl-c MAXARI  100000000;     // rasteriza no puede con mas: los indices de su tabla son de 32 bits
dcl-c AR_SALTO 33554432;     // con tantas, al crecer se piden todas: mientras se copian estan dos veces, y asi es una sola
dcl-s ariX0  float(8);
dcl-s ariX1  float(8);
dcl-s ariY0  float(8);
dcl-s ariY1  float(8);
dcl-s ariRaya ind;           // algun subcamino del relleno no tiene ancho o no tiene alto

dcl-proc ariEmpieza;
  nAri = 0;
  ariRaya = *off;
  ariX0 = 1e30;
  ariY0 = 1e30;
  ariX1 = -1e30;
  ariY1 = -1e30;
end-proc;

// Arista entre dos puntos de usuario
dcl-proc arista;
  dcl-pi *n;
    ax float(8) value;
    ay float(8) value;
    bx float(8) value;
    by1 float(8) value;
  end-pi;
  dcl-s a  float(8) dim(1) based(pAri);
  dcl-s p  pointer;
  dcl-s x0 float(8);
  dcl-s y0 float(8);
  dcl-s x1 float(8);
  dcl-s y1 float(8);
  x0 = entre(ax * g(1) + ay * g(3) + g(5) : -1e9 : 1e9);
  y0 = entre(ax * g(2) + ay * g(4) + g(6) : -1e9 : 1e9);
  x1 = entre(bx * g(1) + by1 * g(3) + g(5) : -1e9 : 1e9);
  y1 = entre(bx * g(2) + by1 * g(4) + g(6) : -1e9 : 1e9);
  ariX0 = %min(ariX0 : %min(x0 : x1));
  ariX1 = %max(ariX1 : %max(x0 : x1));
  ariY0 = %min(ariY0 : %min(y0 : y1));
  ariY1 = %max(ariY1 : %max(y0 : y1));
  if y0 = y1;
    return;
  endif;
  if nAri >= capAri;
    capAri = %max(4096 : %si(capAri >= AR_SALTO : MAXARI + 1 : capAri * 2));
    p = *null;
    if nAri <= MAXARI;
      p = amplia(pAri : capAri * 40);
    endif;
    if p = *null;
      capAri = nAri;                 // para que la siguiente tampoco se escriba
      falla('~demasiadas aristas en un camino');
      return;
    endif;
    pAri = p;
  endif;
  if y0 < y1;
    a(nAri * 5 + 1) = x0;
    a(nAri * 5 + 2) = y0;
    a(nAri * 5 + 3) = x1;
    a(nAri * 5 + 4) = y1;
    a(nAri * 5 + 5) = 1;
  else;
    a(nAri * 5 + 1) = x1;
    a(nAri * 5 + 2) = y1;
    a(nAri * 5 + 3) = x0;
    a(nAri * 5 + 4) = y0;
    a(nAri * 5 + 5) = -1;
  endif;
  nAri += 1;
end-proc;

dcl-c AR_MUCHAS 33554432;

dcl-proc ariVe inline;       // 1 si una arista entre esas alturas toca alguna fila de la pagina
  dcl-pi *n int(10);
    ya float(8) value;
    yb float(8) value;
  end-pi;
  return %si(%max(ya : yb) > -2 and %min(ya : yb) < alto + 2 : 1 : 0);
end-proc;

dcl-proc aristasRelleno;
  dcl-s cx  float(8) dim(1) based(pCx);
  dcl-s cy  float(8) dim(1) based(pCy);
  dcl-s cm  uns(3) dim(1) based(pCm);
  dcl-s p   pointer;
  dcl-s i   int(20);
  dcl-s n   int(20) inz(0);
  dcl-s m1  float(8);
  dcl-s m2  float(8);
  dcl-s m3  float(8);
  dcl-s m4  float(8);
  dcl-s m5  float(8);
  dcl-s m6  float(8);
  dcl-s x   float(8);
  dcl-s y   float(8);
  dcl-s px1 float(8);            // el punto anterior y el principio del subcamino, en pixeles
  dcl-s py1 float(8);
  dcl-s ix  float(8);
  dcl-s iy  float(8);
  dcl-s x0  float(8) inz(1e30);
  dcl-s y0  float(8) inz(1e30);
  dcl-s x1  float(8) inz(-1e30);
  dcl-s y1  float(8) inz(-1e30);
  dcl-s sx0 float(8);            // lo que ocupa el subcamino
  dcl-s sy0 float(8);
  dcl-s sx1 float(8);
  dcl-s sy1 float(8);
  dcl-s tira ind;
  ariEmpieza();
  if nCam < 2;
    return;
  endif;
  m1 = g(1);
  m2 = g(2);
  m3 = g(3);
  m4 = g(4);
  m5 = g(5);
  m6 = g(6);
  for i = 1 to nCam;
    n += %si(cm(i) = 1 : 1 : 0);
  endfor;
  tira = nCam > AR_MUCHAS and not apuntando;
  if tira;                       // millones: solo se guardan las que tocan alguna fila de la pagina, y primero se cuentan
    n = 0;
    py1 = entre(cx(1) * m2 + cy(1) * m4 + m6 : -1e9 : 1e9);
    iy = py1;
    for i = 1 to nCam;
      y = entre(cx(i) * m2 + cy(i) * m4 + m6 : -1e9 : 1e9);
      if cm(i) = 1;
        n += ariVe(py1 : iy);
        iy = y;
      else;
        n += ariVe(py1 : y);
      endif;
      py1 = y;
    endfor;
    n -= nCam;                   // abajo se suma
  endif;
  if nCam + n + 1 > capAri;
    p = *null;
    if nCam + n <= MAXARI;
      i = nCam + n + 2;
      i = %max(4096 : %si(tira : i : %min(%min(%max(i : capAri * 2) : i * 2) : MAXARI + 2)));
      p = amplia(pAri : i * 40);
    endif;
    if p = *null;
      falla('~demasiadas aristas en un camino');
      return;
    endif;
    pAri = p;
    capAri = i;
  endif;
  n = 0;
  px1 = entre(cx(1) * m1 + cy(1) * m3 + m5 : -1e9 : 1e9);
  py1 = entre(cx(1) * m2 + cy(1) * m4 + m6 : -1e9 : 1e9);
  ix = px1;
  iy = py1;
  sx0 = px1;
  sx1 = px1;
  sy0 = py1;
  sy1 = py1;
  for i = 1 to nCam;
    x = entre(cx(i) * m1 + cy(i) * m3 + m5 : -1e9 : 1e9);
    y = entre(cx(i) * m2 + cy(i) * m4 + m6 : -1e9 : 1e9);
    if cm(i) = 1;                // se cierra el que habia
      if not tira or ariVe(py1 : iy) > 0;
        n += ariPon(pAri + n * 40 : px1 : py1 : ix : iy);
      endif;
      ariRaya = ariRaya or esRaya(sx0 : sy0 : sx1 : sy1);
      ix = x;
      iy = y;
      x0 = %min(x0 : sx0);
      x1 = %max(x1 : sx1);
      y0 = %min(y0 : sy0);
      y1 = %max(y1 : sy1);
      sx0 = x;
      sx1 = x;
      sy0 = y;
      sy1 = y;
    else;
      sx0 = %min(sx0 : x);
      sx1 = %max(sx1 : x);
      sy0 = %min(sy0 : y);
      sy1 = %max(sy1 : y);
      if not tira or ariVe(py1 : y) > 0;
        n += ariPon(pAri + n * 40 : px1 : py1 : x : y);
      endif;
    endif;
    px1 = x;
    py1 = y;
  endfor;
  n += ariPon(pAri + n * 40 : px1 : py1 : ix : iy);
  ariRaya = ariRaya or esRaya(sx0 : sy0 : sx1 : sy1);
  nAri = n;
  ariX0 = %min(x0 : sx0);
  ariX1 = %max(x1 : sx1);
  ariY0 = %min(y0 : sy0);
  ariY1 = %max(y1 : sy1);
end-proc;

dcl-proc ariPon;             // una arista, con sitio de sobra; devuelve cuantas: ninguna, si es horizontal
  dcl-pi *n int(10);
    p  pointer value;
    x0 float(8) value;
    y0 float(8) value;
    x1 float(8) value;
    y1 float(8) value;
  end-pi;
  dcl-s a float(8) dim(5) based(p);
  a(1) = %si(y0 < y1 : x0 : x1);
  a(2) = %min(y0 : y1);
  a(3) = %si(y0 < y1 : x1 : x0);
  a(4) = %max(y0 : y1);
  a(5) = %si(y0 < y1 : 1 : -1);
  return %si(y0 <> y1 : 1 : 0);
end-proc;

// Un relleno pinta todos los pixeles que toca, aunque no tenga ancho o no tenga alto (ISO 32000, 10.6.4 y 8.5.3.3): una
// raya hecha con «re f» se ve como una de un pixel. Solo las que miden cero, salvo el redondeo.
dcl-c RAYA 0.0001;

dcl-proc esRaya inline;      // lo es un subcamino que ocupa eso, en pixeles?
  dcl-pi *n ind;
    x0 float(8) value;
    y0 float(8) value;
    x1 float(8) value;
    y1 float(8) value;
  end-pi;
  return (x1 - x0 < RAYA or y1 - y0 < RAYA) and (x1 - x0 > 0.5 or y1 - y0 > 0.5);
end-proc;

dcl-c RAYA_ASOMA 0.004;      // lo que tiene que entrar en un pixel para que se note

// El pixel de una que va de a hasta b: el del centro. Si cae justo entre dos, el de arriba o el de la izquierda, como PDFium; y si
// ese ya no se ve, porque ahi acaba el recorte (de r0 a r1), el ultimo que toca de los que se ven.
dcl-proc rayaPixel;
  dcl-pi *n float(8);
    a  float(8) value;
    b  float(8) value;
    r0 float(8) value;
    r1 float(8) value;
  end-pi;
  dcl-s p float(8);
  p = %si(b - a < RAYA : cSuelo((a + b) / 2) : cTecho((a + b) / 2 - RAYA) - 1);
  if r1 > r0 and b - r0 > RAYA_ASOMA and r1 - a > RAYA_ASOMA;
    p = entre(p : r0 : r1 - 1);
  endif;
  return p;
end-proc;

dcl-proc rayaPasa;           // lo que deja pasar un borde del recorte (ver czCaja): 0 izquierda, 1 derecha, 2 arriba, 3 abajo
  dcl-pi *n int(10);
    borde int(10) value;
  end-pi;
  if borde = 0;
    return %bitand(czCaja(nivel * 8 - 1) : 255);
  elseif borde = 1;
    return %shr(czCaja(nivel * 8 - 1) : 16);
  endif;
  return %bitand(%shr(czCaja(nivel * 8 - %si(borde = 2 : 2 : 0)) : 8) : 255);
end-proc;

dcl-proc rayaEngorda;        // y el pixel que le toca a lo ancho
  dcl-pi *n;
    x0 float(8);
    y0 float(8);
    x1 float(8);
    y1 float(8);
    pE pointer value;          // el estado: su recorte
  end-pi;
  dcl-s e  float(8) dim(NE) based(pE);
  dcl-s r0 float(8);
  dcl-s r1 float(8);
  dcl-s d  int(10);            // 1 si va tumbada: mandan el y0 y el y1 del recorte
  dcl-s a  float(8);
  dcl-s b  float(8);
  d = %si(x1 - x0 < y1 - y0 : 0 : 1);
  a = %si(d = 0 : x0 : y0);
  b = %si(d = 0 : x1 : y1);
  r0 = e(G_REC + 1 + d);
  r1 = e(G_REC + 3 + d);
  if pRecorte(nivel) <> *null and czCaja(nivel * 8 - 7) = 1;      // en un borde que deja pasar menos de medio pixel, casi no se veria
    if r1 - r0 > 1 and r0 = czCaja(nivel * 8 - 6 + d) and rayaPasa(d * 2) < 128 and b - r0 - 1 > RAYA_ASOMA;
      r0 += 1;
    endif;
    if r1 - r0 > 1 and r1 = czCaja(nivel * 8 - 4 + d) and rayaPasa(d * 2 + 1) < 128 and r1 - 1 - a > RAYA_ASOMA;
      r1 -= 1;
    endif;
  endif;
  a = rayaPixel(a : b : r0 : r1);
  if d = 0;
    x0 = a;
    x1 = a + 1;
  else;
    y0 = a;
    y1 = a + 1;
  endif;
end-proc;

// Lo mismo con un rectangulo recto que va solo, mas estrecho que un pixel y largo: la raya de una tabla. A medias entre dos
// filas se quedaria en un gris que casi no se ve. Los que no son largos siguen con el area que cubren.
dcl-c PELO_LARGO 4;

dcl-c PELO_PUNTOS 8;         // puede traer algun punto de mas en los lados

// No se ensanchan las que se transparentan, ni las de una letra Type 3 (PDFium tampoco). Ni las blancas: en muchas tablas va una
// pegada a la de color, y si le toca el mismo pixel la borraria
dcl-proc peloVale inline;
  dcl-pi *n ind;
    pE pointer value;          // el estado
  end-pi;
  dcl-s e float(8) dim(NE) based(pE);
  return e(G_RELL + C_ALFA) = 1 and finoPix = 1 and enTipo3 = 0
         and %min(e(G_RELL + 1) : %min(e(G_RELL + 2) : e(G_RELL + 3))) < 0.99;
end-proc;

dcl-proc esPelo;             // los n vertices, en pixeles; si lo es, deja en los cuatro primeros los de la raya, en el sentido positivo
  dcl-pi *n ind;
    pX pointer value;
    pY pointer value;
    n  int(20) value;
    pE pointer value;
  end-pi;
  dcl-s x  float(8) dim(8) based(pX);
  dcl-s y  float(8) dim(8) based(pY);
  dcl-s x0 float(8) inz(1e30);
  dcl-s x1 float(8) inz(-1e30);
  dcl-s y0 float(8) inz(1e30);
  dcl-s y1 float(8) inz(-1e30);
  dcl-s a  float(8) inz(0);
  dcl-s i  int(20);
  dcl-s j  int(20);
  if n < 4 or n > PELO_PUNTOS;
    return *off;
  endif;
  j = n;
  for i = 1 to n;
    if x(i) <> x(j) and y(i) <> y(j);          // un lado torcido
      return *off;
    endif;
    x0 = %min(x0 : x(i));
    x1 = %max(x1 : x(i));
    y0 = %min(y0 : y(i));
    y1 = %max(y1 : y(i));
    a += (x(j) - x(1)) * (y(i) - y(1)) - (x(i) - x(1)) * (y(j) - y(1));
    j = i;
  endfor;
  if %min(x1 - x0 : y1 - y0) >= 1 or %max(x1 - x0 : y1 - y0) < PELO_LARGO
     or %abs(%abs(a) / 2 - (x1 - x0) * (y1 - y0)) > 0.000001 * (x1 - x0) * (y1 - y0);      // no llena su caja
    return *off;
  endif;
  rayaEngorda(x0 : y0 : x1 : y1 : pE);
  x(1) = x0;
  y(1) = y0;
  x(2) = x1;
  y(2) = y0;
  x(3) = x1;
  y(3) = y1;
  x(4) = x0;
  y(4) = y1;
  return *on;
end-proc;

dcl-proc peloSolo;           // si todo el camino es eso, las aristas son las de la raya
  dcl-pi *n;
  end-pi;
  dcl-s cx float(8) dim(1) based(pCx);
  dcl-s cy float(8) dim(1) based(pCy);
  dcl-s cm uns(3) dim(1) based(pCm);
  dcl-s x  float(8) dim(8);
  dcl-s y  float(8) dim(8);
  dcl-s i  int(10);
  dcl-s n  int(10);
  if nAri < 2 or nCam < 4 or nCam > PELO_PUNTOS + 1 or not peloVale(%addr(g));
    return;
  endif;
  n = nCam;
  if cx(n) = cx(1) and cy(n) = cy(1) and cm(n) <> 1;
    n -= 1;                  // vuelve al principio
  endif;
  if n > PELO_PUNTOS;
    return;
  endif;
  for i = 1 to n;
    if i > 1 and cm(i) = 1;
      return;
    endif;
    x(i) = entre(cx(i) * g(1) + cy(i) * g(3) + g(5) : -1e9 : 1e9);      // como arista()
    y(i) = entre(cx(i) * g(2) + cy(i) * g(4) + g(6) : -1e9 : 1e9);
  endfor;
  if esPelo(%addr(x) : %addr(y) : n : %addr(g));
    nAri = ariPon(pAri : x(1) : y(1) : x(4) : y(4));
    nAri += ariPon(pAri + nAri * 40 : x(3) : y(3) : x(2) : y(2));
    ariX0 = x(1);
    ariX1 = x(2);
    ariY0 = y(1);
    ariY1 = y(4);
  endif;
end-proc;

// Anade a las aristas del relleno las de sus rayas, todas en el mismo sentido. Las que caen donde ya hay otro subcamino con
// cuerpo se dejan: le harian un hueco. *on si en el camino no habia nada mas que rayas.
dcl-proc rayasFinas;
  dcl-pi *n ind;
  end-pi;
  dcl-s cx  float(8) dim(1) based(pCx);
  dcl-s cy  float(8) dim(1) based(pCy);
  dcl-s cm  uns(3) dim(1) based(pCm);
  dcl-s p   pointer;
  dcl-s vez int(10);
  dcl-s i   int(20);
  dcl-s x   float(8);
  dcl-s y   float(8);
  dcl-s x0  float(8);
  dcl-s x1  float(8);
  dcl-s y0  float(8);
  dcl-s y1  float(8);
  dcl-s cu0 float(8) inz(1e30);  // lo que ocupan los que tienen cuerpo
  dcl-s cu1 float(8) inz(-1e30);
  dcl-s cv0 float(8) inz(1e30);
  dcl-s cv1 float(8) inz(-1e30);
  for vez = 1 to 2;
    for i = 1 to nCam + 1;
      if i > nCam or cm(%min(i : nCam)) = 1;
        if i > 1 and vez = 1;
          if x1 - x0 >= RAYA and y1 - y0 >= RAYA;
            cu0 = %min(cu0 : x0);
            cu1 = %max(cu1 : x1);
            cv0 = %min(cv0 : y0);
            cv1 = %max(cv1 : y1);
          endif;
        elseif i > 1 and esRaya(x0 : y0 : x1 : y1);
          rayaEngorda(x0 : y0 : x1 : y1 : %addr(g));
          if x1 <= cu0 or x0 >= cu1 or y1 <= cv0 or y0 >= cv1;
            if nAri + 2 > capAri;
              p = *null;
              if nAri <= 100000000;
                p = amplia(pAri : (nAri * 2 + 4096) * 40);
              endif;
              if p = *null;
                falla('no hay memoria para las aristas');
                return *off;
              endif;
              pAri = p;
              capAri = nAri * 2 + 4096;
            endif;
            nAri += ariPon(pAri + nAri * 40 : x0 : y0 : x0 : y1);
            nAri += ariPon(pAri + nAri * 40 : x1 : y1 : x1 : y0);
            ariX0 = %min(ariX0 : x0);
            ariX1 = %max(ariX1 : x1);
            ariY0 = %min(ariY0 : y0);
            ariY1 = %max(ariY1 : y1);
          endif;
        endif;
        if i > nCam;
          leave;
        endif;
        x0 = 1e30;
        x1 = -1e30;
        y0 = 1e30;
        y1 = -1e30;
      endif;
      x = entre(cx(i) * g(1) + cy(i) * g(3) + g(5) : -1e9 : 1e9);      // como arista()
      y = entre(cx(i) * g(2) + cy(i) * g(4) + g(6) : -1e9 : 1e9);
      x0 = %min(x0 : x);
      x1 = %max(x1 : x);
      y0 = %min(y0 : y);
      y1 = %max(y1 : y);
    endfor;
  endfor;
  return cu0 > cu1;
end-proc;

// ------------------------------------------------------------------ trazo
// Cada pieza (tramo, union, remate) es un poligono orientado siempre igual; juntas se rellenan
// con la regla no nula, asi que solaparse no cambia nada.
dcl-s medio float(8);        // medio grosor

dcl-proc cuatro;
  dcl-pi *n;
    ax float(8) value;
    ay float(8) value;
    bx float(8) value;
    by1 float(8) value;
    cx1 float(8) value;
    cy1 float(8) value;
    dx float(8) value;
    dy float(8) value;
  end-pi;
  if (cx1 - ax) * (dy - by1) - (cy1 - ay) * (dx - bx) >= 0;
    arista(ax : ay : bx : by1);
    arista(bx : by1 : cx1 : cy1);
    arista(cx1 : cy1 : dx : dy);
    arista(dx : dy : ax : ay);
  else;
    arista(ax : ay : dx : dy);
    arista(dx : dy : cx1 : cy1);
    arista(cx1 : cy1 : bx : by1);
    arista(bx : by1 : ax : ay);
  endif;
end-proc;

dcl-proc redondel;
  dcl-pi *n;
    x float(8) value;
    y float(8) value;
  end-pi;
  dcl-s n  int(10);
  dcl-s i  int(10);
  dcl-s ax float(8);
  dcl-s ay float(8);
  dcl-s bx float(8);
  dcl-s by1 float(8);
  dcl-s r  float(8);
  r = medio * (%abs(g(1)) + %abs(g(2)) + %abs(g(3)) + %abs(g(4)));
  n = 8 + %int(entre(%sqrt(entre(r : 0 : 1e8)) * 5 : 0 : 200));
  vueltaDe(n);
  ax = x + medio;
  ay = y;
  for i = 1 to n;
    bx = x + medio * vuCos(i);
    by1 = y + medio * vuSen(i);
    if i = n;
      bx = x + medio;
      by1 = y;
    endif;
    arista(ax : ay : bx : by1);
    ax = bx;
    ay = by1;
  endfor;
end-proc;

// Tramo recto; (ux, uy) sale unitario
dcl-proc tramo;
  dcl-pi *n;
    ax float(8) value;
    ay float(8) value;
    bx float(8) value;
    by1 float(8) value;
    ux float(8) value;
    uy float(8) value;
  end-pi;
  cuatro(ax - uy * medio : ay + ux * medio : ax + uy * medio : ay - ux * medio :
         bx + uy * medio : by1 - ux * medio : bx - uy * medio : by1 + ux * medio);
end-proc;

dcl-proc remate;
  dcl-pi *n;
    x  float(8) value;
    y  float(8) value;
    ux float(8) value;       // hacia fuera
    uy float(8) value;
  end-pi;
  if g(G_REMATE) = 1;
    redondel(x : y);
  elseif g(G_REMATE) = 2;
    tramo(x : y : x + ux * medio : y + uy * medio : ux : uy);
  endif;
end-proc;

dcl-proc une;
  dcl-pi *n;
    x  float(8) value;
    y  float(8) value;
    ux float(8) value;       // direccion con la que llega
    uy float(8) value;
    vx float(8) value;       // y con la que sale
    vy float(8) value;
  end-pi;
  dcl-s giro float(8);
  dcl-s cos1 float(8);
  dcl-s s    float(8) inz(1);
  dcl-s l    float(8);
  dcl-s px1  float(8);
  dcl-s py1  float(8);
  dcl-s qx   float(8);
  dcl-s qy   float(8);
  giro = ux * vy - uy * vx;
  cos1 = ux * vx + uy * vy;
  if %abs(giro) < 1e-9 and cos1 > 0;
    return;
  endif;
  if g(G_UNION) = 1 and cos1 < 0.95;
    if medio * (%abs(g(1)) + %abs(g(2)) + %abs(g(3)) + %abs(g(4))) > 0.1;
      redondel(x : y);
      return;
    endif;                   // de un trazo finisimo no se nota: como un bisel
  endif;
  if giro > 0;
    s = -1;                  // el hueco esta a la derecha
  endif;
  px1 = x - uy * medio * s;
  py1 = y + ux * medio * s;
  qx = x - vy * medio * s;
  qy = y + vx * medio * s;
  // (una union redonda que casi no gira es igual que el inglete)
  // inglete / grosor = 1 / sen(angulo / 2), y sen^2(angulo / 2) = (1 + cos) / 2
  if g(G_UNION) = 1 and cos1 >= 0.95 or g(G_UNION) = 0 and (1 + cos1) / 2 * g(G_INGLETE) * g(G_INGLETE) >= 1 and cos1 > -0.9999999;
    l = medio * s / (1 + cos1);
    cuatro(x : y : px1 : py1 : x - (uy + vy) * l : y + (ux + vx) * l : qx : qy);
  else;
    cuatro(x : y : px1 : py1 : (px1 + qx) / 2 : (py1 + qy) / 2 : qx : qy);
  endif;
end-proc;

dcl-c MAXTRAZO 4000000;      // tope de guiones

// Un subcamino [a, b] del camino
dcl-proc trazaSub;
  dcl-pi *n;
    a int(20) value;
    b int(20) value;
  end-pi;
  dcl-s cx   float(8) dim(1) based(pCx);
  dcl-s cy   float(8) dim(1) based(pCy);
  dcl-s cm   uns(3) dim(1) based(pCm);
  dcl-s cierra ind;
  dcl-s hay  ind inz(*off);          // ya hay tramo anterior con el que unir
  dcl-s ux   float(8);
  dcl-s uy   float(8);
  dcl-s ax   float(8);               // direccion anterior
  dcl-s ay   float(8);
  dcl-s px1  float(8);               // primer punto y direccion del subcamino
  dcl-s py1  float(8);
  dcl-s ox   float(8);
  dcl-s oy   float(8);
  dcl-s l    float(8);
  dcl-s i    int(20);
  dcl-s k    int(10) inz(1);
  dcl-s resto float(8) inz(0);
  dcl-s pinta ind inz(*on);
  dcl-s pintaIni ind;
  dcl-s hecho float(8);
  dcl-s d    float(8);
  dcl-s nd   int(10);
  dcl-s f    float(8);
  dcl-s total float(8) inz(0);
  dcl-s cuantos int(20) inz(0);
  dcl-s nace ind inz(*off);          // el guion empieza justo donde acaba un tramo: su remate, con el siguiente
  dcl-s primero ind inz(*on);
  dcl-s v0   float(8);               // parte del tramo que puede verse
  dcl-s v1   float(8);
  dcl-s tapa float(8) inz(-1);       // los huecos que no pasan de esto los tapan los remates
  if a = b;
    return;                          // un «m» sin nada detras no pinta
  endif;
  cierra = cm(b) = 3;
  nd = %int(g(G_NGUION));
  if nd = 0;
    trazaTira(a : b : cierra);
    return;
  endif;
  if nd > 0;
    total = guionSuma();
    if %rem(nd : 2) = 1;
      total *= 2;
    endif;
    f = g(G_FASE);
    f = f - total * cSuelo(f / total);
    pinta = guionEmpieza(f : k : resto);
    tapa = guionTapa();
  endif;
  pintaIni = pinta;
  for i = a + 1 to b;
    ux = cx(i) - cx(i - 1);
    uy = cy(i) - cy(i - 1);
    l = %sqrt(ux * ux + uy * uy);
    if not (l > 0);
      iter;
    endif;
    ux = ux / l;
    uy = uy / l;
    if primero;
      primero = *off;
      px1 = cx(i - 1);
      py1 = cy(i - 1);
      ox = ux;
      oy = uy;
      if pinta and not cierra;
        remate(px1 : py1 : -ux : -uy);
      endif;
    elseif pinta and nace;
      remate(cx(i - 1) : cy(i - 1) : -ux : -uy);
    elseif pinta and hay;
      une(cx(i - 1) : cy(i - 1) : ax : ay : ux : uy);
    endif;
    if nd = 0;
      tramo(cx(i - 1) : cy(i - 1) : cx(i) : cy(i) : ux : uy);
    else;
      hecho = 0;
      nace = *off;
      tramoVisible(cx(i - 1) : cy(i - 1) : ux : uy : l : v0 : v1);
      dow hecho < l;
        if hecho + total < v0;       // fuera de la pagina se saltan periodos enteros
          hecho += total * cSuelo((v0 - hecho) / total);
        elseif hecho > v1 and hecho + total < l;
          hecho += total * cSuelo((l - hecho) / total);
        endif;
        if pinta and tapa >= 0;      // con los huecos tapados, todo es un guion, hasta donde deja de verse
          dow cuantos <= MAXTRAZO and hecho + resto <= v1 and guionDe(%rem(k : nd) + 1) <= tapa
              and hecho + resto + guionDe(%rem(k : nd) + 1) < l;
            k = %rem(k : nd) + 1;
            resto += guionDe(k);
            k = %rem(k : nd) + 1;
            resto += guionDe(k);
            cuantos += 2;
          enddo;
        endif;
        d = %min(resto : l - hecho);
        if pinta;
          tramo(cx(i - 1) + ux * hecho : cy(i - 1) + uy * hecho :
                cx(i - 1) + ux * (hecho + d) : cy(i - 1) + uy * (hecho + d) : ux : uy);
        endif;
        hecho += d;
        resto -= d;
        if resto <= 0;
          pinta = not pinta;
          k = %rem(k : nd) + 1;
          resto = guionDe(k);
          nace = pinta and hecho >= l;
          cuantos += 1;
          if cuantos > MAXTRAZO or not (total > 0);
            falla('~demasiados guiones: todavia no soportado');
            return;
          endif;
          if hecho < l or pinta = *off;
            if pinta;
              remate(cx(i - 1) + ux * hecho : cy(i - 1) + uy * hecho : -ux : -uy);
            else;
              remate(cx(i - 1) + ux * hecho : cy(i - 1) + uy * hecho : ux : uy);
            endif;
          endif;
        endif;
      enddo;
    endif;
    ax = ux;
    ay = uy;
    hay = *on;
  endfor;
  if primero;                        // longitud cero: solo se ve con remate redondo
    if g(G_REMATE) = 1;
      redondel(cx(a) : cy(a));
    endif;
    return;
  endif;
  if nace;                           // el guion empieza en el ultimo punto: solo se ve si es un punto
    pinta = *off;
    if resto <= 0 and not cierra;
      remate(cx(b) : cy(b) : -ax : -ay);
      remate(cx(b) : cy(b) : ax : ay);
    endif;
  endif;
  if cierra;
    if pinta and pintaIni;
      une(px1 : py1 : ax : ay : ox : oy);
    elseif pintaIni;
      remate(px1 : py1 : -ox : -oy);
    elseif pinta;
      remate(cx(b) : cy(b) : ax : ay);
    endif;
  elseif pinta;
    remate(cx(b) : cy(b) : ax : ay);
  endif;
end-proc;

dcl-s finoPix float(8) inz(1);    // lo que mide, en puntos de la capa (mas de 1 en las ampliadas)

// ¿Los n puntos desde a son los mismos que los n desde b? Trazar dos veces lo mismo no cambia nada
dcl-proc mismoSub;
  dcl-pi *n ind;
    a int(20) value;
    b int(20) value;
    n int(20) value;
  end-pi;
  dcl-s cx  float(8) dim(1) based(pCx);
  dcl-s cy  float(8) dim(1) based(pCy);
  dcl-s cm  uns(3) dim(1) based(pCm);
  dcl-s i   int(20);
  for i = 0 to n - 1;
    if cx(a + i) <> cx(b + i) or cy(a + i) <> cy(b + i) or cm(a + i) <> cm(b + i);
      return *off;
    endif;
  endfor;
  return *on;
end-proc;

dcl-proc aristasTrazo;
  dcl-s cm  uns(3) dim(1) based(pCm);
  dcl-s i   int(20);
  dcl-s ini int(20) inz(1);
  dcl-s ant int(20) inz(0);          // donde empieza el subcamino de antes de ese
  dcl-s esc float(8);
  dcl-s nd  float(8);
  ariEmpieza();
  nd = g(G_NGUION);
  ciclo = cicloGuion();
  if ciclo >= 0;
    g(G_NGUION) = 0;                 // promediados: el trazo entero
  else;
    ciclo = 1;
  endif;
  esc = %sqrt(%abs(g(1) * g(4) - g(2) * g(3)));
  medio = g(G_GROSOR) / 2;
  if medio * esc < 0.00001 and esc > 0;
    medio = 0.5 * finoPix / esc;     // grosor 0: la linea mas fina que se ve
  endif;
  for i = 2 to nCam + 1;
    if i > nCam or cm(%min(i : nCam)) = 1;
      if ant = 0 or ini - ant <> i - ini or not mismoSub(ant : ini : i - ini);
        trazaSub(ini : i - 1);
        if pError <> *null;
          if nAri >= capAri;
            ariEmpieza();            // no cabe: ni lo que hay
          endif;
          leave;
        endif;
      endif;
      ant = ini;
      ini = i;
    endif;
  endfor;
  g(G_NGUION) = nd;
end-proc;

// ------------------------------------------------------------------ recorte
// El rasterizador (rasteriza) esta en raster.rpgle: 16 lineas de muestreo por pixel; en cada una, la
// cobertura horizontal es exacta.
dcl-c SUB     16;
dcl-c INVSUB  0.0625;

dcl-s pCob    pointer;       // cobertura de la fila, float(4) por pixel
dcl-s cobA    int(10);       // tramo [cobA, cobB) que no es cero
dcl-s cobB    int(10);
dcl-s pReDe   pointer;       // mascara que habia antes de recortar, o *null si era toda 255
dcl-s reDeTres ind;          // solo tenia tres filas, que estan en pTres: es una caja de las de czCaja,
dcl-s reDeY0  int(10);       // que va de esta fila
dcl-s reDeY1  int(10);       // a antes de esta
dcl-s pTres   pointer;
dcl-s capTres int(10);

// Una fila de la mascara nueva, entre los lados del recorte rectangular (fuera no se mira nunca)
dcl-proc recortaFila;
  dcl-pi *n;
    y int(10) value;
    repite ind value;            // la cobertura es la de la fila de encima, que se acaba de hacer
    pC pointer value;            // la cobertura
  end-pi;
  dcl-s pR  pointer;
  dcl-s r   uns(3) dim(1) based(pR);
  dcl-s pO  pointer;
  dcl-s o   uns(3) dim(1) based(pO);
  dcl-s cob float(4) dim(1) based(pC);
  dcl-s i   int(10);
  dcl-s a   int(10);
  dcl-s z   int(10);
  dcl-s t   int(20);
  t = y;
  t *= ancho;
  a = %int(g(G_REC + 1));
  z = %int(g(G_REC + 3));
  pR = pRecorte(nivel) + t;
  if pReDe = *null and repite;
    copia(pR + a : pR + a - ancho : z - a);
    return;
  elseif pReDe = *null;
    for i = a + 1 to z;
      r(i) = %int(255 * %min(cob(i) : 1) + 0.5);
    endfor;
    return;
  endif;
  pO = pReDe + t;
  if reDeTres;
    pO = pTres + aEnt64(%si(y <= reDeY0 : 0 : %si(y < reDeY1 - 1 : 1 : 2))) * ancho;
  endif;
  for i = a + 1 to z;
    r(i) = %int(o(i) * %min(cob(i) : 1) + 0.5);
  endfor;
end-proc;

// ¿Las aristas son dos verticales que hacen un rectangulo?
dcl-proc esCaja;
  dcl-pi *n ind;
  end-pi;
  dcl-s a float(8) dim(1) based(pAri);
  return nAri = 2 and a(1) = a(3) and a(6) = a(8) and a(2) = a(7) and a(4) = a(9) and a(5) <> a(10);
end-proc;

// Las mascaras de recorte que se sueltan se quedan para la siguiente: pedir y devolver una a cada recorte
// hacia que el sistema la estrenase a cada vez
dcl-c MAXSUELTAS 4;
dcl-s pSueltas pointer dim(MAXSUELTAS);
dcl-s nSueltas int(10);
dcl-s tamSuelta int(20);     // todas miden esto

dcl-proc recortePide;
  dcl-pi *n pointer;
    n int(20) value;
  end-pi;
  if n <> tamSuelta;         // otro tamano de pagina
    dow nSueltas > 0;
      libera(pSueltas(nSueltas));
      nSueltas -= 1;
    enddo;
    tamSuelta = n;
  endif;
  if nSueltas > 0;
    nSueltas -= 1;
    return pSueltas(nSueltas + 1);
  endif;
  return reserva(n);
end-proc;

dcl-proc recorteSuelta;
  dcl-pi *n;
    p pointer value;
    n int(20) value;
  end-pi;
  if nSueltas >= MAXSUELTAS or n <> tamSuelta;
    libera(p);
    return;
  endif;
  nSueltas += 1;
  pSueltas(nSueltas) = p;
end-proc;

dcl-proc alPixel;            // si por el redondeo de las cuentas le falta o le sobra una pizca, el borde de pixel
  dcl-pi *n float(8);
    x float(8) value;
  end-pi;
  dcl-s r float(8);
  r = cSuelo(x + 0.5);
  return %si(%abs(x - r) < 0.00001 : r : x);
end-proc;

dcl-s reCelda ind inz(*off);           // la caja que se recorta es la de una celda de mosaico

// Interseca el recorte con las aristas que hay
dcl-proc recorta;
  dcl-pi *n;
    parImpar ind value;
    pAnt pointer value;       // recorte rectangular anterior del mismo programa de glifo, o *null
  end-pi;
  dcl-s ant float(8) dim(5) based(pAnt);
  dcl-s junta int(10) inz(0);  // lado que coincide con la caja anterior: x0, y0, x1 o y1
  dcl-s x0  float(8);
  dcl-s y0  float(8);
  dcl-s x1  float(8);
  dcl-s y1  float(8);
  dcl-s caja ind;
  dcl-s a    float(8) dim(10) based(pAri);
  if apuntando;
    noApto = *on;
    return;
  endif;
  // en un camino con mas cosas que no encierran nada (un punto suelto, una raya), lo que cuenta es la caja
  caja = esCaja();
  if caja;
    ariX0 = %min(a(1) : a(6));
    ariX1 = %max(a(1) : a(6));
    ariY0 = a(2);
    ariY1 = a(4);
  endif;
  x0 = alPixel(entre(ariX0 : 0 : ancho));
  y0 = alPixel(entre(ariY0 : 0 : alto));
  x1 = alPixel(entre(ariX1 : 0 : ancho));
  y1 = alPixel(entre(ariY1 : 0 : alto));
  if ariX1 < ariX0;
    x1 = x0;
    y1 = y0;
  endif;
  // En un glifo de varios colores, dos cajas contiguas pueden partir un mismo trazo.
  // La primera ya ha pintado el pixel entero. De la segunda se mezcla solo la parte
  // cubierta: asi ni asoma el papel ni el ultimo color se queda con toda la junta.
  if pAnt <> *null;
    if caja and x1 > x0 and y1 > y0 and pRecorte(nivel) = *null and not reCelda;
      if ant(5) = nivel;
        if ant(2) = y0 and ant(4) = y1;
          if ant(3) = x0 and cSuelo(x0) <> x0;
            junta = 1;
          elseif ant(1) = x1 and cSuelo(x1) <> x1;
            junta = 3;
          endif;
        elseif ant(1) = x0 and ant(3) = x1;
          if ant(4) = y0 and cSuelo(y0) <> y0;
            junta = 2;
          elseif ant(2) = y1 and cSuelo(y1) <> y1;
            junta = 4;
          endif;
        endif;
      endif;
      ant(1) = x0;
      ant(2) = y0;
      ant(3) = x1;
      ant(4) = y1;
      ant(5) = -nivel;             // solo cuenta cuando se pinta algo dentro
    else;
      ant(5) = 0;
    endif;
  endif;
  // un rectangulo derecho deja pasar enteros los pixeles que toca: si no, entre dos recortes que se juntan a medio pixel asomaria
  // el fondo. Asi solo cambia el recorte rectangular
  if caja and junta = 0;
    if x1 > x0 and y1 > y0;
      if reCelda and cSuelo(ariX0 + 0.5) < cSuelo(ariX1 + 0.5);  // los pixeles que comparten dos celdas de un mosaico son de una sola: si
        x0 = entre(cSuelo(ariX0 + 0.5) : 0 : ancho);             // no, con transparencia saldrian dos veces. Con la celda entera, que de
        x1 = entre(cSuelo(ariX1 + 0.5) : 0 : ancho);             // la que asoma una pizca por el borde de la pagina no se ve nada
      endif;
      if reCelda and cSuelo(ariY0 + 0.5) < cSuelo(ariY1 + 0.5);
        y0 = entre(cSuelo(ariY0 + 0.5) : 0 : alto);
        y1 = entre(cSuelo(ariY1 + 0.5) : 0 : alto);
      endif;
      x0 = cSuelo(x0);
      y0 = cSuelo(y0);
      x1 = cTecho(x1);
      y1 = cTecho(y1);
    endif;
    encoge(x0 : y0 : x1 : y1);
    return;
  endif;
  if junta <> 0;
    // Los otros tres lados siguen como en una caja sola, incluso si el glifo
    // empieza entre pixeles. Conservar el sentido de ambas aristas verticales.
    x0 = %si(junta = 1 : x0 : cSuelo(x0));
    y0 = %si(junta = 2 : y0 : cSuelo(y0));
    x1 = %si(junta = 3 : x1 : cTecho(x1));
    y1 = %si(junta = 4 : y1 : cTecho(y1));
    if a(1) < a(6);
      a(1) = x0;
      a(6) = x1;
    else;
      a(1) = x1;
      a(6) = x0;
    endif;
    a(3) = a(1);
    a(8) = a(6);
    a(2) = y0;
    a(7) = y0;
    a(4) = y1;
    a(9) = y1;
  endif;
  if pRecorte(nivel) <> *null and not esMio(nivel);
    if czCaja(nivel * 8 - 7) = 0;
      apPide(AP_VECES);          // muchos recortes dentro de otro
    endif;
  endif;
  pReDe = pRecorte(nivel);
  if caja and pReDe <> *null;
    caja = czCaja(nivel * 8 - 7) = 1;
  endif;
  reDeTres = *off;
  if pReDe <> *null;
    reDeTres = czFalta(czDueno(nivel));
  endif;
  if reDeTres;                    // la mascara nueva puede ir en el mismo sitio
    if capTres < ancho;
      libera(pTres);
      capTres = ancho;
      pTres = reserva(aEnt64(ancho) * 3);
      if pTres = *null;
        capTres = 0;
        falla('no hay memoria para un recorte');
        return;
      endif;
    endif;
    reDeY0 = czCaja(nivel * 8 - 5);
    reDeY1 = czCaja(nivel * 8 - 3);
    copia(pTres : pReDe + aEnt64(reDeY0) * ancho : ancho * 2);
    copia(pTres + ancho * 2 : pReDe + aEnt64(reDeY1 - 1) * ancho : ancho);
  endif;
  if not recorteSuyo();
    return;
  endif;
  czFalta(nivel) = *off;
  encoge(cSuelo(x0) : cSuelo(y0) : cTecho(x1) : cTecho(y1));
  y0 = g(G_REC + 2);
  y1 = g(G_REC + 4);
  if caja and y1 - y0 > 3 and g(G_REC + 3) > g(G_REC + 1);       // las tres filas distintas; si no deja nada, czApunta no la apunta
    g(G_REC + 4) = y0 + 2;
    rasteriza(parImpar : 2);
    g(G_REC + 2) = y1 - 1;
    g(G_REC + 4) = y1;
    rasteriza(parImpar : 2);
    g(G_REC + 2) = y0;
    czFalta(nivel) = *on;
  else;
    rasteriza(parImpar : 2);
  endif;
  czApunta(caja);
end-proc;

// En paginas pequenas caben mas recortes. Contar una sola vez cada mascara
// de la pila, incluidas las aplazadas y las de lienzos de otras dimensiones.
// Si tambien hay mascaras suaves o se prepara un grupo, queda el tope habitual.
dcl-proc cabenRecortes;
  dcl-pi *n ind;
    bytes int(20) value;
  end-pi;
  dcl-s i int(10);
  dcl-s n int(10);
  if ptDentro or enTextura or nivel > 2 * MAXMASC;
    return *off;
  endif;
  n = apN;
  for i = 1 to apN;
    bytes += apTam(i);
  endfor;
  for i = 1 to nivel;
    if esMio(i);
      bytes += tamMio(i);
      n += 1;
    endif;
  endfor;
  return n = nMias and bytes <= REC_BYTES;
end-proc;

dcl-proc recorteSuyo;        // que el nivel tenga una mascara suya, sin nada aun. *off si no puede ser
  dcl-pi *n ind;
  end-pi;
  dcl-s p   pointer;
  dcl-s n   int(20);
  if esMio(nivel);
    if not ptGuarda(pRecorte(nivel) : tamMio(nivel));
      return *on;
    endif;
    esMio(nivel) = *off;           // la usa algo ya colocado (puntos.rpgle): se queda como esta, y aqui otra
    nMias -= 1;
  endif;
  n = ancho;
  n = n * alto;
  if nMias >= MAXMASC and not cabenRecortes(n);
    cortes += 1;
    falla('~demasiados recortes anidados');
    return *off;
  elseif not ptCabe(n);
    return *off;
  endif;
  p = recortePide(n);             // solo se escribe lo que cae en el recorte rectangular
  if p = *null;
    falla('no hay memoria para un recorte');
    return *off;
  endif;
  pRecorte(nivel) = p;
  esMio(nivel) = *on;
  tamMio(nivel) = n;
  nMias += 1;
  apCuenta(nivel) = 0;
  czDueno(nivel) = nivel;
  czFalta(nivel) = *off;
  return *on;
end-proc;

dcl-proc czApunta;           // la mascara del nivel acaba de hacerse
  dcl-pi *n;
    caja ind value;
  end-pi;
  dcl-s pV  pointer;
  dcl-s v   int(10) dim(8) based(pV);
  dcl-s pR  pointer;
  dcl-s r   uns(3) dim(1) based(pR);
  dcl-s i   int(10);
  dcl-s y   int(20);
  pV = %addr(czCaja) + (nivel - 1) * 32;
  v(1) = 0;
  if not caja or g(G_REC + 3) <= g(G_REC + 1) or g(G_REC + 4) <= g(G_REC + 2);
    return;
  endif;
  v(1) = 1;
  for i = 1 to 4;
    v(i + 1) = %int(g(G_REC + i));
  endfor;
  for i = 1 to 3;
    y = %si(i = 1 : v(3) : %si(i = 2 : %min(v(3) + 1 : v(5) - 1) : v(5) - 1));
    pR = pRecorte(nivel) + y * ancho;
    v(i + 5) = r(v(2) + 1) + 256 * r(%min(v(2) + 2 : v(4))) + 65536 * r(v(4));
  endfor;
end-proc;

dcl-proc encoge;
  dcl-pi *n;
    x0 float(8) value;
    y0 float(8) value;
    x1 float(8) value;
    y1 float(8) value;
  end-pi;
  g(G_REC + 1) = %max(g(G_REC + 1) : x0);
  g(G_REC + 2) = %max(g(G_REC + 2) : y0);
  g(G_REC + 3) = %max(g(G_REC + 1) : %min(g(G_REC + 3) : x1));
  g(G_REC + 4) = %max(g(G_REC + 2) : %min(g(G_REC + 4) : y1));
end-proc;

// ------------------------------------------------------------------ composicion
dcl-c F_LISO    1;           // un color
dcl-c F_SOMBRA  2;           // sombreado preparado
dcl-c F_IMAGEN  3;
dcl-c F_CAPA    4;           // otra capa del mismo tamano
dcl-c F_ESTAMPA 5;           // un patron a traves de una mascara de estampar
dcl-s fuente    int(10);
dcl-s fuR       float(8);
dcl-s fuG       float(8);
dcl-s fuB       float(8);
dcl-s fuAlfa    float(8);
dcl-s pFuCapa   pointer;
dcl-s pFuForma  pointer;     // y su forma; *null: es su opacidad
dcl-s imForma   ind;         // la opacidad de la imagen es forma: de estampar, o de una /Mask
dcl-s pFila     pointer;     // color de la fila cuando no es liso: r g b a en float(4)
dcl-s oculto    int(10);     // > 0: dentro de contenido opcional que no se ve

dcl-proc funde;              // B(fondo, color) de un canal
  dcl-pi *n float(8);
    m int(10) value;
    b float(8) value;
    s float(8) value;
  end-pi;
  dcl-s d float(8);
  if m = 1;
    return b * s;
  elseif m = 2;
    return b + s - b * s;
  elseif m = 3;
    return funde(8 : s : b);
  elseif m = 4;
    return %min(b : s);
  elseif m = 5;
    return %max(b : s);
  elseif m = 6;
    if b <= 0;
      return 0;
    elseif s >= 1;
      return 1;
    endif;
    return %min(1.0 : b / (1 - s));
  elseif m = 7;
    if b >= 1;
      return 1;
    elseif s <= 0;
      return 0;
    endif;
    return 1 - %min(1.0 : (1 - b) / s);
  elseif m = 8;
    if s <= 0.5;
      return b * 2 * s;
    endif;
    return b + (2 * s - 1) - b * (2 * s - 1);
  elseif m = 9;
    if s <= 0.5;
      return b - (1 - 2 * s) * b * (1 - b);
    endif;
    d = %sqrt(b);
    if b <= 0.25;
      d = ((16 * b - 12) * b + 4) * b;
    endif;
    return b + (2 * s - 1) * (d - b);
  elseif m = 10;
    return %abs(b - s);
  elseif m = 11;
    return b + s - 2 * b * s;
  endif;
  return s;
end-proc;

// Luminosidad y saturacion (modos 12 a 15: Hue, Saturation, Color, Luminosity)
dcl-proc luz;
  dcl-pi *n float(8);
    p pointer value;
  end-pi;
  dcl-s c float(8) dim(3) based(p);
  return 0.3 * c(1) + 0.59 * c(2) + 0.11 * c(3);
end-proc;

dcl-proc ponLuz;
  dcl-pi *n;
    p pointer value;
    l float(8) value;
  end-pi;
  dcl-s c float(8) dim(3) based(p);
  dcl-s d float(8);
  dcl-s n float(8);
  dcl-s x float(8);
  dcl-s i int(10);
  d = l - luz(p);
  for i = 1 to 3;
    c(i) = c(i) + d;
  endfor;
  l = luz(p);
  n = %min(c(1) : %min(c(2) : c(3)));
  x = %max(c(1) : %max(c(2) : c(3)));
  for i = 1 to 3;
    if n < 0 and l - n > 0;
      c(i) = l + (c(i) - l) * l / (l - n);
    endif;
    if x > 1 and x - l > 0;
      c(i) = l + (c(i) - l) * (1 - l) / (x - l);
    endif;
  endfor;
end-proc;

dcl-proc satura;
  dcl-pi *n float(8);
    p pointer value;
  end-pi;
  dcl-s c float(8) dim(3) based(p);
  return %max(c(1) : %max(c(2) : c(3))) - %min(c(1) : %min(c(2) : c(3)));
end-proc;

dcl-proc ponSatura;
  dcl-pi *n;
    p pointer value;
    s float(8) value;
  end-pi;
  dcl-s c float(8) dim(3) based(p);
  dcl-s n float(8);
  dcl-s x float(8);
  dcl-s i int(10);
  n = %min(c(1) : %min(c(2) : c(3)));
  x = %max(c(1) : %max(c(2) : c(3)));
  for i = 1 to 3;
    if x - n > FU_NADA;              // un gris con el redondeo de cada canal sigue siendo un gris
      c(i) = (c(i) - n) * s / (x - n);
    else;
      c(i) = 0;
    endif;
  endfor;
end-proc;

// Hay modos (Overlay, ColorDodge, ColorBurn...) que doblan, o mas, lo que el fondo se aparta de 0 o de 1: tras muchos objetos, un error
// de redondeo se convierte en motas. Lo que se queda a menos de FU_NADA de 0 o de 1 es eso, tanto en el color como en la opacidad del fondo.
dcl-c FU_NADA 0.00001;

dcl-proc fundeTres;
  dcl-pi *n;
    m  int(10) value;
    pB pointer value;
    pS pointer value;
    pR pointer value;
  end-pi;
  dcl-s b float(8) dim(3) based(pB);
  dcl-s s float(8) dim(3) based(pS);
  dcl-s r float(8) dim(3) based(pR);
  dcl-s i int(10);
  if m < 12;
    for i = 1 to 3;
      if b(i) < FU_NADA;
        b(i) = 0;
      elseif b(i) > 1 - FU_NADA;
        b(i) = 1;
      endif;
      r(i) = funde(m : b(i) : s(i));
    endfor;
    return;
  endif;
  if m = 12;
    copia(pR : pS : 24);
    ponSatura(pR : satura(pB));
  elseif m = 13;
    copia(pR : pB : 24);
    ponSatura(pR : satura(pS));
  elseif m = 14;
    copia(pR : pS : 24);
  else;
    copia(pR : pB : 24);
    ponLuz(pR : luz(pS));
    return;
  endif;
  ponLuz(pR : luz(pB));
end-proc;

dcl-s pPeso   pointer;       // peso de cada pixel de la fila, float(4)
dcl-s capPeso int(10);

// Lo normal, sin modo de fusion ni knockout, en bucles sencillos: peso de cada pixel y mezcla
dcl-proc pintaNormal;
  dcl-pi *n;
    y  int(10) value;
    a  int(10) value;
    z  int(10) value;
    pD pointer value;
    pR pointer value;
    pM pointer value;
  end-pi;
  dcl-s cob float(4) dim(1) based(pCob);
  dcl-s d   float(4) dim(1) based(pD);
  dcl-s rec uns(3) dim(1) based(pR);
  dcl-s mas float(4) dim(1) based(pM);
  dcl-s fil float(4) dim(1) based(pFila);
  dcl-s p   float(4) dim(1) based(pPeso);
  dcl-s x   int(10);
  dcl-s i   int(10);
  dcl-s f   float(4);
  dcl-s s1  float(4);
  dcl-s s2  float(4);
  dcl-s s3  float(4);
  if capPeso < ancho;
    libera(pPeso);
    pPeso = reserva(ancho * 4);
    capPeso = ancho;
    if pPeso = *null;
      capPeso = 0;
      falla('no hay memoria para pintar');
      return;
    endif;
  endif;
  f = fuAlfa;
  for x = a + 1 to z;
    p(x) = %min(cob(x) : 1) * f;
  endfor;
  if pR <> *null;
    f = 0.00392156862745098;
    for x = a + 1 to z;
      p(x) = p(x) * (rec(x) * f);
    endfor;
  endif;
  if pM <> *null;
    for x = a + 1 to z;
      p(x) = p(x) * mas(x);
    endfor;
  endif;
  if fuente = F_LISO;
    s1 = fuR;
    s2 = fuG;
    s3 = fuB;
    for x = a to z - 1;
      f = p(x + 1);
      d(4 * x + 1) = d(4 * x + 1) * (1 - f) + s1 * f;
      d(4 * x + 2) = d(4 * x + 2) * (1 - f) + s2 * f;
      d(4 * x + 3) = d(4 * x + 3) * (1 - f) + s3 * f;
      d(4 * x + 4) = d(4 * x + 4) * (1 - f) + f;
    endfor;
    return;
  endif;
  colorFila(y : a : z);
  if rjVa and fuente = F_IMAGEN;
    rjMezcla(y : a : z : pD : pPeso);
    return;
  endif;
  for x = a to z - 1;
    f = p(x + 1) * fil(4 * x + 4);
    d(4 * x + 1) = d(4 * x + 1) * (1 - f) + fil(4 * x + 1) * f;
    d(4 * x + 2) = d(4 * x + 2) * (1 - f) + fil(4 * x + 2) * f;
    d(4 * x + 3) = d(4 * x + 3) * (1 - f) + fil(4 * x + 3) * f;
    d(4 * x + 4) = d(4 * x + 4) * (1 - f) + f;
  endfor;
end-proc;

// Pinta la fila con la cobertura de pCob en [cobA, cobB)
dcl-proc pintaFila;
  dcl-pi *n;
    y int(10) value;
  end-pi;
  dcl-s cob  float(4) dim(1) based(pCob);
  dcl-s pD   pointer;
  dcl-s d    float(4) dim(1) based(pD);
  dcl-s fil  float(4) dim(1) based(pFila);
  dcl-s pR   pointer;
  dcl-s rec  uns(3) dim(1) based(pR);
  dcl-s pM   pointer;
  dcl-s mas  float(4) dim(1) based(pM);
  dcl-s b    float(8) dim(3);
  dcl-s s    float(8) dim(3);
  dcl-s c    float(8) dim(3);
  dcl-s x    int(10);
  dcl-s a    int(10);
  dcl-s z    int(10);
  dcl-s i    int(10);
  dcl-s k    int(10);
  dcl-s t    int(20);
  dcl-s f    float(8);
  dcl-s al   float(8);
  dcl-s ab   float(8);
  dcl-s modo int(10);
  dcl-s pB   pointer;                // lo que hay debajo de un grupo no aislado
  dcl-s deb  float(4) dim(1) based(pB);
  dcl-s r3   float(8) dim(3);
  dcl-s pF   pointer inz(*null);     // la forma de la capa, la de lo que se pinta y la mascara de estampar
  dcl-s fo   float(4) dim(1) based(pF);
  dcl-s pS   pointer inz(*null);
  dcl-s fs   float(4) dim(1) based(pS);
  dcl-s est  float(4) dim(1) based(pEsFila);
  dcl-s deFi ind inz(*off);          // la forma sale de la opacidad de pFila
  dcl-s ai   float(8);
  if oculto > 0;
    return;
  endif;
  a = %max(cobA : %int(g(G_REC + 1)));
  z = %min(cobB : %int(g(G_REC + 3)));
  if z <= a;
    return;
  endif;
  if (fuente = F_CAPA or fuente = F_TESELAS) and not capaKo;
    filaDeCapa(y : a : z);         // blanquea quien pinta la fila
    return;
  endif;
  if diVa or faSuelta;
    apuntaFila(y : a : z);
    return;
  endif;
  if not liPrepara(y : a : z);
    return;
  endif;
  t = y;
  t *= ancho;
  pD = pCapa + t * 16;
  pR = *null;
  if pRecorte(nivel) <> *null;
    pR = pRecorte(nivel) + czFila(nivel : y) * ancho;
  endif;
  pM = *null;
  if pSuave(nivel) <> *null;
    pM = pSuave(nivel) + t * 4;
  endif;
  modo = %int(g(G_FUSION));
  if modo = 0 and not capaKo;
    pintaNormal(y : a : z : pD : pR : pM);
    return;
  endif;
  if capaKo and fuente = F_CAPA and pFuForma <> *null and modo = 0;     // lo que esa capa no toca, ni mirarlo
    pS = pFuForma + t * 4;
    dow a < z and fs(a + 1) = 0;
      a += 1;
    enddo;
    dow a < z and fs(z) = 0;
      z -= 1;
    enddo;
    if a = z;
      return;
    endif;
    pS = *null;
  endif;
  s(1) = fuR;
  s(2) = fuG;
  s(3) = fuB;
  if fuente <> F_LISO;
    colorFila(y : a : z);
  endif;
  pB = *null;
  if fondoPara = pCapa and pFondo <> *null;
    pB = pFondo + t * 16;            // grupo no aislado (grupos.rpgle)
  elseif pintaRapida(pD : pR : pM : a : z : modo);
    return;
  endif;
  if capaKo;
    if pForma <> *null;
      pF = pForma + t * 4;
    endif;
    if pFuForma <> *null and (fuente = F_CAPA or fuente = F_ESTAMPA);
      pS = pFuForma + t * 4;
    endif;
    deFi = fuente = F_CAPA or fuente = F_SOMBRA or fuente = F_ESTAMPA or (fuente = F_IMAGEN and (imForma or g(G_AIS) = 1));
    if modo = 0;
      pintaForma(pD : pR : pM : pF : pS : deFi : a : z);
      return;
    endif;
  endif;
  for x = a + 1 to z;
    f = %min(cob(x) : 1.0);
    if f <= 0;
      iter;
    endif;
    if pR <> *null;
      f = f * rec(x) / 255;
    endif;
    al = fuAlfa;
    if pM <> *null;
      al = al * mas(x);
    endif;
    i = (x - 1) * 4;
    if fuente <> F_LISO;
      s(1) = fil(i + 1);
      s(2) = fil(i + 2);
      s(3) = fil(i + 3);
      al = al * fil(i + 4);
    endif;
    if capaKo;
      f = f * ciclo;
      if deFi;                         // la forma del objeto es donde hay algo
        ai = fil(i + 4);
        if pS <> *null;
          ai = fs(x);
          if fuente = F_ESTAMPA;
            ai = ai * est(4 * x);
          endif;
        endif;
        f = f * ai;
        al = al / %max(ai : 1e-9);
      endif;
      if g(G_AIS) = 1;
        ai = fuAlfa;
        if pM <> *null;
          ai = ai * mas(x);
        endif;
        f = f * ai;
        al = al / %max(ai : 1e-9);
      endif;
      if pF <> *null;
        fo(x) = fo(x) + f - fo(x) * f;
      endif;
    endif;
    if capaKo and not capaSuma;
      if pB <> *null and modo > 0;     // se funde con lo de debajo del grupo, no con lo que haya ya en el
        ab = deb(i + 4);
        if ab > 1 - FU_NADA;
          ab = 1;
        endif;
        if ab > 0;
          for k = 1 to 3;
            b(k) = deb(i + k) / ab;
            c(k) = s(k);
          endfor;
          fundeTres(modo : %addr(b) : %addr(c) : %addr(r3));
          for k = 1 to 3;
            c(k) = (1 - ab) * c(k) + ab * r3(k);
          endfor;
          for k = 1 to 3;
            d(i + k) = d(i + k) * (1 - f) + c(k) * al * f;
          endfor;
          d(i + 4) = d(i + 4) * (1 - f) + al * f;
          iter;
        endif;
      endif;
      for k = 1 to 3;
        d(i + k) = d(i + k) * (1 - f) + s(k) * al * f;
      endfor;
      d(i + 4) = d(i + 4) * (1 - f) + al * f;
      iter;
    endif;
    f = f * al;
    if f <= 0;
      iter;
    endif;
    ab = d(i + 4);
    if pB <> *null;
      ab = ab + deb(i + 4) * (1 - ab);
    endif;
    if ab > 1 - FU_NADA;
      ab = 1;
    endif;
    if modo > 0 and ab > 0;
      for k = 1 to 3;
        b(k) = d(i + k) / ab;
        if pB <> *null;
          b(k) = b(k) + deb(i + k) * (1 - d(i + 4)) / ab;
        endif;
      endfor;
      fundeTres(modo : %addr(b) : %addr(s) : %addr(c));
      for k = 1 to 3;
        d(i + k) = d(i + k) * (1 - f) + f * ((1 - ab) * s(k) + ab * c(k));
      endfor;
    else;
      for k = 1 to 3;
        d(i + k) = d(i + k) * (1 - f) + f * s(k);
      endfor;
    endif;
    d(i + 4) = d(i + 4) + f - d(i + 4) * f;
  endfor;
end-proc;

// Pinta todo lo que deja el recorte
dcl-proc pintaTodo;
  dcl-s cob float(4) dim(1) based(pCob);
  dcl-s y   int(10);
  dcl-s x   int(10);
  dcl-s a   int(10);
  dcl-s b   int(10);
  if ptDentro;
    if not ptTinta(g(G_REC + 3) - g(G_REC + 1) : %max(0 : g(G_REC + 4) - g(G_REC + 2)));
      return;
    endif;
  endif;
  if capaEntera();
    return;
  endif;
  a = %int(g(G_REC + 1));
  b = %int(g(G_REC + 3));
  colaAparta(a : g(G_REC + 2) : b : g(G_REC + 4));   // lo que no toque sigue en espera
  for y = %int(g(G_REC + 2)) to %int(g(G_REC + 4)) - 1;
    for x = a + 1 to b;
      cob(x) = 1;
    endfor;
    cobA = a;
    cobB = b;
    pintaFila(y);
  endfor;
  colaJunta();
  for x = 1 to ancho;
    cob(x) = 0;
  endfor;
end-proc;

// Color de los pixeles [a, z) de la fila y, en pFila
dcl-proc colorFila;
  dcl-pi *n;
    y int(10) value;
    a int(10) value;
    z int(10) value;
  end-pi;
  dcl-s fil float(4) dim(1) based(pFila);
  dcl-s pO  pointer;
  dcl-s o   float(4) dim(4) based(pO);
  dcl-s pU  pointer;
  dcl-s u   float(4) dim(4) based(pU);
  dcl-s op  float(4);
  dcl-s c1  float(4);
  dcl-s c2  float(4);
  dcl-s c3  float(4);
  dcl-s t   int(20);
  dcl-s x   int(10);
  if fuente = F_CAPA;
    t = y;
    pO = pFuCapa + (t * ancho + a) * 16;
    pU = pFila + aEnt64(a) * 16;
    for x = a to z - 1;
      op = o(4);
      if op > 0;
        c1 = o(1) / op;
        c2 = o(2) / op;
        c3 = o(3) / op;
      else;
        c1 = 0;
        c2 = 0;
        c3 = 0;
      endif;
      u(1) = c1;
      u(2) = c2;
      u(3) = c3;
      u(4) = op;
      pO += 16;
      pU += 16;
    endfor;
  elseif fuente = F_SOMBRA;
    x = a;
    dow x < z;
      sombraLote(x : y : %min(TANDA : z - x) : pFila);
      x += TANDA;
    enddo;
  elseif fuente = F_ESTAMPA;
    estampaFila(y : a : z);
  elseif fuente = F_LISO;            // tambien un patron: un degradado de un solo color
    for x = a to z - 1;
      fil(4 * x + 1) = fuR;
      fil(4 * x + 2) = fuG;
      fil(4 * x + 3) = fuB;
      fil(4 * x + 4) = 1;
    endfor;
  else;
    imagenFila(y : a : z);
  endif;
end-proc;
