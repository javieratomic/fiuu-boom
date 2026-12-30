**FREE
// Fiuu-Boom: contenidos de muchos MB con millones de cosas menudas, entre todos los hilos.
// El contenido se parte en trozos y se recorre dos veces. En la primera (meMira) cada hilo solo separa piezas: apunta los
// cambios de estado, comprueba que los trozos encajan y se para en lo que aqui no se sabe hacer (recortes,
// imagenes, patrones, guiones...). Con eso se sabe el estado con el que empieza cada trozo. En la
// segunda (meTramo) cada hilo pinta varios trozos seguidos en una capa propia y transparente; como componer es
// asociativo, juntar las capas en orden da lo mismo que pintar de corrido. Un camino que dura varios tramos se
// reparte: cada uno suma su parte de la cobertura. El hilo que acaba se lleva la mitad de lo que le quede al
// que mas, en otra capa.
// La cobertura es el area exacta de cada poligono en cada pixel, y sumar areas solo vale si los poligonos no se cruzan:
// se comprueba (meSimple, meOrden). Lo que no lo cumple va por muestreo, como en rasteriza(), o devuelve
// el contenido al interprete general.

dcl-c ME_MIN   1048576;      // bytes de contenido para que compense
dcl-c ME_MAXT  512;          // trozos: que el ultimo no haga esperar, que hay nucleos lentos
dcl-c ME_CAPAS 24;           // capas, como mucho
dcl-c ME_LARGO 262144;       // un camino mas largo que esto se pinta segun se lee
dcl-c ME_NLAR  64;
dcl-c ME_FU    32;           // fuentes
dcl-c ME_NADA  0.00002;     // cobertura que solo puede ser error de redondeo
dcl-c ME_NIV   40;           // niveles de q dentro de un trozo, sobre los de partida

dcl-s meCl     uns(3) dim(256);     // clase de cada byte: 1 blanco, 2 de numero, 4 delimitador
dcl-s mePot    float(8) dim(20);
dcl-s meBuf    pointer;
dcl-s meTam    int(20);
dcl-s meN      int(10);             // trozos
dcl-s meIni    int(20) dim(513);
dcl-s meFin    int(20) dim(513);
dcl-s meTipo   int(20) dim(513);     // operador con el que empieza
dcl-s mePrim   int(20) dim(513);     // primer operador que pinta el camino, o 0
dcl-s meAbre   int(20) dim(513);     // donde empieza el camino que queda abierto al final, o -1
dcl-s meQue    int(10) dim(513);     // 0 llega al final, 1 se para antes, 2 no puede ni empezar, 3 no encaja
dcl-s meLis    pointer dim(513);     // cambios de estado: pares desde, hasta
dcl-s meNLis   int(20) dim(513);
dcl-s meLar    int(20) dim(65664);   // caminos largos de cada trozo: desde y operador
dcl-s meNLar   int(10) dim(513);
dcl-s meFuIni  int(20) dim(32);     // nombres de fuente
dcl-s meFuFin  int(20) dim(32);
dcl-s meFuIdx  int(10) dim(32);
dcl-s meNFu    int(10);
dcl-s meAb     ind dim(513);         // empieza con un camino abierto
dcl-s meOpAb   int(20) dim(513);     // que lo pinta
dcl-s meOpFin  int(20) dim(513);     // y al que queda abierto al final
dcl-s meEst    pointer dim(513);     // niveles de estado al empezar
dcl-s meNiv    int(10) dim(513);
dcl-s meNivMax int(10);            // sitio para niveles
dcl-s meSuelo  int(10);
dcl-s meNT     int(10);             // tramos: siguiente trozo, detras del ultimo y si ya tiene hilo
dcl-s meTopeT  int(10);
dcl-s meTIni   int(10) dim(64);     // con cual empieza
dcl-s meTSig   int(10) dim(64);
dcl-s meTFin   int(10) dim(64);
dcl-s meTHilo  ind dim(64);
dcl-s meCapY0  int(20) dim(513);     // filas de la capa con algo pintado
dcl-s meCapY1  int(20) dim(513);
dcl-s meCapa   pointer dim(513);     // lo pintado
dcl-s meA      pointer dim(513);     // cobertura del camino abierto al empezar, en incrementos
dcl-s meZ      pointer dim(513);     // y del que se queda abierto
dcl-s meOrdA   float(8) dim(8208);  // el orden de sus piezas (ver meOrden), 16 por trozo
dcl-s meOrdZ   float(8) dim(8208);
dcl-s meMarB   int(10) dim(513);     // marcas (BMC y BDC, con sus EMC): cuantas se cierran de las de antes, en negativo,
dcl-s meMarN   int(10) dim(513);     // y cuantas hay abiertas de mas al acabar
dcl-s meMaB    int(10);              // lo mismo, de todo lo que ha pintado la ultima llamada
dcl-s meMaN    int(10);
dcl-s meMal    int(20);             // donde empieza lo primero que no se sabe pintar, o -1
dcl-s meCont   pointer;             // contador que se reparten los hilos
dcl-s meCierre int(20) dim(16);
dcl-s meFallos int(10);
dcl-s meSalto  int(20);             // cuanto se espera para volver a probar; crece si no cunde

// Con una mascara suave, la cobertura se multiplica por ella en cada pixel. Y fundir con Multiply o Screen es, como
// componer sin fusion, quedarse con una parte de lo de debajo (otra en cada color) y sumar algo: tambien es asociativo.
// La capa de un trozo guarda por color cuanto quita (y en Screen, que es lo mismo, cuanto pone). Con Multiply eso solo
// vale si lo de debajo es opaco.
dcl-s meModo int(10);                // 0, 1 (Multiply) o 2 (Screen)
dcl-s meSua  pointer;                // o *null

dcl-proc meCoge;
  dcl-pi *n int(20);
    n int(20) value;
  end-pi;
  dcl-s c int(20) dim(8) based(meCont);
  dcl-s v int(20);
  cierreEcha(%addr(meCierre));
  v = c(1);
  c(1) = v + n;
  cierreQuita(%addr(meCierre));
  return v;
end-proc;

dcl-proc meFalla;            // no se sabe pintar lo que empieza en pos
  dcl-pi *n;
    pos int(20) value;
  end-pi;
  cierreEcha(%addr(meCierre));
  if meMal < 0 or pos < meMal;
    meMal = pos;
  endif;
  cierreQuita(%addr(meCierre));
end-proc;

dcl-proc mePrepara;
  dcl-s i int(10);
  if mePot(1) = 1;
    return;
  endif;
  for i = 0 to 255;
    meCl(i + 1) = 0;
    if esBlanco(i);
      meCl(i + 1) = 1;
    elseif esDelim(i);
      meCl(i + 1) = 4;
    elseif (i >= 48 and i <= 57) or i = 43 or i = 45 or i = 46;
      meCl(i + 1) = 2;
    endif;
  endfor;
  mePot(1) = 1;
  for i = 2 to 20;
    mePot(i) = mePot(i - 1) * 10;
  endfor;
end-proc;

// Detras de una cadena que empieza en i, o -1
dcl-proc meCadena;
  dcl-pi *n int(20);
    i int(20) value;
  end-pi;
  dcl-s b    uns(3) dim(1) based(meBuf);
  dcl-s prof int(10) inz(1);
  dcl-s c    int(10);
  if b(i + 1) = 60;
    dow i < meTam;
      if b(i + 1) = 62;
        return i + 1;
      endif;
      i += 1;
    enddo;
    return -1;
  endif;
  i += 1;
  dow i < meTam;
    c = b(i + 1);
    i += 1;
    if c = 41;
      prof -= 1;
      if prof = 0;
        return i;
      endif;
    elseif c = 40;
      prof += 1;
    elseif c = 92;
      i += 1;
    endif;
  enddo;
  return -1;
end-proc;

// Detras de un diccionario << ... >> que empieza en i, o -1
dcl-proc meDicc;
  dcl-pi *n int(20);
    i int(20) value;
  end-pi;
  dcl-s b    uns(3) dim(1) based(meBuf);
  dcl-s prof int(10) inz(0);
  dcl-s c    int(10);
  dow i + 1 < meTam;
    c = b(i + 1);
    if c = 60 and b(i + 2) = 60;
      prof += 1;
      i += 2;
    elseif c = 62 and b(i + 2) = 62;
      prof -= 1;
      i += 2;
      if prof = 0;
        return i;
      endif;
    elseif c = 40 or c = 60;
      i = meCadena(i);
      if i < 0;
        return -1;
      endif;
    elseif c = 37;                       // un comentario ahi dentro: que lo lea otro
      return -1;
    else;
      i += 1;
    endif;
  enddo;
  return -1;
end-proc;

// Las capas opcionales de /Properties que se ven, para saber sin leer el PDF si lo de /OC /Nombre BDC pinta. Los nombres,
// seguidos, en meOcNom. Se rellena antes de poner a mirar a los hilos. Un plano puede tener cientos de capas y usar unas
// pocas en cada pagina: solo se miran las que nombra su contenido, salvo que sea enorme.
dcl-c ME_OC 256;
dcl-s meOcRe  int(20) inz(-2);           // de que recursos
dcl-s meOcN   int(10);
dcl-s meOcFin int(10) dim(256);
dcl-s meOcNom uns(3) dim(8192);
dcl-s meOcDe  pointer;                   // de que contenido son; *null, estan todas

// Apunta los nombres distintos que van detras de un /OC. Devuelve cuantos
dcl-proc meOcUsa;
  dcl-pi *n int(10);
    pB   pointer value;
    tam  int(20) value;
    pIni pointer value;                  // donde empieza cada uno, y donde acaba
    pFin pointer value;
  end-pi;
  dcl-s b   uns(3) dim(1) based(pB);
  dcl-s ini int(20) dim(ME_OC) based(pIni);
  dcl-s fin int(20) dim(ME_OC) based(pFin);
  dcl-s p   pointer;
  dcl-s i   int(20) inz(0);
  dcl-s j   int(20);
  dcl-s n   int(10) inz(0);
  dcl-s k   int(10);
  dow n < ME_OC and i + 4 < tam;
    p = buscaLetra(pB + i : 47 : tam - 4 - i);
    if p = *null;
      leave;
    endif;
    i = p - pB + 1;
    if b(i + 1) <> 79 or b(i + 2) <> 67;
      iter;
    endif;
    i += 2;
    dow i < tam and esBlanco(b(%min(i + 1 : tam)));
      i += 1;
    enddo;
    if i >= tam or b(%min(i + 1 : tam)) <> 47;
      iter;
    endif;
    j = i;
    i += 1;
    dow i < tam and not esBlanco(b(%min(i + 1 : tam))) and not esDelim(b(%min(i + 1 : tam)));
      i += 1;
    enddo;
    for k = 1 to n;
      if fin(k) - ini(k) = i - j;
        if compara(pB + ini(k) : pB + j : i - j) = 0;
          leave;
        endif;
      endif;
    endfor;
    if k > n;
      n += 1;
      ini(n) = j;
      fin(n) = i;
    endif;
  enddo;
  return n;
end-proc;

dcl-proc meCapasDe;
  dcl-pi *n;
    recursos int(20) value;
    pBuf     pointer value;              // el contenido, o *null si aun no esta entero
    tam      int(20) value;
  end-pi;
  dcl-s uIni int(20) dim(ME_OC);
  dcl-s uFin int(20) dim(ME_OC);
  dcl-s nU   int(10) inz(0);
  dcl-s j    int(10);
  dcl-s q   int(20);
  dcl-s v   int(20);
  dcl-s ini int(20);
  dcl-s n   int(10);
  dcl-s k   int(10) inz(0);
  if (recursos = meOcRe and (meOcDe = *null or meOcDe = pBuf)) or meTu or meHay > 0;      // con hilos mirando ya, es la suya
    return;
  endif;
  meOcRe = recursos;
  meOcDe = %si(tam > ME_ADEL : *null : pBuf);
  meOcN = 0;
  q = dato(recursos : '/Properties');
  if q < 0;
    return;
  endif;
  if pieza(pPdf : nPdf : q) <> T_ABRED;
    return;
  endif;
  if meOcDe <> *null;
    nU = meOcUsa(pBuf : tam : %addr(uIni) : %addr(uFin));
    if nU = 0;
      return;
    endif;
  endif;
  dow meOcN < ME_OC and pieza(pPdf : nPdf : q) = T_NOMBRE;
    ini = tkIni;
    n = %int(tkFin - tkIni);
    v = valor(q);
    if meOcDe <> *null;
      for j = 1 to nU;
        if uFin(j) - uIni(j) = n;
          if compara(pBuf + uIni(j) : pPdf + ini : n) = 0;
            leave;
          endif;
        endif;
      endfor;
      if j > nU;
        v = -1;
      endif;
    endif;
    if k + n <= 8192 and v >= 0;
      if seVe(v);
        copia(%addr(meOcNom) + k : pPdf + ini : n);
        k += n;
        meOcN += 1;
        meOcFin(meOcN) = k;
      endif;
    endif;
    if not saltaValor(q);
      return;
    endif;
  enddo;
end-proc;

dcl-proc meCapaVista;                    // es [ini, fin) del contenido el nombre de una de esas?
  dcl-pi *n ind;
    pB  pointer value;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s i int(10);
  dcl-s k int(10) inz(0);
  for i = 1 to meOcN;
    if meOcFin(i) - k = fin - ini;
      if compara(%addr(meOcNom) + k : pB + ini : fin - ini) = 0;
        return *on;
      endif;
    endif;
    k = meOcFin(i);
  endfor;
  return *off;
end-proc;

dcl-proc meMarca;            // los operadores del contenido marcado, que no pintan nada
  dcl-pi *n ind;
    cl int(20) value;
  end-pi;
  return cl = c_BmayMmayCmay or cl = c_BmayDmayCmay or cl = c_EmayMmayCmay or cl = c_MmayPmay or cl = c_DmayPmay;
end-proc;

// Operador que empieza en i, empaquetado; deja i detras
dcl-proc mePalabra;
  dcl-pi *n int(20);
    i int(20);
  end-pi;
  dcl-s b  uns(3) dim(1) based(meBuf);
  dcl-s q  int(20);
  dcl-s cl int(20) inz(0);
  q = i;
  dow q < meTam and %bitand(meCl(b(%min(q : meTam - 1) + 1) + 1) : 5) = 0;
    if q - i > 6;
      cl = 0;
      dow q < meTam and %bitand(meCl(b(%min(q : meTam - 1) + 1) + 1) : 5) = 0;
        q += 1;
      enddo;
      leave;
    endif;
    cl = cl * 256 + b(q + 1);
    q += 1;
  enddo;
  i = q;
  return cl;
end-proc;

// Desde p, primer sitio entre dos operadores donde se puede cortar: justo antes de un «m», «re», «BT» o «q» con sus
// operandos. -1 si no hay en 64 KB. Se corta a ciegas (p podria caer en una cadena): luego lo confirma el
// trozo anterior, que tiene que llegar exactamente ahi.
dcl-proc meCorta;
  dcl-pi *n int(20);
    p    int(20) value;
    tipo int(20);
  end-pi;
  dcl-s b    uns(3) dim(1) based(meBuf);
  dcl-s i    int(20);
  dcl-s tope int(20);
  dcl-s ini  int(20) inz(-1);
  dcl-s c    int(10);
  dcl-s cl   int(20);
  dcl-s vez  int(10) inz(0);
  dcl-s enCam ind inz(*off);
  dcl-s medias int(20) inz(-1);
  tope = %min(p + 65536 : meTam);
  i = p;
  dow i < tope and b(i + 1) <> 10;
    i += 1;
  enddo;
  dow i < tope;
    c = meCl(b(i + 1) + 1);
    if c = 1;
      i += 1;
      iter;
    endif;
    if ini < 0;
      ini = i;
    endif;
    if c = 2;
      dow i < tope and meCl(b(%min(i : meTam - 1) + 1) + 1) = 2;
        i += 1;
      enddo;
    elseif c = 4;
      c = b(i + 1);
      if c = 40 or c = 60;
        i = meCadena(i);
        if i < 0;
          return -1;
        endif;
      else;
        i += 1;
        if c = 47;
          mePalabra(i);
        endif;
      endif;
    else;
      cl = mePalabra(i);
      vez += 1;
      if vez > 1 and (cl = c_BmayTmay or cl = c_q or ((cl = c_m or cl = c_re) and not enCam));
        tipo = cl;
        return ini;
      elseif vez > 1 and (cl = c_m or cl = c_re) and medias < 0;
        medias = ini;                    // en mitad de un camino: solo si no hay nada mejor
        tipo = cl;
      endif;
      enCam = cl = c_m or cl = c_l or cl = c_re or cl = c_h or cl = c_c or cl = c_v or cl = c_y;
      ini = -1;
    endif;
  enddo;
  return medias;
end-proc;

// ------------------------------------------------------------------ primera vuelta

dcl-c ME_HUECOS 15;          // clases de estado de las que solo cuenta la ultima

dcl-proc meApunta;           // anade [a, z) a los cambios de estado del trozo k
  dcl-pi *n ind;
    k int(10) value;
    a int(20) value;
    z int(20) value;
  end-pi;
  dcl-s p pointer;
  dcl-s l int(20) dim(1) based(p);
  p = meLis(k);
  if meNLis(k) = 0 or meNLis(k) >= 1024 and %bitand(meNLis(k) : meNLis(k) - 1) = 0;    // al doble: de mil en mil, copiarla era lo caro
    if meNLis(k) >= 1048576;
      return *off;
    endif;
    p = amplia(p : %max(meNLis(k) * 2 : 1024) * 16);
    if p = *null;
      return *off;
    endif;
    meLis(k) = p;
  endif;
  l(2 * meNLis(k) + 1) = a;
  l(2 * meNLis(k) + 2) = z;
  meNLis(k) = meNLis(k) + 1;
  return *on;
end-proc;

dcl-proc meFuente;           // apunta el nombre de una fuente. *off si hay demasiadas
  dcl-pi *n ind;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s i    int(10);
  dcl-s bien ind inz(*off);
  cierreEcha(%addr(meCierre));
  for i = 1 to meNFu;
    if meIgual(ini : fin : meFuIni(i) : meFuFin(i));
      bien = *on;
      if ini < meFuIni(i);               // los trozos se miran a la vez: vale el sitio mas bajo
        meFuIni(i) = ini;
        meFuFin(i) = fin;
      endif;
      leave;
    endif;
  endfor;
  if not bien and meNFu < ME_FU;
    meNFu += 1;
    meFuIni(meNFu) = ini;
    meFuFin(meNFu) = fin;
    bien = *on;
  endif;
  cierreQuita(%addr(meCierre));
  return bien;
end-proc;

dcl-proc meIgual;
  dcl-pi *n ind;
    a  int(20) value;
    z  int(20) value;
    a2 int(20) value;
    z2 int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(meBuf);
  if z - a <> z2 - a2;
    return *off;
  endif;
  dow a < z;
    if b(a + 1) <> b(a2 + 1);
      return *off;
    endif;
    a += 1;
    a2 += 1;
  enddo;
  return *on;
end-proc;

dcl-proc meMira;             // recorre el trozo k y lo acorta si hay algo que no se sabe hacer
  dcl-pi *n;
    k int(10) value;
  end-pi;
  if not meMiraUna(k) and meQue(k) = 1;
    meMiraUna(k);            // otra vez, hasta el ultimo sitio seguro
    meQue(k) = 1;
  endif;
end-proc;

// De ocho letras, un 128 en las que no son blancos corrientes ni de un numero
dcl-c ME_ALTOS 9259542123273814144;      // un 128 en cada byte
dcl-proc meRaras;
  dcl-pi *n uns(20);
    w uns(20) value;
  end-pi;
  dcl-s u uns(20) inz(ME_UNOS);
  dcl-s h uns(20) inz(ME_ALTOS);
  dcl-s s uns(20);
  dcl-s r uns(20);
  s = %bitand(w : %bitnot(h));
  // de 58 en adelante, o de 33 a 42...
  r = %bitor(s + u * 70 : %bitand(s + u * 95 : %bitnot(s + u * 85)));
  // ...o coma o barra
  r = %bitor(r : %bitor(%bitnot(%bitxor(s : u * 44) + u * 127) : %bitnot(%bitxor(s : u * 47) + u * 127)));
  return %bitand(%bitor(r : w) : h);
end-proc;

// Donde empieza el operador que viene detras de i, con sus operandos: salta blancos y comentarios
dcl-proc meSaltaBlancos;
  dcl-pi *n int(20);
    i int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(meBuf);
  dow i < meTam;
    if b(i + 1) = 37;
      dow i < meTam and b(i + 1) <> 10 and b(i + 1) <> 13;
        i += 1;
      enddo;
    elseif meCl(b(i + 1) + 1) = 1;
      i += 1;
      if i < meTam;
        if b(i + 1) = b(i);
          i = saltaIguales(meBuf : i : meTam);
        endif;
      endif;
    else;
      leave;
    endif;
  enddo;
  return i;
