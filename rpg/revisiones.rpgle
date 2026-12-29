**FREE
// fiuufirma: que ha cambiado en un PDF desde que se firmo.
//
// Lo firmado son los primeros L bytes: un PDF entero, el de entonces. Se abre aparte, se busca donde esta cada objeto en los dos y se
// comparan. Lo que se anade al firmar otra vez, o al guardar datos para comprobar las firmas, se reconoce; cualquier otra cosa que
// cambie, o que no se entienda, se dice que puede cambiar lo que se ve. Se peca siempre por ese lado.

// Que ha pasado, de menos a mas
dcl-c RV_NADA   0;             // la firma cubre el fichero entero
dcl-c RV_IGUAL  1;             // hay bytes detras, pero todos los objetos son los de antes
dcl-c RV_DATOS  2;             // datos para comprobar firmas, o metadatos
dcl-c RV_FIRMA  3;             // otra firma
dcl-c RV_CAMBIA 4;             // algo que puede cambiar lo que se ve
dcl-c RV_NOSE   5;             // no se han podido comparar
dcl-s rvQue    int(10);
dcl-s rvAspecto ind;           // y la otra firma pinta algo en una pagina
dcl-s rvNuevas int(10);        // firmas nuevas, posteriores y comprobadas, que se han visto
dcl-s rvPersona ind;           // y alguna no es un sello de tiempo

dcl-c RV_AVISOS 8;
dcl-s rvAviso  pointer dim(8);           // lo que ha cambiado, en palabras, y en que objeto (-1, en ninguno en particular)
dcl-s rvAvObj  int(20) dim(8);
dcl-s rvAvisos int(10);

// Los dos documentos: 1, el fichero entero; 2, lo firmado
dcl-c RV_SITIO 4096;
dcl-s rvCaja  uns(3) dim(8192);          // sus globales, cuando no son los que estan puestos
dcl-s rvPone  int(10) inz(1);            // cual esta puesto
dcl-s rvP     pointer dim(2);            // buffer y tamano, para leer sin cambiar de documento
dcl-s rvN     int(20) dim(2);
dcl-s rvTope  int(20) dim(2);            // objetos
dcl-s rvObj   pointer dim(2);            // por objeto: valor en [ini - 1, fin) y datos del stream en [ini - 1, ini - 1 + largo)
dcl-s rvHay1  ind;                       // la tabla del fichero entero ya esta hecha
dcl-s rvRefs  pointer;                   // cuantas veces se nombra cada objeto en lo firmado,
dcl-s rvBien  pointer;                   // cuantas desde donde le toca, por ser lo que es,
dcl-s rvRol   pointer;                   // y que es
dcl-s rvNRefs int(20);
dcl-c RO_ANOTA 1;                        // la lista de anotaciones de una pagina
dcl-c RO_DATOS 2;                        // parte de /DSS
dcl-c RO_META  3;                        // los metadatos del catalogo

dcl-s rvMvP pointer;
dcl-s rvMvSaca ind;
dcl-proc rvUno;
  dcl-pi *n;
    p pointer value;
    n int(20) value;
  end-pi;
  if rvMvSaca;
    copia(p : rvMvP : n);
  else;
    copia(rvMvP : p : n);
  endif;
  rvMvP += n;
end-proc;

dcl-proc rvMueve;              // todo lo que pdf, filtros, xref, arbol y cifra guardan de un documento
  dcl-pi *n;
    k    int(10) value;
    saca ind value;
  end-pi;
  rvMvP = %addr(rvCaja) + RV_SITIO * (k - 1);
  rvMvSaca = saca;
  rvUno(%addr(pPdf) : 8);
  rvUno(%addr(nPdf) : 8);
  rvUno(%addr(mapeado) : 1);
  rvUno(%addr(pOffs) : 8);
  rvUno(%addr(rehecho) : 1);
  rvUno(%addr(tbLista) : 1);
  rvUno(%addr(pRaiz) : 8);
  rvUno(%addr(reCola) : 8);
  rvUno(%addr(cPdf) : 8);
  rvUno(%addr(nFich) : 8);
  rvUno(%addr(ciStm) : 4);
  rvUno(%addr(ciStr) : 4);
  rvUno(%addr(ciClave) : 32);
  rvUno(%addr(ciLargo) : 4);
  rvUno(%addr(nTab) : 4);
  rvUno(%addr(tbPesan) : 8);
  rvUno(%addr(tbDat) : 8 * MAXTAB);
  rvUno(%addr(tbIni) : 8 * MAXTAB);
  rvUno(%addr(tbNum) : 8 * MAXTAB);
  rvUno(%addr(tbW1) : 4 * MAXTAB);
  rvUno(%addr(tbW2) : 4 * MAXTAB);
  rvUno(%addr(tbW3) : 4 * MAXTAB);
  rvUno(%addr(tbTapa) : MAXTAB);
  rvUno(%addr(tbClasica) : 1);
  rvUno(%addr(pVolc) : 8);
  rvUno(%addr(nVolc) : 8);
  rvUno(%addr(cVolc) : 8);
  rvUno(%addr(topeObj) : 8);
  rvUno(%addr(pStms) : 8);
  rvUno(%addr(nStms) : 4);
  rvUno(%addr(ssHecho) : 512);
end-proc;

dcl-proc rvPon;                // cambia de documento
  dcl-pi *n;
    k int(10) value;
  end-pi;
  if rvPone = k;
    return;
  endif;
  rvMueve(rvPone : *off);
  rvMueve(k : *on);
  rvPone = k;
  rvOlvida();
end-proc;

dcl-proc rvOlvida;             // lo que se recuerda por posiciones, que son de otro documento
  dlOlvida();
  olvidaHuecos();
  elLista = -1;
  cdHasta1 = -1;
  arListo = *off;
end-proc;

