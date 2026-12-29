**FREE
// Fiuu-Boom: piezas, objetos, tabla de referencias y arbol de paginas.
// Un valor del PDF se maneja por su posicion en el fichero (-1 = no esta).

dcl-c T_FIN     0;
dcl-c T_NUMERO  1;
dcl-c T_NOMBRE  2;
dcl-c T_CADENA  3;
dcl-c T_ABREL   4;   // [
dcl-c T_CIERRAL 5;
dcl-c T_ABRED   6;   // <<
dcl-c T_CIERRAD 7;
dcl-c T_PALABRA 8;
dcl-c T_ABREP   9;   // {
dcl-c T_CIERRAP 10;
dcl-c MAXOBJ    8388608;

dcl-s pPdf    pointer;
dcl-s nPdf    int(20);
dcl-s mapeado ind;              // el fichero esta mapeado: pPdf no cambia de sitio
dcl-s pOffs   pointer;          // posicion de cada objeto + 1 (0 = no hay)
dcl-s rehecho ind;
dcl-s tbLista ind;              // la tabla del fichero se leyo bien
dcl-s pRaiz   int(20) inz(-1);  // valor de /Root
dcl-s reCola  int(20) inz(-1);  // al rehacer la tabla: el ultimo diccionario con /Encrypt
dcl-s reGasto int(20);          // bytes de diccionario leidos al buscar la tabla o los objetos: lo que no se cierra se lee hasta el final
dcl-s reComen int(20);          // y los de comentarios saltados al buscar cabeceras de objetos
dcl-s huIni   int(20) dim(2);   // los ultimos saltados detras del numero y detras de la generacion: desde cualquier % de dentro se
dcl-s huFin   int(20) dim(2);   // sale al mismo sitio
dcl-s blIni   int(20) dim(2);   // y lo mismo con los blancos de delante
dcl-s blFin   int(20) dim(2);

// Ultima pieza leida
dcl-s tkIni   int(20);
dcl-s tkFin   int(20);
dcl-s tkNum   float(8);
dcl-s tkReal float(8);        // el mismo numero, sin acotar (para las matrices)
dcl-s tkEnt   ind;

dcl-proc esBlanco;
  dcl-pi *n ind;
    c int(10) value;
  end-pi;
  return c = 32 or (c >= 9 and c <= 13 and c <> 11) or c = 0;
end-proc;

dcl-proc esDelim;
  dcl-pi *n ind;
    c int(10) value;
  end-pi;
  return c = 40 or c = 41 or c = 60 or c = 62 or c = 91 or c = 93 or c = 123 or c = 125 or c = 47 or c = 37;
end-proc;

dcl-s piPot  float(8) dim(16);         // potencias de 10
dcl-s piEnt  int(20) dim(16);
dcl-s piTipo uns(3) dim(256);          // 1 blanco, 2 delimitador, 3 cifra, 4 signo o punto, 0 lo demas
dcl-s piCeros uns(20);                 // ocho cifras 0 seguidas
dcl-s piSube  uns(20);                 // lo que sumado a una cifra (0-9) se queda justo sin pasar de 127, ocho veces
dcl-s piAlto  uns(20);                 // el bit de mas peso, ocho veces
dcl-proc piPrepara;
  dcl-s i int(10);
  piCeros = 0;
  piSube = 0;
  piAlto = 0;
  for i = 1 to 8;
    piCeros = piCeros * 256 + 48;
    piSube = piSube * 256 + 118;
    piAlto = piAlto * 256 + 128;
  endfor;
  for i = 0 to 255;
    piTipo(i + 1) = %si(esBlanco(i) : 1 : %si(esDelim(i) : 2 : %si(i >= 48 and i <= 57 : 3 :
                    %si(i = 43 or i = 45 or i = 46 : 4 : 0))));
  endfor;
  piEnt(1) = 1;
  piPot(1) = 1;
  for i = 2 to 16;
    piPot(i) = piPot(i - 1) * 10;
    piEnt(i) = piEnt(i - 1) * 10;
  endfor;
end-proc;

// Las cifras seguidas que hay en p, siete como mucho, de una vez: cuantas son (8 si hay mas) y, en val, lo que valen. Mira 8 bytes.
dcl-proc piCifras;
  dcl-pi *n int(10);
    p   pointer value;
    val int(20);
  end-pi;
  dcl-s v uns(20);
  dcl-s m uns(20);
  dcl-s k int(10);
  copia(%addr(v) : p : 8);
  v = %bitxor(v : piCeros);
  m = %bitand(%bitor(v + piSube : v) : piAlto);      // marcado lo que no es cifra; detras de lo primero, da igual
  if m = 0;
    return 8;
  endif;
  k = %shr(%ceros(m) : 3);
  v = %shl(%shl(v : 56 - 8 * k) : 8);                // las de delante, ceros
  v = v * 10 + %shr(v : 8);                          // de dos en dos, y todas
  v = %bitand(v : 1095216660735) * 4294967296000100 + %bitand(%shr(v : 16) : 1095216660735) * 42949672960001;
  val = %shr(v : 32);
  return k;
end-proc;

// Pasa de ocho en ocho los bytes iguales al que hay en i, sin llegar mas alla de n
dcl-proc saltaIguales;
  dcl-pi *n int(20);
    pBuf pointer value;
    i    int(20) value;
    n    int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(pBuf);
  dcl-s v uns(20);
  v = b(i + 1);
  v = v * ME_UNOS;
  dow i + 8 <= n;
    if fzLee8(pBuf + i) <> v;
      leave;
    endif;
    i += 8;
  enddo;
  return i;
end-proc;