end-proc;

dcl-proc meConLista;         // hay numeros entre corchetes en [i, z)?
  dcl-pi *n ind;
    i int(20) value;
    z int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(meBuf);
  dcl-s dentro ind inz(*off);
  dow i < z;
    if b(i + 1) = 91 or b(i + 1) = 93;
      dentro = b(i + 1) = 91;
    elseif dentro and meCl(b(i + 1) + 1) = 2;
      return *on;
    endif;
    i += 1;
  enddo;
  return *off;
end-proc;

// Lo mismo, si lo normal: una cadena corta sin parentesis ni barras dentro. Se buscan de ocho en ocho letras
dcl-proc meCadenaCorta inline;
  dcl-pi *n int(20);
    i int(20) value;
  end-pi;
  dcl-s u uns(20) inz(ME_UNOS);
  dcl-s h uns(20) inz(ME_ALTOS);
  dcl-s b uns(3) dim(1) based(meBuf);
  dcl-s w uns(20);
  dcl-s m uns(20);
  dcl-s q int(20);
  q = i + 1;
  if b(i + 1) = 40 and i + 40 < meTam;
    dow q < i + 32;
      w = fzLee8(meBuf + q);
      m = %bitand(w : %bitnot(h));         // un 128 donde no hay ni 40, 41 ni 92
      m = %bitand(%bitand(%bitxor(m : u * 40) + u * 126 : %bitxor(m : u * 92) + u * 127) : h);
      if m <> h;
        q += %shr(%ceros(%bitxor(m : h)) : 3);
        if b(q + 1) = 41;
          return q + 1;
        endif;
        leave;
      endif;
      q += 8;
    enddo;
  endif;
  return meCadena(i);
end-proc;

// De 64 letras, un bit en las raras (como meRaras) y otro en las que son un lado de un camino: l, c, v, y o h, sola entre
// blancos corrientes. Mira tambien la letra de antes y la de despues
dcl-proc meMapa inline;
  dcl-pi *n;
    pB pointer value;
    r  uns(20);
    l  uns(20);
  end-pi;
  dcl-s b  uns(3) dim(66) based(pB);
  dcl-s x  uns(3) dim(64);
  dcl-s y  uns(3) dim(64);
  dcl-s i  int(20);
  dcl-s c  uns(3);
  dcl-s d  uns(3);
  for i = 1 to 64 junto;
    c = b(i + 1);
    d = c - 43;
    x(i) = %bitand(%bitand(%si(c > 32 : 1 : 0) : %si(d > 14 : 1 : 0) + %si(c = 44 : 1 : 0) + %si(c = 47 : 1 : 0)) : 1);
    d = %bitor(%si(c = 108 : 1 : 0) : %bitor(%si(c = 99 : 1 : 0) : %bitor(%si(c = 104 : 1 : 0)
        : %bitor(%si(c = 118 : 1 : 0) : %si(c = 121 : 1 : 0)))));
    d = %bitand(d : %bitor(%si(b(i) = 32 : 1 : 0) : %si(b(i) = 10 : 1 : 0)));
    y(i) = %bitand(d : %bitor(%si(b(i + 2) = 32 : 1 : 0) : %si(b(i + 2) = 10 : 1 : 0)));
  endfor;
  r = meBits(%addr(x));
  l = meBits(%addr(y));
end-proc;

dcl-c ME_JUNTA 72624976668147840;        // ocho bytes de 0 o 1 por esto: sus bits, juntos en el byte de arriba
dcl-proc meBits inline;                  // los bits de 64 bytes de 0 o 1
  dcl-pi *n uns(20);
    pW pointer value;
  end-pi;
  dcl-s w uns(20) dim(8) based(pW);
  dcl-s u uns(20) inz(0);
  dcl-s i int(20);
  for i = 0 to 7;
    u = %bitor(u : %shl(%shr(w(i + 1) * ME_JUNTA : 56) : 8 * i));
  endfor;
  return u;
end-proc;

// Los numeros no se miran: se salta de operador en operador (o nombre, cadena...), de 64 en 64 letras. Los lados de un
// camino, todos los seguidos de una vez
dcl-proc meMiraUna;          // *off si se para a medias de algo
  dcl-pi *n ind;
    k int(10) value;
  end-pi;
  dcl-s b      uns(3) dim(1) based(meBuf);
  dcl-s i      int(20);
  dcl-s fin    int(20);
  dcl-s c      int(10);
  dcl-s cl     int(20);
  dcl-s antes  int(20);              // detras del ultimo operador
  dcl-s op     int(20) inz(-1);      // donde empieza el operador, con sus operandos
  dcl-s seguro int(20);              // hasta aqui, ni camino abierto ni texto a medias
  dcl-s cam    int(20) inz(-1);      // comienzo del camino
  dcl-s texto1 ind inz(*off);
  dcl-s lista  ind inz(*off);
  dcl-s nomIni int(20) inz(0);
  dcl-s nomFin int(20) inz(0);
  dcl-s fuIni  int(20) inz(0);
  dcl-s fuFin  int(20) inz(0);
  dcl-s csIni  int(20) inz(0);       // ultimo espacio de color que valia
  dcl-s csFin  int(20) inz(0);
  dcl-s hA     int(20) dim(16);      // ultimo cambio de cada clase
  dcl-s hZ     int(20) dim(16);
  dcl-s h      int(10);
  dcl-s j      int(10);
  dcl-s sucio  ind inz(*off);        // cambios de estado despues de «seguro»
  dcl-s para   ind inz(*off);
  dcl-s w      uns(20);
  dcl-s q      uns(20);
  dcl-s mapa   int(20) inz(-64);     // donde empiezan las 64 letras de raras y lados
  dcl-s raras  uns(20) inz(0);
  dcl-s lados  uns(20) inz(0);
  dcl-s maB    int(10) inz(0);
  dcl-s maN    int(10) inz(0);
  i = meIni(k);
  meMarB(k) = 0;
  meMarN(k) = 0;
  fin = meFin(k);
  seguro = i;
  antes = i;
  mePrim(k) = 0;
  meAbre(k) = -1;
  meNLis(k) = 0;
  meNLar(k) = 0;
  dow *on;
    if i >= mapa + 64 and i > 0 and i + 65 <= meTam;
      mapa = i;
      meMapa(meBuf + i - 1 : raras : lados);
    endif;
    if i < mapa + 64;
      w = %shl(%shr(raras : i - mapa) : i - mapa);
      if cam >= 0 and nomFin = 0 and mapa + 64 <= fin;
        q = %bitand(w : %bitnot(lados));
        w = %bitand(w : lados);
        if q <> 0;
          w = %bitand(w : %bitand(q : -q) - 1);
        endif;
        if w <> 0;
          antes = mapa + 64 - %delante(w);
        endif;
        w = q;
      endif;
      if w = 0;
        i = mapa + 64;
        iter;
      endif;
      i = mapa + %ceros(w);
    elseif i + 8 <= meTam;
      copia(%addr(w) : meBuf + i : 8);
      w = meRaras(w);
      if w = 0;
        i += 8;
        iter;
      endif;
      i += %shr(%ceros(w) : 3);
    else;
      dow i < meTam and (meCl(b(%min(i : meTam - 1) + 1) + 1) = 1 or meCl(b(%min(i : meTam - 1) + 1) + 1) = 2);
        i += 1;
      enddo;
    endif;
    if i >= fin;
      op = meSaltaBlancos(antes);
      if op >= fin;
        i = op;
        op = -1;
        leave;
      endif;
      if i >= meTam;                     // operandos sin operador
        i = meTam;
        leave;
      endif;
    endif;
    if cam >= 0 and nomFin = 0 and i > antes and i + 1 < meTam;
      c = b(i + 1);                      // casi todo son lados: una letra sola, entre blancos corrientes
      if (c = 108 or c = 99 or c = 104 or c = 118 or c = 121) and (b(i) = 32 or b(i) = 10)
         and (b(i + 2) = 32 or b(i + 2) = 10);
        antes = i + 1;
        op = -1;
        i += 2;
        iter;
      endif;
    endif;
    c = meCl(b(i + 1) + 1);
    if c = 1;                            // un blanco de los raros
      i += 1;
      iter;
    elseif c = 4;
      c = b(i + 1);
      if c = 47;
        nomIni = i;
        i += 1;
        dow i < meTam and %bitand(meCl(b(%min(i : meTam - 1) + 1) + 1) : 5) = 0;
          i += 1;
        enddo;
        nomFin = i;
      elseif c = 40 or (c = 60 and i + 1 < meTam and b(i + 2) <> 60);
        i = meCadenaCorta(i);
        if i < 0;
          para = *on;
          leave;
        endif;
      elseif c = 60;                     // un diccionario solo puede ser de una marca
        i = meDicc(i);
        if i < 0;
          para = *on;
          leave;
        endif;
        q = meSaltaBlancos(i);
        mapa = q;
        cl = mePalabra(mapa);            // solo se mira cual es; y las letras de raras, otra vez desde i
        mapa = -64;
        if cl <> c_BmayDmayCmay and cl <> c_DmayPmay;
          para = *on;
          leave;
        endif;
      elseif c = 91 and not lista;
        lista = *on;
        i += 1;
      elseif c = 93 and lista;
        lista = *off;
        i += 1;
      elseif c = 37;
        dow i < meTam and b(i + 1) <> 10 and b(i + 1) <> 13;
          i += 1;
        enddo;
      else;
        para = *on;
        leave;
      endif;
      iter;
    endif;
    if i > antes;
      if meCl(b(i) + 1) = 2;             // pegado a un numero
        para = *on;
        leave;
      endif;
    endif;
    j = 0;
    if i + 1 < meTam;
      j = %bitand(meCl(b(i + 2) + 1) : 5);
    endif;
    if j <> 0;
      cl = b(i + 1);                     // lo normal: una letra
      i += 1;
    else;
      if i + 2 < meTam;
        j = %bitand(meCl(b(i + 3) + 1) : 5);
      endif;
      if j <> 0;                         // o dos
        cl = b(i + 1) * 256 + b(i + 2);
        i += 2;
      else;
        cl = mePalabra(i);
      endif;
    endif;
    h = 0;
    if texto1 and (cl = c_Tmayj or cl = c_TmayJmay or cl = c_Tmayd or cl = c_Tmaym);
      antes = i;
      nomIni = 0;
      nomFin = 0;
      iter;
    endif;
    if cl = c_l or cl = c_c or cl = c_v or cl = c_y or cl = c_h;
      para = cam < 0;
    elseif cl = c_m or cl = c_re;
      para = texto1;
      if cam < 0;
        cam = meSaltaBlancos(antes);
      endif;
    elseif cl = c_f or cl = c_Smay or cl = c_Fmay or cl = c_fast or cl = c_s or cl = c_Bmay or cl = c_Bmayast
           or cl = c_b or cl = c_bast or cl = c_n;
      para = texto1 or cam < 0;
      if mePrim(k) = 0;
        mePrim(k) = cl;
      endif;
      if i - cam > ME_LARGO and not para;
        if meNLar(k) >= ME_NLAR;
          para = *on;
        else;
          meLar((k - 1) * 128 + 2 * meNLar(k) + 1) = cam;
          meLar((k - 1) * 128 + 2 * meNLar(k) + 2) = cl;
          meNLar(k) = meNLar(k) + 1;
        endif;
      endif;
      if not para;
        cam = -1;
      endif;
    elseif cam >= 0;
      para = *on;
    elseif cl = c_Tmayj or cl = c_TmayJmay or cl = c_Tmayd or cl = c_Tmaym or cl = c_Tmayast or cl = c_comilla;
      para = not texto1;
    elseif cl = c_BmayTmay;
      para = texto1;
      texto1 = *on;
    elseif cl = c_EmayTmay;
      para = not texto1;
      texto1 = *off;
    elseif cl = c_rg or cl = c_g;
      h = 1;
    elseif cl = c_cs or cl = c_CmaySmay;
      h = %si(cl = c_cs : 1 : 3);
      if csFin = 0 or not meIgual(nomIni : nomFin : csIni : csFin);
        c = %int(espacioNombre(meBuf : nomIni : nomFin));
        para = c <> E_RGB and c <> E_GRIS;
        csIni = nomIni;
        csFin = nomFin;
      endif;
    elseif cl = c_sc or cl = c_scn;
      h = 2;
      para = nomFin > 0;
    elseif cl = c_RmayGmay or cl = c_Gmay;
      h = 3;
    elseif cl = c_SmayCmay or cl = c_SmayCmayNmay;
      h = 4;
      para = nomFin > 0;
    elseif cl = c_Tmayf;
      h = 5;
      if nomFin = 0;
        para = *on;
      elseif not meIgual(nomIni : nomFin : fuIni : fuFin);
        fuIni = nomIni;
        fuFin = nomFin;
        para = not meFuente(nomIni : nomFin);
      endif;
    elseif cl = c_w;
      h = 6;
    elseif cl = c_Jmay;
      h = 7;
    elseif cl = c_j;
      h = 8;
    elseif cl = c_Mmay;
      h = 9;
    elseif cl = c_d;
      h = 10;
      para = meConLista(antes : i);
    elseif cl = c_Tmayc;
      h = 11;
    elseif cl = c_Tmayw;
      h = 12;
    elseif cl = c_Tmayz;
      h = 13;
    elseif cl = c_TmayLmay or cl = c_TmayDmay;
      h = 14;
      para = cl = c_TmayDmay and not texto1;
    elseif cl = c_Tmays;
      h = 15;
    elseif cl = c_q or cl = c_Qmay or cl = c_cm;
      para = texto1;
      if not para;
        for j = 1 to ME_HUECOS;
          if hZ(j) > 0;
            para = para or not meApunta(k : meSaltaBlancos(hA(j)) : hZ(j));
            hZ(j) = 0;
          endif;
        endfor;
        para = para or not meApunta(k : meSaltaBlancos(antes) : i);
      endif;
    elseif cl = c_BmayMmayCmay or cl = c_BmayDmayCmay;
      if cl = c_BmayDmayCmay;            // una capa opcional puede no verse
        q = meSaltaBlancos(antes);
        para = nomFin = 0;
        if not para;
          para = esTexto(meBuf : q : q + 3 : '/OC') and not meCapaVista(meBuf : nomIni : nomFin);
        endif;
      endif;
      maN += 1;
    elseif cl = c_EmayMmayCmay;
      maN -= 1;
      maB = %min(maB : maN);
    elseif cl <> c_ri and cl <> c_i and cl <> c_MmayPmay and cl <> c_DmayPmay;
      para = *on;
    endif;
    if para;
      leave;
    endif;
    if h > 0;
      hA(h) = antes;
      hZ(h) = i;
      sucio = *on;
      if h = 1 or h = 3;                 // un espacio nuevo borra el color de antes
        hZ(h + 1) = 0;
      endif;
    endif;
    op = -1;
    antes = i;
    nomIni = 0;
    nomFin = 0;
    if cam < 0 and not texto1;
      seguro = i;
      sucio = *off;
      meMarB(k) = maB;
      meMarN(k) = maN;
    endif;
  enddo;
  for j = 1 to ME_HUECOS;
    if hZ(j) > 0 and not meApunta(k : meSaltaBlancos(hA(j)) : %max(hZ(j) : 1));
      meQue(k) = 3;
      return *on;
    endif;
  endfor;
  if para or texto1 or i >= meTam and (op >= 0 or cam >= 0);
    meFin(k) = seguro;
    meQue(k) = 1;
    if seguro = meIni(k);
      meQue(k) = 2;
    endif;
    return not sucio and not texto1 and cam < 0;
  endif;
  meAbre(k) = cam;
  meQue(k) = 0;
  if i <> fin and fin < meTam;
    meQue(k) = 3;
  endif;
  return *on;
end-proc;

dcl-proc meMirones;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s c int(20) dim(8) based(meCont);
  dcl-s k int(20);
  dow *on;
    k = meCoge(1);
    if k > meN;
      leave;
    endif;
    meMira(%int(k));
    if meQue(%int(k)) <> 0;              // lo que hay detras ya no hace falta mirarlo
      cierreEcha(%addr(meCierre));
      c(1) = %max(c(1) : meN + 1);
      cierreQuita(%addr(meCierre));
    endif;
  enddo;
  return *null;
end-proc;

// ------------------------------------------------------------------ zona de trabajo de un hilo
// Direcciones, enteros y numeros, uno detras de otro
dcl-c P_CAPA   1;            // capa del trozo
dcl-c P_ACUM   2;            // cobertura en incrementos, de toda la pagina
dcl-c P_X      3;            // camino, en unidades de usuario
dcl-c P_Y      4;
dcl-c P_M      5;            // 1 empieza subcamino, 2 sigue, 3 cierra
dcl-c P_TX     6;            // un subcamino, en pixeles
dcl-c P_TY     7;
dcl-c P_VENT   8;            // ventana pequena, float(4)
dcl-c P_ARI    9;            // aristas para el muestreo
dcl-c P_GLI    10;           // glifos: ME_FU x 256 direcciones
dcl-c P_EST    11;           // estado activo
dcl-c P_EST0   12;           // y el del primer nivel
dcl-c P_ORD    13;           // orden de las piezas del camino que se acumula

dcl-c I_N      1;            // puntos del camino
dcl-c I_CAP    2;
dcl-c I_NIV    3;            // nivel de estado
dcl-c I_X0     4;            // zona tocada de P_ACUM
dcl-c I_Y0     5;
dcl-c I_X1     6;
dcl-c I_Y1     7;
dcl-c I_GEN    8;            // numero de la matriz de texto activa
dcl-c I_FU     9;            // fuente con la que se midio
dcl-c I_CY0    10;           // filas pintadas de la capa
dcl-c I_CY1    11;
dcl-c I_VEZ    12;           // veces que se ha pintado,
dcl-c I_ULT    13;           // con cual acabo el ultimo poligono grande (ver meRepite)
dcl-c I_OTRA   14;           // y si el que se va a pintar es el mismo: lo que tapa del todo ya esta

dcl-c F_TM     0;            // 1-6 y 7-12: matrices de texto
dcl-c F_TLM    6;
dcl-c F_LIN    12;           // 13-16: parte lineal de em a pixeles de los glifos guardados

dcl-c ME_LADO  64;           // lado de la ventana pequena
dcl-c ME_ANCHOV 66;
dcl-c ME_MAXARI 4096;        // aristas de un camino por muestreo
dcl-c ME_ULT   1024;         // el ultimo poligono grande de tres o cuatro lados: 8 coordenadas, y color y recorte
dcl-c ME_CTX   1232;

dcl-proc meNuevoCtx;
  dcl-pi *n pointer;
  end-pi;
  dcl-s pC pointer;
  dcl-s pI pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s n  int(20) dim(32) based(pI);
  dcl-s i  int(10);
  dcl-s bien ind inz(*on);
  pC = reservaCeros(ME_CTX : 1);
  if pC = *null;
    return *null;
  endif;
  pI = pC + 128;
  n(I_CAP) = 4096;
  p(P_X) = reserva(n(I_CAP) * 8);
  p(P_Y) = reserva(n(I_CAP) * 8);
  p(P_M) = reserva(n(I_CAP));
  p(P_TX) = reserva(n(I_CAP) * 8);
  p(P_TY) = reserva(n(I_CAP) * 8);
  p(P_VENT) = reservaCeros(ME_ANCHOV * ME_ANCHOV : 4);
  p(P_ARI) = reserva((ME_MAXARI + 1) * 56);
  p(P_GLI) = reservaCeros(ME_FU * 256 : 8);
  for i = P_X to P_GLI;
    bien = bien and p(i) <> *null;
  endfor;
  if not bien;
    meQuitaCtx(pC);
    return *null;
  endif;
  return pC;
end-proc;

dcl-proc meQuitaCtx;
  dcl-pi *n;
    pC pointer value;
  end-pi;
  dcl-s pT pointer;
  dcl-s p pointer dim(16) based(pC);
  dcl-s t pointer dim(8192) based(pT);
  dcl-s i int(10);
  pT = p(P_GLI);
  if pT <> *null;
    for i = 1 to ME_FU * 256;
      libera(t(i));
    endfor;
  endif;
  libera(p(P_ACUM));
  for i = P_X to P_GLI;
    libera(p(i));
  endfor;
  libera(p(P_EST0));
  libera(pC);
end-proc;