dcl-proc rvAnota;              // algo ha cambiado
  dcl-pi *n;
    que    int(10) value;
    motivo pointer value options(*string);
    obj    int(20) value;
  end-pi;
  dcl-s i int(10);
  rvQue = %max(rvQue : que);
  if rvAvisos >= RV_AVISOS;
    return;
  endif;
  for i = 1 to rvAvisos;
    if rvAviso(i) = motivo and rvAvObj(i) = obj;
      return;
    endif;
  endfor;
  rvAvisos += 1;
  rvAviso(rvAvisos) = motivo;
  rvAvObj(rvAvisos) = obj;
end-proc;

// ------------------------------------------------------------------ leer sin depender del documento puesto
// Se salta un valor: devuelve donde acaba, o -1
dcl-proc rvSalta;
  dcl-pi *n int(20);
    k   int(10) value;
    pos int(20) value;
  end-pi;
  dcl-s t    int(10);
  dcl-s prof int(10) inz(0);
  dcl-s q    int(20);
  dow *on;
    t = pieza(rvP(k) : rvN(k) : pos);
    if t = T_FIN;
      return -1;
    elseif t = T_ABREL or t = T_ABRED;
      prof += 1;
    elseif t = T_CIERRAL or t = T_CIERRAD;
      prof -= 1;
    elseif t = T_NUMERO and prof = 0;
      q = rvRefFin(k : tkIni);
      if q >= 0;
        return q;
      endif;
      return pos;
    endif;
    if prof <= 0;
      return %si(prof = 0 : pos : -1);
    endif;
  enddo;
  return -1;
end-proc;

dcl-s rvRefNum int(20);
dcl-s rvRefGen int(20);        // y su generacion
dcl-proc rvRefFin;             // hay un "n g R" en pos? Donde acaba, o -1; el numero queda en rvRefNum
  dcl-pi *n int(20);
    k   int(10) value;
    pos int(20) value;
  end-pi;
  dcl-s n int(20);
  dcl-s f int(20);
  f = pos;
  if pieza(rvP(k) : rvN(k) : f) <> T_NUMERO or not tkEnt or tkNum < 0 or tkNum >= MAXOBJ;
    return -1;
  endif;
  pos = f;
  n = tkNum;
  if pieza(rvP(k) : rvN(k) : f) <> T_NUMERO or not tkEnt;
    return -1;
  endif;
  rvRefGen = tkNum;
  if pieza(rvP(k) : rvN(k) : f) <> T_PALABRA or not esTexto(rvP(k) : tkIni : tkFin : 'R');
    return -1;
  endif;
  rvRefNum = n;
  return f;
end-proc;

dcl-proc rvRef;                // el objeto al que apunta lo que hay en pos, o -1
  dcl-pi *n int(20);
    k   int(10) value;
    pos int(20) value;
  end-pi;
  if pos < 0;
    return -1;
  endif;
  return %si(rvRefFin(k : pos) >= 0 : rvRefNum : -1);
end-proc;

dcl-proc rvValor;              // donde esta el valor de un objeto, o -1
  dcl-pi *n int(20);
    k   int(10) value;
    num int(20) value;
  end-pi;
  dcl-s o int(20) dim(1) based(rvObj(k));
  if num < 0 or num > rvTope(k);
    return -1;
  endif;
  return o(4 * num + 1) - 1;
end-proc;

dcl-proc rvMentira;            // lo que rvHayObj dijo de uno que no esta
  dcl-pi *n int(20);
    k   int(10) value;
    num int(20) value;
  end-pi;
  dcl-s o int(20) dim(1) based(rvObj(k));
  return %si(num > rvTope(k) : 0 : o(4 * num + 2));
end-proc;

dcl-proc rvDe;                 // sigue las referencias
  dcl-pi *n int(20);
    k   int(10) value;
    pos int(20) value;
  end-pi;
  dcl-s i int(10);
  dcl-s n int(20);
  for i = 1 to 8;
    n = rvRef(k : pos);
    if n < 0;
      return pos;
    endif;
    pos = rvValor(k : n);
  endfor;
  return -1;
end-proc;

dcl-s rvVeces int(10);         // cuantas veces estaba la ultima clave buscada
dcl-s rvCierra int(20);        // y donde acaba el diccionario, o -1 si no se cierra bien
dcl-proc rvClave;              // el valor de una clave, tal cual esta en el diccionario; o -1
  dcl-pi *n int(20);
    k     int(10) value;
    dic   int(20) value;
    clave pointer value options(*string);
  end-pi;
  dcl-s q int(20);
  dcl-s v int(20) inz(-1);
  dcl-s t int(10);
  rvVeces = 0;
  rvCierra = -1;
  if dic < 0;
    return -1;
  endif;
  q = dic;
  if pieza(rvP(k) : rvN(k) : q) <> T_ABRED;
    return -1;
  endif;
  dow *on;
    t = pieza(rvP(k) : rvN(k) : q);
    if t = T_CIERRAD;
      rvCierra = q;
      return v;
    elseif t <> T_NOMBRE;
      return v;
    endif;
    if esTexto(rvP(k) : tkIni : tkFin : clave);
      rvVeces += 1;
      if v < 0;
        v = q;
      endif;
    endif;
    q = rvSalta(k : q);
    if q < 0;
      return v;
    endif;
  enddo;
  return v;
end-proc;

dcl-proc rvEsNombre;
  dcl-pi *n ind;
    k     int(10) value;
    pos   int(20) value;
    texto pointer value options(*string);
  end-pi;
  dcl-s q int(20);
  if pos < 0;
    return *off;
  endif;
  q = pos;
  return pieza(rvP(k) : rvN(k) : q) = T_NOMBRE and esTexto(rvP(k) : tkIni : tkFin : texto);
end-proc;

// Los trozos [a, aF) de lo firmado y [b, bF) del fichero, son las mismas piezas, sin contar los blancos?
dcl-proc rvMismo;
  dcl-pi *n ind;
    a  int(20) value;
    aF int(20) value;
    b  int(20) value;
    bF int(20) value;
  end-pi;
  dcl-s t int(10);
  dcl-s i int(20);
  dcl-s f int(20);
  if a < 0 or b < 0 or aF < a or bF < b;
    return *off;
  endif;
  dow *on;
    t = pieza(rvP(2) : aF : a);
    i = tkIni;
    f = tkFin;
    if pieza(rvP(1) : bF : b) <> t;
      return *off;
    endif;
    if t = T_FIN;
      return *on;
    endif;
    if not drIgual(rvP(2) : i : f : rvP(1) : tkIni : tkFin);
      return *off;
    endif;
  enddo;
  return *off;
