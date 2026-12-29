**FREE
// fiuufirma: DER (X.690), que es como van escritos los certificados y las firmas. Cada elemento se lee entre dos posiciones de un
// buffer y no puede salirse de ellas. De BER se admite lo que usan los programas que firman: largos sin definir (acaban en 00 00)
// y con mas bytes de los justos.

dcl-c DR_ENTERO 2;
dcl-c DR_BITS   3;
dcl-c DR_OCTETOS 4;
dcl-c DR_NULO   5;
dcl-c DR_OID    6;
dcl-c DR_LISTA  48;            // SEQUENCE
dcl-c DR_BOLSA  49;            // SET
dcl-c DR_HONDO  64;            // largos sin definir unos dentro de otros

dcl-s drTag   int(10);         // lo ultimo leido: su etiqueta, y donde empieza y acaba lo de dentro
dcl-s drIni   int(20);
dcl-s drFin   int(20);
dcl-s drSuelto ind;            // ha salido algun largo sin definir

// La cabecera que hay en pos: devuelve donde empieza lo de dentro, o -1, y lo que mide (-1, sin definir)
dcl-proc drCabeza;
  dcl-pi *n int(20);
    p     pointer value;
    pos   int(20) value;
    fin   int(20) value;
    largo int(20);
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s k int(10);
  dcl-s n int(20);
  largo = 0;
  if pos < 0 or fin - pos < 2;
    return -1;
  endif;
  if %bitand(b(pos + 1) : 31) = 31;      // etiquetas de varios bytes: aqui no hay ninguna
    return -1;
  endif;
  n = b(pos + 2);
  pos += 2;
  if n < 128;
    largo = n;
  elseif n = 128;
    if %bitand(b(pos - 1) : 32) = 0;     // solo si lleva cosas dentro
      return -1;
    endif;
    largo = -1;
    return pos;
  else;
    k = n - 128;
    if k > 8 or fin - pos < k;
      return -1;
    endif;
    n = 0;
    dow k > 0;
      if n > 16777215;                   // mas de 4 GB
        return -1;
      endif;
      n = n * 256 + b(pos + 1);
      pos += 1;
      k -= 1;
    enddo;
    largo = n;
  endif;
  if largo > fin - pos;
    return -1;
  endif;
  return pos;
end-proc;

// Donde esta el 00 00 que cierra lo que empieza en pos; o -1
dcl-proc drCierre;
  dcl-pi *n int(20);
    p   pointer value;
    pos int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s prof int(10) inz(1);
  dcl-s l int(20);
  dow fin - pos >= 2;
    if b(pos + 1) = 0 and b(pos + 2) = 0;
      prof -= 1;
      if prof = 0;
        return pos;
      endif;
      pos += 2;
      iter;
    endif;
    pos = drCabeza(p : pos : fin : l);
    if pos < 0;
      return -1;
    endif;
    if l < 0;
      prof += 1;
      if prof > DR_HONDO;
        return -1;
      endif;
    else;
      pos += l;
    endif;
  enddo;
  return -1;
end-proc;

// Lee el elemento que hay en pos. Devuelve donde empieza el siguiente, o -1 si no hay o esta mal
dcl-proc drLee;
  dcl-pi *n int(20);
    p   pointer value;
    pos int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s q int(20);
  dcl-s l int(20);
  drTag = -1;
  drIni = 0;
  drFin = 0;
  q = drCabeza(p : pos : fin : l);
  if q < 0;
    return -1;
  endif;
  if l >= 0;
    drTag = b(pos + 1);
    drIni = q;
    drFin = q + l;
    return drFin;
  endif;
  drSuelto = *on;
  l = drCierre(p : q : fin);
  if l < 0;
    return -1;
  endif;
  drTag = b(pos + 1);
  drIni = q;
  drFin = l;
  return l + 2;
end-proc;

