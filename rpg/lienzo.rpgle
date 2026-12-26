**FREE
// Fiuu-Boom: la capa de la pagina, que se blanquea segun se pinta. En la pagina corriente queda en blanco
// la mayor parte, y blanquearla entera y pasarla entera a bytes costaba mas que dibujar lo demas.
//
// De cada fila de la capa de la pagina solo vale el intervalo [liA, liB); fuera, la fila es blanca aunque
// la memoria diga otra cosa. Quien escriba en pCapa sin pasar por pintaFila tiene que llamar antes a
// liVale() con lo que toca de cada fila, o a liCaja() si no se sale del recorte rectangular. Las capas de los grupos no van asi.

dcl-c LIGUARDA 1073741824;   // la capa se guarda para la pagina siguiente si no pasa de aqui: devolverla y estrenar otra cuesta mas que pintar

dcl-s liCapa pointer;        // la capa de la pagina, en float(4) como todas
dcl-s liCabe int(20);        // bytes que tiene
dcl-s liPA   pointer;
dcl-s liPB   pointer;
dcl-s liA    int(10) dim(1) based(liPA);
dcl-s liB    int(10) dim(1) based(liPB);

// Donde una imagen lo tapa todo no hace falta la capa: dentro de [liA, liB), el trozo [liC, liD) de la fila esta ya
// en los bytes de la pagina, y sus colores son suma x liInv: las sumas, en liSumas o, si liT es 0, los
// mismos bytes. Si luego se pinta encima (liFila), pasa a la capa como si hubiera estado siempre alli.
dcl-s liPC   pointer;
dcl-s liC    int(10) dim(1) based(liPC);
dcl-s liPD   pointer;
dcl-s liD    int(10) dim(1) based(liPD);
dcl-s liPInv pointer;
dcl-s liInv  float(4) dim(1) based(liPInv);
dcl-s liPT   pointer;
dcl-s liT    uns(3) dim(1) based(liPT);      // colores por pixel de las sumas, 1 o 3; 0, bytes
dcl-s liSumas pointer;       // 3 uns(5) por pixel de la pagina

// Si algo se funde con el papel (papelMira, en pagina.rpgle), lo que no se ha pintado no es blanco, sino transparente, y el papel
// se pone al acabar el contenido (liPapel). Todo lo demas va igual.
dcl-s liVacio  float(4) inz(1);    // los cuatro numeros de un pixel sin pintar: 1 o 0
dcl-s liCallado ind;         // el papel ya no se puede quitar aunque no se vea en las filas: no se ha pintado un blanco, por caer sobre
                             // blanco, o se ha dejado en bytes algo mezclado con el

dcl-s liAlto   int(10);      // filas de la pagina: alto es otro mientras se dibuja una tesela o una textura

// Pasa a la capa transparente sin volver a empezar. *off si ya hay algo mezclado con el blanco
dcl-proc liQuitaPapel;
  dcl-pi *n ind;
  end-pi;
  dcl-s y int(10);
  if liCallado;
    return *off;
  endif;
  for y = 1 to liAlto;
    if liB(y) > liA(y) and (liC(y) > liA(y) or liD(y) < liB(y));     // en bytes es opaco, o lo dice liCallado
      return *off;
    endif;
  endfor;
  liVacio = 0;
  return *on;
end-proc;

// El papel, debajo de lo pintado. Lo que espera en la cola puede seguir ahi: va encima, y da lo mismo
dcl-proc liPapel;
  dcl-s y int(10);
  dcl-s n int(20) inz(0);
  dcl-s libre ind;
  for y = 1 to alto;
    n += %max(0 : liB(y) - liA(y) - (liD(y) - liC(y)));
  endfor;
  if n > 0;
    libre = coLibre;
    coLibre = *on;                     // lanzaObreros no tiene que vaciar la cola
    obra(OB_PAPEL : 0 : alto : %int(%div(n : alto)) + 1 : 16);
    coLibre = libre;
  endif;
  liVacio = 1;
end-proc;