end-proc;

dcl-proc rvEsta;               // esta ese nombre [i, f) entre los de la lista, que van seguidos de un blanco?
  dcl-pi *n ind;
    k     int(10) value;
    i     int(20) value;
    f     int(20) value;
    lista pointer value;
  end-pi;
  dcl-s l uns(3) dim(1) based(lista);
  dcl-s t uns(3) dim(64);
  dcl-s n int(10);
  dow l(1) <> 0;
    n = 0;
    dow l(1) <> 32;
      n += 1;
      t(n) = l(1);
      lista += 1;
    enddo;
    lista += 1;
    t(n + 1) = 0;
    if esTexto(rvP(k) : i : f : %addr(t));
      return *on;
    endif;
  enddo;
  return *off;
end-proc;

dcl-proc rvLetras;             // el nombre [i, f) del fichero entero, sin sus #xx y acabado en 0. *off si es muy largo o lleva un 0
  dcl-pi *n ind;
    i    int(20) value;
    f    int(20) value;
    pSal pointer value;        // 260 bytes
  end-pi;
  dcl-s b uns(3) dim(1) based(rvP(1));
  dcl-s c uns(3) dim(260) based(pSal);
  dcl-s j int(10) inz(0);
  if f - i > 250;
    return *off;
  endif;
  dow i < f;
    j += 1;
    c(j) = b(i + 1);
    if c(j) = 35 and i + 2 < f;
      if hexa(b(i + 2)) >= 0 and hexa(b(i + 3)) >= 0;
        c(j) = hexa(b(i + 2)) * 16 + hexa(b(i + 3));
        i += 2;
      endif;
    endif;
    if c(j) = 0;
      return *off;
    endif;
    i += 1;
  enddo;
  c(j + 1) = 0;
  return *on;
end-proc;

// El diccionario a de lo firmado y el b del fichero dicen lo mismo, quitadas las claves de la lista? a puede ser -1: uno vacio
dcl-proc rvDic;
  dcl-pi *n ind;
    a     int(20) value;
    b     int(20) value;
    menos pointer value options(*string);
  end-pi;
  dcl-s q  int(20);
  dcl-s v  int(20);
  dcl-s w  int(20);
  dcl-s c  uns(3) dim(260);
  dcl-s n  int(10) inz(0);
  dcl-s m  int(10) inz(0);
  dcl-s t  int(10);
  dcl-s vale ind;
  q = b;
  if b < 0 or pieza(rvP(1) : rvN(1) : q) <> T_ABRED;
    return *off;
  endif;
  dow *on;
    t = pieza(rvP(1) : rvN(1) : q);
    if t = T_CIERRAD;
      leave;
    elseif t <> T_NOMBRE;
      return *off;
    endif;
    if not rvLetras(tkIni : tkFin : %addr(c));
      return *off;
    endif;
    vale = rvEsta(1 : tkIni : tkFin : menos);
    v = q;
    q = rvSalta(1 : q);
    if q < 0;
      return *off;
    endif;
    rvClave(1 : b : %addr(c));
    if rvVeces <> 1;                     // repetida: cada lector puede quedarse con una
      return *off;
    endif;
    if vale;
      iter;
    endif;
    n += 1;
    w = rvClave(2 : a : %addr(c));
    if w < 0 or rvVeces <> 1;
      return *off;
    endif;
    if not rvMismo(w : rvSalta(2 : w) : v : q);
      return *off;
    endif;
  enddo;
  if a < 0;
    return n = 0;
  endif;
  q = a;                                 // y que no falte ninguna
  if pieza(rvP(2) : rvN(2) : q) <> T_ABRED;
    return *off;
  endif;
  dow *on;
    t = pieza(rvP(2) : rvN(2) : q);
    if t = T_CIERRAD;
      return m = n;
    elseif t <> T_NOMBRE;
      return *off;
    endif;
    if not rvEsta(2 : tkIni : tkFin : menos);
      m += 1;
    endif;
    q = rvSalta(2 : q);
    if q < 0;
      return *off;
    endif;
  enddo;
  return *off;
end-proc;

// ------------------------------------------------------------------ abrir lo firmado, y donde esta cada objeto
dcl-proc rvSuelta;             // deja puesto el fichero entero y suelta lo demas
  dcl-s stms pointer dim(MAXOBJ) based(pStms);
  dcl-s i int(20);
  if rvPone = 2;
    if pStms <> *null and nStms > 0;
      for i = 1 to %max(%min(topeObj + 1 : MAXOBJ) : 0);
        libera(stms(i));
      endfor;
    endif;
    libera(pStms);
    libera(pOffs);
    libera(pVolc);
    libera(pPdf);
    pStms = *null;
    pOffs = *null;
    pVolc = *null;
    pPdf = *null;
    rvPone = 1;
    rvMueve(1 : *on);
    rvOlvida();
  endif;
  libera(rvObj(2));
  libera(rvRefs);
  libera(rvBien);
  libera(rvRol);
  rvObj(2) = *null;
  rvRefs = *null;
  rvBien = *null;
  rvRol = *null;
end-proc;

dcl-proc rvAbre;               // los primeros largo bytes del fichero, como documento 2. *off si no se deja abrir
  dcl-pi *n ind;
    largo int(20) value;
  end-pi;
  dcl-s p pointer;
  p = reserva(largo + 1048576);
  if p = *null;
    return *off;
  endif;
  copia(p : pPdf : largo);
  rvPon(2);                              // lo que habia en su caja no vale: se pone todo de nuevo
  pPdf = p;
  nPdf = largo;
  nFich = largo;
  cPdf = largo + 1048576;
  mapeado = *off;
  pOffs = *null;
  pStms = *null;
  pVolc = *null;
  cVolc = 0;
  nTab = 0;
  rehecho = *off;
  tbLista = *off;
  pRaiz = -1;
  reCola = -1;
  ciStm = CI_NADA;
  ciStr = CI_NADA;
  reGasto = 0;
  pError = *null;
  if not vaciaTablas();
    return *off;
  endif;
  if not leeTabla() or rehecho or pError <> *null;
    return *off;
  endif;
  tbLista = *on;
  return pRaiz >= 0;