dcl-proc drPide;               // lo mismo, y tiene que ser de esa etiqueta
  dcl-pi *n int(20);
    p   pointer value;
    pos int(20) value;
    fin int(20) value;
    tag int(10) value;
  end-pi;
  dcl-s q int(20);
  q = drLee(p : pos : fin);
  return %si(q >= 0 and drTag = tag : q : -1);
end-proc;

dcl-proc drMira;               // la etiqueta de lo que hay en pos, sin leerlo; -1 si no hay nada
  dcl-pi *n int(10);
    p   pointer value;
    pos int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  if pos < 0 or pos >= fin;
    return -1;
  endif;
  return b(pos + 1);
end-proc;

dcl-proc drEs;                 // son [ini, fin) esos bytes, escritos en hexadecimal? Para los OID
  dcl-pi *n ind;
    p     pointer value;
    ini   int(20) value;
    fin   int(20) value;
    texto pointer value options(*string);
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s t uns(3) dim(1) based(texto);
  dcl-s i int(20);
  if largoC(texto) <> 2 * (fin - ini);
    return *off;
  endif;
  for i = 0 to fin - ini - 1;
    if hexa(t(2 * i + 1)) * 16 + hexa(t(2 * i + 2)) <> b(ini + i + 1);
      return *off;
    endif;
  endfor;
  return *on;
end-proc;

dcl-proc drIgual;              // dos trozos, iguales?
  dcl-pi *n ind;
    p1 pointer value;
    i1 int(20) value;
    f1 int(20) value;
    p2 pointer value;
    i2 int(20) value;
    f2 int(20) value;
  end-pi;
  if f1 - i1 <> f2 - i2;
    return *off;
  endif;
  if f1 = i1;
    return *on;
  endif;
  return iguales(p1 + i1 : p2 + i2 : f1 - i1) = 0;
end-proc;

// Un entero de los pequenos, o -1 si es negativo o no cabe
dcl-proc drCorto;
  dcl-pi *n int(20);
    p   pointer value;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s v int(20) inz(0);
  if fin <= ini or fin - ini > 5;
    return -1;
  endif;
  if b(ini + 1) >= 128;
    return -1;
  endif;
  dow ini < fin;
    v = v * 256 + b(ini + 1);
    ini += 1;
  enddo;
  return v;
end-proc;

// Un entero sin signo de cualquier tamano: donde empieza, saltados los ceros de delante; -1 si es negativo, cero o no hay nada
dcl-proc drNatural;
  dcl-pi *n int(20);
    p   pointer value;
    ini int(20) value;
    fin int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  if fin <= ini;
    return -1;
  endif;
  if b(ini + 1) >= 128;
    return -1;
  endif;
  dow ini < fin;
    if b(ini + 1) <> 0;
      return ini;
    endif;
    ini += 1;
  enddo;
  return -1;
end-proc;

// ------------------------------------------------------------------ fechas: segundos desde 1970, en UTC
dcl-c FE_NADA -9000000000000000000;

dcl-proc feSegundos;
  dcl-pi *n int(20);
    a   int(20) value;
    m   int(20) value;
    d   int(20) value;
    h   int(20) value;
    mi  int(20) value;
    s   int(20) value;
  end-pi;
  dcl-s dm int(20);
  dcl-s e  int(20);
  if a < 1 or a > 9999 or m < 1 or m > 12 or d < 1 or h < 0 or h > 23 or mi < 0 or mi > 59 or s < 0 or s > 60;
    return FE_NADA;
  endif;
  dm = %si(m = 2 : 28 : %si(m = 4 or m = 6 or m = 9 or m = 11 : 30 : 31));
  if m = 2 and %rem(a : 4) = 0 and (%rem(a : 100) <> 0 or %rem(a : 400) = 0);
    dm = 29;
  endif;
  if d > dm;
    return FE_NADA;
  endif;
  a -= %si(m <= 2 : 1 : 0);              // el ano empieza en marzo
  m = %rem(m + 9 : 12);
  e = %div(a : 400);
  a = a - e * 400;
  d = e * 146097 + a * 365 + %div(a : 4) - %div(a : 100) + %div(153 * m + 2 : 5) + d - 1 - 719468;
  return d * 86400 + h * 3600 + mi * 60 + s;