dcl-proc papelFila;
  dcl-pi *n;
    y int(10) value;
  end-pi;
  dcl-s p pointer;
  if liB(y + 1) <= liA(y + 1);
    return;
  endif;
  p = liCapa + aEnt64(y) * ancho * 16;
  if liD(y + 1) > liC(y + 1);
    papelTrozo(p + aEnt64(liA(y + 1)) * 16 : liC(y + 1) - liA(y + 1));
    papelTrozo(p + aEnt64(liD(y + 1)) * 16 : liB(y + 1) - liD(y + 1));
  else;
    papelTrozo(p + aEnt64(liA(y + 1)) * 16 : liB(y + 1) - liA(y + 1));
  endif;
end-proc;

dcl-proc papelTrozo;         // n pixeles
  dcl-pi *n;
    pD pointer value;
    n  int(10) value;
  end-pi;
  dcl-s d float(4) dim(1) based(pD);
  dcl-s i int(10);
  dcl-s f float(4);
  dcl-s u float(4) inz(1);
  for i = 0 to n - 1;
    f = u - d(4 * i + 4);
    d(4 * i + 1) = d(4 * i + 1) + f;
    d(4 * i + 2) = d(4 * i + 2) + f;
    d(4 * i + 3) = d(4 * i + 3) + f;
    d(4 * i + 4) = u;
  endfor;
end-proc;

// Una pagina grande y recien reservada cuesta tanto estrenarla, al ponerla en blanco, como pintar el texto que lleva. La blanquean un par
// de hilos mientras se lee el contenido, por tandas desde arriba, hasta que alguien va a escribir en ella (biCorta). Las filas de antes de
// biBlancas ya estan a 255, salvo las que se hayan escrito luego (biSucia): liTrozo se las ahorra.
// Llevan su propia copia de las medidas: ancho y alto cambian mientras se dibuja una tesela o un grupo.
// biVa solo lo toca el hilo principal, sin obreros en marcha; de biPara a biBlancas, con biCierre echado.
dcl-c BI_MIN   8388608;      // bytes de la pagina
dcl-c BI_TANDA 262144;
dcl-s biCierre int(20) dim(16);
dcl-s biAviso  int(20) dim(16);
dcl-s biListo  ind;
dcl-s biVa     ind;          // hay hilos en ello, o los ha habido en esta pagina
dcl-s biP      pointer;      // la pagina: no cambian mientras haya hilos
dcl-s biFila   int(20);      // bytes de cada fila
dcl-s biAlto   int(10);
dcl-s biPara   ind;
dcl-s biVivos  int(10);      // los que estan en ello: quien aun no ha empezado no cuenta, y ya no empezara
dcl-s biIds    int(20) dim(2);
dcl-s biHay    int(10);      // hilos por recoger. Solo lo toca el hilo principal
dcl-s biSig    int(10);      // la primera fila sin dar
dcl-s biBlancas int(10);
dcl-s biPSucia pointer;
dcl-s biSucia  ind dim(1) based(biPSucia);

dcl-proc biHilo;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s y int(10);
  dcl-s n int(10);
  cierreEcha(%addr(biCierre));
  biVivos += 1;
  dow not biPara and biSig < biAlto;
    y = biSig;
    n = %int(%min(%div(BI_TANDA : biFila) + 1 : biAlto - y));
    biSig += n;
    cierreQuita(%addr(biCierre));
    llena(biP + y * biFila : 255 : n * biFila);
    cierreEcha(%addr(biCierre));
  enddo;
  biVivos -= 1;
  condAvisaTodos(%addr(biAviso));
  cierreQuita(%addr(biCierre));
  return *null;
end-proc;

dcl-proc biEmpieza;          // pImagen esta recien reservada, y los hilos de la pagina anterior, recogidos
  dcl-s i  int(10);
  if aEnt64(ancho) * alto * 3 < BI_MIN or numHilos < 4;
    return;
  endif;
  if not biListo;
    cierreInicia(%addr(biCierre) : *null);
    condInicia(%addr(biAviso) : *null);
    biListo = *on;
  endif;
  libera(biPSucia);
  biPSucia = reservaCeros(alto : 1);
  if biPSucia = *null;
    return;
  endif;
  biP = pImagen;
  biFila = aEnt64(ancho) * 3;
  biAlto = alto;
  biPara = *off;
  biSig = 0;
  biVa = *on;
  // hiloSuelta aqui no vale: en Windows, si el hilo ya ha acabado, el siguiente puede coger su ficha a medio soltar y no llegar a empezar
  for i = 1 to 2;
    if hiloCrear(%addr(biIds(biHay + 1)) : %paddr(biHilo) : *null) = 0;
      biHay += 1;
    endif;
  endfor;