// Lee la pieza que empieza en pos (base 0) y deja pos detras.
dcl-proc pieza;
  dcl-pi *n int(10);
    pBuf pointer value;
    n    int(20) value;
    pos  int(20);
  end-pi;
  dcl-s b     uns(3) dim(1) based(pBuf);
  dcl-s i     int(20);
  dcl-s c     int(10);
  dcl-s prof  int(10);
  dcl-s signo float(8);
  dcl-s val   float(8);
  dcl-s esc   float(8);
  dcl-s punto ind;
  dcl-s cifras int(10);
  dcl-s ente  int(20);
  dcl-s decim int(10);
  dcl-s cola1 int(20);
  dcl-s mucho int(20);
  i = pos;
  mucho = i + 16;
  dow i < n and piTipo(b(i + 1) + 1) = 1;
    i += 1;
    if i = mucho;                     // quiza sean miles
      ente = saltaIguales(pBuf : i - 1 : n);
      i = %max(i : ente);
    endif;
  enddo;
  // lo mas corriente: un numero con siete cifras como mucho antes del punto y otras tantas detras, y un blanco
  if i + 20 <= n and piTipo(b(i + 1) + 1) >= 3;
    tkIni = i;
    c = b(i + 1);
    i += %si(c = 45 or c = 43 : 1 : 0);
    signo = %si(c = 45 : -1 : 1);
    cifras = piCifras(pBuf + i : ente);
    i += cifras;
    decim = 0;
    cola1 = 0;
    punto = b(i + 1) = 46;
    if punto and cifras < 8;
      i += 1;
      decim = piCifras(pBuf + i : cola1);
      i += decim;
    endif;
    if cifras < 8 and decim < 8 and cifras + decim > 0 and piTipo(b(i + 1) + 1) = 1;
      tkNum = signo * ((ente * piEnt(decim + 1) + cola1) / piPot(decim + 1));
      tkReal = tkNum;
      tkEnt = not punto;
      tkFin = i;
      pos = i;
      return T_NUMERO;
    endif;
    i = tkIni;
  endif;
  dow i < n;
    c = b(i + 1);
    if c = 37;                        // % comentario
      dow i < n and b(i + 1) <> 10 and b(i + 1) <> 13;
        i += 1;
      enddo;
    elseif esBlanco(c);
      i += 1;
    else;
      leave;
    endif;
  enddo;
  tkIni = i;
  tkFin = i;
  pos = i;
  if i >= n;
    return T_FIN;
  endif;
  c = b(i + 1);
  i += 1;

  if (c >= 48 and c <= 57) or c = 43 or c = 45 or c = 46;
    signo = 1;
    val = 0;
    esc = 1;
    cifras = 0;
    punto = *off;
    if c = 43 or c = 45;
      if c = 45;
        signo = -1;
        dow i < n and b(i + 1) = 45;     // --5: los hay, y todos leen -5
          i += 1;
        enddo;
      endif;
    else;
      i -= 1;
    endif;
    ente = 0;                         // hasta 15 cifras caben justas en un float(8): con enteros
    decim = 0;
    dow i < n and cifras < 15;
      c = b(i + 1);
      if c >= 48 and c <= 57;
        cifras += 1;
        ente = ente * 10 + c - 48;
        decim += %si(punto : 1 : 0);
      elseif c = 46 and not punto;
        punto = *on;
      else;
        leave;
      endif;
      i += 1;
    enddo;
    val = ente;
    esc = piPot(decim + 1);
    dow i < n;
      c = b(i + 1);
      if c >= 48 and c <= 57;
        cifras += 1;
        val = val * 10 + (c - 48);
        if punto;
          esc *= 10;
        endif;
      elseif c = 46 and not punto;
        punto = *on;
      else;
        leave;
      endif;
      i += 1;
    enddo;
    if cifras > 0 and i < n and b(%min(i + 1 : n)) = 45;       // 20-30: vale 20
      cola1 = i;
      dow cola1 < n and ((b(cola1 + 1) >= 48 and b(cola1 + 1) <= 57) or b(cola1 + 1) = 45 or b(cola1 + 1) = 46);
        cola1 += 1;
      enddo;
      if cola1 >= n or esBlanco(b(%min(cola1 + 1 : n))) or esDelim(b(%min(cola1 + 1 : n)));
        i = cola1;
      endif;
    endif;
    if cifras > 0 and (i >= n or esBlanco(b(i + 1)) or esDelim(b(i + 1)));
      // acotado, para que pasarlo a entero este siempre definido
      tkNum = signo * %min(val / esc : 1000000000000000.0);
      if not (val < 1e300 and esc < 1e300);
        tkNum = 0;
      endif;
      tkReal = tkNum;
      if %abs(tkNum) = 1000000000000000.0;
        tkReal = signo * (val / esc);
      endif;
      tkEnt = not punto;
      tkFin = i;
      pos = i;
      return T_NUMERO;
    endif;
    if cifras = 0 and (i >= n or esBlanco(b(%min(i + 1 : n))) or esDelim(b(%min(i + 1 : n))));
      tkNum = 0;                      // un signo o un punto sueltos valen 0, como en todos los lectores
      tkReal = 0;
      tkEnt = not punto;
      tkFin = i;
      pos = i;
      return T_NUMERO;
    endif;
    i = tkIni + 1;
  elseif c = 47;                      // /Nombre
    dow i < n and not esBlanco(b(i + 1)) and not esDelim(b(i + 1));
      i += 1;
    enddo;
    tkFin = i;
    pos = i;
    return T_NOMBRE;
  elseif c = 40;                      // (cadena)
    prof = 1;
    dow i < n and prof > 0;
      c = b(i + 1);
      if c = 92;
        i += 1;
      elseif c = 40;
        prof += 1;
      elseif c = 41;
        prof -= 1;
      endif;
      i += 1;
    enddo;
    pos = %min(i : n);
    tkFin = pos;
    return T_CADENA;
  elseif c = 60 or c = 62;
    if i < n and b(i + 1) = c;
      pos = i + 1;
      tkFin = pos;
      if c = 60;
        return T_ABRED;
      endif;
      return T_CIERRAD;
    endif;
    dow c = 60 and i < n and b(i + 1) <> 62;
      i += 1;
    enddo;
    pos = %min(i + 1 : n);
    tkFin = pos;
    return T_CADENA;
  elseif esDelim(c);
    pos = i;
    tkFin = i;
    if c = 91;
      return T_ABREL;
    elseif c = 93;
      return T_CIERRAL;
    elseif c = 123;
      return T_ABREP;
    elseif c = 125;
      return T_CIERRAP;
    endif;
    return T_PALABRA;
  endif;
  dow i < n and not esBlanco(b(i + 1)) and not esDelim(b(i + 1));
    i += 1;
  enddo;
  pos = i;
  tkFin = i;
  return T_PALABRA;
end-proc;

dcl-proc hexa;
  dcl-pi *n int(10);
    c int(10) value;
  end-pi;
  if c >= 48 and c <= 57;
    return c - 48;
  elseif c >= 65 and c <= 70;
    return c - 55;
  elseif c >= 97 and c <= 102;
    return c - 87;
  endif;
  return -1;
end-proc;

// ¿Los bytes [ini, fin) de un buffer son este texto? Con #xx en los nombres.
dcl-proc esTexto;
  dcl-pi *n ind;
    pBuf  pointer value;
    ini   int(20) value;
    fin   int(20) value;
    texto pointer value options(*string);
  end-pi;
  dcl-s b uns(3) dim(1) based(pBuf);
  dcl-s t uns(3) dim(1) based(texto);
  dcl-s i int(20);
  dcl-s j int(10) inz(1);
  dcl-s c int(10);
  if ini < 0;
    return *off;
  endif;
  i = ini;
  dow i < fin;
    c = b(i + 1);
    if c = 35 and i + 2 < fin and b(ini + 1) = 47;
      if hexa(b(i + 2)) >= 0 and hexa(b(i + 3)) >= 0;
        c = hexa(b(i + 2)) * 16 + hexa(b(i + 3));
        i += 2;
      endif;
    endif;
    if t(j) = 0 or c <> t(j);
      return *off;
    endif;
    i += 1;
    j += 1;
  enddo;
  return t(j) = 0;
end-proc;

// Si en pos hay «n g R», devuelve n y deja pos detras; si no, -1 y no toca pos.
dcl-proc referencia;
  dcl-pi *n int(20);
    pos int(20);
  end-pi;
  dcl-s b   uns(3) dim(1) based(pPdf);
  dcl-s q   int(20);
  dcl-s num int(20);
  q = pos;
  dow q < nPdf and q < pos + 8 and piTipo(b(q + 1) + 1) = 1;
    q += 1;
  enddo;
  if q < nPdf and q < pos + 8;           // lo que no empieza por una cifra no lo es: que una cadena de megas no se lea para eso
    if piTipo(b(q + 1) + 1) <> 3 and piTipo(b(q + 1) + 1) <> 4 and b(q + 1) <> 37;
      return -1;
    endif;
  endif;
  if pieza(pPdf : nPdf : q) <> T_NUMERO or not tkEnt or tkNum < 0 or tkNum >= MAXOBJ;
    return -1;
  endif;
  num = tkNum;
  if pieza(pPdf : nPdf : q) <> T_NUMERO or not tkEnt;
    return -1;
  endif;
  if pieza(pPdf : nPdf : q) <> T_PALABRA or not esTexto(pPdf : tkIni : tkFin : 'R');
    return -1;
  endif;
  pos = q;
  return num;