// ------------------------------------------------------------------ cobertura por areas
// Suma a una ventana lo que cambia la cobertura de cada celda al cruzar la arista: la suma de
// una fila hasta un pixel es el area cubierta de ese pixel. Las coordenadas ya caen dentro.
dcl-proc meArista;
  dcl-pi *n;
    pV    pointer value;
    salto int(20) value;
    x0    float(8) value;
    y0    float(8) value;
    x1    float(8) value;
    y1    float(8) value;
    s     float(8) value;
  end-pi;
  dcl-s v  float(4) dim(1) based(pV);
  dcl-s t  float(8);
  dcl-s dx float(8);
  dcl-s x  float(8);
  dcl-s xn float(8);
  dcl-s a  float(8);
  dcl-s b  float(8);
  dcl-s d  float(8);
  dcl-s m  float(8);
  dcl-s iy int(20);
  dcl-s i  int(20);
  dcl-s z  int(20);
  dcl-s o  int(20);
  if y0 = y1;
    return;
  endif;
  iy = %int(y0);
  i = %int(x0);
  if iy = %int(y1) and i = %int(x1);     // lo normal: no sale de un pixel
    d = (y1 - y0) * s;
    m = d * ((x0 + x1) * 0.5 - i);
    o = iy * salto + i + 1;
    v(o) = v(o) + (d - m);
    v(o + 1) = v(o + 1) + m;
    return;
  endif;
  if y0 > y1;
    t = y0;
    y0 = y1;
    y1 = t;
    t = x0;
    x0 = x1;
    x1 = t;
    s = -s;
  endif;
  dx = (x1 - x0) / (y1 - y0);
  x = x0;
  iy = %int(y0);
  dow iy < y1;
    if iy + 1 < y1;
      xn = x0 + (iy + 1 - y0) * dx;
      xn = %si(x0 < x1 : %min(xn : x1) : %max(xn : x1));
      d = (iy + 1 - %max(y0 : iy)) * s;
    else;
      xn = x1;
      d = (y1 - %max(y0 : iy)) * s;
    endif;
    a = %min(x : xn);
    b = %max(x : xn);
    i = %int(a);
    z = %int(b);
    o = iy * salto + 1;
    if i = z;
      m = d * ((a + b) * 0.5 - i);
      v(o + i) = v(o + i) + (d - m);
      v(o + i + 1) = v(o + i + 1) + m;
    else;
      d = d / (b - a);
      dow i <= z;
        t = %min(b : i + 1) - a;
        m = d * t * ((a + a + t) * 0.5 - i);
        v(o + i) = v(o + i) + (d * t - m);
        v(o + i + 1) = v(o + i + 1) + m;
        i += 1;
        a = i;
      enddo;
    endif;
    x = xn;
    iy += 1;
  enddo;
end-proc;

// Lo mismo, recortando a [0, w] x [0, h]: lo que se sale por los lados cuenta en el borde
dcl-proc meAristaRec;
  dcl-pi *n;
    pV    pointer value;
    salto int(20) value;
    w     float(8) value;
    h     float(8) value;
    x0    float(8) value;
    y0    float(8) value;
    x1    float(8) value;
    y1    float(8) value;
    s     float(8) value;
  end-pi;
  dcl-s c  float(8) dim(4);
  dcl-s t  float(8);
  dcl-s xa float(8);
  dcl-s xb float(8);
  dcl-s ya float(8);
  dcl-s yb float(8);
  dcl-s i  int(10);
  if %min(x0 : x1) >= 0 and %max(x0 : x1) <= w and %min(y0 : y1) >= 0 and %max(y0 : y1) <= h;
    meArista(pV : salto : x0 : y0 : x1 : y1 : s);
    return;
  endif;
  if y0 = y1;
    return;
  endif;
  // parametros de los cortes, en orden
  c(1) = entre((0 - y0) / (y1 - y0) : 0 : 1);
  c(4) = entre((h - y0) / (y1 - y0) : 0 : 1);
  if c(1) > c(4);
    t = c(1);
    c(1) = c(4);
    c(4) = t;
  endif;
  c(2) = c(1);
  c(3) = c(4);
  if x0 <> x1;
    c(2) = entre((0 - x0) / (x1 - x0) : c(1) : c(4));
    c(3) = entre((w - x0) / (x1 - x0) : c(1) : c(4));
    if c(2) > c(3);
      t = c(2);
      c(2) = c(3);
      c(3) = t;
    endif;
  endif;
  for i = 1 to 3;
    if c(i + 1) > c(i);
      xa = entre(x0 + (x1 - x0) * c(i) : 0 : w);
      xb = entre(x0 + (x1 - x0) * c(i + 1) : 0 : w);
      ya = entre(y0 + (y1 - y0) * c(i) : 0 : h);
      yb = entre(y0 + (y1 - y0) * c(i + 1) : 0 : h);
      meArista(pV : salto : xa : ya : xb : yb : s);
    endif;
  endfor;
end-proc;

dcl-proc ceros32 inline;                 // son cero esos 32 bytes?
  dcl-pi *n ind;
    p pointer value;
  end-pi;
  return %bitor(%bitor(fzLee8(p) : fzLee8(p + 8)) : %bitor(fzLee8(p + 16) : fzLee8(p + 24))) = 0;
end-proc;

// Compone n pixeles seguidos de la capa con el mismo color y la misma cobertura
dcl-proc meRacha;
  dcl-pi *n;
    pD pointer value;
    n  int(20) value;
    r1 float(4) value;
    g1 float(4) value;
    b1 float(4) value;
    f  float(4) value;
  end-pi;
  dcl-s d  float(4) dim(1) based(pD);
  dcl-s i  int(20);
  dcl-s q  float(4);
  q = 1 - f;
  r1 = r1 * f;
  g1 = g1 * f;
  b1 = b1 * f;
  if q = 0;                              // lo tapa
    for i = 0 to n - 1;
      d(4 * i + 1) = r1;
      d(4 * i + 2) = g1;
      d(4 * i + 3) = b1;
      d(4 * i + 4) = f;
    endfor;
    return;
  endif;
  for i = 0 to n - 1;
    d(4 * i + 1) = d(4 * i + 1) * q + r1;
    d(4 * i + 2) = d(4 * i + 2) * q + g1;
    d(4 * i + 3) = d(4 * i + 3) * q + b1;
    d(4 * i + 4) = d(4 * i + 4) * q + f;
  endfor;
end-proc;

// Pinta en la capa del trozo una ventana de cobertura, y la deja a cero. incr: son incrementos.
dcl-proc meCompon;
  dcl-pi *n;
    pC    pointer value;
    pV    pointer value;
    salto int(20) value;
    x0    int(20) value;     // esquina de la ventana en la pagina
    y0    int(20) value;
    w     int(20) value;
    h     int(20) value;
    base  int(10) value;     // G_RELL o G_TRAZ
    incr  ind value;
  end-pi;
  dcl-s pE pointer;
  dcl-s pV2 pointer;
  dcl-s pD pointer;
  dcl-s pI pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s z  int(20) dim(32) based(pI);
  dcl-s e  float(8) dim(NE) based(pE);
  dcl-s v  float(4) dim(1) based(pV2);
  dcl-s d  float(4) dim(1) based(pD);
  dcl-s su float(4) dim(1) based(meSua);
  dcl-s y  int(20);
  dcl-s x  int(20);
  dcl-s cx0 int(20);
  dcl-s cx1 int(20);
  dcl-s s  float(4);
  dcl-s f  float(4);
  dcl-s r1 float(4);
  dcl-s g1 float(4);
  dcl-s b1 float(4);
  dcl-s al float(4);
  dcl-s i  int(20);
  dcl-s k  int(20);
  dcl-s otra   ind;
  dcl-s largas ind;                      // hay trechos que merezca la pena buscar
  pI = pC + 128;
  z(I_VEZ) = z(I_VEZ) + 1;
  z(I_CY0) = %min(z(I_CY0) : y0);
  z(I_CY1) = %max(z(I_CY1) : y0 + h);
  pE = p(P_EST);
  r1 = e(base + 1);
  g1 = e(base + 2);
  b1 = e(base + 3);
  al = e(base + C_ALFA);
  if meModo = 1;
    r1 = 1 - r1;
    g1 = 1 - g1;
    b1 = 1 - b1;
  endif;
  cx0 = %int(e(G_REC + 1));
  cx1 = %int(e(G_REC + 3));
  otra = z(I_OTRA) <> 0 and al = 1;
  largas = incr and meSua = *null and meModo = 0 and w >= 32;
  for y = y0 to y0 + h - 1;
    pV2 = pV + (y - y0) * salto * 4;
    pD = p(P_CAPA) + y * ancho * 16;
    s = 0;
    for x = x0 to x0 + w - 1;
      if incr;
        s += v(x - x0 + 1);
        f = %si(s < 0 : -s : s);
        if largas and x + 16 < x0 + w;       // por dentro, la cobertura no cambia en un buen trecho
          k = x - x0 + 1;
          dow k + 8 < w and ceros32(pV2 + k * 4);
            k += 8;
          enddo;
          if k > x - x0 + 1;
            if f > ME_NADA and y >= e(G_REC + 2) and y < e(G_REC + 4);
              i = %max(x : cx0);
              if %min(x0 + k : cx1) > i and not (otra and f >= 1);
                meRacha(pD + i * 16 : %min(x0 + k : cx1) - i : r1 : g1 : b1 : %si(f > 1 : al : f * al));
              endif;
            endif;
            x = x0 + k - 1;
            iter;
          endif;
        endif;
      else;
        f = v(x - x0 + 1);
      endif;
      if f > ME_NADA and x >= cx0 and x < cx1 and y >= e(G_REC + 2) and y < e(G_REC + 4);
        f = %si(f > 1 : al : f * al);
        i = x * 4;
        if meSua <> *null;
          f = f * su(y * ancho + x + 1);
        endif;
        if meModo <> 0;
          d(i + 1) = d(i + 1) * (1 - f * r1) + r1 * f;
          d(i + 2) = d(i + 2) * (1 - f * g1) + g1 * f;
          d(i + 3) = d(i + 3) * (1 - f * b1) + b1 * f;
          d(i + 4) = d(i + 4) * (1 - f) + f;
          iter;
        endif;
        d(i + 1) = d(i + 1) * (1 - f) + r1 * f;
        d(i + 2) = d(i + 2) * (1 - f) + g1 * f;
        d(i + 3) = d(i + 3) * (1 - f) + b1 * f;
        d(i + 4) = d(i + 4) * (1 - f) + f;
      endif;
    endfor;
    for x = 1 to w + 2;
      v(x) = 0;
    endfor;
  endfor;
end-proc;

// 1 o -1 si el poligono [1, n] da una sola vuelta alrededor de su centro, siempre en ese sentido: entonces no
// se cruza consigo mismo y su area es la suma de sus trapecios. 0 si no se puede asegurar.
dcl-proc meSimple;
  dcl-pi *n float(8);
    pX pointer value;
    pY pointer value;
    n  int(20) value;
  end-pi;
  dcl-s x  float(8) dim(1) based(pX);
  dcl-s y  float(8) dim(1) based(pY);
  dcl-s cx float(8) inz(0);
  dcl-s cy float(8) inz(0);
  dcl-s i  int(20);
  dcl-s j  int(20);
  dcl-s c  float(8);
  dcl-s mas int(20) inz(0);
  dcl-s men int(20) inz(0);
  dcl-s cam int(20) inz(0);
  for i = 1 to n;
    cx += x(i);
    cy += y(i);
  endfor;
  cx = cx / n;
  cy = cy / n;
  j = n;
  for i = 1 to n;
    c = (x(j) - cx) * (y(i) - cy) - (x(i) - cx) * (y(j) - cy);
    if c > 0;
      mas += 1;
    elseif c < 0;
      men += 1;
    elseif not ((x(j) - cx) * (x(i) - cx) + (y(j) - cy) * (y(i) - cy) > 0);
      return 0;
    endif;
    if (y(j) >= cy) <> (y(i) >= cy);
      cam += 1;
    endif;
    j = i;
  endfor;
  if cam <> 2 or (mas > 0 and men > 0);
    return 0;
  endif;
  return %si(mas > 0 : 1.0 : -1.0);
end-proc;

// Cajas que no se tocan, porque llegan por filas: cada una mas alla que las de su fila y cada fila mas alla que las
// anteriores. o: 1 cuantas filas; 2-5 la de ahora (x0 x1 y0 y1); 6-7 altura de las anteriores;
// 8-11 la primera; 12-13 altura de las demas sin la de ahora. *off si no se puede asegurar.
dcl-proc meOrden;
  dcl-pi *n ind;
    pO pointer value;
    x0 float(8) value;
    x1 float(8) value;
    y0 float(8) value;
    y1 float(8) value;
  end-pi;
  dcl-s o float(8) dim(16) based(pO);
  if o(1) = 0;
    o(6) = 1e30;
    o(7) = -1e30;
    o(12) = 1e30;
    o(13) = -1e30;
  elseif y0 < o(5) and y1 > o(4);        // la misma fila
    if x0 >= o(3);
      o(3) = x1;
    elseif x1 <= o(2);
      o(2) = x0;
    else;
      return *off;
    endif;
    o(4) = %min(o(4) : y0);
    o(5) = %max(o(5) : y1);
    return not (o(4) < o(7) and o(5) > o(6));
  else;
    if o(1) = 1;
      copia(pO + 56 : pO + 8 : 32);
    else;
      o(12) = %min(o(12) : o(4));
      o(13) = %max(o(13) : o(5));
    endif;
    o(6) = %min(o(6) : o(4));
    o(7) = %max(o(7) : o(5));
    if y0 < o(7) and y1 > o(6);
      return *off;
    endif;
  endif;
  o(1) = o(1) + 1;
  o(2) = x0;
  o(3) = x1;
  o(4) = y0;
  o(5) = y1;
  return *on;
end-proc;

// Une al orden pA el del trozo siguiente, pB. *off si no encajan
dcl-proc meUneOrden;
  dcl-pi *n ind;
    pA pointer value;
    pB pointer value;
  end-pi;
  dcl-s a float(8) dim(16) based(pA);
  dcl-s b float(8) dim(16) based(pB);
  dcl-s p1 float(8) dim(4);              // primera fila de b
  dcl-s r0 float(8) inz(1e30);           // altura del resto de b
  dcl-s r1 float(8) inz(-1e30);
  dcl-s x0 float(8);
  dcl-s x1 float(8);
  dcl-s y0 float(8);
  dcl-s y1 float(8);
  if b(1) = 0;
    return *on;
  elseif a(1) = 0;
    copia(pA : pB : 128);
    return *on;
  endif;
  if b(1) = 1;
    copia(%addr(p1) : pB + 8 : 32);
  else;
    copia(%addr(p1) : pB + 56 : 32);
    r0 = %min(b(12) : b(4));
    r1 = %max(b(13) : b(5));
  endif;
  // el resto de b, lejos de todo a; su primera fila, lejos de todo menos quiza de la ultima
  if (r0 < %max(a(7) : a(5)) and r1 > %min(a(6) : a(4))) or (p1(3) < a(7) and p1(4) > a(6));
    return *off;
  endif;
  x0 = p1(1);
  x1 = p1(2);
  y0 = p1(3);
  y1 = p1(4);
  if y0 < a(5) and y1 > a(4);            // siguen la misma fila
    if x0 < a(3) and x1 > a(2);
      return *off;
    endif;
    x0 = %min(x0 : a(2));
    x1 = %max(x1 : a(3));
    y0 = %min(y0 : a(4));
    y1 = %max(y1 : a(5));
  else;
    a(6) = %min(a(6) : a(4));
    a(7) = %max(a(7) : a(5));
  endif;
  a(1) = 2;                              // desde aqui solo cuentan la ultima fila y las anteriores
  if b(1) = 1;
    a(2) = x0;
    a(3) = x1;
    a(4) = y0;
    a(5) = y1;
  else;
    a(6) = %min(a(6) : %min(y0 : b(12)));
    a(7) = %max(a(7) : %max(y1 : b(13)));
    copia(pA + 8 : pB + 8 : 32);
  endif;
  return *on;
end-proc;

// ------------------------------------------------------------------ cobertura por muestreo
dcl-proc mePonArista;        // en pixeles, para meMuestrea. *off si no caben mas
  dcl-pi *n ind;
    pA pointer value;
    n  int(20);
    x0 float(8) value;
    y0 float(8) value;
    x1 float(8) value;
    y1 float(8) value;
  end-pi;
  dcl-s a float(8) dim(1) based(pA);
  dcl-s i int(20);
  if y0 = y1;
    return *on;
  endif;
  if n >= ME_MAXARI;
    return *off;
  endif;
  i = n * 5;
  if y0 < y1;
    a(i + 1) = x0;
    a(i + 2) = y0;
    a(i + 3) = x1;
    a(i + 4) = y1;
    a(i + 5) = 1;
  else;
    a(i + 1) = x1;
    a(i + 2) = y1;
    a(i + 3) = x0;
    a(i + 4) = y0;
    a(i + 5) = -1;
  endif;
  n += 1;
  return *on;
end-proc;

// Como rasteriza(): 16 lineas por pixel, con cobertura horizontal exacta. Las aristas van
// respecto a la ventana de w x h, que tiene que estar a cero; detras de ellas hay sitio para los cortes.
dcl-proc meMuestrea;
  dcl-pi *n;
    pA    pointer value;
    n     int(20) value;
    parImpar ind value;
    pV    pointer value;
    salto int(20) value;
    w     int(20) value;
    h     int(20) value;
  end-pi;
  dcl-s pK pointer;
  dcl-s a  float(8) dim(1) based(pA);
  dcl-s c  float(8) dim(1) based(pK);
  dcl-s v  float(4) dim(1) based(pV);
  dcl-s l  int(20);
  dcl-s nc int(20);
  dcl-s i  int(20);
  dcl-s j  int(20);
  dcl-s yy float(8);
  dcl-s x  float(8);
  dcl-s s  float(8);
  dcl-s x0 float(8);
  dcl-s x1 float(8);
  dcl-s vu int(10);
  dcl-s dentro ind;
  dcl-s ia int(20);
  dcl-s ib int(20);
  dcl-s o  int(20);
  dcl-s cual int(10) dim(256);           // las aristas que pasan por la fila de pixeles, en su orden
  dcl-s m  int(20);
  dcl-s k  int(20);
  dcl-s cabe ind inz(*off);
  pK = pA + n * 40;
  for l = 0 to h * SUB - 1;
    yy = (l + 0.5) * INVSUB;
    if %bitand(l : SUB - 1) = 0;
      m = 0;
      cabe = *on;
      for i = 0 to n - 1;
        if a(i * 5 + 2) < yy + 1 and a(i * 5 + 4) > yy;
          if m = 256;
            cabe = *off;                 // tantas, que se miran todas
            leave;
          endif;
          m += 1;
          cual(m) = %int(i);
        endif;
      endfor;
      if not cabe;
        m = n;
      endif;
    endif;
    nc = 0;
    for k = 1 to m;
      i = %si(cabe : cual(%min(k : 256)) : k - 1);
      if a(i * 5 + 2) <= yy and a(i * 5 + 4) > yy;
        x = a(i * 5 + 1) + (yy - a(i * 5 + 2)) * ((a(i * 5 + 3) - a(i * 5 + 1)) / (a(i * 5 + 4) - a(i * 5 + 2)));
        s = a(i * 5 + 5);
        j = nc;
        dow j > 0 and c(2 * %max(j : 1) - 1) > x;
          c(2 * j + 1) = c(2 * j - 1);
          c(2 * j + 2) = c(2 * j);
          j -= 1;
        enddo;
        c(2 * j + 1) = x;
        c(2 * j + 2) = s;
        nc += 1;
      endif;
    endfor;
    vu = 0;
    o = %div(l : SUB) * salto + 1;
    for i = 1 to nc;
      dentro = vu <> 0;
      if parImpar;
        dentro = %bitand(vu : 1) <> 0;
      endif;
      if dentro;
        x0 = entre(c(2 * i - 3) : 0 : w);
        x1 = entre(c(2 * i - 1) : 0 : w);
        if x1 > x0;
          ia = %int(x0);
          ib = %int(x1);
          if ia = ib;
            v(o + ia) = v(o + ia) + (x1 - x0) * INVSUB;
          else;
            v(o + ia) = v(o + ia) + (ia + 1 - x0) * INVSUB;
            for j = ia + 1 to ib - 1;
              v(o + j) = v(o + j) + INVSUB;
            endfor;
            v(o + ib) = v(o + ib) + (x1 - ib) * INVSUB;
          endif;
        endif;
      endif;
      vu += %int(c(2 * i));
    endfor;
  endfor;
end-proc;

// ------------------------------------------------------------------ caminos

