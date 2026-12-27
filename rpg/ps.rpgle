**FREE
// Fiuu-Boom: funciones PostScript (tipo 4).
//
// Camino general: un interprete por tandas de pixeles que admite todos los operadores.
// Ruta rapida: se ejecuta la funcion en simbolico y, mientras su estado sean dos enteros
// (x, y) que se renuevan por turnos con
//        x = (x + a*y*y + b*y + c) mod p      o      x = (x + f(y)) o (x xor f(y)), 12 bits o los que sean
// cada renovacion es una «ronda», que se calcula con aritmetica entera exacta. Se reconoce
// por el algebra, no por como este escrita, y solo si las cotas demuestran que nada se
// desborda. Lo de antes y lo de despues de las rondas lo hace el interprete general; y si
// no se reconocen rondas, lo hace todo.

dcl-c TANDA   1024;
dcl-c BYTESV  8192;     // una tanda en float(8)
dcl-c PS_LOTE 4096;     // pixeles que hacen juntos las rondas, como mucho (SO_LOTE tandas)
dcl-c MAXPILA 100;
dcl-c MAXLLAVES 200;    // una dentro de otra
dcl-c MAXIFS  32;       // if a medias, uno dentro de otro, por tandas; con mas, punto a punto, que no guarda pilas
dcl-c PS_TIPOS 128;     // sitio de los tipos de una pila: el que sigue a los suyos cuenta los if a medias

dcl-c O_ENT     1;
dcl-c O_REAL    2;
dcl-c O_BOOL    3;
dcl-c O_LLAVE   4;      // val = posicion de su cierre
dcl-c O_CIERRA  5;
dcl-c O_DUP     11;     // desde aqui, en el orden de psClave
dcl-c O_MUL     12;
dcl-c O_ADD     13;
dcl-c O_ROLL    14;
dcl-c O_MOD     15;
dcl-c O_AND     16;
dcl-c O_XOR     17;
dcl-c O_EXCH    18;
dcl-c O_INDEX   19;
dcl-c O_COPY    20;
dcl-c O_SUB     21;
dcl-c O_NEG     22;
dcl-c O_POP     23;
dcl-c O_IF      24;
dcl-c O_IFELSE  25;
dcl-c O_DIV     26;
dcl-c O_IDIV    27;
dcl-c O_CVI     28;
dcl-c O_CVR     29;
dcl-c O_LT      30;
dcl-c O_LE      31;
dcl-c O_GT      32;
dcl-c O_GE      33;
dcl-c O_EQ      34;
dcl-c O_NE      35;
dcl-c O_NOT     36;
dcl-c O_OR      37;
dcl-c O_ABS     38;
dcl-c O_SQRT    39;
dcl-c O_SIN     40;
dcl-c O_COS     41;
dcl-c O_ATAN    42;
dcl-c O_EXP     43;
dcl-c O_LN      44;
dcl-c O_LOG     45;
dcl-c O_FLOOR   46;
dcl-c O_CEIL    47;
dcl-c O_ROUND   48;
dcl-c O_TRUNC   49;
dcl-c O_SHIFT   50;
dcl-c O_TRUE    51;
dcl-c O_FALSE   52;
dcl-c NUMOPS    42;

dcl-s psClave int(20) dim(NUMOPS);
dcl-s pOp     pointer;          // programa: codigo y valor de cada paso
dcl-s pVal    pointer;
dcl-s nOps    int(10);

// Rondas reconocidas: las hace todas el tramo [psIni, psFin) del programa
dcl-s nRondas int(10);
dcl-s psIni   int(10);
dcl-s psFin   int(10);
dcl-s pDest   pointer;          // 1 o 2: que variable cambia
dcl-s pTipo   pointer;          // 0: mod p; 1: suma binaria; 2: xor binario
dcl-s pCoefA    pointer;
dcl-s pCoefB    pointer;
dcl-s pCoefC    pointer;
dcl-s pMod    pointer;
dcl-s nSalida int(10);          // pila al acabar: que variable hay en cada sitio
dcl-s vSalida int(10) dim(MAXPILA);

dcl-proc clave;
  dcl-pi *n int(20);
    texto pointer value options(*string);
  end-pi;
  dcl-s t uns(3) dim(1) based(texto);
  dcl-s r int(20) inz(0);
  dcl-s i int(10) inz(1);
  dow t(i) <> 0;
    r = r * 256 + t(i);
    i += 1;
  enddo;
  return r;
end-proc;

// Bloques de trabajo del tamano de una pila, que se reusan: pedirlos y soltarlos en cada tanda desde todos los
// hilos es lento. Hay tantos como llegaron a hacer falta a la vez.
dcl-c BLOQUE   1048576;         // MAXPILA * BYTESV y algo mas
dcl-s blqCierre int(20) dim(16);
dcl-s blqLibre pointer;         // el primero libre; cada uno guarda delante el siguiente

dcl-proc tomaBloque;
  dcl-pi *n pointer;
  end-pi;
  dcl-s p   pointer;
  dcl-s sig pointer dim(1) based(p);
  cierreEcha(%addr(blqCierre));
  p = blqLibre;
  if p <> *null;
    blqLibre = sig(1);
  endif;
  cierreQuita(%addr(blqCierre));
  if p = *null;
    p = reserva(BLOQUE);
  endif;
  return p;
end-proc;

dcl-proc dejaBloque;
  dcl-pi *n;
    p pointer value;
  end-pi;
  dcl-s sig pointer dim(1) based(p);
  if p = *null;
    return;
  endif;
  cierreEcha(%addr(blqCierre));
  sig(1) = blqLibre;
  blqLibre = p;
  cierreQuita(%addr(blqCierre));
end-proc;

dcl-proc psPrepara;
  cierreInicia(%addr(blqCierre) : *null);
  psClave(1) = clave('dup');
  psClave(2) = clave('mul');
  psClave(3) = clave('add');
  psClave(4) = clave('roll');
  psClave(5) = clave('mod');
  psClave(6) = clave('and');
  psClave(7) = clave('xor');
  psClave(8) = clave('exch');
  psClave(9) = clave('index');
  psClave(10) = clave('copy');
  psClave(11) = clave('sub');
  psClave(12) = clave('neg');
  psClave(13) = clave('pop');
  psClave(14) = clave('if');
  psClave(15) = clave('ifelse');
  psClave(16) = clave('div');
  psClave(17) = clave('idiv');
  psClave(18) = clave('cvi');
  psClave(19) = clave('cvr');
  psClave(20) = clave('lt');
  psClave(21) = clave('le');
  psClave(22) = clave('gt');
  psClave(23) = clave('ge');
  psClave(24) = clave('eq');
  psClave(25) = clave('ne');
  psClave(26) = clave('not');
  psClave(27) = clave('or');
  psClave(28) = clave('abs');
  psClave(29) = clave('sqrt');
  psClave(30) = clave('sin');
  psClave(31) = clave('cos');
  psClave(32) = clave('atan');
  psClave(33) = clave('exp');
  psClave(34) = clave('ln');
  psClave(35) = clave('log');
  psClave(36) = clave('floor');
  psClave(37) = clave('ceiling');
  psClave(38) = clave('round');
  psClave(39) = clave('truncate');
  psClave(40) = clave('bitshift');
  psClave(41) = clave('true');
  psClave(42) = clave('false');
  psReparte();
end-proc;

// Tabla de claves: 512 sitios, y el siguiente si esta ocupado
dcl-s psSitio int(10) dim(512);

dcl-proc psHueco inline;
  dcl-pi *n int(10);
    cl int(20) value;
  end-pi;
  dcl-s x uns(20);
  x = cl;
  return %shr(x * 11400714819323198485 : 55);
end-proc;

dcl-proc psReparte;
  dcl-s i int(10);
  dcl-s h int(10);
  for i = 1 to NUMOPS;
    h = psHueco(psClave(i));
    dow psSitio(h + 1) > 0;
      h = %bitand(h + 1 : 511);
    enddo;
    psSitio(h + 1) = i;
  endfor;
end-proc;

dcl-proc psBusca;               // numero del operador con esa clave; 0 si no hay
  dcl-pi *n int(10);
    cl int(20) value;
  end-pi;
  dcl-s h int(10);
  h = psHueco(cl);
  dow psSitio(h + 1) > 0;
    if psClave(psSitio(h + 1)) = cl;
      return psSitio(h + 1);
    endif;
    h = %bitand(h + 1 : 511);
  enddo;
  return 0;
end-proc;

// Una funcion larga suele ser unas pocas lineas repetidas miles de veces. Las ultimas lineas distintas que empiezan
// y acaban fuera de toda llave se guardan, y si el texto que sigue es otra vez una de ellas, se copian sus pasos.
dcl-c MAXLIN  64;
dcl-s lnTexto int(20) dim(MAXLIN);      // donde empieza, cuanto mide, su primer paso y cuantos son
dcl-s lnLargo int(20) dim(MAXLIN);
dcl-s lnPaso  int(10) dim(MAXLIN);
dcl-s lnPasos int(10) dim(MAXLIN);
dcl-s lnNum   int(10) dim(MAXLIN);      // que linea distinta es, contando desde 1
dcl-s lnHay   int(10);
dcl-s lnToca  int(10);
dcl-s lnTotal int(10);
// Y las primeras lineas del programa, para el analisis de bucle.rpgle: que linea es, su primer paso y cuantos son
dcl-c MAXREN  32768;
dcl-s reNum   int(10) dim(MAXREN);
dcl-s rePaso  int(10) dim(MAXREN);
dcl-s rePasos int(10) dim(MAXREN);
dcl-s nRen    int(10);
// Los pasos de una linea repetida no se copian hasta que alguien los vaya a leer (psPon): si se reconoce el bucle, casi
// ninguno hace falta
dcl-s reDe    int(10) dim(MAXREN);      // paso del que se copian, o 0 si ya estan puestos
dcl-s rePend  int(10);                  // cuantas lineas estan sin poner