end-proc;

// Posicion del valor del objeto num, o -1
dcl-proc objeto;
  dcl-pi *n int(20);
    num int(20) value;
  end-pi;
  dcl-s offs int(20) dim(MAXOBJ) based(pOffs);
  dcl-s b    uns(3) dim(1) based(pPdf);
  dcl-s q    int(20);
  dcl-s n    int(20);
  dcl-s vez  int(10);
  if num < 0 or num >= MAXOBJ;
    return -1;
  endif;
  for vez = 1 to 2;
    if offs(num + 1) = 0 and nTab > 0;
      offs(num + 1) = entradaTabla(num);
    endif;
    if offs(num + 1) >= EN_STM;
      q = sacaDeStm(num : offs(num + 1));    // puede rehacer la tabla
      if offs(num + 1) >= EN_STM;
        offs(num + 1) = q;
      endif;
    endif;
    if offs(num + 1) < 0;
      q = -offs(num + 1) - 1;
      if q < nPdf;
        return q;
      endif;
      return -1;
    endif;
    q = offs(num + 1) - 1;
    if q >= 0 and q < nPdf;
      if pieza(pPdf : nPdf : q) = T_NUMERO and tkNum = num;
        if pieza(pPdf : nPdf : q) = T_NUMERO;
          if pieza(pPdf : nPdf : q) = T_PALABRA and esTexto(pPdf : tkIni : tkFin : 'obj');
            n = q;
            dow n < q + 8 and n < nPdf and esBlanco(b(n + 1));
              n += 1;
            enddo;
            if n = q + 8 or n < nPdf and b(%min(n + 1 : nPdf)) = 37;
              pieza(pPdf : nPdf : n);
              if tkIni - q > DL_LARGO and ciStm = CI_NADA and ciStr = CI_NADA;   // descifraDe busca la cabecera de aqui atras
                q = tkIni;
                offs(num + 1) = -(q + 1);    // con miles de blancos o de comentarios por medio: que no se lean cada vez
              endif;
            endif;
            return q;
          endif;
        endif;
      endif;
      olvidaHuecos();
      reComen = 0;                           // el tope es para buscarlos todos, no para abrir uno muchas veces
      q = cabezaObj(offs(num + 1) - 1 : n);  // 3.0 0 obj, 3 ++1 obj: pieza() no los lee asi
      if q >= 0 and n = num;
        return q;
      endif;
    elseif q < 0 and (rehecho or tbLista and num > topeObj);
      return -1;                             // no existe, y eso no es un error: vale null
    endif;
    // la tabla miente: se rehace una vez, recorriendo el fichero
    if vez = 1;
      if rehecho;
        return -1;
      endif;
      rehace();
    endif;
  endfor;
  return -1;
end-proc;

// Sigue las referencias hasta un valor directo
dcl-proc valor;
  dcl-pi *n int(20);
    pos int(20) value;
  end-pi;
  dcl-s q    int(20);
  dcl-s num  int(20);
  dcl-s vez  int(10);
  for vez = 1 to 32;
    if pos < 0;
      return -1;
    endif;
    q = pos;
    num = referencia(q);
    if num < 0;
      return pos;
    endif;
    pos = objeto(num);
  endfor;
  return -1;
end-proc;

dcl-proc saltaValor;
  dcl-pi *n ind;
    pos int(20);
  end-pi;
  dcl-s t    int(10);
  dcl-s prof int(10) inz(0);
  if referencia(pos) >= 0;
    return *on;
  endif;
  dow *on;
    t = pieza(pPdf : nPdf : pos);
    if t = T_FIN;
      return *off;
    elseif t = T_ABREL or t = T_ABRED;
      prof += 1;
    elseif t = T_CIERRAL or t = T_CIERRAD;
      prof -= 1;
    endif;
    if prof <= 0;
      return prof = 0;
    endif;
  enddo;
  return *off;
end-proc;

dcl-proc esNulo;             // hay un null en pos?
  dcl-pi *n ind;
    pos int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(pPdf);
  if pos < 0;
    return *off;
  endif;
  dow pos < nPdf and b(pos + 1) <= 32;
    pos += 1;
  enddo;
  if pos + 4 > nPdf or b(pos + 1) <> 110;
    return *off;
  endif;
  return pieza(pPdf : nPdf : pos) = T_PALABRA and esTexto(pPdf : tkIni : tkFin : 'null');
end-proc;

// Diccionarios largos: buscar en uno es leerlo, y hay paginas que preguntan cien mil veces por lo suyo. La segunda vez que en uno se
// miran mas de DL_LARGO bytes se apuntan todas sus claves en una tabla, y ya no se vuelve a leer. Cada apunte son tres numeros: el
// diccionario mas 1, la clave (dlClave) y donde esta. Con clave 0, el diccionario mismo: 1 visto una vez, 2 apuntado, 3 no se puede
// (no cabe, o dos nombres distintos dan lo mismo) y se lee cada vez. Son sitios del fichero, que no se mueven aunque crezca
dcl-c DL_LARGO 2048;
dcl-c DL_ENORME 1048576;        // estos, a la primera
dcl-c DL_TOPE  8388608;         // huecos de la tabla, como mucho (potencia de 2)
dcl-s pDl     pointer;
dcl-s dlCabe  int(20);
dcl-s dlHay   int(20);
dcl-s dlPasos int(20);          // huecos ocupados con los que se ha topado
dcl-s dlDeMas int(20);          // los de apuntar: con claves hechas para chocar son muchisimos, y ya no se apunta nada
dcl-s dlLlena ind;
dcl-s dlVez   int(20);          // las veces que se ha vaciado
dcl-s dlSal   uns(20);          // distinta cada vez, para que nadie pueda preparar claves que choquen. Lo que se encuentra es lo mismo
dcl-s dlFiltro ind dim(4096);   // de que diccionarios puede haber algo

dcl-proc dlClave;               // un numero para esos bytes. Nunca 0; -1 si llevan un cero, que no casa con nada
  dcl-pi *n int(20);
    pBuf pointer value;
    ini  int(20) value;
    fin  int(20) value;
    cruda ind value;            // con sus #xx sin resolver
  end-pi;
  dcl-s b uns(3) dim(1) based(pBuf);
  dcl-s i int(20);
  dcl-s c int(10);
  dcl-s h uns(20);
  h = dlSal;
  i = ini;
  dow i < fin;
    c = b(i + 1);
    if cruda and c = 35 and i + 2 < fin;
      if hexa(b(i + 2)) >= 0 and hexa(b(i + 3)) >= 0;
        c = hexa(b(i + 2)) * 16 + hexa(b(i + 3));
        i += 2;
      endif;
    endif;
    if c = 0;
      return -1;
    endif;
    h = %bitxor(h : c) * 1099511628211;
    h = %bitxor(h : %shr(h : 29));
    i += 1;
  enddo;
  i = %shr(h : 2);
  return i + 1;
end-proc;