end-proc;

// Lo que dicen de ese objeto las tablas del documento puesto: 1 que esta, y es verdad; 0 que no; y si no es verdad, un numero negativo
// distinto para cada mentira. objeto() no vale para esto, que con la primera rehace la tabla entera
dcl-proc rvHayObj;
  dcl-pi *n int(20);
    num int(20) value;
  end-pi;
  dcl-s offs int(20) dim(MAXOBJ) based(pOffs);
  dcl-s e int(20);
  dcl-s q int(20);
  dcl-s n int(20) inz(-1);
  e = offs(num + 1);
  if e = 0 and nTab > 0;
    e = entradaTabla(num);
  endif;
  if e < 0;
    return %si(-e - 1 < nPdf : 1 : 0);
  elseif e = 0;
    return 0;
  elseif e >= EN_STM;
    return %si(sacaDeStm(num : e) = 0 : -e : 1);
  endif;
  if e <= nPdf;                          // las dos maneras de leerlo de objeto(): con blancos delante, y las raras
    q = e - 1;
    if pieza(pPdf : nPdf : q) = T_NUMERO and tkNum = num;
      if pieza(pPdf : nPdf : q) = T_NUMERO;
        if pieza(pPdf : nPdf : q) = T_PALABRA and esTexto(pPdf : tkIni : tkFin : 'obj');
          return 1;
        endif;
      endif;
    endif;
  endif;
  olvidaHuecos();
  reComen = 0;
  if e <= nPdf;
    if cabezaObj(e - 1 : n) >= 0 and n = num;
      return 1;
    endif;
  endif;
  return -e;
end-proc;

dcl-s rvMayor int(20);         // el objeto mas alto que alguien nombra, este o no
dcl-s rvEse   int(20) inz(-1); // y cuantas veces se nombra este
dcl-s rvDeEse int(20);
dcl-s rvMienten int(20);       // objetos que no estan donde dice la tabla

// Donde esta cada objeto del documento puesto, que es el k. Con el 2, cuenta ademas quien nombra a quien. *off si la tabla no dice la
// verdad, o si lo que hay que leer se sale de lo razonable
dcl-proc rvRecorre;
  dcl-pi *n ind;
    k int(10) value;
  end-pi;
  dcl-s o    int(20) dim(1) based(rvObj(k));
  dcl-s refs int(10) dim(1) based(rvRefs);
  dcl-s num  int(20);
  dcl-s q    int(20);
  dcl-s p    int(20);
  dcl-s ini  int(20);
  dcl-s r    int(20);
  dcl-s t    int(10);
  dcl-s prof int(10);
  dcl-s gasto int(20) inz(0);
  dcl-s largo int(20);
  dcl-s cuenta ind;
  libera(rvObj(k));
  rvObj(k) = reservaCeros((topeObj + 2) * 4 : 8);
  if rvObj(k) = *null;
    return *off;
  endif;
  rvTope(k) = topeObj;
  rvMayor = topeObj;
  rvDeEse = 0;
  rvMienten = 0;
  for num = 0 to topeObj;
    q = rvHayObj(num);
    if q <= 0;
      o(4 * num + 2) = q;
      rvMienten += %si(q < 0 : 1 : 0);
      iter;
    endif;
    q = objeto(num);
    if rehecho or pError <> *null;
      return *off;
    endif;
    if q < 0;
      iter;
    endif;
    cuenta = k = 2;
    if cuenta;                           // a las tablas de referencias, que tambien nombran objetos, no se les hace caso. Tienen que ser
      p = q;                             // streams: un diccionario que se llame asi es de otra cosa
      if esNombre(claveDirecta(q : '/Type') : '/XRef') and saltaValor(p);
        cuenta = pieza(pPdf : nPdf : p) <> T_PALABRA or not esTexto(pPdf : tkIni : tkFin : 'stream');
      endif;
    endif;
    p = q;
    ini = -1;
    prof = 0;
    dow *on;
      r = referencia(p);
      if r >= 0;
        if ini < 0;
          ini = q;
        endif;
        if cuenta and r < rvNRefs;
          refs(r + 1) += 1;
        endif;
        rvMayor = %max(rvMayor : r);
        rvDeEse += %si(r = rvEse : 1 : 0);
      else;
        t = pieza(pPdf : nPdf : p);
        if t = T_FIN;
          return *off;
        endif;
        if ini < 0;
          ini = tkIni;
        endif;
        if t = T_ABREL or t = T_ABRED;
          prof += 1;
        elseif t = T_CIERRAL or t = T_CIERRAD;
          prof -= 1;
        endif;
      endif;
      if prof <= 0;
        leave;
      endif;
    enddo;
    gasto += p - q;
    if prof < 0 or gasto > 16 * nPdf + 1000000;
      return *off;
    endif;
    o(4 * num + 1) = ini + 1;
    o(4 * num + 2) = p;
    if aqui1(ini) = 60;                  // un diccionario: quiza lleve datos detras
      r = p;
      if pieza(pPdf : nPdf : r) = T_PALABRA and esTexto(pPdf : tkIni : tkFin : 'stream');
        r = sitioStream(q : largo);
        if r < 0;
          return *off;
        endif;
        gasto += tkIni - q - largo + %si(largoMal(q : largo) : largo : 0);
        o(4 * num + 3) = r + 1;
        o(4 * num + 4) = largo;
      endif;
    endif;
  endfor;
  rvP(k) = pPdf;
  rvN(k) = nPdf;
  return not rehecho;
end-proc;

