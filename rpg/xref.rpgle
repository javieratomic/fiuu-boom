**FREE
// Fiuu-Boom: tablas de referencias comprimidas y object streams.
//
// En pOffs, por objeto: 0 = no se sabe; posicion + 1 si es normal; -(posicion + 1) si el valor esta ahi mismo, sin
// «n g obj»; EN_STM + sitio * MAXOBJ + numero de object stream si aun no se ha mirado; y OB_LIBRE, o algo menos, si esta borrado.
//
// Las tablas grandes no se vuelcan en pOffs: se guardan como vienen y se mira cada objeto cuando hace falta.

dcl-c EN_STM  1000000000000000000;
dcl-c OB_LIBRE -2000000000000000000;     // cae fuera del fichero: objeto() dice que no esta, y tapa lo de las tablas de antes
dcl-c MAXTAB  64;             // tablas guardadas
dcl-c TABGRANDE 20000;        // desde cuantos objetos se guarda en vez de volcarla

dcl-s nTab    int(10);
dcl-c TB_TOPE 536870912;      // y con estos bytes guardados, tampoco se guardan mas
dcl-s tbPesan int(20);
dcl-s tbDat   pointer dim(MAXTAB);
dcl-s tbIni   int(20) dim(MAXTAB);     // primer objeto y cuantos
dcl-s tbNum   int(20) dim(MAXTAB);
dcl-s tbW1    int(10) dim(MAXTAB);
dcl-s tbW2    int(10) dim(MAXTAB);
dcl-s tbW3    int(10) dim(MAXTAB);
dcl-s tbTapa  ind dim(MAXTAB);         // sus objetos libres tapan los de las tablas de antes
dcl-s xrLibre int(20);                 // la tabla que se lee cuelga de /XRefStm: puede escribir encima de los que tengan esto
dcl-s tbClasica ind;                   // hay tambien tablas clasicas
dcl-s pVolc   pointer;                 // objetos volcados en pOffs de tablas comprimidas pequenas
dcl-s nVolc   int(20);
dcl-s cVolc   int(20);
dcl-s topeObj int(20);                 // ningun objeto conocido pasa de aqui

dcl-s pStms   pointer;        // por object stream: su indice, si ya se ha abierto
dcl-s nStms   int(10);        // cuantos se han abierto

// Los 8 bytes de p, como un entero con el primero delante
dcl-proc grande8;
  dcl-pi *n uns(20);
    p pointer value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s u uns(20) inz(1);
  return %bitor(%bitor(%bitor(%shl(u * b(1) : 56) : %shl(u * b(2) : 48)) : %bitor(%shl(u * b(3) : 40) : %shl(u * b(4) : 32)))
         : %bitor(%bitor(%shl(u * b(5) : 24) : %shl(u * b(6) : 16)) : %bitor(%shl(u * b(7) : 8) : u * b(8))));
end-proc;

// Lo que dicen las tablas guardadas de un objeto, como en pOffs. Sin globales que cambien: vale desde un hilo.
dcl-proc entradaTabla;
  dcl-pi *n int(20);
    num int(20) value;
  end-pi;
  dcl-s p   pointer;
  dcl-s t   int(10);
  dcl-s w1  int(10);
  dcl-s w2  int(10);
  dcl-s w3  int(10);
  dcl-s tipo int(20);
  dcl-s x   int(20);
  dcl-s y   int(20);
  for t = 1 to nTab;
    if num >= tbIni(t) and num < tbIni(t) + tbNum(t);
      w1 = tbW1(t);
      w2 = tbW2(t);
      w3 = tbW3(t);
      p = tbDat(t) + (num - tbIni(t)) * (w1 + w2 + w3);
      tipo = 1;
      if w1 > 0;
        tipo = %shr(grande8(p) : 64 - 8 * w1);
      endif;
      x = 0;
      if w2 > 0;
        x = %shr(grande8(p + w1) : 64 - 8 * w2);
      endif;
      if tipo = 0 and tbTapa(t);
        return OB_LIBRE;
      elseif tipo = 1;
        return x + 1;
      elseif tipo = 2 and x < MAXOBJ;
        y = 0;
        if w3 > 0;
          y = %shr(grande8(p + w1 + w2) : 64 - 8 * w3);
        endif;
        if y < MAXOBJ;
          return EN_STM + y * MAXOBJ + x;
        endif;
      endif;
    endif;
  endfor;
  return 0;