end-proc;

dcl-proc biCorta;            // que lo dejen, y a esperar a la tanda que tengan entre manos. Vale desde varios hilos
  if not biVa;
    return;
  endif;
  cierreEcha(%addr(biCierre));
  biPara = *on;
  dow biVivos > 0;
    condEspera(%addr(biAviso) : %addr(biCierre));
  enddo;
  biBlancas = biSig;
  cierreQuita(%addr(biCierre));
end-proc;

dcl-proc biRecoge;           // que no quede ninguno. Solo desde el hilo principal
  biCorta();
  dow biHay > 0;
    hiloEsperar(biIds(biHay) : *null);
    biHay -= 1;
  enddo;
end-proc;

dcl-proc biAcaba;            // antes de soltar o volver a usar pImagen
  biRecoge();
  biVa = *off;
  biBlancas = 0;
end-proc;

// Prepara la capa de una pagina de ancho x alto y la devuelve, o *null si no hay memoria
dcl-proc liNueva;
  dcl-pi *n pointer;
  end-pi;
  dcl-s n int(20);
  n = ancho;
  n = n * alto * 16;
  if liCapa <> *null and liCabe < n;
    libera(liCapa);
    liCapa = *null;
  endif;
  if liCapa = *null;
    liCapa = reserva(n);
    liCabe = n;
  endif;
  libera(liPA);
  libera(liPB);
  libera(liPC);
  libera(liPD);
  libera(liPInv);
  libera(liPT);
  libera(liSumas);
  liSumas = *null;
  liVacio = 1;
  liCallado = *off;
  liAlto = alto;
  liPC = reservaCeros(alto : 4);
  liPD = reservaCeros(alto : 4);
  liPInv = reservaCeros(alto : 4);
  liPT = reservaCeros(alto : 1);
  liPA = reservaCeros(alto : 4);
  liPB = reservaCeros(alto : 4);
  if liCapa = *null or liPA = *null or liPB = *null or liPC = *null or liPD = *null or liPInv = *null or liPT = *null;
    return *null;
  endif;
  return liCapa;
end-proc;

dcl-proc liAcaba;            // la pagina ya esta
  if liCabe > LIGUARDA;
    libera(liCapa);
    liCapa = *null;
  endif;
end-proc;

dcl-proc liBlanco;           // pixeles [a, z) de una fila, sin pintar
  dcl-pi *n;
    pD pointer value;
    a  int(10) value;
    z  int(10) value;
  end-pi;
  dcl-s d float(4) dim(1) based(pD);
  dcl-s i int(10);
  dcl-s v float(4);
  v = liVacio;
  for i = a * 4 + 1 to z * 4;
    d(i) = v;
  endfor;
end-proc;

// Que los pixeles [a, z) de la fila y valgan
dcl-proc liFila;
  dcl-pi *n;
    y int(10) value;
    a int(10) value;
    z int(10) value;
  end-pi;
  dcl-s p pointer;
  dcl-s t int(20);
  if z <= a;
    return;
  endif;
  if a < liD(y + 1) and z > liC(y + 1);
    liACapa(y);
  endif;
  if liA(y + 1) <= a and liB(y + 1) >= z;
    return;
  endif;
  t = y;
  p = liCapa + t * ancho * 16;
  a = %bitand(a : -16);
  z = %min(%bitand(z + 15 : -16) : ancho);
  if liB(y + 1) <= liA(y + 1);
    liBlanco(p : a : z);
    liA(y + 1) = a;
    liB(y + 1) = z;
    return;
  endif;
  if a < liA(y + 1);
    liBlanco(p : a : liA(y + 1));
    liA(y + 1) = a;
  endif;
  if z > liB(y + 1);
    liBlanco(p : liB(y + 1) : z);
    liB(y + 1) = z;
  endif;