dcl-pr buscaLetra pointer extproc('memchr');
  p     pointer value;
  letra int(10) value;
  bytes int(20) value;
end-pr;

dcl-proc apuntaLinea;
  dcl-pi *n;
    num  int(10) value;
    paso int(10) value;
    pasos int(10) value;
  end-pi;
  if nRen < MAXREN;
    nRen += 1;
    reNum(nRen) = num;
    rePaso(nRen) = paso;
    rePasos(nRen) = pasos;
    reDe(nRen) = 0;
  endif;
end-proc;

// Copia los n pasos que empiezan en o a partir de d
dcl-proc psCopia;
  dcl-pi *n;
    o int(10) value;
    d int(10) value;
    n int(10) value;
  end-pi;
  dcl-s op   int(10) dim(1) based(pOp);
  dcl-s val  float(8) dim(1) based(pVal);
  dcl-s i    int(10);
  for i = 0 to n - 1;
    op(d + i) = op(o + i);
    val(d + i) = %si(op(o + i) = O_LLAVE : val(o + i) + (d - o) : val(o + i));
  endfor;
end-proc;

// Que los pasos [a, b) esten puestos
dcl-proc psPon;
  dcl-pi *n;
    a int(10) value;
    b int(10) value;
  end-pi;
  dcl-s i  int(10) inz(1);
  dcl-s z  int(10);
  dcl-s k  int(10);
  if rePend = 0;
    return;
  endif;
  z = nRen + 1;                         // la primera linea que acaba despues de a
  dow i < z;
    k = %div(i + z : 2);
    if rePaso(k) + rePasos(k) <= a;
      i = k + 1;
    else;
      z = k;
    endif;
  enddo;
  dow i <= nRen;
    if rePaso(i) >= b;
      leave;
    endif;
    if reDe(i) > 0;
      psCopia(reDe(i) : rePaso(i) : rePasos(i));
      reDe(i) = 0;
      rePend -= 1;
    endif;
    i += 1;
  enddo;
end-proc;

// La linea que empieza en pos, y las que la siguen, mientras sean de las guardadas. Mueve pos y apunta sus pasos.
dcl-proc psRepite;
  dcl-pi *n;
    pBuf pointer value;
    n    int(20) value;
    pPos int(20);
    dejar ind value;                    // copiar los pasos se deja para psPon
  end-pi;
  dcl-s k    int(10) inz(1);
  dcl-s q    int(10);
  dcl-s pFin pointer inz(*null);
  dcl-s largo int(20);
  dow k <= lnHay;
    if k = 1;
      pFin = buscaLetra(pBuf + pPos : 10 : n - pPos);
      if pFin = *null;
        return;
      endif;
      largo = pFin - (pBuf + pPos) + 1;
    endif;
    if lnLargo(k) <> largo;             // casi siempre es una sola linea; las de varias se leen de nuevo y ya esta
      k += 1;
      iter;
    endif;
    if iguales(pBuf + pPos : pBuf + lnTexto(k) : lnLargo(k)) <> 0;
      k += 1;
      iter;
    endif;
    q = nOps;
    nOps = q + lnPasos(k);
    apuntaLinea(lnNum(k) : q + 1 : lnPasos(k));
    if dejar and lnPasos(k) > 0 and rePaso(nRen) = q + 1;      // si no cabia en la lista, se copian ya
      reDe(nRen) = lnPaso(k);
      rePend += 1;
    else;
      psCopia(lnPaso(k) : q + 1 : lnPasos(k));
    endif;
    pPos = pPos + lnLargo(k);
    k = 1;
  enddo;
end-proc;

// Lee de un tiron las palabras y los numeros cortos que haya desde pos, y apunta sus pasos. Se para, sin
// tocarlo, delante de lo que no sea eso (llaves, comentarios, cosas raras), que es cosa de pieza. Con porLineas,
// tambien detras de cada fin de linea.
dcl-proc psCorre;
  dcl-pi *n;
    pBuf pointer value;
    n    int(20) value;
    pPos int(20);
    porLineas ind value;
    pCuantos int(10);           // los pasos apuntados: nOps, o los de un trozo
  end-pi;
  dcl-s b    uns(3) dim(1) based(pBuf);
  dcl-s op   int(10) dim(1) based(pOp);
  dcl-s val  float(8) dim(1) based(pVal);
  dcl-s pos  int(20);
  dcl-s i    int(20);
  dcl-s c    int(10);
  dcl-s cl   int(20);
  dcl-s k    int(10);
  dcl-s q    int(10);
  dcl-s neg  ind;
  dcl-s esc  int(20);
  dcl-s x    float(8);
  dcl-s d    float(8);
  dcl-s cuantos int(10);
  pos = pPos;
  cuantos = pCuantos;
  dow pos < n - 24;                     // ninguna de estas piezas pasa de 20 letras
    c = b(pos + 1);
    if c = 32 or c = 10 or c = 13;
      pos += 1;
      if c = 10 and porLineas;
        leave;
      endif;
      iter;
    endif;
    i = pos;
    if c >= 97 and c <= 122;
      cl = 0;
      dow c >= 97 and c <= 122 and i - pos < 8;
        cl = %shl(cl : 8) + c;
        i += 1;
        c = b(i + 1);
      enddo;
      if c <> 32 and c <> 10 and c <> 13 and c <> 123 and c <> 125;
        leave;
      endif;
      k = psBusca(cl);
      if k = 0 or 10 + k = O_TRUE or 10 + k = O_FALSE;
        leave;
      endif;
      cuantos += 1;
      op(cuantos) = 10 + k;
      val(cuantos) = 0;
    elseif c = 45 or (c >= 48 and c <= 57);
      neg = c = 45;
      if neg;
        i += 1;
        c = b(i + 1);
      endif;
      cl = 0;
      q = 0;
      k = O_ENT;
      esc = 1;
      dow q < 15 and ((c >= 48 and c <= 57) or (c = 46 and k = O_ENT));
        if c = 46;
          k = O_REAL;
        else;
          cl = cl * 10 + (c - 48);
          q += 1;
          if k = O_REAL;
            esc = esc * 10;
          endif;
        endif;
        i += 1;
        c = b(i + 1);
      enddo;
      if q = 0 or (c <> 32 and c <> 10 and c <> 13 and c <> 123 and c <> 125) or (k = O_ENT and q > 9);
        leave;
      endif;
      x = cl;
      if k = O_REAL;
        d = esc;
        x = x / d;
      endif;
      if neg;
        x = -x;
        if k = O_ENT;
          x = x + 0.0;                  // -0 es 0
        endif;
      endif;
      cuantos += 1;
      op(cuantos) = k;
      val(cuantos) = x;
    else;
      leave;
    endif;
    pos = i;
  enddo;
  pCuantos = cuantos;
  pPos = pos;
end-proc;

dcl-proc psTira;                        // un programa a medio compilar
  libera(pOp);
  libera(pVal);
  pOp = *null;
  pVal = *null;
end-proc;

// Pasa el texto a pasos. El programa util queda entre 1 y nOps, sin las llaves de fuera.
dcl-proc psCompila;
  dcl-pi *n ind;
    pBuf pointer value;
    n    int(20) value;
    dejar ind value;                    // quien llama se ocupa de psPon antes de leer cada paso
  end-pi;
  dcl-s b      uns(3) dim(1) based(pBuf);
  dcl-s op     int(10) dim(1) based(pOp);
  dcl-s val    float(8) dim(1) based(pVal);
  dcl-s abre   int(10) dim(MAXLLAVES);
  dcl-s prof   int(10) inz(0);
  dcl-s linea0 int(20);                 // donde empezo la linea, y su primer paso
  dcl-s paso0  int(10);
  dcl-s pos    int(20) inz(0);
  dcl-s i      int(20);
  dcl-s cl     int(20);
  dcl-s k      int(10);
  dcl-s t      int(10);
  if n > 400000000;
    falla('~funcion PostScript demasiado grande');
    return *off;
  endif;
  pOp = reserva((n + 4) * 4);
  pVal = reserva((n + 4) * 8);
  if pOp = *null or pVal = *null;
    falla('no hay memoria para la funcion');
    return *off;
  endif;
  nOps = 0;
  if pieza(pBuf : n : pos) <> T_ABREP;
    falla('~la funcion no empieza por {');
    psTira();
    return *off;
  endif;
  lnHay = 0;
  lnTotal = 0;
  nRen = 0;
  rePend = 0;
  lnToca = 1;
  linea0 = -1;
  psTrozos(pBuf : n : pos);
  dow *on;
    cl = pos;
    psCorre(pBuf : n : pos : prof = 0 : nOps);
    if pos > cl and b(pos) = 10 and prof = 0;
      if linea0 >= 0 and nOps >= paso0 and pos - linea0 < 100000;
        lnTexto(lnToca) = linea0;
        lnLargo(lnToca) = pos - linea0;
        lnPaso(lnToca) = paso0;
        lnPasos(lnToca) = nOps + 1 - paso0;
        lnTotal += 1;
        lnNum(lnToca) = lnTotal;
        apuntaLinea(lnTotal : paso0 : nOps + 1 - paso0);
        lnHay = %max(lnHay : lnToca);
        lnToca = %rem(lnToca : MAXLIN) + 1;
      endif;
      psRepite(pBuf : n : pos : dejar);
      linea0 = pos;
      paso0 = nOps + 1;
      iter;
    endif;
    t = pieza(pBuf : n : pos);
    if t = T_CIERRAP and prof = 0;
      return *on;
    endif;
    nOps += 1;
    val(nOps) = 0;
    if t = T_NUMERO;
      op(nOps) = O_REAL;
      if tkEnt and tkNum >= -2147483648.0 and tkNum <= 2147483647.0;
        op(nOps) = O_ENT;
        tkNum = tkNum + 0.0;            // -0 es 0
      endif;
      val(nOps) = tkNum;
    elseif t = T_PALABRA and tkFin - tkIni <= 8;
      cl = 0;
      for i = tkIni + 1 to tkFin;
        cl = cl * 256 + b(i);
      endfor;
      k = psBusca(cl);
      if k = 0;
        falla('~operador PostScript desconocido');
        psTira();
        return *off;
      endif;
      op(nOps) = 10 + k;
      if 10 + k = O_TRUE or 10 + k = O_FALSE;
        op(nOps) = O_BOOL;
        if 10 + k = O_TRUE;
          val(nOps) = 1;
        endif;
      endif;
    elseif t = T_ABREP and prof < MAXLLAVES;
      prof += 1;
      abre(prof) = nOps;
      op(nOps) = O_LLAVE;
    elseif t = T_CIERRAP;
      op(nOps) = O_CIERRA;
      val(abre(prof)) = nOps;
      prof -= 1;
    else;
      falla('~funcion PostScript mal escrita');
      psTira();
      return *off;
    endif;
  enddo;
  return *off;