end-proc;

// Los object streams que se estan abriendo. Abrir uno puede pedir un objeto (su /N, su /Length...) que este en otro; pero
// no en el mismo, ni en una cadena que no se acaba
dcl-c MAXABRE 32;
dcl-s abStm   int(20) dim(MAXABRE);
dcl-s abHay   int(10);

dcl-proc indiceStm;
  dcl-pi *n pointer;
    num  int(20) value;
    cual int(20) value;
    obj  int(20) value;
  end-pi;
  dcl-s p pointer;
  dcl-s i int(10);
  if abHay >= MAXABRE;
    return *null;
  endif;
  for i = 1 to abHay;
    if abStm(i) = num;
      return *null;
    endif;
  endfor;
  abHay += 1;
  abStm(abHay) = num;
  p = abreStm(num : cual : obj);
  abHay -= 1;
  return p;
end-proc;

dcl-c ST_MIN   16384;         // un object stream que ocupe esto o mas no se descomprime entero para un objeto,
dcl-c ST_PARTE 0.6;           // si acaba antes de esta parte

// El principio del object stream dic, hasta su objeto cual (desde 1), que ha de ser num. Devuelve el indice, como
// indiceStm, o *null si no compensa o hay algo raro: que se abra entero.
dcl-proc principioStm;
  dcl-pi *n pointer;
    dic  int(20) value;
    n    int(20) value;
    prim int(20) value;
    cual int(20) value;
    num  int(20) value;
  end-pi;
  dcl-s p     pointer;
  dcl-s idx   int(20) dim(1) based(p);
  dcl-s pT    pointer;
  dcl-s e     int(20) dim(64) based(pT);
  dcl-s pS    pointer;
  dcl-s cap   int(20) inz(262144);
  dcl-s ini   int(20);
  dcl-s largo int(20);
  dcl-s fin   int(20) inz(0);
  dcl-s hecho ind inz(*off);
  dcl-s bien  ind;
  if ciStm <> CI_NADA or cual < 1 or cual >= n or n > prim or prim < 4 * n or prim > AR_TEXTO
     or fGasto > MAXGASTO or not esNombre(dato(dic : '/Filter') : '/FlateDecode') or dato(dic : '/DecodeParms') >= 0;
    return *null;
  endif;
  ini = sitioStream(dic : largo);
  if ini < 0 or largo < ST_MIN or largo >= FP_MIN;
    return *null;
  endif;
  if not fzZlib(pPdf + ini : largo);
    return *null;
  endif;
  fzPrepara();
  p = reserva((2 * n + 2) * 8);
  pT = reserva(IN_ZONA);
  pS = reserva(cap);
  bien = p <> *null and pT <> *null and pS <> *null;
  if bien;
    fzEstrena(pT : pPdf + ini : largo : 16);
    bien = arMas(pT : pS : cap : prim : hecho);
    if bien;
      bien = e(FZ_TAM) >= prim and arIndice(pS : prim : p + 16 : n : AR_TEXTO) and idx(2 * cual + 1) = num;
    endif;
  endif;
  if bien;
    fin = idx(2 * cual + 4);
    if fin < idx(2 * n + 2) * ST_PARTE;
      bien = arMas(pT : pS : cap : prim + fin : hecho) and e(FZ_TAM) >= prim + fin;
      idx(2) = -cual;
      fin = prim + fin;
    else;                                 // ya puestos, entero
      dow bien and not hecho;
        bien = arMas(pT : pS : cap : e(FZ_TAM) + 65536 : hecho);
      enddo;
      idx(2) = n;
      fin = e(FZ_TAM);
      bien = bien and idx(2 * n + 2) < fin - prim;
    endif;
  endif;
  if bien;
    fGasto += fin;
    ini = anexa(pS : fin);
    idx(1) = ini + prim;
    bien = ini >= 0;
  endif;
  libera(pT);
  libera(pS);
  if not bien;
    libera(p);
    p = *null;
  endif;
  return p;
end-proc;