dcl-proc dlIgual;               // dos nombres del fichero, son el mismo?
  dcl-pi *n ind;
    i  int(20) value;
    iF int(20) value;
    j  int(20) value;
    jF int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(pPdf);
  dcl-s c int(10);
  dcl-s d int(10);
  dow i < iF and j < jF;
    c = b(i + 1);
    d = b(j + 1);
    if c = 35 and i + 2 < iF;
      if hexa(b(i + 2)) >= 0 and hexa(b(i + 3)) >= 0;
        c = hexa(b(i + 2)) * 16 + hexa(b(i + 3));
        i += 2;
      endif;
    endif;
    if d = 35 and j + 2 < jF;
      if hexa(b(j + 2)) >= 0 and hexa(b(j + 3)) >= 0;
        d = hexa(b(j + 2)) * 16 + hexa(b(j + 3));
        j += 2;
      endif;
    endif;
    if c <> d;
      return *off;
    endif;
    i += 1;
    j += 1;
  enddo;
  return i = iF and j = jF;
end-proc;

dcl-proc dlSitio;               // donde esta ese apunte, o el hueco donde iria: en base 0
  dcl-pi *n int(20);
    dic   int(20) value;
    clave int(20) value;
  end-pi;
  dcl-s t int(20) dim(1) based(pDl);
  dcl-s h uns(20);
  dcl-s i int(20);
  h = %bitxor(dic * 31 + clave : dlSal) * 11400714819323;
  i = %bitand(%bitxor(h : %shr(h : 31)) : dlCabe - 1);
  dow t(3 * i + 1) <> 0 and (t(3 * i + 1) <> dic + 1 or t(3 * i + 2) <> clave);
    i = %bitand(i + 1 : dlCabe - 1);
    dlPasos += 1;
  enddo;
  return i;
end-proc;

dcl-proc dlCrece;               // el sitio al cuadruple. *off si no se puede, y se queda como esta
  dcl-pi *n ind;
  end-pi;
  dcl-s pV pointer;
  dcl-s a  int(20) dim(1) based(pV);
  dcl-s p  pointer inz(*null);
  dcl-s i  int(20);
  dcl-s k  int(20);
  dcl-s n  int(20);
  n = %max(4096 : dlCabe * 4);
  if n <= DL_TOPE;
    p = reservaCeros(n : 24);
  endif;
  if p = *null;
    dlLlena = *on;
    return *off;
  endif;
  pV = pDl;
  k = dlCabe;
  pDl = p;
  dlCabe = n;
  dlPasos = 0;
  for n = 0 to k - 1;
    if a(3 * n + 1) <> 0;
      i = dlSitio(a(3 * n + 1) - 1 : a(3 * n + 2));
      copia(pDl + 24 * i : pV + 24 * n : 24);
      if dlPasos > 8 * dlHay + 100000;
        libera(pDl);
        pDl = pV;
        dlCabe = k;
        dlLlena = *on;
        return *off;
      endif;
    endif;
  endfor;
  libera(pV);
  return *on;
end-proc;

dcl-proc dlPon;                 // si ya estaba, manda la primera. *off si no cabe
  dcl-pi *n ind;
    dic   int(20) value;
    clave int(20) value;
    v     int(20) value;
  end-pi;
  dcl-s t int(20) dim(1) based(pDl);
  dcl-s i int(20);
  dcl-s n int(20);
  n = dlPasos;
  if dlCabe > 0;
    i = dlSitio(dic : clave);
    if t(3 * i + 1) <> 0;
      if clave = 0;
        t(3 * i + 3) = v;
      endif;
      return *on;
    endif;
  endif;
  dlDeMas += dlPasos - n;
  dlLlena = dlLlena or dlDeMas > 8 * dlHay + 100000;
  if dlLlena;
    return *off;
  endif;
  if 2 * dlHay >= dlCabe;
    if not dlCrece();
      return *off;
    endif;
    i = dlSitio(dic : clave);
  endif;
  t(3 * i + 1) = dic + 1;
  t(3 * i + 2) = clave;
  t(3 * i + 3) = v;
  dlHay += 1;
  return *on;
end-proc;

dcl-proc dlOlvida;              // al rehacer las tablas: las listas de capas apuntan a objetos
  dcl-s i int(10);
  dcl-s ahora int(20) dim(2);
  libera(pDl);
  pDl = *null;
  dlCabe = 0;
  dlHay = 0;
  dlDeMas = 0;
  dlLlena = *off;
  dlVez += 1;
  reloj(0 : %addr(ahora));
  dlSal = ahora(1) * 1000003 + ahora(2);
  for i = 1 to 4096;
    dlFiltro(i) = *off;
  endfor;
end-proc;

dcl-proc dlHueco;               // antes de apuntar algo nuevo: si ya hay mucho, se empieza de cero, y lo que se use se vuelve a apuntar
  if dlLlena or dlHay > %div(DL_TOPE : 8);
    dlOlvida();
  endif;
end-proc;

dcl-proc dlMira;                // en que estado esta ese diccionario: 0 si no se sabe nada
  dcl-pi *n int(20);
    dic int(20) value;
  end-pi;
  dcl-s t int(20) dim(1) based(pDl);
  dcl-s i int(20);
  if not dlFiltro(%int(%bitand(dic : 4095)) + 1);
    return 0;
  endif;
  i = dlSitio(dic : 0);
  return %si(t(3 * i + 1) = 0 : 0 : t(3 * i + 3));
end-proc;

dcl-proc dlApunta;              // se han mirado n bytes de dic: a la segunda se apunta entero, leido igual que en dato()
  dcl-pi *n;
    dic int(20) value;
    n   int(20) value;
  end-pi;
  dcl-s ap  int(20) dim(1) based(pDl);
  dcl-s q   int(20);
  dcl-s q2  int(20);
  dcl-s i   int(20);
  dcl-s ini int(20);
  dcl-s fin int(20);
  dcl-s t   int(10);
  dcl-s cla int(20);
  dcl-s sueltas int(10) inz(0);
  dcl-s cabe ind inz(*on);
  t = %int(dlMira(dic));
  if t > 1;
    return;
  endif;
  dlHueco();
  if dlMira(dic) = 0;
    cabe = dlPon(dic : 0 : 1);
    dlFiltro(%int(%bitand(dic : 4095)) + 1) = cabe or dlFiltro(%int(%bitand(dic : 4095)) + 1);
    if not cabe or t = 0 and n < DL_ENORME;
      return;
    endif;
  endif;
  q = dic;
  pieza(pPdf : nPdf : q);
  dow cabe;
    t = pieza(pPdf : nPdf : q);
    if t <> T_NOMBRE;
      if t <> T_PALABRA and t <> T_NUMERO and t <> T_CADENA;
        leave;
      endif;
      if esTexto(pPdf : tkIni : tkFin : 'endobj') or esTexto(pPdf : tkIni : tkFin : 'stream');
        leave;
      endif;
      sueltas += 1;
      if sueltas > DL_SUELTAS;
        leave;
      endif;
      iter;
    endif;
    cla = dlClave(pPdf : tkIni : tkFin : *on);
    if cla > 0;
      ini = tkIni;
      fin = tkFin;
      cabe = dlPon(dic : cla : ini);
      if cabe;
        i = dlSitio(dic : cla);
        q2 = ap(3 * i + 3);
        if q2 <> ini;                    // repetida: vale la primera, si es la misma
          pieza(pPdf : nPdf : q2);
          cabe = dlIgual(tkIni : tkFin : ini : fin);
        endif;
      endif;
    endif;
    if not saltaValor(q);
      leave;
    endif;
  enddo;
  dlPon(dic : 0 : %si(cabe : 2 : 3));