end-proc;

// ------------------------------------------------------------------ ejecucion simbolica

dcl-c K_REAL 1;     // entrada sin convertir, con cotas
dcl-c K_INT  2;     // entrada ya entera, con cotas
dcl-c K_POLI 3;     // a*v*v + b*v + c, con v la variable sV (0 = constante)
dcl-c K_MEZ  4;     // lo mismo, sumado (sOp 1) o con xor (sOp 2) a la variable sX

dcl-s sK   int(10) dim(204);
dcl-s sA   int(20) dim(204);
dcl-s sB   int(20) dim(204);
dcl-s sC   int(20) dim(204);
dcl-s sV   int(10) dim(204);
dcl-s sVer int(10) dim(204);
dcl-s sX   int(10) dim(204);
dcl-s sXv  int(10) dim(204);
dcl-s sOp  int(10) dim(204);
dcl-s sMin float(8) dim(204);
dcl-s sMax float(8) dim(204);
dcl-s sN   int(10);
dcl-s vVer int(10) dim(2);      // version viva de cada variable
dcl-s vMax int(20) dim(2);      // cota superior de cada variable

dcl-proc sCopia;
  dcl-pi *n;
    a  int(10) value;
    de int(10) value;
  end-pi;
  sK(a) = sK(de);
  sA(a) = sA(de);
  sB(a) = sB(de);
  sC(a) = sC(de);
  sV(a) = sV(de);
  sVer(a) = sVer(de);
  sX(a) = sX(de);
  sXv(a) = sXv(de);
  sOp(a) = sOp(de);
  if sK(de) <= K_INT;
    sMin(a) = sMin(de);
    sMax(a) = sMax(de);
  endif;
end-proc;

dcl-proc sPoli;
  dcl-pi *n;
    i   int(10) value;
    v   int(10) value;
    b   int(20) value;
    c   int(20) value;
  end-pi;
  sK(i) = K_POLI;
  sA(i) = 0;
  sB(i) = b;
  sC(i) = c;
  sV(i) = v;
  sVer(i) = 0;
  if v > 0;
    sVer(i) = vVer(v);
  endif;
end-proc;

dcl-proc sEsCte;
  dcl-pi *n ind;
    i int(10) value;
  end-pi;
  return sK(i) = K_POLI and sV(i) = 0;
end-proc;

// Una variable sola, y viva
dcl-proc sEsVar;
  dcl-pi *n ind;
    i int(10) value;
  end-pi;
  if sK(i) <> K_POLI or sV(i) = 0;
    return *off;
  endif;
  return sA(i) = 0 and sB(i) = 1 and sC(i) = 0 and sVer(i) = vVer(sV(i));
end-proc;

dcl-proc sCabe;
  dcl-pi *n ind;
    x int(20) value;
  end-pi;
  return x > -2147483648 and x < 2147483648;
end-proc;

// i = i + d
dcl-proc sSuma;
  dcl-pi *n ind;
    i int(10) value;
    d int(10) value;
  end-pi;
  if sEsCte(d) and (sK(i) = K_POLI or (sK(i) = K_MEZ and sOp(i) = 1));
    sC(i) += sC(d);
    return sCabe(sC(i));
  endif;
  if sEsCte(i) and (sK(d) = K_POLI or (sK(d) = K_MEZ and sOp(d) = 1));
    sC(d) += sC(i);
    sCopia(i : d);
    return sCabe(sC(i));
  endif;
  if sK(i) <> K_POLI or sK(d) <> K_POLI;
    return *off;
  endif;
  if sV(i) = sV(d) and sVer(i) = sVer(d);
    sA(i) += sA(d);
    sB(i) += sB(d);
    sC(i) += sC(d);
    return sCabe(sA(i)) and sCabe(sB(i)) and sCabe(sC(i));
  endif;
  return sMezcla(i : d : 1);
end-proc;

// i = f + x, o f xor x, con x una variable sola y f de la otra
dcl-proc sMezcla;
  dcl-pi *n ind;
    i    int(10) value;
    d    int(10) value;
    como int(10) value;
  end-pi;
  dcl-s v int(10);
  if sK(i) <> K_POLI or sK(d) <> K_POLI or sV(i) = sV(d) or sV(i) = 0 or sV(d) = 0;
    return *off;
  endif;
  if sEsVar(d);
    v = sV(d);
  elseif sEsVar(i);
    v = sV(i);
    sCopia(i : d);
  else;
    return *off;
  endif;
  sK(i) = K_MEZ;
  sX(i) = v;
  sXv(i) = vVer(v);
  sOp(i) = como;
  return *on;
end-proc;

dcl-proc sProducto;
  dcl-pi *n ind;
    i int(10) value;
    d int(10) value;
  end-pi;
  dcl-s a int(20);
  dcl-s b int(20);
  dcl-s c int(20);
  if sK(i) <> K_POLI or sK(d) <> K_POLI;
    return *off;
  endif;
  if sV(i) <> 0 and sV(d) <> 0 and (sV(i) <> sV(d) or sVer(i) <> sVer(d));
    return *off;
  endif;
  if (sA(i) <> 0 and (sA(d) <> 0 or sB(d) <> 0)) or (sA(d) <> 0 and sB(i) <> 0);
    return *off;
  endif;
  // los factores caben en 31 bits: cada producto cabe en 63
  a = sB(i) * sB(d);
  if not sCabe(a) or not sCabe(sA(i) * sC(d)) or not sCabe(sC(i) * sA(d)) or not sCabe(sB(i) * sC(d))
     or not sCabe(sC(i) * sB(d)) or not sCabe(sC(i) * sC(d));
    return *off;
  endif;
  a = a + sA(i) * sC(d) + sC(i) * sA(d);
  b = sB(i) * sC(d) + sC(i) * sB(d);
  c = sC(i) * sC(d);
  if sV(i) = 0;
    sV(i) = sV(d);
    sVer(i) = sVer(d);
  endif;
  sA(i) = a;
  sB(i) = b;
  sC(i) = c;
  return sCabe(a) and sCabe(b);
end-proc;

// i = i mod m: si es una ronda que se sabe hacer exacta, la apunta
dcl-proc sRonda;
  dcl-pi *n ind;
    i int(10) value;
    m int(20) value;
  end-pi;
  dcl-s dest  int(10) dim(1) based(pDest);
  dcl-s tipo  int(10) dim(1) based(pTipo);
  dcl-s coA   int(10) dim(1) based(pCoefA);
  dcl-s coB   int(10) dim(1) based(pCoefB);
  dcl-s coC   int(10) dim(1) based(pCoefC);
  dcl-s mod   int(10) dim(1) based(pMod);
  dcl-s x     int(10);
  dcl-s y     int(10);
  dcl-s tope  int(20);
  dcl-s t     int(10);
  if sK(i) <> K_MEZ or m < 2;
    return *off;
  endif;
  x = sX(i);
  y = 3 - x;
  if sV(i) <> y or sVer(i) <> vVer(y) or sXv(i) <> vVer(x);
    return *off;
  endif;
  if sA(i) < 0 or sA(i) > 1 or sB(i) < 0 or sC(i) < 0;
    return *off;
  endif;
  // ningun valor intermedio se sale de los enteros de 32 bits de PostScript
  tope = sA(i) * vMax(y) * vMax(y) + sB(i) * vMax(y) + sC(i);
  if tope >= 1073741824;
    return *off;
  endif;
  if %bitand(m : m - 1) = 0;
    // binaria: los bits bajos no dependen de los altos, asi que basta con 16
    if m > 65536 or m <= vMax(x) or m <= vMax(y);
      return *off;
    endif;
    if nRondas > 0;
      if tipo(nRondas) <> 0 and mod(nRondas) <> m;
        return *off;
      endif;
    endif;
    t = sOp(i);
  else;
    // Barrett con 2**30: con estas cotas el cociente se queda corto en 1 como mucho
    if sOp(i) <> 1 or m < 2100 or m > 4096 or tope + vMax(x) >= 16777216;
      return *off;
    endif;
    t = 0;
  endif;
  nRondas += 1;
  dest(nRondas) = x;
  tipo(nRondas) = t;
  coA(nRondas) = sA(i);
  coB(nRondas) = sB(i);
  coC(nRondas) = sC(i);
  mod(nRondas) = m;
  vVer(x) += 1;
  vMax(x) = m - 1;
  sPoli(i : x : 1 : 0);
  return *on;
end-proc;

