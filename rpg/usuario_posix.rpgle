**FREE
// fiuufirma: lo que se pide a macOS y a Linux para firmar: la contrasena sin que se vea y la hora local.
dcl-pr upEntorno pointer extproc('getenv');
  nombre pointer value options(*string);
end-pr;
dcl-pr upTermina int(10) extproc('isatty');
  fd    int(10) value;
end-pr;
dcl-pr upModo int(10) extproc('tcgetattr');
  fd    int(10) value;
  p     pointer value;
end-pr;
dcl-pr upPonModo int(10) extproc('tcsetattr');
  fd    int(10) value;
  como  int(10) value;
  p     pointer value;
end-pr;
dcl-pr upHora pointer extproc('localtime_r');
  t     pointer value;
  tm    pointer value;
end-pr;
dcl-pr usEscribe int(20) extproc('write');
  fd    int(10) value;
  p     pointer value options(*string);
  n     int(20) value;
end-pr;
dcl-pr usLee int(20) extproc('read');
  fd    int(10) value;
  p     pointer value;
  n     int(20) value;
end-pr;

// La variable FIUU_CLAVE; -1 si no esta. De este proceso se borra; la que tenga quien lo ha llamado no se puede tocar
dcl-proc usEntorno;
  dcl-pi *n int(20);
    pSal pointer value;
    cap  int(20) value;
  end-pi;
  dcl-s p pointer;
  dcl-s n int(20);
  p = upEntorno('FIUU_CLAVE');
  if p = *null;
    return -1;
  endif;
  n = largoC(p);
  if n <= cap;
    copia(pSal : p : n);
  endif;
  olvida(p : n);
  return %si(n > cap : -2 : n);
end-proc;

// Una linea del terminal, sin que se vea; -1 si la entrada no es un terminal
dcl-proc usConsola;
  dcl-pi *n int(20);
    pSal pointer value;
    cap  int(20) value;
  end-pi;
  dcl-s fin uns(3) dim(1);
  dcl-s modo uns(3) dim(256);            // struct termios, que mide menos
  dcl-s otro uns(3) dim(256);
  dcl-s n int(20);
  if upTermina(0) = 0 or upModo(0 : %addr(modo)) <> 0;
    return -1;
  endif;
  usEscribe(2 : 'Contrasena del certificado (no se vera): ' : 41);
  copia(%addr(otro) : %addr(modo) : 256);
  otro(US_LFLAG) = %bitand(otro(US_LFLAG) : 247);          // sin ECHO
  upPonModo(0 : 0 : %addr(otro));
  n = usLinea(pSal : cap);
  upPonModo(0 : 0 : %addr(modo));
  fin(1) = 10;
  usEscribe(2 : %addr(fin) : 1);
  return n;
end-proc;

dcl-proc usHora;               // segundos, minutos, hora, dia, mes (desde 0) y ano (desde 1900) de aqui, para esos segundos desde 1970
  dcl-pi *n ind;
    pTm pointer value;         // 16 enteros
    t   int(20) value;
  end-pi;
  return upHora(%addr(t) : pTm) <> *null;
end-proc;

dcl-proc usOrden;              // ha llegado bien la orden?
  dcl-pi *n ind;
  end-pi;
  return *on;
end-proc;

dcl-proc usTexto;              // un texto de la orden, en memoria nueva. Se toma por UTF-8
  dcl-pi *n pointer;
    p pointer value;
    n int(20);
  end-pi;
  dcl-s q pointer;
  n = largoC(p);
  q = reserva(n + 1);
  if q <> *null;
    copia(q : p : n + 1);
  endif;
  return q;
end-proc;