// Indice de un object stream, que se abre la primera vez: posicion del primer objeto, cuantos hay y, de cada uno,
// numero y desplazamiento. *null si no se puede. Si solo hace falta el objeto obj, el que hace cual, puede venir solo
// el principio, y entonces cuantos es negativo; con cual = 0, entero.
dcl-proc abreStm;
  dcl-pi *n pointer;
    num  int(20) value;
    cual int(20) value;
    obj  int(20) value;
  end-pi;
  dcl-s offs  int(20) dim(MAXOBJ) based(pOffs);
  dcl-s stms  pointer dim(MAXOBJ) based(pStms);
  dcl-s p     pointer;
  dcl-s idx   int(20) dim(1) based(p);
  dcl-s dic   int(20);
  dcl-s datos pointer;
  dcl-s tam   int(20);
  dcl-s ini   int(20);
  dcl-s n     int(20);
  dcl-s prim  int(20);
  dcl-s i     int(20);
  dcl-s q     int(20);
  dcl-s o     int(20);
  if num < 0 or num >= MAXOBJ;
    return *null;
  endif;
  if pStms = *null;
    pStms = reservaCeros(MAXOBJ : 8);
    if pStms = *null;
      falla('no hay memoria');
      return *null;
    endif;
  endif;
  p = stms(num + 1);
  if p <> *null;
    if idx(2) >= 0 or cual > 0 and cual <= -idx(2);
      return p;
    endif;
    cual = 0;                             // solo estaba el principio
  endif;
  q = offs(num + 1);
  if q = 0;
    q = entradaTabla(num);
  endif;
  if q = 0 or q >= EN_STM or q < -nFich;   // un object stream no puede ir dentro de otro. Negativo y del fichero: lo apunto objeto()
    return *null;
  endif;
  dic = objeto(num);
  if dic < 0;
    return *null;
  endif;
  n = numero(dato(dic : '/N') : 0);
  prim = numero(dato(dic : '/First') : 0);
  p = principioStm(dic : n : prim : cual : obj);
  if p <> *null;
    if pStms <> *null;
      stms(num + 1) = p;
    endif;
    nStms += 1;
    return p;
  endif;
  datos = leeStream(dic : tam);
  if datos = *null;
    return *null;
  endif;
  ini = anexa(datos : tam);
  libera(datos);
  if ini < 0 or prim < 0 or prim > tam;
    return *null;
  endif;
  n = %max(0 : %min(n : %min(%div(prim : 2) + 1 : MAXOBJ)));    // con mas, se repiten
  p = reserva((2 * n + 2) * 8);
  if p = *null;
    return *null;
  endif;
  idx(1) = ini + prim;
  idx(2) = 0;
  q = ini;
  for i = 1 to n;
    if pieza(pPdf : ini + prim : q) <> T_NUMERO;
      leave;
    endif;
    o = tkNum;
    if pieza(pPdf : ini + prim : q) <> T_NUMERO;
      leave;
    endif;
    if o < 0 or o >= MAXOBJ or tkNum < 0 or tkNum >= tam - prim;
      o = -1;
    endif;
    idx(2 * i + 1) = o;
    idx(2 * i + 2) = tkNum;
    idx(2) = i;
  endfor;
  if pStms <> *null;                    // leer el stream puede haber rehecho las tablas
    libera(stms(num + 1));
    stms(num + 1) = p;
  endif;
  nStms += 1;
  return p;
end-proc;

// Busca el objeto num en el object stream que dice e (EN_STM + ...); devuelve lo que va en pOffs, o 0
dcl-s ssHecho int(20) dim(64);         // object streams con sus sitios mal, ya repasados: su numero mas 1