end-proc;

dcl-c DL_SUELTAS 200;

// Valor (ya resuelto) de una clave de un diccionario, o -1
dcl-proc dato;
  dcl-pi *n int(20);
    dic   int(20) value;
    clave pointer value options(*string);
  end-pi;
  dcl-s q   int(20);
  dcl-s t   int(10);
  dcl-s sueltas int(10) inz(0);
  dcl-s ap  int(20) dim(1) based(pDl);
  if dic < 0;
    return -1;
  endif;
  if dlFiltro(%int(%bitand(dic : 4095)) + 1);
    if dlMira(dic) = 2;
      q = dlSitio(dic : dlClave(clave : 0 : largoC(clave) : *off));
      if ap(3 * q + 1) = 0;
        return -1;
      endif;
      q = ap(3 * q + 3);
      pieza(pPdf : nPdf : q);
      if esTexto(pPdf : tkIni : tkFin : clave);
        q = valor(q);
        return %si(esNulo(q) : -1 : q);
      endif;                             // otro que da lo mismo: a leerlo
    endif;
  endif;
  q = dic;
  if pieza(pPdf : nPdf : q) <> T_ABRED;
    return -1;
  endif;
  dow *on;
    t = pieza(pPdf : nPdf : q);
    if t <> T_NOMBRE;
      if t <> T_PALABRA and t <> T_NUMERO and t <> T_CADENA;
        if q - dic > DL_LARGO;
          dlApunta(dic : q - dic);
        endif;
        return -1;
      endif;
      sueltas += 1;
      if sueltas > DL_SUELTAS or esTexto(pPdf : tkIni : tkFin : 'endobj') or esTexto(pPdf : tkIni : tkFin : 'stream');
        if q - dic > DL_LARGO;         // no se cierra: tampoco se lee cada vez
          dlApunta(dic : q - dic);
        endif;
        return -1;
      endif;
      iter;                            // una pieza suelta donde iba una clave: un nombre con espacios, por ejemplo
    endif;
    if esTexto(pPdf : tkIni : tkFin : clave);
      if q - dic > DL_LARGO;
        dlApunta(dic : q - dic);
      endif;
      q = valor(q);
      if esNulo(q);
        return -1;                     // vale lo mismo que no ponerla
      endif;
      return q;
    endif;
    if not saltaValor(q);
      if q - dic > DL_LARGO;
        dlApunta(dic : q - dic);
      endif;
      return -1;
    endif;
  enddo;
  return -1;
end-proc;

// dato(), con la clave en otro buffer (los nombres del contenido)
dcl-proc recurso;
  dcl-pi *n int(20);
    recursos int(20) value;
    clase    pointer value options(*string);
    pBuf     pointer value;
    ini      int(20) value;
    fin      int(20) value;
  end-pi;
  dcl-s nombre uns(3) dim(256);
  dcl-s b      uns(3) dim(1) based(pBuf);
  dcl-s i      int(20);
  dcl-s j      int(10) inz(0);
  if fin - ini > 250;
    return -1;
  endif;
  i = ini;
  dow i < fin;
    j += 1;
    nombre(j) = b(i + 1);
    if b(i + 1) = 35 and i + 2 < fin;
      if hexa(b(i + 2)) >= 0 and hexa(b(i + 3)) >= 0;
        nombre(j) = hexa(b(i + 2)) * 16 + hexa(b(i + 3));
        i += 2;
      endif;
    endif;
    i += 1;
  enddo;
  nombre(j + 1) = 0;
  return dato(dato(recursos : clase) : %addr(nombre));
end-proc;

dcl-proc esNombre;
  dcl-pi *n ind;
    pos   int(20) value;
    texto pointer value options(*string);
  end-pi;
  dcl-s q int(20);
  if pos < 0;
    return *off;
  endif;
  q = pos;
  return pieza(pPdf : nPdf : q) = T_NOMBRE and esTexto(pPdf : tkIni : tkFin : texto);
end-proc;

// Numero en pos, o el que se da por defecto
dcl-proc numero;
  dcl-pi *n float(8);
    pos    int(20) value;
    defecto float(8) value;
  end-pi;
  dcl-s q int(20);
  if pos < 0;
    return defecto;
  endif;
  q = pos;
  if pieza(pPdf : nPdf : q) = T_NUMERO;
    return tkNum;
  endif;
  return defecto;
end-proc;

// Lo mismo, en un entero: lo que no cabe se queda en el extremo
dcl-proc entero;
  dcl-pi *n int(10);
    pos     int(20) value;
    defecto int(10) value;
  end-pi;
  return %int(entre(numero(pos : defecto) : -2147483647 : 2147483647));
end-proc;

// Lee una lista de hasta n numeros en destino; devuelve cuantos habia (-1 si no es una lista)
dcl-proc numeros;
  dcl-pi *n int(10);
    pos     int(20) value;
    destino pointer value;
    n       int(10) value;
  end-pi;
  dcl-s d float(8) dim(1) based(destino);
  dcl-s q int(20);
  dcl-s v int(20);
  dcl-s k int(10) inz(0);
  if pos < 0;
    return -1;
  endif;
  q = pos;
  if pieza(pPdf : nPdf : q) <> T_ABREL;
    return -1;
  endif;
  dow k <= n;
    v = q;
    if pieza(pPdf : nPdf : v) = T_CIERRAL;
      return k;
    endif;
    v = valor(q);
    if v < 0 or not saltaValor(q);
      return -1;
    endif;
    if pieza(pPdf : nPdf : v) <> T_NUMERO;
      return -1;
    endif;
    k += 1;
    if k <= n;
      d(k) = tkNum;
    endif;
  enddo;
  return k;
end-proc;

// ¿Hay este texto en el fichero, en pos?
dcl-proc aqui;
  dcl-pi *n ind;
    pos   int(20) value;
    texto pointer value options(*string);
    largo int(10) value;
  end-pi;
  return pos >= 0 and pos + largo <= nPdf and esTexto(pPdf : pos : pos + largo : texto);
end-proc;

dcl-proc olvidaHuecos;
  huFin(1) = 0;
  huFin(2) = 0;
  blFin(1) = 0;
  blFin(2) = 0;
end-proc;

// Donde acaban los blancos y los comentarios que hay desde i. Pasado un tope, un comentario ya no se salta
dcl-proc saltaHueco;
  dcl-pi *n int(20);
    i   int(20) value;
    vez int(10) value;           // 1 detras del numero, 2 detras de la generacion
  end-pi;
  dcl-s b   uns(3) dim(1) based(pPdf);
  dcl-s ini int(20);
  if i >= blIni(vez) and i < blFin(vez);
    i = blFin(vez);
  elseif i < nPdf and esBlanco(b(i + 1));
    ini = i;
    dow i < nPdf and esBlanco(b(i + 1));
      i += 1;
    enddo;
    blIni(vez) = ini;
    blFin(vez) = i;
  endif;
  if i >= nPdf or b(i + 1) <> 37 or reComen > 4 * nPdf + 1000000;
    return i;
  endif;
  if i >= huIni(vez) and i < huFin(vez);
    reComen += 1;
    return huFin(vez);
  endif;
  ini = i;
  dow i < nPdf and (b(i + 1) = 37 or esBlanco(b(i + 1)));
    if b(i + 1) = 37;
      dow i < nPdf and b(i + 1) <> 10 and b(i + 1) <> 13;
        i += 1;
      enddo;
    else;
      i += 1;
    endif;
  enddo;
  reComen += i - ini;
  huIni(vez) = ini;
  huFin(vez) = i;
  return i;