// roll sobre la pila simbolica
dcl-proc sGira;
  dcl-pi *n ind;
    n int(20) value;
    j int(20) value;
  end-pi;
  dcl-s i int(10);
  if n < 0 or n > sN;
    return *off;
  endif;
  if n < 2;
    return *on;
  endif;
  j = %rem(j : n);
  if j < 0;
    j += n;
  endif;
  if j = 1;                             // lo de casi siempre: uno sube o baja y los demas le hacen sitio
    sCopia(MAXPILA + 3 : sN);
    for i = sN downto sN - n + 2;
      sCopia(i : i - 1);
    endfor;
    sCopia(sN - n + 1 : MAXPILA + 3);
    return *on;
  elseif j = n - 1;
    sCopia(MAXPILA + 3 : sN - n + 1);
    for i = sN - n + 1 to sN - 1;
      sCopia(i : i + 1);
    endfor;
    sCopia(sN : MAXPILA + 3);
    return *on;
  endif;
  for i = 1 to n;
    sCopia(MAXPILA + 2 + i : sN - n + i);
  endfor;
  for i = 1 to n;
    sCopia(sN - n + 1 + %rem(i - 1 + j : n) : MAXPILA + 2 + i);
  endfor;
  return *on;
end-proc;

// Un paso simbolico. *off = esto no se sabe hacer (y ahi se acaba el tramo rapido)
dcl-proc sPaso;
  dcl-pi *n ind;
    o int(10) value;
    v float(8) value;
  end-pi;
  dcl-s i int(10);
  dcl-s n int(20);
  if o = O_ENT;
    if sN >= MAXPILA;
      return *off;
    endif;
    sN += 1;
    sPoli(sN : 0 : 0 : v);
    return sCabe(sC(sN));
  endif;
  if sN < 1;
    return *off;
  endif;
  if o = O_DUP;
    if sN >= MAXPILA;
      return *off;
    endif;
    sCopia(sN + 1 : sN);
    sN += 1;
    return *on;
  elseif o = O_POP;
    sN -= 1;
    return *on;
  elseif o = O_CVI;
    if sK(sN) = K_REAL;
      sK(sN) = K_INT;
    endif;
    return *on;
  elseif o = O_NEG;
    if sK(sN) <> K_POLI;
      return *off;
    endif;
    sA(sN) = -sA(sN);
    sB(sN) = -sB(sN);
    sC(sN) = -sC(sN);
    return *on;
  elseif o = O_INDEX or o = O_COPY;
    if not sEsCte(sN);
      return *off;
    endif;
    n = sC(sN);
    sN -= 1;
    if o = O_INDEX;
      if n < 0 or n >= sN;
        return *off;
      endif;
      sCopia(sN + 1 : sN - n);
      sN += 1;
      return *on;
    endif;
    if n < 0 or n > sN or sN + n > MAXPILA;
      return *off;
    endif;
    for i = 1 to n;
      sCopia(sN + i : sN - n + i);
    endfor;
    sN += n;
    return *on;
  endif;
  if sN < 2;
    return *off;
  endif;
  i = sN - 1;
  if o = O_EXCH;
    return sGira(2 : 1);
  elseif o = O_ROLL;
    if not sEsCte(sN) or not sEsCte(i);
      return *off;
    endif;
    n = sC(sN);
    sN -= 2;
    return sGira(sC(i) : n);
  endif;
  sN -= 1;
  if o = O_ADD;
    return sSuma(i : i + 1);
  elseif o = O_MUL;
    return sProducto(i : i + 1);
  elseif o = O_SUB;
    if not sEsCte(i + 1);
      return *off;
    endif;
    sC(i + 1) = -sC(i + 1);
    return sSuma(i : i + 1);
  elseif o = O_XOR;
    return sMezcla(i : i + 1 : 2);
  elseif o = O_MOD;
    if not sEsCte(i + 1);
      return *off;
    endif;
    return sRonda(i : sC(i + 1));
  elseif o = O_AND;
    if sEsCte(i);
      sGiraDos(i);
    endif;
    if not sEsCte(i + 1) or sC(i + 1) < 1;
      return *off;
    endif;
    if %bitand(sC(i + 1) : sC(i + 1) + 1) <> 0;
      return *off;
    endif;
    return sRonda(i : sC(i + 1) + 1);
  endif;
  return *off;
end-proc;

dcl-proc sGiraDos;
  dcl-pi *n;
    i int(10) value;
  end-pi;
  sCopia(MAXPILA + 3 : i);
  sCopia(i : i + 1);
  sCopia(i + 1 : MAXPILA + 3);
end-proc;

// Busca el tramo de rondas, con las cotas de las dos entradas (su /Domain)
dcl-proc psRondas;
  dcl-pi *n;
    pDom pointer value;
  end-pi;
  dcl-s dom     float(8) dim(4) based(pDom);
  dcl-s op      int(10) dim(1) based(pOp);
  dcl-s val     float(8) dim(1) based(pVal);
  dcl-s i       int(10);
  dcl-s k       int(10);
  dcl-s empieza ind inz(*off);
  dcl-s limpio  ind;
  dcl-s buenas  int(10) inz(0);
  dcl-s bytes   int(20);
  dcl-s puestos int(10) inz(0);         // pasos por los que ya ha pasado psPon
  nRondas = 0;
  psIni = 0;
  psFin = 0;
  bytes = (nOps + 2) * 4;
  pDest = reserva(bytes);
  pTipo = reserva(bytes);
  pCoefA = reserva(bytes);
  pCoefB = reserva(bytes);
  pCoefC = reserva(bytes);
  pMod = reserva(bytes);
  if pDest = *null or pTipo = *null or pCoefA = *null or pCoefB = *null or pCoefC = *null or pMod = *null;
    return;
  endif;
  sN = 2;
  for i = 1 to 2;
    sK(i) = K_REAL;
    sMin(i) = dom(2 * i - 1);
    sMax(i) = dom(2 * i);
  endfor;
  for i = 1 to nOps;
    if i > puestos;
      puestos = i + 4095;
      psPon(i : puestos + 1);
    endif;
    if not sPaso(op(i) : val(i));
      leave;
    endif;
    if not empieza;
      if sN = 2 and sK(1) = K_INT and sK(2) = K_INT;
        for k = 1 to 2;
          if sMin(k) < 0 or sMax(k) >= 65536;
            return;
          endif;
          vVer(k) = 0;
          vMax(k) = sMax(k);
        endfor;
        sPoli(1 : 1 : 1 : 0);
        sPoli(2 : 2 : 1 : 0);
        psIni = i + 1;
        empieza = *on;
      endif;
      iter;
    endif;
    // punto limpio: en la pila solo quedan variables vivas; aqui se puede volver al camino general
    if nRondas > buenas and sN <= 8;
      limpio = *on;
      for k = 1 to sN;
        if not sEsVar(k);
          limpio = *off;
          leave;
        endif;
      endfor;
      if limpio;
        buenas = nRondas;
        psFin = i + 1;
        nSalida = sN;
        for k = 1 to sN;
          vSalida(k) = sV(k);
        endfor;
      endif;
    endif;
  endfor;
  nRondas = buenas;
end-proc;

// Una ronda mod p. Dividir por p es multiplicar por 2**30 / p (cotas, en sRonda).
dcl-proc rondaPrimo;
  dcl-pi *n;
    pA pointer value;
    pB pointer value;
    ca uns(10) value;
    cb uns(10) value;
    k  uns(10) value;
    p  uns(10) value;
  end-pi;
  dcl-s a   uns(10) dim(TANDA) based(pA);
  dcl-s b   uns(10) dim(TANDA) based(pB);
  dcl-s i   int(10);
  dcl-s t   uns(10);
  dcl-s inv uns(10);
  inv = %div(1073741824 : p);
  if cb = 0;
    for i = 1 to TANDA;
      t = a(i) + b(i) * b(i) * ca + k;
      t = t - %div(%div(t : 2048) * inv : 524288) * p;
      a(i) = %min(t : t - p);
    endfor;
  elseif ca = 0;
    for i = 1 to TANDA;
      t = a(i) + b(i) * cb + k;
      t = t - %div(%div(t : 2048) * inv : 524288) * p;
      a(i) = %min(t : t - p);
    endfor;
  else;
    for i = 1 to TANDA;
      t = a(i) + b(i) * (b(i) + cb) + k;
      t = t - %div(%div(t : 2048) * inv : 524288) * p;
      a(i) = %min(t : t - p);
    endfor;
  endif;
end-proc;

// Una ronda binaria, sin mascara: la pone quien acaba el tramo
dcl-proc rondaBinaria;
  dcl-pi *n;
    pA   pointer value;
    pB   pointer value;
    ca   int(10) value;
    cb   int(5) value;           // bastan los 16 bits bajos de todo
    k    int(5) value;
    tipo int(10) value;
  end-pi;
  dcl-s a int(5) dim(TANDA) based(pA);
  dcl-s b int(5) dim(TANDA) based(pB);
  dcl-s i int(10);
  dcl-s m int(5);
  if tipo = 1;
    if ca = 1 and cb = 0;
      for i = 1 to TANDA;
        m = b(i) * b(i);
        a(i) = a(i) + m + k;
      endfor;
    elseif ca = 0;
      for i = 1 to TANDA;
        m = b(i) * cb;
        a(i) = a(i) + m + k;
      endfor;
    else;
      for i = 1 to TANDA;
        m = b(i) * (b(i) + cb);
        a(i) = a(i) + m + k;
      endfor;
    endif;
  else;
    if ca = 1 and cb = 0;
      for i = 1 to TANDA;
        m = b(i) * b(i);
        m = m + k;
        a(i) = %bitxor(a(i) : m);
      endfor;
    elseif ca = 0;
      for i = 1 to TANDA;
        m = b(i) * cb;
        m = m + k;
        a(i) = %bitxor(a(i) : m);
      endfor;
    else;
      for i = 1 to TANDA;
        m = b(i) * (b(i) + cb);
        m = m + k;
        a(i) = %bitxor(a(i) : m);
      endfor;
    endif;
  endif;