dcl-proc sacaDeStm;
  dcl-pi *n int(20);
    num int(20) value;
    e   int(20) value;
  end-pi;
  dcl-s p   pointer;
  dcl-s idx int(20) dim(1) based(p);
  dcl-s k   int(20);
  dcl-s i   int(20);
  dcl-s offs int(20) dim(MAXOBJ) based(pOffs);
  dcl-s stm int(20);
  dcl-s o   int(20);
  dcl-s q   int(20);
  i = %div(e - EN_STM : MAXOBJ) + 1;
  p = indiceStm(%rem(e - EN_STM : MAXOBJ) : i : num);
  if p <> *null;
    if idx(2) < 0;
      if idx(2 * i + 1) = num;
        return -(idx(1) + idx(2 * i + 2) + 1);
      endif;
      p = indiceStm(%rem(e - EN_STM : MAXOBJ) : 0 : num);
    endif;
  endif;
  if p = *null;
    return 0;
  endif;
  if i > idx(2) or idx(2 * %min(i : idx(2)) + 1) <> num;     // el sitio no cuadra: se busca, y ya se apuntan todos los suyos
    stm = %rem(e - EN_STM : MAXOBJ);
    if ssHecho(%rem(stm : 64) + 1) <> stm + 1;
      ssHecho(%rem(stm : 64) + 1) = stm + 1;
      for i = 1 to idx(2);               // manda el primero: el siguiente ya lo encuentra puesto
        o = idx(2 * i + 1);
        if o >= 0;
          q = offs(o + 1);
          if q = 0 and nTab > 0;
            q = entradaTabla(o);
          endif;
          if q >= EN_STM;
            if %rem(q - EN_STM : MAXOBJ) = stm;
              k = %div(q - EN_STM : MAXOBJ) + 1;             // el que dice la tabla, si cuadra
              if k > idx(2);
                k = i;
              elseif idx(2 * k + 1) <> o;
                k = i;
              endif;
              offs(o + 1) = -(idx(1) + idx(2 * k + 2) + 1);
            endif;
          endif;
        endif;
      endfor;
      if offs(num + 1) < 0;
        return offs(num + 1);
      endif;
    endif;
    i = 1;
    dow i <= idx(2) and idx(2 * i + 1) <> num;
      i += 1;
    enddo;
    if i > idx(2);
      return 0;
    endif;
  endif;
  return -(idx(1) + idx(2 * i + 2) + 1);
end-proc;

// Apunta en pOffs todo lo que hay en un object stream, sin tabla que lo diga, menos lo que se escribio despues que el, que esta en pos
dcl-proc apuntaStm;
  dcl-pi *n;
    num int(20) value;
    pos int(20) value;
  end-pi;
  dcl-s offs int(20) dim(MAXOBJ) based(pOffs);
  dcl-s p    pointer;
  dcl-s idx  int(20) dim(1) based(p);
  dcl-s i    int(20);
  dcl-s o    int(20);
  p = indiceStm(num : 0 : -1);
  if p = *null;
    return;
  endif;
  for i = 1 to idx(2);
    o = idx(2 * i + 1);
    if o >= 0;
      if offs(o + 1) >= 0 and offs(o + 1) <= pos and o <> num;
        offs(o + 1) = -(idx(1) + idx(2 * i + 2) + 1);
        topeObj = %max(topeObj : o);
      endif;
    endif;
  endfor;
end-proc;

// Tablas vacias. *off si no hay memoria.
dcl-proc vaciaTablas;
  dcl-pi *n ind;
  end-pi;
  dcl-s p pointer;
  dcl-s i int(10);
  p = reservaCeros(MAXOBJ : 8);
  if p = *null;                        // se queda la que hubiera
    return *off;
  endif;
  libera(pOffs);
  libera(pStms);
  pOffs = p;
  nTab = 0;
  tbPesan = 0;
  nStms = 0;
  tbClasica = *off;
  nVolc = 0;
  arListo = *off;                      // los apuntes del arbol de paginas miden lo que la tabla de antes (arbol.rpgle)
  topeObj = -1;
  pStms = *null;
  dlOlvida();
  for i = 1 to 64;
    ssHecho(i) = 0;
  endfor;
  for i = 1 to 8192;                   // y lo que se ve de cada capa (seVe) puede cambiar
    svOc(i) = 0;
  endfor;
  return *on;
end-proc;