end-proc;

dcl-proc feCifras;             // n cifras seguidas en i, o -1
  dcl-pi *n int(20);
    p   pointer value;
    i   int(20) value;
    n   int(10) value;
    fin int(20) value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s v int(20) inz(0);
  if i + n > fin;
    return -1;
  endif;
  dow n > 0;
    if b(i + 1) < 48 or b(i + 1) > 57;
      return -1;
    endif;
    v = v * 10 + b(i + 1) - 48;
    i += 1;
    n -= 1;
  enddo;
  return v;
end-proc;

// La fecha que se acaba de leer con drLee (UTCTime o GeneralizedTime, con Z), o FE_NADA. Se admiten decimas de segundo
dcl-proc drFecha;
  dcl-pi *n int(20);
    p pointer value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s i int(20);
  dcl-s a int(20);
  dcl-s f int(20);
  i = drIni;
  f = drFin;
  if drTag = 23;
    a = feCifras(p : i : 2 : f);
    if a < 0;
      return FE_NADA;
    endif;
    a += %si(a >= 50 : 1900 : 2000);
    i += 2;
  elseif drTag = 24;
    a = feCifras(p : i : 4 : f);
    i += 4;
  else;
    return FE_NADA;
  endif;
  if f - i < 11;
    return FE_NADA;
  endif;
  if b(i + 11) = 46 and drTag = 24;
    for a = i + 11 to f - 2;
      if b(a + 1) < 48 or b(a + 1) > 57;
        return FE_NADA;
      endif;
    endfor;
    a = feCifras(p : i - 4 : 4 : f);
  elseif f - i <> 11;
    return FE_NADA;
  endif;
  if b(f) <> 90;
    return FE_NADA;
  endif;
  return feSegundos(a : feCifras(p : i : 2 : f) : feCifras(p : i + 2 : 2 : f) : feCifras(p : i + 4 : 2 : f)
         : feCifras(p : i + 6 : 2 : f) : feCifras(p : i + 8 : 2 : f));
end-proc;

// Una fecha del PDF (D:20260131120000+01'00'), ya sin escapes. Lo que falte por detras vale lo minimo, y sin zona se toma por UTC:
// entonces zona sale *off
dcl-proc fePdf;
  dcl-pi *n int(20);
    p    pointer value;
    n    int(20) value;
    zona ind;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s v int(20) dim(5);      // mes, dia, hora, minuto y segundo
  dcl-s a int(20);
  dcl-s i int(20) inz(0);
  dcl-s k int(10);
  dcl-s h int(20);
  dcl-s m int(20);
  dcl-s s int(20);
  zona = *off;
  v(1) = 1;
  v(2) = 1;
  if n >= 2;
    if b(1) = 68 and b(2) = 58;
      i = 2;
    endif;
  endif;
  a = feCifras(p : i : 4 : n);
  if a < 0;
    return FE_NADA;
  endif;
  i += 4;
  for k = 1 to 5;
    h = feCifras(p : i : 2 : n);
    if h < 0;
      leave;
    endif;
    v(k) = h;
    i += 2;
  endfor;
  s = feSegundos(a : v(1) : v(2) : v(3) : v(4) : v(5));
  if s = FE_NADA or i >= n;
    return s;
  endif;
  if b(i + 1) = 90;
    zona = *on;
    return s;
  endif;
  if b(i + 1) <> 43 and b(i + 1) <> 45;
    return FE_NADA;
  endif;
  h = feCifras(p : i + 1 : 2 : n);
  m = 0;
  if i + 3 < n;
    if b(i + 4) = 39;
      m = %max(0 : feCifras(p : i + 4 : 2 : n));
    endif;
  endif;
  if h < 0 or h > 23 or m > 59;
    return FE_NADA;
  endif;
  zona = *on;
  return s - %si(b(i + 1) = 43 : 1 : -1) * (h * 3600 + m * 60);
end-proc;