end-proc;

// ------------------------------------------------------------------ interprete general
// Estado de cada hilo: un bloque con la pila. Las posiciones se permutan sin mover datos.

dcl-c TV_REAL 1;
dcl-c TV_INT  2;
dcl-c TV_BOOL 3;

dcl-proc hueco;
  dcl-pi *n pointer;
    pV   pointer value;
    pIdx pointer value;
    i    int(10) value;
  end-pi;
  dcl-s idx int(10) dim(1) based(pIdx);
  return pV + (idx(i) - 1) * BYTESV;
end-proc;

// Cuantos valores de cada tanda se calculan: todos, salvo al pedir un solo color. Solo lo cambia el hilo principal,
// y sin nadie mas trabajando.
dcl-s psN int(10) inz(TANDA);

// El numero que hay cual pasos antes del i, si esta escrito en el programa: ese es igual en todos los puntos, y no hay que
// mirarlos. Si no, NO_ESCRITO
dcl-c NO_ESCRITO -2000000;
dcl-proc escrito;
  dcl-pi *n int(10);
    i    int(10) value;
    ini  int(10) value;
    cual int(10) value;
  end-pi;
  dcl-s op  int(10) dim(1) based(pOp);
  dcl-s val float(8) dim(1) based(pVal);
  if i - cual < ini;
    return NO_ESCRITO;
  elseif op(i - 1) > O_BOOL or op(i - cual) > O_BOOL;
    return NO_ESCRITO;
  endif;
  return %si(%abs(val(i - cual)) < 1000000 : %int(val(i - cual)) : -1000000);
end-proc;

// Entero que vale lo mismo en todos los puntos vivos (copy, index, roll); si no, *on en vario
dcl-proc comun;
  dcl-pi *n int(10);
    pA    pointer value;
    vario ind;
    pMal  pointer value;
  end-pi;
  dcl-s a   float(8) dim(TANDA) based(pA);
  dcl-s mal uns(3) dim(TANDA) based(pMal);
  dcl-s i int(10);
  dcl-s k int(10) inz(1);
  dow k < psN and mal(k) <> 0;
    k += 1;
  enddo;
  for i = k + 1 to psN;
    if a(i) <> a(k) and mal(i) = 0;
      vario = *on;
      return -1;
    endif;
  endfor;
  if not (a(k) > -1000000 and a(k) < 1000000);
    return -1000000;
  endif;
  return a(k);
end-proc;

// Seno o coseno, en grados, de una tanda, sin llamar a la biblioteca. El resto de 360 es exacto; ya en radianes
// se quita el multiplo de pi/2 mas cercano, con pi/2 en dos trozos, y se usan los polinomios de siempre en
// [-pi/4, pi/4] (los minimax de Remez que usan casi todas las bibliotecas). Error por debajo de 1 ulp.
dcl-proc senoTanda;
  dcl-pi *n;
    pA     pointer value;
    coseno ind value;
  end-pi;
  dcl-s a float(8) dim(TANDA) based(pA);
  dcl-s i int(10);
  dcl-s r float(8);
  dcl-s q float(8);
  dcl-s w float(8);
  dcl-s x float(8);
  dcl-s y float(8);
  dcl-s z float(8);
  dcl-s p float(8);
  dcl-s s float(8);
  dcl-s c float(8);
  dcl-s h float(8);
  dcl-s m float(8);
  dcl-s malos int(10) inz(0);
  dcl-c GRADO 0.017453292519943295;
  for i = 1 to psN;
    malos += %si(%abs(a(i)) < 1000000000.0 : 0 : 1);
  endfor;
  if malos > 0;                         // tambien los infinitos y los NaN
    for i = 1 to psN;
      if coseno;
        a(i) = cCoseno(cResto(a(i) : 360) * GRADO);
      else;
        a(i) = cSeno(cResto(a(i) : 360) * GRADO);
      endif;
    endfor;
    return;
  endif;
  for i = 1 to psN;
    q = cTrunca(a(i) / 360);
    r = a(i) - q * 360;
    r = r + %si(r < 0 and a(i) > 0 : 360 : 0);     // si la division subio hasta el entero
    r = r - %si(r > 0 and a(i) < 0 : 360 : 0);
    r = r * GRADO;
    q = cSuelo(r * 0.6366197723675814 + 0.5);
    x = q * 1.5707963267341256;
    x = r - x;
    w = q * 6.077100506506192e-11;
    y = x - w;
    w = (x - y) - w;                               // el angulo es y + w
    z = y * y;
    p = 0.00833333333332249 + z * (-0.0001984126982985795 + z * (0.0000027557313707070068
        + z * (-2.5050760253406863e-8 + z * 1.58969099521155e-10)));
    c = z * y;
    s = y - ((z * (0.5 * w - c * p) - w) + c * 0.16666666666666632);
    p = z * (0.0416666666666666 + z * (-0.001388888888887411 + z * (0.00002480158728947673
        + z * (-2.7557314351390663e-7 + z * (2.087572321298175e-9 + z * -1.1359647557788195e-11)))));
    h = 0.5 * z;
    m = 1 - h;
    c = m + (((1 - m) - h) + (z * p - y * w));
    q = q + %si(coseno : 1 : 0);
    q = q - 4 * cSuelo(q * 0.25);                  // cuadrante
    x = %si(q = 1 or q = 3 : c : s);
    a(i) = %si(q >= 2 : -x : x);
  endfor;
end-proc;

dcl-proc opUna;
  dcl-pi *n;
    o  int(10) value;
    pA pointer value;
    t  int(10) value;
  end-pi;
  dcl-s a float(8) dim(TANDA) based(pA);
  dcl-s i int(10);
  if o = O_NEG;
    if t = TV_INT;                      // el cero entero no tiene signo
      for i = 1 to psN;
        a(i) = 0 - a(i);
      endfor;
    else;
      for i = 1 to psN;
        a(i) = -a(i);
      endfor;
    endif;
  elseif o = O_NOT;
    for i = 1 to psN;
      if t = TV_BOOL;
        a(i) = 1 - a(i);
      else;
        a(i) = -a(i) - 1;
      endif;
    endfor;
  elseif o = O_ABS;
    for i = 1 to psN;
      a(i) = %abs(a(i));
    endfor;
  elseif o = O_SQRT;
    for i = 1 to psN;
      a(i) = %sqrt(%max(a(i) : 0));
    endfor;
  elseif o = O_SIN or o = O_COS;
    senoTanda(pA : o = O_COS);
  elseif o = O_LN;
    for i = 1 to psN;
      a(i) = cLogaritmo(a(i));
    endfor;
  elseif o = O_LOG;
    for i = 1 to psN;
      a(i) = cLogaritmo(a(i)) / 2.302585092994046;
    endfor;
  elseif o = O_FLOOR;
    for i = 1 to psN;
      a(i) = cSuelo(a(i)) + 0.0;
    endfor;
  elseif o = O_CEIL;
    for i = 1 to psN;
      a(i) = cTecho(a(i)) + 0.0;
    endfor;
  elseif o = O_ROUND;
    for i = 1 to psN;
      a(i) = cSuelo(a(i) + 0.5) + 0.0;
    endfor;
  elseif o = O_TRUNC or o = O_CVI;
    for i = 1 to psN;
      a(i) = cTrunca(a(i)) + 0.0;
    endfor;
  endif;
end-proc;

// De real a entero sin salirse del rango (un NaN da 0)
dcl-proc aInt;
  dcl-pi *n int(20);
    x float(8) value;
  end-pi;
  if x > -4000000000.0 and x < 4000000000.0;
    return x;
  endif;
  return 0;
end-proc;

dcl-proc opDos;
  dcl-pi *n;
    o  int(10) value;
    pA pointer value;
    pB pointer value;
  end-pi;
  dcl-s a float(8) dim(TANDA) based(pA);
  dcl-s b float(8) dim(TANDA) based(pB);
  dcl-s i int(10);
  dcl-s x int(20);
  dcl-s y int(20);
  if o = O_ADD;
    for i = 1 to psN;
      a(i) = a(i) + b(i);
    endfor;
  elseif o = O_SUB;
    for i = 1 to psN;
      a(i) = a(i) - b(i);
    endfor;
  elseif o = O_MUL;
    for i = 1 to psN;
      a(i) = a(i) * b(i);
    endfor;
  elseif o = O_DIV;
    for i = 1 to psN;
      a(i) = a(i) / b(i);
    endfor;
  elseif o = O_IDIV;
    for i = 1 to psN;
      a(i) = cTrunca(a(i) / b(i)) + 0.0;
    endfor;
  elseif o = O_MOD;
    for i = 1 to psN;
      a(i) = a(i) - b(i) * cTrunca(a(i) / b(i)) + 0.0;
    endfor;
  elseif o = O_LT;
    for i = 1 to psN;
      a(i) = a(i) < b(i);
    endfor;
  elseif o = O_LE;
    for i = 1 to psN;
      a(i) = a(i) <= b(i);
    endfor;
  elseif o = O_GT;
    for i = 1 to psN;
      a(i) = a(i) > b(i);
    endfor;
  elseif o = O_GE;
    for i = 1 to psN;
      a(i) = a(i) >= b(i);
    endfor;
  elseif o = O_EQ;
    for i = 1 to psN;
      a(i) = a(i) = b(i);
    endfor;
  elseif o = O_NE;
    for i = 1 to psN;
      a(i) = a(i) <> b(i);
    endfor;
  elseif o = O_ATAN;
    for i = 1 to psN;
      a(i) = cArco(a(i) : b(i)) * 57.29577951308232;
      if a(i) < 0;
        a(i) = a(i) + 360;
      endif;
    endfor;
  elseif o = O_EXP;
    for i = 1 to psN;
      a(i) = cPotencia(a(i) : b(i));
    endfor;
  else;
    for i = 1 to psN;
      x = aInt(a(i));
      y = aInt(b(i));
      if o = O_AND;
        x = %bitand(x : y);
      elseif o = O_OR;
        x = %bitor(x : y);
      elseif o = O_XOR;
        x = %bitxor(x : y);
      elseif y >= 32 or y <= -32;
        x = 0;
      elseif y >= 0;
        x = %shl(%bitand(x : 4294967295) : y);
        x = %bitand(x : 4294967295);
        if x > 2147483647;
          x -= 4294967296;
        endif;
      else;
        x = %shr(%bitand(x : 4294967295) : -y);
      endif;
      a(i) = x;
    endfor;
  endif;