dcl-s rvDonde int(20);         // donde esta la ultima tabla de referencias
dcl-s rvDeStm ind;             // y si es un stream
dcl-proc rvCola;               // el diccionario del ultimo trailer, o -1. El que va detras de su tabla: en un PDF para la web no es el del final
  dcl-pi *n int(20);
    k   int(10) value;
    fin int(20) value;
  end-pi;
  dcl-s i int(20);
  dcl-s q int(20);
  dcl-s t int(10);
  dcl-s b uns(3) dim(1) based(rvP(k));
  i = fin - 9;
  dow i > 0 and i > fin - 2048 and (b(i + 1) <> 115 or iguales(rvP(k) + i : 'startxref' : 9) <> 0);
    i -= 1;
  enddo;
  if i <= 0 or i <= fin - 2048;
    return -1;
  endif;
  q = i + 9;
  if pieza(rvP(k) : rvN(k) : q) <> T_NUMERO or tkNum < 0 or tkNum >= fin;
    return -1;
  endif;
  rvDonde = tkNum;
  q = rvDonde;
  t = pieza(rvP(k) : fin : q);
  rvDeStm = t = T_NUMERO;
  if rvDeStm;                            // n g obj
    pieza(rvP(k) : fin : q);
    if pieza(rvP(k) : fin : q) <> T_PALABRA or not esTexto(rvP(k) : tkIni : tkFin : 'obj');
      return -1;
    endif;
    return q;
  endif;
  if t <> T_PALABRA or not esTexto(rvP(k) : tkIni : tkFin : 'xref');
    return -1;
  endif;
  dow *on;                               // numeros, n y f, hasta la palabra trailer
    t = pieza(rvP(k) : fin : q);
    if t = T_PALABRA and esTexto(rvP(k) : tkIni : tkFin : 'trailer');
      return q;
    endif;
    if t <> T_NUMERO and (t <> T_PALABRA or tkFin - tkIni <> 1);
      return -1;
    endif;
  enddo;
  return -1;
end-proc;

// ------------------------------------------------------------------ que cambios son de los que se esperan
dcl-proc rvPapel;              // apunta que ese objeto de lo firmado es tal cosa, y que quien lo nombra es quien toca
  dcl-pi *n;
    num int(20) value;
    rol int(10) value;
  end-pi;
  dcl-s bien int(10) dim(1) based(rvBien);
  dcl-s r    uns(3) dim(1) based(rvRol);
  if num < 0 or num >= rvNRefs;
    return;
  endif;
  if r(num + 1) <> 0 and r(num + 1) <> rol;
    return;
  endif;
  r(num + 1) = rol;
  bien(num + 1) += 1;
end-proc;

dcl-proc rvPapelDss;           // /DSS y lo que cuelga de el
  dcl-pi *n;
    pos   int(20) value;
    hondo int(10) value;
  end-pi;
  dcl-s q int(20);
  dcl-s f int(20);
  dcl-s t int(10);
  dcl-s n int(20);
  if pos < 0 or hondo > 4;
    return;
  endif;
  n = rvRef(2 : pos);
  if n >= 0;
    rvPapel(n : RO_DATOS);
    rvPapelDss(rvValor(2 : n) : hondo + 1);
    return;
  endif;
  f = rvSalta(2 : pos);
  q = pos;
  t = pieza(rvP(2) : rvN(2) : q);
  if t <> T_ABREL and t <> T_ABRED;
    return;
  endif;
  dow q < f;
    n = rvRef(2 : q);
    if n >= 0;
      q = rvRefFin(2 : q);
      rvPapel(n : RO_DATOS);
      if hondo < 4;
        rvPapelDss(rvValor(2 : n) : hondo + 1);
      endif;
    else;
      pieza(rvP(2) : rvN(2) : q);
    endif;
  enddo;
end-proc;

dcl-proc rvEsSig;              // es un campo de firma? Lo puede decir su padre
  dcl-pi *n ind;
    k   int(10) value;
    dic int(20) value;
  end-pi;
  dcl-s v int(20);
  dcl-s i int(10);
  for i = 1 to 8;
    v = rvClave(k : dic : '/FT');
    if v >= 0 or rvVeces > 0;
      return rvVeces = 1 and rvEsNombre(k : rvDe(k : v) : '/Sig');
    endif;
    dic = rvDe(k : rvClave(k : dic : '/Parent'));
    if dic < 0;
      return *off;
    endif;
  endfor;
  return *off;
end-proc;

// Pinta algo ese campo? Con /AP, o con lo que hay lectores que dibujan sin el, si tiene sitio donde
dcl-proc rvPinta;
  dcl-pi *n ind;
    dic int(20) value;
  end-pi;
  dcl-s q int(20);
  dcl-s n float(8) dim(4);
  dcl-s i int(10);
  if rvClave(1 : dic : '/AP') < 0 and rvClave(1 : dic : '/MK') < 0 and rvClave(1 : dic : '/BS') < 0 and rvClave(1 : dic : '/Border') < 0;
    return *off;
  endif;
  q = rvDe(1 : rvClave(1 : dic : '/Rect'));
  if q < 0 or pieza(rvP(1) : rvN(1) : q) <> T_ABREL;
    return *off;
  endif;
  for i = 1 to 4;
    if pieza(rvP(1) : rvN(1) : q) <> T_NUMERO;
      return *on;                        // no se sabe: que se diga
    endif;
    n(i) = tkNum;
  endfor;
  return n(1) <> n(3) and n(2) <> n(4);
end-proc;