// Tabla de referencias en un stream. pos apunta a su «n g obj». Devuelve su diccionario o -1.
dcl-proc leeXrefStream;
  dcl-pi *n int(20);
    pos int(20) value;
  end-pi;
  dcl-s offs  int(20) dim(MAXOBJ) based(pOffs);
  dcl-s datos pointer;
  dcl-s b     uns(3) dim(1) based(datos);
  dcl-s w     float(8) dim(3);
  dcl-s wi    int(10) dim(3);
  dcl-s val   int(20) dim(3);
  dcl-s q     int(20);
  dcl-s dic   int(20);
  dcl-s tam   int(20);
  dcl-s idx   int(20);
  dcl-s par   int(10) inz(0);
  dcl-s num   int(20);
  dcl-s cuantos int(20);
  dcl-s p     int(20) inz(0);
  dcl-s k     int(20);
  dcl-s c     int(10);
  dcl-s j     int(10);
  dcl-s guarda ind inz(*off);
  dcl-s nuevo pointer;
  dcl-s volc  int(10) dim(1) based(pVolc);
  q = pos;
  if pieza(pPdf : nPdf : q) <> T_NUMERO or pieza(pPdf : nPdf : q) <> T_NUMERO
     or pieza(pPdf : nPdf : q) <> T_PALABRA or not esTexto(pPdf : tkIni : tkFin : 'obj');
    return -1;
  endif;
  dic = q;
  if not esNombre(dato(dic : '/Type') : '/XRef') or numeros(dato(dic : '/W') : %addr(w) : 3) <> 3;
    return -1;
  endif;
  for c = 1 to 3;
    wi(c) = %int(entre(w(c) : -1 : 8));
    if wi(c) < 0 or wi(c) > 7;
      return -1;
    endif;
  endfor;
  if wi(1) + wi(2) + wi(3) = 0;
    return -1;
  endif;
  datos = leeStream(dic : tam);
  if datos = *null;
    return -1;
  endif;
  idx = dato(dic : '/Index');
  dow *on;
    if idx < 0;
      if par > 0;
        leave;
      endif;
      num = 0;
      cuantos = numero(dato(dic : '/Size') : 0);
    else;
      num = numero(elemento(idx : 2 * par + 1) : -1);
      cuantos = numero(elemento(idx : 2 * par + 2) : -1);
    endif;
    par += 1;
    if num < 0 or cuantos < 0 or num + cuantos > MAXOBJ;
      leave;
    endif;
    cuantos = %min(cuantos : %div(tam - p : wi(1) + wi(2) + wi(3)));
    topeObj = %max(topeObj : num + cuantos - 1);
    for j = 1 to nTab;                     // lo que ya dice una tabla mas nueva, ni se mira
      if tbTapa(j) and num >= tbIni(j) and num < tbIni(j) + tbNum(j) and cuantos >= TABGRANDE;
        k = %min(cuantos : tbIni(j) + tbNum(j) - num);
        num += k;
        cuantos -= k;
        p += k * (wi(1) + wi(2) + wi(3));
      endif;
    endfor;
    if cuantos >= TABGRANDE and nTab < MAXTAB and tbPesan <= TB_TOPE;
      nTab += 1;
      tbPesan += (cuantos - 8) * (wi(1) + wi(2) + wi(3));
      tbDat(nTab) = datos + p;
      tbIni(nTab) = num;
      tbNum(nTab) = cuantos - 8;           // los ultimos se vuelcan: entradaTabla lee hasta 8 bytes de mas
      tbW1(nTab) = wi(1);
      tbW2(nTab) = wi(2);
      tbW3(nTab) = wi(3);
      tbTapa(nTab) = xrLibre = 0;
      p += (cuantos - 8) * (wi(1) + wi(2) + wi(3));
      guarda = *on;
      num += cuantos - 8;
      cuantos = 8;
    endif;
    if nVolc + cuantos > cVolc;
      nuevo = amplia(pVolc : (2 * (nVolc + cuantos) + 64) * 4);
      if nuevo = *null;
        falla('no hay memoria');
        leave;
      endif;
      cVolc = 2 * (nVolc + cuantos) + 64;
      pVolc = nuevo;
    endif;
    for k = num + 1 to num + cuantos;
      for c = 1 to 3;
        val(c) = 0;
        for j = 1 to wi(c);
          p += 1;
          val(c) = val(c) * 256 + b(p);
        endfor;
      endfor;
      if wi(1) = 0;
        val(1) = 1;
      endif;
      if (offs(k) = 0 or offs(k) = xrLibre) and (val(1) = 1 or val(1) = 0 and xrLibre = 0
         or (val(1) = 2 and val(2) < MAXOBJ and val(3) < MAXOBJ));
        if nTab > 0;                       // manda la mas nueva
          if entradaTabla(k - 1) <> 0;
            iter;
          endif;
        endif;
        nVolc += 1;
        volc(nVolc) = %int(k - 1);
        offs(k) = val(2) + 1;
        if val(1) = 2;
          offs(k) = EN_STM + val(3) * MAXOBJ + val(2);
        elseif val(1) = 0;
          offs(k) = OB_LIBRE;
        endif;
      endif;
    endfor;
  enddo;
  if not guarda;
    libera(datos);
  endif;
  return dic;
end-proc;