end-proc;

// Hay un «n g obj» en i? Da la posicion de detras, y el numero en num; si no, -1. Solo mira lo justo: con pieza(), un
// parentesis suelto detras de un numero se leeria entero. Como en los demas lectores, el numero puede llevar delante un +, de
// lo que lleve detras (3.0, 3-1) no se hace caso, y la generacion es cualquier cosa hecha de cifras, signos y puntos
dcl-proc cabezaObj;
  dcl-pi *n int(20);
    i   int(20) value;
    num int(20);
  end-pi;
  dcl-s b uns(3) dim(1) based(pPdf);
  dcl-s j int(20);
  dcl-s k int(20);
  dcl-s q int(20);
  dcl-s antes int(20);
  dcl-s n int(20) inz(0);
  dcl-s vez int(10);
  j = i;
  if j < nPdf and b(j + 1) = 43;
    j += 1;
  endif;
  if j >= nPdf or piTipo(b(j + 1) + 1) <> 3;
    return -1;
  endif;
  dow j < nPdf and piTipo(b(j + 1) + 1) = 3 and n < MAXOBJ;
    n = n * 10 + b(j + 1) - 48;
    j += 1;
  enddo;
  if n >= MAXOBJ;
    return -1;
  endif;
  antes = reComen;
  for vez = 1 to 2;                    // lo que queda del numero, y la generacion
    k = j;
    dow j < nPdf and piTipo(b(j + 1) + 1) >= 3;
      j += 1;
    enddo;
    if vez = 2 and j = k;
      return -1;
    endif;
    q = j;
    j = saltaHueco(j : vez);
    if reComen > antes;                // detras de un comentario se llega desde muchos sitios: cuenta todo lo que se mira
      reComen += q - k;
    endif;
    if j = q;
      return -1;
    endif;
  endfor;
  if not aqui(j : 'obj' : 3);
    return -1;
  endif;
  j += 3;
  if j < nPdf and not esBlanco(b(j + 1)) and not esDelim(b(j + 1));
    return -1;
  endif;
  num = n;
  return j;
end-proc;

// Puede empezar el numero de un objeto detras de este byte? Un blanco, algo que se cierra o se abre, o el final de endobj
dcl-proc traeObj;
  dcl-pi *n ind;
    c int(10) value;
  end-pi;
  return esBlanco(c) or c = 106 or c = 62 or c = 41 or c = 91 or c = 93 or c = 123 or c = 125;
end-proc;

// Pegado a un ) > ] y demas puede ser parte de un texto o de un contenido: no quita el sitio a uno que va suelto
dcl-proc tapaObj;
  dcl-pi *n ind;
    i   int(20) value;
    num int(20) value;
  end-pi;
  dcl-s offs int(20) dim(MAXOBJ) based(pOffs);
  dcl-s b    uns(3) dim(1) based(pPdf);
  dcl-s a    int(20);
  if i = 0 or offs(num + 1) <= 0;
    return *off;
  endif;
  if esBlanco(b(i)) or b(i) = 106;
    return *off;
  endif;
  a = offs(num + 1) - 1;
  if a = 0;
    return *on;
  endif;
  return esBlanco(b(a)) or b(a) = 106;
end-proc;

// Rehace la tabla buscando todos los «n g obj» del fichero
dcl-proc rehace;
  dcl-s offs int(20) dim(MAXOBJ) based(pOffs);
  dcl-s b    uns(3) dim(1) based(pPdf);
  dcl-s i    int(20);
  dcl-s j    int(20);
  dcl-s q    int(20);
  dcl-s fin  int(20);
  dcl-s nStm int(10) inz(0);
  dcl-s nTra int(10) inz(0);
  dcl-s stm  int(20) dim(20000) static;
  dcl-s stmEn int(20) dim(20000) static;
  dcl-s nRaiz int(20) inz(-1);        // el objeto de pRaiz
  dcl-s sano ind;
  dcl-s guarda int(20) dim(MAXABRE);
  dcl-s raiz int(20) inz(-1);
  dcl-s tipo int(20);
  rehecho = *on;
  reGasto = 0;
  reComen = 0;
  olvidaHuecos();
  sano = pError = *null;
  if not vaciaTablas();
    falla('no hay memoria');
    return;
  endif;
  i = 0;
  fin = nPdf;
  dow i < fin;
    if (piTipo(b(i + 1) + 1) = 3 or b(i + 1) = 43) and (i = 0 or traeObj(b(%max(i : 1))));    // endobj5 0 obj
      j = cabezaObj(i : q);
      if j >= 0 and tapaObj(i : q);
        j = -1;
      endif;
      if j >= 0;
        offs(q + 1) = i + 1;
        topeObj = %max(topeObj : q);
        tipo = claveTasada(j : '/Type');
        if esNombre(tipo : '/Catalog');
          pRaiz = j;
          nRaiz = q;
        elseif esNombre(tipo : '/XRef') and claveTasada(j : '/Encrypt') >= 0;
          reCola = j;
        elseif esNombre(tipo : '/ObjStm') and nStm < 20000;
          nStm += 1;
          stm(nStm) = q;
          stmEn(nStm) = i;
        endif;
        i = j;
        iter;
      endif;
      i += 1;
      dow i < nPdf and piTipo(b(i + 1) + 1) = 3;
        i += 1;
      enddo;
    else;
      i += 1;
    endif;
  enddo;
  i = fin - 7;                        // el ultimo trailer; mirarlos todos, si hay miles, no se acaba nunca
  dow i >= 0 and nTra < 16 and reCola < 0;
    if b(i + 1) = 116 and aqui(i : 'trailer' : 7);
      nTra += 1;
      if raiz < 0;
        raiz = claveDirecta(i + 7 : '/Root');
      endif;
      if claveDirecta(i + 7 : '/Encrypt') >= 0;
        reCola = i + 7;
      endif;
    endif;
    i -= 1;
  enddo;
  if ciStm = CI_NADA and reCola >= 0;
    miraCifrado(reCola);              // antes de abrir los object streams, que van cifrados
  endif;
  // si se ha llegado aqui abriendo uno que no estaba en su sitio, ahora si que se puede abrir
  j = abHay;
  copia(%addr(guarda) : %addr(abStm) : MAXABRE * 8);
  abHay = 0;
  for i = nStm downto 1;                // manda lo ultimo que se escribio
    if offs(stm(i) + 1) = stmEn(i) + 1;  // si no, ese numero se uso luego para otra cosa
      apuntaStm(stm(i) : stmEn(i));
      if sano;
        perdona();                      // uno que no se lee no estropea lo demas
      endif;
    endif;
  endfor;
  if nRaiz >= 0;
    if offs(nRaiz + 1) < 0;             // hay un catalogo mas nuevo, comprimido
      pRaiz = objeto(nRaiz);
    endif;
  endif;
  abHay = %int(j);
  copia(%addr(abStm) : %addr(guarda) : MAXABRE * 8);
  if pRaiz < 0;                     // el catalogo puede estar comprimido
    for i = 1 to topeObj + 1;
      if offs(i) < 0;
        if esNombre(claveTasada(-offs(i) - 1 : '/Type') : '/Catalog');
          pRaiz = -offs(i) - 1;
        endif;
      endif;
    endfor;
  endif;
  if pRaiz < 0 and raiz >= 0;
    pRaiz = valor(raiz);              // no dice que lo sea, pero el trailer si
  endif;