end-proc;

// Saca la pila a un bloque aparte (o la trae de vuelta)
dcl-proc guarda;
  dcl-pi *n;
    pV     pointer value;
    pIdx   pointer value;
    pTip   pointer value;
    n      int(10) value;
    pCaja  pointer value;
    pTipC  pointer value;
    vuelta ind value;
  end-pi;
  dcl-s tip  int(10) dim(1) based(pTip);
  dcl-s tipC int(10) dim(1) based(pTipC);
  dcl-s i    int(10);
  for i = 1 to n;
    if vuelta;
      copia(hueco(pV : pIdx : i) : pCaja + (i - 1) * BYTESV : psN * 8);
      tip(i) = tipC(i);
    else;
      copia(pCaja + (i - 1) * BYTESV : hueco(pV : pIdx : i) : psN * 8);
      tipC(i) = tip(i);
    endif;
  endfor;
end-proc;

// Donde la funcion falla no hay color, pero en los demas puntos si, y que se pinten no puede depender de con cuales hayan
// ido en la tanda. pMal: un octeto por punto; 0, vivo; 1, que no importa: ha fallado, no se ve o va por la otra rama; y 2,
// que su pila ya no tiene la altura de las de los demas, y se queda para otra vuelta (psTodos). Si la funcion no puede fallar
// (psSegura), pMal es *null y no se lleva esa cuenta.
dcl-proc psVivos;
  dcl-pi *n int(10);
    pMal pointer value;
  end-pi;
  dcl-s mal uns(3) dim(TANDA) based(pMal);
  dcl-s i   int(10);
  dcl-s n   int(10) inz(0);
  for i = 1 to psN;
    n += %si(mal(i) = 0 : 1 : 0);
  endfor;
  return n;
end-proc;

dcl-proc psQuedan;                      // hay alguno para otra vuelta?
  dcl-pi *n ind;
    pMal pointer value;
  end-pi;
  dcl-s mal uns(3) dim(TANDA) based(pMal);
  dcl-s i   int(10);
  dcl-s n   int(10) inz(0);
  for i = 1 to psN;
    n += %si(mal(i) = 2 : 1 : 0);
  endfor;
  return n > 0;
end-proc;

// Han salido tan pocos de la tanda que dar otra no compensa? Si punto a punto es mucho mas caro, vale la pena probar siempre: los que
// quedan pueden salir todos en ella
dcl-proc psPocos;
  dcl-pi *n ind;
    pMal pointer value;
  end-pi;
  return psPunto < 3 * psPeso and psVivos(pMal) < TANDA / 16;
end-proc;

dcl-proc psMueren;                      // fallan todos los que quedaban
  dcl-pi *n ind;
    pMal pointer value;
  end-pi;
  dcl-s mal uns(3) dim(TANDA) based(pMal);
  dcl-s i   int(10);
  if pMal = *null;                      // con psSegura no se llega aqui
    return *off;
  endif;
  for i = 1 to psN;
    mal(i) = %si(mal(i) = 0 : 1 : mal(i));
  endfor;
  return *off;
end-proc;

// Pintar lo que vale de una funcion que falla en parte cuesta mas que dejarla en el primer fallo, y no puede ser a costa de
// que la pagina se pierda por tardar (ver vigia). Se apunta lo que gastan en la pagina las que fallan, contando pasos y no
// tiempo. La que se pase del tope, y desde ahi las demas que fallen, no se pintan, y se dejan en el primer fallo; las que no
// fallan se pintan siempre. Para eso cuentan tambien los puntos de relleno de cada tanda, que no se ven: ahi suele salir
// antes. No depende de cuantos hilos haya: lo que cuesta cada tanda es siempre lo mismo, y lo que queda se mira antes de
// repartirlas.
dcl-c SO_TOPE 12000000;                 // en sumas de una tanda entera: un par de segundos de un solo hilo
dcl-c SO_VARIOS 6;                      // lo que va repartido en al menos tantas tandas cuenta esas veces menos, haya los hilos que haya
dcl-s soGasto int(20);                  // lo que llevan en la pagina
dcl-s soResto int(20);                  // lo que les queda, visto antes de empezar con esta funcion
dcl-s soPara  ind;                      // otro hilo ha visto ya que se pasa: lo que se haga se va a tirar
dcl-s soBasta ind;                      // con un punto que falle, no vale ninguno
dcl-s psPeso  int(20);                  // lo que cuesta la funcion en una tanda
dcl-s psPunto int(20);                  // y en una tanda punto a punto
dcl-s psPronto ind;                     // no queda ni para una tanda: psEjecuta vuelve en cuanto un punto falle o se aparte

// Lo que cuestan los pasos [ini, fin): una tanda, y punto a punto
dcl-proc psPesa;
  dcl-pi *n;
    ini   int(10) value;
    fin   int(10) value;
    peso  int(20);
    punto int(20);
  end-pi;
  dcl-s op int(10) dim(1) based(pOp);
  dcl-s i  int(10);
  dcl-s o  int(10);
  peso = 1;
  for i = ini to fin - 1;
    o = op(i);
    if o = O_EXP;                       // medido, con lo que tarda una suma como unidad
      peso += 95;
    elseif o = O_ATAN;
      peso += 65;
    elseif o = O_SIN or o = O_COS or o = O_LN or o = O_LOG;
      peso += 35;
    elseif o = O_AND or o = O_OR or o = O_XOR or o = O_SHIFT or o = O_SQRT;
      peso += 9;
    else;
      peso += 1;
    endif;
  endfor;
  punto = peso + 30 * %max(0 : fin - ini);
end-proc;

// Antes de empezar con una funcion: cuanto queda. tandas: en cuantas se va a repartir
dcl-proc psReserva;
  dcl-pi *n;
    basta  ind value;
    tandas int(20) value;
  end-pi;
  soResto = %max(0 : SO_TOPE - soGasto) * %max(1 : %min(SO_VARIOS : tandas));
  soBasta = basta;
  psPronto = psPeso > soResto;
end-proc;

dcl-proc psGasta;                       // y al acabar
  dcl-pi *n;
    n      int(20) value;
    tandas int(20) value;
  end-pi;
  soGasto = %min(SO_TOPE : soGasto + %div(n : %max(1 : %min(SO_VARIOS : tandas))));
end-proc;

// Ha fallado alguno de los que en pEran estaban vivos? (los que se quedan para otra vuelta, no)
dcl-proc psMuere;
  dcl-pi *n ind;
    pMal  pointer value;
    pEran pointer value;
  end-pi;
  dcl-s mal  uns(3) dim(TANDA) based(pMal);
  dcl-s eran uns(3) dim(TANDA) based(pEran);
  dcl-s i    int(10);
  dcl-s n    int(10) inz(0);
  for i = 1 to psN;
    n += %si(mal(i) = 1 and eran(i) = 0 : 1 : 0);
  endfor;
  return n > 0;
end-proc;

// Puede fallar en algun punto? Mira los pasos [ini, fin) sin ejecutarlos. Devuelve la altura de la pila al acabar, o -1 si
// puede: ramas que dejan pilas distintas, o un index, copy o roll cuyos numeros no estan escritos justo delante
dcl-proc psSegura;
  dcl-pi *n int(10);
    n    int(10) value;
    ini  int(10) value;
    fin  int(10) value;
  end-pi;
  dcl-s op  int(10) dim(1) based(pOp);
  dcl-s val float(8) dim(1) based(pVal);
  dcl-s i   int(10);
  dcl-s k   int(10);
  dcl-s o   int(10);
  dcl-s a   int(10);
  dcl-s b   int(10);
  i = ini;
  dow i < fin;
    o = op(i);
    if o <= O_BOOL or o = O_DUP;
      if n >= MAXPILA or (o = O_DUP and n < 1);
        return -1;
      endif;
      n += 1;
    elseif n < 1 or o = O_CIERRA or o = O_IF or o = O_IFELSE;
      return -1;
    elseif o = O_LLAVE;
      n -= 1;
      k = %int(val(i)) + 1;
      a = psSegura(n : i + 1 : k - 1);
      b = n;
      if k < fin and op(k) = O_LLAVE;
        b = psSegura(n : k + 1 : %int(val(k)));
        k = %int(val(k)) + 1;
      endif;
      if a < 0 or a <> b or k >= fin;
        return -1;
      endif;
      if op(k) <> %si(k = %int(val(i)) + 1 : O_IF : O_IFELSE);      // con dos llaves, un if no vale, ni al reves
        return -1;
      endif;
      n = a;
      i = k;
    elseif o = O_INDEX or o = O_COPY or o = O_ROLL;
      a = %si(o = O_ROLL : 2 : 1);
      if i - a < ini or n < a;
        return -1;
      endif;
      if op(i - 1) > O_BOOL or op(i - a) > O_BOOL or not (%abs(val(i - 1)) < 1000000) or not (val(i - a) >= 0 and val(i - a) <= MAXPILA);
        return -1;
      endif;
      n -= a;
      k = %int(val(i - a));
      if k > n or (o = O_INDEX and k = n) or (o = O_COPY and n + k > MAXPILA);
        return -1;
      endif;
      n += %si(o = O_INDEX : 1 : %si(o = O_COPY : k : 0));
    elseif o = O_POP;
      n -= 1;
    elseif o = O_CVR or o = O_NEG or o = O_NOT or (o >= O_ABS and o <= O_COS) or (o >= O_LN and o <= O_TRUNC) or o = O_CVI;
      // deja lo que habia
    elseif n < 2;
      return -1;
    elseif o <> O_EXCH;
      n -= 1;
    endif;
    i += 1;
  enddo;
  return n;