end-proc;

dcl-proc liConSumas;         // se van a poner filas con sumas
  dcl-s n int(20);
  if liSumas = *null;
    n = ancho;
    liSumas = reserva(n * alto * 6);
    if liSumas = *null;
      falla('~no hay memoria para una imagen');
    endif;
  endif;
end-proc;

// El trozo que esta en bytes, a la capa
dcl-proc liACapa;
  dcl-pi *n;
    y int(10) value;
  end-pi;
  liDeBytes(y : liC(y + 1) : liD(y + 1) : liCapa + aEnt64(y) * ancho * 16);
  liC(y + 1) = 0;
  liD(y + 1) = 0;
end-proc;

// Los pixeles [a, z) de la fila y, que estan en bytes, en float(4). En pD, el sitio del primero de la fila
dcl-proc liDeBytes;
  dcl-pi *n;
    y  int(10) value;
    a  int(10) value;
    z  int(10) value;
    pD pointer value;
  end-pi;
  dcl-s d  float(4) dim(1) based(pD);
  dcl-s pB pointer;
  dcl-s b  uns(3) dim(1) based(pB);
  dcl-s pS pointer;
  dcl-s s  uns(5) dim(1) based(pS);
  dcl-s i  int(20);
  dcl-s o  int(20);
  dcl-s f  float(4);
  dcl-s v  float(4);
  o = y;
  o = o * ancho;
  pB = pImagen + o * 3;
  if liT(y + 1) > 0;
    pS = liSumas + o * 6;
  endif;
  f = liInv(y + 1);
  if liT(y + 1) = 0;
    for i = a to z - 1;
      d(4 * i + 1) = b(3 * i + 1) * f;
      d(4 * i + 2) = b(3 * i + 2) * f;
      d(4 * i + 3) = b(3 * i + 3) * f;
      d(4 * i + 4) = 1;
    endfor;
  elseif liT(y + 1) = 1;
    for i = a to z - 1;
      v = s(i + 1) * f;
      d(4 * i + 1) = v;
      d(4 * i + 2) = v;
      d(4 * i + 3) = v;
      d(4 * i + 4) = 1;
    endfor;
  else;
    for i = a to z - 1;
      d(4 * i + 1) = s(3 * i + 1) * f;
      d(4 * i + 2) = s(3 * i + 2) * f;
      d(4 * i + 3) = s(3 * i + 3) * f;
      d(4 * i + 4) = 1;
    endfor;
  endif;
end-proc;

// Los pixeles [a, z) de la fila y, esten donde esten, en float(4). En pD, el sitio del primero de la fila
dcl-proc liLee;
  dcl-pi *n;
    y  int(10) value;
    a  int(10) value;
    z  int(10) value;
    pD pointer value;
  end-pi;
  dcl-s va int(10);
  dcl-s vz int(10);
  dcl-s c  int(10);
  dcl-s d  int(10);
  dcl-s p  pointer;
  va = %min(z : %max(a : liA(y + 1)));
  vz = %max(va : %min(z : liB(y + 1)));
  if liB(y + 1) <= liA(y + 1);
    va = z;
    vz = z;
  endif;
  liBlanco(pD : a : va);
  liBlanco(pD : vz : z);
  if vz <= va;
    return;
  endif;
  c = vz;
  d = vz;
  if liD(y + 1) > liC(y + 1);
    c = %min(vz : %max(va : liC(y + 1)));
    d = %max(c : %min(vz : liD(y + 1)));
  endif;
  p = liCapa + aEnt64(y) * ancho * 16;
  copia(pD + aEnt64(va) * 16 : p + aEnt64(va) * 16 : aEnt64(c - va) * 16);
  liDeBytes(y : c : d : pD);
  copia(pD + aEnt64(d) * 16 : p + aEnt64(d) * 16 : aEnt64(vz - d) * 16);
end-proc;