end-proc;

// Sin catalogo ni arbol de paginas (un fichero cortado, por ejemplo): las paginas que haya, por su numero de objeto
dcl-proc paginasSueltas;
  dcl-s i   int(20);
  dcl-s n   int(20) inz(0);
  dcl-s p   pointer;
  dcl-s t   int(20);
  dcl-s cap int(20);
  reGasto = 0;
  cap = 100;
  p = reserva(cap);
  if p = *null;
    return;
  endif;
  t = compon(p : '<</Pages<</Type/Pages/Kids[');
  for i = 1 to topeObj;
    if esNombre(claveTasada(objeto(i) : '/Type') : '/Page');
      if t + 80 > cap;
        cap *= 2;
        p = amplia(p : cap);
        if p = *null;
          return;
        endif;
      endif;
      t += compon(p + t : '%lld 0 R ' : i);
      n += 1;
    endif;
  endfor;
  if n > 0;
    t += compon(p + t : ']/Count %lld>>>>' : n);
    pRaiz = anexa(p : t);
  endif;
  libera(p);
end-proc;

// Como dato(), pero sin seguir referencias: vale mientras la tabla esta a medias
dcl-proc claveDirecta;
  dcl-pi *n int(20);
    dic   int(20) value;
    clave pointer value options(*string);
  end-pi;
  dcl-s q int(20);
  if dic < 0;
    return -1;
  endif;
  q = dic;
  if pieza(pPdf : nPdf : q) <> T_ABRED;
    return -1;
  endif;
  dow pieza(pPdf : nPdf : q) = T_NOMBRE;
    if esTexto(pPdf : tkIni : tkFin : clave);
      return q;
    endif;
    if not saltaValor(q);
      return -1;
    endif;
  enddo;
  return -1;
end-proc;

// Como claveDirecta(), para mirar todos los objetos del fichero: pasado un tope ya no se mira ninguno
dcl-proc claveTasada;
  dcl-pi *n int(20);
    dic   int(20) value;
    clave pointer value options(*string);
  end-pi;
  dcl-s q int(20);
  if dic < 0 or reGasto > 16 * nPdf + 1000000;
    return -1;
  endif;
  q = claveDirecta(dic : clave);
  reGasto += %max(tkFin - dic : 0);
  return q;
end-proc;

dcl-c MAXVUELTA 1000;            // tablas que se siguen, de /Prev en /Prev

// Tabla de referencias clasica, con sus /Prev. *off si no se puede usar.
dcl-proc leeTabla;
  dcl-pi *n ind;
  end-pi;
  dcl-s offs   int(20) dim(MAXOBJ) based(pOffs);
  dcl-s b      uns(3) dim(1) based(pPdf);
  dcl-s i      int(20);
  dcl-s q      int(20);
  dcl-s num    int(20);
  dcl-s cuantos int(20);
  dcl-s donde  int(20);
  dcl-s k      int(20);
  dcl-s vuelta int(10);
  dcl-s t      int(10);
  dcl-s libre  int(20);
  dcl-s lo     int(20);                  // entre que objetos hay libres en esta tabla
  dcl-s hi     int(20);
  dcl-s cree   ind;
  dcl-s hayTab int(10);
  dcl-s vista  int(20) dim(MAXVUELTA) static;    // donde estaban las tablas ya leidas
  dcl-s colga  int(20) dim(MAXVUELTA) static;    // y las que cuelgan de /XRefStm
  dcl-s nCol   int(10) inz(0);
  i = nPdf - 9;
  dow i > 0 and i > nPdf - 2048 and not aqui(i : 'startxref' : 9);
    i -= 1;
  enddo;
  if not aqui(i : 'startxref' : 9);
    return *off;
  endif;
  q = i + 9;
  if pieza(pPdf : nPdf : q) <> T_NUMERO;
    return *off;
  endif;
  donde = tkNum;
  for vuelta = 1 to MAXVUELTA;
    q = donde;
    if q < 0 or q >= nPdf;
      return *off;
    endif;
    t = pieza(pPdf : nPdf : q);
    if yaVista(%addr(vista) : vuelta - 1 : tkFin);
      return *off;                       // los /Prev dan vueltas
    endif;
    vista(vuelta) = tkFin;
    if t <> T_PALABRA or not esTexto(pPdf : tkIni : tkFin : 'xref');
      q = leeXrefStream(donde);
      if q < 0;
        pError = *null;
        return *off;
      endif;
      if vuelta = 1;
        pRaiz = q;
      endif;
      donde = numero(dato(q : '/Prev') : -1);
      if donde < 0;
        return raizDe(pRaiz);
      endif;
      iter;
    endif;
    libre = OB_LIBRE - vuelta;
    lo = MAXOBJ;
    hi = 0;
    dow *on;
      t = pieza(pPdf : nPdf : q);
      if t <> T_NUMERO;
        leave;
      endif;
      num = tkNum;
      if pieza(pPdf : nPdf : q) <> T_NUMERO;
        return *off;
      endif;
      cuantos = tkNum;
      if num < 0 or cuantos < 0 or num + cuantos > MAXOBJ;
        return *off;
      endif;
      topeObj = %max(topeObj : num + cuantos - 1);
      tbClasica = *on;
      cree = *on;
      for k = num + 1 to num + cuantos;
        i = lineaXref(q);
        if i >= 0;                       // la linea esta como manda la norma
          if k = 2 and num = 1 and i = 0;
            cree = *off;                 // la primera es la del 0: van todas corridas una
          endif;
          if i = 0 and cree;
            i = libre;
            lo = %min(lo : k);
            hi = %max(hi : k);
          endif;
          if i <> 0 and offs(k) = 0;
            if nTab = 0;
              offs(k) = i;
            elseif entradaTabla(k - 1) = 0;
              offs(k) = i;
            endif;
          endif;
          iter;
        endif;
        if pieza(pPdf : nPdf : q) <> T_NUMERO;
          return *off;
        endif;
        i = tkNum;
        if pieza(pPdf : nPdf : q) <> T_NUMERO or pieza(pPdf : nPdf : q) <> T_PALABRA;
          return *off;
        endif;
        if b(tkIni + 1) = 110 and offs(k) = 0 and entradaTabla(k - 1) = 0;
          offs(k) = i + 1;
        endif;
      endfor;
    enddo;
    if t <> T_PALABRA or not esTexto(pPdf : tkIni : tkFin : 'trailer');
      return *off;
    endif;
    // manda el primer trailer; su /Root se resuelve cuando ya esta toda la tabla
    if vuelta = 1;
      pRaiz = q;
    endif;
    k = numero(dato(q : '/XRefStm') : -1);
    reGasto += %max(tkFin - q : 0);
    if k >= 0;
      i = k;
      pieza(pPdf : nPdf : i);
      i = tkFin;
      if yaVista(%addr(colga) : nCol : i) or yaVista(%addr(vista) : vuelta : i);
        k = -1;                          // otra vez la misma no dice nada nuevo
      else;
        nCol += 1;
        colga(nCol) = i;
      endif;
    endif;
    if k >= 0;
      hayTab = nTab;
      xrLibre = libre;                   // lo que esta en object streams, la tabla lo da por libre
      leeXrefStream(k);
      xrLibre = 0;
      pError = *null;
      for t = hayTab + 1 to nTab;        // lo dice una tabla de las que no se vuelcan. Solo donde llega: hay 8 millones de sitios
        for i = %max(lo : tbIni(t) + 1) to %min(hi : tbIni(t) + tbNum(t));
          if offs(i) = libre and entradaTabla(i - 1) > 0;
            offs(i) = 0;
          endif;
        endfor;
      endfor;
    endif;
    donde = numero(dato(q : '/Prev') : -1);
    reGasto += %max(tkFin - q : 0);
    if donde < 0;
      return raizDe(pRaiz);
    endif;
    if reGasto > 16 * nPdf + 1000000;    // cientos de trailers sin cerrar
      return *off;
    endif;
  endfor;
  return *off;