dcl-proc mePunto;            // *off si no hay sitio
  dcl-pi *n ind;
    pC pointer value;
    x  float(8) value;
    y  float(8) value;
    m  int(10) value;
  end-pi;
  dcl-s pI pointer;
  dcl-s pX pointer;
  dcl-s pY pointer;
  dcl-s pM pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s n  int(20) dim(32) based(pI);
  dcl-s cx float(8) dim(1) based(pX);
  dcl-s cy float(8) dim(1) based(pY);
  dcl-s cm uns(3) dim(1) based(pM);
  dcl-s i  int(10);
  dcl-s q  pointer;
  pI = pC + 128;
  if n(I_N) >= n(I_CAP);
    if n(I_CAP) >= 1048576;
      return *off;
    endif;
    for i = P_X to P_TY;
      q = amplia(p(i) : n(I_CAP) * 16);
      if q = *null;
        return *off;
      endif;
      p(i) = q;
    endfor;
    n(I_CAP) = n(I_CAP) * 2;
  endif;
  pX = p(P_X);
  pY = p(P_Y);
  pM = p(P_M);
  n(I_N) = n(I_N) + 1;
  cx(n(I_N)) = x;
  cy(n(I_N)) = y;
  cm(n(I_N)) = m;
  return *on;
end-proc;

// Curva desde (x0, y0), partida como en curva(); si los puntos de control estan en los extremos es una recta
dcl-proc meCurva;
  dcl-pi *n ind;
    pC pointer value;
    x0 float(8) value;
    y0 float(8) value;
    x1 float(8) value;
    y1 float(8) value;
    x2 float(8) value;
    y2 float(8) value;
    x3 float(8) value;
    y3 float(8) value;
  end-pi;
  dcl-s pE pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s e  float(8) dim(NE) based(pE);
  dcl-s dx float(8);
  dcl-s dy float(8);
  dcl-s t  float(8);
  dcl-s s  float(8);
  dcl-s z  float(8);
  dcl-s n  int(10);
  dcl-s i  int(10);
  if ((x1 = x0 and y1 = y0) or (x1 = x3 and y1 = y3)) and ((x2 = x0 and y2 = y0) or (x2 = x3 and y2 = y3));
    return mePunto(pC : x3 : y3 : 2);
  endif;
  pE = p(P_EST);
  dx = %abs(x0 - 2 * x1 + x2) + %abs(x1 - 2 * x2 + x3);
  dy = %abs(y0 - 2 * y1 + y2) + %abs(y1 - 2 * y2 + y3);
  dx = dx * (%abs(e(1)) + %abs(e(2))) + dy * (%abs(e(3)) + %abs(e(4)));
  n = %int(entre(%sqrt(entre(dx : 0 : 1e9) * 8) : 0 : 400)) + 1;
  z = 0.5 / n / n;               // como en curvaPuntos
  for i = 1 to n - 1;
    t = i / n;
    s = 1 - t;
    if not mePunto(pC : s * s * s * x0 + 3 * s * s * t * x1 + 3 * s * t * t * x2 + t * t * t * x3
                   - z * (s * (x0 - 2 * x1 + x2) + t * (x1 - 2 * x2 + x3)) :
                   s * s * s * y0 + 3 * s * s * t * y1 + 3 * s * t * t * y2 + t * t * t * y3
                   - z * (s * (y0 - 2 * y1 + y2) + t * (y1 - 2 * y2 + y3)) : 2);
      return *off;
    endif;
  endfor;
  return mePunto(pC : x3 : y3 : 2);
end-proc;

// Suma un poligono en pixeles (P_TX, P_TY) de sentido s a la cobertura de la pagina. *off si no puede, o si es de un
// relleno y es una raya: la engorda rayasFinas()
dcl-proc meAcumula;
  dcl-pi *n ind;
    pC pointer value;
    n  int(20) value;
    s  float(8) value;
    relleno ind value;
  end-pi;
  dcl-s pI pointer;
  dcl-s pX pointer;
  dcl-s pY pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s z  int(20) dim(32) based(pI);
  dcl-s x  float(8) dim(1) based(pX);
  dcl-s y  float(8) dim(1) based(pY);
  dcl-s i  int(20);
  dcl-s j  int(20);
  dcl-s x0 float(8) inz(1e30);
  dcl-s x1 float(8) inz(-1e30);
  dcl-s y0 float(8) inz(1e30);
  dcl-s y1 float(8) inz(-1e30);
  dcl-s salto int(20);
  pI = pC + 128;
  pX = p(P_TX);
  pY = p(P_TY);
  salto = ancho + 2;
  if not meHayAcum(pC);
    return *off;
  endif;
  for i = 1 to n;
    x0 = %min(x0 : x(i));
    x1 = %max(x1 : x(i));
    y0 = %min(y0 : y(i));
    y1 = %max(y1 : y(i));
  endfor;
  if relleno and esRaya(x0 : y0 : x1 : y1);
    return *off;
  endif;
  if x1 <= 0 or y1 <= 0 or x0 >= ancho or y0 >= alto;
    return *on;
  endif;
  z(I_X0) = %min(z(I_X0) : %int(entre(x0 : 0 : ancho)));
  z(I_Y0) = %min(z(I_Y0) : %int(entre(y0 : 0 : alto)));
  z(I_X1) = %max(z(I_X1) : %int(entre(x1 : 0 : ancho - 1)) + 1);
  z(I_Y1) = %max(z(I_Y1) : %int(entre(y1 : 0 : alto - 1)) + 1);
  j = n;
  if x0 >= 0 and y0 >= 0 and x1 <= ancho and y1 <= alto;
    for i = 1 to n;
      meArista(p(P_ACUM) : salto : x(j) : y(j) : x(i) : y(i) : s);
      j = i;
    endfor;
    return *on;
  endif;
  for i = 1 to n;
    meAristaRec(p(P_ACUM) : salto : ancho : alto : x(j) : y(j) : x(i) : y(i) : s);
    j = i;
  endfor;
  return *on;
end-proc;

dcl-proc meHayAcum;
  dcl-pi *n ind;
    pC pointer value;
  end-pi;
  dcl-s p pointer dim(16) based(pC);
  if p(P_ACUM) = *null;
    p(P_ACUM) = reservaCeros((ancho + 2) * (alto + 1) : 4);
    meLimpiaZona(pC);
  endif;
  return p(P_ACUM) <> *null;
end-proc;

dcl-proc meLimpiaZona;
  dcl-pi *n;
    pC pointer value;
  end-pi;
  dcl-s pI pointer;
  dcl-s z  int(20) dim(32) based(pI);
  pI = pC + 128;
  z(I_X0) = ancho;
  z(I_Y0) = alto;
  z(I_X1) = 0;
  z(I_Y1) = 0;
end-proc;

dcl-proc mePintaAcum;        // pinta lo acumulado y lo deja a cero
  dcl-pi *n;
    pC   pointer value;
    base int(10) value;
  end-pi;
  dcl-s pI pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s z  int(20) dim(32) based(pI);
  pI = pC + 128;
  if p(P_ACUM) <> *null and z(I_X1) > z(I_X0) and z(I_Y1) > z(I_Y0);
    meCompon(pC : p(P_ACUM) + (z(I_Y0) * (ancho + 2) + z(I_X0)) * 4 : ancho + 2 : z(I_X0) : z(I_Y0) :
             z(I_X1) - z(I_X0) : z(I_Y1) - z(I_Y0) : base : *on);
  endif;
  meLimpiaZona(pC);
end-proc;

// ¿Es el poligono de n puntos que se va a pintar el que se acaba de pintar, igual y con el mismo color? Lo apunta si no
dcl-proc meRepite;
  dcl-pi *n ind;
    pC pointer value;
    n  int(20) value;
  end-pi;
  dcl-s pI pointer;
  dcl-s pU pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s z  int(20) dim(32) based(pI);
  dcl-s k  float(8) dim(20);
  dcl-s i  int(10);
  if n > 4;
    return *off;
  endif;
  pI = pC + 128;
  pU = pC + ME_ULT;
  for i = 1 to 8;
    k(i) = 0;
  endfor;
  copia(%addr(k) : p(P_TX) : n * 8);
  copia(%addr(k) + 32 : p(P_TY) : n * 8);
  copia(%addr(k) + 64 : p(P_EST) + G_REC * 8 : 32);
  copia(%addr(k) + 96 : p(P_EST) + G_RELL * 8 : 56);
  k(20) = n;
  if z(I_ULT) = z(I_VEZ) + 1 and compara(%addr(k) : pU : 160) = 0;
    return *on;
  endif;
  copia(pU : %addr(k) : 160);
  return *off;
end-proc;

// Pasa el subcamino [a, b] a pixeles sin puntos repetidos seguidos. Devuelve cuantos quedan.
dcl-proc mePixeles;
  dcl-pi *n int(20);
    pC pointer value;
    a  int(20) value;
    b  int(20) value;
  end-pi;
  dcl-s pE pointer;
  dcl-s pX pointer;
  dcl-s pY pointer;
  dcl-s pU pointer;
  dcl-s pV pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s e  float(8) dim(NE) based(pE);
  dcl-s x  float(8) dim(1) based(pX);
  dcl-s y  float(8) dim(1) based(pY);
  dcl-s u  float(8) dim(1) based(pU);
  dcl-s v  float(8) dim(1) based(pV);
  dcl-s i  int(20);
  dcl-s n  int(20) inz(0);
  pE = p(P_EST);
  pX = p(P_X);
  pY = p(P_Y);
  pU = p(P_TX);
  pV = p(P_TY);
  dow b > a and x(a) = x(b) and y(a) = y(b);
    b -= 1;                              // puede venir cerrado dos veces: con una linea y con «h»
  enddo;
  for i = a to b;
    if i = a or x(i) <> x(%max(i - 1 : 1)) or y(i) <> y(%max(i - 1 : 1));
      n += 1;
      u(n) = entre(x(i) * e(1) + y(i) * e(3) + e(5) : -1e9 : 1e9);
      v(n) = entre(x(i) * e(2) + y(i) * e(4) + e(6) : -1e9 : 1e9);
    endif;
  endfor;
  return n;
end-proc;

// Caja del subcamino [a, b], agrandada en r, al orden del camino. *off si puede pisar a otro
dcl-proc meOrdena;
  dcl-pi *n ind;
    pC pointer value;
    a  int(20) value;
    b  int(20) value;
    r  float(8) value;
  end-pi;
  dcl-s pX pointer;
  dcl-s pY pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s x  float(8) dim(1) based(pX);
  dcl-s y  float(8) dim(1) based(pY);
  dcl-s i  int(20);
  dcl-s x0 float(8);
  dcl-s x1 float(8);
  dcl-s y0 float(8);
  dcl-s y1 float(8);
  pX = p(P_X);
  pY = p(P_Y);
  x0 = x(a);
  x1 = x0;
  y0 = y(a);
  y1 = y0;
  for i = a + 1 to b;
    x0 = %min(x0 : x(i));
    x1 = %max(x1 : x(i));
    y0 = %min(y0 : y(i));
    y1 = %max(y1 : y(i));
  endfor;
  return meOrden(p(P_ORD) : x0 - r : x1 + r : y0 - r : y1 + r);
end-proc;

// ------------------------------------------------------------------ relleno

// Los n puntos en pixeles son una raya sin ancho o sin alto? Si lo son, deja en su sitio las cuatro esquinas de la de un pixel,
// en el sentido positivo.
dcl-proc meRaya;
  dcl-pi *n ind;
    pC pointer value;
    n  int(20) value;
  end-pi;
  dcl-s pX pointer;
  dcl-s pY pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s x  float(8) dim(1) based(pX);
  dcl-s y  float(8) dim(1) based(pY);
  dcl-s i  int(20);
  dcl-s x0 float(8) inz(1e30);
  dcl-s x1 float(8) inz(-1e30);
  dcl-s y0 float(8) inz(1e30);
  dcl-s y1 float(8) inz(-1e30);
  pX = p(P_TX);
  pY = p(P_TY);
  for i = 1 to n;
    x0 = %min(x0 : x(i));
    x1 = %max(x1 : x(i));
    y0 = %min(y0 : y(i));
    y1 = %max(y1 : y(i));
  endfor;
  if not esRaya(x0 : y0 : x1 : y1);
    return *off;
  endif;
  rayaEngorda(x0 : y0 : x1 : y1 : p(P_EST));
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

// Un subcamino de un camino que se acumula
dcl-proc meRellenaSub;
  dcl-pi *n ind;
    pC pointer value;
    a  int(20) value;
    b  int(20) value;
  end-pi;
  dcl-s p pointer dim(16) based(pC);
  dcl-s n int(20);
  dcl-s s float(8);
  n = mePixeles(pC : a : b);
  if n < 3;
    return not meRaya(pC : n);           // junto a otros subcaminos, que lo haga rayasFinas()
  endif;
  s = meSimple(p(P_TX) : p(P_TY) : n);
  if s = 0;
    return *off;
  endif;
  return meOrdena(pC : a : b : 0) and meAcumula(pC : n : s : *on);
end-proc;

// Un poligono suelto, ya en pixeles
dcl-proc mePoligono;
  dcl-pi *n ind;
    pC pointer value;
    n  int(20) value;
    s  float(8) value;
  end-pi;
  dcl-s pX pointer;
  dcl-s pY pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s x  float(8) dim(1) based(pX);
  dcl-s y  float(8) dim(1) based(pY);
  dcl-s i  int(20);
  dcl-s j  int(20);
  dcl-s x0 float(8);
  dcl-s x1 float(8);
  dcl-s y0 float(8);
  dcl-s y1 float(8);
  dcl-s ix int(20);
  dcl-s iy int(20);
  dcl-s w  int(20);
  dcl-s h  int(20);
  dcl-s pI pointer;
  dcl-s z  int(20) dim(32) based(pI);
  pI = pC + 128;
  pX = p(P_TX);
  pY = p(P_TY);
  x0 = x(1);
  x1 = x0;
  y0 = y(1);
  y1 = y0;
  for i = 2 to n;
    x0 = %min(x0 : x(i));
    x1 = %max(x1 : x(i));
    y0 = %min(y0 : y(i));
    y1 = %max(y1 : y(i));
  endfor;
  if esRaya(x0 : y0 : x1 : y1);          // casi sin ancho: la de un pixel, que ya no lo es
    return meRaya(pC : n) and mePoligono(pC : 4 : 1);
  endif;
  if x1 <= 0 or y1 <= 0 or x0 >= ancho or y0 >= alto;
    return *on;
  endif;
  if not (x0 >= 0 and y0 >= 0 and x1 < ancho and y1 < alto and x1 - x0 <= ME_LADO - 1 and y1 - y0 <= ME_LADO - 1);
    if not meAcumula(pC : n : s : *off);
      return *off;
    endif;
    z(I_OTRA) = %si(meRepite(pC : n) : 1 : 0);
    mePintaAcum(pC : G_RELL);
    z(I_OTRA) = 0;
    z(I_ULT) = z(I_VEZ) + 1;             // cero es que no hay
    return *on;
  endif;
  ix = %int(x0);
  iy = %int(y0);
  w = %int(x1) - ix + 1;
  h = %int(y1) - iy + 1;
  j = n;
  for i = 1 to n;
    meArista(p(P_VENT) : w + 2 : x(j) - ix : y(j) - iy : x(i) - ix : y(i) - iy : s);
    j = i;
  endfor;
  meCompon(pC : p(P_VENT) : w + 2 : ix : iy : w : h : G_RELL : *on);
  return *on;
end-proc;

// Muestrea las n aristas de P_ARI, cuya caja en pixeles es x0 y0 x1 y1, y las pinta
dcl-proc mePintaMuestra;
  dcl-pi *n ind;
    pC pointer value;
    n  int(20) value;
    parImpar ind value;
    x0 float(8) value;
    y0 float(8) value;
    x1 float(8) value;
    y1 float(8) value;
  end-pi;
  dcl-s pA pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s a  float(8) dim(1) based(pA);
  dcl-s i  int(20);
  dcl-s ix int(20);
  dcl-s iy int(20);
  dcl-s w  int(20);
  dcl-s h  int(20);
  if x1 <= 0 or y1 <= 0 or x0 >= ancho or y0 >= alto or n = 0;
    return *on;
  endif;
  ix = %int(entre(x0 : 0 : ancho - 1));
  iy = %int(entre(y0 : 0 : alto - 1));
  w = %int(entre(x1 : 0 : ancho - 1)) - ix + 1;
  h = %int(entre(y1 : 0 : alto - 1)) - iy + 1;
  if w * h * n > 20000000;               // aqui no hay lista de aristas activas
    return *off;
  endif;
  pA = p(P_ARI);
  for i = 0 to n - 1;
    a(i * 5 + 1) = a(i * 5 + 1) - ix;
    a(i * 5 + 2) = a(i * 5 + 2) - iy;
    a(i * 5 + 3) = a(i * 5 + 3) - ix;
    a(i * 5 + 4) = a(i * 5 + 4) - iy;
  endfor;
  if w > ME_LADO or h > ME_LADO;         // no cabe en la ventana: en la de la pagina, que esta a cero
    if not meHayAcum(pC);
      return *off;
    endif;
    meMuestrea(pA : n : parImpar : p(P_ACUM) : ancho + 2 : w : h);
    meCompon(pC : p(P_ACUM) : ancho + 2 : ix : iy : w : h : G_RELL : *off);
    return *on;
  endif;
  meMuestrea(pA : n : parImpar : p(P_VENT) : w + 2 : w : h);
  meCompon(pC : p(P_VENT) : w + 2 : ix : iy : w : h : G_RELL : *off);
  return *on;
end-proc;

dcl-proc meRellena;          // el camino entero. *off si no se sabe
  dcl-pi *n ind;
    pC pointer value;
    parImpar ind value;
    solo ind value;            // no se traza ademas
  end-pi;
  dcl-s pI pointer;
  dcl-s pM pointer;
  dcl-s pX pointer;
  dcl-s pY pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s z  int(20) dim(32) based(pI);
  dcl-s cm uns(3) dim(1) based(pM);
  dcl-s x  float(8) dim(1) based(pX);
  dcl-s y  float(8) dim(1) based(pY);
  dcl-s i  int(20);
  dcl-s j  int(20);
  dcl-s k  int(20);
  dcl-s q  int(20);
  dcl-s n  int(20);
  dcl-s nA int(20) inz(0);
  dcl-s s  float(8);
  dcl-s subs int(20) inz(0);
  dcl-s x0 float(8) inz(1e30);
  dcl-s x1 float(8) inz(-1e30);
  dcl-s y0 float(8) inz(1e30);
  dcl-s y1 float(8) inz(-1e30);
  pI = pC + 128;
  n = z(I_N);
  pM = p(P_M);
  for i = 1 to n;
    if cm(i) = 1;
      subs += 1;
    endif;
  endfor;
  if subs = 1;
    k = mePixeles(pC : 1 : n);
    s = 0;
    if k >= 3;
      s = meSimple(p(P_TX) : p(P_TY) : k);
    endif;
    if s = 0;
      if meRaya(pC : k);
        return mePoligono(pC : 4 : 1);
      elseif k < 3;
        return *on;
      endif;
    else;
      if solo and peloVale(p(P_EST));
        if esPelo(p(P_TX) : p(P_TY) : k : p(P_EST));
          k = 4;
          s = 1;
        endif;
      endif;
      return mePoligono(pC : k : s);
    endif;
  else;
    copia(p(P_ORD) : %addr(meOrdNada) : 128);
    i = 1;
    dow i <= n;
      j = i + 1;
      dow j <= n and cm(%min(j : n)) <> 1;
        j += 1;
      enddo;
      if not meRellenaSub(pC : i : j - 1);
        leave;
      endif;
      i = j;
    enddo;
    if i > n;
      mePintaAcum(pC : G_RELL);
      return *on;
    endif;
    meBorraAcum(pC);
  endif;
  i = 1;
  dow i <= n;
    j = i + 1;
    dow j <= n and cm(%min(j : n)) <> 1;
      j += 1;
    enddo;
    k = mePixeles(pC : i : j - 1);
    if meRaya(pC : k);
      return *off;
    endif;
    pX = p(P_TX);
    pY = p(P_TY);
    for q = 1 to k;
      x0 = %min(x0 : x(q));
      x1 = %max(x1 : x(q));
      y0 = %min(y0 : y(q));
      y1 = %max(y1 : y(q));
      if not mePonArista(p(P_ARI) : nA : x(q) : y(q) : x(%si(q = k : 1 : q + 1)) : y(%si(q = k : 1 : q + 1)));
        return *off;
      endif;
    endfor;
    i = j;
  enddo;
  return mePintaMuestra(pC : nA : parImpar : x0 : y0 : x1 : y1);
end-proc;

dcl-s meOrdNada float(8) dim(16);