// Ese campo, que es nuevo o ha cambiado, lleva una firma posterior a lo firmado y comprobada, el o el que tenga por encima? Si no, lo apunta
dcl-proc rvFirmado;
  dcl-pi *n;
    dic int(20) value;
    num int(20) value;         // su objeto
  end-pi;
  dcl-s v int(20) inz(-1);
  dcl-s i int(10);
  dcl-s j int(10);
  for i = 1 to 8;
    v = rvClave(1 : dic : '/V');
    if v >= 0;
      leave;
    endif;
    v = rvDe(1 : rvClave(1 : dic : '/Parent'));
    if v < 0;
      rvAnota(RV_CAMBIA : 'hay un campo de firma nuevo, sin firmar' : num);
      return;
    endif;
    dic = v;
    v = -1;
  endfor;
  j = 0;
  if v >= 0 and rvVeces = 1;
    j = fiPosterior(rvDe(1 : v) : dic);
  endif;
  if j = 0;
    rvAnota(RV_CAMBIA : 'un campo de firma dice que esta firmado, y no lleva una firma posterior y suya' : num);
  elseif fiFirme(j) = RE_MAL;
    rvAnota(RV_CAMBIA : 'la firma de detras no esta integra' : num);
  elseif fiFirme(j) <> RE_BIEN;
    rvAnota(RV_NOSE : 'la firma de detras no se ha podido comprobar' : num);
  else;
    rvNuevas += 1;
    rvPersona = rvPersona or not fiSello(j);
  endif;
end-proc;

// La lista de lo firmado, a (-1 si no la habia), sigue entera al principio de la b, y lo que se anade son campos de firma nuevos?
dcl-proc rvLista;
  dcl-pi *n ind;
    a     int(20) value;
    b     int(20) value;
    anota ind value;           // es una lista de anotaciones, y no de campos
  end-pi;
  dcl-s refs int(10) dim(1) based(rvRefs);
  dcl-s n   int(20);
  dcl-s aF  int(20);
  dcl-s bF  int(20);
  dcl-s d   int(20);
  dcl-s x   int(20);
  if a >= 0;
    a = rvDe(2 : a);
    if a < 0 or pieza(rvP(2) : rvN(2) : a) <> T_ABREL;
      return *off;
    endif;
  endif;
  b = rvDe(1 : b);
  if b < 0 or pieza(rvP(1) : rvN(1) : b) <> T_ABREL;
    return *off;
  endif;
  dow a >= 0;
    x = a;
    if pieza(rvP(2) : rvN(2) : x) = T_CIERRAL;
      leave;
    endif;
    aF = rvSalta(2 : a);
    bF = rvSalta(1 : b);
    if aF < 0 or bF < 0 or not rvMismo(a : aF : b : bF);
      return *off;
    endif;
    a = aF;
    b = bF;
  enddo;
  dow *on;
    x = b;
    if pieza(rvP(1) : rvN(1) : x) = T_CIERRAL;
      return *on;
    endif;
    n = rvRef(1 : b);
    if n < 0;
      return *off;
    endif;
    b = rvRefFin(1 : b);
    if rvValor(2 : n) >= 0;              // tiene que ser nuevo, y que lo firmado no lo nombrara ya
      return *off;
    endif;
    if n < rvNRefs;
      if refs(n + 1) > 0;
        return *off;
      endif;
    endif;
    d = rvValor(1 : n);
    if d < 0 or not rvEsSig(1 : d);
      return *off;
    endif;
    if not rvDic(-1 : d : '/Type /Subtype /FT /T /TU /TM /Ff /F /P /V /Rect /AP /MK /BS /Border /DA /Q /DR /Lock /SV /H /NM /M /C /Parent '
       + '/Kids /StructParent /Contents /Lang ');
      return *off;                       // lleva algo que no es de un campo de firma, o repetido
    endif;
    rvFirmado(d : n);
    if anota;
      if not rvEsNombre(1 : rvDe(1 : rvClave(1 : d : '/Subtype')) : '/Widget');
        return *off;
      endif;
      rvAspecto = rvAspecto or rvPinta(d);
    endif;
  enddo;
  return *off;
end-proc;

dcl-proc rvForm;               // /AcroForm, antes (o -1) y ahora
  dcl-pi *n ind;
    a int(20) value;
    b int(20) value;
  end-pi;
  dcl-s f int(20);
  dcl-s g int(20);
  if a < 0;
    if not rvDic(-1 : b : '/Fields /SigFlags /DR /DA ');
      return *off;
    endif;
    return rvLista(-1 : rvClave(1 : b : '/Fields') : *off);
  endif;
  if not rvDic(a : b : '/Fields /SigFlags ');
    return *off;
  endif;
  f = rvClave(2 : a : '/Fields');
  g = rvClave(1 : b : '/Fields');
  if f >= 0 and rvRef(2 : f) >= 0 and rvRef(2 : f) = rvRef(1 : g);
    return *on;                          // la misma lista, que si ha cambiado ya saldra
  endif;
  return rvLista(f : g : *off);
end-proc;

dcl-proc rvCatalogo;
  dcl-pi *n ind;
    a int(20) value;
    b int(20) value;
  end-pi;
  dcl-s f int(20);
  dcl-s g int(20);
  if not rvDic(a : b : '/AcroForm /DSS /Extensions /Metadata /Version ');
    return *off;
  endif;
  if rvClave(1 : b : '/DSS') >= 0;
    rvQue = %max(rvQue : RV_DATOS);
  endif;
  f = rvClave(2 : a : '/Metadata');
  g = rvClave(1 : b : '/Metadata');
  if f >= 0 or g >= 0;
    if not rvMismo(f : %si(f < 0 : -1 : rvSalta(2 : f)) : g : %si(g < 0 : -1 : rvSalta(1 : g)));
      rvAnota(RV_DATOS : 'cambian los metadatos' : rvNRaiz);
    endif;
  endif;
  f = rvClave(2 : a : '/AcroForm');
  g = rvClave(1 : b : '/AcroForm');
  if f < 0 and g < 0;
    return *on;
  endif;
  if f >= 0 and rvRef(2 : f) >= 0 and rvRef(2 : f) = rvRef(1 : g);
    return *on;
  endif;
  return rvForm(rvDe(2 : f) : rvDe(1 : g));
end-proc;

dcl-proc rvPagina;             // una pagina a la que solo le han puesto campos de firma
  dcl-pi *n ind;
    a int(20) value;
    b int(20) value;
  end-pi;
  dcl-s f int(20);
  dcl-s g int(20);
  if not rvDic(a : b : '/Annots ');
    return *off;
  endif;
  f = rvClave(2 : a : '/Annots');
  g = rvClave(1 : b : '/Annots');
  if f >= 0 and rvRef(2 : f) >= 0 and rvRef(2 : f) = rvRef(1 : g);
    return *on;
  endif;
  return rvLista(f : g : *on);