// Pone en [a, z) de la fila y algo que lo tapa todo: pB, sus bytes; pS, las sumas de las que salen (t por pixel), o
// *null si son los mismos bytes; color = suma x inv
dcl-proc liOpaca;
  dcl-pi *n;
    y   int(10) value;
    a   int(10) value;
    z   int(10) value;
    pB  pointer value;
    pS  pointer value;
    t   int(10) value;
    inv float(4) value;
  end-pi;
  dcl-s o  int(20);
  o = y;
  o = o * ancho;
  if pS = *null;
    t = 0;
  endif;
  liEnBytes(y : a : z : t : inv);
  copia(pImagen + (o + a) * 3 : pB : aEnt64(z - a) * 3);
  if t > 0;
    copia(liSumas + o * 6 + aEnt64(a) * t * 2 : pS : aEnt64(z - a) * t * 2);
  endif;
end-proc;

// Entre dos imagenes una al lado de otra quedan uno o dos pixeles con un poco de cada una, que van en la capa. Para que el trozo que
// esta en bytes siga siendo uno solo, esos pocos pasan tambien a bytes y sumas. *off si no se pueden escribir asi.
dcl-c LI_HUECO 4;
dcl-proc liTapaHueco;
  dcl-pi *n ind;
    y   int(10) value;
    a   int(10) value;
    z   int(10) value;
    t   int(10) value;
    inv float(4) value;
  end-pi;
  dcl-s f  float(4) dim(16);
  dcl-s i  int(10);
  liLee(y : a : z : %addr(f) - aEnt64(a) * 16);
  if t = 1 and not liGris(%addr(f) : z - a);
    return *off;
  endif;
  if liVacio = 0;                      // en bytes solo cabe lo opaco
    for i = 1 to z - a;
      if f(4 * i) < 1;
        return *off;
      endif;
    endfor;
  endif;
  if liVacio = 1;
    liCallado = *on;                   // el hueco es blanco, o lleva blanco
  endif;
  liEscribe(y : a : z - a : %addr(f) : t : inv);
  return *on;
end-proc;

dcl-proc liGris;             // son grises esos n pixeles?
  dcl-pi *n ind;
    pF pointer value;
    n  int(10) value;
  end-pi;
  dcl-s f float(4) dim(1) based(pF);
  dcl-s i int(10);
  for i = 0 to n - 1;
    if f(4 * i + 1) <> f(4 * i + 2) or f(4 * i + 1) <> f(4 * i + 3);
      return *off;
    endif;
  endfor;
  return *on;
end-proc;

dcl-proc liEscribe;          // n pixeles, en bytes y en sumas, desde el a de la fila y
  dcl-pi *n;
    y   int(10) value;
    a   int(10) value;
    n   int(10) value;
    pF  pointer value;
    t   int(10) value;
    inv float(4) value;
  end-pi;
  dcl-s f  float(4) dim(1) based(pF);
  dcl-s pS pointer;
  dcl-s s  uns(5) dim(1) based(pS);
  dcl-s i  int(10);
  dcl-s k  int(10);
  dcl-s o  int(20);
  o = aEnt64(y) * ancho;
  liPasa(pImagen + (o + a) * 3 : pF : n);
  if t > 0;
    pS = liSumas + o * 6 + aEnt64(a) * t * 2;
    for i = 0 to n - 1;
      for k = 1 to t;
        s(i * t + k) = %int(%min(%max(f(4 * i + k) : 0) / inv + 0.5 : 65535.0));
      endfor;
    endfor;
  endif;
end-proc;