dcl-proc meBorraAcum;        // tira lo acumulado
  dcl-pi *n;
    pC pointer value;
  end-pi;
  dcl-s pI pointer;
  dcl-s pV pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s z  int(20) dim(32) based(pI);
  dcl-s v  float(4) dim(1) based(pV);
  dcl-s x  int(20);
  dcl-s y  int(20);
  pI = pC + 128;
  if p(P_ACUM) <> *null;
    for y = z(I_Y0) to z(I_Y1) - 1;
      pV = p(P_ACUM) + y * (ancho + 2) * 4;
      for x = z(I_X0) + 1 to z(I_X1) + 2;
        v(x) = 0;
      endfor;
    endfor;
    meLimpiaZona(pC);
  endif;
end-proc;

// ------------------------------------------------------------------ trazo de rectangulos
// Solo rectangulos cerrados con los lados en los ejes del usuario, sin guiones: el trazo es lo que queda entre el
// rectangulo agrandado medio grosor (con sus esquinas segun la union) y el encogido.
dcl-proc meTrazaSub;
  dcl-pi *n ind;
    pC pointer value;
    a  int(20) value;
    b  int(20) value;
  end-pi;
  dcl-s pE pointer;
  dcl-s pX pointer;
  dcl-s pY pointer;
  dcl-s pM pointer;
  dcl-s pU pointer;
  dcl-s pV pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s e  float(8) dim(NE) based(pE);
  dcl-s x  float(8) dim(1) based(pX);
  dcl-s y  float(8) dim(1) based(pY);
  dcl-s cm uns(3) dim(1) based(pM);
  dcl-s u  float(8) dim(1) based(pU);
  dcl-s v  float(8) dim(1) based(pV);
  dcl-s ex float(8) dim(6);
  dcl-s ey float(8) dim(6);
  dcl-s i  int(20);
  dcl-s n  int(10) inz(0);
  dcl-s r  float(8);
  dcl-s esc float(8);
  dcl-s rp float(8);
  dcl-s x0 float(8);
  dcl-s x1 float(8);
  dcl-s y0 float(8);
  dcl-s y1 float(8);
  dcl-s k  int(10);
  dcl-s j  int(10);
  dcl-s t  float(8);
  dcl-s cx float(8);
  dcl-s cy float(8);
  dcl-s px1 float(8);
  dcl-s py1 float(8);
  dcl-s s  float(8);
  pE = p(P_EST);
  pX = p(P_X);
  pY = p(P_Y);
  pM = p(P_M);
  if cm(b) <> 3 or e(G_NGUION) > 0;
    return *off;
  endif;
  // esquinas: fuera los puntos repetidos y los que van en mitad de un lado
  for i = a to b;
    dow *on;
      if n > 0;
        if x(i) = ex(n) and y(i) = ey(n);
          leave;
        endif;
      endif;
      if n > 1;
        if (x(i) = ex(n) and ex(n) = ex(n - 1) and (y(i) > ey(n)) = (ey(n) > ey(n - 1)))
           or (y(i) = ey(n) and ey(n) = ey(n - 1) and (x(i) > ex(n)) = (ex(n) > ex(n - 1)));
          n -= 1;
          iter;
        endif;
      endif;
      if n = 6;
        return *off;
      endif;
      n += 1;
      ex(n) = x(i);
      ey(n) = y(i);
      leave;
    enddo;
  endfor;
  if n < 5;
    return *off;
  endif;
  if ex(n) <> ex(1) or ey(n) <> ey(1);
    return *off;
  endif;
  x0 = %min(ex(2) : ex(4));
  x1 = %max(ex(2) : ex(4));
  y0 = %min(ey(2) : ey(4));
  y1 = %max(ey(2) : ey(4));
  if not (x1 > x0 and y1 > y0) or not ((ex(3) = ex(2) and ey(3) = ey(4)) or (ey(3) = ey(2) and ex(3) = ex(4)));
    return *off;
  endif;
  cx = %si(ex(3) = ex(2) : ex(4) : ex(2));     // la esquina que falta
  cy = %si(ex(3) = ex(2) : ey(2) : ey(4));
  if ex(n - %si(n = 5 : 4 : 1)) <> cx or ey(n - %si(n = 5 : 4 : 1)) <> cy;
    return *off;
  endif;
  if n = 6;                              // empieza en mitad del lado que va de esa a la segunda
    if not ((ex(1) = cx and ex(2) = cx and (ey(1) > cy) = (ey(2) > ey(1)))
            or (ey(1) = cy and ey(2) = cy and (ex(1) > cx) = (ex(2) > ex(1))));
      return *off;
    endif;
  endif;

  esc = %sqrt(%abs(e(1) * e(4) - e(2) * e(3)));
  r = e(G_GROSOR) / 2;
  if r * esc < 0.00001 and esc > 0;
    r = 0.5 * finoPix / esc;
  endif;
  if not meOrden(p(P_ORD) : x0 - r : x1 + r : y0 - r : y1 + r);    // todos los puntos caen en esa caja
    return *off;
  endif;
  rp = r * esc;
  k = 0;                                 // tramos de cada esquina; 0, en pico
  if rp >= 0.02;
    if e(G_UNION) = 1;
      k = 2 + %int(entre(%sqrt(rp) * 5 : 0 : 60));
    elseif e(G_UNION) = 2 or e(G_INGLETE) < 1.4142136;
      k = 1;
    endif;
  endif;
  pU = p(P_TX);
  pV = p(P_TY);
  n = 0;
  for i = 0 to 3;
    cx = %si(i = 0 or i = 3 : x0 : x1);
    cy = %si(i < 2 : y0 : y1);
    for j = 0 to k;
      if k = 0;
        px1 = cx + %si(i = 0 or i = 3 : -r : r);
        py1 = cy + %si(i < 2 : -r : r);
      else;
        t = (i + 2 + j / k) * 1.5707963267948966;
        px1 = cx + r * cCoseno(t);
        py1 = cy + r * cSeno(t);
      endif;
      n += 1;
      u(n) = entre(px1 * e(1) + py1 * e(3) + e(5) : -1e9 : 1e9);
      v(n) = entre(px1 * e(2) + py1 * e(4) + e(6) : -1e9 : 1e9);
    endfor;
  endfor;
  s = %si(e(1) * e(4) - e(2) * e(3) >= 0 : 1.0 : -1.0);
  if not meAcumula(pC : n : s : *off);
    return *off;
  endif;
  if x1 - x0 > 2 * r and y1 - y0 > 2 * r;
    for i = 0 to 3;
      px1 = %si(i = 0 or i = 3 : x0 + r : x1 - r);
      py1 = %si(i < 2 : y0 + r : y1 - r);
      u(i + 1) = entre(px1 * e(1) + py1 * e(3) + e(5) : -1e9 : 1e9);
      v(i + 1) = entre(px1 * e(2) + py1 * e(4) + e(6) : -1e9 : 1e9);
    endfor;
    return meAcumula(pC : 4 : -s : *off);
  endif;
  return *on;
end-proc;

dcl-proc meTraza;
  dcl-pi *n ind;
    pC pointer value;
  end-pi;
  dcl-s pI pointer;
  dcl-s pM pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s z  int(20) dim(32) based(pI);
  dcl-s cm uns(3) dim(1) based(pM);
  dcl-s i  int(20);
  dcl-s j  int(20);
  pI = pC + 128;
  pM = p(P_M);
  copia(p(P_ORD) : %addr(meOrdNada) : 128);
  i = 1;
  dow i <= z(I_N);
    j = i + 1;
    dow j <= z(I_N) and cm(%min(j : z(I_N))) <> 1;
      j += 1;
    enddo;
    if not meTrazaSub(pC : i : j - 1);
      return *off;
    endif;
    i = j;
  enddo;
  mePintaAcum(pC : G_TRAZ);
  return *on;
end-proc;

// ------------------------------------------------------------------ texto
// Cada hilo guarda los glifos que usa: el contorno en unidades de em y, para la matriz de texto activa, su caja en pixeles
// y, si es menor que pixel y medio, cuanta tinta cae en cada parte de la caja. Con la tabla de
// sumas, lo que toca a cada pixel son cuatro consultas: los millones de letras de centesimas de
// pixel cuestan lo mismo que un punto, pero cada una pone su area y no la de su caja.
dcl-c GL_GEN   1;            // matriz con la que se midio
dcl-c GL_N     2;            // puntos
dcl-c GL_AREA  3;
dcl-c GL_X0    4;
dcl-c GL_Y0    5;
dcl-c GL_X1    6;
dcl-c GL_Y1    7;
dcl-c GL_ESC   8;            // celdas de la tabla por pixel
dcl-c GL_CLASE 9;            // 0 nada, 1 menudo, 2 por muestreo
dcl-c GL_CAP   10;           // puntos que caben
dcl-c GL_CEL   32;           // celdas por lado
dcl-c GL_TAB   16;           // donde empieza la tabla de sumas
dcl-c GL_PTS   1241;         // y los puntos: x, y, marca (16 + 35 * 35)
dcl-c GL_LADO  35;

// Contorno de un glifo, de la fuente a em. Lo saca el codigo general, que usa globales: de uno en uno.
dcl-proc meContorno;
  dcl-pi *n pointer;
    f   int(10) value;
    gid int(10) value;
  end-pi;
  dcl-s pQ  pointer;
  dcl-s cx  float(8) dim(1) based(pCx);
  dcl-s cy  float(8) dim(1) based(pCy);
  dcl-s cm  uns(3) dim(1) based(pCm);
  dcl-s q   float(8) dim(1) based(pQ);
  dcl-s est float(8) dim(NE);
  dcl-s pA  pointer;
  dcl-s i   int(20);
  cierreEcha(%addr(meCierre));
  pA = pG;
  pG = %addr(est);
  for i = 1 to NE;
    est(i) = 0;
  endfor;
  est(1) = 256;                          // las curvas, como si la letra midiera 256 pixeles
  est(4) = 256;
  nCam = 0;
  elige(f);
  copia(%addr(matG) : %addr(foMat) + (f - 1) * 48 : 48);
  if gid >= 0;
    contorno(gid);
  endif;
  pQ = reserva((GL_PTS + 3 * nCam + 1) * 8);
  if pQ <> *null;
    for i = 1 to GL_TAB;
      q(i) = 0;
    endfor;
    q(GL_N) = nCam;
    for i = 0 to nCam - 1;
      q(GL_PTS + 3 * i) = cx(i + 1);
      q(GL_PTS + 3 * i + 1) = cy(i + 1);
      q(GL_PTS + 3 * i + 2) = cm(i + 1);
    endfor;
  endif;
  nCam = 0;
  pG = pA;
  cierreQuita(%addr(meCierre));
  return pQ;
end-proc;

// Aristas del glifo pQ con la parte lineal pL, escaladas y desplazadas. *off si son demasiadas
dcl-proc meAristasGlifo;
  dcl-pi *n ind;
    pQ  pointer value;
    pL  pointer value;
    esc float(8) value;
    ox  float(8) value;
    oy  float(8) value;
    pA  pointer value;
    n   int(20);
  end-pi;
  dcl-s q  float(8) dim(1) based(pQ);
  dcl-s l  float(8) dim(4) based(pL);
  dcl-s i  int(20);
  dcl-s np int(20);
  dcl-s x  float(8);
  dcl-s y  float(8);
  dcl-s ax float(8);
  dcl-s ay float(8);
  dcl-s ix float(8);
  dcl-s iy float(8);
  n = 0;
  np = %int(q(GL_N));
  for i = 0 to np - 1;
    x = (q(GL_PTS + 3 * i) * l(1) + q(GL_PTS + 3 * i + 1) * l(3) + ox) * esc;
    y = (q(GL_PTS + 3 * i) * l(2) + q(GL_PTS + 3 * i + 1) * l(4) + oy) * esc;
    if q(GL_PTS + 3 * i + 2) = 1;
      if i > 0;
        if not mePonArista(pA : n : ax : ay : ix : iy);
          return *off;
        endif;
      endif;
      ix = x;
      iy = y;
    elseif not mePonArista(pA : n : ax : ay : x : y);
      return *off;
    endif;
    ax = x;
    ay = y;
  endfor;
  return np = 0 or mePonArista(pA : n : ax : ay : ix : iy);
end-proc;

// Mide un glifo con la matriz pL
dcl-proc meMide;
  dcl-pi *n ind;
    pC pointer value;
    pQ pointer value;
    pL pointer value;
  end-pi;
  dcl-s pV pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s q  float(8) dim(1) based(pQ);
  dcl-s l  float(8) dim(4) based(pL);
  dcl-s v  float(4) dim(1) based(pV);
  dcl-s i  int(20);
  dcl-s j  int(20);
  dcl-s n  int(20);
  dcl-s x  float(8);
  dcl-s y  float(8);
  dcl-s x0 float(8) inz(1e30);
  dcl-s x1 float(8) inz(-1e30);
  dcl-s y0 float(8) inz(1e30);
  dcl-s y1 float(8) inz(-1e30);
  dcl-s s  float(8);
  dcl-s e  float(8);
  q(GL_CLASE) = 0;
  for i = 0 to %int(q(GL_N)) - 1;
    x = q(GL_PTS + 3 * i) * l(1) + q(GL_PTS + 3 * i + 1) * l(3);
    y = q(GL_PTS + 3 * i) * l(2) + q(GL_PTS + 3 * i + 1) * l(4);
    x0 = %min(x0 : x);
    x1 = %max(x1 : x);
    y0 = %min(y0 : y);
    y1 = %max(y1 : y);
  endfor;
  q(GL_X0) = x0;
  q(GL_Y0) = y0;
  q(GL_X1) = x1;
  q(GL_Y1) = y1;
  s = %max(x1 - x0 : y1 - y0);
  if not (s > 1e-7);
    return *on;
  elseif s > 1.5 or %min(x1 - x0 : y1 - y0) < 0.02 and s > 0.5;
    q(GL_CLASE) = 2;                     // las rayas finas, que decida el muestreo
    return *on;
  endif;
  e = GL_CEL / s;
  if not meAristasGlifo(pQ : pL : e : -x0 : -y0 : p(P_ARI) : n);
    return *off;
  endif;
  pV = p(P_VENT);
  meMuestrea(p(P_ARI) : n : *off : pV : ME_ANCHOV : GL_CEL + 1 : GL_CEL + 1);
  for i = 0 to GL_LADO - 1;
    q(GL_TAB + i) = 0;
    q(GL_TAB + i * GL_LADO) = 0;
  endfor;
  for j = 1 to GL_LADO - 1;
    s = 0;
    for i = 1 to GL_LADO - 1;
      if i <= GL_CEL + 2 and j <= GL_CEL + 2;
        s += v((j - 1) * ME_ANCHOV + i);
        v((j - 1) * ME_ANCHOV + i) = 0;
      endif;
      q(GL_TAB + j * GL_LADO + i) = q(GL_TAB + (j - 1) * GL_LADO + i) + s / (e * e);
    endfor;
  endfor;
  q(GL_AREA) = q(GL_TAB + GL_LADO * GL_LADO - 1);
  q(GL_ESC) = e;
  q(GL_CLASE) = 1;
  return *on;
end-proc;

dcl-proc meSuma;             // tinta a la izquierda y por encima de (x, y), en pixeles desde la caja
  dcl-pi *n float(8);
    pQ pointer value;
    x  float(8) value;
    y  float(8) value;
  end-pi;
  dcl-s q float(8) dim(1) based(pQ);
  dcl-s i int(20);
  dcl-s j int(20);
  x = entre(x * q(GL_ESC) : 0 : GL_LADO - 1.001);
  y = entre(y * q(GL_ESC) : 0 : GL_LADO - 1.001);
  i = %int(x);
  j = %int(y);
  x -= i;
  y -= j;
  i += GL_TAB + j * GL_LADO;
  return (q(i) * (1 - x) + q(i + 1) * x) * (1 - y) + (q(i + GL_LADO) * (1 - x) + q(i + GL_LADO + 1) * x) * y;
end-proc;

// Mezcla con la capa lo que queda por poner en un pixel: f es lo que ya no se ve de debajo
dcl-proc mePon;
  dcl-pi *n;
    pC pointer value;
    x  int(20) value;
    y  int(20) value;
    f  float(8) value;
  end-pi;
  dcl-s pE pointer;
  dcl-s pD pointer;
  dcl-s pI pointer;
  dcl-s p  pointer dim(16) based(pC);
  dcl-s z  int(20) dim(32) based(pI);
  dcl-s e  float(8) dim(NE) based(pE);
  dcl-s d  float(4) dim(4) based(pD);
  dcl-s i  int(10);
  dcl-s s  float(4) dim(4);
  dcl-s su float(4) dim(1) based(meSua);
  dcl-s a  float(4);
  pE = p(P_EST);
  if x < e(G_REC + 1) or x >= e(G_REC + 3) or y < e(G_REC + 2) or y >= e(G_REC + 4);
    return;
  endif;
  pI = pC + 128;
  z(I_CY0) = %min(z(I_CY0) : y);
  z(I_CY1) = %max(z(I_CY1) : y + 1);
  z(I_ULT) = 0;
  pD = p(P_CAPA) + (y * ancho + x) * 16;
  s(1) = e(G_RELL + 1);
  s(2) = e(G_RELL + 2);
  s(3) = e(G_RELL + 3);
  s(4) = 1;
  a = f;
  if meSua <> *null;
    a = a * su(y * ancho + x + 1);
  endif;
  for i = 1 to 4;
    if meModo = 1 and i < 4;
      s(i) = 1 - s(i);
    endif;
    d(i) = d(i) * (1 - a * %si(meModo = 0 : 1 : s(i))) + s(i) * a;
  endfor;
end-proc;