end-proc;

dcl-proc rvStream;             // tiene datos detras?
  dcl-pi *n ind;
    k   int(10) value;
    num int(20) value;
  end-pi;
  dcl-s o int(20) dim(1) based(rvObj(k));
  return o(4 * num + 3) > 0;
end-proc;

dcl-s rvNRaiz  int(20);        // objetos de lo firmado: el catalogo, el formulario, su lista de campos y /Info
dcl-s rvNForm  int(20);
dcl-s rvNCampos int(20);
dcl-s rvNInfo  int(20);

dcl-proc rvCambiado;           // un objeto que estaba y ya no es igual
  dcl-pi *n;
    num int(20) value;
  end-pi;
  dcl-s refs int(10) dim(1) based(rvRefs);
  dcl-s bien int(10) dim(1) based(rvBien);
  dcl-s rol  uns(3) dim(1) based(rvRol);
  dcl-s a int(20);
  dcl-s b int(20);
  dcl-s solo ind;
  dcl-s stm ind;
  a = rvValor(2 : num);
  b = rvValor(1 : num);
  stm = rvStream(1 : num) or rvStream(2 : num);
  solo = refs(num + 1) = bien(num + 1);
  if num = rvNRaiz;
    if stm or not rvCatalogo(a : b);
      rvAnota(RV_CAMBIA : 'cambia el catalogo del documento' : num);
    endif;
    return;
  endif;
  if num = rvNForm and refs(num + 1) = 1;
    if stm or not rvForm(a : b);
      rvAnota(RV_CAMBIA : 'cambia el formulario' : num);
    endif;
    return;
  endif;
  if num = rvNCampos and refs(num + 1) = 1;
    if stm or not rvLista(a : b : *off);
      rvAnota(RV_CAMBIA : 'cambia la lista de campos del formulario' : num);
    endif;
    return;
  endif;
  if rol(num + 1) = RO_ANOTA and solo;
    if stm or not rvLista(a : b : *on);
      rvAnota(RV_CAMBIA : 'cambian las anotaciones de una pagina' : num);
    endif;
    return;
  endif;
  if rol(num + 1) = RO_DATOS and solo;
    rvQue = %max(rvQue : RV_DATOS);
    return;
  endif;
  if num = rvNInfo and refs(num + 1) = 0 or rol(num + 1) = RO_META and solo;
    rvAnota(RV_DATOS : 'cambian los metadatos' : num);
    return;
  endif;
  if refs(num + 1) = 0 and rvEsNombre(2 : rvClave(2 : a : '/Type') : '/XRef') and rvEsNombre(1 : rvClave(1 : b : '/Type') : '/XRef');
    return;
  endif;
  if refs(num + 1) = 0 and rvEsNombre(2 : rvClave(2 : a : '/Type') : '/ObjStm') and rvEsNombre(1 : rvClave(1 : b : '/Type') : '/ObjStm');
    return;
  endif;
  if not stm and rvEsNombre(2 : rvClave(2 : a : '/Type') : '/Page');
    if not rvPagina(a : b);
      rvAnota(RV_CAMBIA : 'cambia una pagina' : num);
    endif;
    return;
  endif;
  if not stm and rvEsSig(2 : a);
    if rvDic(a : b : '/V /AP /M /F ');
      rvFirmado(b : num);
      rvAspecto = rvAspecto or rvPinta(b);
    else;
      rvAnota(RV_CAMBIA : 'cambia un campo de firma' : num);
    endif;
    return;
  endif;
  if not stm and (rvClave(2 : a : '/FT') >= 0 or rvClave(2 : a : '/T') >= 0);
    rvAnota(RV_CAMBIA : 'cambia un campo del formulario' : num);
    return;
  endif;
  rvAnota(RV_CAMBIA : %si(stm : 'cambian los datos de un objeto' : 'cambia un objeto') : num);
end-proc;

dcl-proc rvIgualObj;           // el mismo objeto, byte a byte, en los dos?
  dcl-pi *n ind;
    num int(20) value;
  end-pi;
  dcl-s a int(20) dim(1) based(rvObj(2));
  dcl-s b int(20) dim(1) based(rvObj(1));
  dcl-s i int(20);
  i = 4 * num;
  if a(i + 1) = b(i + 1) and a(i + 2) = b(i + 2) and a(i + 3) = b(i + 3) and a(i + 4) = b(i + 4) and a(i + 1) <= rvN(2)
     and b(i + 1) <= nFich;
    if a(i + 2) <= rvLargo;              // el mismo trozo del fichero
      return *on;
    endif;
  endif;
  if not drIgual(rvP(2) : a(i + 1) - 1 : a(i + 2) : rvP(1) : b(i + 1) - 1 : b(i + 2)) or (a(i + 3) > 0) <> (b(i + 3) > 0);
    return *off;
  endif;
  if a(i + 3) = 0;
    return *on;
  endif;
  return drIgual(rvP(2) : a(i + 3) - 1 : a(i + 3) - 1 + a(i + 4) : rvP(1) : b(i + 3) - 1 : b(i + 3) - 1 + b(i + 4));
end-proc;

dcl-s rvLargo int(20);         // bytes de lo firmado

