**FREE
// fiuufirma: lo que las piezas comunes (pdf, filtros, xref, arbol, cifra) piden a las de dibujar, que aqui no estan.
// Las imagenes no hacen falta para nada: sus filtros dan un error de los que se perdonan.

dcl-s numHilos int(10) inz(1);
dcl-s fJpeg    ind;
dcl-s jxHay    ind;
dcl-s jxIndice ind;
dcl-s jbDic    int(20);
dcl-s jNc      int(10);
dcl-s jW       int(10);
dcl-s jH       int(10);
dcl-s svOc     int(20) dim(8192);
dcl-c ME_UNOS  72340172838076673;        // un 1 en cada byte

dcl-proc fFax;
  dcl-pi *n;
    p     pointer value;
    n     int(20) value;
    parms int(20) value;
  end-pi;
end-proc;

dcl-proc fJpg;
  dcl-pi *n;
    p     pointer value;
    n     int(20) value;
    parms int(20) value;
  end-pi;
  falla('~JPEG: aqui no se abren imagenes');
end-proc;

dcl-proc fJbig2;
  dcl-pi *n;
    p     pointer value;
    n     int(20) value;
    parms int(20) value;
  end-pi;
  falla('~JBIG2: aqui no se abren imagenes');
end-proc;

dcl-proc fJpx;
  dcl-pi *n;
    p     pointer value;
    n     int(20) value;
  end-pi;
end-proc;

dcl-proc faxEmpieza;
  dcl-pi *n;
    cual int(10) value;
  end-pi;
end-proc;
dcl-proc faxAnade;             // las tablas de fax de tablas.rpgle, que nadie llama
  dcl-pi *n;
    texto pointer value options(*string);
  end-pi;
end-proc;

// Sin cuadrilla de hilos: enHilos crea los que le hagan falta
dcl-proc cuadrillaToma;
  dcl-pi *n ind;
    trabajo pointer value;
    arg     pointer value;
    n       int(10) value;
  end-pi;
  return *off;
end-proc;
dcl-proc cuadrillaDeja;
end-proc;
dcl-proc haceObra;
  dcl-pi *n pointer;
    arg pointer value;
  end-pi;
  return *null;
end-proc;

dcl-proc largoC;
  dcl-pi *n int(20);
    p pointer value;
  end-pi;
  dcl-s b uns(3) dim(1) based(p);
  dcl-s n int(20) inz(0);
  if p = *null;
    return 0;
  endif;
  dow b(n + 1) <> 0;
    n += 1;
  enddo;
  return n;
end-proc;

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

dcl-proc esVerdad;
  dcl-pi *n ind;
    pos     int(20) value;
    defecto ind value;
  end-pi;
  dcl-s q int(20);
  if pos < 0;
    return defecto;
  endif;
  q = pos;
  if pieza(pPdf : nPdf : q) <> T_PALABRA;
    return defecto;
  endif;
  return esTexto(pPdf : tkIni : tkFin : 'true');
end-proc;

dcl-proc clave2;
  dcl-pi *n int(20);
    dic   int(20) value;
    larga pointer value options(*string);
    corta pointer value options(*string);
  end-pi;
  dcl-s v int(20);
  v = dato(dic : larga);
  if v < 0;
    v = dato(dic : corta);
  endif;
  return v;
end-proc;

// La memoria de trabajo del descompresor, sin guardarla de una vez para otra
dcl-proc tomaBloque;
  dcl-pi *n pointer;
  end-pi;
  return reserva(1048576);
end-proc;
dcl-proc dejaBloque;
  dcl-pi *n;
    p pointer value;
  end-pi;
  libera(p);
end-proc;

// Y sin Flate en paralelo (flatepar.rpgle, que va unido al dibujo): se descomprime en serie
dcl-c FP_MIN 9000000000000000000;
dcl-proc descomprimeHilos;
  dcl-pi *n pointer;
    entrada pointer value;
    n       int(20) value;
    tam     int(20);
    hueco1  int(20) value;
  end-pi;
  return *null;
end-proc;
dcl-c FZ_VENTANA 32768;

// Ni imagenes en linea (enlinea.rpgle) de las que ya se tenga lo descomprimido
dcl-s eiDic int(20) inz(-1);
dcl-proc eiUsa;
  dcl-pi *n pointer;
    tam int(20);
  end-pi;
  tam = 0;
  return *null;
end-proc;

dcl-c FI_PRED 1;
dcl-proc fiReparte;            // las filas de un predictor PNG (filas.rpgle), todas en este hilo
  dcl-pi *n;
    cual  int(10) value;
    n     int(20) value;
    grano int(20) value;
    pesa  int(20) value;
  end-pi;
  dcl-s i int(20);
  for i = 0 to n - 1;
    fpFilas(i * FI_GRUPO : (i + 1) * FI_GRUPO);
  endfor;
end-proc;