end-proc;

// Ejecuta los pasos [ini, fin) sobre la pila de n elementos, y apunta en pMal los puntos en que la funcion falla y los que
// se quedan para otra vuelta. *off: no queda ninguno vivo; o quedan, y hay que hacerlos punto a punto. Si no salen todos
// vivos, lo demas es cosa de psTodos, desde el principio.
dcl-proc psEjecuta;
  dcl-pi *n ind;
    pV   pointer value;
    pIdx pointer value;
    pTip pointer value;
    n    int(10);
    ini  int(10) value;
    fin  int(10) value;
    pMal pointer value;
  end-pi;
  dcl-s op   int(10) dim(1) based(pOp);
  dcl-s val  float(8) dim(1) based(pVal);
  dcl-s idx  int(10) dim(1) based(pIdx);
  dcl-s tip  int(10) dim(1) based(pTip);
  dcl-s gi   int(10) dim(MAXPILA);
  dcl-s gt   int(10) dim(MAXPILA);
  dcl-s pA   pointer;
  dcl-s a    float(8) dim(TANDA) based(pA);
  dcl-s i    int(10);
  dcl-s k    int(10);
  dcl-s o    int(10);
  dcl-s m    int(10);
  dcl-s j    int(10);
  dcl-s cie  int(10);
  dcl-s b2   int(10);
  dcl-s c2   int(10);
  dcl-s v    float(8);
  dcl-s vario ind inz(*off);
  dcl-s eran int(10) inz(0);            // los vivos al empezar, si hay prisa
  dcl-s mira ind inz(*off);
  if psPronto and pMal <> *null;
    eran = psVivos(pMal);
  endif;
  i = ini;
  dow i < fin;
    if mira;
      mira = *off;
      if psVivos(pMal) < eran;
        return *off;
      endif;
    endif;
    o = op(i);
    if o <= O_BOOL;
      if n >= MAXPILA;
        return psMueren(pMal);
      endif;
      n += 1;
      pA = hueco(pV : pIdx : n);
      v = val(i);
      for k = 1 to psN;
        a(k) = v;
      endfor;
      tip(n) = TV_INT;
      if o = O_REAL;
        tip(n) = TV_REAL;
      elseif o = O_BOOL;
        tip(n) = TV_BOOL;
      endif;
    elseif o = O_LLAVE;
      if n < 1;
        return psMueren(pMal);
      endif;
      cie = val(i);
      b2 = 0;
      c2 = 0;
      k = cie + 1;
      if k < fin and op(k) = O_LLAVE;
        b2 = k + 1;
        c2 = val(k);
        k = c2 + 1;
      endif;
      if k >= fin or (b2 = 0 and op(k) <> O_IF) or (b2 > 0 and op(k) <> O_IFELSE);
        return psMueren(pMal);
      endif;
      if not psCondicion(pV : pIdx : pTip : n : i + 1 : cie : b2 : c2 : pMal);
        return *off;
      endif;
      mira = eran > 0;
      i = k;
    elseif o = O_IF or o = O_IFELSE or o = O_CIERRA;
      return psMueren(pMal);
    elseif n < 1;
      return psMueren(pMal);
    elseif o = O_POP;
      n -= 1;
    elseif o = O_DUP;
      if n >= MAXPILA;
        return psMueren(pMal);
      endif;
      copia(hueco(pV : pIdx : n + 1) : hueco(pV : pIdx : n) : psN * 8);
      tip(n + 1) = tip(n);
      n += 1;
    elseif o = O_INDEX or o = O_COPY;
      m = escrito(i : ini : 1);
      if m = NO_ESCRITO;
        m = comun(hueco(pV : pIdx : n) : vario : pMal);
      endif;
      n -= 1;
      if vario;
        mira = eran > 0;
        if o = O_COPY;                  // valen los que copian tantos como el primero
          m = copyVario(hueco(pV : pIdx : n + 1) : n : pMal);
        elseif not indexVario(pV : pIdx : pTip : n : hueco(pV : pIdx : n + 1) : pMal);
          return *off;
        else;
          n += 1;
        endif;
        vario = *off;
        if o = O_INDEX;
          i += 1;
          iter;
        endif;
      endif;
      if m < 0 or (o = O_INDEX and m >= n) or (o = O_COPY and (m > n or n + m > MAXPILA));
        return psMueren(pMal);
      endif;
      if o = O_INDEX;
        copia(hueco(pV : pIdx : n + 1) : hueco(pV : pIdx : n - m) : psN * 8);
        tip(n + 1) = tip(n - m);
        n += 1;
      else;
        for k = 1 to m;
          copia(hueco(pV : pIdx : n + k) : hueco(pV : pIdx : n - m + k) : psN * 8);
          tip(n + k) = tip(n - m + k);
        endfor;
        n += m;
      endif;
    elseif o = O_CVR;
      tip(n) = TV_REAL;
    elseif o = O_NEG or o = O_NOT or (o >= O_ABS and o <= O_COS) or (o >= O_LN and o <= O_TRUNC) or o = O_CVI;
      opUna(o : hueco(pV : pIdx : n) : tip(n));
      if o = O_CVI;
        tip(n) = TV_INT;
      elseif (o >= O_SQRT and o <= O_COS) or o = O_LN or o = O_LOG;
        tip(n) = TV_REAL;
      endif;
    elseif n < 2;
      return psMueren(pMal);
    elseif o = O_EXCH or o = O_ROLL;
      m = 2;
      j = 1;
      if o = O_ROLL;
        j = escrito(i : ini : 1);
        if j = NO_ESCRITO;
          j = comun(hueco(pV : pIdx : n) : vario : pMal);
        endif;
        m = escrito(i : ini : 2);
        if m = NO_ESCRITO;
          m = comun(hueco(pV : pIdx : n - 1) : vario : pMal);
        endif;
        n -= 2;
        if vario or j = -1000000;       // un giro enorme
          mira = eran > 0;
          if not rollVario(pV : pIdx : pTip : n : hueco(pV : pIdx : n + 1) : hueco(pV : pIdx : n + 2) : pMal);
            return *off;
          endif;
          vario = *off;
          i += 1;
          iter;
        endif;
      endif;
      if m < 0 or m > n;
        return psMueren(pMal);
      endif;
      if m > 1;
        j = %rem(j : m);
        if j < 0;
          j += m;
        endif;
        for k = 1 to m;
          gi(k) = idx(n - m + k);
          gt(k) = tip(n - m + k);
        endfor;
        for k = 1 to m;
          idx(n - m + 1 + %rem(k - 1 + j : m)) = gi(k);
          tip(n - m + 1 + %rem(k - 1 + j : m)) = gt(k);
        endfor;
      endif;
    else;
      opDos(o : hueco(pV : pIdx : n - 1) : hueco(pV : pIdx : n));
      if o = O_MUL and tip(n - 1) = TV_INT and tip(n) = TV_INT;
        opUna(O_TRUNC : hueco(pV : pIdx : n - 1) : TV_INT);              // quita el signo a un cero
      endif;
      if o >= O_LT and o <= O_NE;
        tip(n - 1) = TV_BOOL;
      elseif o = O_DIV or o = O_ATAN or o = O_EXP or tip(n) = TV_REAL;
        tip(n - 1) = TV_REAL;
      endif;
      n -= 1;
    endif;
    i += 1;
  enddo;
  return not mira or psVivos(pMal) = eran;
end-proc;