// Que ha pasado detras del byte largo. Deja la respuesta en rvQue, rvAspecto y rvAviso, y puesto el fichero entero
dcl-proc rvCompara;
  dcl-pi *n;
    largo int(20) value;
  end-pi;
  dcl-s refs int(10) dim(1) based(rvRefs);
  dcl-s num  int(20);
  dcl-s a    int(20);
  dcl-s b    int(20);
  dcl-s c1   int(20);
  dcl-s c2   int(20);
  dcl-s nR1  int(20) inz(-1);
  dcl-s bien ind;
  dcl-s d1   int(20);
  dcl-s d2   int(20);
  rvQue = RV_NADA;
  rvAspecto = *off;
  rvAvisos = 0;
  rvNuevas = 0;
  rvPersona = *off;
  fiEstrena();
  rvLargo = largo;
  if largo = nFich;
    return;
  endif;
  rvQue = RV_IGUAL;
  if not rvHay1 and tbLista and not rehecho;
    rvHay1 = rvRecorre(1);
    pError = *null;
  endif;
  if not rvHay1 or rehecho;
    rvAnota(RV_NOSE : 'la tabla de objetos del fichero esta mal' : -1);
    return;
  endif;
  for num = 0 to rvTope(1);
    if rvValor(1 : num) >= 0 and nR1 < 0;
      if objeto(num) = pRaiz;
        nR1 = num;
      endif;
    endif;
  endfor;
  rvP(1) = pPdf;                         // puede haberse movido desde entonces
  rvN(1) = nPdf;
  c1 = rvCola(1 : nFich);
  d1 = rvDonde;
  bien = rvAbre(largo);
  if bien;
    rvNRefs = %max(rvTope(1) : topeObj) + 1;
    rvRefs = reservaCeros(rvNRefs + 1 : 4);
    rvBien = reservaCeros(rvNRefs + 1 : 4);
    rvRol = reservaCeros(rvNRefs + 1 : 1);
    bien = rvRefs <> *null and rvBien <> *null and rvRol <> *null;
  endif;
  if bien;
    bien = rvRecorre(2);
  endif;
  if not bien;
    rvAnota(RV_NOSE : 'lo firmado no se puede leer como un PDF por separado' : -1);
    pError = *null;
    rvSuelta();
    return;
  endif;
  // que es cada cosa en lo firmado
  c2 = rvCola(2 : largo);
  d2 = rvDonde;
  rvNRaiz = -1;
  for num = 0 to rvTope(2);
    a = rvValor(2 : num);
    if a < 0;
      iter;
    endif;
    if rvNRaiz < 0;
      if objeto(num) = pRaiz;
        rvNRaiz = num;
      endif;
    endif;
    if aqui1(a) = 60 and not rvStream(2 : num);
      if rvEsNombre(2 : rvClave(2 : a : '/Type') : '/Page');
        rvPapel(rvRef(2 : rvClave(2 : a : '/Annots')) : RO_ANOTA);
      endif;
    elseif rvStream(2 : num) and (refs(num + 1) > 0 or num = rvNRaiz);
      if num = rvNRaiz or rvEsNombre(2 : rvClave(2 : a : '/Type') : '/XRef');            // nadie tiene por que nombrar una tabla
        rvAnota(RV_CAMBIA : 'lo firmado usa una tabla de referencias como si fuera otra cosa' : num);
      endif;
    endif;
  endfor;
  a = rvValor(2 : rvNRaiz);
  rvNForm = rvRef(2 : rvClave(2 : a : '/AcroForm'));
  rvNCampos = rvRef(2 : rvClave(2 : rvDe(2 : rvClave(2 : a : '/AcroForm')) : '/Fields'));
  rvPapelDss(rvClave(2 : a : '/DSS') : 0);
  rvPapel(rvRef(2 : rvClave(2 : a : '/Metadata')) : RO_META);
  rvNInfo = rvRef(2 : rvClave(2 : c2 : '/Info'));
  rvPon(1);
  // la raiz y el cifrado, los mismos
  a = rvRef(2 : rvClave(2 : c2 : '/Root'));
  b = rvRef(1 : rvClave(1 : c1 : '/Root'));
  if a < 0 or a <> b or rvNRaiz <> a or nR1 <> a;
    rvAnota(RV_CAMBIA : 'el documento empieza en otro catalogo' : -1);
  endif;
  a = rvClave(2 : c2 : '/Encrypt');
  b = rvClave(1 : c1 : '/Encrypt');
  if a >= 0 and b >= 0;
    if not rvMismo(a : rvSalta(2 : a) : b : rvSalta(1 : b));
      rvAnota(RV_CAMBIA : 'cambia el cifrado' : -1);
    endif;
  elseif a >= 0 or b >= 0;
    rvAnota(RV_CAMBIA : 'cambia el cifrado' : -1);
  endif;
  a = rvClave(2 : c2 : '/Info');
  b = rvClave(1 : c1 : '/Info');
  if a >= 0 or b >= 0;
    if not rvMismo(a : %si(a < 0 : -1 : rvSalta(2 : a)) : b : %si(b < 0 : -1 : rvSalta(1 : b)));
      rvAnota(RV_DATOS : 'cambian los metadatos' : -1);
    endif;
  endif;
  for num = 0 to %max(rvTope(1) : rvTope(2));
    a = rvValor(2 : num);
    b = rvValor(1 : num);
    if a >= 0 and b >= 0;
      if not rvIgualObj(num);
        rvCambiado(num);
      endif;
    elseif a >= 0 and refs(num + 1) > 0;
      rvAnota(RV_CAMBIA : 'falta un objeto que estaba' : num);
    elseif b >= 0 and refs(num + 1) > 0;
      rvAnota(RV_CAMBIA : 'aparece un objeto que lo firmado ya nombraba' : num);
    elseif a < 0 and b < 0 and refs(num + 1) > 0;
      if rvMentira(1 : num) <> rvMentira(2 : num);
        rvAnota(RV_CAMBIA : 'la tabla cambia lo que dice de un objeto que no esta' : num);
      endif;
    endif;
  endfor;
  if rvNuevas > 0;
    rvQue = %max(rvQue : RV_FIRMA);
  endif;
  if rvQue < RV_CAMBIA;
    if fiDespues(largo);
      rvAnota(RV_CAMBIA : 'hay cambios detras de otra firma posterior' : -1);
    elseif c1 < 0 or c2 < 0;
      rvAnota(RV_NOSE : 'no se entiende la cola del fichero' : -1);
    elseif not anLimpio(d1 : d2 : c2);
      rvAnota(RV_NOSE : anPor : -1);
      pError = *null;
    endif;
  endif;
  rvPon(2);
  rvSuelta();
end-proc;