// Pinta la cadena literal o hexadecimal [ini, fin). *off si no se sabe.
dcl-proc meTexto;
  dcl-pi *n ind;
    pC  pointer value;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s pI  pointer;
  dcl-s pF  pointer;
  dcl-s pE  pointer;
  dcl-s pT  pointer;
  dcl-s pQ  pointer;
  dcl-s pA  pointer;
  dcl-s pI2 pointer;
  dcl-s pX  pointer;
  dcl-s b   uns(3) dim(1) based(meBuf);
  dcl-s p   pointer dim(16) based(pC);
  dcl-s z   int(20) dim(32) based(pI);
  dcl-s r   float(8) dim(64) based(pF);
  dcl-s e   float(8) dim(NE) based(pE);
  dcl-s gli pointer dim(256) based(pT);
  dcl-s q   float(8) dim(1) based(pQ);
  dcl-s an  float(8) dim(256) based(pA);
  dcl-s gi  int(10) dim(256) based(pI2);
  dcl-s ec  float(8) dim(256) based(pX);
  dcl-s pRe pointer;
  dcl-s re  uns(10) dim(256) based(pRe);
  dcl-s m   float(8) dim(4);             // de texto a pixeles, parte lineal
  dcl-s l   float(8) dim(4);             // de em a pixeles
  dcl-s le  float(8) dim(4);             // con la letra estirada
  dcl-s f   int(10);
  dcl-s i   int(20);
  dcl-s c   int(10);
  dcl-s ox  float(8);
  dcl-s oy  float(8);
  dcl-s tx  float(8);
  dcl-s x0  float(8);
  dcl-s y0  float(8);
  dcl-s ix  int(20);
  dcl-s iy  int(20);
  dcl-s jx  int(20);
  dcl-s jy  int(20);
  dcl-s x   int(20);
  dcl-s y   int(20);
  dcl-s n   int(20);
  dcl-s a   float(8);
  dcl-s al  float(8);
  dcl-s hx  int(20) inz(-1);             // pixel con tinta por poner, y lo que deja ver
  dcl-s hy  int(20) inz(-1);
  dcl-s hv  float(8) inz(1);
  dcl-s r5  float(8);                    // lo que avanza la matriz de texto, y lo que no cambia en la cadena
  dcl-s r6  float(8);
  dcl-s tfs float(8);
  dcl-s tz  float(8);
  dcl-s tc  float(8);
  pI = pC + 128;
  pF = pC + 384;
  pE = p(P_EST);
  f = %int(e(G_TF));
  if f < 1 or e(G_TR) <> 0 or b(ini + 1) <> 40;
    return *off;
  endif;
  if e(G_SUELTAS) = 0 and (e(G_RELL + C_ALFA) < 1 or meModo <> 0 or meSua <> *null);
    return *off;                         // el objeto de texto es una sola cosa (objtexto.rpgle)
  endif;
  if foCid(f) or foVert(f) or foTipo(f) = FU_T3 or e(G_RELL + C_PAT) >= 0 or f > ME_FU;
    return *off;
  endif;
  pA = foAncho(f);
  pI2 = foGid(f);
  pX = foEsc(f);
  pRe = foReU(f);
  if pA = *null or pI2 = *null;
    return *off;
  endif;
  m(1) = r(1) * e(1) + r(2) * e(3);
  m(2) = r(1) * e(2) + r(2) * e(4);
  m(3) = r(3) * e(1) + r(4) * e(3);
  m(4) = r(3) * e(2) + r(4) * e(4);
  l(1) = m(1) * e(G_TFS) * e(G_TZ);
  l(2) = m(2) * e(G_TFS) * e(G_TZ);
  l(3) = m(3) * e(G_TFS);
  l(4) = m(4) * e(G_TFS);
  ox = r(5) * e(1) + r(6) * e(3) + e(5) + e(G_TS) * m(3);
  oy = r(5) * e(2) + r(6) * e(4) + e(6) + e(G_TS) * m(4);
  if not (%abs(ox) < 1e8 and %abs(oy) < 1e8 and %abs(l(1)) + %abs(l(2)) + %abs(l(3)) + %abs(l(4)) < 1e6);
    return *off;
  endif;
  if z(I_GEN) = 0 or l(1) <> r(13) or l(2) <> r(14) or l(3) <> r(15) or l(4) <> r(16);
    z(I_GEN) = z(I_GEN) + 1;
    copia(%addr(r(13)) : %addr(l) : 32);
  endif;
  pT = p(P_GLI) + (f - 1) * 2048;
  al = e(G_RELL + C_ALFA);
  r5 = r(5);
  r6 = r(6);
  tfs = e(G_TFS);
  tz = e(G_TZ);
  tc = e(G_TC);
  for i = ini + 1 to fin - 2;
    c = b(i + 1);
    if c = 92 or c = 13;
      return *off;                       // con barras o saltos de linea: que la descifre el general
    endif;
    if pRe <> *null;
      if re(c + 1) > 0;
        return *off;                     // puede ser de otra fuente (deReserva)
      endif;
    endif;
    pQ = gli(c + 1);
    if pQ = *null;
      pQ = meContorno(f : gi(c + 1));
      if pQ = *null;
        return *off;
      endif;
      gli(c + 1) = pQ;
    endif;
    if q(GL_GEN) <> z(I_GEN);
      copia(%addr(le) : %addr(l) : 32);
      if pX <> *null;
        if %abs(ec(c + 1) - 1) > 0.02;
          le(1) = le(1) * ec(c + 1);
          le(2) = le(2) * ec(c + 1);
        endif;
      endif;
      if not meMide(pC : pQ : %addr(le));
        return *off;
      endif;
      q(GL_GEN) = z(I_GEN);
    endif;
    if q(GL_CLASE) = 1;
      x0 = ox + q(GL_X0);
      y0 = oy + q(GL_Y0);
      ix = %int(cSuelo(x0));
      iy = %int(cSuelo(y0));
      jx = %int(cSuelo(ox + q(GL_X1)));
      jy = %int(cSuelo(oy + q(GL_Y1)));
      if ix = jx and iy = jy;            // casi siempre: cae entero en un pixel
        if ix <> hx or iy <> hy;
          if hv < 1;
            mePon(pC : hx : hy : 1 - hv);
          endif;
          hx = ix;
          hy = iy;
          hv = 1;
        endif;
        hv = hv * (1 - %min(q(GL_AREA) : 1.0) * al);
      else;
        for y = iy to jy;
          for x = ix to jx;
            a = meSuma(pQ : x + 1 - x0 : y + 1 - y0) - meSuma(pQ : x - x0 : y + 1 - y0)
                - meSuma(pQ : x + 1 - x0 : y - y0) + meSuma(pQ : x - x0 : y - y0);
            if a > 0;
              if x <> hx or y <> hy;
                if hv < 1;
                  mePon(pC : hx : hy : 1 - hv);
                endif;
                hx = x;
                hy = y;
                hv = 1;
              endif;
              hv = hv * (1 - %min(a : 1.0) * al);
            endif;
          endfor;
        endfor;
      endif;
    elseif q(GL_CLASE) = 2;
      if hv < 1;
        mePon(pC : hx : hy : 1 - hv);
        hv = 1;
      endif;
      copia(%addr(le) : %addr(l) : 32);
      if pX <> *null;
        if %abs(ec(c + 1) - 1) > 0.02;
          le(1) = le(1) * ec(c + 1);
          le(2) = le(2) * ec(c + 1);
        endif;
      endif;
      if not meAristasGlifo(pQ : %addr(le) : 1 : ox : oy : p(P_ARI) : n);
        return *off;
      endif;
      if not mePintaMuestra(pC : n : *off : ox + q(GL_X0) : oy + q(GL_Y0) : ox + q(GL_X1) : oy + q(GL_Y1));
        return *off;
      endif;
    endif;
    tx = tc;
    if c = 32;
      tx += e(G_TW);
    endif;
    tx = (an(c + 1) * tfs + tx) * tz;
    r5 = r5 + tx * r(1);
    r6 = r6 + tx * r(2);
    ox += tx * m(1);
    oy += tx * m(2);
  endfor;
  if hv < 1;
    mePon(pC : hx : hy : 1 - hv);
  endif;
  r(5) = r5;
  r(6) = r6;
  return *on;
end-proc;

dcl-proc meListaTexto;       // TJ: la lista empieza en pos
  dcl-pi *n ind;
    pC  pointer value;
    pos int(20) value;
  end-pi;
  dcl-s pE  pointer;
  dcl-s pF  pointer;
  dcl-s b   uns(3) dim(1) based(meBuf);
  dcl-s p   pointer dim(16) based(pC);
  dcl-s e   float(8) dim(NE) based(pE);
  dcl-s r   float(8) dim(64) based(pF);
  dcl-s c   int(10);
  dcl-s q   int(20);
  dcl-s v   float(8);
  pE = p(P_EST);
  pF = pC + 384;
  dow pos < meTam;
    c = b(pos + 1);
    if meCl(c + 1) = 1;
      pos += 1;
    elseif c = 93;
      return *on;
    elseif c = 40;
      q = meCadena(pos);
      if q < 0;
        return *off;
      endif;
      if not meTexto(pC : pos : q);
        return *off;
      endif;
      pos = q;
    elseif meCl(c + 1) = 2;
      pos = meNumero(pos : v);
      if pos < 0;
        return *off;
      endif;
      v = -v / 1000 * e(G_TFS) * e(G_TZ);
      r(5) = r(5) + v * r(1);
      r(6) = r(6) + v * r(2);
    else;
      return *off;
    endif;
  enddo;
  return *off;
end-proc;

// Ocho letras de golpe, cada una con un 48 de menos (en o exclusiva): un 128 en las que no son cifras
dcl-c ME_UNOS  72340172838076673;        // un 1 en cada byte
dcl-proc meNoCifras;
  dcl-pi *n uns(20);
    w uns(20) value;
  end-pi;
  dcl-s u uns(20) inz(ME_UNOS);
  dcl-s h uns(20) inz(ME_ALTOS);
  return %bitand(%bitor(%bitand(w : %bitnot(h)) + u * 118 : w) : h);
end-proc;

dcl-proc meValor8;           // el numero que forman las k primeras (de 1 a 7)
  dcl-pi *n int(20);
    w uns(20) value;
    k int(20) value;
  end-pi;
  dcl-s u uns(20) inz(ME_UNOS);
  w = %shl(w : 64 - 8 * k);
  w = %bitand(w * 10 + %shr(w : 8) : 71777214294589695);
  w = %bitand(w * 100 + %shr(w : 16) : 281470681808895);
  return %bitand(w * 10000 + %shr(w : 32) : 4294967295);
end-proc;

// El numero que empieza en q. Devuelve donde acaba, o -1 si no es normal
dcl-proc meNumero;
  dcl-pi *n int(20);
    q int(20) value;
    v float(8);
  end-pi;
  dcl-s b    uns(3) dim(1) based(meBuf);
  dcl-s c    int(10);
  dcl-s n    int(20) inz(0);
  dcl-s d    int(20);
  dcl-s p1   int(20) inz(-1);
  dcl-s menos ind;
  dcl-s w    uns(20);
  dcl-s m    uns(20);
  dcl-s u    uns(20) inz(ME_UNOS);
  dcl-s k    int(20);
  dcl-s j    int(20);
  c = b(q + 1);
  menos = c = 45;
  q += %si(c = 45 or c = 43 : 1 : 0);
  if q + 24 < meTam;                     // lo normal: menos de ocho cifras a cada lado del punto
    copia(%addr(w) : meBuf + q : 8);
    w = %bitxor(w : u * 48);
    m = meNoCifras(w);
    if m <> 0 and %bitand(m : 128) = 0;
      k = %shr(%ceros(m) : 3);
      n = meValor8(w : k);
      d = q + k;
      c = b(d + 1);
      if c = 46;
        copia(%addr(w) : meBuf + d + 1 : 8);
        w = %bitxor(w : u * 48);
        m = meNoCifras(w);
        if m <> 0 and %bitand(m : 128) = 0;
          j = %shr(%ceros(m) : 3);
          d += j + 1;
          if %bitand(meCl(b(d + 1) + 1) : 5) <> 0;
            v = n * mePot(j + 1) + meValor8(w : j);
            v = v / mePot(j + 1);
            v = %si(menos : -v : v);
            return d;
          endif;
        endif;
      elseif %bitand(meCl(c + 1) : 5) <> 0;
        v = n;
        v = %si(menos : -v : v);
        return d;
      endif;
    endif;
    n = 0;
  endif;
  d = q;                                 // para contar cifras
  dow q < meTam;
    c = b(q + 1);
    if c >= 48 and c <= 57;
      n = n * 10 + c - 48;
    elseif c = 46 and p1 < 0;
      p1 = q;
    else;
      leave;
    endif;
    q += 1;
    if q - d > 18;
      return -1;
    endif;
  enddo;
  d = q - d;
  if p1 >= 0;
    d -= 1;
  endif;
  if d < 1;
    return -1;
  endif;
  if q < meTam;
    if %bitand(meCl(c + 1) : 5) = 0;
      return -1;
    endif;
  endif;
  v = n;
  if p1 >= 0;
    v = v / mePot(q - p1);
  endif;
  if menos;
    v = -v;
  endif;
  return q;
end-proc;

// De 64 letras, un bit en cada blanco y otro en lo que no es una cifra
dcl-proc meMapaNum inline;
  dcl-pi *n;
    pB pointer value;
    r  uns(20);
    l  uns(20);
  end-pi;
  dcl-s b  uns(3) dim(64) based(pB);
  dcl-s x  uns(3) dim(64);
  dcl-s y  uns(3) dim(64);
  dcl-s i  int(20);
  dcl-s c  uns(3);
  dcl-s d  uns(3);
  for i = 1 to 64 junto;
    c = b(i);
    d = c - 48;
    y(i) = %si(d > 9 : 1 : 0);
    d = c - 9;
    d = %bitand(%si(d < 5 : 1 : 0) : %si(d <> 2 : 1 : 0));
    x(i) = %bitor(d : %bitor(%si(c = 32 : 1 : 0) : %si(c = 0 : 1 : 0)));
  endfor;
  r = meBits(%addr(x));
  l = meBits(%addr(y));
end-proc;

// ------------------------------------------------------------------ segunda vuelta

dcl-proc meMueve;            // Td
  dcl-pi *n;
    pC pointer value;
    x  float(8) value;
    y  float(8) value;
  end-pi;
  dcl-s pF pointer;
  dcl-s r  float(8) dim(64) based(pF);
  pF = pC + 384;
  r(11) = r(11) + x * r(7) + y * r(9);
  r(12) = r(12) + x * r(8) + y * r(10);
  copia(pF : pF + 48 : 48);
end-proc;

// Los tramos se los reparten los hilos. Siguiente trozo del tramo t, o 0
dcl-proc meOtroTrozo;
  dcl-pi *n int(10);
    t int(10) value;
  end-pi;
  dcl-s k int(10) inz(0);
  cierreEcha(%addr(meCierre));
  // tras un fallo se sigue con lo de antes: el primero tiene que salir siempre el mismo, los repartan como los repartan
  if meTSig(t) < meTFin(t);
    if meMal < 0 or meIni(meTSig(t)) < meMal;
      k = meTSig(t);
      meTSig(t) = k + 1;
    endif;
  endif;
  cierreQuita(%addr(meCierre));
  return k;
end-proc;

dcl-proc meOtroTramo;        // un tramo sin hilo, o la mitad de lo que le queda al que mas. 0 si no hay
  dcl-pi *n int(10);
  end-pi;
  dcl-s t int(10) inz(0);
  dcl-s i int(10);
  dcl-s q int(10) inz(0);
  cierreEcha(%addr(meCierre));
  for i = 1 to meNT;
    if not meTHilo(i);
      t = i;
      leave;
    elseif meTFin(i) - meTSig(i) > q;
      q = meTFin(i) - meTSig(i);
      t = i;
    endif;
  endfor;
  if t > 0 and meTHilo(%max(t : 1));
    if meNT >= meTopeT;
      t = 0;
    else;
      meNT += 1;
      meTFin(meNT) = meTFin(t);
      meTSig(meNT) = meTSig(t) + %div(q : 2);
      meTFin(t) = meTSig(meNT);
      meTIni(meNT) = meTSig(meNT);
      t = meNT;
    endif;
  endif;
  if t > 0;
    meTHilo(t) = *on;
  endif;
  cierreQuita(%addr(meCierre));
  return t;
end-proc;