// Apunta que [a, z) de la fila y pasa a estar en bytes, y lo tapa todo: quien llama los escribe despues en pImagen. Si algun pixel
// no es opaco de por si, sino por el blanco que tiene debajo, tiene que poner liCallado
dcl-proc liEnBytes;
  dcl-pi *n;
    y   int(10) value;
    a   int(10) value;
    z   int(10) value;
    t   int(10) value;
    inv float(4) value;
  end-pi;
  dcl-s p  pointer;
  dcl-s c  int(10);
  dcl-s d  int(10);
  dcl-s junta ind;
  if biVa and not biSucia(y + 1);      // la primera vez de cada fila, siempre por el cierre: sin el, en ARM el blanco puede llegar despues
    biCorta();
    biSucia(y + 1) = *on;              // una fila es de un solo hilo en cada obra
  endif;
  p = liCapa + aEnt64(y) * ancho * 16;
  c = a;
  d = z;
  if liD(y + 1) > liC(y + 1) and (a > liC(y + 1) or z < liD(y + 1));     // no tapa todo lo que habia en bytes
    junta = liT(y + 1) = t and liInv(y + 1) = inv and a <= liD(y + 1) + LI_HUECO and z >= liC(y + 1) - LI_HUECO;
    if junta and a > liD(y + 1);
      junta = liTapaHueco(y : liD(y + 1) : a : t : inv);
    elseif junta and z < liC(y + 1);
      junta = liTapaHueco(y : z : liC(y + 1) : t : inv);
    endif;
    if junta;
      c = %min(a : liC(y + 1));
      d = %max(z : liD(y + 1));
    else;
      liACapa(y);
    endif;
  endif;
  if liB(y + 1) <= liA(y + 1);
    liA(y + 1) = a;
    liB(y + 1) = z;
  else;
    if z < liA(y + 1);
      liBlanco(p : z : liA(y + 1));
    endif;
    if a > liB(y + 1);
      liBlanco(p : liB(y + 1) : a);
    endif;
    liA(y + 1) = %min(a : liA(y + 1));
    liB(y + 1) = %max(z : liB(y + 1));
  endif;
  liC(y + 1) = c;
  liD(y + 1) = d;
  liT(y + 1) = t;
  liInv(y + 1) = inv;
end-proc;

dcl-proc liPasa;             // n pixeles de una capa, opacos, a bytes
  dcl-pi *n;
    pD pointer value;
    pO pointer value;
    n  int(10) value;
  end-pi;
  dcl-s c float(4) dim(1) based(pO);
  dcl-s d uns(3) dim(1) based(pD);
  dcl-s m float(4) inz(0.5);
  dcl-s i int(20);
  for i = 0 to n - 1;
    d(3 * i + 1) = %int(c(4 * i + 1) * 255 + m);
    d(3 * i + 2) = %int(c(4 * i + 2) * 255 + m);
    d(3 * i + 3) = %int(c(4 * i + 3) * 255 + m);
  endfor;
end-proc;

dcl-proc liPorPasar;         // pixeles por fila, de media, que quedan por pasar a bytes
  dcl-pi *n int(10);
  end-pi;
  dcl-s n int(20) inz(0);
  dcl-s y int(10);
  for y = 1 to alto;
    n += liD(y) - liC(y);
  endfor;
  return %max(ancho - %int(%div(n : alto)) : 1);
end-proc;

// Se van a pintar los pixeles [a, z) de la fila y de pCapa. *off si no hay nada que hacer: blanco sobre lo
// que sigue en blanco no cambia nada.
dcl-proc liPrepara;
  dcl-pi *n ind;
    y int(10) value;
    a int(10);
    z int(10);
  end-pi;
  if pCapa <> liCapa;
    capaMarca(pCapa : y : a : z);
    return *on;
  endif;
  colaVuelca();
  if fuente = F_LISO and fuR = 1 and fuG = 1 and fuB = 1 and g(G_FUSION) = 0 and not capaKo and liVacio = 1;
    if a < liA(y + 1) or z > liB(y + 1);
      liCallado = *on;
    endif;
    a = %max(a : liA(y + 1));
    z = %min(z : liB(y + 1));
    if z <= a;
      return *off;
    endif;
  endif;
  liFila(y : a : z);
  return *on;
end-proc;

// Lo mismo, si p es la capa de la pagina. Vale desde varios hilos si cada fila es de uno solo.
dcl-proc liVale;
  dcl-pi *n;
    p pointer value;
    y int(10) value;
    a int(10) value;
    z int(10) value;
  end-pi;
  if p = liCapa;
    colaVuelca();            // en un hilo no hay nada: lo pinto quien lo lanza
    liFila(y : a : z);
  else;
    capaMarca(p : y : a : z);
  endif;
end-proc;