// if / ifelse: cada pixel se queda con el resultado de su rama
dcl-proc psCondicion;
  dcl-pi *n ind;
    pV   pointer value;
    pIdx pointer value;
    pTip pointer value;
    n    int(10);
    b1   int(10) value;
    c1   int(10) value;
    b2   int(10) value;
    c2   int(10) value;
    pMal pointer value;
  end-pi;
  dcl-s mal   uns(3) dim(TANDA) based(pMal);
  dcl-s tip   int(10) dim(1) based(pTip);
  dcl-s pCo   pointer;
  dcl-s cond  float(8) dim(TANDA) based(pCo);
  dcl-s pA    pointer;
  dcl-s a     float(8) dim(TANDA) based(pA);
  dcl-s pB    pointer;
  dcl-s b     float(8) dim(TANDA) based(pB);
  dcl-s pTsi  pointer;
  dcl-s tSi   int(10) dim(MAXPILA) based(pTsi);
  dcl-s pMsi  pointer;                  // los que no van por la rama del si, o fallan en ella
  dcl-s mSi   uns(3) dim(TANDA) based(pMsi);
  dcl-s pMno  pointer;
  dcl-s mNo   uns(3) dim(TANDA) based(pMno);
  dcl-s pAnt  pointer;
  dcl-s pSi   pointer inz(*null);
  dcl-s nAnt  int(10);
  dcl-s nSi   int(10);
  dcl-s i     int(10);
  dcl-s k     int(10);
  dcl-s sies  int(10) inz(0);
  dcl-s noes  int(10) inz(0);
  dcl-s bien  ind;
  dcl-s cuenta ind;                     // se lleva la cuenta de los vivos?
  cuenta = pMal <> *null;
  pCo = hueco(pV : pIdx : n);
  n -= 1;
  if cuenta;
    for i = 1 to psN;
      if mal(i) = 0;
        sies += %si(cond(i) <> 0 : 1 : 0);
        noes += %si(cond(i) <> 0 : 0 : 1);
      endif;
    endfor;
  else;
    for i = 1 to psN;
      sies += %si(cond(i) <> 0 : 1 : 0);
    endfor;
    noes = psN - sies;
  endif;
  if noes = 0;
    return psEjecuta(pV : pIdx : pTip : n : b1 : c1 : pMal);
  endif;
  if sies = 0;
    return psEjecuta(pV : pIdx : pTip : n : b2 : c2 : pMal);
  endif;
  if tip(MAXPILA + 1) >= MAXIFS;
    return *off;
  endif;
  nAnt = n;
  pAnt = tomaBloque();
  if pAnt = *null;
    falla('no hay memoria para un if');
    return *off;
  endif;
  tip(MAXPILA + 1) += 1;
  // la condicion, los tipos y los vivos van detras de la pila guardada, y no en la del hilo: puede haber muchos if, uno
  // dentro de otro
  copia(pAnt + MAXPILA * BYTESV : pCo : psN * 8);
  pCo = pAnt + MAXPILA * BYTESV;
  pMsi = %si(cuenta : pCo + 2 * BYTESV : *null);
  for i = 1 to %si(cuenta : psN : 0);
    mSi(i) = %si(cond(i) <> 0 : mal(i) : 1);
  endfor;
  guarda(pV : pIdx : pTip : n : pAnt : pCo + BYTESV : *off);
  bien = psEjecuta(pV : pIdx : pTip : n : b1 : c1 : pMsi);
  k = 1;
  if cuenta;
    k = psVivos(pMsi);
  endif;
  if k = 0;                             // falla en todos los del si: quedan los del no
    for i = 1 to psN;
      mal(i) = %si(cond(i) <> 0 : mSi(i) : mal(i));
    endfor;
    n = nAnt;
    guarda(pV : pIdx : pTip : n : pAnt : pCo + BYTESV : *on);
    dejaBloque(pAnt);
    tip(MAXPILA + 1) -= 1;
    if psPronto;
      return *off;
    endif;
    return psEjecuta(pV : pIdx : pTip : n : b2 : c2 : pMal);
  endif;
  if bien;
    pSi = tomaBloque();
    if pSi = *null;
      falla('no hay memoria para un if');
      bien = *off;
    endif;
  endif;
  if bien;
    nSi = n;
    pTsi = pSi + MAXPILA * BYTESV;
    guarda(pV : pIdx : pTip : n : pSi : pTsi : *off);
    n = nAnt;
    guarda(pV : pIdx : pTip : n : pAnt : pCo + BYTESV : *on);
    // la pila de antes ya no hace falta: que la rama del no tenga guardada una sola, y no dos
    copia(pTsi + BYTESV : pCo : psN * 8);
    pCo = pTsi + BYTESV;
    pMno = *null;
    if cuenta;
      copia(pTsi + 2 * BYTESV : pMsi : psN);
      pMsi = pTsi + 2 * BYTESV;
      pMno = pMsi + TANDA;
    endif;
    dejaBloque(pAnt);
    pAnt = *null;
    for i = 1 to %si(cuenta : psN : 0);
      mNo(i) = %si(cond(i) <> 0 : 1 : mal(i));
    endfor;
    bien = psEjecuta(pV : pIdx : pTip : n : b2 : c2 : pMno);
    if cuenta;
      k = psVivos(pMno);
    endif;
    if k = 0;                           // o al reves: vale la pila del si
      n = nSi;
      guarda(pV : pIdx : pTip : n : pSi : pTsi : *on);
      bien = *on;
    elseif bien and n <> nSi and cuenta;
      for i = 1 to psN;                 // pilas distintas: se sigue con los del no, y los del si, en otra vuelta
        mSi(i) = %si(mSi(i) = 0 : 2 : mSi(i));
      endfor;
    elseif bien;
      for k = 1 to n;
        pA = hueco(pV : pIdx : k);
        pB = pSi + (k - 1) * BYTESV;
        for i = 1 to psN;
          if cond(i) <> 0;
            a(i) = b(i);
          endif;
        endfor;
        if tSi(k) = TV_REAL;
          tip(k) = TV_REAL;
        endif;
      endfor;
    endif;
    for i = 1 to %si(cuenta : psN : 0);
      mal(i) = %si(cond(i) <> 0 : mSi(i) : mNo(i));
    endfor;
  endif;
  dejaBloque(pAnt);
  dejaBloque(pSi);
  tip(MAXPILA + 1) -= 1;
  return bien;
end-proc;

// Todas las rondas de unas tandas: recoge x e y de las pilas y deja en ellas la pila de salida. De cada tanda,
// 128 sitios de pIdx y de pTip.
dcl-proc psHazRondas;
  dcl-pi *n;
    pV    pointer value;
    pIdx  pointer value;
    pTip  pointer value;
    pN    pointer value;
    lotes int(10) value;
    n     int(10) value;        // pixeles que hay que hacer: todos, o los primeros si solo hay una tanda
  end-pi;
  dcl-s dest int(10) dim(1) based(pDest);
  dcl-s tipo int(10) dim(1) based(pTipo);
  dcl-s coA  int(10) dim(1) based(pCoefA);
  dcl-s coB  int(10) dim(1) based(pCoefB);
  dcl-s coC  int(10) dim(1) based(pCoefC);
  dcl-s mod  int(10) dim(1) based(pMod);
  dcl-s tip  int(10) dim(1) based(pTip);
  dcl-s ns   int(10) dim(1) based(pN);
  dcl-s x    uns(10) dim(PS_LOTE);
  dcl-s y    uns(10) dim(PS_LOTE);
  dcl-s xc   uns(5) dim(PS_LOTE);
  dcl-s yc   uns(5) dim(PS_LOTE);
  dcl-s trio uns(3) dim(1) based(pgTrio);
  dcl-s pA   pointer;
  dcl-s a    float(8) dim(TANDA) based(pA);
  dcl-s i    int(10);
  dcl-s t    int(10);
  dcl-s c    int(10);
  dcl-s r    int(10) inz(1);
  dcl-s m    uns(10);
  dcl-s bloques int(10);
  bloques = %div(n + 63 : 64);
  for t = 0 to lotes - 1;
    c = t * TANDA;
    pA = hueco(pV : pIdx + t * 512 : 1);
    for i = 1 to TANDA;
      x(c + i) = %int(a(i));
    endfor;
    pA = hueco(pV : pIdx + t * 512 : 2);
    for i = 1 to TANDA;
      y(c + i) = %int(a(i));
    endfor;
  endfor;
  dow r <= nRondas;
    if pgFin(r) > 0;
      r = pgRacha(r : %addr(x) : %addr(y) : bloques);
      iter;
    endif;
    if p16Que <> *null;
      if p16Toca(r);
        i = r;
        for t = 0 to lotes - 1;
          r = p16Racha(i : %addr(x) + t * TANDA * 4 : %addr(y) + t * TANDA * 4);
        endfor;
        iter;
      endif;
    endif;
    if tipo(r) = 0;
      for t = 0 to lotes - 1;
        if dest(r) = 1;
          rondaPrimo(%addr(x) + t * TANDA * 4 : %addr(y) + t * TANDA * 4 : coA(r) : coB(r) : coC(r) : mod(r));
        else;
          rondaPrimo(%addr(y) + t * TANDA * 4 : %addr(x) + t * TANDA * 4 : coA(r) : coB(r) : coC(r) : mod(r));
        endif;
      endfor;
      r += 1;
      iter;
    endif;
    m = mod(r) - 1;
    for i = 1 to lotes * TANDA;
      xc(i) = x(i);
      yc(i) = y(i);
    endfor;
    dow r <= nRondas and tipo(%min(r : nRondas)) <> 0;
      if pgTrio <> *null;
        if trio(r) > 0;
          if dest(r) = 1;
            pgBinarias(r : %addr(xc) : %addr(yc) : bloques);
          else;
            pgBinarias(r : %addr(yc) : %addr(xc) : bloques);
          endif;
          r += 3;
          iter;
        endif;
      endif;
      for t = 0 to lotes - 1;
        if dest(r) = 1;
          rondaBinaria(%addr(xc) + t * TANDA * 2 : %addr(yc) + t * TANDA * 2 : coA(r) : coB(r) : coC(r) : tipo(r));
        else;
          rondaBinaria(%addr(yc) + t * TANDA * 2 : %addr(xc) + t * TANDA * 2 : coA(r) : coB(r) : coC(r) : tipo(r));
        endif;
      endfor;
      r += 1;
    enddo;
    for i = 1 to lotes * TANDA;
      x(i) = %bitand(xc(i) : m);
      y(i) = %bitand(yc(i) : m);
    endfor;
  enddo;
  for t = 0 to lotes - 1;
    c = t * TANDA;
    ns(t + 1) = nSalida;
    for r = 1 to nSalida;
      pA = hueco(pV : pIdx + t * 512 : r);
      tip(t * 128 + r) = TV_INT;
      if vSalida(r) = 1;
        for i = 1 to TANDA;
          a(i) = %int(x(c + i));
        endfor;
      else;
        for i = 1 to TANDA;
          a(i) = %int(y(c + i));
        endfor;
      endif;
    endfor;
  endfor;
end-proc;