// Pinta los trozos que le tocan al tramo t, de seguido y en una capa; lo que sale se apunta en el primero. Devuelve
// -1, o donde empieza lo que no se sabe pintar.
dcl-proc meTramo;
  dcl-pi *n int(20);
    pC pointer value;
    t  int(10) value;
  end-pi;
  dcl-s k    int(10);                    // trozo de ahora
  dcl-s pri  int(10);                    // y el primero
  dcl-s pI   pointer;
  dcl-s pF   pointer;
  dcl-s pE   pointer;
  dcl-s b    uns(3) dim(1) based(meBuf);
  dcl-s p    pointer dim(16) based(pC);
  dcl-s z    int(20) dim(32) based(pI);
  dcl-s r    float(8) dim(64) based(pF);
  dcl-s e    float(8) dim(NE) based(pE);
  dcl-s num  float(8) dim(66);
  dcl-s n    int(10) inz(0);
  dcl-s i    int(20);
  dcl-s fin  int(20);
  dcl-s c    int(10);
  dcl-s cl   int(20);
  dcl-s op   int(20) inz(-1);
  dcl-s cam  int(20) inz(-1);            // comienzo del camino
  dcl-s seg  int(20) inz(0);             // operador de un camino que se pinta segun se lee, o 0
  dcl-s txt  int(20) inz(0);             // comienzo del BT
  dcl-s lar  int(10) inz(0);             // caminos largos ya pasados
  dcl-s cx   float(8) inz(0);
  dcl-s cy   float(8) inz(0);
  dcl-s x0   float(8) inz(0);
  dcl-s y0   float(8) inz(0);
  dcl-s cerrado ind inz(*off);
  dcl-s lista int(20) inz(-1);
  dcl-s dentro ind inz(*off);
  dcl-s caIni int(20) inz(-1);
  dcl-s caFin int(20) inz(-1);
  dcl-s nomIni int(20) inz(0);
  dcl-s nomFin int(20) inz(0);
  dcl-s fuIni int(20) inz(0);
  dcl-s fuFin int(20) inz(0);
  dcl-s fuIdx int(10) inz(0);
  dcl-s csIni int(20) inz(0);            // ultimo espacio de color de cs, y cual es
  dcl-s csFin int(20) inz(0);
  dcl-s espac float(8);
  dcl-s base int(10);
  dcl-s j    int(10);
  dcl-s q    int(20);
  dcl-s bien ind inz(*on);
  dcl-s mapa int(20) inz(-64);           // de donde son los mapas
  dcl-s blancos uns(20) inz(0);
  dcl-s nocif uns(20) inz(0);
  dcl-s w    uns(20);
  dcl-s v    float(8);
  dcl-s signo int(20);
  dcl-s punto int(20);
  dcl-s ceros8 uns(20) inz(3472328296227680304);     // ocho veces 48
  pI = pC + 128;
  pF = pC + 384;
  pri = meOtroTrozo(t);
  if pri = 0;
    return -1;
  endif;
  k = pri;
  i = ancho;
  p(P_CAPA) = reservaCeros(i * alto : 16);
  meCapa(k) = p(P_CAPA);
  if p(P_EST0) = *null;
    p(P_EST0) = reserva(meNivMax * 512);
  endif;
  if p(P_CAPA) = *null or p(P_EST0) = *null;
    return meIni(k);
  endif;
  copia(p(P_EST0) : meEst(k) : meNiv(k) * 512);
  z(I_NIV) = meNiv(k);
  z(I_CY0) = alto;
  z(I_CY1) = 0;
  p(P_EST) = p(P_EST0) + (meNiv(k) - 1) * 512;
  pE = p(P_EST);
  z(I_N) = 0;
  p(P_ORD) = pC + 896;
  copia(p(P_ORD) : %addr(meOrdNada) : 128);
  i = meIni(k);
  fin = meFin(k);
  if meAb(k);
    cam = i;
    seg = meOpAb(k);
  endif;
  dow bien;
    if i >= fin;                         // el trozo siguiente, como si fuera el mismo
      j = meOtroTrozo(t);
      if j = 0;
        leave;
      endif;
      k = j;
      fin = meFin(k);
      lar = 0;
      iter;
    endif;
    // Lo corriente, numeros entre blancos: donde empieza y acaba cada uno se sabe por los mapas, sin esperar a haber leido
    // el de antes
    if i >= mapa + 64 and i + 80 <= meTam;
      mapa = i;
      meMapaNum(meBuf + i : blancos : nocif);
    endif;
    if i < mapa + 64;
      w = %shr(%bitnot(blancos) : i - mapa);
      if w = 0;
        i = mapa + 64;
        iter;
      endif;
      i += %ceros(w);
      if i >= fin;
        iter;
      endif;
      c = b(i + 1);
      if meCl(c + 1) = 2 and not dentro and n < 64;
        w = %shr(blancos : i - mapa);
        if w = 0 and mapa < i and i + 80 <= meTam;
          mapa = i;
          meMapaNum(meBuf + i : blancos : nocif);
          w = blancos;
        endif;
        if w <> 0;
          q = %ceros(w);                 // letras del numero
          w = %bitand(%shr(nocif : i - mapa) : %shl(fzUno : q) - 1);
          signo = %si(c = 45 or c = 43 : 1 : 0);
          w = %bitand(w : %bitnot(signo));
          punto = q;
          if w <> 0;
            punto = %ceros(w);
          endif;
          if punto - signo >= 1 and punto - signo <= 7 and q - punto <> 1 and q - punto <= 8 and %bitand(w : w - 1) = 0;
            if w = 0 or b(i + punto + 1) = 46;
              v = meValor8(%bitxor(fzLee8(meBuf + i + signo) : ceros8) : punto - signo);
              if w <> 0;
                j = q - punto;
                v = v * mePot(j) + meValor8(%bitxor(fzLee8(meBuf + i + punto + 1) : ceros8) : j - 1);
                v = v / mePot(j);
              endif;
              n += 1;
              num(n) = %si(c = 45 : -v : v);
              if op < 0;
                op = i;
              endif;
              i += q;
              iter;
            endif;
          endif;
        endif;
      endif;
    endif;
    c = b(i + 1);
    cl = meCl(c + 1);
    if cl = 1;
      i += 1;
      if i < fin;
        if b(i + 1) = c;                 // van seguidos: quiza sean miles
          i = saltaIguales(meBuf : i : fin);
        endif;
      endif;
      iter;
    endif;
    if op < 0;
      op = i;
    endif;
    if cl = 2;
      if dentro;                         // lo de una lista se vuelve a leer en TJ
        dow i < fin and meCl(b(%min(i : meTam - 1) + 1) + 1) = 2;
          i += 1;
        enddo;
      else;
        n += 1;
        bien = n < 65;
        if bien;
          i = meNumero(i : num(n));
          bien = i >= 0;
        endif;
      endif;
      iter;
    elseif cl = 4;
      if c = 47;
        nomIni = i;
        i += 1;
        dow i < fin and %bitand(meCl(b(%min(i : meTam - 1) + 1) + 1) : 5) = 0;
          i += 1;
        enddo;
        nomFin = i;
      elseif c = 60 and b(%min(i + 2 : meTam)) = 60;
        i = meDicc(i);
        bien = i >= 0;
      elseif c = 40 or c = 60;
        if not dentro;
          caIni = i;
        endif;
        i = meCadena(i);
        bien = i >= 0;
        caFin = i;
      elseif c = 37;
        dow i < fin and b(i + 1) <> 10 and b(i + 1) <> 13;
          i += 1;
        enddo;
        if n = 0 and op = i;
          op = -1;
        endif;
      else;
        i += 1;
        if c = 91;
          lista = i;
          dentro = *on;
        else;
          dentro = *off;
        endif;
      endif;
      iter;
    endif;
    j = 0;
    if i + 1 < meTam;
      j = %bitand(meCl(b(i + 2) + 1) : 5);
    endif;
    if j <> 0;
      cl = c;                            // lo normal: una letra
      i += 1;
    else;
      q = i;                             // por referencia va q: asi i puede estar siempre en un registro
      cl = mePalabra(q);
      i = q;
    endif;
    if cl = c_l and n >= 2;
      if cerrado;
        bien = mePunto(pC : x0 : y0 : 1);
        cerrado = *off;
      endif;
      cx = num(n - 1);
      cy = num(n);
      bien = bien and mePunto(pC : cx : cy : 2);
    elseif cl = c_m and n >= 2 or cl = c_re and n >= 4;
      if cam < 0;                        // empieza un camino: cual lo pinta, si es largo?
        cam = op;
        seg = 0;
        if op = meAbre(k);
          seg = meOpFin(k);
        elseif lar < meNLar(k);
          if meLar((k - 1) * 128 + 2 * lar + 1) = op;
            seg = meLar((k - 1) * 128 + 2 * lar + 2);
            lar += 1;
          endif;
        endif;
        if seg <> 0;
          copia(p(P_ORD) : %addr(meOrdNada) : 128);
        endif;
        z(I_N) = 0;
      elseif seg <> 0 and z(I_N) > 0;    // el subcamino de antes ya esta entero
        bien = meSubcamino(pC : seg);
        z(I_N) = 0;
      endif;
      cerrado = *off;
      if cl = c_m;
        cx = num(n - 1);
        cy = num(n);
        x0 = cx;
        y0 = cy;
        bien = bien and mePunto(pC : cx : cy : 1);
      else;
        x0 = num(n - 3);
        y0 = num(n - 2);
        cx = x0;
        cy = y0;
        bien = bien and mePunto(pC : x0 : y0 : 1) and mePunto(pC : x0 + num(n - 1) : y0 : 2)
               and mePunto(pC : x0 + num(n - 1) : y0 + num(n) : 2) and mePunto(pC : x0 : y0 + num(n) : 2)
               and mePunto(pC : x0 : y0 : 3);
        cerrado = *on;
      endif;
    elseif cl = c_h;
      if not cerrado;
        bien = mePunto(pC : x0 : y0 : 3);
        cx = x0;
        cy = y0;
        cerrado = *on;
      endif;
    elseif cl = c_c and n >= 6 or (cl = c_v or cl = c_y) and n >= 4;
      if cerrado;
        bien = mePunto(pC : x0 : y0 : 1);
        cerrado = *off;
      endif;
      if cl = c_c;
        bien = bien and meCurva(pC : cx : cy : num(n - 5) : num(n - 4) : num(n - 3) : num(n - 2) : num(n - 1) : num(n));
      elseif cl = c_v;
        bien = bien and meCurva(pC : cx : cy : cx : cy : num(n - 3) : num(n - 2) : num(n - 1) : num(n));
      else;
        bien = bien and meCurva(pC : cx : cy : num(n - 3) : num(n - 2) : num(n - 1) : num(n) : num(n - 1) : num(n));
      endif;
      cx = num(n - 1);
      cy = num(n);
    elseif cl = c_f or cl = c_Smay or cl = c_Fmay or cl = c_fast or cl = c_s or cl = c_Bmay or cl = c_Bmayast
           or cl = c_b or cl = c_bast or cl = c_n;
      if (cl = c_s or cl = c_b or cl = c_bast) and not cerrado;
        bien = mePunto(pC : x0 : y0 : 3);
      endif;
      if seg <> 0;
        if z(I_N) > 0;
          bien = bien and meSubcamino(pC : seg);
        endif;
        if meAb(pri) and meA(pri) = *null;   // era el que venia abierto: se guarda para juntarlo
          meA(pri) = p(P_ACUM);
          p(P_ACUM) = *null;
          copia(%addr(meOrdA) + (pri - 1) * 128 : p(P_ORD) : 128);
          if meA(pri) = *null;
            meA(pri) = reservaCeros(1 : 1);
            bien = *off;
          endif;
        elseif cl = c_Smay or cl = c_s;
          mePintaAcum(pC : G_TRAZ);
        elseif cl <> c_n;
          mePintaAcum(pC : G_RELL);
        endif;
      elseif cl <> c_n;
        if cl <> c_Smay and cl <> c_s;
          bien = bien and meRellena(pC : cl = c_fast or cl = c_Bmayast or cl = c_bast : cl = c_f or cl = c_Fmay or cl = c_fast);
        endif;
        if cl <> c_f and cl <> c_Fmay and cl <> c_fast;
          if cl <> c_Smay and cl <> c_s and (e(G_TRAZ + C_ALFA) < 1 or meModo <> 0 or meSua <> *null);
            bien = *off;                 // relleno y trazo son un solo objeto (pintaJuntos)
          endif;
          bien = bien and meTraza(pC);
        endif;
      endif;
      if bien;
        cam = -1;
      endif;
      seg = 0;
      z(I_N) = 0;
      cerrado = *off;

    // --- texto
    elseif cl = c_Tmayd and n >= 2;
      meMueve(pC : num(n - 1) : num(n));
    elseif cl = c_Tmayj;
      bien = caIni >= 0;
      if bien;
        bien = meTexto(pC : caIni : caFin);
      endif;
    elseif cl = c_TmayJmay;
      bien = lista >= 0;
      if bien;
        bien = meListaTexto(pC : lista);
      endif;
    elseif cl = c_BmayTmay;
      txt = op;
      for j = 1 to 12;
        r(j) = 0;
      endfor;
      r(1) = 1;
      r(4) = 1;
      r(7) = 1;
      r(10) = 1;
    elseif cl = c_EmayTmay;
      txt = -1;
    elseif cl = c_Tmayf and n >= 1;
      e(G_TFS) = num(n);
      if fuFin = 0 or not meIgual(nomIni : nomFin : fuIni : fuFin);
        fuIdx = 0;
        for j = 1 to meNFu;
          if meIgual(nomIni : nomFin : meFuIni(j) : meFuFin(j));
            fuIdx = meFuIdx(j);
          endif;
        endfor;
        fuIni = nomIni;
        fuFin = nomFin;
      endif;
      e(G_TF) = fuIdx;
    elseif cl = c_Tmaym and n >= 6;
      copia(pF : %addr(num(n - 5)) : 48);
      copia(pF + 48 : pF : 48);
    elseif cl = c_Tmayast;
      meMueve(pC : 0 : -e(G_TL));
    elseif cl = c_TmayDmay and n >= 2;
      e(G_TL) = -num(n);
      meMueve(pC : num(n - 1) : num(n));
    elseif cl = c_comilla;
      meMueve(pC : 0 : -e(G_TL));
      bien = caIni >= 0;
      if bien;
        bien = meTexto(pC : caIni : caFin);
      endif;

    // --- estado
    elseif cl = c_q;
      bien = z(I_NIV) < meNivMax;
      if bien;
        copia(pE + 512 : pE : 512);
        pE += 512;
        z(I_NIV) = z(I_NIV) + 1;
      endif;
    elseif cl = c_Qmay;
      if z(I_NIV) > meSuelo;
        pE -= 512;
        z(I_NIV) = z(I_NIV) - 1;
      endif;
    elseif cl = c_cm and n >= 6;
      multiplica(%addr(num(n - 5)) : pE : pE);
    elseif cl = c_cs and csFin > 0 and meIgual(nomIni : nomFin : csIni : csFin);
      e(G_RELL + C_ESP) = espac;
      e(G_RELL + C_PAT) = -1;
      e(G_RELL + 1) = 0;
      e(G_RELL + 2) = 0;
      e(G_RELL + 3) = 0;
    else;
      bien = meEstado(pE : cl : %addr(num) : n : nomIni : nomFin);
      if cl = c_cs and bien;
        csIni = nomIni;
        csFin = nomFin;
        espac = e(G_RELL + C_ESP);
      endif;
    endif;
    p(P_EST) = pE;
    if bien;
      op = -1;
    endif;
    n = 0;
    nomIni = 0;
    nomFin = 0;
    caIni = -1;
    lista = -1;
    dentro = *off;
  enddo;
  if not bien;                           // desde el principio de lo que no se puede dejar a medias
    if cam >= 0;
      return cam;
    elseif txt > 0;
      return txt;
    endif;
    return %max(op : meIni(pri));
  endif;
  if cam >= 0;                           // queda abierto
    if z(I_N) > 0;
      if not meSubcamino(pC : seg);
        return cam;
      endif;
    endif;
    if meAb(pri) and meA(pri) = *null;   // y venia abierto de antes: todo el tramo es un cacho del camino
      meA(pri) = p(P_ACUM);
      copia(%addr(meOrdA) + (pri - 1) * 128 : p(P_ORD) : 128);
    else;
      meZ(pri) = p(P_ACUM);
      copia(%addr(meOrdZ) + (pri - 1) * 128 : p(P_ORD) : 128);
    endif;
    p(P_ACUM) = *null;
  endif;
  meCapY0(pri) = z(I_CY0);
  meCapY1(pri) = z(I_CY1);
  return -1;
end-proc;

dcl-proc meSubcamino;        // el subcamino que hay, de un camino que pintara «op»
  dcl-pi *n ind;
    pC pointer value;
    op int(20) value;
  end-pi;
  dcl-s pI pointer;
  dcl-s z  int(20) dim(32) based(pI);
  pI = pC + 128;
  if op = c_f or op = c_Fmay or op = c_fast;
    return meRellenaSub(pC : 1 : z(I_N));
  elseif op = c_Smay or op = c_s;
    return meTrazaSub(pC : 1 : z(I_N));
  endif;
  return op = c_n;
end-proc;

// Operadores de estado que valen igual en cualquier hilo, sobre el estado pE. *off si no es uno
dcl-proc meEstado;
  dcl-pi *n ind;
    pE  pointer value;
    cl  int(20) value;
    pN  pointer value;       // operandos
    n   int(10) value;
    nomIni int(20) value;
    nomFin int(20) value;
  end-pi;
  dcl-s e    float(8) dim(NE) based(pE);
  dcl-s num  float(8) dim(66) based(pN);
  dcl-s base int(10);
  dcl-s i    int(10);
  dcl-s nc   int(10);
  if cl = c_ri or cl = c_i or meMarca(cl);
    return *on;
  elseif cl = c_cs or cl = c_CmaySmay;
    base = %si(cl = c_cs : G_RELL : G_TRAZ);
    e(base + C_ESP) = espacioNombre(meBuf : nomIni : nomFin);
    e(base + C_PAT) = -1;
    e(base + 1) = 0;
    e(base + 2) = 0;
    e(base + 3) = 0;
    return e(base + C_ESP) = E_RGB or e(base + C_ESP) = E_GRIS;
  elseif cl = c_d;
    e(G_NGUION) = 0;                     // solo llegan aqui los de lista vacia
    if n > 0;
      e(G_FASE) = num(n);
    endif;
    return n > 0;
  elseif n < 1;
    return *off;
  elseif cl = c_rg or cl = c_g or cl = c_sc or cl = c_scn or cl = c_RmayGmay or cl = c_Gmay or cl = c_SmayCmay
         or cl = c_SmayCmayNmay;
    base = %si(cl = c_rg or cl = c_g or cl = c_sc or cl = c_scn : G_RELL : G_TRAZ);
    if cl = c_rg or cl = c_RmayGmay;
      e(base + C_ESP) = E_RGB;
    elseif cl = c_g or cl = c_Gmay;
      e(base + C_ESP) = E_GRIS;
    endif;
    e(base + C_PAT) = -1;
    nc = %si(e(base + C_ESP) = E_RGB : 3 : %si(e(base + C_ESP) = E_GRIS : 1 : 99));
    if n < nc or n > 32;
      return *off;
    endif;
    for i = 1 to 3;                      // como ponColor(): cuentan los primeros
      e(base + i) = entre(num(%si(nc = 3 : i : 1)) : 0 : 1);
    endfor;
    return *on;
  elseif cl = c_w;
    e(G_GROSOR) = %abs(num(n));
  elseif cl = c_Jmay;
    e(G_REMATE) = entre(num(n) : 0 : 3);
  elseif cl = c_j;
    e(G_UNION) = num(n);
  elseif cl = c_Mmay;
    e(G_INGLETE) = num(n);
  elseif cl = c_Tmayc;
    e(G_TC) = num(n);
  elseif cl = c_Tmayw;
    e(G_TW) = num(n);
  elseif cl = c_Tmayz;
    e(G_TZ) = num(n) / 100;
  elseif cl = c_TmayLmay;
    e(G_TL) = num(n);
  elseif cl = c_TmayDmay;                // solo desde meAplica
    e(G_TL) = -num(n);
  elseif cl = c_Tmays;
    e(G_TS) = num(n);
  else;
    return *off;
  endif;
  return *on;
end-proc;

dcl-proc mePintores;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s pC  pointer;
  dcl-s t   int(10);
  dcl-s mal int(20);
  pC = meNuevoCtx();
  if pC = *null;
    return *null;
  endif;
  dow *on;
    t = meOtroTramo();
    if t = 0;
      leave;
    endif;
    mal = meTramo(pC : t);
    if mal >= 0;
      meFalla(mal);
    endif;
    // el tramo siguiente, con contexto nuevo: si queda algo de este, lo que se sabe pintar depende del reparto
    meQuitaCtx(pC);
    pC = meNuevoCtx();
    if pC = *null;
      return *null;
    endif;
  enddo;
  meQuitaCtx(pC);
  return *null;
end-proc;

// Deja un trozo por tramo: el primero, con lo que hay que saber de todos los suyos
dcl-proc meFunde;
  dcl-s k  int(10);
  dcl-s i  int(10);
  dcl-s j  int(10);
  dcl-s n  int(10) inz(0);
  dcl-s cab ind;
  for k = 1 to meN;
    cab = *off;                          // empieza un tramo?
    for i = 1 to meNT;
      if meTIni(i) = k and meTFin(i) > k;
        cab = *on;
      endif;
    endfor;
    if cab;
      n += 1;
      if n < k;
        meIni(n) = meIni(k);
        meAb(n) = meAb(k);
        mePrim(n) = mePrim(k);
        libera(meEst(n));
        meEst(n) = meEst(k);
        meEst(k) = *null;
        meNiv(n) = meNiv(k);
        meCapa(n) = meCapa(k);
        meA(n) = meA(k);
        meZ(n) = meZ(k);
        meCapa(k) = *null;
        meA(k) = *null;
        meZ(k) = *null;
        meCapY0(n) = meCapY0(k);
        meCapY1(n) = meCapY1(k);
        copia(%addr(meOrdA) + (n - 1) * 128 : %addr(meOrdA) + (k - 1) * 128 : 128);
        copia(%addr(meOrdZ) + (n - 1) * 128 : %addr(meOrdZ) + (k - 1) * 128 : 128);
        meAbre(n) = meAbre(k);
      endif;
    else;                                // sigue el de antes. El camino abierto, donde empezo de verdad
      if meAbre(k) < 0 or mePrim(k) <> 0 or meAbre(n) < 0;
        meAbre(n) = meAbre(k);
      endif;
      if mePrim(n) = 0;
        mePrim(n) = mePrim(k);
      endif;
    endif;
    meFin(n) = meFin(k);
  endfor;
  meN = n;
end-proc;

// ------------------------------------------------------------------ juntar

// Pone una fila de cobertura en incrementos sobre la capa activa, con el color del estado del trozo k, y la deja a cero
dcl-proc meFilaAcum;
  dcl-pi *n;
    pV pointer value;
    y  int(20) value;
    k  int(10) value;
  end-pi;
  dcl-s pE pointer;
  dcl-s pD pointer;
  dcl-s v  float(4) dim(1) based(pV);
  dcl-s e  float(8) dim(NE) based(pE);
  dcl-s d  float(4) dim(1) based(pD);
  dcl-s x  int(20);
  dcl-s c  int(10);
  dcl-s su float(4) dim(1) based(meSua);
  dcl-s base int(10);
  dcl-s s  float(4) inz(0);
  dcl-s f  float(4);
  pE = meEst(k) + (meNiv(k) - 1) * 512;
  base = G_RELL;
  if mePrim(k) = c_Smay or mePrim(k) = c_s;
    base = G_TRAZ;
  endif;
  pD = pCapa + y * ancho * 16;
  if mePrim(k) <> c_n and y >= e(G_REC + 2) and y < e(G_REC + 4);
    for x = 0 to ancho - 1;
      s += v(x + 1);
      f = %si(s < 0 : -s : s);
      if f > ME_NADA and x >= e(G_REC + 1) and x < e(G_REC + 3);
        f = %min(f : 1) * e(base + C_ALFA);
        if meSua <> *null;
          f = f * su(y * ancho + x + 1);
        endif;
        for c = 1 to 3;
          if meModo = 1;                 // aqui, directamente sobre lo de debajo
            d(x * 4 + c) = d(x * 4 + c) * (1 - f * (1 - e(base + c)));
          else;
            d(x * 4 + c) = d(x * 4 + c) * (1 - f * %si(meModo = 2 : e(base + c) : 1)) + e(base + c) * f;
          endif;
        endfor;
        d(x * 4 + 4) = d(x * 4 + 4) * (1 - f) + f;
      endif;
    endfor;
  endif;
  for x = 1 to ancho + 2;
    v(x) = 0;
  endfor;
end-proc;

dcl-proc meSumaFila;         // a = a + b
  dcl-pi *n;
    pA pointer value;
    pB pointer value;
    y  int(20) value;
  end-pi;
  dcl-s a float(4) dim(1) based(pA);
  dcl-s b float(4) dim(1) based(pB);
  dcl-s x int(20);
  if pB = *null;
    return;
  endif;
  pB += y * (ancho + 2) * 4;
  for x = 1 to ancho + 2;
    a(x) = a(x) + b(x);
  endfor;
end-proc;

dcl-proc meJuntan;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s pO pointer;
  dcl-s pD pointer;
  dcl-s pV pointer;
  dcl-s o  float(4) dim(1) based(pO);
  dcl-s d  float(4) dim(1) based(pD);
  dcl-s y  int(20);
  dcl-s x  int(20);
  dcl-s c  int(10);
  dcl-s k  int(10);
  dcl-s f  float(4);
  pV = reservaCeros(ancho + 2 : 4);
  if pV = *null;
    return *null;
  endif;
  dow *on;
    y = meCoge(1);
    if y >= alto;
      leave;
    endif;
    liVale(pCapa : %int(y) : 0 : ancho);
    pD = pCapa + y * ancho * 16;
    for k = 1 to meN;
      if meAb(k);
        meSumaFila(pV : meA(k) : y);
        if mePrim(k) <> 0;
          meFilaAcum(pV : y : k);
        endif;
      endif;
      if meCapa(k) <> *null and y >= meCapY0(k) and y < meCapY1(k);
        pO = meCapa(k) + y * ancho * 16;
        for x = 0 to ancho - 1;
          f = 1 - o(x * 4 + 4);
          if meModo > 0;
            for c = 1 to 3;
              d(x * 4 + c) = d(x * 4 + c) * (1 - o(x * 4 + c)) + %si(meModo = 1 : 0 : o(x * 4 + c));
            endfor;
            d(x * 4 + 4) = d(x * 4 + 4) * f + o(x * 4 + 4);
            iter;
          endif;
          for c = 1 to 4;
            d(x * 4 + c) = d(x * 4 + c) * f + o(x * 4 + c);
          endfor;
        endfor;
      endif;
      meSumaFila(pV : meZ(k) : y);
    endfor;
  enddo;
  libera(pV);
  return *null;
end-proc;

// ------------------------------------------------------------------ el que reparte