dcl-proc capaMarcaCaja;       // todo lo que deja el recorte rectangular
  dcl-s y int(10);
  for y = %int(g(G_REC + 2)) to %int(g(G_REC + 4)) - 1;
    capaMarca(pCapa : y : %int(g(G_REC + 1)) : %int(g(G_REC + 3)));
  endfor;
end-proc;

dcl-proc liCaja;             // que valga todo lo que deja el recorte rectangular
  dcl-s y int(10);
  dcl-s z int(10);
  dcl-s a int(10);
  dcl-s b int(10);
  if pCapa <> liCapa;
    capaMarcaCaja();
    return;
  endif;
  colaVuelca();
  y = %int(g(G_REC + 2));
  z = %int(g(G_REC + 4));
  a = %int(g(G_REC + 1));
  b = %int(g(G_REC + 3));
  // las filas que ya valen: casi siempre todas, si ya se ha pasado por aqui
  dow y < z;
    if a < b and (liA(y + 1) > a or liB(y + 1) < b or (a < liD(y + 1) and b > liC(y + 1)));
      leave;
    endif;
    y += 1;
  enddo;
  if y < z and numHilos > 1 and (b - a) * (z - y) > 200000;
    obra(OB_BLANCO : y : z : b - a : 16);
    return;
  endif;
  dow y < z;
    liFila(y : a : b);
    y += 1;
  enddo;
end-proc;

// Lo mismo, para quien va a escribir todos los pixeles del recorte: no hace falta blanquear antes
dcl-proc liCubre;
  dcl-s y int(10);
  dcl-s a int(10);
  dcl-s z int(10);
  if pCapa <> liCapa;
    capaMarcaCaja();
    return;
  endif;
  colaVuelca();
  a = %int(g(G_REC + 1));
  z = %int(g(G_REC + 3));
  for y = %int(g(G_REC + 2)) to %int(g(G_REC + 4)) - 1;
    if liB(y + 1) <= liA(y + 1) and z > a;
      liA(y + 1) = a;
      liB(y + 1) = z;
    else;
      liFila(y : a : z);
    endif;
  endfor;
end-proc;

// La fila y de la pagina, en bytes
dcl-proc liBytes;
  dcl-pi *n;
    y    int(10) value;
    pImg pointer value;
  end-pi;
  liTrozo(y : pImg + aEnt64(y) * ancho * 3 : 0 : ancho);
end-proc;

// Los pixeles [x0, x1) de la fila y, en bytes. En pD, el sitio de la fila en pImagen
dcl-proc liTrozo;
  dcl-pi *n;
    y   int(10) value;
    pD  pointer value;
    x0  int(10) value;
    x1  int(10) value;
  end-pi;
  dcl-s pO  pointer;
  dcl-s a   int(10);
  dcl-s z   int(10);
  dcl-s c   int(10);
  dcl-s d   int(10);
  dcl-s ya  ind;
  if x1 <= x0;
    return;
  endif;
  a = %min(x1 : %max(x0 : liA(y + 1)));
  z = %max(a : %min(x1 : liB(y + 1)));
  if liB(y + 1) <= liA(y + 1) or z <= a;
    a = x0;
    z = x0;
  endif;
  ya = y < biBlancas;                  // ya esta en blanco?
  if ya;
    ya = not biSucia(y + 1);
  endif;
  if not ya;
    llena(pD + aEnt64(x0) * 3 : 255 : aEnt64(a - x0) * 3);
    llena(pD + aEnt64(z) * 3 : 255 : aEnt64(x1 - z) * 3);
  endif;
  if z <= a;
    return;
  endif;
  c = z;
  d = z;
  if liD(y + 1) > liC(y + 1);          // lo que ya esta
    c = %min(z : %max(a : liC(y + 1)));
    d = %max(c : %min(z : liD(y + 1)));
  endif;
  pO = liCapa + aEnt64(y) * ancho * 16;
  liPasa(pD + aEnt64(a) * 3 : pO + aEnt64(a) * 16 : c - a);
  liPasa(pD + aEnt64(d) * 3 : pO + aEnt64(d) * 16 : z - d);
end-proc;