end-proc;

// Esta pos entre las n primeras de la lista? Se apunta donde acaba la primera pieza: da igual entrar por los blancos de antes
dcl-proc yaVista;
  dcl-pi *n ind;
    pLis pointer value;
    n    int(10) value;
    pos  int(20) value;
  end-pi;
  dcl-s lista int(20) dim(1) based(pLis);
  dcl-s i int(10);
  for i = 1 to n;
    if lista(i) = pos;
      return *on;
    endif;
  endfor;
  return *off;
end-proc;

// Linea de 20 bytes de una tabla clasica: posicion + 1, 0 si esta libre, o -1 (y no avanza) si no esta como debe
dcl-proc lineaXref;
  dcl-pi *n int(20);
    pos int(20);
  end-pi;
  dcl-s p pointer;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s i int(20);
  dcl-s n int(20) inz(0);
  dcl-s mal int(10) inz(0);
  i = pos;
  dow i < nPdf and esBlanco(aqui1(i));
    i += 1;
  enddo;
  if i + 20 > nPdf;
    return -1;
  endif;
  p = pPdf + i;
  for i = 1 to 10;
    n = n * 10 + (b(i) - 48);
    mal += %si(b(i) < 48 or b(i) > 57 : 1 : 0);
  endfor;
  for i = 12 to 16;
    mal += %si(b(i) < 48 or b(i) > 57 : 1 : 0);
  endfor;
  if mal > 0 or b(11) <> 32 or b(17) <> 32 or (b(18) <> 110 and b(18) <> 102) or not esBlanco(b(19));
    return -1;
  endif;
  pos = p - pPdf + 18;
  if b(18) = 102;
    return 0;
  endif;
  return n + 1;
end-proc;

dcl-proc aqui1;                  // byte del buffer
  dcl-pi *n int(10);
    pos int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(pPdf);
  return b(pos + 1);
end-proc;

dcl-proc miraCifrado;
  dcl-pi *n;
    trailer int(20) value;
  end-pi;
  dcl-s q int(20);
  q = dato(trailer : '/Encrypt');
  if q < 0 or ciStm <> CI_NADA or ciStr <> CI_NADA;    // buscarlo puede haber rehecho la tabla, y ya esta abierto
    return;
  endif;
  if pieza(pPdf : nPdf : q) = T_ABRED;       // si no es un diccionario, no dice nada
    if not abreCifrado(trailer);
      falla('PDF cifrado: pide contrasena, o no se sabe descifrar');
    endif;
  endif;
end-proc;

dcl-proc raizDe;
  dcl-pi *n ind;
    trailer int(20) value;
  end-pi;
  miraCifrado(trailer);
  pRaiz = dato(trailer : '/Root');
  return pRaiz >= 0;
end-proc;

// Abre el fichero y devuelve cuantas paginas tiene (0 = error, en pError)
dcl-proc abrePdf;
  dcl-pi *n int(10);
    ruta pointer value;
  end-pi;
  dcl-s fich pointer;
  dcl-s cap  int(20) inz(0);
  dcl-s p    pointer;
  dcl-s n    int(20);
  pPdf = mapaAbre(ruta : nPdf : cap);
  mapeado = pPdf <> *null;
  fich = *null;
  if not mapeado;
    fich = abreFich(ruta : 'rb');
    if fich = *null;
      falla('no se puede abrir el fichero');
      return 0;
    endif;
    cap = %max(nPdf : 0) + 1048576;     // mapaAbre deja lo que ocupa: se lee de una vez, y sobra para lo que se anada
    pPdf = reserva(cap);
    nPdf = 0;
  endif;
  dow not mapeado and pPdf <> *null;
    n = leeFich(pPdf + nPdf : 1 : cap - nPdf : fich);
    nPdf += n;
    if n <= 0;
      leave;
    endif;
    if nPdf = cap;
      cap *= 2;
      p = amplia(pPdf : cap);
      if p = *null;
        falla('no hay memoria para el fichero');
        return 0;
      endif;
      pPdf = p;
    endif;
  enddo;
  if not mapeado;
    cierraFich(fich);
  endif;
  cPdf = cap;
  nFich = nPdf;
  claseChar();
  if not vaciaTablas() or pPdf = *null;
    falla('no hay memoria');
    return 0;
  endif;
  if not leeTabla();
    pRaiz = -1;
    if not rehecho;
      rehace();
    endif;
  endif;
  tbLista = not rehecho;
  n = cuantasHojas();
  perdona();                     // algo que no se lee, y que quiza no haga falta
  if n < 1 and pError = *null and not esLista(dato(dato(pRaiz : '/Pages') : '/Kids'));
    rehace();                    // la tabla lleva a otra cosa: se busca el catalogo
    n = cuantasHojas();
    perdona();
    if n < 1 and pError = *null;
      paginasSueltas();
      n = cuantasHojas();
      perdona();
    endif;
  endif;
  if n < 1;
    falla('no encuentro las paginas');
    return 0;
  endif;
  return n;
end-proc;

dcl-proc cuantasHojas;
  dcl-pi *n int(10);
  end-pi;
  dcl-s n   int(20) inz(0);
  dcl-s pag int(20);
  dcl-s q   int(20);
  dcl-s v   int(20);
  dcl-s x   float(8);
  pag = dato(pRaiz : '/Pages');
  x = numero(dato(pag : '/Count') : 0);
  if x >= 1 and x <= 2000000000;
    return x;
  endif;
  if esNombre(dato(pag : '/Type') : '/Page');
    return 1;                    // /Pages lleva derecho a la unica pagina
  endif;
  q = dato(pag : '/Kids');
  if not esLista(q) or not buscaPagina(1);
    return 0;
  endif;
  q = dato(dato(pRaiz : '/Pages') : '/Kids');  // al buscarla se puede haber rehecho la tabla
  if not esLista(q);
    return 1;
  endif;
  pieza(pPdf : nPdf : q);              // /Count no dice nada que valga: se suman sus hijos, como los contara buscaPagina
  dow n < 2000000000;
    v = q;
    if pieza(pPdf : nPdf : v) = T_CIERRAL;
      leave;
    endif;
    v = valor(q);
    if v < 0 and not rehecho;          // puede ser un nodo con muchas
      rehace();
      return cuantasHojas();
    endif;
    if not saltaValor(q);
      leave;
    endif;
    x = 1;
    if dato(v : '/Kids') >= 0;
      x = entre(numero(dato(v : '/Count') : 0) : 0 : 2000000000);
    endif;
    n += %int(x);
  enddo;
  return %int(%min(n : 2000000000));
end-proc;