// Un cambio de estado de la primera vuelta, sobre el estado de verdad. *off si algo no va
dcl-proc meAplica;
  dcl-pi *n ind;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s b   uns(3) dim(1) based(meBuf);
  dcl-s num float(8) dim(66);
  dcl-s n   int(10) inz(0);
  dcl-s i   int(20);
  dcl-s c   int(10);
  dcl-s cl  int(20);
  dcl-s j   int(10);
  dcl-s nomIni int(20) inz(0);
  dcl-s nomFin int(20) inz(0);
  i = ini;
  dow i < fin;
    c = b(i + 1);
    cl = meCl(c + 1);
    if cl = 2;
      n += 1;
      if n > 64;
        return *off;
      endif;
      i = meNumero(i : num(n));
      if i < 0;
        return *off;
      endif;
    elseif cl = 4 and c = 47;
      nomIni = i;
      i += 1;
      dow i < fin and %bitand(meCl(b(%min(i : meTam - 1) + 1) + 1) : 5) = 0;
        i += 1;
      enddo;
      nomFin = i;
    elseif cl = 4 and c = 37;
      dow i < fin and b(i + 1) <> 10 and b(i + 1) <> 13;
        i += 1;
      enddo;
    elseif cl = 4 and c = 40;
      return *off;
    elseif cl <> 0;
      i += 1;
    else;
      cl = mePalabra(i);
      if cl = c_q;
        return apila();
      elseif cl = c_Qmay;
        if nivel > meSuelo;
          desapila();
        endif;
        return *on;
      elseif cl = c_cm;
        if n >= 6;
          multiplica(%addr(num(n - 5)) : %addr(g) : %addr(g));
        endif;
        return n >= 6;
      elseif cl = c_Tmayf;
        g(G_TF) = 0;
        for j = 1 to meNFu;
          if meIgual(nomIni : nomFin : meFuIni(j) : meFuFin(j));
            g(G_TF) = meFuIdx(j);
          endif;
        endfor;
        if n > 0;
          g(G_TFS) = num(n);
        endif;
        return n > 0;
      endif;
      return meEstado(pG : cl : %addr(num) : n : nomIni : nomFin);
    endif;
  enddo;
  return *off;
end-proc;

dcl-proc meLibera;
  dcl-s k int(10);
  dcl-s n int(20);
  n = ancho;
  n = n * alto;
  for k = 1 to ME_MAXT + 1;
    libera(meLis(k));
    libera(meEst(k));
    liberaLuego(meCapa(k) : n * 16);
    liberaLuego(meA(k) : n * 4);
    liberaLuego(meZ(k) : n * 4);
    meLis(k) = *null;
    meEst(k) = *null;
    meCapa(k) = *null;
    meA(k) = *null;
    meZ(k) = *null;
  endfor;
  libera(meCont);
  meCont = *null;
  meTu = *off;
end-proc;

// Prepara la primera vuelta de un contenido
dcl-proc meEmpieza;
  dcl-pi *n ind;
    pBuf pointer value;
    tam  int(20) value;
  end-pi;
  meBuf = pBuf;
  meTam = tam;
  meNFu = 0;
  meMal = -1;
  mePrepara();
  cierreInicia(%addr(meCierre) : *null);
  meCont = reservaCeros(8 : 8);
  return meCont <> *null;
end-proc;

// Parte el contenido desde pos en trozos, a partir del n. Buscar cada corte puede ser leer 64 KB: entre todos los hilos
dcl-s mePaDe  int(20);              // desde donde, cada cuanto y cuantos
dcl-s mePaso  int(20);
dcl-s mePaT   int(10);              // el primero, si los sitios son los de meTuA
dcl-s mePaN   int(20);
dcl-s mePaQ   int(20) dim(513);     // los cortes y su operador
dcl-s mePaOp  int(20) dim(513);
dcl-proc meCortan;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  dcl-s k int(20);
  dcl-s i int(20);
  dow *on;
    k = meCoge(1);
    if k > mePaN;
      leave;
    endif;
    i = 0;
    mePaQ(k) = meCorta(%si(meTu : meTuA(mePaT + %int(k) - 1) : mePaDe + mePaso * (k - 1)) : i);
    mePaOp(k) = i;
  enddo;
  return *null;
end-proc;

dcl-proc meParte;
  dcl-pi *n;
    pos int(20) value;
    n   int(10) value;
  end-pi;
  dcl-s cont int(20) dim(8) based(meCont);
  dcl-s q int(20);
  dcl-s k int(10);
  mePaN = %min(%min(48 * numHilos : ME_MAXT) - n + 1 : %div(meTam - pos : 262144) + 1);
  mePaT = n;
  if meTu;
    mePaN = 1;
    dow n + mePaN <= ME_MAXT and meTuA(%int(%min(n + mePaN : ME_MAXT))) < meTam;
      mePaN += 1;
    enddo;
  endif;
  mePaDe = pos;
  mePaso = %div(meTam - pos : mePaN);
  for k = 1 to %int(mePaN);
    mePaQ(k) = -1;
  endfor;
  cont(1) = 2;
  enHilos(%paddr(meCortan) : %int(%min(%min(numHilos : 64) : %div(mePaN : 8) + 1)) : meCont);
  meN = n;
  meIni(n) = pos;
  for k = 2 to %int(mePaN);
    q = mePaQ(k);
    if q > meIni(meN) + 65536 and q < meTam;
      meFin(meN) = q;
      meN += 1;
      meIni(meN) = q;
      meTipo(meN) = mePaOp(k);
    endif;
  endfor;
  meFin(meN) = meTam;
end-proc;

// El principio de un contenido lo pinta el interprete, de corrido; mientras, otros hilos van dando la primera
// vuelta a lo demas. El trozo 1 queda para cuando se sepa donde empieza.
dcl-c ME_ADEL 4194304;      // bytes de contenido para que compense
dcl-s meIds   int(20) dim(64);
dcl-s meHay   int(10);       // hilos en ello
dcl-proc meAdelanta;
  dcl-pi *n;
    pBuf pointer value;
    tam  int(20) value;
  end-pi;
  dcl-s cont int(20) dim(8) based(meCont);
  dcl-s q    int(20);
  dcl-s i    int(20);
  if tam < ME_ADEL or numHilos < 2 or meHay > 0;
    return;
  elseif not meEmpieza(pBuf : tam);
    return;
  endif;
  q = meCorta(262144 : i);
  if q >= 0;
    meParte(q : 2);
    meTipo(2) = i;
    cont(1) = 2;
    dow meHay < %min(numHilos : 64);
      if hiloCrear(%addr(meIds(meHay + 1)) : %paddr(meMirones) : meCont) <> 0;
        leave;
      endif;
      meHay += 1;
    enddo;
  endif;
  if meHay = 0;
    meLibera();
  endif;
end-proc;

// Si el contenido se esta descomprimiendo entre hilos (flatepar.rpgle), la primera vuelta la van dando ellos mismos segun sale:
// cada trozo, en cuanto esta entero, que aun anda por la cache. Aqui solo vale lo que no ha tenido que mirar mas alla de su
// final; en cuanto uno no sale asi, de ahi en adelante se mira despues, con todo el contenido. Los sitios donde se parte se
// saben desde el principio, y son los mismos si ya habia salido todo: que el dibujo no dependa de quien llegue antes.
dcl-c ME_TUMAX 448;          // trozos como mucho; pasados estos, cada vez mas largos
dcl-s meTu     ind;          // se esta en ello, o ya se ha hecho
dcl-s meTuSig  int(10);      // el siguiente trozo
dcl-s meTuA    int(20) dim(513);    // donde se busca el comienzo de cada uno
dcl-s meTuVez  ind;          // con este contenido ya se ha empezado una vez
dcl-s meTuPara ind;          // ya no se miran mas

dcl-proc meTuEmpieza;        // pos: donde va a empezar menudo()
  dcl-pi *n;
    pBuf pointer value;
    pos  int(20) value;
  end-pi;
  dcl-s t int(20);
  dcl-s k int(10);
  if meHay > 0 or meTu or meTuVez or pBuf <> %si(fpVivo : fpTodo : tubBuf);
    return;
  endif;
  meTuVez = *on;
  t = fpHueco + fpN * 4;      // lo que saldra, a ojo: que los trozos sean siempre los mismos
  if t - pos < ME_ADEL or not meEmpieza(pBuf : pos);
    return;
  endif;
  t = %max(262144 : %div(t - pos : %min(48 * numHilos : ME_TUMAX)));
  for k = 1 to ME_MAXT;
    meTuA(k) = pos;
    if k >= ME_TUMAX and %rem(k : 16) = 0;
      t *= 2;
    endif;
    pos += t;
  endfor;
  meTuSig = 1;
  meTuPara = *off;
  if not fpVivo;
    meTu = *on;
    return;
  endif;
  cierreEcha(%addr(fpCierre));
  meTu = *on;
  fpAvisa();
  cierreQuita(%addr(fpCierre));
end-proc;

dcl-proc meTuCoge;           // un trozo que ya se pueda mirar, o 0. Con fpCierre echado
  dcl-pi *n int(10);
  end-pi;
  dcl-s k int(10);
  if meTuPara or meTuSig >= ME_MAXT;
    return 0;
  elseif fpHueco + fpHay < meTuA(meTuSig + 1) + 131072;
    return 0;
  endif;
  meTam = %max(meTam : fpHueco + fpHay);
  k = meTuSig;
  meTuSig += 1;
  return k;
end-proc;

dcl-proc meTuMira;
  dcl-pi *n;
    k int(10) value;
  end-pi;
  dcl-s a  int(20);
  dcl-s z  int(20);
  dcl-s op int(20) inz(0);
  a = meTuA(k);
  if k > 1;
    a = meCorta(a : op);
  endif;
  meTipo(k) = op;
  z = meCorta(meTuA(k + 1) : op);
  meQue(k) = 2;
  meIni(k) = a;
  meFin(k) = z;
  if a >= 0 and z > a;
    meMiraUna(k);
  endif;
  if meQue(k) <> 0 or meFin(k) <> z;
    meQue(k) = 2;
    meTuPara = *on;
  endif;
end-proc;

dcl-proc meEspera;
  dow meHay > 0;
    hiloEsperar(meIds(meHay) : *null);
    meHay -= 1;
  enddo;
end-proc;

// ¿El operador que acaba en z es un Q que vuelve a un nivel con otro recorte u otra mascara, o cierra uno aplazado?
dcl-proc meQuitaRec;
  dcl-pi *n ind;
    z int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(meBuf);
  if b(z) <> 81 or nivel <= meSuelo or nivel < 2;
    return *off;
  endif;
  if pRecorte(nivel - 1) <> pRecorte(nivel) or pSuave(nivel - 1) <> pSuave(nivel);
    return *on;
  endif;
  return apN > 0 and apNivel(%max(apN : 1)) >= nivel;
end-proc;

// Pinta lo que pueda del contenido desde pos hasta tam y deja pos detras. *off si no ha pintado nada; entonces
// deja en meMal donde empieza lo que no sabe pintar (o -1).
dcl-proc mePinta;
  dcl-pi *n ind;
    pBuf     pointer value;
    tam      int(20) value;
    pos      int(20);
    recursos int(20) value;
    suelo    int(10) value;
  end-pi;
  dcl-s pL   pointer;
  dcl-s cont int(20) dim(8) based(meCont);
  dcl-s l    int(20) dim(1) based(pL);
  dcl-s guarda1 pointer;
  dcl-s nivA int(10);
  dcl-s k    int(10);
  dcl-s i    int(20);
  dcl-s q    int(20);
  dcl-s t    int(20);
  dcl-s hilos int(10);
  dcl-s bien ind inz(*on);
  dcl-s ord  float(8) dim(16);
  dcl-s adel ind;
  dcl-s mab int(10) inz(0);
  dcl-s man int(10) inz(0);
  dcl-s corta int(20) inz(-1);
  adel = meHay > 0;
  meEspera();
  if meTu and (pBuf <> meBuf or pos <> meTuA(1) or fpVivo);
    meLibera();
  endif;
  if not adel;
    meCapasDe(recursos : pBuf : tam);
  endif;
  if adel and (tam <> meTam or pos >= meIni(2));
    meLibera();
    adel = *off;
  endif;
  if meTu;
    meTam = tam;
  elseif not adel and not meEmpieza(pBuf : tam);
    return *off;
  endif;
  meSuelo = suelo;
  hilos = %int(%min(numHilos : 64));

  // --- partir y mirar
  q = ancho;
  meTopeT = %int(%min(ME_CAPAS : %div(2147483648 : q * alto * 16 + 1)));      // 2 GB de capas, como mucho
  if tam - pos < 262144 or meTopeT < 2;
    meLibera();
    return *off;
  endif;
  if adel;                               // lo demas ya esta mirado
    meIni(1) = pos;
    meFin(1) = meIni(2);
    meMira(1);
  else;
    k = 1;
    q = pos;
    if meTu;                             // lo que ya se ha mirado mientras salia
      dow k < meTuSig and meQue(%int(k)) = 0;
        q = meFin(k);
        k += 1;
      enddo;
      if k > 1;
        meCorta(meTuA(k) : t);
      endif;
    endif;
    meParte(q : k);
    meTipo(k) = t;
    cont(1) = k;
    enHilos(%paddr(meMirones) : %int(%min(hilos : meN - k + 1)) : meCont);
  endif;
  meTipo(1) = 0;
  if cont(1) <= meN;
    meLibera();
    return *off;
  endif;

  // --- hasta donde llega lo que se sabe hacer
  for k = 1 to meN;
    if meQue(k) = 3 or (k > 1 and meTipo(k) <> c_m and meTipo(k) <> c_re and meAbre(%max(k - 1 : 1)) >= 0);
      meLibera();                        // los trozos no encajan
      return *off;
    elseif meQue(k) <> 0;
      meN = k;
      leave;
    endif;
  endfor;
  dow meN > 0 and (meQue(%max(meN : 1)) = 2 or (meQue(%max(meN : 1)) = 0 and meAbre(%max(meN : 1)) >= 0));
    if meQue(meN) = 2;                   // no puede ni empezar: se quita, y al anterior, su camino abierto
      meN -= 1;
    else;
      meFin(meN) = meAbre(meN);
      if meFin(meN) = meIni(meN);
        meQue(meN) = 2;
      else;
        meMira(meN);
        if meQue(meN) = 0;
          meQue(meN) = 1;
        endif;
      endif;
    endif;
  enddo;
  if meN < 1;
    meLibera();
    return *off;
  endif;
  if meFin(meN) - pos < %div(ME_MIN : 4);
    meLibera();
    return *off;
  endif;

  // --- estado con el que empieza cada trozo
  for k = 1 to meNFu;
    meFuIdx(k) = 0;                      // no la de otra vez
    if meFuIni(k) < meFin(meN);
      meFuIdx(k) = fuenteDe(recurso(recursos : '/Font' : pBuf : meFuIni(k) : meFuFin(k)));
      if grave();
        meLibera();
        return *on;                      // la pagina ya no tiene arreglo
      endif;
      if pError <> *null;                // no se sabe leer: su texto, por el camino general, que lo salta
        perdona();
        meFuIdx(k) = 0;
      endif;
    endif;
  endfor;
  nivA = nivel;
  meNivMax = 0;
  guarda1 = reserva(nivel * 512);
  bien = guarda1 <> *null;
  if bien;
    copia(guarda1 : %addr(estados) : nivel * 512);
  endif;
  for k = 1 to meN;
    if bien;
      meNiv(k) = nivel;
      meNivMax = %max(meNivMax : nivel + ME_NIV);
      meEst(k) = reserva(nivel * 512);
      bien = meEst(k) <> *null;
    endif;
    if bien;
      copia(meEst(k) : %addr(estados) : nivel * 512);
      pL = meLis(k);
      for i = 0 to meNLis(k) - 1;
        if meQuitaRec(l(2 * i + 2));
          corta = l(2 * i + 1);
          leave;
        endif;
        if not meAplica(l(2 * i + 1) : l(2 * i + 2));
          bien = *off;
          leave;
        endif;
      endfor;
    endif;
    if corta >= 0;
      leave;
    endif;
  endfor;
  bien = bien and nivel >= 1 and pError = *null;
  if bien and corta >= 0;                // ahi cambia el recorte: hasta ese Q
    meN = k;
    meFin(k) = corta;
    if corta > meIni(k);
      meMira(k);
    endif;
    if corta <= meIni(k) or meQue(k) = 2;
      meN = k - 1;
    else;
      meQue(k) = 1;
      bien = meFin(k) = corta;
    endif;
    if bien;
      bien = meN > 0 and corta - pos >= %div(ME_MIN : 4);
    endif;
  endif;

  // --- que operador pinta los caminos que pasan de un trozo a otro
  q = 0;
  for k = meN downto 1;
    meOpFin(k) = q;
    meAb(k) = *off;
    if k > 1;
      meAb(k) = meAbre(%max(k - 1 : 1)) >= 0;
    endif;
    if mePrim(k) <> 0;
      q = mePrim(k);
    endif;
    meOpAb(k) = q;
  endfor;

  // --- pintar
  if bien;
    meNT = %min(%min(hilos : meN) : meTopeT);
    for k = 1 to meNT;
      meTIni(k) = %div((k - 1) * meN : meNT) + 1;
      meTSig(k) = meTIni(k);
      meTFin(k) = %div(k * meN : meNT) + 1;
      meTHilo(k) = *off;
    endfor;
    enHilos(%paddr(mePintores) : hilos : meCont);
    bien = meMal < 0;
    for k = 1 to meNT;
      bien = bien and meTSig(k) = meTFin(k);
    endfor;
  endif;
  if bien;
    for k = 1 to meN;                    // las marcas, antes de que se junten los trozos
      mab = %min(mab : man + meMarB(k));
      man += meMarN(k);
    endfor;
    meFunde();
  endif;
  if bien;                               // los cachos de un mismo camino no se pueden pisar
    for k = 1 to meN;
      if meAb(k);
        if bien and not meUneOrden(%addr(ord) : %addr(meOrdA) + (k - 1) * 128);
          bien = *off;
          meMal = i;
        endif;
      endif;
      if meAbre(k) >= 0 and (not meAb(k) or mePrim(k) <> 0);
        copia(%addr(ord) : %addr(meOrdZ) + (k - 1) * 128 : 128);
        i = meAbre(k);
      endif;
    endfor;
  endif;
  if bien;
    franjasVuelca();                     // los trazos que esperaban van debajo
    colaVuelca();
    cont(1) = 0;
    enHilos(%paddr(meJuntan) : hilos : meCont);
    bien = cont(1) >= alto;
  endif;
  if bien;
    pos = meFin(meN);
    meMaB = mab;
    meMaN = man;
  elseif guarda1 <> *null;               // como si no hubiera pasado nada
    nivel = nivA;
    copia(%addr(estados) : guarda1 : nivel * 512);
    pG = %addr(estados) + (nivel - 1) * 512;
  endif;
  libera(guarda1);
  meLibera();
  return bien;
end-proc;

// Con el estado de ahora, se podria pintar por aqui?
dcl-proc menudoVale;
  dcl-pi *n ind;
    suelo int(10) value;
  end-pi;
  if meFallos > 3 or numHilos < 2 or oculto > 0 or sinColor or capaKo
     or g(G_RELL + C_PAT) >= 0 or g(G_TRAZ + C_PAT) >= 0 or g(G_FUSION) > 2
     or (g(G_FUSION) = 1 and (pCapa <> liCapa or liVacio = 0)) or (g(G_FUSION) <> 0 and fondoPara = pCapa)
     or nivel > 512 or nivel < suelo       // cada trozo copia todos los niveles
     or (g(G_FUSION) > 1 and not papelTapa and not papelAparte);     // que lo mire papelMira
    return *off;
  endif;
  return pRecorte(nivel) = *null or apDueno() > 0;
end-proc;

// Lo llama el interprete entre operador y operador, sin camino ni texto a medias. Devuelve desde donde merece la
// pena volver a llamarlo.
dcl-proc menudo;
  dcl-pi *n int(20);
    pBuf     pointer value;
    tam      int(20) value;
    pos      int(20);
    recursos int(20) value;
    suelo    int(10) value;
  end-pi;
  dcl-s hasta int(20);
  dcl-s antes int(20);
  if meHay > 0 and pBuf <> meBuf;        // un formulario del principio: que no estorbe
    return pos + 65536;
  endif;
  if tam - pos < ME_MIN or not menudoVale(suelo);
    return pos + 65536;
  endif;
  if pRecorte(nivel) <> *null;
    if not apAplaza();
      return pos + 65536;
    endif;
  endif;
  meMaB = 0;
  meMaN = 0;
  meModo = %int(g(G_FUSION));
  meSua = pSuave(nivel);
  hasta = tam;
  antes = pos;
  if tubDic >= 0;
    meCapasDe(recursos : *null : 0);
    meTuEmpieza(pBuf : pos);
  endif;
  dow meFallos < 3 and hasta - pos >= ME_MIN;
    if mePinta(pBuf : hasta : pos : recursos : suelo);
      if hasta < tam;
        return hasta + 1;                // lo que no se sabe pintar, que lo haga el general
      endif;
      if pos - antes > %div(tam - antes : 8);
        meSalto = 65536;
      else;
        meSalto = meSalto * 2;
      endif;
      return pos + meSalto;
    endif;
    if meMal < 0;
      meSalto = meSalto * 2;
      return pos + meSalto;
    endif;
    meFallos += 1;
    hasta = meMal;
  enddo;
  return hasta + 1;
end-proc;
